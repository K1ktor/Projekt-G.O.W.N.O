--!strict
-- Sponsors: phone calls from (made-up) brands. All numbers, brands and texts; the server part is SponsorService,
-- the phone is UI/SponsorPhone.
-- A brand calls about one of the influencers standing in the base. The player takes the offer or shouts MORE!:
-- every MORE! raises the offer and may make the brand hang up (then the deal is gone, nothing else is lost).
-- The risk is written on the button. Tuning: src/shared/Sponsors.luau only.
local Sponsors = {}

Sponsors.Enabled = true
Sponsors.FirstAfter = 4 * 60 -- s in the server before the first call
Sponsors.IntervalMin = 4 * 60 -- s between the end of a call and the next one
Sponsors.IntervalMax = 6 * 60
Sponsors.RingSeconds = 25 -- then it stops ringing (no penalty)
Sponsors.TalkSeconds = 60 -- then the brand's last offer is accepted by itself
Sponsors.IncomeSeconds = 30 -- first offer = this many seconds of the player's income x Rarity below
Sponsors.MinOffer = 150

-- first offer by rarity of the influencer they call about
Sponsors.Rarity = {
	Common = 0.8,
	Uncommon = 0.9,
	Rare = 1,
	Epic = 1.15,
	Legendary = 1.3,
	Mythic = 1.5,
	Godly = 1.75,
	Secret = 2,
} :: { [string]: number }

-- Mult = offer at that step against the first one, Risk = chance that asking for this step ends the call.
-- Asking pays off on average up to step 4; step 5 is for the brave.
Sponsors.Steps = {
	{ Mult = 1, Risk = 0 },
	{ Mult = 1.5, Risk = 0.1 },
	{ Mult = 2.3, Risk = 0.2 },
	{ Mult = 3.5, Risk = 0.33 },
	{ Mult = 5.5, Risk = 0.45 },
}

export type Brand = { Name: string, Emoji: string, Color: Color3, Hello: string }
local C = Color3.fromRGB
-- %s in Hello = the influencer
Sponsors.Brands = {
	{ Name = "Burger Blast", Emoji = "🍔", Color = C(255, 140, 40), Hello = "Can %s eat 40 burgers on camera?" },
	{ Name = "Glow Goop", Emoji = "🧴", Color = C(255, 110, 190), Hello = "We need %s to shine like a disco ball!" },
	{ Name = "Sock Rocket", Emoji = "🧦", Color = C(90, 170, 255), Hello = "Our socks are fast. %s should wear them!" },
	{ Name = "Fizzy Fizz", Emoji = "🥤", Color = C(80, 220, 120), Hello = "One burp from %s and we are famous!" },
	{ Name = "Noodle Now", Emoji = "🍜", Color = C(255, 90, 80), Hello = "Will %s slurp our noodles live?" },
	{ Name = "Pet Rockz", Emoji = "🪨", Color = C(150, 150, 170), Hello = "It is a rock. %s will make it cool." },
	{ Name = "Wi-Fi Water", Emoji = "💧", Color = C(60, 210, 255), Hello = "Water with 5 bars! %s must taste it!" },
	{ Name = "Hype Hoodies", Emoji = "🧥", Color = C(170, 100, 255), Hello = "%s in our hoodie. Trust us!" },
	{ Name = "Snooze Beds", Emoji = "🛏", Color = C(110, 120, 230), Hello = "We pay %s to sleep on stream!" },
	{ Name = "Turbo Toothpaste", Emoji = "🪥", Color = C(70, 230, 200), Hello = "%s has the best smile on the internet!" },
} :: { Brand }

-- what the brand says when the player got the raise for this step
Sponsors.Raise = {
	[2] = { "Okay, okay! A bit more!", "Hmm... fine!", "You are good at this." },
	[3] = { "My boss will be mad...", "Ouch! But okay!", "Wow. Okay, deal?" },
	[4] = { "That is our whole budget!", "I am sweating here!", "Please say yes now!" },
	[5] = { "I SOLD MY DESK FOR THIS!", "FINE! TAKE EVERYTHING!", "You win. You totally win." },
} :: { [number]: { string } }
Sponsors.HangUp = { "Too much! Bye!", "Nope! *click*", "We will call somebody else!", "HA! No way. Bye!" }

function Sponsors.Offer(first: number, step: number): number
	local s = Sponsors.Steps[math.clamp(step, 1, #Sponsors.Steps)]
	local raw = math.max(1, first * s.Mult)
	local unit = 10 ^ math.max(0, math.floor(math.log10(raw)) - 1) -- two significant digits
	return math.floor(raw / unit + 0.5) * unit
end

function Sponsors.First(incomePerSecond: number, rarity: string): number
	return math.max(Sponsors.MinOffer, incomePerSecond * Sponsors.IncomeSeconds * (Sponsors.Rarity[rarity] or 1))
end

return Sponsors
