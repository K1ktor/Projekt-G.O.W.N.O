-- Influencer closet: items fit every influencer, buying / wearing / losing an influencer, the Lost Hat Box.
-- Run from the repo root: `lune run tests/closet_test`
local fs = require("@lune/fs")
local luau = require("@lune/luau")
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

----------------------------------------------------------------------
-- Models
----------------------------------------------------------------------
local cache, env = {}, nil :: any
local function node(path: string): any
	return setmetatable({ Path = path }, { __index = function(_, k)
		return node(if k == "Parent" then (path:gsub("/[^/]+$", "")) else path .. "/" .. k)
	end })
end
env = {
	Color3 = roblox.Color3, Vector3 = roblox.Vector3, CFrame = roblox.CFrame, Enum = roblox.Enum,
	game = { GetService = function() return { Shared = node("src/shared") } end },
	require = function(m)
		local p = m.Path .. ".luau"
		if cache[p] == nil then
			local e = table.clone(env)
			e.script = m
			cache[p] = luau.load(fs.readFile(p), { debugName = p, environment = e, injectGlobals = true })()
		end
		return cache[p]
	end,
}
local shared = node("src/shared")
local Config, Closet = env.require(shared.Config), env.require(shared.Closet)
local Library, Accessories = env.require(shared.Models.ModelLibrary), env.require(shared.Models.Accessories)

local bySlot: any = { Hat = {}, Face = {}, Buddy = {} }
local seen = {}
for _, item in Closet.List do
	check(not seen[item.Id], item.Id .. ": id used twice")
	seen[item.Id] = true
	check(bySlot[item.Slot] and Accessories.Builders[item.Slot][item.Id], item.Id .. ": has a model in its slot")
	check(item.Price == nil or item.Price > 0, item.Id .. ": price")
	table.insert(bySlot[item.Slot], item.Id)
	local spec = Accessories.ItemSpec(item.Id)
	check(spec and #spec.parts <= 22, `{item.Id}: {spec and #spec.parts} parts`)
end

local function dressed(id: string, wear: any)
	local bare, spec = Library.InfluencerSpec(id), Library.InfluencerSpec(id, wear)
	local hats, top, added = 0, -math.huge, 0
	for _, p in bare.parts do
		if p.g == "head" then top = math.max(top, p.p[2]) end
	end
	for _, p in spec.parts do
		for i = 1, 3 do
			check(p.size[i] > 0 and p.size[i] < 12 and p.p[i] == p.p[i] and math.abs(p.p[i]) < 14, `{id}: {p.n} size/position`)
		end
		if p.n == "Acc" then
			added += 1
			hats += if p.p[2] > top - 1.2 then 1 else 0
			check(p.g == "head", id .. ": outfits move with the head")
			check(p.p[2] > spec.floor + 0.4, `{id}: an accessory lies on the floor`)
		end
	end
	check(added > 0 and hats > 0, id .. ": wears something on top")
end
for n, inf in Config.InfluencerList do
	dressed(inf.Id, { Hat = bySlot.Hat[n % #bySlot.Hat + 1], Face = bySlot.Face[n % #bySlot.Face + 1], Buddy = bySlot.Buddy[n % #bySlot.Buddy + 1] })
	local other = Config.InfluencerList[(n * 37) % #Config.InfluencerList + 1]
	if other ~= inf then
		local id = Config.FusionId({ Id = inf.Id, Mutation = "Normal", Copies = 1 }, { Id = other.Id, Mutation = "Normal", Copies = 1 })
		dressed(id, { Hat = "cone", Face = "nerd", Buddy = "ghost" })
	end
end
local bare = Library.InfluencerSpec("mrfeast")
check(Accessories.Dress(bare, nil) == bare and Accessories.Dress(bare, { Hat = "nope" }) == bare, "nothing to wear changes nothing")

local wear = { Hat = "cone", Buddy = "ghost" }
local back = Closet.Decode(Closet.Encode(wear))
check(back.Hat == "cone" and back.Buddy == "ghost" and back.Face == nil, "encode and decode")
check(Closet.Encode(nil) == "" and Closet.Decode("") == nil and Closet.Decode("ghost,,") == nil, "nothing or nonsense = bare")

----------------------------------------------------------------------
-- Server
----------------------------------------------------------------------
local w = Game.new({ Id = "hub", Name = "Creator Island", MinLevel = 0, Center = V3.new(0, 0, 0), HalfX = 900, HalfZ = 340 })
local saves: any = {}
local plots = 0
w.registry.DataService.Get = function(_, p) return saves[p] end
w.registry.DataService.QueuePush = function() end
w.registry.DataService.SpendCash = function(_, p, n)
	if saves[p].Cash < n then return false end
	saves[p].Cash -= n
	return true
end
w.registry.InfluencerService.RefreshPlot = function() plots += 1 end
local boxAt = V3.new(300, 0, 0)
w.registry.MapService.GetCrateSpawnPoints = function() return { boxAt } end
w.registry.MapService.GetZoneAt = function() return { Id = "hub", Name = "Creator Island" } end
local service, C = w.load("ClosetService"), w.load("Closet")

local function join(name: string, cash: number): (any, any)
	local p = w.player(name, V3.new(-300, 3, 0))
	saves[p] = { Cash = cash, Influencers = { u1 = { Uid = "u1", Id = "mrfeast" }, u2 = { Uid = "u2", Id = "ksy" } } } -- an old save: no Closet
	return p, saves[p]
end
local act = service._action
local a, da = join("A", 700)
check(C.WearOf(da, "u1") == nil and #C.Missing(da) == 8, "old save: nobody wears anything")
act(a, "Buy", "cone", "u1")
check(da.Cash == 200 and C.WearOf(da, "u1").Hat == "cone" and plots == 1, "bought and put on")
act(a, "Buy", "cone", "u1")
check(da.Cash == 200, "never pays twice")
act(a, "Buy", "volcano", "u1")
act(a, "Buy", "ufo", "u1")
act(a, "Buy", "nope", "u1")
check(not C.Owns(da, "volcano") and not C.Owns(da, "ufo") and da.Cash == 200, "no cash / found-only / unknown items")
act(a, "Wear", "u2", "Hat", "cone")
check(C.WearOf(da, "u2").Hat == "cone" and C.WearOf(da, "u1").Hat == "cone", "one item fits everybody")

local b, db = join("B", 0)
act(b, "Wear", "u1", "Hat", "cone")
act(b, "Wear", "nobody", "Hat", nil)
act(b, "Wear", "u1", "Shoes", nil)
act(b, 5, {}, {}, {})
act(b, "Wear", {}, "Hat", 7)
check(C.WearOf(db, "u1") == nil, "can't wear what they don't own")
db.Closet.Owned.cone = true
act(b, "Wear", "u1", "Face", "cone")
check(C.WearOf(db, "u1") == nil, "a hat is no nose")

-- the influencer changes hands: the outfit stays in the closet of its owner
da.Influencers.u2, db.Influencers.stolen = nil, { Uid = "stolen", Id = "ksy" }
check(C.WearOf(db, "stolen") == nil and C.Owns(da, "cone"), "a thief gets them bare")
service._clean(a)
check(da.Closet.Worn.u2 == nil and da.Closet.Worn.u1 and C.Owns(da, "cone"), "only outfits of gone influencers are cleaned")
local c, dc = join("C", 0)
dc.Closet = { Owned = { cone = true }, Worn = { u1 = { Hat = "cone" } } }
act(c, "Wear", "u1", "Hat", nil)
check(dc.Closet.Worn.u1 == nil, "taken off")
for _ = 1, 20 do act(c, "Wear", "u1", "Hat", "cone") act(c, "Wear", "u1", "Hat", nil) end
dc.Closet = 5
service._clean(c)
check(type(dc.Closet.Worn) == "table", "a broken closet is repaired")

----------------------------------------------------------------------
-- Lost Hat Box
----------------------------------------------------------------------
local function boxes(): number
	local n = 0
	for _, m in w.workspace:GetChildren() do if m.Name == "LostHatBox" then n += 1 end end
	return n
end
service._step()
check(boxes() == 0, "no box before its time")
for i = 1, 8 do
	check(service.ForceBox(nil) == "Creator Island" and boxes() == 1, "a forced box lands, never two")
	service._step()
	check(#C.Missing(da) == 9 - i, "nobody close, nobody gets it")
	w.move(a, boxAt + V3.new(3, 2, 0))
	service._step()
	check(#C.Missing(da) == 8 - i and boxes() == 0, `box {i} gives a new item`)
	w.move(a, V3.new(-300, 3, 0))
end
check(w.told(a, "lost a hat box on Creator Island"), "players hear about it")
service.ForceBox(nil)
w.move(a, boxAt)
service._step()
check(w.cash[a] == math.max(C.Box.CashMin, 100 * C.Box.CashSeconds), "everything found = cash")
w.move(a, V3.new(-300, 3, 0))
w.clock += C.Box.Interval + 1
service._step()
check(boxes() == 1, "the next one comes by itself")
w.clock += C.Box.Lifetime + 1
service._step()
check(boxes() == 0, "and leaves when nobody comes")
check(w.warnings == 0, "no warnings")

print(if failed == 0 then "OK" else `{failed} failed`)
process.exit(if failed == 0 then 0 else 1)
