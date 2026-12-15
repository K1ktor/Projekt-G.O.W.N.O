-- Weapons: shop panel (buy / owned / locked) + client-side tool activation -> WeaponFire.
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local Theme = require(script.Parent.Theme)

local Weapons = {}

local ctx: any
local panel: any
local cards: { [string]: { btn: TextButton, status: TextLabel, w: any } } = {}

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
}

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
		Size = UDim2.fromOffset(96, 96),
		Rotation = 4,
		Parent = card,
	})
	Theme.Corner(icon, 20)
	Theme.Stroke(icon, Theme.Colors.Dark, 3)
	Theme.Gradient(icon, Theme.Lighten(tc, 0.3), Theme.Darken(tc, 0.3), 90)
	Theme.Label({ Text = WEAPON_EMOJI[w.Id] or "⚔️", TextSize = 54, TextStrokeTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = icon })

	Theme.Label({
		Text = w.Name,
		TextSize = 22,
		TextStrokeTransparency = 0,
		Position = UDim2.fromOffset(8, 116),
		Size = UDim2.new(1, -16, 0, 28),
		Parent = card,
	})
	local stats = string.format("%s • Range %d • %.1fs", string.upper(w.Type or "?"), w.Range or 0, w.Cooldown or 0)
	if w.Radius then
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
		Text = "Knocks enemies down & makes thieves drop stolen influencers!",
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
	cards[w.Id] = { btn = btn, status = status, w = w }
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

local function aimPosition(range: number?): Vector3
	local cam = workspace.CurrentCamera
	local ray: Ray
	if lastInputWasTouch and lastTouchPos then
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
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 1000, params)
	if hit then
		return hit.Position
	end
	local dist = math.min(1000, (range or 120) + 20)
	return ray.Origin + ray.Direction * dist
end

local function hookTool(tool: Instance)
	if not tool:IsA("Tool") or hooked[tool] then
		return
	end
	hooked[tool] = true
	tool.Activated:Connect(function()
		local id = tool:GetAttribute("WeaponId")
		if type(id) ~= "string" then
			return
		end
		local def = Config.Weapons[id]
		local cd = def and def.Cooldown or 0.3
		local now = os.clock()
		if lastFire[id] and now - lastFire[id] < cd - 0.05 then
			return
		end
		lastFire[id] = now
		ctx.Fire("WeaponFire", id, aimPosition(def and def.Range))
		Theme.PlaySound("Swoosh", 0.35, 1 + math.random() * 0.2)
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
	local backpack = player:WaitForChild("Backpack", 30)
	local function onChar(char: Model)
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
	panel = Theme.Panel(ctx.Gui, { Title = "⚔️ WEAPONS", Color = Theme.Colors.Red, Width = 900, Height = 600 })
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
	task.spawn(initTools)
end

return Weapons
