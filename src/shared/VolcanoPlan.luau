-- VolcanoPlan: pure rules of the Lava Rift eruption, shared by VolcanoService, UI/Volcano and the test.
-- Numbers live in Config.Volcano.
local Config = require(script.Parent.Config)

local V = Config.Volcano

local VolcanoPlan = {}

export type Throw = { At: number, Kind: "Crate" | "Bomb", CrateId: string? } -- At = seconds after the blast

-- how many crates fly out; everybody who shows up adds some
function VolcanoPlan.CrateCount(playersOnIsland: number): number
	return math.min(V.CratesBase + V.CratesPerPlayer * math.max(0, playersOnIsland), V.CratesMax)
end

-- roll = 0..1
function VolcanoPlan.PickCrate(roll: number): string
	local total = 0
	for _, e in V.Crates do
		total += e.Weight
	end
	local x = roll * total
	for _, e in V.Crates do
		x -= e.Weight
		if x < 0 then
			return e.Id
		end
	end
	return V.Crates[#V.Crates].Id
end

-- Every throw of one eruption in time order. The last one is always the jackpot crate.
function VolcanoPlan.Schedule(crates: number, random: () -> number): { Throw }
	local list: { Throw } = {}
	local small = crates - 1
	for i = 1, small do
		table.insert(list, { At = 0.5 + (i - 1) / small * (V.EruptSeconds - 5), Kind = "Crate", CrateId = VolcanoPlan.PickCrate(random()) })
	end
	local at = V.BombsFrom
	while at < V.EruptSeconds - 2 do
		table.insert(list, { At = at, Kind = "Bomb" })
		at += V.BombEvery
	end
	table.sort(list, function(a, b)
		return a.At < b.At
	end)
	table.insert(list, { At = V.EruptSeconds, Kind = "Crate", CrateId = V.Jackpot })
	return list
end

function VolcanoPlan.FlightSeconds(kind: string): number
	return if kind == "Bomb" then V.BombFlight else V.CrateFlight
end

-- point on the way from the crater to the ground, a = 0..1
function VolcanoPlan.Arc(from: Vector3, to: Vector3, a: number): Vector3
	local height = 60 + (to - from).Magnitude * 0.25
	return from:Lerp(to, a) + Vector3.new(0, 4 * height * a * (1 - a), 0)
end

return VolcanoPlan
