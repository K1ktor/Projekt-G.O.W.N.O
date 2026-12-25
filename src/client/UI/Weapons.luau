-- Weapons: shop panel (buy / owned / locked) + client-side tool activation -> WeaponFire.
-- Weapons with Config "Module" run their own code (src/client/Weapons/<Module>.luau, contract: docs/weapons.md section 4);
-- this file gives them input (primary = click, alt = right mouse / L2), aiming, the charge bar and cooldown rings.
-- Touch gets FIRE / ALT thumb buttons for every weapon.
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
local Feel = require(script.Parent.WeaponFeel)
local Status = require(script.Parent.WeaponStatus)

local Weapons = {}

local ctx: any
local panel: any
local cards: { [string]: { btn: TextButton, status: TextLabel, icon: Frame, emoji: TextLabel, w: any } } = {}

local TYPE_COLOR = {
	Melee = Theme.Colors.Orange,
	Shotgun = Theme.Colors.Yellow,
	Freeze = Color3.fromRGB(140, 220, 255),
	Rocket = Color3.fromRGB(255, 95, 70),
	Beam = Color3.fromRGB(205, 130, 255),
	Trap = Theme.Colors.Pink,
	Hook = Theme.Colors.Cyan,
	Gadget = Color3.fromRGB(170, 120, 255),
	Throw = Color3.fromRGB(255, 110, 225),
	Physics = Theme.Colors.Orange,
	Trick = Color3.fromRGB(80, 235, 205),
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
	local emoji = Theme.Label({ Text = w.Emoji or "⚔️", TextSize = 54, TextStrokeTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = icon })

	Theme.Label({
		Text = w.Name,
		TextSize = 22,
		TextStrokeTransparency = 0,
		Position = UDim2.fromOffset(8, 116),
		Size = UDim2.new(1, -16, 0, 28),
		Parent = card,
	})
	local stats = if w.Alt then string.format("%s • %s: %s", string.upper(w.Type or "?"), if Theme.IsTouch() then "ALT" else "RIGHT CLICK", w.Alt) else string.format("%s • Range %d • %gs", string.upper(w.Type or "?"), w.Range or 0, w.Cooldown or 0)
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
local touchButtons: Frame? = nil
local fireButton: TextButton
local altButton: TextButton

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
	if char:GetAttribute("Knocked") or char:GetAttribute("Pinned") or char:GetAttribute("StatusBusy") or char:GetAttribute("InDomainClash") then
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
-- Weapon modules
----------------------------------------------------------------------
type Aim = { Position: Vector3, Origin: Vector3, Direction: Vector3, Touch: boolean }
local modules: { [string]: any } = {}
local held: { Primary: boolean, Alt: boolean } = { Primary = false, Alt = false }
local kit: any = {}

local chargeBar: Frame
local chargeFill: Frame
local cooldownBars: { [string]: { Holder: Frame, Fill: Frame, Tween: Tween? } } = {}

local function moduleOf(tool: Tool?): any?
	local def = weaponDef(tool)
	return if def and def.Module then modules[def.Module] else nil
end

local function guarded(mod: any, fn: string, ...: any)
	if mod and mod[fn] then
		local ok, err = pcall(mod[fn], ...)
		if not ok then
			warn("[Weapons] " .. fn .. " failed: " .. tostring(err))
		end
	end
end

-- center: aim with the middle of the screen (thumb buttons) instead of the cursor / tap
function kit.Aim(range: number?, center: boolean?): Aim
	local pos = aimPosition(range, center or Theme.IsTouch())
	local head = player.Character and player.Character:FindFirstChild("Head") :: BasePart?
	local origin = if head then head.Position else pos
	local d = pos - origin
	return { Position = pos, Origin = origin, Direction = if d.Magnitude > 0.05 then d.Unit else workspace.CurrentCamera.CFrame.LookVector, Touch = lastInputWasTouch }
end
function kit.Send(action: string, payload: any?)
	local def = weaponDef(equipped)
	if def then
		ctx.Fire("WeaponAction", def.Id, action, payload)
	end
end
function kit.CanUse(): boolean
	return equipped ~= nil and canUse(equipped)
end
function kit.Tool(): Tool?
	return equipped
end
function kit.Def(): any?
	return weaponDef(equipped)
end
function kit.Muzzle(tool: Tool?): Vector3?
	local part = tool and (tool:FindFirstChild("Muzzle") or tool:FindFirstChild("Handle")) :: BasePart?
	return if part then part.Position else nil
end
-- 0..1 shows the bar under the crosshair, nil hides it
function kit.SetCharge(alpha: number?, color: Color3?)
	chargeBar.Visible = alpha ~= nil
	if alpha then
		chargeFill.Size = UDim2.fromScale(math.clamp(alpha, 0, 1), 1)
		chargeFill.BackgroundColor3 = color or Theme.Colors.Yellow
	end
end
-- a bar that refills while the button ("Primary" | "Alt") is on cooldown
function kit.SetCooldown(button: string, seconds: number)
	local e = cooldownBars[button]
	if e.Tween then
		e.Tween:Cancel()
	end
	e.Holder.Visible = seconds > 0.3
	e.Fill.Size = UDim2.fromScale(0, 1)
	local tw = TweenService:Create(e.Fill, TweenInfo.new(seconds, Enum.EasingStyle.Linear), { Size = UDim2.fromScale(1, 1) })
	e.Tween = tw
	tw.Completed:Connect(function(state)
		if state == Enum.PlaybackState.Completed then
			e.Holder.Visible = false
		end
	end)
	tw:Play()
end

local function release(button: string, cancelled: boolean)
	if not (held :: any)[button] then
		return
	end
	(held :: any)[button] = false
	local mod = moduleOf(equipped)
	if cancelled then
		guarded(mod, "Cancel", button)
	else
		guarded(mod, "End", button, kit.Aim((weaponDef(equipped) :: any).Range))
	end
end

local function press(button: string, center: boolean)
	local mod = moduleOf(equipped)
	if not mod or (held :: any)[button] or not kit.CanUse() then
		return
	end
	(held :: any)[button] = true
	guarded(mod, "Begin", button, kit.Aim((weaponDef(equipped) :: any).Range, center))
end

local function loadModules()
	local folder = script.Parent.Parent:FindFirstChild("Weapons")
	for _, w in Config.WeaponList do
		local source = w.Module and folder and folder:FindFirstChild(w.Module)
		if source and not modules[w.Module] then
			local ok, res = pcall(function()
				local m = require(source)
				if m.Init then
					m.Init(ctx, kit)
				end
				return m
			end)
			if ok then
				modules[w.Module] = res
			else
				warn("[Weapons] module " .. w.Module .. " failed: " .. tostring(res))
			end
		end
	end
	-- knocked, dead, a panel opened...: whatever is held gets cancelled
	RunService.Heartbeat:Connect(function()
		if (held.Primary or held.Alt) and not kit.CanUse() then
			release("Primary", true)
			release("Alt", true)
		end
	end)
	task.spawn(function()
		Remotes.Event("WeaponFx").OnClientEvent:Connect(function(weaponId: any, kind: any, userId: any, data: any)
			local attacker = if type(userId) == "number" and userId ~= 0 then Players:GetPlayerByUserId(userId) else nil
			local ok, err = pcall(function()
				if weaponId == "Core" then
					Feel.OnCore(kind, attacker, data)
				elseif weaponId == "Status" then
					Status.OnFx(kind, attacker, data)
				else
					local def = Config.Weapons[weaponId]
					local mod = def and modules[def.Module]
					if mod and mod.OnFx then
						mod.OnFx(kind, attacker, data)
					end
				end
			end)
			if not ok then
				warn("[Weapons] effect " .. tostring(weaponId) .. "." .. tostring(kind) .. " failed: " .. tostring(err))
			end
		end)
	end)
end

----------------------------------------------------------------------
-- Firing (weapons without a module)
----------------------------------------------------------------------
local FIRE_POWER = { Shotgun = 0.7, Rocket = 0.8, Beam = 0.5, Freeze = 0.3 }

local function tryFire(tool: Tool, center: boolean)
	local def = weaponDef(tool)
	if not def or def.Module or not canUse(tool) then
		return
	end
	-- a refused trap placement costs only a moment, the server keeps the real cooldown
	local cd = if def.Type == "Trap" then 0.5 else def.Cooldown or 0.3
	if lastFire[def.Id] and os.clock() - lastFire[def.Id] < cd - 0.05 then
		return
	end
	lastFire[def.Id] = os.clock()
	ctx.Fire("WeaponFire", def.Id, aimPosition(def.Range, center))
	kit.SetCooldown("Primary", cd)
	-- at once, without waiting for the server
	Feel.Play(player.Character, def.Style or "Recoil")
	if FIRE_POWER[def.Type] and not def.ChargeTime then
		Feel.Kick(FIRE_POWER[def.Type])
		local muzzle = kit.Muzzle(tool)
		if muzzle then
			Feel.Impact(muzzle, 0.15, def.Color)
		end
	end
	Theme.PlaySound("Swoosh", 0.35, 1 + math.random() * 0.2)
end

local function showTouchButtons()
	if not (touchButtons and altButton) then
		return
	end
	local def = weaponDef(equipped)
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local driving = hum ~= nil and hum.SeatPart ~= nil and hum.SeatPart:IsA("VehicleSeat")
	touchButtons.Visible = Theme.IsTouch() and def ~= nil and not driving
	altButton.Visible = def ~= nil and def.Alt ~= nil
end

local function setEquipped(tool: Tool?)
	if equipped ~= tool then
		release("Primary", true)
		release("Alt", true)
		guarded(moduleOf(equipped), "Unequip")
		kit.SetCharge(nil)
		for _, e in cooldownBars do
			e.Holder.Visible = false
		end
	end
	local changed = equipped ~= tool
	equipped = tool
	local def = weaponDef(tool)
	showTouchButtons()
	if changed and tool then
		guarded(moduleOf(tool), "Equip", tool, def)
	end
end

local function buildBars()
	local function bar(name: string, y: number, color: Color3): (Frame, Frame)
		local holder = Theme.new("Frame", {
			Name = name,
			BackgroundColor3 = Theme.Colors.Dark,
			BackgroundTransparency = 0.35,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, 0, 0.5, y),
			Size = UDim2.fromOffset(120, 9),
			Visible = false,
			Active = false,
			ZIndex = 70,
			Parent = ctx.Gui,
		})
		Theme.Corner(holder, 5)
		Theme.Stroke(holder, Theme.Colors.Dark, 2)
		local fill = Theme.new("Frame", { BackgroundColor3 = color, BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), ZIndex = 71, Parent = holder })
		Theme.Corner(fill, 5)
		return holder, fill
	end
	chargeBar, chargeFill = bar("WeaponCharge", 60, Theme.Colors.Yellow)
	for i, button in { "Primary", "Alt" } do
		local holder, fill = bar("Cooldown" .. button, 60 + i * 14, if i == 1 then Theme.Colors.Cyan else Theme.Colors.Purple)
		holder.Size = UDim2.fromOffset(80, 6)
		cooldownBars[button] = { Holder = holder, Fill = fill }
	end
end

-- Thumb buttons left of Roblox's jump button.
local function buildTouchButtons()
	local holder = Theme.new("Frame", {
		Name = "WeaponButtons",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 1),
		Size = UDim2.fromOffset(84, Theme.THUMB_H),
		Visible = false,
		ZIndex = 6,
		Parent = ctx.Gui,
	})
	touchButtons = holder
	Theme.CustomScale(holder, function(sc)
		local right, bottom, scale = Theme.ThumbPad()
		holder.Position = UDim2.new(1, -right, 1, -bottom)
		sc.Scale = scale
	end)
	-- in a car this spot belongs to its buttons (Speedometer.client)
	local function follow(char: Model)
		local hum = char:WaitForChild("Humanoid", 10) :: Humanoid?
		if hum then
			hum:GetPropertyChangedSignal("SeatPart"):Connect(showTouchButtons)
			showTouchButtons()
		end
	end
	if player.Character then
		task.spawn(follow, player.Character)
	end
	player.CharacterAdded:Connect(follow)
	altButton = Theme.Button({
		Name = "AltButton",
		Text = "ALT",
		Color = Theme.Colors.Purple,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(72, 72),
		TextSize = 22,
		Radius = 36,
		ZIndex = 6,
		Parent = holder,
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
	for button, gui in { Primary = fireButton, Alt = altButton } do
		local finger: InputObject? = nil
		gui.InputBegan:Connect(function(input)
			if input.UserInputType ~= Enum.UserInputType.Touch or input.UserInputState ~= Enum.UserInputState.Begin or finger then
				return
			end
			finger = input
			if moduleOf(equipped) then
				press(button, true)
			elseif button == "Primary" and equipped then
				tryFire(equipped, true)
			end
		end)
		-- the finger may slide off the button before it lifts
		UserInputService.InputEnded:Connect(function(input)
			if input == finger then
				finger = nil
				release(button, false)
			end
		end)
	end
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
		if moduleOf(tool) then
			if not Theme.IsTouch() or not lastInputWasTouch then -- touch uses the thumb buttons (a tap also turns the camera)
				press("Primary", false)
			end
		else
			tryFire(tool, false)
		end
	end)
	tool.Deactivated:Connect(function()
		if equipped == tool and not lastInputWasTouch then
			release("Primary", false)
		end
	end)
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
	local function isAlt(input: InputObject): boolean
		return input.UserInputType == Enum.UserInputType.MouseButton2 or input.KeyCode == Enum.KeyCode.ButtonL2
	end
	UserInputService.InputBegan:Connect(function(input, processed)
		if isAlt(input) and not processed then
			press("Alt", false)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if isAlt(input) then
			release("Alt", false)
		end
	end)
	UserInputService.WindowFocusReleased:Connect(function()
		release("Primary", true)
		release("Alt", true)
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

local function showHitMarker(_targetPos: any, isKillArg: any, isThiefArg: any, _damageArg: any, powerArg: any)
	if not hitHolder then
		return
	end
	Feel.Landed(math.clamp(tonumber(powerArg) or 0.3, 0, 1))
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
	buildBars()
	buildTouchButtons()
	Feel.Init(ctx)
	Status.Init(ctx)
	loadModules()
	task.spawn(initTools)
end

return Weapons
