-- Robux offer pop-ups: what may be offered to whom, and how often. Run from the repo root with Lune:
-- `lune run tests/offers_test`
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local process = require("@lune/process")

local cache = {}
local function load(name: string): any
	if cache[name] == nil then
		local path = "src/shared/" .. name .. ".luau"
		cache[name] = luau.load(fs.readFile(path), { debugName = path, injectGlobals = true, environment = {
			Color3 = roblox.Color3, Vector3 = roblox.Vector3, Enum = roblox.Enum, CFrame = roblox.CFrame,
			script = { Parent = setmetatable({}, { __index = function(_, k) return k end }) },
			require = load,
		} })()
	end
	return cache[name]
end
local Config = load("Config")
local Offers = load("Offers")
local assets = load("IconAssets")

local failed = 0
local function check(ok: any, msg: string)
	if not ok then
		failed += 1
		print("FAIL " .. msg)
	end
end

local rng = { NextInteger = function(_, a, b) return math.random(a, b) end }
local function state(edit: ((any, any) -> ())?): any
	local s = { IncomePerSecond = 100, BaseIncome = 100, Passes = {}, Base = { fametower = 1 }, LuckPotionUntil = 0, ShieldUntil = 0, ServerBoostUntil = 0 }
	local st = { Snapshot = s, Now = 1_000_000, Studio = true, RandomOff = false, PassPromo = false }
	if edit then
		edit(st, s)
	end
	return st
end
local function allowed(st: any): { [string]: boolean }
	local out = {}
	for _, o in Offers.List do
		out[o.Key] = Offers.CanOffer(o, st) or nil
	end
	return out
end

-- every line of the catalogue points at a real product and has all its numbers filled in
for _, o in Offers.List do
	check(Offers.Def(o), "no product " .. o.Key)
	check(assets[o.Image], o.Key .. ": no icon " .. o.Image)
	for _, name in o.Fx do
		check(assets[name], o.Key .. ": no icon " .. name)
	end
	check(#o.Lines >= 2 and #o.Lines <= 3, o.Key .. ": the window is made for 2 or 3 lines")
	check(not string.find(o.Hero, "{") or select(2, Offers.HeroCount(o, state().Snapshot)), o.Key .. ": unknown number in Hero")
	for _, line in Offers.Lines(o, state().Snapshot) do
		check(not string.find(line, "[{}]"), o.Key .. ": " .. line)
	end
end
for key in Config.GamePasses do
	local found = false
	for _, o in Offers.List do
		found = found or o.Key == key
	end
	check(found, "pass is never offered: " .. key)
end

-- who may see what
local all = allowed(state())
for _, o in Offers.List do
	check(all[o.Key], "not offered to a fresh player in Studio: " .. o.Key)
end
check(next(allowed(state(function(st) st.Studio = false end))) == nil or Config.GamePasses.VIP.Id > 0, "live game offers a product without an Id")
for key in allowed(state(function(st) st.RandomOff = true end)) do
	check(not (Config.GamePasses[key] or Config.Products[key]).PaidRandom, "restricted player is offered " .. key)
end
local vipSlots = "+" .. Config.ViralRun.VipSlots .. " loot slots"
check(string.find(Config.GamePasses.VIP.Description, vipSlots, 1, true) and string.find(table.concat(Offers.List[1].Lines, "\n"), vipSlots, 1, true), "VIP texts don't match Config.ViralRun.VipSlots")
check(not allowed(state(function(_, s) s.Passes.VIP = true end)).VIP, "owned pass is offered")
check(not allowed(state(function(_, s) s.Base = {} end)).TowerSpeed, "tower speed without a tower")
local running = allowed(state(function(st, s)
	local t = st.Now + 60
	s.LuckPotionUntil, s.ShieldUntil, s.ServerBoostUntil, st.LuckEventUntil, st.MegaLuckUntil = t, t, t, t, t
end))
for _, key in { "LuckPotion", "Shield", "ViralHour", "ServerLuck", "ServerBar" } do
	check(not running[key], "offered while it already runs: " .. key)
end

-- cash packs promise what MonetizationService pays: max(Min, income * Seconds), without the crown
check(Offers.CashAmount(Config.Products.CashLarge, { BaseIncome = 100, IncomePerSecond = 500 }) == 360_000, "cash pack counts the crown")
check(Offers.CashAmount(Config.Products.CashSmall, { BaseIncome = 0 }) == 5_000, "cash pack minimum")

-- visits: gaps, no repeats, the Battle Pass window once
local function visit(seconds: number, st: any): { { T: number, What: any } }
	local schedule, shown = Offers.NewSchedule(rng), {}
	for t = 0, seconds, 2 do
		local what = schedule.Pick(t, st)
		if what then
			schedule.Shown(t, what)
			table.insert(shown, { T = t, What = what })
		end
	end
	return shown
end
for _ = 1, 200 do
	local shown = visit(4 * 3600, state(function(st) st.PassPromo = true end))
	check(shown[1].What == "Pass" and shown[1].T == 300, "Battle Pass window is first, after 5 min")
	check(#shown >= 21 and #shown <= 27, "windows in 4 h: " .. #shown)
	local seen = {}
	for i = 2, #shown do
		local gap = shown[i].T - shown[i - 1].T
		check(gap >= 540 and gap <= 662, "gap " .. gap)
		check(shown[i].What ~= "Pass", "Battle Pass window twice")
		check(shown[i].What ~= shown[i - 1].What, "same offer twice in a row")
		if i <= #Offers.List + 1 then
			check(not seen[shown[i].What], "offer repeats before the others were shown")
			seen[shown[i].What] = true
		end
	end
	check(visit(3600, state())[1].T == 600, "without a Battle Pass window the first offer comes after 10 min")
end
check(#visit(3600, state(function(st, s) st.PassPromo, s.Tutorial = true, { Id = "x" } end)) == 0, "sales window during the tutorial")
check(#visit(3600, state(function(st, s) st.PassPromo, s.FirstJoin = true, st.Now - 899 end)) == 0, "sales window for a new player")
check(visit(3600, state(function(st, s) st.PassPromo, s.FirstJoin = true, st.Now - 900 end))[1].T == 300, "after 15 min the normal schedule is back")
check(#visit(3600, state(function(st) st.Studio = false end)) == 0 or Config.GamePasses.VIP.Id > 0, "live game without Ids stays quiet")
-- one offer left: it does not come back again and again
local only = visit(3 * 3600, state(function(st, s)
	st.RandomOff, st.Snapshot.ShieldUntil = true, st.Now + 1e6
	for key in Config.GamePasses do
		s.Passes[key] = key ~= "RocketCar" or nil
	end
end))
check(#only == 1, "the only offer left repeats: " .. #only)

-- another sales window (Viral Run) pushes the next offer away
local schedule = Offers.NewSchedule(rng)
schedule.Shown(590, nil)
check(schedule.Pick(1000, state()) == nil and schedule.Pick(1300, state()) ~= nil, "distance to other sales windows")

if failed > 0 then
	print(failed .. " checks failed")
	process.exit(1)
end
print("offers_test: OK")
