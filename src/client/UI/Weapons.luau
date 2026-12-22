-- Weapons: shop panel (buy / owned / locked) + client-side tool activation -> WeaponFire.
-- Auto weapons fire while held, Zoom weapons have a scope (hold right mouse). Touch gets FIRE / SCOPE buttons.
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local Theme = require(script.Parent.Theme)

local Weapons = {}

local ctx: any
local panel: any
local cards: { [string]: { btn: TextButton, status: TextLabel, icon: Frame, emoji: TextLabel, w: any } } = {}

local WEAPON_EMOJI = {
	selfie_stick = "🤳",
	ring_blaster = "💡",
	viral_bomb = "💣",
	ban_hammer = "🔨",
}
local TYPE_COLOR = {
	Melee = Theme.Colors.Orange,
	Ranged = Theme.Colors.Cyan,
	Explosive = Theme.Colors.Red,
	Shotgun = Theme.Colors.Yellow,
	Freeze = Color3.fromRGB(140, 220, 255),
	Cone = Color3.fromRGB(255, 170, 90),
	Rocket = Color3.fromRGB(255, 95, 70),
	Homing = Theme.Colors.Green,
	Beam = Color3.fromRGB(205, 130, 255),
	Trap = Theme.Colors.Pink,
}
local DEFAULT_DESCRIPTION = "Knocks enemies down & makes thieves drop stolen influencers!"

local function lacksRebirths(s: any, w: any): boolean
	return (w.RequiresRebirths or 0) > (s and tonumber(s.Rebirths) or 0)
end

local function owns(s: any, w: any): boolean
	if not s then
		return false
	end
	if s.Weapons and s.Weapons[w.Id] then
		return true
	end
	if w.GamePass and s.Passes and s.Passes[w.GamePass] then
		return true
	end
	return false
end

local function onAction(w: any)
	local s = ctx.Snapshot
	if owns(s, w) then
		ctx.Toast("✅ " .. w.Name .. " is in your backpack. Equip it from the hotbar!", Theme.Colors.Green)
		return
	end
	if w.GamePass then
		ctx.Fire("PromptPurchase", "Pass", w.GamePass)
		return
	end
	if lacksRebirths(s, w) then
		ctx.Toast("🔒 " .. w.Name .. " needs Rebirth " .. w.RequiresRebirths .. "!", Theme.Colors.Orange)
		return
	end
	if w.RequiresArmory and not ctx.HasBuildingKind("Armory") then
		ctx.Toast("🔒 Build an Armory on your plot to buy this weapon!", Theme.Colors.Orange)
		return
	end
	if s and (s.Cash or 0) < w.Price then
		ctx.Toast("Not enough cash! Need " .. Theme.Money(w.Price - (s.Cash or 0)) .. " more.", Theme.Colors.Red)
		return
	end
	ctx.Fire("BuyWeapon", w.Id)
end

local function makeCard(parent: Instance, w: any, order: number)
	local tc = TYPE_COLOR[w.Type] or Theme.Colors.Purple
	local card = Theme.new("Frame", {
		Name = w.Id,
		BackgroundColor3 = Theme.Colors.Card,
		LayoutOrder = order,
		Parent = parent,
	})
	Theme.Corner(card, 18)
	Theme.Stroke(card, if w.GamePass then Theme.Colors.Yellow else Theme.Colors.Dark, 4)
	Theme.Gradient(card, Theme.Colors.CardLight, Theme.Colors.Bg, 90)

	local icon = Theme.new("Frame", {
		BackgroundColor3 = tc,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 12),
		Size = UDim2.fromOffset(180, 96),
		Rotation = 2,
		Parent = card,
	})
	Theme.Corner(icon, 20)
	Theme.Stroke(icon, Theme.Colors.Dark, 3)
	Theme.Gradient(icon, Theme.Lighten(tc, 0.3), Theme.Darken(tc, 0.3), 90)
	local emoji = Theme.Label({ Text = w.Emoji or WEAPON_EMOJI[w.Id] or "⚔️", TextSize = 54, TextStrokeTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = icon })

	Theme.Label({
		Text = w.Name,
		TextSize = 22,
		TextStrokeTransparency = 0,
		Position = UDim2.fromOffset(8, 116),
		Size = UDim2.new(1, -16, 0, 28),
		Parent = card,
	})
	local stats = string.format("%s • Range %d • %gs", string.upper(w.Type or "?"), w.Range or 0, w.Cooldown or 0)
	if w.Radius and w.Type ~= "Trap" and w.Type ~= "Beam" then
		stats ..= " • AoE " .. tostring(w.Radius)
	end
	Theme.Label({
		Text = stats,
		TextSize = 14,
		Font = Theme.FontBold,
		TextColor3 = tc,
		Position = UDim2.fromOffset(8, 146),
		Size = UDim2.new(1, -16, 0, 18),
		Parent = card,
	})
	Theme.Label({
		Text = w.Description or DEFAULT_DESCRIPTION,
		TextSize = 13,
		Font = Theme.FontBody,
		TextColor3 = Theme.Colors.SubText,
		Position = UDim2.fromOffset(10, 166),
		Size = UDim2.new(1, -20, 0, 32),
		Parent = card,
	})
	local status = Theme.Label({
		Text = "",
		TextSize = 15,
		Font = Theme.FontBody,
		Position = UDim2.fromOffset(8, 200),
		Size = UDim2.new(1, -16, 0, 22),
		Parent = card,
	})
	local btn = Theme.Button({
		Text = "",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -10),
		Size = UDim2.new(1, -20, 0, 50),
		TextSize = 21,
		Parent = card,
		Callback = function()
			onAction(w)
		end,
	})
	cards[w.Id] = { btn = btn, status = status, icon = icon, emoji = emoji, w = w }
end

-- 3D model instead of the emoji; the emoji stays when there is no model.
local function buildCardModel(e: any)
	local ModelLibrary = require(Shared.Models.ModelLibrary)
	local model = ModelLibrary.Weapon(e.w.Id, { anchored = true })
	if not model then
		return
	end
	local vp = Instance.new("ViewportFrame")
	vp.Name = "Weapon3D"
	vp.BackgroundTransparency = 1
	vp.Size = UDim2.fromScale(1, 1)
	vp.Ambient = Color3.fromRGB(175, 175, 185)
	vp.LightColor = Color3.new(1, 1, 1)
	vp.LightDirection = Vector3.new(-1, -1.5, -0.6)
	vp.ZIndex = 3
	model.Parent = vp
	local cf, ext = model:GetBoundingBox()
	local cam = Instance.new("Camera")
	cam.FieldOfView = 25
	-- seen from the right side, muzzle to the right-hand side of the card: fit length to the width, height to the height
	local tan = math.tan(math.rad(cam.FieldOfView / 2))
	local dist = math.max(ext.Y * 0.62 / tan, ext.Z * 0.56 / (tan * 180 / 96)) + ext.X / 2
	cam.CFrame = CFrame.lookAt(cf.Position + Vector3.new(1, 0.3, -0.35).Unit * dist, cf.Position)
	cam.Parent = vp
	vp.CurrentCamera = cam
	vp.Parent = e.icon
	e.emoji.Visible = false
end

local modelsBuilt = false
local function buildCardModels()
	if modelsBuilt then
		return
	end
	modelsBuilt = true
	for _, w in Config.WeaponList do
		local e = cards[w.Id]
		local ok, err = pcall(buildCardModel, e)
		if not ok then
			warn("[Weapons] card model failed for " .. w.Id .. ": " .. tostring(err))
		end
		task.wait() -- one model per frame, the panel opens without a hitch
	end
end

local function refresh()
	local s = ctx.Snapshot
	local hasArmory = ctx.HasBuildingKind("Armory")
	for _, e in cards do
		local w = e.w
		if owns(s, w) then
			e.btn.Text = "OWNED ✓"
			Theme.SetButtonColor(e.btn, Theme.Colors.GreenDark)
			e.status.Text = "✅ In your backpack"
			e.status.TextColor3 = Theme.Colors.Green
		elseif w.GamePass then
			local pass = Config.GamePasses[w.GamePass]
			local live = s and type(s.LivePrices) == "table" and type(s.LivePrices.Passes) == "table" and s.LivePrices.Passes[w.GamePass] or nil
			local price = if type(live) == "number" and live > 0 then live else (pass and pass.Price or "?")
			e.btn.Text = "R$ " .. tostring(price)
			Theme.SetButtonColor(e.btn, Theme.Colors.Robux)
			e.status.Text = "⭐ Game Pass weapon"
			e.status.TextColor3 = Theme.Colors.Yellow
		elseif lacksRebirths(s, w) then
			e.btn.Text = "🔒 " .. Theme.Money(w.Price)
			Theme.SetButtonColor(e.btn, Theme.Colors.Grey)
			e.status.Text = "🔒 Needs Rebirth " .. w.RequiresRebirths
			e.status.TextColor3 = Theme.Colors.Orange
		elseif w.RequiresArmory and not hasArmory then
			e.btn.Text = "🔒 " .. Theme.Money(w.Price)
			Theme.SetButtonColor(e.btn, Theme.Colors.Grey)
			e.status.Text = "🔒 Needs Armory building on your plot"
			e.status.TextColor3 = Theme.Colors.Orange
		else
			local afford = s and (s.Cash or 0) >= w.Price
			e.btn.Text = if w.Price > 0 then "BUY " .. Theme.Money(w.Price) else "FREE"
			Theme.SetButtonColor(e.btn, if afford then Theme.Colors.Green else Theme.Colors.Grey)
			e.status.Text = if afford then "Ready to buy!" else "Need " .. Theme.Money(w.Price - (s and s.Cash or 0)) .. " more"
			e.status.TextColor3 = Theme.Colors.SubText
		end
	end
end

----------------------------------------------------------------------
-- Tool activation
----------------------------------------------------------------------
local player = Players.LocalPlayer
local lastTouchPos: Vector2? = nil
local lastInputWasTouch = false
local lastFire: { [string]: number } = {}
local hooked = setmetatable({}, { __mode = "k" }) :: { [Tool]: boolean }

local function aimPosition(range: number?, center: boolean?): Vector3
	local cam = workspace.CurrentCamera
	local ray: Ray
	if center then
		local vp = cam.ViewportSize
		ray = cam:ViewportPointToRay(vp.X / 2, vp.Y / 2)
	elseif lastInputWasTouch and lastTouchPos then
		ray = cam:ScreenPointToRay(lastTouchPos.X, lastTouchPos.Y)
	elseif UserInputService.MouseEnabled then
		local m = UserInputService:GetMouseLocation()
		ray = cam:ViewportPointToRay(m.X, m.Y)
	else
		local vp = cam.ViewportSize
		ray = cam:ViewportPointToRay(vp.X / 2, vp.Y / 2)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude = {}
	if player.Character then
		table.insert(exclude, player.Character)
	end
	params.FilterDescendantsInstances = exclude
	-- capped, because the server rejects aim points further than 600 studs away
	local reach = math.max(450, (range or 120) + 150)
	local hit = workspace:Raycast(ray.Origin, ray.Direction * reach, params)
	if hit then
		return hit.Position
	end
	return ray.Origin + ray.Direction * reach
end

local equipped: Tool? = nil
local autoToken = 0
local touchButtons: Frame? = nil
local fireButton: TextButton
local scopeButton: TextButton
local scopeOverlay: Frame

local function weaponDef(tool: Tool?): any?
	local id = tool and tool:GetAttribute("WeaponId")
	return if type(id) == "string" then Config.Weapons[id] else nil
end

-- Alive, holding this tool, not knocked, no panel / cutscene / Domain Clash on screen.
local function canUse(tool: Tool): boolean
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not char or not hum or hum.Health <= 0 or tool.Parent ~= char then
		return false
	end
	if char:GetAttribute("Knocked") or char:GetAttribute("InDomainClash") then
		return false
	end
	if ctx.IsOpeningCrate and ctx.IsOpeningCrate() then
		return false
	end
	for _, p in ctx.Panels do
		if p.IsOpen then
			return false
		end
	end
	return true
end

----------------------------------------------------------------------
-- Scope (weapons with Zoom)
----------------------------------------------------------------------
type ZoomState = {
	Conn: RBXScriptConnection,
	Fov: number,
	Sensitivity: number,
	MouseIcon: boolean,
	Hidden: { [any]: number }, -- BasePart / Decal -> previous LocalTransparencyModifier
}
local zoom: ZoomState? = nil

local function stopZoom()
	local z = zoom
	if not z then
		return
	end
	zoom = nil
	z.Conn:Disconnect()
	UserInputService.MouseDeltaSensitivity = z.Sensitivity
	UserInputService.MouseIconEnabled = z.MouseIcon
	for part, was in z.Hidden do
		part.LocalTransparencyModifier = was
	end
	if scopeOverlay then
		scopeOverlay.Visible = false
	end
	if scopeButton then
		scopeButton.Text = "🔍"
	end
	local function restore()
		local cam = workspace.CurrentCamera
		if cam then
			cam.FieldOfView = z.Fov
		end
	end
	if ctx.IsOpeningCrate and ctx.IsOpeningCrate() then
		-- the crate cutscene owns the camera and will "restore" the zoomed FOV it saw: fix it afterwards
		task.spawn(function()
			while ctx.IsOpeningCrate() do
				task.wait(0.1)
			end
			if not zoom then
				restore()
			end
		end)
	else
		restore()
	end
end

local function startZoom(byTouch: boolean)
	local tool = equipped
	local def = weaponDef(tool)
	local cam = workspace.CurrentCamera
	if zoom or not tool or not def or not def.Zoom or not cam or not canUse(tool) then
		return
	end
	-- look at whatever is under the cursor, because the view zooms towards the middle of the screen
	if not byTouch then
		local aim = aimPosition(def.Range)
		if (aim - cam.CFrame.Position).Magnitude > 1 then
			cam.CFrame = CFrame.lookAt(cam.CFrame.Position, aim)
		end
	end
	local hidden: { [any]: number } = {}
	for _, d in (player.Character :: Model):GetDescendants() do
		if d:IsA("BasePart") or d:IsA("Decal") then
			hidden[d] = d.LocalTransparencyModifier
		end
	end
	local z = {
		Fov = if cam.FieldOfView > 40 then cam.FieldOfView else 70, -- never remember a zoomed-in view as the normal one
		Sensitivity = UserInputService.MouseDeltaSensitivity,
		MouseIcon = UserInputService.MouseIconEnabled,
		Hidden = hidden,
	} :: any
	zoom = z
	UserInputService.MouseDeltaSensitivity = z.Sensitivity * def.Zoom / z.Fov
	UserInputService.MouseIconEnabled = false
	scopeOverlay.Visible = true
	scopeButton.Text = "✖"
	local t0 = os.clock()
	-- checked every frame, so unequip / death / knock / panel / lost mouse-up can't leave the camera zoomed in
	z.Conn = RunService.RenderStepped:Connect(function()
		if not canUse(tool) or not (byTouch or UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)) then
			stopZoom()
			return
		end
		local current = workspace.CurrentCamera
		if current then
			current.FieldOfView = z.Fov + (def.Zoom - z.Fov) * math.clamp((os.clock() - t0) / 0.12, 0, 1)
		end
		for part in hidden do
			part.LocalTransparencyModifier = 1 -- own body would fill the scope
		end
	end)
end

----------------------------------------------------------------------
-- Firing
----------------------------------------------------------------------
local function fireOnce(id: string, def: any, center: boolean?)
	lastFire[id] = os.clock()
	ctx.Fire("WeaponFire", id, aimPosition(def.Range, center or zoom ~= nil))
	if not def.Auto then
		Theme.PlaySound("Swoosh", 0.35, 1 + math.random() * 0.2)
	end
end

local function stopAuto()
	autoToken += 1
end

-- Keeps firing until stopAuto(), or until the tool can't be used any more.
local function startAuto(tool: Tool, id: string, def: any, center: boolean, stillHeld: () -> boolean)
	autoToken += 1
	local token = autoToken
	task.spawn(function()
		while autoToken == token and canUse(tool) and stillHeld() do
			local left = (lastFire[id] or 0) + def.Cooldown - os.clock()
			if left > 0 then
				task.wait(left)
			else
				fireOnce(id, def, center)
			end
		end
	end)
end

local function tryFire(tool: Tool, center: boolean)
	local def = weaponDef(tool)
	if not def then
		return
	end
	local id = def.Id
	-- a refused trap placement costs only a moment, the server keeps the real cooldown
	local cd = if def.Type == "Trap" then 0.5 else def.Cooldown or 0.3
	if lastFire[id] and os.clock() - lastFire[id] < cd - 0.05 then
		return
	end
	fireOnce(id, def, center)
end

local function setEquipped(tool: Tool?)
	equipped = tool
	stopAuto()
	stopZoom()
	local def = weaponDef(tool)
	if touchButtons then
		local show = Theme.IsTouch() and def ~= nil and (def.Auto == true or def.Zoom ~= nil)
		touchButtons.Visible = show
		scopeButton.Visible = show and def.Zoom ~= nil
	end
end

-- Scope overlay + thumb buttons left of Roblox's jump button.
local function buildScopeUI()
	scopeOverlay = Theme.new("Frame", {
		Name = "Scope",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.8, 0.8),
		SizeConstraint = Enum.SizeConstraint.RelativeYY,
		Visible = false,
		Active = false,
		ZIndex = 80,
		Parent = ctx.Gui,
	})
	Theme.Corner(scopeOverlay, 9999)
	Theme.Stroke(scopeOverlay, Theme.Colors.Dark, 6, 0.2)
	for _, size in { UDim2.new(1, 0, 0, 2), UDim2.new(0, 2, 1, 0) } do
		Theme.new("Frame", {
			BackgroundColor3 = Theme.Colors.Dark,
			BackgroundTransparency = 0.35,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = size,
			ZIndex = 80,
			Parent = scopeOverlay,
		})
	end

	local holder = Theme.new("Frame", {
		Name = "WeaponButtons",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 1),
		Size = UDim2.fromOffset(84, 176),
		Visible = false,
		ZIndex = 6,
		Parent = ctx.Gui,
	})
	touchButtons = holder
	Theme.CustomScale(holder, function(sc, vp)
		-- same geometry as Roblox's TouchJump: 70px button on small screens, 120px on large ones
		local small = math.min(vp.X, vp.Y) <= 500
		holder.Position = if small then UDim2.new(1, -110, 1, -20) else UDim2.new(1, -190, 1, -90)
		sc.Scale = if small then 0.85 else 1.1
	end)
	scopeButton = Theme.Button({
		Name = "ScopeButton",
		Text = "🔍",
		Color = Theme.Colors.Purple,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(72, 72),
		TextSize = 34,
		Radius = 36,
		ZIndex = 6,
		Parent = holder,
		Callback = function()
			if zoom then
				stopZoom()
			else
				startZoom(true)
			end
		end,
	})
	fireButton = Theme.Button({
		Name = "FireButton",
		Text = "FIRE",
		Color = Theme.Colors.Red,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.fromScale(1, 1),
		Size = UDim2.fromOffset(84, 84),
		TextSize = 24,
		Radius = 42,
		ZIndex = 6,
		Parent = holder,
	})
	fireButton.InputBegan:Connect(function(input)
		local tool = equipped
		local def = weaponDef(tool)
		if input.UserInputType ~= Enum.UserInputType.Touch or input.UserInputState ~= Enum.UserInputState.Begin or not tool or not def or not canUse(tool) then
			return
		end
		if def.Auto then
			startAuto(tool, def.Id, def, true, function()
				local state = input.UserInputState
				return state ~= Enum.UserInputState.End and state ~= Enum.UserInputState.Cancel
			end)
		else
			tryFire(tool, true)
		end
	end)
	fireButton.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch then
			stopAuto()
		end
	end)
end

local function hookTool(tool: Instance)
	if not tool:IsA("Tool") or hooked[tool] then
		return
	end
	hooked[tool] = true
	tool.Equipped:Connect(function()
		setEquipped(tool)
	end)
	tool.Unequipped:Connect(function()
		if equipped == tool then
			setEquipped(nil)
		end
	end)
	tool.Activated:Connect(function()
		local def = weaponDef(tool)
		if not def then
			return
		end
		if def.Auto and not lastInputWasTouch then
			-- a gamepad has no button to poll: Deactivated stops it
			local byMouse = UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
			startAuto(tool, def.Id, def, false, function()
				return not byMouse or UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
			end)
		else
			tryFire(tool, false)
		end
	end)
	tool.Deactivated:Connect(stopAuto)
end

local function watchContainer(container: Instance)
	for _, ch in container:GetChildren() do
		hookTool(ch)
	end
	container.ChildAdded:Connect(hookTool)
end

local function initTools()
	UserInputService.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch then
			lastInputWasTouch = true
			lastTouchPos = Vector2.new(input.Position.X, input.Position.Y)
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.MouseMovement then
			lastInputWasTouch = false
		end
	end)
	UserInputService.TouchStarted:Connect(function(input)
		lastInputWasTouch = true
		lastTouchPos = Vector2.new(input.Position.X, input.Position.Y)
	end)
	-- scope on the right mouse button; fail-safe: losing window focus drops everything
	UserInputService.InputBegan:Connect(function(input, processed)
		if input.UserInputType == Enum.UserInputType.MouseButton2 and not processed then
			startZoom(false)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton2 then
			stopZoom()
		end
	end)
	UserInputService.WindowFocusReleased:Connect(function()
		stopAuto()
		stopZoom()
	end)
	local backpack = player:WaitForChild("Backpack", 30)
	local function onChar(char: Model)
		setEquipped(nil)
		watchContainer(char)
		local bp = player:FindFirstChildOfClass("Backpack")
		if bp then
			watchContainer(bp)
		end
	end
	if backpack then
		watchContainer(backpack)
	end
	if player.Character then
		onChar(player.Character)
	end
	player.CharacterAdded:Connect(onChar)
end

----------------------------------------------------------------------
-- Crosshair X hit marker
----------------------------------------------------------------------
local HIT_NORMAL_COLOR = Color3.fromRGB(255, 240, 170) -- crisp white/gold
local HIT_RED_COLOR = Color3.fromRGB(255, 48, 65) -- bright red for thief/kill
local HIT_FADE_DURATION = 0.25

local hitHolder: Frame
local hitScale: UIScale
local hitTicks: { { bar: Frame, stroke: UIStroke } } = {}
local hitToken = 0
local lastHitAt = 0
local lastHitPriority = 0
local lastHitSoundAt = 0

local function buildHitMarker()
	hitHolder = Theme.new("Frame", {
		Name = "HitMarker",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(72, 72),
		Visible = false,
		Active = false,
		Selectable = false,
		ZIndex = 85,
		Parent = ctx.Gui,
	})
	Theme.AutoScale(hitHolder, 80, 80)

	local container = Theme.new("Frame", {
		Name = "CrosshairX",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		Active = false,
		Selectable = false,
		ZIndex = 85,
		Parent = hitHolder,
	})
	hitScale = Theme.new("UIScale", { Scale = 1, Parent = container })

	local layout = {
		{ x = -11, y = -11, rot = 45 },
		{ x = 11, y = -11, rot = -45 },
		{ x = -11, y = 11, rot = -45 },
		{ x = 11, y = 11, rot = 45 },
	}
	for i, d in layout do
		local bar = Theme.new("Frame", {
			Name = "Tick" .. i,
			BackgroundColor3 = HIT_NORMAL_COLOR,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, d.x, 0.5, d.y),
			Size = UDim2.fromOffset(15, 4),
			Rotation = d.rot,
			Active = false,
			Selectable = false,
			ZIndex = 85,
			Parent = container,
		})
		Theme.Corner(bar, 2)
		local st = Theme.Stroke(bar, Theme.Colors.Dark, 1.5, 0.15)
		table.insert(hitTicks, { bar = bar, stroke = st })
	end
end

local function showHitMarker(_targetPos: any, isKillArg: any, isThiefArg: any, _damageArg: any)
	if not hitHolder then
		return
	end
	local isKill = isKillArg == true
	local isThief = isThiefArg == true
	local isImportant = isKill or isThief
	local priority = if isKill then 3 elseif isThief then 2 else 1

	local now = os.clock()
	-- If multiple hits land in the same frame (AoE), keep the higher-priority visual (kill/thief > knock).
	if now - lastHitAt < 0.06 and priority < lastHitPriority then
		return
	end
	lastHitAt = now
	lastHitPriority = priority

	hitToken += 1
	local token = hitToken

	local color = if isImportant then HIT_RED_COLOR else HIT_NORMAL_COLOR
	local startScale = if isKill then 1.55 elseif isThief then 1.35 else 1.12
	local endScale = if isImportant then 0.78 else 0.68

	hitHolder.Visible = true
	hitScale.Scale = startScale
	TweenService:Create(hitScale, TweenInfo.new(HIT_FADE_DURATION, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = endScale }):Play()

	for _, t in hitTicks do
		t.bar.BackgroundColor3 = color
		t.bar.BackgroundTransparency = 0
		t.stroke.Transparency = 0.15
		TweenService:Create(t.bar, TweenInfo.new(HIT_FADE_DURATION, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 1 }):Play()
		TweenService:Create(t.stroke, TweenInfo.new(HIT_FADE_DURATION, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Transparency = 1 }):Play()
	end

	if now - lastHitSoundAt >= 0.03 then
		lastHitSoundAt = now
		local soundKey = if Sounds.Library and Sounds.Library.HitMarker then "HitMarker" else "Tick"
		pcall(Sounds.Play, soundKey, {
			Volume = if isImportant then 0.7 else 0.55,
			Pitch = if isKill then 1.25 elseif isThief then 1.1 else 1.0,
		})
	end

	task.delay(HIT_FADE_DURATION + 0.02, function()
		if hitToken == token and hitHolder then
			hitHolder.Visible = false
		end
	end)
end

function Weapons.Init(c: any)
	ctx = c
	panel = Theme.Panel(ctx.Gui, { Title = "⚔️ WEAPONS", Color = Theme.Colors.Red, Width = 900, Height = 600, ShowCash = true })
	ctx.RegisterPanel("Weapons", panel)

	local scroller = Theme.Scroller(panel.Content)
	Theme.new("UIGridLayout", {
		CellSize = UDim2.fromOffset(250, 290),
		CellPadding = UDim2.fromOffset(14, 14),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Parent = scroller,
	})
	for i, w in Config.WeaponList do
		makeCard(scroller, w, i)
	end

	table.insert(panel.OnOpen, refresh)
	table.insert(panel.OnOpen, buildCardModels)
	ctx.SnapshotChanged:Connect(function()
		if panel.IsOpen then
			refresh()
		end
	end)
	refresh()
	buildHitMarker()
	task.spawn(function()
		Remotes.Event("HitConfirm").OnClientEvent:Connect(showHitMarker)
	end)
	buildScopeUI()
	task.spawn(initTools)
end

return Weapons
