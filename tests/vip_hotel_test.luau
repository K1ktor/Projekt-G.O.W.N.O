-- Meow Palace elevator: can every floor be survived and robbed, does greed cost something, loot balance and
-- the whole server flow on a fake Roblox. Run from the repo root with Lune: `lune run tests/vip_hotel_test`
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

local CENTER = V3.new(390, 70, 1000)
local w = Game.new({ Id = "vip", Name = "Billionaire Bay", MinLevel = 0, Center = CENTER, HalfX = 170, HalfZ = 150 })
local Config, Plan = w.load("Config"), w.load("HotelPlan")
local C = Config.VipHotel

----------------------------------------------------------------------
-- Floors: a bot that knows the pattern walks on a grid through time
----------------------------------------------------------------------
local CELL, DT = 4, 4 / C.WalkSpeed
local STEPS = math.floor(C.Open / DT)
local COLS, ROWS = 21, 18 -- x -40..40, z -2..66
local function cellAt(x: number, z: number): number
	return math.clamp(math.round((z + 2) / CELL), 0, ROWS - 1) * COLS + math.clamp(math.round((x + 40) / CELL), 0, COLS - 1)
end
-- earliest step (nil = never) at which each cell can be reached unhurt from `start` at step `from`
local function explore(route: any, level: number, seed: number, start: number, from: number): { [number]: number }
	local seen, front = { [start] = from }, { [start] = true }
	local jumpable = route.Floor == "disco" or route.Floor == "vacuum"
	for step = from + 1, STEPS do
		local hazards = Plan.Hazards(route.Floor, level, route.Mod, seed, step * DT)
		local nextFront = {}
		for cell in front do
			local cx, cz = cell % COLS, cell // COLS
			for dx = -1, 1 do
				for dz = -1, 1 do
					local nx, nz = cx + dx, cz + dz
					if (dx == 0 or dz == 0) and nx >= 0 and nx < COLS and nz >= 0 and nz < ROWS then
						local to = nz * COLS + nx
						if nextFront[to] == nil then
							local x, z = nx * CELL - 40, nz * CELL - 2
							local safe = true
							for _, h in hazards do
								if h.Y1 >= 3 or not jumpable then
									safe = safe and not Plan.HitBy(h, x, 0, z, 0)
								end
							end
							nextFront[to] = safe
							if safe and not seen[to] then
								seen[to] = step
							end
						end
					end
				end
			end
		end
		front = {}
		for cell, ok in nextFront do
			if ok then front[cell] = true end
		end
	end
	return seen
end

local door = cellAt(0, -2)
local FLOORS = { luggage = 2, golf = 2, vacuum = 2, steam = 4, paparazzi = 4, disco = 4, cakes = 5, gallery = 5, penthouse = 6 }
for id, level in FLOORS do
	local runs, robbed, blind, reached, spots = 0, 0, 0, 0, 0
	for seed = 1, 12 do
		for _, mod in { false, "Turbo" } do
			local route = { Floor = id, Mod = mod or nil }
			if mod and id == "penthouse" then continue end
			runs += 1
			local seen = explore(route, level, seed, door, 0)
			local gemBack = false
			for _, l in Plan.Loot(id, level, route.Mod, seed) do
				spots += 1
				local step = seen[cellAt(l.X, l.Z)]
				if step then
					reached += 1
					if (l.Kind == "Gem" or l.Kind == "Crown") and explore(route, level, seed, cellAt(l.X, l.Z), step)[door] then
						gemBack = true
					end
				end
			end
			if gemBack then robbed += 1 end
			-- running to the far wall and back without looking
			local alive = true
			for step = 0, math.floor(140 / CELL) do
				local z = if step * CELL <= 66 then step * CELL else 132 - step * CELL
				if z > 6 and Plan.Hit(id, level, route.Mod, seed, step * DT, (seed % 5 - 2) * 14, 0, z, 0.5) then alive = false end
			end
			if alive then blind += 1 end
		end
	end
	print(("%-10s floor %d: far treasure and back %d/%d, loot reachable %d/%d, blind sprint survives %d"):format(id, level, robbed, runs, reached, spots, blind))
	check(robbed >= runs * 0.9, id .. ": the far treasure is out of reach")
	check(reached >= spots * 0.95, id .. ": loot out of reach")
	check(blind <= runs * 0.4, id .. ": no danger at all")
end
-- soda: every donut can be reached by jumps (0.5 s in the air at walking speed)
do
	local jump = 2 * C.JumpPower / 196.2 * C.WalkSpeed
	local ok = { }
	for i, p in Plan.SodaPads do ok[i] = p.Z - Plan.PadRadius - Plan.SodaEdge < jump end
	for _ = 1, 6 do
		for i, p in Plan.SodaPads do
			for j, q in Plan.SodaPads do
				if ok[j] and (p - q).Magnitude - 2 * Plan.PadRadius < jump * 0.75 then ok[i] = true end
			end
		end
	end
	for i in Plan.SodaPads do check(ok[i], "donut " .. i .. " can't be reached") end
	check(not Plan.Hit("soda", 3, nil, 1, 5, 0, 2, 38, 0) and Plan.Hit("soda", 3, nil, 1, 5, 0, 0, 38, 0), "donuts are dry, soda is wet")
end
-- the elevator itself is always safe
for id in Plan.Floors do
	for seed = 1, 8 do
		for t = 0, C.Open, 0.1 do
			for x = -12, 12, 6 do
				if Plan.Hit(id, 5, "Turbo", seed, t, x, 0, -1.5, 0) then
					check(false, id .. " reaches into the elevator")
				end
			end
		end
	end
end

----------------------------------------------------------------------
-- Routes and gold
----------------------------------------------------------------------
local kinds, mods, best, near = {}, 0, 0, 0
local N = 400
for seed = 1, N do
	local route = Plan.Route(seed)
	check(#route == #C.Danger and route[#route].Floor == "penthouse", "six floors, the cat on top")
	local names, used = {}, {}
	for level, r in route do
		check(not used[r.Floor], "a floor comes twice")
		used[r.Floor] = true
		table.insert(names, r.Floor)
		if r.Mod then mods += 1 end
		local loot = Plan.Loot(r.Floor, level, r.Mod, seed)
		for i, l in loot do
			best += l.Value
			if l.Z < 36 then near += l.Value end
			check(math.abs(l.X) < Plan.RoomHalfX - 3 and l.Z > 6 and l.Z < Plan.RoomDepth - 3, "loot in the wall")
			for j = i + 1, #loot do check((l.X - loot[j].X) ^ 2 + (l.Z - loot[j].Z) ^ 2 > 36, r.Floor .. ": loot on top of loot") end
		end
	end
	kinds[table.concat(names, ",")] = true
end
local different = 0
for _ in kinds do different += 1 end
print(("%d runs: %d different routes, %.1f surprises per run, gold: careful %.0f, everything %.0f"):format(N, different, mods / N, near / N, best / N))
check(different > 60, "runs feel the same")
local careful, all = Plan.Crates(near / N), Plan.Crates(best / N)
check(careful >= 2 and careful < #C.Prizes, "staying near the doors gives some crates, not all of them")
check(all == #C.Prizes, "robbing everything gives the most")
check((select(1, Plan.Crates(0))) == 0 and select(2, Plan.Crates(0)) == C.Prizes[1], "no gold, no crate")

-- slide: smooth, always down, ends in the pool
local last = nil
for i = 0, 200 do
	local pos = Plan.Slide(i / 200)
	if last then
		check((pos - last).Magnitude * 200 / C.SlideSeconds < 130, "slide jumps at " .. i / 200)
		check(pos.Y < last.Y + 0.5, "slide goes up at " .. i / 200)
	end
	last = pos
end
check((last - Plan.Pool).Magnitude < 12, "slide ends in the pool")

----------------------------------------------------------------------
-- The server: lobby, ride, gold, slide, shut out, leaving
----------------------------------------------------------------------
local rides: { [any]: any }, sent: { [any]: { string } } = {}, {}
local TIER = Config.VipFerry.Tiers[1]
w.registry.VipFerryService = {
	OnTrip = function() return true end,
	HasRide = function(_, p) return rides[p] ~= nil end,
	UseRide = function(_, p) local t = rides[p] rides[p] = nil return t end,
	RollCrate = function() return "gold" end,
	SendCrates = function(_, p, _, ids) sent[p] = sent[p] or {} for _, id in ids do table.insert(sent[p], id) end end,
	DevVisit = function(_, p) rides[p] = TIER end,
}
local removing: { any } = {}
w.registry.DataService.Removing = { Connect = function(_, fn) table.insert(removing, fn) end }
local S = w.load("VipHotelService")
S:Init()
local state = w.replicated:FindFirstChild("VipHotelState")
check(state ~= nil and state:GetAttribute("Phase") == "Lobby", "starts in the lobby")

local LOBBY = CENTER + Plan.Origin + V3.new(0, 3, -10)
local SUITE = CENTER + Plan.Origin + V3.new(0, Plan.SuiteY + 3, 0)
local function guest(name: string, at: any): any
	local p = w.player(name, at)
	local hum, root = p.Character:FindFirstChild("Humanoid"), p.Character:FindFirstChild("HumanoidRootPart")
	p.Parent, p.Character.Parent = w.players, w.workspace
	hum.HipHeight, hum.WalkSpeed, hum.JumpPower, root.Size = 2, 16, 50, V3.new(2, 2, 1)
	rides[p] = TIER
	return p
end
local function phase(): string return state:GetAttribute("Phase") end
local function waitFor(name: string, each: any?)
	for _ = 1, 400 do
		if phase() == name then return end
		w.run(S, 0.1, each)
	end
	check(false, "never reached " .. name)
end
local function fx(p: any, kind: string): any
	for _, f in w.fired do if f[1] == "HotelFx" and f[2] == p and f[3] == kind then return f end end
	return nil
end

local ann, bob, eve = guest("Ann", LOBBY), guest("Bob", LOBBY + V3.new(4, 0, 0)), guest("Eve", CENTER)
rides[eve] = nil
S._seed(7)
w.run(S, 1)
check(phase() == "Lobby" and state:GetAttribute("Boarding") > w.clock, "countdown when somebody steps in")
w.run(S, 3)
check(phase() == "Ride" and state:GetAttribute("Level") == 1, "leaves early when everybody with a ticket is in")
check(ann:GetAttribute("InHotel") and w.at(ann).Y > SUITE.Y - 1 and not rides[ann], "riders are in the suite and paid with their ride")
check(not eve:GetAttribute("InHotel") and S.Refusal(ann) and not S.Refusal(eve), "others stay outside; no teleport from the ride")
rides[eve] = TIER
w.move(eve, LOBBY)

-- first ride has no slide; standing at the hatch does nothing
w.move(ann, SUITE + V3.new(0, 0, -Plan.CabDepth - 2))
w.run(S, 3)
check(ann:GetAttribute("InHotel") and not ann:GetAttribute("HotelSlide"), "no way out before the first floor")
w.move(ann, SUITE + V3.new(0, 0, -10))

local function floorLoot(): { any }
	return Plan.Loot(state:GetAttribute("Floor"), state:GetAttribute("Level"), state:GetAttribute("Mod"), state:GetAttribute("Seed"))
end
-- visits every piece for one step, then goes back in (server-side teleports, so traps may hit in between)
local function robEverything(p: any)
	for _, l in floorLoot() do
		w.move(p, SUITE + V3.new(l.X, l.Y, l.Z))
		w.run(S, 0.1)
	end
	w.move(p, SUITE + V3.new(0, 0, -10))
	w.run(S, 0.1)
end

waitFor("Open")
robEverything(ann)
local afterOne = ann:GetAttribute("HotelGold")
check(afterOne > 0 and bob:GetAttribute("HotelGold") == 0, "gold is personal")
w.move(ann, SUITE + V3.new(floorLoot()[1].X, floorLoot()[1].Y, floorLoot()[1].Z))
w.run(S, 0.1)
check(ann:GetAttribute("HotelGold") <= afterOne, "a coin counts once")
w.move(ann, SUITE + V3.new(0, 0, -10))
-- a trap hurts
local before = ann:GetAttribute("HotelGold")
for _ = 1, 60 do
	if fx(ann, "Hit") then break end
	local t = w.clock + 0.1 - state:GetAttribute("StartAt") - 0.12
	for _, h in Plan.Hazards(state:GetAttribute("Floor"), 1, state:GetAttribute("Mod"), 7, t) do
		if h.Hot and h.Z > 4 then w.move(ann, SUITE + V3.new(h.X, 0, h.Z)) break end
	end
	w.run(S, 0.1)
end
check(fx(ann, "Hit") ~= nil, "traps are checked on the server")
w.move(ann, SUITE + V3.new(0, 0, -10))
-- Bob dawdles outside
w.move(bob, SUITE + V3.new(38, 0, 40))
waitFor("Ride")
check(fx(bob, "Left") and bob:GetAttribute("HotelSlide") and not sent[bob], "shut out = down the slide, no crate without gold")
check(state:GetAttribute("Level") == 2 and ann:GetAttribute("InHotel") and not ann:GetAttribute("HotelSlide"), "Ann rides on")
w.run(S, 0.2)
check(S.Refusal(bob) ~= nil, "no teleport while sliding")
waitFor("Open")
check(not bob:GetAttribute("InHotel") and (w.at(bob) - CENTER - Plan.Pool).Magnitude < 14, "the slide ends in the pool")
check(not bob.Character:FindFirstChild("HumanoidRootPart").Anchored, "and lets go")
robEverything(ann)
waitFor("Ride")
local gold = ann:GetAttribute("HotelGold")
check(gold >= C.Prizes[1], "two floors are enough for a crate, got " .. gold)
w.run(S, 2)
w.move(ann, SUITE + V3.new(0, 0, -Plan.CabDepth - 2))
w.run(S, 0.1)
check(fx(ann, "Bank") and sent[ann] and #sent[ann] == (Plan.Crates(gold)), "the slide turns gold into crates")
check(string.find(state:GetAttribute("Record") or "", "Ann", 1, true), "record of the day")
w.run(S, 0.2)
check(phase() == "Lobby", "nobody left inside: the elevator comes back")

-- all the way up, with the crown
S._seed(11)
w.move(eve, LOBBY)
waitFor("Open")
for lvl = 1, #C.Danger do
	check(state:GetAttribute("Level") == lvl, "floor by floor")
	robEverything(eve)
	if lvl < #C.Danger then
		waitFor("Ride")
		waitFor("Open")
	end
end
check(state:GetAttribute("Floor") == "penthouse" and eve:GetAttribute("HotelCrown") == true, "the crown is on the last floor")
waitFor("Lobby")
check(sent[eve] and sent[eve][#sent[eve]] == TIER.Jackpot, "the crown is the jackpot crate")
w.run(S, C.SlideSeconds + 1)
check(not eve:GetAttribute("InHotel") and not eve:GetAttribute("HotelSlide") and not eve.Character:GetAttribute("InHotel"), "clean state after the ride")

-- leaving the game in the elevator keeps the same share as being shut out; dying loses the gold
sent = {}
S._seed(7)
rides[ann], rides[bob] = TIER, TIER
w.move(ann, LOBBY)
w.move(bob, LOBBY)
waitFor("Open")
robEverything(ann)
waitFor("Ride")
waitFor("Open")
robEverything(ann)
gold = ann:GetAttribute("HotelGold")
for _, fn in removing do fn(ann, {}) end
w.kick(ann)
check(#(sent[ann] or {}) == (Plan.Crates(math.floor(gold * C.LeftKeep))), "leaving the game saves half of the gold")
bob.Character:FindFirstChild("Humanoid").Health = 0
w.run(S, 0.3)
check(not bob:GetAttribute("InHotel") and not sent[bob] and phase() == "Lobby", "dying ends the ride")

-- dev console
check(S.ForceStart(eve) == true, "dev start")
check(phase() == "Ride" and eve:GetAttribute("InHotel"), "dev start leaves at once")
waitFor("Open")
check(S.ForceStart(eve) == true and phase() == "Ride" and eve:GetAttribute("InHotel"), "again in the middle of a ride")
w.run(S, 1)
check(eve:GetAttribute("InHotel"), "still inside")
check(w.warnings == 0, "no warnings")

print(if failed == 0 then "OK" else failed .. " failed")
process.exit(if failed == 0 then 0 else 1)
