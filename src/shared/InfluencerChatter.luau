-- InfluencerChatter: what influencers in a base say (InfluencerChatter.client draws the bubbles).
-- A line depends on the theme (home crate), the rarity, who is standing there (owner or visitor) and who
-- the neighbour is. Every influencer also says its own Config Quote. New influencers need nothing here.
-- Rules for lines: English, kid-friendly, at most MAX_LENGTH characters, no emoji, no real facts about the
-- people behind the parodies, no begging for Robux or likes.
local Config = require(script.Parent.Config)

local Chatter = {}

Chatter.MAX_LENGTH = 46

Chatter.Theme = {
	cardboard = {
		"My studio is a blanket fort.",
		"Mom, not now, I'm recording!",
		"I have three fans. One is a ceiling fan.",
		"My camera is a potato. Literally.",
		"Take 47. This is the one.",
		"Is this thing on? Hello?",
		"My tripod is a stack of books.",
	},
	basic = {
		"Day 1 of standing right here.",
		"I vlogged my nap. It has two parts.",
		"The whoopee cushion was not me.",
		"Come with me to... this exact spot.",
		"I built a secret room and lost it.",
		"Storytime! So, I tripped.",
		"My morning routine ends at 4 PM.",
	},
	silver = {
		"It's not a skill issue. It's my chair.",
		"One more game. I said that yesterday.",
		"I paused an online game once.",
		"My keyboard is louder than me.",
		"I'm not lost, I'm exploring the menu.",
		"I was AFK. In real life.",
		"RGB lights give me plus ten skill.",
	},
	gold = {
		"I bench press my own fridge.",
		"Never skip snack day.",
		"Is this cash collector edible?",
		"I season my protein with protein.",
		"The secret ingredient is more cheese.",
		"I lifted a sandwich. Twice.",
		"Warm-up done. Time for a nap.",
	},
	neon = {
		"This hum is in B flat. I checked.",
		"Wait for it... wait for it... drop!",
		"I dance even when the music stops.",
		"My neighbours know all my songs. Sorry.",
		"Five, six, seven... I forgot eight.",
		"I wrote a song about this floor.",
		"Beep. Boop. That's the remix.",
	},
	brainrot = {
		"Bananini spaghettini!",
		"Pizza pizza, trallala!",
		"I am half fruit, half mystery.",
		"My last brain cell is on holiday.",
		"Brr brr. Zoom zoom. Good talk.",
		"I forgot how doors work.",
		"Gelato in the shoe. Classic.",
	},
	bedrock = {
		"Who made this ball so round? Scary.",
		"I never dig straight down. Again.",
		"My house is a cube. My dog is a cube.",
		"I left my best pickaxe in my other base.",
		"Trees float. Don't question it.",
		"I crafted a table to craft a table.",
		"Sleep? I just skip the night.",
	},
	diamond = {
		"This spotlight is my best friend.",
		"My shoes have their own shoes.",
		"Careful, this outfit is one of one.",
		"I only blink in slow motion.",
		"Is there a red carpet to the bathroom?",
		"My lip gloss can see the future.",
		"Sparkle now, explain later.",
	},
	galaxy = {
		"Technically, we are all in space.",
		"I did the math. It did me back.",
		"Gravity is just a very clingy friend.",
		"For science! What was the question?",
		"My telescope saw your lunch.",
		"Saturn called. It wants its ring light.",
		"I have a theory. And a bigger theory.",
	},
	influencer = {
		"Chat, are we standing? We are standing.",
		"I have been live since last Tuesday.",
		"Clip that! Somebody clip that!",
		"My chat is arguing about soup again.",
		"I said five more minutes. Hours ago.",
		"My face cam has its own face cam.",
		"The chat voted. I must do a spin.",
	},
	void = {
		"Did you hear that? Me neither.",
		"There is someone behind you. It's a wall.",
		"I'm not scared, the lamp is.",
		"I live under the bed. Great rent.",
		"Never trust a door that says 'Boo'.",
		"The last guy here? Also me.",
		"My ghost is scared of my other ghost.",
	},
	celebrity = {
		"My bodyguard has a bodyguard.",
		"No autographs. Okay, one. Okay, ten.",
		"I brought my own red carpet.",
		"I practise waving four hours a day.",
		"This is my good side. So is the other.",
		"My sunglasses wear sunglasses.",
		"I won an award for holding awards.",
	},
	algorithm = {
		"I knew you would look at me.",
		"This moment is trending already.",
		"Numbers go up. I go up. We all go up.",
		"I made a video about making a video.",
		"Calculating... yes, you are cool.",
		"Red arrow! Shocked face! Perfect.",
		"Bigger! Louder! Now with a giant duck!",
	},
	golden_button = {
		"I was here before the internet had color.",
		"My trophy shelf has its own shelf.",
		"In my day, videos had 12 pixels.",
		"I polish my trophy with a smaller trophy.",
		"Legends don't nap. We buffer.",
		"I remember when viral meant a cold.",
		"My first camera was a drawing.",
	},
	any = {
		"Does this light make me look famous?",
		"I blinked. Can we do that again?",
		"My arm hurts from holding this phone.",
		"Nobody move, this is a perfect shot.",
		"I should have brought a snack.",
		"Who put the ring light on turbo?",
	},
}

Chatter.Hybrid = {
	"We are one now. We share a toothbrush.",
	"Half of me wants a nap. Half is asleep.",
	"Which half of me is trending?",
	"I argue with myself, and I'm losing.",
	"That machine tickles.",
}

-- by Config.Rarities[..].Order: beginners, the middle, stars
Chatter.Tier = {
	{
		"One day I'll be Legendary. Or Tuesday.",
		"I'm Common. Like common sense!",
		"I earn tiny money, but with big heart.",
		"Somebody waved at me today!",
	},
	{
		"I'm kind of a big deal. Medium deal.",
		"I got recognized once. By my dog.",
		"Almost famous. The best kind of famous.",
	},
	{
		"Yes, it's really me. Stay calm.",
		"My fans have fans.",
		"I'm so rare I haven't met myself.",
		"Please, no flash. My aura is on.",
	},
}

-- shown to the owner of the influencer
Chatter.Owner = {
	"Boss! You're back!",
	"Boss, look busy, I'm working!",
	"I was totally not sleeping, boss.",
	"Boss, can we get a slide in here?",
	"Best boss ever. Write that down.",
	"Boss, I saved you the good spot.",
	"I guarded the base. With my eyes shut.",
}

-- shown to somebody from another base
Chatter.Visitor = {
	"You are not my boss. Nice shoes though.",
	"A visitor! Quick, everybody pose!",
	"Don't even think about carrying me.",
	"I'm heavier than I look. Just saying.",
	"Psst. The one next to me is lighter.",
	"Welcome! Touch nothing. Especially me.",
	"Is this a robbery or a fan meeting?",
}

-- Dialogs: A and B take turns, A starts. a / b = theme needed (nil = anybody), {a} / {b} = their names.
type Dialog = { a: string?, b: string?, [number]: string }
Chatter.Dialogs = {
	{ "You're standing in my light.", "Your light? I brought the lamp!" },
	{ "How many views did you get?", "Yes." },
	{ "Say something funny.", "Something funny." },
	{ "Are we live?", "We've been live for an hour.", "I was singing for an hour!" },
	{ "Knock knock.", "Who's there?", "I forgot." },
	{ "Want to do a collab?", "We've been standing here all day.", "So... yes?" },
	{ "Stop copying my pose!", "Stop copying my pose!", "...Fair." },
	{ "What's the plan for today?", "Stand here.", "And tomorrow?", "Big changes. We stand here." },
	{ "I'm the star of this base.", "I'm the star of this base's star." },
	{ "Do you ever sit down?", "What is 'sit down'?" },
	{ "Hey {b}, you blinked!", "Delete it! Delete the video!" },
	{ "{b}, rate my outfit.", "Eleven.", "Out of ten?", "Out of a hundred." },
	{ "Is {b} your real name?", "Is {a} yours?", "Let's talk about the weather." },
	{ "Race you to the door!", "We can't move.", "I win, then." },
	{ "I had a dream we got stolen.", "Was the new base nice?", "It had a pool." },
	{ a = "gold", "I made you a sandwich.", "Where is it?", "I also ate you a sandwich." },
	{ a = "gold", b = "gold", "Leg day?", "Lunch day.", "Even better." },
	{ a = "silver", "I would win this in any game.", "Win what?", "See? Already winning." },
	{ a = "silver", b = "silver", "It was lag.", "We're not even playing.", "Exactly. That bad." },
	{ a = "neon", "Dance battle! Now!", "I only know the chicken dance.", "Then I'm in danger." },
	{ a = "brainrot", "Trallallero pizzallero!", "I understood every word." },
	{ b = "brainrot", "What are you, exactly?", "Yes yes, brr brr.", "Makes sense." },
	{ a = "bedrock", "Your head is weirdly round.", "Your head is a box!", "Thank you!" },
	{ a = "galaxy", "Did you know we're on a flying island?", "WE'RE ON A WHAT?!" },
	{ a = "galaxy", b = "void", "Ghosts are not scientific.", "Boo.", "Interesting. Do it again." },
	{ a = "void", "Something is behind you...", "Where?!", "It's a wall. A very quiet wall." },
	{ a = "diamond", "Is that shirt vintage?", "It's from this morning." },
	{ a = "diamond", b = "gold", "Is that sauce on your shirt?", "It's called seasoning." },
	{ a = "celebrity", "Do you know who I am?", "You forgot too?" },
	{ a = "cardboard", "How do I get famous?", "Step one: buy a lamp." },
	{ a = "cardboard", b = "celebrity", "Can I have an autograph?", "Sure. Whose?" },
	{ a = "basic", "It's just a prank!", "You only said hello.", "And you believed me!" },
	{ a = "algorithm", "You will say 'what' now.", "What?", "Too easy." },
	{ a = "golden_button", "In my day we had no thumbnails.", "How did you survive?", "We used words." },
	{ a = "influencer", "Chat says hi.", "Hi chat!", "Chat says you're standing wrong." },
} :: { Dialog }

-- They only ever say their Quote ("...", "*shrugs silently*") and stay out of dialogs.
Chatter.Silent = { marshmelloh = true, khaby_lime = true, herobrine_jr = true } :: { [string]: boolean }
-- Quotes that sound rude when said to a player's face.
local SKIP_QUOTE: { [string]: boolean } = { smoshh = true }

local NAME_MAX = 18 -- longer names (hybrids, some brainrot) don't fit in a dialog line

export type Speaker = { Id: string, Mood: string? } -- Mood: "Owner" | "Visitor" | nil
export type Line = { Who: number, Text: string } -- Who = index in the speakers list

local function pick(rng: any, list: { any }): any
	return list[rng:NextInteger(1, #list)]
end

function Chatter.ThemeOf(id: string): string
	local inf = Config.Influencers[id]
	return if inf and not inf.Fusion and Chatter.Theme[inf.Crate] then inf.Crate else "any"
end

local function tierOf(inf: any): { string }
	local rarity = Config.Rarities[inf.Rarity]
	local order = if rarity then rarity.Order else 1
	return Chatter.Tier[if order <= 2 then 1 elseif order <= 4 then 2 else 3]
end

-- Groups of lines somebody can say alone; each group is equally likely.
function Chatter.Groups(speaker: Speaker): { { string } }
	local inf = Config.Influencers[speaker.Id]
	if not inf then
		return {}
	end
	if Chatter.Silent[speaker.Id] then
		return { { inf.Quote } }
	end
	local groups = { if inf.Fusion then Chatter.Hybrid else Chatter.Theme[Chatter.ThemeOf(speaker.Id)], Chatter.Theme.any, tierOf(inf) }
	if type(inf.Quote) == "string" and inf.Quote ~= "" and not SKIP_QUOTE[speaker.Id] then
		table.insert(groups, { inf.Quote })
	end
	if speaker.Mood == "Owner" then
		table.insert(groups, Chatter.Owner)
	elseif speaker.Mood == "Visitor" then
		table.insert(groups, Chatter.Visitor)
	end
	return groups
end

local function solo(rng: any, speakers: { Speaker }, who: number, used: { [string]: any }): { Line }?
	local groups = Chatter.Groups(speakers[who])
	if #groups == 0 then
		return nil
	end
	for _ = 1, 8 do
		local text = pick(rng, pick(rng, groups))
		if not used[text] then
			return { { Who = who, Text = text } }
		end
	end
	return nil
end

local function dialog(rng: any, speakers: { Speaker }, a: number, b: number, used: { [string]: any }): ({ Line }?, string?)
	local ida, idb = speakers[a].Id, speakers[b].Id
	local infA, infB = Config.Influencers[ida], Config.Influencers[idb]
	if ida == idb or not infA or not infB or Chatter.Silent[ida] or Chatter.Silent[idb] then
		return nil, nil
	end
	local ta, tb = Chatter.ThemeOf(ida), Chatter.ThemeOf(idb)
	local named = #infA.Name <= NAME_MAX and #infB.Name <= NAME_MAX
	local fits: { Dialog } = {}
	for _, d in Chatter.Dialogs do
		if used[d[1]] or (d.a and d.a ~= ta) or (d.b and d.b ~= tb) then
			continue
		end
		local whole = table.concat(d, " ")
		if whole:find("{", 1, true) and not named then
			continue
		end
		table.insert(fits, d)
		if d.a or d.b then -- themed ones are the better joke
			table.insert(fits, d)
		end
	end
	if #fits == 0 then
		return nil, nil
	end
	local d = pick(rng, fits)
	local out: { Line } = {}
	for i, text in ipairs(d) do
		local filled = text:gsub("{(%a)}", { a = infA.Name, b = infB.Name })
		table.insert(out, { Who = if i % 2 == 1 then a else b, Text = filled })
	end
	return out, d[1]
end

-- Next thing to say. `speakers`: who stands close enough; `neighbour(i)`: index of the closest other
-- speaker or nil; `used`: keys of talks not to repeat. Returns the lines and the key of this talk for `used`,
-- or nil when nothing fits and it is better to stay quiet.
function Chatter.Next(rng: any, speakers: { Speaker }, neighbour: (number) -> number?, used: { [string]: any }): ({ Line }?, string?)
	if #speakers == 0 then
		return nil, nil
	end
	local who = rng:NextInteger(1, #speakers)
	if rng:NextNumber() < 0.45 then
		local other = neighbour(who)
		if other then
			local lines, key = dialog(rng, speakers, who, other, used)
			if lines then
				return lines, key
			end
		end
	end
	local lines = solo(rng, speakers, who, used)
	return lines, if lines then lines[1].Text else nil
end

return Chatter
