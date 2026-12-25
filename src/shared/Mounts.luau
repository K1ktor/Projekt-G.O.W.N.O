-- Mounts: silly things to ride on foot (MountService, client/Mounts.client, UI/Mounts).
-- A mount is NOT a vehicle: the rider keeps walking with their own Humanoid, only faster and higher up, so it goes
-- everywhere feet go. The server sets speed, jump and height, every client draws the animal under the rider.
-- Cars keep their job: a mount is slower than a real car (MAX_SPEED) and nobody rides with a crate or loot.
-- Pure rules, no instances: list, numbers, models (parts on joints), poses of the mount and of the rider.
--   Units: studs. A model looks to -Z, the ground is Y = 0 under the rider's middle.
-- New mount = an entry in LIST + a builder in LOOKS + a POSES entry; then `lune run tests/mounts_test`.
local Mounts = {}

export type Mount = {
	Id: string,
	Name: string,
	Emoji: string,
	Color: Color3,
	Text: string, -- the joke on the card
	Quirk: string, -- what is special about it
	Price: number?, -- nil = can't be bought
	How: string?, -- how to get it instead
	Add: number, -- on top of the rider's own walking speed
	Jump: number, -- on top of the rider's own jump
	Lift: number, -- how much higher the rider is than on foot
	Rider: string, -- "Sit" | "Sleep" | "Stand" | "Gallop"
	Voice: string, -- sound key
	Pitch: number?,
}

local rgb = Color3.fromRGB

Mounts.List = {
	{
		Id = "stick", Name = "Sir Stickalot", Emoji = "🐴", Color = rgb(170, 110, 60), Price = 2_500, Add = 6, Jump = 8, Lift = 0, Rider = "Gallop",
		Text = "A noble steed. Your legs do all the work.", Quirk = "Neighs when you jump", Voice = "MountNeigh",
	},
	{
		Id = "chicken", Name = "Big Brenda", Emoji = "🐔", Color = rgb(240, 90, 70), Price = 40_000, Add = 10, Jump = 10, Lift = 2.6, Rider = "Sit",
		Text = "She is not fat. She is aerodynamic.", Quirk = "Hold jump to flutter down slowly", Voice = "MountCluck",
	},
	{
		Id = "chair", Name = "Office Chair", Emoji = "🪑", Color = rgb(70, 120, 230), Price = 200_000, Add = 14, Jump = 0, Lift = 0.7, Rider = "Sit",
		Text = "Stolen from a meeting that could be an email.", Quirk = "Slides like on ice, spins when you jump", Voice = "MountSqueak",
	},
	{
		Id = "snail", Name = "Grumpy Snail", Emoji = "🐌", Color = rgb(120, 170, 70), Price = 1_000_000, Add = -6, Jump = -8, Lift = 2.6, Rider = "Sit",
		Text = "Slow. Angry about it. Allergic to everything.", Quirk = "Every few seconds it sneezes. HOLD ON!", Voice = "MountSneeze",
	},
	{
		Id = "frog", Name = "Gerald the Frog", Emoji = "🐸", Color = rgb(70, 190, 90), Price = 8_000_000, Add = 18, Jump = 18, Lift = 1.5, Rider = "Sit",
		Text = "Walking is for people without a Gerald.", Quirk = "Only hops. Never walks. Not once.", Voice = "MountCroak",
	},
	{
		Id = "bed", Name = "Sleepy Bed", Emoji = "🛏️", Color = rgb(120, 100, 230), Price = 60_000_000, Add = 18, Jump = 10, Lift = 1, Rider = "Sleep",
		Text = "Five more minutes, at full speed.", Quirk = "You sleep while it runs. Bounces twice", Voice = "MountSnore",
	},
	{
		Id = "llama", Name = "Moonwalk Llama", Emoji = "🦙", Color = rgb(235, 130, 200), Add = 14, Jump = 8, Lift = 2.8, Rider = "Sit",
		Text = "It knows where it was. Not where it goes.", Quirk = "Only walks backwards, with style", How = "Ride 5 km on other mounts", Voice = "MountHum",
	},
	{
		Id = "potato", Name = "Rolling Potato", Emoji = "🥔", Color = rgb(200, 150, 80), Add = 20, Jump = -8, Lift = 4.6, Rider = "Stand",
		Text = "You didn't choose it. It got tired of running.", Quirk = "Hard to start, harder to stop", How = "Catch it when it runs around an island", Voice = "MountRumble",
	},
} :: { Mount }

Mounts.ById = {} :: { [string]: Mount }
for _, m in Mounts.List do
	Mounts.ById[m.Id] = m
end

Mounts.MaxSpeed = 54 -- studs/s: over the free scooter (45), under every real car (65+)
Mounts.MaxJump = 75 -- a player with all jump upgrades has this on foot
Mounts.Rest = 1 -- s between getting off and on again
Mounts.HitRest = 5 -- s after being knocked off
Mounts.LlamaMeters = 5_000
Mounts.MetersPerStud = 0.28

-- Player attributes of people who can't ride now (mini-games are in Shared/SpecialArea already)
Mounts.Busy = {
	"CloudClimbStartAt", "SoupItems", "InBossFight", "Fishing", "RaceLobby", "OnFerry", "InHotel", "VipTrip",
	"HasCrown", "CarryingInfluencer", "CarryingOwn", "CarryingSwellCrate",
}
Mounts.BusyCharacter = { "Knocked", "Pinned" }

function Mounts.Owns(data: any, id: string): boolean
	local m = type(data) == "table" and data.Mounts
	return type(m) == "table" and type(m.Owned) == "table" and m.Owned[id] == true
end

function Mounts.Meters(data: any): number
	local m = type(data) == "table" and data.Mounts
	return if type(m) == "table" then tonumber(m.Meters) or 0 else 0
end

function Mounts.Speed(def: Mount, walk: number): number
	return math.clamp(walk + def.Add, 12, Mounts.MaxSpeed)
end

function Mounts.JumpPower(def: Mount, jump: number): number
	return math.clamp(jump + def.Jump, 30, Mounts.MaxJump)
end

----------------------------------------------------------------------
-- The snail's sneeze: runs on the server clock, so everybody sees the same one
----------------------------------------------------------------------
Mounts.Sneeze = { Every = 5.5, Wind = 0.8, Boost = 1.6, Speed = 68 }

-- "Calm" | "Wind" (breathes in) | "Boost", and how far through it (0..1)
function Mounts.SneezeAt(serverTime: number, userId: number): (string, number)
	local S = Mounts.Sneeze
	local t = (serverTime + userId % 11 * 0.5) % S.Every
	local calm = S.Every - S.Wind - S.Boost
	if t < calm then
		return "Calm", t / calm
	elseif t < calm + S.Wind then
		return "Wind", (t - calm) / S.Wind
	end
	return "Boost", (t - calm - S.Wind) / S.Boost
end

----------------------------------------------------------------------
-- How they drive. Rider's client only; v = speed over the ground as a vector (Y = 0)
----------------------------------------------------------------------
Mounts.Glide = { -- studs/s^2 : speeding up, braking, sideways grip
	chair = { Gain = 26, Brake = 20, Turn = 46 },
	potato = { Gain = 15, Brake = 24, Turn = 40 },
} :: { [string]: { Gain: number, Brake: number, Turn: number } }

-- wish = direction of the stick (length 0..1)
function Mounts.GlideStep(id: string, v: Vector3, wish: Vector3, max: number, dt: number): Vector3
	local G = Mounts.Glide[id]
	local goal = wish * max
	local d = goal - v
	if d.Magnitude < 0.01 then
		return goal
	end
	local rate = if wish.Magnitude < 0.05 then G.Brake elseif v.Magnitude > 1 and v.Unit:Dot(wish.Unit) < 0.9 then G.Turn else G.Gain
	return v + d.Unit * math.min(d.Magnitude, rate * dt)
end

Mounts.Flutter = { Fall = 11, Seconds = 2.5 } -- the chicken: slowest fall, and how long her wings last per jump
Mounts.Hop = { Power = 30, Rest = 0.12 } -- the frog's small hops
Mounts.Bounce = 36 -- the bed's second jump, studs/s up

----------------------------------------------------------------------
-- The wild potato: sits on an island, rolls away from people a few times, then is too tired
----------------------------------------------------------------------
Mounts.Wild = {
	First = 240, -- s after the server start
	Interval = 660, -- s after it was caught or left
	Lifetime = 240,
	Scare = 16, -- studs: comes closer = it runs
	Catch = 7,
	Speed = 34, -- studs/s
	Runs = 3, -- then it is dizzy
	MinRun = 35, -- studs it wants to run
	MaxRun = 130,
	CashSeconds = 45, -- for somebody who has it already
	CashMin = 2_500,
	Tag = "WildPotato",
}

-- the next place: far from the hunter, not too far to run after. spots = places on the same island
function Mounts.NextSpot(at: Vector3, hunter: Vector3, spots: { Vector3 }): Vector3?
	local W = Mounts.Wild
	local best, bestScore = nil :: Vector3?, -math.huge
	for _, s in spots do
		local d = (s - at).Magnitude
		if d >= W.MinRun and d <= W.MaxRun then
			local away = (s - at).Unit:Dot((at - hunter).Magnitude > 0.1 and (at - hunter).Unit or Vector3.xAxis)
			local score = away * 60 - math.abs(d - 70) * 0.3
			if score > bestScore then
				best, bestScore = s, score
			end
		end
	end
	return best
end

-- where it is on a run (hops over small things on the way); a = 0..1
function Mounts.WildAt(from: Vector3, to: Vector3, a: number): Vector3
	local hops = math.max(1, math.round((to - from).Magnitude / 22))
	return from:Lerp(to, a) + Vector3.new(0, math.abs(math.sin(a * hops * math.pi)) * 5, 0)
end

----------------------------------------------------------------------
-- Models: parts on joints
----------------------------------------------------------------------
-- Shape: nil = box, "Ball" = egg of any size, "Cylinder" = round along X
export type PartDef = { Joint: string, Name: string, Size: Vector3, CF: CFrame, Color: Color3, Shape: string?, Neon: boolean?, Text: string?, Shadow: boolean? }

local A = CFrame.Angles
local rad = math.rad
local INK = rgb(28, 24, 38)
local WHITE = rgb(250, 250, 252)
local PI = math.pi

type Adder = (joint: string, name: string, x: number, y: number, z: number, sx: number, sy: number, sz: number, color: Color3, extra: any?) -> ()

local PIVOTS: { [string]: { [string]: Vector3 } } = {}
local LOOKS: { [string]: (Adder) -> () } = {}
local EGG, ROUND = { Shape = "Ball" }, { Shape = "Cylinder" }
local BIG = { Shape = "Ball", Shadow = true }

local function eyes(add: Adder, joint: string, wide: number, y: number, z: number, size: number, cross: boolean?)
	for _, s in { -1, 1 } do
		add(joint, "Eye", s * wide, y, z, size, size, size * 0.6, WHITE, EGG)
		add(joint, "Pupil", s * wide * 0.95, y - size * 0.05, z - size * 0.24, size * 0.5, size * 0.55, size * 0.3, INK, EGG)
		if cross then
			add(joint, "Brow", s * wide, y + size * 0.5, z - size * 0.15, size * 1.15, size * 0.24, size * 0.4, INK, { Turn = A(0, 0, s * 0.45) })
		end
	end
end

PIVOTS.stick = { Stick = Vector3.new(0, 1.9, 0) }
function LOOKS.stick(add)
	local wood, fur, blue = rgb(196, 142, 84), rgb(150, 92, 52), rgb(80, 170, 255)
	add("Stick", "Pole", 0, 0.1, 0.1, 5.6, 0.3, 0.3, wood, { Shape = "Cylinder", Turn = A(0, PI / 2, 0) })
	add("Stick", "Neck", 0, 0.75, -2.5, 0.75, 1.9, 0.95, fur, { Shape = "Ball", Turn = A(0.35, 0, 0), Shadow = true })
	add("Stick", "Head", 0, 1.55, -3.15, 0.85, 0.95, 1.7, fur, { Shape = "Ball", Turn = A(-0.35, 0, 0), Shadow = true })
	add("Stick", "Nose", 0, 1.28, -3.75, 0.72, 0.66, 0.7, rgb(230, 190, 150), EGG)
	eyes(add, "Stick", 0.36, 1.78, -3.3, 0.5)
	for i = 0, 4 do
		add("Stick", "Mane", 0, 2.15 - i * 0.42, -2.75 + i * 0.16 + (if i == 0 then -0.1 else 0.42), 0.34, 0.52, 0.6, blue, EGG)
	end
	for _, s in { -1, 1 } do
		add("Stick", "Ear", s * 0.27, 2.15, -2.85, 0.2, 0.5, 0.24, fur, EGG)
		add("Stick", "Rein", s * 0.42, 1.35, -2.7, 0.08, 0.12, 1.8, rgb(230, 60, 80), { Turn = A(-0.2, 0, 0) })
		add("Stick", "Wheel", s * 0.24, 0.05, 2.85, 0.16, 0.7, 0.7, rgb(230, 60, 80), ROUND)
	end
	add("Stick", "Grip", 0, 0.45, -1.7, 1.5, 0.22, 0.22, rgb(230, 60, 80), ROUND)
end

PIVOTS.chicken = {
	Body = Vector3.new(0, 3.1, 0.2), Head = Vector3.new(0, 3.9, -1.7), WingL = Vector3.new(-1.65, 3.9, -0.3), WingR = Vector3.new(1.65, 3.9, -0.3),
	LegL = Vector3.new(-0.85, 2.1, 0.3), LegR = Vector3.new(0.85, 2.1, 0.3),
}
function LOOKS.chicken(add)
	local feather, orange, red, shade = rgb(252, 246, 232), rgb(255, 160, 40), rgb(230, 50, 60), rgb(232, 218, 194)
	add("Body", "Belly", 0, 0, 0, 3.7, 3.1, 4.7, feather, BIG)
	add("Body", "Chest", 0, 0.2, -1.2, 3, 2.7, 2.6, feather, EGG)
	for i, x in { -0.7, 0, 0.7 } do
		add("Body", "Tail", x, 1.2 + (if i == 2 then 0.4 else 0), 2.3, 0.6, 2.2, 1.1, shade, { Shape = "Ball", Turn = A(0.5, 0, -x * 0.5) })
	end
	add("Body", "Blanket", 0, 1.42, 0.1, 2.2, 0.3, 1.7, red, { Shape = "Ball" })
	add("Head", "Neck", 0, 0.8, -0.1, 1.6, 3, 1.6, feather, BIG)
	add("Head", "Skull", 0, 2.2, -0.3, 1.6, 1.5, 1.6, feather, BIG)
	add("Head", "Beak", 0, 2.1, -1.25, 0.55, 0.42, 0.95, orange, EGG)
	add("Head", "Wattle", 0, 1.6, -1, 0.42, 0.75, 0.36, red, EGG)
	for i = 0, 2 do
		add("Head", "Comb", 0, 3 - math.abs(i - 1) * 0.12, -0.75 + i * 0.45, 0.32, 0.7, 0.55, red, EGG)
	end
	eyes(add, "Head", 0.52, 2.45, -0.9, 0.55)
	for i, s in { -1, 1 } do
		local wing, leg = if i == 1 then "WingL" else "WingR", if i == 1 then "LegL" else "LegR"
		add(wing, "Wing", s * 0.15, -0.8, 0.5, 0.55, 2, 2.9, shade, EGG)
		add(wing, "Tip", s * 0.2, -1.2, 1.5, 0.4, 1.2, 1.5, feather, EGG)
		add(leg, "Leg", 0, -0.95, 0, 0.32, 2, 0.32, orange)
		for _, turn in { -0.45, 0, 0.45 } do
			add(leg, "Toe", -math.sin(turn) * 0.55, -1.98, -math.cos(turn) * 0.45, 0.26, 0.22, 1.1, orange, { Turn = A(0, turn, 0) })
		end
	end
end

PIVOTS.chair = { Base = Vector3.zero, Seat = Vector3.new(0, 2, 0) }
function LOOKS.chair(add)
	local blue, grey, dark = rgb(70, 120, 230), rgb(150, 156, 172), rgb(44, 46, 60)
	add("Base", "Column", 0, 1.2, 0, 1.6, 0.36, 0.36, grey, { Shape = "Cylinder", Turn = A(0, 0, PI / 2) })
	for i = 0, 4 do
		local a = i / 5 * 2 * PI
		local out = A(0, a, 0)
		add("Base", "Spoke", math.sin(a) * 0.85, 0.55, math.cos(a) * 0.85, 0.28, 0.24, 1.7, grey, { Turn = out })
		add("Base", "Wheel", math.sin(a) * 1.65, 0.26, math.cos(a) * 1.65, 0.26, 0.52, 0.52, dark, { Shape = "Cylinder", Turn = out })
	end
	add("Seat", "Pan", 0, 0.05, 0, 2.5, 0.25, 2.5, dark)
	add("Seat", "Cushion", 0, 0.32, 0, 2.6, 0.5, 2.6, blue, { Shadow = true })
	add("Seat", "Post", 0, 0.9, 1.4, 0.5, 1.8, 0.2, dark)
	add("Seat", "Back", 0, 2.4, 1.3, 2.5, 2.7, 0.45, blue, { Turn = A(0.12, 0, 0), Shadow = true })
	add("Seat", "Note", 0, 2.6, 1.6, 1.5, 1.1, 0.06, rgb(255, 235, 110), { Turn = A(0.12, 0, 0.08) * A(0, PI, 0), Text = "BOSS'S CHAIR\nDO NOT TOUCH" })
	for _, s in { -1, 1 } do
		add("Seat", "ArmPost", s * 1.35, 0.8, 0.2, 0.18, 1.2, 0.3, grey)
		add("Seat", "Arm", s * 1.35, 1.45, 0, 0.42, 0.22, 1.7, dark)
	end
end

PIVOTS.snail = { Foot = Vector3.zero, Shell = Vector3.new(0, 1.1, 0.7), Head = Vector3.new(0, 1.1, -2.7) }
function LOOKS.snail(add)
	local skin, shell, ring = rgb(172, 200, 96), rgb(196, 98, 60), rgb(240, 186, 100)
	add("Foot", "Sole", 0, 0.55, 0, 2.6, 1.2, 7.6, skin, BIG)
	add("Foot", "TailTip", 0, 0.35, 3.6, 1.4, 0.7, 1.8, skin, EGG)
	for i, d in { 3.7, 2.7, 1.7, 0.8 } do -- a spiral seen from both sides
		add("Shell", "Ring", 0, 1.6 - (i - 1) * 0.12, (i - 1) * 0.16, 2 + i * 0.2, d, d, if i % 2 == 1 then shell else ring, { Shape = "Cylinder", Shadow = i == 1 })
	end
	add("Shell", "Cushion", 0, 3.45, -0.1, 1.9, 0.4, 1.9, rgb(90, 70, 170), EGG)
	add("Head", "Neck", 0, 0.6, -0.1, 1.5, 2.6, 1.6, skin, { Shape = "Ball", Turn = A(0.35, 0, 0), Shadow = true })
	add("Head", "Face", 0, 1.6, -0.6, 1.8, 1.5, 1.7, skin, BIG)
	add("Head", "Nose", 0, 1.55, -1.45, 0.5, 0.4, 0.4, rgb(230, 90, 90), EGG) -- red: it has a cold
	add("Head", "Mouth", 0, 1.12, -1.32, 0.8, 0.14, 0.2, INK)
	for _, s in { -1, 1 } do
		add("Head", "MouthEnd", s * 0.42, 1.04, -1.27, 0.26, 0.13, 0.2, INK, { Turn = A(0, 0, -s * 0.9) })
		add("Head", "Stalk", s * 0.45, 2.5, -0.7, 0.3, 1.3, 0.3, skin, EGG)
	end
	eyes(add, "Head", 0.47, 3.15, -0.8, 0.85, true)
end

PIVOTS.frog = {
	Body = Vector3.new(0, 1.7, 0), LegL = Vector3.new(-1.4, 1.2, 1.1), LegR = Vector3.new(1.4, 1.2, 1.1),
	ArmL = Vector3.new(-1.2, 1.3, -1.2), ArmR = Vector3.new(1.2, 1.3, -1.2), Throat = Vector3.new(0, 1.3, -1.5),
}
function LOOKS.frog(add)
	local skin, belly, spot = rgb(76, 196, 92), rgb(226, 240, 160), rgb(46, 150, 70)
	add("Body", "Back", 0, 0, 0, 3.9, 2.9, 4.6, skin, BIG)
	add("Body", "Belly", 0, -0.45, -0.25, 3.5, 2.2, 4.2, belly, EGG)
	add("Body", "Mouth", 0, 0.12, -1.35, 3, 0.16, 1.9, spot, EGG)
	for _, s in { -1, 1 } do
		add("Body", "EyeBall", s * 0.95, 1.4, -1.25, 1.3, 1.3, 1.3, skin, EGG)
		add("Body", "Spot", s * 1.1, 1, 1, 0.9, 0.5, 1, spot, EGG)
	end
	eyes(add, "Body", 0.98, 1.5, -1.75, 0.85)
	add("Throat", "Bag", 0, 0, 0, 1.6, 1.1, 1, belly, EGG)
	for i, s in { -1, 1 } do
		local leg, arm = if i == 1 then "LegL" else "LegR", if i == 1 then "ArmL" else "ArmR"
		add(leg, "Thigh", s * 0.35, 0, 0, 1.1, 1.6, 2.6, skin, EGG)
		add(leg, "Foot", s * 0.6, -1.02, -0.6, 1.2, 0.3, 2.2, spot, EGG)
		add(arm, "Arm", s * 0.1, -0.5, 0, 0.6, 1.6, 0.6, skin, EGG)
		add(arm, "Hand", s * 0.15, -1.15, -0.3, 0.95, 0.3, 1.1, spot, EGG)
	end
end

local CORNERS = { FL = { -1, -1 }, FR = { 1, -1 }, BL = { -1, 1 }, BR = { 1, 1 } }

PIVOTS.bed = { Body = Vector3.new(0, 2, 0.3), FL = Vector3.new(-1.7, 1.7, -3), FR = Vector3.new(1.7, 1.7, -3), BL = Vector3.new(-1.7, 1.7, 3.6), BR = Vector3.new(1.7, 1.7, 3.6) }
function LOOKS.bed(add)
	local wood, sheet, quilt, star = rgb(150, 96, 58), rgb(248, 246, 255), rgb(104, 88, 220), rgb(255, 224, 100)
	add("Body", "Frame", 0, 0, 0, 4.4, 0.5, 8.2, wood, { Shadow = true })
	add("Body", "Mattress", 0, 0.5, 0, 4, 0.6, 7.8, sheet)
	add("Body", "Pillow", 0, 0.95, 2.95, 3, 0.55, 1.5, WHITE, EGG)
	add("Body", "HeadBoard", 0, 1.1, 4.1, 4.6, 3, 0.35, wood, { Shadow = true })
	add("Body", "FootBoard", 0, 0.5, -4.1, 4.6, 1.4, 0.35, wood)
	add("Body", "Quilt", 0, 1.45, -0.9, 3.9, 1.3, 4.6, quilt, { Shape = "Ball" })
	add("Body", "QuiltEdge", 0, 0.88, -0.9, 4.15, 0.3, 4.4, quilt)
	for _, p in { { -1, 0.4 }, { 0.9, -0.3 }, { -0.4, -1.7 }, { 0.6, 1 } } do
		local h = 0.65 * math.sqrt(math.max(0, 1 - (p[1] / 1.95) ^ 2 - (p[2] / 2.3) ^ 2))
		add("Body", "Star", p[1], 1.45 + h, p[2] - 0.9, 0.42, 0.12, 0.42, star, { Turn = A(0, p[1], 0), Neon = true })
	end
	for _, s in { -1, 1 } do
		add("Body", "Knob", s * 2.1, 2.75, 4.1, 0.6, 0.6, 0.6, star, EGG)
	end
	add("Body", "Clock", 1.4, 2.85, 4.1, 0.4, 0.95, 0.95, rgb(230, 60, 80), { Shape = "Cylinder", Turn = A(0, PI / 2, 0) })
	for joint, c in CORNERS do
		add(joint, "Leg", 0, -0.6, 0, 0.5, 1.4, 0.5, wood)
		add(joint, "Slipper", 0, -1.45, -0.25, 0.95, 0.5, 1.5, rgb(255, 130, 180), EGG)
		add(joint, "Pom", 0, -1.2, -0.7, 0.4, 0.4, 0.4, WHITE, { Shape = "Ball" })
	end
end

PIVOTS.llama = {
	Body = Vector3.new(0, 3.3, 0), Head = Vector3.new(0, 3.8, -1.7),
	FL = Vector3.new(-0.75, 2.6, -1.4), FR = Vector3.new(0.75, 2.6, -1.4), BL = Vector3.new(-0.75, 2.6, 1.4), BR = Vector3.new(0.75, 2.6, 1.4),
}
function LOOKS.llama(add)
	local wool, face, pink, gold = rgb(250, 236, 214), rgb(214, 180, 140), rgb(255, 90, 180), rgb(255, 205, 70)
	add("Body", "Wool", 0, 0, 0, 2.7, 2.5, 4.9, wool, BIG)
	add("Body", "Tail", 0, 0.7, 2.4, 0.8, 0.8, 1, wool, EGG)
	add("Body", "Saddle", 0, 1.08, 0, 2.2, 0.5, 1.9, pink, EGG)
	for _, s in { -1, 1 } do
		add("Body", "Glow", s * 1.33, 0.15, 0, 0.12, 0.9, 1.5, pink, { Neon = true })
		add("Head", "Ear", s * 0.42, 4.1, 0.1, 0.26, 1, 0.34, wool, { Shape = "Ball", Turn = A(0, 0, -s * 0.25) })
		add("Head", "Glass", s * 0.36, 3.35, -0.72, 0.66, 0.44, 0.16, INK)
		add("Head", "GlassArm", s * 0.68, 3.4, -0.2, 0.08, 0.12, 1, INK)
	end
	add("Head", "Neck", 0, 1.6, -0.05, 1.3, 4.2, 1.3, wool, BIG)
	add("Head", "Skull", 0, 3.3, -0.2, 1.35, 1.25, 1.5, wool, BIG)
	add("Head", "Snout", 0, 3, -1, 0.85, 0.75, 1, face, EGG)
	add("Head", "Bridge", 0, 3.4, -0.76, 0.2, 0.12, 0.12, INK)
	add("Head", "Tooth", 0, 2.66, -1.3, 0.34, 0.24, 0.12, WHITE)
	add("Head", "Tuft", 0, 4, -0.35, 0.9, 0.8, 0.9, pink, EGG)
	add("Head", "Chain", 0, 0.9, -0.05, 0.25, 1.75, 1.75, gold, { Shape = "Cylinder", Turn = A(0.25, 0, PI / 2) })
	for joint in CORNERS do
		add(joint, "Leg", 0, -1.1, 0, 0.62, 2.4, 0.66, wool)
		add(joint, "Shoe", 0, -2.4, -0.15, 0.72, 0.4, 1.05, gold, EGG)
	end
end

local SPUD = 2.35 -- radius
Mounts.PotatoRadius = SPUD
PIVOTS.potato = { Roll = Vector3.new(0, SPUD, 0) }
function LOOKS.potato(add)
	local skin, dark = rgb(206, 158, 88), rgb(150, 104, 54)
	add("Roll", "Spud", 0, 0, 0, 5.8, SPUD * 2, SPUD * 2, skin, BIG)
	add("Roll", "Lump", 1.5, 0.2, 0.15, 2.4, 4, 4.1, skin, EGG)
	-- on the surface: a = around the roll, x = to the side
	local function on(name: string, x: number, a: number, out: number, sx: number, sy: number, sz: number, color: Color3)
		local r = SPUD * math.sqrt(1 - (x / 2.9) ^ 2) + out
		local at = A(a, 0, 0) * CFrame.new(x, 0, -r)
		add("Roll", name, 0, 0, 0, sx, sy, sz, color, { Shape = "Ball", Turn = at })
	end
	for _, p in { { -1.8, 1.6 }, { 0.6, 2.2 }, { 1.9, 3.1 }, { -0.7, 3.6 }, { -2, 4.4 }, { 1.2, 4.6 }, { 0.2, 5.3 }, { 2.1, 1.2 } } do
		on("Dimple", p[1], p[2], -0.05, 0.55, 0.35, 0.2, dark)
	end
	for i, p in { { -0.2, 2.9 }, { 0.3, 3.05 } } do
		on("Sprout", p[1], p[2], 0.2, 0.3, 0.3, 0.9, if i == 1 then rgb(120, 200, 90) else rgb(90, 175, 80))
	end
	for _, s in { -1, 1 } do
		on("Eye", s * 0.75, 0.25, 0, 1, 1.05, 0.5, WHITE)
		on("Pupil", s * 0.62, 0.25, 0.2, 0.45, 0.5, 0.25, INK)
		on("Cheek", s * 1.5, -0.2, -0.02, 0.7, 0.4, 0.2, rgb(240, 130, 110))
	end
	on("Mouth", 0, -0.25, 0, 0.7, 0.8, 0.3, rgb(120, 30, 40))
end

function Mounts.Parts(id: string): { PartDef }
	local out: { PartDef } = {}
	LOOKS[id](function(joint, name, x, y, z, sx, sy, sz, color, extra)
		assert(PIVOTS[id][joint], id .. ": no joint " .. joint)
		local e = extra or {}
		table.insert(out, {
			Joint = joint, Name = name, Size = Vector3.new(sx, sy, sz), CF = CFrame.new(x, y, z) * (e.Turn or CFrame.identity),
			Color = color, Shape = e.Shape, Neon = e.Neon, Text = e.Text, Shadow = e.Shadow,
		})
	end)
	return out
end

----------------------------------------------------------------------
-- Poses
----------------------------------------------------------------------
export type State = {
	Time: number, -- any clock
	Way: number, -- studs ridden so far
	Speed: number, -- studs/s over the ground
	Air: number, -- 0 = on the ground .. 1 = in the air
	Up: number, -- vertical speed
	Spin: number, -- turn of the chair (radians)
	Wind: number, -- snail: 0..1 breathing in
	Boost: number, -- snail: 1 = sneezing now .. 0
}

function Mounts.NewState(): State
	return { Time = 0, Way = 0, Speed = 0, Air = 0, Up = 0, Spin = 0, Wind = 0, Boost = 0 }
end

local sin, cos, abs = math.sin, math.cos, math.abs
local POSES: { [string]: (State, { [string]: CFrame }) -> CFrame? } = {} -- fills joint turns, returns a turn of the whole mount

function POSES.stick(s, j)
	local go = math.min(1, s.Speed / 14)
	j.Stick = CFrame.new(0, sin(s.Way * 0.75) * 0.22 * go, 0) * A(0.2 + sin(s.Way * 0.75 + 1) * 0.16 * go + s.Air * 0.25, 0, 0)
	return nil
end

function POSES.chicken(s, j)
	local go = math.min(1, s.Speed / 10) * (1 - s.Air)
	local step = s.Way * 0.55
	local flap = if s.Air > 0.3 then 1 + sin(s.Time * 32) * 0.7 else 0.05 + abs(sin(step)) * 0.12 * go
	j.Body = CFrame.new(0, abs(cos(step)) * 0.25 * go + sin(s.Time * 2) * 0.03, 0) * A(0, 0, sin(step) * 0.09 * go)
	-- the head stays in place and then jumps after the body, like a real chicken
	local phase = step / PI % 1
	j.Head = CFrame.new(0, 0, (phase - 0.5) * 0.9 * go) * A(-0.1 * go, if go < 0.1 then math.round(sin(s.Time * 0.9) * 1.4) * 0.4 else 0, 0)
	j.WingL = A(0, 0, -flap)
	j.WingR = A(0, 0, flap)
	j.LegL = A(sin(step) * 0.7 * go + s.Air * 0.5, 0, 0)
	j.LegR = A(-sin(step) * 0.7 * go + s.Air * 0.5, 0, 0)
	return nil
end

function POSES.chair(s, j)
	j.Base = A(0, s.Way * 0.15, 0)
	j.Seat = CFrame.new(0, s.Air * 0.2, 0) * A(-math.min(1, s.Speed / 40) * 0.08, s.Spin, 0)
	return nil
end

function POSES.snail(s, j)
	local wave = sin(s.Way * 0.9)
	j.Foot = CFrame.new(0, 0, wave * 0.12)
	j.Shell = CFrame.new(0, s.Wind * 0.15, s.Boost * 0.6) * A(s.Wind * 0.12 - s.Boost * 0.18, 0, sin(s.Time * 1.7) * 0.03)
	j.Head = CFrame.new(0, s.Wind * 0.3, s.Wind * 0.5 - s.Boost * 0.25) * A(s.Wind * 0.5 - s.Boost * 0.55, sin(s.Time * 0.8) * 0.15 * (1 - s.Wind) * (1 - s.Boost), 0)
	return nil
end

function POSES.frog(s, j)
	local up = s.Air
	local croak = math.max(0, sin(s.Time * 2.1)) ^ 6
	j.Body = CFrame.new(0, sin(s.Time * 2.5) * 0.05 * (1 - up), 0) * A(math.clamp(s.Up / 160, -0.3, 0.3) * up, 0, 0)
	j.Throat = CFrame.new(0, 0, -croak * 0.6 * (1 - up)) * A(0, 0, 0)
	for _, side in { "L", "R" } do
		j["Leg" .. side] = CFrame.new(0, -0.2 * up, 1.1 * up) * A(-1.1 * up, 0, 0)
		j["Arm" .. side] = A(0.9 * up, 0, 0)
	end
	return nil
end

function POSES.bed(s, j)
	local go = math.min(1, s.Speed / 10) * (1 - s.Air)
	local step = s.Way * 0.6
	j.Body = CFrame.new(0, abs(sin(step)) * 0.2 * go + sin(s.Time * 1.6) * 0.05, 0) * A(0, 0, sin(step) * 0.05 * go)
	for joint, c in CORNERS do
		local swing = if c[1] * c[2] > 0 then 1 else -1
		j[joint] = A(sin(step) * 0.75 * go * swing + s.Air * 0.6 * c[2], 0, 0)
	end
	return nil
end

function POSES.llama(s, j)
	local go = math.min(1, s.Speed / 10) * (1 - s.Air)
	local step = s.Way * 0.5
	j.Body = CFrame.new(0, sin(step * 2) * 0.1 * go, 0) * A(0, 0, sin(step) * 0.07 * go)
	j.Head = A(sin(step * 2) * 0.12 * go + 0.05, sin(s.Time * 1.1) * 0.25, sin(step) * 0.1 * go)
	for joint, c in CORNERS do
		local swing = sin(step + (if c[1] * c[2] > 0 then 0 else PI))
		j[joint] = A(swing * 0.6 * go - s.Air * 0.5 * c[2], 0, 0)
	end
	return A(0, PI, 0) -- it looks at where you came from
end

function POSES.potato(s, j)
	j.Roll = A(-s.Way / SPUD, 0, 0)
	return nil
end

-- joint -> CFrame from the ground under the rider
function Mounts.Pose(id: string, s: State): { [string]: CFrame }
	local turns: { [string]: CFrame } = {}
	local whole = POSES[id](s, turns) or CFrame.identity
	local out = {}
	for joint, pivot in PIVOTS[id] do
		out[joint] = whole * CFrame.new(pivot) * (turns[joint] or CFrame.identity)
	end
	return out
end

-- The rider's joints, as in Shared/Emotes. A missing joint keeps its normal animation (their own legs run).
local function D(x: number, y: number?, z: number?): CFrame
	return A(rad(x), rad(y or 0), rad(z or 0))
end
function Mounts.RiderPose(def: Mount, s: State): { [string]: CFrame }
	local go = math.min(1, s.Speed / 12)
	if def.Rider == "Sit" then
		local wide = if def.Id == "chair" then 6 else 30
		local arms = if s.Boost > 0 or s.Air > 0.6 then 1 else 0 -- WHEEE
		local bob = sin(s.Way * 1.1) * 4 * go
		local pose = {
			Root = A(0, if def.Id == "chair" then s.Spin else 0, 0),
			Waist = D(-6 + bob - s.Wind * 10 + s.Boost * 22),
			Neck = D(4 - bob),
			RightHip = D(0, 0, wide) * D(80), LeftHip = D(0, 0, -wide) * D(80),
			RightKnee = D(-82), LeftKnee = D(-82),
			RightShoulder = D(48 + arms * 118 + bob, 0, 6 + arms * 14), LeftShoulder = D(48 + arms * 118 - bob, 0, -6 - arms * 14),
			RightElbow = D(28 - arms * 14), LeftElbow = D(28 - arms * 14),
		}
		return pose
	elseif def.Rider == "Sleep" then
		local breath = sin(s.Time * 1.6)
		return {
			Root = CFrame.new(0, 0.05 * breath + abs(sin(s.Way * 0.6)) * 0.2 * go, 0) * D(90),
			Neck = D(0, 0, 14 + breath * 3),
			Waist = D(breath * 2),
			RightShoulder = D(165, 0, 14), RightElbow = D(55), -- one arm under the head
			LeftShoulder = D(10, 0, -22 - s.Air * 60), LeftElbow = D(20),
			RightHip = D(2, 0, 5), LeftHip = D(6, 0, -5), RightKnee = D(-6), LeftKnee = D(-14),
		}
	elseif def.Rider == "Stand" then -- keeps the balance with the arms
		local sway = sin(s.Time * 5) * (6 + 12 * go)
		return {
			Waist = D(0, 0, sway * 0.4),
			RightShoulder = D(0, 0, 78 + sway), LeftShoulder = D(0, 0, -78 + sway), RightElbow = D(8), LeftElbow = D(8),
		}
	end
	local tug = sin(s.Way * 0.75) * 12 * go
	return { RightShoulder = D(52 + tug, 0, -8), LeftShoulder = D(52 + tug, 0, 8), RightElbow = D(30), LeftElbow = D(30) }
end

return Mounts
