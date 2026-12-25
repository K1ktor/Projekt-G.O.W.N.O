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

print(if failed == 0 then "OK" else failed .. " failed")
process.exit(if failed == 0 then 0 else 1)
