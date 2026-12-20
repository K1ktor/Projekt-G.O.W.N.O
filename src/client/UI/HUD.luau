-- HUD: Obsidian Glass HUD, touch-first (tablets): top capsule + XP hairline, status chips, left dock with the 4 main
-- panels + MORE flyout (key M) for the rest, right action rail (Lock/Car) placed above the touch jump button.
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Theme = require(script.Parent.Theme)
local Icons = require(script.Parent.Icons)

local HUD = {}

-- Top bar geometry (read by Notifications/Arena to stack cleanly under it).
HUD.TOP_W = 500
HUD.TOP_Y = 6
HUD.TOP_H = 78

-- Bottom edge (screen px) of the top HUD block, scaled like the HUD.
function HUD.TopBottom(): number
	return HUD.TOP_Y + math.ceil(HUD.TOP_H * Theme.HudBaseScale())
end

-- Obsidian Glass palette constants (shared language across HUD, Objective, DevChip).
local GLASS_BG = Color3.fromRGB(11, 14, 24)
local GLASS_TOP = Color3.fromRGB(22, 26, 44)
local GLASS_BOT = Color3.fromRGB(10, 12, 21)
local DOCK_BG = Color3.fromRGB(9, 11, 20)
local TILE_BG = Color3.fromRGB(19, 23, 38)
local TEXT_MAIN = Color3.fromRGB(242, 245, 255)
local TEXT_DIM = Color3.fromRGB(154, 166, 204)
local TEXT_KEY = Color3.fromRGB(130, 142, 178)

local ACCENT_CASH = Color3.fromRGB(72, 245, 140)
local ACCENT_GOLD = Color3.fromRGB(255, 214, 70)
local ACCENT_CRATES = Color3.fromRGB(255, 165, 55)
local ACCENT_INV = Color3.fromRGB(80, 175, 255)
local ACCENT_GARAGE = Color3.fromRGB(56, 232, 255)
local ACCENT_WEAPONS = Color3.fromRGB(255, 82, 102)
local ACCENT_STORE = Color3.fromRGB(46, 224, 136)
local ACCENT_REBIRTH = Color3.fromRGB(255, 96, 208)
local ACCENT_REWARDS = Color3.fromRGB(98, 240, 118)
local ACCENT_INDEX = Color3.fromRGB(172, 108, 255)
local ACCENT_LOCKED = Color3.fromRGB(72, 245, 140)
local ACCENT_UNLOCKED = Color3.fromRGB(255, 175, 55)
local ACCENT_MUTED = Color3.fromRGB(130, 140, 168)

-- Touch-first sizing: every tap target is >= 62px before scaling (~58px on a 1024x768 tablet).
local TILE = 62 -- left dock / MORE grid tile (square)
local TILE_GAP = 8
local DOCK_PAD = 7
local PILL_W = if Theme.IsTouch() then 156 else 132 -- right action pills
local PILL_H = if Theme.IsTouch() then 54 else 40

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
local xpDivider: Frame
local xpBar: Frame
local xpTrack: Frame
local xpFill: Frame
local levelLabel: TextLabel
local titleLabel: TextLabel
local xpText: TextLabel
local lastLevel: number? = nil

local function snapshot(): any
	return ctx.Snapshot
end

local function isTouchOnly(): boolean
	return Theme.IsTouch()
end

----------------------------------------------------------------------
-- Obsidian Glass building blocks
----------------------------------------------------------------------
local function makeDivider(parent: Instance, order: number): Frame
	return Theme.new("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.88,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(1, 22),
		LayoutOrder = order,
		Parent = parent,
	})
end

local function microChip(parent: Instance, accent: Color3, order: number): (Frame, TextLabel)
	local f = Theme.new("Frame", {
		BackgroundColor3 = GLASS_BG,
		BackgroundTransparency = 0.22,
		Size = UDim2.fromOffset(0, 22),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = order,
		Visible = false,
		Parent = parent,
	})
	f:SetAttribute("AccentColor", accent)
	Theme.new("UISizeConstraint", { MinSize = Vector2.new(0, 22), MaxSize = Vector2.new(220, 22), Parent = f })
	Theme.new("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 9), Parent = f })
	Theme.Corner(f, 11)
	local st = Theme.Stroke(f, accent, 1, 0.35)
	st.Name = "Stroke"

	local list = Theme.List(f, 5, true, Enum.HorizontalAlignment.Left)
	list.VerticalAlignment = Enum.VerticalAlignment.Center

	local dot = Theme.new("Frame", {
		Name = "Dot",
		BackgroundColor3 = accent,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(6, 6),
		LayoutOrder = 1,
		Parent = f,
	})
	Theme.Corner(dot, 3)

	local lbl = Theme.Label({
		Name = "Label",
		Text = "",
		Font = Theme.FontBody,
		TextSize = 11,
		TextColor3 = TEXT_MAIN,
		TextStrokeTransparency = 0.85,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 22),
		LayoutOrder = 2,
		Parent = f,
	})
	return f, lbl
end

-- Luck badge (always on, starts at x1) hanging off the right end of the capsule + a status chip
-- for the timed luck boosts. Values come from player / workspace attributes set by LuckService.
local ACCENT_LUCK = Color3.fromRGB(80, 255, 140)
local luckChip: Frame? = nil
local luckChipLabel: TextLabel? = nil

local function buildLuckBadge(parentCapsule: Frame, statusRow: Frame)
	local lp = game:GetService("Players").LocalPlayer
	local badge = Theme.new("Frame", {
		Name = "LuckBadge",
		BackgroundColor3 = GLASS_BG,
		BackgroundTransparency = 0.16,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(1, 8, 0.5, 0),
		Size = UDim2.fromOffset(84, 36),
		Parent = parentCapsule,
	})
	Theme.Corner(badge, 12)
	local stroke = Theme.Stroke(badge, ACCENT_LUCK, 1.5, 0.35)
	local pop = Theme.new("UIScale", { Name = "Pop", Parent = badge })
	local value = Theme.Label({
		Name = "Value",
		Text = "🍀 x1",
		Font = Theme.FontBold,
		TextSize = 15,
		TextColor3 = ACCENT_LUCK,
		TextStrokeTransparency = 0.8,
		TextWrapped = false,
		Position = UDim2.fromOffset(4, 2),
		Size = UDim2.new(1, -8, 0, 20),
		Parent = badge,
	})
	Theme.new("UITextSizeConstraint", { MinTextSize = 9, MaxTextSize = 15, Parent = value })
	value.TextScaled = true
	Theme.Label({
		Name = "Caption",
		Text = "LUCK",
		Font = Theme.FontBody,
		TextSize = 9,
		TextColor3 = TEXT_DIM,
		TextStrokeTransparency = 1,
		TextWrapped = false,
		Position = UDim2.fromOffset(4, 21),
		Size = UDim2.new(1, -8, 0, 12),
		Parent = badge,
	})
	luckChip, luckChipLabel = microChip(statusRow, ACCENT_LUCK, 6)

	local last: number? = nil
	local function apply()
		local luck = tonumber(lp:GetAttribute("Luck")) or 1
		value.Text = "🍀 " .. Config.FormatLuck(luck)
		local boosted = luck > 1.001
		value.TextColor3 = if luck >= 4 then ACCENT_GOLD elseif boosted then ACCENT_LUCK else TEXT_MAIN
		stroke.Color = if luck >= 4 then ACCENT_GOLD else ACCENT_LUCK
		stroke.Transparency = if boosted then 0.2 else 0.6
		if last and luck > last + 0.001 then
			pop.Scale = 1.3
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
	local lp = game:GetService("Players").LocalPlayer
	local eventLeft = (tonumber(workspace:GetAttribute("LuckEventUntil")) or 0) - now
	local potionLeft = (tonumber(lp:GetAttribute("LuckPotionUntil")) or 0) - now
	local mult = tonumber(workspace:GetAttribute("LuckEventMult")) or 2
	if eventLeft > 0 then
		luckChip.Visible = true
		luckChipLabel.Text = string.format("x%g LUCKY HOUR · %s", mult, Theme.Time(eventLeft))
		if potionLeft > 0 then
			luckChipLabel.Text ..= " + POTION"
		end
	elseif potionLeft > 0 then
		luckChip.Visible = true
		luckChipLabel.Text = "LUCK POTION · " .. Theme.Time(potionLeft)
	else
		luckChip.Visible = false
	end
end

local function recolorPill(f: Frame, color: Color3)
	if f:GetAttribute("AccentColor") == color then
		return
	end
	f:SetAttribute("AccentColor", color)
	local st = f:FindFirstChild("Stroke") :: UIStroke?
	if st then
		st.Color = color
	end
	local dot = f:FindFirstChild("Dot") :: Frame?
	if dot then
		dot.BackgroundColor3 = color
	end
end

local function wirePressAndClick(btn: TextButton, cb: () -> (), onEnter: (() -> ())?, onLeave: (() -> ())?)
	local sc = btn:FindFirstChild("PressScale") :: UIScale
	btn.MouseEnter:Connect(function()
		if btn:GetAttribute("Disabled") or isTouchOnly() then
			return
		end
		if sc then
			Theme.Tween(sc, 0.14, { Scale = 1.04 }, Enum.EasingStyle.Back)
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
			Theme.Tween(sc, 0.08, { Scale = 0.94 })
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

-- 3x3 dot grid glyph for the MORE button (no vector icon for it in Icons).
local function makeMoreIcon(parent: Instance, size: number): Frame
	local holder: Frame = Theme.new("Frame", {
		Name = "MoreIcon",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(size, size),
		Parent = parent,
	})
	local dot = math.max(4, math.floor(size * 0.22))
	for row = 0, 2 do
		for col = 0, 2 do
			local d = Theme.new("Frame", {
				BackgroundColor3 = Color3.new(1, 1, 1),
				BorderSizePixel = 0,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.16 + col * 0.34, 0.16 + row * 0.34),
				Size = UDim2.fromOffset(dot, dot),
				Parent = holder,
			})
			Theme.Corner(d, 2)
		end
	end
	return holder
end

-- Left dock tile: dark translucent card, colored halo icon, subtle bottom accent line, clean caption & optional key hint.
local function glassMenuTile(parent: Instance, iconName: string, label: string, key: string?, accent: Color3, order: number, cb: () -> ()): TextButton
	local b: TextButton = Theme.new("TextButton", {
		Name = label,
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = TILE_BG,
		BackgroundTransparency = 0.18,
		Size = UDim2.fromOffset(TILE, TILE),
		LayoutOrder = order,
		ZIndex = 2,
		Parent = parent,
	})
	b:SetAttribute("AccentColor", accent)
	b:SetAttribute("IdleStrokeColor", Color3.new(1, 1, 1))
	b:SetAttribute("IdleStrokeTrans", 0.88)
	Theme.Corner(b, 11)
	local stroke = Theme.Stroke(b, Color3.new(1, 1, 1), 1, 0.88)
	stroke.Name = "Stroke"
	Theme.new("UIScale", { Name = "PressScale", Parent = b })

	local halo = Theme.new("Frame", {
		Name = "IconHalo",
		BackgroundColor3 = accent,
		BackgroundTransparency = 0.84,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 6),
		Size = UDim2.fromOffset(36, 30),
		ZIndex = 2,
		Parent = b,
	})
	Theme.Corner(halo, 9)
	local icon = if iconName == "More" then makeMoreIcon(halo, 22) else Icons.Create(halo, iconName, 22)
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromScale(0.5, 0.5)
	icon.ZIndex = 3
	for _, ch in icon:GetDescendants() do
		if ch:IsA("GuiObject") then
			ch.ZIndex = ch.ZIndex + 2
		end
	end

	local bar = Theme.new("Frame", {
		Name = "AccentBar",
		BackgroundColor3 = accent,
		BackgroundTransparency = 0.35,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -2),
		Size = UDim2.fromOffset(20, 2),
		ZIndex = 3,
		Parent = b,
	})
	Theme.Corner(bar, 2)

	local cap = Theme.Label({
		Name = "Caption",
		Text = label,
		Font = Theme.FontBody,
		TextSize = 11,
		TextColor3 = Color3.fromRGB(230, 236, 255),
		TextStrokeTransparency = 0.85,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.new(0, 2, 1, -19),
		Size = UDim2.new(1, -4, 0, 14),
		ZIndex = 3,
		Parent = b,
	})
	cap.Name = "Caption"

	-- Red notification dot (used by Rewards etc.)
	local badge = Theme.new("Frame", {
		Name = "Badge",
		BackgroundColor3 = Color3.fromRGB(255, 62, 92),
		Size = UDim2.fromOffset(18, 18),
		Position = UDim2.new(0, -4, 0, -4),
		Visible = false,
		ZIndex = 5,
		Parent = b,
	})
	Theme.Corner(badge, 9)
	Theme.Stroke(badge, GLASS_BG, 1.5)
	Theme.Label({
		Name = "Text",
		Text = "!",
		Font = Theme.FontBold,
		TextSize = 10,
		TextStrokeTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 6,
		Parent = badge,
	})

	if key and not isTouchOnly() then
		Theme.Label({
			Name = "KeyHint",
			Text = key,
			Font = Theme.FontBold,
			TextSize = 9,
			TextColor3 = TEXT_KEY,
			TextStrokeTransparency = 1,
			TextXAlignment = Enum.TextXAlignment.Right,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -4, 0, 3),
			Size = UDim2.fromOffset(12, 11),
			ZIndex = 4,
			Parent = b,
		})
	end

	wirePressAndClick(b, cb, function()
		local curAccent = b:GetAttribute("AccentColor") :: Color3
		Theme.Tween(b, 0.14, { BackgroundColor3 = TILE_BG:Lerp(curAccent, 0.18), BackgroundTransparency = 0.08 })
		Theme.Tween(stroke, 0.14, { Color = curAccent, Transparency = 0.15 })
		Theme.Tween(bar, 0.14, { Size = UDim2.fromOffset(34, 2), BackgroundTransparency = 0 })
	end, function()
		local idleCol = (b:GetAttribute("IdleStrokeColor") :: Color3?) or Color3.new(1, 1, 1)
		local idleTr = (b:GetAttribute("IdleStrokeTrans") :: number?) or 0.88
		Theme.Tween(b, 0.14, { BackgroundColor3 = TILE_BG, BackgroundTransparency = 0.18 })
		Theme.Tween(stroke, 0.14, { Color = idleCol, Transparency = idleTr })
		Theme.Tween(bar, 0.14, { Size = UDim2.fromOffset(20, 2), BackgroundTransparency = 0.35 })
	end)

	return b
end

-- Right action pill: sleek obsidian pill with vertical neon accent bar on left & subtle keybind on right.
local function glassActionPill(parent: Instance, name: string, height: number, accent: Color3, keyHint: string?, order: number, cb: () -> ()): TextButton
	local b: TextButton = Theme.new("TextButton", {
		Name = name,
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = GLASS_BG,
		BackgroundTransparency = 0.18,
		Size = UDim2.fromOffset(PILL_W, height),
		LayoutOrder = order,
		ZIndex = 2,
		Parent = parent,
	})
	b:SetAttribute("AccentColor", accent)
	Theme.Corner(b, 11)
	local stroke = Theme.Stroke(b, accent, 1.5, 0.45)
	stroke.Name = "Stroke"
	Theme.Gradient(b, GLASS_TOP, GLASS_BOT, 90)
	Theme.new("UIScale", { Name = "PressScale", Parent = b })

	local accentBar = Theme.new("Frame", {
		Name = "AccentBar",
		BackgroundColor3 = accent,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 5, 0.5, 0),
		Size = UDim2.fromOffset(3, math.floor(height * 0.52)),
		ZIndex = 3,
		Parent = b,
	})
	Theme.Corner(accentBar, 2)

	if keyHint and not isTouchOnly() then
		Theme.Label({
			Name = "KeyHint",
			Text = keyHint,
			Font = Theme.FontBold,
			TextSize = 10,
			TextColor3 = TEXT_KEY,
			TextStrokeTransparency = 1,
			TextXAlignment = Enum.TextXAlignment.Right,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -9, 0.5, 0),
			Size = UDim2.fromOffset(14, 14),
			ZIndex = 3,
			Parent = b,
		})
	end

	wirePressAndClick(b, cb, function()
		local cur = b:GetAttribute("AccentColor") :: Color3
		Theme.Tween(b, 0.14, { BackgroundColor3 = GLASS_BG:Lerp(cur, 0.14), BackgroundTransparency = 0.08 })
		Theme.Tween(stroke, 0.14, { Transparency = 0.1 })
	end, function()
		local cur = b:GetAttribute("AccentColor") :: Color3
		Theme.Tween(b, 0.14, { BackgroundColor3 = GLASS_BG:Lerp(cur, 0.05), BackgroundTransparency = 0.18 })
		Theme.Tween(stroke, 0.14, { Transparency = 0.45 })
	end)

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

	------------------------------------------------------------------ top bar (single Obsidian Glass capsule + 3px XP hairline)
	local top = Theme.new("Frame", {
		Name = "TopBar",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, HUD.TOP_Y),
		Size = UDim2.fromOffset(HUD.TOP_W, 104),
		Parent = gui,
	})
	ctx.HudTop = top
	Theme.HudScale(top, HUD.TOP_W + 220, nil)

	-- Unified frosted capsule (366px before Level loads, 500px with Level/XP segment)
	capsule = Theme.new("Frame", {
		Name = "Capsule",
		BackgroundColor3 = GLASS_BG,
		BackgroundTransparency = 0.16,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.fromOffset(366, 44),
		Parent = top,
	})
	Theme.Corner(capsule, 14)
	Theme.Stroke(capsule, Color3.new(1, 1, 1), 1, 0.84)
	Theme.Gradient(capsule, GLASS_TOP, GLASS_BOT, 90)

	-- Crisp 1px top inner glass highlight
	Theme.new("Frame", {
		Name = "Sheen",
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.90,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(14, 0),
		Size = UDim2.new(1, -28, 0, 1),
		ZIndex = 3,
		Parent = capsule,
	})

	-- Integrated 3px neon XP hairline along capsule bottom edge (shown once Level arrives)
	xpTrack = Theme.new("Frame", {
		Name = "XPTrack",
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.90,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Position = UDim2.new(0, 12, 1, -4),
		Size = UDim2.new(1, -24, 0, 3),
		Visible = false,
		ZIndex = 4,
		Parent = capsule,
	})
	Theme.Corner(xpTrack, 2)
	xpFill = Theme.new("Frame", {
		Name = "XPFill",
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Size = UDim2.fromScale(0, 1),
		ZIndex = 5,
		Parent = xpTrack,
	})
	Theme.Corner(xpFill, 2)
	Theme.new("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(56, 232, 255)),
			ColorSequenceKeypoint.new(0.55, Color3.fromRGB(168, 100, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 92, 200)),
		}),
		Parent = xpFill,
	})

	local topRow = Theme.new("Frame", {
		Name = "Row",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(10, 0),
		Size = UDim2.new(1, -20, 1, -4),
		Parent = capsule,
	})
	local topList = Theme.List(topRow, 8, true, Enum.HorizontalAlignment.Left)
	topList.VerticalAlignment = Enum.VerticalAlignment.Center

	-- 1) Cash + /s income segment
	cashPill = Theme.new("Frame", {
		Name = "CashSegment",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(182, 36),
		LayoutOrder = 1,
		Parent = topRow,
	})
	local cashIconBg = Theme.new("Frame", {
		BackgroundColor3 = ACCENT_CASH,
		BackgroundTransparency = 0.86,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0),
		Size = UDim2.fromOffset(28, 28),
		Parent = cashPill,
	})
	Theme.Corner(cashIconBg, 8)
	Theme.Stroke(cashIconBg, ACCENT_CASH, 1, 0.65)
	local cashIcon = Icons.Create(cashIconBg, "Cash", 19)
	cashIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	cashIcon.Position = UDim2.fromScale(0.5, 0.5)

	cashLabel = Theme.Label({
		Name = "Cash",
		Text = "$0",
		Font = Theme.FontBold,
		TextSize = 17,
		TextColor3 = Color3.new(1, 1, 1),
		TextStrokeTransparency = 0.82,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(35, 1),
		Size = UDim2.new(1, -36, 0, 19),
		Parent = cashPill,
	})
	incomeLabel = Theme.Label({
		Name = "Income",
		Text = "+$0/s",
		Font = Theme.FontBody,
		TextSize = 11,
		TextColor3 = Color3.fromRGB(102, 255, 165),
		TextStrokeTransparency = 0.85,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(35, 20),
		Size = UDim2.new(1, -36, 0, 14),
		Parent = cashPill,
	})

	-- Divider 1
	makeDivider(topRow, 2)

	-- 2) Pending + Collect pill segment
	local pendingSeg = Theme.new("Frame", {
		Name = "PendingSegment",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(147, 36),
		LayoutOrder = 3,
		Parent = topRow,
	})
	pendingLabel = Theme.Label({
		Name = "Pending",
		Text = "💰 $0",
		Font = Theme.FontBold,
		TextSize = 15,
		TextColor3 = ACCENT_GOLD,
		TextStrokeTransparency = 0.82,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = false,
		TextScaled = true,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(2, 0),
		Size = UDim2.new(1, -80, 1, 0),
		Parent = pendingSeg,
	})
	Theme.new("UITextSizeConstraint", { MinTextSize = 10, MaxTextSize = 15, Parent = pendingLabel })

	collectBtn = Theme.new("TextButton", {
		Name = "Collect",
		AutoButtonColor = false,
		Text = "COLLECT",
		Font = Theme.FontBold,
		TextSize = 12,
		TextColor3 = Color3.fromRGB(139, 148, 180),
		TextStrokeTransparency = 1,
		BackgroundColor3 = Color3.fromRGB(32, 37, 56),
		BackgroundTransparency = 0.25,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(74, 32),
		Parent = pendingSeg,
	})
	Theme.Corner(collectBtn, 8)
	local collectStroke = Theme.Stroke(collectBtn, Color3.new(1, 1, 1), 1, 0.85)
	collectStroke.Name = "Stroke"
	Theme.new("UIScale", { Name = "PressScale", Parent = collectBtn })

	local function applyCollectStyle(state: string)
		if state == lastCollectState then
			return
		end
		lastCollectState = state
		if state == "auto" then
			collectBtn.Text = "AUTO ✓"
			collectBtn.BackgroundColor3 = Color3.fromRGB(22, 74, 48)
			collectBtn.BackgroundTransparency = 0.15
			collectBtn.TextColor3 = Color3.fromRGB(120, 255, 175)
			collectStroke.Color = ACCENT_CASH
			collectStroke.Transparency = 0.35
		elseif state == "ready" then
			collectBtn.Text = "COLLECT"
			collectBtn.BackgroundColor3 = Color3.fromRGB(255, 210, 62)
			collectBtn.BackgroundTransparency = 0
			collectBtn.TextColor3 = Color3.fromRGB(18, 14, 30)
			collectStroke.Color = Color3.fromRGB(255, 238, 150)
			collectStroke.Transparency = 0.2
		else
			collectBtn.Text = "COLLECT"
			collectBtn.BackgroundColor3 = Color3.fromRGB(32, 37, 56)
			collectBtn.BackgroundTransparency = 0.25
			collectBtn.TextColor3 = Color3.fromRGB(139, 148, 180)
			collectStroke.Color = Color3.new(1, 1, 1)
			collectStroke.Transparency = 0.85
		end
	end
	wirePressAndClick(collectBtn, HUD.Collect, function()
		if lastCollectState == "ready" then
			Theme.Tween(collectBtn, 0.12, { BackgroundColor3 = Color3.fromRGB(255, 224, 96) })
		else
			Theme.Tween(collectStroke, 0.12, { Transparency = 0.2 })
		end
	end, function()
		if lastCollectState == "ready" then
			Theme.Tween(collectBtn, 0.12, { BackgroundColor3 = Color3.fromRGB(255, 210, 62) })
		elseif lastCollectState == "auto" then
			Theme.Tween(collectStroke, 0.12, { Transparency = 0.35 })
		else
			Theme.Tween(collectStroke, 0.12, { Transparency = 0.85 })
		end
	end)

	-- Divider 2 (revealed with Level)
	xpDivider = makeDivider(topRow, 4)
	xpDivider.Visible = false

	-- 3) Level badge + title + XP counter segment (hidden until server sends Level)
	xpBar = Theme.new("Frame", {
		Name = "XPBar",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(117, 36),
		LayoutOrder = 5,
		Visible = false,
		Parent = topRow,
	})
	Theme.new("UIScale", { Name = "Pop", Parent = xpBar })

	local lvChip = Theme.new("Frame", {
		Name = "LvChip",
		BackgroundColor3 = ACCENT_GOLD,
		BackgroundTransparency = 0.86,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0),
		Size = UDim2.fromOffset(38, 24),
		ZIndex = 2,
		Parent = xpBar,
	})
	Theme.Corner(lvChip, 7)
	Theme.Stroke(lvChip, ACCENT_GOLD, 1.5, 0.25)
	levelLabel = Theme.Label({
		Name = "Level",
		Text = "LV 1",
		Font = Theme.FontBold,
		TextSize = 11,
		TextScaled = true,
		TextColor3 = Color3.fromRGB(255, 224, 102),
		TextStrokeTransparency = 1,
		TextWrapped = false,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 3,
		Parent = lvChip,
	})
	Theme.new("UITextSizeConstraint", { MinTextSize = 8, MaxTextSize = 11, Parent = levelLabel })

	titleLabel = Theme.Label({
		Name = "Title",
		Text = "",
		Font = Theme.FontBody,
		TextSize = 11,
		TextColor3 = TEXT_MAIN,
		TextStrokeTransparency = 0.85,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(43, 3),
		Size = UDim2.new(1, -43, 0, 14),
		ZIndex = 2,
		Parent = xpBar,
	})
	xpText = Theme.Label({
		Name = "XPText",
		Text = "",
		Font = Enum.Font.GothamMedium,
		TextSize = 10,
		TextColor3 = TEXT_DIM,
		TextStrokeTransparency = 0.9,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(43, 18),
		Size = UDim2.new(1, -43, 0, 13),
		ZIndex = 2,
		Parent = xpBar,
	})

	-- Objective slot (whisper-thin pill directly below capsule), filled by Objective.luau
	ctx.ObjectiveSlot = Theme.new("Frame", {
		Name = "ObjectiveSlot",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 50),
		Size = UDim2.new(1, 0, 0, 24),
		Parent = top,
	})

	-- Active-only status chips row (hidden unless boost / event / shield / cargo / unboxing active)
	local statusRow = Theme.new("Frame", {
		Name = "StatusRow",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 78),
		Size = UDim2.new(1, 0, 0, 22),
		Parent = top,
	})
	Theme.List(statusRow, 6, true, Enum.HorizontalAlignment.Center)
	boostPill, boostLabel = microChip(statusRow, ACCENT_CRATES, 1)
	shieldPill, shieldLabel = microChip(statusRow, ACCENT_GARAGE, 2)
	eventPill, eventLabel = microChip(statusRow, ACCENT_REBIRTH, 3)
	trunkPill, trunkLabel = microChip(statusRow, ACCENT_GARAGE, 4)
	unboxPill, unboxLabel = microChip(statusRow, ACCENT_CRATES, 5)
	buildLuckBadge(capsule, statusRow)

	------------------------------------------------------------------ left dock (touch-first; middle-left, above the thumbstick zone)
	-- Only the 4 most used panels stay on screen. Everything else lives behind MORE (key M),
	-- a flyout grid that opens to the right of the dock and closes when any panel opens.
	local DOCK_ITEMS = 5 -- Crates, Inventory, Garage, Store, More
	local menu = Theme.new("Frame", {
		Name = "Menu",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 12, 0.5, 0),
		Size = UDim2.fromOffset(TILE + DOCK_PAD * 2, DOCK_ITEMS * TILE + (DOCK_ITEMS - 1) * TILE_GAP + DOCK_PAD * 2),
		Parent = gui,
	})
	local dock = Theme.new("Frame", {
		Name = "Dock",
		BackgroundColor3 = DOCK_BG,
		BackgroundTransparency = 0.3,
		Size = UDim2.fromScale(1, 1),
		Parent = menu,
	})
	Theme.Corner(dock, 16)
	Theme.Stroke(dock, Color3.new(1, 1, 1), 1, 0.86)
	Theme.Padding(dock, DOCK_PAD)
	local dockGrid = Theme.new("UIGridLayout", {
		CellSize = UDim2.fromOffset(TILE, TILE),
		CellPadding = UDim2.fromOffset(TILE_GAP, TILE_GAP),
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Vertical,
		FillDirectionMaxCells = DOCK_ITEMS,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Parent = dock,
	})

	-- One column on tablets/desktop; two columns on short (phone-landscape) screens so the dock never
	-- reaches the Roblox top bar or the thumbstick. Scale = shared HUD scale, capped to 62% of screen height.
	Theme.CustomScale(menu, function(sc, vp)
		local cols = if vp.Y < 500 then 2 else 1
		local rows = math.ceil(DOCK_ITEMS / cols)
		local w = cols * TILE + (cols - 1) * TILE_GAP + DOCK_PAD * 2
		local h = rows * TILE + (rows - 1) * TILE_GAP + DOCK_PAD * 2
		dockGrid.FillDirectionMaxCells = rows
		menu.Size = UDim2.fromOffset(w, h)
		menu.Position = UDim2.new(0, 12, if Theme.IsTouch() then 0.47 else 0.5, 0)
		sc.Scale = math.min(Theme.HudBaseScale(), vp.Y * 0.62 / h, vp.X * 0.2 / w)
	end)

	-- MORE flyout (grid, 3 per row), anchored to the right of the dock and scaled with it
	local MORE_COLS = 3
	local moreOpen = false
	local morePanel = Theme.new("Frame", {
		Name = "MorePanel",
		BackgroundColor3 = DOCK_BG,
		BackgroundTransparency = 0.12,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(1, 10, 0.5, 0),
		Size = UDim2.fromOffset(MORE_COLS * TILE + (MORE_COLS - 1) * TILE_GAP + DOCK_PAD * 2, TILE + DOCK_PAD * 2),
		Visible = false,
		ZIndex = 4,
		Parent = menu,
	})
	Theme.Corner(morePanel, 16)
	Theme.Stroke(morePanel, Color3.new(1, 1, 1), 1, 0.78)
	Theme.Padding(morePanel, DOCK_PAD)
	local morePop = Theme.new("UIScale", { Name = "Pop", Parent = morePanel })
	Theme.new("UIGridLayout", {
		CellSize = UDim2.fromOffset(TILE, TILE),
		CellPadding = UDim2.fromOffset(TILE_GAP, TILE_GAP),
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
		if open then
			ctx.CloseAll()
			morePop.Scale = 0.86
			Theme.Tween(morePop, 0.18, { Scale = 1 }, Enum.EasingStyle.Back)
		end
		if moreBtn then
			local cap = moreBtn:FindFirstChild("Caption") :: TextLabel?
			if cap then
				cap.Text = if open then "Close" else "More"
			end
			local st = moreBtn:FindFirstChild("Stroke") :: UIStroke?
			if st then
				st.Color = if open then ACCENT_INDEX else ((moreBtn:GetAttribute("IdleStrokeColor") :: Color3?) or Color3.new(1, 1, 1))
				st.Transparency = if open then 0.1 else ((moreBtn:GetAttribute("IdleStrokeTrans") :: number?) or 0.88)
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
		morePanel.Size = UDim2.fromOffset(MORE_COLS * TILE + (MORE_COLS - 1) * TILE_GAP + DOCK_PAD * 2, rows * TILE + (rows - 1) * TILE_GAP + DOCK_PAD * 2)
	end

	local function openFromMenu(panelName: string)
		return function()
			setMoreOpen(false)
			ctx.TogglePanel(panelName)
		end
	end

	local function moreTile(iconName: string, label: string, accent: Color3, order: number, cb: () -> ()): TextButton
		local t = glassMenuTile(morePanel, iconName, label, nil, accent, order, cb)
		t.ZIndex = 5
		table.insert(moreTiles, t)
		t:GetPropertyChangedSignal("Visible"):Connect(relayoutMore)
		return t
	end

	-- primary dock (always visible)
	glassMenuTile(dock, "Crates", "Crates", "C", ACCENT_CRATES, 0, openFromMenu("Crates"))
	glassMenuTile(dock, "Inventory", "Inventory", "I", ACCENT_INV, 1, openFromMenu("Inventory"))
	glassMenuTile(dock, "Garage", "Garage", "G", ACCENT_GARAGE, 2, openFromMenu("Garage"))
	glassMenuTile(dock, "Store", "Store", nil, ACCENT_STORE, 3, openFromMenu("Store"))
	moreBtn = glassMenuTile(dock, "More", "More", "M", ACCENT_INDEX, 4, HUD.ToggleMore)

	-- secondary (behind MORE)
	ctx.MenuButtons = {
		Invite = moreTile("Invite", "Invite", ACCENT_GARAGE, 0, openFromMenu("Invite")),
		Rewards = moreTile("Rewards", "Rewards", ACCENT_REWARDS, 1, openFromMenu("Rewards")),
		Weapons = moreTile("Weapons", "Weapons", ACCENT_WEAPONS, 2, openFromMenu("Weapons")),
		Missions = moreTile("Missions", "Missions", ACCENT_CRATES, 0, openFromMenu("Missions")),
		Index = moreTile("Index", "Index", ACCENT_INDEX, 3, openFromMenu("Index")),
		Achievements = moreTile("Achievements", "Trophies", ACCENT_GOLD, 5, openFromMenu("Achievements")),
		Trade = moreTile("Trade", "Trade", ACCENT_GARAGE, 6, openFromMenu("Trade")),
		Settings = moreTile("Settings", "Settings", ACCENT_MUTED, 7, openFromMenu("Settings")),
	}
	rebirthBtn = moreTile("Rebirth", "Rebirth", ACCENT_REBIRTH, 4, function()
		setMoreOpen(false)
		HUD.Rebirth()
	end)
	ctx.MenuButtons.Rebirth = rebirthBtn
	relayoutMore()

	-- red counter on MORE = sum of badges hidden inside it (e.g. claimable rewards); gold rim when Rebirth is affordable
	local moreBadge = moreBtn:FindFirstChild("Badge") :: Frame
	local moreBadgeText = moreBadge and moreBadge:FindFirstChild("Text") :: TextLabel?
	local lastMoreGold: boolean? = nil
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
		local gold = lastRebirthReady == true
		if gold ~= lastMoreGold then
			lastMoreGold = gold
			moreBtn:SetAttribute("IdleStrokeColor", if gold then ACCENT_GOLD else Color3.new(1, 1, 1))
			moreBtn:SetAttribute("IdleStrokeTrans", if gold then 0.35 else 0.88)
			if not moreOpen then
				local st = moreBtn:FindFirstChild("Stroke") :: UIStroke?
				if st then
					st.Color = if gold then ACCENT_GOLD else Color3.new(1, 1, 1)
					st.Transparency = if gold then 0.35 else 0.88
				end
			end
		end
	end
	HUD.RefreshMoreHints = refreshMoreHints

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or UserInputService:GetFocusedTextBox() then
			return
		end
		if input.KeyCode == Enum.KeyCode.M then
			HUD.ToggleMore()
		end
	end)

	------------------------------------------------------------------ CLAIM REWARD beacon (right-middle, only while a reward is claimable)
	-- Big, flashing, god-rays button outside MORE so a claimable daily / playtime reward can't be missed.
	-- Sits right-middle: right thumb zone on tablets, above the Lock/Car rail and the jump button.
	local CLAIM_SIZE = 104
	local claimHolder = Theme.new("Frame", {
		Name = "ClaimReward",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -18, 0.38, 0),
		Size = UDim2.fromOffset(CLAIM_SIZE, CLAIM_SIZE + 26),
		Visible = false,
		Parent = gui,
	})
	Theme.CustomScale(claimHolder, function(sc, vp)
		sc.Scale = math.min(Theme.HudBaseScale(), vp.Y * 0.3 / (CLAIM_SIZE + 26))
	end)

	-- god rays: 6 bars through the centre = 12 rays, fading out to the tips, spun every frame
	local rays = Theme.new("Frame", {
		Name = "Rays",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, CLAIM_SIZE / 2),
		Size = UDim2.fromOffset(CLAIM_SIZE * 2, CLAIM_SIZE * 2),
		ZIndex = 1,
		Parent = claimHolder,
	})
	for i = 0, 5 do
		local ray = Theme.new("Frame", {
			BackgroundColor3 = Color3.fromRGB(255, 226, 110),
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(1, 0, 0, math.floor(CLAIM_SIZE * 0.16)),
			Rotation = i * 30,
			ZIndex = 1,
			Parent = rays,
		})
		Theme.new("UIGradient", {
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.3, 0.55),
				NumberSequenceKeypoint.new(0.5, 0.15),
				NumberSequenceKeypoint.new(0.7, 0.55),
				NumberSequenceKeypoint.new(1, 1),
			}),
			Parent = ray,
		})
	end
	-- soft glow disc behind the button
	local glowDisc = Theme.new("Frame", {
		Name = "Glow",
		BackgroundColor3 = Color3.fromRGB(255, 214, 70),
		BackgroundTransparency = 0.55,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, CLAIM_SIZE / 2),
		Size = UDim2.fromOffset(CLAIM_SIZE * 1.15, CLAIM_SIZE * 1.15),
		ZIndex = 1,
		Parent = claimHolder,
	})
	Theme.Corner(glowDisc, CLAIM_SIZE)

	local claimBtn: TextButton = Theme.new("TextButton", {
		Name = "Button",
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = Color3.fromRGB(255, 196, 40),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, CLAIM_SIZE / 2),
		Size = UDim2.fromOffset(CLAIM_SIZE * 0.82, CLAIM_SIZE * 0.82),
		ZIndex = 3,
		Parent = claimHolder,
	})
	Theme.Corner(claimBtn, CLAIM_SIZE)
	Theme.Gradient(claimBtn, Color3.fromRGB(255, 236, 120), Color3.fromRGB(255, 150, 20), 90)
	local claimStroke = Theme.Stroke(claimBtn, Color3.new(1, 1, 1), 3, 0)
	claimStroke.Name = "Stroke"
	local claimPulse = Theme.new("UIScale", { Name = "PressScale", Parent = claimBtn })
	local giftIcon = Icons.Create(claimBtn, "Rewards", math.floor(CLAIM_SIZE * 0.5))
	giftIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	giftIcon.Position = UDim2.fromScale(0.5, 0.5)
	for _, ch in giftIcon:GetDescendants() do
		if ch:IsA("GuiObject") then
			ch.ZIndex += 3
		end
	end
	giftIcon.ZIndex = 4

	local claimCount = Theme.new("Frame", {
		Name = "Badge",
		BackgroundColor3 = Color3.fromRGB(255, 50, 80),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -8, 0, 8),
		Size = UDim2.fromOffset(28, 28),
		ZIndex = 7,
		Parent = claimBtn,
	})
	Theme.Corner(claimCount, 14)
	Theme.Stroke(claimCount, Color3.new(1, 1, 1), 2, 0)
	local claimCountText = Theme.Label({
		Text = "1",
		Font = Theme.FontBold,
		TextSize = 16,
		TextStrokeTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 8,
		Parent = claimCount,
	})

	local claimLabel = Theme.Label({
		Name = "Label",
		Text = "CLAIM!",
		Font = Theme.FontBold,
		TextSize = 20,
		TextColor3 = Color3.fromRGB(255, 240, 120),
		TextStrokeTransparency = 0,
		TextStrokeColor3 = Color3.fromRGB(60, 20, 0),
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, 0),
		Size = UDim2.new(1, 30, 0, 26),
		ZIndex = 6,
		Parent = claimHolder,
	})

	wirePressAndClick(claimBtn, function()
		setMoreOpen(false)
		ctx.OpenPanel("Rewards")
	end)

	local claimFlash = { Color3.new(1, 1, 1), Color3.fromRGB(255, 60, 120), Color3.fromRGB(80, 255, 160), Color3.fromRGB(80, 200, 255) }
	RunService.RenderStepped:Connect(function()
		if not claimHolder.Visible then
			return
		end
		local t = os.clock()
		rays.Rotation = (t * 40) % 360
		-- crazy pulse: fast heartbeat + wobble, rim and label flash through colours
		local beat = math.abs(math.sin(t * 6))
		claimPulse.Scale = 1 + beat * 0.14
		claimBtn.Rotation = math.sin(t * 9) * 7
		glowDisc.BackgroundTransparency = 0.35 + beat * 0.45
		glowDisc.Size = UDim2.fromOffset(CLAIM_SIZE * (1.05 + beat * 0.3), CLAIM_SIZE * (1.05 + beat * 0.3))
		local c = claimFlash[math.floor(t * 6) % #claimFlash + 1]
		claimStroke.Color = c
		claimLabel.TextColor3 = if math.floor(t * 4) % 2 == 0 then Color3.fromRGB(255, 240, 120) else Color3.new(1, 1, 1)
	end)

	local function refreshClaimBeacon()
		local rb = ctx.MenuButtons and ctx.MenuButtons.Rewards
		local badge = rb and rb:FindFirstChild("Badge") :: Frame?
		local n = 0
		if rb and rb.Visible and badge and badge.Visible then
			local tx = badge:FindFirstChild("Text") :: TextLabel?
			n = tonumber(tx and tx.Text) or 1
		end
		local panelOpen = ctx.Panels.Rewards and ctx.Panels.Rewards.IsOpen
		-- menu.Visible is false while a crate cutscene hides the HUD
		local show = n > 0 and not panelOpen and menu.Visible
		if show and not claimHolder.Visible then
			Theme.PlaySound("Ping", 0.5, 1.1)
		end
		claimHolder.Visible = show
		claimCount.Visible = n > 1
		claimCountText.Text = if n > 9 then "9+" else tostring(n)
	end
	HUD.RefreshClaimBeacon = refreshClaimBeacon

	------------------------------------------------------------------ right action rail (Lock + Car, big pills)
	-- Touch: sits right above Roblox's jump button (thumb zone), never on top of it.
	-- Keyboard/mouse: bottom-right corner as before.
	local RAIL_H = PILL_H * 2 + 6 + 24 + 6 -- 2 pills + room for the DEV chip
	local right = Theme.new("Frame", {
		Name = "RightButtons",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -14, 1, -14),
		Size = UDim2.fromOffset(PILL_W, RAIL_H),
		Parent = gui,
	})
	Theme.CustomScale(right, function(sc, vp)
		local s = Theme.HudBaseScale()
		if UserInputService.TouchEnabled then
			-- same geometry as Roblox's TouchJump: small screens 70px at Y-90, large 120px at Y-210
			local jumpTop = if math.min(vp.X, vp.Y) <= 500 then 90 else 210
			right.Position = UDim2.new(1, -16, 1, -(jumpTop + 12))
			s = math.min(s, math.max(0.5, (vp.Y - jumpTop - 12 - 64) / RAIL_H))
		else
			right.Position = UDim2.new(1, -14, 1, -14)
		end
		sc.Scale = s
	end)
	local rightList = Theme.List(right, 6, false, Enum.HorizontalAlignment.Right)
	rightList.VerticalAlignment = Enum.VerticalAlignment.Bottom

	local railIcon = if isTouchOnly() then 24 else 18
	local railText = if isTouchOnly() then 15 else 12
	local railTextX = railIcon + 22

	lockBtn = glassActionPill(right, "Lock", PILL_H, ACCENT_UNLOCKED, "L", 1, HUD.ToggleLock)
	lockIconClosed = Icons.Create(lockBtn, "Lock", railIcon)
	lockIconClosed.AnchorPoint = Vector2.new(0, 0.5)
	lockIconClosed.Position = UDim2.new(0, 14, 0.5, 0)
	lockIconClosed.ZIndex = 3
	lockIconClosed.Visible = false

	lockIconOpen = Icons.Create(lockBtn, "Unlock", railIcon)
	lockIconOpen.AnchorPoint = Vector2.new(0, 0.5)
	lockIconOpen.Position = UDim2.new(0, 14, 0.5, 0)
	lockIconOpen.ZIndex = 3

	lockSub = Theme.Label({
		Name = "Status",
		Text = "LOCK BASE",
		Font = Theme.FontBold,
		TextSize = railText,
		TextColor3 = TEXT_MAIN,
		TextStrokeTransparency = 0.85,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = false,
		TextScaled = true,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, railTextX, 0.5, 0),
		Size = UDim2.new(1, if isTouchOnly() then -(railTextX + 8) else -(railTextX + 20), 0, 24),
		ZIndex = 3,
		Parent = lockBtn,
	})
	Theme.new("UITextSizeConstraint", { MinTextSize = 8, MaxTextSize = railText, Parent = lockSub })

	local function setLockVisual(state: string, accent: Color3)
		if state == lastLockState then
			return
		end
		lastLockState = state
		lockBtn:SetAttribute("AccentColor", accent)
		lockBtn.BackgroundColor3 = GLASS_BG:Lerp(accent, 0.05)
		local st = lockBtn:FindFirstChild("Stroke") :: UIStroke?
		if st then
			st.Color = accent
		end
		local ab = lockBtn:FindFirstChild("AccentBar") :: Frame?
		if ab then
			ab.BackgroundColor3 = accent
		end
	end

	carBtn = glassActionPill(right, "Car", PILL_H, ACCENT_GARAGE, "F", 2, function()
		ctx.SpawnLastVehicle()
	end)
	local carIcon = Icons.Create(carBtn, "Car", railIcon)
	carIcon.AnchorPoint = Vector2.new(0, 0.5)
	carIcon.Position = UDim2.new(0, 14, 0.5, 0)
	carIcon.ZIndex = 3
	Theme.Label({
		Name = "Label",
		Text = "CAR",
		Font = Theme.FontBold,
		TextSize = railText,
		TextColor3 = TEXT_MAIN,
		TextStrokeTransparency = 0.85,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = false,
		Position = UDim2.fromOffset(railTextX, 0),
		Size = UDim2.new(1, if isTouchOnly() then -(railTextX + 8) else -(railTextX + 20), 1, 0),
		ZIndex = 3,
		Parent = carBtn,
	})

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
			if not xpBar.Visible then
				xpBar.Visible = true
				xpDivider.Visible = true
				xpTrack.Visible = true
				capsule.Size = UDim2.fromOffset(HUD.TOP_W, 44)
			end
			levelLabel.Text = "LV " .. s.Level
			titleLabel.Text = tostring(s.Title or "")
			titleLabel.TextColor3 = if typeof(s.TitleColor) == "Color3" then s.TitleColor else TEXT_MAIN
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
		local cap = rebirthBtn:FindFirstChild("Caption") :: TextLabel?
		if cap then
			cap.Text = Theme.Money(cost)
			cap.TextColor3 = if ready then ACCENT_GOLD else Color3.fromRGB(230, 236, 255)
		end
		if ready ~= lastRebirthReady then
			lastRebirthReady = ready
			local idleCol = if ready then ACCENT_GOLD else Color3.new(1, 1, 1)
			local idleTr = if ready then 0.35 else 0.88
			rebirthBtn:SetAttribute("IdleStrokeColor", idleCol)
			rebirthBtn:SetAttribute("IdleStrokeTrans", idleTr)
			local rst = rebirthBtn:FindFirstChild("Stroke") :: UIStroke?
			if rst then
				rst.Color = idleCol
				rst.Transparency = idleTr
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
			cashLabel.Text = Theme.Money(math.floor(displayedCash + 0.5))
		end
	end)

	-- timers (4x per second)
	task.spawn(function()
		while true do
			local s = snapshot()
			if s then
				local now = Theme.Now()
				updateLuckChip(now)
				-- server boost
				local boostLeft = (s.ServerBoostUntil or 0) - now
				if boostLeft > 0 then
					boostPill.Visible = true
					boostLabel.Text = "x2 CASH · " .. Theme.Time(boostLeft)
				else
					boostPill.Visible = false
				end
				-- next server event
				local evAt = workspace:GetAttribute("NextEventAt")
				local evName = workspace:GetAttribute("NextEventName")
				local evLeft = if type(evAt) == "number" then evAt - now else -1
				if evLeft > 0 and evLeft < 3600 and type(evName) == "string" and evName ~= "" and boostLeft <= 0 then
					eventPill.Visible = true
					eventLabel.Text = string.format("%s in %s", evName, Theme.Time(evLeft))
				else
					eventPill.Visible = false
				end
				-- shield
				local shieldLeft = (s.ShieldUntil or 0) - now
				if shieldLeft > 0 then
					shieldPill.Visible = true
					shieldLabel.Text = "SHIELD · " .. Theme.Time(shieldLeft)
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
						trunkLabel.Text = string.format("FULL %d/%d → BASE", carriedCount, carriedMax)
					else
						recolorPill(trunkPill, ACCENT_GARAGE)
						trunkLabel.TextColor3 = TEXT_MAIN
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
						unboxLabel.Text = tostring(readyCount) .. " READY AT BASE"
					else
						recolorPill(unboxPill, ACCENT_CRATES)
						local rem = if minRemaining < math.huge then minRemaining else 0
						local stashCount = if type(s.CrateStash) == "table" then #s.CrateStash else 0
						local txt = "CRATE · " .. Theme.Time(rem)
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
