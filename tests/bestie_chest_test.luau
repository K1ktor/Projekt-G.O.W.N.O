-- Bestie Chest: only two different players on both plates open it, each gets one crate, then a break.
-- Run from the repo root: `lune run tests/bestie_chest_test`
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

local w = Game.new({ Id = "hub", Name = "Creator Island", Center = V3.zero, HalfX = 700, HalfZ = 400, MinLevel = 0 })
local spots = { V3.new(0, 0.3, 0), V3.new(200, 0.3, 0), V3.new(5000, 0.3, 0) }
local crates = {}
w.registry.MapService.GetCrateSpawnPoints = function() return spots end
w.registry.MapService.GetZoneAt = function(_, p) return { Id = if p.X > 1000 then "desert" else "hub" } end
w.registry.CrateService.GetActiveCrates = function() return crates end
local service = w.load("BestieChestService")
local B = w.load("Config").BestieChest
local function chest(): any return w.workspace:FindFirstChild("BestieChest") end
local function wait(seconds: number)
	for _ = 1, seconds / 0.25 do
		w.clock += 0.25
		service._step()
	end
end

local sum = 0
for id, weight in B.Crates do
	check(w.load("Config").Crates[id], "unknown crate " .. id)
	sum += weight
end
check(sum == 100, "chances add up to 100")

pcall(service.Start, service) -- the first wait stops the loop
check(not chest(), "no chest at once")
local a = w.player("A", V3.new(400, 3, 0))
w.clock += B.FirstAfter
service._step()
check(chest(), "the first chest comes")
check(#w.messages == 0, "no message to somebody who is alone")

check(service.ForceChest(a) and chest():GetPivot().Position.X == 200, "a forced one stands next to the player, never on another island")
local plates = {}
for _, p in chest():GetChildren() do
	if p.ClassName == "Part" and p.Size.X < 0.31 and p.Size.X > 0.29 and math.abs(p.Size.Y - B.Reach * 2) < 0.01 then
		table.insert(plates, p.Position)
	end
end
check(#plates == 2, "two plates")
w.move(a, plates[1] + V3.new(0, 3, 0))
wait(B.Hold * 3)
check(chest() and #w.crates == 0 and w.told(a, "Too heavy for one"), "one player can't open it")
local b = w.player("B", plates[1] + V3.new(1, 3, 0))
wait(B.Hold * 3)
check(chest(), "two on one plate don't count")
w.move(b, plates[2] + V3.new(1, 3, 0))
wait(B.Hold - 0.5)
check(chest(), "it takes a moment")
w.move(b, plates[2] + V3.new(30, 3, 0))
wait(1)
w.move(b, plates[2] + V3.new(0, 3, 0))
wait(B.Hold - 0.5)
check(chest(), "stepping off starts the count again")
b.knocked = true
wait(2)
check(chest(), "a knocked player does not help")
b.knocked = false
wait(B.Hold + 0.5)
check(not chest() and #w.crates == 2, "opened together")
check(w.crates[1].Opts.Owner ~= w.crates[2].Opts.Owner, "one crate each")
check(w.fame[a] == B.Fame and w.fame[b] == B.Fame, "fame for both")
wait(B.Interval - 5)
check(not chest(), "a break after it")
wait(10)
check(chest(), "then the next one")
check(service.ForceChest() and #w.workspace:GetChildren() == 1, "never two chests")

w.noRoom = true
w.move(a, V3.new(200, 3, 0))
service.ForceChest(a)
w.move(a, V3.new(200 - 8, 3, 0))
w.move(b, V3.new(200 + 8, 3, 0))
wait(B.Hold + 0.5)
check((w.cash[a] or 0) > 0 and (w.cash[b] or 0) > 0, "no room for crates = cash")
crates = { w.inst("Model"), w.inst("Model") }
for i, m in crates do
	m.PrimaryPart = w.inst("Part", "P", m)
	m.PrimaryPart.CFrame = roblox.CFrame.new(spots[i])
end
check(not service.ForceChest(), "no free place, no chest")
check(w.warnings == 0, "no warnings")

print(if failed == 0 then "bestie_chest_test: OK" else `{failed} failed`)
process.exit(if failed == 0 then 0 else 1)
