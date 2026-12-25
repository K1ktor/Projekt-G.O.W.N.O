-- StarHopPlan: geometry and pure rules of the star hop on Cheese Moon, shared by StarHopService, UI/StarHop,
-- IslandDecor/CheeseMoonDecor (it builds the pads) and tests/star_hop_test.
-- Numbers live in Config.StarHop. Offsets are studs from the island centre; the bridge comes from -Z.
--
-- Six pads in a ring and one in the middle. The stars hang exactly on the curve of a hop from pad to pad,
-- so they show the way.
local Config = require(script.Parent.Config)

local C = Config.StarHop

local Plan = {}

Plan.Middle = Vector3.new(0, 0, 76)
Plan.Ring = 50 -- studs from the middle to the ring pads = also from pad to pad
Plan.PadRadius = 7.5
Plan.PadTop = 1.6
Plan.Start = Vector3.new(0, 0, 0)
Plan.StartRadius = 8
Plan.Area = 82 -- radius around the middle that stays free of props
Plan.Drop = Vector3.new(0, 0, -26) -- where prizes land

Plan.GRAVITY = 196.2

Plan.Pads = {} :: { Vector3 } -- 1..6 = ring, the first one is next to the start; 7 = middle
for k = 0, 5 do
	local a = math.rad(-90 + k * 60)
	table.insert(Plan.Pads, Plan.Middle + Vector3.new(math.cos(a), 0, math.sin(a)) * Plan.Ring)
end
table.insert(Plan.Pads, Plan.Middle)

-- height of the body over the pad t seconds after the bounce
function Plan.Height(t: number): number
	return C.PadSpeed * t - Plan.GRAVITY * C.Gravity * t * t / 2
end

-- s in the air until you are back at the height of the pads
Plan.HopSeconds = 2 * C.PadSpeed / (Plan.GRAVITY * C.Gravity)

local function onHop(from: Vector3, to: Vector3, part: number): Vector3
	local at = from:Lerp(to, part)
	local t = (to - from).Magnitude * part / Config.Game.NormalWalkSpeed
	return Vector3.new(at.X, Plan.PadTop + 3 + Plan.Height(t), at.Z)
end

Plan.Stars = {} :: { Vector3 }
for k = 1, 6 do
	for _, part in { 0.25, 0.5, 0.75 } do
		table.insert(Plan.Stars, onHop(Plan.Pads[k], Plan.Pads[k % 6 + 1], part))
	end
end
for _, k in { 1, 3, 5 } do -- three ways into the middle
	for _, part in { 0.35, 0.65 } do
		table.insert(Plan.Stars, onHop(Plan.Pads[k], Plan.Pads[7], part))
	end
end

-- did a body that moved from a to b pass this star?
function Plan.Passed(a: Vector3, b: Vector3, star: Vector3): boolean
	local d = b - a
	local part = if d.Magnitude < 0.01 then 0 else math.clamp((star - a):Dot(d) / d:Dot(d), 0, 1)
	return (a + d * part - star).Magnitude < C.Reach
end

function Plan.PadAt(at: Vector3): number?
	for i, pad in Plan.Pads do
		if Vector3.new(at.X - pad.X, 0, at.Z - pad.Z).Magnitude < Plan.PadRadius and at.Y < Plan.PadTop + 5 then
			return i
		end
	end
	return nil
end

function Plan.OnStart(at: Vector3): boolean
	return Vector3.new(at.X - Plan.Start.X, 0, at.Z - Plan.Start.Z).Magnitude < Plan.StartRadius and at.Y > -3 and at.Y < 9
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
