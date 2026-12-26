-- RoastShow: what a client draws of a roast battle. Runs the real module against small stand-ins for Roblox objects: both
-- figures, bubbles, reactions, nothing left behind. Run from the repo root: `lune run tests/roast_show_test`
-- `lune run tests/roast_show_test dump out.json` writes all parts with the stage in the middle of a hit (for a picture).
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
local function signal()
	local fns = {}
	return { Connect = function(_, f) table.insert(fns, f) end, Fire = function(_, ...) for _, f in fns do f(...) end end }
end
local M = {}
local function new(class: string, name: string?): any
	local self = { _kids = {}, _attrs = {}, _sig = {}, _p = { ClassName = class, Name = name or class } }
	if PARTS[class] then self._p.CFrame = CFrame.new() end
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
function M:GetAttribute(k) return self._attrs[k] end
function M:SetAttribute(k, v) self._attrs[k] = v if self._sig[k] then self._sig[k]:Fire() end end
function M:GetAttributeChangedSignal(k) self._sig[k] = self._sig[k] or signal() return self._sig[k] end
function M:Destroy() self.Parent = nil self._p.Dead = true end

----------------------------------------------------------------------
-- World: floor(x, z) -> height or nil (no floor)
----------------------------------------------------------------------
local clock = 100
local workspace = new("Workspace", "Workspace")
local camera = new("Camera", "Camera")
camera.CFrame = CFrame.new(0, 8, 14)
workspace.CurrentCamera = camera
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

local clientUI = new("Folder", "UI")
module("SpeechBubble", clientUI, "bubble")
local said = {}
local cache: any = {}
local env: any
local players = new("Players", "Players")
players.LocalPlayer = new("Player", "Me")
local services = { Players = players, ReplicatedStorage = replicated, SoundService = new("SoundService", "SoundService") }
local sounds = 0
local frameCF = setmetatable({
	lookAlong = function(at, dir) return CFrame.new(at) * CFrame.Angles(0, math.atan2(-dir.X, -dir.Z), 0) end,
	lookAt = function(from, to) -- Lune's own version is transposed
		local z = (from - to).Unit
		local x = Vector3.yAxis:Cross(z).Unit
		return CFrame.fromMatrix(from, x, z:Cross(x), z)
	end,
}, { __index = CFrame })
env = {
	Vector3 = Vector3, CFrame = frameCF, Color3 = Color3, Enum = Enum, workspace = workspace,
	Instance = { new = function(c) return new(c) end }, UDim2 = roblox.UDim2,
	os = { clock = function() return clock end },
	game = { GetService = function(_, n) return services[n] or error("service " .. n) end },
	require = function(m)
		if m.Name == "SpeechBubble" then
			return {
				new = function() return { Gui = { Enabled = false } } end,
				Show = function(b, text, anchor) b.Gui.Enabled, b.Gui.Adornee = true, anchor table.insert(said, text) end,
				Hide = function(b) b.Gui.Enabled, b.Gui.Adornee = false, nil end,
			}
		elseif m.Name == "Sounds" then
			return { PlayAt = function() sounds += 1 end }
		end
		if cache[m] == nil then
			local e = table.clone(env)
			e.script = m
			cache[m] = luau.load(fs.readFile(m.Path), { debugName = m.Path, environment = e, injectGlobals = true })()
		end
		return cache[m]
	end,
}
module("RoastShow", clientUI, "src/client/UI/RoastShow.luau")
local Plan, Retinue = env.require(shared.RoastPlan), env.require(shared.Retinue)
local Show = env.require(clientUI.RoastShow)
Show.Init()
local folder = workspace:FindFirstChild("RoastFx")
local empty = #folder:GetChildren()

local function named(name: string): { any }
	local out = {}
	for _, m in folder:GetChildren() do if m.Name == name then table.insert(out, m) end end
	return out
end
local function local_(m: any): any return Plan.Stage:PointToObjectSpace(m.PrimaryPart.CFrame.Position) end
local function picture(id: string): string return Retinue.Encode({ { Uid = "a", Id = id, Mutation = "Normal", Copies = 1 } }, nil, 1) end
local s: any = { Phase = "Idle", StartAt = 0, Seed = 12, Round = 0, A = {}, B = {} }
local function run(seconds: number)
	for _ = 1, math.ceil(seconds * 30) do
		clock += 1 / 30
		Show.Update(clock, s)
	end
end
local function phase(name: string)
	s.Phase, s.StartAt = name, clock
end

run(1)
check(#folder:GetChildren() == empty, "drawn although the camera is far away")
camera.CFrame = CFrame.new(Plan.Stage.Position + Vector3.new(0, 12, 40))
run(1)
check(#named("RoastFighter") == 1 and #named("RoastJudge") == 1 and #named("Duckling") == Plan.Ducklings, "Tony waits, the ducks are here")
check(#said == 0, "nobody talks without a battle")
-- the kitchen rivals stand on the ground and are as high as they say
for id, m in Plan.Models do
	local low, high = math.huge, 0
	for _, p in m.Spec.parts do
		local half = (if p.r and math.abs(p.r[3]) > 45 then p.size[1] else p.size[2]) / 2 -- cylinders lie along X
		low, high = math.min(low, p.p[2] - half), math.max(high, p.p[2] + half)
	end
	check(math.abs(low) < 0.35 and math.abs(high - m.Height) < 0.5, ("%s: from %.2f to %.2f"):format(id, low, high))
end

s.A = { Picture = picture("mrfeast") }
s.B = { Picture = "npc:sarge" }
phase("Intro")
run(4)
check(#named("RoastFighter") == 2, "two on stage")
check(#said == 1, "the judge opens")
for round = 1, 3 do
	s.Round = round
	phase("Pick")
	run(2)
	for i, side in { "A", "B" } do
		local kind = ({ "Crit", "Ok", "Meh", "Old" })[(round + i) % 4 + 1]
		s[side].Line, s[side].Kind, s[side].Gain = round * 9 + i, kind, 2
		local before = #said
		phase("Say" .. side)
		run(1)
		check(#said == before + 1 and said[#said] == Plan.Lines[round * 9 + i].Text, "the line is said")
		run(1)
		check(#said == before + 2 and table.find(Plan.Reactions[kind], said[#said]), "the victim answers")
		local burning = false
		for _, d in folder:GetDescendants() do burning = burning or d.ClassName == "Fire" end
		check(burning == (kind == "Crit"), "fire only for a burn")
		run(1.6)
	end
	phase("Score")
	run(2)
end
for _, m in named("RoastFighter") do
	local at = local_(m)
	check(math.abs(at.X) < 8 and math.abs(at.Z) < 4 and math.abs(at.Y - Plan.Top) < 0.5, "a fighter left the place: " .. tostring(at))
end

if process.args[1] == "dump" then
	phase("SayA")
	s.A.Kind = "Crit"
	run(2.1)
	local function decor(file: string, get: (any) -> any): any
		local e = table.clone(env)
		e.script, e.require = { Parent = {} }, get
		return luau.load(fs.readFile("src/server/IslandDecor/" .. file .. ".luau"), { debugName = file, environment = e, injectGlobals = true })()
	end
	local kit = decor("DecorKit", env.require)
	local stage = decor("RoastStage", function(m) return if m then env.require(m) else kit end)(Plan.Stage).Model
	local out = {}
	for _, root in { folder, stage } do
		for _, p in root:GetDescendants() do
			if p:IsA("BasePart") and p.Transparency ~= 1 then
				local weld = p:FindFirstChildOfClass("Weld")
				local cf = Plan.Stage:ToObjectSpace(if weld then weld.Part0.CFrame * weld.C0 else p.CFrame)
				local mesh = p:FindFirstChildOfClass("SpecialMesh")
				local shape = if p.ClassName ~= "Part" then "WedgePart" elseif mesh then "Ellipsoid" elseif p.Shape then p.Shape.Name else "Block"
				table.insert(out, { s = shape, size = { p.Size.X, p.Size.Y, p.Size.Z }, cf = { cf:GetComponents() }, c = "#" .. p.Color:ToHex(), m = p.Material.Name, t = p.Transparency or 0 })
			end
		end
	end
	fs.writeFile(process.args[2], serde.encode("json", out))
end

s.Winner = "A"
phase("End")
run(7)
s.A, s.B, s.Winner = {}, {}, nil
phase("Idle")
run(0.5)
check(#named("RoastFighter") == 1, "only Tony stays")
camera.CFrame = CFrame.new(0, 10, 400)
run(0.1)
check(#folder:GetChildren() == empty, "left behind: " .. #folder:GetChildren())

if failed > 0 then
	print(failed .. " failed")
	process.exit(1)
end
print("roast_show_test: OK")
