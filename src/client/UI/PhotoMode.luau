-- Photo mode (Menu -> Photo, key P): hides the HUD, frees the camera around the player, colour filters, flash, shutter.
-- Everything happens on this client only. The limits of the camera are in UI/PhotoCamera.
--
-- Registered as the panel "Photo", so ctx.CloseAll() ends it: every cutscene and every panel calls that before it takes
-- the screen. It also closes by itself on damage, death, a knockdown, a teleport, a vehicle seat, a mini-game, a robbery
-- at home, or when somebody else takes the camera. It never writes FieldOfView or a Lighting property: the filter is an
-- effect of its own, removed on exit, so there is nothing to restore wrongly.
local CaptureService = game:GetService("CaptureService")
local ContextActionService = game:GetService("ContextActionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local PhotoCamera = require(script.Parent.PhotoCamera)
local Keys = require(script.Parent.Keys)
local Theme = require(script.Parent.Theme)

local PhotoMode = {}

local STEP = "PhotoModeCamera"
local KEYS = "PhotoModeKeys"
local WHITE = Color3.new(1, 1, 1)
local C = Theme.Colors

type Filter = { Name: string, Chip: Color3, Tint: Color3, Saturation: number, Contrast: number, Brightness: number }
local FILTERS: { Filter } = {
	{ Name = "NORMAL", Chip = Color3.fromRGB(120, 130, 160), Tint = WHITE, Saturation = 0, Contrast = 0, Brightness = 0 },
	{ Name = "POP", Chip = Color3.fromRGB(255, 80, 150), Tint = WHITE, Saturation = 0.45, Contrast = 0.15, Brightness = 0.02 },
	{ Name = "SUNSET", Chip = Color3.fromRGB(255, 150, 60), Tint = Color3.fromRGB(255, 222, 184), Saturation = 0.15, Contrast = 0.08, Brightness = 0.03 },
	{ Name = "ICE", Chip = Color3.fromRGB(70, 180, 255), Tint = Color3.fromRGB(200, 228, 255), Saturation = -0.05, Contrast = 0.1, Brightness = 0.03 },
	{ Name = "NEON", Chip = Color3.fromRGB(170, 80, 255), Tint = Color3.fromRGB(234, 200, 255), Saturation = 0.4, Contrast = 0.25, Brightness = 0 },
	{ Name = "RETRO", Chip = Color3.fromRGB(176, 128, 76), Tint = Color3.fromRGB(255, 236, 200), Saturation = -0.45, Contrast = -0.05, Brightness = 0.04 },
	{ Name = "B&W", Chip = Color3.fromRGB(70, 70, 78), Tint = WHITE, Saturation = -1, Contrast = 0.2, Brightness = 0 },
}

-- player attributes that mean "busy": mini-games, stolen or carried loot
local BUSY = {
	"InDomainClash", "InViralRun", "InCloudClimb", "CloudClimbStartAt", "InColorCrunch", "InDinoNest", "CarryingDinoEgg",
	"CarryingBomb", "SoupItems", "InBooBash", "InStarHop", "InRoast", "InBossFight", "Fishing", "InRace", "InRocket", "RaceLobby", "OnFerry", "InHotel", "CarryingInfluencer", "CarryingOwn", "CarryingSwellCrate",
}
-- Captures stays on: saving the photo needs it
local CORE = { Enum.CoreGuiType.PlayerList, Enum.CoreGuiType.Health, Enum.CoreGuiType.Backpack, Enum.CoreGuiType.Chat, Enum.CoreGuiType.EmotesMenu }

local TELEPORT = 10 -- studs in one frame
local PUSHED = 14 -- studs from where it was opened

local ctx: any
local player = Players.LocalPlayer
local gui: ScreenGui
local controls: Frame -- all buttons, hidden while the picture is taken
local white: Frame
local card: { Shade: Frame, Image: ImageLabel, Save: TextButton, Share: TextButton }
local flashButton: TextButton
local chips: { TextButton } = {}

local filterIndex = 1
local flashOn = true

type Session = {
	Cam: Camera,
	Type: Enum.CameraType,
	CFrame: CFrame,
	Root: BasePart,
	Humanoid: Humanoid,
	Health: number,
	Start: Vector3,
	Last: Vector3,
	View: PhotoCamera.State,
	Effect: ColorCorrectionEffect,
	Bases: { BasePart }, -- other players' bases nearby
	BasesAt: number,
	Undo: { () -> () },
	Taking: boolean,
}
local session: Session? = nil
local panel: any = { IsOpen = false }

----------------------------------------------------------------------
-- may the photo mode run?
----------------------------------------------------------------------
local function body(): (BasePart?, Humanoid?)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil, char and char:FindFirstChildOfClass("Humanoid")
end

local function busyReason(): string?
	local root, hum = body()
	local char = player.Character
	if not char or not root or not hum or hum.Health <= 0 or char:GetAttribute("Knocked") or char:GetAttribute("Ascending") then
		return "You can't take photos right now"
	end
	if hum.SeatPart then
		return "Get out of the car to take photos"
	end
	for _, name in BUSY do
		if player:GetAttribute(name) then
			return "Finish what you're doing first"
		end
	end
	if ctx.IsOpeningCrate and ctx.IsOpeningCrate() or Lighting:FindFirstChild("ServerMomentCC") then
		return "You can't take photos right now"
	end
	return nil
end

local function insideBase(base: BasePart, pos: Vector3): boolean
	local p = base.CFrame:PointToObjectSpace(pos)
	return math.abs(p.X) <= base.Size.X / 2 and math.abs(p.Z) <= base.Size.Z / 2
end

-- bases of everybody except the player and the host of their crew
local function otherBases(): { BasePart }
	local list = {}
	local crew = ctx.Snapshot and ctx.Snapshot.Crew
	local hostId = if type(crew) == "table" then crew.HostId else nil
	local plots = Workspace:FindFirstChild("Plots")
	for _, plot in if plots then plots:GetChildren() else {} do
		local owner = tonumber(plot:GetAttribute("OwnerUserId")) or 0
		local base = plot:FindFirstChild("Base")
		if owner ~= 0 and owner ~= player.UserId and owner ~= hostId and base and base:IsA("BasePart") then
			table.insert(list, base)
		end
	end
	return list
end

local function outside(bases: { BasePart }, pos: Vector3): boolean
	for _, base in bases do
		if insideBase(base, pos) then
			return false
		end
	end
	return true
end

----------------------------------------------------------------------
-- camera
----------------------------------------------------------------------
local held: { [Enum.KeyCode]: boolean } = {}
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.RespectCanCollide = true

local function cast(from: Vector3, to: Vector3): Vector3
	local way = to - from
	if way.Magnitude < 0.05 then
		return to
	end
	local hit = Workspace:Spherecast(from, 0.5, way, rayParams)
	return if hit then from + way.Unit * hit.Distance else to
end

local function axis(plus: Enum.KeyCode, minus: Enum.KeyCode): number
	return (if held[plus] then 1 else 0) - (if held[minus] then 1 else 0)
end

local function step(dt: number)
	local s = session
	if not s then
		return
	end
	local root, hum = body()
	local pos = s.Root.Position
	if
		root ~= s.Root
		or hum ~= s.Humanoid
		or busyReason()
		or s.Humanoid.Health < s.Health - 0.01
		or (pos - s.Last).Magnitude > TELEPORT
		or (pos - s.Start).Magnitude > PUSHED
		or Workspace.CurrentCamera ~= s.Cam
		or s.Cam.CameraType ~= Enum.CameraType.Scriptable
	then
		panel:Close()
		return
	end
	s.Health, s.Last = s.Humanoid.Health, pos
	if os.clock() - s.BasesAt > 1 then
		s.Bases, s.BasesAt = otherBases(), os.clock()
		-- people walking by don't push the camera around
		local bodies: { Instance } = {}
		for _, p in Players:GetPlayers() do
			if p.Character then
				table.insert(bodies, p.Character)
			end
		end
		rayParams.FilterDescendantsInstances = bodies
	end
	if not outside(s.Bases, pos) then -- pushed or carried into somebody's base
		panel:Close()
		return
	end
	PhotoCamera.Move(s.View, axis(Enum.KeyCode.D, Enum.KeyCode.A) * 9 * dt, axis(Enum.KeyCode.E, Enum.KeyCode.Q) * 9 * dt)
	PhotoCamera.Zoom(s.View, 1 - axis(Enum.KeyCode.W, Enum.KeyCode.S) * 1.2 * dt)
	PhotoCamera.Orbit(s.View, axis(Enum.KeyCode.Left, Enum.KeyCode.Right) * 1.8 * dt, axis(Enum.KeyCode.Up, Enum.KeyCode.Down) * 1.2 * dt)
	local cf, focus = PhotoCamera.Solve(s.View, pos + Vector3.new(0, 1.5, 0), cast, function(p)
		return outside(s.Bases, p)
	end)
	s.Cam.CFrame = cf
	s.Cam.Focus = CFrame.new(focus)
end

-- one finger / left button: look around; two fingers: pinch = zoom, drag = move; right button: move; wheel: zoom
local touches: { [InputObject]: Vector3 } = {}
local mouse: { Button: Enum.UserInputType, At: Vector3 }? = nil

local function dragView(dx: number, dy: number, move: boolean)
	local s = session
	if not s then
		return
	end
	local height = math.max(s.Cam.ViewportSize.Y, 1)
	if move then
		local studs = 2 * s.View.Dist * math.tan(math.rad(s.Cam.FieldOfView / 2)) / height -- the picture follows the finger
		PhotoCamera.Move(s.View, -dx * studs, dy * studs)
	else
		local k = math.rad(170) / height
		PhotoCamera.Orbit(s.View, -dx * k, -dy * k)
	end
end

local function pointerMoved(input: InputObject)
	local s = session
	if not s then
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseMovement then
		local m = mouse
		if m then
			local d = input.Position - m.At
			m.At = input.Position
			dragView(d.X, d.Y, m.Button == Enum.UserInputType.MouseButton2)
		end
	elseif touches[input] then
		local before = touches[input]
		touches[input] = input.Position
		local d = input.Position - before
		local other: Vector3? = nil
		local count = 0
		for t, at in touches do
			count += 1
			if t ~= input then
				other = at
			end
		end
		if count == 1 then
			dragView(d.X, d.Y, false)
		elseif count == 2 and other then
			local was, now = (before - other).Magnitude, (input.Position - other).Magnitude
			PhotoCamera.Zoom(s.View, math.max(was, 20) / math.max(now, 20))
			dragView(d.X / 2, d.Y / 2, true)
		end
	end
end

----------------------------------------------------------------------
-- filters and flash
----------------------------------------------------------------------
local function paint(flash: boolean)
	local s, f = session, FILTERS[filterIndex]
	if s then
		s.Effect.TintColor = f.Tint
		s.Effect.Saturation = f.Saturation
		s.Effect.Contrast = f.Contrast + (if flash then 0.08 else 0)
		s.Effect.Brightness = f.Brightness + (if flash then 0.14 else 0)
	end
	for i, chip in chips do
		local st = chip:FindFirstChild("Stroke") :: UIStroke?
		if st then
			st.Color = if i == filterIndex then WHITE else Theme.Darken(FILTERS[i].Chip, 0.55)
			st.Thickness = if i == filterIndex then 4 else 3
		end
	end
	flashButton.Text = if flashOn then "⚡ ON" else "⚡ OFF"
	Theme.SetButtonColor(flashButton, if flashOn then C.Orange else C.Grey)
end

----------------------------------------------------------------------
-- taking the picture
----------------------------------------------------------------------
local shotId: string? = nil

local function hideCard()
	card.Shade.Visible = false
	card.Image.Image = ""
	shotId = nil
end

local function showCard(id: string)
	shotId = id
	card.Image.Image = id
	card.Save.Text = "SAVE"
	card.Shade.Visible = true
end

local function shoot()
	local s = session
	if not s or s.Taking or card.Shade.Visible then
		return
	end
	s.Taking = true
	controls.Visible = false
	paint(flashOn)
	-- let the frame without buttons reach the screen
	RunService.RenderStepped:Wait()
	RunService.RenderStepped:Wait()
	if session ~= s then
		return
	end
	local id: string? = nil
	local ok = pcall(function()
		CaptureService:CaptureScreenshot(function(contentId: string)
			id = contentId
		end)
	end)
	local t0 = os.clock()
	while ok and not id and session == s and os.clock() - t0 < 3 do
		RunService.RenderStepped:Wait()
	end
	if session ~= s then
		return
	end
	Theme.PlaySound("Camera", 0.7)
	paint(false)
	white.BackgroundColor3 = if flashOn then WHITE else Color3.new()
	white.BackgroundTransparency = if player:GetAttribute("FxQuality") == "Off" then 0.7 else 0.1
	Theme.Tween(white, 0.35, { BackgroundTransparency = 1 })
	if id then
		controls.Visible = true
		showCard(id)
	else -- no captures on this device: leave the picture clean for its own screenshot button
		task.wait(3)
		if session ~= s then
			return
		end
		controls.Visible = true
	end
	s.Taking = false
end

local function save()
	local id = shotId
	if not id then
		return
	end
	pcall(function()
		CaptureService:PromptSaveCapturesToGallery({ id }, function(results: any)
			if shotId == id and type(results) == "table" and results[id] then
				card.Save.Text = "SAVED!"
			end
		end)
	end)
end

local function share()
	local id = shotId
	if not id then
		return
	end
	pcall(function()
		CaptureService:PromptShareCapture(Content.fromUri(id), "", function() end, function() end)
	end)
end

----------------------------------------------------------------------
-- open / close
----------------------------------------------------------------------
-- Roblox makes the own character invisible in first person and stops updating that while a script has the camera
local function showBody(s: Session, char: Instance)
	if char:GetAttribute("Disguise") or char:GetAttribute("ChaosStandIn") then
		return -- hidden on purpose: Disguises.client draws a prop instead, Chaos.client a stand-in
	end
	local was: { [Instance]: number } = {}
	for _, d in char:GetDescendants() do
		if (d:IsA("BasePart") or d:IsA("Decal")) and d.LocalTransparencyModifier > 0 then
			was[d] = d.LocalTransparencyModifier
			d.LocalTransparencyModifier = 0
		end
	end
	table.insert(s.Undo, function()
		for d, value in was do
			(d :: any).LocalTransparencyModifier = value
		end
	end)
end

local function setControls(on: boolean)
	pcall(function()
		local module = player.PlayerScripts:FindFirstChild("PlayerModule")
		local moves = module and (require(module) :: any):GetControls()
		if moves then
			if on then
				moves:Enable()
			else
				moves:Disable()
			end
		end
	end)
end

local function hideScreens(s: Session)
	local playerGui = player:FindFirstChildOfClass("PlayerGui") :: PlayerGui
	local hidden: { [ScreenGui]: boolean } = {}
	local conns: { RBXScriptConnection } = {}
	table.insert(s.Undo, function()
		for _, c in conns do
			c:Disconnect()
		end
		for g in hidden do
			if g.Parent then
				g.Enabled = true
			end
		end
	end)
	local function hide(g: Instance)
		if not g:IsA("ScreenGui") or g == gui then
			return
		end
		if g.Enabled then
			g.Enabled = false
			hidden[g] = true
		end
		table.insert(conns, g:GetPropertyChangedSignal("Enabled"):Connect(function()
			if not g.Enabled or session ~= s then
				return
			end
			if g.Name == "TouchGui" then -- Roblox's own thumbstick turns itself back on
				g.Enabled = false
				hidden[g] = true
			else -- a scene wants the screen
				panel:Close()
			end
		end))
	end
	for _, g in playerGui:GetChildren() do
		hide(g)
	end
	table.insert(conns, playerGui.ChildAdded:Connect(hide))
end

local function hideCore(s: Session)
	local was: { [Enum.CoreGuiType]: boolean } = {}
	for _, kind in CORE do
		pcall(function()
			was[kind] = StarterGui:GetCoreGuiEnabled(kind)
			StarterGui:SetCoreGuiEnabled(kind, false)
		end)
	end
	table.insert(s.Undo, function()
		for kind, on in was do
			StarterGui:SetCoreGuiEnabled(kind, on)
		end
	end)
end

local function onKey(_name: string, state: Enum.UserInputState, input: InputObject): Enum.ContextActionResult
	local key = input.KeyCode
	if state ~= Enum.UserInputState.Begin then
		held[key] = nil
	else
		held[key] = true
		if key == Enum.KeyCode.P or key == Enum.KeyCode.X or key == Enum.KeyCode.ButtonB then
			panel:Close()
		elseif key == Enum.KeyCode.Space or key == Enum.KeyCode.Return or key == Enum.KeyCode.ButtonR2 then
			task.spawn(shoot)
		end
	end
	return Enum.ContextActionResult.Sink -- C, I, G, B... open nothing behind the hidden HUD
end

function panel:Open()
	if session then
		return
	end
	local root, hum = body()
	local cam = Workspace.CurrentCamera
	local bases = otherBases()
	local why = busyReason()
	if not why and root and not outside(bases, root.Position) then
		why = "No photos inside someone else's base"
	end
	if why or not root or not hum or not cam or cam.CameraType == Enum.CameraType.Scriptable then
		ctx.Toast("📸 " .. (why or "You can't take photos right now"), C.Red)
		return
	end

	local effect = Instance.new("ColorCorrectionEffect")
	effect.Name = "PhotoFilter"
	local s: Session = {
		Cam = cam,
		Type = cam.CameraType,
		CFrame = cam.CFrame,
		Root = root,
		Humanoid = hum,
		Health = hum.Health,
		Start = root.Position,
		Last = root.Position,
		View = PhotoCamera.New(cam.CFrame.LookVector, (cam.CFrame.Position - root.Position).Magnitude),
		Effect = effect,
		Bases = bases,
		BasesAt = 0,
		Undo = {},
		Taking = false,
	}
	session = s
	panel.IsOpen = true

	local ok, err = pcall(function()
		-- undone from the last to the first
		table.insert(s.Undo, function()
			if s.Cam.CameraType == Enum.CameraType.Scriptable and Workspace.CurrentCamera == s.Cam then
				s.Cam.CameraType = s.Type
				s.Cam.CFrame = if s.Root.Parent then s.CFrame + (s.Root.Position - s.Start) else s.CFrame
			end
		end)
		table.insert(s.Undo, function()
			setControls(true)
		end)
		setControls(false)
		showBody(s, player.Character :: Model)
		hideScreens(s)
		hideCore(s)
		local prompts = ProximityPromptService.Enabled
		ProximityPromptService.Enabled = false
		local mouseBehavior, mouseIcon = UserInputService.MouseBehavior, UserInputService.MouseIconEnabled
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
		table.insert(s.Undo, function()
			ProximityPromptService.Enabled = prompts
			UserInputService.MouseBehavior = mouseBehavior
			UserInputService.MouseIconEnabled = mouseIcon
		end)

		table.clear(held)
		table.clear(touches)
		mouse = nil
		hideCard()
		white.BackgroundTransparency = 1
		controls.Visible = true
		paint(false)
		effect.Parent = Lighting
		gui.Enabled = true
		cam.CameraType = Enum.CameraType.Scriptable
		ContextActionService:BindActionAtPriority(
			KEYS,
			onKey,
			false,
			Enum.ContextActionPriority.High.Value + 60,
			Enum.UserInputType.Keyboard,
			Enum.KeyCode.ButtonB,
			Enum.KeyCode.ButtonR2
		)
		RunService:BindToRenderStep(STEP, Enum.RenderPriority.Camera.Value + 1, step)
	end)
	if not ok then
		warn("[PhotoMode] could not start:", err)
		panel:Close()
	end
end

function panel:Close()
	local s = session
	if not s then
		return
	end
	session = nil
	panel.IsOpen = false
	RunService:UnbindFromRenderStep(STEP)
	ContextActionService:UnbindAction(KEYS)
	s.Effect:Destroy()
	gui.Enabled = false
	hideCard()
	for i = #s.Undo, 1, -1 do
		local ok, err = pcall(s.Undo[i])
		if not ok then
			warn("[PhotoMode] cleanup:", err)
		end
	end
end

----------------------------------------------------------------------
-- buttons
----------------------------------------------------------------------
local function buildControls()
	controls = Theme.new("Frame", { Name = "Controls", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 2, Parent = gui })

	-- viewfinder corners
	for _, corner in { Vector2.new(0, 0), Vector2.new(1, 0), Vector2.new(0, 1), Vector2.new(1, 1) } do
		for _, size in { UDim2.fromOffset(44, 4), UDim2.fromOffset(4, 44) } do
			Theme.new("Frame", {
				BackgroundColor3 = WHITE,
				BackgroundTransparency = 0.25,
				BorderSizePixel = 0,
				AnchorPoint = corner,
				Position = UDim2.fromScale(0.16 + corner.X * 0.68, 0.17 + corner.Y * 0.56),
				Size = size,
				Parent = controls,
			})
		end
	end

	local hint = Theme.Label({
		Name = "Hint",
		Text = if UserInputService.TouchEnabled then "Drag to look, two fingers to zoom and move" else "Drag to look, wheel to zoom, WASD to move, SPACE = photo",
		TextSize = 20,
		TextStrokeTransparency = 0,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 16),
		Size = UDim2.fromOffset(560, 30),
		Parent = controls,
	})
	Theme.HudScale(hint, 900)

	local close = Theme.Button({
		Name = "Close",
		Text = "X",
		Color = C.Red,
		TextSize = 30,
		Radius = 16,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -14, 0, 12),
		Size = UDim2.fromOffset(60, 60),
		Parent = controls,
		Callback = function()
			panel:Close()
		end,
	})
	close:FindFirstChild("PressScale"):Destroy()
	Theme.HudScale(close)

	-- right thumb: flash, shutter, face me
	local rail = Theme.new("Frame", {
		Name = "Rail",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -16, 0.5, 0),
		Size = UDim2.fromOffset(124, 264),
		Parent = controls,
	})
	Theme.HudScale(rail, nil, 420)
	flashButton = Theme.Button({
		Name = "Flash",
		Text = "⚡ ON",
		TextSize = 22,
		Position = UDim2.fromOffset(4, 0),
		Size = UDim2.fromOffset(116, 56),
		Parent = rail,
		Callback = function()
			flashOn = not flashOn
			paint(false)
		end,
	})
	local shutter = Theme.Button({
		Name = "Shutter",
		Text = "",
		Color = WHITE,
		Radius = 60,
		StrokeThickness = 5,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(112, 112),
		Parent = rail,
	})
	local lens = Theme.new("Frame", { BackgroundColor3 = C.Red, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(78, 78), Parent = shutter })
	Theme.Corner(lens, 39)
	shutter.Activated:Connect(shoot)
	Theme.Button({
		Name = "Face",
		Text = "FACE ME",
		Color = C.Blue,
		TextSize = 22,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 4, 1, 0),
		Size = UDim2.fromOffset(116, 56),
		Parent = rail,
		Callback = function()
			local s = session
			if s then
				PhotoCamera.Face(s.View, s.Root.CFrame.LookVector)
			end
		end,
	})

	local CHIP_W, GAP = 108, 10
	local width = #FILTERS * CHIP_W + (#FILTERS - 1) * GAP
	local bar = Theme.new("Frame", {
		Name = "Filters",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -16),
		Size = UDim2.fromOffset(width, 60),
		Parent = controls,
	})
	Theme.HudScale(bar, width)
	for i, f in FILTERS do
		chips[i] = Theme.Button({
			Name = f.Name,
			Text = f.Name,
			Color = f.Chip,
			TextSize = 21,
			Radius = 16,
			Position = UDim2.fromOffset((i - 1) * (CHIP_W + GAP), 0),
			Size = UDim2.fromOffset(CHIP_W, 60),
			Parent = bar,
			Callback = function()
				filterIndex = i
				paint(false)
			end,
		})
	end
end

local function buildCard()
	local shade = Theme.new("TextButton", {
		Name = "Photo",
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Color3.new(),
		BackgroundTransparency = 0.45,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		ZIndex = 5,
		Parent = gui,
	})
	local W, H = 640, 470
	local paper = Theme.new("Frame", { BackgroundColor3 = WHITE, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(W, H), Rotation = -2, Parent = shade })
	Theme.Corner(paper, 10)
	Theme.AutoScale(paper, W, H)
	local image = Theme.new("ImageLabel", { BackgroundColor3 = C.Dark, BorderSizePixel = 0, ScaleType = Enum.ScaleType.Crop, Position = UDim2.fromOffset(18, 18), Size = UDim2.fromOffset(W - 36, 350), Parent = paper })
	local function button(name: string, order: number, color: Color3, cb: () -> ()): TextButton
		return Theme.Button({ Name = name, Text = name, Color = color, TextSize = 26, Position = UDim2.fromOffset(18 + order * 204, 388), Size = UDim2.fromOffset(196, 64), Parent = paper, Callback = cb })
	end
	card = {
		Shade = shade,
		Image = image,
		Save = button("SAVE", 0, C.Green, save),
		Share = button("SHARE", 1, C.Blue, share),
	}
	button("NEXT", 2, C.Grey, hideCard)
end

function PhotoMode.Init(c: any)
	ctx = c
	gui = Theme.new("ScreenGui", {
		Name = "PhotoModeUI",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 40,
		Enabled = false,
		Parent = player:WaitForChild("PlayerGui"),
	})
	-- takes every tap that is not a button, so weapons and prompts behind it stay quiet; Modal frees a locked mouse
	local catcher: TextButton = Theme.new("TextButton", {
		Name = "Drag",
		Text = "",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Modal = true,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 1,
		Parent = gui,
	})
	buildControls()
	buildCard()
	white = Theme.new("Frame", { Name = "Flash", BackgroundColor3 = WHITE, BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 9, Parent = gui })

	catcher.InputBegan:Connect(function(input)
		local kind = input.UserInputType
		if kind == Enum.UserInputType.Touch then
			touches[input] = input.Position
		elseif kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.MouseButton2 then
			mouse = { Button = kind, At = input.Position }
		end
	end)
	catcher.InputChanged:Connect(function(input)
		if session and input.UserInputType == Enum.UserInputType.MouseWheel then
			PhotoCamera.Zoom(session.View, 0.88 ^ input.Position.Z)
		end
	end)
	UserInputService.InputChanged:Connect(pointerMoved)
	UserInputService.InputEnded:Connect(function(input)
		touches[input] = nil
		if mouse and input.UserInputType == mouse.Button then
			mouse = nil
		end
	end)
	Keys.OnPress("Photo", function() -- closing: onKey, which owns the keyboard while the mode is on
		ctx.OpenPanel("Photo")
	end)
	player.CharacterRemoving:Connect(function()
		panel:Close()
	end)
	task.spawn(function() -- somebody robs the base: the player has to see the alert
		Remotes.Event("StealAlert").OnClientEvent:Connect(function()
			panel:Close()
		end)
	end)
	ctx.RegisterPanel("Photo", panel)
end

return PhotoMode
