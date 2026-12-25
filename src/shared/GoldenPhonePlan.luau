-- GoldenPhonePlan: where the hidden golden phones are (GoldenPhoneService + UI/GoldenPhones). Rewards: Config.GoldenPhones.
-- Spots = { x, z } from the middle of the island, next to landmarks that always stand in the same place. Random small props
-- can still land on a spot, so the server moves the phone to the nearest free ground (Resolve).
-- Ids ("desert_2") are saved in data.GoldenPhones: add new spots at the END of a list, never reorder or remove.
local GoldenPhonePlan = {}

GoldenPhonePlan.Islands = {
	-- behind the Crate Market checkout, snack machine, taco truck, food truck, tents by the balloon, duck pond trucks
	{ Zone = "hub", Spots = { { 7, 185 }, { 157, 305 }, { 620, 308 }, { -277, -305 }, { -657, 299 }, { -51, -213 } } },
	-- plane wreck, sphinx cat, inside the beast's ribs
	{ Zone = "desert", Spots = { { -77, -83 }, { 347, 203 }, { 335, -245 } } },
	-- longneck's legs, triceratops, fossil dig
	{ Zone = "jungle", Spots = { { 269, 149 }, { -233, -67 }, { 161, -211 } } },
	-- snow fort, frozen longship, research base
	{ Zone = "frost", Spots = { { 381, -77 }, { 61, 235 }, { -389, 157 } } },
	-- hollow tree, frog king, bait shack
	{ Zone = "swamp", Spots = { { 275, 189 }, { -273, 91 }, { -287, -149 } } },
	-- gumball machine, ice cream hill, cake castle
	{ Zone = "candy", Spots = { { 249, 43 }, { -155, 213 }, { 149, -203 } } },
	-- magma golem, dragon fossil, giant forge
	{ Zone = "lava", Spots = { { 151, -155 }, { -71, -165 }, { -312, -76 } } },
	-- boomers, mega grill, giant trident
	{ Zone = "underburn", Spots = { { 279, -187 }, { 253, 191 }, { -129, 181 } } },
	-- sky galleon, beanstalk, golden harp
	{ Zone = "cloud", Spots = { { 99, -195 }, { -289, -189 }, { 317, 85 } } },
} :: { { Zone: string, Spots: { { number } } } }

GoldenPhonePlan.Hover = 3 -- studs from the ground to the middle of the phone

GoldenPhonePlan.Total = 0
GoldenPhonePlan.ZoneOf = {} :: { [string]: string } -- phone id -> zone id
for _, island in GoldenPhonePlan.Islands do
	for i in island.Spots do
		GoldenPhonePlan.ZoneOf[island.Zone .. "_" .. i] = island.Zone
		GoldenPhonePlan.Total += 1
	end
end

-- how many of the saved phones (data.GoldenPhones) exist; with zoneId only that island
function GoldenPhonePlan.Count(found: any, zoneId: string?): number
	local n = 0
	for id, zone in GoldenPhonePlan.ZoneOf do
		if type(found) == "table" and found[id] and (not zoneId or zone == zoneId) then
			n += 1
		end
	end
	return n
end

function GoldenPhonePlan.CountIn(zoneId: string): number
	local n = 0
	for _, zone in GoldenPhonePlan.ZoneOf do
		if zone == zoneId then
			n += 1
		end
	end
	return n
end

local RINGS = { 0, 3, 6, 9, 12, 16 }

-- nearest point around `at` where a player can stand; probe(point) -> ground position or nil when something is in the way
function GoldenPhonePlan.Resolve(at: Vector3, probe: (Vector3) -> Vector3?): Vector3?
	for _, r in RINGS do
		for k = 0, if r == 0 then 0 else 7 do
			local a = k * math.pi / 4
			local ground = probe(at + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r))
			if ground then
				return ground
			end
		end
	end
	return nil
end

return GoldenPhonePlan
