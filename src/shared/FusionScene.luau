--!strict
-- FusionScene: the fusion machine show as pure functions of the time since the lever was pulled. UI/Fusion draws it,
-- FusionService only knows how long it takes. Studs in the machine's own space: origin on the floor in the middle,
-- +Z = front, +X = the lever side (attribute "MachineCF" of the base layer "fusion", built by BaseBuilder).
local FusionScene = {}

FusionScene.FLOOR = 1.35 -- where the figures stand
FusionScene.TUBE_X = 7.35 -- the two tubes stand at -TUBE_X (side A) and +TUBE_X (side B)
FusionScene.CORE_Y = 6 -- middle of the chamber

-- timeline (s)
FusionScene.SPIN = 0.35
FusionScene.SUCK = 2
FusionScene.MIX = 3
FusionScene.BOOM = 4.3
FusionScene.CARD = 5.7 -- the owner's result screen
FusionScene.DONE = 8 -- the hybrid leaves for its stand

local function span(t: number, a: number, b: number): number
	return math.clamp((t - a) / (b - a), 0, 1)
end

local function outBack(u: number): number
	local x = u - 1
	return 1 + 2.7 * x ^ 3 + 1.7 * x ^ 2
end

export type Pose = { Position: Vector3, Yaw: number, Scale: number }

-- a parent (side = -1 or 1): spins up in its tube, then is sucked over the top into the chamber. nil = gone
function FusionScene.Parent(t: number, side: number): Pose?
	if t >= FusionScene.MIX + 0.05 then
		return nil
	end
	local spin = span(t, FusionScene.SPIN, FusionScene.MIX)
	local u = span(t, FusionScene.SUCK, FusionScene.MIX) ^ 1.6
	local lift = 0.9 * span(t, FusionScene.SPIN, FusionScene.SUCK) ^ 2
	return {
		Position = Vector3.new(
			side * FusionScene.TUBE_X * (1 - u),
			FusionScene.FLOOR + lift + (FusionScene.CORE_Y - FusionScene.FLOOR - lift) * u + 5 * math.sin(math.pi * u),
			0
		),
		Yaw = side * spin * spin * 34,
		Scale = 1 - 0.88 * u,
	}
end

-- the hybrid in the chamber, nil = not there yet
function FusionScene.Child(t: number): Pose?
	if t < FusionScene.BOOM then
		return nil
	end
	local u = span(t, FusionScene.BOOM, FusionScene.BOOM + 0.45)
	return {
		Position = Vector3.new(0, FusionScene.FLOOR, 0),
		Yaw = (1 - u) ^ 2 * 12,
		Scale = math.max(0.05, outBack(u)),
	}
end

-- the glowing ball in the chamber: size in studs (0 = off) and 0..1 between the two colours
function FusionScene.Core(t: number): (number, number)
	if t < FusionScene.SPIN then
		return 0, 0
	end
	local grow = 1.2 * span(t, FusionScene.SPIN, FusionScene.SUCK) + 3.2 * span(t, FusionScene.SUCK, FusionScene.BOOM)
	local wobble = 1 + 0.22 * span(t, FusionScene.MIX, FusionScene.BOOM) * math.sin(t * 38)
	local fade = 1 - span(t, FusionScene.BOOM, FusionScene.BOOM + 0.2)
	return grow * wobble * fade, 0.5 + 0.5 * math.sin(t * t * 3)
end

-- shock wave after the boom: radius in studs and transparency, nil = none
function FusionScene.Wave(t: number): (number?, number)
	local u = span(t, FusionScene.BOOM, FusionScene.BOOM + 0.6)
	if u <= 0 or u >= 1 then
		return nil, 1
	end
	return 3 + 17 * (1 - (1 - u) ^ 3), 0.25 + 0.75 * u
end

-- white screen of the owner (0..1)
function FusionScene.Flash(t: number): number
	if t < FusionScene.BOOM - 0.06 then
		return 0
	end
	return 1 - span(t, FusionScene.BOOM, FusionScene.BOOM + 0.45)
end

-- lever angle in degrees: 0 = up, 100 = pulled
function FusionScene.Lever(t: number): number
	return 100 * (outBack(span(t, 0, 0.3)) - span(t, FusionScene.DONE - 1, FusionScene.DONE))
end

-- the owner's camera, in machine space
function FusionScene.Camera(t: number): (Vector3, Vector3)
	local near = span(t, FusionScene.SUCK, FusionScene.BOOM)
	near = near * near * (3 - 2 * near)
	local shake = 0.25 * span(t, FusionScene.MIX, FusionScene.BOOM) * (1 - span(t, FusionScene.BOOM, FusionScene.BOOM + 0.5))
	local from = Vector3.new(4 - 3 * near + shake * math.sin(t * 71), 8.5 - 1.5 * near + shake * math.sin(t * 57), 22.5 - 8.5 * near)
	return from, Vector3.new(0, 7.2 - 2 * near, 0)
end

return FusionScene
