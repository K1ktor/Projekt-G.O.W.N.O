-- Runs the real client UI (src/client/Main.client.luau) outside Studio on a tiny fake Roblox and dumps the GUI tree as JSON.
-- Usage: lune run tools/ui-preview/run.luau <scenario> <out.json> [width] [height] [touch]   (see tools/ui-preview/README.md)
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local serde = require("@lune/serde")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local SCENARIO, OUT = process.args[1], process.args[2]
local W, H = tonumber(process.args[3]) or 1024, tonumber(process.args[4]) or 768
local TOUCH = process.args[5] == "touch"
local Vector2, Vector3, UDim2, UDim, Color3, Enum = roblox.Vector2, roblox.Vector3, roblox.UDim2, roblox.UDim, roblox.Color3, roblox.Enum
local NOW = 1_800_000_000

----------------------------------------------------------------------
-- Virtual clock + scheduler
----------------------------------------------------------------------
local clock = 0
local queue: { any } = {}
local function resume(co: thread, ...)
	local ok, err = coroutine.resume(co, ...)
	if not ok then
		print("[error]", err, debug.traceback(co))
	end
end
local function toThread(f)
	return if type(f) == "thread" then f else coroutine.create(f)
end
local fakeTask = {}
function fakeTask.spawn(f, ...)
	local co = toThread(f)
	resume(co, ...)
	return co
end
function fakeTask.delay(t, f, ...)
	local co = toThread(f)
	table.insert(queue, { at = clock + (t or 0), co = co, args = table.pack(...) })
	return co
end
function fakeTask.defer(f, ...)
	return fakeTask.delay(0, f, ...)
end
function fakeTask.wait(t)
	local from = clock
	table.insert(queue, { at = clock + math.max(t or 0, 1 / 60), co = coroutine.running(), args = { n = 0 } })
	coroutine.yield()
	return clock - from
end
function fakeTask.cancel(co)
	for i = #queue, 1, -1 do
		if queue[i].co == co then
			table.remove(queue, i)
		end
	end
end

----------------------------------------------------------------------
-- Signals and instances
----------------------------------------------------------------------
local function newSignal()
	local s = { _h = {} }
	function s.Connect(_, fn)
		local c = { Connected = true, fn = fn }
		function c.Disconnect()
			c.Connected = false
			local i = table.find(s._h, c)
			if i then
				table.remove(s._h, i)
			end
		end
		table.insert(s._h, c)
		return c
	end
	function s.Once(_, fn)
		local c
		c = s:Connect(function(...)
			c.Disconnect()
			fn(...)
		end)
		return c
	end
	function s.Wait()
		local co = coroutine.running()
		s:Once(function(...)
			resume(co, ...)
		end)
		return coroutine.yield()
	end
	function s.Fire(_, ...)
		for _, c in table.clone(s._h) do
			fakeTask.spawn(c.fn, ...)
		end
	end
	return s
end

local GUI = { Frame = 1, TextLabel = 1, TextButton = 1, TextBox = 1, ImageLabel = 1, ImageButton = 1, ScrollingFrame = 1, ViewportFrame = 1, CanvasGroup = 1 }
local PARENTS = {
	TextButton = { "GuiButton" }, ImageButton = { "GuiButton" }, Part = { "BasePart" }, MeshPart = { "BasePart" }, VehicleSeat = { "BasePart" },
	ScreenGui = { "LayerCollector" }, BillboardGui = { "LayerCollector" }, SurfaceGui = { "LayerCollector" },
}
local DEFAULTS = {
	Gui = {
		Visible = true, BackgroundTransparency = 0, BackgroundColor3 = Color3.fromRGB(163, 162, 165), Position = UDim2.new(), Size = UDim2.new(),
		AnchorPoint = Vector2.new(), ZIndex = 1, LayoutOrder = 0, Rotation = 0, ClipsDescendants = false, BorderSizePixel = 1,
		AutomaticSize = Enum.AutomaticSize.None, Active = false, Text = "", TextSize = 14, TextTransparency = 0, TextStrokeTransparency = 1,
		TextStrokeColor3 = Color3.new(), TextColor3 = Color3.new(), TextScaled = false, TextWrapped = false, RichText = false, Font = Enum.Font.SourceSans,
		TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center, TextTruncate = Enum.TextTruncate.None,
		Image = "", ImageColor3 = Color3.new(1, 1, 1), ImageTransparency = 0, CanvasSize = UDim2.new(), CanvasPosition = Vector2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.None, ScrollBarThickness = 12, GroupTransparency = 0,
	},
	UIStroke = { Color = Color3.new(), Thickness = 1, Transparency = 0, Enabled = true, ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual },
	UIGradient = { Color = roblox.ColorSequence.new(Color3.new(1, 1, 1)), Rotation = 0, Enabled = true, Transparency = roblox.NumberSequence.new(0), Offset = Vector2.new() },
	UIScale = { Scale = 1 },
	ColorCorrectionEffect = { Saturation = 0, Brightness = 0, Contrast = 0 },
	VehicleSeat = { SteerFloat = 0, ThrottleFloat = 0 },
	UICorner = { CornerRadius = UDim.new(0, 8) },
	UIPadding = { PaddingTop = UDim.new(), PaddingBottom = UDim.new(), PaddingLeft = UDim.new(), PaddingRight = UDim.new() },
	UIListLayout = { Padding = UDim.new(), FillDirection = Enum.FillDirection.Vertical, HorizontalAlignment = Enum.HorizontalAlignment.Left, VerticalAlignment = Enum.VerticalAlignment.Top, SortOrder = Enum.SortOrder.Name, Wraps = false },
	UIGridLayout = { CellSize = UDim2.fromOffset(100, 100), CellPadding = UDim2.fromOffset(5, 5), FillDirection = Enum.FillDirection.Horizontal, FillDirectionMaxCells = 0, HorizontalAlignment = Enum.HorizontalAlignment.Left, VerticalAlignment = Enum.VerticalAlignment.Top, SortOrder = Enum.SortOrder.Name },
	UITextSizeConstraint = { MinTextSize = 1, MaxTextSize = 100 },
	UISizeConstraint = { MinSize = Vector2.new(), MaxSize = Vector2.new(math.huge, math.huge) },
	UIAspectRatioConstraint = { AspectRatio = 1 },
	ScreenGui = { Enabled = true, DisplayOrder = 0, IgnoreGuiInset = false },
	BillboardGui = { Enabled = true }, SurfaceGui = { Enabled = true },
	Sound = { Volume = 0.5, PlaybackSpeed = 1, TimeLength = 1, TimePosition = 0, IsLoaded = true, IsPlaying = false, SoundId = "" },
	SoundGroup = { Volume = 0.5 },
}
local SIGNALS = { "Activated", "Deactivated", "MouseEnter", "MouseLeave", "MouseButton1Down", "MouseButton1Up", "MouseButton1Click", "InputBegan", "InputEnded", "InputChanged", "FocusLost", "Focused", "ChildAdded", "ChildRemoved", "DescendantAdded", "DescendantRemoving", "Destroying", "AncestryChanged", "Changed", "OnClientEvent", "Ended", "Loaded", "Died", "CharacterAdded", "CharacterRemoving", "PlayerAdded", "PlayerRemoving", "AttributeChanged", "Touched", "Triggered", "PromptShown", "PromptHidden", "PromptTriggered", "RenderStepped", "Heartbeat", "Stepped", "PreRender", "PreSimulation", "PostSimulation", "Completed", "JumpRequest", "LastInputTypeChanged", "Seated", "StateChanged", "MenuOpened", "MenuClosed", "GameInvitePromptClosed", "TouchTap", "PromptButtonHoldBegan", "PromptButtonHoldEnded", "Stopped", "TouchStarted", "TouchEnded", "TouchMoved", "Equipped", "Unequipped", "TouchTapInWorld", "WindowFocused", "WindowFocusReleased", "TextBoxFocused", "ReturnPressedFromOnScreenKeyboard" }
local isSignal = {}
for _, n in SIGNALS do
	isSignal[n] = true
end

local Inst = {}
local methods = {}
local function isInst(v)
	return type(v) == "table" and getmetatable(v) == Inst
end
local function newInst(class: string, name: string?, parent: any?)
	local self = setmetatable({}, Inst)
	rawset(self, "_p", { ClassName = class, Name = name or class })
	rawset(self, "_c", {})
	rawset(self, "_a", {})
	rawset(self, "_s", {})
	if parent then
		self.Parent = parent
	end
	return self
end
local function absolute(self, what: string)
	local p = self._p
	if p.ClassName == "ScreenGui" or p.ClassName == "PlayerGui" then
		return if what == "AbsoluteSize" then Vector2.new(W, H) else Vector2.new()
	end
	local parent = p.Parent
	if not isInst(parent) or not GUI[p.ClassName] then
		return Vector2.new(100, 100)
	end
	local ps, pp = parent.AbsoluteSize, parent.AbsolutePosition
	local sc = 1
	local node = self
	while isInst(node) do
		local s = node:FindFirstChildOfClass("UIScale")
		sc *= if s then s.Scale else 1
		node = node._p.Parent
	end
	local size = Vector2.new(self.Size.X.Scale * ps.X + self.Size.X.Offset * sc, self.Size.Y.Scale * ps.Y + self.Size.Y.Offset * sc)
	if what == "AbsoluteSize" then
		return size
	end
	return Vector2.new(pp.X + self.Position.X.Scale * ps.X + self.Position.X.Offset * sc - self.AnchorPoint.X * size.X, pp.Y + self.Position.Y.Scale * ps.Y + self.Position.Y.Offset * sc - self.AnchorPoint.Y * size.Y)
end
function Inst.__index(self, k)
	local v = rawget(self, "_p")[k]
	if v ~= nil then
		return v
	end
	if methods[k] then
		return methods[k]
	end
	if isSignal[k] then
		local s = rawget(self, "_s")
		s[k] = s[k] or newSignal()
		return s[k]
	end
	local class = rawget(self, "_p").ClassName
	if k == "AbsoluteSize" or k == "AbsolutePosition" then
		return absolute(self, k)
	elseif k == "AbsoluteContentSize" or k == "TextBounds" or k == "AbsoluteCanvasSize" then
		return Vector2.new(100, 40)
	end
	local d = DEFAULTS[class] or (GUI[class] and DEFAULTS.Gui)
	if d and d[k] ~= nil then
		return d[k]
	end
	for _, c in rawget(self, "_c") do
		if c._p.Name == k then
			return c
		end
	end
	return nil
end
function Inst.__newindex(self, k, v)
	local p = rawget(self, "_p")
	if k == "Parent" then
		local old = p.Parent
		if old == v then
			return
		end
		if old then
			local i = table.find(old._c, self)
			if i then
				table.remove(old._c, i)
			end
			old.ChildRemoved:Fire(self)
		end
		p.Parent = v
		if v then
			table.insert(v._c, self)
			v.ChildAdded:Fire(self)
			local a = v
			while a do
				local s = a._s.DescendantAdded
				if s then
					s:Fire(self)
					for _, d in self:GetDescendants() do
						s:Fire(d)
					end
				end
				a = a._p.Parent
			end
		end
	elseif p[k] == v then
		return
	else
		p[k] = v
	end
	local s = rawget(self, "_s")["prop:" .. k]
	if s then
		s:Fire()
	end
end
Inst.__tostring = function(self)
	return self._p.Name
end

function methods.GetChildren(self)
	return table.clone(self._c)
end
function methods.GetDescendants(self)
	local out = {}
	local function walk(n)
		for _, c in n._c do
			table.insert(out, c)
			walk(c)
		end
	end
	walk(self)
	return out
end
function methods.FindFirstChild(self, name, deep)
	for _, c in self._c do
		if c._p.Name == name then
			return c
		end
	end
	if deep then
		for _, c in self._c do
			local r = c:FindFirstChild(name, true)
			if r then
				return r
			end
		end
	end
	return nil
end
function methods.WaitForChild(self, name, timeout)
	local c = self:FindFirstChild(name)
	if c or timeout then
		return c
	end
	while not c do
		fakeTask.wait(0.1)
		c = self:FindFirstChild(name)
	end
	return c
end
function methods.IsA(self, class)
	local c = self._p.ClassName
	if c == class or class == "Instance" or (class == "GuiObject" and GUI[c]) or (class == "GuiBase2d" and (GUI[c] or c == "ScreenGui")) then
		return true
	end
	return PARENTS[c] ~= nil and table.find(PARENTS[c], class) ~= nil
end
function methods.FindFirstChildOfClass(self, class)
	for _, c in self._c do
		if c._p.ClassName == class then
			return c
		end
	end
	return nil
end
function methods.FindFirstChildWhichIsA(self, class)
	for _, c in self._c do
		if c:IsA(class) then
			return c
		end
	end
	return nil
end
function methods.FindFirstAncestorOfClass(self, class)
	local p = self._p.Parent
	while p do
		if p._p.ClassName == class then
			return p
		end
		p = p._p.Parent
	end
	return nil
end
methods.FindFirstAncestorWhichIsA = function(self, class)
	local p = self._p.Parent
	while p do
		if p:IsA(class) then
			return p
		end
		p = p._p.Parent
	end
	return nil
end
function methods.IsDescendantOf(self, other)
	local p = self._p.Parent
	while p do
		if p == other then
			return true
		end
		p = p._p.Parent
	end
	return false
end
function methods.GetFullName(self)
	return (if self._p.Parent then self._p.Parent:GetFullName() .. "." else "") .. self._p.Name
end
function methods.ClearAllChildren(self)
	for _, c in table.clone(self._c) do
		c:Destroy()
	end
end
function methods.Destroy(self)
	self.Destroying:Fire()
	self:ClearAllChildren()
	self.Parent = nil
end
function methods.Clone(self)
	local n = newInst(self._p.ClassName)
	for k, v in self._p do
		if k ~= "Parent" then
			n._p[k] = v
		end
	end
	n._a = table.clone(self._a)
	for _, c in self._c do
		c:Clone().Parent = n
	end
	return n
end
function methods.GetAttribute(self, k)
	return self._a[k]
end
function methods.GetAttributes(self)
	return table.clone(self._a)
end
function methods.SetAttribute(self, k, v)
	if self._a[k] == v then
		return
	end
	self._a[k] = v
	self.AttributeChanged:Fire(k)
	local s = self._s["attr:" .. k]
	if s then
		s:Fire()
	end
end
function methods.GetPropertyChangedSignal(self, k)
	self._s["prop:" .. k] = self._s["prop:" .. k] or newSignal()
	return self._s["prop:" .. k]
end
function methods.GetAttributeChangedSignal(self, k)
	self._s["attr:" .. k] = self._s["attr:" .. k] or newSignal()
	return self._s["attr:" .. k]
end
for _, n in { "Play", "Stop", "Pause", "Resume", "Emit", "CaptureFocus", "ReleaseFocus", "PivotTo", "ScaleTo", "AddTag", "RemoveTag", "Clear", "FireServer" } do
	methods[n] = function() end
end
function methods.GetBoundingBox()
	return roblox.CFrame.new(), Vector3.new(6, 6, 6)
end
methods.GetExtentsSize = function()
	return Vector3.new(6, 6, 6)
end
methods.GetPivot = function()
	return roblox.CFrame.new()
end
methods.HasTag = function()
	return false
end

----------------------------------------------------------------------
-- Services
----------------------------------------------------------------------
local game = newInst("DataModel", "Game")
game.CreatorId, game.PlaceId, game.JobId = 0, 0, ""
local services: { [string]: any } = {}
local function service(name)
	if not services[name] then
		services[name] = newInst(name, name, game)
	end
	return services[name]
end
local workspaceInst = service("Workspace")
workspaceInst.GetServerTimeNow = function()
	return NOW + clock
end
workspaceInst.Raycast = function() end
workspaceInst.BulkMoveTo = function() end
local camera = newInst("Camera", "Camera", workspaceInst)
camera.ViewportSize = Vector2.new(W, H)
camera.CFrame = roblox.CFrame.new()
camera.FieldOfView = 70
camera.WorldToViewportPoint = function()
	return Vector3.new(W / 2, H / 2, 10), true
end
camera.WorldToScreenPoint = camera.WorldToViewportPoint
workspaceInst.CurrentCamera = camera
newInst("Folder", "IceBlocks", workspaceInst)

local Players = service("Players")
local lp = newInst("Player", "Kid123", Players)
lp.UserId = 1
lp.DisplayName = "Kid123"
lp.IsFriendsWith = function()
	return false
end
Players.LocalPlayer = lp
Players.GetPlayers = function()
	return { lp }
end
Players.GetPlayerByUserId = function(_, id)
	return if id == 1 then lp else nil
end
Players.GetUserThumbnailAsync = function()
	return "", true
end
Players.GetNameFromUserIdAsync = function()
	return "Friend"
end
local playerGui = newInst("PlayerGui", "PlayerGui", lp)
newInst("PlayerScripts", "PlayerScripts", lp)

local RunService = service("RunService")
RunService.IsServer = function()
	return false
end
RunService.IsClient = function()
	return true
end
RunService.IsStudio = function()
	return false
end
local renderSteps = {}
RunService.BindToRenderStep = function(_, name, _, fn)
	renderSteps[name] = fn
end
RunService.UnbindFromRenderStep = function(_, name)
	renderSteps[name] = nil
end

local UIS = service("UserInputService")
UIS.TouchEnabled, UIS.KeyboardEnabled, UIS.MouseEnabled, UIS.GamepadEnabled = TOUCH, not TOUCH, not TOUCH, false
UIS.GetFocusedTextBox = function() end
UIS.GetMouseLocation = function()
	return Vector2.new()
end
UIS.IsKeyDown = function()
	return false
end
UIS.GetLastInputType = function()
	return Enum.UserInputType.Keyboard
end
service("GuiService").GetGuiInset = function()
	return Vector2.new(0, 58), Vector2.new()
end
service("CollectionService").GetTagged = function()
	return {}
end
for _, n in { "GetInstanceAddedSignal", "GetInstanceRemovedSignal" } do
	service("CollectionService")[n] = function()
		return newSignal()
	end
end
for _, n in { "BindAction", "BindActionAtPriority", "UnbindAction" } do
	service("ContextActionService")[n] = function() end
end
service("Debris").AddItem = function(_, i, t)
	fakeTask.delay(t or 10, function()
		i:Destroy()
	end)
end
service("ContentProvider").PreloadAsync = function() end
service("SocialService").CanSendGameInviteAsync = function()
	return true
end
service("TextService").GetTextSize = function(_, text, size)
	return Vector2.new(#text * size * 0.55, size)
end

-- Tweens jump to the goal when their (first) run would end; fades and pops therefore show their final state.
service("TweenService").Create = function(_, inst, info, goal)
	local t = newInst("Tween", "Tween")
	local alive = true
	t.PlaybackState = Enum.PlaybackState.Begin
	t.Play = function()
		alive = true
		fakeTask.delay(info.Time + info.DelayTime, function()
			if alive then
				for k, v in goal do
					inst[k] = v
				end
				t.Completed:Fire(Enum.PlaybackState.Completed)
			end
		end)
	end
	t.Cancel = function()
		alive = false
	end
	t.Pause = t.Cancel
	return t
end
service("TweenService").GetValue = function(_, a)
	return a
end
function game.GetService(_, name)
	return service(name)
end

----------------------------------------------------------------------
-- Scripts: real files as ModuleScripts
----------------------------------------------------------------------
local function mount(dir: string, parent: any)
	for _, entry in fs.readDir(dir) do
		local path = dir .. "/" .. entry
		if fs.isDir(path) then
			mount(path, newInst("Folder", entry, parent))
		elseif string.sub(entry, -5) == ".luau" then
			local m = newInst("ModuleScript", (string.gsub(string.gsub(entry, "%.luau$", ""), "%.client$", "")), parent)
			m._path = path
		end
	end
end
local RS = service("ReplicatedStorage")
local shared = newInst("Folder", "Shared", RS)
mount("src/shared", shared)
local client = newInst("Folder", "Client", lp:FindFirstChild("PlayerScripts"))
mount("src/client", client)

local first = newInst("Folder", "Loading", service("ReplicatedFirst"))
mount("src/first", first)
methods.RemoveDefaultLoadingScreen = function() end
game.IsLoaded = function()
	return true
end

local env: any = {}
for k, v in roblox do
	env[k] = v
end
local function lookAt(p)
	return roblox.CFrame.new(p) -- 3D is not drawn, only the position matters
end
env.CFrame = setmetatable({ lookAt = lookAt }, { __index = roblox.CFrame })
env.Instance = { new = function(class, parent)
	return newInst(class, nil, parent)
end }
env.game, env.workspace, env.task = game, workspaceInst, fakeTask
env.tick = function()
	return NOW + clock
end
env.warn = function(...)
	print("[warn]", ...)
end
env._G = {}
-- Lune's two-value constructors repeat the first value at both ends
for name, key in { ColorSequence = "ColorSequenceKeypoint", NumberSequence = "NumberSequenceKeypoint" } do
	env[name] = { new = function(a, b)
		if b ~= nil then
			return roblox[name].new({ roblox[key].new(0, a), roblox[key].new(1, b) })
		end
		return roblox[name].new(a)
	end }
end
env.TweenInfo = { new = function(t, style, dir, rep, rev, delay)
	return { Time = t or 1, EasingStyle = style, EasingDirection = dir, RepeatCount = rep or 0, Reverses = rev or false, DelayTime = delay or 0 }
end }
env.RaycastParams = { new = function()
	return {}
end }
env.OverlapParams = env.RaycastParams
env.typeof = function(v)
	if isInst(v) then
		return "Instance"
	elseif type(v) == "table" and v._h then
		return "RBXScriptSignal"
	end
	return typeof(v)
end
env.os = setmetatable({
	clock = function()
		return clock
	end,
	time = function(t)
		return if t then os.time(t) else math.floor(NOW + clock)
	end,
}, { __index = os })
local rng = 7
local function rand()
	rng = (rng * 1103515245 + 12345) % 2147483648
	return rng / 2147483648
end
local randomObj = {
	NextNumber = function(_, a, b)
		return (a or 0) + ((b or 1) - (a or 0)) * rand()
	end,
	NextInteger = function(_, a, b)
		return a + math.floor(rand() * (b - a + 1))
	end,
	Clone = function(self)
		return self
	end,
}
env.Random = { new = function()
	return randomObj
end }

-- Lune runs code from luau.load outside our coroutines, so every module is preloaded as a plain function here.
local names = {}
for k in env do
	table.insert(names, k)
end
table.insert(names, "script")
table.insert(names, "require")
local function compile(m: any)
	local src = string.gsub("\n" .. fs.readFile(m._path), "\nexport type", "\ntype")
	local tail = if m._path == "src/client/Main.client.luau" then "\n_G.ctx = ctx\n" else ""
	return luau.load("return function(" .. table.concat(names, ",") .. ")" .. string.sub(src, 2) .. tail .. "\nend", { debugName = m._path, injectGlobals = true })()
end
local compiled = {}
for _, root in { shared, client, first } do
	for _, m in root:GetDescendants() do
		if m._path and (root == shared or root == first or m.Parent == client or m.Parent.Name == "UI" or m.Parent.Name == "Weapons" or m.Parent.Name == "Bosses") then
			compiled[m] = compile(m)
		end
	end
end
local loaded = {}
local function run(m: any)
	local args = {}
	for i, n in names do
		args[i] = if n == "script" then m else env[n]
	end
	return compiled[m](table.unpack(args, 1, #names))
end
env.require = function(m)
	if not loaded[m] then
		loaded[m] = { run(m) }
	end
	return loaded[m][1]
end

----------------------------------------------------------------------
-- Boot
----------------------------------------------------------------------
local Config = env.require(shared.Config)
-- influencer portraits: show the sheets from assets/ whether they have an id or not (PORTRAITS=live: as in the game now)
local PREVIEW_SHEET = 900000000
local sheets = env.require(shared.InfluencerIconSheets)
if process.env.PORTRAITS ~= "live" then
	for name in sheets do
		sheets[name] = PREVIEW_SHEET + tonumber(name:sub(6))
	end
end
local Remotes = env.require(shared.Remotes)
local remoteFolder = newInst("Folder", "Remotes", RS)
for _, n in Remotes.EventNames do
	newInst("RemoteEvent", n, remoteFolder)
end
for _, n in Remotes.FunctionNames do
	newInst("RemoteFunction", n, remoteFolder)
end

local S = luau.load(fs.readFile("tools/ui-preview/scenarios.luau"), { debugName = "scenarios", injectGlobals = true })()
local sc = assert(S.Scenarios[SCENARIO], "unknown scenario " .. tostring(SCENARIO))
local api = { Config = Config, Now = NOW, Player = lp, Workspace = workspaceInst, Remotes = remoteFolder, Roblox = roblox, New = newInst, Shared = shared, Require = env.require, Touch = TOUCH, Task = fakeTask }
local snap = S.Snapshot(api, sc.Profile or "mid")
if sc.Snapshot then
	sc.Snapshot(snap, api)
end
remoteFolder.GetSnapshot.InvokeServer = function()
	return snap
end
remoteFolder.RedeemCode.InvokeServer = function()
	return false, "Invalid code"
end

local function step(seconds: number)
	local target = clock + seconds
	while clock < target do
		clock += 1 / 30
		for i = 1, #queue do
			local pick = nil
			for j, q in queue do
				if q.at <= clock and (not pick or q.at < queue[pick].at) then
					pick = j
				end
			end
			if not pick then
				break
			end
			local q = table.remove(queue, pick) :: any
			resume(q.co, table.unpack(q.args, 1, q.args.n))
		end
		for _, n in { "RenderStepped", "Heartbeat", "PreRender", "Stepped" } do
			RunService[n]:Fire(1 / 30)
		end
		for _, fn in renderSteps do
			fn(1 / 30)
		end
	end
end
api.Step = step

-- sc.Loading: "only" = the loading screen while the game never gets ready, "game" = together with the game
if sc.Loading then
	fakeTask.spawn(function()
		run(first.LoadingScreen)
	end)
end
if sc.Loading ~= "only" then
	fakeTask.spawn(function()
		run(client.Main)
	end)
	for _, name in sc.Scripts or {} do -- other LocalScripts that draw on the HUD
		fakeTask.spawn(function()
			run(client[name])
		end)
	end
end
step(1)
api.ctx = env._G.ctx
if sc.Run then
	fakeTask.spawn(sc.Run, api)
end
step(sc.Wait or 1.5)

----------------------------------------------------------------------
-- Dump
----------------------------------------------------------------------
local function col(c)
	return { math.round(c.R * 255), math.round(c.G * 255), math.round(c.B * 255) }
end
local function u2(u)
	return { u.X.Scale, u.X.Offset, u.Y.Scale, u.Y.Offset }
end
local function v2(v)
	return { math.min(v.X, 1e6), math.min(v.Y, 1e6) }
end
local function ud(u)
	return { u.Scale, u.Offset }
end
local function dump(n)
	local c = n._p.ClassName
	local o: any = { k = c, n = n._p.Name }
	if GUI[c] then
		if not n.Visible then
			return nil
		end
		o.pos, o.size, o.ap, o.z, o.lo = u2(n.Position), u2(n.Size), v2(n.AnchorPoint), n.ZIndex, n.LayoutOrder
		o.bg, o.bt, o.rot, o.auto, o.clip = col(n.BackgroundColor3), n.BackgroundTransparency, n.Rotation, n.AutomaticSize.Name, n.ClipsDescendants or c == "ScrollingFrame"
		if string.sub(c, 1, 4) == "Text" then
			local text, tc = n.Text, n.TextColor3
			if c == "TextBox" and text == "" then
				text, tc = n.PlaceholderText or "", n.PlaceholderColor3 or Color3.fromRGB(180, 180, 180)
			end
			o.text, o.ts, o.tc, o.tt, o.font = text, n.TextSize, col(tc), n.TextTransparency, n.Font.Name
			o.st, o.sc, o.scaled, o.wrap, o.rich = n.TextStrokeTransparency, col(n.TextStrokeColor3), n.TextScaled, n.TextWrapped, n.RichText
			o.xa, o.ya, o.trunc = n.TextXAlignment.Name, n.TextYAlignment.Name, n.TextTruncate.Name
		elseif string.sub(c, 1, 5) == "Image" then
			o.img, o.ic, o.it = tostring(n.Image), col(n.ImageColor3), n.ImageTransparency
			if n.ImageRectSize and n.ImageRectSize.X > 0 then
				o.rect = { n.ImageRectOffset.X, n.ImageRectOffset.Y, n.ImageRectSize.X, n.ImageRectSize.Y }
			end
		elseif c == "ScrollingFrame" then
			o.canvas, o.cpos, o.acs, o.sbt = u2(n.CanvasSize), v2(n.CanvasPosition), n.AutomaticCanvasSize.Name, n.ScrollBarThickness
		elseif c == "CanvasGroup" then
			o.gt = n.GroupTransparency
		end
	elseif c == "UIStroke" then
		o.c, o.w, o.t, o.border, o.on = col(n.Color), n.Thickness, n.Transparency, n.ApplyStrokeMode.Name == "Border", n.Enabled
	elseif c == "UIGradient" then
		o.on, o.rot, o.keys, o.tkeys = n.Enabled, n.Rotation, {}, {}
		for _, k in n.Color.Keypoints do
			table.insert(o.keys, { k.Time, col(k.Value) })
		end
		for _, k in n.Transparency.Keypoints do
			table.insert(o.tkeys, { k.Time, k.Value })
		end
	elseif c == "UIScale" then
		o.s = n.Scale
	elseif c == "UICorner" then
		o.r = ud(n.CornerRadius)
	elseif c == "UIPadding" then
		o.t, o.b, o.l, o.r = ud(n.PaddingTop), ud(n.PaddingBottom), ud(n.PaddingLeft), ud(n.PaddingRight)
	elseif c == "UIListLayout" then
		o.pad, o.horiz, o.ha, o.va, o.sort, o.wraps = ud(n.Padding), n.FillDirection.Name == "Horizontal", n.HorizontalAlignment.Name, n.VerticalAlignment.Name, n.SortOrder.Name, n.Wraps
	elseif c == "UIGridLayout" then
		o.cell, o.pad, o.horiz, o.max, o.ha, o.va, o.sort = u2(n.CellSize), u2(n.CellPadding), n.FillDirection.Name == "Horizontal", n.FillDirectionMaxCells, n.HorizontalAlignment.Name, n.VerticalAlignment.Name, n.SortOrder.Name
	elseif c == "UITextSizeConstraint" then
		o.min, o.max = n.MinTextSize, n.MaxTextSize
	elseif c == "UISizeConstraint" then
		o.min, o.max = v2(n.MinSize), v2(n.MaxSize)
	elseif c == "UIAspectRatioConstraint" then
		o.ratio = n.AspectRatio
	elseif c == "ScreenGui" then
		if not n.Enabled then
			return nil
		end
		o.order = n.DisplayOrder
		o.inset = not n.IgnoreGuiInset
	else
		return nil
	end
	o.ch = {}
	if c ~= "ViewportFrame" then
		for _, ch in n._c do
			local d = dump(ch)
			if d then
				table.insert(o.ch, d)
			end
		end
	end
	return o
end
-- emoji -> icon swapping (IconSwap.client) is done by layout.html from this map
local guis = {}
for _, g in playerGui:GetChildren() do
	table.insert(guis, dump(g))
end
local icons = {}
for name, id in env.require(shared.IconAssets) do
	icons[tostring(id)] = name
end
for name, id in sheets do
	icons[tostring(id)] = "../influencer-icons/" .. name
end
fs.writeFile(OUT, serde.encode("json", { w = W, h = H, guis = guis, icons = icons, emoji = env.require(client.UI.Icons).Emoji }))
process.exit(0)
