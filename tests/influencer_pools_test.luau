-- Roster and crate pool check. Run from the repo root with Lune: `lune run tests/influencer_pools_test`
-- Fails if the roster is not 200, an id repeats, a home crate is unknown, a crate can roll a rarity
-- it has nobody in, or a home crate has a gap between its rarities (trade-up needs none).
-- Prints the size and the average income of every crate.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local process = require("@lune/process")

local cache = {}
local function load(name: string): any
	if cache[name] == nil then
		local env = {
			Color3 = roblox.Color3, Vector3 = roblox.Vector3, Enum = roblox.Enum, CFrame = roblox.CFrame,
			script = { Parent = setmetatable({}, { __index = function(_, k) return k end }) },
			require = load,
		}
		cache[name] = luau.load(fs.readFile("src/shared/" .. name .. ".luau"), { debugName = name, environment = env, injectGlobals = true })()
	end
	return cache[name]
end
local Config = load("Config")

local failed = false
local function check(ok: boolean, msg: string)
	if not ok then
		failed = true
		print("FAIL " .. msg)
	end
end

check(#Config.InfluencerList == 200, "roster size is " .. #Config.InfluencerList)
local ids, names = {}, {}
for _, inf in Config.InfluencerList do
	check(not ids[inf.Id], "duplicate id " .. inf.Id)
	check(not names[inf.Name], "duplicate name " .. inf.Name)
	ids[inf.Id], names[inf.Name] = true, true
	local home = Config.Crates[inf.Crate]
	check(home ~= nil, inf.Id .. " has unknown crate " .. tostring(inf.Crate))
	check(home == nil or (home.Odds[inf.Rarity] or 0) > 0, inf.Id .. " can't drop: no " .. inf.Rarity .. " odds in " .. inf.Crate)
	check(home == nil or not (home.RobuxProduct or home.RewardOnly), inf.Id .. " is exclusive to a paid/reward crate")
end

for _, crate in Config.CrateList do
	local counts, first, last, size = {}, nil, nil, 0
	local wSum, iSum, mSum, mW = 0, 0, 0, 0
	for order, rarity in Config.RarityList do
		local pool = Config.CratePool(crate.Id, rarity)
		local odds = crate.Odds[rarity] or 0
		check(odds == 0 or #pool > 0, crate.Id .. " rolls " .. rarity .. " but has nobody there")
		if odds > 0 then
			first, last = first or order, order
			size += #pool
			table.insert(counts, rarity:sub(1, 1) .. #pool)
			local sum = 0
			for _, inf in pool do
				sum += inf.Income
			end
			wSum += odds
			iSum += odds * sum / math.max(1, #pool)
		end
	end
	for order = first, last do
		check((crate.Odds[Config.RarityList[order]] or 0) > 0, crate.Id .. " has a gap at " .. Config.RarityList[order])
	end
	for _, m in Config.Mutations do
		local w = if m.Name == "Normal" then (if crate.NoNormalMutation then 0 else m.Weight) else m.Weight * (crate.MutationBoost or 1)
		mW += w
		mSum += w * m.Mult
	end
	print(string.format("%-14s %3d  %-30s avg $%.1f/s", crate.Id, size, table.concat(counts, " "), iSum / wSum * mSum / mW))
end

if failed then
	process.exit(1)
end
print("OK")
