-- HubNpcs: the weird locals of Creator Island (hub). Decoration only: no quests, no rewards, no server part.
-- Pure rules, used by client/HubNpcs.client.luau and tests/hub_npcs_test:
--   * List: who lives here, where they stand or walk, what they say and what happens when you talk to them.
--   * Parts(npc) + Pose(npc, mood, time): the model on 8 joints and its animation.
--   * At(route, time): walkers follow the server clock, so everybody sees them in the same place.
--   * FanStep / StatueStep: the fan who follows you and the "statue" who only moves when you look away. Those two are
--     different for every player.
-- New NPC = an entry in LIST + a builder in LOOKS. New prop on the hub: run the test, it knows the free spots.
-- Lines: English, kid-friendly, at most MAX_LENGTH characters, no emoji, no real people, no begging for Robux.
-- Units: world studs. A model looks towards -Z, its feet stand at Y = 0. Yaw 0 = looks to -Z, 180 = to +Z.

local HubNpcs = {}

HubNpcs.MAX_LENGTH = 46

----------------------------------------------------------------------
-- Who is who
----------------------------------------------------------------------
export type Say = { At: number, Text: string } -- Text may hold {name} or {theory}
export type Act = {
	Prompt: string, -- on the button
	Time: number,
	Fx: { { At: number, Kind: string } }?, -- Flash, Bonk, Feathers, Poof, Whistle
	Talks: { { Say } }, -- one of them, never the same twice in a row
	Enough: { { Say } }, -- instead, when somebody keeps pressing
}
export type Npc = {
	Id: string,
	Name: string,
	X: number,
	Z: number,
	Yaw: number,
	Still: boolean?, -- does not turn towards you
	Way: { { number } }?, -- closed loop of { x, z }
	Speed: number?,
	Pause: number?, -- seconds at every point of the way
	Idle: { string },
	Hello: { string }, -- the first words when you come close
	Dance: { string }, -- you dance next to them
	Car: { string }?, -- you drive by too fast
	Loot: { string }?, -- you carry a stolen influencer
	Crown: { string }?,
	Act: Act,
}

local function ring(x: number, z: number, r: number, n: number): { { number } }
	local out = {}
	for i = 0, n - 1 do
		local a = i / n * 2 * math.pi
		table.insert(out, { x + math.sin(a) * r, z + math.cos(a) * r })
	end
	return out
end

HubNpcs.List = {
	{
		Id = "kevin", Name = "Kevin, Your Biggest Fan",
		X = -16, Z = 38, Yaw = 0,
		Idle = {
			"I have your poster on my ceiling!",
			"I named my goldfish after you!",
			"I waited here for nine days!",
			"Can I have your shoe? Any shoe?",
			"I breathe the same air as you! Wow!",
			"I made a cake that looks like you.",
			"You blinked! I got it on video!",
		},
		Hello = { "OMG! OMG! It's {name}!", "It's YOU! It's really YOU!", "{name}! Over here! It's Kevin!" },
		Dance = { "I'm dancing with a STAR!", "Best. Day. EVER!" },
		Loot = { "Is that influencer a present for me?!" },
		Crown = { "A CROWN?! I can't feel my legs!" },
		Act = {
			Prompt = "Take a selfie", Time = 6.2, Fx = { { At = 1.3, Kind = "Flash" } },
			Talks = {
				{ { At = 0, Text = "SELFIE! Say cheese!" }, { At = 1.7, Text = "I will never wash this phone." } },
				{ { At = 0, Text = "Chin up! No, my chin!" }, { At = 1.7, Text = "It's blurry. IT'S PERFECT!" } },
				{ { At = 0, Text = "Closer! Clooooser!" }, { At = 1.7, Text = "My mom won't believe this!" } },
			},
			Enough = { { { At = 0, Text = "Selfie number {count}!" }, { At = 1.7, Text = "My phone is full. Worth it." } } },
		},
	},
	{
		Id = "gertrude", Name = "Granny Gertrude",
		X = 41, Z = 27.5, Yaw = 0, Way = { { 41, 27.5 }, { 50, 27.5 } }, Speed = 1.6, Pause = 14,
		Idle = {
			"Influencers! In my day we had potatoes.",
			"Get a real job! Like yelling at people.",
			"I had one follower. I married him.",
			"Turn that music down! What music? ALL OF IT!",
			"They filmed my soup. MY SOUP!",
			"Is that a haircut or an accident?",
			"I unsubscribed from the whole island.",
		},
		Hello = { "Oh great. Another influencer.", "Stand up straight, {name}!", "You! Off my pavement!" },
		Dance = { "Hmpf. My hip did that in 1962.", "You call that dancing? Watch THIS!" },
		Car = { "SLOW DOWN, YOU MANIAC!", "I WROTE DOWN YOUR NUMBER PLATE!", "THIS IS A PAVEMENT, NOT A RACE TRACK!" },
		Loot = { "Good. Take that one far away." },
		Crown = { "Take that hat off when I'm talking!" },
		Act = {
			Prompt = "Say hi", Time = 3.6, Fx = { { At = 0.6, Kind = "Bonk" } },
			Talks = {
				{ { At = 0.65, Text = "BONK! That's for the loud music!" } },
				{ { At = 0.65, Text = "BONK! That's for the duck faces!" } },
				{ { At = 0.65, Text = "BONK! Eat a vegetable!" } },
				{ { At = 0.65, Text = "BONK! And call your grandma!" } },
			},
			Enough = { { { At = 0.65, Text = "BONK! I can do this all day, sweetie." } } },
		},
	},
	{
		Id = "gary", Name = "Tinfoil Gary",
		X = 76, Z = -80, Yaw = 50,
		Idle = {
			"The pond duck is a camera. Look at it.",
			"Why is the sky blue? WHO PAID FOR IT?",
			"This island floats. Nobody asks why!",
			"I sleep with one shoe on. Just in case.",
			"The crates count US.",
			"Blink twice if you can hear me.",
			"There are no birds. Only that one guy.",
		},
		Hello = { "Psst! {name}! Were you followed?", "Don't look up. Don't look down either.", "Finally! Somebody without a drone!" },
		Dance = { "Good. Dancing confuses the satellites.", "Yes! Shake off the trackers!" },
		Loot = { "They let you carry it. ASK YOURSELF WHY." },
		Crown = { "That crown has wifi. Take it off!" },
		Act = {
			Prompt = "Ask for the truth", Time = 6,
			Talks = {
				{ { At = 0, Text = "Is anybody listening? Okay..." }, { At = 1.9, Text = "{theory}" } },
				{ { At = 0, Text = "You didn't hear it from me..." }, { At = 1.9, Text = "{theory}" } },
				{ { At = 0, Text = "I drew a map of it. With crayons." }, { At = 1.9, Text = "{theory}" } },
			},
			Enough = { { { At = 0, Text = "You ask a LOT of questions..." }, { At = 1.9, Text = "Are you one of THEM?!" } } },
		},
	},
	{
		Id = "statue", Name = "Definitely A Statue",
		X = -76, Z = -92, Yaw = -140, Still = true,
		Idle = { "I am made of stone.", "Statues can't talk.", "Nothing to see here.", "Do statues sneeze? Asking for a friend." },
		Hello = { "...", "Just a normal statue. Move along." },
		Dance = { "Must... not... dance..." },
		Loot = { "I saw nothing. I have stone eyes." },
		Act = {
			Prompt = "Poke", Time = 3, Fx = { { At = 0.05, Kind = "Poof" } },
			Talks = {
				{ { At = 0.3, Text = "Ow." }, { At = 1.4, Text = "I mean... stone noises." } },
				{ { At = 0.3, Text = "Hihihi! Stop it, that tickles!" } },
				{ { At = 0.3, Text = "I did NOT move. You moved." } },
				{ { At = 0.3, Text = "That was my good elbow." } },
			},
			Enough = { { { At = 0.3, Text = "Please. This is a museum." } } },
		},
	},
	{
		Id = "coo", Name = "Mr. Coo, Normal Human",
		X = -28, Z = -188, Yaw = 0, Way = { { -28, -188 }, { -41, -182 } }, Speed = 2.6, Pause = 9,
		Idle = {
			"Good day, fellow human. Coo.",
			"I love my job at the business factory.",
			"I too have two legs and no wings.",
			"Are you going to finish that pretzel?",
			"My hobbies: taxes, bread, statues.",
			"I am one man. Not three of anything.",
			"I flew here. BY PLANE. By plane.",
		},
		Hello = { "Hello, {name}. Lovely crumbs today.", "Greetings! I am an adult.", "Coo. I mean, hello." },
		Dance = { "This is how we humans flap!", "Left wing up! ARM. Left arm." },
		Car = { "COO! CAR! EVERYBODY FLY! I mean, run!" },
		Act = {
			Prompt = "Shake hands", Time = 4.2, Fx = { { At = 0.7, Kind = "Feathers" } },
			Talks = {
				{ { At = 0.2, Text = "Ah, a firm human hand sha- COO!" }, { At = 2.4, Text = "That was... my hat. My hat flew." } },
				{ { At = 0.2, Text = "Careful! Kyle is holding the arm!" }, { At = 2.4, Text = "There is no Kyle." } },
				{ { At = 0.2, Text = "Don't squeeze the middle one!" }, { At = 2.4, Text = "The middle... of my human body." } },
			},
			Enough = { { { At = 0.2, Text = "Bread first. Then we talk." } } },
		},
	},
	{
		Id = "larry", Name = "Lost Larry",
		X = -104, Z = 31.2, Yaw = 0, Way = { { -104, 31.2 }, { 104, 31.2 }, { 104, -30 }, { -104, -30 } }, Speed = 5, Pause = 5,
		Idle = {
			"Excuse me, is this the airport?",
			"This map is of a different planet.",
			"I only went out to buy milk. In March.",
			"I passed that lamp four times today.",
			"My GPS just said 'good luck'.",
			"North is where my nose points, right?",
			"The brochure said beach. I see no beach.",
		},
		Hello = { "Oh! A local! Hello, {name}!", "Do you speak Map?", "Help! Which way is... anything?" },
		Dance = { "Is this a local tradition? Lovely!", "I'll put this in my travel diary!" },
		Car = { "TAXI! TAXI! Aw, never mind.", "Oh, so THIS is the road!" },
		Act = {
			Prompt = "Give directions", Time = 4.6,
			Talks = {
				{ { At = 0.2, Text = "Left at the duck? Got it!" }, { At = 2.4, Text = "*points right* This way!" } },
				{ { At = 0.2, Text = "So I'm holding it upside down?" }, { At = 2.4, Text = "No, the island is upside down." } },
				{ { At = 0.2, Text = "Straight ahead. Easy!" }, { At = 2.4, Text = "Which one is ahead again?" } },
			},
			Enough = { { { At = 0.2, Text = "I liked it better when I was lost." } } },
		},
	},
	{
		Id = "snooze", Name = "Officer Snooze",
		X = 29, Z = 54, Yaw = 0, Still = true,
		Idle = {
			"Zzz... stop... or I say stop again... zzz",
			"Zzz... no, YOU'RE under arrest... zzz",
			"Zzz... five more minutes, chief... zzz",
			"Zzz... donuts... so many donuts... zzz",
			"Zzz... I'm watching you... zzz",
		},
		Hello = { "Zzz... who goes there... zzz" },
		Dance = { "Zzz... nice moves, citizen... zzz" },
		Car = { "Zzz... that's a parking ticket... zzz" },
		Loot = { "Zzz... stolen? Never seen it... zzz", "Zzz... have a nice crime... zzz" },
		Act = {
			Prompt = "Wake up", Time = 5, Fx = { { At = 0.1, Kind = "Whistle" } },
			Talks = {
				{ { At = 0.1, Text = "NOBODY MOVE! I WAS AWAKE!" }, { At = 2.6, Text = "All quiet. Great work, me... zzz" } },
				{ { At = 0.1, Text = "WHO STOLE THE... what do we sell?" }, { At = 2.6, Text = "Not my shift anyway... zzz" } },
				{ { At = 0.1, Text = "FREEZE! Not you. The cone." }, { At = 2.6, Text = "The cone looks innocent... zzz" } },
			},
			Enough = { { { At = 0.1, Text = "I'll arrest you! Tomorrow!" }, { At = 2.6, Text = "Tomorrow is Sunday... zzz" } } },
		},
	},
	{
		Id = "sweat", Name = "Coach Sweat",
		X = 0, Z = -41, Yaw = 180, Way = ring(0, -104, 63, 20), Speed = 9,
		Idle = {
			"Pain is just spicy tired!",
			"I run from my problems! Lap 9,000!",
			"Breakfast? I eat stairs!",
			"My sweat has its own sweat!",
			"Sleep is just lazy lying down!",
			"One more lap! I said that in 2019!",
			"You miss all the squats you don't squat!",
		},
		Hello = { "{name}! DROP AND GIVE ME 20!", "MOVE IT! Warm-up was yesterday!", "HUP HUP HUP! Hello! HUP HUP!" },
		Dance = { "CARDIO! YES! FEEL THE BURN!", "NOW DO IT WITH A FRIDGE!" },
		Car = { "CARS ARE LEGS FOR QUITTERS!" },
		Loot = { "CARRYING PEOPLE! GREAT WORKOUT!" },
		Crown = { "HEAVY HEAD! STRONG NECK!" },
		Act = {
			Prompt = "Get motivated", Time = 5, Fx = { { At = 0.05, Kind = "Whistle" } },
			Talks = {
				{ { At = 0, Text = "JUMPING JACKS! WITH ME!" }, { At = 2.6, Text = "If you can dream it, you slept too long!" } },
				{ { At = 0, Text = "BELIEVE IN YOUR KNEES!" }, { At = 2.6, Text = "Your knees believe in YOU!" } },
				{ { At = 0, Text = "WHO IS A WINNER?!" }, { At = 2.6, Text = "Me! But you are a close ninth!" } },
				{ { At = 0, Text = "BE THE CRATE YOU WANT TO OPEN!" }, { At = 2.6, Text = "I don't know what that means either!" } },
			},
			Enough = { { { At = 0, Text = "TOO MUCH MOTIVATION!" }, { At = 2.6, Text = "You could lift the island now!" } } },
		},
	},
} :: { Npc }

HubNpcs.ById = {} :: { [string]: Npc }
for _, npc in HubNpcs.List do
	HubNpcs.ById[npc.Id] = npc
end

-- Tinfoil Gary's truths: {Who} {Does} {What}.
HubNpcs.Theory = {
	Who = { "The crates", "The base cats", "The clouds", "The balloons", "Golden phones", "All pigeons", "The food trucks", "Trampolines" },
	Does = { "are run by", "work for", "report to", "are afraid of", "are secretly", "belong to" },
	What = { "one big potato", "the pond duck", "three pigeons", "Granny Gertrude", "a wizard", "bees", "my old barber" },
}

function HubNpcs.MakeTheory(roll: () -> number): string
	local T = HubNpcs.Theory
	local function pick(list: { string }): string
		return list[math.min(#list, math.floor(roll() * #list) + 1)]
	end
	return `{pick(T.Who)} {pick(T.Does)} {pick(T.What)}.`
end

-- fills the blanks; a name that doesn't fit becomes "friend"
function HubNpcs.Fill(text: string, name: string, count: number, roll: () -> number): string
	local room = HubNpcs.MAX_LENGTH - (#text - #"{name}")
	local who = if #name > 0 and #name <= room then name else "friend"
	-- functions, not strings: a "%" in the replacement would break gsub
	text = text:gsub("{name}", function()
		return who
	end)
	text = text:gsub("{count}", function()
		return tostring(count)
	end)
	text = text:gsub("{theory}", function()
		return HubNpcs.MakeTheory(roll)
	end)
	return text
end

----------------------------------------------------------------------
-- Walkers
----------------------------------------------------------------------
export type Leg = { At: number, Time: number, Walk: boolean, From: Vector3, To: Vector3 }
export type Route = { Legs: { Leg }, Time: number }

function HubNpcs.Route(npc: Npc): Route?
	local way = npc.Way
	if not way then
		return nil
	end
	local legs: { Leg } = {}
	local clock = 0
	local speed, pause = npc.Speed or 4, npc.Pause or 0
	for i, p in way do
		local q = way[i % #way + 1]
		local a, b = Vector3.new(p[1], 0, p[2]), Vector3.new(q[1], 0, q[2])
		if pause > 0 then
			table.insert(legs, { At = clock, Time = pause, Walk = false, From = a, To = a })
			clock += pause
		end
		local time = (b - a).Magnitude / speed
		table.insert(legs, { At = clock, Time = time, Walk = true, From = a, To = b })
		clock += time
	end
	return { Legs = legs, Time = clock }
end

-- walking?, place (Y = 0), direction of the leg
function HubNpcs.At(route: Route, t: number): (boolean, Vector3, Vector3)
	t %= route.Time
	local leg = route.Legs[1]
	for _, l in route.Legs do -- a handful
		if l.At > t then
			break
		end
		leg = l
	end
	local pos = leg.From:Lerp(leg.To, math.clamp((t - leg.At) / leg.Time, 0, 1))
	local d = leg.To - leg.From
	return leg.Walk, pos, if d.Magnitude > 0.01 then d.Unit else Vector3.zero
end

----------------------------------------------------------------------
-- Kevin the fan: runs after you on the plaza, gives up after a while
----------------------------------------------------------------------
HubNpcs.Fan = {
	MinX = -72, MaxX = 9, MinZ = 28, MaxZ = 54, -- the plaza left of the community chest
	See = 34, -- notices you
	Lose = 46,
	Near = 6, -- stops this far from you
	Run = 14,
	Walk = 6,
	Follow = 25, -- seconds of love
	Rest = 40, -- then this long at home
}
HubNpcs.GaveUp = { "Okay... I'll wait here. Forever.", "I need to breathe. BRB, {name}!", "My legs quit. My heart didn't!" }
export type FanState = { Pos: Vector3, Following: boolean, Since: number, RestUntil: number }

-- moves s.Pos (Y = 0); returns mood and what happened ("Found" / "GaveUp" / nil)
function HubNpcs.FanStep(s: FanState, player: Vector3?, now: number, dt: number): (string, string?)
	local F = HubNpcs.Fan
	local home = HubNpcs.ById.kevin
	local event: string? = nil
	local flat = if player then Vector3.new(player.X, 0, player.Z) else nil
	local dist = if flat then (flat - s.Pos).Magnitude else math.huge
	if s.Following and (dist > F.Lose or now - s.Since > F.Follow) then
		s.Following = false
		s.RestUntil = now + F.Rest
		event = if dist <= F.Lose then "GaveUp" else nil
	elseif not s.Following and dist < F.See and now >= s.RestUntil then
		s.Following, s.Since = true, now
		event = "Found"
	end
	local goal, speed = Vector3.new(home.X, 0, home.Z), F.Walk
	if s.Following and flat then
		speed = F.Run
		local away = s.Pos - flat
		goal = if dist <= F.Near + 1 then s.Pos else flat + (if away.Magnitude > 0.1 then away.Unit else Vector3.new(0, 0, -1)) * F.Near
	end
	goal = Vector3.new(math.clamp(goal.X, F.MinX, F.MaxX), 0, math.clamp(goal.Z, F.MinZ, F.MaxZ))
	local way = goal - s.Pos
	if way.Magnitude < 0.2 then
		return "Idle", event
	end
	s.Pos += way.Unit * math.min(way.Magnitude, speed * dt)
	return if s.Following then "Run" else "Walk", event
end

----------------------------------------------------------------------
-- The statue: every time you look away it stands closer, in another pose
----------------------------------------------------------------------
HubNpcs.Statue = {
	MinX = -81, MaxX = -67, MinZ = -138, MaxZ = -78, -- lawn between the Crown Clash arena and the bases
	See = 60,
	Step = 9,
	Near = 5, -- never closer
	Hidden = 0.5, -- seconds out of sight before it dares
	Poses = 6,
}
export type StatueState = { Pos: Vector3, Pose: number, HiddenFor: number, Moved: boolean }

-- returns true when it just moved
function HubNpcs.StatueStep(s: StatueState, player: Vector3?, seen: boolean, dt: number): boolean
	local S = HubNpcs.Statue
	if seen then
		s.HiddenFor, s.Moved = 0, false
		return false
	end
	s.HiddenFor += dt
	if s.Moved or s.HiddenFor < S.Hidden or not player then
		return false
	end
	s.Moved = true -- one step for every look away
	local way = Vector3.new(player.X, 0, player.Z) - s.Pos
	if way.Magnitude > S.See then
		local home = HubNpcs.ById.statue
		s.Pos, s.Pose = Vector3.new(home.X, 0, home.Z), 1
		return false
	end
	local step = math.min(S.Step, way.Magnitude - S.Near)
	if step > 0 then
		local p = s.Pos + way.Unit * step
		s.Pos = Vector3.new(math.clamp(p.X, S.MinX, S.MaxX), 0, math.clamp(p.Z, S.MinZ, S.MaxZ))
	end
	s.Pose = s.Pose % S.Poses + 1
	return true
end

----------------------------------------------------------------------
-- Models: parts on joints
----------------------------------------------------------------------
export type PartDef = {
	Joint: string, Name: string, Size: Vector3, CF: CFrame, Color: Color3,
	Shape: string?, Neon: boolean?, Alpha: number?, Text: string?, Shadow: boolean?,
}
HubNpcs.Joints = { "Ground", "Body", "Head", "ArmL", "ArmR", "LegL", "LegR", "Hand" }

local rgb = Color3.fromRGB
local A = CFrame.Angles
local INK = rgb(28, 24, 38)
local WHITE = rgb(248, 248, 252)

type Adder = (joint: string, name: string, x: number, y: number, z: number, sx: number, sy: number, sz: number, color: Color3, extra: any?) -> ()

type Basic = { Skin: Color3, Shirt: Color3, Pants: Color3, Shoes: Color3, Hands: Color3?, Sleeve: Color3? }
-- body, arms and legs of a normal person
local function person(add: Adder, c: Basic)
	add("Body", "Torso", 0, 1, 0, 1.9, 2, 1.05, c.Shirt, { Shadow = true })
	add("Body", "Belt", 0, 0.08, 0, 1.94, 0.24, 1.1, c.Pants)
	add("Head", "Skull", 0, 0.62, 0, 1.25, 1.25, 1.2, c.Skin, { Shadow = true })
	for i, s in { -1, 1 } do
		local arm, leg = if i == 1 then "ArmL" else "ArmR", if i == 1 then "LegL" else "LegR"
		add(arm, "Sleeve", 0, -0.5, 0, 0.66, 1.2, 0.72, c.Sleeve or c.Shirt)
		add(arm, "Hand", 0, -1.4, 0, 0.56, 0.62, 0.62, c.Hands or c.Skin)
		add(leg, "Leg", 0, -0.82, 0, 0.84, 1.64, 0.9, c.Pants)
		add(leg, "Shoe", 0, -1.8, -0.12, 0.9, 0.4, 1.2, c.Shoes)
		add("Head", "Ear", s * 0.66, 0.6, 0, 0.14, 0.32, 0.26, c.Skin)
	end
end

local function eyes(add: Adder, y: number, size: number, iris: Color3, wide: number?)
	for _, s in { -1, 1 } do
		add("Head", "Eye", s * (wide or 0.28), y, -0.6, size, size * 1.15, 0.08, WHITE)
		add("Head", "Pupil", s * (wide or 0.28), y, -0.65, size * 0.5, size * 0.6, 0.06, iris)
	end
end

local function brows(add: Adder, y: number, tilt: number, color: Color3)
	for _, s in { -1, 1 } do
		add("Head", "Brow", s * 0.3, y, -0.63, 0.42, 0.11, 0.1, color, { Turn = A(0, 0, s * tilt) })
	end
end

local LOOKS: { [string]: (Adder) -> () } = {}

function LOOKS.kevin(add)
	local pink, hair = rgb(255, 84, 160), rgb(122, 72, 40)
	person(add, { Skin = rgb(255, 214, 178), Shirt = WHITE, Sleeve = pink, Pants = rgb(70, 110, 210), Shoes = rgb(255, 210, 60) })
	add("Body", "Shirt", 0, 1.05, -0.54, 1.5, 0.9, 0.06, pink, { Text = "I LOVE\nYOU" })
	eyes(add, 0.72, 0.42, rgb(90, 60, 200))
	add("Head", "Mouth", 0, 0.24, -0.61, 0.62, 0.3, 0.06, rgb(150, 30, 60))
	add("Head", "Teeth", 0, 0.33, -0.64, 0.5, 0.1, 0.05, WHITE)
	add("Head", "Hair", 0, 1.28, 0.05, 1.36, 0.34, 1.3, hair)
	add("Head", "Tuft", 0.1, 1.55, -0.2, 0.4, 0.4, 0.4, hair, { Turn = A(0.4, 0.3, 0.5) })
	add("Head", "Band", 0, 1.06, 0, 1.33, 0.2, 1.27, pink, { Neon = true })
	for _, s in { -1, 1 } do -- fan headband on springs
		add("Head", "Spring", s * 0.42, 1.75, 0, 0.08, 0.7, 0.08, rgb(150, 150, 165))
		add("Head", "Star", s * 0.42, 2.2, 0, 0.42, 0.42, 0.18, rgb(255, 214, 60), { Neon = true, Turn = A(0, 0, math.pi / 4) })
	end
	add("Hand", "Phone", 0, 0.1, -0.2, 0.55, 0.95, 0.1, INK)
	add("Hand", "Screen", 0, 0.1, -0.13, 0.46, 0.82, 0.06, rgb(120, 225, 255), { Neon = true })
end

function LOOKS.gertrude(add)
	local hair, dress = rgb(214, 206, 232), rgb(150, 92, 176)
	person(add, { Skin = rgb(246, 208, 184), Shirt = dress, Pants = rgb(196, 150, 130), Shoes = rgb(255, 140, 170) })
	add("Body", "Skirt", 0, -0.35, 0, 2.15, 1.2, 1.4, dress)
	add("Body", "Apron", 0, 0.05, -0.72, 1.3, 1.9, 0.06, rgb(255, 246, 226))
	add("Body", "Shawl", 0, 1.72, 0, 2.3, 0.6, 1.35, rgb(94, 190, 168))
	add("Head", "Hair", 0, 1.2, 0.12, 1.45, 0.55, 1.35, hair)
	add("Head", "Bun", 0, 1.7, 0.3, 0.85, 0.85, 0.85, hair, { Shape = "Ball" })
	for i = -1, 1 do
		add("Head", "Curler", i * 0.42, 1.52, -0.35, 0.36, 0.34, 0.34, rgb(255, 120, 190), { Shape = "Cylinder" })
	end
	eyes(add, 0.66, 0.26, rgb(70, 110, 90))
	for _, s in { -1, 1 } do
		add("Head", "Glass", s * 0.29, 0.62, -0.69, 0.5, 0.44, 0.05, rgb(190, 235, 255), { Alpha = 0.55 })
		add("Head", "Rim", s * 0.29, 0.38, -0.7, 0.54, 0.07, 0.07, rgb(255, 200, 70))
	end
	brows(add, 0.96, 0.4, rgb(170, 160, 190))
	add("Head", "Nose", 0, 0.46, -0.7, 0.24, 0.26, 0.26, rgb(240, 176, 156))
	add("Head", "Frown", 0, 0.18, -0.61, 0.5, 0.09, 0.06, rgb(150, 60, 70))
	-- a cane with a golden duck head
	add("Hand", "Cane", 0, -0.82, 0, 0.2, 2.6, 0.2, rgb(120, 74, 44))
	add("Hand", "CaneTop", 0, 0.52, -0.1, 0.5, 0.4, 0.6, rgb(255, 204, 70))
	add("Hand", "CaneBeak", 0, 0.46, -0.5, 0.3, 0.14, 0.28, rgb(255, 130, 50))
end

function LOOKS.gary(add)
	local foil, coat = rgb(206, 214, 226), rgb(108, 118, 84)
	person(add, { Skin = rgb(236, 196, 160), Shirt = coat, Pants = rgb(84, 74, 66), Shoes = rgb(70, 58, 50) })
	add("Body", "Tie", 0.1, 1.15, -0.55, 0.3, 1.2, 0.07, rgb(230, 120, 50), { Turn = A(0, 0, 0.16) })
	-- tinfoil hat: crumpled cone with an antenna
	add("Head", "FoilRim", 0, 1.16, 0, 1.75, 0.18, 1.7, foil, { Turn = A(0.05, 0.2, 0.05) })
	add("Head", "FoilLow", 0, 1.45, 0, 1.3, 0.55, 1.25, foil, { Turn = A(0, 0.3, 0.05) })
	add("Head", "FoilMid", 0.04, 1.9, 0, 0.85, 0.5, 0.85, rgb(226, 232, 242), { Turn = A(0, 0.7, -0.08) })
	add("Head", "FoilTip", 0, 2.28, 0.02, 0.42, 0.45, 0.42, foil, { Turn = A(0, 0.2, 0.12) })
	add("Head", "Antenna", 0.05, 2.75, 0, 0.07, 0.7, 0.07, INK)
	add("Head", "Blink", 0.05, 3.15, 0, 0.24, 0.24, 0.24, rgb(255, 60, 70), { Shape = "Ball", Neon = true })
	-- one eye much bigger than the other
	add("Head", "Eye", -0.3, 0.7, -0.6, 0.52, 0.58, 0.08, WHITE)
	add("Head", "Pupil", -0.3, 0.7, -0.65, 0.13, 0.15, 0.06, INK)
	add("Head", "Eye", 0.3, 0.7, -0.6, 0.34, 0.36, 0.08, WHITE)
	add("Head", "Pupil", 0.3, 0.7, -0.65, 0.13, 0.15, 0.06, INK)
	add("Head", "Beard", 0, 0.12, -0.34, 1.1, 0.5, 0.7, rgb(120, 84, 56))
	add("Head", "Mouth", 0, 0.28, -0.7, 0.4, 0.14, 0.06, rgb(90, 24, 34))
	-- sign on a stick
	add("Hand", "Stick", 0, 0.9, 0, 0.18, 4.2, 0.18, rgb(166, 120, 74))
	add("Hand", "Sign", 0, 3.1, -0.14, 2.7, 1.7, 0.12, rgb(206, 160, 104), { Text = "THE DUCK\nKNOWS", Shadow = true })
end

function LOOKS.statue(add)
	local stone, dark, gold = rgb(186, 188, 196), rgb(150, 152, 162), rgb(214, 180, 90)
	person(add, { Skin = stone, Shirt = stone, Pants = dark, Shoes = dark })
	add("Body", "Toga", 0, 0.95, -0.03, 1.2, 2.25, 1.16, rgb(204, 206, 214), { Turn = A(0, 0, 0.5) })
	add("Body", "Skirt", 0, -0.3, 0, 2.05, 1.1, 1.25, rgb(204, 206, 214))
	add("Head", "Hair", 0, 1.26, 0.08, 1.4, 0.4, 1.32, dark)
	for i = 0, 6 do -- laurel wreath
		local a = (i - 3) * 0.55
		add("Head", "Leaf", math.sin(a) * 0.76, 1.12, -math.cos(a) * 0.72, 0.34, 0.24, 0.16, gold, { Turn = A(0, -a, 0.5) })
	end
	add("Head", "Nose", 0, 0.52, -0.68, 0.22, 0.4, 0.2, stone)
	for _, s in { -1, 1 } do
		add("Head", "Eye", s * 0.28, 0.72, -0.6, 0.32, 0.2, 0.08, rgb(222, 224, 230))
	end
	add("Head", "Pupil", -0.24, 0.72, -0.65, 0.1, 0.14, 0.05, INK) -- the eyes are not stone at all
	add("Head", "Pupil", 0.32, 0.72, -0.65, 0.1, 0.14, 0.05, INK)
	add("Head", "Mouth", 0, 0.22, -0.61, 0.4, 0.08, 0.06, dark)
	add("Hand", "Book", 0, -0.15, 0, 0.7, 0.9, 0.22, dark)
	-- it even brought its own base
	add("Ground", "Base", 0, 0.2, 0, 2.8, 0.4, 2.8, dark, { Shadow = true })
	add("Ground", "Plate", 0, 0.21, -1.43, 1.8, 0.3, 0.06, gold, { Text = "STATUE (REAL)" })
end

function LOOKS.coo(add)
	-- three pigeons in one trench coat
	local coat, dark, grey, neck = rgb(196, 158, 104), rgb(164, 126, 78), rgb(136, 146, 172), rgb(82, 170, 140)
	add("Body", "Coat", 0, 0.85, 0, 1.9, 2.4, 1.3, coat, { Shadow = true })
	add("Body", "CoatLow", 0, -0.75, 0, 2.2, 1.3, 1.55, coat)
	add("Body", "Belt", 0, 0.15, 0, 2, 0.24, 1.4, dark)
	add("Body", "Buckle", 0, 0.15, -0.72, 0.36, 0.34, 0.08, rgb(255, 206, 80))
	add("Body", "Slit", 0, 0.98, -0.66, 0.62, 0.62, 0.06, INK) -- the middle one looks out
	add("Body", "Slit", 0.1, -0.7, -0.78, 0.7, 0.55, 0.06, INK) -- and the lowest one
	for _, e in { { 0, 1.05, -0.7 }, { 0.1, -0.64, -0.82 } } do
		for _, s in { -1, 1 } do
			add("Body", "PeekEye", e[1] + s * 0.16, e[2], e[3], 0.2, 0.2, 0.05, rgb(255, 150, 50), { Neon = true })
		end
		add("Body", "PeekBeak", e[1], e[2] - 0.2, e[3] - 0.08, 0.16, 0.14, 0.26, rgb(255, 190, 90))
	end
	for _, s in { -1, 1 } do
		add("Body", "Lapel", s * 0.42, 1.72, -0.62, 0.55, 0.6, 0.14, dark, { Turn = A(0, 0, s * 0.5) })
	end
	add("Head", "Neck", 0, 0.2, 0, 0.8, 0.9, 0.8, neck)
	add("Head", "Skull", 0, 0.92, -0.04, 1, 0.9, 1.05, grey, { Shadow = true })
	add("Head", "Beak", 0, 0.8, -0.78, 0.32, 0.24, 0.6, rgb(255, 190, 90))
	add("Head", "Cere", 0, 0.98, -0.6, 0.36, 0.16, 0.2, WHITE)
	for _, s in { -1, 1 } do -- pigeon eyes look sideways
		add("Head", "Eye", s * 0.51, 1.02, -0.2, 0.08, 0.36, 0.36, rgb(255, 150, 50))
		add("Head", "Pupil", s * 0.55, 1.02, -0.2, 0.06, 0.16, 0.16, INK)
	end
	add("Head", "Moustache", 0, 0.62, -0.82, 0.9, 0.18, 0.14, rgb(70, 48, 36))
	add("Head", "HatBrim", 0, 1.42, 0, 1.8, 0.14, 1.8, rgb(92, 74, 62))
	add("Head", "Hat", 0, 1.75, 0, 1.15, 0.62, 1.15, rgb(92, 74, 62))
	add("Head", "HatBand", 0, 1.55, 0, 1.19, 0.18, 1.19, rgb(210, 70, 80))
	for i = 1, 2 do
		local arm, leg = if i == 1 then "ArmL" else "ArmR", if i == 1 then "LegL" else "LegR"
		add(arm, "Sleeve", 0, -0.55, 0, 0.66, 1.4, 0.76, coat)
		for f = -1, 1 do -- feathers instead of fingers
			add(arm, "Feather", 0, -1.5, f * 0.2, 0.16, 0.8, 0.2, if f == 0 then grey else rgb(100, 108, 132), { Turn = A(f * -0.25, 0, 0) })
		end
		add(leg, "Leg", 0, -1.35, 0, 0.18, 1.3, 0.18, rgb(255, 130, 80))
		for f = -1, 1 do
			add(leg, "Toe", f * 0.16, -1.94, -0.22, 0.12, 0.12, 0.6, rgb(255, 130, 80), { Turn = A(0, f * -0.45, 0) })
		end
	end
	add("Hand", "Case", 0, -0.7, 0, 0.4, 1.1, 1.5, rgb(110, 66, 44))
	add("Hand", "CaseLock", -0.22, -0.4, 0, 0.06, 0.2, 0.3, rgb(255, 206, 80))
	add("Hand", "Baguette", 0, 0, 0.3, 0.26, 1.3, 0.3, rgb(232, 170, 90), { Turn = A(0.5, 0, 0) })
end

function LOOKS.larry(add)
	local skin, khaki = rgb(255, 178, 148), rgb(222, 200, 150)
	person(add, { Skin = skin, Shirt = rgb(40, 180, 200), Pants = khaki, Shoes = rgb(150, 98, 60), Sleeve = rgb(40, 180, 200) })
	for i, p in { { -0.55, 1.5 }, { 0.45, 1.2 }, { -0.3, 0.6 }, { 0.6, 0.5 } } do -- flowers on the shirt
		add("Body", "Flower", p[1], p[2], -0.54, 0.4, 0.4, 0.06, if i % 2 == 0 then rgb(255, 220, 80) else rgb(255, 110, 150), { Turn = A(0, 0, i) })
	end
	add("Body", "Strap", 0, 1.1, -0.56, 0.12, 1.5, 0.05, INK, { Turn = A(0, 0, 0.55) })
	add("Body", "Camera", 0.1, 0.75, -0.72, 0.8, 0.5, 0.36, INK)
	add("Body", "Lens", 0.1, 0.75, -0.98, 0.3, 0.32, 0.32, rgb(110, 130, 160), { Shape = "Cylinder", Turn = A(0, math.pi / 2, 0) })
	add("Body", "Backpack", 0, 1.05, 0.95, 1.6, 1.9, 0.9, rgb(240, 110, 50), { Shadow = true })
	add("Body", "Bedroll", 0, 2.2, 0.95, 1.9, 0.6, 0.6, rgb(90, 160, 90), { Shape = "Cylinder" })
	for _, leg in { "LegL", "LegR" } do -- socks in sandals
		add(leg, "Sock", 0, -1.3, 0, 0.9, 0.75, 0.96, WHITE)
		add(leg, "SockStripe", 0, -1.08, 0, 0.93, 0.12, 0.99, rgb(230, 60, 70))
	end
	eyes(add, 0.7, 0.32, rgb(60, 120, 70))
	brows(add, 1.02, -0.35, rgb(150, 96, 50))
	add("Head", "Nose", 0, 0.48, -0.68, 0.28, 0.3, 0.24, rgb(255, 120, 110)) -- sunburn
	add("Head", "Mouth", 0, 0.2, -0.61, 0.28, 0.2, 0.06, rgb(120, 40, 50))
	add("Head", "HatBrim", 0, 1.2, 0, 1.9, 0.14, 1.9, khaki)
	add("Head", "Hat", 0, 1.5, 0, 1.3, 0.56, 1.25, khaki)
	-- the map, held in front of the face
	add("Hand", "Map", 0, 0, 0, 2.2, 1.5, 0.07, rgb(250, 240, 208))
	add("Hand", "MapLand", 0.35, 0.15, 0, 0.9, 0.7, 0.11, rgb(130, 200, 110), { Turn = A(0, 0, 0.3) })
	add("Hand", "MapSea", -0.6, -0.25, 0, 0.7, 0.6, 0.11, rgb(110, 190, 235))
	add("Hand", "MapX", 0.4, -0.45, 0, 0.5, 0.12, 0.13, rgb(230, 50, 60), { Turn = A(0, 0, 0.8) })
	add("Hand", "MapX", 0.4, -0.45, 0, 0.5, 0.12, 0.13, rgb(230, 50, 60), { Turn = A(0, 0, -0.8) })
end

function LOOKS.snooze(add)
	local blue, dark = rgb(66, 92, 160), rgb(38, 46, 84)
	person(add, { Skin = rgb(206, 150, 112), Shirt = blue, Pants = dark, Shoes = INK })
	add("Body", "Belly", 0, 0.75, -0.55, 1.6, 1.2, 0.5, blue)
	add("Body", "Badge", -0.5, 1.55, -0.56, 0.4, 0.44, 0.08, rgb(255, 210, 70), { Neon = true })
	add("Body", "Tie", 0, 1.5, -0.56, 0.26, 0.8, 0.06, dark)
	for _, s in { -1, 1 } do
		add("Head", "Lid", s * 0.3, 0.66, -0.61, 0.38, 0.09, 0.06, INK)
	end
	add("Head", "Moustache", 0, 0.34, -0.66, 0.85, 0.22, 0.16, rgb(70, 44, 32))
	add("Head", "Nose", 0, 0.52, -0.68, 0.28, 0.26, 0.24, rgb(190, 130, 96))
	add("Head", "Cap", 0, 1.35, 0.02, 1.4, 0.5, 1.35, dark)
	add("Head", "CapTop", 0, 1.62, 0, 1.65, 0.16, 1.6, blue)
	add("Head", "Peak", 0, 1.14, -0.85, 1.2, 0.1, 0.5, INK)
	add("Head", "CapBadge", 0, 1.38, -0.68, 0.34, 0.34, 0.06, rgb(255, 210, 70))
	add("Hand", "Donut", 0, -0.12, -0.1, 0.3, 0.8, 0.8, rgb(255, 130, 180), { Shape = "Cylinder" })
	add("Hand", "DonutHole", 0, -0.12, -0.1, 0.34, 0.26, 0.26, rgb(222, 160, 96), { Shape = "Cylinder" })
	-- folding chair and the traffic cone under arrest
	local steel = rgb(150, 156, 172)
	add("Ground", "Seat", 0, 1.35, 0.25, 2.1, 0.22, 1.9, rgb(255, 150, 60), { Shadow = true })
	add("Ground", "Back", 0, 2.7, 1.2, 2.1, 1.3, 0.2, rgb(255, 150, 60), { Turn = A(0.12, 0, 0) })
	for _, s in { -1, 1 } do
		add("Ground", "ChairLeg", s * 0.95, 0.65, -0.5, 0.18, 1.3, 0.18, steel)
		add("Ground", "ChairLeg", s * 0.95, 1.6, 1.12, 0.18, 3.2, 0.18, steel)
	end
	add("Ground", "ConeBase", 3, 0.12, -0.6, 1.5, 0.24, 1.5, rgb(240, 100, 40))
	add("Ground", "Cone", 3, 0.75, -0.6, 0.95, 1.05, 0.95, rgb(255, 120, 50))
	add("Ground", "ConeBand", 3, 1.2, -0.6, 0.76, 0.3, 0.76, WHITE)
	add("Ground", "ConeTop", 3, 1.6, -0.6, 0.5, 0.6, 0.5, rgb(255, 120, 50))
	for _, s in { -1, 1 } do
		add("Ground", "Cuff", 3 + s * 0.42, 0.95, -1.2, 0.14, 0.44, 0.44, steel, { Shape = "Cylinder", Turn = A(0, math.pi / 2, 0) })
	end
	add("Ground", "CuffChain", 3, 0.95, -1.2, 0.5, 0.08, 0.08, steel)
end

function LOOKS.sweat(add)
	local skin, neon = rgb(168, 108, 72), rgb(190, 255, 60)
	person(add, { Skin = skin, Shirt = neon, Sleeve = skin, Pants = rgb(40, 44, 70), Shoes = rgb(255, 70, 90) })
	add("Body", "Chest", 0, 1.35, -0.14, 2.3, 1.2, 1.2, neon) -- skipped leg day
	add("Body", "Print", 0, 1.35, -0.76, 1.7, 0.7, 0.05, rgb(40, 44, 70), { Text = "NO NAPS" })
	for _, arm in { "ArmL", "ArmR" } do
		add(arm, "Muscle", 0, -0.42, 0, 0.98, 0.85, 1, skin)
		add(arm, "Wristband", 0, -1.12, 0, 0.7, 0.24, 0.76, rgb(255, 70, 90))
	end
	add("Head", "Hair", 0, 1.42, 0.05, 1.1, 0.5, 1.1, INK)
	add("Head", "Headband", 0, 1.05, 0, 1.33, 0.26, 1.28, rgb(255, 70, 90), { Neon = true })
	eyes(add, 0.68, 0.3, INK)
	brows(add, 0.92, 0.45, INK)
	add("Head", "Mouth", 0, 0.26, -0.61, 0.66, 0.34, 0.06, rgb(110, 24, 36))
	add("Head", "Teeth", 0, 0.36, -0.64, 0.58, 0.12, 0.05, WHITE)
	for i, p in { { -0.5, 0.95 }, { 0.52, 0.8 }, { 0.44, 0.35 } } do
		add("Head", "Drop", p[1], p[2], -0.66, 0.13, 0.13 + i * 0.04, 0.08, rgb(120, 210, 255), { Neon = true })
	end
	add("Body", "Whistle", 0, 0.75, -0.8, 0.34, 0.24, 0.2, rgb(255, 210, 70))
	add("Hand", "Dumbbell", 0, 0, 0, 1.5, 0.2, 0.2, rgb(130, 136, 152))
	for _, s in { -1, 1 } do
		add("Hand", "Weight", s * 0.72, 0, 0, 0.4, 0.75, 0.75, INK, { Shape = "Cylinder" })
	end
end

function HubNpcs.Parts(npc: Npc): { PartDef }
	local out: { PartDef } = {}
	LOOKS[npc.Id](function(joint, name, x, y, z, sx, sy, sz, color, extra)
		local e = extra or {}
		local cf = CFrame.new(x, y, z)
		table.insert(out, {
			Joint = joint, Name = name, Size = Vector3.new(sx, sy, sz), CF = if e.Turn then cf * e.Turn else cf, Color = color,
			Shape = e.Shape, Neon = e.Neon, Alpha = e.Alpha, Text = e.Text, Shadow = e.Shadow,
		})
	end)
	return out
end

----------------------------------------------------------------------
-- Animation: joint -> CFrame from the ground point under the NPC. t = seconds (any clock).
-- Moods: Idle, Walk, Run, Dance, Near (you stand next to them), Act (t = seconds since the button)
-- Angles: x of an arm or leg = forward, z = out to its side (both arms), x of the body and head = nod forward.
----------------------------------------------------------------------
type Turn = { number } -- x, y, z
type Rig = {
	X: number?, Y: number?, Z: number?, -- the whole person
	Tip: number?, -- falls backwards around the heels
	Hip: number?, -- height of the hips (2 = standing)
	Body: Turn?, Head: Turn?, HeadUp: number?, HeadOut: number?,
	ArmL: Turn?, ArmR: Turn?, LegL: Turn?, LegR: Turn?,
	Hand: CFrame?, -- in the right hand; default = straight
	HandOnBody: boolean?, -- Hand is measured from the body instead
}
local sin, abs, pi = math.sin, math.abs, math.pi

local function angles(v: Turn?, side: number): CFrame
	return if v then A(v[1], v[2], v[3] * side) else CFrame.new()
end

local function build(r: Rig): { [string]: CFrame }
	local root = CFrame.new(r.X or 0, r.Y or 0, r.Z or 0)
	if r.Tip then
		root *= CFrame.new(0, 0, 0.5) * A(r.Tip, 0, 0) * CFrame.new(0, 0, -0.5)
	end
	local hips = root * CFrame.new(0, r.Hip or 2, 0)
	local b, h = r.Body, r.Head
	local body = if b then hips * A(-b[1], b[2], b[3]) else hips
	local head = body * CFrame.new(0, 2 + (r.HeadUp or 0), -(r.HeadOut or 0))
	if h then
		head *= A(0, h[2], 0) * A(-h[1], 0, h[3])
	end
	local armR = body * CFrame.new(1.28, 1.7, 0) * angles(r.ArmR, 1)
	return {
		Ground = CFrame.new(),
		Body = body,
		Head = head,
		ArmL = body * CFrame.new(-1.28, 1.7, 0) * angles(r.ArmL, -1),
		ArmR = armR,
		LegL = hips * CFrame.new(-0.5, 0, 0) * angles(r.LegL, -1),
		LegR = hips * CFrame.new(0.5, 0, 0) * angles(r.LegR, 1),
		Hand = if r.HandOnBody then body * (r.Hand or CFrame.new()) else armR * CFrame.new(0, -1.5, 0) * (r.Hand or CFrame.new()),
	}
end

-- 0 -> 1 between a and b
local function ramp(t: number, a: number, b: number): number
	local x = math.clamp((t - a) / (b - a), 0, 1)
	return x * x * (3 - 2 * x)
end
local function mix(a: number, b: number, k: number): number
	return a + (b - a) * k
end

local function walk(t: number, speed: number, swing: number): Rig
	local w = t * speed
	return {
		Y = abs(sin(w)) * swing * 0.25,
		Body = { swing * 0.12, sin(w) * 0.06, 0 },
		Head = { 0, -sin(w) * 0.06, 0 },
		LegL = { sin(w) * swing, 0, 0 }, LegR = { -sin(w) * swing, 0, 0 },
		ArmL = { -sin(w) * swing, 0, 0.08 }, ArmR = { sin(w) * swing, 0, 0.08 },
	}
end

local function dance(t: number): Rig
	local b = t * 7
	return {
		X = sin(b / 2) * 0.35, Y = abs(sin(b)) * 0.22,
		Body = { 0, sin(b / 2) * 0.35, sin(b / 2) * 0.14 },
		Head = { sin(b) * 0.15, 0, -sin(b / 2) * 0.2 },
		ArmL = { 2.4 + sin(b) * 0.4, 0, 0.5 }, ArmR = { 2.4 - sin(b) * 0.4, 0, 0.5 },
		LegL = { math.max(0, sin(b / 2)) * 0.5, 0, 0.14 }, LegR = { math.max(0, -sin(b / 2)) * 0.5, 0, 0.14 },
	}
end

local POSES: { [string]: { [string]: (number, number) -> Rig } } = {}

local PHONE = CFrame.new(0, -0.1, -0.1) * A(-pi / 2, 0, 0) -- upright when the arm points forward
POSES.kevin = {
	Idle = function(t)
		local r = walk(t, 0, 0)
		r.Y = abs(sin(t * 6)) * 0.12
		r.ArmL, r.ArmR = { 0.5 + sin(t * 12) * 0.15, 0, 0.35 }, { 1.3, 0, 0.05 }
		r.Head, r.Hand = { 0.05, sin(t * 0.8) * 0.4, sin(t * 2) * 0.1 }, PHONE
		return r
	end,
	Near = function(t) -- hops and waves both arms
		return {
			Y = abs(sin(t * 7)) * 0.7, Body = { 0, sin(t * 7) * 0.1, 0 }, Head = { -0.1, 0, sin(t * 7) * 0.12 },
			ArmL = { 2.7 + sin(t * 14) * 0.3, 0, 0.4 }, ArmR = { 1.6 + sin(t * 9) * 0.15, 0, 0 },
			LegL = { 0.25, 0, 0.05 }, LegR = { -0.2, 0, 0.05 }, Hand = PHONE,
		}
	end,
	Act = function(t)
		if t < 1.65 then -- turned round, arm out, grin
			local k = ramp(t, 0, 0.5)
			return {
				Body = { 0, pi * k, 0.12 * k }, Head = { -0.05, 0, 0.25 * k },
				ArmL = { 2.6 * k, 0, 0.5 * k }, ArmR = { 1.75 * k, 0, 0.25 * k },
				LegL = { 0, pi * k, 0 }, LegR = { 0, pi * k, 0 }, Hand = PHONE * A(0, pi * k, 0),
			}
		end
		local turn = pi * (1 - ramp(t, 1.65, 2))
		local fall = ramp(t, 2.7, 3.2) * (1 - ramp(t, 5.2, 6.1))
		local joy = 1 - ramp(t, 2.6, 2.9)
		return { -- shakes with joy, faints, gets up again
			X = sin(t * 60) * 0.06 * joy, Y = fall * 0.55, Tip = fall * pi / 2,
			Body = { 0, turn, 0 }, Head = { -0.2 * joy, 0, sin(t * 20) * 0.1 * joy },
			ArmL = { mix(2.3 * joy, 0.1, fall), 0, mix(-0.3 * joy, 1.4, fall) }, ArmR = { mix(2.3 * joy, 0.1, fall), 0, mix(-0.3 * joy, 1.4, fall) },
			LegL = { fall * (0.12 + abs(sin(t * 8)) * 0.1), turn, fall * 0.25 }, LegR = { 0, turn, fall * 0.25 }, Hand = PHONE,
		}
	end,
}

local CANE = CFrame.new(0, -0.05, 0)
local function hunch(r: Rig): Rig
	r.Body = { 0.42, 0, 0 }
	r.Head = { -0.3, 0, 0 }
	r.ArmR = { 0.95, 0, 0.05 }
	r.Hand = CANE * A(-0.53, 0, 0) -- the cane stays upright on the ground
	return r
end
POSES.gertrude = {
	Idle = function(t)
		local r = hunch({})
		r.Head = { -0.3, sin(t * 0.5) * 0.6, 0 }
		r.ArmL = { -0.3, 0, 0.1 } -- hand on the back
		return r
	end,
	Walk = function(t)
		local r = hunch(walk(t, 6, 0.28))
		r.ArmL = { -0.3, 0, 0.1 }
		return r
	end,
	Near = function(t) -- shakes the cane at you
		return {
			Body = { 0.3, 0, 0 }, Head = { -0.25, sin(t * 9) * 0.12, 0 },
			ArmL = { 0.2, 0, 0.7 }, ArmR = { 2.3 + sin(t * 11) * 0.25, 0, 0.2 }, Hand = A(pi, 0, 0) * CFrame.new(0, 0.6, 0),
		}
	end,
	Act = function(t)
		local up, down = ramp(t, 0, 0.45), ramp(t, 0.5, 0.6)
		local back = ramp(t, 2.6, 3.4)
		return {
			Y = up * (1 - down) * 0.6, Body = { mix(mix(0.3, 0, up), 0.6, down) - back * 0.2, 0, 0 }, Head = { -0.3, 0, sin(t * 5) * 0.08 * down },
			ArmL = { 0.2, 0, 0.7 }, ArmR = { mix(mix(0.95, 2.9, up), 1.35, down), 0, 0 }, Hand = A(pi - 0.35, 0, 0) * CFrame.new(0, 0.6, 0),
		}
	end,
}

local SIGN = CFrame.new(0, 0.2, 0)
POSES.gary = {
	Idle = function(t)
		local look = (math.floor(t / 1.3) * 7 % 5 - 2) * 0.4 -- jumpy glances
		return {
			Hip = 1.85, Body = { 0.14, 0, 0 }, Head = { 0, look, 0 },
			ArmL = { 0.5 + sin(t * 15) * 0.05, 0, 0.1 }, ArmR = { 1.45, 0, 0.1 }, Hand = SIGN * A(-1.3, 0, 0),
			LegL = { 0.3, 0, 0.1 }, LegR = { -0.25, 0, 0.1 },
		}
	end,
	Near = function(t) -- pushes the sign up and down
		return {
			Body = { 0.1, 0, 0 }, Head = { 0.05, 0, sin(t * 3) * 0.15 },
			ArmL = { 1.3, -0.5, 0 }, ArmR = { 1.45 + sin(t * 8) * 0.2, 0, 0.1 }, Hand = SIGN * A(-1.35 - sin(t * 8) * 0.2, 0, 0),
		}
	end,
	Act = function(t)
		local near = ramp(t, 1.4, 1.9) * (1 - ramp(t, 5.2, 5.9))
		return { -- looks left, looks right, then whispers behind his hand
			Hip = 2 - 0.12 * near, Body = { 0.5 * near, 0, 0 },
			Head = { -0.35 * near, if t < 1.4 then (if t < 0.7 then 1 else -1) * 1.1 else 0, 0.1 * near },
			ArmL = { 2.2 * near, 0, -0.45 * near }, ArmR = { 1.3, 0, 0.3 }, Hand = SIGN * A(-1.3 + 0.5 * near, 0, -0.2),
			LegL = { 0.2, 0, 0.1 }, LegR = { -0.2, 0, 0.1 },
		}
	end,
}

local BOOK = CFrame.new(0, 0, -0.2)
local STANDS: { Rig } = {
	{ ArmL = { 0.2, 0, 0.1 }, ArmR = { 1.5, 0, -0.3 }, Hand = BOOK, Head = { 0, 0.3, 0 }, LegL = { 0.15, 0, 0 } }, -- the classic
	{ Body = { 0.35, 0, 0 }, ArmL = { 1.7, 0, 0 }, ArmR = { -0.8, 0, 0.2 }, LegL = { 0.8, 0, 0 }, LegR = { -0.7, 0, 0 }, Hand = BOOK }, -- caught running
	{ Hip = 1.75, Body = { 0.5, 0, 0 }, Head = { -0.2, 0, 0.15 }, ArmL = { 2.35, 0, -0.35 }, ArmR = { 0.6, 0, 0.9 }, LegL = { 0.3, 0, 0.25 }, LegR = { 0.1, 0, 0.25 }, Hand = BOOK }, -- the thinker
	{ ArmL = { 2.9, 0, 0.5 }, ArmR = { 2.9, 0, 0.5 }, Head = { 0, 0, 0.2 }, LegR = { 0.9, 0, 0 }, Hand = BOOK }, -- boo!
	{ Body = { 0, 0.4, -0.12 }, Head = { 0, -0.4, 0.25 }, ArmL = { 0, 0, 0.9 }, ArmR = { 2.6, 0, 1 }, LegL = { 0, 0, 0.35 }, LegR = { 0, 0, 0.1 }, Hand = BOOK }, -- supermodel
	{ Body = { 0.1, 0, 0 }, ArmL = { 1.5, 0, -0.1 }, ArmR = { 1.5, 0, -0.1 }, LegL = { 0.35, 0, 0 }, LegR = { -0.35, 0, 0 }, Hand = BOOK }, -- zombie
}
local function stand(i: number): Rig
	local r = table.clone(STANDS[(i - 1) % #STANDS + 1])
	r.Y = 0.4 -- on its base
	return r
end
POSES.statue = {
	Idle = function(_, i)
		return stand(i)
	end,
	Dance = function(t, i) -- only the hips betray it
		local r = stand(i)
		r.X = sin(t * 7) * 0.12
		r.Head = { 0, 0, sin(t * 7) * 0.1 }
		return r
	end,
	Act = function(t, i)
		local r = stand(i)
		r.X = sin(t * 55) * 0.09 * (1 - ramp(t, 0.5, 1.3))
		return r
	end,
}

local CASE = CFrame.new(0, -0.1, 0)
local function bob(t: number): number -- pigeon head: quick forward, slow back
	local x = t % 1
	return if x < 0.2 then x / 0.2 else 1 - (x - 0.2) / 0.8
end
POSES.coo = {
	Idle = function(t)
		local peck = if t % 7 > 5.8 then abs(sin((t % 7 - 5.8) * pi / 0.4)) else 0
		return {
			Body = { peck * 0.25, 0, sin(t * 1.7) * 0.05 }, Head = { peck * 0.6, (math.floor(t / 1.1) * 3 % 4 - 1.5) * 0.45, 0 }, HeadOut = peck * 0.3,
			ArmL = { 0.1, 0, 0.15 }, ArmR = { 0.05, 0, 0.12 }, Hand = CASE,
		}
	end,
	Walk = function(t)
		local r = walk(t, 9, 0.35)
		r.Body, r.HeadOut = { 0.05, 0, sin(t * 4.5) * 0.12 }, bob(t * 9 / pi) * 0.4
		r.ArmR, r.Hand = { 0.1, 0, 0.12 }, CASE
		return r
	end,
	Near = function(t)
		return {
			Body = { 0, 0, sin(t * 2.4) * 0.09 }, Head = { 0.05, sin(t * 1.3) * 0.35, sin(t * 3) * 0.2 }, HeadOut = bob(t * 1.2) * 0.35,
			ArmL = { 1.9 + sin(t * 8) * 0.3, 0, 0.6 }, ArmR = { 0.05, 0, 0.12 }, Hand = CASE,
		}
	end,
	Act = function(t)
		local shake = ramp(t, 0, 0.25) * (1 - ramp(t, 0.7, 0.9))
		local pop = ramp(t, 0.65, 0.85) * (1 - ramp(t, 1.9, 2.2)) -- the top pigeon takes off
		local wobble = ramp(t, 0.65, 0.8) * (1 - ramp(t, 3, 4))
		return {
			Body = { 0.12 * shake, 0, sin(t * 9) * 0.22 * wobble }, HeadUp = pop * (1.7 + sin(t * 14) * 0.15),
			Head = { 0, sin(t * 11) * 0.5 * pop, sin(t * 9) * 0.25 * wobble },
			ArmL = { (1.5 + sin(t * 25) * 0.3) * shake + 0.1, 0, 0.15 + pop * (1.4 + sin(t * 30) * 0.6) },
			ArmR = { 0.05, 0, 0.12 + pop * (1.4 + sin(t * 30) * 0.6) }, Hand = CASE,
		}
	end,
}

-- holds the map in both hands and keeps turning it round
local function map(r: Rig, t: number): Rig
	local n = math.floor(t / 3)
	local turn = (n + ramp(t - n * 3, 2.4, 3)) * pi / 2
	r.ArmL, r.ArmR = { 1.25, 0, -0.12 }, { 1.25, 0, -0.12 }
	r.Hand, r.HandOnBody = CFrame.new(0, 1.35, -1.75) * A(0.55, 0, 0) * A(0, 0, turn), true
	return r
end
POSES.larry = {
	Idle = function(t)
		return map({ Body = { 0.06, 0, 0 }, Head = { 0.3, sin(t * 0.9) * 0.15, sin(t * 0.7) * 0.25 } }, t)
	end,
	Walk = function(t)
		local r = map(walk(t, 6.5, 0.5), t)
		r.Head = { 0.28, 0, 0 }
		return r
	end,
	Near = function(t) -- looks up from the map
		return map({ Body = { 0, 0, 0 }, Head = { if t % 4 < 2.6 then -0.05 else 0.35, 0, sin(t * 2) * 0.12 } }, t)
	end,
	Act = function(t)
		local nod, point = ramp(t, 0, 0.3) * (1 - ramp(t, 2, 2.3)), ramp(t, 2.3, 2.7) * (1 - ramp(t, 4.1, 4.5))
		local r = map({ Body = { 0, -0.35 * point, 0 }, Head = { sin(t * 9) * 0.2 * nod, 0.5 * point, 0 } }, 1)
		r.ArmR = { mix(1.25, 1.55, point), 0, mix(-0.12, 1.2, point) }
		return r
	end,
}

local DONUT = CFrame.new(0, -0.1, -0.35)
local function sit(t: number): Rig
	local b = sin(t * 1.5)
	return {
		Hip = 1.5, Body = { -0.16 + b * 0.04, 0, 0.06 }, Head = { 0.42 + b * 0.1, 0, 0.32 },
		ArmL = { 0.55, 0, -0.2 }, ArmR = { 0.75, 0, -0.15 }, LegL = { 1.05, 0, 0.12 }, LegR = { 1.05, 0, 0.12 }, Hand = DONUT,
	}
end
POSES.snooze = {
	Idle = sit,
	Dance = function(t) -- sleeps on, the feet dance
		local r = sit(t)
		r.LegL, r.LegR = { 1.05 + math.max(0, sin(t * 7)) * 0.4, 0, 0.12 }, { 1.05 + math.max(0, -sin(t * 7)) * 0.4, 0, 0.12 }
		return r
	end,
	Act = function(t)
		if t > 3.4 then -- slides back into the chair
			local r, k = sit(t), ramp(t, 3.4, 4.6)
			r.Hip, r.Z = mix(2, 1.5, k), mix(-1.4, 0, k)
			r.LegL, r.LegR = { 1.05 * k, 0, 0.12 }, { 1.05 * k, 0, 0.12 }
			r.Head = { 0.42 * k, 0, 0.32 * k }
			return r
		end
		local up = ramp(t, 0, 0.18)
		return { -- jumps up, salutes in a wrong direction
			Z = -1.4 * up, Hip = mix(1.5, 2, up), Y = math.max(0, sin(math.min(t, 0.5) / 0.5 * pi)) * 1.1,
			Head = { -0.1, if t < 1.2 then sin(t * 16) * 0.7 else 0.6, 0 }, Body = { -0.05, 0, 0 },
			ArmL = { 0, 0, 0.1 }, ArmR = { if t < 1.2 then 2.4 else 2.25, 0, if t < 1.2 then 0.6 else 0.25 }, Hand = DONUT,
			LegL = { (1 - up) * 1.4, 0, 0.05 }, LegR = { (1 - up) * 1.4, 0, 0.05 },
		}
	end,
}

local function jog(t: number, swing: number): Rig
	local r = walk(t, 10, swing)
	local w = t * 10
	r.ArmL, r.ArmR = { 1.1 - sin(w) * 0.6, 0, 0.12 }, { 1.1 + sin(w) * 0.6, 0, 0.12 }
	return r
end
POSES.sweat = {
	Idle = function(t)
		return jog(t, 0.35)
	end,
	Walk = function(t)
		return jog(t, 0.95)
	end,
	Near = function(t) -- jogs on the spot, high knees
		local r, w = jog(t, 0), t * 10
		r.Y = abs(sin(w)) * 0.3
		r.LegL, r.LegR = { math.max(0, sin(w)) * 1.3, 0, 0 }, { math.max(0, -sin(w)) * 1.3, 0, 0 }
		return r
	end,
	Act = function(t)
		if t < 2.5 then -- jumping jacks
			local k = abs(sin(t * 6))
			return { Y = k * 0.6, ArmL = { 0, 0, 0.2 + k * 2.6 }, ArmR = { 0, 0, 0.2 + k * 2.6 }, LegL = { 0, 0, k * 0.55 }, LegR = { 0, 0, k * 0.55 } }
		end
		local k = ramp(t, 2.5, 2.8) * (1 - ramp(t, 4.5, 4.9)) -- then a proud flex
		return {
			Body = { -0.1 * k, sin(t * 5) * 0.25 * k, 0 }, Head = { -0.1, 0, 0 },
			ArmL = { 0.2 * k, 0, 2.2 * k + sin(t * 10) * 0.12 }, ArmR = { 0.2 * k, 0, 2.2 * k + sin(t * 10) * 0.12 }, LegL = { 0, 0, 0.2 * k }, LegR = { 0, 0, 0.2 * k },
		}
	end,
}

-- stand = pose number of the statue
function HubNpcs.Pose(npc: Npc, mood: string, t: number, stand: number?): { [string]: CFrame }
	local set = POSES[npc.Id]
	local make = set[mood]
	local rig: Rig
	if make then
		rig = make(t, stand or 1)
	elseif mood == "Run" or mood == "Walk" then
		rig = if mood == "Run" then walk(t, 13, 0.95) else walk(t, 8, 0.6)
		if npc.Id == "kevin" then
			rig.Hand = PHONE
			rig.ArmR = { 1.5, 0, 0 }
			if mood == "Run" then
				rig.ArmL = { 2.6 + sin(t * 13) * 0.3, 0, 0.3 }
			end
		end
	elseif mood == "Dance" then
		rig = dance(t)
		if npc.Id == "larry" then
			rig.Hand = CFrame.new(0, 0, 0) * A(0, 0, sin(t * 7) * 0.4)
		elseif npc.Id == "kevin" then
			rig.Hand = PHONE
		end
	else
		rig = set.Idle(t, stand or 1)
	end
	return build(rig)
end

return HubNpcs
