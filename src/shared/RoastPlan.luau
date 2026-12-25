-- RoastPlan: rules, places and texts of the roast battles (numbers in Config.Roast).
-- Server: RoastService. Drawing: client/UI/RoastShow. Panel + HUD: client/UI/Roast. Stage: IslandDecor/RoastStage.
--
-- One influencer per side, Config.Roast.Rounds rounds. Every round both pick one of three ready-made lines, each about a
-- topic. The victim has one SORE topic (hurts most) and one BORING topic (yawn), new ones in every battle. Everybody
-- sees a hint: two topics, one of them is the sore one. The crowd asks for one topic per round, and nobody likes to
-- hear about the same topic twice. The last round counts double, so it pays to find the sore spot and save it.
--
-- RULES FOR LINES: only about silly things people DO (cooking, dancing, driving, singing, wifi, jokes). Never about
-- looks, body, clothes size, origin, gender, religion, family, health, money, age or being smart. No brands, no real
-- people. Plain ASCII, at most MAX_LENGTH characters, never the same line twice (tests/roast_test checks the last three).
local Config = require(script.Parent.Config)

local Plan = {}

local C = Config.Roast
local rgb = Color3.fromRGB

Plan.MAX_LENGTH = 46 -- like the other speech bubbles

-- Stage on the south edge of the hub, west of the entrance to the server boss; its front (-Z) looks at the loop road
Plan.Stage = CFrame.new(-124, 0, -305) * CFrame.Angles(0, math.pi, 0)
Plan.Top = 1.2 -- floor of the stage
Plan.Radius = 14 -- free ground it needs

export type Side = "A" | "B"
Plan.Sides = { "A", "B" } :: { Side }

function Plan.Other(side: string): Side
	return if side == "A" then "B" else "A"
end

-- where the influencer stands: A on the left as the crowd sees it, both half turned to each other
function Plan.Spot(side: string): CFrame
	local s = if side == "A" then 1 else -1
	return Plan.Stage * CFrame.new(5.5 * s, Plan.Top, -1) * CFrame.Angles(0, math.rad(55) * s, 0)
end

-- the judge on the high chair in the middle, the ducklings on their bench in front of the stage
Plan.Judge = Plan.Stage * CFrame.new(0, 5.6, 3.6)
Plan.Ducklings = 6
function Plan.DucklingSpot(i: number): CFrame
	return Plan.Stage * CFrame.new((i - (Plan.Ducklings + 1) / 2) * 1.9, 1.25, -10.6) * CFrame.Angles(0, math.pi, 0)
end

-- the players stand on the ground next to the stage, like managers (ground points)
function Plan.ManagerSpot(side: string): Vector3
	return Plan.Stage * Vector3.new(if side == "A" then 9.5 else -9.5, 0, -11)
end

-- close enough to battle, watch and cheer
function Plan.AtPit(at: Vector3): boolean
	local d = Plan.Stage:PointToObjectSpace(at)
	return math.abs(d.X) < 30 and d.Z > -40 and d.Z < 9 and d.Y > -4 and d.Y < 24
end

----------------------------------------------------------------------
-- Topics and lines
----------------------------------------------------------------------
Plan.Topics = {
	{ Id = "cooking", Name = "COOKING", Emoji = "🍳", Color = rgb(255, 140, 40), Lines = {
		"You burned water. Twice. In one day.",
		"Your soup needs a fork and a lawyer.",
		"The smoke alarm is your dinner bell.",
		"Your pancakes are used as doorstops.",
		"You read recipes like terms of service.",
		"Even the microwave asked you to stop.",
		"Your toast is a crime scene.",
		"You put cereal in the oven. Why?",
		"Your salad bit me first.",
		"Raccoons send your leftovers back.",
	} },
	{ Id = "dancing", Name = "DANCING", Emoji = "🕺", Color = rgb(230, 80, 190), Lines = {
		"You dance like a shopping cart on ice.",
		"Your moonwalk got lost and called a taxi.",
		"The floor filed a complaint about you.",
		"You dance like your shoes are arguing.",
		"Your best move is tripping over air.",
		"A garden sprinkler has better moves.",
		"The beat left the room to avoid you.",
		"You did the wave. Alone. In a lift.",
		"Your robot dance needs an update.",
		"Even my shadow refused to copy you.",
	} },
	{ Id = "driving", Name = "DRIVING", Emoji = "🚗", Color = rgb(70, 150, 255), Lines = {
		"You got lost in a car wash.",
		"Your parking has its own horror movie.",
		"Traffic cones hide when you arrive.",
		"You use the horn as a brake.",
		"The GPS said: just walk, please.",
		"You need three tries to park a scooter.",
		"Snails overtake you and wave.",
		"You failed bumper cars. For bumping.",
		"Your turn signal retired last year.",
		"You parallel parked on a trampoline.",
	} },
	{ Id = "singing", Name = "SINGING", Emoji = "🎤", Color = rgb(160, 100, 255), Lines = {
		"Your shower asked for headphones.",
		"Autotune saw you and quit its job.",
		"Your high note opened my garage door.",
		"Cats moved out after your concert.",
		"You sing like a door that needs oil.",
		"The echo refused to repeat you.",
		"The birthday cake left during your song.",
		"You forgot the words to a humming song.",
		"Karaoke machines pretend to be broken.",
		"Your ringtone declined its own call.",
	} },
	{ Id = "wifi", Name = "WIFI", Emoji = "📶", Color = rgb(40, 180, 170), Lines = {
		"Your wifi arrives by pigeon.",
		"Your live stream is a slideshow.",
		"You lag even in real life.",
		"Your password is password. With a typo.",
		"You restarted the router. It ran away.",
		"Your last video is still buffering.",
		"You have one bar. It is a snack bar.",
		"Your emails travel by snail.",
		"Your loading screen has its own fans.",
		"Your unboxing froze on the tape.",
	} },
	{ Id = "jokes", Name = "JOKES", Emoji = "🤡", Color = rgb(235, 70, 70), Lines = {
		"Your jokes come with a user manual.",
		"Crickets asked you to keep it down.",
		"Your punchline is still in the mail.",
		"Knock knock. Nobody opens for you.",
		"You laugh first, so somebody does.",
		"Your best joke was the weather report.",
		"Your comedy show was a great nap.",
		"The laugh track asked for a raise.",
		"You explained a joke for forty minutes.",
		"Even a banana peel is funnier. And subtle.",
	} },
}

Plan.TopicById = {} :: { [string]: any }
Plan.Lines = {} :: { { Topic: string, Text: string } } -- all lines in one list: a line travels as its number
Plan.FirstLine = {} :: { [string]: number }
for _, t in Plan.Topics do
	Plan.TopicById[t.Id] = t
	Plan.FirstLine[t.Id] = #Plan.Lines + 1
	for _, text in t.Lines do
		table.insert(Plan.Lines, { Topic = t.Id, Text = text })
	end
end

-- what the victim says. Crit = sore spot, Ok = a normal hit, Meh = boring topic, Old = heard that topic already
Plan.Reactions = {
	Crit = {
		"WHO TOLD YOU ABOUT THAT?!", "Ow. Ow. OW. My feelings!", "I need a snack and a lie-down.", "Delete that! Delete it now!",
		"That one had my name on it!", "I felt that in my left sock.", "Not in front of the ducks!", "Okay, that was personal. And true.",
	},
	Ok = {
		"Hey! Only on weekends!", "Rude. Fair, but rude.", "My lawyer is a duck. Beware.", "I'll laugh about it next week.",
		"Ha. Ha. Ouch.", "Who wrote that? It's good.", "I had something in my ear!", "Fine. One point. ONE.",
	},
	Meh = {
		"Yawn. Next!", "I do that on purpose.", "Is that all? I have a bus to catch.", "That bounced right off.",
		"Thanks! I practice a lot.", "Cute. Did a toaster write it?", "I put that on my business card.", "Zero damage. I checked.",
	},
	Old = {
		"You said that already!", "Is there an echo in here?", "New topic, please!", "That one is from last season.",
		"Copy, paste, boring!", "I laughed at that before. Once.",
	},
}
Plan.Labels = {
	Crit = { Text = "BURNED!", Color = rgb(255, 90, 40) },
	Ok = { Text = "NICE ONE!", Color = rgb(255, 210, 63) },
	Meh = { Text = "MEH...", Color = rgb(170, 175, 195) },
	Old = { Text = "HEARD IT!", Color = rgb(170, 175, 195) },
}

-- the judge, Quackers the duck
Plan.JudgeLines = {
	Start = { "Keep it silly! Quack!", "No hitting. Only words. Quack!", "The duck court is in session!", "Shake hands! Or wings!" },
	A = { "This round: left side! Quack!", "Left wins it! I lost an egg laughing!", "Point goes left! Quack quack!" },
	B = { "This round: right side! Quack!", "Right wins it! My wig fell off!", "Point goes right! Quack quack!" },
	Draw = { "Equal! My brain is full of bread.", "A tie? I need more bread.", "Both good! Both terrible! Next!" },
	Last = { "Last round counts DOUBLE! Quack!", "Double points! Hold my bread!" },
	End = { "Court is closed! Feed the judge!", "Case closed! Everybody hug!", "I have never quacked this hard!" },
}

-- the last word of the influencers
Plan.WinLines = { "Mic drop! Ow, my toe!", "Thank you! I rehearsed in the mirror!", "Good game! Want to share nachos?", "Victory tastes like toast!" }
Plan.LoseLines = { "I'll be back. With better jokes!", "Good game! You owe me ice cream!", "I was distracted by a cloud!", "Teach me that last one!" }
Plan.DrawLines = { "We are both too funny!", "Same time tomorrow?", "Friends? Friends!", "Let's roast marshmallows instead!" }

Plan.Verdicts = {
	Win = { Title = "YOU WIN!", Text = "The ducks demand an autograph." },
	Lose = { Title = "ROASTED!", Text = "Medium rare. Nothing lost, try again!" },
	Draw = { Title = "IT'S A DRAW!", Text = "The judge ran out of bread." },
}

----------------------------------------------------------------------
-- Kitchen rivals: always at the stage when nobody else is around. Wins = battles won before they show up,
-- Skill = how often they take the best line instead of any line
----------------------------------------------------------------------
Plan.Rivals = {
	{ Id = "tony", Name = "Toaster Tony", Title = "warms up slowly", Wins = 0, Skill = 0.1 },
	{ Id = "blenda", Name = "Blenda Blender", Title = "mixes everything up", Wins = 3, Skill = 0.45 },
	{ Id = "sarge", Name = "Grill Sergeant", Title = "roasts for a living", Wins = 8, Skill = 0.8 },
}
Plan.RivalById = {} :: { [string]: any }
for _, r in Plan.Rivals do
	Plan.RivalById[r.Id] = r
end

-- Models in the ModelSpec format, feet on y = 0, front = -Z
local INK, WHITE, STEEL, RED = "#15172A", "#F6F6FB", "#B9C0CF", "#F2495C"
local function eyes(y: number, z: number, gap: number): { any }
	local out = {}
	for _, s in { -1, 1 } do
		table.insert(out, { n = "Eye", s = "Ball", size = { 0.75, 0.75, 0.75 }, p = { s * gap, y, z }, c = WHITE })
		table.insert(out, { n = "Pupil", s = "Ball", size = { 0.38, 0.38, 0.38 }, p = { s * gap, y, z - 0.26 }, c = INK })
	end
	return out
end
local function spec(id: string, face: { any }, parts: { any }): any
	for _, p in face do
		table.insert(parts, p)
	end
	return { id = id, parts = parts }
end

Plan.Models = {
	tony = { Height = 4.9, Spec = spec("tony", eyes(2.9, -1.1, 0.75), {
		{ s = "Block", size = { 4, 2.8, 2.2 }, p = { 0, 2.1, 0 }, c = RED },
		{ s = "Block", size = { 3.5, 0.3, 1.8 }, p = { 0, 3.6, 0 }, c = STEEL, m = "Metal" },
		{ s = "Block", size = { 2.6, 1.5, 0.42 }, p = { 0, 4.1, -0.4 }, r = { 0, 0, 5 }, c = "#E3A95B" },
		{ s = "Block", size = { 2.6, 1.3, 0.42 }, p = { 0.1, 3.95, 0.4 }, r = { 0, 0, -6 }, c = "#C98A3E" },
		{ s = "Block", size = { 0.5, 0.35, 0.7 }, p = { 2.2, 2.9, 0 }, c = INK },
		{ s = "Block", size = { 1.5, 0.3, 0.2 }, p = { 0, 1.75, -1.15 }, c = INK },
		{ s = "Cylinder", size = { 0.7, 0.7, 0.7 }, p = { -1.2, 0.35, 0 }, r = { 0, 0, 90 }, c = INK },
		{ s = "Cylinder", size = { 0.7, 0.7, 0.7 }, p = { 1.2, 0.35, 0 }, r = { 0, 0, 90 }, c = INK },
	}) },
	blenda = { Height = 5.7, Spec = spec("blenda", eyes(3.5, -1.05, 0.6), {
		{ s = "Cylinder", size = { 1.7, 2.9, 2.9 }, p = { 0, 0.85, 0 }, r = { 0, 0, 90 }, c = "#A964FF" },
		{ s = "Cylinder", size = { 3, 2.2, 2.2 }, p = { 0, 3.2, 0 }, r = { 0, 0, 90 }, c = "#CFEFFF", t = 0.45 },
		{ s = "Cylinder", size = { 2, 1.9, 1.9 }, p = { 0, 2.75, 0 }, r = { 0, 0, 90 }, c = "#FF7AC0" },
		{ s = "Cylinder", size = { 0.5, 2.5, 2.5 }, p = { 0, 4.95, 0 }, r = { 0, 0, 90 }, c = INK },
		{ s = "Ball", size = { 0.8, 0.8, 0.8 }, p = { 0, 5.4, 0 }, c = "#FFD23F" },
		{ s = "Block", size = { 0.4, 2, 0.5 }, p = { 1.6, 3.2, 0 }, c = "#A964FF" },
		{ s = "Block", size = { 0.6, 0.4, 0.5 }, p = { 1.3, 4.1, 0 }, c = "#A964FF" },
		{ s = "Block", size = { 0.6, 0.4, 0.5 }, p = { 1.3, 2.3, 0 }, c = "#A964FF" },
		{ s = "Block", size = { 1, 0.28, 0.2 }, p = { 0, 2.6, -1.08 }, c = INK },
		{ s = "Ball", size = { 0.6, 0.6, 0.6 }, p = { 0, 0.9, -1.4 }, c = "#4FE3A1", m = "Neon" },
	}) },
	sarge = { Height = 6, Spec = spec("sarge", eyes(3.4, -1.7, 0.7), {
		{ s = "Ball", size = { 4, 4, 4 }, p = { 0, 3, 0 }, c = "#2C2F3E" },
		{ s = "Cylinder", size = { 0.35, 4.2, 4.2 }, p = { 0, 2.8, 0 }, r = { 0, 0, 90 }, c = STEEL, m = "Metal" },
		{ s = "Cylinder", size = { 1.8, 0.35, 0.35 }, p = { -1.2, 0.8, -0.7 }, r = { 0, 0, 80 }, c = STEEL, m = "Metal" },
		{ s = "Cylinder", size = { 1.8, 0.35, 0.35 }, p = { 1.2, 0.8, -0.7 }, r = { 0, 0, 100 }, c = STEEL, m = "Metal" },
		{ s = "Cylinder", size = { 1.8, 0.35, 0.35 }, p = { 0, 0.8, 1.1 }, r = { 0, 0, 90 }, c = STEEL, m = "Metal" },
		{ s = "Block", size = { 2.2, 0.55, 0.4 }, p = { 0, 2.3, -2 }, c = "#8A5A34" },
		{ s = "Cylinder", size = { 0.9, 2.4, 2.4 }, p = { 0, 5.2, 0 }, r = { 0, 0, 90 }, c = "#4F7A3A" },
		{ s = "Block", size = { 2.2, 0.2, 1 }, p = { 0, 4.9, -1.4 }, c = "#3C5E2C" },
		{ s = "Ball", size = { 0.5, 0.5, 0.5 }, p = { 0, 5.3, -1.2 }, c = "#FFD23F" },
		{ s = "Block", size = { 0.25, 0.3, 1 }, p = { 2.2, 3, -0.6 }, c = "#FF9A3C", m = "Neon" },
	}) },
	judge = { Height = 3.6, Spec = spec("judge", {}, {
		{ s = "Ellipsoid", size = { 2.2, 1.8, 2.6 }, p = { 0, 0.9, 0.2 }, c = INK },
		{ s = "Ball", size = { 1.8, 1.8, 1.8 }, p = { 0, 2.3, -0.4 }, c = "#FFD23F" },
		{ s = "Block", size = { 0.9, 0.28, 0.8 }, p = { 0, 2.1, -1.4 }, c = "#FF9A3C" },
		{ s = "Ball", size = { 0.34, 0.34, 0.34 }, p = { -0.42, 2.6, -1.12 }, c = INK },
		{ s = "Ball", size = { 0.34, 0.34, 0.34 }, p = { 0.42, 2.6, -1.12 }, c = INK },
		{ s = "Ball", size = { 1, 1, 1 }, p = { 0, 3.15, -0.3 }, c = WHITE }, -- the wig
		{ s = "Ball", size = { 0.9, 0.9, 0.9 }, p = { -0.85, 2.7, -0.2 }, c = WHITE },
		{ s = "Ball", size = { 0.9, 0.9, 0.9 }, p = { 0.85, 2.7, -0.2 }, c = WHITE },
		{ s = "Ball", size = { 0.8, 0.8, 0.8 }, p = { -0.95, 2, -0.1 }, c = WHITE },
		{ s = "Ball", size = { 0.8, 0.8, 0.8 }, p = { 0.95, 2, -0.1 }, c = WHITE },
		{ s = "Block", size = { 0.7, 0.7, 0.15 }, p = { 0, 1.35, -1.05 }, c = WHITE },
	}) },
	duckling = { Height = 1.5, Spec = spec("duckling", {}, {
		{ s = "Ball", size = { 1.1, 1.1, 1.1 }, p = { 0, 0.5, 0.1 }, c = "#FFD23F" },
		{ s = "Ball", size = { 0.8, 0.8, 0.8 }, p = { 0, 1.15, -0.2 }, c = "#FFE27A" },
		{ s = "Block", size = { 0.4, 0.14, 0.35 }, p = { 0, 1.08, -0.65 }, c = "#FF9A3C" },
		{ s = "Ball", size = { 0.16, 0.16, 0.16 }, p = { -0.2, 1.3, -0.52 }, c = INK },
		{ s = "Ball", size = { 0.16, 0.16, 0.16 }, p = { 0.2, 1.3, -0.52 }, c = INK },
	}) },
} :: { [string]: any }

----------------------------------------------------------------------
-- Rules. rnd(n) -> 1..n (math.random)
----------------------------------------------------------------------
export type Weak = { Sore: string, Boring: string, Hint: { string } }

local function shuffled(rnd: (number) -> number): { string }
	local ids = {}
	for i, t in Plan.Topics do
		ids[i] = t.Id
	end
	for i = #ids, 2, -1 do
		local j = rnd(i)
		ids[i], ids[j] = ids[j], ids[i]
	end
	return ids
end

function Plan.NewWeak(rnd: (number) -> number): Weak
	local ids = shuffled(rnd)
	local hint = if rnd(2) == 1 then { ids[1], ids[3] } else { ids[3], ids[1] }
	return { Sore = ids[1], Boring = ids[2], Hint = hint }
end

-- three lines about three topics. The victim's sore spot is always one of them, in round 1 both topics of the hint.
-- said = line numbers this side has already used
function Plan.Hand(weak: Weak, round: number, said: { number }, rnd: (number) -> number): { number }
	local topics = if round == 1 then table.clone(weak.Hint) else { weak.Sore }
	for _, id in shuffled(rnd) do
		if #topics < C.Choices and not table.find(topics, id) then
			table.insert(topics, id)
		end
	end
	for i = #topics, 2, -1 do
		local j = rnd(i)
		topics[i], topics[j] = topics[j], topics[i]
	end
	local hand = {}
	for i, id in topics do
		local n = #Plan.TopicById[id].Lines
		local at = rnd(n)
		while table.find(said, Plan.FirstLine[id] + at - 1) do
			at = at % n + 1
		end
		hand[i] = Plan.FirstLine[id] + at - 1
	end
	return hand
end

-- points of a line and how the victim takes it
function Plan.Score(line: number, weak: Weak, wish: string?, said: { number }, round: number): (number, string)
	local topic = Plan.Lines[line].Topic
	local old = false
	for _, n in said do
		old = old or Plan.Lines[n].Topic == topic
	end
	local kind = if topic == weak.Sore then "Crit" elseif old then "Old" elseif topic == weak.Boring then "Meh" else "Ok"
	local points = if topic == weak.Sore then C.SorePoints elseif topic == weak.Boring then C.BoringPoints else C.NormalPoints
	points += (if topic == wish then C.WishPoints else 0) - (if old then C.OldPenalty else 0)
	return math.max(0, points) * (if round == C.Rounds then C.LastRoundMult else 1), kind
end

-- who gets the point of the crowd this round (nil = nobody)
function Plan.CrowdPick(cheersA: number, cheersB: number): Side?
	return if cheersA > cheersB then "A" elseif cheersB > cheersA then "B" else nil
end

-- the rivals a player with that many wins can meet
function Plan.RivalsFor(wins: number): { any }
	local out = {}
	for _, r in Plan.Rivals do
		if wins >= r.Wins then
			table.insert(out, r)
		end
	end
	return out
end

-- the same words for everybody: picked by something all clients know
function Plan.Pick(list: { string }, seed: number): string
	return list[math.floor(seed) % #list + 1]
end

return Plan
