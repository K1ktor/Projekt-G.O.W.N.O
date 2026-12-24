-- ColorCrunchPlan: geometry and pure rules of the Candy Land colour floor, shared by ColorCrunchService,
-- UI/ColorCrunch, IslandDecor/CandyLandDecor (it builds the stage) and tests/color_crunch_test.
-- Numbers live in Config.ColorCrunch. Offsets are studs from the island centre.
local Config = require(script.Parent.Config)

local C = Config.ColorCrunch

local Plan = {}

Plan.Stage = Vector3.new(0, 0, -20)
Plan.Deck = 12 -- top of the tiles above the ground
Plan.Size = 8 -- tiles per side
Plan.Tile = 13 -- studs
Plan.Half = Plan.Size * Plan.Tile / 2
Plan.Border = 6 -- solid frame around the tiles: standing on it does not count
Plan.PrizeRadius = 90 -- prize crates stand around the stage, between the stairs
Plan.Count = Plan.Size * Plan.Size

-- centre of tile i (1..Count) from the middle of the stage, y = 0
function Plan.TilePos(i: number): Vector3
	local x, z = (i - 1) % Plan.Size, (i - 1) // Plan.Size
	return Vector3.new((x + 0.5) * Plan.Tile - Plan.Half, 0, (z + 0.5) * Plan.Tile - Plan.Half)
end

-- tiles under a point (`at` = from the middle of the stage). More than one near an edge: `slack` studs of
-- foot over the edge still count, and a player is safe if ANY of them is safe.
function Plan.TilesAt(at: Vector3, slack: number): { number }
	local out = {}
	for i = 1, Plan.Count do
		local d = at - Plan.TilePos(i)
		local reach = Plan.Tile / 2 + slack
		if math.abs(d.X) <= reach and math.abs(d.Z) <= reach then
			table.insert(out, i)
		end
	end
	return out
end

-- longest way anybody on the floor has to the nearest tile of this colour
function Plan.WorstWay(grid: { number }, color: number): number
	local worst = 0
	for i = 1, Plan.Count do
		local best = math.huge
		local from = Plan.TilePos(i)
		for k = 1, Plan.Count do
			if grid[k] == color then
				best = math.min(best, (Plan.TilePos(k) - from).Magnitude)
			end
		end
		worst = math.max(worst, best)
	end
	return worst - Plan.Tile / 2 -- the edge of the tile is enough
end

-- how far a walking player gets before the floor of this round falls, reaction time taken off
function Plan.Reach(round: number): number
	return (C.Rounds[round].Show - C.React) * Config.Game.NormalWalkSpeed
end

-- colours of all tiles + the safe one. Everybody can always make it, wherever they stand.
function Plan.Roll(round: number, rng: () -> number): ({ number }, number)
	local colors = C.Rounds[round].Colors
	local grid: { number } = {}
	local safe = 1
	for _ = 1, 60 do
		for i = 1, Plan.Count do
			grid[i] = (i - 1) % colors + 1
		end
		for i = Plan.Count, 2, -1 do
			local k = math.min(i, math.floor(rng() * i) + 1)
			grid[i], grid[k] = grid[k], grid[i]
		end
		safe = math.min(colors, math.floor(rng() * colors) + 1)
		if Plan.WorstWay(grid, safe) <= Plan.Reach(round) then
			return grid, safe
		end
	end
	-- (practically never) diagonal stripes: the way is always short
	for i = 1, Plan.Count do
		grid[i] = ((i - 1) % Plan.Size + (i - 1) // Plan.Size) % colors + 1
	end
	return grid, safe
end

-- best prize for this many survived rounds, nil = none yet
function Plan.Prize(survived: number): any
	local best = nil
	for _, p in C.Prizes do
		if survived >= p.Rounds then
			best = p
		end
	end
	return best
end

return Plan
