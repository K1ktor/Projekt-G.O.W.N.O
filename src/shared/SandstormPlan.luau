-- SandstormPlan: numbers and pure rules of the Neon Desert sandstorm treasure hunt, shared by
-- SandstormService, UI/Sandstorm and tests/sandstorm_test.
--
-- A wall of sand rolls over the island along X. `s` = studs from the island centre measured along the wind,
-- `elapsed` = seconds since the front stood on the upwind edge (negative = still on its way).
local SandstormPlan = {}

SandstormPlan.ZoneId = "desert"
SandstormPlan.Enabled = true

-- timing (seconds)
SandstormPlan.FirstAfter = 150 -- from server start
SandstormPlan.PauseMin = 240 -- from the end of one hunt to the next warning
SandstormPlan.PauseMax = 360
SandstormPlan.Warn = 20 -- the wall is visible and everybody who may enter gets a toast
SandstormPlan.Cross = 50 -- front on the upwind edge -> tail off the other edge (~27 studs/s: cars outrun it)
SandstormPlan.Hunt = 100 -- time left for digging once the storm is gone

-- storm
SandstormPlan.Band = 300 -- how deep the sand cloud behind the front is
SandstormPlan.WindPush = 6 -- studs/s along the wind, only while a player walks

-- treasure
SandstormPlan.MoundsBase = 6
SandstormPlan.MoundsPerPlayer = 2 -- per player on the island when the storm starts
SandstormPlan.MoundsMax = 14
SandstormPlan.Spacing = 90 -- studs between mounds
SandstormPlan.EdgeMargin = 45
SandstormPlan.Reach = 12
SandstormPlan.Hold = 2 -- s of holding E
SandstormPlan.RoyalHold = 4 -- the one Pharaoh's Chest of every storm

-- cash = max(Min, income/s * Seconds)
SandstormPlan.Rewards = {
	Mound = {
		CrateChance = 0.5, -- otherwise cash
		Crates = { gold = 45, neon = 35, brainrot = 20 } :: { [string]: number },
		CashMin = 2_000,
		CashSeconds = 30,
		Fame = 15,
	},
	Royal = { -- always a crate AND cash
		CrateChance = 1,
		Crates = { diamond = 70, galaxy = 30 } :: { [string]: number },
		CashMin = 10_000,
		CashSeconds = 60,
		Fame = 60,
	},
}

----------------------------------------------------------------------
-- Storm geometry
----------------------------------------------------------------------
function SandstormPlan.Speed(halfX: number): number
	return (2 * halfX + SandstormPlan.Band) / SandstormPlan.Cross
end

function SandstormPlan.Front(elapsed: number, halfX: number): number
	return -halfX + elapsed * SandstormPlan.Speed(halfX)
end

-- 0 = clear air, 1 = middle of the cloud
function SandstormPlan.Intensity(s: number, elapsed: number, halfX: number): number
	local depth = SandstormPlan.Front(elapsed, halfX) - s
	return math.clamp(math.min(depth / 40, (SandstormPlan.Band - depth) / 90), 0, 1)
end

-- when the tail has passed this spot and the wind has blown the sand off the treasure
function SandstormPlan.RevealAt(s: number, halfX: number): number
	return (s + halfX + SandstormPlan.Band) / SandstormPlan.Speed(halfX)
end

----------------------------------------------------------------------
-- Treasure
----------------------------------------------------------------------
function SandstormPlan.MoundCount(playersOnIsland: number): number
	return math.min(SandstormPlan.MoundsMax, SandstormPlan.MoundsBase + SandstormPlan.MoundsPerPlayer * playersOnIsland)
end

-- Treasure compass: distance to the nearest mound -> 1 (cold) .. 5 (right here)
SandstormPlan.Heat = {
	{ Within = math.huge, Text = "COLD", Color = Color3.fromRGB(90, 170, 255) },
	{ Within = 220, Text = "COOL", Color = Color3.fromRGB(90, 230, 220) },
	{ Within = 130, Text = "WARM", Color = Color3.fromRGB(255, 220, 70) },
	{ Within = 65, Text = "HOT", Color = Color3.fromRGB(255, 150, 40) },
	{ Within = 25, Text = "DIG HERE!", Color = Color3.fromRGB(255, 70, 60) },
}

function SandstormPlan.HeatLevel(distance: number): number
	local level = 1
	for i, h in SandstormPlan.Heat do
		if distance <= h.Within then
			level = i
		end
	end
	return level
end

-- r1, r2 = random numbers 0..1. Returns the crate id (nil = no crate) and the cash.
function SandstormPlan.Roll(royal: boolean, income: number, r1: number, r2: number): (string?, number)
	local def = if royal then SandstormPlan.Rewards.Royal else SandstormPlan.Rewards.Mound
	local crate: string? = nil
	if r1 < def.CrateChance then
		local ids, total = {}, 0
		for id, weight in def.Crates do
			table.insert(ids, id)
			total += weight
		end
		table.sort(ids)
		local x = r2 * total
		for _, id in ids do
			crate = id
			x -= def.Crates[id]
			if x < 0 then
				break
			end
		end
	end
	local cash = if royal or not crate then math.max(def.CashMin, math.floor(income * def.CashSeconds)) else 0
	return crate, cash
end

return SandstormPlan
