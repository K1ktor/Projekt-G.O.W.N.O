-- PhotoCamera: where the photo mode camera may stand (pure maths, no services; test: lune run tests/photo_camera_test).
-- It orbits a point near the player. The point and the camera stay in sight of the player's head and within REACH of it,
-- so the photo mode never shows more than the normal camera does (Roblox lets players zoom out to 128 studs).
local PhotoCamera = {}

PhotoCamera.REACH = 24 -- camera to head, studs
PhotoCamera.MIN_DIST = 4
PhotoCamera.MAX_DIST = 20
PhotoCamera.MAX_PAN = 8 -- orbited point to head
local MAX_PITCH = math.rad(78)

export type State = { Yaw: number, Pitch: number, Dist: number, Pan: Vector3 }
type Cast = (from: Vector3, to: Vector3) -> Vector3 -- the last free point on the way
type Allowed = (pos: Vector3) -> boolean

local function short(v: Vector3, max: number): Vector3
	return if v.Magnitude > max then v.Unit * max else v
end

function PhotoCamera.New(look: Vector3, dist: number): State
	return {
		Yaw = math.atan2(-look.X, -look.Z),
		Pitch = math.clamp(math.asin(math.clamp(look.Y, -1, 1)), -MAX_PITCH, MAX_PITCH),
		Dist = math.clamp(dist, PhotoCamera.MIN_DIST, PhotoCamera.MAX_DIST),
		Pan = Vector3.new(),
	}
end

function PhotoCamera.Rotation(s: State): CFrame
	return CFrame.Angles(0, s.Yaw, 0) * CFrame.Angles(s.Pitch, 0, 0)
end

function PhotoCamera.Orbit(s: State, yaw: number, pitch: number)
	s.Yaw = (s.Yaw + yaw) % (2 * math.pi)
	s.Pitch = math.clamp(s.Pitch + pitch, -MAX_PITCH, MAX_PITCH)
end

function PhotoCamera.Zoom(s: State, factor: number)
	s.Dist = math.clamp(s.Dist * factor, PhotoCamera.MIN_DIST, PhotoCamera.MAX_DIST)
end

-- moves the orbited point sideways and up/down, as seen on the screen
function PhotoCamera.Move(s: State, right: number, up: number)
	local rot = PhotoCamera.Rotation(s)
	s.Pan = short(s.Pan + rot.RightVector * right + rot.UpVector * up, PhotoCamera.MAX_PAN)
end

-- in front of the character, looking at the face
function PhotoCamera.Face(s: State, facing: Vector3)
	s.Yaw = math.atan2(facing.X, facing.Z)
	s.Pitch = math.rad(-6)
	s.Pan = Vector3.new()
end

local function reachable(from: Vector3, to: Vector3, cast: Cast, allowed: Allowed): Vector3
	local stop = cast(from, to)
	local way = stop - from
	local n = math.ceil(way.Magnitude)
	for i = n, 1, -1 do
		local p = from + way * (i / n)
		if allowed(p) then
			return p
		end
	end
	return from
end

-- allowed(pos) = false inside somebody else's base
function PhotoCamera.Solve(s: State, head: Vector3, cast: Cast, allowed: Allowed): (CFrame, Vector3)
	local rot = PhotoCamera.Rotation(s)
	local focus = reachable(head, head + s.Pan, cast, allowed)
	local want = focus - rot.LookVector * s.Dist
	local pos = reachable(focus, head + short(want - head, PhotoCamera.REACH), cast, allowed)
	return CFrame.new(pos) * rot, focus
end

return PhotoCamera
