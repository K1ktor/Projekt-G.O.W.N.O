-- LevelService (Behawiorysta): player XP, levels and titles.
--   * XP sources (Config.Levels.XP): time online, every new influencer (by rarity, also steals),
--     every building bought (by price), steals, knocking out other players,
--     daily/playtime/tutorial rewards (RewardService calls AddXP).
--   * Level curve: Config.XPToNext(level). Titles: Config.TitleFor(level).
--   * Level up: cash scaled to income, a free crate every Config.Levels.CrateEvery levels,
--     sparkle burst, toast, server announce for new titles from AnnounceFrom.
--   * Every player has attributes Level (number), Title (string) and Rebirths (number) for other systems
--     (map zones gated by level, nametags). Overhead nametag "Lv 12 · Viral" on the character,
--     with the worn title above it (TitleService.Current; attribute WornTitle = its name).
--     leaderstats gets an IntValue "Level".
--
-- Saved: data.Level (number), data.XP (number, XP inside the current level).
-- Snapshot (via RewardService.SnapshotFields): Level, XP, XPToNext, Title, TitleColor.
--
-- Public API (both "." and ":" calls work):
--   LevelService.AddXP(player, amount, reason?)
--   LevelService.ResetFame(player)  -- rebirth: level 1, 0 Fame
--   LevelService.Refresh(player)    -- after data.Level / data.Rebirths changed directly
--   LevelService.GetLevel(player) -> number
--   LevelService.GetTitle(player) -> string
--   LevelService.SnapshotFields(player) -> { Level, XP, XPToNext, Title, TitleColor }
--   LevelService.LevelChanged : Signal(player, newLevel, oldLevel)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local AnalyticsService = game:GetService("AnalyticsService")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Signal = require(ReplicatedStorage.Shared.Signal)
local Titles = require(ReplicatedStorage.Shared.Titles)
local WorldText = require(ReplicatedStorage.Shared.WorldText)

local LevelService = {}
LevelService.LevelChanged = Signal.new()

local L = Config.Levels
local X = L.XP
local TICK = 1
local KILL_COOLDOWN = 60
local GOLD = Color3.fromRGB(255, 200, 40)
local CYAN = Color3.fromRGB(80, 220, 255)

type Tracker = {
	Influencers: { [string]: boolean },
	Seen: { [string]: boolean }, -- every uid that already gave XP this session (no steal ping-pong farming)
	Buildings: { [string]: boolean },
	Steals: number,
	OnlineAcc: number,
	KillLog: { [number]: number }, -- victim UserId -> os.clock()
}

local trackers: { [Player]: Tracker } = {}

----------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------
local function norm(a: any, b: any): any
	if a == LevelService then
		return b
	end
	return a
end

local function isPlayer(p: any): boolean
	return typeof(p) == "Instance" and p:IsA("Player")
end

local function call(svcName: string, fnName: string, ...: any): (boolean, any)
	local s = Registry[svcName]
	if type(s) ~= "table" or type(s[fnName]) ~= "function" then
		return false, nil
	end
	local ok, res = pcall(s[fnName], ...)
	if not ok then
		warn(string.format("[LevelService] %s.%s failed: %s", svcName, fnName, tostring(res)))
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
	local ds = Registry.DataService
	if ds and type(ds.QueuePush) == "function" then
		pcall(ds.QueuePush, player)
	end
end

local function sanitize(data: any)
	local lvl = tonumber(data.Level)
	if not lvl or lvl ~= lvl or lvl < 1 then
		lvl = 1
	end
	data.Level = math.clamp(math.floor(lvl), 1, L.MaxLevel)
	local xp = tonumber(data.XP)
	if not xp or xp ~= xp or xp < 0 or xp == math.huge then
		xp = 0
	end
	data.XP = math.floor(xp)
end

local function keys(t: any): { [string]: boolean }
	local out = {}
	if type(t) == "table" then
		for k in t do
			out[tostring(k)] = true
		end
	end
	return out
end

local function statNum(data: any, field: string): number
	return type(data.Stats) == "table" and tonumber(data.Stats[field]) or 0
end

----------------------------------------------------------------------
-- Nametag
----------------------------------------------------------------------
-- One tag for everything: the level at the bottom and, if one is worn, a title right above it (Shared/Titles).
-- Both lines are in pixels in the same gui, so they never run into each other far away.
local TAG_W, LEVEL_H = 260, 26

local function updateNametag(player: Player)
	local char = player.Character
	local head = char and char:FindFirstChild("Head")
	if not head then
		return
	end
	local level = player:GetAttribute("Level") or 1
	local title, color = Config.TitleFor(level)
	local bb = head:FindFirstChild("LevelTag") :: BillboardGui?
	if not bb then
		local nb = Instance.new("BillboardGui")
		nb.Name = "LevelTag"
		nb.StudsOffset = Vector3.new(0, 2.2, 0)
		nb.AlwaysOnTop = false
		nb.MaxDistance = 60
		WorldText.Label(nb, WorldText.Priority.Player)
		nb.LightInfluence = 0
		nb.Adornee = head
		local label = Instance.new("TextLabel")
		label.Name = "Text"
		label.BackgroundTransparency = 1
		label.AnchorPoint = Vector2.new(0.5, 1)
		label.Position = UDim2.fromScale(0.5, 1)
		label.Size = UDim2.new(1, -40, 0, LEVEL_H)
		label.Font = Enum.Font.FredokaOne
		label.TextScaled = true
		label.TextStrokeTransparency = 0.3
		label.Parent = nb
		nb.Parent = head
		bb = nb
	end
	local label = (bb :: BillboardGui):FindFirstChild("Text") :: TextLabel?
	if label then
		local rebirths = tonumber(player:GetAttribute("Rebirths")) or 0
		label.Text = (if rebirths > 0 then string.format("♻️%d · ", rebirths) else "") .. string.format("Lv %d · %s", level, title)
		label.TextColor3 = color
	end

	local _, look = call("TitleService", "Current", player)
	local line = (bb :: BillboardGui):FindFirstChild("Title") :: TextLabel?
	local height = if look then Titles.Tiers[look.Tier].Height else 0
	if look and not line then
		local l = Instance.new("TextLabel")
		l.Name = "Title"
		l.BackgroundTransparency = 1
		l.TextScaled = true
		l.Parent = bb
		line = l
	end
	if look and line then
		line.Size = UDim2.new(1, 0, 0, height)
		if line:GetAttribute("Shown") ~= look.Name then
			line:SetAttribute("Shown", look.Name)
			Titles.Dress(line, look)
		end
	elseif line then
		line:Destroy()
	end
	-- grows upwards, the level line stays where it was
	bb.Size = UDim2.fromOffset(TAG_W, LEVEL_H + height)
	bb.SizeOffset = Vector2.new(0, height / 2 / (LEVEL_H + height))
end

local function updateLeaderstat(player: Player, level: number)
	local folder = player:FindFirstChild("leaderstats")
	if not folder then
		return
	end
	local v = folder:FindFirstChild("Level") :: IntValue?
	if not v then
		local nv = Instance.new("IntValue")
		nv.Name = "Level"
		nv.Parent = folder
		v = nv
	end
	(v :: IntValue).Value = level
end

local function applyAttributes(player: Player, data: any)
	local title = Config.TitleFor(data.Level)
	player:SetAttribute("Rebirths", tonumber(data.Rebirths) or 0) -- before Level: gates read both
	player:SetAttribute("Level", data.Level)
	player:SetAttribute("Title", title)
	local _, look = call("TitleService", "Current", player)
	player:SetAttribute("WornTitle", if look then look.Name else nil)
	updateLeaderstat(player, data.Level)
	updateNametag(player)
end

----------------------------------------------------------------------
-- Level up
----------------------------------------------------------------------
local function crateFor(level: number): string
	local id = "basic"
	for _, pair in L.CrateByLevel do
		if level >= pair[1] then
			id = pair[2]
		end
	end
	return id
end

local function burst(player: Player)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	local att = Instance.new("Attachment")
	att.Parent = root
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	pe.Color = ColorSequence.new(GOLD, CYAN)
	pe.LightEmission = 1
	pe.Size = NumberSequence.new(0.6, 0)
	pe.Speed = NumberRange.new(12, 20)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Lifetime = NumberRange.new(0.6, 1.1)
	pe.Rate = 0
	pe.Parent = att
	pe:Emit(60)
	task.delay(2, function()
		att:Destroy()
	end)
end

local function onLevelUp(player: Player, oldLevel: number, newLevel: number)
	local oldTitle = Config.TitleFor(oldLevel)
	local newTitle, color = Config.TitleFor(newLevel)
	for lvl = oldLevel + 1, newLevel do
		local ok, ips = call("InfluencerService", "GetIncomePerSecond", player)
		local cash = math.floor(math.max(L.LevelUpCash.Min, ((ok and type(ips) == "number") and ips or 0) * L.LevelUpCash.Seconds))
		local crateId = if lvl % L.CrateEvery == 0 then crateFor(lvl) else nil
		local crate = crateId and Config.Crates[crateId]
		-- Rewards wait in Missions -> "Rewards to claim" (no surprise crate cutscene on level-up)
		local okC, queued = call("MissionService", "AddPending", player, string.format("Level %d reward", lvl), { Kind = "Cash", Amount = cash }, "Level")
		if okC and queued and crateId then
			call("MissionService", "AddPending", player, string.format("Level %d crate", lvl), { Kind = "Crate", CrateId = crateId }, "Level")
		end
		local text
		if okC and queued then
			text = string.format("⭐ LEVEL %d!  $%s%s waiting in Missions", lvl, Config.FormatNumber(cash), if crate then " + " .. crate.Name else "")
		else
			call("DataService", "AddCash", player, cash)
			text = string.format("⭐ LEVEL %d!  +$%s", lvl, Config.FormatNumber(cash))
			if crateId then
				call("CrateService", "OpenCrate", player, crateId, true)
				text ..= " + " .. (crate and crate.Name or "crate")
			end
		end
		notify(player, text, GOLD, 5)
		pcall(function()
			AnalyticsService:LogProgressionEvent(player, "Level", Enum.AnalyticsProgressionType.Complete, lvl)
		end)
	end
	if newTitle ~= oldTitle then
		notify(player, "🏷️ New title: " .. newTitle .. "!", color, 6)
		if newLevel >= L.AnnounceFrom then
			pcall(function()
				Remotes.Event("Announce"):FireAllClients(
					string.format("%s is now %s (Lv %d)!", player.DisplayName, newTitle, newLevel),
					color
				)
			end)
		end
	end
	burst(player)
	LevelService.LevelChanged:Fire(player, newLevel, oldLevel)
end

----------------------------------------------------------------------
-- Public API
----------------------------------------------------------------------
function LevelService.AddXP(...: any)
	local args = { ... }
	if args[1] == LevelService then
		table.remove(args, 1)
	end
	local player, amount = args[1], args[2]
	if not isPlayer(player) or type(amount) ~= "number" or amount ~= amount or amount <= 0 then
		return
	end
	local data = getData(player)
	if not data then
		return
	end
	sanitize(data)
	if data.Level >= L.MaxLevel then
		return
	end
	local oldLevel = data.Level
	data.XP += math.floor(amount + 0.5)
	while data.Level < L.MaxLevel and data.XP >= Config.XPToNext(data.Level) do
		data.XP -= Config.XPToNext(data.Level)
		data.Level += 1
	end
	if data.Level >= L.MaxLevel then
		data.XP = 0
	end
	if data.Level ~= oldLevel then
		applyAttributes(player, data)
		onLevelUp(player, oldLevel, data.Level)
	end
	push(player)
end

function LevelService.Refresh(...: any)
	local player = norm(...)
	local data = isPlayer(player) and getData(player)
	if data then
		sanitize(data)
		applyAttributes(player, data)
	end
end

function LevelService.ResetFame(...: any)
	local player = norm(...)
	local data = isPlayer(player) and getData(player)
	if data then
		data.Level, data.XP = 1, 0
		LevelService.Refresh(player)
	end
end

function LevelService.GetLevel(...: any): number
	local player = norm(...)
	local data = isPlayer(player) and getData(player)
	if not data then
		return 1
	end
	sanitize(data)
	return data.Level
end

function LevelService.GetTitle(...: any): string
	return (Config.TitleFor(LevelService.GetLevel(...)))
end

function LevelService.SnapshotFields(...: any): any
	local player = norm(...)
	local data = isPlayer(player) and getData(player)
	if not data then
		return nil
	end
	sanitize(data)
	local title, color = Config.TitleFor(data.Level)
	return {
		Level = data.Level,
		XP = data.XP,
		XPToNext = if data.Level >= L.MaxLevel then 0 else Config.XPToNext(data.Level),
		Title = title,
		TitleColor = color,
	}
end

----------------------------------------------------------------------
-- XP from game state (polled, so no other service needs changes)
----------------------------------------------------------------------
local function startTracking(player: Player, data: any)
	sanitize(data)
	trackers[player] = {
		Influencers = keys(data.Influencers),
		Seen = keys(data.Influencers),
		Buildings = keys(data.Buildings),
		Steals = statNum(data, "Steals"),
		OnlineAcc = 0,
		KillLog = {},
	}
	applyAttributes(player, data)
end

local function tickPlayer(player: Player, data: any, t: Tracker)
	local xp = 0

	t.OnlineAcc += TICK
	if t.OnlineAcc >= 10 then
		t.OnlineAcc -= 10
		xp += X.OnlinePer10s
	end

	-- new influencers (crates, steals, rewards)
	local now = keys(data.Influencers)
	for uid in now do
		if not t.Influencers[uid] and not t.Seen[uid] then
			t.Seen[uid] = true
			local rec = data.Influencers[uid]
			local inf = type(rec) == "table" and Config.Influencers[rec.Id]
			xp += inf and (X.NewInfluencerByRarity[inf.Rarity] or 0) or 0
		end
	end
	t.Influencers = now

	-- new buildings
	local b = keys(data.Buildings)
	for id in b do
		if not t.Buildings[id] then
			local def = Config.Buildings[id]
			if def and def.Price > 0 then
				xp += math.floor(X.BuildingPerLog * math.log10(def.Price) ^ 2)
			end
		end
	end
	t.Buildings = b

	local steals = statNum(data, "Steals")
	if steals > t.Steals then
		xp += (steals - t.Steals) * X.Steal
	end
	t.Steals = steals

	if xp > 0 then
		LevelService.AddXP(player, xp)
	end
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------
function LevelService:Init()
	Players.PlayerRemoving:Connect(function(player)
		trackers[player] = nil
	end)
	local function hookCharacter(player: Player)
		player.CharacterAdded:Connect(function(char)
			char:WaitForChild("Head", 10)
			task.wait(0.2)
			if player:GetAttribute("Level") then
				updateNametag(player)
			end
		end)
	end
	for _, p in Players:GetPlayers() do
		hookCharacter(p)
	end
	Players.PlayerAdded:Connect(hookCharacter)
end

function LevelService:Start()
	local combat = Registry.CombatService
	if combat and type(combat.PlayerKilled) == "table" then
		combat.PlayerKilled:Connect(function(victim: Player, killer: Player?)
			if not isPlayer(killer) or killer == victim or not isPlayer(victim) then
				return
			end
			local t = trackers[killer :: Player]
			if not t then
				return
			end
			local last = t.KillLog[victim.UserId]
			if last and os.clock() - last < KILL_COOLDOWN then
				return
			end
			t.KillLog[victim.UserId] = os.clock()
			LevelService.AddXP(killer, X.Kill)
		end)
	end

	while true do
		task.wait(TICK)
		for _, player in Players:GetPlayers() do
			local data = getData(player)
			if data then
				local t = trackers[player]
				if not t then
					startTracking(player, data)
				else
					local ok, err = pcall(tickPlayer, player, data, t)
					if not ok then
						warn("[LevelService] tick failed: " .. tostring(err))
					end
				end
			end
		end
	end
end

return LevelService
