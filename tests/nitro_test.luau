-- Gas station nitro: prices, filling up at a pump, the Robux barrel and using boosts up.
-- Run from the repo root: `lune run tests/nitro_test`
local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local Game = require("./lib/island_game")
local V3 = roblox.Vector3

local failed = 0
local function check(ok: any, msg: string)
	if not ok then
		failed += 1
		print("FAIL " .. msg)
	end
end

local w = Game.new({ Id = "desert", Name = "Neon Desert", MinLevel = 10, Center = V3.new(0, 0, 0), HalfX = 500, HalfZ = 360 })
local F, Config = w.load("NitroFuel"), w.load("Config")
local N = Config.NitroFuel
check(string.find(fs.readFile("src/server/Services/MapService.luau"), `Name = "{F.PumpName}"`, 1, true), "the station has pumps")
check(F.Price(0) == N.PriceMin and F.Price(1e12) == N.PriceMax and F.Price(1_000) == 1_000 * N.IncomeSeconds, "price follows the income between its limits")
local product = Config.Products.NitroBarrel
check(product.Kind == "NitroFuel" and product.Boosts > N.Tank and not product.PaidRandom, "the Robux barrel is bigger than the tank and not random")

local saves: any = {}
local loaded = {}
local reg = w.registry
reg.DataService.Get = function(_, p) return saves[p] end
reg.DataService.SpendCash = function(_, p, n)
	if saves[p].Cash < n then return false end
	saves[p].Cash -= n
	return true
end
reg.DataService.Loaded = { Connect = function(_, fn) table.insert(loaded, fn) end }
local map = w.workspace:FindFirstChild("Map") or w.inst("Folder", "Map", w.workspace)
local pump = w.inst("Part", F.PumpName, map)
pump.CFrame = roblox.CFrame.new(0, 3, 0)
local service = w.load("NitroService")
service:Init()
service:Start()
local prompt = pump:FindFirstChild(F.PromptName)
check(prompt and prompt.MaxActivationDistance == N.Reach, "a prompt on the pump")

local p = w.player("A", V3.new(0, 3, 6))
saves[p] = { Cash = 1_000_000, NitroFuel = 0 }
for _, fn in loaded do
	fn(p, saves[p])
end
local one = F.Price(reg.InfluencerService.GetIncomePerSecond())
local function fill(): number
	w.clock += 10
	w.remote("NitroAction").OnServerEvent:Fire(p)
	return saves[p].NitroFuel
end
check(p:GetAttribute("NitroFuel") == 0 and service.Take(p) == false, "empty at the start")
check(fill() == N.Tank and saves[p].Cash == 1_000_000 - N.Tank * one and p:GetAttribute("NitroFuel") == N.Tank, "filled up and paid")
check(fill() == N.Tank and saves[p].Cash == 1_000_000 - N.Tank * one, "a full tank costs nothing")
check(service.Take(p) and service:Take(p) and saves[p].NitroFuel == N.Tank - 2 and p:GetAttribute("NitroFuel") == N.Tank - 2, "two boosts used")
check(fill() == N.Tank and saves[p].Cash == 1_000_000 - (N.Tank + 2) * one, "only the missing part is paid")
saves[p].NitroFuel, saves[p].Cash = 0, one * 3 + 1
check(fill() == 3 and saves[p].Cash == 1, "as many as the wallet allows")
check(fill() == 3 and saves[p].Cash == 1 and w.told(p, "Not enough cash"), "no cash, no nitro")
saves[p].Cash = 1_000_000
w.move(p, V3.new(200, 3, 0))
check(fill() == 3 and saves[p].Cash == 1_000_000, "only at a pump")
w.move(p, V3.new(0, 3, 6))
w.clock += 10
w.remote("NitroAction").OnServerEvent:Fire(p)
w.remote("NitroAction").OnServerEvent:Fire(p)
check(saves[p].NitroFuel == N.Tank, "one fill at a time")
service.Grant(p, product.Boosts)
check(saves[p].NitroFuel == N.Tank + product.Boosts, "the barrel goes on top of a full tank")
check(fill() == N.Tank + product.Boosts and saves[p].Cash == 1_000_000 - (N.Tank - 3) * one, "and nothing is taken away at the pump")
local stranger = w.player("B", V3.new(0, 3, 6))
check(not pcall(service.Grant, stranger, 50), "no save yet: the receipt has to be tried again")

print(if failed == 0 then "nitro_test: OK" else ("nitro_test: %d failed"):format(failed))
process.exit(if failed == 0 then 0 else 1)
