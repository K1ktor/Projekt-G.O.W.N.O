-- Custom Cyber Vector Icons + Nano Banana Asset Hook.
-- Paste uploaded rbxassetid:// numeric IDs from concept-art/icons/ into Icons.AssetIds below anytime.
-- When an ID > 0, Icons.Create renders an ImageLabel with that asset; otherwise it builds a multi-layer Cyber vector icon.
local Theme = require(script.Parent.Theme)

local Icons = {}

-- Paste uploaded rbxassetid:// numeric IDs from concept-art/icons/ here anytime (0 = use built-in Cyber vector icon).
Icons.AssetIds = {
	Crates = 0,
	Inventory = 0,
	Garage = 0,
	Weapons = 0,
	Store = 0,
	Rebirth = 0,
	Rewards = 0,
	Index = 0,
	Achievements = 0,
	Trade = 0,
	Lock = 0,
	Cash = 0,
	Unlock = 0,
	Car = 0,
	Settings = 0,
	Dev = 0,
}

local DARK = Color3.fromRGB(16, 12, 32)
local WHITE = Color3.new(1, 1, 1)

local function sw(size: number, frac: number?, minPx: number?): number
	return math.max(minPx or 1, math.floor(size * (frac or 0.065) + 0.5))
end

local function box(parent: Instance, sx: number, sy: number, px: number, py: number, color: Color3, z: number?, rot: number?): Frame
	return Theme.new("Frame", {
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(px, py),
		Size = UDim2.fromScale(sx, sy),
		Rotation = rot or 0,
		ZIndex = z or 1,
		Parent = parent,
	})
end

local function round(inst: Instance, scale: number)
	Theme.new("UICorner", { CornerRadius = UDim.new(scale, 0), Parent = inst })
end

local function outline(inst: Instance, color: Color3, thickness: number, transparency: number?)
	Theme.new("UIStroke", {
		Color = color,
		Thickness = thickness,
		Transparency = transparency or 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		LineJoinMode = Enum.LineJoinMode.Round,
		Parent = inst,
	})
end

local builders: { [string]: (Frame, number, Color3?) -> () } = {}

function builders.Crates(root: Frame, size: number, tint: Color3?)
	local accent = tint or Color3.fromRGB(56, 245, 255)
	local s = sw(size, 0.06, 1)

	-- Lower body (dark cyber alloy + isometric split shading)
	local body = box(root, 0.78, 0.50, 0.5, 0.67, Color3.fromRGB(30, 24, 62), 1)
	round(body, 0.14)
	outline(body, DARK, s)
	Theme.Gradient(body, Color3.fromRGB(48, 38, 94), Color3.fromRGB(20, 16, 44), 90)

	local leftShade = box(root, 0.36, 0.44, 0.32, 0.67, Color3.fromRGB(58, 46, 112), 2)
	leftShade.BackgroundTransparency = 0.25
	round(leftShade, 0.12)

	-- Vertical cyber ribs
	for _, x in { 0.25, 0.75 } do
		local rib = box(root, 0.08, 0.30, x, 0.70, accent, 3)
		rib.BackgroundTransparency = 0.3
		round(rib, 0.3)
	end

	-- Angled upper lid
	local lid = box(root, 0.84, 0.24, 0.5, 0.27, Color3.fromRGB(76, 60, 140), 2)
	round(lid, 0.18)
	outline(lid, DARK, s)
	Theme.Gradient(lid, Color3.fromRGB(110, 92, 185), Color3.fromRGB(46, 36, 92), 90)

	local lidShine = box(root, 0.64, 0.055, 0.5, 0.20, WHITE, 3)
	lidShine.BackgroundTransparency = 0.45
	round(lidShine, 0.5)

	-- Glowing neon lid seam
	local seam = box(root, 0.86, 0.10, 0.5, 0.41, accent, 4)
	round(seam, 0.35)
	outline(seam, DARK, math.max(1, s - 0.5))
	local seamCore = box(root, 0.74, 0.04, 0.5, 0.41, WHITE, 5)
	round(seamCore, 0.5)

	-- Center cyber latch
	local latch = box(root, 0.22, 0.22, 0.5, 0.45, DARK, 6)
	round(latch, 0.24)
	outline(latch, accent, math.max(1, s))
	local latchDot = box(root, 0.10, 0.10, 0.5, 0.45, WHITE, 7)
	round(latchDot, 0.4)
end

function builders.Inventory(root: Frame, size: number, tint: Color3?)
	local accent = tint or Color3.fromRGB(75, 245, 255)
	local s = sw(size, 0.06, 1)

	-- Peeking creator deck card behind top-right
	local card = box(root, 0.34, 0.42, 0.72, 0.28, Color3.fromRGB(255, 215, 65), 1, 14)
	round(card, 0.16)
	outline(card, DARK, s)
	local cardStripe = box(root, 0.20, 0.07, 0.72, 0.22, WHITE, 2, 14)
	round(cardStripe, 0.4)

	-- Top carry handle
	local handle = box(root, 0.32, 0.18, 0.44, 0.17, WHITE, 2)
	handle.BackgroundTransparency = 1
	round(handle, 0.5)
	outline(handle, WHITE, math.max(1.5, sw(size, 0.08)))

	-- Main pack body
	local body = box(root, 0.68, 0.66, 0.44, 0.56, Color3.fromRGB(28, 23, 58), 3)
	round(body, 0.24)
	outline(body, DARK, s)
	Theme.Gradient(body, Color3.fromRGB(48, 39, 98), Color3.fromRGB(22, 18, 46), 90)

	-- Top flap
	local flap = box(root, 0.72, 0.33, 0.44, 0.38, Color3.fromRGB(70, 58, 138), 4)
	round(flap, 0.24)
	outline(flap, DARK, s)
	Theme.Gradient(flap, Color3.fromRGB(100, 86, 180), Color3.fromRGB(52, 42, 108), 90)

	-- Dual cyber straps + buckles
	for _, x in { 0.30, 0.58 } do
		local strap = box(root, 0.09, 0.26, x, 0.47, accent, 5)
		round(strap, 0.3)
		local buckle = box(root, 0.12, 0.08, x, 0.52, WHITE, 6)
		round(buckle, 0.3)
		outline(buckle, DARK, 1)
	end

	-- Front pocket + glowing zip bar
	local pocket = box(root, 0.46, 0.23, 0.44, 0.73, DARK, 5)
	round(pocket, 0.25)
	outline(pocket, Color3.fromRGB(80, 70, 140), 1)
	local zip = box(root, 0.34, 0.045, 0.44, 0.68, accent, 6)
	round(zip, 0.5)
end

local function buildFrontCar(root: Frame, size: number, tint: Color3?, bold: boolean?)
	local accent = tint or Color3.fromRGB(60, 245, 255)
	local s = sw(size, if bold then 0.068 else 0.06, 1)

	-- Tires
	for _, x in { 0.17, 0.83 } do
		local tire = box(root, 0.18, 0.22, x, 0.78, DARK, 1)
		round(tire, 0.26)
		local rim = box(root, 0.08, 0.08, x, 0.80, Color3.fromRGB(115, 130, 175), 2)
		round(rim, 0.5)
	end

	-- Side mirrors
	box(root, 0.14, 0.085, 0.10, 0.46, Color3.fromRGB(40, 48, 92), 2, -16)
	box(root, 0.14, 0.085, 0.90, 0.46, Color3.fromRGB(40, 48, 92), 2, 16)

	-- Cabin & roof line
	local cabin = box(root, 0.58, 0.30, 0.5, 0.35, Color3.fromRGB(18, 24, 52), 2)
	round(cabin, 0.34)
	outline(cabin, WHITE, s)

	local visor = box(root, 0.42, 0.11, 0.5, 0.33, accent, 3)
	visor.BackgroundTransparency = 0.18
	round(visor, 0.4)

	-- Wide hypercar hood & bumper body
	local hood = box(root, 0.88, 0.34, 0.5, 0.58, Color3.fromRGB(38, 46, 94), 4)
	round(hood, 0.24)
	outline(hood, WHITE, s)
	Theme.Gradient(hood, Color3.fromRGB(66, 80, 152), Color3.fromRGB(22, 26, 56), 90)

	-- Glowing cyan headlights
	local hl = box(root, 0.22, 0.095, 0.21, 0.56, accent, 5, 12)
	round(hl, 0.45)
	local hlCore = box(root, 0.13, 0.045, 0.21, 0.56, WHITE, 6, 12)
	round(hlCore, 0.5)

	local hr = box(root, 0.22, 0.095, 0.79, 0.56, accent, 5, -12)
	round(hr, 0.45)
	local hrCore = box(root, 0.13, 0.045, 0.79, 0.56, WHITE, 6, -12)
	round(hrCore, 0.5)

	-- Cyber grille & splitter lip
	local grille = box(root, 0.34, 0.13, 0.5, 0.65, DARK, 5)
	round(grille, 0.25)
	local lip = box(root, 0.56, 0.05, 0.5, 0.74, accent, 6)
	round(lip, 0.5)
end

function builders.Garage(root: Frame, size: number, tint: Color3?)
	buildFrontCar(root, size, tint, false)
end

function builders.Car(root: Frame, size: number, tint: Color3?)
	buildFrontCar(root, size, tint, true)
end

function builders.Weapons(root: Frame, size: number, tint: Color3?)
	local accent = tint or Color3.fromRGB(255, 80, 225)
	local s = sw(size, 0.055, 1)

	-- Blade (bottom-left to top-right, rotated +45)
	local swordWrap = box(root, 1, 1, 0.5, 0.5, WHITE, 2, 45)
	swordWrap.BackgroundTransparency = 1
	local blade = box(swordWrap, 0.15, 0.62, 0.5, 0.38, WHITE, 2)
	round(blade, 0.35)
	outline(blade, DARK, s)
	Theme.Gradient(blade, WHITE, Color3.fromRGB(185, 215, 255), 0)
	local bladeNeon = box(swordWrap, 0.045, 0.48, 0.5, 0.37, accent, 3)
	round(bladeNeon, 0.5)
	local guard = box(swordWrap, 0.34, 0.085, 0.5, 0.68, Color3.fromRGB(255, 215, 70), 4)
	round(guard, 0.35)
	outline(guard, DARK, 1)
	local hilt = box(swordWrap, 0.10, 0.18, 0.5, 0.80, DARK, 3)
	round(hilt, 0.3)

	-- Cyber Hammer (bottom-right to top-left, rotated -45)
	local hammerWrap = box(root, 1, 1, 0.5, 0.5, WHITE, 5, -45)
	hammerWrap.BackgroundTransparency = 1
	local shaft = box(hammerWrap, 0.11, 0.72, 0.5, 0.56, Color3.fromRGB(58, 52, 98), 5)
	round(shaft, 0.3)
	outline(shaft, DARK, s)
	local head = box(hammerWrap, 0.44, 0.22, 0.5, 0.22, Color3.fromRGB(34, 28, 70), 6)
	round(head, 0.2)
	outline(head, DARK, s)
	for _, hx in { 0.31, 0.69 } do
		local cap = box(hammerWrap, 0.08, 0.19, hx, 0.22, accent, 7)
		round(cap, 0.25)
	end
	local headCore = box(hammerWrap, 0.24, 0.06, 0.5, 0.22, WHITE, 7)
	round(headCore, 0.5)

	-- Center spark emblem
	local spark = box(root, 0.15, 0.15, 0.5, 0.51, WHITE, 8, 45)
	round(spark, 0.2)
	outline(spark, accent, 1)
end

function builders.Store(root: Frame, size: number, tint: Color3?)
	local accent = tint or Color3.fromRGB(85, 255, 225)
	local s = sw(size, 0.06, 1)

	-- Faceted outer diamond
	local outer = box(root, 0.66, 0.66, 0.5, 0.51, accent, 1, 45)
	round(outer, 0.12)
	outline(outer, DARK, s)
	Theme.Gradient(outer, WHITE, accent, 45)

	-- Inner facet diamond
	local mid = box(root, 0.44, 0.44, 0.5, 0.51, WHITE:Lerp(accent, 0.35), 2, 45)
	round(mid, 0.10)
	outline(mid, WHITE, 1, 0.25)

	-- Top-left shine facet
	local glint = box(root, 0.20, 0.20, 0.43, 0.44, WHITE, 3, 45)
	glint.BackgroundTransparency = 0.12
	round(glint, 0.12)

	-- Corner sparkle cross
	local sx = box(root, 0.18, 0.05, 0.80, 0.22, WHITE, 4)
	round(sx, 0.5)
	local sy = box(root, 0.05, 0.18, 0.80, 0.22, WHITE, 4)
	round(sy, 0.5)
end

function builders.Rebirth(root: Frame, size: number, tint: Color3?)
	local accent = tint or Color3.fromRGB(80, 250, 255)
	local s = sw(size, 0.09, 2)

	-- Dark backing ring + bright dual-arc ring via UIGradient transparency
	local ringBg = box(root, 0.76, 0.76, 0.5, 0.5, WHITE, 1)
	ringBg.BackgroundTransparency = 1
	round(ringBg, 0.5)
	outline(ringBg, DARK, s + 2, 0.25)

	local ring = box(root, 0.76, 0.76, 0.5, 0.5, WHITE, 2)
	ring.BackgroundTransparency = 1
	round(ring, 0.5)
	local ringStroke = Theme.new("UIStroke", {
		Color = WHITE,
		Thickness = s,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = ring,
	})
	Theme.new("UIGradient", {
		Rotation = 45,
		Color = ColorSequence.new(WHITE, accent),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.36, 0),
			NumberSequenceKeypoint.new(0.45, 0.92),
			NumberSequenceKeypoint.new(0.55, 0.92),
			NumberSequenceKeypoint.new(0.64, 0),
			NumberSequenceKeypoint.new(1, 0),
		}),
		Parent = ringStroke,
	})

	-- Two crisp clockwise chevron arrowheads (top-right and bottom-left)
	local a1 = box(root, 0.20, 0.075, 0.79, 0.28, WHITE, 4, 25)
	round(a1, 0.4)
	local a2 = box(root, 0.075, 0.20, 0.84, 0.24, WHITE, 4, 25)
	round(a2, 0.4)

	local b1 = box(root, 0.20, 0.075, 0.21, 0.72, accent, 4, 25)
	round(b1, 0.4)
	local b2 = box(root, 0.075, 0.20, 0.16, 0.76, accent, 4, 25)
	round(b2, 0.4)

	-- Bright 4-point center star
	local starColor = Color3.fromRGB(255, 236, 95)
	local h = box(root, 0.40, 0.11, 0.5, 0.5, starColor, 5)
	round(h, 0.5)
	local v = box(root, 0.11, 0.40, 0.5, 0.5, starColor, 5)
	round(v, 0.5)
	local core = box(root, 0.18, 0.18, 0.5, 0.5, WHITE, 6, 45)
	round(core, 0.25)
	outline(core, DARK, 1)
end

function builders.Rewards(root: Frame, size: number, tint: Color3?)
	local ribbon = tint or Color3.fromRGB(255, 48, 150)
	local s = sw(size, 0.06, 1)

	-- Bow loops
	local bowL = box(root, 0.25, 0.16, 0.37, 0.25, ribbon, 2, -26)
	round(bowL, 0.5)
	outline(bowL, DARK, s)
	local bowR = box(root, 0.25, 0.16, 0.63, 0.25, ribbon, 2, 26)
	round(bowR, 0.5)
	outline(bowR, DARK, s)

	-- Golden gift box body
	local body = box(root, 0.68, 0.46, 0.5, 0.68, Color3.fromRGB(255, 210, 45), 1)
	round(body, 0.14)
	outline(body, DARK, s)
	Theme.Gradient(body, Color3.fromRGB(255, 235, 110), Color3.fromRGB(240, 155, 15), 90)

	-- Lid
	local lid = box(root, 0.78, 0.19, 0.5, 0.42, Color3.fromRGB(255, 238, 120), 3)
	round(lid, 0.16)
	outline(lid, DARK, s)

	-- Vertical & horizontal ribbon
	local vRib = box(root, 0.16, 0.52, 0.5, 0.64, ribbon, 4)
	round(vRib, 0.1)
	outline(vRib, DARK, 1)

	local hRib = box(root, 0.74, 0.085, 0.5, 0.42, ribbon, 5)
	round(hRib, 0.2)

	-- Bow center knot
	local knot = box(root, 0.15, 0.15, 0.5, 0.29, WHITE:Lerp(ribbon, 0.5), 6)
	round(knot, 0.5)
	outline(knot, DARK, 1)
end

function builders.Achievements(root: Frame, size: number, tint: Color3?)
	local gold = tint or Color3.fromRGB(255, 214, 70)
	local s = sw(size, 0.06, 1)
	-- cup
	local cup = box(root, 0.56, 0.42, 0.5, 0.34, gold, 2)
	round(cup, 0.35)
	outline(cup, DARK, s)
	-- handles
	for _, x in { 0.2, 0.8 } do
		local h = box(root, 0.18, 0.2, x, 0.32, gold, 1)
		round(h, 0.5)
		outline(h, DARK, s)
	end
	-- stem + base
	local stem = box(root, 0.14, 0.2, 0.5, 0.64, gold:Lerp(DARK, 0.2), 1)
	outline(stem, DARK, s)
	local base = box(root, 0.5, 0.14, 0.5, 0.8, gold:Lerp(DARK, 0.15), 2)
	round(base, 0.3)
	outline(base, DARK, s)
	-- shine
	local shine = box(root, 0.08, 0.2, 0.38, 0.3, WHITE, 3)
	shine.BackgroundTransparency = 0.35
	round(shine, 0.5)
end

function builders.Build(root: Frame, size: number, tint: Color3?)
	local gold = tint or Color3.fromRGB(255, 176, 60)
	local s = sw(size, 0.06, 1)
	-- hammer: wooden handle + metal head, tilted
	local handle = box(root, 0.16, 0.66, 0.46, 0.56, Color3.fromRGB(170, 112, 60), 1, 35)
	round(handle, 0.4)
	outline(handle, DARK, s)
	local head = box(root, 0.56, 0.24, 0.62, 0.3, gold, 2, 35)
	round(head, 0.25)
	outline(head, DARK, s)
	local shine = box(root, 0.3, 0.06, 0.6, 0.25, WHITE, 3, 35)
	shine.BackgroundTransparency = 0.4
end

function builders.Trade(root: Frame, size: number, tint: Color3?)
	local accent = tint or Color3.fromRGB(56, 232, 255)
	local s = sw(size, 0.06, 1)
	-- two cards swapping
	local back = box(root, 0.44, 0.56, 0.36, 0.42, accent:Lerp(DARK, 0.35), 1, -12)
	round(back, 0.2)
	outline(back, DARK, s)
	local front = box(root, 0.44, 0.56, 0.64, 0.58, accent, 2, 12)
	round(front, 0.2)
	outline(front, DARK, s)
	Theme.new("TextLabel", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.9, 0.9),
		Text = "⇄",
		TextScaled = true,
		Font = Enum.Font.GothamBlack,
		TextColor3 = WHITE,
		TextStrokeTransparency = 0,
		TextStrokeColor3 = DARK,
		ZIndex = 3,
		Parent = root,
	})
end

function builders.Index(root: Frame, size: number, tint: Color3?)
	local accent = tint or Color3.fromRGB(70, 245, 255)
	local s = sw(size, 0.06, 1)

	-- White page stack behind cover
	local pages = box(root, 0.66, 0.76, 0.54, 0.52, Color3.fromRGB(228, 236, 255), 1)
	round(pages, 0.14)
	outline(pages, DARK, s)

	-- Cyber collector front cover
	local cover = box(root, 0.64, 0.74, 0.48, 0.48, Color3.fromRGB(46, 28, 104), 2)
	round(cover, 0.14)
	outline(cover, WHITE, s)
	Theme.Gradient(cover, Color3.fromRGB(76, 46, 160), Color3.fromRGB(32, 20, 74), 90)

	-- Glowing book spine
	local spine = box(root, 0.14, 0.74, 0.23, 0.48, accent, 3)
	round(spine, 0.12)
	outline(spine, DARK, 1)

	-- Center badge circle
	local badge = box(root, 0.38, 0.38, 0.54, 0.48, DARK, 4)
	round(badge, 0.5)
	outline(badge, accent, math.max(1, s))

	-- Crisp play-triangle clipped from rotated square (1:2 aspect container -> 45deg square clipped cleanly)
	local triClip = box(root, 0.14, 0.28, 0.56, 0.48, WHITE, 5)
	triClip.BackgroundTransparency = 1
	triClip.ClipsDescendants = true
	local triSq = box(triClip, 1.4142, 0.7071, 0, 0.5, Color3.fromRGB(255, 225, 75), 5, 45)
	round(triSq, 0.08)
end

function builders.Lock(root: Frame, size: number, tint: Color3?)
	local accent = tint or Color3.fromRGB(75, 255, 145)
	local s = sw(size, 0.06, 1)
	local shackleW = sw(size, 0.11, 2)

	-- Shackle (dark outer outline + white inner arch)
	local shackleBg = box(root, 0.46, 0.44, 0.5, 0.36, WHITE, 1)
	shackleBg.BackgroundTransparency = 1
	round(shackleBg, 0.5)
	outline(shackleBg, DARK, shackleW + 2)

	local shackle = box(root, 0.46, 0.44, 0.5, 0.36, WHITE, 2)
	shackle.BackgroundTransparency = 1
	round(shackle, 0.5)
	outline(shackle, WHITE, shackleW)

	-- Lock body
	local body = box(root, 0.70, 0.50, 0.5, 0.67, Color3.fromRGB(24, 30, 62), 3)
	round(body, 0.18)
	outline(body, DARK, s)
	Theme.Gradient(body, Color3.fromRGB(45, 58, 110), Color3.fromRGB(20, 24, 50), 90)

	local rim = box(root, 0.52, 0.05, 0.5, 0.47, accent, 4)
	rim.BackgroundTransparency = 0.25
	round(rim, 0.5)

	-- Glowing keyhole
	local hole = box(root, 0.17, 0.17, 0.5, 0.62, accent, 4)
	round(hole, 0.5)
	local slot = box(root, 0.09, 0.17, 0.5, 0.73, accent, 4)
	round(slot, 0.28)
end

function builders.Unlock(root: Frame, size: number, tint: Color3?)
	local accent = tint or Color3.fromRGB(255, 200, 60)
	local s = sw(size, 0.06, 1)
	local shackleW = sw(size, 0.11, 2)

	-- Lifted & tilted open shackle
	local shackleBg = box(root, 0.44, 0.40, 0.59, 0.27, WHITE, 1, -18)
	shackleBg.BackgroundTransparency = 1
	round(shackleBg, 0.5)
	outline(shackleBg, DARK, shackleW + 2)

	local shackle = box(root, 0.44, 0.40, 0.59, 0.27, WHITE, 2, -18)
	shackle.BackgroundTransparency = 1
	round(shackle, 0.5)
	outline(shackle, WHITE, shackleW)

	-- Lock body sits lower/left so right shackle side clearly reads open
	local body = box(root, 0.68, 0.46, 0.46, 0.70, Color3.fromRGB(26, 30, 60), 3)
	round(body, 0.18)
	outline(body, DARK, s)
	Theme.Gradient(body, Color3.fromRGB(48, 56, 108), Color3.fromRGB(22, 24, 48), 90)

	local rim = box(root, 0.50, 0.05, 0.46, 0.52, accent, 4)
	rim.BackgroundTransparency = 0.25
	round(rim, 0.5)

	-- Glowing keyhole
	local hole = box(root, 0.16, 0.16, 0.46, 0.66, accent, 4)
	round(hole, 0.5)
	local slot = box(root, 0.085, 0.15, 0.46, 0.76, accent, 4)
	round(slot, 0.28)
end

function builders.Settings(root: Frame, size: number, tint: Color3?)
	local accent = tint or Color3.fromRGB(80, 240, 255)
	local s = sw(size, 0.06, 1)

	-- Outer dark silhouette (no internal stroke overlap)
	for _, rot in { 0, 45, 90, 135 } do
		local tBg = box(root, 0.27, 0.96, 0.5, 0.5, DARK, 1, rot)
		round(tBg, 0.18)
	end
	local rBg = box(root, 0.72, 0.72, 0.5, 0.5, DARK, 1)
	round(rBg, 0.5)

	-- Crisp inner metallic gear
	for _, rot in { 0, 45, 90, 135 } do
		local t = box(root, 0.19, 0.86, 0.5, 0.5, WHITE, 2, rot)
		round(t, 0.16)
	end
	local ring = box(root, 0.62, 0.62, 0.5, 0.5, WHITE, 3)
	round(ring, 0.5)
	Theme.Gradient(ring, WHITE, Color3.fromRGB(195, 205, 245), 90)

	-- Dark center bore with glowing neon rim
	local hole = box(root, 0.30, 0.30, 0.5, 0.5, DARK, 4)
	round(hole, 0.5)
	outline(hole, accent, math.max(1, s))
end

function builders.Cash(root: Frame, size: number, tint: Color3?)
	local gold = tint or Color3.fromRGB(255, 214, 40)
	local s = sw(size, 0.07, 1.5)

	local coin = box(root, 0.92, 0.92, 0.5, 0.5, gold, 1)
	round(coin, 0.5)
	outline(coin, DARK, s)
	Theme.Gradient(coin, Theme.Lighten(gold, 0.45), Theme.Darken(gold, 0.25), 45)

	local innerRim = box(root, 0.72, 0.72, 0.5, 0.5, gold, 2)
	innerRim.BackgroundTransparency = 1
	round(innerRim, 0.5)
	outline(innerRim, Color3.fromRGB(185, 110, 0), 1, 0.25)

	Theme.new("TextLabel", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.70, 0.74),
		Text = "$",
		Font = Theme.FontBold,
		TextScaled = true,
		TextColor3 = Color3.fromRGB(18, 108, 42),
		TextStrokeTransparency = 1,
		ZIndex = 3,
		Parent = root,
	})
end

function builders.Dev(root: Frame, size: number, tint: Color3?)
	local accent = tint or Color3.fromRGB(55, 255, 210)
	local s = sw(size, 0.06, 1)

	local term = box(root, 0.92, 0.76, 0.5, 0.5, Color3.fromRGB(12, 16, 34), 1)
	round(term, 0.20)
	outline(term, accent, s)

	local bar = box(root, 0.84, 0.16, 0.5, 0.24, Color3.fromRGB(24, 34, 68), 2)
	round(bar, 0.3)
	for _, dx in { 0.18, 0.29 } do
		local dot = box(root, 0.065, 0.065, dx, 0.24, accent, 3)
		round(dot, 0.5)
	end

	Theme.new("TextLabel", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.59),
		Size = UDim2.fromScale(0.78, 0.50),
		Text = ">_",
		Font = Enum.Font.Code,
		TextScaled = true,
		TextColor3 = accent,
		TextStrokeTransparency = 1,
		ZIndex = 3,
		Parent = root,
	})
end

function Icons.Create(parent: Instance, name: string, size: number, tint: Color3?): Frame
	local holder: Frame = Theme.new("Frame", {
		Name = name .. "Icon",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(size, size),
		Parent = parent,
	})

	local assetId = tonumber(Icons.AssetIds[name]) or 0
	if assetId > 0 then
		Theme.new("ImageLabel", {
			Name = "Asset",
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Size = UDim2.fromScale(1, 1),
			Image = "rbxassetid://" .. tostring(math.floor(assetId)),
			ImageColor3 = tint or WHITE,
			ScaleType = Enum.ScaleType.Fit,
			ZIndex = 1,
			Parent = holder,
		})
		return holder
	end

	local fn = builders[name]
	if fn then
		fn(holder, size, tint)
	else
		local fallback = box(holder, 0.65, 0.65, 0.5, 0.5, tint or Theme.Colors.Cyan, 1, 45)
		round(fallback, 0.2)
		outline(fallback, DARK, sw(size, 0.06, 1))
	end
	return holder
end

return Icons
