-- Closet: hats, glasses and flying buddies for influencers. Looks only: no income, no Robux.
-- Models: Models/Accessories (one builder per Id). Server: ClosetService. Panel: UI/Closet.
--
-- Save: data.Closet = { Owned = { [itemId] = true }, Worn = { [influencer uid] = { [slot] = itemId } } }
-- THE RULE: an accessory is unlocked once, for good, and any number of influencers can wear it at the same time.
-- It never leaves the closet of the player who got it. Whoever gets an influencer (steal, trade, sale, fusion,
-- trade-up) gets them without the outfit, because the outfit is stored under the uid in the owner's own save. If the
-- same influencer comes home during that visit, they are dressed again; leftovers are cleaned on the next join.
-- So nothing outside this module and InfluencerService has to move, copy or give back anything.
local Closet = {}

export type Wear = { [string]: string } -- slot -> item id
export type Item = { Id: string, Slot: string, Name: string, Price: number? }

Closet.Enabled = true
Closet.Slots = { "Hat", "Face", "Buddy" }

-- No Price = can't be bought, only found in a Lost Hat Box (Closet.Box). Ids are saved: never rename or reuse one.
Closet.List = {
	{ Id = "cone", Slot = "Hat", Name = "Traffic Cone", Price = 500 },
	{ Id = "party", Slot = "Hat", Name = "Birthday Hat", Price = 1_500 },
	{ Id = "pan", Slot = "Hat", Name = "Frying Pan", Price = 5_000 },
	{ Id = "plunger", Slot = "Hat", Name = "Plunger", Price = 15_000 },
	{ Id = "propeller", Slot = "Hat", Name = "Propeller Cap", Price = 40_000 },
	{ Id = "egg", Slot = "Hat", Name = "Fried Egg", Price = 100_000 },
	{ Id = "cactus", Slot = "Hat", Name = "Pet Cactus", Price = 250_000 },
	{ Id = "duck", Slot = "Hat", Name = "Bath Duck", Price = 750_000 },
	{ Id = "viking", Slot = "Hat", Name = "Horned Helmet", Price = 2_000_000 },
	{ Id = "wizard", Slot = "Hat", Name = "Wizard Hat", Price = 6_000_000 },
	{ Id = "aquarium", Slot = "Hat", Name = "Aquarium", Price = 20_000_000 },
	{ Id = "volcano", Slot = "Hat", Name = "Tiny Volcano", Price = 75_000_000 },
	{ Id = "pigeon", Slot = "Hat", Name = "Pigeon Nest" },
	{ Id = "disco", Slot = "Hat", Name = "Disco Ball" },
	{ Id = "ufo", Slot = "Hat", Name = "Personal UFO" },
	{ Id = "toilet", Slot = "Hat", Name = "Golden Toilet" },

	{ Id = "clown", Slot = "Face", Name = "Clown Nose", Price = 300 },
	{ Id = "mustache", Slot = "Face", Name = "Fancy Mustache", Price = 2_000 },
	{ Id = "nerd", Slot = "Face", Name = "Nerd Glasses", Price = 8_000 },
	{ Id = "hearts", Slot = "Face", Name = "Heart Shades", Price = 30_000 },
	{ Id = "monocle", Slot = "Face", Name = "Monocle", Price = 150_000 },
	{ Id = "pixel", Slot = "Face", Name = "Pixel Shades", Price = 1_000_000 },
	{ Id = "stars", Slot = "Face", Name = "Star Shades", Price = 10_000_000 },
	{ Id = "laser", Slot = "Face", Name = "Laser Eyes", Price = 100_000_000 },
	{ Id = "hypno", Slot = "Face", Name = "Hypno Glasses" },
	{ Id = "disguise", Slot = "Face", Name = "Perfect Disguise" },

	{ Id = "balloon", Slot = "Buddy", Name = "Balloon", Price = 1_000 },
	{ Id = "raincloud", Slot = "Buddy", Name = "Sad Cloud", Price = 20_000 },
	{ Id = "drone", Slot = "Buddy", Name = "Camera Drone", Price = 200_000 },
	{ Id = "goldfish", Slot = "Buddy", Name = "Flying Goldfish", Price = 3_000_000 },
	{ Id = "planet", Slot = "Buddy", Name = "Own Planet", Price = 50_000_000 },
	{ Id = "ghost", Slot = "Buddy", Name = "Tiny Ghost" },
	{ Id = "cash", Slot = "Buddy", Name = "Runaway Cash" },
} :: { Item }

-- Lost Hat Box: lands on an island, the first player to touch it gets one found-only item they don't have yet
-- (all of them owned = cash).
Closet.Box = {
	Interval = 240, -- s from the end of one box to the next one
	Lifetime = 240, -- s it waits for somebody
	Reach = 7,
	Fame = 20,
	CashSeconds = 120, -- of the finder's income, at least CashMin
	CashMin = 2_000,
}

Closet.Items = {} :: { [string]: Item }
for _, item in Closet.List do
	Closet.Items[item.Id] = item
end

function Closet.Owns(data: any, id: any): boolean
	local c = type(data) == "table" and data.Closet
	return type(c) == "table" and type(c.Owned) == "table" and Closet.Items[id] ~= nil and c.Owned[id] == true
end

-- what this influencer wears: only existing items the player owns, in their own slot. nil = nothing
function Closet.WearOf(data: any, uid: any): Wear?
	local c = type(data) == "table" and data.Closet
	local worn = type(c) == "table" and type(c.Worn) == "table" and c.Worn[uid]
	if type(worn) ~= "table" then
		return nil
	end
	local out: Wear = {}
	for _, slot in Closet.Slots do
		local item = Closet.Items[worn[slot]]
		if item and item.Slot == slot and Closet.Owns(data, item.Id) then
			out[slot] = item.Id
		end
	end
	return if next(out) then out else nil
end

-- short text for attributes and comparing: "cone,,ghost" ("" = nothing)
function Closet.Encode(wear: Wear?): string
	if not wear or not next(wear) then
		return ""
	end
	local out = {}
	for i, slot in Closet.Slots do
		out[i] = wear[slot] or ""
	end
	return table.concat(out, ",")
end

function Closet.Decode(text: any): Wear?
	if type(text) ~= "string" or text == "" then
		return nil
	end
	local out: Wear = {}
	for i, id in string.split(text, ",") do
		local item = Closet.Items[id]
		if item and item.Slot == Closet.Slots[i] then
			out[item.Slot] = id
		end
	end
	return if next(out) then out else nil
end

-- found-only items this player still misses
function Closet.Missing(data: any): { string }
	local out = {}
	for _, item in Closet.List do
		if not item.Price and not Closet.Owns(data, item.Id) then
			table.insert(out, item.Id)
		end
	end
	return out
end

return Closet
