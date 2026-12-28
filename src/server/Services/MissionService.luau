-- MissionService: misje dzienne + łańcuch "Story" z nagrodami (Config.Missions, UI/Missions).
--   * Postęp = przyrost statystyki od przydzielenia misji. Co Tick s serwer czyta liczniki gracza
--     (Stats, TotalEarned, Base, Discovered + własne PlayMinutes / DriveMeters) i dodaje dodatnie
--     przyrosty do aktywnych misji. Spadek licznika (np. rebirth) niczego nie odbiera.
--   * Dzienne: DailyCount losowych misji z DailyPool na dzień UTC (deterministycznie per gracz/dzień)
--     + DailyBonus za komplet. Niezebrane, ukończone nagrody przechodzą przy zmianie dnia do Pending.
--   * Pending: nagrody do ręcznego odebrania (samouczek, wczorajsze misje). Nic nie otwiera się samo.
--   * Story: jedna misja naraz; po odebraniu następna. Po końcu listy pętla od RepeatFrom z rosnącymi celami.
--   * Stamp card (M.StampCard): every finished daily mission = 1 stamp, a new card starts with some for free, it never
--     expires. s.Card = { Stamps, Target, Reward, RewardText }. Stamps above Target go to the next card.
--   * Kwoty i skrzynki ustalane przy przydzieleniu (UI pokazuje konkretną nagrodę).
--   * Zapis w data.Missions (DataService, trafia też do snapshotu).
--
-- Remote: ClaimMission(kind: "Daily"|"DailyBonus"|"Story"|"Pending"|"Card"|"All", index: number?)
--   "All" = Claim All: everything finished at once, crates open without cutscenes, one summary toast.
-- API: MissionService.AddPending(player, text, rewardDef, source?) -> boolean
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local M = Config.Missions
local DAY = 86400
local GREEN = Color3.fromRGB(80, 235, 120)
local GOLD = Color3.fromRGB(255, 214, 40)

local MissionService = {}

local lastPos: { [Player]: Vector3 } = {}
local playAcc: { [Player]: number } = {}
local claimBusy: { [Player]: boolean } = {}
local lastPush: { [Player]: number } = {}
local PROGRESS_PUSH_EVERY = 4

local STATS = { "CratesOpened", "CratesDelivered", "Steals", "TowerWins", "Earned", "BaseUpgrades", "Discovered", "PlayMinutes", "DriveMeters" }

----------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------
local function isFinite(n: any): boolean
	return type(n) == "number" and n == n and n > -math.huge and n < math.huge
end

local function call(svcName: string, fnName: string, ...: any): (boolean, any)
	local s = Registry[svcName]
	if type(s) ~= "table" or type(s[fnName]) ~= "function" then
		return false, nil
	end
	local ok, res = pcall(s[fnName], ...)
	if not ok then
		warn(string.format("[MissionService] %s.%s failed: %s", svcName, fnName, tostring(res)))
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
	call("DataService", "QueuePush", player)
end

local function today(): number
	return math.floor(os.time() / DAY)
end

local function incomePerSecond(player: Player): number
	local ok, v = call("InfluencerService", "GetIncomePerSecond", player)
	return if ok and isFinite(v) and v > 0 then v else 0
end

-- 2 significant digits: 12_345 -> 12_000 (nice numbers in mission text)
local function niceRound(n: number): number
	if n < 100 then
		return math.max(1, math.floor(n + 0.5))
	end
	local mag = 10 ^ (math.floor(math.log10(n)) - 1)
	return math.floor(n / mag + 0.5) * mag
end

local function countKeys(t: any): number
	if type(t) ~= "table" then
		return 0
	end
	local n = 0
	for _ in t do
		n += 1
	end
	return n
end

----------------------------------------------------------------------
-- Stats
----------------------------------------------------------------------
local function state(data: any): any
	local s = data.Missions
	if type(s) ~= "table" then
		s = {}
		data.Missions = s
	end
	if type(s.Last) ~= "table" then
		s.Last = {}
	end
	if not isFinite(s.PlayMinutes) or s.PlayMinutes < 0 then
		s.PlayMinutes = 0
	end
	if not isFinite(s.DriveMeters) or s.DriveMeters < 0 then
		s.DriveMeters = 0
	end
	if type(s.Daily) ~= "table" then
		s.Daily = {}
	end
	if type(s.DailyDay) ~= "number" then
		s.DailyDay = -1
	end
	if not isFinite(s.StoryIndex) or s.StoryIndex < 1 then
		s.StoryIndex = 1
	end
	if not isFinite(s.StoryLoop) or s.StoryLoop < 0 then
		s.StoryLoop = 0
	end
	return s
end

local function statValue(data: any, s: any, stat: string): number
	local st = if type(data.Stats) == "table" then data.Stats else {}
	local v
	if stat == "Earned" then
		v = data.TotalEarned
	elseif stat == "BaseUpgrades" then
		v = 0
		if type(data.Base) == "table" then
			for _, lvl in data.Base do
				if isFinite(lvl) and lvl > 0 then
					v += lvl
				end
			end
		end
	elseif stat == "Discovered" then
		v = countKeys(data.Discovered)
	elseif stat == "PlayMinutes" then
		v = math.floor(s.PlayMinutes)
	elseif stat == "DriveMeters" then
		v = math.floor(s.DriveMeters)
	else
		v = st[stat]
	end
	return if isFinite(v) then v else 0
end

----------------------------------------------------------------------
-- Rewards
----------------------------------------------------------------------
local function crateRank(id: string?): number
	local c = id and Config.Crates[id]
	return c and (c.Order or 0) or 0
end

-- best normal crate the player could buy with `budget` cash (no Robux / locked crates), at least `floor`
local function pickCrate(data: any, budget: number, floor: string?): string
	local rebirths = tonumber(data.Rebirths) or 0
	local best, bestOrder = floor or "basic", crateRank(floor or "basic")
	for _, c in Config.CrateList do
		if not c.RobuxProduct and (c.Price or 0) > 0 and (c.RequiresRebirths or 0) <= rebirths
			and c.Price <= budget and (c.Order or 0) > bestOrder then
			best, bestOrder = c.Id, c.Order or 0
		end
	end
	return best
end

-- Concrete reward for a reward def: { Kind = "Cash", Amount } or { Kind = "Crate", CrateId }
local function makeReward(player: Player, data: any, def: any, mult: number?): any
	local ips = incomePerSecond(player)
	if type(def) ~= "table" then
		return { Kind = "Cash", Amount = 100 }
	end
	if def.Kind == "Crate" then
		if def.CrateId and Config.Crates[def.CrateId] then
			return { Kind = "Crate", CrateId = def.CrateId }
		end
		return { Kind = "Crate", CrateId = pickCrate(data, ips * (def.Seconds or 0), def.Floor) }
	end
	local amount = def.Amount or math.max(def.Min or 0, ips * (def.Seconds or 0))
	return { Kind = "Cash", Amount = niceRound(amount * (mult or 1)) }
end

local function rewardText(r: any): string
	if type(r) ~= "table" then
		return "?"
	end
	if r.Kind == "Crate" then
		local c = Config.Crates[r.CrateId]
		return c and c.Name or "Crate"
	end
	return "$" .. Config.FormatNumber(tonumber(r.Amount) or 0)
end

-- quiet = crate opens without a cutscene (Claim All); the 2nd return is the pulled influencer record.
-- noXP = no claim XP (level-up rewards: claiming them must not chain into more level-ups)
local function grant(player: Player, r: any, quiet: boolean?, noXP: boolean?): (string, any?)
	if r.Kind == "Crate" and Config.Crates[r.CrateId] then
		local ok, res = call("CrateService", if quiet then "OpenCrateQuiet" else "OpenCrate", player, r.CrateId, true)
		if ok and res ~= nil and quiet then
			if not noXP then
				call("LevelService", "AddXP", player, M.ClaimXP or 0)
			end
			return rewardText(r), res
		end
		if not ok or res == nil then
			-- couldn't open (e.g. no free slot): pay the crate's price instead, never lose a reward
			local price = Config.Crates[r.CrateId].Price or 0
			call("DataService", "AddCash", player, math.max(price, 100))
			return "$" .. Config.FormatNumber(math.max(price, 100)) .. " (crate value)"
		end
	else
		call("DataService", "AddCash", player, tonumber(r.Amount) or 0)
	end
	if not noXP then
		call("LevelService", "AddXP", player, M.ClaimXP or 0)
	end
	return rewardText(r)
end

----------------------------------------------------------------------
-- Mission instances
----------------------------------------------------------------------
local function makeTarget(player: Player, target: any, mult: number): number
	if type(target) == "table" then
		return niceRound(math.max(target.Min or 1, incomePerSecond(player) * (target.Seconds or 0)) * mult)
	end
	local n = tonumber(target) or 1
	return if mult ~= 1 then niceRound(n * mult) else math.max(1, math.floor(n))
end

local function instance(player: Player, data: any, def: any, mult: number?, rewardMult: number?): any
	local target = makeTarget(player, def.Target, mult or 1)
	local reward = makeReward(player, data, def.Reward, rewardMult)
	return {
		Id = def.Id,
		Stat = def.Stat,
		Text = string.format(def.Text, Config.FormatNumber(target)),
		Target = target,
		Progress = 0,
		Reward = reward,
		RewardText = rewardText(reward),
		Done = false,
		Claimed = false,
	}
end

local function rollDaily(player: Player, data: any, s: any)
	local level = tonumber(data.Level) or 1
	local pool = {}
	for _, def in M.DailyPool do
		if Config.FameUnlocked(level, data.Rebirths, def.MinLevel or 0) then
			table.insert(pool, def)
		end
	end
	local rng = Random.new(player.UserId * 7919 + today())
	local list = {}
	local usedStat = {}
	-- prefer different stats, fall back to anything left
	for pass = 1, 2 do
		local i = 1
		local shuffled = table.clone(pool)
		for k = #shuffled, 2, -1 do
			local j = rng:NextInteger(1, k)
			shuffled[k], shuffled[j] = shuffled[j], shuffled[k]
		end
		while #list < M.DailyCount and i <= #shuffled do
			local def = shuffled[i]
			local taken = false
			for _, m in list do
				if m.Id == def.Id then
					taken = true
				end
			end
			if not taken and (pass == 2 or not usedStat[def.Stat]) then
				usedStat[def.Stat] = true
				table.insert(list, instance(player, data, def))
			end
			i += 1
		end
	end
	s.Daily = list
	s.DailyDay = today()
	local bonus = makeReward(player, data, M.DailyBonus)
	s.Bonus = { Reward = bonus, RewardText = rewardText(bonus), Claimed = false }
end

-- A saved daily mission can count a stat the game no longer has (a removed feature): it could never be
-- finished and would block the daily bonus, so it is swapped for another one. Finished ones stay claimable.
local function replaceRetired(player: Player, data: any, s: any): boolean
	local level = tonumber(data.Level) or 1
	local changed = false
	for i, m in s.Daily do
		if m.Done or table.find(STATS, m.Stat) then
			continue
		end
		for _, def in M.DailyPool do
			local used = false
			for _, other in s.Daily do
				used = used or other.Stat == def.Stat
			end
			if not used and Config.FameUnlocked(level, data.Rebirths, def.MinLevel or 0) then
				s.Daily[i] = instance(player, data, def)
				changed = true
				break
			end
		end
	end
	return changed
end

local function storyDef(s: any): (any, number)
	local def = M.Story[s.StoryIndex]
	if not def then
		s.StoryIndex = math.clamp(M.RepeatFrom or 1, 1, #M.Story)
		s.StoryLoop += 1
		def = M.Story[s.StoryIndex]
	end
	return def, 1 + (M.LoopGrowth or 0) * s.StoryLoop
end

local function assignStory(player: Player, data: any, s: any)
	local def, mult = storyDef(s)
	s.Story = instance(player, data, def, mult, mult)
	s.Story.Step = s.StoryIndex + s.StoryLoop * #M.Story
end

local function allDailyDone(s: any): boolean
	if #s.Daily == 0 then
		return false
	end
	for _, m in s.Daily do
		if not m.Done then
			return false
		end
	end
	return true
end

-- New UTC day: finished-but-unclaimed rewards move to the Pending list (nothing is lost, nothing is
-- auto-opened: the player claims them in Missions), then new missions are rolled.
local function addPending(s: any, text: string, reward: any, source: string)
	if type(s.Pending) ~= "table" then
		s.Pending = {}
	end
	table.insert(s.Pending, { Text = text, Reward = reward, RewardText = rewardText(reward), Source = source })
end

----------------------------------------------------------------------
-- Stamp card
----------------------------------------------------------------------
local function newCard(player: Player, data: any, s: any, extra: number)
	local reward = makeReward(player, data, M.StampCard.Reward)
	s.Card = { Stamps = M.StampCard.Free + extra, Target = M.StampCard.Target, Reward = reward, RewardText = rewardText(reward) }
end

local function cardFull(s: any): boolean
	return type(s.Card) == "table" and s.Card.Stamps >= s.Card.Target
end

-- A missing or broken card is replaced. A new day may bring a better crate (the income grew), never a worse one.
local function checkCard(player: Player, data: any, s: any, newDay: boolean): boolean
	local card = s.Card
	if type(card) ~= "table" or not isFinite(card.Stamps) or not isFinite(card.Target) or type(card.Reward) ~= "table" then
		newCard(player, data, s, 0)
		return true
	end
	if newDay and not cardFull(s) then
		local reward = makeReward(player, data, M.StampCard.Reward)
		if crateRank(reward.CrateId) > crateRank(card.Reward.CrateId) then
			card.Reward, card.RewardText = reward, rewardText(reward)
			return true
		end
	end
	return false
end

-- the prize of a full card; the next card starts at once
local function takeCard(player: Player, data: any, s: any): any
	local card = s.Card
	newCard(player, data, s, card.Stamps - card.Target)
	return card.Reward
end

local function checkDay(player: Player, data: any, s: any)
	if s.DailyDay == today() and #s.Daily > 0 then
		return
	end
	local moved = 0
	for _, m in s.Daily do
		if m.Done and not m.Claimed and type(m.Reward) == "table" then
			m.Claimed = true
			addPending(s, "Yesterday: " .. tostring(m.Text), m.Reward, "Daily")
			moved += 1
		end
	end
	if type(s.Bonus) == "table" and not s.Bonus.Claimed and allDailyDone(s) and type(s.Bonus.Reward) == "table" then
		s.Bonus.Claimed = true
		addPending(s, "Yesterday: all daily missions", s.Bonus.Reward, "Daily")
		moved += 1
	end
	if moved > 0 then
		notify(player, "📋 Yesterday's mission rewards are waiting in Missions!", GOLD, 6)
	end
	rollDaily(player, data, s)
end

----------------------------------------------------------------------
-- Tick
----------------------------------------------------------------------
local function trackDrive(player: Player, s: any)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local seat = hum and hum.SeatPart
	local model = seat and seat:FindFirstAncestorWhichIsA("Model")
	while model and model:GetAttribute("VehicleId") == nil do
		model = model.Parent and model.Parent:FindFirstAncestorWhichIsA("Model")
	end
	if not (seat and model) then
		lastPos[player] = nil
		return
	end
	local pos = seat.Position
	local prev = lastPos[player]
	lastPos[player] = pos
	if prev then
		local d = (pos - prev).Magnitude
		if d <= (M.MaxStudsPerTick or 250) then
			s.DriveMeters += d * (M.MetersPerStud or 0.28)
		end
	end
end

local function tickPlayer(player: Player)
	local data = getData(player)
	if not data then
		return
	end
	local s = state(data)
	local changed = false

	playAcc[player] = (playAcc[player] or 0) + M.Tick
	if playAcc[player] >= 60 then
		playAcc[player] -= 60
		s.PlayMinutes += 1
	end
	trackDrive(player, s)

	local before = s.DailyDay
	checkDay(player, data, s)
	if s.DailyDay ~= before then
		changed = true
	end
	if checkCard(player, data, s, changed) then
		changed = true
	end
	if replaceRetired(player, data, s) then
		changed = true
	end
	if type(s.Story) ~= "table" or type(s.Story.Target) ~= "number" then
		assignStory(player, data, s)
		changed = true
	end

	-- positive increments of every tracked stat since the last tick (Last is kept fresh for all stats,
	-- so a mission assigned later starts from zero)
	local deltas = {}
	for _, stat in STATS do
		local v = statValue(data, s, stat)
		local last = s.Last[stat]
		deltas[stat] = if isFinite(last) and v > last then v - last else 0
		s.Last[stat] = v
	end
	local active = table.clone(s.Daily)
	table.insert(active, s.Story)
	local progressed = false
	local finished = {}
	local indexFull = s.Last.Discovered >= #Config.InfluencerList
	for _, m in active do
		local d = deltas[m.Stat] or 0
		if m.Stat == "Discovered" and indexFull then
			d = m.Target -- nobody left to discover: the mission would block the story and the daily bonus forever
		end
		if not m.Done and d > 0 then
			m.Progress = math.min(m.Target, (tonumber(m.Progress) or 0) + d)
			progressed = true
			if m.Progress >= m.Target then
				m.Done = true
				table.insert(finished, m)
			end
		end
	end
	for _, m in finished do
		local stamp = ""
		if table.find(s.Daily, m) then
			s.Card.Stamps += 1
			stamp = if s.Card.Stamps == s.Card.Target then " STAMP CARD FULL!"
				elseif s.Card.Stamps < s.Card.Target then string.format(" Stamp %d/%d", s.Card.Stamps, s.Card.Target)
				else ""
		end
		notify(player, "✅ Mission complete: " .. m.Text .. "! 🎁 " .. m.RewardText .. stamp, GREEN, 6)
	end
	if #finished > 0 and allDailyDone(s) and s.Bonus and not s.Bonus.Claimed then
		notify(player, "🎉 All daily missions done! Bonus " .. s.Bonus.RewardText .. " is waiting in Missions", GOLD, 7)
	end
	-- progress bars refresh at most every ProgressPushEvery s (driving moves them every tick)
	local now = os.clock()
	if changed or #finished > 0 or (progressed and now - (lastPush[player] or 0) >= PROGRESS_PUSH_EVERY) then
		lastPush[player] = now
		push(player)
	end
end

----------------------------------------------------------------------
-- Claim
----------------------------------------------------------------------
local function claim(player: Player, kind: any, index: any)
	if claimBusy[player] then
		return
	end
	local data = getData(player)
	if not data then
		return
	end
	local s = state(data)
	local m
	if kind == "Pending" then
		local list = if type(s.Pending) == "table" then s.Pending else {}
		local i = if type(index) == "number" and index == index then math.floor(index) else 0
		local p = list[i]
		if type(p) ~= "table" or type(p.Reward) ~= "table" then
			return
		end
		claimBusy[player] = true
		table.remove(list, i) -- remove first: a failing grant can't be claimed twice
		local ok, text = pcall(grant, player, p.Reward, false, p.Source == "Level")
		notify(player, "📋 Reward claimed: " .. (if ok then text else tostring(p.RewardText)) .. "!", GREEN, 5)
		if p.Source == "Daily" then
			call("BattlePassService", "MissionClaimed", player, "Daily")
		end
		claimBusy[player] = nil
		push(player)
		return
	elseif kind == "Card" then
		if cardFull(s) then
			claimBusy[player] = true
			local reward = takeCard(player, data, s) -- a new card first: a failing grant can't be claimed twice
			local ok, text = pcall(grant, player, reward)
			notify(player, "🎉 Stamp card reward: " .. (if ok then text else rewardText(reward)) .. "!", GOLD, 6)
			claimBusy[player] = nil
			push(player)
		end
		return
	elseif kind == "Daily" and type(index) == "number" and index == index then
		m = s.Daily[math.floor(index)]
	elseif kind == "Story" then
		m = s.Story
	elseif kind == "DailyBonus" then
		if type(s.Bonus) == "table" and not s.Bonus.Claimed and allDailyDone(s) then
			claimBusy[player] = true
			s.Bonus.Claimed = true
			local text = grant(player, s.Bonus.Reward)
			notify(player, "🎉 Daily bonus claimed: " .. text .. "!", GOLD, 6)
			call("BattlePassService", "MissionClaimed", player, "DailyBonus")
			claimBusy[player] = nil
			push(player)
		end
		return
	end
	if type(m) ~= "table" or not m.Done or m.Claimed then
		return
	end
	claimBusy[player] = true
	m.Claimed = true
	local ok, text = pcall(grant, player, m.Reward)
	notify(player, "📋 Mission reward: " .. (if ok then text else m.RewardText) .. "!", GREEN, 5)
	call("BattlePassService", "MissionClaimed", player, kind)
	if kind == "Story" then
		s.StoryIndex += 1
		assignStory(player, data, s)
	end
	claimBusy[player] = nil
	push(player)
end

-- Claim All: every finished, unclaimed reward at once. Cash is summed, crates open quietly (no chain of
-- cutscenes) and one summary toast lists what came out.
local function claimAll(player: Player)
	if claimBusy[player] then
		return
	end
	local data = getData(player)
	if not data then
		return
	end
	local s = state(data)
	-- collect + mark claimed first, so nothing can be claimed twice
	local items = {} -- { Reward, NoXP, Pass (BattlePass kind) }
	if type(s.Pending) == "table" then
		for _, p in s.Pending do
			if type(p) == "table" and type(p.Reward) == "table" then
				table.insert(items, { Reward = p.Reward, NoXP = p.Source == "Level", Pass = if p.Source == "Daily" then "Daily" else nil })
			end
		end
		s.Pending = {}
	end
	for _, m in s.Daily do
		if m.Done and not m.Claimed and type(m.Reward) == "table" then
			m.Claimed = true
			table.insert(items, { Reward = m.Reward, Pass = "Daily" })
		end
	end
	if type(s.Bonus) == "table" and not s.Bonus.Claimed and allDailyDone(s) and type(s.Bonus.Reward) == "table" then
		s.Bonus.Claimed = true
		table.insert(items, { Reward = s.Bonus.Reward, Pass = "DailyBonus" })
	end
	local storyDone = type(s.Story) == "table" and s.Story.Done and not s.Story.Claimed and type(s.Story.Reward) == "table"
	if storyDone then
		s.Story.Claimed = true
		table.insert(items, { Reward = s.Story.Reward, Pass = "Story" })
	end
	if cardFull(s) then
		table.insert(items, { Reward = takeCard(player, data, s) })
	end
	if #items == 0 then
		return
	end
	claimBusy[player] = true

	local cash, crates, pulls = 0, 0, {}
	local bestColor, bestOrder = GREEN, -1
	for _, it in items do
		local r = it.Reward
		if r.Kind == "Crate" then
			local ok, text, record = pcall(grant, player, r, true, it.NoXP)
			crates += 1
			if ok and type(record) == "table" then
				local inf = Config.Influencers[record.Id]
				local rarity = inf and Config.Rarities[inf.Rarity]
				local mut = if record.Mutation and record.Mutation ~= "Normal" then record.Mutation .. " " else ""
				table.insert(pulls, string.format("%s%s%s", if rarity then rarity.Name .. " " else "", mut, inf and inf.Name or tostring(record.Id)))
				if rarity and (rarity.Order or 0) > bestOrder then
					bestOrder, bestColor = rarity.Order or 0, rarity.Color
				end
			elseif ok then
				table.insert(pulls, tostring(text))
			end
		else
			local amount = tonumber(r.Amount) or 0
			cash += amount
			call("DataService", "AddCash", player, amount)
			if not it.NoXP then
				call("LevelService", "AddXP", player, M.ClaimXP or 0)
			end
		end
		if it.Pass then
			call("BattlePassService", "MissionClaimed", player, it.Pass)
		end
	end
	if storyDone then
		s.StoryIndex += 1
		assignStory(player, data, s)
	end

	local parts = {}
	if cash > 0 then
		table.insert(parts, "+$" .. Config.FormatNumber(cash))
	end
	if crates > 0 then
		local shown = {}
		for i = 1, math.min(#pulls, 4) do
			shown[i] = pulls[i]
		end
		local more = if #pulls > 4 then string.format(" +%d more", #pulls - 4) else ""
		table.insert(parts, string.format("%d crate%s: %s%s", crates, if crates == 1 then "" else "s", table.concat(shown, ", "), more))
	end
	notify(player, string.format("📋 Claimed %d rewards! %s", #items, table.concat(parts, " · ")), bestColor, 7)
	claimBusy[player] = nil
	push(player)
end

----------------------------------------------------------------------
-- API
----------------------------------------------------------------------
-- Current value of every tracked stat (same numbers the missions use): { [stat] = number }, nil = data not loaded.
function MissionService.GetStats(...: any): { [string]: number }?
	local args = { ... }
	if args[1] == MissionService then
		table.remove(args, 1)
	end
	local data = getData(args[1])
	if not data then
		return nil
	end
	local s = state(data)
	local out = {}
	for _, stat in STATS do
		out[stat] = statValue(data, s, stat)
	end
	return out
end

-- Queue a reward the player claims later in the Missions tab (e.g. tutorial steps).
-- rewardDef like Config rewards: { Kind = "Cash", Amount | Seconds/Min } or { Kind = "Crate", CrateId }.
function MissionService.AddPending(...: any)
	local args = { ... }
	if args[1] == MissionService then
		table.remove(args, 1)
	end
	local player, text, rewardDef, source = args[1], args[2], args[3], args[4]
	local data = typeof(player) == "Instance" and player:IsA("Player") and getData(player)
	if not data then
		return false
	end
	local s = state(data)
	addPending(s, tostring(text or "Reward"), makeReward(player, data, rewardDef), tostring(source or "Other"))
	push(player)
	return true
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------
function MissionService:Init()
	Remotes.Event("ClaimMission").OnServerEvent:Connect(function(player, kind, index)
		local ok, err = pcall(if kind == "All" then claimAll else claim, player, kind, index)
		if not ok then
			claimBusy[player] = nil
			warn("[MissionService] claim: " .. tostring(err))
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastPos[player] = nil
		playAcc[player] = nil
		claimBusy[player] = nil
		lastPush[player] = nil
	end)
end

function MissionService:Start()
	while true do
		task.wait(M.Tick)
		for _, p in Players:GetPlayers() do
			local ok, err = pcall(tickPlayer, p)
			if not ok then
				warn("[MissionService] " .. tostring(err))
			end
		end
	end
end

return MissionService
