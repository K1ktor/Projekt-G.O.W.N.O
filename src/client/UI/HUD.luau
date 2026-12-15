-- HUD: cash (count-up), income/s, pending + collect, menu buttons, lock, rebirth, boost/shield timers.
local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Theme = require(script.Parent.Theme)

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
local function pill(parent: Instance, color: Color3, size: UDim2, order: number?): Frame
	local f = Theme.new("Frame", {
		BackgroundColor3 = color,
		Size = size,
		LayoutOrder = order or 0,
		Parent = parent,
	})
	Theme.Corner(f, 18)
	Theme.Stroke(f, Theme.Colors.Dark, 4)
	Theme.Gradient(f, Theme.Lighten(color, 0.2), Theme.Darken(color, 0.2), 90)
	return f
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

local function menuButton(parent: Instance, emoji: string, label: string, key: string?, color: Color3, order: number, cb: () -> ()): TextButton
	local b = Theme.Button({
		Text = "",
		Color = color,
		Size = UDim2.fromOffset(86, 86),
		Radius = 20,
		LayoutOrder = order,
		Parent = parent,
		Callback = cb,
	})
	b.Name = label
	Theme.Label({
		Text = emoji,
		TextSize = 38,
		TextStrokeTransparency = 1,
		Position = UDim2.fromOffset(0, 4),
		Size = UDim2.new(1, 0, 0, 46),
		Parent = b,
	})
	Theme.Label({
		Name = "Caption",
		Text = label,
		TextSize = 17,
		TextStrokeTransparency = 0,
		Position = UDim2.new(0, 0, 1, -32),
		Size = UDim2.new(1, 0, 0, 26),
		Parent = b,
	})
	-- badge (red dot with count/!) used by Rewards etc.
	local badge = Theme.new("Frame", {
		Name = "Badge",
		BackgroundColor3 = Theme.Colors.Red,
		Size = UDim2.fromOffset(30, 30),
		Position = UDim2.new(0, -10, 0, -10),
		Visible = false,
		ZIndex = 3,
		Parent = b,
	})
	Theme.Corner(badge, 15)
	Theme.Stroke(badge, Color3.new(1, 1, 1), 2)
	Theme.Label({ Name = "Text", Text = "!", TextSize = 18, Size = UDim2.fromScale(1, 1), ZIndex = 4, Parent = badge })
	if key and not Theme.IsTouch() then
		local k = Theme.new("Frame", {
			BackgroundColor3 = Theme.Colors.Dark,
			Size = UDim2.fromOffset(26, 26),
			Position = UDim2.new(1, -16, 0, -8),
			Parent = b,
		})
		Theme.Corner(k, 8)
		Theme.Stroke(k, Color3.new(1, 1, 1), 2)
		Theme.Label({ Text = key, TextSize = 16, Size = UDim2.fromScale(1, 1), Parent = k })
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
		Position = UDim2.new(0.5, 0, 0, 8),
		Size = UDim2.fromOffset(640, 216),
		Parent = gui,
	})
	local function updateTopInset()
		local inset = GuiService:GetGuiInset()
		top.Position = UDim2.new(0.5, 0, 0, math.max(8, math.ceil(inset.Y) + 6))
	end
	updateTopInset()
	pcall(function()
		GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(updateTopInset)
	end)
	ctx.HudTop = top
	Theme.AutoScale(top, 640, nil)
	local topRow = Theme.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 84),
		Parent = top,
	})
	Theme.List(topRow, 12, true, Enum.HorizontalAlignment.Center)

	cashPill = pill(topRow, Theme.Colors.Green, UDim2.fromOffset(330, 80), 1)
	local cashIcon = Theme.new("Frame", {
		BackgroundColor3 = Theme.Colors.Yellow,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 10, 0.5, 0),
		Size = UDim2.fromOffset(58, 58),
		Parent = cashPill,
	})
	Theme.Corner(cashIcon, 29)
	Theme.Stroke(cashIcon, Theme.Colors.Dark, 3)
	Theme.Label({ Text = "$", TextSize = 40, TextColor3 = Theme.Colors.GreenDark, TextStrokeTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = cashIcon })
	cashLabel = Theme.Label({
		Name = "Cash",
		Text = "$0",
		TextSize = 44,
		TextStrokeTransparency = 0,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(78, 2),
		Size = UDim2.new(1, -86, 0, 50),
		Parent = cashPill,
	})
	incomeLabel = Theme.Label({
		Name = "Income",
		Text = "+$0/s",
		TextSize = 20,
		TextColor3 = Color3.fromRGB(230, 255, 200),
		TextStrokeTransparency = 0.2,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(80, 48),
		Size = UDim2.new(1, -86, 0, 24),
		Parent = cashPill,
	})

	local pendingPill = pill(topRow, Theme.Colors.Purple, UDim2.fromOffset(270, 80), 2)
	Theme.Label({
		Text = "💰 PENDING",
		TextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(14, 6),
		Size = UDim2.new(0, 130, 0, 20),
		Parent = pendingPill,
	})
	pendingLabel = Theme.Label({
		Name = "Pending",
		Text = "$0",
		TextSize = 32,
		TextStrokeTransparency = 0,
		TextColor3 = Theme.Colors.Yellow,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(14, 28),
		Size = UDim2.new(0, 130, 0, 40),
		Parent = pendingPill,
	})
	collectBtn = Theme.Button({
		Text = "COLLECT",
		Color = Theme.Colors.Yellow,
		TextColor = Theme.Colors.White,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -10, 0.5, 0),
		Size = UDim2.fromOffset(112, 58),
		TextSize = 20,
		Parent = pendingPill,
		Callback = HUD.Collect,
	})

	-- level + title + XP bar (LevelService snapshot fields), hidden until the server sends Level
	xpBar = Theme.new("Frame", {
		Name = "XPBar",
		BackgroundColor3 = Theme.Colors.Dark,
		BackgroundTransparency = 0.15,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 90),
		Size = UDim2.fromOffset(610, 28),
		Visible = false,
		Parent = top,
	})
	Theme.Corner(xpBar, 14)
	Theme.Stroke(xpBar, Theme.Colors.Dark, 3)
	Theme.new("UIScale", { Name = "Pop", Parent = xpBar })
	local xpTrack = Theme.new("Frame", { BackgroundTransparency = 1, ClipsDescendants = true, Size = UDim2.fromScale(1, 1), Parent = xpBar })
	Theme.Corner(xpTrack, 14)
	xpFill = Theme.new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), Size = UDim2.fromScale(0, 1), Parent = xpTrack })
	Theme.Corner(xpFill, 14)
	Theme.new("UIGradient", { Color = ColorSequence.new(Theme.Colors.Cyan, Theme.Colors.Purple), Parent = xpFill })
	local lvChip = Theme.new("Frame", {
		BackgroundColor3 = Theme.Colors.Yellow,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, -6, 0.5, 0),
		Size = UDim2.fromOffset(78, 34),
		ZIndex = 2,
		Parent = xpBar,
	})
	Theme.Corner(lvChip, 12)
	Theme.Stroke(lvChip, Theme.Colors.Dark, 3)
	levelLabel = Theme.Label({ Text = "Lv 1", TextSize = 20, TextColor3 = Theme.Colors.Dark, TextStrokeTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 3, Parent = lvChip })
	titleLabel = Theme.Label({
		Text = "",
		TextSize = 17,
		TextStrokeTransparency = 0,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(82, 0),
		Size = UDim2.new(0.5, -82, 1, 0),
		ZIndex = 2,
		Parent = xpBar,
	})
	xpText = Theme.Label({
		Text = "",
		TextSize = 15,
		TextStrokeTransparency = 0,
		TextXAlignment = Enum.TextXAlignment.Right,
		Position = UDim2.new(0.5, 0, 0, 0),
		Size = UDim2.new(0.5, -12, 1, 0),
		ZIndex = 2,
		Parent = xpBar,
	})

	-- objective slot (tutorial step / next goal bar), filled by Objective.luau
	ctx.ObjectiveSlot = Theme.new("Frame", {
		Name = "ObjectiveSlot",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 124),
		Size = UDim2.new(1, 0, 0, 44),
		Parent = top,
	})

	-- status row (boost / shield / event countdown)
	local statusRow = Theme.new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 176),
		Size = UDim2.new(1, 0, 0, 40),
		Parent = top,
	})
	Theme.List(statusRow, 10, true, Enum.HorizontalAlignment.Center)
	boostPill = pill(statusRow, Theme.Colors.Orange, UDim2.fromOffset(300, 38), 1)
	boostPill.Visible = false
	boostLabel = Theme.Label({ Text = "", TextSize = 20, TextStrokeTransparency = 0, Size = UDim2.fromScale(1, 1), Parent = boostPill })
	shieldPill = pill(statusRow, Theme.Colors.Cyan, UDim2.fromOffset(220, 38), 2)
	shieldPill.Visible = false
	shieldLabel = Theme.Label({ Text = "", TextSize = 20, TextStrokeTransparency = 0, Size = UDim2.fromScale(1, 1), Parent = shieldPill })
	eventPill = pill(statusRow, Theme.Colors.Pink, UDim2.fromOffset(260, 38), 3)
	eventPill.Visible = false
	eventLabel = Theme.Label({ Text = "", TextSize = 19, TextStrokeTransparency = 0, Size = UDim2.fromScale(1, 1), Parent = eventPill })

	trunkPill = pill(statusRow, Theme.Colors.Cyan, UDim2.fromOffset(220, 38), 4)
	trunkPill.Visible = false
	trunkLabel = Theme.Label({
		Text = "",
		TextSize = 19,
		TextStrokeTransparency = 0,
		TextScaled = true,
		Position = UDim2.fromOffset(10, 0),
		Size = UDim2.new(1, -20, 1, 0),
		Parent = trunkPill,
	})
	Theme.new("UITextSizeConstraint", { MaxTextSize = 19, MinTextSize = 11, Parent = trunkLabel })

	unboxPill = pill(statusRow, Theme.Colors.Orange, UDim2.fromOffset(265, 38), 5)
	unboxPill.Visible = false
	unboxLabel = Theme.Label({
		Text = "",
		TextSize = 19,
		TextStrokeTransparency = 0,
		TextScaled = true,
		Position = UDim2.fromOffset(10, 0),
		Size = UDim2.new(1, -20, 1, 0),
		Parent = unboxPill,
	})
	Theme.new("UITextSizeConstraint", { MaxTextSize = 19, MinTextSize = 11, Parent = unboxLabel })

	------------------------------------------------------------------ left menu
	local left = Theme.new("Frame", {
		Name = "Menu",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 14, 0.5, 20),
		Size = UDim2.fromOffset(190, 400),
		Parent = gui,
	})
	-- Desktop: anchored bottom-left so Roblox's chat window (top-left) never covers it.
	-- Phone: chat is collapsed by default, so keep it vertically centered.
	Theme.CustomScale(left, function(sc, vp)
		local s = math.min(Theme.BaseScale(), vp.Y * 0.9 / 470)
		sc.Scale = s
		if vp.Y < 600 then
			left.AnchorPoint = Vector2.new(0, 0.5)
			left.Position = UDim2.new(0, 14, 0.5, 20)
		else
			left.AnchorPoint = Vector2.new(0, 1)
			left.Position = UDim2.new(0, 14, 1, -24)
		end
	end)
	local grid = Theme.new("UIGridLayout", {
		CellSize = UDim2.fromOffset(86, 86),
		CellPadding = UDim2.fromOffset(12, 14),
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirectionMaxCells = 2,
		Parent = left,
	})
	grid.VerticalAlignment = Enum.VerticalAlignment.Center
	menuButton(left, "📦", "Crates", "C", Theme.Colors.Orange, 1, function()
		ctx.TogglePanel("Crates")
	end)
	menuButton(left, "🎒", "Inventory", "I", Theme.Colors.Blue, 2, function()
		ctx.TogglePanel("Inventory")
	end)
	menuButton(left, "🚗", "Garage", "G", Theme.Colors.Cyan, 3, function()
		ctx.TogglePanel("Garage")
	end)
	menuButton(left, "⚔️", "Weapons", nil, Theme.Colors.Red, 4, function()
		ctx.TogglePanel("Weapons")
	end)
	menuButton(left, "💎", "Store", nil, Theme.Colors.Robux, 5, function()
		ctx.TogglePanel("Store")
	end)
	rebirthBtn = menuButton(left, "♻️", "Rebirth", nil, Theme.Colors.Pink, 6, HUD.Rebirth)
	ctx.MenuButtons = {
		Rewards = menuButton(left, "🎁", "Rewards", nil, Theme.Colors.Green, 7, function()
			ctx.TogglePanel("Rewards")
		end),
		Index = menuButton(left, "📖", "Index", nil, Theme.Colors.Purple, 8, function()
			ctx.TogglePanel("Index")
		end),
	}

	------------------------------------------------------------------ right side (lock + car)
	local right = Theme.new("Frame", {
		Name = "RightButtons",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -14, 0.42, 0),
		Size = UDim2.fromOffset(150, 330),
		Parent = gui,
	})
	Theme.AutoScale(right, nil, 460)
	Theme.List(right, 12, false, Enum.HorizontalAlignment.Right)

	lockBtn = Theme.Button({
		Text = "",
		Color = Theme.Colors.Green,
		Size = UDim2.fromOffset(150, 110),
		Radius = 22,
		LayoutOrder = 1,
		Parent = right,
		Callback = HUD.ToggleLock,
	})
	lockBtn.Name = "Lock"
	Theme.Label({ Name = "Icon", Text = "🔒", TextSize = 40, TextStrokeTransparency = 1, Position = UDim2.fromOffset(0, 6), Size = UDim2.new(1, 0, 0, 46), Parent = lockBtn })
	lockSub = Theme.Label({
		Name = "Status",
		Text = "LOCK" .. Theme.KeyHint("L"),
		TextSize = 20,
		TextStrokeTransparency = 0,
		Position = UDim2.new(0, 4, 1, -54),
		Size = UDim2.new(1, -8, 0, 48),
		Parent = lockBtn,
	})

	carBtn = Theme.Button({
		Text = "",
		Color = Theme.Colors.Blue,
		Size = UDim2.fromOffset(150, 80),
		Radius = 22,
		LayoutOrder = 2,
		Parent = right,
		Callback = function()
			ctx.SpawnLastVehicle()
		end,
	})
	carBtn.Name = "Car"
	Theme.Label({ Text = "🚗", TextSize = 34, TextStrokeTransparency = 1, Position = UDim2.fromOffset(0, 2), Size = UDim2.new(1, 0, 0, 42), Parent = carBtn })
	Theme.Label({ Text = "SPAWN CAR" .. Theme.KeyHint("F"), TextSize = 16, TextStrokeTransparency = 0, Position = UDim2.new(0, 0, 1, -32), Size = UDim2.new(1, 0, 0, 26), Parent = carBtn })

	local settingsBtn = Theme.Button({
		Text = "",
		Color = Theme.Colors.Purple,
		Size = UDim2.fromOffset(150, 50),
		Radius = 18,
		LayoutOrder = 3,
		Parent = right,
		Callback = function()
			ctx.TogglePanel("Settings")
		end,
	})
	settingsBtn.Name = "Settings"
	-- Crisp primitive vector gear icon (guaranteed visible regardless of OS emoji fonts)
	local gearIcon = Theme.new("Frame", {
		Name = "GearIcon",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 12, 0.5, 0),
		Size = UDim2.fromOffset(26, 26),
		ZIndex = 2,
		Parent = settingsBtn,
	})
	for _, rot in { 0, 45, 90, 135 } do
		local tooth = Theme.new("Frame", {
			BackgroundColor3 = Theme.Colors.White,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(6, 24),
			Rotation = rot,
			ZIndex = 2,
			Parent = gearIcon,
		})
		Theme.Corner(tooth, 2)
	end
	local gearRing = Theme.new("Frame", {
		BackgroundColor3 = Theme.Colors.White,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(17, 17),
		ZIndex = 3,
		Parent = gearIcon,
	})
	Theme.Corner(gearRing, 9)
	local gearHole = Theme.new("Frame", {
		BackgroundColor3 = Theme.Darken(Theme.Colors.Purple, 0.25),
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(7, 7),
		ZIndex = 4,
		Parent = gearIcon,
	})
	Theme.Corner(gearHole, 4)
	Theme.Label({
		Text = "SETTINGS",
		TextSize = 18,
		TextStrokeTransparency = 0,
		Position = UDim2.fromOffset(42, 0),
		Size = UDim2.new(1, -48, 1, 0),
		ZIndex = 2,
		Parent = settingsBtn,
	})

	------------------------------------------------------------------ updates
	ctx.SnapshotChanged:Connect(function(s)
		targetCash = s.Cash or 0
		if lastCash and targetCash > lastCash then
			local delta = targetCash - lastCash
			if delta >= 1 then
				ctx.Effects.FloatText("+" .. Theme.Money(delta), Theme.Colors.Cash, UDim2.new(0.5, 0, 0, 120))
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
			incomeLabel.Text ..= string.format("  (x%s)", (string.format("%.2f", s.IncomeMultiplier):gsub("%.?0+$", "")))
		end
		if type(s.FriendBonus) == "number" and s.FriendBonus > 0 then
			incomeLabel.Text ..= string.format("  👥+%d%%", math.floor(s.FriendBonus * 100 + 0.5))
		end
		pendingLabel.Text = Theme.Money(s.Pending or 0)
		if type(s.Level) == "number" then
			xpBar.Visible = true
			levelLabel.Text = "Lv " .. s.Level
			titleLabel.Text = tostring(s.Title or "")
			titleLabel.TextColor3 = if typeof(s.TitleColor) == "Color3" then s.TitleColor else Theme.Colors.White
			local need = tonumber(s.XPToNext) or 0
			local xp = tonumber(s.XP) or 0
			if need > 0 then
				xpText.Text = string.format("%s / %s XP", Config.FormatNumber(math.floor(xp)), Config.FormatNumber(need))
				Theme.Tween(xpFill, 0.4, { Size = UDim2.fromScale(math.clamp(xp / need, 0, 1), 1) })
			else
				xpText.Text = "MAX LEVEL"
				xpFill.Size = UDim2.fromScale(1, 1)
			end
			if lastLevel and s.Level > lastLevel then
				local pop = xpBar:FindFirstChild("Pop") :: UIScale
				pop.Scale = 1.25
				Theme.Tween(pop, 0.6, { Scale = 1 }, Enum.EasingStyle.Elastic)
				ctx.Effects.FloatText("⭐ LEVEL " .. s.Level .. "!", Theme.Colors.Yellow, UDim2.new(0.5, 0, 0, 160))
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
	end)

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
					boostLabel.Text = "🔥 VIRAL HOUR x2 CASH  " .. Theme.Time(boostLeft)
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
							txt ..= " (+" .. tostring(stashCount) .. " queued)"
						end
						unboxLabel.Text = txt
					end
				else
					unboxPill.Visible = false
				end
				-- lock
				local icon = lockBtn:FindFirstChild("Icon") :: TextLabel?
				if not ctx.HasBuildingKind("Lock") then
					Theme.SetButtonColor(lockBtn, Theme.Colors.Grey)
					lockSub.Text = "NEED GATE"
					if icon then
						icon.Text = "🔓"
					end
				elseif (s.LockedUntil or 0) > now then
					Theme.SetButtonColor(lockBtn, Theme.Colors.Green)
					lockSub.Text = "LOCKED " .. Theme.Time((s.LockedUntil or 0) - now)
					if icon then
						icon.Text = "🔒"
					end
				elseif (s.LockReadyAt or 0) > now then
					Theme.SetButtonColor(lockBtn, Theme.Colors.Grey)
					lockSub.Text = "READY IN " .. Theme.Time((s.LockReadyAt or 0) - now)
					if icon then
						icon.Text = "⏳"
					end
				else
					Theme.SetButtonColor(lockBtn, Theme.Colors.Orange)
					lockSub.Text = "LOCK BASE" .. Theme.KeyHint("L")
					if icon then
						icon.Text = "🔓"
					end
				end
			end
			task.wait(0.25)
		end
	end)
end

return HUD
