-- Offline cash cap, sponsor calls, world counter, live events, community chest: the real services on a fake clock.
-- Run from the repo root with Lune: `lune run tests/live_features_test`
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local failed = 0
local function check(ok: any, msg: string)
	if not ok then
		failed += 1
		print("FAIL " .. msg)
	end
end

----------------------------------------------------------------------
-- Fake clock + game
----------------------------------------------------------------------
local now = 1_800_000_000
local sleeping: { any } = {}
local function resume(co: thread, ...: any)
	local ok, err = coroutine.resume(co, ...)
	if not ok then
		failed += 1
		print("FAIL error in a thread: " .. tostring(err))
	end
end
local function later(seconds: number, co: thread, ...: any)
	table.insert(sleeping, { At = now + (seconds or 0), Co = co, Args = { ... } })
end
local fakeTask = {
	wait = function(s)
		later(math.max(s or 0, 0.03), coroutine.running())
		coroutine.yield()
		return s
	end,
	spawn = function(fn, ...)
		resume(coroutine.create(fn), ...)
	end,
	delay = function(s, fn, ...)
		later(s, coroutine.create(fn), ...)
	end,
}
local function pass(seconds: number)
	local target = now + seconds
	while true do
		local pick = nil
		for i, s in sleeping do
			if s.At <= target and (not pick or s.At < sleeping[pick].At) then
				pick = i
			end
		end
		if not pick then
			break
		end
		local s = table.remove(sleeping, pick) :: any
		now = math.max(now, s.At)
		resume(s.Co, table.unpack(s.Args))
	end
	now = target
end

local function signal(): any
	local list = {}
	return { Connect = function(_, fn)
		table.insert(list, fn)
	end, Fire = function(_, ...)
		for _, fn in list do
			fakeTask.spawn(fn, ...)
		end
	end }
end
local function attributed(t: any): any
	local a = {}
	t.GetAttribute = function(_, k)
		return a[k]
	end
	t.SetAttribute = function(_, k, v)
		a[k] = v
	end
	return t
end

local playerList: { any } = {}
local Players = { GetPlayers = function()
	return playerList
end, PlayerRemoving = signal(), PlayerAdded = signal() }
local remotes: { [string]: any } = {}
local sent: { any } = {}
local function remote(name: string): any
	if not remotes[name] then
		remotes[name] = {
			OnServerEvent = signal(),
			FireClient = function(_, player, ...)
				table.insert(sent, { Name = name, Player = player, ... })
			end,
			FireAllClients = function(_, ...)
				table.insert(sent, { Name = name, ... })
			end,
		}
	end
	return remotes[name]
end
local function last(name: string): any
	for i = #sent, 1, -1 do
		if sent[i].Name == name then
			return sent[i]
		end
	end
	return nil
end

-- one cloud for all fake servers
local ordered: { [string]: number } = {}
local plain: { [string]: any } = {}
local listeners: { (any) -> () } = {}
local storeDown, messagesDown = false, false
local inStudio = false
local groupsOf: { [number]: { any } } = {}

local pathed = setmetatable({}, { __index = function(_, k)
	return k
end })
local cache: { [string]: any } = {}
local function source(path: string, env: any): any
	return luau.load(fs.readFile(path), { debugName = path, environment = env, injectGlobals = true })()
end

local function newServer(): any
	local server = { Registry = {}, Workspace = attributed({}), Closing = {}, Folders = {} }
	local services = {
		Players = Players,
		Workspace = server.Workspace,
		ReplicatedStorage = { Shared = pathed },
		RunService = { IsStudio = function()
			return inStudio
		end },
		GroupService = { GetGroupsAsync = function(_, id)
			return groupsOf[id] or {}
		end },
		DataStoreService = {
			GetOrderedDataStore = function()
				return {
					IncrementAsync = function(_, key, n)
						assert(not storeDown, "store down")
						fakeTask.wait(0.2)
						ordered[key] = (ordered[key] or 0) + n
						return ordered[key]
					end,
					GetSortedAsync = function()
						local page = {}
						for k, v in ordered do
							table.insert(page, { key = k, value = v })
						end
						return { IsFinished = true, GetCurrentPage = function()
							return page
						end }
					end,
				}
			end,
			GetDataStore = function()
				return {
					GetAsync = function(_, k)
						return plain[k]
					end,
					SetAsync = function(_, k, v)
						plain[k] = v
					end,
				}
			end,
		},
		MessagingService = {
			SubscribeAsync = function(_, _, fn)
				table.insert(listeners, fn)
			end,
			PublishAsync = function(_, _, data)
				assert(not messagesDown, "messages down")
				for _, fn in listeners do
					fakeTask.spawn(fn, { Data = data })
				end
			end,
		},
	}
	local env: any
	env = {
		game = {
			GetService = function(_, n)
				return services[n]
			end,
			BindToClose = function(_, fn)
				table.insert(server.Closing, fn)
			end,
		},
		script = { Parent = { Parent = { Registry = "Registry" } } },
		require = function(n)
			if n == "Registry" then
				return server.Registry
			elseif n == "Remotes" then
				return { Event = remote }
			elseif n == "CrateModels" then
				return {}
			end
			if not cache[n] then
				local own = table.clone(env)
				own.script = { Parent = pathed }
				cache[n] = source("src/shared/" .. n .. ".luau", own)
			end
			return cache[n]
		end,
		Color3 = roblox.Color3, Vector3 = roblox.Vector3, CFrame = roblox.CFrame, Enum = roblox.Enum,
		Instance = { new = function()
			local f = attributed({})
			server.Folder = f
			return f
		end },
		Random = { new = function()
			return { NextNumber = function()
				return server.Dice or 0.99
			end, NextInteger = function(_, a)
				return a
			end }
		end },
		task = fakeTask,
		warn = function() end,
		os = { time = function()
			return math.floor(now)
		end, clock = function()
			return now
		end },
	}
	function server.Load(name: string): any
		local s = source("src/server/Services/" .. name .. ".luau", env)
		server.Registry[name] = s
		s:Init()
		if s.Start then
			fakeTask.spawn(s.Start, s)
		end
		return s
	end
	server.Env = env
	return server
end

local function newPlayer(): any
	local p = attributed({ UserId = #playerList + 1, Name = "Kid" .. #playerList + 1, Parent = Players })
	table.insert(playerList, p)
	return p
end

local base = newServer()
local Config = base.Env.require("Config")
local BasePlan = Config.BasePlan
local Sponsors = base.Env.require("Sponsors")

----------------------------------------------------------------------
-- Offline: 100% of the income up to a cash cap that the generator raises
----------------------------------------------------------------------
do
	local src = fs.readFile("src/server/Services/DataService.luau")
	local from = assert(string.find(src, "local function offlineCap", 1, true))
	local to = assert(string.find(src, "%-%-%-%-%-%-%-%-%-%-[^\n]*\n%-%- Snapshot", from))
	local function away(seconds: number, income: number, generator: number): (number, any)
		local data = { Pending = 0, TotalEarned = 0, Base = if generator > 0 then { generator = generator } else {} }
		local shown = nil
		local grant = luau.load("local PASSES_WAIT_SECONDS = 10 "
			.. "return function(sessions, DataService, Config, Remotes, safeGet, isFiniteNumber)\n" .. string.sub(src, from, to - 1) .. "\nreturn grantOfflineIncome end", { injectGlobals = true })()(
			{ kid = { Data = data, OfflineSeconds = seconds } },
			{ Push = function() end },
			Config,
			{ Event = function()
				return { FireClient = function(_, _, ...)
					shown = { ... }
				end }
			end },
			function()
				return true, income
			end,
			function(n)
				return type(n) == "number"
			end
		)
		grant("kid")
		grant("kid") -- a second call must not pay again
		return data.Pending, shown
	end
	check(away(8 * 3600, 100, 0) == 8 * 3600 * 100, "8 h away pays 100% of the income")
	local paid, shown = away(30 * 86400, 5_000, 0)
	check(paid == Config.Game.OfflineCashCap and shown[3] == paid, "a month away stops at the cap")
	check(away(59, 1e6, 0) == 0, "under a minute pays nothing")
	local before = Config.Game.OfflineCashCap
	for level = 1, BasePlan.ById.generator.Max do
		local cap = away(365 * 86400, 1e4, level)
		check(cap > before, "generator level " .. level .. " raises the cap")
		check(string.find(BasePlan.Describe("generator", level), "offline cash", 1, true), "generator text " .. level)
		before = cap
	end
	check(before == 1e9, "full generator holds $1B")
	check(away(8 * 3600, 2e8, 5) == 2e8 * Config.Game.OfflineMinSeconds, "rich players still get 15 min of income")
end

-- dearer crates never open faster
do
	local lastTime = 0
	for _, c in Config.CrateList do
		if not c.RobuxProduct and not c.RewardOnly then
			check(c.OpenTime >= lastTime, c.Id .. " opens faster than a cheaper crate")
			lastTime = c.OpenTime
		end
	end
end

----------------------------------------------------------------------
-- Sponsor calls
----------------------------------------------------------------------
do
	local server = newServer()
	local cash = 0
	local tutorial: string? = nil
	server.Registry.InfluencerService = { GetPlaced = function()
		return { { Id = "mrfeast", Mutation = "Gold" } }
	end, GetIncomePerSecond = function()
		return 1000
	end }
	server.Registry.RewardService = { GetTutorialStep = function()
		return tutorial
	end }
	server.Registry.DataService = { AddCash = function(_, n)
		cash += n
	end }
	local kid = newPlayer()
	local service = server.Load("SponsorService")
	local function act(...)
		remote("SponsorAction").OnServerEvent:Fire(kid, ...)
	end
	act("Ready")
	check(last("SponsorCall") == nil, "no call right after joining")
	pass(Sponsors.FirstAfter + 1)
	tutorial = "x"
	act("Ready")
	check(last("SponsorCall") == nil, "no call in the tutorial")
	tutorial = nil
	pass(20)
	act("Ready")
	local call = last("SponsorCall")
	check(call and call[1].Phase == "Ring", "rings when the player is ready")
	act("Take")
	act("More", 1)
	check(cash == 0, "nothing to take before answering")
	act("Answer")
	local first = last("SponsorCall")[1]
	check(first.Phase == "Talk" and first.Offer == Sponsors.Offer(1000 * Sponsors.IncomeSeconds * Sponsors.Rarity.Godly, 1), "first offer from the income and the rarity")
	act("More", 1)
	act("More", 1) -- double tap
	check(last("SponsorCall")[1].Step == 2, "a double tap asks once")
	for step = 2, #Sponsors.Steps + 2 do
		pass(1)
		act("More", step)
	end
	check(last("SponsorCall")[1].Step == #Sponsors.Steps, "stops at the top offer")
	act("Take")
	act("Take")
	local deal = last("SponsorCall")[1]
	check(deal.Phase == "Deal" and cash == deal.Offer and cash > first.Offer * 5, "paid once, the offer on the screen")
	act("Ready")
	check(last("SponsorCall")[1].Phase == "Deal", "no second call before the break is over")

	cash = 0
	service.ForceCall(kid)
	act("Answer")
	server.Dice = 0
	pass(1)
	act("More", 1)
	act("Take")
	check(last("SponsorCall")[1].Phase == "HungUp" and cash == 0, "hang up = no money")
	service.ForceCall(kid)
	act("Answer")
	pass(Sponsors.TalkSeconds + 1)
	check(cash > 0 and last("SponsorCall")[1].Phase == "Deal", "silence takes the offer on the table")
	cash = 0
	service.ForceCall(kid)
	pass(Sponsors.RingSeconds + 1)
	check(cash == 0 and last("SponsorCall")[1].Phase == "End", "stops ringing by itself")
	-- asking for more pays off on average up to step 4
	for i = 2, 4 do
		local s = Sponsors.Steps[i]
		check(s.Mult * (1 - s.Risk) >= Sponsors.Steps[i - 1].Mult, "MORE! is worth it at step " .. i)
	end
	for rarity in Config.Rarities do
		check(Sponsors.Rarity[rarity], "no sponsor rate for " .. rarity)
	end
end

----------------------------------------------------------------------
-- World counter: two servers, exact numbers
----------------------------------------------------------------------
do
	local a, b = newServer(), newServer()
	local sa, sb = a.Load("WorldCountService"), b.Load("WorldCountService")
	local kid = newPlayer()
	sent = {}
	sa.Pulled(kid, "mrfeast", true)
	sa.Pulled(kid, "mrfeast", false)
	sb.Pulled(kid, "mrfeast", true)
	local common
	for _, inf in Config.InfluencerList do
		common = if inf.Rarity == "Common" then inf.Id else common
	end
	sa.Pulled(kid, common, true)
	sa.Pulled(kid, "fuse:leo_messy.11+mrfeast.11", true) -- hybrids are not counted, the count below stays the same
	pass(10)
	local numbers = {}
	for _, m in sent do
		if m.Name == "WorldNumber" then
			numbers[m[2]] = (numbers[m[2]] or 0) + 1
		end
	end
	check(numbers[1] == 1 and numbers[2] == 1 and numbers[3] == 1, "every pull gets its own number")
	check(ordered.mrfeast == 3 and ordered[common] == nil, "only Legendary and up are counted")
	pass(Config.WorldCount.RefreshEvery + 5)
	check(a.Folder:GetAttribute("mrfeast") == 3 and b.Folder:GetAttribute("mrfeast") == 3, "both servers show the same total")
	storeDown = true
	sa.Pulled(kid, "mrfeast", false)
	pass(10)
	storeDown = false
	sa.Pulled(kid, "mrfeast", false)
	pass(10)
	check(ordered.mrfeast == 5, "a failed write is tried again")
	ordered.mrfeast = 5_000
	sent = {}
	sa.Pulled(kid, "mrfeast", false)
	pass(10)
	check(last("WorldNumber") == nil, "a high number of a known influencer stays quiet")
	sa.Pulled(kid, "mrfeast", false)
	fakeTask.spawn(a.Closing[1])
	pass(1)
	check(ordered.mrfeast == 5_002, "what waits is saved when the server closes")
end

----------------------------------------------------------------------
-- Live events
----------------------------------------------------------------------
do
	local function world(): (any, any, { any })
		local server = newServer()
		local log = {}
		local function note(name)
			return function(seconds)
				table.insert(log, { Name = name, At = now, Seconds = seconds })
			end
		end
		server.Registry.LuckService = { StartMegaLuck = note("Luck") }
		server.Registry.EventService = { StartServerBoost = note("Cash") }
		server.Registry.MapService = { GetCrateSpawnPoints = function()
			return { roblox.Vector3.new() }
		end }
		server.Registry.CrateService = { SpawnMapCrate = note("Crate") }
		return server, server.Load("LiveEventService"), log
	end
	Config.LiveEvents.Daily.Enabled = false -- has its own part below
	local a, sa, logA = world()
	local b, sb, logB = world()
	for _, def in Config.LiveEvents.List do
		local line = sa.Timeline(def)
		check(#line > 0, def.Id .. " does nothing")
		for _, step in line do
			check(sa.ACTIONS[step.Do], def.Id .. " unknown action " .. step.Do)
			check(step.At < def.Seconds and step.At + (step.Seconds or 0) <= def.Seconds, def.Id .. " runs past its end")
		end
	end
	check(not sa.StartGlobal("nope"), "unknown event refused")
	local lead = 120
	local startAt = math.floor(now) + lead
	check(sa.StartGlobal("luck_party", lead), "starts")
	check(b.Workspace:GetAttribute("LiveEventId") == "luck_party" and #logB == 0, "the other server counts down too")
	pass(lead + 1)
	check(#logA == 1 and #logB == 1 and math.abs(logA[1].At - logB[1].At) < 1 and logA[1].At >= startAt, "both start at the same time, once")
	pass(200)
	local c, _, logC = world()
	pass(1)
	check(#logC == 1 and logC[1].Seconds < 401 and logC[1].Seconds > 390, "a new server joins with the time that is left")
	check(#logA == 1, "the DataStore check does not start it again")
	pass(400)
	check(a.Workspace:GetAttribute("LiveEventId") == "" and c.Workspace:GetAttribute("LiveEventId") == "", "over on time")

	messagesDown = true
	sa.StartGlobal("crate_storm")
	pass(61)
	check(b.Workspace:GetAttribute("LiveEventId") == "crate_storm", "a lost message is made up for by the DataStore")
	messagesDown = false
	pass(60 + 95)
	local seen = #logB
	check(seen >= 1 + 6 * 3, "crates keep falling")
	sb.StartGlobal("", 0)
	pass(100)
	check(#logB <= seen + 6 and a.Workspace:GetAttribute("LiveEventId") == "", "STOP works on all servers")

	local at = math.floor(now) + 3600
	table.insert(Config.LiveEvents.Schedule, { Id = "double_cash", StartAt = at })
	pass(3600 - 300)
	check(a.Workspace:GetAttribute("LiveEventId") == "double_cash", "the schedule counts down")
	pass(400)
	check(logA[#logA].Name == "Cash" and logB[#logB].Name == "Cash", "the schedule starts by itself")
	table.clear(Config.LiveEvents.Schedule)
	pass(1200)

	-- the dev console: at once, and again right after
	for _ = 1, 2 do
		local wasA, wasB = #logA, #logB
		check(sa.StartGlobal("luck_party"), "dev start")
		pass(1)
		check(#logA == wasA + 1 and #logB == wasB + 1, "starts at once on both servers")
	end
	sa.StartGlobal("", 0)
	pass(1)

	-- the event of the day: every day of the week its own, the same on all servers, no help needed
	do
		local Show = base.Env.require("DailyShow")
		local D, DAY = Config.LiveEvents.Daily, 86400
		D.Enabled = true
		check(#D.Week == 7 and DAY % D.Every == 0, "seven days, whole number of shows a day")
		for _, id in D.Week do
			local found = false
			for _, def in Config.LiveEvents.List do
				found = found or def.Id == id
				check(type(def.Hint) == "string" and not string.find(def.Hint:lower(), def.Name:lower(), 1, true), def.Id .. ": a riddle that does not give the name away")
				check(def.Seconds < D.Every, def.Id .. " is longer than the break")
			end
			check(found, "unknown event " .. id)
		end
		local monday = os.time({ year = 2026, month = 12, day = 28, hour = 0 }) // DAY * DAY
		for i, id in D.Week do
			check(Show.On(monday + (i - 1) * DAY + 5).Id == id, "wrong event on day " .. i)
		end
		check(Show.On(monday + 7 * DAY).Id == D.Week[1], "the week starts again")
		check(Show.Next(monday + 10) == monday and Show.Next(monday + D.Every - 1) == monday + D.Every, "next show")
		check(Show.Today(monday + DAY - 60) == nil and Show.Today(monday + 60) == monday, "the last one of the day is over")

		local start = (math.floor(now) // DAY + 1) * DAY + D.Every
		pass(start - D.Lead - 90 - now)
		local def = Show.On(start)
		check(a.Workspace:GetAttribute("LiveEventId") == "", "nothing before the countdown")
		pass(D.Lead + 60)
		check(a.Workspace:GetAttribute("LiveEventId") == def.Id and b.Workspace:GetAttribute("LiveEventId") == def.Id, "both servers count down to the show")
		check(a.Workspace:GetAttribute("LiveEventStartAt") == start, "at the full hour")
		sa.StartGlobal("", 0)
		pass(200)
		check(a.Workspace:GetAttribute("LiveEventId") == "", "STOP ends it and it does not come back")
		pass(D.Every)
		check(a.Workspace:GetAttribute("LiveEventId") == def.Id, "the next show comes anyway")
		pass(def.Seconds)

		-- the boss waits for the crown to be over
		local fights = 0
		a.Registry.BossService = { ForceStart = function() fights += 1 end }
		a.Workspace:SetAttribute("CrownEndsAt", now + 20)
		fakeTask.spawn(sa.ACTIONS.Boss, 0)
		check(fights == 0, "no boss during the crown")
		pass(30)
		check(fights == 1, "then he comes, once")
		a.Workspace:SetAttribute("CrownEndsAt", nil)
		D.Enabled = false
	end

	inStudio = true
	local d, sd = world()
	sd.StartGlobal("luck_party")
	check(d.Workspace:GetAttribute("LiveEventId") == "luck_party" and a.Workspace:GetAttribute("LiveEventId") == "", "Studio does not touch the real game")
	inStudio = false
end

----------------------------------------------------------------------
-- Community chest
----------------------------------------------------------------------
do
	local server = newServer()
	local data: any = {}
	local paid = 0
	server.Registry.DataService = { Get = function()
		return data
	end, AddCash = function()
		paid += 1
	end, QueuePush = function() end }
	server.Registry.CrateService = { OpenCrate = function()
		paid += 1
	end }
	Config.Community.GroupId = 77
	server.Load("CommunityService")
	local kid = newPlayer()
	local function claim()
		remote("CommunityClaim").OnServerEvent:Fire(kid)
		pass(10)
	end
	claim()
	check(paid == 0 and not data.CommunityClaimed, "the client's word is not enough")
	remote("CommunityClaim").OnServerEvent:Fire(kid)
	pass(1)
	groupsOf[kid.UserId] = { { Id = 77 } } -- Roblox noticed a moment later
	pass(10)
	check(paid == #Config.Community.Rewards and data.CommunityClaimed, "a member gets the reward")
	claim()
	check(paid == #Config.Community.Rewards, "only once")
	Config.Community.GroupId = 0
end

if failed > 0 then
	print(failed .. " checks failed")
	process.exit(1)
end
print("live features: all checks passed")
