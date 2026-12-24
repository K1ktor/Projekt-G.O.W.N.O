-- BombRunPlan: geometry and pure rules of the Underburn bomb run, shared by BombRunService, UI/BombRun,
-- IslandDecor/UnderburnDecor (it builds the forge, the path and the vault) and tests/bomb_run_test.
-- Numbers live in Config.BombRun. Offsets are studs from the island centre; the bridge comes from -Z.
local Config = require(script.Parent.Config)

local C = Config.BombRun

local Plan = {}

Plan.Forge = Vector3.new(0, 0, -20) -- bombs lie here
Plan.PathFrom = 0
Plan.PathTo = 160
Plan.HalfWidth = 30 -- walls stand on both sides
Plan.Vault = Vector3.new(0, 0, 190)
Plan.Reach = 34 -- this close to the vault the bomb is thrown
Plan.PrizeRadius = 50
Plan.Rows = { 25, 55, 85, 115, 145 } -- fire across the path
Plan.Slots = 3 -- jets per row, always one of them is off
Plan.SlotWidth = Plan.HalfWidth * 2 / Plan.Slots
Plan.RowDepth = 8 -- studs of path a row covers

-- the jet of this row that does NOT burn in beat n. It always moves, by one place at most half of the time.
function Plan.Gap(row: number, beat: number): number
	return (beat * (if row % 2 == 0 then 2 else 1) + row) % Plan.Slots + 1
end

function Plan.Beat(t: number): (number, number)
	return t // C.Beat, t % C.Beat
end

-- does this jet burn now, and will it burn in the next beat
function Plan.Burning(row: number, slot: number, t: number): (boolean, boolean)
	local beat = Plan.Beat(t)
	return Plan.Gap(row, beat) ~= slot, Plan.Gap(row, beat + 1) ~= slot
end

-- which jet (row, slot) is under this point (from the island centre)
function Plan.JetAt(at: Vector3): (number?, number?)
	if math.abs(at.X) >= Plan.HalfWidth then
		return nil, nil
	end
	for row, z in Plan.Rows do
		if math.abs(at.Z - z) <= Plan.RowDepth / 2 then
			return row, math.floor((at.X + Plan.HalfWidth) / Plan.SlotWidth) + 1
		end
	end
	return nil, nil
end

-- is somebody at this point hit? Not in the first moment of a beat, players see the past.
function Plan.Hit(at: Vector3, t: number): boolean
	local row, slot = Plan.JetAt(at)
	if not row or not slot or at.Y > 14 then
		return false
	end
	local _, into = Plan.Beat(t)
	return into > C.Slack and (Plan.Burning(row, slot, t))
end

-- running around the fire does not count: between forge and vault the bomb must stay on the path
function Plan.OffPath(at: Vector3): boolean
	return at.Z > Plan.PathFrom + 6 and at.Z < Plan.PathTo - 6 and math.abs(at.X) > Plan.HalfWidth + 3
end

function Plan.Health(players: number): number
	return math.clamp(C.Base + C.PerPlayer * (players - 1), C.Base, C.Max)
end

function Plan.Prize(count: number): any
	local best = nil
	for _, p in C.Prizes do
		if count >= p.Count then
			best = p
		end
	end
	return best
end

return Plan
