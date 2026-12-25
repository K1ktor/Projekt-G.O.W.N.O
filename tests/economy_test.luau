-- Money loops and price limits. Run from the repo root with Lune: `lune run tests/economy_test`
-- Fails if buying a crate and selling what falls out (also after trade-ups) pays more than the crate costs.
-- The checks count the average, with hammer upgrades (pity included) and the best luck a player can keep for good.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local process = require("@lune/process")

local cache = {}
local function load(name: string): any
	if cache[name] == nil then
		cache[name] = luau.load(fs.readFile("src/shared/" .. name .. ".luau"), {
			debugName = name,
			injectGlobals = true,
			environment = {
				Color3 = roblox.Color3, Vector3 = roblox.Vector3, Enum = roblox.Enum, CFrame = roblox.CFrame,
				script = { Parent = setmetatable({}, { __index = function(_, k) return k end }) },
				require = load,
			},
		})()
	end
	return cache[name]
end
local Config, TradeUp, Sponsors, Dramas, Vacations = load("Config"), load("TradeUp"), load("Sponsors"), load("Dramas"), load("Vacations")

local failed = false
local function check(ok: boolean, msg: string)
	if not ok then
		failed = true
		print("FAIL " .. msg)
	end
end

-- average sale of one drop of this rarity; tradeUp = trade up first whenever that pays more
local function rarityValue(crate: any, rarity: string, mutation: string, tradeUp: boolean): number
	local pool = Config.CratePool(crate.Id, rarity)
	local sum = 0
	for _, inf in pool do
		sum += Config.SellValue(inf.Id, mutation)
	end
	local value = sum / #pool
	local up = tradeUp and TradeUp.NextRarity(crate.Id, rarity)
	if up then
		value = math.max(value, rarityValue(crate, up, mutation, true) / TradeUp.Cost(crate.Id, rarity))
	end
	return value
end

local function crateValue(crate: any, luck: number, tradeUp: boolean): number
	local total, weights = 0, 0
	for rarity, odds in crate.Odds do
		local rw = odds * Config.LuckWeightMult(Config.Rarities[rarity].Order, luck)
		for _, m in Config.Mutations do
			local w = rw * m.Weight * (if m.Name == "Normal" then (if crate.NoNormalMutation then 0 else 1) else crate.MutationBoost or 1)
			total += w * rarityValue(crate, rarity, m.Name, tradeUp)
			weights += w
		end
	end
	return total / weights
end

-- how often the hammer upgrades a crate 0 / 1 / 2 times
local U = Config.CrateUpgrade
math.randomseed(5)
local times = { [0] = 0, 0, 0 }
local OPENED = 200_000
do
	local streak, threshold = 0, U.PityMin
	for _ = 1, OPENED do
		local ups = 0
		for _ = 1, U.Hits do
			if ups < U.MaxUpgrades then
				streak += 1
				if math.random() < U.ChancePerHit or streak >= threshold then
					ups += 1
					streak, threshold = 0, math.random(U.PityMin, U.PityMax)
				end
			end
		end
		times[ups] += 1
	end
end

local keepLuck = (1 + Config.BasePlan.Totals({ Base = { luck = Config.BasePlan.ById.luck.Max } }).Luck) * Config.Luck.PassMult
print(("best luck for good: x%.2f"):format(keepLuck))
for _, crate in Config.CrateList do
	if crate.Price > 0 then
		local function back(luck: number, tradeUp: boolean): number
			local sum, id = 0, crate.Id
			for ups = 0, U.MaxUpgrades do
				sum += times[ups] / OPENED * crateValue(Config.Crates[id], luck, tradeUp)
				id = U.Next[id] or id
			end
			return sum / crate.Price
		end
		local plain, lucky, traded = back(1, false), back(Config.Luck.Max, false), back(keepLuck, true)
		print(("%-14s sells back %3.0f%%, max luck %3.0f%%, with trade-ups %3.0f%%"):format(crate.Id, plain * 100, lucky * 100, traded * 100))
		check(math.max(plain, lucky, traded) < 1, crate.Id .. " can be bought and sold for profit")
	end
end

-- a mini-game may add to the income, not replace it: cash for a perfect game against the time one game takes
local function share(name: string, cashSeconds: number, gameSeconds: number)
	print(("%-14s pays %.0f%% of the income on top"):format(name, cashSeconds / gameSeconds * 100))
	check(cashSeconds <= gameSeconds * 0.75, name .. " pays too much cash")
end
local hop, crunch, climb, boo = Config.StarHop, Config.ColorCrunch, Config.CloudClimb, Config.BooBash
share("star hop", hop.Prizes[#hop.Prizes].BonusSeconds, hop.Seconds + hop.RestSeconds)
local rounds = 0
for _, r in crunch.Rounds do
	rounds += r.Show + crunch.MixSeconds + crunch.FallSeconds
end
share("color crunch", crunch.Prizes[#crunch.Prizes].CashSeconds, crunch.StartSeconds + rounds + crunch.Cooldown)
share("cloud climb", climb.PerfectSeconds, climb.Cooldown)
share("ghost bash", boo.Prizes[1].CashSeconds, boo.WarnSeconds + boo.Beats * boo.BeatLast + boo.RestSeconds)
local gig = Config.Concert
local show = gig.IntroSeconds + gig.ShowSeconds + gig.EndSeconds
share("concert, band", gig.OwnerSeconds + gig.HypeSeconds, show + gig.OwnerRest)
share("concert, fan", gig.FanSeconds, show + gig.RestSeconds)
local roast = Config.Roast
share("roast battle", roast.WinSeconds, roast.PaidRest)
share("hater dummies", Config.Dummies.RewardSeconds, Config.Dummies.RewardCooldown)
do
	local alive, best = 1, 0
	for _, s in Sponsors.Steps do
		alive *= 1 - s.Risk
		best = math.max(best, alive * s.Mult)
	end
	share("sponsor calls", best * Sponsors.IncomeSeconds * Sponsors.Rarity.Secret, Sponsors.IntervalMin)
end
do
	-- every suitcase on the best place at once, with influencers so good that only the cap counts
	local best, on = 0, Vacations.List[1]
	for _, d in Vacations.List do
		local part = Vacations.Cash(d, 1e9, 1000) / 1000 / Vacations.Seconds(d)
		if part > best then
			best, on = part, d
		end
	end
	share("vacations", best * Vacations.Seconds(on) * #Vacations.Spots, Vacations.Seconds(on))
end
share("dramas", math.max(Dramas.TipSeconds, (Dramas.BuzzMult - 1) * Dramas.BuzzSeconds), Dramas.IntervalMin)

check(Config.Game.RebirthBaseCost > Config.Game.OfflineCashCap, "one night offline must not buy the first rebirth")

if failed then
	process.exit(1)
end
print("OK")
