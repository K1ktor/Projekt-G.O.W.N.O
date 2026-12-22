-- Battle Pass: reward tables, points budget and the server flow. Run from the repo root with Lune:
-- `lune run tests/battle_pass_test`
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local process = require("@lune/process")

local cache = {}
local function source(path: string, env: any): any
	return luau.load(fs.readFile(path), { debugName = path, environment = env, injectGlobals = true })()
end
local function load(name: string): any
	if cache[name] == nil then
		cache[name] = source("src/shared/" .. name .. ".luau", {
			Color3 = roblox.Color3, Vector3 = roblox.Vector3, Enum = roblox.Enum, CFrame = roblox.CFrame,
			ColorSequence = roblox.ColorSequence, ColorSequenceKeypoint = roblox.ColorSequenceKeypoint,
			script = { Parent = setmetatable({}, { __index = function(_, k) return k end }) },
			require = load,
		})
	end
	return cache[name]
end
local Config = load("Config")
local Pass = load("BattlePass")

local failed = 0
local function check(ok: any, msg: string)
	if not ok then
		failed += 1
		print("FAIL " .. msg)
	end
end

----------------------------------------------------------------------
-- Seasons and rewards
----------------------------------------------------------------------
local STATS = { CratesOpened = true, CratesDelivered = true, DriveMeters = true, PlayMinutes = true, Earned = true, Steals = true, ArenaWins = true }
local missionSource = fs.readFile("src/server/Services/MissionService.luau")
for stat in STATS do
	check(string.find(missionSource, stat, 1, true), "MissionService does not track " .. stat)
end
for i, s in Pass.Seasons do
	local next_ = Pass.Seasons[i + 1]
	check(not next_ or next_.StartsAt >= Pass.EndsAt(s), s.Key .. " overlaps the next season")
	check(Pass.Current(s.StartsAt) == s and Pass.Current(Pass.EndsAt(s) - 1) == s and Pass.Current(Pass.EndsAt(s)) ~= s, s.Key .. " start / end")
	check(Config.IsLimited(s.Limited), s.Limited .. " is not a limited influencer")
	local limitedCount = 0
	for _, track in { "Free", "Paid" } do
		for level, r in s[track] do
			local at = `{s.Key} {track} {level}`
			check(level >= 1 and level <= Pass.MaxLevel, at .. " level out of range")
			check(Pass.RewardText(r, 0) ~= "?", at .. " has no text")
			if r.Kind == "Crate" then
				check(Config.Crates[r.CrateId], at .. " unknown crate " .. tostring(r.CrateId))
			elseif r.Kind == "Cosmetic" then
				check(Pass.Cosmetics[r.Id], at .. " unknown cosmetic " .. tostring(r.Id))
			elseif r.Kind == "Influencer" then
				limitedCount += 1
				check(track == "Paid" and level == Pass.MaxLevel and r.Id == s.Limited, at .. " limited must be the last premium reward")
			end
		end
	end
	check(limitedCount == 1, s.Key .. " needs exactly one limited influencer")
	for level = 1, Pass.MaxLevel do
		check(s.Paid[level], `{s.Key} premium level {level} is empty`)
	end
	local ids = {}
	for _, week in s.Weeks do
		for _, def in week do
			check(STATS[def.Stat], def.Id .. " unknown stat " .. def.Stat)
			check(not ids[def.Id], def.Id .. " used twice")
			ids[def.Id] = true
		end
	end
end
for _, inf in Config.InfluencerList do
	check(not Config.IsLimited(inf.Id), inf.Id .. " is limited but sits in the Index / crate list")
end
check(Pass.Progress(0) == 0 and Pass.Progress(199) == 0 and Pass.Progress(200) == 1 and Pass.Progress(1e6) == 50, "levels from points")
check(Pass.BonusEarned(10_399) == 0 and Pass.BonusEarned(10_400) == 1, "bonus crates")

----------------------------------------------------------------------
-- Points budget: what a season gives to different players
----------------------------------------------------------------------
local season = Pass.Seasons[1]
local weekly = 0
for _, w in season.Weeks do
	weekly += #w * Pass.ChallengePoints
end
local function levelAfter(daysPlayed: number, minutes: number, missions: number, challengeShare: number, story: number): number
	local plays = math.min(Pass.PlayPerDay, minutes // Pass.PlayMinutes)
	local perDay = missions * Pass.MissionPoints.Daily + (if missions == 3 then Pass.MissionPoints.DailyBonus else 0)
	if plays > 0 then
		perDay += Pass.FirstPlayPoints + (plays - 1) * Pass.PlayPoints
	end
	return (daysPlayed * perDay + weekly * challengeShare + story * Pass.MissionPoints.Story) / Pass.PointsPerLevel
end
local daily = levelAfter(30, 60, 3, 1, 25)
local regular = levelAfter(22, 45, 3, 0.7, 15)
local casual = levelAfter(12, 30, 2, 0.35, 8)
print(string.format("levels after a season: every day %.0f, 22 days %.0f, 12 days %.0f", daily, regular, casual))
check(daily >= 60, "a daily player should finish early")
check(regular >= 46, "a regular player should (almost) finish")
check(casual >= 15 and casual <= 35, "a casual player should get about halfway")

----------------------------------------------------------------------
-- Server flow
----------------------------------------------------------------------
local clock, unix = 100, season.StartsAt + 3600
local log = {}
local baseSpace, openOk = 10, true
local stats = { CratesOpened = 100, CratesDelivered = 5, DriveMeters = 0, PlayMinutes = 10, Earned = 1000, Steals = 0, ArenaWins = 0 }
local data: any = {}
local attrs = {}
local plr: any = { Name = "Tester", DisplayName = "Tester", UserId = 1, SetAttribute = function(_, k, v) attrs[k] = v end }
local function noop() end
local remotes, events = {}, {}
local function remote(n: string)
	remotes[n] = remotes[n] or {
		OnServerEvent = { Connect = function(_, fn) events[n] = fn end },
		FireClient = function(_, _, ...) log[n] = { ... } end,
		FireAllClients = function(_, ...) log[n] = { ... } end,
	}
	return remotes[n]
end
local cash, crates, given, saves, delivered = 0, {}, {}, 0, 0
local Registry = {
	DataService = {
		Get = function() return data end, QueuePush = noop, SaveNow = function() saves += 1 end,
		AddCash = function(_, n) cash += n end, Loaded = { Connect = noop },
	},
	InfluencerService = {
		GetIncomePerSecond = function() return 100 end,
		AddInfluencer = function(_, id) table.insert(given, id) return { Uid = "u" } end,
	},
	CrateService = {
		OpenCrate = function(_, id) if openOk then table.insert(crates, id) return {} end return nil end,
		FreeBaseSpace = function() return baseSpace end,
		DeliverToBase = function(_, items) baseSpace -= #items delivered += #items return #items end,
	},
	LuckService = { AddPotion = function() return 1 end },
	MissionService = { GetStats = function() return table.clone(stats) end },
}
local players = { PlayerRemoving = { Connect = noop }, PlayerAdded = { Connect = noop }, GetPlayers = function() return { plr } end }
plr.Parent, plr.CharacterAdded = players, { Connect = noop }
local names = setmetatable({}, { __index = function(_, k) return k end })
local waits = 0
local svc = source("src/server/Services/BattlePassService.luau", {
	game = { GetService = function(_, n) return if n == "Players" then players else { Shared = names } end },
	script = { Parent = { Parent = names } },
	require = function(n) return ({ Registry = Registry, Config = Config, BattlePass = Pass, Remotes = { Event = remote } } :: any)[n] end,
	Color3 = roblox.Color3, Vector3 = roblox.Vector3,
	os = { clock = function() return clock end, time = function() return unix end },
	task = {
		spawn = function(f, ...) f(...) end,
		wait = function() waits += 1 if waits > 1 then error("stop") end end,
	},
})
svc:Init()
local function tick()
	waits = 0
	pcall(svc.Start, svc)
end
local function act(...: any)
	clock += 1
	events.BattlePassAction(plr, ...)
end

tick()
check(data.BattlePass.Season == season.Key and data.BattlePass.Points == 0, "new pass starts empty")
check(data.BattlePass.Tasks.w1_open and data.BattlePass.Tasks.w1_open.P == 0, "old stats must not count")
check(data.BattlePass.Tasks.w1_earn.T == 360_000, "earn target scales with income")
check(not data.BattlePass.Tasks.w2_open, "week 2 is still closed")

-- playing + challenge
stats.PlayMinutes += 5
stats.CratesOpened += 25
tick()
check(data.BattlePass.Tasks.w1_open.D == true, "challenge done")
check(data.BattlePass.Points == Pass.FirstPlayPoints + Pass.ChallengePoints, "points for the first play and the challenge")
stats.CratesOpened += 25
tick()
check(data.BattlePass.Points == 200, "a finished challenge pays once")
for _ = 1, 40 do
	stats.PlayMinutes += 5
	tick()
end
local playPoints = Pass.FirstPlayPoints + (Pass.PlayPerDay - 1) * Pass.PlayPoints
check(data.BattlePass.Points == playPoints + 2 * Pass.ChallengePoints, "daily play cap (w1_play is done too)")

-- claiming
data.BattlePass.Points = 200
cash = 0
act("Claim", "Free", 1)
check(cash == 30_000, "cash scales with income: " .. cash)
act("Claim", "Free", 1)
check(cash == 30_000, "double claim")
act("Claim", "Free", 2)
check(#crates == 0, "level not reached")
act("Claim", "Paid", 1)
check(#crates == 0, "premium reward without premium")
act("Claim", "Paid", 0 / 0)
act("Claim", {}, "x")
act("Equip", "Aura", "aura_gold")
act("Equip", {}, 5)
check(attrs.AuraSkin == nil, "cosmetic not owned")
events.BattlePassAction(plr, "Claim", "Free", 1)

-- premium
check(svc.BuyRefusal(plr, "BattlePass") == nil and svc:BuyRefusal(plr, "BattlePassLevels", 10) == nil, "can buy")
check(svc.GrantPremium(plr) and data.BattlePass.Premium, "premium granted")
check(svc.BuyRefusal(plr, "BattlePass") ~= nil, "no second premium")
local before = data.BattlePass.Points
check(svc.GrantPremium(plr) and data.BattlePass.Points == before + Pass.DuplicateLevels * Pass.PointsPerLevel, "paid twice = levels")
data.BattlePass.Points = 200
openOk = false
act("Claim", "Paid", 1)
check(data.BattlePass.Paid["1"] == nil, "failed crate stays claimable")
openOk = true
act("Claim", "Paid", 1)
check(crates[1] == "viral" and data.BattlePass.Paid["1"], "premium crate opens")

-- claim all: crates go to the base, the rest waits
svc.GrantLevels(plr, 49)
check(Pass.Progress(data.BattlePass.Points) == 50, "levels bought")
check(svc.BuyRefusal(plr, "BattlePassLevel", 1) ~= nil, "no levels above the last one")
baseSpace = 3
act("ClaimAll")
check(delivered == 3 and baseSpace == 0, "exactly the free space is used")
check(#given == 1 and given[1] == season.Limited and saves == 1, "limited influencer granted once and saved")
check(data.Cosmetics.Owned.trail_fire and data.Cosmetics.Aura == "aura_gold" and attrs.AuraSkin == "aura_gold", "cosmetics owned and worn")
local waiting = #Pass.Claimable(data.BattlePass)
check(waiting > 0, "crates that did not fit still wait")
for _, c in Pass.Claimable(data.BattlePass) do
	check(c.Reward.Kind == "Crate", "only crates may wait")
end
act("Equip", "Aura", nil)
check(attrs.AuraSkin == nil and data.Cosmetics.Owned.aura_gold, "aura off, still owned")

-- bonus crates
data.BattlePass.Points = 10_000 + 400
local n = #crates
act("ClaimBonus")
act("ClaimBonus")
check(#crates == n + 1 and crates[#crates] == "galaxy", "one bonus crate per 400")

-- between seasons: claims work, no points, nothing on sale
unix = Pass.EndsAt(season) + 60
local pts = data.BattlePass.Points
check(svc.AddPoints(plr, 100, "x") == false and data.BattlePass.Points == pts, "no points between seasons")
check(svc.BuyRefusal(plr, "BattlePass") ~= nil, "nothing on sale between seasons")
check(#Pass.Claimable(data.BattlePass) == waiting, "rewards still wait after the end")

-- next season: unclaimed rewards carry over
local s2 = table.clone(season)
s2.Key, s2.StartsAt = "s2", Pass.EndsAt(season)
table.insert(Pass.Seasons, s2)
tick()
local st = data.BattlePass
check(st.Season == "s2" and st.Points == 0 and st.Premium == false and #st.Old == waiting, "season change keeps unclaimed rewards")
check(data.Cosmetics.Owned.trail_fire, "cosmetics are forever")
n = #crates
act("ClaimOld")
check(#crates > n and #st.Old == waiting - 1, "old rewards can be claimed")
baseSpace = 1000
act("ClaimAll")
check(#st.Old == 0, "claim all takes the old ones too")

print(if failed == 0 then "battle pass OK" else failed .. " FAILED")
process.exit(if failed == 0 then 0 else 1)
