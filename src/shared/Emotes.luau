--!strict
-- Emotes: the dances and gestures of the emote wheel. Free for everybody and only for fun: no Fame, no cash.
--   * Pose = our own dance: a function (beats) -> joint offsets, written into the joints by every client
--     (Emotes.client). It has to repeat after Loop beats.
--   * Default = one of Roblox's own emotes, taken from the character's Animate script. The dancer's client plays it.
--   * Fallback = the default emote used by an R6 body, which has no elbows, knees or waist.
-- All loops run on the server clock (Emotes.Beats), so people doing the same dance are always in step.
local Emotes = {}

export type Pose = { [string]: CFrame }
export type Emote = {
	Id: string,
	Name: string,
	Emoji: string,
	Color: Color3,
	Seconds: number?, -- a gesture ends by itself, a dance (nil) goes on until you move
	Pose: ((number) -> Pose)?,
	Default: string?,
	Fallback: string?,
}

Emotes.BEAT = 0.5 -- seconds
Emotes.LOOP = 8 -- beats
Emotes.SYNC_DISTANCE = 25 -- studs: this close and the same dance = "in sync"
Emotes.JOINTS = { "Root", "Waist", "Neck", "RightShoulder", "RightElbow", "LeftShoulder", "LeftElbow", "RightHip", "RightKnee", "LeftHip", "LeftKnee" }

local TAU = math.pi * 2

-- Degrees. Shoulder: X lifts the arm forward (180 = straight up), Z lifts it sideways (+ for the right arm, - for the
-- left). Elbow: X bends the forearm forward. Hip: X lifts the leg forward. Knee: -X bends it. Waist: -X leans forward.
local function A(x: number, y: number?, z: number?): CFrame
	return CFrame.Angles(math.rad(x), math.rad(y or 0), math.rad(z or 0))
end

-- bent knees with the feet on the floor: legs + how far the body goes down
local function squat(pose: Pose, deg: number, spread: number?): number
	local side = spread or 0
	pose.RightHip = A(0, 0, side) * A(deg)
	pose.LeftHip = A(0, 0, -side) * A(deg)
	pose.RightKnee = A(-deg * 2)
	pose.LeftKnee = A(-deg * 2)
	return -2.1 * (1 - math.cos(math.rad(deg)) * math.cos(math.rad(side)))
end

local function blend(from: Pose, to: Pose, a: number): Pose
	local out: Pose = {}
	for _, name in Emotes.JOINTS do
		local f, t = from[name], to[name]
		if f or t then
			out[name] = (f or CFrame.identity):Lerp(t or CFrame.identity, a)
		end
	end
	return out
end
Emotes.Blend = blend

-- walks through the poses, `each` beats per pose; `move` = the part of that time spent getting there
local function frames(list: { Pose }, each: number, move: number): (number) -> Pose
	return function(b: number): Pose
		local at = b / each
		local i = math.floor(at)
		local a = math.clamp((at - i) / move, 0, 1)
		a = a * a * (3 - 2 * a)
		return blend(list[(i - 1) % #list + 1], list[i % #list + 1], a)
	end
end

----------------------------------------------------------------------
-- Robo Glitch: hard stops on every beat
----------------------------------------------------------------------
local function robotPose(turn: number, lean: number, right: CFrame, rightElbow: number, left: CFrame, leftElbow: number, knee: number): Pose
	local pose: Pose = {
		Waist = A(-lean, turn),
		Neck = A(0, -turn * 1.6),
		RightShoulder = right,
		RightElbow = A(rightElbow),
		LeftShoulder = left,
		LeftElbow = A(leftElbow),
	}
	pose.Root = CFrame.new(0, squat(pose, knee, 5), 0)
	return pose
end
local robotFrames = frames({
	robotPose(25, 0, A(0, 0, 8), 90, A(0, 0, -85), 0, 5),
	robotPose(-25, 0, A(0, 0, 85), 0, A(0, 0, -8), 90, 5),
	robotPose(0, 0, A(90, 0, 85), 90, A(90, 0, -85), 90, 18),
	robotPose(0, 25, A(90, 0, 0), 0, A(90, 0, 0), 0, 18),
	robotPose(-30, 0, A(90, 0, 0), 90, A(0, 0, -8), 90, 5),
	robotPose(30, 0, A(0, 0, 8), 90, A(90, 0, 0), 90, 5),
	robotPose(0, 0, A(0, 0, 90), 90, A(0, 0, -90), 90, 22),
	robotPose(0, 0, A(0, 0, 90), -90, A(0, 0, -90), -90, 5),
}, 1, 0.22)

----------------------------------------------------------------------
-- Noodle Arms: a wave runs from one hand to the other and back
----------------------------------------------------------------------
local function noodle(b: number): Pose
	local t = b / 4 * TAU -- one wave takes 4 beats
	local function wave(place: number): number
		return math.sin(t - place * 0.9)
	end
	local pose: Pose = {
		RightElbow = A(0, 0, 45 * wave(0)),
		RightShoulder = A(0, 0, 90 + 28 * wave(1)),
		Waist = A(0, 0, -9 * wave(2)),
		Neck = A(0, 0, 12 * wave(2)),
		LeftShoulder = A(0, 0, -90 - 28 * wave(3)),
		LeftElbow = A(0, 0, -45 * wave(4)),
	}
	local down = squat(pose, 14 + 8 * math.cos(b * TAU / 2), 8)
	pose.Root = CFrame.new(0.25 * wave(2), down, 0) * A(0, 14 * wave(2))
	return pose
end

----------------------------------------------------------------------
-- Crate Drop: pick a crate up on one side, over the head, down on the other side
----------------------------------------------------------------------
local function cratePose(turn: number, lean: number, arms: number, elbow: number, knee: number): Pose
	local pose: Pose = {
		Waist = A(-lean, turn),
		Neck = A(lean * 0.5),
		RightShoulder = A(arms, 0, -6),
		LeftShoulder = A(arms, 0, 6),
		RightElbow = A(elbow),
		LeftElbow = A(elbow),
	}
	pose.Root = CFrame.new(0, squat(pose, knee, 10), 0)
	return pose
end
local crateFrames = frames({
	cratePose(45, 40, 65, 15, 48),
	cratePose(20, 0, 60, 70, 12),
	cratePose(0, -10, 172, 10, 0),
	cratePose(-20, 0, 60, 70, 12),
	cratePose(-45, 40, 65, 15, 48),
	cratePose(-20, 0, 60, 70, 12),
	cratePose(0, -10, 172, 10, 0),
	cratePose(20, 0, 60, 70, 12),
}, 1, 0.7)

----------------------------------------------------------------------
-- Selfie Spin: phone up, one full turn in 8 beats, a hop on every beat
----------------------------------------------------------------------
local function selfie(b: number): Pose
	local hop = math.abs(math.sin(math.pi * b))
	local side = math.sin(math.pi * b)
	local pose: Pose = {
		Waist = A(8, 0, 8 * side),
		Neck = A(12, -18, -10 * side),
		RightShoulder = A(130, 0, 18),
		RightElbow = A(12),
		LeftShoulder = A(0, 0, -55),
		LeftElbow = A(125),
	}
	-- the foot that is free kicks back
	local up = math.max(0, side)
	local up2 = math.max(0, -side)
	pose.RightHip, pose.RightKnee = A(0, 0, 5), A(-65 * up)
	pose.LeftHip, pose.LeftKnee = A(0, 0, -5), A(-65 * up2)
	pose.Root = CFrame.new(0, 0.35 * hop, 0) * A(0, 360 * b / 8)
	return pose
end

----------------------------------------------------------------------
-- The wheel, clockwise from the top
----------------------------------------------------------------------
Emotes.List = {
	{ Id = "robot", Name = "Robo Glitch", Emoji = "🤖", Color = Color3.fromRGB(56, 200, 255), Pose = robotFrames, Fallback = "dance" },
	{ Id = "noodle", Name = "Noodle Arms", Emoji = "🍜", Color = Color3.fromRGB(255, 170, 40), Pose = noodle, Fallback = "dance2" },
	{ Id = "crate", Name = "Crate Drop", Emoji = "📦", Color = Color3.fromRGB(200, 130, 70), Pose = crateFrames, Fallback = "dance3" },
	{ Id = "selfie", Name = "Selfie Spin", Emoji = "🤳", Color = Color3.fromRGB(255, 80, 190), Pose = selfie, Fallback = "dance" },
	{ Id = "groove", Name = "Groove", Emoji = "🕺", Color = Color3.fromRGB(150, 90, 255), Default = "dance" },
	{ Id = "wave", Name = "Wave", Emoji = "👋", Color = Color3.fromRGB(255, 214, 60), Default = "wave", Seconds = 2.5 },
	{ Id = "cheer", Name = "Cheer", Emoji = "🎉", Color = Color3.fromRGB(90, 220, 100), Default = "cheer", Seconds = 3 },
	{ Id = "laugh", Name = "Laugh", Emoji = "😂", Color = Color3.fromRGB(255, 100, 90), Default = "laugh", Seconds = 3 },
} :: { Emote }

Emotes.ById = {} :: { [string]: Emote }
for _, e in Emotes.List do
	Emotes.ById[e.Id] = e
end

-- beats of the shared clock, 0 .. LOOP
function Emotes.Beats(serverTime: number): number
	return serverTime / Emotes.BEAT % Emotes.LOOP
end

return Emotes
