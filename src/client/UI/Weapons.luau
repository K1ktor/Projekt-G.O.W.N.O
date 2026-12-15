-- Weapons: shop panel (buy / owned / locked) + client-side tool activation -> WeaponFire.
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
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
			e.btn.Text = "R$ " .. tostring(pass and pass.Price or "?")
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
	task.spawn(initTools)
end

return Weapons
