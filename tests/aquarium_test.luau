-- Aquarium: the tank stands on free ground in every base, fish never leave the water or jump, and the whole server side
-- (moving in and out, names, tapping, feeding) on mocked Roblox APIs.
-- Run from the repo root: lune run tests/aquarium_test
-- Optional: lune run tests/aquarium_test dump.json = parts of the tank and some fish for a preview render.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Game = require("./lib/island_game")
local V3, CF = roblox.Vector3, roblox.CFrame

local failed = 0
local function check(ok: any, msg: string)
	if not ok then
		failed += 1
		print("FAIL " .. msg)
	end
end

local w = Game.new({ Id = "hub", Name = "Hub", Center = V3.zero, HalfX = 900, HalfZ = 340, MinLevel = 0 })
local Fishing, Plan = w.load("CloudFishing"), w.load("Aquarium")

----------------------------------------------------------------------
-- The place: nothing of a fully built base, no circle and no pad may touch it
----------------------------------------------------------------------
do
	local env: any, BasePlan, WorldText = {}, nil :: any, nil :: any
	for k, v in roblox :: any do env[k] = v end
	env.game = { GetService = function() return { Shared = { BasePlan = "BasePlan", WorldText = "WorldText" } } end }
	env.require = function(name) return if name == "WorldText" then WorldText else BasePlan end
	local function run(path: string): any
		return luau.load(luau.compile(fs.readFile(path)), { debugName = path, environment = env })()
	end
	BasePlan, WorldText = run("src/shared/BasePlan.luau"), run("src/shared/WorldText.luau")
	local Builder = run("src/server/BaseBuilder.luau")
	local S, hx, hz = Plan.Size, Plan.Size.X / 2 + 0.1, Plan.Size.Z / 2 + 0.1
	local seen, hits = 0, {}
	local function look(model: any)
		for _, p in model:GetDescendants() do
			if p:IsA("BasePart") then
				seen += 1
				local cf, s = p.CFrame, p.Size
				local r, u, l, c = cf.RightVector, cf.UpVector, cf.LookVector, cf.Position
				local function half(a: string): number
					return (math.abs(r[a]) * s.X + math.abs(u[a]) * s.Y + math.abs(l[a]) * s.Z) / 2
				end
				if math.abs(c.X - Plan.X) < hx + half("X") and math.abs(c.Z - Plan.Z) < hz + half("Z") and c.Y + half("Y") > 0.45 and c.Y - half("Y") < S.Y then
					hits[model.Name .. "/" .. p.Name] = true
				end
			end
		end
	end
	local levels = {}
	for _, up in BasePlan.Upgrades do levels[up.Id] = up.Max end
	for _, up in BasePlan.Upgrades do
		if not Builder.IsComposite(up.Id) then
			for lvl = 1, up.Max do look(Builder.BuildLevel(up.Id, lvl, CF.new(), levels, "Tester").Model) end
		end
	end
	for expand = 0, BasePlan.ById.expand.Max do
		local base = table.clone(levels)
		base.expand = expand
		for _, key in Builder.Composites do look(Builder.BuildComposite(key, CF.new(), base, "Tester").Model) end
	end
	check(seen > 3000, "the test does not see the base")
	for name in hits do check(false, "stands in the aquarium: " .. name) end
	local spots = { Pad5 = { 22.5, 33.75 }, Drop = { 0, 56 } }
	for id, s in BasePlan.Stations do spots["circle " .. id] = { s.X * BasePlan.Scale, s.Z * BasePlan.Scale } end
	for id, s in spots do
		check(math.abs(s[1] - Plan.X) > hx + 2.7 or math.abs(s[2] - Plan.Z) > hz + 2.7, id .. " is too close to the aquarium")
	end
	local prompt = V3.new(Plan.X + Plan.PromptX, 0, Plan.Z - Plan.Size.Z / 2 - 2)
	for id, s in spots do
		check((V3.new(s[1], 0, s[2]) - prompt).Magnitude > 4, "who taps the glass stands on " .. id)
	end
end

----------------------------------------------------------------------
-- Every catch: name, habit, model, size; and it stays in the water, moves without jumps, also when tapped and fed
----------------------------------------------------------------------
local names = {}
for _, n in Plan.Names do
	check(not names[n] and #n <= 20, "name twice or too long: " .. n)
	names[n] = true
end
local used, parts, most = {}, 0, 0
local W = Plan.Water
for id, c in Fishing.ById do
	local habit = Plan.HabitOf(id)
	check(habit, id .. ": no habit")
	used[habit.Id] = true
	for _, kg in c.Kg do
		local R = Plan.Radius(id, kg)
		check(R * 2 <= W.Z, id .. " is too big for the tank")
		for index = 1, 9, 4 do
			local s = Plan.Swimmer({ Id = id, Kg = kg, Name = 1 }, index)
			local T0 = 1.79e9
			local react = { Tap = T0 + 20, TapX = 3, Fed = T0 + 41, FedX = -4.5 }
			local last, fastest, out, turnMost = nil, 0, 0, 0
			for i = 0, 1400 do
				local t = T0 + i * 0.05
				local cf = Plan.At(s, t, react)
				local p = cf.Position
				if p ~= p or math.abs(p.X) > W.X / 2 - R + 0.01 or math.abs(p.Z) > W.Z / 2 - R + 0.01 or p.Y < 0.3 or p.Y > W.Y then out += 1 end
				if last then
					fastest = math.max(fastest, (p - last.Position).Magnitude / 0.05)
				end
				last = cf
			end
			check(out == 0, id .. " leaves the water")
			-- the way across the tank in one second is the most a scared fish needs
			check(fastest < 30, ("%s jumps (%.0f studs/s)"):format(id, fastest))
		end
	end
end
for _, h in Plan.HabitList do check(used[h.Id], "nobody has the habit " .. h.Id) end
do
	local a, b = Plan.Swimmer({ Id = "fluffin", Kg = 1, Name = 1 }, 2), 1.79e9 + 7.25
	check(Plan.At(a, b) == Plan.At(a, b), "the same place on every client")
	-- the curious come to the glass, the shy hide, everybody comes to eat
	for id in Fishing.ById do
		local s = Plan.Swimmer({ Id = id, Kg = Fishing.ById[id].Kg[1], Name = 1 }, 3)
		local junk = s.Habit == "Float" or s.Habit == "Sink"
		local _, asleep = Plan.At(s, 1002, {})
		local tapped = Plan.At(s, 1002, { Tap = 1000, TapX = 0 })
		local fed, still = Plan.At(s, 1004, { Fed = 1000, FedX = 0 })
		if not junk then
			check(asleep or (tapped.Position.Z < -0.5) == not Plan.Habits[s.Habit].Shy or s.R > 1.7, id .. " does not react to the tap")
			check(fed.Position.Y > W.Y - s.R - 0.7 and not still, id .. " does not come to eat")
		end
	end
end

----------------------------------------------------------------------
-- Server
----------------------------------------------------------------------
local saves: { [any]: any } = {}
w.registry.DataService.Get = function(_, p) return saves[p] end
w.registry.DataService.QueuePush = function() end
local loaded: any = {}
w.registry.DataService.Loaded = { Connect = function(_, fn) loaded.fn = fn end }
local plot = w.inst("Model", "Plot")
local base = w.inst("Part", "Base", plot)
base.Size, base.CFrame = V3.new(144, 1, 126), CF.new(500, 0, -200) * CF.Angles(0, math.pi, 0)
w.registry.PlotService = { GetPlot = function(_, p) return if p.Name == "Ann" then plot else nil end }
w.players.GetPlayerByUserId = function(_, id)
	for _, p in w.players.list do if p.UserId == id then return p end end
	return nil
end
local Svc = w.load("AquariumService")
Svc:Init()
Svc:Start()
local remote = w.remote("AquariumAction").OnServerEvent
local tank = Plan.TankCFrame(base.CFrame * CF.new(0, 0.5, 0))
local ann = w.player("Ann", (tank * CF.new(-4, 3, -5)).Position)
local bob = w.player("Bob", (tank * CF.new(2, 3, -6)).Position)
ann.UserId, bob.UserId = 11, 22
saves[ann] = { Fishing = { Log = {} } }
saves[bob] = { Fishing = { Log = { boot = { N = 1, Kg = 1 }, fluffin = { N = 2, Kg = 1 }, goldengold = { N = 1, Kg = 118 }, wifish = { N = 1, Kg = 1 }, ghost = { N = 1, Kg = 1 } } } }
loaded.fn(ann)
loaded.fn(bob)
local function ids(p: any): string
	local out = {}
	for _, f in Plan.Decode(p:GetAttribute("Aquarium")) do table.insert(out, f.Id) end
	return table.concat(out, ",")
end
local function act(p: any, ...: any)
	w.clock += 1
	remote:Fire(p, ...)
end
check(ann:GetAttribute("Aquarium") == nil, "no tank before the first catch")
check(#Plan.Decode(bob:GetAttribute("Aquarium")) == 3 and string.sub(ids(bob), 1, 10) == "goldengold", "an old player starts with the best three: " .. ids(bob))

local function catch(id: string, kg: number)
	local log = saves[ann].Fishing.Log
	local isNew = log[id] == nil
	log[id] = { N = 1, Kg = kg }
	Svc:OnCatch(ann, id, isNew)
end
catch("fluffin", 0.5)
check(ids(ann) == "fluffin" and w.told(ann, "moved into the aquarium"), "the first catch moves in")
catch("fluffin", 1.1)
check(Plan.Decode(ann:GetAttribute("Aquarium"))[1].Kg == 1.1, "a new record shows at once")
catch("boot", 1)
catch("wifish", 1)
catch("cactuna", 1)
check(ids(ann) == "fluffin,boot,wifish", "three places at first")
act(ann, "Toggle", "cactuna")
check(ids(ann) == "fluffin,boot,wifish" and w.told(ann, "full"), "full is full")
act(ann, "Toggle", "boot")
act(ann, "Toggle", "cactuna")
check(ids(ann) == "fluffin,wifish,cactuna", "swapped")
act(ann, "Toggle", "goldengold")
act(ann, "Toggle", "nonsense")
act(ann, "Toggle", 5)
act(ann, "Toggle", { 1 })
act(ann, "Toggle")
check(ids(ann) == "fluffin,wifish,cactuna", "only what was caught")
local before = saves[ann].Aquarium.Fish[1].Name
act(ann, "Rename", "fluffin")
act(ann, "Rename", "boot")
local list = saves[ann].Aquarium.Fish
check(list[1].Name ~= before and list[1].Name ~= list[2].Name and list[1].Name ~= list[3].Name, "a new name, never one from the same tank")
for _, id in { "fluffin", "wifish", "cactuna" } do act(ann, "Toggle", id) end
check(ann:GetAttribute("Aquarium") == "", "an empty tank stays")
act(bob, "Tap", 11, 0)
check(ann:GetAttribute("AquariumTap") == nil, "nobody to tap at")
loaded.fn(ann)
check(ann:GetAttribute("Aquarium") == "", "and is not filled again at the next visit")
local n = 0
for id in Fishing.ById do
	n += 1
	if n <= 25 then catch(id, Fishing.ById[id].Kg[2]) end
end
local caught = Plan.Caught(saves[ann].Fishing.Log)
check(#saves[ann].Aquarium.Fish == Plan.Slots(saves[ann].Fishing.Log) and Plan.Slots(saves[ann].Fishing.Log) >= 5, "more kinds, more places: " .. caught)
for id in Fishing.ById do saves[ann].Fishing.Log[id] = { N = 1, Kg = 1 } end
check(Plan.Slots(saves[ann].Fishing.Log) == #Plan.Needs, "all places")

-- broken saves
check(#Plan.Clean("x", {}) == 0 and #Plan.Clean({ 1, { Id = 3 }, { Id = "boot" } }, {}) == 0, "broken saves are cleaned")
check(Plan.Clean({ { Id = "boot", Name = 999 }, { Id = "boot", Name = 2 } }, { boot = { Kg = 1 } })[1].Name == 1, "unknown name, twice the same")

-- tapping and feeding
act(bob, "Tap", 11, 2)
local tap = ann:GetAttribute("AquariumTap")
check(type(tap) == "string" and string.find(tap, ";2.0;Bob", 1, true), "a guest taps")
act(bob, "Tap", 11, 5)
check(ann:GetAttribute("AquariumTap") == tap, "not all the time")
w.clock += Plan.TapRest
act(bob, "Tap", 11, 900)
check(string.find(ann:GetAttribute("AquariumTap"), ";8.2;", 1, true), "x stays on the glass")
act(bob, "Feed", 11, -3)
local fed = ann:GetAttribute("AquariumFed")
check(fed, "a guest feeds")
act(ann, "Feed", 11, -3)
check(ann:GetAttribute("AquariumFed") == fed and w.told(ann, "chewing"), "not hungry")
w.clock += Plan.FeedRest
for _, bad in { { "Feed", 11 }, { "Feed", "11", 1 }, { "Feed", 11, 0 / 0 }, { "Feed", 99, 1 } } do act(bob, table.unpack(bad)) end
w.move(bob, (tank * CF.new(0, 3, -60)).Position)
act(bob, "Feed", 11, 0)
check(ann:GetAttribute("AquariumFed") == fed, "nonsense and far away")
check(Svc.DevShow(Svc, ann) and #Plan.Decode(ann:GetAttribute("Aquarium")) == 6, "dev console")
check(w.warnings == 0, "warnings")

----------------------------------------------------------------------
-- Models
----------------------------------------------------------------------
local modelEnv: any = {}
local mods: any = {}
local function model(name: string): any
	if not mods[name] then
		local path = if name == "Aquarium" or name == "CloudFishing" then nil else "src/shared/Models/" .. name .. ".luau"
		mods[name] = if path then luau.load(fs.readFile(path), { debugName = name, environment = modelEnv, injectGlobals = true })() else w.load(name)
	end
	return mods[name]
end
modelEnv.Vector3, modelEnv.CFrame, modelEnv.Color3, modelEnv.Enum, modelEnv.Instance = V3, CF, roblox.Color3, roblox.Enum, roblox.Instance
local namesOf = setmetatable({}, { __index = function(_, k) return k end })
modelEnv.script = { Parent = setmetatable({ Parent = namesOf }, { __index = function(_, k) return k end }) }
modelEnv.require = model
local Models = model("AquariumModels")
local Spec = model("ModelSpec")
local tankSpec = Models.Tank()
check(#tankSpec.parts <= 40, "the tank has too many parts: " .. #tankSpec.parts)
for _, p in tankSpec.parts do
	for i, axis in { "X", "Y", "Z" } do
		local at = p.p[i]
		check((if i == 2 then at >= 0 and at <= Plan.Size.Y else math.abs(at) <= Plan.Size[axis] / 2 + 0.2), "a part outside of the tank")
	end
end
for id, c in Fishing.ById do
	local R = Plan.Radius(id, c.Kg[2])
	local spec = Models.Fish(id, R, true)
	parts += #spec.parts
	most = math.max(most, #spec.parts)
	local built = Spec.Build(spec)
	check(built.PrimaryPart and #built:GetDescendants() >= #spec.parts, id .. ": no model")
end
print(("tank %d parts, fish %d on average, %d at most"):format(#tankSpec.parts, parts / n, most))

if process.args[1] then
	local out = {}
	local function put(spec: any, origin: any)
		for _, d in Spec.Build(spec, { origin = origin }):GetDescendants() do
			if d:IsA("BasePart") and d.Transparency < 1 then
				local mesh = d:FindFirstChildOfClass("SpecialMesh")
				table.insert(out, { cf = { d.CFrame:GetComponents() }, size = { d.Size.X, d.Size.Y, d.Size.Z }, c = "#" .. d.Color:ToHex(), t = d.Transparency, m = d.Material.Name, s = if mesh then "Ellipsoid" else d.Shape.Name })
			end
		end
	end
	put(tankSpec, CF.new())
	local react = if process.args[2] == "fed" then { Fed = 1000 - 3, FedX = -3 } elseif process.args[2] == "tap" then { Tap = 1000 - 2, TapX = -3 } else {}
	for i, f in { { "goldengold", 118 }, { "duck", 0.4 }, { "boofish", 0 }, { "shroomjelly", 8.8 }, { "skelefin", 1 }, { "boot", 2.4 }, { "underboss", 60 } } do
		local s = Plan.Swimmer({ Id = f[1], Kg = f[2], Name = 1 }, i)
		put(Models.Fish(f[1], s.R, Plan.Giant(f[1], f[2])), CF.new(0, Plan.Stand, 0) * Plan.At(s, 1000, react))
	end
	fs.writeFile(process.args[1], serde.encode("json", out))
end

print(if failed == 0 then "ok   aquarium_test" else failed .. " failed")
process.exit(if failed == 0 then 0 else 1)
