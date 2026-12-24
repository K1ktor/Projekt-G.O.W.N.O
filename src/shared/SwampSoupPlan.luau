-- SwampSoupPlan: geometry and pure rules of Mudrick's soup, shared by SwampSoupService, UI/SwampSoup,
-- IslandDecor/GrumbleSwampDecor (it builds the pot and Mudrick) and tests/swamp_soup_test.
-- Numbers live in Config.SwampSoup. Offsets are studs from the island centre; the bridge comes from -Z.
local Config = require(script.Parent.Config)

local C = Config.SwampSoup

local Plan = {}

Plan.Pot = Vector3.new(0, 0, 30)
Plan.PotRadius = 15
Plan.PotTop = 14
Plan.Reach = 30 -- walk this close to the pot and what you carry flies in
Plan.Mudrick = Vector3.new(0, 0, 88)
Plan.PrizeRadius = 44

-- every ingredient grows in one corner of the island, so players learn where to look
Plan.Ingredients = {
	{ Id = "shroom", Name = "Glow Shroom", Icon = "🍄", Spots = { { -150, 20 }, { -178, 62 }, { -128, 92 }, { -196, 8 }, { -108, 48 }, { -160, 122 } } },
	{ Id = "sock", Name = "Stinky Sock", Icon = "🧦", Spots = { { 150, 20 }, { 178, 62 }, { 128, 92 }, { 196, 8 }, { 108, 48 }, { 160, 122 } } },
	{ Id = "berry", Name = "Bog Berry", Icon = "🫐", Spots = { { -80, -105 }, { -120, -135 }, { -165, -110 }, { -90, -165 }, { -145, -172 }, { -190, -150 } } },
	{ Id = "boot", Name = "Old Boot", Icon = "🥾", Spots = { { 80, -105 }, { 120, -135 }, { 165, -110 }, { 90, -165 }, { 145, -172 }, { 190, -150 } } },
}
Plan.SpotRadius = 7 -- free ground around each spot

-- how many ingredients the soup needs with so many players on the island
function Plan.Total(players: number): number
	return math.clamp(C.Base + C.PerPlayer * (players - 1), C.Base, C.Max)
end

-- { [ingredient index] = how many }; every wanted kind gets nearly the same share
function Plan.Recipe(players: number, rng: () -> number): { [number]: number }
	local kinds = {}
	for i = 1, #Plan.Ingredients do
		table.insert(kinds, i)
	end
	while #kinds > C.Kinds do
		table.remove(kinds, math.min(#kinds, math.floor(rng() * #kinds) + 1))
	end
	local out: { [number]: number } = {}
	for n = 0, Plan.Total(players) - 1 do
		local k = kinds[n % #kinds + 1]
		out[k] = (out[k] or 0) + 1
	end
	return out
end

-- best prize for this many ingredients
function Plan.Prize(count: number): any
	local best = nil
	for _, p in C.Prizes do
		if count >= p.Count then
			best = p
		end
	end
	return best
end

return Plan
