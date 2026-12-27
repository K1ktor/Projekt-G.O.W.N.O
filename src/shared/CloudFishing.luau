-- CloudFishing: what lives in the clouds and the pure rules of catching it (CloudFishingService, UI/CloudFishing,
-- UI/FishingBook, CloudFishingView.client, tests/cloud_fishing_test). Numbers: Config.CloudFishing.
-- Models: Shared/Models/CloudCatchModels (every id here needs one).
-- Ids are saved in data.Fishing.Log: add new ones, never rename or reuse one.
local Config = require(script.Parent.Config)

local C = Config.CloudFishing

local Plan = {}

export type Catch = { Id: string, Name: string, Tier: string, Kg: { number }, Joke: string, Zone: string? }
export type Round = { Center: number, Width: number, Period: number }

----------------------------------------------------------------------
-- Catches
----------------------------------------------------------------------
-- anywhere
Plan.Shared = {
	{ Id = "flipflop", Name = "Left Flip-Flop", Tier = "Junk", Kg = { 0.1, 0.4 }, Joke = "The right one is still up there, looking for it." },
	{ Id = "pizza", Name = "Soggy Pizza Slice", Tier = "Junk", Kg = { 0.1, 0.5 }, Joke = "Delivery is 3 years late." },
	{ Id = "charger", Name = "Tangled Charger", Tier = "Junk", Kg = { 0.1, 0.3 }, Joke = "Wrong plug. Of course." },
	{ Id = "duck", Name = "Runaway Rubber Duck", Tier = "Junk", Kg = { 0.1, 0.6 }, Joke = "It left the bathtub to see the world." },
	{ Id = "boot", Name = "Old Boot", Tier = "Junk", Kg = { 0.8, 2.4 }, Joke = "Every fishing game needs one. It's the law." },
	{ Id = "homework", Name = "Somebody's Homework", Tier = "Junk", Kg = { 0.01, 0.1 }, Joke = "So the dog was innocent." },
	{ Id = "toiletseat", Name = "Lost Toilet Seat", Tier = "Junk", Kg = { 1.5, 3 }, Joke = "Somebody on an airplane is very sad." },
	{ Id = "wallet", Name = "Soggy Wallet", Tier = "Treasure", Kg = { 0.2, 1 }, Joke = "Finders keepers. The cloud said so." },
	{ Id = "crate", Name = "Cloud Crate", Tier = "Crate", Kg = { 20, 60 }, Joke = "Somebody dropped it out of a drone." },
} :: { Catch }

-- one page of the book per island, in the order of the tabs; 2 Common, 1 Rare, 1 Epic, 1 Legendary each
Plan.Pages = {
	{ Zone = "hub", Name = "Creator Island", Catches = {
		{ Id = "fluffin", Name = "Fluffin", Tier = "Common", Kg = { 0.2, 1.2 }, Joke = "Half cloud, half muffin. Please don't butter it." },
		{ Id = "wifish", Name = "Wi-Fish", Tier = "Common", Kg = { 0.4, 2 }, Joke = "Full bars everywhere. Knows your password." },
		{ Id = "sidefish", Name = "Good Side Snapper", Tier = "Rare", Kg = { 1, 4 }, Joke = "Only lets you photograph the left side." },
		{ Id = "hashray", Name = "Hashtag Ray", Tier = "Epic", Kg = { 5, 14 }, Joke = "#blessed #caught #help" },
		{ Id = "cumuluswhale", Name = "Pocket Cumulus Whale", Tier = "Legendary", Kg = { 60, 180 }, Joke = "Small for a whale. Big for your living room." },
	} },
	{ Zone = "desert", Name = "Neon Desert", Catches = {
		{ Id = "cactuna", Name = "Cactuna", Tier = "Common", Kg = { 0.6, 3 }, Joke = "Hugs are not recommended." },
		{ Id = "sandalfish", Name = "Sandalfish", Tier = "Common", Kg = { 0.3, 1.5 }, Joke = "Always has sand in places." },
		{ Id = "mirage", Name = "Mirage Minnow", Tier = "Rare", Kg = { 0.1, 0.9 }, Joke = "Are you sure you caught it?" },
		{ Id = "duneeel", Name = "Neon Dune Eel", Tier = "Epic", Kg = { 4, 12 }, Joke = "Pays its own electricity bill." },
		{ Id = "sunflounder", Name = "Solar Flounder", Tier = "Legendary", Kg = { 15, 45 }, Joke = "Wears sunglasses because of itself." },
	} },
	{ Zone = "boo", Name = "Boo Hollow", Catches = {
		{ Id = "jackpuffer", Name = "Jack-o'-Puffer", Tier = "Common", Kg = { 0.7, 3 }, Joke = "Puffs up every October. And every Tuesday." },
		{ Id = "boofish", Name = "Shy Boofish", Tier = "Common", Kg = { 0, 0.1 }, Joke = "Weighs nothing. Is scared of you." },
		{ Id = "skelefin", Name = "Skelefin", Tier = "Rare", Kg = { 0.4, 1.4 }, Joke = "Lost a lot of weight lately." },
		{ Id = "phantomjelly", Name = "Phantom Jelly", Tier = "Epic", Kg = { 2, 7 }, Joke = "Wobbles through walls." },
		{ Id = "countcarp", Name = "Count Carpula", Tier = "Legendary", Kg = { 12, 36 }, Joke = "He wants to bite your bait." },
	} },
	{ Zone = "jungle", Name = "Dino Jungle", Catches = {
		{ Id = "leafloach", Name = "Leafy Loach", Tier = "Common", Kg = { 0.3, 1.6 }, Joke = "Counts as a salad." },
		{ Id = "noodlevine", Name = "Noodle Vine Eel", Tier = "Common", Kg = { 0.5, 2.5 }, Joke = "Monkeys keep swinging on it." },
		{ Id = "bananacuda", Name = "Bananacuda", Tier = "Rare", Kg = { 1.5, 6 }, Joke = "Peel it before it peels you." },
		{ Id = "tricerasnapper", Name = "Tricerasnapper", Tier = "Epic", Kg = { 9, 24 }, Joke = "Three horns, one brain cell." },
		{ Id = "rexfish", Name = "Tiny Arm Tyrant", Tier = "Legendary", Kg = { 30, 90 }, Joke = "King of the clouds. Can't clap." },
	} },
	{ Zone = "frost", Name = "Frost Peaks", Catches = {
		{ Id = "icecube", Name = "Ice Cube Tetra", Tier = "Common", Kg = { 0.2, 0.8 }, Joke = "Goes great with lemonade." },
		{ Id = "beaniefish", Name = "Beanie Brrbot", Tier = "Common", Kg = { 0.5, 2.2 }, Joke = "Its grandma made the hat." },
		{ Id = "snowpuffer", Name = "Snowball Puffer", Tier = "Rare", Kg = { 1, 5 }, Joke = "Do not throw. Seriously." },
		{ Id = "iciclepike", Name = "Icicle Pike", Tier = "Epic", Kg = { 6, 16 }, Joke = "Hangs from roofs in its free time." },
		{ Id = "aurorakoi", Name = "Aurora Koi", Tier = "Legendary", Kg = { 14, 40 }, Joke = "The northern lights turn off when it sleeps." },
	} },
	{ Zone = "swamp", Name = "Grumble Swamp", Catches = {
		{ Id = "grumpfish", Name = "Grumpfish", Tier = "Common", Kg = { 0.6, 2.8 }, Joke = "Had plans today. You ruined them." },
		{ Id = "mudsniffer", Name = "Mudsniffer", Tier = "Common", Kg = { 0.4, 2 }, Joke = "Smells mud. Smells like mud." },
		{ Id = "bubblenewt", Name = "Bubble Newt", Tier = "Rare", Kg = { 0.3, 1.8 }, Joke = "Burps in perfect circles." },
		{ Id = "shroomjelly", Name = "Mushroom Jelly", Tier = "Epic", Kg = { 3, 9 }, Joke = "A fun guy with no spine." },
		{ Id = "mudcousin", Name = "Mudrick's Cousin", Tier = "Legendary", Kg = { 25, 70 }, Joke = "He says the soup needs more salt." },
	} },
	{ Zone = "candy", Name = "Candy Land", Catches = {
		{ Id = "gummyguppy", Name = "Gummy Guppy", Tier = "Common", Kg = { 0.1, 0.9 }, Joke = "Bounces twice when you drop it." },
		{ Id = "jellybean", Name = "Jellybean Fry", Tier = "Common", Kg = { 0.05, 0.4 }, Joke = "Nobody knows this flavor. It's soap." },
		{ Id = "lolliel", Name = "Lollipop Eel", Tier = "Rare", Kg = { 0.8, 3.5 }, Joke = "How many licks? It asks you to stop." },
		{ Id = "cottonray", Name = "Cotton Candy Ray", Tier = "Epic", Kg = { 0.5, 2 }, Joke = "Melts in the rain. Cries about it. Melts more." },
		{ Id = "chocowhale", Name = "Choco Whale", Tier = "Legendary", Kg = { 70, 200 }, Joke = "Caramel inside. Do not check." },
	} },
	{ Zone = "lava", Name = "Lava Rift", Catches = {
		{ Id = "emberfry", Name = "Ember Fry", Tier = "Common", Kg = { 0.1, 0.8 }, Joke = "Arrives already cooked." },
		{ Id = "toastfish", Name = "Toastfish", Tier = "Common", Kg = { 0.2, 0.7 }, Joke = "Always lands butter side down." },
		{ Id = "cindercarp", Name = "Cinder Carp", Tier = "Rare", Kg = { 2, 8 }, Joke = "Its bath water is lava. It says 'brr'." },
		{ Id = "obsidianangler", Name = "Obsidian Angler", Tier = "Epic", Kg = { 10, 28 }, Joke = "Fishes for fishermen." },
		{ Id = "phoenixfin", Name = "Phoenix Fin", Tier = "Legendary", Kg = { 9, 27 }, Joke = "Rebirths more often than you do." },
	} },
	{ Zone = "underburn", Name = "The Underburn", Catches = {
		{ Id = "chilishrimp", Name = "Chili Shrimp", Tier = "Common", Kg = { 0.1, 0.5 }, Joke = "Spicy level: call your mom." },
		{ Id = "smoldersmelt", Name = "Smolder Smelt", Tier = "Common", Kg = { 0.2, 1 }, Joke = "Winks at everybody." },
		{ Id = "hornedgrouper", Name = "Horned Grouper", Tier = "Rare", Kg = { 3, 10 }, Joke = "Bad to the bone. Good with kids." },
		{ Id = "brimray", Name = "Brimstone Ray", Tier = "Epic", Kg = { 8, 22 }, Joke = "Smells like eggs. Blames the shrimp." },
		{ Id = "underboss", Name = "The Underboss Bass", Tier = "Legendary", Kg = { 35, 95 }, Joke = "He knows a guy. The guy is a crab." },
	} },
	{ Zone = "cloud", Name = "Cloud Kingdom", Catches = {
		{ Id = "featherfin", Name = "Featherfin", Tier = "Common", Kg = { 0.05, 0.4 }, Joke = "Not sure if fish or pillow." },
		{ Id = "haloguppy", Name = "Halo Guppy", Tier = "Common", Kg = { 0.2, 1 }, Joke = "Never did anything wrong. Suspicious." },
		{ Id = "royalpuff", Name = "Royal Puff", Tier = "Rare", Kg = { 1, 4 }, Joke = "Please bow before you reel." },
		{ Id = "thunderray", Name = "Thunder Ray", Tier = "Epic", Kg = { 7, 19 }, Joke = "Also charges phones." },
		{ Id = "goldengold", Name = "Golden Goldfish", Tier = "Legendary", Kg = { 40, 120 }, Joke = "Finally one that is really made of gold." },
	} },
	{ Zone = "moon", Name = "Cheese Moon", Catches = {
		{ Id = "cheddarfish", Name = "Cheddarfish", Tier = "Common", Kg = { 0.3, 1.6 }, Joke = "The holes are for speed." },
		{ Id = "cratercod", Name = "Crater Cod", Tier = "Common", Kg = { 0.1, 0.6 }, Joke = "Six times heavier back home." },
		{ Id = "astronewt", Name = "Astro Newt", Tier = "Rare", Kg = { 0.6, 3 }, Joke = "One small step for a newt." },
		{ Id = "ufojelly", Name = "U.F. Jelly", Tier = "Epic", Kg = { 4, 11 }, Joke = "It wanted to abduct YOU." },
		{ Id = "eclipsemanta", Name = "Eclipse Manta", Tier = "Legendary", Kg = { 25, 75 }, Joke = "Blocks the sun when it's bored." },
	} },
	{ Zone = "vip", Name = "Billionaire Bay", Catches = {
		{ Id = "bowtietetra", Name = "Bow Tie Tetra", Tier = "Common", Kg = { 0.2, 1 }, Joke = "There is a dress code down there." },
		{ Id = "monoclemackerel", Name = "Monocle Mackerel", Tier = "Common", Kg = { 0.5, 2.4 }, Joke = "Indeed." },
		{ Id = "bubblybutler", Name = "Bubbly Butler", Tier = "Rare", Kg = { 1, 4 }, Joke = "Your cloud is served." },
		{ Id = "diamondbetta", Name = "Diamond Betta", Tier = "Epic", Kg = { 3, 9 }, Joke = "You could buy a yacht. It has one." },
		{ Id = "billfish", Name = "Billfish", Tier = "Legendary", Kg = { 10, 30 }, Joke = "Made of 100% real bills." },
	} },
} :: { { Zone: string, Name: string, Catches: { Catch } } }

Plan.ById = {} :: { [string]: Catch }
Plan.PageOf = {} :: { [string]: any } -- zone id -> page; no page = no fishing there (Viral Run)
Plan.Total = 0 -- creatures
for _, c in Plan.Shared do
	Plan.ById[c.Id] = c
end
for _, page in Plan.Pages do
	Plan.PageOf[page.Zone] = page
	for _, c in page.Catches do
		c.Zone = page.Zone
		Plan.ById[c.Id] = c
		Plan.Total += 1
	end
end

-- tiers from worst to best, their colours and what the bar calls them while the fish is still hidden
Plan.TierLook = {
	Junk = { Order = 1, Color = Color3.fromRGB(176, 150, 122), Hint = "SOMETHING LIGHT..." },
	Common = { Order = 2, Color = Color3.fromRGB(110, 220, 130), Hint = "A NIBBLER!" },
	Treasure = { Order = 3, Color = Color3.fromRGB(110, 255, 120), Hint = "IT JINGLES!" },
	Rare = { Order = 3, Color = Color3.fromRGB(80, 165, 255), Hint = "A GOOD ONE!" },
	Crate = { Order = 4, Color = Color3.fromRGB(255, 165, 60), Hint = "IT'S A... BOX?" },
	Epic = { Order = 5, Color = Color3.fromRGB(190, 95, 255), Hint = "A BIG ONE!" },
	Legendary = { Order = 6, Color = Color3.fromRGB(255, 195, 40), Hint = "A MONSTER!!!" },
} :: { [string]: { Order: number, Color: Color3, Hint: string } }

function Plan.Rod(level: any): (any, number)
	local n = math.clamp(math.floor(tonumber(level) or 1), 1, #C.Rods)
	return C.Rods[n], n
end

-- { { Catch, Chance } }: the real chances on this island with this luck. The server rolls from the same list.
function Plan.Odds(zone: string, luck: number): { { Catch: Catch, Chance: number } }
	local page = Plan.PageOf[zone]
	local list, count, sum = {}, {} :: { [string]: number }, 0
	for _, source in { Plan.Shared, if page then page.Catches else {} } do
		for _, c in source do
			table.insert(list, c)
			count[c.Tier] = (count[c.Tier] or 0) + 1
		end
	end
	local out = {}
	for _, c in list do
		local tier = C.Tiers[c.Tier]
		local w = tier.Weight * (1 + (luck - 1) * tier.Luck) / count[c.Tier]
		sum += w
		table.insert(out, { Catch = c, Chance = w })
	end
	for _, e in out do
		e.Chance /= sum
	end
	return out
end

-- r = 0..1
function Plan.Pick(zone: string, luck: number, r: number): Catch
	local odds = Plan.Odds(zone, luck)
	for _, e in odds do
		r -= e.Chance
		if r <= 0 then
			return e.Catch
		end
	end
	return odds[1].Catch
end

-- r = 0..1 -> kg with two decimals; big ones are rare
function Plan.Weigh(catch: Catch, r: number): number
	return math.floor((catch.Kg[1] + (catch.Kg[2] - catch.Kg[1]) * r ^ 2) * 100 + 0.5) / 100
end

-- cash for a catch; a heavy one pays up to 1.3x, a light one 0.8x
function Plan.Pay(catch: Catch, kg: number, zone: string, income: number): number
	local span = math.max(0.01, catch.Kg[2] - catch.Kg[1])
	local size = 0.8 + 0.5 * math.clamp((kg - catch.Kg[1]) / span, 0, 1)
	return math.max(1, math.floor(math.max(income, C.MinPerSecond[zone] or 8) * C.Tiers[catch.Tier].Seconds * size))
end

-- how many creatures of a page are in the log (data.Fishing.Log)
function Plan.Found(log: any, page: any): number
	local n = 0
	for _, c in page.Catches do
		if type(log) == "table" and log[c.Id] then
			n += 1
		end
	end
	return n
end

----------------------------------------------------------------------
-- Reeling in: a marker runs left and right over the bar, tap while it is on the green field
----------------------------------------------------------------------
function Plan.Rounds(tierId: string, rodWidth: number, random: () -> number): { Round }
	local tier = C.Tiers[tierId]
	local out = {}
	for i = 1, tier.Rounds do
		local width = tier.Width + rodWidth
		-- never right at the start, so there is time to see it coming
		local low, high = 0.3 + width / 2, 0.97 - width / 2
		table.insert(out, { Center = low + (high - low) * random(), Width = width, Period = tier.Period * (1 - 0.06 * (i - 1)) })
	end
	return out
end

-- 0..1, t = seconds since the round started
function Plan.Marker(round: Round, t: number): number
	local p = (math.max(0, t) / round.Period) % 1
	return if p < 0.5 then p * 2 else 2 - p * 2
end

function Plan.Hit(round: Round, t: number): boolean
	return t >= 0 and math.abs(Plan.Marker(round, t) - round.Center) <= round.Width / 2 + 0.012
end

Plan.RoundPause = 0.45 -- s between a hit and the next round
Plan.TapGap = 0.3 -- s after a miss in which taps don't count

----------------------------------------------------------------------
-- Edges. Every island is a rounded rectangle (MapService islandBody).
----------------------------------------------------------------------
Plan.Corner = 90 -- MapService CORNER_R
Plan.Cast = 21 -- studs from the edge to the float
Plan.HutX = -236 -- the fishing hut on the south edge of the hub (HubDecor)
-- a place to fish between the hut and the edge, facing the clouds; side = studs to the right, so people don't land on each other
function Plan.HutStand(hub: any, side: number?): CFrame
	return CFrame.new(hub.Center + Vector3.new(Plan.HutX + (side or 0), 3.5, -hub.HalfZ + 6))
end
Plan.FloatY = -3.5 -- float below the island top

-- zone = { Center, HalfX, HalfZ }; -> outward direction (flat unit vector) and studs to the edge (negative = outside)
function Plan.Edge(zone: any, at: Vector3): (Vector3, number)
	local dx, dz = at.X - zone.Center.X, at.Z - zone.Center.Z
	local qx, qz = math.abs(dx) - (zone.HalfX - Plan.Corner), math.abs(dz) - (zone.HalfZ - Plan.Corner)
	local sx, sz = if dx < 0 then -1 else 1, if dz < 0 then -1 else 1
	if qx > 0 and qz > 0 then
		local len = math.sqrt(qx * qx + qz * qz)
		return Vector3.new(sx * qx / len, 0, sz * qz / len), Plan.Corner - len
	elseif qx > qz then
		return Vector3.new(sx, 0, 0), Plan.Corner - qx
	end
	return Vector3.new(0, 0, sz), Plan.Corner - qz
end

-- where the float lands when you cast from here; nil = not at the edge. at = root part position
function Plan.Spot(zone: any, at: Vector3): Vector3?
	local up = at.Y - zone.Center.Y
	if up < 0 or up > 9 then
		return nil
	end
	local out, gap = Plan.Edge(zone, at)
	if gap > C.EdgeReach or gap < 0 then
		return nil
	end
	local p = at + out * (gap + Plan.Cast)
	return Vector3.new(p.X, zone.Center.Y + Plan.FloatY, p.Z)
end

-- true = a bridge, a pier or a building is where the float would land. The clouds don't count.
function Plan.Blocked(map: Instance, float: Vector3): boolean
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	local solid = {}
	for _, child in map:GetChildren() do
		if child.Name ~= "Clouds" then
			table.insert(solid, child)
		end
	end
	params.FilterDescendantsInstances = solid
	params.MaxParts = 1
	return #workspace:GetPartBoundsInBox(CFrame.new(float + Vector3.new(0, 4, 0)), Vector3.new(16, 14, 16), params) > 0
end

return Plan
