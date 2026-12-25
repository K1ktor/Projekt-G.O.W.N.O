-- Hidden golden phones: places, rewards and the server flow on a fake Roblox.
-- Run from the repo root with Lune: `lune run tests/golden_phone_test`
-- (whether a player can walk to every phone was checked on the offline map build, see ARCHITECTURE.md)
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local Game = require("./lib/island_game")
local V3 = roblox.Vector3

local failed = 0
local function check(ok: any, msg: string)
	if not ok then
		failed += 1
		print("FAIL " .. msg)
	end
end

local w = Game.new({ Id = "hub", Name = "Creator Island", MinLevel = 0, Center = V3.new(0, 0, 0), HalfX = 900, HalfZ = 340 })
local Config, Plan = w.load("Config"), w.load("GoldenPhonePlan")
local C = Config.GoldenPhones

----------------------------------------------------------------------
-- Places + config
----------------------------------------------------------------------
check(Plan.Total == 30, "30 phones")
for _, island in Plan.Islands do
	check(C.CashMin[island.Zone], "cash for " .. island.Zone)
	check(Plan.CountIn(island.Zone) == #island.Spots, "count of " .. island.Zone)
	for i, a in island.Spots do
		for j = i + 1, #island.Spots do
			local b = island.Spots[j]
			check(math.abs(a[1] - b[1]) + math.abs(a[2] - b[2]) > 70, "phones of one island are apart")
		end
	end
end
local all
for _, def in Config.Achievements.List do
	if def.Id == "phones_all" then all = def end
end
check(all and all.Min == Plan.Total and string.find(all.Desc, tostring(Plan.Total)), "the trophy asks for every phone")
local sum = 0
for id, zone in Plan.ZoneOf do sum += C.CashMin[zone] end
check(sum < 300_000, "all phones together are pocket money next to the crates of the last island")
for _, r in C.SetRewards do
	check(r.Kind == "Cash" or not Config.Crates[r.CrateId].RobuxProduct, "no Robux crate for free")
end

-- the nearest free ground wins, nothing free = nil
local at = V3.new(100, 5, 50)
check(Plan.Resolve(at, function(p) return p end) == at, "free spot stays")
local moved = Plan.Resolve(at, function(p) return if (p - at).Magnitude > 5 then p else nil end)
check(moved and math.abs((moved - at).Magnitude - 6) < 0.01, "blocked spot moves to the first free ring")
check(Plan.Resolve(at, function() return nil end) == nil, "no ground")

----------------------------------------------------------------------
-- Server flow
----------------------------------------------------------------------
local saves: any, pending: any, pushes = {}, {}, 0
w.registry.DataService.Get = function(_, p) return if p.noData then nil else saves[p] end
w.registry.DataService.QueuePush = function() pushes += 1 end
w.registry.MapService.CanEnter = function(_, p, zone) return zone == "hub" or p.level >= 50 end
w.registry.MissionService = { AddPending = function(_, p, _, reward) table.insert(pending, { p, reward }) return true end }
local service = w.load("GoldenPhoneService")
local n = 0
for id in Plan.ZoneOf do
	n += 1
	service._spots[id] = V3.new(n * 100, 10, 0)
end
local far = V3.new(-500, 10, 0)
local a, b = w.player("A", far, 1), w.player("B", far, 100)
saves[a], saves[b] = {}, {}

service._step()
check(not next(w.fired), "nothing far away")
w.move(a, service._spots.hub_1 + V3.new(C.Reach - 1, 0, 0))
a.noData = true
service._step()
check(#w.fired == 0, "nothing before the save is loaded")
a.noData = nil
service._step()
service._step()
check(#w.fired == 1 and w.fired[1][1] == "GoldenPhoneFound" and w.fired[1][3] == "hub_1", "found once")
check(w.cash[a] == 6_000 and w.fame[a] == C.Fame, "a minute of income + Fame, got " .. tostring(w.cash[a])) -- income 100/s in the fake
check(saves[a].GoldenPhones.hub_1 == true and next(saves[b]) == nil, "saved for the finder only")
w.move(b, service._spots.hub_1)
service._step()
check(saves[b].GoldenPhones.hub_1, "the same phone waits for everybody else")

w.move(a, service._spots.hub_2 + V3.new(0, C.ReachY + 1, 0))
service._step()
check(not saves[a].GoldenPhones.hub_2, "not from high above")
w.move(a, service._spots.cloud_1)
service._step()
check(not saves[a].GoldenPhones.cloud_1, "not on a locked island")
w.move(b, service._spots.hub_2)
b.Character:FindFirstChildOfClass("Humanoid").Health = 0
service._step()
check(not saves[b].GoldenPhones.hub_2, "not when knocked out")
b.Character:FindFirstChildOfClass("Humanoid").Health = 100

for id, pos in service._spots do
	check(#pending == 0 or Plan.Count(saves[b].GoldenPhones) == Plan.Total, "no set prize early")
	w.move(b, pos)
	service._step()
end
check(Plan.Count(saves[b].GoldenPhones) == Plan.Total and saves[b].GoldenPhoneSet, "full set")
check(#pending == #C.SetRewards and pending[1][1] == b and w.told(b, "ALL GOLDEN PHONES"), "set prize")
check(w.cash[b] >= 30 * 6_000, "every phone paid")

-- the dev console starts over; the set prize is not paid again
service.DevNext(b)
check(Plan.Count(saves[b].GoldenPhones) == 0, "start over")
for _, pos in service._spots do
	w.move(b, pos)
	service._step()
end
check(Plan.Count(saves[b].GoldenPhones) == Plan.Total and #pending == #C.SetRewards, "the set pays once")
check(Plan.Count({ hub_1 = true, removed_9 = true }) == 1 and Plan.Count(nil) == 0, "unknown ids don't count")
check(w.warnings == 0, "no warnings")

print(if failed == 0 then "golden_phone_test: OK" else failed .. " failed")
process.exit(if failed == 0 then 0 else 1)
