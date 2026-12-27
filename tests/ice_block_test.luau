-- Frost Peaks ice blocks: loot balance + whole server flow on mocked Roblox APIs.
-- Run from the repo root with Lune: `lune run tests/ice_block_test`
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local process = require("@lune/process")
local V3 = roblox.Vector3

local failed = 0
local function check(ok: any, msg: string)
	if not ok then
		failed += 1
		print("FAIL " .. msg)
	end
end

----------------------------------------------------------------------
-- Mocks
----------------------------------------------------------------------
local clock = 1000
local function signal(): any
	local s = { fns = {} }
	function s:Connect(fn) table.insert(self.fns, fn) end
	function s:Fire(...) for _, fn in self.fns do fn(...) end end
	return s
end
local methods: any = {}
function methods:SetAttribute(k, v) self.attrs[k] = v; self:GetAttributeChangedSignal(k):Fire() end
function methods:GetAttribute(k) return self.attrs[k] end
function methods:GetAttributeChangedSignal(k) self.sig[k] = self.sig[k] or signal(); return self.sig[k] end
function methods:IsA(c) return c == self.ClassName or (c == "BasePart" and self.ClassName == "Part") end
function methods:GetChildren() local out = {} for o in self.kids do table.insert(out, o) end return out end
function methods:GetDescendants() local out = self:GetChildren() for o in self.kids do table.move(o:GetDescendants(), 1, 999, #out + 1, out) end return out end
function methods:FindFirstChild(n) for o in self.kids do if o.Name == n then return o end end return nil end
function methods:FindFirstChildOfClass(c) for o in self.kids do if o.ClassName == c then return o end end return nil end
function methods:IsDescendantOf(a) local p = self.Parent while p do if p == a then return true end p = p.Parent end return false end
function methods:Destroy() self.Parent = nil end
function methods:PivotTo() end
function methods:Emit() end
function methods:AddTag() end
local function inst(class: string): any
	local raw: any = { ClassName = class, Name = class, attrs = {}, kids = {}, sig = {} }
	return setmetatable({}, {
		__index = function(_, k)
			if k == "Position" and raw.CFrame then return raw.CFrame.Position end
			local v = raw[k]
			return if v == nil then methods[k] else v
		end,
		__newindex = function(self, k, v)
			if k == "Parent" then
				if raw.Parent then raw.Parent.kids[self] = nil end
				if v then v.kids[self] = true end
			end
			raw[k] = v
		end,
	})
end

local players = inst("Players")
players.PlayerAdded, players.PlayerRemoving = signal(), signal()
local list: { any } = {}
methods.GetPlayers = function() return table.clone(list) end

local ws = inst("Workspace")
local CENTER = V3.new(-1560, 16, 0)
local ROAD = 26 -- |z| below this is the road
local ground, road = inst("Part"), inst("Part")
ground.Name, road.Name = "Top", "Road"
local wall: any = nil -- something standing at x > this
methods.Raycast = function(_, from, dir)
	if dir.Unit.Y < -0.99 then
		local tall = wall and from.X > wall
		return { Position = V3.new(from.X, if tall then 40 else 16, from.Z), Instance = if tall or math.abs(from.Z) < ROAD then road else ground }
	end
	return nil
end

local iceClick = signal()
local toasts: { [any]: { string } } = {}
local remotes = { Event = function()
	return { OnServerEvent = iceClick, FireClient = function(_, p, text) toasts[p] = toasts[p] or {}; table.insert(toasts[p], text) end }
end }
local registry: any = {}
local stop = {}
local cache: any = {}
local env: any
local function load(name: any): any
	if name == "Registry" then return registry end
	if name == "Remotes" then return remotes end
	if name == "Sounds" then return { PlayAt = function() end } end
	if name == "CrateModels" then return { Build = function() return inst("Model") end, AccentColor = function() return roblox.Color3.new(1, 1, 1) end } end
	if cache[name] == nil then
		cache[name] = luau.load(fs.readFile("src/shared/" .. name .. ".luau"), { debugName = name, environment = env, injectGlobals = true })()
	end
	return cache[name]
end
local names = setmetatable({}, { __index = function(_, k) return k end })
local replicated = setmetatable({}, { __index = function() return names end })
local services: any = {
	Players = players,
	ReplicatedStorage = replicated,
	TweenService = { Create = function() return { Play = function() end } end },
	Debris = { AddItem = function(_, p) p:Destroy() end },
}
env = {
	Color3 = roblox.Color3, Vector3 = V3, Vector2 = roblox.Vector2, CFrame = roblox.CFrame, Enum = roblox.Enum, UDim2 = roblox.UDim2,
	TweenInfo = { new = function() end }, ColorSequence = roblox.ColorSequence, NumberSequence = roblox.NumberSequence, NumberSequenceKeypoint = roblox.NumberSequenceKeypoint, NumberRange = roblox.NumberRange,
	script = { Parent = setmetatable({ Parent = names }, { __index = function(_, k) return k end }) },
	require = load, workspace = ws,
	typeof = function(v) return if type(v) == "table" and v.ClassName then "Instance" else typeof(v) end,
	os = setmetatable({ clock = function() return clock end }, { __index = os }),
	task = {
		wait = function() error(stop) end,
	},
	game = { GetService = function(_, n) return services[n] end },
	Instance = { new = inst },
	Random = { new = function()
		return { NextNumber = function(_, a, b) return a + math.random() * (b - a) end }
	end },
	RaycastParams = { new = function() return {} end },
	warn = function(...) failed += 1; print("WARN", ...) end,
}
local Config = load("Config")
local S = Config.IceBlocks

----------------------------------------------------------------------
-- Balance: bigger ice = better loot, all of it between Frost's own free crates and the void
----------------------------------------------------------------------
local function crateValue(id: string): number
	local sum, weight = 0, 0
	for rarity, w in Config.Crates[id].Odds do
		local pool, avg = Config.CratePool(id, rarity), 0
		for _, inf in pool do
			avg += inf.Income / #pool
		end
		sum += w * avg
		weight += w
	end
	return sum / weight
end
local function average(weights: { [string]: number }): number
	local sum, total = 0, 0
	for id, w in weights do
		sum += w * crateValue(id)
		total += w
	end
	return sum / total
end
local frost, lava = average(Config.BiomeCrates.frost), average(Config.BiomeCrates.lava)
local perMinute, value, previous = 0, 0, 0
for _, kind in S.Kinds do
	for id in kind.Crates do
		check(Config.Crates[id] and not Config.Crates[id].RobuxProduct and not Config.Crates[id].RequiresRebirths, "bad crate " .. id)
	end
	local v = average(kind.Crates)
	check(v > previous, kind.Id .. " must be worth more than the smaller one")
	previous = v
	local rate = kind.Count * 60 / kind.Respawn
	perMinute += rate
	value += rate * v
	print(("%s: %.0f/s average income (frost map crate %.0f, lava %.0f), max %.1f per minute"):format(kind.Id, v, frost, lava, rate))
end
print(("all ice: %.0f/s per crate, max %.1f crates per minute"):format(value / perMinute, perMinute))
check(value / perMinute > frost, "ice must pay more than picking crates up on the same island")
check(value / perMinute < lava, "ice must pay less than the next island")

----------------------------------------------------------------------
-- Server flow
----------------------------------------------------------------------
local spawned: { any } = {}
local cratePoints = { V3.new(-1560, 16, 200), V3.new(-1700, 16, -200) }
registry.MapService = {
	GetZones = function() return { { Id = "hub", Center = V3.new(0, 0, 0), HalfX = 500, HalfZ = 400 }, { Id = "frost", Center = CENTER, HalfX = 520, HalfZ = 380 } } end,
	GetZoneAt = function(_, p) return if math.abs(p.X - CENTER.X) < 520 then { Id = "frost" } else nil end,
	GetCrateSpawnPoints = function() return table.clone(cratePoints) end,
}
registry.CrateService = {
	GetActiveCrates = function() return {} end,
	SpawnMapCrate = function(_, id, pos, opts) table.insert(spawned, { Id = id, Pos = pos, Opts = opts }) end,
}
local knocked: any = {}
registry.CombatService = { IsKnocked = function(_, p) return knocked[p] == true end }

local function newPlayer(name: string): any
	local p = inst("Player")
	p.DisplayName, p.Parent = name, players
	local char, root, hum = inst("Model"), inst("Part"), inst("Humanoid")
	root.Name, root.Parent, root.CFrame = "HumanoidRootPart", char, roblox.CFrame.new(-1560, 19, 0)
	hum.Parent, hum.Health = char, 100
	p.UserId = #list + 1
	p.Character = char
	table.insert(list, p)
	players.PlayerAdded:Fire(p)
	return p
end
local Svc = luau.load(fs.readFile("src/server/Services/IceBlockService.luau"), { debugName = "IceBlockService", environment = env, injectGlobals = true })()
Svc:Init()
pcall(Svc.Start, Svc)

local function run(seconds: number)
	for _ = 1, seconds do
		clock += 1
		Svc._step()
	end
end
local function find(id: string): any
	for _, b in Svc.GetBlocks() do
		if b.Id == id then return b end
	end
	return nil
end
local function healthAt(pos): number?
	for _, b in Svc.GetBlocks() do
		if (b.Position - pos).Magnitude < 0.1 then return b.Health end
	end
	return nil
end
local function stand(p, pos)
	p.Character:FindFirstChild("HumanoidRootPart").CFrame = roblox.CFrame.new(pos + V3.new(0, 3, 0))
end
local function modelAt(pos): any
	for _, m in ws:FindFirstChild("IceBlocks"):GetChildren() do
		if m.PrimaryPart and (m.PrimaryPart.Position - pos) * V3.new(1, 0, 1) == V3.zero then return m end
	end
	return nil
end
-- n clicks at a human speed of 5 per second
local function click(p, pos, n: number)
	for _ = 1, n do
		clock += 0.2
		iceClick:Fire(p, modelAt(pos))
	end
end

run(20)
check(#Svc.GetBlocks() == 8, "8 blocks on the island, got " .. #Svc.GetBlocks())
for i, b in Svc.GetBlocks() do
	check(math.abs(b.Position.Z) > ROAD + 4, "block on the road")
	check(math.abs(b.Position.X - CENTER.X) < 500 and math.abs(b.Position.Z) < 360, "block off the island")
	for _, c in cratePoints do
		check((c - b.Position).Magnitude > 18, "block on a crate spawn")
	end
	for j, o in Svc.GetBlocks() do
		check(i == j or (o.Position - b.Position).Magnitude > 44, "blocks too close")
	end
end

local ann, bob = newPlayer("Ann"), newPlayer("Bob")
ann:SetAttribute("Zone", "hub")
check(not toasts[ann], "no hint on other islands")
ann:SetAttribute("Zone", "frost")
ann:SetAttribute("Zone", "hub")
ann:SetAttribute("Zone", "frost")
check(#toasts[ann] == 1, "hint once")

-- small block
local pos = find("small").Position
stand(ann, pos + V3.new(30, 0, 0))
click(ann, pos, 1)
check(healthAt(pos) == 12, "out of reach")
stand(ann, pos + V3.new(8, 0, 0))
for _, junk in { "x", 5, false } do iceClick:Fire(ann, junk) end
iceClick:Fire(ann, ann)
check(healthAt(pos) == 12, "junk from the client is ignored")
knocked[ann] = true
click(ann, pos, 1)
check(healthAt(pos) == 12, "not while knocked")
knocked[ann] = nil
click(ann, pos, 11)
check(healthAt(pos) == 1 and #spawned == 0, "11 clicks are not enough")
local m = modelAt(pos)
check(m:GetAttribute("Hits") == 11 and m:GetAttribute("HitBy") == ann.UserId, "others are told to shake it")
click(ann, pos, 1)
check(healthAt(pos) == nil and #spawned == 1, "12th click breaks it")
check(spawned[1].Opts.Owner == ann and spawned[1].Opts.FromSky == false and (spawned[1].Pos - pos).Magnitude < 0.1, "crate is Ann's and lies where the ice was")
run(80)
check(#Svc.GetBlocks() == 7, "break before the next one")
run(30)
check(#Svc.GetBlocks() == 8, "a new block comes back")

-- two players: most clicks win, not the last one
pos = find("big").Position
stand(ann, pos + V3.new(10, 0, 0))
stand(bob, pos + V3.new(-10, 0, 0))
click(bob, pos, 20)
click(ann, pos, 15)
check(#spawned == 2 and spawned[2].Opts.Owner == bob, "most clicks win")
check(string.find(toasts[ann][#toasts[ann]], "Bob smashed the most", 1, true), "Ann is told why")

-- the leader left: the crate goes to who is still here
pos = find("big").Position
stand(ann, pos + V3.new(10, 0, 0))
stand(bob, pos + V3.new(-10, 0, 0))
click(bob, pos, 20)
table.remove(list, 2)
bob.Parent = nil
click(ann, pos, 15)
check(#spawned == 3 and spawned[3].Opts.Owner == ann, "player who left can't win")

-- autoclicker, refreeze
pos = find("giant").Position
stand(ann, pos + V3.new(20, 0, 0))
for _ = 1, 500 do -- 5 s of 100 clicks per second
	clock += 0.01
	iceClick:Fire(ann, modelAt(pos))
end
local taken = 120 - (healthAt(pos) :: number)
check(taken >= 38 and taken <= 5 * S.ClicksPerSecond + 5, "autoclicker is capped, took " .. taken)
run(S.RefreezeAfter - 2)
check(healthAt(pos) < 120, "still damaged")
run(4)
check(healthAt(pos) == 120 and modelAt(pos):GetAttribute("Hits") == 0, "refreezes when left alone")

-- no room: nothing spawns and nothing breaks
stand(ann, pos + V3.new(12, 0, 0))
click(ann, pos, 120)
check(#spawned == 4 and find("giant") == nil, "giant breaks")
registry.MapService.GetZones = function() return {} end
run(450)
check(find("giant") == nil, "no free place: keeps waiting")
registry.MapService.GetZones = function() return { { Id = "frost", Center = CENTER, HalfX = 520, HalfZ = 380 } } end
wall = CENTER.X -- the east half is full of props
run(10)
check(find("giant") and find("giant").Position.X < wall - 12, "comes back on the free half")
check(string.find(toasts[ann][#toasts[ann]], "GIANT", 1, true), "players on the island hear about the giant")

-- dev console: a full fresh set right now, the giant next to whoever asked
wall = nil
for _ = 1, 20 do
	local me = CENTER + V3.new(math.random(-480, 480), 3, math.random(-340, 340))
	local old = find("giant").Position
	stand(ann, old + V3.new(12, 0, 0))
	click(ann, old, 3)
	check(find("giant").Health < find("giant").MaxHealth, "giant is damaged before the reset")
	stand(ann, me)
	check(Svc.ForceSpawn(me) == 8 and #Svc.GetBlocks() == 8, "ForceSpawn gives all 8 blocks")
	for _, b in Svc.GetBlocks() do
		check(b.Health == b.MaxHealth, "fresh blocks are whole")
	end
	local g = find("giant").Position
	check(math.abs(g.X - CENTER.X) <= 492.1 and math.abs(g.Z) <= 352.1, "forced giant stays on the island")
	check((V3.new(g.X, 0, g.Z) - V3.new(me.X, 0, me.Z)).Magnitude <= 80.1, "forced giant is close")
end
check(Svc:ForceSpawn(V3.new(0, 16, 0)) == 8, "works from another island and with ':'")

if failed > 0 then
	print(failed .. " checks failed")
	process.exit(1)
end
print("ice_block_test OK")
