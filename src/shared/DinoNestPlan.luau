-- DinoNestPlan: geometry and pure rules of the Dino Jungle nest heist, shared by DinoNestService, UI/DinoNest,
-- IslandDecor/DinoJungleDecor (it builds the den) and tests/dino_nest_test. Numbers live in Config.DinoNest.
--
-- Offsets are studs from the island centre. The den is a ring of rocks around a sleeping T-Rex. It opens to the
-- north (+Z); the gaps are for people, cars do not fit.
local Config = require(script.Parent.Config)

local C = Config.DinoNest

local Plan = {}

Plan.Den = Vector3.new(0, 0, -100) -- middle of the ring
Plan.Radius = 88
Plan.Nest = Vector3.new(0, 0, -90)
Plan.NestRadius = 17
Plan.NestHeight = 2.4 -- the twigs the eggs stand on
Plan.Rex = Vector3.new(0, 0, -160) -- hips; it faces +Z, the head sleeps right behind the nest
Plan.Exit = Vector3.new(0, 4, 8) -- a caught player lands here, in front of the gate
Plan.Drop = Vector3.new(0, 0, 4) -- stolen eggs hatch near here
-- where the eggs lie, the golden one last (closest to the teeth)
Plan.EggSpots = {
	Vector3.new(-10, 0, -88),
	Vector3.new(0, 0, -80),
	Vector3.new(10, 0, -88),
	Vector3.new(0, 0, -97),
}

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

function Plan.InDen(center: Vector3, pos: Vector3): boolean
	return flat(pos - center - Plan.Den).Magnitude < Plan.Radius and pos.Y > center.Y - 10 and pos.Y < center.Y + 40
end

function Plan.Moved(from: Vector3, to: Vector3): boolean
	return flat(to - from).Magnitude > C.MoveTolerance
end

-- roll = 0..1; how long one nap / one look lasts
function Plan.SleepSeconds(roll: number): number
	return C.SleepMin + (C.SleepMax - C.SleepMin) * roll
end
function Plan.LookSeconds(roll: number): number
	return C.LookMin + (C.LookMax - C.LookMin) * roll
end

function Plan.PickCrate(crates: { [string]: number }, roll: number): string
	local ids, total = {}, 0
	for id, w in crates do
		table.insert(ids, id)
		total += w
	end
	table.sort(ids)
	local x = roll * total
	for _, id in ids do
		x -= crates[id]
		if x < 0 then
			return id
		end
	end
	return ids[#ids]
end

return Plan
