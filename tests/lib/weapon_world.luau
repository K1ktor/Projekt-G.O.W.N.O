-- Tiny fake Roblox for weapon tests (no Studio): real CombatService / DummyService / weapon modules on one side,
-- or the real client UI/Weapons + UI/WeaponFeel + client weapon module on the other.
--   local World = require("./lib/weapon_world")
--   World.Start("server", "ban_hammer")        or World.Start("client", "ban_hammer")
--   local p = World.Player("A", Vector3)       server: a player with a character, all weapons owned
--   World.Equip(p, weaponId)                   puts the real Tool in the hand
--   World.Action(p, weaponId, action, payload) what the client would send (WeaponAction)
--   World.Step(seconds)                        clock, task, Heartbeat/Stepped/render, gravity, floor at y = 0 (a standing root is at y = 3)
--   World.Sent                                 list of { Event, To = player | "server", Args } (remotes fired); World.Clear() empties it
--   World.Of(event, kind?)                     filter: World.Of("Knocked"), World.Of("WeaponFx", "Impact")
--   World.Box(position, size, props?)          a solid anchored block (raycasts see axis-aligned boxes)
--   World.Dummy(position)                      a hater dummy; World.Carrying[p] = true makes p a thief; World.Plots(fn(pos) -> owner?)
--   World.Press / World.Release(button, aimPosition)   client: "Primary" | "Alt"
--   World.Fx(weaponId, kind, player?, data)    client: what the server would send (WeaponFx)
--   World.Service(name)                        server: starts one more real service, e.g. "DomainClashService"
--   World.Errors                               errors and warnings so far: must stay 0
-- Client-side launches are not simulated for server players: a Knocked / Push event moves them here like their client would.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local Vector2, Vector3, UDim2, UDim, Color3, CFrame, Enum = roblox.Vector2, roblox.Vector3, roblox.UDim2, roblox.UDim, roblox.Color3, roblox.CFrame, roblox.Enum
-- Lune's CFrame.lookAt (0.10.4) doesn't look at the target, Roblox's does
local rawCFrame = CFrame
CFrame = setmetatable({
	lookAt = function(from, to, up)
		local d = to - from
		if d.Magnitude < 1e-6 then
			return rawCFrame.new(from)
		end
		local look = d.Unit
		local right = look:Cross(up or Vector3.new(0, 1, 0))
		right = if right.Magnitude > 1e-4 then right.Unit else Vector3.new(1, 0, 0)
		return rawCFrame.fromMatrix(from, right, right:Cross(look), -look)
	end,
}, { __index = rawCFrame }) :: any
local W, H = 1024, 768
local NOW = 1_800_000_000
local World: any = { Errors = 0, Sent = {}, Carrying = {}, SkipClientLaunch = {} }

----------------------------------------------------------------------
-- Virtual clock + scheduler
----------------------------------------------------------------------
local clock = 0
local queue: { any } = {}
local function resume(co: thread, ...)
	local ok, err = coroutine.resume(co, ...)
	if not ok then
		World.Errors += 1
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
local SIGNALS = { "Activated", "Deactivated", "OnServerEvent", "Touched", "GetMarkerReachedSignal", "MouseEnter", "MouseLeave", "MouseButton1Down", "MouseButton1Up", "MouseButton1Click", "InputBegan", "InputEnded", "InputChanged", "FocusLost", "Focused", "ChildAdded", "ChildRemoved", "DescendantAdded", "DescendantRemoving", "Destroying", "AncestryChanged", "Changed", "OnClientEvent", "Ended", "Loaded", "Died", "CharacterAdded", "CharacterRemoving", "PlayerAdded", "PlayerRemoving", "AttributeChanged", "Touched", "Triggered", "PromptShown", "PromptHidden", "PromptTriggered", "RenderStepped", "Heartbeat", "Stepped", "PreRender", "PreSimulation", "PostSimulation", "Completed", "JumpRequest", "LastInputTypeChanged", "Seated", "StateChanged", "MenuOpened", "MenuClosed", "GameInvitePromptClosed", "TouchTap", "PromptButtonHoldBegan", "PromptButtonHoldEnded", "Stopped", "TouchStarted", "TouchEnded", "TouchMoved", "Equipped", "Unequipped", "TouchTapInWorld", "WindowFocused", "WindowFocusReleased", "ReturnPressedFromOnScreenKeyboard" }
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
for _, n in { "Play", "Stop", "Pause", "Resume", "Emit", "CaptureFocus", "ReleaseFocus", "ScaleTo", "AddTag", "RemoveTag", "Clear"} do
	methods[n] = function() end
end

function methods.GetBoundingBox(self)
	return self:GetPivot(), Vector3.new(4, 5, 4)
end
function methods.GetExtentsSize()
	return Vector3.new(4, 5, 4)
end
function methods.GetPivot(self)
	local root = if self._p.ClassName == "Model" then self.PrimaryPart or self:FindFirstChildWhichIsA("BasePart") else self
	return if root then root.CFrame else CFrame.new()
end
function methods.PivotTo(self, cf)
	if self._p.ClassName ~= "Model" then
		self.CFrame = cf
		return
	end
	local from = self:GetPivot()
	local hrp = self:FindFirstChild("HumanoidRootPart")
	if hrp then -- the rest of the character follows its root
		hrp.CFrame = cf * from:ToObjectSpace(hrp.CFrame)
		return
	end
	for _, d in self:GetDescendants() do
		if d:IsA("BasePart") then
			d.CFrame = cf * from:ToObjectSpace(d.CFrame)
		end
	end
end
function methods.HasTag()
	return false
end
function methods.FindFirstAncestor(self, name)
	local p = self._p.Parent
	while p do
		if p._p.Name == name then
			return p
		end
		p = p._p.Parent
	end
	return nil
end
function methods.SetNetworkOwner(self, owner)
	self._p._owner = owner or "server"
end
function methods.GetNetworkOwner(self)
	local o = self._p._owner
	return if o == "server" then nil else o
end
function methods.GetMass()
	return 10
end
function methods.ApplyImpulse(self, v)
	self.AssemblyLinearVelocity += v / 10
end
function methods.TakeDamage(self, n)
	self.Health = math.max(0, self.Health - n)
	if self.Health == 0 then
		self.Died:Fire()
	end
end
function methods.ChangeState(self, s)
	self._p._state = s
end
function methods.GetState(self)
	return self._p._state or Enum.HumanoidStateType.Running
end
function methods.SetStateEnabled() end
function methods.EquipTool(self, tool)
	tool.Parent = self.Parent
	tool.Equipped:Fire()
end
function methods.UnequipTools(self)
	for _, t in self.Parent:GetChildren() do
		if t:IsA("Tool") then
			t.Parent = nil
			t.Unequipped:Fire()
		end
	end
end
function methods.GetPlayingAnimationTracks()
	return {}
end
function methods.LoadAnimation()
	return newInst("AnimationTrack")
end
function methods.AdjustSpeed() end

-- parts: Position <-> CFrame, sensible defaults
local V0 = Vector3.zero
local PART: any = { Size = Vector3.new(1, 1, 1), CFrame = CFrame.new(), Anchored = false, CanCollide = true, CanQuery = true, CanTouch = true, Transparency = 0, AssemblyLinearVelocity = V0, AssemblyAngularVelocity = V0, Massless = false, LocalTransparencyModifier = 0 }
for _, class in { "Part", "WedgePart", "CornerWedgePart", "MeshPart" } do
	DEFAULTS[class] = PART
	PARENTS[class] = { "BasePart", "PVInstance" }
end
DEFAULTS.Humanoid = { Health = 100, MaxHealth = 100, WalkSpeed = 20, JumpPower = 50, PlatformStand = false, FloorMaterial = Enum.Material.Plastic, MoveDirection = V0, AutoRotate = true, HipHeight = 2 }
DEFAULTS.Tool = { Grip = CFrame.new(), Enabled = true }
DEFAULTS.Attachment = { Position = V0, CFrame = CFrame.new() }
DEFAULTS.Motor6D = { Transform = CFrame.new(), C0 = CFrame.new(), C1 = CFrame.new() }
DEFAULTS.AnimationConstraint = DEFAULTS.Motor6D
DEFAULTS.NumberValue = { Value = 0 }
local rawIndex, rawNewIndex = Inst.__index, Inst.__newindex
Inst.__index = function(self, k)
	local class = rawget(self, "_p").ClassName
	if DEFAULTS[class] == PART then
		if k == "Position" then
			return self.CFrame.Position
		elseif k == "Orientation" or k == "Rotation" then
			return V0
		elseif k == "AssemblyRootPart" then
			return self
		end
	elseif class == "Attachment" and (k == "WorldPosition" or k == "WorldCFrame") then
		local cf = (self.Parent.CFrame or CFrame.new()) * CFrame.new(self.Position)
		return if k == "WorldPosition" then cf.Position else cf
	end
	return rawIndex(self, k)
end
Inst.__newindex = function(self, k, v)
	local class = rawget(self, "_p").ClassName
	if k == "Position" and DEFAULTS[class] == PART then
		local cf = self.CFrame
		self.CFrame = cf - cf.Position + v
		return
	end
	if k == "CFrame" and DEFAULTS[class] == PART then
		-- welded / jointed neighbours of a character or model root follow it
		local model = self._p.Parent
		if self._p.Name == "HumanoidRootPart" and model then
			local delta = v * self.CFrame:Inverse()
			for _, d in model:GetDescendants() do
				if d ~= self and DEFAULTS[d._p.ClassName] == PART then
					d._p.CFrame = delta * d.CFrame
				end
			end
		end
	end
	rawNewIndex(self, k, v)
end

----------------------------------------------------------------------
-- Services
----------------------------------------------------------------------
local game = newInst("DataModel", "Game")
local services: { [string]: any } = {}
local function service(name)
	if not services[name] then
		services[name] = newInst(name, name, game)
	end
	return services[name]
end
function game.GetService(_, name)
	return service(name)
end
local ws = service("Workspace")
ws.Gravity = 196.2
ws.GetServerTimeNow = function()
	return NOW + clock
end
local map = newInst("Folder", "Map", ws)
newInst("Folder", "Barrels", map)
local floor = newInst("Part", "Floor", map)
floor.Anchored = true
floor.Size = Vector3.new(4000, 1, 4000)
floor.Position = Vector3.new(0, -0.5, 0)

-- ray against axis-aligned boxes (rotation ignored)
local function rayBox(from, dir, center, half): (number?, any)
	local tmin, tmax, normal = 0, 1, nil
	for _, a in { "X", "Y", "Z" } do
		local o, d, lo, hi = from[a], dir[a], center[a] - half[a], center[a] + half[a]
		if math.abs(d) < 1e-9 then
			if o < lo or o > hi then
				return nil
			end
		else
			local t1, t2 = (lo - o) / d, (hi - o) / d
			local sign = -1
			if t1 > t2 then
				t1, t2, sign = t2, t1, 1
			end
			if t1 > tmin then
				tmin = t1
				normal = Vector3.new(if a == "X" then sign else 0, if a == "Y" then sign else 0, if a == "Z" then sign else 0)
			end
			tmax = math.min(tmax, t2)
			if tmin > tmax then
				return nil
			end
		end
	end
	return if normal then tmin else nil, normal -- starting inside = no hit, like Roblox
end
ws.Raycast = function(_, from, dir, params)
	local best, inst, normal = math.huge, nil, nil
	local list = params and params.FilterDescendantsInstances or {}
	local include = params and params.FilterType == Enum.RaycastFilterType.Include
	for _, p in ws:GetDescendants() do
		if DEFAULTS[p._p.ClassName] == PART and p.CanQuery and not (params and params.RespectCanCollide and not p.CanCollide) then
			local listed = false
			for _, f in list do
				listed = listed or p == f or p:IsDescendantOf(f)
			end
			if listed == (include == true) then
				local t, n = rayBox(from, dir, p.Position, p.Size / 2)
				if t and t < best then
					best, inst, normal = t, p, n
				end
			end
		end
	end
	if not inst then
		return nil
	end
	return { Instance = inst, Position = from + dir * best, Normal = normal, Distance = dir.Magnitude * best, Material = Enum.Material.Plastic }
end
ws.Spherecast = function(self, from, _radius, dir, params)
	return self:Raycast(from, dir, params)
end
ws.GetPartBoundsInRadius = function(_, pos, radius, params)
	local out = {}
	local list = params and params.FilterDescendantsInstances or {}
	for _, p in ws:GetDescendants() do
		if DEFAULTS[p._p.ClassName] == PART and p.CanQuery and (p.Position - pos).Magnitude - p.Size.Magnitude / 2 <= radius then
			local listed = false
			for _, f in list do
				listed = listed or p == f or p:IsDescendantOf(f)
			end
			if not listed then
				table.insert(out, p)
			end
		end
	end
	return out
end
ws.GetPartBoundsInBox = function(_, cf, size, params)
	return ws:GetPartBoundsInRadius(cf.Position, size.Magnitude / 2, params)
end

local Players = service("Players")
local playerList = {}
Players.GetPlayers = function()
	return table.clone(playerList)
end
Players.GetPlayerFromCharacter = function(_, model)
	for _, p in playerList do
		if p.Character == model and model ~= nil then
			return p
		end
	end
	return nil
end
Players.GetPlayerByUserId = function(_, id)
	for _, p in playerList do
		if p.UserId == id then
			return p
		end
	end
	return nil
end
local renderSteps = {}
local RunService = service("RunService")
RunService.BindToRenderStep = function(_, name, _, fn)
	renderSteps[name] = fn
end
RunService.UnbindFromRenderStep = function(_, name)
	renderSteps[name] = nil
end
local UIS = service("UserInputService")
UIS.TouchEnabled, UIS.KeyboardEnabled, UIS.MouseEnabled, UIS.GamepadEnabled = false, true, true, false
UIS.GetFocusedTextBox = function() end
UIS.IsKeyDown = function()
	return false
end
UIS.IsMouseButtonPressed = function()
	return false
end
UIS.GetMouseLocation = function()
	return Vector2.new(W / 2, H / 2)
end
service("Debris").AddItem = function(_, i, t)
	fakeTask.delay(t or 10, function()
		i:Destroy()
	end)
end
service("TextService").GetTextSize = function(_, text, size)
	return Vector2.new(#text * size * 0.5, size)
end
service("TweenService").Create = function(_, inst, info, goal)
	local t = newInst("Tween", "Tween")
	local alive = true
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
for _, n in { "GetTagged" } do
	service("CollectionService")[n] = function()
		return {}
	end
end
service("CollectionService").GetInstanceRemovedSignal = function()
	return newSignal()
end

----------------------------------------------------------------------
-- Scripts
----------------------------------------------------------------------
local env: any = {}
for k, v in roblox do
	env[k] = v
end
env.Instance = { new = function(class, parent)
	return newInst(class, nil, parent)
end }
env.CFrame = CFrame
env.game, env.workspace, env.task = game, ws, fakeTask
env.warn = function(...)
	local text = tostring((...))
	local other = string.match(text, "simple handle for ([%w_]+): no model")
	if string.find(text, "weapon module missing") or (other and other ~= World.WeaponId) then
		return -- World.Start(side, weaponId) loads only the tested module
	end
	World.Errors += 1
	print("[warn]", ...)
end
for name, key in { ColorSequence = "ColorSequenceKeypoint", NumberSequence = "NumberSequenceKeypoint" } do
	env[name] = { new = function(a, b)
		if b ~= nil then
			return roblox[name].new({ roblox[key].new(0, a), roblox[key].new(1, b) })
		end
		return roblox[name].new(a)
	end }
end
env.TweenInfo = { new = function(t, _, _, _, _, delay)
	return { Time = t or 1, DelayTime = delay or 0 }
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
env.os = setmetatable({ clock = function()
	return clock
end, time = function()
	return math.floor(NOW + clock)
end }, { __index = os })
local randomObj: any = {}
function randomObj.NextNumber(_, a, b)
	return (a or 0) + ((b or 1) - (a or 0)) * math.random()
end
function randomObj.NextInteger(_, a, b)
	return math.random(a, b)
end
function randomObj.NextUnitVector()
	return Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.501).Unit
end
function randomObj.Shuffle() end
env.Random = { new = function()
	return randomObj
end }
local names = {}
for k in env do
	table.insert(names, k)
end
table.insert(names, "script")
table.insert(names, "require")
local loaded = {}
env.require = function(m)
	assert(isInst(m), "require of something that is not in the fake tree")
	if not loaded[m] then
		if m._value then
			loaded[m] = { m._value }
		else
			local src = string.gsub("\n" .. m._src, "\nexport type", "\ntype")
			local fn = luau.load("return function(" .. table.concat(names, ",") .. ")" .. string.sub(src, 2) .. "\nend", { debugName = m._path, injectGlobals = true })()
			local args = {}
			for i, n in names do
				args[i] = if n == "script" then m else env[n]
			end
			loaded[m] = { fn(table.unpack(args, 1, #names)) }
		end
	end
	return loaded[m][1]
end
World.Require = env.require
World.Instance = newInst
World.Env = env
local function mount(dir: string, parent: any)
	for _, entry in fs.readDir(dir) do
		local path = dir .. "/" .. entry
		if fs.isDir(path) then
			mount(path, newInst("Folder", entry, parent))
		elseif string.sub(entry, -5) == ".luau" then
			local m = newInst("ModuleScript", (string.gsub(entry, "%.luau$", "")), parent)
			rawset(m, "_path", path)
			rawset(m, "_src", fs.readFile(path)) -- here, not in require: Lune file reads yield, and that breaks the fake scheduler
		end
	end
end
local function fakeModule(name: string, parent: any, value: any)
	local old = parent:FindFirstChild(name)
	if old then
		old:Destroy()
	end
	rawset(newInst("ModuleScript", name, parent), "_value", value)
end
local shared = newInst("Folder", "Shared", service("ReplicatedStorage"))
mount("src/shared", shared)
World.Shared, World.Workspace, World.Players = shared, ws, Players

local side = "server"
local Combat: any = nil
local Dummies: any = nil
local localPlayer: any = nil
local plotOwnerAt = function(_: any): any
	return nil
end
World.CanEnter = function(_player: any, _zoneId: string): boolean
	return true
end
World.ZoneAt = function(_pos: any): string
	return "hub"
end
World.Dropped = {} -- players whose loot was dropped (StealService.Drop)
World.Cash = {} -- player -> cash given by dummies

local function log(event: string, to: any, ...: any)
	table.insert(World.Sent, { Event = event, To = to, Args = { ... } })
end
function World.Clear()
	table.clear(World.Sent)
end
function World.Of(event: string, kind: string?): { any }
	local out = {}
	for _, s in World.Sent do
		if s.Event == event and (kind == nil or s.Args[2] == kind) then
			table.insert(out, s)
		end
	end
	return out
end

local function character(player: any, position: any): any
	local char = newInst("Model", player.Name)
	local root = newInst("Part", "HumanoidRootPart", char)
	root.Size = Vector3.new(2, 2, 1)
	root.CFrame = CFrame.new(position)
	char.PrimaryPart = root
	for name, offset in { Head = Vector3.new(0, 1.5, 0), UpperTorso = Vector3.new(0, 0, 0), RightHand = Vector3.new(1.5, -0.5, 0) } do
		local p = newInst("Part", name, char)
		p.Size = Vector3.new(1.2, 1.2, 1.2)
		p.CFrame = CFrame.new(position + offset)
	end
	for _, joint in { "RightShoulder", "RightElbow", "LeftShoulder", "Waist", "Neck" } do
		newInst("Motor6D", joint, char.UpperTorso)
	end
	local hum = newInst("Humanoid", "Humanoid", char)
	newInst("Animator", "Animator", hum)
	hum.RootPart = root
	player.Character = char
	char.Parent = ws
	return char
end

local nextId = 1
function World.Player(name: string, position: any?): any
	local p = newInst("Player", name, Players)
	p.UserId, p.DisplayName = nextId, name
	nextId += 1
	newInst("Folder", "Backpack", p)
	table.insert(playerList, p)
	character(p, position or Vector3.new(0, 3, 0))
	Players.PlayerAdded:Fire(p)
	return p
end
function World.Leave(p: any)
	Players.PlayerRemoving:Fire(p)
	table.remove(playerList, table.find(playerList, p) :: number)
	if p.Character then
		p.Character:Destroy()
	end
	p.Character = nil
	p.Parent = nil
end
function World.Respawn(p: any, position: any)
	p.CharacterRemoving:Fire(p.Character)
	p.Character:Destroy()
	p.CharacterAdded:Fire(character(p, position))
end
function World.Root(p: any): any
	return p.Character.HumanoidRootPart
end
function World.Box(position: any, size: any, props: any?): any
	local b = newInst("Part", "Box", map)
	b.Anchored = true
	b.Size = size
	b.Position = position
	for k, v in props or {} do
		b[k] = v
	end
	return b
end
function World.Plots(fn: (any) -> any)
	plotOwnerAt = fn
end

function World.Equip(p: any, weaponId: string): any
	p.Character.Humanoid:UnequipTools()
	Combat.GiveWeapon(p, weaponId)
	for _, t in p.Backpack:GetChildren() do
		if t:GetAttribute("WeaponId") == weaponId then
			t.Parent = p.Character
			t.Equipped:Fire()
			return t
		end
	end
	error("no tool for " .. weaponId)
end
function World.Action(p: any, weaponId: string, action: string, payload: any?)
	service("ReplicatedStorage").Remotes.WeaponAction.OnServerEvent:Fire(p, weaponId, action, payload)
end
function World.Dummy(position: any): any
	return Dummies.SpawnAt(position)
end

----------------------------------------------------------------------
-- Clock + very simple physics
----------------------------------------------------------------------
local function physics(dt: number)
	for _, root in ws:GetDescendants() do
		if DEFAULTS[root._p.ClassName] == PART and (root._p.Name == "HumanoidRootPart" or root._p.Name == "Root") and not root.Anchored then
			local v = root.AssemblyLinearVelocity
			local pos = root.Position
			local rest = 3
			local hum = root.Parent:FindFirstChildOfClass("Humanoid")
			local overFloor = floor.Parent ~= nil and math.abs(pos.X) < 2000 and math.abs(pos.Z) < 2000
			local grounded = overFloor and pos.Y <= rest + 0.01 and v.Y <= 0
			if grounded then
				v = Vector3.new(v.X * 0.85, 0, v.Z * 0.85)
				if v.Magnitude < 0.5 then
					v = V0
				end
			else
				v -= Vector3.new(0, ws.Gravity * dt, 0)
			end
			local to = pos + v * dt
			if overFloor and to.Y < rest and pos.Y >= rest - 0.5 then
				to = Vector3.new(to.X, rest, to.Z)
			end
			if (to - pos).Magnitude > 1e-6 then
				root.CFrame = root.CFrame - pos + to
			end
			root.AssemblyLinearVelocity = v
			if hum then
				hum.FloorMaterial = if grounded then Enum.Material.Plastic else Enum.Material.Air
			end
		end
	end
end
function World.Step(seconds: number)
	local target = clock + seconds
	while clock < target - 1e-6 do
		local dt = 1 / 60
		clock += dt
		for _ = 1, #queue do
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
		RunService.Stepped:Fire(clock, dt)
		RunService.PreSimulation:Fire(dt)
		physics(dt)
		RunService.Heartbeat:Fire(dt)
		RunService.PostSimulation:Fire(dt)
		RunService.RenderStepped:Fire(dt)
		RunService.PreRender:Fire(dt)
		for _, fn in renderSteps do
			fn(dt)
		end
	end
end
function World.Clock(): number
	return clock
end

----------------------------------------------------------------------
-- Start
----------------------------------------------------------------------
local function remotes()
	local Remotes = env.require(shared.Remotes)
	local folder = newInst("Folder", "Remotes", service("ReplicatedStorage"))
	for _, n in Remotes.EventNames do
		local e = newInst("RemoteEvent", n, folder)
		e.FireClient = function(_, p, ...)
			log(n, p, ...)
			local a = { ... }
			local char = p.Character
			local root = char and char:FindFirstChild("HumanoidRootPart")
			if root and not root.Anchored and not World.SkipClientLaunch[p] then
				if n == "Knocked" and a[2] then
					root.AssemblyLinearVelocity = a[2]
				elseif n == "WeaponFx" and a[1] == "Core" and a[2] == "Push" then
					root.AssemblyLinearVelocity = a[4].Velocity
				end
			end
		end
		e.FireAllClients = function(_, ...)
			for _, p in playerList do
				e:FireClient(p, ...)
			end
		end
		e.FireServer = function(_, ...)
			log(n, "server", ...)
		end
	end
end

-- only the tested weapon's module stays, so a half-written neighbour can't break this test
-- the rocket stays: other weapons catch it and send it back
local function keepOnly(root: any, weaponId: string?)
	local w = weaponId and env.require(shared.Config).Weapons[weaponId]
	for _, m in root.Weapons:GetChildren() do
		if w and m.Name ~= w.Module and m.Name ~= "DramaLauncher" then
			m:Destroy()
		end
	end
end

local function startServer(weaponId: string?)
	local server = newInst("Folder", "Server", service("ServerScriptService"))
	mount("src/server", server)
	keepOnly(server, weaponId)
	local registry: any = {
		StealService = {
			IsCarrying = function(p)
				return World.Carrying[p] == true
			end,
			Drop = function(p)
				World.Carrying[p] = nil
				table.insert(World.Dropped, p)
			end,
		},
		PlotService = {
			IsInPlot = function(p, pos)
				return plotOwnerAt(pos) == p
			end,
			IsHome = function(p, pos)
				return plotOwnerAt(pos) == p
			end,
			GetPlotAt = function(pos)
				local o = plotOwnerAt(pos)
				return if o then newInst("Model", "Plot") else nil, o
			end,
			HasBuildingKind = function()
				return true
			end,
		},
		MapService = {
			GetZoneAt = function(pos)
				return { Id = World.ZoneAt(pos) }
			end,
			CanEnter = function(p, id)
				return World.CanEnter(p, id)
			end,
			GetCrateSpawnPoints = function()
				return {}
			end,
		},
		InfluencerService = { GetIncomePerSecond = function()
			return 100
		end },
		DataService = {
			Get = function(p)
				local all = {}
				for _, w in env.require(shared.Config).WeaponList do
					all[w.Id] = true
				end
				p._p.data = p._p.data or { Weapons = all, Cash = 0, Rebirths = 5 }
				return p._p.data
			end,
			AddCash = function(p, n)
				World.Cash[p] = (World.Cash[p] or 0) + n
			end,
			QueuePush = function() end,
		},
	}
	World.Registry = registry
	fakeModule("Registry", server, registry)
	fakeModule("Sounds", shared, { Play = function() end, PlayAt = function() end, Attach = function() end, Library = {} })
	Dummies = env.require(server.Services.DummyService)
	registry.DummyService = Dummies
	Combat = env.require(server.Services.CombatService)
	registry.CombatService = Combat
	World.Combat, World.Dummies = Combat, Dummies
	function World.Service(name: string): any -- another real server service, started next to the combat
		local svc = env.require(server.Services[name])
		registry[name] = svc
		svc:Init()
		fakeTask.spawn(function()
			svc:Start()
		end)
		return svc
	end
	Dummies:Init()
	Combat:Init()
	fakeTask.spawn(function()
		Dummies:Start()
	end)
	fakeTask.spawn(function()
		Combat:Start()
	end)
	World.Step(3.2)
end

local function startClient(weaponId: string)
	localPlayer = World.Player("Me", Vector3.new(0, 3, 0))
	Players.LocalPlayer = localPlayer
	World.Me = localPlayer
	local client = newInst("Folder", "Client", newInst("PlayerScripts", "PlayerScripts", localPlayer))
	mount("src/client", client)
	keepOnly(client, weaponId)
	fakeModule("Sounds", shared, { Play = function() end, PlayAt = function(key)
		log("Sound", "local", key)
	end, Attach = function() end, Library = {} })
	local cam = newInst("Camera", "Camera", ws)
	cam.CameraType, cam.FieldOfView, cam.ViewportSize = Enum.CameraType.Custom, 70, Vector2.new(W, H)
	cam.CFrame = CFrame.new(0, 8, 14)
	local aimAt = Vector3.new(0, 3, -30)
	local function ray()
		return { Origin = cam.CFrame.Position, Direction = (aimAt - cam.CFrame.Position).Unit }
	end
	cam.ViewportPointToRay, cam.ScreenPointToRay = ray, ray
	cam.WorldToViewportPoint = function()
		return Vector3.new(W / 2, H / 2, 10), true
	end
	cam.WorldToScreenPoint = cam.WorldToViewportPoint
	ws.CurrentCamera = cam
	local gui = newInst("ScreenGui", "Gui", newInst("PlayerGui", "PlayerGui", localPlayer))
	local ctx: any = { Config = env.require(shared.Config), Gui = gui, Panels = {}, Snapshot = nil, SnapshotChanged = newSignal(), Theme = env.require(client.UI.Theme), Effects = { Shake = function() end, Flash = function() end, Blur = function() end } }
	ctx.RegisterPanel = function(n, p)
		ctx.Panels[n] = p
	end
	ctx.HasBuildingKind = function()
		return true
	end
	ctx.Toast = function() end
	ctx.Fire = function(name, ...)
		service("ReplicatedStorage").Remotes[name]:FireServer(...)
	end
	World.Ctx = ctx
	env.require(client.UI.Weapons).Init(ctx)
	World.Client = client
	World.Feel = env.require(client.UI.WeaponFeel)
	World.Step(0.2)
	local tool = newInst("Tool", weaponId, localPlayer.Backpack)
	tool:SetAttribute("WeaponId", weaponId)
	local handle = newInst("Part", "Handle", tool)
	handle.CFrame = CFrame.new(1.5, 2.5, -1)
	newInst("Part", "Muzzle", tool).CFrame = CFrame.new(1.5, 2.5, -3)
	World.Tool = tool
	tool.Parent = localPlayer.Character
	tool.Equipped:Fire()
	World.Step(0.1)
	function World.AimAt(p: any)
		aimAt = p
	end
	local RMB = { UserInputType = Enum.UserInputType.MouseButton2, KeyCode = Enum.KeyCode.Unknown }
	function World.Press(button: string, at: any?)
		aimAt = at or aimAt
		if button == "Primary" then
			tool.Activated:Fire()
		else
			UIS.InputBegan:Fire(RMB, false)
		end
	end
	function World.Release(button: string, at: any?)
		aimAt = at or aimAt
		if button == "Primary" then
			tool.Deactivated:Fire()
		else
			UIS.InputEnded:Fire(RMB, false)
		end
	end
	function World.Unequip()
		tool.Parent = localPlayer.Backpack
		tool.Unequipped:Fire()
	end
	function World.Reequip()
		tool.Parent = localPlayer.Character
		tool.Equipped:Fire()
	end
	function World.Fx(id: string, kind: string, player: any?, data: any?)
		service("ReplicatedStorage").Remotes.WeaponFx.OnClientEvent:Fire(id, kind, if player then player.UserId else 0, data)
	end
end

function World.Start(which: string, weaponId: string?)
	side = which
	World.WeaponId = weaponId
	RunService.IsServer = function()
		return side == "server"
	end
	RunService.IsClient = function()
		return side == "client"
	end
	RunService.IsStudio = function()
		return false
	end
	remotes()
	if side == "server" then
		startServer(weaponId)
	else
		startClient(weaponId :: string)
	end
end

local failed = 0
function World.Check(ok: any, message: string)
	if not ok then
		failed += 1
		print("FAIL " .. message)
	end
end
function World.Finish(name: string)
	World.Check(World.Errors == 0, World.Errors .. " errors or warnings")
	if failed > 0 then
		print(name .. ": " .. failed .. " failed")
		require("@lune/process").exit(1)
	end
	print(name .. ": ok")
end
World.Vector3, World.CFrame, World.Enum = Vector3, CFrame, Enum
return World
