--!strict
-- Texts of HONKLE, the parody social app on the player's phone (Services/FeedService, UI/Feed).
-- Rules for new ones (same spirit as NewsLines and InfluencerChatter):
--   * English, kid-friendly, no emoji, no real brands or people, no begging for Robux or likes,
--   * the joke is on the account that posts, never on the player who is named; a victim is never named,
--   * a post has at most MAX_POST letters with a 20-letter nick, a comment MAX_COMMENT (tests/feed_test).
-- {p} = player, {i} = influencer or creature, {r} = rarity, {c} = crate, {n} = number / time, {t} = race track,
-- {m} = what the influencer earns per second. By = "star" (the influencer in the news) or an id from Accounts.
export type Account = { Name: string, Handle: string, Emoji: string, Color: Color3 }
export type Line = { By: string, Text: string }
export type Kind = { Always: boolean?, Emoji: string, Colors: { Color3 }, Posts: { Line }, Comments: { string } }

local FeedLines = {}

FeedLines.MAX_POST = 150
FeedLines.MAX_COMMENT = 60

local rgb = Color3.fromRGB

FeedLines.Accounts = {
	news = { Name = "VIRALO NEWS", Handle = "viralo_news", Emoji = "📰", Color = rgb(235, 70, 90) },
	duck = { Name = "Pond Duck", Handle = "duck_official", Emoji = "🦆", Color = rgb(90, 190, 110) },
	gossip = { Name = "Crate Gossip", Handle = "crate_gossip", Emoji = "👀", Color = rgb(255, 120, 190) },
	janitor = { Name = "Gary the Janitor", Handle = "gary_mops", Emoji = "🧹", Color = rgb(110, 150, 230) },
	grandma = { Name = "Grandma Online", Handle = "how_do_i_post", Emoji = "👵", Color = rgb(190, 140, 235) },
	noodle = { Name = "Noodle Truck", Handle = "noodles_now", Emoji = "🍜", Color = rgb(255, 160, 60) },
	science = { Name = "Science Steve", Handle = "steve_has_a_lab", Emoji = "🔬", Color = rgb(70, 200, 220) },
	sports = { Name = "Sports Shouter", Handle = "goal_wrong_sport", Emoji = "📣", Color = rgb(255, 190, 50) },
} :: { [string]: Account }

-- Kinds of NewsService.Report. A kind that is missing here is posted by VIRALO NEWS with its own headline.
FeedLines.Kinds = {
	secret = { Always = true, Emoji = "🤯", Colors = { rgb(60, 30, 110), rgb(230, 80, 220) }, Posts = {
		{ By = "star", Text = "Fine. You found me. {p} opened {c} and there I was, eating crisps in the dark." },
		{ By = "gossip", Text = "NOT A DRILL. {p} just got {i}. I dropped my phone. I am typing this on a toaster." },
		{ By = "grandma", Text = "Is {i} the famous one? {p} has it now. Very nice. How do I turn off the big letters" },
	}, Comments = {
		"I saw it and I still don't believe it",
		"my jaw left. it packed a bag",
		"screenshotting this for my grandchildren",
		"I have been opening boxes since breakfast",
		"plot twist of the year",
	} },
	drop = { Emoji = "📦", Colors = { rgb(255, 170, 40), rgb(255, 90, 140) }, Posts = {
		{ By = "star", Text = "New home, who dis? Thanks {p} for opening {c}. It was getting stuffy in there." },
		{ By = "star", Text = "Day 1 with {p}. I asked where my trailer is. They pointed at a square on the floor." },
		{ By = "gossip", Text = "{p} + {i} = the collab nobody saw coming. Except me. I see everything." },
		{ By = "duck", Text = "{p} got {i}. I got a piece of bread. We are both happy today." },
		{ By = "science", Text = "I measured the scream {p} made when {i} came out. It broke the scream-meter." },
	}, Comments = {
		"the box did all the work, change my mind",
		"I have that one. In my dreams",
		"congrats! now do my crates",
		"I only ever get cardboard. The material",
		"that entrance was ten out of ten",
	} },
	fusion = { Emoji = "🌀", Colors = { rgb(120, 80, 255), rgb(60, 230, 220) }, Posts = {
		{ By = "star", Text = "Hi. I used to be two people. {p} pulled a lever. Now we argue about one pillow." },
		{ By = "science", Text = "{p} made {i} in a machine. I have questions. The machine has no manual." },
	}, Comments = {
		"which half has the password?",
		"two for the price of one sandwich",
		"do they pay for one bus ticket?",
	} },
	rebirth = { Always = true, Emoji = "💥", Colors = { rgb(255, 90, 40), rgb(255, 220, 70) }, Posts = {
		{ By = "duck", Text = "Loud boom. Feathers everywhere. Turns out {p} did Rebirth {n}. Respect." },
		{ By = "janitor", Text = "{p} did Rebirth {n}. Beautiful. Guess who has to sweep up the sparkles." },
		{ By = "grandma", Text = "I heard a bang and brought soup. It was {p}, doing Rebirth {n}. They took the soup." },
	}, Comments = {
		"my windows are fine, thanks for asking",
		"new game, who dis",
		"I felt that one in my teeth",
		"starting over with style",
	} },
	steal = { Emoji = "🥷", Colors = { rgb(40, 50, 90), rgb(120, 90, 220) }, Posts = {
		{ By = "star", Text = "So I live with {p} now. Nobody asked me, but the carry was very comfortable." },
		{ By = "star", Text = "Travel update: {p} carried me across the map. Two stars, no snacks on board." },
		{ By = "gossip", Text = "{i} was just seen at {p}'s base. 'Just visiting', they said. With all their bags." },
		{ By = "janitor", Text = "Found tiny footprints and one big grin. Case closed. {p} has {i}." },
	}, Comments = {
		"locking my door right now",
		"is there a loyalty card for that?",
		"the getaway music was in my head",
		"I would like to be carried too",
	} },
	crown = { Emoji = "👑", Colors = { rgb(255, 200, 40), rgb(255, 120, 60) }, Posts = {
		{ By = "sports", Text = "{p} HAS THE CROWN! I AM NOT EVEN AT THE ARENA! I AM IN A LIBRARY!" },
		{ By = "duck", Text = "{p} is royalty now. I bowed. I am a duck, so it looked like drinking." },
	}, Comments = {
		"long live whoever is holding it",
		"does it come in my size?",
		"run, your majesty, run",
	} },
	crownEnd = { Emoji = "👑", Colors = { rgb(255, 200, 40), rgb(120, 80, 220) }, Posts = {
		{ By = "sports", Text = "FINAL WHISTLE! The crown had {n} owners! I had {n} snacks! WHAT A DAY!" },
		{ By = "janitor", Text = "{n} people wore that crown today. I am the one who has to wash it." },
	}, Comments = { "I blinked and missed three kings", "the crown needs a holiday" } },
	tower = { Emoji = "🗼", Colors = { rgb(60, 120, 255), rgb(120, 230, 255) }, Posts = {
		{ By = "sports", Text = "FLOOR {n}! {p} CLEARED FLOOR {n}! SOMEBODY BRING THEM A CHAIR!" },
		{ By = "janitor", Text = "{p} reached floor {n} of the Fame Tower. I mop those stairs. I know the pain." },
	}, Comments = {
		"and the lift is still broken",
		"I get dizzy on a kerb",
		"say hi to the clouds",
	} },
	fish = { Emoji = "🎣", Colors = { rgb(60, 160, 255), rgb(200, 240, 255) }, Posts = {
		{ By = "duck", Text = "{p} caught {i}. I have lived on this pond for years and I caught a cold." },
		{ By = "science", Text = "{i} lives in clouds. {p} proved it. I threw away nine books today." },
	}, Comments = {
		"it looks like my uncle",
		"was it a nice cloud at least?",
		"I once caught a sock. Similar feeling",
	} },
	firework = { Emoji = "🎆", Colors = { rgb(30, 30, 90), rgb(230, 80, 160) }, Posts = {
		{ By = "duck", Text = "{p} launched a {i}. I said wow. It came out as quack." },
		{ By = "grandma", Text = "Lovely {i} by {p}. I filmed all of it. The camera was facing me." },
		{ By = "janitor", Text = "A {i} by {p}. Very pretty. It lands somewhere, you know. I know where." },
	}, Comments = { "my cat has moved out", "ooooh. aaaah. oooh again", "I saw it with my eyes closed" } },
	market = { Emoji = "🕶", Colors = { rgb(30, 30, 50), rgb(90, 60, 140) }, Posts = {
		{ By = "gossip", Text = "The Mysterious Dealer is back. I can't say where. It's on the map. Go look." },
		{ By = "grandma", Text = "A man in dark glasses sold me an influencer. I wanted a cardigan." },
	}, Comments = { "I know a guy. It's that guy", "he told me he was a lamp" } },
	boss = { Always = true, Emoji = "🦀", Colors = { rgb(255, 90, 70), rgb(255, 180, 90) }, Posts = {
		{ By = "sports", Text = "KING CRABARAZZI IS DOWN! MVP: {p}! I LOST MY VOICE AND ONE SHOE!" },
		{ By = "duck", Text = "The giant crab lost. MVP {p}. The pond is safe. The pond was never in danger." },
		{ By = "noodle", Text = "In honour of {p} beating the big crab, today's special is... still noodles." },
	}, Comments = {
		"he still owes me a photo",
		"I helped by shouting",
		"he walked it off. Sideways",
		"teamwork makes the crab work",
	} },
	race = { Emoji = "🏁", Colors = { rgb(50, 60, 80), rgb(90, 230, 140) }, Posts = {
		{ By = "sports", Text = "NEW RECORD ON {t}! {p} DID IT IN {n}! MY EYEBROWS ARE GONE!" },
		{ By = "janitor", Text = "{p} did {t} in {n}. New record. New tyre marks. New work for me." },
	}, Comments = {
		"I was the traffic cone",
		"my scooter is crying",
		"the speed limit has left the chat",
	} },
	police = { Emoji = "🚓", Colors = { rgb(66, 112, 210), rgb(255, 130, 190) }, Posts = {
		{ By = "gossip", Text = "{p} ran from the police for {n} seconds. The police ran out of donuts first." },
		{ By = "duck", Text = "I was the backup. {p} was faster. I was also asleep." },
	}, Comments = {
		"my lamp saw everything",
		"the siren is just him shouting",
		"he gave me a ticket for quacking",
	} },
	join = { Emoji = "👋", Colors = { rgb(80, 210, 160), rgb(80, 150, 255) }, Posts = {
		{ By = "duck", Text = "{p} is here! Everybody act normal. I will act like a duck." },
		{ By = "grandma", Text = "Welcome {p} dear. Have you eaten? There are noodles by the road." },
	}, Comments = { "hiiiii", "wipe your feet please", "I saved you a spot on the road" } },
} :: { [string]: Kind }

-- picture and comments of a kind that has no texts here
FeedLines.Other = { Emoji = "📰", Colors = { rgb(235, 70, 90), rgb(255, 160, 90) }, Posts = {}, Comments = {
	"I read only the big letters",
	"source: trust me",
	"this is why I have notifications off",
} } :: Kind

-- when nothing happens; no players in these
FeedLines.Quiet = {
	{ By = "duck", Text = "Quack. Sorry, that was meant to be a private message." },
	{ By = "duck", Text = "Someone asked for my skincare routine. It is pond." },
	{ By = "duck", Text = "I followed a leaf for an hour today. It did not follow back." },
	{ By = "gossip", Text = "Two crates were seen standing very close at the Crate Market. That's all I can say." },
	{ By = "gossip", Text = "I know who left the scooter on the ferris wheel. It was not me. Stop asking." },
	{ By = "janitor", Text = "To whoever glued the coin to the hub floor: I pulled for forty minutes." },
	{ By = "janitor", Text = "Sky islands have no corners to sweep dust into. I just push it off the edge. Sorry, clouds." },
	{ By = "grandma", Text = "search how to post on honkle" },
	{ By = "grandma", Text = "I liked every photo from this year. My finger is tired. You all look thin." },
	{ By = "noodle", Text = "Today only: buy one noodle, get the rest of the noodles." },
	{ By = "noodle", Text = "A customer said our soup is viral. We called a doctor. It was a compliment." },
	{ By = "science", Text = "Update: the islands float because nobody told them to stop. Paper coming soon." },
	{ By = "science", Text = "I put a crate inside a crate. Now I own one crate and one question." },
	{ By = "sports", Text = "NOTHING IS HAPPENING RIGHT NOW AND I AM SO READY FOR IT!" },
	{ By = "sports", Text = "A SNAIL JUST PASSED ME! WHAT A FINISH! WHAT A SNAIL!" },
} :: { Line }

-- Posts of the influencers in somebody's base. The theme lines of Shared/InfluencerChatter are used too.
FeedLines.Star = {
	"Working from {p}'s base today. And yesterday. And forever. Send a cushion.",
	"I make {m} a second and I still can't reach the itch on my back.",
	"{p} walked past me today. Didn't wave. I'm fine. I'm writing a song about it.",
	"Rating {p}'s base: great lights, brave colours, zero toilets.",
	"Just earned {m} while blinking. Going to try both eyes next.",
	"Behind the scenes: it's me, standing. In front of the scenes: also me, standing.",
	"{p} says I'm the favourite. {p} says that to all of us. We talked.",
	"Asked {p} for a raise. Got a wave. Very good wave, though.",
	"My reel has {m} energy. That is also what it earns.",
	"New video: I open a door. Part 2: I close the door. Part 3: cancelled.",
	"The one standing next to me keeps humming. If you read this: wrong note.",
	"I heard steps at night. It was {p}, collecting cash. In socks.",
	"Took a selfie. My phone asked who else was in the picture. It was my hair.",
	"No filter, no plan, no idea what day it is.",
}

-- by Config.Influencers[..].Crate
FeedLines.StarTheme = {
	cardboard = { "Upgraded my studio today. Second blanket. Things are moving fast." },
	basic = { "PRANK VIDEO: I told {p} there's a spider. There was a spider. We both ran." },
	silver = { "Lost a round because the sun was in my eyes. I play indoors." },
	gold = { "Meal prep Sunday: I prepped it, I ate it, it's still Sunday." },
	neon = { "Dropping my new track tonight. Please stand under it and catch it." },
	brainrot = { "Spaghettino capuccino, {p} bambino. Translation: I like it here." },
	bedrock = { "Built a house, forgot a door. I live here now." },
	diamond = { "Outfit of the day: the same one. But I turned slightly left." },
	galaxy = { "Looked through my telescope. {p} was looking back. Awkward." },
	influencer = { "Hour 90 of the stream. The chair has started giving me advice." },
	void = { "Something scratched at my wall tonight. It said sorry and left." },
	celebrity = { "Three fans recognized me today. The ceiling fan was one of them." },
	algorithm = { "You were going to scroll past this. And yet. Hello." },
	golden_button = { "I posted my first video on a rock. The comments took ages to carve." },
} :: { [string]: { string } }

-- comments that fit under anything
FeedLines.Comments = {
	"first",
	"first! oh. second",
	"I came here from the kitchen",
	"who is watching this from a tree?",
	"my dog liked this. With his nose",
	"no context needed, thanks",
	"I don't get it but I'm happy for you",
	"wrong app, sorry, nice post though",
	"typing this with my elbow",
	"this fixed my wifi",
	"can confirm, I was the floor",
	"saving this for a rainy day. It's raining",
	"please put this on a mug",
	"my mum says hi",
	"reading this out loud on the bus",
	"I laughed, then I fell off my chair",
	"this deserves a parade. A small one",
	"instructions unclear, I'm in a crate",
}

-- under the posts of influencers
FeedLines.StarComments = {
	"you were so good in that video where you stand",
	"please say my name in the next one",
	"your lamp has a better side than you",
	"I have a poster of you. It's a drawing. I drew it",
	"when is part 2?",
	"legend. Absolute legend. Who is this?",
	"I walked past your base and waved for an hour",
	"what mic is that? oh, it's a banana",
}

-- the COMMENT button writes one of these in the player's name (there is no free text in the app)
FeedLines.PlayerComments = {
	"LET'S GOOO",
	"I was there. I was the bush",
	"10 out of 10, would honk again",
	"honk honk",
	"this made my whole day",
	"I need a minute",
	"okay but who fed the duck?",
	"legendary behaviour",
	"I'm telling everyone about this",
	"no way. No WAY",
	"my influencers are jealous now",
	"this post smells like noodles",
}

-- who writes the made-up comments
FeedLines.Handles = {
	"potato_cam", "left_sock", "sir_waffles", "moon_moon", "brb_eating", "captain_nap", "toast_fan", "not_a_duck",
	"llama_dot_exe", "soup_enjoyer", "lost_in_menu", "bucket_kid", "pro_blinker", "cloud_9_and_half", "snail_mail",
	"tiny_piano", "forgot_my_name", "cheese_wizard", "sleepy_bagel", "crate_sniffer", "the_real_lamp", "elbow_guy",
}

return FeedLines
