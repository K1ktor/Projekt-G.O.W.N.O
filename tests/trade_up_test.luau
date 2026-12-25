-- Trade-up rules + server flow. Run from the repo root with Lune: `lune run tests/trade_up_test`
-- Checks every crate/rarity pair of the real Config, the guards (favorites, wrong crate, fake counts),
-- auto fill order, and that TradeUpService takes exactly the cost and gives exactly 1 influencer.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local process = require("@lune/process")

local cache = {}
local function source(path: string, env: any): any
	return luau.load(fs.readFile(path), { debugName = path, environment = env, injectGlobals = true })()
end
local function load(name: string): any
	if cache[name] == nil then
		cache[name] = source("src/shared/" .. name .. ".luau", {
			Color3 = roblox.Color3, Vector3 = roblox.Vector3, Enum = roblox.Enum, CFrame = roblox.CFrame,
			script = { Parent = setmetatable({}, { __index = function(_, k) return k end }) },
			require = load,
		})
	end
	return cache[name]
end
local Config = load("Config")
local TradeUp = load("TradeUp")

local failed = 0
local function check(ok: any, msg: string)
	if not ok then
		failed += 1
		print("FAIL " .. msg)
	end
end

----------------------------------------------------------------------
-- Every crate: trade each rarity up, price = half of its influencers
----------------------------------------------------------------------
local pairsTested = 0
local C, R, NEXT -- one pair used by the guard tests below
for _, crate in TradeUp.Crates() do
	for _, rarity in TradeUp.Rarities(crate.Id) do
		local nextRarity = TradeUp.NextRarity(crate.Id, rarity)
		local id = TradeUp.Pool(crate.Id, rarity)[1]
		local inv = { a = { Id = id, Mutation = "Normal", Copies = 12 } }
		local cost = TradeUp.Cost(crate.Id, rarity)
		check(cost == math.max(2, math.ceil(#TradeUp.Pool(crate.Id, rarity) / 2)), crate.Id .. "/" .. rarity .. " wrong cost")
		local got = TradeUp.Check(inv, crate.Id, rarity, { a = cost })
		check(got == nextRarity, crate.Id .. "/" .. rarity .. " wrong result rarity")
		if nextRarity then
			pairsTested += 1
			C, R, NEXT = C or crate.Id, R or rarity, NEXT or nextRarity
			check(Config.Rarities[nextRarity].Order > Config.Rarities[rarity].Order, crate.Id .. " not higher")
			for _, res in TradeUp.Pool(crate.Id, nextRarity) do
				check(Config.Influencers[res].Crate == crate.Id and Config.Influencers[res].Rarity == nextRarity, res .. " from a wrong pool")
			end
		end
	end
end
check(pairsTested > 0, "no crate can be traded up (is the Crate field set in Config.InfluencerList?)")
if pairsTested == 0 then
	process.exit(1)
end

----------------------------------------------------------------------
-- Guards
----------------------------------------------------------------------
local id = TradeUp.Pool(C, R)[1]
local top = TradeUp.Pool(C, NEXT)
local function rec(copies: number, mutation: string?, fav: boolean?, other: string?): any
	return { Id = other or id, Mutation = mutation or "Normal", Copies = copies, Favorite = fav }
end
local K = TradeUp.Cost(C, R)
assert(K >= 4, "the guard tests need a pair that costs at least 4")
local function ok(inv: any, picks: any): boolean
	return (TradeUp.Check(inv, C, R, picks)) ~= nil
end
check(ok({ a = rec(6), b = rec(6, "Gold") }, { a = K - 2, b = 2 }), "mixed mutations should be allowed")
check(select(2, TradeUp.Check({ a = rec(6), b = rec(6, "Gold") }, C, R, { a = K - 2, b = 2 })) == "Normal", "mixed -> Normal")
check(select(2, TradeUp.Check({ b = rec(12, "Gold") }, C, R, { b = K })) == "Gold", "all Gold -> Gold")
check(not ok({ a = rec(12) }, { a = K - 1 }), "one too few")
check(not ok({ a = rec(12) }, { a = K + 1 }), "one too many")
check(not ok({ a = rec(K - 1) }, { a = K }), "more than owned")
check(not ok({ a = rec(12, nil, true) }, { a = K }), "favorite")
check(not ok({ a = rec(12) }, { zzz = K }), "unknown uid")
check(not ok({ a = rec(12), b = rec(12) }, { a = K + 1, b = -1 }), "negative count")
check(not ok({ a = rec(12), b = rec(12) }, { a = K - 0.5, b = 0.5 }), "fractions")
check(not ok({ a = rec(12) }, { a = 0 / 0 }), "NaN")
check(not ok({ a = rec(12, nil, nil, top[1]) }, { a = K }), "wrong rarity")
for _, inf in Config.InfluencerList do
	if inf.Rarity == R and inf.Crate ~= C then
		check(not ok({ a = rec(5), b = rec(5, nil, nil, inf.Id) }, { a = K - 2, b = 2 }), "mixed crates")
		break
	end
end

----------------------------------------------------------------------
-- Auto fill: spare copies first, never mutated or favorite
----------------------------------------------------------------------
local id2 = TradeUp.Pool(C, R)[2] or id
local p = TradeUp.AutoPick({ a = rec(12), g = rec(12, "Gold"), f = rec(12, nil, true), b = rec(1, nil, nil, id2) }, C, R)
check(p.a == K and not p.g and not p.f and not p.b, "auto fill should use spare copies only")
p = TradeUp.AutoPick({ a = rec(6), b = rec(11, nil, nil, id2) }, C, R)
check((p.a or 0) + (p.b or 0) == K and p.b == math.min(4, K - (p.a or 0)) and (p.a or 0) <= 2, "auto fill should start with copies that cost no star")

----------------------------------------------------------------------
-- Server flow with the real TakeCopies
----------------------------------------------------------------------
local data = { Influencers = { a = rec(12), b = rec(3) }, Discovered = {} }
local function noop() end
local isvSource = fs.readFile("src/server/Services/InfluencerService.luau")
local from = assert(string.find(isvSource, "function InfluencerService.TakeCopies", 1, true))
local to = assert(select(2, string.find(isvSource, "\r?\nend\r?\n", from)))
local ISV = luau.load("local InfluencerService = {}\n" .. string.sub(isvSource, from, to) .. "return InfluencerService", {
	debugName = "TakeCopies",
	injectGlobals = true,
	environment = {
		Config = Config, Vacations = load("Vacations"), plotModels = {}, cancelTweens = noop, afterChange = noop,
		strip = function(...) return ... end,
		getData = function() return data end,
	},
})()
function ISV.AddInfluencer(_: any, newId: string, mutation: string)
	local r = { Uid = "new", Id = newId, Mutation = mutation, Copies = 1 }
	data.Influencers.new = r
	return r, { Duplicate = false }
end
local handler, sent = nil, {}
local remote = { OnServerEvent = { Connect = function(_, fn) handler = fn end }, FireClient = function(_, _, r) sent.result = r end }
local clock = 100
local players = { PlayerRemoving = { Connect = noop } }
local modules = {
	Registry = { InfluencerService = ISV, DataService = { Get = function() return data end, SaveNow = noop } },
	Config = Config, TradeUp = TradeUp, Vacations = load("Vacations"),
	Remotes = { Event = function(n) return if n == "TradeUp" then remote else { FireClient = noop } end },
}
local names = setmetatable({}, { __index = function(_, k) return k end })
local svc = source("src/server/Services/TradeUpService.luau", {
	game = { GetService = function(_, n) return if n == "Players" then players else { Shared = names } end },
	script = { Parent = { Parent = names } },
	require = function(n) return modules[n] end,
	Color3 = roblox.Color3,
	CFrame = roblox.CFrame,
	Random = { new = function() return { NextInteger = function(_, a, b) return math.random(a, b) end } end },
	os = { clock = function() return clock end, time = os.time },
	task = { spawn = function(f, ...) f(...) end },
})
svc:Init()
local plr = { Name = "Tester", Parent = players }
handler(plr, C, R, { a = K - 1, b = 1 })
check(sent.result and sent.result.Rarity == NEXT and sent.result.IsNew == true, "server should grant the next rarity")
check(data.Influencers.a.Copies == 13 - K and data.Influencers.b.Copies == 2 and data.Influencers.new, "exactly the cost taken, 1 influencer given")
sent.result, data.Influencers.new = nil, nil
handler(plr, C, R, { a = 1, b = 2 })
check(sent.result == nil and data.Influencers.a.Copies == 13 - K, "cooldown / too few must not take anything")
data.Influencers.a.Copies = K - 1
clock += 1
handler(plr, C, R, { a = K })
check(sent.result == nil and data.Influencers.a.Copies == K - 1 and not data.Influencers.new, "fake count must not take anything")
data.Influencers = { a = rec(K) }
clock += 1
handler(plr, C, R, { a = K })
check(sent.result and data.Influencers.a == nil and data.Influencers.new, "record with no copies left disappears")

----------------------------------------------------------------------
-- Pure luck: every influencer of the pool drops about equally often, also when some are already known
----------------------------------------------------------------------
local hits, ROUNDS = {}, 4000
for _ = 1, ROUNDS do
	data.Influencers, data.Discovered = { a = rec(K) }, { [top[1]] = true }
	clock += 1
	handler(plr, C, R, { a = K })
	hits[sent.result.Id] = (hits[sent.result.Id] or 0) + 1
end
for _, x in top do
	local share = (hits[x] or 0) / ROUNDS * #top
	check(share > 0.8 and share < 1.2, x .. " does not have an equal chance")
end

----------------------------------------------------------------------
-- Wheel: equal fields, and the winning field really stops under the pointer
----------------------------------------------------------------------
local Wheel = source("src/client/UI/TradeUpWheel.luau", {
	game = { GetService = function() return setmetatable({}, { __index = function() return function() return { WaitForChild = function() return "Config" end } end end }) end },
	script = { Parent = names },
	require = function(n) return if n == "Config" then Config else {} end,
	Color3 = roblox.Color3,
	CFrame = roblox.CFrame,
})
for size = 1, 12 do
	local pool = {}
	for i = 1, size do
		pool[i] = "id" .. i
	end
	local fields = Wheel.Fields(pool)
	check(#fields >= 8 and #fields % size == 0, "uneven wheel for a pool of " .. size)
	for i = 1, #fields do
		for _, kind in { "tip", "stay", "plain" } do
			local what = string.format("wheel %s, field %d of %d", kind, i, #fields)
			local plan = Wheel.Plan(math.random() * 3000, i, #fields, kind, math.random())
			local total = plan.SlowTime + plan.HoldTime + plan.EndTime
			local last, tease = plan.From, nil
			for t = 1 / 60, total + 0.1, 1 / 60 do
				local rot, _, phase = Wheel.At(plan, t)
				check(rot - last < 16 and rot - last > -3, what .. ": the wheel jumps")
				last = rot
				if phase == "hold" then
					tease = tease or Wheel.FieldAt(rot, #fields)
					check(tease == Wheel.FieldAt(rot, #fields), what .. ": flickers on the edge")
				end
			end
			check(Wheel.FieldAt(last, #fields) == i, what .. ": stops on the wrong field")
			check(select(3, Wheel.At(plan, total + 0.01)) == "done", what .. ": never ends")
			check(tease == (if kind == "tip" then i % #fields + 1 elseif kind == "stay" then i else nil), what .. ": hangs over the wrong field")
			check(total > 4 and total < 7.5, what .. ": takes too long or too short")
			check(plan.ZoomAfter < 1.7, what .. ": spins too long before the camera zooms in")
		end
	end
end

print(string.format("%d crate/rarity trade-ups checked, %d failed", pairsTested, failed))
process.exit(if failed > 0 then 1 else 0)
