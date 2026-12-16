-- HUD: cash (count-up), income/s, pending + collect, menu buttons, lock, rebirth, boost/shield timers.
local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Theme = require(script.Parent.Theme)
local Icons = require(script.Parent.Icons)

local HUD = {}

local ctx: any
local displayedCash = 0
local targetCash = 0
local lastCash: number? = nil

local cashLabel: TextLabel
local cashPill: Frame
local incomeLabel: TextLabel
local pendingLabel: TextLabel
local collectBtn: TextButton
local boostPill: Frame
local boostLabel: TextLabel
local shieldPill: Frame
local shieldLabel: TextLabel
local lockBtn: TextButton
local lockSub: TextLabel
local lockIconClosed: Frame
local lockIconOpen: Frame
local rebirthBtn: TextButton
local carBtn: TextButton
local eventPill: Frame
local eventLabel: TextLabel
local trunkPill: Frame
local trunkLabel: TextLabel
local unboxPill: Frame
local unboxLabel: TextLabel
local xpBar: Frame
local xpFill: Frame
local levelLabel: TextLabel
local titleLabel: TextLabel
local xpText: TextLabel
local lastLevel: number? = nil

local function snapshot(): any
	return ctx.Snapshot
end

----------------------------------------------------------------------
-- Building blocks
----------------------------------------------------------------------
local function glassPill(parent: Instance, color: Color3, strokeColor: Color3, size: UDim2, order: number?, transparency: number?): Frame
	local f = Theme.new("Frame", {
		BackgroundColor3 = color,
		BackgroundTransparency = transparency or 0.16,
		Size = size,
		LayoutOrder = order or 0,
		Parent = parent,
	})
	Theme.Corner(f, 10)
	Theme.Stroke(f, strokeColor, 2, 0.15)
	Theme.Gradient(f, Theme.Lighten(color, 0.14), Theme.Darken(color, 0.25), 90)
	return f
end

local function microChip(parent: Instance, color: Color3, order: number): (Frame, TextLabel)
	local f = Theme.new("Frame", {
		BackgroundColor3 = color,
		BackgroundTransparency = 0.18,
		Size = UDim2.fromOffset(0, 22),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = order,
		Visible = false,
		Parent = parent,
	})
	Theme.new("UISizeConstraint", { MinSize = Vector2.new(80, 22), MaxSize = Vector2.new(190, 22), Parent = f })
	Theme.new("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), Parent = f })
	Theme.Corner(f, 8)
	Theme.Stroke(f, Theme.Colors.Dark, 1.5)
	Theme.Gradient(f, Theme.Lighten(color, 0.2), Theme.Darken(color, 0.2), 90)
	local lbl = Theme.Label({
		Text = "",
		TextSize = 12,
		TextStrokeTransparency = 0.25,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 22),
		Parent = f,
	})
	Theme.new("UISizeConstraint", { MinSize = Vector2.new(64, 22), MaxSize = Vector2.new(174, 22), Parent = lbl })
	return f, lbl
end

local function recolorPill(f: Frame, color: Color3)
	if f.BackgroundColor3 == color then
		return
	end
	f.BackgroundColor3 = color
	local grad = f:FindFirstChildOfClass("UIGradient")
	if grad then
		grad.Color = ColorSequence.new(Theme.Lighten(color, 0.2), Theme.Darken(color, 0.2))
	end
end

local function menuButton(parent: Instance, iconName: string, label: string, key: string?, color: Color3, order: number, cb: () -> ()): TextButton
	local b = Theme.Button({
		Text = "",
		Color = color,
		Size = UDim2.fromOffset(50, 50),
		Radius = 12,
		StrokeThickness = 2,
		LayoutOrder = order,
		Parent = parent,
		Callback = cb,
	})
	b.Name = label
	local icon = Icons.Create(b, iconName, 26)
	icon.AnchorPoint = Vector2.new(0.5, 0)
	icon.Position = UDim2.new(0.5, 0, 0, 4)
	icon.ZIndex = 2
	Theme.Label({
		Name = "Caption",
		Text = label,
		TextSize = 10,
		TextStrokeTransparency = 0.2,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.new(0, 2, 1, -17),
		Size = UDim2.new(1, -4, 0, 14),
		ZIndex = 2,
		Parent = b,
	})
	-- badge (red dot with count/!) used by Rewards etc.
	local badge = Theme.new("Frame", {
		Name = "Badge",
		BackgroundColor3 = Theme.Colors.Red,
		Size = UDim2.fromOffset(18, 18),
		Position = UDim2.new(0, -5, 0, -5),
		Visible = false,
		ZIndex = 3,
		Parent = b,
	})
	Theme.Corner(badge, 9)
	Theme.Stroke(badge, Color3.new(1, 1, 1), 1.5)
	Theme.Label({ Name = "Text", Text = "!", TextSize = 11, Size = UDim2.fromScale(1, 1), ZIndex = 4, Parent = badge })
	if key and not Theme.IsTouch() then
		local k = Theme.new("Frame", {
			BackgroundColor3 = Theme.Colors.Dark,
			Size = UDim2.fromOffset(16, 16),
			Position = UDim2.new(1, -11, 0, -4),
			ZIndex = 3,
			Parent = b,
		})
		Theme.Corner(k, 5)
		Theme.Stroke(k, Color3.new(1, 1, 1), 1.5)
		Theme.Label({ Text = key, TextSize = 10, Size = UDim2.fromScale(1, 1), ZIndex = 4, Parent = k })
	end
	return b
end

----------------------------------------------------------------------
-- Actions
----------------------------------------------------------------------
function HUD.ToggleLock()
	local s = snapshot()
	if not s then
		return
	end
	if not ctx.HasBuildingKind("Lock") then
		ctx.Toast("🔒 Build a Gate on your plot first to lock your base!", Theme.Colors.Orange)
		return
	end
	local now = Theme.Now()
	if (s.LockedUntil or 0) > now then
		ctx.Toast("Your base is already locked!", Theme.Colors.Green)
		return
	end
	if (s.LockReadyAt or 0) > now then
		ctx.Toast("Lock is on cooldown: " .. Theme.Time((s.LockReadyAt or 0) - now), Theme.Colors.Orange)
		return
	end
	ctx.Fire("ToggleLock")
end

function HUD.Rebirth()
	local s = snapshot()
	if not s then
		return
	end
	local rebirths = s.Rebirths or 0
	local cost = s.RebirthCost or Config.Game.RebirthBaseCost * (rebirths + 1)
	if (s.Cash or 0) < cost then
		ctx.Toast("♻️ You need " .. Theme.Money(cost) .. " to Rebirth!", Theme.Colors.Orange)
		return
	end
	local newMult = 1 + (rebirths + 1) * Config.Game.RebirthMultiplierStep
	local newMultStr = string.format("%.2f", newMult):gsub("%.?0+$", "")
	ctx.Confirm(
		"REBIRTH?",
		string.format(
			"Costs %s.\nResets ONLY Cash, Pending & Buildings.\nYour Influencers, Index, Vehicles & Weapons STAY!\nGet a PERMANENT x%s income multiplier!",
			Theme.Money(cost),
			newMultStr
		),
		"REBIRTH!",
		Theme.Colors.Pink,
		function()
			ctx.Fire("Rebirth")
		end
	)
end

function HUD.Collect()
	local s = snapshot()
	if s and s.Passes and s.Passes.AutoCollect then
		ctx.Toast("Auto Collect is on — cash goes straight to your wallet!", Theme.Colors.Green)
		return
	end
	if s and (s.Pending or 0) <= 0 then
		ctx.Toast("Nothing to collect yet. Get more influencers!", Theme.Colors.Grey)
		return
	end
	ctx.Fire("CollectCash")
end

----------------------------------------------------------------------
function HUD.Init(c: any)
	ctx = c
	local gui = ctx.Gui

	------------------------------------------------------------------ top bar
	local top = Theme.new("Frame", {
		Name = "TopBar",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 4),
		Size = UDim2.fromOffset(540, 92),
		Parent = gui,
	})
	local function updateTopInset()
		local inset = GuiService:GetGuiInset()
		top.Position = UDim2.new(0.5, 0, 0, math.max(4, math.ceil(inset.Y) + 2))
	end
	updateTopInset()
	pcall(function()
		GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(updateTopInset)
	end)
	ctx.HudTop = top
	Theme.HudScale(top, 540, nil)
	local topRow = Theme.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 38),
		Parent = top,
	})
	local topList = Theme.List(topRow, 6, true, Enum.HorizontalAlignment.Center)
	topList.VerticalAlignment = Enum.VerticalAlignment.Center

	cashPill = glassPill(topRow, Color3.fromRGB(16, 62, 34), Color3.fromRGB(52, 195, 90), UDim2.fromOffset(195, 36), 1, 0.16)
	local cashIcon = Icons.Create(cashPill, "Cash", 24)
	cashIcon.AnchorPoint = Vector2.new(0, 0.5)
	cashIcon.Position = UDim2.new(0, 6, 0.5, 0)
	cashLabel = Theme.Label({
		Name = "Cash",
		Text = "$0",
		TextSize = 19,
		TextColor3 = Theme.Colors.White,
		TextStrokeTransparency = 0.25,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(36, 2),
		Size = UDim2.new(1, -42, 0, 20),
		Parent = cashPill,
	})
	incomeLabel = Theme.Label({
		Name = "Income",
		Text = "+$0/s",
		TextSize = 11,
		Font = Theme.FontBold,
		TextColor3 = Color3.fromRGB(155, 255, 175),
		TextStrokeTransparency = 0.35,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(36, 21),
		Size = UDim2.new(1, -42, 0, 13),
		Parent = cashPill,
	})

	local pendingPill = glassPill(topRow, Color3.fromRGB(46, 26, 86), Color3.fromRGB(155, 95, 255), UDim2.fromOffset(168, 36), 2, 0.16)
	pendingLabel = Theme.Label({
		Name = "Pending",
		Text = "💰 $0",
		TextSize = 15,
		TextStrokeTransparency = 0.25,
		TextColor3 = Theme.Colors.Yellow,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = false,
		TextScaled = true,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(8, 0),
		Size = UDim2.new(1, -78, 1, 0),
		Parent = pendingPill,
	})
	Theme.new("UITextSizeConstraint", { MinTextSize = 11, MaxTextSize = 15, Parent = pendingLabel })
	collectBtn = Theme.Button({
		Text = "COLLECT",
		Color = Theme.Colors.Yellow,
		TextColor = Theme.Colors.White,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -5, 0.5, 0),
		Size = UDim2.fromOffset(64, 26),
		TextSize = 11,
		Radius = 8,
		StrokeThickness = 1.5,
		Parent = pendingPill,
		Callback = HUD.Collect,
	})

	-- inline compact level + title + XP pill (hidden until server sends Level)
	xpBar = glassPill(topRow, Theme.Colors.Dark, Color3.fromRGB(95, 85, 160), UDim2.fromOffset(152, 36), 3, 0.18)
	xpBar.Name = "XPBar"
	xpBar.Visible = false
	Theme.new("UIScale", { Name = "Pop", Parent = xpBar })
	local lvChip = Theme.new("Frame", {
		BackgroundColor3 = Theme.Colors.Yellow,
		Position = UDim2.fromOffset(5, 4),
		Size = UDim2.fromOffset(42, 22),
		ZIndex = 2,
		Parent = xpBar,
	})
	Theme.Corner(lvChip, 7)
	Theme.Stroke(lvChip, Theme.Colors.Dark, 1.5)
	levelLabel = Theme.Label({
		Text = "Lv 1",
		TextSize = 12,
		TextColor3 = Theme.Colors.Dark,
		TextStrokeTransparency = 1,
		TextWrapped = false,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 3,
		Parent = lvChip,
	})
	titleLabel = Theme.Label({
		Text = "",
		TextSize = 11,
		TextStrokeTransparency = 0.25,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(51, 2),
		Size = UDim2.new(1, -56, 0, 12),
		ZIndex = 2,
		Parent = xpBar,
	})
	xpText = Theme.Label({
		Text = "",
		TextSize = 10,
		Font = Theme.FontBold,
		TextColor3 = Theme.Colors.SubText,
		TextStrokeTransparency = 0.35,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(51, 14),
		Size = UDim2.new(1, -56, 0, 11),
		ZIndex = 2,
		Parent = xpBar,
	})
	local xpTrack = Theme.new("Frame", {
		BackgroundColor3 = Color3.fromRGB(34, 28, 56),
		ClipsDescendants = true,
		Position = UDim2.new(0, 5, 1, -8),
		Size = UDim2.new(1, -10, 0, 6),
		ZIndex = 2,
		Parent = xpBar,
	})
	Theme.Corner(xpTrack, 3)
	xpFill = Theme.new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), Size = UDim2.fromScale(0, 1), ZIndex = 3, Parent = xpTrack })
	Theme.Corner(xpFill, 3)
	Theme.new("UIGradient", { Color = ColorSequence.new(Theme.Colors.Cyan, Theme.Colors.Purple), Parent = xpFill })

	-- objective slot (tutorial step / next goal bar), filled by Objective.luau
	ctx.ObjectiveSlot = Theme.new("Frame", {
		Name = "ObjectiveSlot",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 40),
		Size = UDim2.new(1, 0, 0, 24),
		Parent = top,
	})

	-- micro status chips row (boost / shield / event / cargo / unboxing)
	local statusRow = Theme.new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 67),
		Size = UDim2.new(1, 0, 0, 22),
		Parent = top,
	})
	Theme.List(statusRow, 6, true, Enum.HorizontalAlignment.Center)
	boostPill, boostLabel = microChip(statusRow, Theme.Colors.Orange, 1)
	shieldPill, shieldLabel = microChip(statusRow, Theme.Colors.Cyan, 2)
	eventPill, eventLabel = microChip(statusRow, Theme.Colors.Pink, 3)
	trunkPill, trunkLabel = microChip(statusRow, Theme.Colors.Cyan, 4)
	unboxPill, unboxLabel = microChip(statusRow, Theme.Colors.Orange, 5)

	------------------------------------------------------------------ left menu (bottom-left)
	local left = Theme.new("Frame", {
		Name = "Menu",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 8, 1, -10),
		Size = UDim2.fromOffset(108, 218),
		Parent = gui,
	})
	Theme.HudScale(left, nil, 230)
	local grid = Theme.new("UIGridLayout", {
		CellSize = UDim2.fromOffset(50, 50),
		CellPadding = UDim2.fromOffset(5, 5),
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirectionMaxCells = 2,
		Parent = left,
	})
	grid.VerticalAlignment = Enum.VerticalAlignment.Bottom
	menuButton(left, "Crates", "Crates", "C", Theme.Colors.Orange, 1, function()
		ctx.TogglePanel("Crates")
	end)
	menuButton(left, "Inventory", "Inventory", "I", Theme.Colors.Blue, 2, function()
		ctx.TogglePanel("Inventory")
	end)
	menuButton(left, "Garage", "Garage", "G", Theme.Colors.Cyan, 3, function()
		ctx.TogglePanel("Garage")
	end)
	menuButton(left, "Weapons", "Weapons", nil, Theme.Colors.Red, 4, function()
		ctx.TogglePanel("Weapons")
	end)
	menuButton(left, "Store", "Store", nil, Theme.Colors.Robux, 5, function()
		ctx.TogglePanel("Store")
	end)
	rebirthBtn = menuButton(left, "Rebirth", "Rebirth", nil, Theme.Colors.Pink, 6, HUD.Rebirth)
	ctx.MenuButtons = {
		Rewards = menuButton(left, "Rewards", "Rewards", nil, Theme.Colors.Green, 7, function()
			ctx.TogglePanel("Rewards")
		end),
		Index = menuButton(left, "Index", "Index", nil, Theme.Colors.Purple, 8, function()
			ctx.TogglePanel("Index")
		end),
	}

	------------------------------------------------------------------ right side (bottom-right cluster)
	local right = Theme.new("Frame", {
		Name = "RightButtons",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -8, 1, -10),
		Size = UDim2.fromOffset(104, 116),
		Parent = gui,
	})
	Theme.HudScale(right, nil, 130)
	local rightList = Theme.List(right, 5, false, Enum.HorizontalAlignment.Right)
	rightList.VerticalAlignment = Enum.VerticalAlignment.Bottom

	lockBtn = Theme.Button({
		Text = "",
		Color = Theme.Colors.Green,
		Size = UDim2.fromOffset(104, 38),
		Radius = 10,
		StrokeThickness = 2,
		LayoutOrder = 1,
		Parent = right,
		Callback = HUD.ToggleLock,
	})
	lockBtn.Name = "Lock"
	lockIconClosed = Icons.Create(lockBtn, "Lock", 19)
	lockIconClosed.AnchorPoint = Vector2.new(0, 0.5)
	lockIconClosed.Position = UDim2.new(0, 6, 0.5, 0)
	lockIconClosed.ZIndex = 2
	lockIconClosed.Visible = false

	lockIconOpen = Icons.Create(lockBtn, "Unlock", 19)
	lockIconOpen.AnchorPoint = Vector2.new(0, 0.5)
	lockIconOpen.Position = UDim2.new(0, 6, 0.5, 0)
	lockIconOpen.ZIndex = 2

	lockSub = Theme.Label({
		Name = "Status",
		Text = "LOCK" .. (if Theme.IsTouch() then "" else " [L]"),
		TextSize = 12,
		TextStrokeTransparency = 0.25,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = false,
		TextScaled = true,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 27, 0.5, 0),
		Size = UDim2.new(1, -32, 0, 24),
		ZIndex = 2,
		Parent = lockBtn,
	})
	Theme.new("UITextSizeConstraint", { MinTextSize = 9, MaxTextSize = 12, Parent = lockSub })

	carBtn = Theme.Button({
		Text = "",
		Color = Theme.Colors.Blue,
		Size = UDim2.fromOffset(104, 34),
		Radius = 10,
		StrokeThickness = 2,
		LayoutOrder = 2,
		Parent = right,
		Callback = function()
			ctx.SpawnLastVehicle()
		end,
	})
	carBtn.Name = "Car"
	local carIcon = Icons.Create(carBtn, "Car", 19)
	carIcon.AnchorPoint = Vector2.new(0, 0.5)
	carIcon.Position = UDim2.new(0, 6, 0.5, 0)
	carIcon.ZIndex = 2
	Theme.Label({
		Text = "CAR" .. (if Theme.IsTouch() then "" else " [F]"),
		TextSize = 12,
		TextStrokeTransparency = 0.25,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = false,
		Position = UDim2.fromOffset(27, 0),
		Size = UDim2.new(1, -32, 1, 0),
		ZIndex = 2,
		Parent = carBtn,
	})

	local settingsBtn = Theme.Button({
		Text = "",
		Color = Theme.Colors.Purple,
		Size = UDim2.fromOffset(104, 30),
		Radius = 10,
		StrokeThickness = 2,
		LayoutOrder = 3,
		Parent = right,
		Callback = function()
			ctx.TogglePanel("Settings")
		end,
	})
	settingsBtn.Name = "Settings"
	local settingsIcon = Icons.Create(settingsBtn, "Settings", 18)
	settingsIcon.AnchorPoint = Vector2.new(0, 0.5)
	settingsIcon.Position = UDim2.new(0, 6, 0.5, 0)
	settingsIcon.ZIndex = 2
	Theme.Label({
		Text = "SETTINGS",
		TextSize = 11,
		TextStrokeTransparency = 0.25,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = false,
		Position = UDim2.fromOffset(27, 0),
		Size = UDim2.new(1, -32, 1, 0),
		ZIndex = 2,
		Parent = settingsBtn,
	})

	------------------------------------------------------------------ updates
	local function applySnapshot(s: any)
		targetCash = s.Cash or 0
		if lastCash and targetCash > lastCash then
			local delta = targetCash - lastCash
			if delta >= 1 then
				ctx.Effects.FloatText("+" .. Theme.Money(delta), Theme.Colors.Cash, UDim2.new(0.5, 0, 0, 110))
				local sc = cashPill:FindFirstChild("Bump") :: UIScale?
				if not sc then
					sc = Theme.new("UIScale", { Name = "Bump", Parent = cashPill })
				end
				if sc then
					sc.Scale = 1.08
					Theme.Tween(sc, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
				end
			end
		elseif lastCash == nil then
			-- first snapshot: show it right away (the count-up loop only runs on changes)
			displayedCash = targetCash
			cashLabel.Text = Theme.Money(math.floor(targetCash + 0.5))
		end
		lastCash = targetCash
		incomeLabel.Text = "+" .. Theme.Money(s.IncomePerSecond or 0) .. "/s"
		if s.IncomeMultiplier and s.IncomeMultiplier > 1 then
			incomeLabel.Text ..= string.format(" (x%s)", (string.format("%.2f", s.IncomeMultiplier):gsub("%.?0+$", "")))
		end
		if type(s.FriendBonus) == "number" and s.FriendBonus > 0 then
			incomeLabel.Text ..= string.format(" 👥+%d%%", math.floor(s.FriendBonus * 100 + 0.5))
		end
		pendingLabel.Text = "💰 " .. Theme.Money(s.Pending or 0)
		if type(s.Level) == "number" then
			xpBar.Visible = true
			levelLabel.Text = "Lv " .. s.Level
			titleLabel.Text = tostring(s.Title or "")
			titleLabel.TextColor3 = if typeof(s.TitleColor) == "Color3" then s.TitleColor else Theme.Colors.White
			local need = tonumber(s.XPToNext) or 0
			local xp = tonumber(s.XP) or 0
			if need > 0 then
				xpText.Text = string.format("%s/%s XP", Config.FormatNumber(math.floor(xp)), Config.FormatNumber(need))
				Theme.Tween(xpFill, 0.4, { Size = UDim2.fromScale(math.clamp(xp / need, 0, 1), 1) })
			else
				xpText.Text = "MAX LEVEL"
				xpFill.Size = UDim2.fromScale(1, 1)
			end
			if lastLevel and s.Level > lastLevel then
				local pop = xpBar:FindFirstChild("Pop") :: UIScale
				pop.Scale = 1.25
				Theme.Tween(pop, 0.6, { Scale = 1 }, Enum.EasingStyle.Elastic)
				ctx.Effects.FloatText("⭐ LEVEL " .. s.Level .. "!", Theme.Colors.Yellow, UDim2.new(0.5, 0, 0, 140))
				ctx.Effects.Confetti(30, { Theme.Colors.Yellow, Theme.Colors.Cyan, Theme.Colors.Purple })
				Theme.PlaySound("LevelUp", 0.6)
			end
			lastLevel = s.Level
		end
		if s.Passes and s.Passes.AutoCollect then
			collectBtn.Text = "AUTO ✓"
			Theme.SetButtonColor(collectBtn, Theme.Colors.Green)
		else
			collectBtn.Text = "COLLECT"
			Theme.SetButtonColor(collectBtn, if (s.Pending or 0) > 0 then Theme.Colors.Yellow else Theme.Colors.Grey)
		end
		local cost = s.RebirthCost or Config.Game.RebirthBaseCost * ((s.Rebirths or 0) + 1)
		local cap = rebirthBtn:FindFirstChild("Caption") :: TextLabel?
		if cap then
			cap.Text = Theme.Money(cost)
			cap.TextColor3 = if (s.Cash or 0) >= cost then Theme.Colors.Yellow else Theme.Colors.White
		end
	end

	ctx.SnapshotChanged:Connect(applySnapshot)
	if ctx.Snapshot then
		applySnapshot(ctx.Snapshot)
	end

	RunService.RenderStepped:Connect(function(dt)
		if displayedCash ~= targetCash then
			local diff = targetCash - displayedCash
			if math.abs(diff) < 1 then
				displayedCash = targetCash
			else
				displayedCash += diff * math.min(1, dt * 7)
				if math.abs(targetCash - displayedCash) < 1 then
					displayedCash = targetCash
				end
			end
			cashLabel.Text = Theme.Money(math.floor(displayedCash + 0.5))
		end
	end)

	-- timers (4x per second)
	task.spawn(function()
		while true do
			local s = snapshot()
			if s then
				local now = Theme.Now()
				-- server boost
				local boostLeft = (s.ServerBoostUntil or 0) - now
				if boostLeft > 0 then
					boostPill.Visible = true
					boostLabel.Text = "🔥 x2 CASH " .. Theme.Time(boostLeft)
				else
					boostPill.Visible = false
				end
				-- next server event (EventService sets Workspace attributes, os.time based)
				local evAt = workspace:GetAttribute("NextEventAt")
				local evName = workspace:GetAttribute("NextEventName")
				local evLeft = if type(evAt) == "number" then evAt - now else -1
				if evLeft > 0 and evLeft < 3600 and type(evName) == "string" and evName ~= "" and boostLeft <= 0 then
					eventPill.Visible = true
					eventLabel.Text = string.format("🎉 %s in %s", evName, Theme.Time(evLeft))
				else
					eventPill.Visible = false
				end
				-- shield
				local shieldLeft = (s.ShieldUntil or 0) - now
				if shieldLeft > 0 then
					shieldPill.Visible = true
					shieldLabel.Text = "🛡️ SHIELD " .. Theme.Time(shieldLeft)
				else
					shieldPill.Visible = false
				end
				-- carried crates (trunk cargo)
				local carried = if type(s.CarriedCrates) == "table" then s.CarriedCrates else nil
				local carriedCount = if carried then (tonumber(carried.Count) or 0) else 0
				if carriedCount > 0 then
					local carriedMax = math.max(1, tonumber(carried and carried.Max) or 1)
					trunkPill.Visible = true
					if carriedCount >= carriedMax then
						recolorPill(trunkPill, Theme.Colors.Green)
						trunkLabel.TextColor3 = Theme.Colors.Yellow
						trunkLabel.Text = string.format("📦 FULL %d/%d → BASE!", carriedCount, carriedMax)
					else
						recolorPill(trunkPill, Theme.Colors.Cyan)
						trunkLabel.TextColor3 = Theme.Colors.White
						trunkLabel.Text = string.format("📦 CARGO: %d/%d", carriedCount, carriedMax)
					end
				else
					trunkPill.Visible = false
				end
				-- base unboxing pads
				local baseCount, readyCount, minRemaining = 0, 0, math.huge
				local padLimit = tonumber(s.UnboxPadCount) or (Config.Game.BaseUnboxPads or 4)
				if type(s.BaseCrates) == "table" then
					for k, entry in s.BaseCrates do
						if type(entry) == "table" and (entry.CrateId or entry.Id) then
							local padIdx = tonumber(entry.PadIndex) or tonumber(k) or 1
							if padIdx >= 1 and padIdx <= padLimit then
								baseCount += 1
								local unlockAt = tonumber(entry.UnlockAt) or 0
								if now >= unlockAt then
									readyCount += 1
								else
									minRemaining = math.min(minRemaining, unlockAt - now)
								end
							end
						end
					end
				end
				if baseCount > 0 then
					unboxPill.Visible = true
					if readyCount > 0 then
						recolorPill(unboxPill, Theme.Colors.Green)
						unboxLabel.Text = "🎁 " .. tostring(readyCount) .. " READY AT BASE!"
					else
						recolorPill(unboxPill, Theme.Colors.Orange)
						local rem = if minRemaining < math.huge then minRemaining else 0
						local stashCount = if type(s.CrateStash) == "table" then #s.CrateStash else 0
						local txt = "⏳ CRATE: " .. Theme.Time(rem)
						if stashCount > 0 then
							txt ..= " (+" .. tostring(stashCount) .. ")"
						end
						unboxLabel.Text = txt
					end
				else
					unboxPill.Visible = false
				end
				-- lock
				if not ctx.HasBuildingKind("Lock") then
					Theme.SetButtonColor(lockBtn, Theme.Colors.Grey)
					lockSub.Text = "NEED GATE"
					lockIconClosed.Visible = false
					lockIconOpen.Visible = true
				elseif (s.LockedUntil or 0) > now then
					Theme.SetButtonColor(lockBtn, Theme.Colors.Green)
					lockSub.Text = "LOCKED " .. Theme.Time((s.LockedUntil or 0) - now)
					lockIconClosed.Visible = true
					lockIconOpen.Visible = false
				elseif (s.LockReadyAt or 0) > now then
					Theme.SetButtonColor(lockBtn, Theme.Colors.Grey)
					lockSub.Text = "READY " .. Theme.Time((s.LockReadyAt or 0) - now)
					lockIconClosed.Visible = false
					lockIconOpen.Visible = true
				else
					Theme.SetButtonColor(lockBtn, Theme.Colors.Orange)
					lockSub.Text = "LOCK" .. (if Theme.IsTouch() then "" else " [L]")
					lockIconClosed.Visible = false
					lockIconOpen.Visible = true
				end
			end
			task.wait(0.25)
		end
	end)
end

return HUD
