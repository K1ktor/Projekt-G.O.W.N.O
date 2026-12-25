-- Chaos minutes: from time to time the whole server gets one silly rule for less than a minute (ChaosService).
-- Looks and laughs only. The real characters never change: each client hides a body and draws a stand-in made of copies of
-- its parts (client/Chaos.client), so hitboxes, speed, jumps, prompts and stealing stay exactly as they were.
-- This module: the list, the numbers and the pure maths of the stand-ins (test: lune run tests/chaos_test).
local Players = game:GetService("Players")
local SpecialArea = require(script.Parent.SpecialArea)

local Chaos = {}

-- Body = bodies are drawn by a stand-in; MinPlayers = how many have to take part (default 1)
export type Rule = { Id: string, Name: string, Emoji: string, Text: string, Color: Color3, Body: boolean?, MinPlayers: number? }

Chaos.List = {
	{ Id = "heads", Name = "Big Heads", Emoji = "🎈", Text = "Everybody's head got a little too famous!", Color = Color3.fromRGB(255, 110, 150), Body = true },
	{ Id = "tiny", Name = "Tiny Town", Emoji = "🐜", Text = "Everybody is tiny! Watch your step!", Color = Color3.fromRGB(90, 190, 90), Body = true },
	{ Id = "paper", Name = "Paper People", Emoji = "📄", Text = "Everybody is flat! Turn sideways and vanish!", Color = Color3.fromRGB(120, 170, 240), Body = true },
	{ Id = "noodle", Name = "Noodle People", Emoji = "🍜", Text = "Everybody got stretched! How is the air up there?", Color = Color3.fromRGB(240, 170, 60), Body = true },
	{ Id = "hands", Name = "Huge Hands", Emoji = "🧤", Text = "Everybody has huge hands! High five!", Color = Color3.fromRGB(240, 130, 60), Body = true },
	{ Id = "upside", Name = "Upside Down", Emoji = "🙃", Text = "Everybody walks on their head!", Color = Color3.fromRGB(150, 110, 240), Body = true },
	{ Id = "moonwalk", Name = "Moonwalk Minute", Emoji = "🕺", Text = "Everybody walks backwards. Smooth!", Color = Color3.fromRGB(90, 120, 220), Body = true },
	{ Id = "clones", Name = "Clone Day", Emoji = "👯", Text = "Everybody looks like the same person!", Color = Color3.fromRGB(60, 180, 190), Body = true, MinPlayers = 2 },
	{ Id = "bounce", Name = "Bouncy Shoes", Emoji = "🦘", Text = "Jump once and you keep on bouncing!", Color = Color3.fromRGB(230, 90, 200) },
	{ Id = "squeak", Name = "Squeaky Shoes", Emoji = "🦆", Text = "Every step squeaks. Good luck being sneaky!", Color = Color3.fromRGB(220, 180, 40) },
	{ Id = "disco", Name = "Influencer Disco", Emoji = "🪩", Text = "Influencers dance in every base. Go and look!", Color = Color3.fromRGB(210, 80, 230) },
} :: { Rule }

Chaos.ById = {} :: { [string]: Rule }
for _, rule in Chaos.List do
	Chaos.ById[rule.Id] = rule
end

Chaos.Seconds = 50
Chaos.First = 240 -- s after the server starts
Chaos.PauseMin, Chaos.PauseMax = 390, 570 -- s from the end of one to the start of the next
Chaos.Retry = 10 -- s, when something bigger is on
Chaos.HitRest = 6 -- s a player who was hit looks normal

----------------------------------------------------------------------
-- Who takes part
----------------------------------------------------------------------
-- In the middle of a game that is not in Shared/SpecialArea. Those people don't even see the chaos.
local PLAYING = { "CloudClimbStartAt", "SoupItems", "InBossFight", "RaceLobby", "OnFerry", "InHotel" }
-- They see it, but keep their own look: loot in the hands, fishing...
Chaos.Busy = { "CarryingInfluencer", "CarryingOwn", "CarryingSwellCrate", "Fishing", "HasCrown" }
-- ... knocked over, or already looking or moving funny because of something else (food, disguise, mount)
Chaos.BusyCharacter = { "Knocked", "Pinned", "StatusKind", "Disguise", "Mount", "FoodEffect" }

function Chaos.Playing(player: Player): boolean
	local char = player.Character
	if char and SpecialArea(char) then
		return true
	end
	for _, name in PLAYING do
		if player:GetAttribute(name) then
			return true
		end
	end
	return false
end

-- the part of the rules that both sides know (the server adds bases, the tutorial and hits)
function Chaos.CanLook(player: Player): boolean
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not char or not hum or hum.Health <= 0 or hum.SeatPart or Chaos.Playing(player) or char:FindFirstChildOfClass("Tool") then
		return false
	end
	for _, name in Chaos.Busy do
		if player:GetAttribute(name) then
			return false
		end
	end
	for _, name in Chaos.BusyCharacter do
		if char:GetAttribute(name) then
			return false
		end
	end
	return true
end

-- the player whose looks everybody gets in Clone Day
function Chaos.Star(): Player?
	local id = workspace:GetAttribute("ChaosWho")
	for _, player in Players:GetPlayers() do
		if player.UserId == id then
			return player
		end
	end
	return nil
end

----------------------------------------------------------------------
-- Stand-ins. rel = a limb seen from the ground under the player: X right, Y up, -Z forward
----------------------------------------------------------------------
Chaos.Limbs = {}
for _, name in {
	"Head", "UpperTorso", "LowerTorso", "LeftUpperArm", "LeftLowerArm", "LeftHand", "RightUpperArm", "RightLowerArm", "RightHand",
	"LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "RightUpperLeg", "RightLowerLeg", "RightFoot", -- R15
	"Torso", "Left Arm", "Right Arm", "Left Leg", "Right Leg", -- R6
} do
	Chaos.Limbs[name] = true
end

local ONE = Vector3.new(1, 1, 1)
local HEAD, TINY, HAND, STRETCH, THIN = 2.4, 0.42, 2.8, 1.8, 0.07
local ARM_R6 = Vector3.new(1.7, 1.1, 1.7) -- R6 has no hands
local ARMS_R6 = { ["Left Arm"] = true, ["Right Arm"] = true }

-- how much a limb grows along its own axes
function Chaos.Scale(id: string, limb: string): Vector3
	if id == "heads" then
		return if limb == "Head" then ONE * HEAD else ONE
	elseif id == "tiny" then
		return ONE * TINY
	elseif id == "hands" then
		return if limb == "LeftHand" or limb == "RightHand" then ONE * HAND elseif ARMS_R6[limb] then ARM_R6 else ONE
	elseif id == "noodle" then
		return if limb == "Head" then ONE else Vector3.new(0.55, STRETCH, 0.55)
	elseif id == "paper" then
		return Vector3.new(1, 1, THIN)
	end
	return ONE
end

-- a limb pressed flat against the plane that faces forward
local function flat(rel: CFrame): CFrame
	local p, up = rel.Position, rel.UpVector
	local at = Vector3.new(p.X, p.Y, p.Z * THIN)
	local u = Vector3.new(up.X, up.Y, 0)
	if u.Magnitude < 0.15 then -- points straight at the viewer: any direction in the plane will do
		u = Vector3.new(0, 1, 0)
	end
	u = u.Unit
	return CFrame.fromMatrix(at, Vector3.new(u.Y, -u.X, 0), u, Vector3.new(0, 0, 1))
end

-- where a limb goes. half = half its height, tall = from the ground to the top of the head
function Chaos.Pose(id: string, limb: string, rel: CFrame, half: number, tall: number): CFrame
	local p = rel.Position
	if id == "heads" and limb == "Head" then
		return rel + rel.UpVector * half * (HEAD - 1) -- the chin stays on the neck
	elseif id == "tiny" then
		return rel - p + p * TINY
	elseif id == "noodle" then
		local neck = if limb == "Head" then half else 0
		return rel - p + Vector3.new(p.X * 0.6, (p.Y - neck) * STRETCH + neck, p.Z)
	elseif id == "paper" then
		return flat(rel)
	elseif id == "upside" then
		return CFrame.new(0, tall, 0) * CFrame.Angles(0, 0, math.pi) * rel
	elseif id == "moonwalk" then
		return CFrame.Angles(0, math.pi, 0) * rel
	end
	return rel
end

-- how much higher the name tags have to float
function Chaos.TagLift(id: string, tall: number, headHalf: number): number
	if id == "heads" then
		return headHalf * 2 * (HEAD - 1)
	elseif id == "tiny" then
		return tall * (TINY - 1)
	elseif id == "noodle" then
		return (tall - headHalf * 2) * (STRETCH - 1)
	end
	return 0
end

-- size multiplier of something that sits turned (offset) on a limb that grows by scale
function Chaos.Turned(scale: Vector3, offset: CFrame): Vector3
	local function along(axis: Vector3): number
		return (axis * scale).Magnitude
	end
	return Vector3.new(along(offset.RightVector), along(offset.UpVector), along(offset.LookVector))
end

----------------------------------------------------------------------
-- Bouncy shoes: only after a real jump or fall, always lower than a jump (50), dies out by itself
----------------------------------------------------------------------
function Chaos.Hop(fallSpeed: number): number
	local up = math.min(38, fallSpeed * 0.72)
	return if up >= 12 then up else 0
end

return Chaos
