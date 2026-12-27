-- NitroFuel: prices of the gas station, the same numbers for the server (NitroService) and the window (UI/NitroStation).
-- All tuning is in Config.NitroFuel; how strong a boost is: VehicleDrive.FuelBoost.
local Config = require(script.Parent.Config)

local N = Config.NitroFuel
local NitroFuel = {}

NitroFuel.PumpName = "FuelPump" -- parts of the gas station (MapService, Neon Desert)
NitroFuel.PromptName = "NitroPrompt"

-- one boost, for a player with this income per second
function NitroFuel.Price(income: number): number
	return math.floor(math.clamp(income * N.IncomeSeconds, N.PriceMin, N.PriceMax))
end

-- what the pump sells right now: as many boosts as fit in the tank and in the wallet
function NitroFuel.Fill(have: number, cash: number, income: number): (number, number)
	local price = NitroFuel.Price(income)
	local n = math.max(0, math.min(N.Tank - have, math.floor(cash / price)))
	return n, n * price
end

return NitroFuel
