-- Theme: colors, fonts, instance helpers, buttons, panels, auto-scaling for mobile.
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local InfluencerLooks = require(ReplicatedStorage.Shared:WaitForChild("Models"):WaitForChild("InfluencerLooks"))

local Theme = {}

Theme.Font = Enum.Font.FredokaOne
Theme.FontBold = Enum.Font.GothamBlack
Theme.FontBody = Enum.Font.GothamBold

Theme.Colors = {
	Bg = Color3.fromRGB(28, 22, 48),
	BgLight = Color3.fromRGB(48, 38, 82),
	Card = Color3.fromRGB(60, 48, 104),
	CardLight = Color3.fromRGB(82, 66, 140),
	White = Color3.fromRGB(255, 255, 255),
	Text = Color3.fromRGB(255, 255, 255),
	SubText = Color3.fromRGB(200, 190, 235),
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
	Grey = Color3.fromRGB(120, 115, 140),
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

function Theme.Gradient(parent: Instance, c1: Color3, c2: Color3, rotation: number?): UIGradient
	return Theme.new("UIGradient", {
		Color = ColorSequence.new(c1, c2),
		Rotation = rotation or 90,
		Parent = parent,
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
		Font = p.Font or Theme.Font,
		TextSize = p.TextSize or 22,
		TextColor3 = p.TextColor or Theme.Colors.White,
		TextStrokeTransparency = 0.4,
		TextStrokeColor3 = Theme.Colors.Dark,
		TextWrapped = true,
		LayoutOrder = p.LayoutOrder or 0,
		ZIndex = p.ZIndex or 1,
	})
	Theme.Corner(btn, p.Radius or 12)
	local stroke = Theme.Stroke(btn, Theme.Darken(color, 0.55), p.StrokeThickness or 3)
	stroke.Name = "Stroke"
	local grad = Theme.new("UIGradient", {
		Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(190, 190, 190)),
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
end

----------------------------------------------------------------------
-- Mini blocky avatar made of frames (no images)
----------------------------------------------------------------------
local HatEmoji = {
	Cap = "🧢",
	Crown = "👑",
	Headset = "🎧",
	Halo = "😇",
	Horns = "😈",
	Beanie = "🧶",
	TopHat = "🎩",
	Cowboy = "🤠",
}

function Theme.Avatar(parent: Instance, influencerId: string, size: UDim2?, mutation: string?): Frame
	local inf = Config.Influencers[influencerId]
	local holder: Frame = Theme.new("Frame", {
		Name = "Avatar",
		BackgroundTransparency = 1,
		Size = size or UDim2.fromOffset(60, 70),
		Parent = parent,
	})
	Theme.new("UIAspectRatioConstraint", { AspectRatio = 6 / 7, Parent = holder })
	local look = InfluencerLooks.List[influencerId] or {}
	if look.emoji then -- animals and objects from the Brainrot Crate: a badge instead of a human face
		local badge = Theme.new("Frame", {
			BackgroundColor3 = Color3.fromHex(look.color),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.9, 0.78),
			Parent = holder,
		})
		Theme.Corner(badge, 10)
		local m = Theme.Mutation(mutation)
		Theme.Stroke(badge, if m and m.Color then m.Color else Theme.Colors.Dark, if m and m.Color then 3 else 2)
		Theme.Label({
			Text = look.emoji,
			TextScaled = true,
			TextStrokeTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.8, 0.8),
			Parent = badge,
		})
		return holder
	end
	local hat = look.hat or (inf and inf.Hat)
	local shirt = if look.color then Color3.fromHex(look.color) elseif inf then inf.Color else Theme.Colors.Grey
	local skin = if look[2] then Color3.fromHex(look[2]) else Color3.fromRGB(255, 205, 160)
	-- torso
	local torso = Theme.new("Frame", {
		BackgroundColor3 = shirt,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.fromScale(0.62, 0.42),
		Parent = holder,
	})
	Theme.Corner(torso, 6)
	Theme.Stroke(torso, Theme.Colors.Dark, 2)
	-- head
	local head = Theme.new("Frame", {
		BackgroundColor3 = skin,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 0.6),
		Size = UDim2.fromScale(0.5, 0.43),
		Parent = holder,
	})
	Theme.Corner(head, 6)
	Theme.Stroke(head, Theme.Colors.Dark, 2)
	if look[3] and look.hairStyle ~= "bald" and not look.mask then
		local hair = Theme.new("Frame", {
			Name = "Hair",
			BackgroundColor3 = Color3.fromHex(look[3]),
			Position = UDim2.fromScale(0, 0),
			Size = UDim2.fromScale(1, 0.26),
			Parent = head,
		})
		Theme.Corner(hair, 6)
	end
	-- eyes
	for i, x in { 0.3, 0.7 } do
		local eye = Theme.new("Frame", {
			Name = "Eye" .. i,
			BackgroundColor3 = Theme.Colors.Dark,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(x, 0.42),
			Size = UDim2.fromScale(0.14, 0.2),
			Parent = head,
		})
		Theme.Corner(eye, 3)
	end
	local mouth = Theme.new("Frame", {
		BackgroundColor3 = Theme.Colors.Dark,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.74),
		Size = UDim2.fromScale(0.4, 0.08),
		BorderSizePixel = 0,
		Parent = head,
	})
	Theme.Corner(mouth, 2)
	-- hat
	if hat and HatEmoji[hat] then
		Theme.Label({
			Text = HatEmoji[hat],
			TextScaled = true,
			TextStrokeTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 0.3),
			Size = UDim2.fromScale(0.6, 0.32),
			Parent = holder,
		})
	end
	-- mutation glow
	local mut = Theme.Mutation(mutation)
	if mut and mut.Color then
		Theme.Stroke(torso, mut.Color, 3)
		local glow = head:FindFirstChildOfClass("UIStroke")
		if glow then
			glow.Color = mut.Color
			glow.Thickness = 3
		end
	end
	return holder
end

----------------------------------------------------------------------
-- Panels (modal windows)
----------------------------------------------------------------------
export type Panel = {
	Holder: Frame,
	Frame: Frame,
	Content: Frame,
	Title: TextLabel,
	IsOpen: boolean,
	Open: (self: Panel) -> (),
	Close: (self: Panel) -> (),
	OnOpen: { (() -> ()) },
}

function Theme.Panel(gui: Instance, opts: { Title: string, Color: Color3?, Width: number?, Height: number? }): Panel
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
	Theme.CustomScale(holder, function(sc, vp)
		if vp.Y < 600 then
			local s = math.clamp(vp.Y / 520, 0.68, 1)
			local maxW = math.max(vp.X - 220, vp.X * 0.7)
			holder.Size = UDim2.fromOffset(math.min(w, maxW / s), math.min(h, vp.Y * 0.95 / s))
			holder.Position = UDim2.fromScale(0.5, 0.5)
			sc.Scale = s
		else
			holder.Size = UDim2.fromOffset(w, h)
			holder.Position = UDim2.fromScale(0.5, 0.52)
			sc.Scale = math.min(Theme.BaseScale(), vp.X * 0.96 / w, vp.Y * 0.9 / (h + 40))
		end
	end)

	local frame: Frame = Theme.new("Frame", {
		Name = "Window",
		BackgroundColor3 = Theme.Colors.Bg,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		Parent = holder,
	})
	Theme.Corner(frame, 22)
	Theme.Stroke(frame, Theme.Colors.Dark, 5)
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
	Theme.Gradient(header, Theme.Lighten(accent, 0.25), Theme.Darken(accent, 0.15), 90)
	-- square off the bottom of the header
	local fill = Theme.new("Frame", {
		BackgroundColor3 = accent,
		BorderSizePixel = 0,
		Position = UDim2.new(0, 0, 1, -22),
		Size = UDim2.new(1, 0, 0, 22),
		Parent = header,
	})
	Theme.Gradient(fill, Theme.Darken(accent, 0.1), Theme.Darken(accent, 0.15), 90)

	local title = Theme.Label({
		Text = opts.Title,
		TextSize = 38,
		TextStrokeTransparency = 0,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(24, 0),
		Size = UDim2.new(1, -120, 1, 0),
		ZIndex = 2,
		Parent = header,
	})

	local panel: Panel
	local close = Theme.Button({
		Text = "X",
		Color = Theme.Colors.Red,
		Size = UDim2.fromOffset(52, 52),
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -10, 0.5, 0),
		TextSize = 30,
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
	} :: any

	function panel.Open(self: Panel)
		if self.IsOpen then
			return
		end
		self.IsOpen = true
		holder.Visible = true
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
