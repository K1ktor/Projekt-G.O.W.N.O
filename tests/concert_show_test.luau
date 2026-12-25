-- ConcertShow: what a client draws of a concert. Runs the real module against small stand-ins for Roblox objects: the band
-- stands on the stage, throws land, nothing is left behind. Run from the repo root: `lune run tests/concert_show_test`
-- `lune run tests/concert_show_test dump out.json` writes all parts in the middle of a show (for a picture).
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
local thrower, root = new("Player", "Zoe"), new("Part", "HumanoidRootPart")
thrower.Character = new("Model", "Zoe")
root.Parent = thrower.Character
players.GetPlayerByUserId = function(_, id) return if id == 7 then thrower else nil end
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
	Instance = { new = function(c) return new(c) end },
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
module("ConcertShow", clientUI, "src/client/UI/ConcertShow.luau")
local Plan, Retinue = env.require(shared.ConcertPlan), env.require(shared.Retinue)
local Show = env.require(clientUI.ConcertShow)
Show.Init()
local folder = workspace:FindFirstChild("ConcertFx")

-- the real stage model only exists on the server: stand-in bars
local map, stage = new("Folder", "Map"), new("Model", "ConcertStage")
map.Parent, stage.Parent = workspace, map
local bars = {}
for i = 1, 9 do
	local b = new("Part", "EqBar_" .. i)
	b.Size, b.CFrame, b.Parent = Vector3.new(1.8, 6, 0.4), Plan.Stage * CFrame.new(-13.2 + i * 2.64, Plan.Top + 3, 7.5), stage
	bars[i] = b
end

local function named(name: string): { any }
	local out = {}
	for _, m in folder:GetChildren() do if m.Name == name then table.insert(out, m) end end
	return out
end
local band = Retinue.Encode({
	{ Uid = "a", Id = "crypto_chad", Mutation = "Normal", Copies = 1 }, { Uid = "b", Id = "mrfeast", Mutation = "Gold", Copies = 2 },
	{ Uid = "c", Id = "tung_tung_tung_sahur", Mutation = "Normal", Copies = 1 }, { Uid = "d", Id = "sad_streamer", Mutation = "Normal", Copies = 1 },
}, nil, 4)
local s: any = { Phase = "Idle", StartAt = 0, Band = band, Seed = 12, Hype = 0 }
local function run(seconds: number)
	for _ = 1, seconds * 30 do
		clock += 1 / 30
		Show.Update(clock, s)
	end
end
local function phase(name: string)
	s.Phase, s.StartAt = name, clock
end

run(1)
check(#folder:GetChildren() == 0, "something is drawn without a concert")
camera.CFrame = CFrame.new(0, 10, 44)
phase("Intro")
run(1)
check(#folder:GetChildren() == 0, "drawn although the camera is far away")
root.CFrame = CFrame.new(Plan.JoinSpot(0.6, 0.4) + Vector3.new(0, 3, 0))
root.Position = root.CFrame.Position
camera.CFrame = CFrame.new(Plan.Stage.Position + Vector3.new(0, 12, -40))
phase("Intro")
run(4)
check(#named("BandMember") == 4, "four on stage")
phase("Show")
s.Hype = 0.9
run(3)
local guitars = 0
for i, m in named("BandMember") do
	local d = Plan.Stage:PointToObjectSpace(m.PrimaryPart.CFrame.Position)
	check(math.abs(d.X) < 13 and d.Z > -9 and d.Z < 7 and d.Y > Plan.Top - 0.1 and d.Y < 6, `member {i} is off the stage: {d}`)
	for _, p in m:GetChildren() do if p.Name == "Guitar" then guitars += 1 end end
end
check(guitars == 5, "one guitar")
check(#named("LittleFan") > 10, "a crowd at 90% hype")
check(#said > 0, "nobody sings")
check(bars[4].Size.Y ~= 6, "the equaliser stands still")
Show.Throw(7, "Tomato", 2, clock)
Show.Throw(7, "Rose", 1, clock)
Show.Throw(7, "Tomato", 9, clock)
Show.Throw(8, "Tomato", 1, clock)
local before = sounds
run(1)
check(sounds == before + 2, "both throws land, strangers' and lost ones don't exist")

if process.args[1] == "dump" then
	Show.Throw(7, "Tomato", 3, clock)
	Show.Throw(7, "Rose", 1, clock + 0.15)
	run(0.4)
	local out = {}
	local function dump(p: any, cf: any)
		if not cf or p.Transparency == 1 then return end
		local mesh = p:FindFirstChildOfClass("SpecialMesh")
		local shape = if p.ClassName ~= "Part" then "WedgePart" elseif mesh then "Ellipsoid" elseif p.Shape then p.Shape.Name else "Block"
		table.insert(out, { s = shape, size = { p.Size.X, p.Size.Y, p.Size.Z }, cf = { cf:GetComponents() }, c = "#" .. p.Color:ToHex(), m = p.Material.Name, t = p.Transparency or 0, sh = true })
	end
	for _, d in folder:GetDescendants() do
		if d:IsA("BasePart") then
			local w = d:FindFirstChildOfClass("Weld")
			local flower = d.Parent ~= folder and d:FindFirstChildOfClass("WeldConstraint")
			dump(d, if w then w.Part0.CFrame * w.C0 elseif flower then d.Parent.CFrame * CFrame.new(0, 1.1, 0) else d.CFrame)
		end
	end
	fs.writeFile(process.args[2], serde.encode("json", out))
end

phase("End")
run(6)
s.Phase = "Idle"
run(0.1)
check(#folder:GetChildren() == 0, "left behind: " .. #folder:GetChildren())
check(bars[4].Size.Y == 6, "the equaliser goes back")

if failed > 0 then
	print(failed .. " failed")
	process.exit(1)
end
print("concert_show_test: OK")
