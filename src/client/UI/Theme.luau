-- Theme: colors, fonts, instance helpers, buttons, panels, auto-scaling for mobile.
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Portrait = require(script.Parent:WaitForChild("Portrait"))

local Theme = {}

Theme.Font = Enum.Font.FredokaOne
Theme.FontBold = Enum.Font.GothamBlack
Theme.FontBody = Enum.Font.GothamBold
Theme.FontTitle = Enum.Font.LuckiestGuy -- cartoon caps, same as the HUD: panel titles, big buttons
Theme.Ink = Color3.fromRGB(22, 18, 38) -- outline of cartoon text

Theme.Colors = {
	Bg = Color3.fromRGB(34, 32, 92),
	BgLight = Color3.fromRGB(58, 66, 158),
	Card = Color3.fromRGB(50, 50, 128),
	CardLight = Color3.fromRGB(76, 84, 184),
	White = Color3.fromRGB(255, 255, 255),
	Text = Color3.fromRGB(255, 255, 255),
	SubText = Color3.fromRGB(206, 214, 255),
	Dark = Color3.fromRGB(15, 10, 28),
	Green = Color3.fromRGB(60, 220, 90),
	GreenDark = Color3.fromRGB(20, 140, 50),
	Cash = Color3.fromRGB(110, 255, 120),
	Yellow = Color3.fromRGB(255, 214, 40),
	Orange = Color3.fromRGB(255, 140, 30),
	Red = Color3.fromRGB(255, 60, 80),
	Pink = Color3.fromRGB(255, 70, 200),
	Purple = Color3.fromRGB(150, 80, 255),
	Blue = Color3.fromRGB(60, 160, 255),
	Cyan = Color3.fromRGB(40, 230, 255),
	Grey = Color3.fromRGB(124, 126, 164),
	Robux = Color3.fromRGB(0, 200, 110),
}

----------------------------------------------------------------------
-- Generic helpers
----------------------------------------------------------------------
function Theme.new(className: string, props: { [string]: any }?, children: { Instance }?): any
	local inst = Instance.new(className)
	local parent = nil
	if props then
		for k, v in props do
			if k == "Parent" then
				parent = v
			else
				(inst :: any)[k] = v
			end
		end
	end
	if children then
		for _, c in children do
			c.Parent = inst
		end
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

function Theme.Corner(parent: Instance, radius: number?): UICorner
	return Theme.new("UICorner", { CornerRadius = UDim.new(0, radius or 12), Parent = parent })
end

function Theme.Stroke(parent: Instance, color: Color3?, thickness: number?, transparency: number?): UIStroke
	return Theme.new("UIStroke", {
		Color = color or Theme.Colors.Dark,
		Thickness = thickness or 3,
		Transparency = transparency or 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		LineJoinMode = Enum.LineJoinMode.Round,
		Parent = parent,
	})
end

-- Roblox multiplies a gradient with BackgroundColor3, so the background goes white here: the two colours show as given.
-- To recolour later, change the gradient, not BackgroundColor3.
function Theme.Gradient(parent: Instance, c1: Color3, c2: Color3, rotation: number?): UIGradient
	if parent:IsA("GuiObject") then
		parent.BackgroundColor3 = Color3.new(1, 1, 1)
	end
	return Theme.new("UIGradient", {
		Color = ColorSequence.new(c1, c2),
		Rotation = rotation or 90,
		Parent = parent,
	})
end

-- Fat dark outline that follows the glyphs (cartoon text).
function Theme.Outline(label: Instance, thickness: number?): UIStroke
	return Theme.new("UIStroke", {
		Name = "Outline",
		Color = Theme.Ink,
		Thickness = thickness or 2,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
		LineJoinMode = Enum.LineJoinMode.Round,
		Parent = label,
	})
end

function Theme.Padding(parent: Instance, px: number)
	return Theme.new("UIPadding", {
		PaddingTop = UDim.new(0, px),
		PaddingBottom = UDim.new(0, px),
		PaddingLeft = UDim.new(0, px),
		PaddingRight = UDim.new(0, px),
		Parent = parent,
	})
end

function Theme.List(parent: Instance, padding: number?, horizontal: boolean?, align: Enum.HorizontalAlignment?): UIListLayout
	return Theme.new("UIListLayout", {
		Padding = UDim.new(0, padding or 8),
		FillDirection = if horizontal then Enum.FillDirection.Horizontal else Enum.FillDirection.Vertical,
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = align or Enum.HorizontalAlignment.Left,
		VerticalAlignment = Enum.VerticalAlignment.Top,
		Parent = parent,
	})
end

function Theme.Darken(c: Color3, f: number): Color3
	return Color3.new(c.R * (1 - f), c.G * (1 - f), c.B * (1 - f))
end

function Theme.Lighten(c: Color3, f: number): Color3
	return c:Lerp(Color3.new(1, 1, 1), f)
end

function Theme.Tween(inst: Instance, time: number, props: { [string]: any }, style: Enum.EasingStyle?, dir: Enum.EasingDirection?): Tween
	local t = TweenService:Create(inst, TweenInfo.new(time, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	t:Play()
	return t
end

function Theme.Label(props: { [string]: any }): TextLabel
	local defaults = {
		BackgroundTransparency = 1,
		Font = Theme.Font,
		TextColor3 = Theme.Colors.Text,
		TextScaled = false,
		TextSize = 20,
		TextStrokeTransparency = 0.55,
		TextStrokeColor3 = Theme.Colors.Dark,
		Size = UDim2.new(1, 0, 0, 24),
		TextWrapped = true,
	}
	for k, v in props do
		defaults[k] = v
	end
	return Theme.new("TextLabel", defaults)
end

----------------------------------------------------------------------
-- Formatting
----------------------------------------------------------------------
function Theme.Money(n: number?): string
	return "$" .. Config.FormatNumber(n or 0)
end

function Theme.Time(sec: number): string
	sec = math.max(0, math.floor(sec))
	local h = sec // 3600
	local m = (sec % 3600) // 60
	local s = sec % 60
	if h > 0 then
		return string.format("%d:%02d:%02d", h, m, s)
	end
	return string.format("%d:%02d", m, s)
end

function Theme.RarityColor(rarity: string?): Color3
	local r = rarity and Config.Rarities[rarity]
	if r then
		if r.Name == "Secret" then
			return Color3.fromRGB(255, 255, 255)
		end
		return r.Color
	end
	return Theme.Colors.Grey
end

-- Background color for rarity cards (Secret is black -> use dark purple w/ white text)
function Theme.RarityBg(rarity: string?): Color3
	local r = rarity and Config.Rarities[rarity]
	if r then
		if r.Name == "Secret" then
			return Color3.fromRGB(25, 10, 35)
		end
		return r.Color
	end
	return Theme.Colors.Grey
end

function Theme.RarityOrder(rarity: string?): number
	local r = rarity and Config.Rarities[rarity]
	return r and r.Order or 0
end

function Theme.Mutation(name: string?): any
	for _, m in Config.Mutations do
		if m.Name == (name or "Normal") then
			return m
		end
	end
	return Config.Mutations[1]
end

function Theme.RecordIncome(record: any): number
	local inf = record and Config.Influencers[record.Id]
	if not inf then
		return 0
	end
	return inf.Income * (Theme.Mutation(record.Mutation).Mult or 1) * Config.StarMult(record.Copies)
end

function Theme.Now(): number
	return workspace:GetServerTimeNow()
end

----------------------------------------------------------------------
-- Auto scaling (mobile friendly)
----------------------------------------------------------------------
local scaled: { { scale: UIScale, w: number?, h: number?, mult: number, hud: boolean?, fn: ((UIScale, Vector2) -> ())? } } = {}

local function viewport(): Vector2
	local cam = workspace.CurrentCamera
	return cam and cam.ViewportSize or Vector2.new(1280, 760)
end

-- Touch-only device (phone/tablet without keyboard): hide key hints, skip hover effects.
function Theme.IsTouch(): boolean
	return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

-- Short screen (phone in landscape, small window): panels switch to a fill-the-screen layout.
function Theme.IsCompact(): boolean
	return viewport().Y < 600
end

-- " (L)" on keyboard devices, "" on touch: keybind hints in labels.
function Theme.KeyHint(key: string): string
	return if Theme.IsTouch() then "" else " (" .. key .. ")"
end

function Theme.BaseScale(): number
	local vp = viewport()
	return math.clamp(math.min(vp.X / 1280, vp.Y / 760), 0.68, 1.3)
end

function Theme.HudBaseScale(): number
	local vp = viewport()
	if Theme.IsTouch() then
		-- tablets/phones: bigger thumb targets (iPad 1024x768 -> ~0.93 instead of 0.75)
		return math.clamp(math.min(vp.X / 1100, vp.Y / 740), 0.72, 1.15)
	end
	return math.clamp(math.min(vp.X / 1366, vp.Y / 800), 0.72, 1.0)
end

-- Bottom centre, from the edge up: Roblox's own weapon hotbar (always 70 px, drawn over our GUI and it takes the
-- taps), then the LOCK / CAR / BASE row (UI/HUD), then status pills. Nothing of ours may sit below Theme.HOTBAR.
Theme.HOTBAR = 70
Theme.ACTION_H = 98
function Theme.ActionScale(): number
	local vp = viewport()
	return math.min(Theme.HudBaseScale(), vp.Y * (if vp.Y < 600 then 0.155 else 0.2) / Theme.ACTION_H)
end
-- px between the bottom of the screen and the top of the LOCK / CAR / BASE row
function Theme.ActionTop(): number
	return math.ceil(Theme.HOTBAR + 4 + Theme.ACTION_H * Theme.ActionScale())
end
-- px taken right above it by a status pill: aura farming (AuraFarm.client) or a disguise (UI/Disguise)
function Theme.PillHeight(): number
	local me = game:GetService("Players").LocalPlayer
	return if me:GetAttribute("DisguiseHud") then 42 elseif me:GetAttribute("AuraFarming") then 30 else 0
end
-- Touch: distance from the bottom right corner to the bottom right corner of the thumb buttons left of Roblox's
-- jump button (70 px on small screens, 120 px on large ones), and their scale. FIRE/ALT and the car buttons sit there.
function Theme.ThumbPad(): (number, number, number)
	local vp = viewport()
	if math.min(vp.X, vp.Y) <= 500 then
		return 110, 20, 0.85
	end
	return 190, 90, 1.1
end
Theme.THUMB_H = 176

local function applyScale(entry)
	if entry.fn then
		entry.fn(entry.scale, viewport())
		return
	end
	local vp = viewport()
	local s = (if entry.hud then Theme.HudBaseScale() else Theme.BaseScale()) * entry.mult
	if entry.w then
		s = math.min(s, vp.X * 0.96 / entry.w)
	end
	if entry.h then
		s = math.min(s, vp.Y * 0.9 / entry.h)
	end
	entry.scale.Scale = s
end

-- Like AutoScale, but fn(scale, viewport) decides everything (used by panels).
function Theme.CustomScale(obj: GuiObject, fn: (UIScale, Vector2) -> ()): UIScale
	local sc = Theme.new("UIScale", { Parent = obj })
	local entry = { scale = sc, mult = 1, fn = fn }
	table.insert(scaled, entry)
	applyScale(entry)
	return sc
end

-- Adds a UIScale to obj that follows viewport size. w/h = base size that must fit on screen.
function Theme.AutoScale(obj: GuiObject, w: number?, h: number?, mult: number?): UIScale
	local sc = Theme.new("UIScale", { Parent = obj })
	local entry = { scale = sc, w = w, h = h, mult = mult or 1, fn = nil }
	table.insert(scaled, entry)
	applyScale(entry)
	return sc
end

-- Adds a reactive UIScale for persistent HUD elements (capped at 1.0x so big monitors stay sleek).
function Theme.HudScale(obj: GuiObject, w: number?, h: number?): UIScale
	local sc = Theme.new("UIScale", { Parent = obj })
	local entry = { scale = sc, w = w, h = h, mult = 1, hud = true, fn = nil }
	table.insert(scaled, entry)
	applyScale(entry)
	return sc
end

function Theme.RefreshScales()
	for _, e in scaled do
		if e.scale.Parent then
			applyScale(e)
		end
	end
end

local function hookCamera()
	local cam = workspace.CurrentCamera
	if cam then
		cam:GetPropertyChangedSignal("ViewportSize"):Connect(Theme.RefreshScales)
	end
	Theme.RefreshScales()
end
workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(hookCamera)
hookCamera()

----------------------------------------------------------------------
-- Sounds: thin wrapper over Shared.Sounds (owner: sound thread). Keys below are
-- Theme's old names -> Sounds.Library keys; any Library key also works directly.
----------------------------------------------------------------------
local SoundsLib = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Sounds"))
Theme.Sounds = {
	Click = "Click",
	Tick = "Tick",
	Ping = "Notify",
	Win = "WinEpic",
	Swoosh = "Whoosh",
	Hit = "Hit",
	Alarm = "AlarmBeep",
	Error = "Error",
}

local SoundService = game:GetService("SoundService")

-- SoundService.SFX / SoundService.Music groups (Settings mutes them). Created if missing.
function Theme.SoundGroup(name: string): SoundGroup
	local g = SoundService:FindFirstChild(name)
	if g and g:IsA("SoundGroup") then
		return g
	end
	local ng = Instance.new("SoundGroup")
	ng.Name = name
	ng.Parent = SoundService
	return ng
end

function Theme.PlaySound(key: string, volume: number?, pitch: number?)
	SoundsLib.Play(Theme.Sounds[key] or key, { Volume = volume, Pitch = pitch })
end

----------------------------------------------------------------------
-- Buttons with hover / press tweens
----------------------------------------------------------------------
export type ButtonProps = {
	Text: string?,
	Color: Color3?,
	TextColor: Color3?,
	Size: UDim2?,
	Position: UDim2?,
	AnchorPoint: Vector2?,
	TextSize: number?,
	Font: Enum.Font?,
	Parent: Instance?,
	Radius: number?,
	StrokeThickness: number?,
	LayoutOrder: number?,
	Callback: (() -> ())?,
	Name: string?,
	ZIndex: number?,
}

function Theme.Button(p: ButtonProps): TextButton
	local color = p.Color or Theme.Colors.Green
	local btn: TextButton = Theme.new("TextButton", {
		Name = p.Name or "Button",
		AutoButtonColor = false,
		BackgroundColor3 = color,
		Size = p.Size or UDim2.fromOffset(140, 48),
		Position = p.Position or UDim2.new(),
		AnchorPoint = p.AnchorPoint or Vector2.new(),
		Text = p.Text or "",
		Font = p.Font or Theme.FontTitle,
		TextSize = p.TextSize or 22,
		TextColor3 = p.TextColor or Theme.Colors.White,
		TextStrokeTransparency = 1,
		TextWrapped = true,
		LayoutOrder = p.LayoutOrder or 0,
		ZIndex = p.ZIndex or 1,
	})
	Theme.Corner(btn, p.Radius or 12)
	local stroke = Theme.Stroke(btn, Theme.Darken(color, 0.55), p.StrokeThickness or 3)
	stroke.Name = "Stroke"
	Theme.Outline(btn, if (p.TextSize or 22) >= 20 then 2 else 1.5)
	if btn.Font == Theme.FontTitle then -- this font sits high in its line
		Theme.new("UIPadding", { PaddingTop = UDim.new(0, math.ceil((p.TextSize or 22) * 0.1)), Parent = btn })
	end
	local grad = Theme.new("UIGradient", {
		Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(200, 200, 200)),
		Rotation = 90,
		Parent = btn,
	})
	grad.Name = "Shine"
	local sc = Theme.new("UIScale", { Name = "PressScale", Parent = btn })

	btn.MouseEnter:Connect(function()
		if btn:GetAttribute("Disabled") or UserInputService.TouchEnabled and not UserInputService.MouseEnabled then
			return
		end
		Theme.Tween(sc, 0.12, { Scale = 1.06 }, Enum.EasingStyle.Back)
	end)
	btn.MouseLeave:Connect(function()
		Theme.Tween(sc, 0.12, { Scale = 1 })
	end)
	btn.MouseButton1Down:Connect(function()
		Theme.Tween(sc, 0.08, { Scale = 0.92 })
	end)
	btn.MouseButton1Up:Connect(function()
		Theme.Tween(sc, 0.15, { Scale = 1 }, Enum.EasingStyle.Back)
	end)
	if p.Callback then
		local cb = p.Callback
		btn.Activated:Connect(function()
			if btn:GetAttribute("Disabled") then
				Theme.PlaySound("Error", 0.3)
				return
			end
			Theme.PlaySound("Click", 0.4)
			cb()
		end)
	end
	if p.Parent then
		btn.Parent = p.Parent
	end
	return btn
end

-- Recolor a Theme.Button
function Theme.SetButtonColor(btn: TextButton, color: Color3)
	btn.BackgroundColor3 = color
	local st = btn:FindFirstChild("Stroke") :: UIStroke?
	if st then
		st.Color = Theme.Darken(color, 0.55)
	end
end

function Theme.SetButtonEnabled(btn: TextButton, enabled: boolean)
	btn:SetAttribute("Disabled", not enabled)
	btn.BackgroundTransparency = if enabled then 0 else 0.35
	btn.TextTransparency = if enabled then 0 else 0.3
	local outline = btn:FindFirstChild("Outline") :: UIStroke?
	if outline then
		outline.Transparency = if enabled then 0 else 0.5
	end
end

----------------------------------------------------------------------
-- Influencer avatar: portrait of the 3D model on a plate in the colour of its rarity; a mutation colours the rim
----------------------------------------------------------------------
function Theme.Avatar(parent: Instance, influencerId: string, size: UDim2?, mutation: string?): Frame
	local inf = Config.Influencers[influencerId]
	local holder: Frame = Theme.new("Frame", {
		Name = "Avatar",
		BackgroundTransparency = 1,
		Size = size or UDim2.fromOffset(60, 70),
		Parent = parent,
	})
	Theme.new("UIAspectRatioConstraint", { AspectRatio = 6 / 7, Parent = holder })
	local plate: Frame = Theme.new("Frame", {
		Name = "Plate",
		Size = UDim2.fromScale(1, 1),
		Parent = holder,
	})
	local round = UDim.new(0.16, 0)
	Theme.new("UICorner", { CornerRadius = round, Parent = plate })
	local color = if inf then Theme.RarityBg(inf.Rarity) else Theme.Colors.Grey
	if inf and inf.Rarity == "Secret" then -- its colour is black, dark hair would vanish on it
		Theme.Gradient(plate, Color3.fromRGB(228, 222, 255), Color3.fromRGB(62, 38, 98), 90)
	else
		Theme.Gradient(plate, color:Lerp(Color3.new(1, 1, 1), 0.35), Theme.Darken(color, 0.7), 90)
	end
	local mut = Theme.Mutation(mutation)
	Theme.Stroke(plate, if mut and mut.Color then mut.Color else Theme.Colors.Dark, if mut and mut.Color then 3 else 2)
	if inf then
		Theme.new("UICorner", { CornerRadius = round, Parent = Portrait.Create(plate, influencerId) })
	end
	return holder
end

-- Someone the player does not have yet: a black shape on a dull plate.
function Theme.AvatarSilhouette(avatar: Frame)
	local plate = avatar:FindFirstChild("Plate") :: Frame
	local fill = plate:FindFirstChildOfClass("UIGradient") :: UIGradient
	fill.Color = ColorSequence.new(Color3.fromRGB(104, 104, 150), Color3.fromRGB(58, 56, 96))
	local portrait = plate:FindFirstChild("Portrait")
	if portrait then
		(portrait :: ImageLabel).ImageColor3 = Color3.fromRGB(12, 9, 22)
	end
end

----------------------------------------------------------------------
-- Reward tile: every crate gets a tile in its own colour (a Gold Crate must not look like a Cardboard one)
----------------------------------------------------------------------
-- reward = { Kind = "Crate"|"Cash", CrateId? , Text? }. The crate is found by id or, failing that, by its name in Text.
local crateByName: { [string]: any } = {}
for _, crate in Config.CrateList do
	crateByName[crate.Name] = crate
end

function Theme.RewardCrate(reward: any): any
	if type(reward) ~= "table" or reward.Kind ~= "Crate" then
		return nil
	end
	return (reward.CrateId and Config.Crates[reward.CrateId]) or crateByName[tostring(reward.Text or "")]
end

-- Paints (or repaints) the tile; returns it. Icon = emoji label, swapped for the pack icon by IconSwap.
function Theme.RewardTile(parent: Instance, size: number): Frame
	local tile: Frame = Theme.new("Frame", {
		Name = "RewardTile",
		Size = UDim2.fromOffset(size, size),
		Parent = parent,
	})
	Theme.Corner(tile, math.floor(size * 0.26))
	Theme.Stroke(tile, Theme.Ink, 2.5).Name = "Stroke"
	Theme.Gradient(tile, Theme.Colors.CardLight, Theme.Colors.Card, 90).Name = "Fill"
	Theme.new("Frame", { -- glossy top
		Name = "Gloss",
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.75,
		BorderSizePixel = 0,
		Position = UDim2.fromScale(0.1, 0.07),
		Size = UDim2.fromScale(0.8, 0.26),
		Parent = tile,
	}, { Theme.new("UICorner", { CornerRadius = UDim.new(0.5, 0) }) })
	Theme.Label({
		Name = "Icon",
		Text = "🎁",
		TextSize = math.floor(size * 0.66),
		TextStrokeTransparency = 1,
		TextWrapped = false,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 2,
		Parent = tile,
	})
	return tile
end

function Theme.SetRewardTile(tile: Frame, reward: any, faded: boolean?)
	local kind = type(reward) == "table" and reward.Kind or nil
	local crate = Theme.RewardCrate(reward)
	local color = if crate then crate.Color elseif kind == "Cash" then Theme.Colors.Green else Theme.Colors.Purple
	local fill = tile:FindFirstChild("Fill") :: UIGradient
	fill.Color = ColorSequence.new(Theme.Lighten(color, 0.45), Theme.Darken(color, 0.15))
	local icon = tile:FindFirstChild("Icon") :: TextLabel
	icon.Text = if kind == "Crate" then "📦" elseif kind == "Cash" then "💵" else "🎁"
	icon.TextTransparency = if faded then 0.55 else 0
	tile.BackgroundTransparency = if faded then 0.55 else 0
end

----------------------------------------------------------------------
-- Panels (modal windows)
----------------------------------------------------------------------
-- One dark sheet behind whichever panel is open: the HUD steps back, and a tap next to the panel closes it.
local backdrop: TextButton? = nil
local openPanel: any = nil

local function setBackdrop(gui: Instance, panel: any, open: boolean)
	if not backdrop or not backdrop.Parent then
		backdrop = Theme.new("TextButton", {
			Name = "PanelBackdrop",
			AutoButtonColor = false,
			Text = "",
			BackgroundColor3 = Color3.fromRGB(12, 10, 40),
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			Visible = false,
			ZIndex = 19,
			Parent = gui,
		})
		local b = backdrop :: TextButton
		b.Activated:Connect(function()
			if openPanel then
				openPanel:Close()
			end
		end)
	end
	local b = backdrop :: TextButton
	if open then
		openPanel = panel
		Players.LocalPlayer:SetAttribute("WindowOpen", true) -- pills of other ScreenGuis hide (AuraFarm.client)
		b.Visible = true
		Theme.Tween(b, 0.2, { BackgroundTransparency = 0.3 })
	elseif openPanel == panel then
		openPanel = nil
		Players.LocalPlayer:SetAttribute("WindowOpen", nil)
		Theme.Tween(b, 0.15, { BackgroundTransparency = 1 }).Completed:Connect(function()
			if not openPanel then
				b.Visible = false
			end
		end)
	end
end

export type Panel = {
	Holder: Frame,
	Frame: Frame,
	Content: Frame,
	Title: TextLabel,
	IsOpen: boolean,
	Open: (self: Panel) -> (),
	Close: (self: Panel) -> (),
	OnOpen: { (() -> ()) },
	CashLabel: TextLabel?,
	SetHeight: (self: Panel, height: number) -> (),
}

function Theme.Panel(gui: Instance, opts: { Title: string, Color: Color3?, Width: number?, Height: number?, ShowCash: boolean?, NoBackdrop: boolean? }): Panel
	local w = opts.Width or 860
	local h = opts.Height or 580
	local accent = opts.Color or Theme.Colors.Purple

	local holder: Frame = Theme.new("Frame", {
		Name = opts.Title .. "Panel",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.52),
		Size = UDim2.fromOffset(w, h),
		Visible = false,
		ZIndex = 20,
		Parent = gui,
	})
	-- Desktop: fixed design size scaled to fit. Compact (phone landscape): the panel is
	-- resized in design units so it fills the screen at a readable scale (text stays ~12px+),
	-- and stays clear of the Roblox top-bar buttons on the left/right.
	local function fit(sc: UIScale, vp: Vector2)
		if vp.Y < 600 then
			local s = math.clamp(vp.Y / 520, 0.68, 1)
			local maxW = math.max(vp.X - 220, vp.X * 0.7)
			holder.Size = UDim2.fromOffset(math.min(w, maxW / s), math.min(h, vp.Y * 0.95 / s))
			holder.Position = UDim2.fromScale(0.5, 0.5)
			sc.Scale = s
		else
			holder.Size = UDim2.fromOffset(w, h)
			holder.Position = UDim2.fromScale(0.5, 0.52)
			-- tablets: fill the screen (small text is the main complaint there), desktop keeps the calmer size
			local want = if Theme.IsTouch() then 1.3 else Theme.BaseScale()
			sc.Scale = math.min(want, vp.X * 0.94 / w, vp.Y * 0.9 / (h + 20))
		end
	end
	local scale = Theme.CustomScale(holder, fit)
	local function resize()
		fit(scale, viewport())
	end

	local frame: Frame = Theme.new("Frame", {
		Name = "Window",
		BackgroundColor3 = Theme.Colors.Bg,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		Parent = holder,
	})
	Theme.Corner(frame, 22)
	Theme.Stroke(frame, Color3.new(1, 1, 1), 4)
	Theme.Gradient(frame, Theme.Colors.BgLight, Theme.Colors.Bg, 90)
	local pop = Theme.new("UIScale", { Name = "Pop", Parent = frame })

	-- header
	local header = Theme.new("Frame", {
		Name = "Header",
		BackgroundColor3 = accent,
		Size = UDim2.new(1, 0, 0, 64),
		Parent = frame,
	})
	Theme.Corner(header, 22)
	Theme.Gradient(header, Theme.Lighten(accent, 0.25), Theme.Darken(accent, 0.1), 90)
	-- square off the bottom of the header
	local fill = Theme.new("Frame", {
		BackgroundColor3 = accent,
		BorderSizePixel = 0,
		Position = UDim2.new(0, 0, 1, -22),
		Size = UDim2.new(1, 0, 0, 22),
		Parent = header,
	})
	-- continues the header's own gradient (its last 22 of 64 px)
	Theme.Gradient(fill, Theme.Lighten(accent, 0.25):Lerp(Theme.Darken(accent, 0.1), 42 / 64), Theme.Darken(accent, 0.1), 90)

	local title = Theme.Label({
		Text = opts.Title,
		Font = Theme.FontTitle,
		TextSize = 38,
		TextStrokeTransparency = 1,
		TextWrapped = false,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(24, 2),
		Size = UDim2.new(1, if opts.ShowCash then -290 else -100, 1, 0),
		ZIndex = 2,
		Parent = header,
	})
	Theme.Outline(title, 2.5)

	-- wallet in the header: the HUD's cash is behind the dark sheet while you shop (HUD fills it in)
	local cashLabel: TextLabel? = nil
	if opts.ShowCash then
		local chip = Theme.new("Frame", {
			Name = "Wallet",
			BackgroundColor3 = Theme.Ink,
			BackgroundTransparency = 0.45,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -74, 0.5, 0),
			Size = UDim2.fromOffset(184, 44),
			ZIndex = 2,
			Parent = header,
		})
		Theme.Corner(chip, 22)
		cashLabel = Theme.Label({
			Name = "Cash",
			Text = "💵 $0",
			Font = Theme.FontTitle,
			TextSize = 26,
			TextColor3 = Theme.Colors.Cash,
			TextStrokeTransparency = 1,
			TextWrapped = false,
			Position = UDim2.fromOffset(8, 1),
			Size = UDim2.new(1, -16, 1, 0),
			ZIndex = 3,
			Parent = chip,
		})
		Theme.Outline(cashLabel :: TextLabel, 2)
	end

	local panel: Panel
	local close = Theme.Button({
		Text = "X",
		Color = Theme.Colors.Red,
		Size = UDim2.fromOffset(52, 52),
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -10, 0.5, 0),
		Font = Theme.Font,
		TextSize = 32,
		Radius = 14,
		ZIndex = 3,
		Parent = header,
		Callback = function()
			panel:Close()
		end,
	})
	close.Name = "Close"

	local content: Frame = Theme.new("Frame", {
		Name = "Content",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(16, 76),
		Size = UDim2.new(1, -32, 1, -90),
		Parent = frame,
	})

	panel = {
		Holder = holder,
		Frame = frame,
		Content = content,
		Title = title,
		IsOpen = false,
		OnOpen = {},
		CashLabel = cashLabel,
	} :: any

	-- for a window as tall as what is in it (content + 90); small screens still cap it
	function panel.SetHeight(_: Panel, height: number)
		if height ~= h then
			h = height
			resize()
		end
	end

	function panel.Open(self: Panel)
		if self.IsOpen then
			return
		end
		self.IsOpen = true
		holder.Visible = true
		if not opts.NoBackdrop then
			setBackdrop(gui, self, true)
		end
		pop.Scale = 0.7
		Theme.Tween(pop, 0.28, { Scale = 1 }, Enum.EasingStyle.Back)
		Theme.PlaySound("Swoosh", 0.3, 1.3)
		for _, fn in self.OnOpen do
			task.spawn(fn)
		end
	end

	function panel.Close(self: Panel)
		if not self.IsOpen then
			return
		end
		self.IsOpen = false
		if not opts.NoBackdrop then
			setBackdrop(gui, self, false)
		end
		local t = Theme.Tween(pop, 0.15, { Scale = 0.75 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		t.Completed:Connect(function()
			if not self.IsOpen then
				holder.Visible = false
			end
		end)
	end

	return panel
end

-- Scrolling grid/list helper
function Theme.Scroller(parent: Instance, props: { [string]: any }?): ScrollingFrame
	local sf: ScrollingFrame = Theme.new("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 10,
		ScrollBarImageColor3 = Theme.Colors.Yellow,
		Parent = parent,
	})
	if props then
		for k, v in props do
			(sf :: any)[k] = v
		end
	end
	Theme.new("UIPadding", {
		PaddingTop = UDim.new(0, 6),
		PaddingBottom = UDim.new(0, 10),
		PaddingLeft = UDim.new(0, 6),
		PaddingRight = UDim.new(0, 16),
		Parent = sf,
	})
	return sf
end

return Theme
