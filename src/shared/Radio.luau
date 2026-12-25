--!strict
-- Radio: the car radio. Six made-up stations (all texts here, their tracks in MusicConfig.Radio), the clock that
-- decides what is on the air, and what the DJs say about the news of the server. No instances: used by
-- RadioService (server), UI/Radio (display, voice), Music.client (tracks) and tests/radio_test.
--
-- A station is on the air all the time: track, second of the track and the next joke come from the server clock,
-- so everybody tuned to the same station hears the same thing without any remote.
--
-- Rules for lines (the test checks them): kid-friendly English, plain letters only (a voice reads them out), at most
-- MAX_LENGTH, no real stations, brands or artists, the joke is never on a player. {n} = the news, {p} = player,
-- {i} = influencer / thing.
export type Station = {
	Id: string,
	Name: string,
	Freq: string,
	Emoji: string,
	Host: string,
	Color: Color3,
	Jingle: string, -- key of Sounds.Library
	Voice: { Id: string, Pitch: number, Speed: number }, -- AudioTextToSpeech: voice, semitones -12..12, 0.5..2
	Hello: { string }, -- right after tuning in
	Talk: { string },
	Ads: { string },
	News: { string }, -- around a fact
	Drive: { [string]: { string } }, -- about how you drive, see DriveKinds
}

local Radio = {}

Radio.MAX_LENGTH = 120
Radio.Default = "tire"
Radio.Off = "off"
Radio.VoiceOn = true -- false = the DJs only write, nobody speaks
Radio.Slot = 150 -- s one track is on before the next
Radio.BreakEvery = 40 -- s between two things a DJ says on their own
Radio.AdEvery = 3 -- every third of them is a commercial
Radio.DriveKinds = { "Drift", "Boost", "Crash", "Fast", "Parked", "Full", "Police" }

Radio.List = {
	{
		Id = "tire", Name = "BURNT TIRE FM", Freq = "88.8", Emoji = "🔥", Host = "DJ Skid", Color = Color3.fromRGB(255, 130, 50),
		Jingle = "RadioTire", Voice = { Id = "5", Pitch = -2, Speed = 1.25 },
		Hello = {
			"Burnt Tire FM! If it does not smoke, it is not a song!",
			"DJ Skid here! Hands on the wheel, ears on me!",
			"You found Burnt Tire FM. The smell is normal.",
		},
		Talk = {
			"I have been drifting since breakfast. It is a very round kitchen.",
			"My doctor says I need more brakes. Breaks. Whatever, I am not stopping.",
			"Fun fact: a car has four tires. Mine had four tires. It was a good car.",
			"Listener question: how do I park? No idea. Next question!",
			"I once took a corner so well that the corner sent me a thank you card.",
			"Today's traffic report: there is traffic, and it is looking at me funny.",
			"They told me I can't host a show from a moving car. I am not hosting, I am steering!",
		},
		Ads = {
			"Tired of old tires? Buy new old tires! Uncle Bob's Tires. Mostly round.",
			"Spray-On Smoke! Look fast while standing in line for noodles.",
			"Need a steering wheel? Used by one careful owner and one goat. Call now!",
		},
		News = {
			"HOLD ON TO YOUR HUBCAPS! {n}!",
			"News at full speed! {n}! Back to the smoke!",
			"I almost hit a duck when I read this. {n}!",
		},
		Drive = {
			Drift = { "SIDEWAYS! That is how you say hello in my language!", "Oh, that drift! My tires are crying happy tears!" },
			Boost = { "Whatever that button does, press it again!", "WOOOO! My hat is on another island now!" },
			Crash = { "That was not a crash. That was a very short parking!", "Ouch! Rub some smoke on it!" },
			Fast = { "Faster! The song is not even done and we are already home!", "At this speed the radio should be behind us!" },
			Parked = { "Why are we standing? Is the road broken?", "I can hear birds. I hate it. Drive!" },
			Full = { "The trunk is full! Drift it home, carefully. Kidding. Drift it home!" },
			Police = { "The donut police are behind you! Turn me up and do not stop!" },
		},
	},
	{
		Id = "granny", Name = "GRANNY FM", Freq = "60.1", Emoji = "🧶", Host = "Grandma Gertrude", Color = Color3.fromRGB(255, 150, 200),
		Jingle = "RadioGranny", Voice = { Id = "2", Pitch = 2, Speed = 0.85 },
		Hello = {
			"Oh, a listener! Sit down, sweetie. You are already sitting? Good.",
			"Granny FM, hello? Is this thing on? Harold, is it on?",
			"Welcome to Granny FM. Wear a scarf.",
		},
		Talk = {
			"This next lullaby is by a nice young man who shouts a lot.",
			"I knitted a sweater for my car. It is much happier now.",
			"In my day we had no crates. We had a potato, and we unboxed it slowly.",
			"My grandson says I have aura. I put cream on it.",
			"I looked for my glasses for two hours. I was live the whole time.",
			"The bass makes my tea dance. I think it is lovely.",
			"Today's recipe: soup. Take water. Add soup.",
		},
		Ads = {
			"Harold's Slippers! Now with a left one AND a right one.",
			"Itchy Sweaters by Gertrude. You will never forget you are wearing it.",
			"Do you need cookies? Yes, you do. Come over. Bring a bag.",
		},
		News = {
			"My neighbor told me something. {n}. I am baking a cake for that.",
			"Sweetie, listen. {n}. And did they wear a scarf? No!",
			"I read it in the paper, with my big glasses. {n}. How nice.",
		},
		Drive = {
			Drift = { "Sweetie, the car is going sideways. Is it hungry?", "Ooh, that tickles my knitting!" },
			Boost = { "Slow down, dear, my dentures are still at the crossroads!", "Oh my. That woke up Harold." },
			Crash = { "Did we arrive, dear?", "That lamp was old anyway. Say sorry and eat something." },
			Fast = { "In my day we were this fast too. Downhill. In a bathtub.", "Not so fast, the soup is on the back seat!" },
			Parked = { "Ah, a little nap. Good idea, sweetie.", "Are we there? I packed forty sandwiches." },
			Full = { "The trunk is full of boxes. You are just like Harold. Take them home, dear." },
			Police = { "The police! Wave at them, sweetie. It is polite." },
		},
	},
	{
		Id = "hamster", Name = "HAMSTER FM", Freq = "199.9", Emoji = "🐹", Host = "Captain Cheeks", Color = Color3.fromRGB(255, 215, 60),
		Jingle = "RadioHamster", Voice = { Id = "6", Pitch = 11, Speed = 1.5 },
		Hello = {
			"Hi! Hello! Hamster FM! Nice ears! Let's go!",
			"You are tuned to Hamster FM! All songs are twice as fast, so you get twice as many!",
			"Captain Cheeks on the air! I have not slept since the wheel was invented!",
		},
		Talk = {
			"I ran nine miles today and I am still in the studio!",
			"There are forty seeds in my cheeks and I will still read the weather! Mmmf mmf sunny!",
			"Who put a clock in here? It ticks! It ticks! It ticks!",
			"My roommate is a guinea pig. He calls himself a producer.",
			"I had one coffee bean and now I can see tomorrow!",
			"This radio is powered by my wheel, so if I stop, you will hear noth...",
			"Big idea: a small wheel inside a big wheel. I need to lie down. No I don't!",
		},
		Ads = {
			"Seeds! Seeds! Seeds! Seeds! This was an ad for seeds.",
			"Wheel-O-Matic! It goes round! Then what? Round again!",
			"Tiny Helmets for tiny heads! Buy two, wear three!",
		},
		News = {
			"News-news-news! {n}! I dropped a seed!",
			"I ran here to tell you! {n}! Now I run back!",
			"{n}! Wow! I would say it twice but I am already gone!",
		},
		Drive = {
			Drift = { "Round! Round! I know this one! This is my whole life!", "Wheeeeee, a wheel with doors!" },
			Boost = { "Is this what coffee feels like from outside?", "Zoom zoom zoom zoom zoom!" },
			Crash = { "Bonk! I do that with the glass every day!", "The world has a wall! I knew it!" },
			Fast = { "Finally somebody drives at normal speed!", "So fast! My cheeks are behind my ears!" },
			Parked = { "We stopped! Why did we stop! My legs are still going!", "Still standing? I have run to the fridge and back twice!" },
			Full = { "Your trunk is as full as my cheeks! Go hide it at home!" },
			Police = { "Run! Run! I am running too! I don't know why!" },
		},
	},
	{
		Id = "snail", Name = "SNAIL FM", Freq = "0.3", Emoji = "🐌", Host = "Sir Slimeington", Color = Color3.fromRGB(120, 220, 130),
		Jingle = "RadioSnail", Voice = { Id = "7", Pitch = -7, Speed = 0.6 },
		Hello = {
			"Welcome... to Snail FM. We started this sentence yesterday.",
			"Snail FM. Slow music for people with a house on their back.",
			"Good morning. Or evening. I left home in spring.",
		},
		Talk = {
			"And now the morning show. From Tuesday.",
			"I raced a turtle once. We are both still very excited about the start.",
			"Breaking news. The dinosaurs do not look well.",
			"Traffic report. A leaf has moved. Expect delays.",
			"I ordered a pizza. It will be here before I reach the door.",
			"My hobby is looking at a wall. I am on part two.",
			"Somebody called me slow. I will think of an answer next week.",
		},
		Ads = {
			"Lettuce. It is green. It does not run away. Lettuce.",
			"Rent a shell. Small, damp, no neighbors.",
			"Slow Food delivery. Order now, eat at your wedding.",
		},
		News = {
			"This just in. {n}. I will be surprised tomorrow.",
			"A fast friend told me. {n}. Please do not rush me.",
			"{n}. Let us all sit down for a moment. Or an hour.",
		},
		Drive = {
			Drift = { "You are leaving a trail. I respect that.", "Sideways. I tried it in March. I am almost done." },
			Boost = { "No. No no no. Too much wind for my eyes.", "Oh dear. My house fell off." },
			Crash = { "You see. This never happens at my speed.", "A sudden stop. How relaxing." },
			Fast = { "I feel sick, and I am in a studio.", "Please. The scenery has feelings." },
			Parked = { "Now this is what I call driving.", "Perfect speed. Do not change a thing." },
			Full = { "A full trunk. I carry a full house, so who is counting. Go home." },
			Police = { "Somebody is chasing you. I was chased once. By a lettuce." },
		},
	},
	{
		Id = "tinfoil", Name = "TINFOIL FM", Freq = "404", Emoji = "👁️", Host = "Definitely Not Gary", Color = Color3.fromRGB(150, 120, 255),
		Jingle = "RadioTinfoil", Voice = { Id = "3", Pitch = -4, Speed = 0.95 },
		Hello = {
			"You found us. Nobody finds us. Act normal.",
			"Tinfoil FM. This is not Gary. There is no Gary here.",
			"Shh. This frequency does not exist. Neither does my mom's basement.",
		},
		Talk = {
			"Have you ever seen a duck and the moon in the same room? Exactly.",
			"The clouds are just sheep with better jobs.",
			"Why are crates square? What do the circles know?",
			"I counted the trees today. One is new. It waved.",
			"The Ferris wheel goes round and nobody asks where it wants to go.",
			"My toaster listens to me. Finally somebody does.",
			"Every map has an edge. Every edge has a guy fishing. Think about it.",
		},
		Ads = {
			"Tinfoil Hats! Stops waves, rain and conversations.",
			"Invisible Paint! We sent you some already. You are welcome.",
			"Are you being watched? Now you can be! Eyes For Walls, two for one.",
		},
		News = {
			"They do not want you to know this. {n}. Or do they?",
			"{n}. Coincidence? I drew a map with red string. It is a cat.",
			"My source is a pigeon. The pigeon says: {n}.",
		},
		Drive = {
			Drift = { "Yes! Drive in circles! The satellites get dizzy!", "Good. Nobody can follow a sideways car." },
			Boost = { "Too fast for their cameras. Smart.", "Where did you get that button? Who gave it to you?" },
			Crash = { "That wall was not there yesterday. I have photos.", "They moved it closer. They always do." },
			Fast = { "At this speed we should see the back of our own heads.", "Good. The ducks can't fly this fast." },
			Parked = { "Do not stop here. That bush has been a bush for too long.", "Engine off? Now they can hear us. Sing something." },
			Full = { "A full trunk of boxes. Do not open them. Open them. I am so curious." },
			Police = { "It is not a police car. Police cars have round wheels. Drive!" },
		},
	},
	{
		Id = "ads", Name = "100% ADS FM", Freq = "99.99", Emoji = "🤑", Host = "Chip Discount", Color = Color3.fromRGB(80, 210, 255),
		Jingle = "RadioAds", Voice = { Id = "11", Pitch = 1, Speed = 1.3 },
		Hello = {
			"100% Ads FM! We play music only when we run out of breath!",
			"Welcome back to the ads! Did you miss us? Call now!",
			"Chip Discount here! You just saved zero dollars!",
		},
		Talk = {
			"We interrupt this song for something more important: another ad!",
			"Coming up: ads! Later tonight: the best of ads!",
			"This silence was sponsored by Silence. Silence! It is quiet!",
			"Our listeners love music, says a listener who is not here anymore.",
			"You are caller number nine! Nobody called! You still win a pen!",
			"The next song is only half a song. The other half is in the premium trunk!",
		},
		Ads = {
			"The Chair! You sit, it holds! The Chair!",
			"Water, now without fire! Order in the next four seconds!",
			"Left Socks! Only left! Why? We lost the other truck!",
			"Air in a bag! The bag is free, the air is extra!",
			"Do you have a door? Get a second door! Double Door, for people who leave twice!",
			"Banana Phone! It does not ring, it does not call, it is a banana!",
			"Umbrella with a hole, so you can see the weather! Half price, half umbrella!",
			"Tired? Try Bed! Now available in lying down!",
		},
		News = {
			"{n}! This news was brought to you by Spoons! Spoons, a bowl on a stick!",
			"{n}! You want that too? Too bad, buy a chair!",
			"News break! {n}! Side effects may include clapping!",
		},
		Drive = {
			Drift = { "This drift is sponsored by Tires! Tires, they were round!", "Sideways? We sell windows for that!" },
			Boost = { "Speed! Now 20 percent faster! Terms fly out of the window!", "Hold on to your wallet! No, really, it fell out!" },
			Crash = { "Bumpers! You had one, you want one! Call now!", "Do you like walls? We sell walls!" },
			Fast = { "Too fast to read the small print! Our favorite customer!", "You passed eleven billboards! Please go back!" },
			Parked = { "Standing still? Perfect! Here come forty ads!", "Parking! Free for the first nothing minutes!" },
			Full = { "Full trunk! You need a second trunk! Trunk for your trunk!" },
			Police = { "Being chased? Try Running Shoes for cars! Four pieces in a box!" },
		},
	},
} :: { Station }

-- What happened on the server, as part of a sentence (kinds of NewsService.Report). Only kinds that name the one who
-- did something, never somebody who lost something. A kind without a line here is not radio news.
Radio.Facts = {
	secret = "{p} found {i}, and that one is a Secret",
	drop = "{p} opened a crate and out came {i}",
	rebirth = "{p} blew everything up and started again, rebirth number {n}",
	steal = "{i} moved to the base of {p}, very quietly",
	crown = "{p} has a crown and runs in circles",
	tower = "{p} climbed to floor {n} of the Fame Tower",
	fish = "{p} went fishing and pulled {i} out of a cloud",
	concert = "{i} played a concert on the hub",
	flex = "{p} bought something shiny for the front yard",
	moon = "the moon has the face of {p} tonight",
	fusion = "{p} put two influencers in a machine and got {i}",
	boss = "the giant crab is beaten and {p} was the best",
	race = "{p} has a new record on {t}",
	police = "{p} ran away from the donut police",
	firework = "{p} launched a {i}",
	room = "{p} found a hidden room",
} :: { [string]: string }

----------------------------------------------------------------------
-- Stations
----------------------------------------------------------------------
local byId: { [string]: Station } = {}
local place: { [string]: number } = {}
for i, s in Radio.List do
	byId[s.Id] = s
	place[s.Id] = i
end

-- nil = off or unknown
function Radio.Get(id: any): Station?
	return if type(id) == "string" then byId[id] else nil
end

function Radio.Has(id: any): boolean -- something the knob can be set to
	return id == Radio.Off or Radio.Get(id) ~= nil
end

-- one click of the knob: every station, then off, then the first again
function Radio.Next(id: any): string
	local i = if id == Radio.Off then 0 else place[id] or 0
	return if i == #Radio.List then Radio.Off else Radio.List[i + 1].Id
end

----------------------------------------------------------------------
-- The clock (now = workspace:GetServerTimeNow())
----------------------------------------------------------------------
-- stations don't change tracks or talk at the same moment
local function shifted(id: string, now: number): number
	return now + (place[id] or 0) * 17
end

-- number of the track in its list (count long) and how long it has been on
function Radio.TrackAt(id: string, now: number, count: number): (number, number)
	local t = shifted(id, now)
	local slot = math.floor(t / Radio.Slot)
	return (slot + (place[id] or 0)) % math.max(1, count) + 1, t - slot * Radio.Slot
end

function Radio.SlotOf(id: string, now: number): number
	return math.floor(shifted(id, now) / Radio.Slot)
end

-- every line once before any repeats; the same for everybody
local function inTurn(list: { string }, turn: number): string
	return list[turn % #list + 1]
end

-- number of the break, how long ago it began, what the DJ says in it, is it a commercial
function Radio.BreakAt(id: string, now: number): (number, number, string, boolean)
	local s = byId[id]
	local t = shifted(id, now)
	local n = math.floor(t / Radio.BreakEvery)
	local ads = math.floor(n / Radio.AdEvery)
	local ad = n % Radio.AdEvery == Radio.AdEvery - 1
	return n, t - n * Radio.BreakEvery, if ad then inTurn(s.Ads, ads) else inTurn(s.Talk, n - ads), ad
end

----------------------------------------------------------------------
-- Words
----------------------------------------------------------------------
-- a report of NewsService as a fact, nil = not for the radio
function Radio.Fact(kind: string, vars: { [string]: string }): string?
	local line = Radio.Facts[kind]
	if not line then
		return nil
	end
	local whole = true
	local text = string.gsub(line, "{(%a)}", function(k: string): string
		whole = whole and vars[k] ~= nil
		return vars[k] or ""
	end)
	return if whole then text else nil
end

-- the DJ of a station tells a fact
function Radio.News(id: string, fact: string, turn: number): string
	local line = inTurn(byId[id].News, turn)
	local from, to = string.find(line, "{n}", 1, true)
	local before, after = string.sub(line, 1, (from :: number) - 1), string.sub(line, (to :: number) + 1)
	if before == "" or string.find(before, "[%.!%?:] $") then -- the fact begins a sentence
		fact = string.upper(string.sub(fact, 1, 1)) .. string.sub(fact, 2)
	end
	return before .. fact .. after
end

function Radio.DriveLine(id: string, kind: string, turn: number): string
	return inTurn(byId[id].Drive[kind], turn)
end

function Radio.HelloLine(id: string, turn: number): string
	return inTurn(byId[id].Hello, turn)
end

return Radio
