-- PolicePlan: silly police chases (PoliceService, UI/Police, tests/police_test). All numbers, lines and the patrol car.
-- Reckless driving fills the wanted meter (Heat, 0..100), driving nicely empties it. Full = Deputy Doze comes after you
-- in the DONUT PATROL. Get away and you win a little cash, get caught and you pay for a joke ticket. Nothing else is at stake.
-- Lines: English, kid-friendly, no weapons, no real police names or badges, at most MAX_LENGTH characters.
-- The car looks towards -Z and stands on Y = 0.
local PolicePlan = {}

PolicePlan.Enabled = true
PolicePlan.MAX_LENGTH = 40

----------------------------------------------------------------------
-- Wanted meter
----------------------------------------------------------------------
PolicePlan.Snooze = Vector2.new(29, 54) -- X / Z of Officer Snooze on the hub (Shared/HubNpcs)
PolicePlan.HearRadius = 60 -- he hears horns from here
PolicePlan.SpeedZone = { X = 0, Z = 20, Radius = 85, Speed = 45 } -- the crossing in the middle of the hub
PolicePlan.Heat = {
	Horn = 18, -- every honk next to him (one per 1.6 s)
	Prop = 9, -- every flattened lamp, tree or bench
	Speed = 13, -- per second of speeding on the crossing: one pass is about 30
}
PolicePlan.CoolAfter = 2.5 -- s without any of it, then the meter goes down
PolicePlan.CoolPerSecond = 6
PolicePlan.ShowFrom = 15 -- one broken lamp is not worth a warning

----------------------------------------------------------------------
-- Chase
----------------------------------------------------------------------
PolicePlan.MaxChases = 3 -- on one server; everybody else stays at 99%
PolicePlan.Grace = 3 -- s at the start when nobody gets caught
PolicePlan.StartGap = 60 -- studs behind the car
PolicePlan.CatchGap = 14
PolicePlan.CatchSeconds = 1
PolicePlan.LoseGap = 190 -- that far away (after LoseAfter s) = he lost you
PolicePlan.LoseAfter = 8
PolicePlan.Rest = 90 -- s without a new wanted meter after a chase
PolicePlan.ShowEnd = 3 -- s the patrol car stays after the end
-- Speed = part of the car's own top speed, so every car can get away. A big gap makes him faster (Rubber).
-- PerSecond = income paid for each second of the chase (rule: far below 75% of the time played)
PolicePlan.Levels = {
	{ Seconds = 25, Speed = 0.82, MinCash = 300, Fame = 5 },
	{ Seconds = 32, Speed = 0.87, MinCash = 600, Fame = 8 },
	{ Seconds = 40, Speed = 0.905, MinCash = 1_200, Fame = 12 },
}
PolicePlan.PerSecond = 0.5
PolicePlan.Rubber = { From = 25, Per = 250, Max = 0.25 }
PolicePlan.Oops = { Min = 6, Max = 10, Seconds = 0.9, Speed = 0.4 } -- now and then he drops the donut and spins around
PolicePlan.Fine = { Share = 0.01, Base = 25, IncomeSeconds = 2, Max = 250_000 }

-- speed of the patrol car, studs/s
function PolicePlan.CopSpeed(level: number, carMax: number, gap: number): number
	local r = PolicePlan.Rubber
	return carMax * (PolicePlan.Levels[level].Speed + math.clamp((gap - r.From) / r.Per, 0, r.Max))
end

function PolicePlan.FineFor(cash: number, income: number): number
	local f = PolicePlan.Fine
	return math.max(0, math.floor(math.min(cash * f.Share, f.Base + income * f.IncomeSeconds, f.Max)))
end

function PolicePlan.PrizeFor(level: number, seconds: number, income: number): number
	local def = PolicePlan.Levels[level]
	local part = math.clamp(seconds / def.Seconds, 0, 1)
	return math.floor(math.max(def.MinCash * part, income * PolicePlan.PerSecond * def.Seconds * part))
end

function PolicePlan.Stars(level: number): string
	return string.rep("★", level) .. string.rep("☆", #PolicePlan.Levels - level)
end

----------------------------------------------------------------------
-- Talk. "D" = dispatch on the radio, "O" = Deputy Doze (also in a bubble over the car)
----------------------------------------------------------------------
PolicePlan.Deeds = { -- what the wanted meter says
	Horn = "Officer Snooze heard that!",
	Prop = "That lamp had a family!",
	Speed = "Slow down at the crossing!",
}
PolicePlan.Radio = {
	Start = {
		{ "O", "Pull over! Or don't. I need the cardio!" },
		{ "O", "Nobody move! Except me! I'm chasing!" },
		{ "D", "All units: that's just you, Doze." },
		{ "O", "Wee-woo! The siren is broken! WEE-WOO!" },
	},
	Chase = {
		{ "D", "Suspect is driving a... vehicle." },
		{ "D", "Doze, did you take my sandwich?" },
		{ "O", "I'm in third gear! I have two gears!" },
		{ "O", "My mom says I'm a great driver!" },
		{ "D", "Suspect last seen in front of you." },
		{ "O", "Is this the gas or the radio?" },
		{ "D", "Doze, your bath is ready." },
		{ "O", "I can't stop! No, really, I can't!" },
		{ "D", "Backup is coming. It's a duck." },
		{ "O", "Turn left! No, the other left!" },
		{ "D", "Please return the car by five." },
		{ "O", "Has anybody seen my glasses?" },
	},
	Close = {
		{ "O", "I can smell your air freshener!" },
		{ "O", "Almost got you! Please slow down!" },
		{ "O", "Smile! You're on my phone!" },
	},
	Far = {
		{ "O", "Wait! I dropped my hat!" },
		{ "D", "Doze, you are chasing a mailbox." },
		{ "O", "Not fair! You have a real engine!" },
	},
	Oops = {
		{ "O", "MY DONUT! IT ROLLED AWAY!" },
		{ "O", "A SPIDER! THERE'S A SPIDER!" },
		{ "O", "Coffee! Hot! Lap! HOT!" },
		{ "O", "Whoa! Who moved the steering wheel?" },
	},
	Caught = {
		{ "O", "Gotcha! Wait, how do tickets work?" },
		{ "O", "You're under a rest! Get some rest!" },
	},
	Escaped = {
		{ "O", "He turned into a dot! It's magic!" },
		{ "O", "I let you win. It's my lunch break." },
		{ "D", "Doze, come home. You did your best." },
	},
	Off = {
		{ "O", "Where did the car go? Hello?" },
		{ "O", "Never mind. My shift is over!" },
	},
} :: { [string]: { { string } } }

PolicePlan.Reasons = { -- on the ticket
	"Driving with too much face",
	"Being faster than a police car",
	"Making a lamp feel small",
	"Honking in the key of rude",
	"Having a car on a road",
	"Not waving back at a duck",
	"Turning without a dramatic pause",
	"Looking cool without a permit",
	"Waking up a sleeping officer",
	"Going vroom in a beep-beep zone",
}
PolicePlan.Excuses = { -- why he lost you, on the green card
	"Official report: the sun was too loud",
	"Official report: it was a very fast bush",
	"Official report: the donut needed him",
	"Official report: suspect was a cloud",
	"Official report: his shoelace came untied",
}

----------------------------------------------------------------------
-- The DONUT PATROL
----------------------------------------------------------------------
export type Part = {
	Name: string,
	Size: Vector3,
	CF: CFrame,
	Color: Color3,
	Shape: string?, -- "Ball" | "Cylinder"
	Neon: boolean?,
	Text: string?,
	Faces: { string }?, -- sides that carry the text
	Light: number?, -- 1 or 2: the two halves of the siren take turns
	Spin: number?, -- wheel radius: turns around X with the road
	Duck: number?, -- 1..n: towed, sways from side to side
}

local rgb = Color3.fromRGB
local BLUE, DARK, WHITE, INK = rgb(66, 112, 210), rgb(38, 46, 84), rgb(246, 246, 250), rgb(34, 32, 44)
local PINK, DOUGH, STEEL = rgb(255, 130, 190), rgb(226, 170, 104), rgb(160, 166, 182)

function PolicePlan.Parts(level: number): { Part }
	local out: { Part } = {}
	local function add(name: string, x: number, y: number, z: number, sx: number, sy: number, sz: number, color: Color3, more: any?)
		local p: any = { Name = name, Size = Vector3.new(sx, sy, sz), CF = CFrame.new(x, y, z), Color = color }
		for k, v in more or {} do
			if k == "Turn" then
				p.CF *= v
			else
				p[k] = v
			end
		end
		table.insert(out, p)
	end
	-- short, tall and round-eyed
	add("Body", 0, 2, 0, 6, 1.7, 9.4, BLUE)
	add("Doors", 0, 2.1, 0.5, 6.2, 1.3, 3.8, WHITE, { Text = "DONUT PATROL", Faces = { "Left", "Right" } })
	add("Hood", 0, 3, -3.1, 5.4, 0.5, 2.9, BLUE)
	add("Trunk", 0, 3, 3.6, 5.4, 0.5, 2, BLUE)
	add("Floor", 0, 2.9, 0.5, 5.4, 0.2, 4.4, INK)
	for _, sx in { -1, 1 } do
		add("Pillar", sx * 2.6, 4.6, -1.4, 0.3, 3.4, 0.3, WHITE)
		add("Pillar", sx * 2.6, 4.6, 2.5, 0.3, 3.4, 0.3, WHITE)
		add("Eye", sx * 1.9, 2.5, -4.7, 1.5, 1.5, 1.5, rgb(255, 246, 200), { Shape = "Ball", Neon = true })
		add("Pupil", sx * 1.75, 2.4, -5.35, 0.6, 0.6, 0.6, INK, { Shape = "Ball" })
		add("TailLight", sx * 2.3, 2.3, 4.72, 0.9, 0.5, 0.1, rgb(255, 70, 70), { Neon = true })
	end
	add("Roof", 0, 6.4, 0.5, 5.6, 0.35, 4.6, WHITE)
	add("Bumper", 0, 1.3, -4.9, 6.2, 0.5, 0.5, STEEL)
	add("Moustache", 0, 1.75, -4.85, 2.6, 0.4, 0.3, rgb(70, 44, 32))
	add("BackSign", 0, 1.7, 4.8, 3.2, 1, 0.1, rgb(255, 225, 90), { Text = "HOW'S MY CHASING?", Faces = { "Back" } })
	-- three wheels and one that is not
	for i, at in { { -2.9, -3 }, { 2.9, -3 }, { -2.9, 3 }, { 2.9, 3 } } do
		if i == 2 then
			add("SquareWheel", at[1], 1.3, at[2], 0.9, 2.1, 2.1, INK, { Spin = 1.3 })
		else
			add("Wheel", at[1], 1.3, at[2], 0.9, 2.6, 2.6, INK, { Shape = "Cylinder" })
			add("Hub", at[1] * 1.02, 1.3, at[2], 0.95, 1.1, 1.1, PINK, { Shape = "Cylinder" })
		end
	end
	-- Deputy Doze, much too big for the car
	local skin = rgb(224, 172, 132)
	add("Belly", 0, 4, 0.7, 2.6, 2, 1.8, BLUE)
	add("Badge", -0.7, 4.4, -0.24, 0.5, 0.5, 0.1, rgb(255, 210, 70))
	add("Head", 0, 5.55, 0.5, 1.4, 1.2, 1.3, skin)
	add("Nose", 0, 5.5, -0.25, 0.4, 0.36, 0.36, rgb(208, 140, 104))
	add("Beard", 0, 5.2, -0.18, 1, 0.24, 0.2, rgb(110, 70, 46))
	add("Cap", 0, 6.1, 0.45, 1.5, 0.35, 1.5, DARK)
	for _, sx in { -1, 1 } do
		add("Lid", sx * 0.34, 5.76, -0.17, 0.42, 0.14, 0.08, INK) -- fast asleep
		add("Arm", sx * 1.4, 4.3, -0.4, 0.55, 0.55, 2, BLUE)
		add("Hand", sx * 1.4, 4.3, -1.5, 0.55, 0.5, 0.5, skin)
	end
	add("Wheelring", 0, 3.9, -1.6, 0.2, 1.3, 1.3, INK, { Shape = "Cylinder", Turn = CFrame.Angles(0, math.rad(90), 0) })
	-- the donut on the roof is the siren
	for i = 1, 10 do
		local turn = CFrame.Angles(0, math.rad(36 * i), 0)
		local at = turn * Vector3.new(0, 0, -1.7)
		add("Dough", at.X, 7, at.Z + 0.5, 1.35, 0.8, 1.3, DOUGH, { Turn = turn })
		add("Icing", at.X, 7.45, at.Z + 0.5, 1.25, 0.3, 1.15, PINK, { Turn = turn })
	end
	add("Siren", -1.7, 7.9, 0.5, 1.1, 1.1, 1.1, rgb(255, 60, 70), { Shape = "Ball", Neon = true, Light = 1 })
	add("Siren", 1.7, 7.9, 0.5, 1.1, 1.1, 1.1, rgb(60, 130, 255), { Shape = "Ball", Neon = true, Light = 2 })
	if level >= 2 then -- a rocket held on with tape
		add("Rocket", 0, 4, 4.3, 3.4, 1.5, 1.5, rgb(230, 70, 70), { Shape = "Cylinder", Turn = CFrame.Angles(0, math.rad(90), 0) })
		add("Tape", 0, 4, 4, 1.7, 1.7, 0.6, STEEL)
		add("Flame", 0, 4, 6.4, 1.2, 1.2, 1.2, rgb(255, 170, 50), { Shape = "Ball", Neon = true })
		add("Flame", 0, 4, 7.2, 0.8, 0.8, 0.8, rgb(255, 230, 120), { Shape = "Ball", Neon = true })
	end
	if level >= 3 then -- the backup has arrived
		for i = 1, 3 do
			local z = 7 + i * 3.2
			add("Duck", 0, 1.2, z, 2.2, 2, 2.4, rgb(255, 214, 60), { Shape = "Ball", Duck = i })
			add("DuckHead", 0, 2.6, z - 0.7, 1.3, 1.3, 1.3, rgb(255, 214, 60), { Shape = "Ball", Duck = i })
			add("Beak", 0, 2.5, z - 1.5, 0.7, 0.25, 0.6, rgb(255, 140, 40), { Duck = i })
			add("DuckCap", 0, 3.25, z - 0.7, 0.9, 0.3, 0.9, DARK, { Duck = i })
		end
	end
	return out
end

return PolicePlan
