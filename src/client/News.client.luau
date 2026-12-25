--!nonstrict
-- VIRALO NEWS on the hub screens (parts tagged "NewsScreen", IslandDecor/NewsBoards). The server writes the
-- headlines into workspace attributes (Services/NewsService); this only draws them on the front faces.
-- Nothing on the HUD. Far screens are not animated, so phones pay for it only next to the Crate Market.
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local TAG = "NewsScreen"
local VIEW_DIST = 420 -- studs
local SPEED = 11 -- the strip runs this many studs per second
local FRAME = 1 / 30
local FONT = Enum.Font.FredokaOne

local DARK = Color3.fromRGB(14, 18, 38)
local BAR = Color3.fromRGB(30, 36, 70)
local RED = Color3.fromRGB(255, 59, 92)
local WHITE = Color3.new(1, 1, 1)
local YELLOW = Color3.fromRGB(255, 210, 63)

local TAG_COLORS = {
	["SECRET SCOOP"] = Color3.fromRGB(200, 60, 255),
	["BREAKING"] = RED,
	["BIG BANG"] = Color3.fromRGB(240, 110, 30),
	["CRIME DESK"] = Color3.fromRGB(50, 110, 240),
	["ROYAL NEWS"] = Color3.fromRGB(205, 140, 10),
}
local OTHER = Color3.fromRGB(20, 150, 130)

local tvs, strips = {}, {}

local function new(class, parent, props)
	local o = Instance.new(class)
	for k, v in props do
		o[k] = v
	end
	o.Parent = parent
	return o
end

local function label(parent, props)
	local t = new("TextLabel", parent, { BackgroundTransparency = 1, BorderSizePixel = 0, Font = FONT, TextColor3 = WHITE, TextScaled = true })
	for k, v in props do
		t[k] = v
	end
	return t
end

local function surface(part, pps)
	return new("SurfaceGui", part, {
		Name = "News",
		Face = Enum.NormalId.Front,
		SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud,
		PixelsPerStud = pps,
		LightInfluence = 0,
		MaxDistance = VIEW_DIST,
		ClipsDescendants = true,
	})
end

local function news(name)
	local v = Workspace:GetAttribute(name)
	return if type(v) == "string" then v else ""
end

local function drawTV(tv, animate)
	local tag = news("NewsTag")
	if tag == "" then
		return
	end
	tv.Tag.Text = tag
	tv.Tag.BackgroundColor3 = TAG_COLORS[tag] or OTHER
	tv.Text.Text = news("NewsText")
	if animate then
		tv.Slide.Position = UDim2.fromScale(1, 0)
		TweenService:Create(tv.Slide, TweenInfo.new(0.5, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Position = UDim2.fromScale(0, 0) }):Play()
	end
end

local function buildTV(part)
	local sg = surface(part, 20)
	local bg = new("Frame", sg, { Size = UDim2.fromScale(1, 1), BackgroundColor3 = DARK, BorderSizePixel = 0 })
	local top = new("Frame", bg, { Size = UDim2.fromScale(1, 0.2), BackgroundColor3 = BAR, BorderSizePixel = 0 })
	label(top, { Position = UDim2.fromScale(0.03, 0.12), Size = UDim2.fromScale(0.68, 0.76), Text = "VIRALO NEWS", TextColor3 = YELLOW, TextXAlignment = Enum.TextXAlignment.Left })
	local live = label(top, { Position = UDim2.fromScale(0.77, 0.2), Size = UDim2.fromScale(0.2, 0.6), Text = "LIVE", BackgroundTransparency = 0, BackgroundColor3 = RED })
	new("UICorner", live, { CornerRadius = UDim.new(0.25, 0) })
	local body = new("Frame", bg, { Position = UDim2.fromScale(0, 0.2), Size = UDim2.fromScale(1, 0.8), BackgroundTransparency = 1, ClipsDescendants = true })
	local slide = new("Frame", body, { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 })
	local tag = label(slide, { Position = UDim2.fromScale(0.03, 0.07), Size = UDim2.fromScale(0.5, 0.17), Text = "ON AIR", BackgroundTransparency = 0, BackgroundColor3 = OTHER })
	new("UICorner", tag, { CornerRadius = UDim.new(0.2, 0) })
	new("UIPadding", tag, { PaddingTop = UDim.new(0.1, 0), PaddingBottom = UDim.new(0.1, 0) })
	local text = label(slide, {
		Position = UDim2.fromScale(0.03, 0.29),
		Size = UDim2.fromScale(0.94, 0.65),
		Text = "Stay tuned!",
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	new("UITextSizeConstraint", text, { MaxTextSize = 52 })
	local tv = { Slide = slide, Tag = tag, Text = text }
	drawTV(tv, false)
	return tv
end

local function buildStrip(part)
	local sg = surface(part, 14)
	local bg = new("Frame", sg, { Size = UDim2.fromScale(1, 1), BackgroundColor3 = DARK, BorderSizePixel = 0, ClipsDescendants = true })
	local h = part.Size.Y * 14
	local text = label(bg, {
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.new(0, 0, 1, 0),
		TextScaled = false,
		TextSize = math.floor(h * 0.74),
		TextWrapped = false,
		TextColor3 = YELLOW,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "",
	})
	local badge = label(bg, { Size = UDim2.fromScale(0.13, 1), Text = "VIRALO NEWS", BackgroundTransparency = 0, BackgroundColor3 = RED, ZIndex = 3 })
	new("UIPadding", badge, { PaddingLeft = UDim.new(0.06, 0), PaddingRight = UDim.new(0.06, 0), PaddingTop = UDim.new(0.12, 0), PaddingBottom = UDim.new(0.12, 0) })
	return { Text = text, Width = part.Size.X * 14, X = nil }
end

local function add(part)
	if not part:IsDescendantOf(Workspace) or not part:IsA("BasePart") or tvs[part] or strips[part] then
		return
	end
	local old = part:FindFirstChild("News") -- streamed out and back in
	if old then
		old:Destroy()
	end
	if part:GetAttribute("Mode") == "Ticker" then
		strips[part] = buildStrip(part)
	else
		tvs[part] = buildTV(part)
	end
end

CollectionService:GetInstanceAddedSignal(TAG):Connect(add)
CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(part)
	tvs[part], strips[part] = nil, nil
end)
for _, part in CollectionService:GetTagged(TAG) do
	add(part)
end

Workspace:GetAttributeChangedSignal("NewsSeq"):Connect(function()
	for _, tv in tvs do
		drawTV(tv, true)
	end
end)

local acc = 0
RunService.Heartbeat:Connect(function(dt)
	acc += dt
	if acc < FRAME then
		return
	end
	local step = math.min(acc, 0.2)
	acc = 0
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	for part, s in strips do
		if (part.Position - cam.CFrame.Position).Magnitude > VIEW_DIST then
			continue
		end
		-- a new text starts only after the old one has left the strip, so nothing jumps while being read
		if not s.X or s.Text.Text == "" or s.X < -s.Text.AbsoluteSize.X then
			s.X = s.Width
			s.Text.Text = news("NewsTicker")
		end
		s.X -= SPEED * 14 * step
		s.Text.Position = UDim2.fromOffset(math.floor(s.X), 0)
	end
end)
