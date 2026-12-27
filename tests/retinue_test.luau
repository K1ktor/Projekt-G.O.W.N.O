-- Retinue (3 best influencers running behind the player). Run from the repo root: `lune run tests/retinue_test`
-- Runs the real Retinue.client against small stand-ins for Roblox objects: who gets drawn, limits,
-- hiding rules, following, floors and gaps. `lune run tests/retinue_test dump out.json` writes a posed scene.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local process = require("@lune/process")
local serde = require("@lune/serde")
local Vector3, CFrame, Color3, Enum = roblox.Vector3, roblox.CFrame, roblox.Color3, roblox.Enum

local failed = 0
local function check(ok: any, msg: string)
	if not ok then
		failed += 1
		print("FAIL " .. msg)
	end
end

----------------------------------------------------------------------
-- Stand-in instances
----------------------------------------------------------------------
local PARTS = { Part = true, WedgePart = true, CornerWedgePart = true }
local rootMoves = 0
local function signal()
	local fns = {}
	return { Connect = function(_, f) table.insert(fns, f) end, Fire = function(_, ...) for _, f in fns do f(...) end end }
end
local M = {}
local function new(class: string, name: string?): any
	local self = { _kids = {}, _attrs = {}, _sig = {}, _p = { ClassName = class, Name = name or class } }
	return setmetatable(self, {
		__index = function(_, k)
			if self._p[k] ~= nil then return self._p[k] end
			if M[k] then return M[k] end
			for _, c in self._kids do if c.Name == k then return c end end
			return nil
		end,
		__newindex = function(me, k, v)
			if k == "Parent" then
				local old = self._p.Parent
				if old then table.remove(old._kids, table.find(old._kids, me)) end
				if v then table.insert(v._kids, me) end
			elseif k == "CFrame" and name == nil and self._p.Name == "Root" then
				rootMoves += 1
			end
			self._p[k] = v
		end,
	})
end
function M:IsA(c) return self.ClassName == c or (c == "BasePart" and PARTS[self.ClassName] == true) end
function M:GetChildren() return table.clone(self._kids) end
function M:GetDescendants()
	local out = {}
	for _, c in self._kids do table.insert(out, c) for _, d in c:GetDescendants() do table.insert(out, d) end end
	return out
end
function M:FindFirstChild(n) for _, c in self._kids do if c.Name == n then return c end end return nil end
function M:WaitForChild(n) return self:FindFirstChild(n) or error("no child " .. n) end
function M:FindFirstChildOfClass(n) for _, c in self._kids do if c.ClassName == n then return c end end return nil end
function M:AddTag() end
function M:GetAttribute(k) return self._attrs[k] end
function M:SetAttribute(k, v) self._attrs[k] = v if self._sig[k] then self._sig[k]:Fire() end end
function M:GetAttributeChangedSignal(k) self._sig[k] = self._sig[k] or signal() return self._sig[k] end
function M:Destroy() self.Parent = nil self._p.Dead = true end

----------------------------------------------------------------------
-- World: floor(x, z) -> height or nil (no floor)
----------------------------------------------------------------------
local clock = 100
local floor: (number, number) -> number? = function() return 0 end
local workspace = new("Workspace", "Workspace")
workspace.Raycast = function(_, from, dir)
	local y = floor(from.X, from.Z)
	if y and y <= from.Y and y >= from.Y + dir.Y then return { Position = Vector3.new(from.X, y, from.Z) } end
	return nil
end
local camera = new("Camera", "Camera")
camera.CFrame = CFrame.new(0, 8, 14)
workspace.CurrentCamera = camera
local plots = new("Folder", "Plots")
plots.Parent = workspace

local players = new("Players", "Players")
players.PlayerAdded, players.PlayerRemoving = signal(), signal()
local everyone = {}
players.GetPlayers = function() return everyone end
local function player(id: number, pos: any): any
	local p = new("Player", "P" .. id)
	p.UserId = id
	local char, root, hum = new("Model", "Char"), new("Part", "HumanoidRootPart"), new("Humanoid", "Humanoid")
	root.Size, root.CFrame, root.Position, root.AssemblyLinearVelocity = Vector3.new(2, 2, 1), CFrame.new(pos), pos, Vector3.zero
	hum.Health, hum.HipHeight = 100, 2
	root.Parent, hum.Parent = char, char
	p.Character = char
	table.insert(everyone, p)
	return p
end

local preRender = signal()
local replicated = new("ReplicatedStorage", "ReplicatedStorage")
local shared = new("Folder", "Shared")
shared.Parent = replicated
local modelsFolder = new("Folder", "Models")
modelsFolder.Parent = shared
local function module(name: string, parent: any, path: string)
	local m = new("ModuleScript", name)
	m.Path = path
	m.Parent = parent
end
for _, f in fs.readDir("src/shared") do
	if f:match("%.luau$") then module(f:gsub("%.luau$", ""), shared, "src/shared/" .. f) end
end
for _, f in fs.readDir("src/shared/Models") do
	if f:match("%.luau$") then module(f:gsub("%.luau$", ""), modelsFolder, "src/shared/Models/" .. f) end
end
local stylesFolder = new("Folder", "InfluencerStyles")
stylesFolder.Parent = modelsFolder
for _, f in fs.readDir("src/shared/Models/InfluencerStyles") do
	module(f:gsub("%.luau$", ""), stylesFolder, "src/shared/Models/InfluencerStyles/" .. f)
end

local cache = {}
local env: any
local function run(path: string, scriptObj: any): any
	local e = table.clone(env)
	e.script = scriptObj
	return luau.load(fs.readFile(path), { debugName = path, environment = e, injectGlobals = true })()
end
local services = { Players = players, ReplicatedStorage = replicated, Workspace = workspace, RunService = { PreRender = preRender } }
env = {
	Vector3 = Vector3, CFrame = CFrame, Color3 = Color3, Enum = Enum, UDim2 = roblox.UDim2, workspace = workspace,
	Instance = { new = function(c) return new(c) end },
	RaycastParams = { new = function() return {} end },
	os = { clock = function() return clock end },
	game = { GetService = function(_, n) return services[n] or error("service " .. n) end },
	require = function(m)
		if cache[m] == nil then cache[m] = run(m.Path, m) end
		return cache[m]
	end,
}
local Config = env.require(shared.Config)
local Retinue = env.require(shared.Retinue)
local ModelLibrary = env.require(modelsFolder.ModelLibrary)

----------------------------------------------------------------------
-- Shared part
----------------------------------------------------------------------
local recs = {}
for i, id in { "the_algorithm", "crypto_chad", "tung_tung_tung_sahur", "sad_streamer" } do
	recs[i] = { Id = id, Mutation = if i == 2 then "Gold" else "Normal", Copies = i }
end
local text = Retinue.Encode(recs)
local back = Retinue.Decode(text)
check(#back == 3 and back[1].Id == "the_algorithm" and back[2].Mutation == "Gold" and back[2].Stars == 2, "encode/decode: " .. text)
check(#Retinue.Decode(nil) == 0 and #Retinue.Decode("") == 0 and #Retinue.Decode("nope|Normal|1") == 0, "bad input gives nobody")
check(Retinue.Encode({}) == "", "empty collection")
local hats = Retinue.Decode(Retinue.Encode({ { Id = "mrfeast", Uid = "u1" }, { Id = "ksy", Uid = "u2" } }, function(uid) return if uid == "u1" then { Hat = "cone" } else nil end))
check(#hats == 2 and hats[1].Wear.Hat == "cone" and hats[2].Wear == nil, "the retinue wears its outfits")
local most, total = 0, 0
for _, inf in Config.InfluencerList do
	local spec, height = Retinue.FigureSpec(ModelLibrary.InfluencerSpec(inf.Id), Config.Retinue.Scale)
	local low = math.huge
	for _, p in spec.parts do
		local r, up = p.r or { 0, 0, 0 }, 0
		local cf = CFrame.Angles(math.rad(r[1]), math.rad(r[2]), math.rad(r[3]))
		local axes = { cf:VectorToWorldSpace(Vector3.new(1, 0, 0)), cf:VectorToWorldSpace(Vector3.new(0, 1, 0)), cf:VectorToWorldSpace(Vector3.new(0, 0, 1)) }
		if p.s == nil or p.s == "Block" then
			for i = 1, 3 do up += math.abs(axes[i].Y) * p.size[i] / 2 end
		elseif p.s == "Cylinder" then
			local a = math.abs(axes[1].Y)
			up = a * p.size[1] / 2 + math.sqrt(math.max(1 - a * a, 0)) * p.size[2] / 2
		else -- ball, ellipsoid, wedge
			for i = 1, 3 do up += (axes[i].Y * p.size[i] / 2) ^ 2 end
			up = math.sqrt(up)
		end
		low = math.min(low, p.p[2] - up)
	end
	check(math.abs(low) < 0.12 and height > 2.4 and height < 7, `{inf.Id}: feet {low}, height {height}`)
	most = math.max(most, #spec.parts)
	total += #spec.parts
end
print(`parts per figure: average {total // #Config.InfluencerList}, most {most}`)

----------------------------------------------------------------------
-- Client
----------------------------------------------------------------------
local me = player(1, Vector3.new(0, 3, 0))
services.Players.LocalPlayer = me
me:SetAttribute("Retinue", text)
run("src/client/Retinue.client.luau", new("LocalScript", "Retinue"))
local holder = workspace:FindFirstChild("RetinueFX")
local function step(seconds: number, vel: any?)
	for _ = 1, math.floor(seconds * 60) do
		clock += 1 / 60
		local r = me.Character.HumanoidRootPart
		r.AssemblyLinearVelocity = vel or Vector3.zero
		if vel then
			r.Position += vel / 60
			camera.CFrame += vel / 60
		end
		preRender:Fire(1 / 60)
	end
end
local function shown(): number return #holder:GetChildren() end
local function rootOf(i: number): any return holder:GetChildren()[i].PrimaryPart.CFrame.Position end

step(1)
check(shown() == 3, `three figures appear, got {shown()}`)
local before = rootMoves
step(2)
check(rootMoves == before, `standing still moves nothing, got {rootMoves - before} writes`)

step(3, Vector3.new(16, 0, 0))
local lead = me.Character.HumanoidRootPart.Position
for i = 1, shown() do
	local d = lead.X - rootOf(i).X
	check(d > 3 and d < 12, `figure {i} runs behind: {d} studs`)
end
if process.args[1] == "dump" then
	local out = {}
	for _, m in holder:GetChildren() do
		local root = m.PrimaryPart
		for _, d in m:GetDescendants() do
			if d:IsA("BasePart") and d ~= root then
				local w = d:FindFirstChildOfClass("Weld")
				local ellipsoid = d:FindFirstChildOfClass("SpecialMesh") ~= nil
				table.insert(out, {
					m = { (root.CFrame * w.C0 + Vector3.new(-lead.X, 0, -lead.Z)):GetComponents() },
					s = if ellipsoid then "Ellipsoid" elseif d.Shape then d.Shape.Name else "Block",
					size = { d.Size.X, d.Size.Y, d.Size.Z }, c = "#" .. d.Color:ToHex(), mat = d.Material.Name, t = d.Transparency,
				})
			end
		end
	end
	fs.writeFile(process.args[2], serde.encode("json", out))
end

-- hiding rules
for name, set in {
	["Viral Run"] = function(on) me:SetAttribute("InViralRun", if on then true else nil) end,
	["Domain Clash"] = function(on) me:SetAttribute("InDomainClash", on) end,
	["stolen influencer"] = function(on) me:SetAttribute("CarryingInfluencer", if on then "x" else nil) end,
	["car"] = function(on) me.Character.Humanoid.SeatPart = if on then new("VehicleSeat") else nil end,
	["dead"] = function(on) me.Character.Humanoid.Health = if on then 0 else 100 end,
	["Effects Off"] = function(on) me:SetAttribute("FxQuality", if on then "Off" else "Full") end,
	["own base"] = function(on)
		for _, p in plots:GetChildren() do p:Destroy() end
		if on then
			local plot, base = new("Model", "Plot"), new("Part", "Base")
			base.CFrame, base.Size = CFrame.new(me.Character.HumanoidRootPart.Position), Vector3.new(96, 1, 72)
			base.Parent, plot.Parent = plot, plots
			plot:SetAttribute("OwnerUserId", 1)
		end
	end,
} do
	set(true)
	step(0.5)
	check(shown() == 0, name .. ": hidden")
	set(false)
	step(1)
	check(shown() == 3, name .. ": back afterwards")
end

-- narrow bridge along X, 4 studs wide, sloping up; nothing on the sides
local z0 = me.Character.HumanoidRootPart.Position.Z
local x0 = me.Character.HumanoidRootPart.Position.X
floor = function(x, z) return if math.abs(z - z0) <= 2 then (x - x0) * 0.3 else nil end
step(3, Vector3.new(16, 4.8, 0))
for i = 1, shown() do
	local p = rootOf(i)
	check(math.abs(p.Z - z0) <= 2, `figure {i} stays on the bridge, z {p.Z - z0}`)
	check(math.abs(p.Y - (p.X - x0) * 0.3) < 1.6, `figure {i} follows the slope, {p.Y - (p.X - x0) * 0.3} off`)
end
floor = function() return 0 end
me.Character.HumanoidRootPart.Position = Vector3.new(500, 3, 0)
camera.CFrame = CFrame.new(500, 8, 14)
step(0.5)
check(shown() == 3 and math.abs(rootOf(1).X - 500) < 12, "teleport: figures appear at the new place")

-- crowd: limits hold, own retinue first
for i = 2, 12 do
	local p = player(i, Vector3.new(500 + i * 5, 3, -10))
	p:SetAttribute("Retinue", text)
	players.PlayerAdded:Fire(p)
end
step(6)
check(shown() == Config.Retinue.Full.Figures, `full limit, got {shown()}`)
me:SetAttribute("FxQuality", "Low")
step(1)
check(shown() == Config.Retinue.Low.Figures, `low limit, got {shown()}`)
me:SetAttribute("FxQuality", "Full")
me:SetAttribute("Retinue", Retinue.Encode({ recs[4] }))
step(1)
local own = 0
for _, m in holder:GetChildren() do if not m.PrimaryPart:FindFirstChildOfClass("BillboardGui") then own += 1 end end
check(own == 1, `own list change rebuilds, got {own}`)
for i = #everyone, 2, -1 do players.PlayerRemoving:Fire(everyone[i]) table.remove(everyone, i) end
check(shown() == 1, "players who left take their figures with them")

if failed > 0 then
	print(failed .. " checks failed")
	process.exit(1)
end
print("retinue: all checks passed")
