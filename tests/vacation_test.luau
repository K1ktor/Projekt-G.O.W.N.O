-- Influencer vacations. Run from the repo root with Lune: `lune run tests/vacation_test`
-- Texts and numbers of Shared/Vacations, then the real VacationService + InfluencerService + TradeUpService on a fake clock:
-- nobody gets lost, nobody away earns or can be taken, a suitcase is unpacked once, offline cash counts the days off.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local Game = require("./lib/island_game")

local failed = 0
local function check(ok: any, msg: string)
	if not ok then
		failed += 1
		print("FAIL " .. msg)
	end
end

----------------------------------------------------------------------
-- World
----------------------------------------------------------------------
local w = Game.new({ Id = "hub", Name = "Creator Island", MinLevel = 0, Center = roblox.Vector3.zero, HalfX = 900, HalfZ = 340 })
local now = 1_800_000_000
local ticks = 0
w.env.os = setmetatable({ time = function() return now end, clock = function() ticks += 10 return ticks end }, { __index = os })
w.env.task = { wait = function() end, spawn = function(fn, ...) fn(...) end, delay = function() end, defer = function() end }
w.env.typeof = function(v) return if type(v) == "table" and v._props then "Instance" else typeof(v) end
w.replicated.Shared.Models = { ModelLibrary = "ModelLibrary" }
local real = w.env.require
w.env.require = function(m)
	return if m == "ModelLibrary" then {} else real(m)
end
local V, Config = w.load("Vacations"), w.load("Config")
local saves: any, slots, trading, tutorial, off, pending = {}, 2, false, nil :: any, {} :: any, {} :: any
local DS = w.registry.DataService
DS.Get = function(p) return saves[p] end
DS.Push, DS.QueuePush = function() end, function() end
DS.SaveNow = function() end
DS.AddCash = function(p, n) saves[p].Cash += n end
DS.NewUid = function() return "new" end
w.registry.LevelService.AddXP = function(p, n) w.fame[p] = (w.fame[p] or 0) + n end
w.registry.PlotService = { GetSlotCount = function() return slots end }
w.registry.TradeService = { IsTrading = function() return trading end }
w.registry.RewardService = { GetTutorialStep = function() return tutorial end }
w.registry.MissionService = { AddPending = function(p, text, reward) table.insert(pending, { p, text, reward }) end }
local IS = w.load("InfluencerService")
w.registry.InfluencerService = IS
IS.RefreshPlot = function() end
IS.IsOffStand = function(_, uid) return off[uid] == true end
local VS = w.load("VacationService")
local act, step = VS._action, VS._step

----------------------------------------------------------------------
-- Texts and numbers
----------------------------------------------------------------------
local seen: any, ids: any = {}, {}
local function text(s: string, max: number, where: string)
	check(#s > 0 and #s <= max, `{where}: {#s} letters, max {max}: {s}`)
	check(not s:find("[^\32-\126]"), where .. ": plain letters only: " .. s)
	check(not seen[s], where .. ": used twice: " .. s)
	seen[s] = true
end
local lastTrips, lastMinutes = 0, 0
for _, d in V.List do
	check(not ids[d.Id], "id twice: " .. d.Id)
	ids[d.Id] = true
	text(d.Name, 26, d.Id)
	check(#d.Cards == 5 and #d.Souvenirs == 3, d.Id .. ": 5 cards, 3 souvenirs")
	for _, c in d.Cards do text(c, V.CARD, d.Id) end
	for _, item in d.Souvenirs do
		check(not ids[item.Id], "id twice: " .. item.Id)
		ids[item.Id] = true
		text(item.Name, 26, item.Id)
	end
	check(Config.Crates[d.Crate] and Config.Crates[d.Crate].Price > 0, d.Id .. ": crate")
	check(d.Trips >= lastTrips and d.Minutes > lastMinutes, d.Id .. ": later places are farther")
	lastTrips, lastMinutes = d.Trips, d.Minutes
	for _, hex in { d.Sky[1], d.Sky[2], d.Ground } do check(#hex == 6 and tonumber(hex, 16), d.Id .. ": colour " .. hex) end
	for seed = 1, 200 do
		local trip = { Dest = d.Id, Start = now, Back = now + V.Seconds(d), Seed = seed * 4999 }
		local cards, got = V.Cards(trip), {}
		local at = now
		for _, c in cards do
			check(c.Text and not got[c.Text] and c.At > at and c.At < trip.Back, d.Id .. ": cards arrive one by one during the trip")
			got[c.Text], at = true, c.At
		end
		check(V.Arrived(trip, now) == 0 and V.Arrived(trip, trip.Back) == #cards, d.Id .. ": all arrive")
	end
end
local couch = V.ById.couch
check(V.Draw(couch, {}, 0, 0, 0) == "couch_coin" and V.Draw(couch, {}, 0.999999, 1, 0) == "couch_remote", "draw")
check(V.Draw(couch, { couch_coin = 1 }, 0, 0, 0.999) == "couch_remote" and V.Draw(couch, { couch_coin = 1 }, 0, 0.9, 0) == "couch_coin", "helps with missing ones")
check(V.Draw(couch, { couch_coin = 1, couch_chip = 1, couch_remote = 1 }, 0, 0, 0) == "couch_coin", "full set")

----------------------------------------------------------------------
-- A trip
----------------------------------------------------------------------
local function join(name: string): (any, any)
	local p = w.player(name, roblox.Vector3.zero)
	p.Parent = w.players
	saves[p] = { Cash = 0, Rebirths = 0, Discovered = {}, DiscoveredMutations = {}, Influencers = {
		best = { Uid = "best", Id = "mrfeast", Mutation = "Normal", Copies = 1 },
		mid = { Uid = "mid", Id = "mukbang_marty", Mutation = "Normal", Copies = 3 },
		low = { Uid = "low", Id = "noob_vlogger", Mutation = "Normal", Copies = 1 },
	} } -- an old save: no Vacation
	return p, saves[p]
end
local function placed(p: any, at: number?): string
	local out = {}
	for _, r in IS.GetPlaced(p, at) do table.insert(out, r.Uid) end
	return table.concat(out, ",")
end
local a, da = join("A")
local full = IS.GetBaseIncome(a)
check(placed(a) == "best,mid", "all at home")
act(a, "Send", "best", "soup")
check(next(da.Vacation.Trips) == nil and w.told(a, "opens after 1 trips"), "far places come later")
tutorial = 3
act(a, "Send", "best", "couch")
tutorial, trading = nil, true
act(a, "Send", "best", "couch")
trading, off.best = false, true
act(a, "Send", "best", "couch")
off.best = nil
act(a, "Send", "nobody", "couch") act(a, "Send", nil, "couch") act(a, "Send", "best", {}) act(a, {}, {}, {})
check(next(da.Vacation.Trips) == nil, "tutorial, trade, fusion and nonsense send nobody")
act(a, "Send", "best", "couch")
local trip = da.Vacation.Trips.best
check(trip and trip.Back == now + 300 and da.Influencers.best, "on the way, still in the save")
check(placed(a) == "mid,low" and IS.GetBaseIncome(a) < full, "the next one takes the chair, the traveller earns nothing")
act(a, "Send", "mid", "couch")
check(not da.Vacation.Trips.mid and w.told(a, "suitcases are taken"), "one suitcase at first")

-- nobody can take them
check(IS.RemoveInfluencer(a, "best") == nil and IS.TakeCopies(a, { best = 1 }) == false and IS.Sell(a, "best") == nil, "not stolen, fused, traded or sold")
check(IS.TakeCopies(a, { mid = 1, best = 1 }) == false and da.Influencers.mid.Copies == 3, "all or nothing")
check(da.Influencers.best and da.Cash == 0, "still there")
IS.AddRecord(a, { Uid = "x", Id = "mrfeast", Mutation = "Normal", Copies = 1 })
check(da.Influencers.best.Copies == 2, "a double still makes them stronger")
act(a, "Unpack", "best")
check(da.Vacation.Trips.best and da.Cash == 0, "can't unpack before they are back")

-- postcards, the way home, the suitcase
step(a)
now += 200
step(a)
check(w.told(a, "A postcard from MrFeast"), "postcard")
now += 100
check(placed(a) == "best,mid", "home on the second, without anything else happening")
step(a) step(a)
local told = 0
for _, m in w.messages do told += if m[2]:find("is back from Couch Island", 1, true) then 1 else 0 end
check(told == 1, "said once")
act(a, "Send", "best", "couch")
check(w.told(a, "Unpack their suitcase first"), "unpack first")
IS.RemoveInfluencer(a, "best") -- stolen after coming home: the suitcase stays with the owner
act(a, "Unpack", "best") act(a, "Unpack", "best")
local cash = da.Cash
check(cash >= V.CashMin and da.Vacation.Count == 1 and next(da.Vacation.Trips) == nil and next(da.Vacation.Souvenirs), "one souvenir, some cash, once")
check(w.fame[a] == V.NewFame, "fame")

-- called home early
act(a, "Send", "mid", "soup")
act(a, "Recall", "mid")
check(next(da.Vacation.Trips) == nil and da.Vacation.Count == 1 and da.Cash == cash, "early return: nothing gained, nobody lost")
da.Influencers.low = nil
act(a, "Send", "mid", "couch")
check(next(da.Vacation.Trips) == nil and w.told(a, "stay home and work"), "the last one stays")

-- all three souvenirs = a crate, once
local b, db = join("B")
for _ = 1, 60 do
	act(b, "Send", "low", "couch")
	now += 300
	act(b, "Unpack", "low")
end
check(db.Vacation.Count == 60 and V.HasSet(couch, db.Vacation.Souvenirs) and #pending == 1 and pending[1][3].CrateId == "silver", "set reward once")
check(V.SpotCount(db) == 3, "all suitcases")

----------------------------------------------------------------------
-- Trade-up and the trade window
----------------------------------------------------------------------
act(b, "Send", "mid", "giftshop")
check(V.Home(db, now).mid == nil and V.Home(db, now + 43_200).mid, "lists skip who is away")
for _, file in { "FusionService", "TradeService", "TradeUpService", "ConcertService", "TowerService" } do
	local src = fs.readFile("src/server/Services/" .. file .. ".luau")
	check(src:find("Vacations.IsAway(data, ", 1, true) or src:find("Vacations.Home(data, ", 1, true), file .. " asks who is at home")
end
check(VS.ReturnAll(b) == 1 and not V.IsAway(db, "mid", now), "dev button")

----------------------------------------------------------------------
-- Leaving, coming back, broken saves
----------------------------------------------------------------------
local c, dc = join("C")
act(c, "Send", "best", "couch")
local saved = V.Clean(dc.Vacation, now)
check(saved.Trips.best.Back == dc.Vacation.Trips.best.Back and V.Clean(saved, now).Trips.best, "survives a save")
dc.Vacation = saved
now += 100_000
step(c)
check(w.told(c, "is back from Couch Island") and placed(c) == "best,mid", "back after a long time offline")

local bad = V.Clean({ Trips = {
	x = { Dest = "couch", Id = "mrfeast", Start = now, Back = now + 1e12, Seed = 0 / 0 },
	y = { Dest = "narnia", Id = "mrfeast", Start = now, Back = now + 100 },
	z = { Dest = "couch", Start = "a" }, q = 7,
}, Souvenirs = { couch_coin = 2.7, nope = 4, couch_chip = -1 }, Count = -5, Sets = { couch = 1, narnia = true } }, now)
check(bad.Trips.x.Back == now + 300 and not bad.Trips.y and not bad.Trips.z and not bad.Trips.q, "a broken save keeps nobody away")
check(bad.Souvenirs.couch_coin == 2 and not bad.Souvenirs.nope and not bad.Souvenirs.couch_chip and bad.Count == 0 and not bad.Sets.narnia, "broken numbers")
check(V.Clean(nil, now).Count == 0 and V.Clean(5, now).Trips, "nothing at all")

-- offline cash: the piece of DataService that adds it up
local src = fs.readFile("src/server/Services/DataService.luau")
local from = assert(src:find("local function grantOfflineIncome", 1, true))
local to = assert(src:find("\n-- Snapshot\n", from, true))
local earned: any = nil
local d, dd = join("D")
local sessions = { [d] = { Data = dd, OfflineSeconds = 1000 } }
dd.Pending, dd.TotalEarned = 0, 0
dd.Vacation = { Trips = { best = { Dest = "couch", Id = "mrfeast", Mutation = "Normal", Start = now - 1000, Back = now - 700, Seed = 1 } }, Souvenirs = {}, Count = 0, Sets = {} }
luau.load(src:sub(from, to) .. "\ngrantOfflineIncome(PLAYER)", { debugName = "offline", injectGlobals = true, environment = {
	PLAYER = d, sessions = sessions, PASSES_WAIT_SECONDS = 0, os = w.env.os, math = math, Vacations = V, Config = Config,
	isFiniteNumber = function(n) return type(n) == "number" end, offlineCap = function() return 1e12 end,
	safeGet = function(s, f, ...) return true, w.registry[s][f](...) end, DataService = { Push = function() end },
	Remotes = { Event = function() return { FireClient = function(_, _, n) earned = n end } end },
} })()
local away, home = IS.GetIncomePerSecond(d, now - 1000), IS.GetIncomePerSecond(d, now)
check(away < home and earned == math.floor((300 * away + 700 * home) * Config.Game.OfflineIncomeRate), `offline cash {earned}`)

check(w.warnings == 0, "warnings")
print(if failed == 0 then "vacation_test: OK" else `vacation_test: {failed} failed`)
process.exit(if failed == 0 then 0 else 1)
