-- Texts in the 3D world: when a board can be read, which labels stay when they would cover each other, details up close,
-- and the marker of a waypoint above the label of its target (Shared/WorldText, WorldLabels.client, UI/Waypoint).
-- Run from the repo root: `lune run tests/world_text_test`
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local V3, V2, CF, UD2 = roblox.Vector3, roblox.Vector2, roblox.CFrame, roblox.UDim2

local failed = 0
local function check(ok: any, msg: string)
	if not ok then
		failed += 1
		print("FAIL " .. msg)
	end
end

----------------------------------------------------------------------
-- Fake Roblox
----------------------------------------------------------------------
local clock = 0
local tagged: { any } = {}
local M: any = {}
local GUI = { TextLabel = true, Frame = true }
local function new(class: string, name: string?, parent: any?): any
	local raw: any = { ClassName = class, Name = name or class, _kids = {}, _attrs = {}, Enabled = true, Visible = true }
	if class == "BillboardGui" then
		raw.StudsOffset, raw.StudsOffsetWorldSpace, raw.SizeOffset, raw.Size = V3.zero, V3.zero, V2.zero, UD2.new()
	end
	local o = setmetatable({ _p = raw }, {
		__index = function(self, k)
			local v = self._p[k]
			if v == nil then v = M[k] end
			return v
		end,
		__newindex = function(self, k, v)
			if k == "Parent" then
				local old = self._p.Parent
				if old then table.remove(old._kids, table.find(old._kids, self)) end
				if v then table.insert(v._kids, self) end
			end
			self._p[k] = v
		end,
	})
	if parent then o.Parent = parent end
	return o
end
function M:IsA(c) return self.ClassName == c or (c == "GuiObject" and GUI[self.ClassName] == true) or (c == "BasePart" and self.ClassName == "Part") end
function M:GetChildren() return table.clone(self._kids) end
function M:GetDescendants()
	local out = {}
	for _, c in self._kids do
		table.insert(out, c)
		for _, d in c:GetDescendants() do table.insert(out, d) end
	end
	return out
end
function M:FindFirstChild(n) for _, c in self._kids do if c.Name == n then return c end end return nil end
function M:WaitForChild(n) return self:FindFirstChild(n) or error("no child " .. n) end
function M:GetAttribute(k) return self._attrs[k] end
function M:SetAttribute(k, v) self._attrs[k] = v end
function M:AddTag() table.insert(tagged, self) end
function M:HasTag() return table.find(tagged, self) ~= nil end
function M:Destroy()
	local i = table.find(tagged, self)
	if i then table.remove(tagged, i) end
	self.Parent = nil
end

local camera = new("Camera")
camera.ViewportSize, camera.FieldOfView, camera.CFrame = V2.new(1000, 700), 70, CF.new(0, 0, 0)
function camera.WorldToViewportPoint(_, at) -- looks along -Z from its position
	local d = at - camera.CFrame.Position
	local depth = -d.Z
	local scale = 700 / (2 * math.max(depth, 0.1) * math.tan(math.rad(35)))
	return V3.new(500 + d.X * scale, 350 - d.Y * scale, depth)
end
local world = new("Workspace")
world.CurrentCamera = camera
local me = new("Player", "Me")
new("PlayerGui", "PlayerGui", me)
me.Character = new("Model", "Me", world)
local root = new("Part", "HumanoidRootPart", me.Character)
root.Position = V3.new(0, 0, -10)

local heartbeats: { () -> () } = {}
local shared = new("Folder", "Shared", new("ReplicatedStorage"))
local uiFolder = new("Folder", "UI")
new("ModuleScript", "WorldText", shared)
new("ModuleScript", "Theme", uiFolder)
local services: any = {
	Players = { LocalPlayer = me }, ReplicatedStorage = shared.Parent, Workspace = world, UserInputService = { TouchEnabled = false },
	RunService = { Heartbeat = { Connect = function(_, fn)
		table.insert(heartbeats, fn)
		return { Disconnect = function() table.remove(heartbeats, table.find(heartbeats, fn)) end }
	end } },
	CollectionService = {
		GetTagged = function() return table.clone(tagged) end,
		GetInstanceAddedSignal = function() return { Connect = function() end } end,
		GetInstanceRemovedSignal = function() return { Connect = function() end } end,
	},
}
local STOP = {}
local WorldText: any
local env: any = {}
for k, v in roblox :: any do env[k] = v end
env.Instance = { new = new }
env.workspace = world
env.game = { GetService = function(_, n) return services[n] or error("service " .. n) end }
env.os = { clock = function() return clock end }
env.task = { wait = function() error(STOP) end }
env.typeof = function(v) return if type(v) == "table" and v._p then "Instance" else typeof(v) end
env.script = { Parent = { Theme = uiFolder:FindFirstChild("Theme") } }
env.require = function(m)
	if m.Name == "WorldText" then return WorldText end
	return {
		Colors = { Yellow = roblox.Color3.new(1, 1, 0) },
		Label = function(props)
			local l = new("TextLabel")
			for k, v in props do l[k] = v end
			return l
		end,
	}
end
local function run(path: string): any
	return luau.load(fs.readFile(path), { debugName = path, environment = env, injectGlobals = true })()
end
WorldText = run("src/shared/WorldText.luau")
local P = WorldText.Priority

----------------------------------------------------------------------
-- Boards
----------------------------------------------------------------------
check(WorldText.ReadDistance(12, 2, "SPEAK UP!") < 80, "a small joke sign is only drawn close by")
check(WorldText.ReadDistance(40, 7, "NEON DESERT") > 120, "a big board earlier")
check(WorldText.ReadDistance(20, 6, "ONE\nTWO\nTHREE") < WorldText.ReadDistance(20, 6, "ONE"), "three lines are smaller than one")
check(WorldText.ReadDistance(500, 200, "A") <= 260, "never across the whole map")
do
	local sign = new("SurfaceGui", "SurfaceGui", new("Part"))
	sign.Parent.Size, sign.Face = V3.new(1, 6, 30), roblox.Enum.NormalId.Left
	WorldText.Sign(sign, "HELLO")
	check(sign.MaxDistance == WorldText.ReadDistance(30, 6, "HELLO"), "a side face uses the depth of the part")
end

----------------------------------------------------------------------
-- Labels
----------------------------------------------------------------------
-- a label like the one over a crate: a name and a detail line standing on the bottom edge
local function thing(at: any, priority: number): (any, any)
	local part = new("Part", "Root", new("Model", "Thing", world))
	part.Position, part.Parent.PrimaryPart = at, part
	local bb = new("BillboardGui", "Label", part)
	bb.Size, bb.SizeOffset, bb.MaxDistance = UD2.fromOffset(200, 60), V2.new(0, 0.5), 100
	new("TextLabel", "Name", bb)
	WorldText.Detail(new("TextLabel", "Detail", bb), 30)
	WorldText.Detail(new("TextLabel", "HowTo", bb), 30, true)
	WorldText.Label(bb, priority, false, 28)
	return bb, part
end
local function shown(bb: any): boolean return bb.MaxDistance > 1 end
-- one pass of the client script; a fresh start keeps the real distances (FullDistance)
local function look()
	local ok, err = pcall(run, "src/client/WorldLabels.client.luau")
	check(not ok and err ~= nil and (err == STOP or tostring(err):find("table")), "client script: " .. tostring(err))
end

local near = thing(V3.new(0, 0, -25), P.Crate)
local behind = thing(V3.new(1, 0, -50), P.Crate)
local aside = thing(V3.new(40, 0, -60), P.Ambient)
local far = thing(V3.new(-90, 0, -160), P.Crate)
me:SetAttribute("Level", 1)
look()
check(shown(near) and not shown(behind), "two in a line: only the near one")
check(shown(aside), "one that covers nobody stays")
check(not shown(far), "beyond its distance")
check(near:FindFirstChild("Detail").Visible and near:FindFirstChild("HowTo").Visible, "details up close, how-to for a beginner")
check(not aside:FindFirstChild("Detail").Visible, "no details from afar")
me:SetAttribute("Level", 20)
look()
check(near:FindFirstChild("Detail").Visible and not near:FindFirstChild("HowTo").Visible, "no how-to for an experienced player")
behind:SetAttribute("Priority", P.Event)
look()
check(shown(behind) and not shown(near), "an event wins with a nearer crate")
behind.Enabled = false
look()
check(shown(near), "a label switched off by its owner takes no room")
check(behind.Enabled == false, "Enabled belongs to the owner")
for _, bb in { near, behind, aside, far } do bb:Destroy() end

-- never two on top of each other, whatever the crowd, and never more than the limit
do
	math.randomseed(4)
	for _ = 1, 40 do
		local items = {}
		for i = 1, 60 do
			local x, y = math.random(0, 900), math.random(0, 600)
			items[i] = { Rect = { X0 = x, Y0 = y, X1 = x + 150, Y1 = y + 40 }, Priority = math.random(1, 5) * 10, Always = false, Distance = math.random(5, 100), Shown = false }
		end
		local n, list = 0, {}
		for item in WorldText.Pick(items, 12) do
			n += 1
			table.insert(list, item.Rect)
		end
		check(n <= 12, "limit")
		for i, a in list do
			for j = i + 1, #list do
				local b = list[j]
				local w, h = math.min(a.X1, b.X1) - math.max(a.X0, b.X0), math.min(a.Y1, b.Y1) - math.max(a.Y0, b.Y0)
				check(w <= 4 or h <= 4, "two labels cover each other")
			end
		end
	end
end

----------------------------------------------------------------------
-- Waypoint
----------------------------------------------------------------------
local Waypoint = run("src/client/UI/Waypoint.luau")
local function beat() clock += 0.1 for _, fn in table.clone(heartbeats) do fn() end end
local function marker(wp: any): any return wp.Marker end
local crate, cratePart = thing(V3.new(0, 0, -80), P.Crate)
local goal = Waypoint.new()
goal:SetTarget(cratePart.Parent, "FREE CRATE")
beat()
look()
check(marker(goal) and goal.Text.Visible and goal.Text.Text == "FREE CRATE  70m", "far away: name and distance")
check(shown(marker(goal)) and not shown(crate), "the marker replaces the label of its target")
cratePart.Position = V3.new(0, 0, -30)
beat()
look()
check(not goal.Text.Visible and shown(marker(goal)), "close by: only the arrow")
check(shown(crate), "and the label of the crate itself")
local a, b = WorldText.ScreenRect(marker(goal), camera, false), WorldText.ScreenRect(crate, camera, true)
check(a.Y1 <= b.Y0 + 1, ("the arrow stands above the label (%d, %d)"):format(a.Y1, b.Y0))

local other = Waypoint.new()
other:SetTarget(function() return nil end, "NOTHING")
cratePart.Position = V3.new(0, 0, -80)
beat()
check(goal.Text.Visible, "a waypoint without a place doesn't take the text away")
other:SetTarget(V3.new(100, 0, -200), "BOSS")
beat()
beat()
check(other.Text.Visible and not goal.Text.Visible, "only the newest waypoint has a text")
other:SetTarget(nil)
beat()
check(goal.Text.Visible, "and the old one gets it back")

print(if failed == 0 then "OK" else failed .. " failed")
process.exit(if failed == 0 then 0 else 1)
