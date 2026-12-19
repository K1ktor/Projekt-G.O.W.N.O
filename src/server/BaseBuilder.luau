--!strict
-- BaseBuilder: geometry of the tiered player base (see Shared/BasePlan.luau for the rules).
-- One big 3-storey building at the back of the plot + yard annexes. Every piece is rebuilt on its
-- own when it changes tier, so each builder only reads its own tier and the plot frame.
--
-- Plot-local space (same as PlotService): origin = plot Base top centre, +Z = towards the gate.
--   Building body: X -33..33, Z -40..-10. Floors at y = 0.8 / 12.8 / 24.8, roof slab top 36.8.
--   Balconies of floors 1-2 stick out to Z = -4; the stairs run along the facade in Z -4..0
--   (run 1: x 32 -> 6 up to floor 1, landing x -6..6, run 2: x -6 -> -27 up to floor 2).
--   Yard (Z 0..30): base stage, collector, unbox pads, annexes left/right, gate at Z = 30.
-- Tier look: 1 Wood, 2 Stone, 3 Steel, 4 Neon (the original cyber style). Every piece of one tier
-- uses the same STYLE palette so the whole base reads as one theme.
local BaseBuilder = {}

local NEON = Enum.Material.Neon
local SMOOTH = Enum.Material.SmoothPlastic
local M = Enum.Material

local function C(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

export type Style = {
	Wall: Color3,
	WallMat: Enum.Material,
	Trim: Color3,
	TrimMat: Enum.Material,
	Floor: Color3,
	FloorMat: Enum.Material,
	Roof: Color3,
	RoofMat: Enum.Material,
	Window: Color3,
	WindowMat: Enum.Material,
	WindowT: number,
	Accent: Color3,
	Accent2: Color3,
	AccentMat: Enum.Material,
	Light: Color3,
	Rail: Color3,
	RailMat: Enum.Material,
	Metal: Color3,
	Rug: Color3,
	RugMat: Enum.Material,
	Backdrop: Color3,
	BackdropMat: Enum.Material,
	Text: Color3,
	SignBg: Color3,
}

BaseBuilder.Styles = {
	{ -- 1 Wood
		Wall = C(166, 116, 70), WallMat = M.WoodPlanks, Trim = C(96, 62, 36), TrimMat = M.Wood,
		Floor = C(150, 104, 62), FloorMat = M.WoodPlanks, Roof = C(124, 60, 40), RoofMat = M.WoodPlanks,
		Window = C(54, 40, 28), WindowMat = SMOOTH, WindowT = 0,
		Accent = C(255, 196, 120), Accent2 = C(130, 86, 48), AccentMat = SMOOTH, Light = C(255, 190, 120),
		Rail = C(110, 72, 42), RailMat = M.Wood, Metal = C(92, 90, 88),
		Rug = C(168, 62, 50), RugMat = M.Fabric, Backdrop = C(236, 230, 214), BackdropMat = M.Fabric,
		Text = C(255, 236, 200), SignBg = C(92, 58, 34),
	},
	{ -- 2 Stone
		Wall = C(150, 146, 138), WallMat = M.Cobblestone, Trim = C(108, 104, 98), TrimMat = M.Slate,
		Floor = C(128, 124, 118), FloorMat = M.Slate, Roof = C(72, 76, 92), RoofMat = M.Slate,
		Window = C(44, 54, 68), WindowMat = M.Glass, WindowT = 0.15,
		Accent = C(222, 176, 82), Accent2 = C(176, 138, 66), AccentMat = M.Metal, Light = C(255, 172, 92),
		Rail = C(170, 166, 156), RailMat = M.Limestone, Metal = C(58, 58, 62),
		Rug = C(122, 30, 42), RugMat = M.Fabric, Backdrop = C(112, 28, 40), BackdropMat = M.Fabric,
		Text = C(255, 214, 120), SignBg = C(60, 58, 56),
	},
	{ -- 3 Steel
		Wall = C(152, 156, 162), WallMat = M.Concrete, Trim = C(68, 74, 84), TrimMat = M.Metal,
		Floor = C(118, 120, 124), FloorMat = M.Concrete, Roof = C(78, 82, 90), RoofMat = M.DiamondPlate,
		Window = C(150, 200, 236), WindowMat = M.Glass, WindowT = 0.35,
		Accent = C(236, 244, 255), Accent2 = C(255, 196, 30), AccentMat = NEON, Light = C(222, 236, 255),
		Rail = C(92, 98, 108), RailMat = M.Metal, Metal = C(70, 76, 86),
		Rug = C(52, 56, 62), RugMat = SMOOTH, Backdrop = C(38, 40, 46), BackdropMat = M.Fabric,
		Text = C(255, 255, 255), SignBg = C(30, 34, 40),
	},
	{ -- 4 Neon
		Wall = C(30, 26, 48), WallMat = SMOOTH, Trim = C(16, 14, 26), TrimMat = M.Metal,
		Floor = C(24, 22, 36), FloorMat = SMOOTH, Roof = C(18, 16, 30), RoofMat = M.Metal,
		Window = C(96, 40, 170), WindowMat = M.Glass, WindowT = 0.25,
		Accent = C(0, 220, 255), Accent2 = C(255, 60, 200), AccentMat = NEON, Light = C(0, 220, 255),
		Rail = C(60, 200, 255), RailMat = M.Glass, Metal = C(30, 30, 42),
		Rug = C(20, 18, 32), RugMat = SMOOTH, Backdrop = C(70, 24, 140), BackdropMat = NEON,
		Text = C(0, 240, 255), SignBg = C(14, 10, 26),
	},
} :: { Style }

-- geometry constants (shared with PlotService through BaseBuilder.Layout)
local X0, X1 = -33, 33
local Z0, Z1 = -40, -10
local BAL_Z = -4
local LEVEL = { 0.8, 12.8, 24.8 }
local WALL_H = 11.2 -- wall height per storey (slab of the next storey sits on top)
local ROOF_Y = 36.8

BaseBuilder.Layout = {
	Body = { X0 = X0, X1 = X1, Z0 = Z0, Z1 = Z1 },
	Levels = LEVEL,
	RoofY = ROOF_Y,
	BaseStage = Vector3.new(0, 0, 6),
	VipStage = Vector3.new(-33, 0, 8),
	Terminal = Vector3.new(16, 0, 7),
}

local ROOMS: { [string]: { Level: number, X0: number, X1: number, Index: number, Left: string? } } = {
	room1 = { Level = 1, X0 = -33, X1 = -11, Index = 1 },
	room2 = { Level = 1, X0 = -11, X1 = 11, Index = 2, Left = "room1" },
	room3 = { Level = 1, X0 = 11, X1 = 33, Index = 3, Left = "room2" },
	room4 = { Level = 2, X0 = -33, X1 = -11, Index = 4 },
	room5 = { Level = 2, X0 = -11, X1 = 11, Index = 5, Left = "room4" },
	room6 = { Level = 2, X0 = 11, X1 = 33, Index = 6, Left = "room5" },
	room7 = { Level = 3, X0 = -33, X1 = 0, Index = 7 },
	room8 = { Level = 3, X0 = 0, X1 = 33, Index = 8, Left = "room7" },
}

export type Built = {
	Model: Model,
	Pads: { BasePart },
	TurretHead: BasePart?,
	TurretBarrel: BasePart?,
	SignLabel: TextLabel?,
	Height: number,
	Center: Vector3, -- plot-local, for the build burst
}

type Ctx = {
	Frame: CFrame,
	Model: Model,
	Tier: number,
	S: Style,
	OwnerName: string,
	Pads: { BasePart },
	TurretHead: BasePart?,
	TurretBarrel: BasePart?,
	SignLabel: TextLabel?,
}

----------------------------------------------------------------------
-- Part helpers (all positions are plot-local)
----------------------------------------------------------------------
local function at(c: Ctx, x: number, y: number, z: number): CFrame
	return c.Frame * CFrame.new(x, y, z)
end

local function part(c: Ctx, name: string, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material?, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	if shape then
		p.Shape = shape
	end
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat or SMOOTH
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if mat == NEON then
		p.CastShadow = false
	end
	p.Parent = c.Model
	return p
end

-- axis-aligned box from min/max corners (plot-local)
local function box(c: Ctx, name: string, x0: number, y0: number, z0: number, x1: number, y1: number, z1: number, color: Color3, mat: Enum.Material?): Part
	local size = Vector3.new(math.abs(x1 - x0), math.abs(y1 - y0), math.abs(z1 - z0))
	return part(c, name, size, at(c, (x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), color, mat)
end

local function ghost(p: BasePart): BasePart
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	return p
end

local function trans(p: BasePart, t: number): BasePart
	p.Transparency = t
	return p
end

-- vertical cylinder standing on (x, y, z)
local function column(c: Ctx, name: string, x: number, y: number, z: number, d: number, h: number, color: Color3, mat: Enum.Material?): Part
	return part(c, name, Vector3.new(h, d, d), at(c, x, y + h / 2, z) * CFrame.Angles(0, 0, math.pi / 2), color, mat, Enum.PartType.Cylinder)
end

local function ball(c: Ctx, name: string, x: number, y: number, z: number, d: number, color: Color3, mat: Enum.Material?): Part
	return part(c, name, Vector3.new(d, d, d), at(c, x, y, z), color, mat, Enum.PartType.Ball)
end

local function addLight(p: BasePart, color: Color3, range: number, brightness: number)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Shadows = false
	l.Parent = p
end

-- small light source; tier 4 bulbs are neon, lower tiers are warm lanterns
local function bulb(c: Ctx, x: number, y: number, z: number, d: number, range: number)
	local b = ghost(ball(c, "Bulb", x, y, z, d, c.S.Light, NEON))
	addLight(b, c.S.Light, range, c.Tier >= 4 and 0.9 or 0.7)
	return b
end

local function text(p: BasePart, face: Enum.NormalId, str: string, color: Color3, font: Enum.Font?): TextLabel
	local sg = Instance.new("SurfaceGui")
	sg.Face = face
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 25
	sg.LightInfluence = 0.2
	sg.Parent = p
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	t.Text = str
	t.TextScaled = true
	t.Font = font or Enum.Font.FredokaOne
	t.TextColor3 = color
	t.TextStrokeTransparency = 0.3
	t.Parent = sg
	return t
end

local FRONT = Enum.NormalId.Back -- the face looking at local +Z

-- ramp whose TOP surface passes through (xa, ya) and (xb, yb) at depth z (runs along X)
local function ramp(c: Ctx, xa: number, ya: number, xb: number, yb: number, z: number, width: number)
	if xb < xa then
		xa, xb = xb, xa
		ya, yb = yb, ya
	end
	local S = c.S
	local dx, dy = xb - xa, yb - ya
	local len = math.sqrt(dx * dx + dy * dy)
	local ang = math.atan2(dy, dx)
	local dir = Vector3.new(math.cos(ang), math.sin(ang), 0)
	local up = Vector3.new(-math.sin(ang), math.cos(ang), 0)
	local mid = Vector3.new((xa + xb) / 2, (ya + yb) / 2, z)
	local thick = 0.8
	local function onRamp(s: number, h: number, dz: number): CFrame
		local p = Vector3.new(xa, ya, z) + dir * s + up * h + Vector3.new(0, 0, dz)
		return c.Frame * CFrame.new(p) * CFrame.Angles(0, 0, ang)
	end
	local slab = part(c, "Stairs", Vector3.new(len, thick, width), c.Frame * CFrame.new(mid - up * (thick / 2)) * CFrame.Angles(0, 0, ang), S.Floor, S.FloorMat)
	slab.Name = "Stairs"
	-- treads
	local n = math.floor(len / 1.5)
	for i = 1, n - 1 do
		ghost(part(c, "Tread", Vector3.new(0.3, 0.12, width - 0.4), onRamp(i * len / n, 0.04, 0), c.Tier >= 4 and S.Accent or S.Trim, c.Tier >= 4 and NEON or S.TrimMat))
	end
	-- stringer + handrail on the outer side (+Z edge)
	local sz = width / 2 - 0.2
	part(c, "Stringer", Vector3.new(len, 1, 0.4), onRamp(len / 2, -0.6, sz + 0.2), S.Trim, S.TrimMat)
	local rail = part(c, "Handrail", Vector3.new(len, 0.3, 0.3), onRamp(len / 2, 3.2, sz), S.Rail, if c.Tier >= 4 then NEON else S.RailMat)
	if c.Tier >= 4 then
		rail.Color = S.Accent
	end
	for _, s in { 0.4, len / 2, len - 0.4 } do
		local p = Vector3.new(xa, ya, z) + dir * s
		box(c, "RailPost", p.X - 0.15, p.Y, z + sz - 0.15, p.X + 0.15, p.Y + 3.2, z + sz + 0.15, S.Trim, S.TrimMat)
	end
end

----------------------------------------------------------------------
-- Shared building bits
----------------------------------------------------------------------
-- windows on an outer wall face. axis "Z" = wall at z (normal +-Z), "X" = wall at x (normal +-X)
local function window(c: Ctx, axis: string, pos: number, outward: number, u: number, y: number, w: number, h: number)
	local S = c.S
	local o = pos + outward * 0.12
	local function slab(name: string, du: number, dy: number, sw: number, sh: number, depth: number, color: Color3, mat: Enum.Material): BasePart
		if axis == "Z" then
			return part(c, name, Vector3.new(sw, sh, depth), at(c, u + du, y + dy, o + outward * depth / 2), color, mat)
		end
		return part(c, name, Vector3.new(depth, sh, sw), at(c, o + outward * depth / 2, y + dy, u + du), color, mat)
	end
	local pane = slab("Window", 0, 0, w, h, 0.15, S.Window, S.WindowMat)
	pane.Transparency = S.WindowT
	if c.Tier == 4 then
		pane.Material = NEON
		pane.Color = C(70, 30, 130)
	end
	-- frame (slightly thicker than the pane so faces never coincide)
	local fc = if c.Tier >= 4 then S.Accent else S.Trim
	local fm = if c.Tier >= 4 then NEON else S.TrimMat
	slab("WinTop", 0, h / 2 + 0.15, w + 0.6, 0.3, 0.3, fc, fm)
	slab("WinSill", 0, -h / 2 - 0.15, w + 0.6, 0.3, 0.3, fc, fm)
	slab("WinL", -w / 2 - 0.15, 0, 0.3, h, 0.3, fc, fm)
	slab("WinR", w / 2 + 0.15, 0, 0.3, h, 0.3, fc, fm)
	if c.Tier == 1 then
		-- wooden cross and shutters
		slab("WinCross", 0, 0, 0.2, h, 0.22, S.Trim, S.TrimMat)
		slab("ShutterL", -w / 2 - 0.9, 0, 1.2, h, 0.2, C(80, 110, 70), M.Wood)
		slab("ShutterR", w / 2 + 0.9, 0, 1.2, h, 0.2, C(80, 110, 70), M.Wood)
	elseif c.Tier == 2 then
		slab("WinArch", 0, h / 2 + 0.6, w + 1.2, 0.6, 0.4, S.Rail, S.RailMat)
	end
end

-- back + side walls and front pillars of one storey (level 1..3)
local function storeyShell(c: Ctx, level: number)
	local S = c.S
	local y0 = LEVEL[level]
	local y1 = y0 + WALL_H
	local ym = (y0 + y1) / 2
	box(c, "BackWall", X0, y0, Z0, X1, y1, Z0 + 1, S.Wall, S.WallMat)
	box(c, "SideWallL", X0, y0, Z0 + 1, X0 + 1, y1, Z1, S.Wall, S.WallMat)
	box(c, "SideWallR", X1 - 1, y0, Z0 + 1, X1, y1, Z1, S.Wall, S.WallMat)
	-- front pillars: corners slightly bigger than the wall ends so no faces coincide
	local pillarXs = if level == 3 then { X0 + 0.6, 0, X1 - 0.6 } else { X0 + 0.6, -11, 11, X1 - 0.6 }
	for _, x in pillarXs do
		box(c, "Pillar", x - 0.9, y0, Z1 - 0.9, x + 0.9, y1 - 0.05, Z1 + 0.9, S.Trim, S.TrimMat)
	end
	box(c, "Lintel", X0 + 1.5, y1 - 1, Z1 - 0.5, X1 - 1.5, y1 - 0.02, Z1 + 0.5, S.Trim, S.TrimMat)

	-- windows on the back (outer face z = Z0) and sides
	local wy = ym + 0.8
	local backXs = if level == 3 then { -24, -9, 9, 24 } else { -26, -16, -5, 5, 16, 26 }
	for _, x in backXs do
		window(c, "Z", Z0, -1, x, wy, 4, 4.4)
	end
	for _, sx in { -1, 1 } do
		for _, z in { -33, -24, -16 } do
			window(c, "X", sx * X1, sx, z, wy, 4, 4.4)
		end
	end

	-- tier details
	if c.Tier == 1 then
		-- log corners + horizontal beams on the outside
		for _, x in { X0, X1 } do
			column(c, "LogCorner", x, y0, Z0, 1.6, WALL_H, S.Trim, S.TrimMat)
		end
		box(c, "Beam", X0, y1 - 0.6, Z0 - 0.35, X1, y1, Z0, S.Trim, S.TrimMat)
		box(c, "Beam", X0, y0, Z0 - 0.35, X1, y0 + 0.6, Z0, S.Trim, S.TrimMat)
	elseif c.Tier == 2 then
		-- stone quoins on the back corners
		for _, x in { X0, X1 } do
			for i = 0, 4 do
				local yy = y0 + 0.4 + i * 2.2
				local w = (i % 2 == 0) and 2.2 or 1.4
				box(c, "Quoin", x - w / 2, yy, Z0 - 0.3, x + w / 2, yy + 1.4, Z0 + 0.9, S.Rail, S.RailMat)
			end
		end
		box(c, "Cornice", X0 - 0.3, y1 - 0.7, Z0 - 0.45, X1 + 0.3, y1 - 0.05, Z0 + 0.5, S.Rail, S.RailMat)
	elseif c.Tier == 3 then
		-- steel I-beam columns on the back
		for _, x in { -33, -22, -11, 0, 11, 22, 33 } do
			box(c, "Ibeam", x - 0.45, y0, Z0 - 0.4, x + 0.45, y1, Z0, S.Trim, S.TrimMat)
		end
		box(c, "SteelBand", X0, y1 - 0.8, Z0 - 0.45, X1, y1 - 0.1, Z0, S.Trim, S.TrimMat)
		ghost(box(c, "LedBand", X0, y1 - 0.5, Z1 + 0.52, X1, y1 - 0.3, Z1 + 0.62, S.Accent, NEON))
	else
		-- neon edges
		for _, x in { X0 - 0.1, X1 + 0.1 } do
			ghost(box(c, "NeonEdge", x - 0.2, y0, Z0 - 0.2, x + 0.2, y1, Z0 + 0.2, S.Accent, NEON))
		end
		ghost(box(c, "NeonTop", X0, y1 - 0.4, Z0 - 0.25, X1, y1 - 0.1, Z0 - 0.05, S.Accent2, NEON))
		ghost(box(c, "NeonFront", X0 + 1.5, y1 - 0.75, Z1 + 0.52, X1 - 1.5, y1 - 0.45, Z1 + 0.62, S.Accent, NEON))
	end
end

-- slab + balcony railing of storey 2/3 (level), with a gap where the stair landing joins
local function storeySlab(c: Ctx, level: number, gapX0: number, gapX1: number)
	local S = c.S
	local top = LEVEL[level]
	box(c, "Slab", X0, top - 0.8, Z0, X1, top, BAL_Z, S.Floor, S.FloorMat)
	-- edge fascia (front)
	box(c, "Fascia", X0 - 0.05, top - 1.1, BAL_Z - 0.3, X1 + 0.05, top - 0.3, BAL_Z + 0.05, S.Trim, S.TrimMat)
	-- balcony railing
	local function railRun(xa: number, xb: number)
		if xb - xa < 1 then
			return
		end
		local z = BAL_Z - 0.4
		if c.Tier == 2 then
			box(c, "Balustrade", xa, top, z - 0.35, xb, top + 2.6, z + 0.35, S.Rail, S.RailMat)
			box(c, "BalustradeCap", xa - 0.05, top + 2.6, z - 0.5, xb + 0.05, top + 3, z + 0.5, S.Trim, S.TrimMat)
			return
		end
		box(c, "Rail", xa, top + 3, z - 0.2, xb, top + 3.3, z + 0.2, if c.Tier >= 4 then S.Accent else S.Rail, if c.Tier >= 4 then NEON else S.RailMat)
		if c.Tier >= 3 then
			trans(box(c, "RailGlass", xa, top + 0.2, z - 0.08, xb, top + 3, z + 0.08, if c.Tier >= 4 then C(60, 200, 255) else C(170, 210, 235), M.Glass), 0.6)
		else
			box(c, "RailMid", xa, top + 1.5, z - 0.12, xb, top + 1.75, z + 0.12, S.Rail, S.RailMat)
		end
		local n = math.max(1, math.floor((xb - xa) / 3))
		for i = 0, n do
			local x = xa + (xb - xa) * i / n
			box(c, "RailPost", x - 0.15, top, z - 0.15, x + 0.15, top + 3.2, z + 0.15, S.Trim, S.TrimMat)
		end
	end
	railRun(X0 + 0.3, gapX0)
	railRun(gapX1, X1 - 0.3)
end

local function landing(c: Ctx, x0: number, x1: number, top: number)
	local S = c.S
	box(c, "Landing", x0, top - 0.8, BAL_Z, x1, top, 0, S.Floor, S.FloorMat)
	for _, x in { x0 + 0.5, x1 - 0.5 } do
		box(c, "LandingPost", x - 0.35, 0, -0.85, x + 0.35, top - 0.8, -0.15, S.Trim, S.TrimMat)
	end
	-- front rail on the landing
	box(c, "LandingRail", x0, top + 3, -0.4, x1, top + 3.3, -0.1, if c.Tier >= 4 then S.Accent else S.Rail, if c.Tier >= 4 then NEON else S.RailMat)
end

----------------------------------------------------------------------
-- Piece builders
----------------------------------------------------------------------
local B: { [string]: (Ctx) -> () } = {}

function B.foundation(c: Ctx)
	local S = c.S
	local mat = ({ M.WoodPlanks, M.Cobblestone, M.Concrete, SMOOTH })[c.Tier]
	local col = ({ C(120, 84, 52), C(118, 116, 110), C(136, 138, 140), C(22, 20, 34) })[c.Tier]
	box(c, "Slab", X0 - 1, 0, Z0 - 1, X1 + 1, LEVEL[1], BAL_Z, col, mat)
	-- front step / edge
	box(c, "Step", X0 + 2, 0, BAL_Z, X1 - 2, 0.4, BAL_Z + 1.4, S.Trim, S.TrimMat)
	if c.Tier == 1 then
		-- log beam along the back and stumps under the front edge
		part(c, "Log", Vector3.new(X1 - X0 + 2, 0.9, 0.9), at(c, 0, 0.45, Z0 - 1.45), S.Trim, S.TrimMat, Enum.PartType.Cylinder)
		for x = X0, X1, 11 do
			column(c, "Stump", x, 0, BAL_Z - 0.2, 1.2, 0.95, S.Trim, S.TrimMat)
		end
	elseif c.Tier == 2 then
		for x = X0, X1, 6 do
			box(c, "Plinth", x - 0.8, 0, BAL_Z - 0.2, x + 0.8, 1.0, BAL_Z + 0.5, S.Rail, S.RailMat)
		end
	elseif c.Tier == 3 then
		ghost(box(c, "Hazard", X0 + 2, 0.4, BAL_Z + 0.2, X1 - 2, 0.48, BAL_Z + 1.2, S.Accent2, SMOOTH))
	else
		ghost(box(c, "NeonEdge", X0 - 1, 0.5, BAL_Z + 0.02, X1 + 1, 0.7, BAL_Z + 0.12, S.Accent, NEON))
		for _, x in { X0 - 1.05, X1 + 1.05 } do
			ghost(box(c, "NeonSide", x - 0.05, 0.5, Z0 - 1, x + 0.05, 0.7, BAL_Z, S.Accent2, NEON))
		end
	end
	-- foundation stone with the tier name
	local plaque = box(c, "Plaque", -4, 0.4, BAL_Z + 1.4, 4, 1.6, BAL_Z + 1.7, S.SignBg, S.TrimMat)
	local tn = ({ "EST. WOOD", "STONE AGE", "STEEL ERA", "NEON HQ" })[c.Tier]
	text(plaque, FRONT, tn, S.Text)
end

function B.walls(c: Ctx)
	storeyShell(c, 1)
end

function B.floor1(c: Ctx)
	storeySlab(c, 2, -6, 6)
	storeyShell(c, 2)
	landing(c, -6, 6, LEVEL[2])
	ramp(c, 6, LEVEL[2], 32, 0, -2, 4)
end

function B.floor2(c: Ctx)
	storeySlab(c, 3, X0 + 0.3, -27)
	storeyShell(c, 3)
	landing(c, -33, -27, LEVEL[3])
	ramp(c, -6, LEVEL[2], -27, LEVEL[3], -2, 4)
end

function B.roof(c: Ctx)
	local S = c.S
	local base = LEVEL[3] + WALL_H -- 36.0
	box(c, "RoofSlab", X0 - 1, base, Z0 - 1, X1 + 1, ROOF_Y, Z1 + 1, S.Roof, S.RoofMat)
	if c.Tier <= 2 then
		-- gabled roof, ridge along X
		local zr = (Z0 + Z1) / 2
		local half = (Z1 - Z0) / 2 + 2
		local rise = 6
		local ang = math.atan(rise / half)
		local len = math.sqrt(half * half + rise * rise)
		local mat = if c.Tier == 1 then M.WoodPlanks else M.Slate
		for _, side in { -1, 1 } do
			local cf = at(c, 0, ROOF_Y + rise / 2, zr + side * half / 2) * CFrame.Angles(side * ang, 0, 0)
			part(c, "RoofPlane", Vector3.new(X1 - X0 + 3, 0.6, len), cf, S.Roof, mat)
		end
		-- gable ends (stepped)
		for _, x in { X0 - 0.5, X1 + 0.5 } do
			for i = 1, 6 do
				local w = (half * 2 - 1) * (1 - (i - 0.5) / 6)
				box(c, "Gable", x - 0.5, ROOF_Y + i - 1, zr - w / 2, x + 0.5, ROOF_Y + i, zr + w / 2, S.Wall, S.WallMat)
			end
		end
		box(c, "Ridge", X0 - 1.5, ROOF_Y + rise - 0.1, zr - 0.5, X1 + 1.5, ROOF_Y + rise + 0.5, zr + 0.5, S.Trim, S.TrimMat)
		-- chimney
		local cx, cz = 20, zr - 6
		box(c, "Chimney", cx - 1.5, ROOF_Y, cz - 1.5, cx + 1.5, ROOF_Y + rise + 3, cz + 1.5, if c.Tier == 1 then C(140, 70, 50) else S.Rail, if c.Tier == 1 then M.Brick else S.RailMat)
	else
		-- flat roof with parapet
		local py = ROOF_Y
		for _, seg in { { X0 - 1, Z0 - 1, X1 + 1, Z0 }, { X0 - 1, Z1, X1 + 1, Z1 + 1 }, { X0 - 1, Z0, X0, Z1 }, { X1, Z0, X1 + 1, Z1 } } do
			box(c, "Parapet", seg[1], py, seg[2], seg[3], py + 1.6, seg[4], S.Trim, S.TrimMat)
		end
		if c.Tier == 3 then
			-- water tank + AC units
			column(c, "WaterTank", -20, py, -30, 6, 6, C(120, 90, 60), M.Wood)
			for _, x in { -6, 2 } do
				box(c, "AC", x, py, -34, x + 4, py + 2.4, -30, C(180, 184, 190), M.Metal)
			end
			ghost(box(c, "LedRim", X0 - 1, py + 1.6, Z1 + 0.6, X1 + 1, py + 1.75, Z1 + 1.05, S.Accent, NEON))
		else
			-- helipad + neon rim
			column(c, "Helipad", -16, py, -26, 14, 0.3, C(30, 30, 44), SMOOTH)
			ghost(column(c, "HeliRing", -16, py + 0.3, -26, 12, 0.06, S.Accent, NEON))
			ghost(box(c, "HeliH", -17.6, py + 0.33, -29, -16.8, py + 0.38, -23, S.Accent2, NEON))
			ghost(box(c, "HeliH", -15.2, py + 0.33, -29, -14.4, py + 0.38, -23, S.Accent2, NEON))
			ghost(box(c, "HeliH", -16.8, py + 0.33, -26.4, -15.2, py + 0.38, -25.6, S.Accent2, NEON))
			for _, seg in { { X0 - 1, Z1 + 1 }, { X0 - 1, Z0 - 1 } } do
				ghost(box(c, "NeonRim", X0 - 1, py + 1.6, seg[2] - 0.1, X1 + 1, py + 1.8, seg[2] + 0.1, S.Accent, NEON))
			end
		end
	end
end

-- recording rooms
local function room(c: Ctx, id: string, slots: number)
	local S = c.S
	local r = ROOMS[id]
	local y = LEVEL[r.Level]
	local xa, xb = r.X0, r.X1
	local cx = (xa + xb) / 2
	local inner0 = if xa <= X0 then X0 + 1 else xa + 0.5
	local inner1 = if xb >= X1 then X1 - 1 else xb - 0.5
	-- partition on the left (shared with the left room, so only the right room builds it)
	if r.Left then
		box(c, "Partition", xa - 0.5, y, Z0 + 1, xa + 0.5, y + WALL_H - 0.02, Z1 - 1, S.Wall, S.WallMat)
		if c.Tier >= 4 then
			ghost(box(c, "PartitionNeon", xa - 0.6, y + 0.1, Z1 - 1.2, xa + 0.6, y + WALL_H - 0.2, Z1 - 1, S.Accent2, NEON))
		end
	end
	-- floor rug / stage
	local w = inner1 - inner0 - 2
	local rug = box(c, "Rug", cx - w / 2, y, -34, cx + w / 2, y + 0.3, -15, S.Rug, S.RugMat)
	rug.Name = "Rug"
	if c.Tier >= 4 then
		ghost(box(c, "RugNeon", cx - w / 2 - 0.1, y + 0.05, -15.05, cx + w / 2 + 0.1, y + 0.25, -14.9, S.Accent, NEON))
	end
	-- backdrop on the back wall
	local bd = box(c, "Backdrop", cx - w / 2 + 1, y + 1.2, Z0 + 1, cx + w / 2 - 1, y + WALL_H - 1.6, Z0 + 1.3, S.Backdrop, S.BackdropMat)
	local label = text(bd, FRONT, "🎥 ROOM " .. r.Index, if c.Tier == 1 then C(90, 60, 40) else S.Text)
	label.Size = UDim2.fromScale(1, 0.18)
	label.Position = UDim2.fromScale(0, 0.04)
	if c.Tier == 3 then
		-- acoustic foam grid
		for gx = -2, 2 do
			for gy = 0, 2 do
				box(c, "Foam", cx + gx * 3 - 1.2, y + 3 + gy * 2.4, Z0 + 1.3, cx + gx * 3 + 1.2, y + 5 + gy * 2.4, Z0 + 1.7, C(56, 58, 66), M.Fabric)
			end
		end
	elseif c.Tier == 4 then
		ghost(box(c, "LedBand", cx - w / 2 + 1, y + WALL_H - 1.6, Z0 + 1.32, cx + w / 2 - 1, y + WALL_H - 1.3, Z0 + 1.45, S.Accent, NEON))
	end

	-- slot pads
	local perRow = if slots <= 3 then slots else math.ceil(slots / 2)
	local rows = if slots <= 3 then 1 else 2
	local placed = 0
	for row = 1, rows do
		local inRow = if row == 1 then perRow else slots - perRow
		local z = if rows == 1 then -24 else (if row == 1 then -20 else -29)
		local spacing = math.min(6.6, (w - 2) / math.max(inRow, 1))
		for i = 1, inRow do
			placed += 1
			local x = cx + (i - (inRow + 1) / 2) * spacing
			local pad = part(c, "SlotPad", Vector3.new(2.8, 0.25, 2.8), at(c, x, y + 0.3 + 0.125, z), C(40, 40, 50), M.Metal)
			local glow = ghost(part(c, "SlotGlow", Vector3.new(3.2, 0.12, 3.2), at(c, x, y + 0.3 + 0.06, z), if c.Tier >= 3 then S.Accent else S.Accent2, if c.Tier >= 3 then NEON else S.AccentMat))
			glow.Parent = pad
			table.insert(c.Pads, pad)
		end
	end

	-- props: camera + light per tier
	local camX = cx + w / 2 - 2
	if c.Tier == 1 then
		-- tripod camera made of sticks, lantern
		for _, a in { 0, 2.1, 4.2 } do
			local leg = part(c, "TripodLeg", Vector3.new(0.2, 4, 0.2), at(c, camX + math.cos(a) * 0.6, y + 2.1, -13 + math.sin(a) * 0.6) * CFrame.Angles(math.sin(a) * 0.25, 0, -math.cos(a) * 0.25), S.Trim, M.Wood)
			ghost(leg)
		end
		box(c, "Camera", camX - 0.6, y + 4, -13.6, camX + 0.6, y + 4.9, -12.4, C(40, 36, 32), SMOOTH)
		bulb(c, cx - w / 2 + 1.5, y + WALL_H - 2.5, -16, 0.9, 22)
	elseif c.Tier == 2 then
		column(c, "LampStand", camX, y + 0.3, -13, 0.4, 5, S.Metal, M.Metal)
		box(c, "Camera", camX - 0.7, y + 5.3, -13.7, camX + 0.7, y + 6.3, -12.3, C(30, 30, 30), M.Metal)
		box(c, "Desk", cx - 3, y + 0.3, -18, cx + 3, y + 2.8, -16.5, S.Rail, S.RailMat)
		bulb(c, cx, y + WALL_H - 1.8, -22, 1, 24)
	elseif c.Tier == 3 then
		for _, sx in { -1, 1 } do
			local x = cx + sx * (w / 2 - 2)
			column(c, "SoftboxStand", x, y + 0.3, -16, 0.3, 6, S.Trim, M.Metal)
			ghost(box(c, "Softbox", x - 1.2, y + 6, -16.6, x + 1.2, y + 8, -15.6, C(245, 248, 255), NEON))
		end
		box(c, "Monitor", cx - 2, y + 2.5, -15.4, cx + 2, y + 4.8, -15, C(20, 22, 26), SMOOTH)
		bulb(c, cx, y + WALL_H - 1.5, -22, 0.8, 26)
	else
		-- neon ring light + LED floor
		local ring = ghost(part(c, "RingLight", Vector3.new(0.3, 5, 5), at(c, camX, y + 6, -15) * CFrame.Angles(0, math.pi / 2, 0), S.Accent2, NEON, Enum.PartType.Cylinder))
		ring.Transparency = 0.15
		column(c, "RingStand", camX, y + 0.3, -15, 0.3, 3.4, S.Trim, M.Metal)
		box(c, "Monitor", cx - 3, y + 2.5, -15.4, cx + 3, y + 5.5, -15, C(10, 10, 20), NEON).Color = C(30, 20, 70)
		bulb(c, cx, y + WALL_H - 1.5, -22, 0.8, 28)
	end
end

for id, r in ROOMS do
	B[id] = function(c: Ctx)
		local piece = (c :: any).Piece
		local slotsArr = piece and piece.Slots
		local n = if slotsArr then slotsArr[math.min(c.Tier, #slotsArr)] else 2
		room(c, id, n)
	end
	local _ = r
end

-- yard annex: a small shed (opening on side `openX`: -1 opens to -X, 1 to +X, 0 to +Z)
local function shed(c: Ctx, cx: number, cz: number, w: number, d: number, h: number, open: number, title: string)
	local S = c.S
	local x0, x1, z0, z1 = cx - w / 2, cx + w / 2, cz - d / 2, cz + d / 2
	box(c, "Floor", x0, 0, z0, x1, 0.4, z1, S.Floor, S.FloorMat)
	if open ~= -1 then
		box(c, "WallL", x0, 0.4, z0, x0 + 0.6, h, z1, S.Wall, S.WallMat)
	end
	if open ~= 1 then
		box(c, "WallR", x1 - 0.6, 0.4, z0, x1, h, z1, S.Wall, S.WallMat)
	end
	box(c, "WallBack", x0 + 0.6, 0.4, z0, x1 - 0.6, h, z0 + 0.6, S.Wall, S.WallMat)
	if open ~= 0 then
		box(c, "WallFront", x0 + 0.6, 0.4, z1 - 0.6, x1 - 0.6, h, z1, S.Wall, S.WallMat)
	end
	-- roof
	if c.Tier <= 2 then
		box(c, "Roof", x0 - 0.8, h, z0 - 0.8, x1 + 0.8, h + 0.6, z1 + 0.8, S.Roof, S.RoofMat)
		box(c, "RoofTop", x0, h + 0.6, z0 + d * 0.2, x1, h + 1.4, z1 - d * 0.2, S.Roof, S.RoofMat)
	else
		box(c, "Roof", x0 - 0.4, h, z0 - 0.4, x1 + 0.4, h + 0.5, z1 + 0.4, S.Roof, S.RoofMat)
		if c.Tier >= 4 then
			ghost(box(c, "RoofNeon", x0 - 0.5, h + 0.1, z1 + 0.35, x1 + 0.5, h + 0.35, z1 + 0.5, S.Accent, NEON))
		end
	end
	-- sign above the opening
	local sx, sz, face, size
	if open == -1 then
		sx, sz, face, size = x0 - 0.2, cz, Enum.NormalId.Left, Vector3.new(0.3, 1.6, math.min(d - 1, 9))
	elseif open == 1 then
		sx, sz, face, size = x1 + 0.2, cz, Enum.NormalId.Right, Vector3.new(0.3, 1.6, math.min(d - 1, 9))
	else
		sx, sz, face, size = cx, z1 + 0.2, FRONT, Vector3.new(math.min(w - 1, 9), 1.6, 0.3)
	end
	local sign = part(c, "Sign", size, at(c, sx, h - 1, sz), S.SignBg, S.TrimMat)
	text(sign, face, title, S.Text)
	if c.Tier >= 3 then
		addLight(sign, S.Light, 12, 0.6)
	end
end

function B.garage(c: Ctx)
	local S = c.S
	shed(c, 38, 22, 14, 10, 9, -1, "🚗 GARAGE")
	-- car lift / tools
	box(c, "Lift", 36, 0.4, 19.5, 42, 0.9, 24.5, S.Metal, M.DiamondPlate)
	box(c, "ToolWall", 43.8, 2, 18.5, 44.3, 6, 25.5, if c.Tier >= 4 then S.Accent2 else S.Trim, if c.Tier >= 4 then NEON else S.TrimMat)
	if c.Tier >= 3 then
		ghost(box(c, "Hazard", 31.1, 0.42, 17.6, 31.9, 0.46, 26.4, C(255, 196, 30), SMOOTH))
	end
	bulb(c, 38, 7.5, 22, 0.8, 16)
end

function B.armory(c: Ctx)
	local S = c.S
	shed(c, -38, 22, 12, 10, 9, 1, "🔫 ARMORY")
	for i = 0, 3 do
		local z = 18.5 + i * 2
		box(c, "Rack", -43.4, 1.5, z - 0.3, -42.8, 6, z + 0.3, S.Trim, S.TrimMat)
		box(c, "Gun", -42.8, 3 + (i % 2) * 1.5, z - 0.15, -41.4, 3.4 + (i % 2) * 1.5, z + 0.15, if c.Tier >= 4 then S.Accent2 else C(40, 40, 44), if c.Tier >= 4 then NEON else M.Metal)
	end
	box(c, "AmmoCrate", -40, 0.4, 24, -37, 2, 26, if c.Tier == 1 then C(120, 90, 50) else S.Metal, if c.Tier == 1 then M.Wood else M.Metal)
	bulb(c, -38, 7.5, 22, 0.8, 16)
end

function B.gym(c: Ctx)
	local S = c.S
	local cx, cz = -27, 22
	box(c, "Mat", cx - 3, 0, cz - 3, cx + 3, 0.3, cz + 3, if c.Tier >= 4 then C(20, 18, 32) else S.Rug, if c.Tier >= 4 then SMOOTH else S.RugMat)
	if c.Tier == 1 then
		-- log barbell on wooden stands
		for _, sx in { -1.5, 1.5 } do
			box(c, "Stand", cx + sx - 0.2, 0.3, cz - 0.2, cx + sx + 0.2, 2.5, cz + 0.2, S.Trim, M.Wood)
		end
		part(c, "LogBar", Vector3.new(5, 0.5, 0.5), at(c, cx, 2.7, cz), S.Trim, M.Wood, Enum.PartType.Cylinder)
		for _, sx in { -2.2, 2.2 } do
			part(c, "Stone", Vector3.new(0.6, 1.6, 1.6), at(c, cx + sx, 2.7, cz), C(120, 120, 118), M.Slate, Enum.PartType.Cylinder)
		end
	else
		-- bench + barbell + (tier 3+) treadmill
		box(c, "Bench", cx - 0.6, 0.3, cz - 2, cx + 0.6, 1.4, cz + 1, S.Trim, S.TrimMat)
		part(c, "Bar", Vector3.new(5, 0.25, 0.25), at(c, cx, 2.6, cz), S.Metal, M.Metal, Enum.PartType.Cylinder)
		for _, sx in { -2.2, 2.2 } do
			part(c, "Plate", Vector3.new(0.4, 1.6, 1.6), at(c, cx + sx, 2.6, cz), if c.Tier >= 4 then S.Accent2 else C(30, 30, 30), if c.Tier >= 4 then NEON else M.Metal, Enum.PartType.Cylinder)
		end
		if c.Tier >= 3 then
			box(c, "Treadmill", cx - 2.6, 0.3, cz + 1.6, cx + 2.6, 0.9, cz + 2.8, C(30, 32, 36), M.Metal)
			ghost(box(c, "TreadGlow", cx - 2.4, 0.9, cz + 1.8, cx + 2.4, 0.95, cz + 2.6, S.Accent, NEON))
		end
	end
	local post = column(c, "SignPost", cx - 3, 0, cz - 3, 0.35, 4.2, S.Trim, S.TrimMat)
	local sign = part(c, "Sign", Vector3.new(4, 1.2, 0.25), at(c, cx - 1.2, 4.6, cz - 3), S.SignBg, S.TrimMat)
	text(sign, FRONT, "🏋️ GYM", S.Text)
	local _ = post
end

function B.servers(c: Ctx)
	local S = c.S
	shed(c, 40, 8, 10, 8, 8, 0, "🖥️ SERVERS")
	for i = 0, 2 do
		local x = 37 + i * 3
		local rack = box(c, "Rack", x - 1, 0.4, 5, x + 1, 6.2, 6.6, if c.Tier == 1 then C(110, 80, 50) else C(28, 30, 36), if c.Tier == 1 then M.Wood else M.Metal)
		local _ = rack
		for j = 0, 3 do
			local led = ghost(box(c, "Led", x - 0.8, 1.2 + j * 1.3, 6.6, x + 0.8, 1.45 + j * 1.3, 6.7, if c.Tier >= 4 then (j % 2 == 0 and S.Accent or S.Accent2) else (if c.Tier == 1 then C(255, 200, 120) else C(90, 255, 120)), NEON))
			local _ = led
		end
	end
	if c.Tier >= 3 then
		for i = 0, 2 do
			box(c, "Vent", 36 + i * 3, 8.5, 5, 37.6 + i * 3, 9.6, 6.6, S.Metal, M.DiamondPlate)
		end
	end
end

function B.generator(c: Ctx)
	local S = c.S
	local cx, cz = 28, 8
	box(c, "Pad", cx - 3, 0, cz - 3, cx + 3, 0.4, cz + 3, S.Floor, S.FloorMat)
	if c.Tier == 1 then
		-- hand-crank dynamo + barrels
		box(c, "Dynamo", cx - 1.5, 0.4, cz - 1, cx + 1.5, 2.4, cz + 1, C(110, 80, 50), M.Wood)
		part(c, "Wheel", Vector3.new(0.3, 3, 3), at(c, cx + 1.8, 2, cz), S.Trim, M.Wood, Enum.PartType.Cylinder)
		column(c, "Barrel", cx - 2, 0.4, cz + 2, 1.4, 2, C(120, 84, 46), M.Wood)
	elseif c.Tier == 2 then
		-- stone furnace with chimney
		box(c, "Furnace", cx - 2, 0.4, cz - 2, cx + 2, 3.6, cz + 2, S.Rail, M.Cobblestone)
		box(c, "Chimney", cx + 0.6, 3.6, cz - 1.4, cx + 1.8, 7, cz - 0.2, S.Trim, M.Brick)
		ghost(box(c, "Fire", cx - 1, 0.9, cz + 2, cx + 1, 2.2, cz + 2.08, C(255, 120, 30), NEON))
	elseif c.Tier == 3 then
		box(c, "Diesel", cx - 2.4, 0.4, cz - 1.6, cx + 2.4, 3.4, cz + 1.6, C(60, 120, 70), M.Metal)
		column(c, "Exhaust", cx + 1.6, 3.4, cz - 1, 0.6, 2.4, S.Metal, M.Metal)
		ghost(box(c, "Stripe", cx - 2.45, 2.6, cz - 1.65, cx + 2.45, 2.9, cz + 1.65, S.Accent2, SMOOTH))
	else
		-- fusion core in a cage
		local core = ghost(ball(c, "Core", cx, 2.8, cz, 2.4, S.Accent, NEON))
		addLight(core, S.Accent, 16, 1)
		for _, a in { 0, 1.57, 3.14, 4.71 } do
			box(c, "Cage", cx + math.cos(a) * 1.8 - 0.15, 0.4, cz + math.sin(a) * 1.8 - 0.15, cx + math.cos(a) * 1.8 + 0.15, 5, cz + math.sin(a) * 1.8 + 0.15, S.Trim, M.Metal)
		end
		ghost(column(c, "CageRing", cx, 5, cz, 4, 0.3, S.Accent2, NEON))
	end
	local sign = part(c, "Sign", Vector3.new(5, 1, 0.25), at(c, cx, 0.9, cz + 3.15), S.SignBg, S.TrimMat)
	text(sign, FRONT, "🔋 GENERATOR", S.Text)
end

function B.loading(c: Ctx)
	local S = c.S
	local x0, x1, z0, z1 = -19.5, 19.5, 12, 26
	local h = 10
	for _, x in { x0, x1 } do
		for _, z in { z0, z1 } do
			if c.Tier == 2 then
				box(c, "Pillar", x - 0.8, 0, z - 0.8, x + 0.8, h, z + 0.8, S.Rail, S.RailMat)
			else
				column(c, "Post", x, 0, z, if c.Tier == 1 then 0.9 else 0.7, h, S.Trim, S.TrimMat)
			end
		end
	end
	for _, z in { z0, z1 } do
		box(c, "Beam", x0 - 0.5, h - 0.8, z - 0.35, x1 + 0.5, h, z + 0.35, S.Trim, S.TrimMat)
	end
	if c.Tier == 1 then
		-- pergola slats
		for x = x0, x1, 3 do
			box(c, "Slat", x - 0.2, h, z0 - 0.6, x + 0.2, h + 0.4, z1 + 0.6, S.Trim, M.Wood)
		end
	elseif c.Tier == 2 then
		box(c, "Canopy", x0 - 0.8, h, z0 - 0.8, x1 + 0.8, h + 0.6, z1 + 0.8, S.Roof, S.RoofMat)
	else
		trans(box(c, "Canopy", x0 - 0.8, h, z0 - 0.8, x1 + 0.8, h + 0.3, z1 + 0.8, if c.Tier >= 4 then C(60, 30, 120) else C(170, 210, 235), M.Glass), 0.45)
		if c.Tier >= 4 then
			ghost(box(c, "CanopyNeon", x0 - 0.9, h + 0.3, z1 + 0.6, x1 + 0.9, h + 0.5, z1 + 0.9, S.Accent, NEON))
			ghost(box(c, "CanopyNeon2", x0 - 0.9, h + 0.3, z0 - 0.9, x1 + 0.9, h + 0.5, z0 - 0.6, S.Accent2, NEON))
		end
	end
	local sign = part(c, "Sign", Vector3.new(12, 1.8, 0.3), at(c, 0, h - 1.8, z1 + 0.5), S.SignBg, S.TrimMat)
	text(sign, FRONT, "📦 LOADING BAY", S.Text)
	for _, x in { -10, 10 } do
		bulb(c, x, h - 1.4, (z0 + z1) / 2, 0.8, 18)
	end
end

function B.lights(c: Ctx)
	local S = c.S
	-- yard lamp posts
	for _, p in { { -46, 14 }, { 46, 14 }, { -46, -1 }, { 46, -1 }, { -7, 28 }, { 7, 28 } } do
		local x, z = p[1], p[2]
		if c.Tier == 1 then
			column(c, "Pole", x, 0, z, 0.6, 9, S.Trim, M.Wood)
			box(c, "Arm", x - 0.2, 8.6, z - 0.2, x + 0.2, 9, z + 0.2, S.Trim, M.Wood)
			box(c, "Lantern", x - 0.5, 7.4, z - 0.5, x + 0.5, 8.6, z + 0.5, C(60, 44, 30), SMOOTH)
			bulb(c, x, 8, z, 0.7, 20)
		elseif c.Tier == 2 then
			box(c, "Pole", x - 0.4, 0, z - 0.4, x + 0.4, 10, z + 0.4, S.Metal, M.Metal)
			box(c, "LampCage", x - 0.7, 10, z - 0.7, x + 0.7, 11.4, z + 0.7, S.Accent, M.Metal)
			bulb(c, x, 10.7, z, 0.9, 22)
		elseif c.Tier == 3 then
			box(c, "Pole", x - 0.3, 0, z - 0.3, x + 0.3, 12, z + 0.3, S.Trim, M.Metal)
			local flood = ghost(box(c, "Flood", x - 1.2, 11.6, z - 0.4, x + 1.2, 12.6, z + 0.4, C(245, 248, 255), NEON))
			addLight(flood, S.Light, 28, 0.8)
		else
			column(c, "Pole", x, 0, z, 0.5, 11, S.Trim, M.Metal)
			ghost(column(c, "PoleNeon", x, 0.5, z, 0.62, 9, S.Accent, NEON)).Transparency = 0.5
			bulb(c, x, 11.6, z, 1.6, 22)
		end
	end
	-- facade lanterns hung under the ground-floor lintel
	for _, x in { -22, 0, 22 } do
		bulb(c, x, LEVEL[1] + WALL_H - 2.2, Z1 + 1.2, 0.8, 18)
		box(c, "Hanger", x - 0.08, LEVEL[1] + WALL_H - 1.8, Z1 + 1.12, x + 0.08, LEVEL[1] + WALL_H - 1, Z1 + 1.28, S.Trim, S.TrimMat)
	end
end

function B.sign(c: Ctx)
	local S = c.S
	local y0 = ROOF_Y + 0.4
	for _, x in { -12, 12 } do
		box(c, "SignPost", x - 0.4, ROOF_Y - 0.5, -9.9, x + 0.4, y0 + 1, -9.1, S.Trim, S.TrimMat)
	end
	local board = box(c, "SignBoard", -16, y0 + 1, -9.8, 16, y0 + 8, -9.2, S.SignBg, if c.Tier == 2 then S.RailMat else S.TrimMat)
	if c.Tier >= 4 then
		for _, y in { y0 + 0.9, y0 + 8.1 } do
			ghost(box(c, "SignNeon", -16.2, y - 0.15, -9.25, 16.2, y + 0.15, -9.05, S.Accent2, NEON))
		end
	elseif c.Tier == 3 then
		addLight(board, S.Light, 20, 0.7)
	end
	local sg = Instance.new("SurfaceGui")
	sg.Face = FRONT
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 25
	sg.LightInfluence = 0.15
	sg.Parent = board
	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Size = UDim2.fromScale(1, 0.5)
	title.Text = string.upper(c.OwnerName) .. "'S STUDIO"
	title.TextScaled = true
	title.Font = Enum.Font.FredokaOne
	title.TextColor3 = S.Text
	title.TextStrokeTransparency = 0.3
	title.Parent = sg
	local star = Instance.new("TextLabel")
	star.BackgroundTransparency = 1
	star.Position = UDim2.fromScale(0, 0.52)
	star.Size = UDim2.fromScale(1, 0.44)
	star.Text = "Your influencer here!"
	star.TextScaled = true
	star.Font = Enum.Font.GothamBlack
	star.TextColor3 = Color3.fromRGB(255, 214, 70)
	star.TextStrokeTransparency = 0.3
	star.Parent = sg
	c.SignLabel = star
end

function B.antenna(c: Ctx)
	local S = c.S
	local x, z = 24, -30
	local y = ROOF_Y
	if c.Tier == 1 then
		column(c, "Pole", x, y, z, 0.6, 12, S.Trim, M.Wood)
		part(c, "Dish", Vector3.new(0.4, 3, 3), at(c, x, y + 10, z + 0.6) * CFrame.Angles(0, math.pi / 2, 0), C(170, 170, 160), M.Metal, Enum.PartType.Cylinder)
		bulb(c, x, y + 12.4, z, 0.6, 10)
	elseif c.Tier == 2 then
		box(c, "Base", x - 1.5, y, z - 1.5, x + 1.5, y + 5, z + 1.5, S.Rail, S.RailMat)
		column(c, "Mast", x, y + 5, z, 0.6, 12, S.Metal, M.Metal)
		for _, h in { 9, 13 } do
			box(c, "Crossbar", x - 2, y + h, z - 0.15, x + 2, y + h + 0.3, z + 0.15, S.Metal, M.Metal)
		end
		bulb(c, x, y + 17.4, z, 0.7, 12)
	elseif c.Tier == 3 then
		local H = 20
		for _, o in { { -1.5, -1.5 }, { 1.5, -1.5 }, { -1.5, 1.5 }, { 1.5, 1.5 } } do
			box(c, "Leg", x + o[1] - 0.2, y, z + o[2] - 0.2, x + o[1] + 0.2, y + H, z + o[2] + 0.2, S.Trim, M.Metal)
		end
		for h = 3, H, 4 do
			box(c, "Brace", x - 1.7, y + h, z - 1.7, x + 1.7, y + h + 0.25, z + 1.7, S.Metal, M.Metal).Transparency = 0
		end
		part(c, "Dish", Vector3.new(0.5, 5, 5), at(c, x, y + 14, z + 2.2) * CFrame.Angles(0, math.pi / 2, 0), C(230, 232, 236), M.Metal, Enum.PartType.Cylinder)
		ghost(ball(c, "Beacon", x, y + H + 0.6, z, 1, C(255, 40, 40), NEON))
	else
		local H = 26
		column(c, "Tower", x, y, z, 1.6, H, S.Trim, M.Metal)
		for i, h in { 8, 14, 20 } do
			ghost(column(c, "Ring", x, y + h, z, 5 - i, 0.3, if i % 2 == 0 then S.Accent2 else S.Accent, NEON))
		end
		local top = ghost(ball(c, "Beacon", x, y + H + 1, z, 2, S.Accent2, NEON))
		addLight(top, S.Accent2, 30, 1)
	end
end

function B.entrance(c: Ctx)
	local S = c.S
	local ez = 30
	local H = ({ 9, 11, 13, 15 })[c.Tier]
	local W = 24
	for _, sx in { -1, 1 } do
		local x = sx * (W / 2 - 1)
		if c.Tier == 1 then
			column(c, "GatePost", x, 0, ez, 1.6, H, S.Trim, M.Wood)
			-- open wooden door leaf swung into the yard
			box(c, "DoorLeaf", x - 0.25, 0.3, ez - 5.6, x + 0.25, H - 2.5, ez - 0.8, S.Wall, M.WoodPlanks)
		elseif c.Tier == 2 then
			box(c, "GatePillar", x - 1.3, 0, ez - 1.3, x + 1.3, H, ez + 1.3, S.Rail, S.RailMat)
			box(c, "PillarCap", x - 1.6, H, ez - 1.6, x + 1.6, H + 0.8, ez + 1.6, S.Trim, S.TrimMat)
			bulb(c, x, H + 1.5, ez, 1, 14)
		elseif c.Tier == 3 then
			box(c, "GateFrame", x - 0.8, 0, ez - 0.8, x + 0.8, H, ez + 0.8, S.Trim, M.Metal)
			for i = 0, math.floor(H / 2) - 1 do
				ghost(box(c, "Hazard", x - 0.82, 0.5 + i * 2, ez - 0.82, x + 0.82, 1.5 + i * 2, ez + 0.82, if i % 2 == 0 then S.Accent2 else C(25, 25, 25), SMOOTH))
			end
		else
			box(c, "GatePillar", x - 1, 0, ez - 1.25, x + 1, H, ez + 1.25, S.Trim, M.Metal)
			ghost(box(c, "PillarNeon", x - 0.2, 0.5, ez + 1.25, x + 0.2, H - 0.5, ez + 1.4, S.Accent, NEON))
			local cap = ghost(ball(c, "Cap", x, H + 0.7, ez, 1.4, S.Accent2, NEON))
			addLight(cap, S.Accent2, 10, 0.7)
			for i = 1, 4 do
				ghost(box(c, "LaserEmitter", x - 0.15, i * (H - 2) / 5, ez - 0.1, x + 0.15, i * (H - 2) / 5 + 0.3, ez + 0.1, C(255, 0, 60), NEON))
			end
		end
	end
	-- top beam with the lock label
	local beam = box(c, "GateBeam", -W / 2 + 2, H - 1.6, ez - 0.9, W / 2 - 2, H, ez + 0.9, if c.Tier == 2 then S.Rail else S.Trim, if c.Tier == 2 then S.RailMat else S.TrimMat)
	text(beam, FRONT, "🔒 " .. string.upper(({ "WOODEN GATE", "STONE GATE", "STEEL GATE", "LASER GATE" })[c.Tier]), S.Text)
end

function B.fence(c: Ctx)
	local S = c.S
	local hx, hz, ez = 48, 42, 30
	local H = ({ 5, 6, 8, 10 })[c.Tier]
	local gap = 14
	local left, right, back = -hx + 0.55, hx - 0.55, -hz + 0.55
	local function seg(ax: number, az: number, bx: number, bz: number)
		local len = math.sqrt((bx - ax) ^ 2 + (bz - az) ^ 2)
		if len < 0.5 then
			return
		end
		local cf = c.Frame * CFrame.lookAt(Vector3.new((ax + bx) / 2, 0, (az + bz) / 2), Vector3.new(bx, 0, bz))
		local function along(name: string, w: number, h: number, y: number, color: Color3, mat: Enum.Material): BasePart
			return part(c, name, Vector3.new(w, h, len), cf * CFrame.new(0, y, 0), color, mat)
		end
		if c.Tier == 1 then
			-- palisade: planks wall + top rail
			along("Palisade", 0.5, H, H / 2, S.Wall, M.WoodPlanks)
			along("TopRail", 0.8, 0.4, H - 0.8, S.Trim, M.Wood)
			along("LowRail", 0.8, 0.4, 1, S.Trim, M.Wood)
		elseif c.Tier == 2 then
			along("StoneWall", 1.2, H, H / 2, S.Wall, M.Cobblestone)
			along("Coping", 1.6, 0.5, H + 0.25, S.Rail, S.RailMat)
		elseif c.Tier == 3 then
			along("Plinth", 0.9, 0.8, 0.4, S.Trim, M.Concrete)
			local mesh = along("Mesh", 0.3, H - 0.8, 0.8 + (H - 0.8) / 2, C(170, 176, 184), M.DiamondPlate)
			mesh.Transparency = 0.55
			along("TopBar", 0.5, 0.35, H, S.Trim, M.Metal)
		else
			along("Plinth", 0.9, 0.5, 0.45, S.Trim, M.Metal)
			local panel = along("FencePanel", 0.45, H - 0.7, 0.7 + (H - 0.7) / 2, C(255, 40, 140), M.ForceField)
			panel.Transparency = 0.7
			ghost(along("TopRail", 0.65, 0.28, H + 0.14, S.Accent, NEON))
			for _, y in { 2.5, 5, 7.5 } do
				ghost(along("LaserBar", 0.22, 0.18, y, S.Accent2, NEON))
			end
		end
		-- posts
		local n = math.max(1, math.floor(len / 12))
		for i = 0, n do
			local px = ax + (bx - ax) * i / n
			local pz = az + (bz - az) * i / n
			if c.Tier == 1 then
				column(c, "Post", px, 0, pz, 1, H + 0.8, S.Trim, M.Wood)
			elseif c.Tier == 2 then
				box(c, "Post", px - 0.9, 0, pz - 0.9, px + 0.9, H + 0.9, pz + 0.9, S.Rail, S.RailMat)
			else
				box(c, "Post", px - 0.6, 0, pz - 0.6, px + 0.6, H + 0.5, pz + 0.6, S.Trim, M.Metal)
				if c.Tier >= 4 then
					ghost(box(c, "PostCap", px - 0.72, H + 0.5, pz - 0.72, px + 0.72, H + 0.85, pz + 0.72, S.Accent, NEON))
				end
			end
		end
	end
	seg(left, ez, left, back)
	seg(left, back, right, back)
	seg(right, back, right, ez)
	seg(left, ez, -gap, ez)
	seg(gap, ez, right, ez)
end

function B.turret(c: Ctx)
	local S = c.S
	local x, z = 24, 27
	local H: number
	local head: BasePart
	if c.Tier == 1 then
		-- wooden watchtower with a crossbow
		H = 9
		for _, o in { { -1.2, -1.2 }, { 1.2, -1.2 }, { -1.2, 1.2 }, { 1.2, 1.2 } } do
			column(c, "Leg", x + o[1], 0, z + o[2], 0.5, H - 1, S.Trim, M.Wood)
		end
		box(c, "Platform", x - 1.8, H - 1, z - 1.8, x + 1.8, H - 0.6, z + 1.8, S.Wall, M.WoodPlanks)
		head = box(c, "Head", x - 0.6, H - 0.6, z - 0.6, x + 0.6, H + 0.4, z + 0.6, S.Trim, M.Wood)
		box(c, "Bow", x - 1.6, H, z - 0.9, x + 1.6, H + 0.25, z - 0.7, S.Trim, M.Wood)
	elseif c.Tier == 2 then
		H = 10
		box(c, "Tower", x - 1.8, 0, z - 1.8, x + 1.8, H - 1, z + 1.8, S.Wall, M.Cobblestone)
		for _, o in { { -1.5, -1.5 }, { 1.5, -1.5 }, { -1.5, 1.5 }, { 1.5, 1.5 } } do
			box(c, "Merlon", x + o[1] - 0.4, H - 1, z + o[2] - 0.4, x + o[1] + 0.4, H, z + o[2] + 0.4, S.Rail, S.RailMat)
		end
		head = ball(c, "Head", x, H - 0.2, z, 1.8, C(40, 40, 44), M.Metal)
	elseif c.Tier == 3 then
		H = 10
		column(c, "Base", x, 0, z, 3.4, 1, S.Trim, M.DiamondPlate)
		column(c, "Column", x, 1, z, 1.4, H - 2.5, S.Metal, M.Metal)
		head = box(c, "Head", x - 1.2, H - 1.8, z - 1.2, x + 1.2, H, z + 1.2, C(60, 66, 76), M.Metal)
	else
		H = 11
		column(c, "Base", x, 0, z, 5, 1, C(40, 40, 45), M.DiamondPlate)
		ghost(column(c, "Glow", x, 0.55, z, 5.3, 0.3, C(255, 60, 60), NEON))
		column(c, "Column", x, 1, z, 1.6, H - 2.5, S.Trim, M.Metal)
		head = ball(c, "Head", x, H - 1, z, 3, C(50, 50, 55), M.Metal)
		local eye = ghost(ball(c, "Eye", x, H - 0.6, z - 1.4, 0.7, C(255, 60, 60), NEON))
		addLight(eye, C(255, 60, 60), 8, 0.8)
	end
	head.Name = "TurretHead"
	-- barrel in front of the head; PlotService re-aims both (barrel = head * BarrelOffset)
	local barrel = ghost(part(c, "TurretBarrel", Vector3.new(0.5, 0.5, 2.4), head.CFrame * CFrame.new(0, 0, -1.6), C(30, 30, 30), M.Metal))
	c.TurretHead = head
	c.TurretBarrel = barrel
end

----------------------------------------------------------------------
-- Public
----------------------------------------------------------------------
local HEIGHT: { [string]: number } = {
	foundation = 2, walls = 12, floor1 = 14, floor2 = 14, roof = 8, sign = 8, antenna = 20,
	garage = 10, armory = 10, servers = 9, generator = 6, loading = 11, lights = 11, gym = 5,
	entrance = 14, fence = 8, turret = 11,
}
local CENTER: { [string]: Vector3 } = {
	foundation = Vector3.new(0, 1, -22), walls = Vector3.new(0, 6, -25), floor1 = Vector3.new(0, 18, -22),
	floor2 = Vector3.new(0, 30, -22), roof = Vector3.new(0, 38, -25), sign = Vector3.new(0, 41, -9),
	antenna = Vector3.new(24, 44, -30), garage = Vector3.new(38, 4, 22), armory = Vector3.new(-38, 4, 22),
	servers = Vector3.new(40, 4, 8), generator = Vector3.new(28, 2, 8), loading = Vector3.new(0, 9, 19),
	lights = Vector3.new(0, 6, 10), gym = Vector3.new(-27, 2, 22), entrance = Vector3.new(0, 6, 30),
	fence = Vector3.new(0, 3, 0), turret = Vector3.new(24, 6, 27),
}

-- Builds one piece at one tier. `piece` = BasePlan piece (for room slot counts).
function BaseBuilder.Build(piece: any, tier: number, frame: CFrame, ownerName: string): Built
	local model = Instance.new("Model")
	model.Name = "Base_" .. tostring(piece.Id)
	model:SetAttribute("BuildingId", piece.Id)
	model:SetAttribute("Tier", tier)
	local t = math.clamp(tier, 1, #BaseBuilder.Styles)
	local c: any = {
		Frame = frame,
		Model = model,
		Tier = t,
		S = BaseBuilder.Styles[t],
		OwnerName = ownerName,
		Pads = {},
		TurretHead = nil,
		SignLabel = nil,
		Piece = piece,
	}
	local fn = B[piece.Id]
	if fn then
		fn(c)
	end
	local r = ROOMS[piece.Id]
	local center = CENTER[piece.Id] or (r and Vector3.new((r.X0 + r.X1) / 2, LEVEL[r.Level] + 4, -24)) or Vector3.zero
	return {
		Model = model,
		Pads = c.Pads,
		TurretHead = c.TurretHead,
		TurretBarrel = c.TurretBarrel,
		SignLabel = c.SignLabel,
		Height = HEIGHT[piece.Id] or 11,
		Center = center,
	}
end

BaseBuilder.Rooms = ROOMS

return BaseBuilder
