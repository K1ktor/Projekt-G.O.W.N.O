-- RewardService (Behawiorysta): reasons to come back and a guided first session.
--   * Daily reward: 7-day cycle (Config.Rewards.Daily), UTC days. A missed day lowers the
--     streak by 1 instead of resetting it. An unclaimed reward never expires during the day.
--   * Playtime gifts: Config.Rewards.Playtime, counted per UTC day across sessions, so leaving
--     the game never loses progress.
--   * Tutorial: ordered steps (Config.Rewards.Tutorial), checked from the game state every
--     second, small reward per step. Veterans (TotalEarned >= VeteranEarned) skip it.
--   * Analytics: onboarding funnel + custom events through AnalyticsService (pcall-safe).
--
-- Fair by design (kids audience): no fake timers, nothing is taken away for leaving,
-- no purchase prompts.
--
-- Saved state lives in data.RewardState. The client gets computed views through
-- DataService snapshot fields: Tutorial, Daily, Playtime (see SnapshotFields).
--
-- Client remotes: ClaimDaily(), ClaimPlaytime(index), TutorialSkip(), RewardsUIReady().
-- Until a client fires RewardsUIReady, rewards are claimed automatically after
-- Config.Rewards.AutoClaimGraceSeconds and shown as toasts (works without any UI).
--
-- Public API (both "." and ":" calls work):
--   RewardService.SnapshotFields(player) -> { Tutorial, Daily, Playtime }
--   RewardService.GetTutorialStep(player) -> string?   -- current step id, nil when done
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local AnalyticsService = game:GetService("AnalyticsService")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local RewardService = {}

local R = Config.Rewards
local DAY = 86400
local TICK = 1
local SEE_INFLUENCER_RADIUS = 18
local GOLD = Color3.fromRGB(255, 200, 40)
local GREEN = Color3.fromRGB(80, 220, 120)
local CYAN = Color3.fromRGB(80, 220, 255)
-- The save holds the step NUMBER, so a new step list needs a new version and a map from the old numbers.
-- V1 (8 steps, until 2026-12-25) had no claim_rewards and ended with buy_ringlight instead of buy_hq.
local TUTORIAL_VERSION = 2
local STEP_FROM_V1 = { 1, 2, 3, 4, 5, 7, 8, 9 }

type Session = {
	JoinedAt: number,
	UIReady: boolean,
	LastPending: number,
	CratesAtBuy: number?, -- CratesOpened when the player last pressed BuyCrate
	BuyAt: number, -- os.clock() of that press
	LastCrates: number, -- CratesOpened at the last tick (value before a BuyCrate handled earlier by CrateService)
	Collected: boolean,
	ClaimBusy: boolean,
}

local sessions: { [Player]: Session } = {}
local uiReady: { [Player]: boolean } = {} -- the client can be faster than its save and plot (no session yet)

----------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------
local function norm(a: any, b: any): any
	if a == RewardService then
		return b
	end
	return a
end

local function isPlayer(p: any): boolean
	return typeof(p) == "Instance" and p:IsA("Player")
end

local function svc(name: string): any
	return Registry[name]
end

local function call(svcName: string, fnName: string, ...: any): (boolean, any)
	local s = svc(svcName)
	if type(s) ~= "table" or type(s[fnName]) ~= "function" then
		return false, nil
	end
	local ok, res = pcall(s[fnName], ...)
	if not ok then
		warn(string.format("[RewardService] %s.%s failed: %s", svcName, fnName, tostring(res)))
	end
	return ok, res
end

local function getData(player: Player): any
	local ok, data = call("DataService", "Get", player)
	return ok and data or nil
end

local function notify(player: Player, text: string, color: Color3?, duration: number?)
	if player.Parent == Players then
		Remotes.Event("Notify"):FireClient(player, text, color, duration)
	end
end

local function push(player: Player)
	local ds = svc("DataService")
	if ds and type(ds.QueuePush) == "function" then
		pcall(ds.QueuePush, player)
	else
		call("DataService", "Push", player)
	end
end

local function today(): number
	return math.floor(os.time() / DAY)
end

local function logFunnel(player: Player, step: number, name: string)
	pcall(function()
		AnalyticsService:LogOnboardingFunnelStepEvent(player, step, name)
	end)
end

local function logCustom(player: Player, name: string, value: number?)
	pcall(function()
		AnalyticsService:LogCustomEvent(player, name, value or 1)
	end)
end

local function state(data: any): any
	local s = data.RewardState
	if type(s) ~= "table" then
		s = {}
		data.RewardState = s
	end
	if type(s.DailyDay) ~= "number" then
		s.DailyDay = 0
	end
	if type(s.Streak) ~= "number" or s.Streak < 0 then
		s.Streak = 0
	end
	if type(s.PlayDay) ~= "number" then
		s.PlayDay = today()
	end
	if type(s.PlaySeconds) ~= "number" or s.PlaySeconds < 0 then
		s.PlaySeconds = 0
	end
	if type(s.PlayClaimed) ~= "table" then
		s.PlayClaimed = {}
	end
	if type(s.TutorialStep) ~= "number" then
		-- New save: start the tutorial unless the player is clearly past it.
		local earned = tonumber(data.TotalEarned) or 0
		s.TutorialStep = if earned >= R.VeteranEarned then #R.Tutorial + 1 else 1
	elseif s.TutorialVersion ~= TUTORIAL_VERSION then
		s.TutorialStep = STEP_FROM_V1[s.TutorialStep] or #R.Tutorial + 1 -- finished stays finished
	end
	s.TutorialVersion = TUTORIAL_VERSION
	if s.PlayDay ~= today() then
		s.PlayDay = today()
		s.PlaySeconds = 0
		s.PlayClaimed = {}
	end
	return s
end

----------------------------------------------------------------------
-- Rewards
----------------------------------------------------------------------
local function incomePerSecond(player: Player): number
	local ok, v = call("InfluencerService", "GetIncomePerSecond", player)
	if ok and type(v) == "number" and v == v and v < math.huge then
		return v
	end
	return 0
end

-- Cash amount of a reward def for this player (scaled to income).
local function cashAmount(player: Player, def: any, mult: number?): number
	if def.Amount then
		return math.floor(def.Amount)
	end
	local amount = math.max(def.Min or 0, incomePerSecond(player) * (def.Seconds or 0))
	return math.floor(amount * (mult or 1))
end

local function rewardText(player: Player, def: any, mult: number?): string
	if def.Kind == "Crate" then
		local crate = Config.Crates[def.CrateId]
		return crate and crate.Name or "Crate"
	end
	return "$" .. Config.FormatNumber(cashAmount(player, def, mult))
end

local function grant(player: Player, def: any, mult: number?): string
	local text = rewardText(player, def, mult)
	if def.Kind == "Crate" then
		call("CrateService", "OpenCrate", player, def.CrateId, true)
	else
		call("DataService", "AddCash", player, cashAmount(player, def, mult))
	end
	return text
end

local function rewardView(player: Player, def: any, mult: number?): any
	return { Text = rewardText(player, def, mult), Kind = def.Kind, CrateId = def.CrateId }
end

----------------------------------------------------------------------
-- Daily
----------------------------------------------------------------------
-- Streak the player would have after claiming today.
local function nextStreak(s: any): number
	local gap = today() - s.DailyDay
	if s.DailyDay == 0 or gap <= 0 then
		return if gap <= 0 then s.Streak else 1
	end
	local missed = gap - 1
	return math.max(0, s.Streak - missed) + 1
end

local function dailyCycleInfo(streak: number): (number, number)
	-- day index 1..7 and cycle number (0 based) for a given streak value
	local n = math.max(1, streak)
	return ((n - 1) % #R.Daily) + 1, math.floor((n - 1) / #R.Daily)
end

local function canClaimDaily(s: any): boolean
	return today() > s.DailyDay
end

local function claimDaily(player: Player, auto: boolean)
	local session = sessions[player]
	local data = getData(player)
	if not session or not data or session.ClaimBusy then
		return
	end
	local s = state(data)
	if not canClaimDaily(s) then
		return
	end
	session.ClaimBusy = true
	local streak = nextStreak(s)
	s.Streak = streak
	s.DailyDay = today()
	local idx, cycle = dailyCycleInfo(streak)
	local text = grant(player, R.Daily[idx], 1 + R.CycleCashBonus * cycle)
	session.ClaimBusy = false
	notify(player, string.format("%sDaily reward (day %d, streak %d): %s!", auto and "🎁 " or "", idx, streak, text), GOLD, 6)
	logCustom(player, "DailyClaim", streak)
	call("LevelService", "AddXP", player, Config.Levels.XP.DailyClaim, "daily")
	push(player)
end

local function dailyView(player: Player, s: any): any
	local canClaim = canClaimDaily(s)
	local streak = if canClaim then nextStreak(s) else s.Streak
	local idx, cycle = dailyCycleInfo(streak)
	local rewards = {}
	for i, def in R.Daily do
		rewards[i] = rewardView(player, def, 1 + R.CycleCashBonus * cycle)
	end
	return {
		Day = idx, -- day of the cycle that is claimable now (or was claimed today)
		Streak = s.Streak,
		CanClaim = canClaim,
		NextClaimAt = if canClaim then os.time() else (s.DailyDay + 1) * DAY,
		Rewards = rewards,
	}
end

----------------------------------------------------------------------
-- Playtime
----------------------------------------------------------------------
local function claimPlaytime(player: Player, index: any, auto: boolean)
	local session = sessions[player]
	local data = getData(player)
	if not session or not data or session.ClaimBusy then
		return
	end
	if type(index) ~= "number" or index ~= index then
		return
	end
	index = math.floor(index)
	local def = R.Playtime[index]
	if not def then
		return
	end
	local s = state(data)
	if s.PlayClaimed[tostring(index)] or s.PlaySeconds < def.Minutes * 60 then
		return
	end
	session.ClaimBusy = true
	s.PlayClaimed[tostring(index)] = true
	local text = grant(player, def)
	session.ClaimBusy = false
	notify(player, string.format("%sPlaytime gift (%d min): %s!", auto and "🎁 " or "", def.Minutes, text), CYAN, 5)
	logCustom(player, "PlaytimeClaim", def.Minutes)
	call("LevelService", "AddXP", player, Config.Levels.XP.PlaytimeClaim, "playtime")
	push(player)
end

local function playtimeView(player: Player, s: any): any
	local claimed = {}
	for k in s.PlayClaimed do
		local i = tonumber(k)
		if i then
			claimed[i] = true
		end
	end
	local rewards = {}
	for i, def in R.Playtime do
		local v = rewardView(player, def)
		v.Minutes = def.Minutes
		rewards[i] = v
	end
	return {
		-- Effective start so that ServerTime - JoinedAt = seconds played today.
		JoinedAt = os.time() - math.floor(s.PlaySeconds),
		Seconds = math.floor(s.PlaySeconds),
		Claimed = claimed,
		Rewards = rewards,
	}
end

----------------------------------------------------------------------
-- Tutorial
----------------------------------------------------------------------
local function plotOf(player: Player): Model?
	local ok, plot = call("PlotService", "GetPlot", player)
	if ok and typeof(plot) == "Instance" then
		return plot :: Model
	end
	return nil
end

local function rootPos(player: Player): Vector3?
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	return root and root.Position or nil
end

local function partPos(inst: Instance?): Vector3?
	if not inst then
		return nil
	end
	if inst:IsA("BasePart") then
		return inst.Position
	end
	if inst:IsA("Model") then
		return inst:GetPivot().Position
	end
	return nil
end

-- The base is built with buy circles ("BuyButton_<id>" models in the plot's Tycoon/Circles).
-- If that circle is not offered right now, point at the plot itself.
local function buttonPos(player: Player, buildingId: string): Vector3?
	local plot = plotOf(player)
	if not plot then
		return nil
	end
	return partPos(plot:FindFirstChild("BuyButton_" .. buildingId, true)) or partPos(plot)
end

local function nearestMapCrate(player: Player): Vector3?
	local folder = workspace:FindFirstChild("MapCrates")
	local from = rootPos(player)
	if not folder or not from then
		return nil
	end
	local bestAllowed, bestAllowedD = nil, math.huge
	local bestAny, bestAnyD = nil, math.huge
	for _, m in folder:GetChildren() do
		local p = partPos(m)
		if p then
			local d = (p - from).Magnitude
			if d < bestAnyD then
				bestAny, bestAnyD = p, d
			end
			local okZ, zone = call("MapService", "GetZoneAt", p)
			local allowed = true
			if okZ and type(zone) == "table" and type(zone.Id) == "string" then
				local okE, can = call("MapService", "CanEnter", player, zone.Id)
				if okE and can == false then
					allowed = false
				end
			end
			if allowed and d < bestAllowedD then
				bestAllowed, bestAllowedD = p, d
			end
		end
	end
	return bestAllowed or bestAny
end

local function dropZonePos(player: Player): Vector3?
	local ok, dz = call("PlotService", "GetCrateDropZone", player)
	if ok then
		if typeof(dz) == "Instance" then
			local p = partPos(dz)
			if p then
				return p
			end
		elseif typeof(dz) == "CFrame" then
			return dz.Position
		elseif typeof(dz) == "Vector3" then
			return dz
		end
	end
	local plot = plotOf(player)
	if not plot then
		return nil
	end
	return partPos(plot:FindFirstChild("CrateDropZone", true) or plot:FindFirstChild("Entrance", true) or plot:FindFirstChild("Collector", true))
end

local function unboxPadPos(player: Player): Vector3?
	local plot = plotOf(player)
	if plot then
		local unbox = plot:FindFirstChild("UnboxCrates")
		if unbox then
			local fallback: Vector3? = nil
			for _, m in unbox:GetChildren() do
				local p = partPos(m)
				if p then
					local pr = m:FindFirstChildWhichIsA("ProximityPrompt", true)
					if pr and pr.Enabled then
						return p
					end
					if not fallback then
						fallback = p
					end
				end
			end
			if fallback then
				return fallback
			end
		end
	end
	local ok, cfs = call("PlotService", "GetUnboxPadCFrames", player)
	if ok and type(cfs) == "table" and typeof(cfs[1]) == "CFrame" then
		return cfs[1].Position
	end
	return plot and partPos(plot:FindFirstChild("Collector", true)) or nil
end

local function ownInfluencerPos(player: Player): Vector3?
	local plot = plotOf(player)
	local folder = plot and plot:FindFirstChild("Influencers")
	if not folder then
		return nil
	end
	local m = folder:FindFirstChildWhichIsA("Model")
	return partPos(m)
end

local function owns(data: any, buildingId: string): boolean
	return type(data.Buildings) == "table" and data.Buildings[buildingId] == true
end

local function cratesOpened(data: any): number
	return type(data.Stats) == "table" and tonumber(data.Stats.CratesOpened) or 0
end

local function countInfluencers(data: any): number
	if type(data) ~= "table" or type(data.Influencers) ~= "table" then
		return 0
	end
	local n = 0
	for _, rec in data.Influencers do
		if type(rec) == "table" then
			n += 1
		end
	end
	return n
end

local function hasBaseOrDeliveredCrate(data: any): boolean
	if type(data) ~= "table" then
		return false
	end
	if type(data.BaseCrates) == "table" and next(data.BaseCrates) ~= nil then
		return true
	end
	if type(data.CrateStash) == "table" and #data.CrateStash > 0 then
		return true
	end
	if type(data.Stats) == "table" and (tonumber(data.Stats.CratesDelivered) or 0) > 0 then
		return true
	end
	return false
end

local function hasCarriedCrate(player: Player): boolean
	local ok, snap = call("CrateService", "GetCarrySnapshot", player)
	if ok and type(snap) == "table" and (tonumber(snap.Count) or 0) > 0 then
		return true
	end
	return (tonumber(player:GetAttribute("CrateCarryCount")) or 0) > 0
end

-- tutorial rewards still waiting in Missions
local function hasTutorialReward(data: any): boolean
	local pending = type(data.Missions) == "table" and data.Missions.Pending
	if type(pending) == "table" then
		for _, p in pending do
			if type(p) == "table" and p.Source == "Tutorial" then
				return true
			end
		end
	end
	return false
end

local function stepDone(stepId: string, player: Player, data: any, session: Session): boolean
	if stepId == "pickup_crate" then
		return hasCarriedCrate(player) or hasBaseOrDeliveredCrate(data) or countInfluencers(data) >= 1
	elseif stepId == "deliver_crate" then
		return hasBaseOrDeliveredCrate(data) or countInfluencers(data) >= 1
	elseif stepId == "open_base_crate" then
		return countInfluencers(data) >= 1
	elseif stepId == "collect_cash" then
		if session.Collected then
			return true
		end
		local ok, has = call("MonetizationService", "HasPass", player, "AutoCollect")
		return ok and has == true
	elseif stepId == "claim_rewards" then
		return not hasTutorialReward(data)
	elseif stepId == "buy_studio" then
		return owns(data, "studio_basic")
	elseif stepId == "ride_scooter" then
		local ok, v = call("VehicleService", "GetVehicle", player)
		if not ok or typeof(v) ~= "Instance" then
			return false
		end
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		return hum ~= nil and hum.SeatPart ~= nil and hum.SeatPart:IsDescendantOf(v)
	elseif stepId == "buy_gate_lock" then
		if not owns(data, "gate") then
			return false
		end
		local ok, locked = call("PlotService", "IsLocked", player)
		return ok and locked == true
	elseif stepId == "buy_hq" then
		return owns(data, "main")
	end
	return false
end

-- [id] = { done(player, data, session) -> boolean, target(player, data) -> Vector3?,
--          text(player, data) -> string? = other words than Config for the second half of a step }
local STEPS: { [string]: any } = {
	pickup_crate = {
		done = function(p, data, session)
			return stepDone("pickup_crate", p, data, session)
		end,
		target = nearestMapCrate,
	},
	deliver_crate = {
		done = function(p, data, session)
			return stepDone("deliver_crate", p, data, session)
		end,
		target = dropZonePos,
	},
	open_base_crate = {
		done = function(p, data, session)
			return stepDone("open_base_crate", p, data, session)
		end,
		target = unboxPadPos,
	},
	see_influencer = {
		done = function(p)
			local a, b = rootPos(p), ownInfluencerPos(p)
			return a ~= nil and b ~= nil and (a - b).Magnitude <= SEE_INFLUENCER_RADIUS
		end,
		target = ownInfluencerPos,
	},
	collect_cash = {
		done = function(p, data, session)
			return stepDone("collect_cash", p, data, session)
		end,
		target = function(p)
			local plot = plotOf(p)
			return plot and partPos(plot:FindFirstChild("Collector", true)) or nil
		end,
	},
	claim_rewards = {
		done = function(p, data, session)
			return stepDone("claim_rewards", p, data, session)
		end,
		target = function()
			return nil -- HUD Missions button
		end,
	},
	buy_studio = {
		done = function(p, data, session)
			return stepDone("buy_studio", p, data, session)
		end,
		target = function(p)
			return buttonPos(p, "studio_basic")
		end,
	},
	buy_crate = {
		done = function(_p, data, session)
			return session.CratesAtBuy ~= nil
				and cratesOpened(data) > session.CratesAtBuy
				and os.clock() - session.BuyAt < 5
		end,
		target = function()
			local ok, cf = call("MapService", "GetPlazaCFrame")
			return ok and typeof(cf) == "CFrame" and cf.Position or nil
		end,
	},
	buy_gate_lock = {
		done = function(p, data, session)
			return stepDone("buy_gate_lock", p, data, session)
		end,
		target = function(p, data)
			if owns(data, "gate") then
				return nil -- HUD lock button
			end
			return buttonPos(p, "gate")
		end,
		text = function(_p, data)
			return if owns(data, "gate") then "Now press Lock (L) to lock your base!" else nil
		end,
	},
	ride_scooter = {
		done = function(p, data, session)
			return stepDone("ride_scooter", p, data, session)
		end,
		target = function()
			return nil
		end,
	},
	buy_hq = {
		done = function(p, data, session)
			return stepDone("buy_hq", p, data, session)
		end,
		target = function(p)
			return buttonPos(p, "main")
		end,
	},
}

local function tutorialDone(s: any): boolean
	return s.TutorialStep > #R.Tutorial
end

local function tutorialView(player: Player, data: any, s: any): any
	if tutorialDone(s) then
		return nil
	end
	local def = R.Tutorial[s.TutorialStep]
	local shown = def
	if def.Id == "deliver_crate" and not hasCarriedCrate(player) and not hasBaseOrDeliveredCrate(data) then
		shown = R.Tutorial[1] -- the crate is gone: show the way to another one
	end
	local step = STEPS[shown.Id]
	local target, text = nil, nil
	if step then
		local ok, t = pcall(step.target, player, data)
		target = ok and typeof(t) == "Vector3" and t or nil
		text = step.text and step.text(player, data)
	end
	return {
		Id = shown.Id,
		Index = s.TutorialStep,
		Total = #R.Tutorial,
		Text = text or shown.Text,
		Reward = rewardText(player, def.Reward),
		Target = target,
	}
end

-- Toast with the goal, only for a client without the objective bar (the bar shows it all the time).
local function showStep(player: Player, s: any)
	local session = sessions[player]
	if tutorialDone(s) or (session and session.UIReady) then
		return
	end
	local def = R.Tutorial[s.TutorialStep]
	notify(player, string.format("🎯 Goal %d/%d: %s", s.TutorialStep, #R.Tutorial, def.Text), CYAN, 8)
end

local function checkTutorial(player: Player, data: any, session: Session)
	local s = state(data)
	local advanced = false
	-- Several steps can be already satisfied (e.g. after a rejoin): advance through them.
	for _ = 1, #R.Tutorial do
		if tutorialDone(s) then
			break
		end
		local def = R.Tutorial[s.TutorialStep]
		local step = STEPS[def.Id]
		local ok, done = true, true
		if step then
			ok, done = pcall(step.done, player, data, session)
		end
		if not ok or not done then
			break
		end
		-- reward waits in Missions (claimed by hand: no surprise crate opening mid-tutorial)
		local okP, queued = call("MissionService", "AddPending", player, "Tutorial: " .. def.Text, def.Reward, "Tutorial")
		if okP and queued then
			notify(player, string.format("✅ Well done! %s is waiting in Missions", rewardText(player, def.Reward)), GREEN, 4)
		else
			local text = grant(player, def.Reward)
			notify(player, string.format("✅ %s  +%s", def.Text, text), GREEN, 4)
		end
		call("LevelService", "AddXP", player, Config.Levels.XP.TutorialStep, "tutorial")
		s.TutorialStep += 1
		logFunnel(player, s.TutorialStep, def.Id) -- step 1 = "joined", tutorial step k = funnel step k+1
		advanced = true
	end
	if advanced then
		if tutorialDone(s) then
			if not session.UIReady then -- the objective bar has its own toast
				notify(player, "🎉 Tutorial complete! Keep opening crates and build your empire!", GOLD, 6)
			end
			logCustom(player, "TutorialComplete")
		else
			showStep(player, s)
		end
		push(player)
	end
end

----------------------------------------------------------------------
-- Public API
----------------------------------------------------------------------
function RewardService.SnapshotFields(...: any): any
	local player = norm(...)
	if not isPlayer(player) then
		return nil
	end
	local data = getData(player)
	if not data then
		return nil
	end
	local s = state(data)
	local out = {
		Tutorial = tutorialView(player, data, s),
		Daily = dailyView(player, s),
		Playtime = playtimeView(player, s),
		ObjectiveHidden = s.HideObjective == true,
	}
	-- Level / XP / Title (LevelService) ride along in the same snapshot hook.
	local ok, lv = call("LevelService", "SnapshotFields", player)
	if ok and type(lv) == "table" then
		for k, v in lv do
			out[k] = v
		end
	end
	return out
end

function RewardService.GetTutorialStep(...: any): string?
	local player = norm(...)
	local data = isPlayer(player) and getData(player)
	if not data then
		return nil
	end
	local s = state(data)
	return if tutorialDone(s) then nil else R.Tutorial[s.TutorialStep].Id
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------
local function onPlayerReady(player: Player)
	if sessions[player] then
		return
	end
	local session: Session = {
		JoinedAt = os.time(),
		UIReady = uiReady[player] == true,
		LastPending = 0,
		CratesAtBuy = nil,
		BuyAt = 0,
		LastCrates = 0,
		Collected = false,
		ClaimBusy = false,
	}
	sessions[player] = session
	local data = getData(player)
	if not data then
		return
	end
	session.LastCrates = cratesOpened(data)
	local s = state(data)
	if not tutorialDone(s) then
		if s.TutorialStep == 1 then
			logFunnel(player, 1, "joined")
		end
		task.delay(4, function()
			if sessions[player] == session then
				showStep(player, s)
			end
		end)
	end
	if canClaimDaily(s) then
		task.delay(6, function()
			if sessions[player] == session and not session.UIReady then
				notify(player, "🎁 Your daily reward is ready!", GOLD, 5)
			end
		end)
	end
	push(player)
end

function RewardService:Init()
	Remotes.Event("ClaimDaily").OnServerEvent:Connect(function(player)
		claimDaily(player, false)
	end)
	Remotes.Event("ClaimPlaytime").OnServerEvent:Connect(function(player, index)
		claimPlaytime(player, index, false)
	end)
	Remotes.Event("TutorialSkip").OnServerEvent:Connect(function(player)
		local data = getData(player)
		if not data then
			return
		end
		local s = state(data)
		if not tutorialDone(s) then
			logCustom(player, "TutorialSkip", s.TutorialStep)
			s.TutorialStep = #R.Tutorial + 1
		end
		-- the X hides the objective bar for good (tutorial and the "next goal" bar after it)
		s.HideObjective = true
		push(player)
	end)
	Remotes.Event("RewardsUIReady").OnServerEvent:Connect(function(player)
		uiReady[player] = true
		local session = sessions[player]
		if session then
			session.UIReady = true
		end
	end)
	-- Extra listener (read-only): remember crate count at the moment of a shop purchase.
	Remotes.Event("BuyCrate").OnServerEvent:Connect(function(player)
		local session = sessions[player]
		local data = getData(player)
		if session and data then
			-- CrateService's BuyCrate handler runs first and may already have counted this crate,
			-- so use the count from the last tick (before the click), not the current one.
			session.CratesAtBuy = math.min(session.LastCrates, cratesOpened(data))
			session.BuyAt = os.clock()
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		sessions[player] = nil
		uiReady[player] = nil
	end)
end

function RewardService:Start()
	local ps = svc("PlotService")
	if ps and type(ps.PlotAssigned) == "table" and type(ps.PlotAssigned.Connect) == "function" then
		ps.PlotAssigned:Connect(function(player)
			task.defer(onPlayerReady, player)
		end)
	end

	local lastTarget: { [Player]: Vector3? } = {}
	while true do
		task.wait(TICK)
		for _, player in Players:GetPlayers() do
			local data = getData(player)
			if data and not sessions[player] and plotOf(player) then
				onPlayerReady(player) -- joined before Start or PlotAssigned missed
			end
			local session = sessions[player]
			if data and session then
				local ok, err = pcall(function()
					local s = state(data)
					local before = s.PlaySeconds
					s.PlaySeconds += TICK

					-- Collect detection (works for pad and remote): Pending dropped sharply.
					local pending = tonumber(data.Pending) or 0
					if session.LastPending > 0 and pending < session.LastPending * 0.5 then
						session.Collected = true
					end
					session.LastPending = pending

					checkTutorial(player, data, session)
					session.LastCrates = cratesOpened(data)

					-- A playtime tier just became ready.
					local tierReady = false
					for i, def in R.Playtime do
						local need = def.Minutes * 60
						if before < need and s.PlaySeconds >= need and not s.PlayClaimed[tostring(i)] then
							tierReady = true
							if session.UIReady then
								notify(player, string.format("🎁 Playtime gift ready (%d min)!", def.Minutes), CYAN, 4)
							end
						end
					end
					if tierReady then
						push(player)
					end

					-- No rewards UI on this client: claim for the player.
					if not session.UIReady and os.time() - session.JoinedAt >= R.AutoClaimGraceSeconds then
						if canClaimDaily(s) then
							claimDaily(player, true)
						end
						for i, def in R.Playtime do
							if not s.PlayClaimed[tostring(i)] and s.PlaySeconds >= def.Minutes * 60 then
								claimPlaytime(player, i, true)
							end
						end
					end

					-- Moving tutorial targets (nearest crate etc.): refresh the snapshot when it moves.
					if not tutorialDone(s) then
						local view = tutorialView(player, data, s)
						local t = view and view.Target
						local prev = lastTarget[player]
						if (t == nil) ~= (prev == nil) or (t and prev and (t - prev).Magnitude > 4) then
							lastTarget[player] = t
							push(player)
						end
					end
				end)
				if not ok then
					warn("[RewardService] tick failed: " .. tostring(err))
				end
			end
		end
		for p in lastTarget do
			if p.Parent ~= Players then
				lastTarget[p] = nil
			end
		end
	end
end

return RewardService
