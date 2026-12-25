-- HUD: chunky cartoon HUD, touch-first (tablets). No boxes: big 3D-looking pack icons with fat outlined captions.
--  * top centre: level star + XP bar (Capsule), objective slot, status/timer pills (next event, boosts, cargo...)
--  * left: currency stack (Cash, Pending + COLLECT, Luck) with green "+" buttons, then a 3-wide menu grid
--    (Crates, Inventory, Garage, Missions, Rewards, Menu) with red "!" badges; Menu (key M) opens the rest
--  * right: icon column (Store, Rebirth, Trade, Weapons) kept above the touch jump button
--  * bottom centre: big action buttons (Lock base, Car, Base) + the flashing CLAIM beacon when a reward is ready
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local GuiService = game:GetService("GuiService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Keys = require(script.Parent.Keys)
local Theme = require(script.Parent.Theme)
local Icons = require(script.Parent.Icons)

local HUD = {}

local STATUS_W = 620 -- timer pills: this wide, then the next row

-- Top bar geometry (read by Notifications to stack cleanly under it).
HUD.TOP_W = 500
HUD.TOP_Y = 6
HUD.TOP_H = 78

-- Bottom edge (screen px) of the top HUD block, scaled like the HUD.
function HUD.TopBottom(): number
	return HUD.TOP_Y + math.ceil(HUD.TOP_H * Theme.HudBaseScale())
end

-- Cartoon palette
local FONT = Enum.Font.LuckiestGuy
local INK = Color3.fromRGB(22, 18, 38) -- text outline
local WHITE = Color3.new(1, 1, 1)
local NAVY_TOP = Color3.fromRGB(52, 78, 170)
local NAVY_BOT = Color3.fromRGB(24, 36, 88)
local PLUS_TOP = Color3.fromRGB(110, 236, 92)
local PLUS_BOT = Color3.fromRGB(36, 176, 54)
local PLUS_EDGE = Color3.fromRGB(16, 92, 30)
local BADGE_RED = Color3.fromRGB(240, 40, 50)

local ACCENT_CASH = Color3.fromRGB(110, 255, 120)
local ACCENT_GOLD = Color3.fromRGB(255, 214, 60)
local ACCENT_CRATES = Color3.fromRGB(255, 165, 55)
local ACCENT_GARAGE = Color3.fromRGB(56, 232, 255)
local ACCENT_REBIRTH = Color3.fromRGB(255, 96, 208)
local ACCENT_LOCKED = Color3.fromRGB(110, 255, 120)
local ACCENT_UNLOCKED = Color3.fromRGB(255, 190, 60)
local ACCENT_MUTED = Color3.fromRGB(190, 196, 220)
local ACCENT_LUCK = Color3.fromRGB(110, 255, 140)

-- Touch-first sizing (before HUD scaling): every tap target >= 62px.
local BTN_W = 74 -- menu / right column icon button
local BTN_H = 80
local BTN_ICON = 54
local GRID_GAP = 4
local GRID_COLS = 3
local ROW_H = 50 -- currency row
local ROW_GAP = 6
local ACT_W = 96 -- bottom action buttons
local ACT_H = Theme.ACTION_H
local ACT_ICON = 66

local ctx: any
local displayedCash = 0
local targetCash = 0
local lastCash: number? = nil
local lastCollectState: string? = nil
local lastLockState: string? = nil
local lastRebirthReady: boolean? = nil

local capsule: Frame
local cashLabel: TextLabel
local cashPill: Frame
local incomeLabel: TextLabel
local pendingLabel: TextLabel
local collectBtn: TextButton
local boostPill: Frame
local boostLabel: TextLabel
local crownPill: Frame
local crownLabel: TextLabel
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
local actionInner: Frame
local sideInner: Frame
local lastLevel: number? = nil

local function snapshot(): any
	return ctx.Snapshot
end

local function isTouchOnly(): boolean
	return Theme.IsTouch()
end

----------------------------------------------------------------------
-- Cartoon building blocks
----------------------------------------------------------------------
-- Fat dark outline around text (Contextual stroke = follows the glyphs, not the box).
local function outline(lbl: TextLabel | TextButton, thickness: number?): UIStroke
	return Theme.new("UIStroke", {
		Name = "Outline",
		Color = INK,
		Thickness = thickness or 2,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
		LineJoinMode = Enum.LineJoinMode.Round,
		Parent = lbl,
	})
end

-- White cartoon text with a thick outline.
local function cartoonLabel(props: { [string]: any }, thickness: number?): TextLabel
	props.Font = props.Font or FONT
	props.TextStrokeTransparency = 1
	if props.TextWrapped == nil then
		props.TextWrapped = false
	end
	local lbl = Theme.Label(props)
	outline(lbl, thickness)
	return lbl
end

-- Pack icon with a soft drop shadow underneath (looks chunky / 3D without a box behind it).
local function chunkyIcon(parent: Instance, iconName: string, size: number): Frame
	local holder: Frame = Theme.new("Frame", {
		Name = iconName .. "Chunky",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(size, size),
		Parent = parent,
	})
	local shadow = Icons.Create(holder, iconName, size)
	local asset = shadow:FindFirstChild("Asset") :: ImageLabel?
	if asset then
		shadow.Name = "Shadow"
		shadow.Position = UDim2.fromOffset(math.max(2, math.floor(size * 0.04)), math.max(3, math.floor(size * 0.07)))
		shadow.ZIndex = 1
		asset.ImageColor3 = Color3.new(0, 0, 0)
		asset.ImageTransparency = 0.6
	else
		shadow:Destroy()
	end
	local icon = Icons.Create(holder, iconName, size)
	icon.Name = "Icon"
	icon.ZIndex = 2
	return holder
end

-- 2x2 coloured tiles glyph for the Menu button (no pack icon for it).
local function makeMenuGlyph(parent: Instance, size: number): Frame
	local holder: Frame = Theme.new("Frame", {
		Name = "MenuGlyph",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(size, size),
		Parent = parent,
	})
	local cols = { Color3.fromRGB(255, 200, 40), Color3.fromRGB(255, 80, 80), Color3.fromRGB(80, 220, 90), Color3.fromRGB(70, 150, 255) }
	local cell = math.floor(size * 0.42)
	for i, c in cols do
		local x = (i - 1) % 2
		local y = (i - 1) // 2
		local sq = Theme.new("Frame", {
			BackgroundColor3 = WHITE, -- tinted by the gradient
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.27 + x * 0.46, 0.27 + y * 0.46),
			Size = UDim2.fromOffset(cell, cell),
			Parent = holder,
		})
		Theme.Corner(sq, math.floor(cell * 0.3))
		Theme.Stroke(sq, INK, 2, 0)
		Theme.Gradient(sq, Theme.Lighten(c, 0.25), c, 90)
	end
	return holder
end

-- Red "!" bubble (child "Text" may be set to a count by Rewards/Missions/Invite).
local function makeBadge(parent: Instance, size: number, pos: UDim2): Frame
	local badge = Theme.new("Frame", {
		Name = "Badge",
		BackgroundColor3 = WHITE, -- tinted by the gradient
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = pos,
		Size = UDim2.fromOffset(size, size),
		Visible = false,
		ZIndex = 8,
		Parent = parent,
	})
	Theme.Corner(badge, size)
	Theme.Stroke(badge, WHITE, 2.5, 0)
	Theme.Gradient(badge, Color3.fromRGB(255, 96, 96), BADGE_RED, 90)
	cartoonLabel({
		Name = "Text",
		Text = "!",
		TextSize = math.floor(size * 0.72),
		Size = UDim2.fromScale(1, 1),
		Position = UDim2.fromOffset(0, 1),
		ZIndex = 9,
		Parent = badge,
	}, 1.5)
	return badge
end

local function wirePressAndClick(btn: GuiButton, cb: () -> (), onEnter: (() -> ())?, onLeave: (() -> ())?)
	local sc = btn:FindFirstChild("PressScale") :: UIScale
	btn.MouseEnter:Connect(function()
		if btn:GetAttribute("Disabled") or isTouchOnly() then
			return
		end
		if sc then
			Theme.Tween(sc, 0.14, { Scale = 1.08 }, Enum.EasingStyle.Back)
		end
		if onEnter then
			onEnter()
		end
	end)
	btn.MouseLeave:Connect(function()
		if sc then
			Theme.Tween(sc, 0.14, { Scale = 1 })
		end
		if onLeave then
			onLeave()
		end
	end)
	btn.MouseButton1Down:Connect(function()
		if sc then
			Theme.Tween(sc, 0.08, { Scale = 0.9 })
		end
	end)
	btn.MouseButton1Up:Connect(function()
		if sc then
			Theme.Tween(sc, 0.15, { Scale = 1 }, Enum.EasingStyle.Back)
		end
	end)
	btn.Activated:Connect(function()
		if btn:GetAttribute("Disabled") then
			Theme.PlaySound("Error", 0.3)
			return
		end
		Theme.PlaySound("Click", 0.4)
		cb()
	end)
end

-- Box-less icon button: big icon (tilts on hover), fat outlined caption under it, red "!" badge.
-- Children used by other modules: Caption, Badge (+ Text), PressScale.
local function iconButton(parent: Instance, iconName: string, label: string, key: string?, order: number, cb: () -> (), w: number?, h: number?, iconSize: number?): TextButton
	w = w or BTN_W
	h = h or BTN_H
	iconSize = iconSize or BTN_ICON
	local b: TextButton = Theme.new("TextButton", {
		Name = label,
		AutoButtonColor = false,
		Text = "",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(w :: number, h :: number),
		LayoutOrder = order,
		ZIndex = 2,
		Parent = parent,
	})
	Theme.Corner(b, 16) -- rounds the tutorial glow stroke
	Theme.new("UIScale", { Name = "PressScale", Parent = b })

	local icon = if iconName == "More" then makeMenuGlyph(b, iconSize :: number - 6) else chunkyIcon(b, iconName, iconSize :: number)
	icon.Name = "IconHolder"
	icon.AnchorPoint = Vector2.new(0.5, 0)
	icon.Position = UDim2.new(0.5, 0, 0, if iconName == "More" then 5 else 1)
	icon.ZIndex = 3

	cartoonLabel({
		Name = "Caption",
		Text = label,
		TextSize = 16,
		TextScaled = true,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, 0),
		Size = UDim2.new(1, if w < 90 then 0 else 14, 0, 20),
		ZIndex = 5,
		Parent = b,
	}, 2)
	Theme.new("UITextSizeConstraint", { MinTextSize = 9, MaxTextSize = 17, Parent = b:FindFirstChild("Caption") })

	makeBadge(b, 24, UDim2.new(1, -10, 0, 8))

	if key and not isTouchOnly() then
		cartoonLabel({
			Name = "KeyHint",
			Text = key,
			TextSize = 13,
			TextColor3 = Color3.fromRGB(220, 228, 255),
			TextXAlignment = Enum.TextXAlignment.Left,
			Position = UDim2.fromOffset(4, 0),
			Size = UDim2.fromOffset(16, 16),
			ZIndex = 6,
			Parent = b,
		}, 1.5)
	end

	wirePressAndClick(b, cb, function()
		Theme.Tween(icon, 0.14, { Rotation = -8 }, Enum.EasingStyle.Back)
	end, function()
		Theme.Tween(icon, 0.14, { Rotation = 0 })
	end)
	return b
end

-- Glossy green rounded button ("+" or a short word like COLLECT).
local function greenButton(parent: Instance, text: string, w: number, h: number, cb: () -> ()): (TextButton, UIGradient, UIStroke)
	local b: TextButton = Theme.new("TextButton", {
		Name = if text == "+" then "Plus" else text,
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = WHITE,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(w, h),
		ZIndex = 3,
		Parent = parent,
	})
	Theme.Corner(b, 10)
	local st = Theme.Stroke(b, PLUS_EDGE, 2.5, 0)
	st.Name = "Stroke"
	local grad = Theme.Gradient(b, PLUS_TOP, PLUS_BOT, 90)
	Theme.new("UIScale", { Name = "PressScale", Parent = b })
	-- glossy top highlight
	local gloss = Theme.new("Frame", {
		Name = "Gloss",
		BackgroundColor3 = WHITE,
		BackgroundTransparency = 0.72,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(4, 3),
		Size = UDim2.new(1, -8, 0.36, 0),
		ZIndex = 4,
		Parent = b,
	})
	Theme.Corner(gloss, 6)
	cartoonLabel({
		Name = "Label",
		Text = text,
		TextSize = if text == "+" then 30 else 16,
		TextScaled = text ~= "+",
		Position = UDim2.fromOffset(4, if text == "+" then 2 else 0),
		Size = UDim2.new(1, -8, 1, 0),
		ZIndex = 5,
		Parent = b,
	}, 2)
	if text ~= "+" then
		Theme.new("UITextSizeConstraint", { MinTextSize = 8, MaxTextSize = 16, Parent = b:FindFirstChild("Label") })
	end
	wirePressAndClick(b, cb)
	return b, grad, st
end

-- Currency row: chunky icon, big outlined number (+ optional sub line), green button on the right.
local function currencyRow(parent: Instance, name: string, iconName: string, order: number): (Frame, TextLabel, TextLabel)
	local row: Frame = Theme.new("Frame", {
		Name = name,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, ROW_H),
		LayoutOrder = order,
		Parent = parent,
	})
	local icon = chunkyIcon(row, iconName, 44)
	icon.AnchorPoint = Vector2.new(0, 0.5)
	icon.Position = UDim2.new(0, 0, 0.5, 0)
	icon.ZIndex = 2
	local value = cartoonLabel({
		Name = "Value",
		Text = "0",
		TextSize = 30,
		TextScaled = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(52, 2),
		Size = UDim2.new(1, -106, 0, 32),
		ZIndex = 3,
		Parent = row,
	}, 2.5)
	Theme.new("UITextSizeConstraint", { MinTextSize = 12, MaxTextSize = 30, Parent = value })
	local sub = cartoonLabel({
		Name = "Sub",
		Text = "",
		TextSize = 13,
		TextColor3 = ACCENT_CASH,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(53, 33),
		Size = UDim2.new(1, -106, 0, 15),
		ZIndex = 3,
		Parent = row,
	}, 1.5)
	return row, value, sub
end

-- Status / timer pill (navy, white rim, outlined text). Children "Stroke" + "Dot" are recoloured by recolorPill.
local function statusPill(parent: Instance, accent: Color3, order: number, iconName: string?, height: number?): (Frame, TextLabel)
	local hgt = height or 28
	local f = Theme.new("Frame", {
		BackgroundColor3 = WHITE,
		Size = UDim2.fromOffset(0, hgt),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = order,
		Visible = false,
		Parent = parent,
	})
	f:SetAttribute("AccentColor", accent)
	Theme.new("UISizeConstraint", { MinSize = Vector2.new(0, hgt), MaxSize = Vector2.new(360, hgt), Parent = f })
	Theme.new("UIPadding", { PaddingLeft = UDim.new(0, if iconName then 4 else 10), PaddingRight = UDim.new(0, 12), Parent = f })
	Theme.Corner(f, hgt)
	Theme.Gradient(f, NAVY_TOP, NAVY_BOT, 90)
	local st = Theme.Stroke(f, WHITE, 2.5, 0)
	st.Name = "Stroke"

	local list = Theme.List(f, 6, true, Enum.HorizontalAlignment.Left)
	list.VerticalAlignment = Enum.VerticalAlignment.Center

	if iconName then
		local ic = chunkyIcon(f, iconName, hgt - 2)
		ic.LayoutOrder = 1
	end
	local dot = Theme.new("Frame", {
		Name = "Dot",
		BackgroundColor3 = accent,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(9, 9),
		LayoutOrder = 2,
		Visible = iconName == nil,
		Parent = f,
	})
	Theme.Corner(dot, 5)
	Theme.Stroke(dot, INK, 1.5, 0)

	local lbl = cartoonLabel({
		Name = "Label",
		Text = "",
		TextSize = if hgt >= 32 then 19 else 15,
		TextTruncate = Enum.TextTruncate.AtEnd,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, hgt),
		Position = UDim2.fromOffset(0, 1),
		LayoutOrder = 3,
		Parent = f,
	}, 2)
	return f, lbl
end

local function recolorPill(f: Frame, color: Color3)
	if f:GetAttribute("AccentColor") == color then
		return
	end
	f:SetAttribute("AccentColor", color)
	local dot = f:FindFirstChild("Dot") :: Frame?
	if dot then
		dot.BackgroundColor3 = color
	end
end

-- Luck row (always on, starts at x1) + a status pill for the timed luck boosts.
-- Values come from player / workspace attributes set by LuckService.
local luckChip: Frame? = nil
local luckChipLabel: TextLabel? = nil

local function buildLuckRow(stack: Frame, statusRow: Frame)
	local lp = Players.LocalPlayer
	local row, value, sub = currencyRow(stack, "LuckRow", "Luck", 3)
	sub.Text = "LUCK"
	sub.TextColor3 = ACCENT_LUCK
	local pop = Theme.new("UIScale", { Name = "Pop", Parent = row })
	greenButton(row, "+", 52, 48, function()
		ctx.OpenPanel("Store")
	end)
	luckChip, luckChipLabel = statusPill(statusRow, ACCENT_LUCK, 6, "Luck")

	local last: number? = nil
	local function apply()
		local luck = tonumber(lp:GetAttribute("Luck")) or 1
		value.Text = Config.FormatLuck(luck)
		local boosted = luck > 1.001
		value.TextColor3 = if luck >= 4 then ACCENT_GOLD elseif boosted then ACCENT_LUCK else WHITE
		if last and luck > last + 0.001 then
			pop.Scale = 1.25
			Theme.Tween(pop, 0.6, { Scale = 1 }, Enum.EasingStyle.Elastic)
		end
		last = luck
	end
	lp:GetAttributeChangedSignal("Luck"):Connect(apply)
	apply()
end

-- called from the 4x/s timer loop
local function updateLuckChip(now: number)
	if not (luckChip and luckChipLabel) then
		return
	end
	local lp = Players.LocalPlayer
	local eventLeft = (tonumber(workspace:GetAttribute("LuckEventUntil")) or 0) - now
	local potionLeft = (tonumber(lp:GetAttribute("LuckPotionUntil")) or 0) - now
	local mult = tonumber(workspace:GetAttribute("LuckEventMult")) or 2
	if eventLeft > 0 then
		luckChip.Visible = true
		luckChipLabel.Text = string.format("x%g LUCK %s", mult, Theme.Time(eventLeft))
		if potionLeft > 0 then
			luckChipLabel.Text ..= " + POTION"
		end
	elseif potionLeft > 0 then
		luckChip.Visible = true
		luckChipLabel.Text = "LUCK POTION " .. Theme.Time(potionLeft)
	else
		luckChip.Visible = false
	end
end

----------------------------------------------------------------------
-- Actions
----------------------------------------------------------------------
function HUD.ToggleLock()
	local s = snapshot()
	if not s then
		return
	end
	if Players.LocalPlayer:GetAttribute("AtCrewBase") then
		ctx.Fire("CoopAction", "Lock") -- inside the shared base the button locks that one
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

	------------------------------------------------------------------ top centre: level star + XP bar, objective slot, timer pills
	local top = Theme.new("Frame", {
		Name = "TopBar",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, HUD.TOP_Y),
		Size = UDim2.fromOffset(HUD.TOP_W, 134),
		Parent = gui,
	})
	ctx.HudTop = top
	Theme.HudScale(top, HUD.TOP_W + 220, nil)

	-- Capsule = chunky navy pill holding the XP bar, with a gold level star overlapping its left end.
	capsule = Theme.new("Frame", {
		Name = "Capsule",
		BackgroundColor3 = WHITE,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 10, 0, 4),
		Size = UDim2.fromOffset(300, 36),
		Parent = top,
	})
	Theme.Corner(capsule, 18)
	Theme.Gradient(capsule, NAVY_TOP, NAVY_BOT, 90)
	Theme.Stroke(capsule, WHITE, 2.5, 0)
	xpBar = capsule
	Theme.new("UIScale", { Name = "Pop", Parent = capsule })

	local xpTrack = Theme.new("Frame", {
		Name = "XPTrack",
		BackgroundColor3 = Color3.fromRGB(14, 20, 52),
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Position = UDim2.fromOffset(30, 6),
		Size = UDim2.new(1, -38, 1, -12),
		ZIndex = 2,
		Parent = capsule,
	})
	Theme.Corner(xpTrack, 12)
	xpFill = Theme.new("Frame", {
		Name = "XPFill",
		BackgroundColor3 = WHITE,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(0, 1),
		ZIndex = 3,
		Parent = xpTrack,
	})
	Theme.Corner(xpFill, 12)
	Theme.Gradient(xpFill, Color3.fromRGB(150, 255, 90), Color3.fromRGB(40, 190, 70), 90)
	xpText = cartoonLabel({
		Name = "XPText",
		Text = "",
		TextSize = 15,
		TextScaled = true,
		Position = UDim2.fromOffset(6, 1),
		Size = UDim2.new(1, -12, 1, 0),
		ZIndex = 4,
		Parent = xpTrack,
	}, 1.8)
	Theme.new("UITextSizeConstraint", { MinTextSize = 9, MaxTextSize = 15, Parent = xpText })

	local star = Theme.new("Frame", {
		Name = "LevelStar",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0, 6, 0.5, 0),
		Size = UDim2.fromOffset(52, 52),
		ZIndex = 5,
		Parent = capsule,
	})
	local starIcon = chunkyIcon(star, "Star", 52)
	starIcon.ZIndex = 1
	levelLabel = cartoonLabel({
		Name = "Level",
		Text = "1",
		TextSize = 20,
		TextScaled = true,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.56),
		Size = UDim2.fromOffset(30, 20),
		ZIndex = 3,
		Parent = star,
	}, 2)
	Theme.new("UITextSizeConstraint", { MinTextSize = 9, MaxTextSize = 20, Parent = levelLabel })

	-- player title as a small tag hanging under the bar's right end
	titleLabel = cartoonLabel({
		Name = "Title",
		Text = "",
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextTruncate = Enum.TextTruncate.AtEnd,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -14, 1, -5),
		Size = UDim2.new(1, -40, 0, 15),
		ZIndex = 6,
		Visible = false,
		Parent = capsule,
	}, 1.5)

	-- Objective slot (tutorial / next goal), filled by Objective.luau. Last item of StatusRow: always right under
	-- the pills, however many rows they take, and at the very top when there are none.
	ctx.ObjectiveSlot = Theme.new("Frame", {
		Name = "ObjectiveSlot",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(STATUS_W, 40), -- as wide as the pill row, so it always gets a row of its own
		LayoutOrder = 1000,
		-- parented to StatusRow below
	})

	-- Timer / status pills (only while active). The next event pill is the big one with a stopwatch.
	local statusRow = Theme.new("Frame", {
		Name = "StatusRow",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 50),
		Size = UDim2.fromOffset(STATUS_W, 34),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = top,
	})
	-- wraps into a second row when a lot is going on (it used to run off both screen edges)
	local statusList = Theme.List(statusRow, 6, true, Enum.HorizontalAlignment.Center)
	statusList.VerticalAlignment = Enum.VerticalAlignment.Top
	statusList.Wraps = true
	ctx.ObjectiveSlot.Parent = statusRow
	eventPill, eventLabel = statusPill(statusRow, ACCENT_REBIRTH, 0, "Clock", 34)
	boostPill, boostLabel = statusPill(statusRow, ACCENT_CRATES, 1, "Lightning")
	crownPill, crownLabel = statusPill(statusRow, ACCENT_GOLD, 0, "Crown")
	shieldPill, shieldLabel = statusPill(statusRow, ACCENT_GARAGE, 2, "Shield")
	trunkPill, trunkLabel = statusPill(statusRow, ACCENT_GARAGE, 4)
	unboxPill, unboxLabel = statusPill(statusRow, ACCENT_CRATES, 5)

	------------------------------------------------------------------ left: currency stack + menu grid
	local GRID_W = GRID_COLS * BTN_W + (GRID_COLS - 1) * GRID_GAP
	local STACK_H = 3 * ROW_H + 2 * ROW_GAP
	local GRID_ROWS = 2
	local GRID_H = GRID_ROWS * BTN_H + (GRID_ROWS - 1) * GRID_GAP
	local PASS_H = 50 -- Battle Pass button (UI/BattlePass fills ctx.PassSlot)
	local MENU_H = STACK_H + 10 + PASS_H + 12 + GRID_H

	local menu = Theme.new("Frame", {
		Name = "Menu",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 12, 0.53, 0),
		Size = UDim2.fromOffset(GRID_W, MENU_H),
		Parent = gui,
	})
	Theme.CustomScale(menu, function(sc, vp)
		menu.Position = UDim2.new(0, if vp.X < 900 then 6 else 12, 0.53, 0)
		sc.Scale = math.min(Theme.HudBaseScale(), vp.Y * 0.74 / MENU_H, vp.X * 0.27 / GRID_W)
	end)

	local stack = Theme.new("Frame", {
		Name = "Currencies",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(GRID_W - 6, STACK_H),
		Parent = menu,
	})
	Theme.List(stack, ROW_GAP, false, Enum.HorizontalAlignment.Left)

	-- 1) Cash + income
	local cashValue, cashSub
	cashPill, cashValue, cashSub = currencyRow(stack, "CashRow", "Cash", 1)
	cashLabel = cashValue
	incomeLabel = cashSub
	greenButton(cashPill, "+", 52, 48, function()
		ctx.OpenPanel("Store")
	end)

	-- 2) Pending (cash waiting at base) + COLLECT
	local pendingRow, pendingValue, pendingSub = currencyRow(stack, "PendingRow", "Pending", 2)
	pendingLabel = pendingValue
	pendingLabel.TextColor3 = ACCENT_GOLD
	pendingSub.Text = "AT BASE"
	pendingSub.TextColor3 = Color3.fromRGB(255, 226, 130)
	pendingLabel.Size = UDim2.new(1, -144, 0, 32)
	pendingSub.Size = UDim2.new(1, -144, 0, 15)
	local collectGrad: UIGradient
	local collectStroke: UIStroke
	collectBtn, collectGrad, collectStroke = greenButton(pendingRow, "COLLECT", 86, 48, HUD.Collect)
	local collectText = collectBtn:FindFirstChild("Label") :: TextLabel

	local function applyCollectStyle(state: string)
		if state == lastCollectState then
			return
		end
		lastCollectState = state
		if state == "auto" then
			collectText.Text = "AUTO"
			collectGrad.Color = ColorSequence.new(Color3.fromRGB(70, 170, 90), Color3.fromRGB(30, 110, 50))
			collectStroke.Color = PLUS_EDGE
		elseif state == "ready" then
			collectText.Text = "COLLECT"
			collectGrad.Color = ColorSequence.new(PLUS_TOP, PLUS_BOT)
			collectStroke.Color = PLUS_EDGE
		else
			collectText.Text = "COLLECT"
			collectGrad.Color = ColorSequence.new(Color3.fromRGB(150, 156, 176), Color3.fromRGB(96, 100, 122))
			collectStroke.Color = Color3.fromRGB(50, 52, 70)
		end
	end

	-- 3) Luck
	buildLuckRow(stack, statusRow)

	ctx.PassSlot = Theme.new("Frame", {
		Name = "PassSlot",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, STACK_H + 10),
		Size = UDim2.fromOffset(GRID_W, PASS_H),
		Parent = menu,
	})

	-- Menu grid (3 wide, box-less icon buttons). Everything else lives behind "Menu" (key M).
	local dock = Theme.new("Frame", {
		Name = "Dock",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromOffset(GRID_W, GRID_H),
		Parent = menu,
	})
	Theme.new("UIGridLayout", {
		CellSize = UDim2.fromOffset(BTN_W, BTN_H),
		CellPadding = UDim2.fromOffset(GRID_GAP, GRID_GAP),
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Horizontal,
		FillDirectionMaxCells = GRID_COLS,
		HorizontalAlignment = Enum.HorizontalAlignment.Left,
		VerticalAlignment = Enum.VerticalAlignment.Top,
		Parent = dock,
	})

	-- "Menu" flyout: navy cartoon card to the right of the grid, closes when any panel opens
	local MORE_COLS = 3
	local moreOpen = false
	local MORE_PAD = 10
	local morePanel = Theme.new("Frame", {
		Name = "MorePanel",
		BackgroundColor3 = WHITE,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(1, 12, 1, 0),
		Size = UDim2.fromOffset(MORE_COLS * BTN_W + (MORE_COLS - 1) * GRID_GAP + MORE_PAD * 2, BTN_H + MORE_PAD * 2),
		Visible = false,
		Active = true, -- a tap between the tiles must not reach what is behind
		ZIndex = 4,
		Parent = menu,
	})
	Theme.Corner(morePanel, 18)
	Theme.Gradient(morePanel, NAVY_TOP, NAVY_BOT, 90)
	Theme.Stroke(morePanel, WHITE, 3, 0)
	Theme.Padding(morePanel, MORE_PAD)
	local morePop = Theme.new("UIScale", { Name = "Pop", Parent = morePanel })
	-- phones: up a bit, its corner would be under the weapon hotbar
	local function placeMore()
		morePanel.Position = UDim2.new(1, 12, 1, if Theme.IsCompact() then -44 else 0)
	end
	placeMore()
	Theme.new("UIGridLayout", {
		CellSize = UDim2.fromOffset(BTN_W, BTN_H),
		CellPadding = UDim2.fromOffset(GRID_GAP, GRID_GAP),
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Horizontal,
		FillDirectionMaxCells = MORE_COLS,
		HorizontalAlignment = Enum.HorizontalAlignment.Left,
		VerticalAlignment = Enum.VerticalAlignment.Top,
		Parent = morePanel,
	})

	local moreBtn: TextButton
	local moreTiles: { TextButton } = {}

	local function setMoreOpen(open: boolean)
		if open == moreOpen then
			return
		end
		moreOpen = open
		morePanel.Visible = open
		menu.ZIndex = if open then 15 else 1 -- on phones the card reaches over the action buttons
		if open then
			placeMore()
			ctx.CloseAll()
			morePop.Scale = 0.86
			Theme.Tween(morePop, 0.18, { Scale = 1 }, Enum.EasingStyle.Back)
		end
		if moreBtn then
			local cap = moreBtn:FindFirstChild("Caption") :: TextLabel?
			if cap then
				cap.Text = if open then "Close" else "Menu"
			end
		end
	end
	HUD.SetMoreOpen = setMoreOpen
	function HUD.ToggleMore()
		setMoreOpen(not moreOpen)
	end

	local function relayoutMore()
		local n = 0
		for _, t in moreTiles do
			if t.Visible then
				n += 1
			end
		end
		local rows = math.max(1, math.ceil(n / MORE_COLS))
		morePanel.Size = UDim2.fromOffset(MORE_COLS * BTN_W + (MORE_COLS - 1) * GRID_GAP + MORE_PAD * 2, rows * BTN_H + (rows - 1) * GRID_GAP + MORE_PAD * 2)
	end

	local function openFromMenu(panelName: string)
		return function()
			setMoreOpen(false)
			ctx.TogglePanel(panelName)
		end
	end

	local function moreTile(iconName: string, label: string, order: number, cb: () -> ()): TextButton
		local t = iconButton(morePanel, iconName, label, nil, order, cb)
		t.ZIndex = 5
		table.insert(moreTiles, t)
		t:GetPropertyChangedSignal("Visible"):Connect(relayoutMore)
		return t
	end

	-- left grid (always visible)
	iconButton(dock, "Crates", "Crates", Keys.Label("Crates"), 0, openFromMenu("Crates"))
	iconButton(dock, "Inventory", "Inventory", Keys.Label("Inventory"), 1, openFromMenu("Inventory"))
	iconButton(dock, "Garage", "Garage", Keys.Label("Garage"), 2, openFromMenu("Garage"))
	local missionsBtn = iconButton(dock, "Missions", "Missions", nil, 3, openFromMenu("Missions"))
	local rewardsBtn = iconButton(dock, "Rewards", "Rewards", nil, 4, openFromMenu("Rewards"))
	moreBtn = iconButton(dock, "More", "Menu", Keys.Label("Menu"), 5, HUD.ToggleMore)

	------------------------------------------------------------------ right icon column (Store, Rebirth, Trade, Weapons)
	-- Touch: sits right above Roblox's jump button (thumb zone), never on top of it. Mouse: right-middle.
	local RIGHT_ITEMS = 4
	local DEV_H = 30 -- DevConsole tucks its DEV chip into this column
	local RAIL_H = RIGHT_ITEMS * BTN_H + (RIGHT_ITEMS - 1) * 6 + DEV_H
	local right = Theme.new("Frame", {
		Name = "RightButtons",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -10, 0.5, 0),
		Size = UDim2.fromOffset(BTN_W + 8, RAIL_H),
		Parent = gui,
	})
	Theme.CustomScale(right, function(sc, vp)
		local s = math.min(Theme.HudBaseScale(), vp.Y * 0.72 / RAIL_H)
		if UserInputService.TouchEnabled then
			-- same geometry as Roblox's TouchJump: small screens 70px at Y-90, large 120px at Y-210
			local jumpTop = if math.min(vp.X, vp.Y) <= 500 then 90 else 210
			right.AnchorPoint = Vector2.new(1, 1)
			right.Position = UDim2.new(1, -8, 1, -(jumpTop + 10))
			s = math.min(s, math.max(0.45, (vp.Y - jumpTop - 10 - 56) / RAIL_H))
		else
			right.AnchorPoint = Vector2.new(1, 0.5)
			right.Position = UDim2.new(1, -10, 0.52, 0)
		end
		sc.Scale = s
	end)

	------------------------------------------------------------------ DANCE + DOMAIN, left of the right column
	-- Filled by UI/EmoteWheel and DomainClash.client. Hidden while driving and, like the rest of the HUD, by scenes.
	-- Touch: ends above the thumb buttons (FIRE / ALT), which are there whenever a weapon is out.
	local SIDE_W, SIDE_H = 80, 156
	local side = Theme.new("Frame", {
		Name = "SideActions",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(SIDE_W, SIDE_H),
		Parent = gui,
	})
	sideInner = Theme.new("Frame", { Name = "Inner", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = side })
	Theme.CustomScale(side, function(sc, vp)
		local rail = (BTN_W + 8) * math.min(Theme.HudBaseScale(), vp.Y * 0.72 / RAIL_H) + 20
		sc.Scale = Theme.HudBaseScale()
		if UserInputService.TouchEnabled then
			local _, bottom, thumb = Theme.ThumbPad()
			side.AnchorPoint = Vector2.new(1, 1)
			side.Position = UDim2.new(1, -rail, 1, -(bottom + Theme.THUMB_H * thumb + 10))
		else
			side.AnchorPoint = Vector2.new(1, 0.5)
			side.Position = UDim2.new(1, -rail, 0.52, 0)
		end
	end)
	local rightList = Theme.List(right, 6, false, Enum.HorizontalAlignment.Center)
	rightList.VerticalAlignment = Enum.VerticalAlignment.Bottom

	iconButton(right, "Store", "Store", nil, 1, openFromMenu("Store"))
	rebirthBtn = iconButton(right, "Rebirth", "Rebirth", nil, 2, openFromMenu("Rebirth"))
	local tradeBtn = iconButton(right, "Trade", "Trade", nil, 3, openFromMenu("Trade"))
	local weaponsBtn = iconButton(right, "Weapons", "Weapons", nil, 4, openFromMenu("Weapons"))

	-- behind "Menu"
	ctx.MenuButtons = {
		Invite = moreTile("Invite", "Invite", 0, openFromMenu("Invite")),
		Crew = moreTile("Crew", "Crew", 1, openFromMenu("Crew")),
		Index = moreTile("Index", "Index", 2, openFromMenu("Index")),
		Achievements = moreTile("Achievements", "Trophies", 3, openFromMenu("Achievements")),
		Stats = moreTile("Stats", "Stats", 4, openFromMenu("Stats")),
		Settings = moreTile("Settings", "Settings", 10, openFromMenu("Settings")),
		Photo = moreTile("Photo", "Photo", 5, openFromMenu("Photo")),
		Fishing = moreTile("Fishing", "Fishing", 7, openFromMenu("Fishing")),
		Concert = moreTile("Concert", "Concert", 8, openFromMenu("Concert")),
		Feed = moreTile("Feed", "Phone", 9, openFromMenu("Feed")),
		Fireworks = moreTile("Fireworks", "Fireworks", 8, openFromMenu("Fireworks")),
		Mounts = moreTile("Mounts", "Mounts", 6, openFromMenu("Mounts")),
		Closet = moreTile("Closet", "Closet", 6, openFromMenu("Closet")),
		Disguise = moreTile("Disguise", "Disguise", 9, openFromMenu("Disguise")),
		Rewards = rewardsBtn,
		Missions = missionsBtn,
		Weapons = weaponsBtn,
		Trade = tradeBtn,
		Rebirth = rebirthBtn,
	}
	relayoutMore()

	-- red counter on "Menu" = sum of badges hidden inside it (e.g. invite rewards to open)
	local moreBadge = moreBtn:FindFirstChild("Badge") :: Frame
	local moreBadgeText = moreBadge and moreBadge:FindFirstChild("Text") :: TextLabel?
	local function refreshMoreHints()
		local n = 0
		for _, t in moreTiles do
			local b = t:FindFirstChild("Badge") :: Frame?
			if t.Visible and b and b.Visible then
				local tx = b:FindFirstChild("Text") :: TextLabel?
				n += tonumber(tx and tx.Text) or 1
			end
		end
		if moreBadge then
			moreBadge.Visible = n > 0 and not moreOpen
			if moreBadgeText then
				moreBadgeText.Text = if n > 9 then "9+" else tostring(n)
			end
		end
	end
	HUD.RefreshMoreHints = refreshMoreHints

	Keys.HudHidden = function()
		return not menu.Visible or not gui.Enabled
	end
	Keys.OnPress("Menu", function()
		HUD.ToggleMore()
		if moreOpen and UserInputService:GetLastInputType().Name:find("Gamepad") then
			GuiService.SelectedObject = ctx.MenuButtons.Invite
		end
	end)

	------------------------------------------------------------------ bottom centre: big action buttons (Lock base, Car, Base)
	local ACT_GAP = 16
	local ACT_BAR_W = 3 * ACT_W + 2 * ACT_GAP
	local actionBar = Theme.new("Frame", {
		Name = "ActionBar",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -(Theme.HOTBAR + 4)), -- right above Roblox's weapon hotbar
		Size = UDim2.fromOffset(ACT_BAR_W, ACT_H),
		Parent = gui,
	})
	Theme.CustomScale(actionBar, function(sc)
		sc.Scale = Theme.ActionScale()
	end)
	-- Inner frame hides while driving (the speedometer takes the bottom centre); the outer one is hidden by crate cutscenes.
	actionInner = Theme.new("Frame", {
		Name = "Inner",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = actionBar,
	})
	local actList = Theme.List(actionInner, ACT_GAP, true, Enum.HorizontalAlignment.Center)
	actList.VerticalAlignment = Enum.VerticalAlignment.Bottom

	lockBtn = iconButton(actionInner, "Unlock", "Lock", Keys.Label("Lock"), 1, HUD.ToggleLock, ACT_W, ACT_H, ACT_ICON)
	lockBtn.Name = "Lock"
	lockIconOpen = lockBtn:FindFirstChild("IconHolder") :: Frame
	lockIconClosed = chunkyIcon(lockBtn, "Lock", ACT_ICON)
	lockIconClosed.AnchorPoint = Vector2.new(0.5, 0)
	lockIconClosed.Position = UDim2.new(0.5, 0, 0, 1)
	lockIconClosed.ZIndex = 3
	lockIconClosed.Visible = false
	lockSub = lockBtn:FindFirstChild("Caption") :: TextLabel
	lockSub.Text = "LOCK BASE"

	local function setLockVisual(state: string, accent: Color3)
		if state == lastLockState then
			return
		end
		lastLockState = state
		lockSub.TextColor3 = accent
	end

	carBtn = iconButton(actionInner, "Car", "Car", Keys.Label("Car"), 2, function()
		ctx.SpawnLastVehicle()
	end, ACT_W, ACT_H, ACT_ICON)

	-- caption and behaviour live in UI/HomeButton
	ctx.HomeButton = iconButton(actionInner, "Home", "Base", Keys.Label("Home"), 3, function()
		ctx.GoHome()
	end, ACT_W, ACT_H, ACT_ICON)

	------------------------------------------------------------------ claim flash: every menu icon with a red badge pulses
	-- (Rewards to claim, Missions done, Invite crates, Rebirth affordable, and "Menu" when something inside has one).
	-- Replaces the old standalone flashing CLAIM beacon.
	local flashButtons: { TextButton } = { moreBtn }
	for _, btn in ctx.MenuButtons do
		table.insert(flashButtons, btn)
	end
	local flashing: { [TextButton]: Color3 } = {} -- button -> caption colour to restore
	local rewardsWasFlashing = false

	local function isFlashing(btn: TextButton): boolean
		local badge = btn:FindFirstChild("Badge") :: Frame?
		return btn.Visible and badge ~= nil and badge.Visible and menu.Visible
	end

	RunService.RenderStepped:Connect(function()
		local t = os.clock()
		local beat = math.abs(math.sin(t * 6))
		local flashGold = math.floor(t * 4) % 2 == 0
		for _, btn in flashButtons do
			local icon = btn:FindFirstChild("IconHolder") :: GuiObject?
			local cap = btn:FindFirstChild("Caption") :: TextLabel?
			local badge = btn:FindFirstChild("Badge") :: Frame?
			if isFlashing(btn) then
				if not flashing[btn] then
					flashing[btn] = if cap then cap.TextColor3 else WHITE
				end
				if icon then
					icon.Rotation = math.sin(t * 9) * 9
					icon.Size = UDim2.fromOffset(BTN_ICON * (1 + beat * 0.16), BTN_ICON * (1 + beat * 0.16))
				end
				if cap then
					cap.TextColor3 = if flashGold then ACCENT_GOLD else WHITE
				end
				if badge then
					badge.Size = UDim2.fromOffset(24 * (1 + beat * 0.25), 24 * (1 + beat * 0.25))
				end
			elseif flashing[btn] then
				if icon then
					icon.Rotation = 0
					icon.Size = UDim2.fromOffset(if btn == moreBtn then BTN_ICON - 6 else BTN_ICON, if btn == moreBtn then BTN_ICON - 6 else BTN_ICON)
				end
				if cap then
					cap.TextColor3 = flashing[btn]
				end
				if badge then
					badge.Size = UDim2.fromOffset(24, 24)
				end
				flashing[btn] = nil
			end
		end
	end)

	-- ping once when a reward becomes claimable
	local function refreshClaimFlash()
		local rb = ctx.MenuButtons.Rewards
		local now = rb ~= nil and isFlashing(rb)
		if now and not rewardsWasFlashing then
			Theme.PlaySound("Ping", 0.5, 1.1)
		end
		rewardsWasFlashing = now
	end
	HUD.RefreshClaimBeacon = refreshClaimFlash

	------------------------------------------------------------------ updates
	local function applySnapshot(s: any)
		targetCash = s.Cash or 0
		if lastCash and targetCash > lastCash then
			local delta = targetCash - lastCash
			if delta >= 1 then
				-- "+$X" pops, coins and combo live in UI/Juice
				local sc = cashPill:FindFirstChild("Bump") :: UIScale?
				if not sc then
					sc = Theme.new("UIScale", { Name = "Bump", Parent = cashPill })
				end
				if sc then
					sc.Scale = 1.07
					Theme.Tween(sc, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
				end
			end
		elseif lastCash == nil then
			displayedCash = targetCash
			cashLabel.Text = Config.FormatNumber(math.floor(targetCash + 0.5))
		end
		lastCash = targetCash
		incomeLabel.Text = "+" .. Theme.Money(s.IncomePerSecond or 0) .. "/s"
		if s.IncomeMultiplier and s.IncomeMultiplier > 1 then
			incomeLabel.Text ..= string.format(" (x%s)", (string.format("%.2f", s.IncomeMultiplier):gsub("%.?0+$", "")))
		end
		if type(s.FriendBonus) == "number" and s.FriendBonus > 0 then
			incomeLabel.Text ..= string.format(" 👥+%d%%", math.floor(s.FriendBonus * 100 + 0.5))
		end
		pendingLabel.Text = Config.FormatNumber(s.Pending or 0)
		if type(s.Level) == "number" then
			levelLabel.Text = tostring(s.Level)
			titleLabel.Text = tostring(s.Title or "")
			titleLabel.Visible = titleLabel.Text ~= ""
			titleLabel.TextColor3 = if typeof(s.TitleColor) == "Color3" then s.TitleColor else WHITE
			local need = tonumber(s.XPToNext) or 0
			local xp = tonumber(s.XP) or 0
			if need > 0 then
				xpText.Text = string.format("%s/%s FAME", Config.FormatNumber(math.floor(xp)), Config.FormatNumber(need))
				Theme.Tween(xpFill, 0.4, { Size = UDim2.fromScale(math.clamp(xp / need, 0, 1), 1) })
			else
				xpText.Text = "MAX LEVEL"
				xpFill.Size = UDim2.fromScale(1, 1)
			end
			if lastLevel and s.Level > lastLevel then
				local pop = xpBar:FindFirstChild("Pop") :: UIScale
				pop.Scale = 1.25
				Theme.Tween(pop, 0.6, { Scale = 1 }, Enum.EasingStyle.Elastic)
				-- LEVEL UP banner + confetti live in UI/Juice
				Theme.PlaySound("LevelUp", 0.6)
			end
			lastLevel = s.Level
		end
		if s.Passes and s.Passes.AutoCollect then
			applyCollectStyle("auto")
		elseif (s.Pending or 0) > 0 then
			applyCollectStyle("ready")
		else
			applyCollectStyle("empty")
		end
		local cost = s.RebirthCost or Config.Game.RebirthBaseCost * ((s.Rebirths or 0) + 1)
		local ready = (s.Cash or 0) >= cost
		-- Rebirth: caption shows the way there in %; gold caption + red "!" once it is affordable
		local cap = rebirthBtn:FindFirstChild("Caption") :: TextLabel?
		if cap then
			local percent = math.floor((s.Cash or 0) / math.max(cost, 1) * 100)
			cap.Text = if ready then "Rebirth!" elseif percent >= 10 then string.format("Rebirth %d%%", percent) else "Rebirth"
			cap.TextColor3 = if ready then ACCENT_GOLD else WHITE
		end
		-- first minutes: only what the tutorial needs. Trade and Rebirth pop in once it is done.
		local learning = type(s.Tutorial) == "table" and s.Tutorial.Id ~= nil and s.ObjectiveHidden ~= true
		for _, name in { "Trade", "Rebirth" } do
			local b = ctx.MenuButtons[name] :: TextButton
			if b.Visible == learning then
				b.Visible = not learning
				if not learning and lastLevel then
					local sc = b:FindFirstChild("PressScale") :: UIScale
					sc.Scale = 0.3
					Theme.Tween(sc, 0.5, { Scale = 1 }, Enum.EasingStyle.Back)
				end
			end
		end
		if ready ~= lastRebirthReady then
			lastRebirthReady = ready
			local rb = rebirthBtn:FindFirstChild("Badge") :: Frame?
			if rb then
				rb.Visible = ready
			end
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
			cashLabel.Text = Config.FormatNumber(math.floor(displayedCash + 0.5))
		end
		-- wallet chip of the open panel (Theme.Panel, ShowCash)
		for _, p in ctx.Panels do
			if p.IsOpen and p.CashLabel then
				local text = "💵 " .. Theme.Money(math.floor(displayedCash + 0.5))
				if p.WalletText ~= text then
					p.WalletText = text
					p.CashLabel.Text = text
				end
			end
		end
	end)

	-- timers (4x per second)
	task.spawn(function()
		while true do
			local s = snapshot()
			if s then
				local now = Theme.Now()
				updateLuckChip(now)
				-- Crown Clash (CrownService)
				local crownLeft = (tonumber(workspace:GetAttribute("CrownEndsAt")) or 0) - now
				crownPill.Visible = crownLeft > 0
				if crownLeft > 0 then
					local mine = Players.LocalPlayer:GetAttribute("HasCrown") == true
					crownLabel.TextColor3 = if mine then ACCENT_GOLD else WHITE
					crownLabel.Text = (if mine then string.format("KING! x%d CASH ", Config.CrownClash.Mult) else "CROWN ") .. Theme.Time(crownLeft)
				end
				-- server boost
				local boostLeft = (s.ServerBoostUntil or 0) - now
				if boostLeft > 0 then
					boostPill.Visible = true
					boostLabel.Text = "x2 CASH " .. Theme.Time(boostLeft)
				else
					boostPill.Visible = false
				end
				-- next server event
				local evAt = workspace:GetAttribute("NextEventAt")
				local evName = workspace:GetAttribute("NextEventName")
				local evLeft = if type(evAt) == "number" then evAt - now else -1
				if evLeft > 0 and evLeft < 3600 and type(evName) == "string" and evName ~= "" and boostLeft <= 0 then
					eventPill.Visible = true
					eventLabel.Text = string.format("%s IN %s", string.upper(evName), Theme.Time(evLeft))
				else
					eventPill.Visible = false
				end
				-- shield
				local shieldLeft = (s.ShieldUntil or 0) - now
				if shieldLeft > 0 then
					shieldPill.Visible = true
					shieldLabel.Text = "SHIELD " .. Theme.Time(shieldLeft)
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
						recolorPill(trunkPill, ACCENT_CASH)
						trunkLabel.TextColor3 = ACCENT_GOLD
						trunkLabel.Text = string.format("TRUNK FULL %d/%d", carriedCount, carriedMax)
					else
						recolorPill(trunkPill, ACCENT_GARAGE)
						trunkLabel.TextColor3 = WHITE
						trunkLabel.Text = string.format("CARGO %d/%d", carriedCount, carriedMax)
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
						recolorPill(unboxPill, ACCENT_CASH)
						unboxLabel.Text = tostring(readyCount) .. " READY"
					else
						recolorPill(unboxPill, ACCENT_CRATES)
						local rem = if minRemaining < math.huge then minRemaining else 0
						local stashCount = if type(s.CrateStash) == "table" then #s.CrateStash else 0
						local txt = "CRATE " .. Theme.Time(rem)
						if stashCount > 0 then
							txt ..= " (+" .. tostring(stashCount) .. ")"
						end
						unboxLabel.Text = txt
					end
				else
					unboxPill.Visible = false
				end
				-- MORE flyout: close when a panel takes over, keep its hint badge in sync
				if HUD.SetMoreOpen then
					for _, p in ctx.Panels do
						if p.IsOpen then
							HUD.SetMoreOpen(false)
							break
						end
					end
				end
				if HUD.RefreshMoreHints then
					HUD.RefreshMoreHints()
				end
				if HUD.RefreshClaimBeacon then
					HUD.RefreshClaimBeacon()
				end
				-- big action buttons step aside while driving (the speedometer uses the bottom centre)
				local char = Players.LocalPlayer.Character
				local hum = char and char:FindFirstChildOfClass("Humanoid")
				actionInner.Visible = not (hum and hum.SeatPart and hum.SeatPart:IsA("VehicleSeat"))
				sideInner.Visible = not (hum and hum.SeatPart) -- no dancing and no domain on a seat
				-- lock
				if not ctx.HasBuildingKind("Lock") then
					setLockVisual("need", ACCENT_MUTED)
					lockSub.Text = "NEED GATE"
					lockIconClosed.Visible = false
					lockIconOpen.Visible = true
				elseif (s.LockedUntil or 0) > now then
					setLockVisual("locked", ACCENT_LOCKED)
					lockSub.Text = "LOCKED " .. Theme.Time((s.LockedUntil or 0) - now)
					lockIconClosed.Visible = true
					lockIconOpen.Visible = false
				elseif (s.LockReadyAt or 0) > now then
					setLockVisual("cooldown", ACCENT_MUTED)
					lockSub.Text = "READY " .. Theme.Time((s.LockReadyAt or 0) - now)
					lockIconClosed.Visible = false
					lockIconOpen.Visible = true
				else
					setLockVisual("open", ACCENT_UNLOCKED)
					lockSub.Text = "LOCK BASE"
					lockIconClosed.Visible = false
					lockIconOpen.Visible = true
				end
			end
			task.wait(0.25)
		end
	end)
end

return HUD
