-- HUD: Obsidian Glass minimal HUD (top capsule + integrated XP hairline, active status chips, floating left dock, right action rail).
local RunService = game:GetService("RunService")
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

-- Left dock tile: dark translucent card, colored halo icon, subtle bottom accent line, clean caption & optional key hint.
local function glassMenuTile(parent: Instance, iconName: string, label: string, key: string?, accent: Color3, order: number, cb: () -> ()): TextButton
	local b: TextButton = Theme.new("TextButton", {
		Name = label,
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = TILE_BG,
		BackgroundTransparency = 0.18,
		Size = UDim2.fromOffset(55, 54),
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
		Position = UDim2.new(0.5, 0, 0, 5),
		Size = UDim2.fromOffset(30, 26),
		ZIndex = 2,
		Parent = b,
	})
	Theme.Corner(halo, 8)
	local icon = Icons.Create(halo, iconName, 20)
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
		TextSize = 10,
		TextColor3 = Color3.fromRGB(230, 236, 255),
		TextStrokeTransparency = 0.85,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.new(0, 2, 1, -18),
		Size = UDim2.new(1, -4, 0, 13),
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
		Size = UDim2.fromOffset(128, height),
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
		Size = UDim2.new(1, -72, 1, 0),
		Parent = pendingSeg,
	})
	Theme.new("UITextSizeConstraint", { MinTextSize = 10, MaxTextSize = 15, Parent = pendingLabel })

	collectBtn = Theme.new("TextButton", {
		Name = "Collect",
		AutoButtonColor = false,
		Text = "COLLECT",
		Font = Theme.FontBold,
		TextSize = 10,
		TextColor3 = Color3.fromRGB(139, 148, 180),
		TextStrokeTransparency = 1,
		BackgroundColor3 = Color3.fromRGB(32, 37, 56),
		BackgroundTransparency = 0.25,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(64, 26),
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

	------------------------------------------------------------------ left floating dock (middle-left; clear of chat, Showroom & thumbstick)
	local left = Theme.new("Frame", {
		Name = "Menu",
		BackgroundColor3 = DOCK_BG,
		BackgroundTransparency = 0.28,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 12, 0.54, 0),
		Size = UDim2.fromOffset(130, 368),
		Parent = gui,
	})
	Theme.Corner(left, 16)
	Theme.Stroke(left, Color3.new(1, 1, 1), 1, 0.86)
	Theme.Padding(left, 7)
	Theme.HudScale(left, nil, 420)

	local grid = Theme.new("UIGridLayout", {
		CellSize = UDim2.fromOffset(55, 54),
		CellPadding = UDim2.fromOffset(6, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirectionMaxCells = 2,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Top,
		Parent = left,
	})
	local _ = grid

	glassMenuTile(left, "Build", "Build", "B", ACCENT_GOLD, 0, function()
		ctx.TogglePanel("Build")
	end)
	glassMenuTile(left, "Crates", "Crates", "C", ACCENT_CRATES, 1, function()
		ctx.TogglePanel("Crates")
	end)
	glassMenuTile(left, "Inventory", "Inventory", "I", ACCENT_INV, 2, function()
		ctx.TogglePanel("Inventory")
	end)
	glassMenuTile(left, "Garage", "Garage", "G", ACCENT_GARAGE, 3, function()
		ctx.TogglePanel("Garage")
	end)
	glassMenuTile(left, "Weapons", "Weapons", nil, ACCENT_WEAPONS, 4, function()
		ctx.TogglePanel("Weapons")
	end)
	glassMenuTile(left, "Store", "Store", nil, ACCENT_STORE, 5, function()
		ctx.TogglePanel("Store")
	end)
	rebirthBtn = glassMenuTile(left, "Rebirth", "Rebirth", nil, ACCENT_REBIRTH, 6, HUD.Rebirth)
	ctx.MenuButtons = {
		Rewards = glassMenuTile(left, "Rewards", "Rewards", nil, ACCENT_REWARDS, 7, function()
			ctx.TogglePanel("Rewards")
		end),
		Index = glassMenuTile(left, "Index", "Index", nil, ACCENT_INDEX, 8, function()
			ctx.TogglePanel("Index")
		end),
		Achievements = glassMenuTile(left, "Achievements", "Trophies", nil, ACCENT_GOLD, 9, function()
			ctx.TogglePanel("Achievements")
		end),
		Trade = glassMenuTile(left, "Trade", "Trade", nil, ACCENT_GARAGE, 10, function()
			ctx.TogglePanel("Trade")
		end),
	}

	------------------------------------------------------------------ right action rail (bottom-right cluster)
	local right = Theme.new("Frame", {
		Name = "RightButtons",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -12, 1, -12),
		Size = UDim2.fromOffset(128, 152),
		Parent = gui,
	})
	Theme.HudScale(right, nil, 175)
	local rightList = Theme.List(right, 6, false, Enum.HorizontalAlignment.Right)
	rightList.VerticalAlignment = Enum.VerticalAlignment.Bottom

	lockBtn = glassActionPill(right, "Lock", 36, ACCENT_UNLOCKED, "L", 1, HUD.ToggleLock)
	lockIconClosed = Icons.Create(lockBtn, "Lock", 18)
	lockIconClosed.AnchorPoint = Vector2.new(0, 0.5)
	lockIconClosed.Position = UDim2.new(0, 14, 0.5, 0)
	lockIconClosed.ZIndex = 3
	lockIconClosed.Visible = false

	lockIconOpen = Icons.Create(lockBtn, "Unlock", 18)
	lockIconOpen.AnchorPoint = Vector2.new(0, 0.5)
	lockIconOpen.Position = UDim2.new(0, 14, 0.5, 0)
	lockIconOpen.ZIndex = 3

	lockSub = Theme.Label({
		Name = "Status",
		Text = "LOCK BASE",
		Font = Theme.FontBold,
		TextSize = 11,
		TextColor3 = TEXT_MAIN,
		TextStrokeTransparency = 0.85,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = false,
		TextScaled = true,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 36, 0.5, 0),
		Size = UDim2.new(1, if isTouchOnly() then -44 else -56, 0, 22),
		ZIndex = 3,
		Parent = lockBtn,
	})
	Theme.new("UITextSizeConstraint", { MinTextSize = 8, MaxTextSize = 11, Parent = lockSub })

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

	carBtn = glassActionPill(right, "Car", 34, ACCENT_GARAGE, "F", 2, function()
		ctx.SpawnLastVehicle()
	end)
	local carIcon = Icons.Create(carBtn, "Car", 18)
	carIcon.AnchorPoint = Vector2.new(0, 0.5)
	carIcon.Position = UDim2.new(0, 14, 0.5, 0)
	carIcon.ZIndex = 3
	Theme.Label({
		Name = "Label",
		Text = "CAR",
		Font = Theme.FontBold,
		TextSize = 11,
		TextColor3 = TEXT_MAIN,
		TextStrokeTransparency = 0.85,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = false,
		Position = UDim2.fromOffset(36, 0),
		Size = UDim2.new(1, if isTouchOnly() then -44 else -56, 1, 0),
		ZIndex = 3,
		Parent = carBtn,
	})

	local settingsBtn = glassActionPill(right, "Settings", 30, ACCENT_INDEX, nil, 3, function()
		ctx.TogglePanel("Settings")
	end)
	local settingsIcon = Icons.Create(settingsBtn, "Settings", 16)
	settingsIcon.AnchorPoint = Vector2.new(0, 0.5)
	settingsIcon.Position = UDim2.new(0, 14, 0.5, 0)
	settingsIcon.ZIndex = 3
	Theme.Label({
		Name = "Label",
		Text = "SETTINGS",
		Font = Theme.FontBody,
		TextSize = 10,
		TextColor3 = Color3.fromRGB(215, 222, 245),
		TextStrokeTransparency = 0.85,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = false,
		Position = UDim2.fromOffset(35, 0),
		Size = UDim2.new(1, -42, 1, 0),
		ZIndex = 3,
		Parent = settingsBtn,
	})

	------------------------------------------------------------------ updates
	local function applySnapshot(s: any)
		targetCash = s.Cash or 0
		if lastCash and targetCash > lastCash then
			local delta = targetCash - lastCash
			if delta >= 1 then
				ctx.Effects.FloatText("+" .. Theme.Money(delta), Theme.Colors.Cash, UDim2.new(0.5, 0, 0, 96))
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
				ctx.Effects.FloatText("⭐ LEVEL " .. s.Level .. "!", Theme.Colors.Yellow, UDim2.new(0.5, 0, 0, 118))
				ctx.Effects.Confetti(30, { Theme.Colors.Yellow, Theme.Colors.Cyan, Theme.Colors.Purple })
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
