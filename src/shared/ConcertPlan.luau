-- ConcertPlan: rules, places and texts of the influencer concerts (numbers in Config.Concert).
-- Server: ConcertService. Drawing: client/UI/ConcertShow. Panel + HUD: client/UI/Concert. Stage: IslandDecor/ConcertStage.
-- Names, songs and lyrics come from one seed, so every client shows the same thing without sending texts around
-- (and nobody can type a name of their own, which would need Roblox's text filter).
local Config = require(script.Parent.Config)

local Plan = {}

local C = Config.Concert

-- Stage on the north edge of the hub, its front (-Z) looks at the loop road
Plan.Stage = CFrame.new(-610, 0, 305)
Plan.Top = 1.8 -- floor of the stage
Plan.Riser = 1.2 -- the drummer sits higher
Plan.MAX_LENGTH = 46 -- of a lyric, like the other speech bubbles

-- in the order in which they are picked. At = place on the stage (right, forward = -Z)
Plan.Roles = {
	{ Id = "Vocals", Name = "VOCALS", Emoji = "🎤", At = Vector3.new(0, 0, -5) },
	{ Id = "Guitar", Name = "GUITAR", Emoji = "🎸", At = Vector3.new(-7.5, 0, -3) },
	{ Id = "Drums", Name = "DRUMS", Emoji = "🥁", At = Vector3.new(0, Plan.Riser, 4.6) },
	{ Id = "Keys", Name = "KEYS", Emoji = "🎹", At = Vector3.new(7.5, 0, -1.5) },
}

function Plan.Spot(role: number): CFrame
	local at = Plan.Roles[role].At
	return Plan.Stage * CFrame.new(at.X, Plan.Top + at.Y, at.Z)
end

-- in front of the stage or on it: counts as audience
function Plan.AtShow(at: Vector3): boolean
	local d = Plan.Stage:PointToObjectSpace(at)
	return math.abs(d.X) < 36 and d.Z > -52 and d.Z < 9 and d.Y > -4 and d.Y < 24
end

-- where the JOIN button puts people (ground point): between the stage and the road
function Plan.JoinSpot(a: number, b: number): Vector3
	return Plan.Stage:PointToWorldSpace(Vector3.new((a * 2 - 1) * 16, 0, -14 - b * 9))
end

----------------------------------------------------------------------
-- Hype
----------------------------------------------------------------------
-- points of the whole audience -> 0..1. One busy fan gets about 2/3, two or three fill it.
function Plan.Hype(points: number): number
	return 1 - math.exp(-points / C.HypePoints)
end

Plan.Verdicts = {
	{ From = 0, Title = "AWKWARD SILENCE", Text = "Somebody coughed. It got the most applause." },
	{ From = 0.25, Title = "NOT BAD AT ALL", Text = "Three people nodded. One of them was asleep." },
	{ From = 0.5, Title = "TOTAL BANGER", Text = "The neighbours complained. Then they joined in." },
	{ From = 0.75, Title = "LEGENDARY SHOW", Text = "They will talk about this one until lunch!" },
}
Plan.Viral = { Title = "SO BAD IT WENT VIRAL", Text = "More tomatoes than a pizza shop. Same money!" }

-- more tomatoes than roses is its own kind of success: same reward, different words
function Plan.Verdict(hype: number, roses: number, tomatoes: number): { Title: string, Text: string }
	if tomatoes >= C.ViralTomatoes and tomatoes > roses then
		return Plan.Viral
	end
	local best = Plan.Verdicts[1]
	for _, v in Plan.Verdicts do
		if hype >= v.From then
			best = v
		end
	end
	return best
end

----------------------------------------------------------------------
-- Names, songs, lyrics
----------------------------------------------------------------------
Plan.Seeds = 1_000_000

Plan.Words = {
	First = {
		"Wobbly", "Unpaid", "Electric", "Soggy", "Cosmic", "Sleepy", "Turbo", "Crispy", "Secret", "Dizzy", "Golden",
		"Haunted", "Sticky", "Loud", "Lukewarm", "Invisible", "Spicy", "Awkward", "Glitchy",
	},
	Second = {
		"Noodles", "Pigeons", "Toasters", "Socks", "Pickles", "Raccoons", "Ringlights", "Crates", "Wifi Ghosts", "Pancakes",
		"Goblins", "Ducks", "Traffic Cones", "Burritos", "Homework", "Shopping Carts", "Sandwiches",
	},
}
Plan.Songs = {
	"Left on Read", "My Wifi Is Crying", "Ode to a Sandwich", "Five Percent Battery", "Ringlight Romance", "Who Ate My Crate",
	"Lost in the Comments", "Mom Said Log Off", "Sock on the Loose", "Skip Intro", "Lagging for You", "Update in Progress",
	"Dancing With a Traffic Cone", "Forgot the Chorus", "One More Game", "Duck in the Studio", "Pigeon in a Trench Coat",
	"Buffering Heart", "Alarm Clock Blues", "Homework Ate My Dog", "Stuck in the Elevator", "Thumbnail Face",
	"Refrigerator Light",
}
Plan.Lyrics = {
	"Ooooh yeah, I forgot the words!",
	"La la la... line three... la la!",
	"My heart is at five percent!",
	"You left me on read, so I bought bread!",
	"This is the chorus! I think!",
	"Everybody clap! Not at the same time!",
	"I wrote this one in the shower!",
	"Baby, you're my strongest signal!",
	"Hello, Creator Island! Is this on?",
	"Sock! Sock! Where is my other sock?",
	"Now only the left side! Your other left!",
	"Buffering... buffering... LOVE!",
	"This part is supposed to be quiet!",
	"I see your phones! Call your mom!",
	"Guitar solo! Wait, not that one!",
	"Who let the duck in? Quack! Quack!",
	"One more time! For the ceiling fan!",
	"Moonwalk! Ow. That was a cable.",
	"I rhyme orange with... door hinge!",
	"Jump! But carefully! Safety first!",
	"My mic smells like nachos!",
	"High note coming! Cover the dog!",
	"We practiced this! Once! Almost!",
	"Drums! Louder! Okay, less loud!",
	"This song has only one chord! Enjoy!",
	"Somebody parked a scooter on my foot!",
	"Louder! My grandma is in the back!",
	"The end! No, wait, there is more!",
}
Plan.TomatoLines = {
	"Hey! That was my clean shirt!",
	"Free ketchup! Thank you!",
	"I'm more of a pizza person!",
	"Right in the solo!",
	"Vitamins! How kind!",
	"The salad fans are here!",
}
Plan.RoseLines = {
	"For me? I'm not crying, you are!",
	"It still has the price tag on!",
	"Thank you! Achoo! Thank you!",
	"I'll plant it on my head!",
	"Best day since free wifi!",
	"You love us! You really do!",
}
Plan.LyricSeconds = 3.4 -- a new line this often

-- "Mr Feast" -> "Mr Feast", long names -> their last word
local function short(name: string): string
	if #name <= 12 then
		return name
	end
	local last = string.match(name, "(%S+)$") or name
	return string.sub(last, 1, 12)
end

local function pick(list: { any }, n: number): (any, number)
	return list[n % #list + 1], n // #list
end

-- ids = the band, singer first. Always the same name for the same band and seed
function Plan.BandName(ids: { string }, seed: number): string
	local n = seed % Plan.Seeds
	local first, second, kind
	first, n = pick(Plan.Words.First, n)
	second, n = pick(Plan.Words.Second, n)
	kind = n % 3
	local singer = Config.Influencers[ids[1]]
	if kind == 0 or not singer then
		return `The {first} {second}`
	elseif kind == 1 then
		return `{short(singer.Name)} & the {second}`
	end
	return `{first} {short(singer.Name)}`
end

function Plan.Song(seed: number): string
	return Plan.Songs[(seed * 7 + 3) % #Plan.Songs + 1]
end

-- t = seconds since the first note; also returns the number of the line (changes = say the next one)
function Plan.Lyric(seed: number, t: number): (string, number)
	local n = math.max(0, math.floor(t / Plan.LyricSeconds))
	-- 5 and 28 have no common divisor: no line twice in one song
	return Plan.Lyrics[(seed + n * 5) % #Plan.Lyrics + 1], n
end

return Plan
