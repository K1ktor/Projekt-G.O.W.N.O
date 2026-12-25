--!strict
-- Vacations: the player sends influencers on silly trips. All destinations, texts, numbers and rules;
-- the server part is VacationService, the window is UI/Vacations.
--
-- Save: data.Vacation = { Trips = { [influencer uid] = Trip }, Souvenirs = { [souvenirId] = count }, Count = finished trips,
--       Sets = { [destId] = true } (crate for all three souvenirs already given) }
-- THE RULE: the influencer never leaves data.Influencers. A trip is only a note next to them, and "away" is nothing but
-- the clock: IsAway = there is a trip and its Back is still in the future. So nobody can get lost: whatever happens
-- (leaving, a crash, a rebirth, a full base), at Back they are home. The trip stays in the save until it is unpacked.
-- While away they don't stand in the base, earn nothing and can't be stolen, sold, traded, fused or traded up:
-- InfluencerService.GetPlaced / RemoveInfluencer / TakeCopies ask IsAway. New code that takes an influencer from their
-- owner goes through those; a list to pick from uses Vacations.Home(snapshot).
--
-- Rules for texts: English, kid-friendly, no brands, no real people, plain letters. Card = at most CARD characters.
-- Ids are saved: never rename or reuse one.
local Vacations = {}

Vacations.Enabled = true

export type Souvenir = { Id: string, Name: string, Emoji: string, Weight: number }
export type Prop = { string | number } -- emoji, x, y (0-1 on the picture), size (part of its height)
export type Dest = {
	Id: string,
	Name: string,
	Emoji: string,
	Minutes: number,
	Trips: number, -- finished trips needed before it is on offer
	Crate: string, -- for all three souvenirs, once
	Sky: { string }, -- hex, top and bottom
	Ground: string,
	Scene: { Prop },
	Cards: { string },
	Souvenirs: { Souvenir },
}
export type Trip = { Dest: string, Id: string, Mutation: string, Start: number, Back: number, Seed: number, Home: boolean? }

Vacations.CARD = 92
Vacations.CashShare = 0.25 -- pocket money: this part of what the influencer would have earned...
Vacations.CashCapShare = 0.05 -- ...but never more than the whole base makes in 5% of the trip
Vacations.CashCapSeconds = 900
Vacations.CashMin = 25
Vacations.NewFame = 40 -- Fame for a souvenir seen for the first time
Vacations.OldFame = 10
Vacations.HelpNew = 0.5 -- a souvenir you already have turns into a missing one of the same place this often
Vacations.Spots = { 0, 3, 10 } -- finished trips needed for the 1st, 2nd and 3rd suitcase

local COMMON, RARE, EPIC = 50, 35, 15

Vacations.List = {
	{ Id = "couch", Name = "Couch Island", Emoji = "🛋️", Minutes = 5, Trips = 0, Crate = "silver",
		Sky = { "ffd9a0", "ff9e7a" }, Ground = "a5603c",
		Scene = { { "🛋️", 0.5, 0.62, 0.5 }, { "🌴", 0.14, 0.5, 0.5 }, { "🍿", 0.84, 0.76, 0.24 }, { "🦀", 0.3, 0.86, 0.16 } },
		Cards = {
			"Day 1. The island is soft. I found a snack from 2019. It found me too.",
			"The locals are called Cushions. They are very quiet and very squishy.",
			"I explored the dark gap in the middle. I lost a shoe and most of my courage.",
			"A cat is the king here. I pay taxes in head scratches.",
			"The remote is out of reach. I live with this channel now. It is all about cheese.",
		},
		Souvenirs = {
			{ Id = "couch_coin", Name = "Sticky Coin", Emoji = "🪙", Weight = COMMON },
			{ Id = "couch_chip", Name = "Ancient Chip", Emoji = "🥔", Weight = RARE },
			{ Id = "couch_remote", Name = "The Lost Remote", Emoji = "📺", Weight = EPIC },
		} },
	{ Id = "fridge", Name = "Back of the Fridge", Emoji = "🧊", Minutes = 10, Trips = 0, Crate = "silver",
		Sky = { "d8f6ff", "8fd0f0" }, Ground = "e9f7ff",
		Scene = { { "🧀", 0.2, 0.66, 0.4 }, { "🥒", 0.5, 0.68, 0.36 }, { "🐧", 0.8, 0.68, 0.36 }, { "❄️", 0.36, 0.2, 0.16 }, { "❄️", 0.68, 0.14, 0.12 } },
		Cards = {
			"The light goes off when you close the door. I checked. From the inside.",
			"A yogurt said hello. Yogurts should not say hello.",
			"I climbed Mount Leftovers. The view is mostly beans.",
			"The pickles are having a pool party. I was not invited. I went anyway.",
			"It is cold and it smells like Tuesday. Five stars.",
		},
		Souvenirs = {
			{ Id = "fridge_pea", Name = "Lonely Pea", Emoji = "🟢", Weight = COMMON },
			{ Id = "fridge_magnet", Name = "Magnet of a Magnet", Emoji = "🧲", Weight = RARE },
			{ Id = "fridge_cheese", Name = "Cheese With a Beard", Emoji = "🧀", Weight = EPIC },
		} },
	{ Id = "soup", Name = "Lake Soup", Emoji = "🍜", Minutes = 20, Trips = 1, Crate = "gold",
		Sky = { "ffe9b0", "ffc067" }, Ground = "e07b2c",
		Scene = { { "🍜", 0.5, 0.64, 0.5 }, { "🥕", 0.16, 0.7, 0.3 }, { "🦆", 0.8, 0.7, 0.3 }, { "☁️", 0.26, 0.2, 0.24 }, { "☁️", 0.72, 0.16, 0.2 } },
		Cards = {
			"The water is warm and has noodles. Nobody here thinks that is strange.",
			"I rented a carrot. It floats better than the boat.",
			"No swimming after lunch, says the sign. But the lake IS lunch.",
			"The lifeguard has a spoon. A very big spoon. I behave.",
			"High tide today. Somebody added more potatoes.",
		},
		Souvenirs = {
			{ Id = "soup_spoon", Name = "Lifeguard Spoon", Emoji = "🥄", Weight = COMMON },
			{ Id = "soup_noodle", Name = "Very Long Noodle", Emoji = "🍝", Weight = RARE },
			{ Id = "soup_duck", Name = "Duck in a Bowl", Emoji = "🦆", Weight = EPIC },
		} },
	{ Id = "elevator", Name = "Floor Minus Seven", Emoji = "🛗", Minutes = 30, Trips = 2, Crate = "gold",
		Sky = { "5a4a78", "2e2546" }, Ground = "8a7a4a",
		Scene = { { "🛗", 0.5, 0.56, 0.56 }, { "🪴", 0.18, 0.7, 0.34 }, { "🕯️", 0.82, 0.68, 0.3 }, { "🦇", 0.28, 0.2, 0.18 } },
		Cards = {
			"The elevator music down here has been playing since 1974. I know the words now.",
			"Everybody faces the wall. It is polite. I made four friends, I think.",
			"I pressed all the buttons. The elevator sighed. Out loud.",
			"There is a plant and a chair. We take turns being the plant.",
			"Someone got out at Floor Maybe. We all waved.",
		},
		Souvenirs = {
			{ Id = "elevator_button", Name = "Button That Does Nothing", Emoji = "🔘", Weight = COMMON },
			{ Id = "elevator_plant", Name = "Plant Named Greg", Emoji = "🪴", Weight = RARE },
			{ Id = "elevator_ding", Name = "A Ding in a Jar", Emoji = "🛎️", Weight = EPIC },
		} },
	{ Id = "sock", Name = "The Sock Dimension", Emoji = "🧦", Minutes = 60, Trips = 4, Crate = "neon",
		Sky = { "c79bff", "ff9ad5" }, Ground = "6b4bb8",
		Scene = { { "🧦", 0.22, 0.6, 0.44 }, { "🧦", 0.78, 0.6, 0.44 }, { "🌀", 0.5, 0.42, 0.5 }, { "🧺", 0.5, 0.84, 0.24 } },
		Cards = {
			"So THIS is where they go. All of them. They have a mayor.",
			"I met my left sock from third grade. It has a family now. We cried.",
			"Pairs are forbidden here. Two socks kissed and there was a trial.",
			"The dryer opens once a day. That is how they get new citizens.",
			"I stepped in something wet with my socks on. They call it the ocean.",
		},
		Souvenirs = {
			{ Id = "sock_left", Name = "Left Sock", Emoji = "🧦", Weight = COMMON },
			{ Id = "sock_lint", Name = "Ball of Royal Lint", Emoji = "🧶", Weight = RARE },
			{ Id = "sock_mayor", Name = "Portrait of the Mayor", Emoji = "🖼️", Weight = EPIC },
		} },
	{ Id = "pigeon", Name = "Pigeon City", Emoji = "🐦", Minutes = 90, Trips = 6, Crate = "neon",
		Sky = { "9fc7e8", "dfe8ee" }, Ground = "7b8290",
		Scene = { { "🏢", 0.2, 0.52, 0.5 }, { "🏢", 0.8, 0.5, 0.54 }, { "🐦", 0.42, 0.74, 0.3 }, { "🐦", 0.62, 0.8, 0.22 }, { "🥖", 0.5, 0.36, 0.22 } },
		Cards = {
			"The pigeons feed ME bread here. I sit on a bench. It is nice.",
			"Everyone walks in the middle of the road and nobody says sorry.",
			"I was in a business meeting. We looked at a crumb for one hour.",
			"There is a statue of a person. The pigeons do to it what you think.",
			"They want me to run for president. My slogan is Coo.",
		},
		Souvenirs = {
			{ Id = "pigeon_crumb", Name = "Important Crumb", Emoji = "🍞", Weight = COMMON },
			{ Id = "pigeon_tie", Name = "Tiny Business Tie", Emoji = "👔", Weight = RARE },
			{ Id = "pigeon_deed", Name = "Your Own Bench", Emoji = "🪑", Weight = EPIC },
		} },
	{ Id = "upside", Name = "Hotel Upside Down", Emoji = "🙃", Minutes = 120, Trips = 8, Crate = "brainrot",
		Sky = { "78c97a", "bdeecb" }, Ground = "9bd8ff",
		Scene = { { "🏨", 0.5, 0.5, 0.56 }, { "🙃", 0.16, 0.3, 0.3 }, { "🪑", 0.84, 0.24, 0.26 }, { "🐠", 0.8, 0.74, 0.22 } },
		Cards = {
			"My bed is on the ceiling. So is my breakfast. So am I, since Monday.",
			"The pool is above us. Nobody pull the plug, please.",
			"I took a shower. It went in my nose. All of it.",
			"To go up you go down. The stairs are very smug about it.",
			"I tipped the waiter. He fell. Up. We are still waiting.",
		},
		Souvenirs = {
			{ Id = "upside_soap", Name = "Soap From Below", Emoji = "🧼", Weight = COMMON },
			{ Id = "upside_key", Name = "Key to Room 9 or 6", Emoji = "🗝️", Weight = RARE },
			{ Id = "upside_globe", Name = "Snow Globe, It Falls Up", Emoji = "🔮", Weight = EPIC },
		} },
	{ Id = "rectangle", Name = "Bermuda Rectangle", Emoji = "🟦", Minutes = 180, Trips = 11, Crate = "brainrot",
		Sky = { "2f6fb0", "69c3e8" }, Ground = "1d5c9e",
		Scene = { { "⛵", 0.3, 0.6, 0.36 }, { "🟦", 0.66, 0.4, 0.3 }, { "🐙", 0.76, 0.76, 0.34 }, { "🛶", 0.18, 0.84, 0.2 } },
		Cards = {
			"The Triangle was fully booked. This one has one more corner. More mystery!",
			"My compass points at me. I have never felt so important.",
			"We vanished at 3 PM. We were back at 3:05. Nobody noticed.",
			"An octopus runs the lost and found. Eight arms. Zero of my bags.",
			"I found the lost ships. They are not lost. They just want some peace.",
		},
		Souvenirs = {
			{ Id = "rectangle_map", Name = "Map of Nothing", Emoji = "🗺️", Weight = COMMON },
			{ Id = "rectangle_compass", Name = "Compass That Likes You", Emoji = "🧭", Weight = RARE },
			{ Id = "rectangle_corner", Name = "The Fourth Corner", Emoji = "📐", Weight = EPIC },
		} },
	{ Id = "volcano", Name = "Volcano Spa", Emoji = "🌋", Minutes = 240, Trips = 14, Crate = "bedrock",
		Sky = { "5b1f3c", "ff7a3c" }, Ground = "3c2230",
		Scene = { { "🌋", 0.5, 0.52, 0.64 }, { "🛁", 0.18, 0.78, 0.3 }, { "🧖", 0.82, 0.76, 0.32 }, { "🥒", 0.34, 0.88, 0.14 } },
		Cards = {
			"The mud bath is very hot and it goes blub. They say that is normal.",
			"They put cucumbers on my eyes. The cucumbers are cooked now.",
			"The massage was done by an earthquake. My back has never been better.",
			"I asked for a cold drink. They all laughed. The mountain laughed too.",
			"I have no eyebrows and no worries.",
		},
		Souvenirs = {
			{ Id = "volcano_rock", Name = "Rock With Feelings", Emoji = "🪨", Weight = COMMON },
			{ Id = "volcano_robe", Name = "Slightly Burnt Robe", Emoji = "🥋", Weight = RARE },
			{ Id = "volcano_brows", Name = "Spare Eyebrows", Emoji = "🤨", Weight = EPIC },
		} },
	{ Id = "grandma", Name = "Grandma's House", Emoji = "👵", Minutes = 360, Trips = 17, Crate = "bedrock",
		Sky = { "ffd6e0", "ffeccf" }, Ground = "a9d18e",
		Scene = { { "🏡", 0.5, 0.52, 0.56 }, { "👵", 0.2, 0.7, 0.36 }, { "🥧", 0.8, 0.76, 0.28 }, { "🐈", 0.64, 0.86, 0.18 } },
		Cards = {
			"I said I was not hungry. That was my first mistake.",
			"Fourth dinner. There is a rumor about a fifth.",
			"She showed my baby photos to the mailman. The mailman stayed for dinner.",
			"I can not find the exit. Every door leads to the kitchen.",
			"She thinks I am too thin. My belt disagrees. My belt broke.",
		},
		Souvenirs = {
			{ Id = "grandma_jar", Name = "Jar of Something", Emoji = "🫙", Weight = COMMON },
			{ Id = "grandma_sweater", Name = "Sweater, Three Sleeves", Emoji = "🧥", Weight = RARE },
			{ Id = "grandma_recipe", Name = "The Secret Recipe", Emoji = "📜", Weight = EPIC },
		} },
	{ Id = "tuesday", Name = "Next Tuesday", Emoji = "📅", Minutes = 480, Trips = 20, Crate = "diamond",
		Sky = { "1f2a5c", "7a5cff" }, Ground = "39306e",
		Scene = { { "🕰️", 0.5, 0.5, 0.56 }, { "📅", 0.18, 0.66, 0.34 }, { "🌀", 0.82, 0.34, 0.3 }, { "🦖", 0.8, 0.8, 0.26 } },
		Cards = {
			"I am in next Tuesday. You will spill your juice. I saw it. Sorry.",
			"I met myself. I owe me five dollars. I will not pay.",
			"The future is the same but everyone has better shoes.",
			"I took a wrong turn at Thursday. There were dinosaurs. They say hi.",
			"This card was mailed tomorrow, so please act surprised.",
		},
		Souvenirs = {
			{ Id = "tuesday_paper", Name = "Newspaper From Tuesday", Emoji = "🗞️", Weight = COMMON },
			{ Id = "tuesday_sandwich", Name = "Sandwich You Will Make", Emoji = "🥪", Weight = RARE },
			{ Id = "tuesday_you", Name = "Selfie With Future You", Emoji = "🤳", Weight = EPIC },
		} },
	{ Id = "giftshop", Name = "Gift Shop at World's End", Emoji = "🛸", Minutes = 720, Trips = 25, Crate = "diamond",
		Sky = { "0d0b26", "3b1f66" }, Ground = "4a4f8a",
		Scene = { { "🏪", 0.5, 0.58, 0.5 }, { "🛸", 0.2, 0.28, 0.34 }, { "🪐", 0.8, 0.26, 0.34 }, { "👽", 0.82, 0.76, 0.28 } },
		Cards = {
			"The world just stops here. There is a fence and a gift shop.",
			"I looked over the edge. A turtle looked back. It winked.",
			"The tour guide said mind the gap. The gap is infinity.",
			"The parking is ten dollars per eternity. I got a discount.",
			"I dropped a coin off the edge. Tell me if it lands on you.",
		},
		Souvenirs = {
			{ Id = "giftshop_mug", Name = "I Fell Off The World Mug", Emoji = "☕", Weight = COMMON },
			{ Id = "giftshop_star", Name = "Star, Half Price", Emoji = "🌠", Weight = RARE },
			{ Id = "giftshop_turtle", Name = "Baby World Turtle", Emoji = "🐢", Weight = EPIC },
		} },
} :: { Dest }

Vacations.ById = {} :: { [string]: Dest }
Vacations.Souvenirs = {} :: { [string]: Souvenir }
Vacations.TotalSouvenirs = 0
for _, d in Vacations.List do
	Vacations.ById[d.Id] = d
	for _, item in d.Souvenirs do
		Vacations.Souvenirs[item.Id] = item
		Vacations.TotalSouvenirs += 1
	end
end

function Vacations.Seconds(d: Dest): number
	return d.Minutes * 60
end

-- "5 min", "1.5 h"
function Vacations.Length(d: Dest): string
	return if d.Minutes < 60 then d.Minutes .. " min" else `{d.Minutes / 60} h`
end

local function savedTrips(data: any): { [string]: any }
	local v = type(data) == "table" and data.Vacation
	return if type(v) == "table" and type(v.Trips) == "table" then v.Trips else {}
end

-- data = save or snapshot, now = os.time() / server time
function Vacations.TripOf(data: any, uid: any): Trip?
	return if uid ~= nil then savedTrips(data)[uid] else nil
end

function Vacations.IsAway(data: any, uid: any, now: number): boolean
	local trip = Vacations.TripOf(data, uid)
	return trip ~= nil and now < trip.Back
end

-- the influencers that are at home, for every list to pick from
function Vacations.Home(data: any, now: number): { [string]: any }
	local all = type(data) == "table" and data.Influencers
	if type(all) ~= "table" then
		return {}
	elseif next(savedTrips(data)) == nil then
		return all
	end
	local out = {}
	for uid, rec in all do
		if not Vacations.IsAway(data, uid, now) then
			out[uid] = rec
		end
	end
	return out
end

function Vacations.Count(data: any): number
	local v = type(data) == "table" and data.Vacation
	return if type(v) == "table" then tonumber(v.Count) or 0 else 0
end

function Vacations.SpotCount(data: any): number
	local n = 0
	for _, need in Vacations.Spots do
		n += if Vacations.Count(data) >= need then 1 else 0
	end
	return n
end

-- Moments after `from` and before `to` at which somebody came home: income between two of them is constant (offline cash)
function Vacations.Returns(data: any, from: number, to: number): { number }
	local out = {}
	for _, trip in savedTrips(data) do
		if trip.Back > from and trip.Back < to then
			table.insert(out, trip.Back)
		end
	end
	table.sort(out)
	return out
end

-- The postcards of a trip in order: { Text, At }. Picked by the trip's seed, so nothing about them is saved.
function Vacations.Cards(trip: Trip): { { Text: string, At: number } }
	local d = Vacations.ById[trip.Dest]
	if not d then
		return {}
	end
	local n = if d.Minutes < 30 then 2 elseif d.Minutes < 240 then 3 else 4
	local left = table.clone(d.Cards)
	local seed = trip.Seed
	local out = {}
	for i = 1, n do
		seed = (seed * 16807 + 11) % 2147483647
		table.insert(out, {
			Text = table.remove(left, seed % #left + 1) :: string,
			At = trip.Start + (trip.Back - trip.Start) * (if i == 1 then 0.12 else (i - 1) / (n - 1) * 0.9),
		})
	end
	return out
end

-- how many of them have arrived
function Vacations.Arrived(trip: Trip, now: number): number
	local n = 0
	for _, card in Vacations.Cards(trip) do
		n += if card.At <= now then 1 else 0
	end
	return n
end

-- own = income/s of the influencer, base = income/s of the player
function Vacations.Cash(d: Dest, own: number, base: number): number
	local seconds = Vacations.Seconds(d)
	local cap = base * math.min(seconds * Vacations.CashCapShare, Vacations.CashCapSeconds)
	return math.floor(math.max(Vacations.CashMin, math.min(own * seconds * Vacations.CashShare, cap)))
end

-- roll, help = random numbers 0-1, pick = 0-1 for the missing one
function Vacations.Draw(d: Dest, owned: { [string]: number }, roll: number, help: number, pick: number): string
	local total = 0
	for _, item in d.Souvenirs do
		total += item.Weight
	end
	local at, got = roll * total, d.Souvenirs[#d.Souvenirs].Id
	for _, item in d.Souvenirs do
		at -= item.Weight
		if at < 0 then
			got = item.Id
			break
		end
	end
	if owned[got] and help < Vacations.HelpNew then
		local missing = {}
		for _, item in d.Souvenirs do
			if not owned[item.Id] then
				table.insert(missing, item.Id)
			end
		end
		if #missing > 0 then
			got = missing[math.min(#missing, math.floor(pick * #missing) + 1)]
		end
	end
	return got
end

function Vacations.HasSet(d: Dest, owned: { [string]: number }): boolean
	for _, item in d.Souvenirs do
		if not owned[item.Id] then
			return false
		end
	end
	return true
end

local function whole(n: any): number?
	return if type(n) == "number" and n == n and n >= 0 and n < math.huge then math.floor(n) else nil
end

-- Repairs what a save says. A trip can never be longer than its destination, counted from now, so a broken clock or an
-- edited number can't keep anybody away; a trip to a place that no longer exists is dropped, so they are simply home.
function Vacations.Clean(raw: any, now: number): any
	local v: any = if type(raw) == "table" then raw else {}
	local out = { Trips = {} :: { [string]: Trip }, Souvenirs = {} :: { [string]: number }, Count = whole(v.Count) or 0, Sets = {} :: { [string]: boolean } }
	for uid, t in if type(v.Trips) == "table" then v.Trips else {} do
		local d = type(t) == "table" and Vacations.ById[t.Dest]
		local start, back = d and whole(t.Start), d and whole(t.Back)
		if type(uid) == "string" and d and start and back then
			back = math.min(back, now + Vacations.Seconds(d))
			out.Trips[uid] = {
				Dest = d.Id,
				Id = tostring(t.Id),
				Mutation = if type(t.Mutation) == "string" then t.Mutation else "Normal",
				Start = math.min(start, back),
				Back = back,
				Seed = whole(t.Seed) or 1,
				Home = if t.Home == true then true else nil,
			}
		end
	end
	for id, n in if type(v.Souvenirs) == "table" then v.Souvenirs else {} do
		local count = whole(n)
		if Vacations.Souvenirs[id] and count and count >= 1 then
			out.Souvenirs[id] = count
		end
	end
	for id in if type(v.Sets) == "table" then v.Sets else {} do
		if Vacations.ById[id] then
			out.Sets[id] = true
		end
	end
	return out
end

return Vacations
