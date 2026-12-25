--!strict
-- BaseBuilder (v2): neon geometry of the player base (rules and prices: Shared/BasePlan.luau).
--
-- Plot-local space (same as PlotService): origin = plot Base top centre, +Z = towards the gate (Z 30).
-- All numbers here are DESIGN UNITS: the world is BasePlan.Scale (1.5) times bigger (at/sub/part/cn scale).
--   HQ tower      X -16..16, Z -40..-20, floors every 10 studs (slabs at y 0 / 10 / 20 / 30, roof 40).
--   Studio pods   X -43..-33 / 33..43 (3 per side), wings X -75..-65 / 65..75.
--   Garages       X 32..44, Z 2..14 / 16..28.   Back deck lots Z -68..-56.   Corner lots X 57..75.
-- Every circle (BasePlan.Stations) stays clear: models never stand on a station.
--
-- Layered upgrades: BuildLevel(id, level) builds ONLY what that level adds (one Model per level),
-- so buying a level makes just the new parts rise. Composite upgrades (walls/towers/lasers, street
-- lamps, neon floors) depend on the land size and are rebuilt whole: BuildComposite(key).
local BaseBuilder = {}

local BasePlan = require(game:GetService("ReplicatedStorage").Shared.BasePlan)
-- Every coordinate and size below is in "design units"; at() / sub() / part() multiply them by S,
-- so the whole base is S times bigger in the world than the numbers in this file.
local S = BasePlan.Scale
BaseBuilder.Scale = S

local NEON = Enum.Material.Neon
local SMOOTH = Enum.Material.SmoothPlastic
local GLASS = Enum.Material.Glass
local METALM = Enum.Material.Metal
local FRONT = Enum.NormalId.Back -- the face looking at local +Z

local function C(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local K = {
	Body = C(24, 22, 40),
	Body2 = C(38, 34, 60),
	Floor = C(30, 28, 48),
	Tile = C(40, 36, 64),
	Metal = C(78, 82, 104),
	Glass = C(120, 210, 255),
	Dark = C(12, 10, 22),
	Cyan = C(0, 220, 255),
	Pink = C(255, 60, 200),
	Purple = C(170, 80, 255),
	Gold = C(255, 200, 40),
	Green = C(80, 255, 140),
	Red = C(255, 60, 80),
	Orange = C(255, 140, 40),
	White = C(240, 245, 255),
	Blue = C(70, 130, 255),
	Water = C(0, 170, 255),
}
BaseBuilder.Colors = K

export type Built = {
	Model: Model,
	Pads: { { Part: BasePart, CF: CFrame } },
	TurretHead: BasePart?,
	TurretBarrel: BasePart?,
}

-- c = { Frame, Model, Out = { Pads, TurretHead, TurretBarrel }, Base, Owner }
type Ctx = any

----------------------------------------------------------------------
-- Part helpers (coordinates are local to c.Frame)
----------------------------------------------------------------------
local function at(c: Ctx, x: number, y: number, z: number): CFrame
	return c.Frame * CFrame.new(x * S, y * S, z * S)
end

-- scaled offset (use after a rotation: at(...) * CFrame.Angles(...) * cn(0, 1, 0))
local function cn(x: number, y: number, z: number): CFrame
	return CFrame.new(x * S, y * S, z * S)
end

local function part(c: Ctx, name: string, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material?, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	if shape then
		p.Shape = shape
	end
	p.Size = size * S
	p.CFrame = cf
	p.Color = color
	p.Material = mat or SMOOTH
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if mat == NEON or p.Size.X * p.Size.Y * p.Size.Z <= 4 then
		p.CastShadow = false
	end
	p.Parent = c.Model
	return p
end

local function ghost(p: BasePart): BasePart
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	return p
end

-- solid box from two corners
local function bx(c: Ctx, name: string, x0: number, y0: number, z0: number, x1: number, y1: number, z1: number, color: Color3, mat: Enum.Material?): Part
	local size = Vector3.new(math.max(0.05, math.abs(x1 - x0)), math.max(0.05, math.abs(y1 - y0)), math.max(0.05, math.abs(z1 - z0)))
	return part(c, name, size, at(c, (x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), color, mat)
end

-- glowing, non-colliding box
local function nb(c: Ctx, x0: number, y0: number, z0: number, x1: number, y1: number, z1: number, color: Color3): BasePart
	return ghost(bx(c, "Neon", x0, y0, z0, x1, y1, z1, color, NEON))
end

local function gl(c: Ctx, x0: number, y0: number, z0: number, x1: number, y1: number, z1: number, t: number?): Part
	local p = bx(c, "Glass", x0, y0, z0, x1, y1, z1, K.Glass, GLASS)
	p.Transparency = t or 0.55
	p.CastShadow = false
	return p
end

-- vertical cylinder standing on (x, y, z)
local function cyl(c: Ctx, name: string, x: number, y: number, z: number, d: number, h: number, color: Color3, mat: Enum.Material?): Part
	return part(c, name, Vector3.new(h, d, d), at(c, x, y + h / 2, z) * CFrame.Angles(0, 0, math.pi / 2), color, mat, Enum.PartType.Cylinder)
end

-- disc / cylinder whose axis points along local Z (faces the front)
local function cylZ(c: Ctx, name: string, x: number, y: number, z: number, d: number, len: number, color: Color3, mat: Enum.Material?): Part
	return part(c, name, Vector3.new(len, d, d), at(c, x, y, z) * CFrame.Angles(0, math.pi / 2, 0), color, mat, Enum.PartType.Cylinder)
end

-- cylinder along local X
local function cylX(c: Ctx, name: string, x: number, y: number, z: number, d: number, len: number, color: Color3, mat: Enum.Material?): Part
	return part(c, name, Vector3.new(len, d, d), at(c, x, y, z), color, mat, Enum.PartType.Cylinder)
end

local function ball(c: Ctx, name: string, x: number, y: number, z: number, d: number, color: Color3, mat: Enum.Material?): Part
	return part(c, name, Vector3.new(d, d, d), at(c, x, y, z), color, mat, Enum.PartType.Ball)
end

local function lamp(p: BasePart, color: Color3, range: number, brightness: number)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = math.min(60, range * S)
	l.Brightness = brightness
	l.Shadows = false
	l.Parent = p
end

local function glowBall(c: Ctx, x: number, y: number, z: number, d: number, color: Color3, range: number?): BasePart
	local b = ghost(ball(c, "Glow", x, y, z, d, color, NEON))
	if range then
		lamp(b, color, range, 0.8)
	end
	return b
end

-- horizontal ring (in the XZ plane)
local function ringY(c: Ctx, x: number, y: number, z: number, r: number, thick: number, color: Color3, segs: number)
	local seg = (2 * math.pi * r / segs) * 1.08
	for i = 0, segs - 1 do
		local a = (i / segs) * 2 * math.pi
		ghost(part(c, "Ring", Vector3.new(thick, thick, seg), at(c, x + r * math.cos(a), y, z + r * math.sin(a)) * CFrame.Angles(0, -a, 0), color, NEON))
	end
end

-- vertical ring facing local +Z (in the XY plane); a0/a1 = arc in radians (default full circle)
local function ringZ(c: Ctx, x: number, y: number, z: number, r: number, thick: number, color: Color3, segs: number, a0: number?, a1: number?, mat: Enum.Material?)
	local from, to = a0 or 0, a1 or 2 * math.pi
	local seg = ((to - from) * r / segs) * 1.1
	for i = 0, segs - 1 do
		local a = from + (i + 0.5) / segs * (to - from)
		local p = part(c, "Ring", Vector3.new(seg, thick, thick), at(c, x + r * math.cos(a), y + r * math.sin(a), z) * CFrame.Angles(0, 0, a + math.pi / 2), color, mat or NEON)
		if (mat or NEON) == NEON then
			ghost(p)
		end
	end
end

local function surfaceText(p: BasePart, face: Enum.NormalId, str: string, color: Color3, font: Enum.Font?): TextLabel
	local sg = Instance.new("SurfaceGui")
	sg.Face = face
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 25
	sg.LightInfluence = 0
	sg.Brightness = 2
	sg.Parent = p
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	t.Text = str
	t.TextScaled = true
	t.Font = font or Enum.Font.FredokaOne
	t.TextColor3 = color
	t.TextStrokeTransparency = 0.4
	t.Parent = sg
	return t
end

-- sign board facing +Z with a neon frame
local function board(c: Ctx, x0: number, y0: number, x1: number, y1: number, z: number, str: string, color: Color3, frame: Color3?)
	local b = bx(c, "SignBoard", x0, y0, z - 0.4, x1, y1, z, K.Dark, SMOOTH)
	surfaceText(b, FRONT, str, color)
	local f = frame or color
	nb(c, x0 - 0.2, y1, z - 0.45, x1 + 0.2, y1 + 0.25, z + 0.05, f)
	nb(c, x0 - 0.2, y0 - 0.25, z - 0.45, x1 + 0.2, y0, z + 0.05, f)
	nb(c, x0 - 0.25, y0, z - 0.45, x0, y1, z + 0.05, f)
	nb(c, x1, y0, z - 0.45, x1 + 0.25, y1, z + 0.05, f)
	return b
end

-- influencer slot pad (top at y + 0.25)
local function pad(c: Ctx, x: number, y: number, z: number, color: Color3)
	local p = bx(c, "SlotPad", x - 1.7, y, z - 1.7, x + 1.7, y + 0.25, z + 1.7, K.Body2, METALM)
	ghost(bx(c, "SlotGlow", x - 1.95, y, z - 1.95, x + 1.95, y + 0.12, z + 1.95, color, NEON))
	table.insert(c.Out.Pads, { Part = p, CF = at(c, x, y + 0.25, z) })
end

-- ramp whose top surface goes from (xa, ya) to (xb, yb) along X at depth z
local function rampX(c: Ctx, xa: number, ya: number, xb: number, yb: number, z: number, width: number, color: Color3): Part
	local dx, dy = xb - xa, yb - ya
	local len = math.sqrt(dx * dx + dy * dy)
	local ang = math.atan2(dy, dx)
	local mid = at(c, (xa + xb) / 2, (ya + yb) / 2, z) * CFrame.Angles(0, 0, ang) * cn(0, -0.3, 0)
	return part(c, "Ramp", Vector3.new(len, 0.6, width), mid, color, METALM)
end

-- ramp along Z
local function rampZ(c: Ctx, za: number, ya: number, zb: number, yb: number, x: number, width: number, color: Color3): Part
	local dz, dy = zb - za, yb - ya
	local len = math.sqrt(dz * dz + dy * dy)
	local ang = math.atan2(dy, dz)
	local mid = at(c, x, (ya + yb) / 2, (za + zb) / 2) * CFrame.Angles(-ang, 0, 0) * cn(0, -0.3, 0)
	return part(c, "Ramp", Vector3.new(width, 0.6, len), mid, color, METALM)
end

-- a sub context with its own local frame (rot = yaw; local +Z of a lot faces its circle)
local function sub(c: Ctx, x: number, z: number, rot: number, y: number?): Ctx
	return { Frame = c.Frame * cn(x, y or 0, z) * CFrame.Angles(0, rot, 0), Model = c.Model, Out = c.Out, Base = c.Base, Owner = c.Owner }
end

local FACE_PX = math.pi / 2 -- local +Z -> world +X
local FACE_NX = -math.pi / 2 -- local +Z -> world -X
local FACE_PZ = 0

local function lvlOf(c: Ctx, id: string): number
	local v = c.Base and c.Base[id]
	return if type(v) == "number" then v else 0
end

-- simple car silhouette, front = local +Z
local function car(c: Ctx, x: number, y: number, z: number, color: Color3, glow: Color3)
	bx(c, "CarBody", x - 1.6, y + 0.7, z - 3.2, x + 1.6, y + 1.8, z + 3.2, color, SMOOTH)
	gl(c, x - 1.3, y + 1.8, z - 1.6, x + 1.3, y + 2.7, z + 1.2, 0.35)
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			cylX(c, "Wheel", x + sx * 1.6, y + 0.65, z + sz * 2.1, 1.3, 0.5, K.Dark, SMOOTH)
		end
	end
	nb(c, x - 1.5, y + 0.35, z - 3, x + 1.5, y + 0.45, z + 3, glow)
	nb(c, x - 1.4, y + 1.2, z + 3.2, x - 0.6, y + 1.5, z + 3.3, K.White)
	nb(c, x + 0.6, y + 1.2, z + 3.2, x + 1.4, y + 1.5, z + 3.3, K.White)
end

----------------------------------------------------------------------
-- Land (base expansion)
----------------------------------------------------------------------
export type Rect = { X0: number, X1: number, Z0: number, Z1: number, Name: string }

-- walled land rects for an expansion level (front line at Z = 30, the gate line)
function BaseBuilder.Land(expandLevel: number): { Rect }
	local out: { Rect } = { { X0 = -48, X1 = 48, Z0 = -42, Z1 = 30, Name = "Base" } }
	if expandLevel >= 1 then
		table.insert(out, { X0 = -84, X1 = -48, Z0 = -42, Z1 = 30, Name = "West" })
	end
	if expandLevel >= 2 then
		table.insert(out, { X0 = 48, X1 = 84, Z0 = -42, Z1 = 30, Name = "East" })
	end
	if expandLevel >= 3 then
		table.insert(out, { X0 = -48, X1 = 48, Z0 = -70, Z1 = -42, Name = "Back" })
	end
	if expandLevel >= 4 then
		table.insert(out, { X0 = -84, X1 = -48, Z0 = -70, Z1 = -42, Name = "CornerW" })
		table.insert(out, { X0 = 48, X1 = 84, Z0 = -70, Z1 = -42, Name = "CornerE" })
	end
	return out
end

local function landOwned(expandLevel: number, x: number, z: number): boolean
	for _, r in BaseBuilder.Land(expandLevel) do
		if x > r.X0 and x < r.X1 and z > r.Z0 and z < r.Z1 then
			return true
		end
	end
	return false
end

-- outer boundary segments of the land: { A = Vector2-like {x,z}, B = ..., Out = outward normal {x,z} }
local function landEdges(expandLevel: number): { any }
	local edges = {}
	for _, r in BaseBuilder.Land(expandLevel) do
		local sides = {
			{ r.X0, r.Z0, r.X1, r.Z0, 0, -1 }, -- back
			{ r.X0, r.Z1, r.X1, r.Z1, 0, 1 }, -- front
			{ r.X0, r.Z0, r.X0, r.Z1, -1, 0 }, -- left
			{ r.X1, r.Z0, r.X1, r.Z1, 1, 0 }, -- right
		}
		for _, s in sides do
			local mx, mz = (s[1] + s[3]) / 2, (s[2] + s[4]) / 2
			if not landOwned(expandLevel, mx + s[5] * 1, mz + s[6] * 1) then
				-- the front edge of the main plot has the gate opening
				if s[6] == 1 and r.Name == "Base" then
					table.insert(edges, { X0 = s[1], Z0 = s[2], X1 = -14.5, Z1 = s[4], NX = 0, NZ = 1 })
					table.insert(edges, { X0 = 14.5, Z0 = s[2], X1 = s[3], Z1 = s[4], NX = 0, NZ = 1 })
				else
					table.insert(edges, { X0 = s[1], Z0 = s[2], X1 = s[3], Z1 = s[4], NX = s[5], NZ = s[6] })
				end
			end
		end
	end
	return edges
end

local function landBounds(expandLevel: number): (number, number, number, number)
	local x0, x1, z0, z1 = math.huge, -math.huge, math.huge, -math.huge
	for _, r in BaseBuilder.Land(expandLevel) do
		x0 = math.min(x0, r.X0)
		x1 = math.max(x1, r.X1)
		z0 = math.min(z0, r.Z0)
		z1 = math.max(z1, r.Z1)
	end
	return x0, x1, z0, z1
end

----------------------------------------------------------------------
-- Layered builders: L[id](c, level) builds only that level
----------------------------------------------------------------------
local L: { [string]: (Ctx, number) -> () } = {}

-- HQ tower ------------------------------------------------------------
local TX0, TX1, TZ0, TZ1 = -16, 16, -40, -20

local function towerShell(c: Ctx, base: number, accent: Color3)
	-- columns, back + side walls of one storey (slab under it already exists)
	for _, x in { TX0, TX1 - 1.2 } do
		for _, z in { TZ0, TZ1 - 1.2 } do
			bx(c, "Column", x, base + 0.4, z, x + 1.2, base + 9.6, z + 1.2, K.Metal, METALM)
		end
	end
	bx(c, "BackWall", TX0, base + 0.4, TZ0, TX1, base + 9.6, TZ0 + 0.6, K.Body)
	bx(c, "SideWall", TX0, base + 0.4, TZ0, TX0 + 0.6, base + 9.6, TZ1 - 1.2, K.Body)
	bx(c, "SideWall", TX1 - 0.6, base + 0.4, TZ0, TX1, base + 9.6, TZ1 - 1.2, K.Body)
	-- side window strips
	for _, sx in { -1, 1 } do
		local wx = if sx < 0 then TX0 - 0.05 else TX1 + 0.05
		gl(c, wx - 0.05, base + 3, TZ0 + 3, wx + 0.05, base + 7.5, TZ1 - 3, 0.3)
		nb(c, wx - 0.1, base + 8.2, TZ0 + 1, wx + 0.1, base + 8.5, TZ1 - 1, accent)
	end
	nb(c, TX0 - 0.1, base + 0.4, TZ1 - 0.1, TX0 + 0.25, base + 9.6, TZ1 + 0.1, accent)
	nb(c, TX1 - 0.25, base + 0.4, TZ1 - 0.1, TX1 + 0.1, base + 9.6, TZ1 + 0.1, accent)
end

local function towerFacade(c: Ctx, base: number, door: boolean)
	local z0, z1 = TZ1 - 0.4, TZ1 - 0.05
	if door then
		gl(c, TX0 + 1.2, base + 0.4, z0, -3, base + 9.6, z1, 0.45)
		gl(c, 3, base + 0.4, z0, TX1 - 1.2, base + 9.6, z1, 0.45)
		bx(c, "DoorHeader", -3, base + 7, z0, 3, base + 9.6, z1, K.Body2)
		-- door frame
		nb(c, -3.3, base + 0.4, z1 - 0.1, -3, base + 7.2, z1 + 0.15, K.Pink)
		nb(c, 3, base + 0.4, z1 - 0.1, 3.3, base + 7.2, z1 + 0.15, K.Pink)
		nb(c, -3.3, base + 7, z1 - 0.1, 3.3, base + 7.3, z1 + 0.15, K.Pink)
	else
		gl(c, TX0 + 1.2, base + 0.4, z0, TX1 - 1.2, base + 9.6, z1, 0.45)
	end
	for x = -12, 12, 4 do
		if not door or math.abs(x) > 4 then
			nb(c, x - 0.12, base + 0.4, z1 - 0.05, x + 0.12, base + 9.6, z1 + 0.1, K.Cyan)
		end
	end
end

local function slab(c: Ctx, y: number, edge: Color3)
	bx(c, "Slab", TX0, y - 0.4, TZ0, TX1, y + 0.4, TZ1, K.Body2)
	nb(c, TX0 - 0.1, y - 0.15, TZ1 - 0.05, TX1 + 0.1, y + 0.15, TZ1 + 0.15, edge)
end

L.main = function(c, lvl)
	if lvl == 1 then
		bx(c, "Floor", TX0, 0, TZ0, TX1, 0.4, TZ1, K.Body2)
		nb(c, TX0 - 0.2, 0, TZ1, TX1 + 0.2, 0.3, TZ1 + 0.3, K.Cyan)
		for _, x in { TX0, TX1 - 1.2 } do
			for _, z in { TZ0, TZ1 - 1.2 } do
				bx(c, "Column", x, 0.4, z, x + 1.2, 9.6, z + 1.2, K.Metal, METALM)
			end
		end
		nb(c, TX0 - 0.1, 0.4, TZ1 - 0.1, TX0 + 0.25, 9.6, TZ1 + 0.1, K.Cyan)
		nb(c, TX1 - 0.25, 0.4, TZ1 - 0.1, TX1 + 0.1, 9.6, TZ1 + 0.1, K.Cyan)
		-- reception desk
		bx(c, "Desk", -4, 0.4, -31, 4, 1.6, -29.5, K.Body)
		nb(c, -4, 1.6, -29.6, 4, 1.75, -29.4, K.Pink)
	elseif lvl == 2 then
		bx(c, "BackWall", TX0 + 1.2, 0.4, TZ0, TX1 - 1.2, 9.6, TZ0 + 0.6, K.Body)
		bx(c, "SideWall", TX0, 0.4, TZ0 + 1.2, TX0 + 0.6, 9.6, TZ1 - 1.2, K.Body)
		bx(c, "SideWall", TX1 - 0.6, 0.4, TZ0 + 1.2, TX1, 9.6, TZ1 - 1.2, K.Body)
		for _, sx in { -1, 1 } do
			local wx = if sx < 0 then TX0 - 0.05 else TX1 + 0.05
			gl(c, wx - 0.05, 3, TZ0 + 3, wx + 0.05, 7.5, TZ1 - 3, 0.3)
			nb(c, wx - 0.1, 8.2, TZ0 + 1, wx + 0.1, 8.5, TZ1 - 1, K.Cyan)
		end
		-- back wall screen
		local s = bx(c, "WallScreen", -8, 2.5, TZ0 + 0.6, 8, 7.5, TZ0 + 0.8, K.Dark)
		surfaceText(s, FRONT, "WELCOME TO THE HQ", K.Cyan)
	elseif lvl == 3 then
		towerFacade(c, 0, true)
	elseif lvl == 4 then
		slab(c, 10, K.Pink)
		for x = -10, 10, 10 do
			glowBall(c, x, 9, -30, 0.9, K.White, 18)
		end
		nb(c, TX0 + 0.7, 0.42, TZ0 + 1, TX1 - 0.7, 0.5, TZ0 + 1.4, K.Purple)
	elseif lvl == 5 then
		-- entrance canopy + HQ logo
		gl(c, -6, 8, TZ1, 6, 8.4, -16.5, 0.35)
		nb(c, -6.2, 8.4, -16.7, 6.2, 8.7, -16.4, K.Cyan)
		for _, x in { -5.6, 5.6 } do
			cyl(c, "CanopyPost", x, 0, -17, 0.5, 8, K.Metal, METALM)
			nb(c, x - 0.1, 0.4, -16.8, x + 0.1, 8, -16.6, K.Pink)
		end
		local logo = bx(c, "HQLogo", -3, 8.7, -17.2, 3, 10, -16.7, K.Dark)
		surfaceText(logo, FRONT, "★ HQ ★", K.Gold)
		nb(c, -8, 0.4, TZ1 + 0.1, 8, 0.48, -17, K.Pink).Transparency = 0.3
	end
end

local function floorBuilder(n: number, accent: Color3)
	local base = (n - 1) * 10
	return function(c: Ctx, lvl: number)
		if lvl == 1 then
			towerShell(c, base, accent)
		elseif lvl == 2 then
			towerFacade(c, base, false)
			slab(c, base + 10, accent)
		elseif lvl == 3 then
			for _, sx in { -1, 1 } do
				nb(c, sx * 16.05 - 0.15, base + 0.6, TZ0, sx * 16.05 + 0.15, base + 0.9, TZ1, accent)
			end
			nb(c, TX0, base + 9.2, TZ1, TX1, base + 9.4, TZ1 + 0.25, accent)
			-- floor number hologram on the side
			local tag = bx(c, "FloorTag", TX1 + 0.05, base + 3, -24, TX1 + 0.3, base + 7, -21.5, K.Dark)
			surfaceText(tag, Enum.NormalId.Right, tostring(n), accent)
			glowBall(c, 0, base + 9, -30, 0.8, K.White, 16)
		end
	end
end
L.floor2 = floorBuilder(2, K.Pink)
L.floor3 = floorBuilder(3, K.Purple)
L.floor4 = floorBuilder(4, K.Gold)

L.sign = function(c, lvl)
	local owner = tostring(c.Owner or "")
	if lvl == 1 then
		local b = bx(c, "NeonSign", -9, 10.6, -21.2, 9, 13.4, -20.6, K.Dark)
		surfaceText(b, FRONT, string.upper(owner) .. " STUDIOS", K.Cyan)
		for _, x in { -7, 7 } do
			bx(c, "SignArm", x - 0.2, 10.4, -21, x + 0.2, 10.7, -20.2, K.Metal, METALM)
		end
	elseif lvl == 2 then
		nb(c, -9.3, 13.4, -21.3, 9.3, 13.7, -20.9, K.Pink)
		nb(c, -9.3, 10.3, -21.3, 9.3, 10.6, -20.9, K.Pink)
		nb(c, -9.3, 10.3, -21.3, -9, 13.7, -20.9, K.Pink)
		nb(c, 9, 10.3, -21.3, 9.3, 13.7, -20.9, K.Pink)
	elseif lvl == 3 then
		for _, x in { -11, 11 } do
			local b = ghost(bx(c, "SignStar", x - 1, 11, -21.2, x + 1, 13, -20.8, K.Gold, NEON))
			b.CFrame = b.CFrame * CFrame.Angles(0, 0, math.pi / 4)
			lamp(b, K.Gold, 12, 0.8)
		end
	elseif lvl == 4 then
		for i = -8, 8, 2 do
			glowBall(c, i, 13.9, -21.1, 0.45, if i % 4 == 0 then K.Cyan else K.Pink)
		end
		local spot = glowBall(c, 0, 9.5, -21.8, 0.7, K.White)
		lamp(spot, K.Cyan, 20, 1.2)
	end
end

L.autodoors = function(c, _lvl)
	for _, sx in { -1, 1 } do
		local panel = gl(c, sx * 1.55 - 1.45, 0.4, -20.35, sx * 1.55 + 1.45, 6.9, -20.1, 0.25)
		panel.CanCollide = false
		nb(c, sx * 1.55 - 1.45, 0.4, -20.1, sx * 1.55 - 1.3, 6.9, -20.0, K.Cyan)
		nb(c, sx * 1.55 + 1.3, 0.4, -20.1, sx * 1.55 + 1.45, 6.9, -20.0, K.Cyan)
	end
	local sensor = nb(c, -1, 7.4, -19.95, 1, 7.6, -19.8, K.Green)
	lamp(sensor, K.Green, 8, 0.6)
end

L.elevator = function(c, lvl)
	local x0, x1, z0, z1 = -20, -16, -34, -30
	local ranges = { { 0, 20 }, { 20, 30 }, { 30, 42 } }
	local r = ranges[lvl]
	if lvl == 1 then
		bx(c, "ShaftBase", x0 - 0.3, 0, z0 - 0.3, x1, 0.4, z1 + 0.3, K.Body2)
		local cab = gl(c, x0 + 0.4, 0.4, z0 + 0.4, x1 - 0.4, 4, z1 - 0.4, 0.2)
		cab.Color = K.Cyan
		nb(c, x0 + 0.4, 4, z0 + 0.4, x1 - 0.4, 4.2, z1 - 0.4, K.Cyan)
	end
	gl(c, x0, r[1], z0, x1, r[2], z1, 0.7).CanCollide = false
	for _, x in { x0, x1 - 0.3 } do
		for _, z in { z0, z1 - 0.3 } do
			nb(c, x, r[1], z, x + 0.3, r[2], z + 0.3, K.Cyan)
		end
	end
	if lvl == 3 then
		bx(c, "ShaftCap", x0 - 0.4, 42, z0 - 0.4, x1 + 0.4, 43, z1 + 0.4, K.Body2)
		glowBall(c, (x0 + x1) / 2, 43.6, (z0 + z1) / 2, 1, K.Cyan, 14)
	end
end

L.bridges = function(c, lvl)
	local function bridge(xa: number, xb: number, z: number, ya: number, yb: number, col: Color3)
		rampX(c, xa, ya, xb, yb, z, 3, K.Body2)
		local dx = xb - xa
		local len = math.abs(dx)
		local steps = math.max(2, math.floor(len / 4))
		for _, sz in { -1, 1 } do
			for i = 0, steps do
				local t = i / steps
				local x = xa + dx * t
				local y = ya + (yb - ya) * t
				ghost(cyl(c, "RailPost", x, y, z + sz * 1.4, 0.2, 1.1, K.Metal, METALM))
			end
			-- glowing rail: a thin neon ramp above the deck edge
			local rail = rampX(c, xa, ya + 1.2, xb, yb + 1.2, z + sz * 1.4, 0.15, col)
			rail.Material = NEON
			rail.Size = Vector3.new(rail.Size.X, 0.15 * S, 0.15 * S)
			ghost(rail)
		end
	end
	if lvl == 1 then
		bridge(-16, -33, -38, 10.4, 8.6, K.Cyan)
	elseif lvl == 2 then
		bridge(16, 33, -38, 10.4, 8.6, K.Pink)
	elseif lvl == 3 then
		bridge(-16, -33, -24.5, 10.4, 8.6, K.Purple)
		bridge(16, 33, -24.5, 10.4, 8.6, K.Purple)
		for _, x in { -24.5, 24.5 } do
			ringZ(c, x, 9.6, -38, 2.4, 0.25, K.Gold, 8, 0, math.pi)
		end
	end
end

L.stairs = function(c, _lvl)
	local x0, x1 = 16.4, 19.4
	local n = 14
	local rise = 10.4 / n
	for i = 0, n - 1 do
		local zf = -21 - i
		local top = (i + 1) * rise
		bx(c, "Step", x0, 0, zf - 1, x1, top, zf, K.Body2)
		nb(c, x0, top - 0.12, zf - 0.05, x1, top + 0.02, zf + 0.06, if i % 2 == 0 then K.Cyan else K.Pink)
	end
	bx(c, "Landing", x0, 0, -36.4, x1, 10.4, -35, K.Body2)
	nb(c, x1, 10.2, -36.4, x1 + 0.1, 10.5, -21, K.Cyan)
end

L.extelev = function(c, _lvl)
	for _, x in { -10, 10 } do
		local tube = cyl(c, "LiftTube", x, 0, -41.6, 3.2, 44, K.Glass, GLASS)
		tube.Transparency = 0.7
		tube.CanCollide = false
		local cap = ghost(cyl(c, "LiftCapsule", x, 14, -41.6, 2.6, 3, K.Pink, NEON))
		lamp(cap, K.Pink, 12, 0.8)
		for _, y in { 0, 44 } do
			cyl(c, "LiftRing", x, y, -41.6, 3.8, 0.6, K.Metal, METALM)
		end
	end
end

-- Rooms inside the tower (x0..x1, floor top y = base + 0.4)
local function roomBuilder(n: number, x0: number, x1: number, items: { (Ctx, number, number, number, number) -> () })
	local base = (n - 1) * 10
	return function(c: Ctx, lvl: number)
		local fn = items[lvl]
		if fn then
			fn(c, x0, x1, base + 0.4, (x0 + x1) / 2)
		end
	end
end

local function sofa(c: Ctx, x: number, y: number, z: number, w: number, col: Color3, faceZ: number)
	bx(c, "Sofa", x - w / 2, y, z - 1, x + w / 2, y + 1, z + 1, col)
	local bz = z - faceZ * 1
	bx(c, "SofaBack", x - w / 2, y, bz - 0.4, x + w / 2, y + 2.2, bz + 0.4, col)
	nb(c, x - w / 2, y + 0.05, z + faceZ * 1, x + w / 2, y + 0.2, z + faceZ * 1.1, K.Gold)
end

L.salon = roomBuilder(2, -15.4, -0.5, {
	function(c, x0, x1, y, cx)
		nb(c, x0 + 2, y, -36, x1 - 2, y + 0.06, -24, K.Purple).Transparency = 0.4
		sofa(c, cx, y, -36, 8, C(90, 40, 140), 1)
	end,
	function(c, _x0, _x1, y, cx)
		sofa(c, cx - 4.5, y, -29, 4, C(90, 40, 140), 1)
		bx(c, "Table", cx - 1.5, y, -31, cx + 1.5, y + 1, -28, K.Dark)
		nb(c, cx - 1.5, y + 1, -31, cx + 1.5, y + 1.1, -28, K.Gold)
	end,
	function(c, _x0, _x1, y, cx)
		for _, x in { cx - 4, cx + 4 } do
			nb(c, x - 2, y + 3, -39.35, x + 2, y + 7, -39.25, if x < cx then K.Pink else K.Cyan)
		end
	end,
	function(c, _x0, _x1, y, cx)
		ringY(c, cx, y + 8.3, -30, 2, 0.25, K.Gold, 12)
		glowBall(c, cx, y + 8, -30, 1, K.White, 18)
	end,
	function(c, _x0, _x1, y, cx)
		local s = bx(c, "VIPSign", cx - 3, y + 5, -39.3, cx + 3, y + 8, -39.2, K.Dark)
		surfaceText(s, FRONT, "VIP", K.Gold)
		for i = 0, 3 do
			cyl(c, "Glass", cx + 4, y + 1 + i * 0.6, -26, 2.4 - i * 0.5, 0.5, K.Gold, NEON)
		end
	end,
})

L.party = roomBuilder(2, 0.5, 15.4, {
	function(c, x0, _x1, y, _cx)
		for i = 0, 3 do
			for j = 0, 3 do
				local col = if (i + j) % 2 == 0 then K.Pink else K.Cyan
				nb(c, x0 + 2 + i * 2.8, y, -34 + j * 2.8, x0 + 4.6 + i * 2.8, y + 0.08, -31.4 + j * 2.8, col)
			end
		end
	end,
	function(c, _x0, _x1, y, cx)
		bx(c, "DJBooth", cx - 3, y, -39.2, cx + 3, y + 2.2, -37, K.Body)
		nb(c, cx - 3, y + 2.2, -37.2, cx + 3, y + 2.4, -36.9, K.Pink)
		cyl(c, "Deck", cx - 1.5, y + 2.2, -38.1, 1.2, 0.2, K.Dark)
		cyl(c, "Deck", cx + 1.5, y + 2.2, -38.1, 1.2, 0.2, K.Dark)
	end,
	function(c, x0, x1, y, _cx)
		for _, x in { x0 + 1.5, x1 - 1.5 } do
			bx(c, "Speaker", x - 1, y, -39, x + 1, y + 4, -37, K.Dark)
			cylZ(c, "Cone", x, y + 2.8, -36.95, 1.4, 0.1, K.Purple, NEON)
			cylZ(c, "Cone", x, y + 1.1, -36.95, 1, 0.1, K.Purple, NEON)
		end
	end,
	function(c, _x0, _x1, y, cx)
		local disco = ball(c, "DiscoBall", cx, y + 7.8, -30, 1.8, K.White, Enum.Material.Foil)
		lamp(disco, K.Pink, 22, 1)
		bx(c, "Cable", cx - 0.05, y + 8.6, -30.05, cx + 0.05, y + 9.2, -29.95, K.Metal)
	end,
	function(c, _x0, _x1, y, cx)
		for i, col in { K.Green, K.Red, K.Cyan, K.Pink } do
			local b = nb(c, cx - 0.06, y + 1, -32, cx + 0.06, y + 1.12, -23, col)
			b.CFrame = at(c, cx, y + 5, -30) * CFrame.Angles(0.5, i * 0.8, 0)
			b.Size = Vector3.new(0.1, 0.1, 9) * S
		end
	end,
})

L.gaming = roomBuilder(3, -15.4, -0.5, {
	function(c, x0, _x1, y, _cx)
		for i = 0, 2 do
			local x = x0 + 2.5 + i * 4.6
			bx(c, "Desk", x - 1.8, y, -38.6, x + 1.8, y + 1.2, -36.8, K.Body)
			nb(c, x - 1.8, y + 1.2, -36.9, x + 1.8, y + 1.3, -36.7, if i == 1 then K.Purple else K.Green)
		end
	end,
	function(c, x0, _x1, y, _cx)
		for i = 0, 2 do
			local x = x0 + 2.5 + i * 4.6
			local m = bx(c, "Monitor", x - 1.4, y + 1.4, -38.5, x + 1.4, y + 3, -38.3, K.Dark)
			nb(c, x - 1.3, y + 1.5, -38.3, x + 1.3, y + 2.9, -38.25, if i % 2 == 0 then K.Cyan else K.Green)
			m.Name = "Monitor"
		end
	end,
	function(c, x0, _x1, y, _cx)
		for i = 0, 2 do
			local x = x0 + 2.5 + i * 4.6
			bx(c, "Chair", x - 0.8, y, -35.6, x + 0.8, y + 1, -34, K.Dark)
			bx(c, "ChairBack", x - 0.8, y + 1, -34.4, x + 0.8, y + 3, -34, K.Purple, NEON)
		end
	end,
	function(c, x0, _x1, y, _cx)
		for i = 0, 1 do
			local x = x0 + 3 + i * 5
			bx(c, "Arcade", x - 1.2, y, -25, x + 1.2, y + 4.2, -23, K.Body2)
			nb(c, x - 0.9, y + 2.2, -22.95, x + 0.9, y + 3.6, -22.9, if i == 0 then K.Pink else K.Cyan)
			nb(c, x - 1.2, y + 4.2, -25, x + 1.2, y + 4.4, -23, K.Gold)
		end
	end,
	function(c, _x0, _x1, y, cx)
		local s = bx(c, "BigScreen", cx - 6, y + 4, -39.35, cx + 6, y + 8.6, -39.2, K.Dark)
		surfaceText(s, FRONT, "GG 🎮 WIN", K.Green)
		nb(c, cx - 6.2, y + 8.6, -39.4, cx + 6.2, y + 8.8, -39.1, K.Purple)
	end,
})

L.restaurant = roomBuilder(3, 0.5, 15.4, {
	function(c, x0, x1, y, _cx)
		bx(c, "Counter", x0 + 1, y, -36, x1 - 1, y + 1.6, -34.6, K.Body)
		nb(c, x0 + 1, y + 1.6, -34.8, x1 - 1, y + 1.75, -34.5, K.Orange)
	end,
	function(c, x0, _x1, y, _cx)
		for i = 0, 2 do
			local x = x0 + 2.5 + i * 4.8
			cyl(c, "Table", x, y, -26, 2.4, 1.3, K.Dark)
			cyl(c, "TableTop", x, y + 1.3, -26, 2.6, 0.12, K.Orange, NEON)
			for _, dz in { -1.8, 1.8 } do
				cyl(c, "Stool", x, y, -26 + dz, 0.9, 0.9, K.Metal, METALM)
			end
		end
	end,
	function(c, x0, x1, y, _cx)
		bx(c, "Kitchen", x0 + 1, y, -39.4, x1 - 1, y + 2.5, -37.8, K.Metal, METALM)
		for i = 0, 3 do
			glowBall(c, x0 + 3 + i * 3.4, y + 2.7, -38.6, 0.5, K.Orange)
		end
	end,
	function(c, _x0, _x1, y, cx)
		local s = bx(c, "Menu", cx - 4, y + 4, -39.35, cx + 4, y + 7.5, -39.2, K.Dark)
		surfaceText(s, FRONT, "🍔 MENU 🍟", K.Orange)
		glowBall(c, cx, y + 8.8, -30, 0.9, K.Gold, 18)
	end,
	function(c, _x0, x1, y, _cx)
		-- giant burger sign
		local bx0 = x1 - 3
		cyl(c, "Bun", bx0, y + 5, -21.6, 3, 0.8, K.Orange)
		cyl(c, "Patty", bx0, y + 5.8, -21.6, 3.1, 0.4, C(90, 40, 20))
		cyl(c, "Lettuce", bx0, y + 6.2, -21.6, 3.2, 0.2, K.Green, NEON)
		ball(c, "BunTop", bx0, y + 6.5, -21.6, 3, K.Orange)
	end,
})

-- Rooftop (roof top y = 40.4)
local RY = 40.4
L.roofvip = function(c, lvl)
	if lvl == 1 then
		for _, e in { { TX0, TZ0, TX1, TZ0 + 0.2 }, { TX0, TZ1 - 0.2, TX1, TZ1 }, { TX0, TZ0, TX0 + 0.2, TZ1 }, { TX1 - 0.2, TZ0, TX1, TZ1 } } do
			gl(c, e[1], RY, e[2], e[3], RY + 1.3, e[4], 0.5)
			nb(c, e[1], RY + 1.3, e[2], e[3], RY + 1.5, e[4], K.Gold)
		end
		sofa(c, -9, RY, -36, 8, C(120, 40, 160), 1)
		sofa(c, -9, RY, -24.5, 8, C(120, 40, 160), -1)
	elseif lvl == 2 then
		for _, x in { -14.5, -3.5 } do
			for _, z in { -37.5, -22.5 } do
				bx(c, "PergolaPost", x - 0.3, RY, z - 0.3, x + 0.3, RY + 5, z + 0.3, K.Metal, METALM)
			end
		end
		nb(c, -14.8, RY + 5, -37.8, -3.2, RY + 5.3, -37.2, K.Purple)
		nb(c, -14.8, RY + 5, -22.8, -3.2, RY + 5.3, -22.2, K.Purple)
		for z = -36, -24, 3 do
			bx(c, "PergolaBeam", -14.8, RY + 5, z - 0.2, -3.2, RY + 5.3, z + 0.2, K.Body2)
		end
		bx(c, "Bar", -15, RY, -32, -13.6, RY + 1.6, -28, K.Body)
		nb(c, -13.7, RY + 1.6, -32, -13.5, RY + 1.75, -28, K.Pink)
	elseif lvl == 3 then
		ringY(c, -9, RY + 7.5, -30, 3, 0.35, K.Gold, 16)
		for i = 0, 4 do
			local a = i / 5 * 2 * math.pi
			glowBall(c, -9 + 3 * math.cos(a), RY + 8.3, -30 + 3 * math.sin(a), 0.7, K.Gold)
		end
		board(c, -6, RY + 1.6, 6, RY + 4, -20.6, "👑 VIP 👑", K.Gold, K.Purple)
	end
end

L.pool = function(c, lvl)
	local x0, x1, z0, z1 = 2, 14, -37, -23
	if lvl == 1 then
		bx(c, "PoolWall", x0, RY, z0, x1, RY + 1, z0 + 0.5, K.White)
		bx(c, "PoolWall", x0, RY, z1 - 0.5, x1, RY + 1, z1, K.White)
		bx(c, "PoolWall", x0, RY, z0, x0 + 0.5, RY + 1, z1, K.White)
		bx(c, "PoolWall", x1 - 0.5, RY, z0, x1, RY + 1, z1, K.White)
		local w = bx(c, "Water", x0 + 0.5, RY, z0 + 0.5, x1 - 0.5, RY + 0.8, z1 - 0.5, K.Water, GLASS)
		w.Transparency = 0.3
		w.CanCollide = false
	elseif lvl == 2 then
		nb(c, x0 + 0.6, RY + 0.02, z0 + 0.6, x1 - 0.6, RY + 0.1, z1 - 0.6, K.Cyan)
		bx(c, "DivingBoard", x1 - 1.5, RY + 1, z0 + 5, x1 + 1.5, RY + 1.3, z0 + 7, K.White)
		for _, x in { x0, x1 } do
			glowBall(c, x, RY + 1.3, z0, 0.6, K.Cyan, 10)
			glowBall(c, x, RY + 1.3, z1, 0.6, K.Cyan, 10)
		end
	elseif lvl == 3 then
		cyl(c, "Jacuzzi", -1, RY, -36, 4, 1, K.White)
		local jw = cyl(c, "JacuzziWater", -1, RY + 0.2, -36, 3.4, 0.85, K.Pink, GLASS)
		jw.Transparency = 0.25
		jw.CanCollide = false
		for _, x in { 3, 13 } do
			cyl(c, "PalmLamp", x, RY, -21.2, 0.3, 4, K.Metal, METALM)
			glowBall(c, x, RY + 4.3, -21.2, 1, K.Green, 10)
		end
	end
end

L.terrace = function(c, lvl)
	local y = 30
	if lvl == 1 then
		bx(c, "TerraceDeck", 16, y - 0.4, -36, 24, y + 0.4, -24, K.Body2)
		for _, z in { -36, -24 } do
			bx(c, "TerraceBrace", 16, y - 4, z - 0.3, 17, y - 0.4, z + 0.3, K.Metal, METALM)
		end
		gl(c, 23.8, y + 0.4, -36, 24, y + 1.6, -24, 0.4)
		gl(c, 16, y + 0.4, -36, 24, y + 1.6, -35.8, 0.4)
		gl(c, 16, y + 0.4, -24.2, 24, y + 1.6, -24, 0.4)
	elseif lvl == 2 then
		nb(c, 16, y - 0.5, -36.1, 24.1, y - 0.4, -23.9, K.Cyan)
		nb(c, 23.8, y + 1.6, -36, 24, y + 1.8, -24, K.Cyan)
		for _, z in { -33, -27 } do
			bx(c, "Lounger", 19, y + 0.4, z - 1, 22.5, y + 1, z + 1, K.White)
		end
	elseif lvl == 3 then
		cyl(c, "Telescope", 22.5, y + 0.4, -30, 0.4, 1.6, K.Metal, METALM)
		local tube = cylX(c, "TelescopeTube", 22.8, y + 2.2, -30, 0.6, 2.4, K.White)
		tube.CFrame = tube.CFrame * CFrame.Angles(0, 0, 0.5)
		for i = 0, 6 do
			glowBall(c, 23.9, y + 2.4, -35.5 + i * 1.8, 0.35, if i % 2 == 0 then K.Gold else K.Pink)
		end
	end
end

L.glassceil = function(c, _lvl)
	for _, x in { TX0 + 0.4, TX1 - 0.4 } do
		for _, z in { TZ0 + 0.4, TZ1 - 0.4 } do
			bx(c, "DomePost", x - 0.3, RY, z - 0.3, x + 0.3, RY + 9, z + 0.3, K.Metal, METALM)
		end
	end
	gl(c, TX0, RY + 9, TZ0, TX1, RY + 9.3, TZ1, 0.65)
	for x = -12, 12, 6 do
		nb(c, x - 0.1, RY + 9.3, TZ0, x + 0.1, RY + 9.4, TZ1, K.Cyan)
	end
	for z = -36, -24, 6 do
		nb(c, TX0, RY + 9.3, z - 0.1, TX1, RY + 9.4, z + 0.1, K.Cyan)
	end
end

L.screen = function(c, _lvl)
	for _, x in { -12, 12 } do
		bx(c, "ScreenPost", x - 0.4, RY, -22, x + 0.4, 51, -21.2, K.Metal, METALM)
	end
	local s = bx(c, "FameScreen", -12, 51, -22, 12, 63, -21.4, K.Dark)
	surfaceText(s, FRONT, "⭐ " .. string.upper(tostring(c.Owner or "")) .. " ⭐\nFAME", K.Gold)
	nb(c, -12.3, 63, -22.1, 12.3, 63.3, -21.3, K.Pink)
	nb(c, -12.3, 50.7, -22.1, 12.3, 51, -21.3, K.Pink)
	nb(c, -12.3, 51, -22.1, -12, 63, -21.3, K.Cyan)
	nb(c, 12, 51, -22.1, 12.3, 63, -21.3, K.Cyan)
end

L.fountain = function(c, _lvl)
	local x, z = 0, -4
	cyl(c, "FountainBasin", x, 0, z, 7, 0.8, K.Body2)
	local water = cyl(c, "FountainWater", x, 0.3, z, 6.2, 0.6, K.Water, GLASS)
	water.Transparency = 0.3
	ringY(c, x, 0.85, z, 3.5, 0.25, K.Cyan, 20)
	local col = cyl(c, "HoloColumn", x, 0.8, z, 1.6, 6, K.Cyan, NEON)
	col.Transparency = 0.55
	ghost(col)
	for i, y in { 2.5, 4.5, 6.5 } do
		ringY(c, x, y, z, 1.2 + i * 0.5, 0.18, if i == 2 then K.Pink else K.Cyan, 14)
	end
	local top = glowBall(c, x, 7.6, z, 1.4, K.Pink, 18)
	top.Transparency = 0.1
end

-- Studio pods ----------------------------------------------------------
local STUDIO: { [string]: any } = {
	studio_basic = { Lot = { -38, -34, FACE_PX }, Title = "STARTER STUDIO", A = K.Cyan, B = K.Pink, Prop = "ringlight" },
	studio_pro = { Lot = { 38, -34, FACE_NX }, Title = "PRO STUDIO", A = K.Blue, B = K.White, Prop = "camera" },
	studio_viral = { Lot = { -38, -21, FACE_PX }, Title = "VIRAL STUDIO", A = K.Pink, B = K.Red, Prop = "heart" },
	studio_shorts = { Lot = { 38, -21, FACE_NX }, Title = "SHORTS STUDIO", A = K.Red, B = K.Cyan, Prop = "phone" },
	studio_live = { Lot = { -38, -8, FACE_PX }, Title = "LIVE STUDIO", A = K.Red, B = K.Gold, Prop = "live" },
	studio_podcast = { Lot = { 38, -8, FACE_NX }, Title = "PODCAST STUDIO", A = K.Orange, B = K.Purple, Prop = "podcast" },
	studio_gaming = { Lot = { -70, -34, FACE_PX }, Title = "GAMING STUDIO", A = K.Green, B = K.Purple, Prop = "gaming" },
	studio_music = { Lot = { -70, -20, FACE_PX }, Title = "MUSIC STUDIO", A = K.Purple, B = K.Cyan, Prop = "music" },
	studio_holo = { Lot = { 70, -34, FACE_NX }, Title = "HOLO STUDIO", A = K.Cyan, B = K.Purple, Prop = "holo" },
	studio_star = { Lot = { 70, -20, FACE_NX }, Title = "STAR STUDIO", A = K.Gold, B = K.Pink, Prop = "star" },
}
BaseBuilder.Studios = STUDIO

-- pod-local: width X -6..6, depth Z -5..5 (front +5 faces the circle), roof top y 8.6
local PROPS: { [string]: { (Ctx, any) -> () } } = {
	ringlight = {
		function(c, t)
			cyl(c, "Stand", 0, 0.6, -3.6, 0.25, 3, K.Metal, METALM)
			ringZ(c, 0, 4.9, -3.6, 1.5, 0.3, t.A, 14)
		end,
		function(c, t)
			for _, x in { -4.6, 4.6 } do
				cyl(c, "Stand", x, 0.6, -3.4, 0.2, 2.6, K.Metal, METALM)
				nb(c, x - 0.8, 3.2, -3.6, x + 0.8, 4.8, -3.2, t.B)
			end
		end,
	},
	camera = {
		function(c, t)
			local s = bx(c, "Backdrop", -5, 0.6, -4.4, 5, 7.4, -4.3, t.A, NEON)
			s.Transparency = 0.35
			ghost(s)
		end,
		function(c, t)
			for _, x in { -4.6, 4.6 } do
				cyl(c, "Tripod", x, 0.6, -3.2, 0.2, 2.6, K.Metal, METALM)
				bx(c, "Softbox", x - 1, 3.2, -3.8, x + 1, 5, -3.2, K.White, NEON)
			end
			bx(c, "Camera", -0.6, 6, -4.3, 0.6, 6.8, -3.4, K.Dark)
			cylZ(c, "Lens", 0, 6.4, -3.3, 0.6, 0.3, t.B, NEON)
		end,
	},
	heart = {
		function(c, t)
			for _, x in { -0.9, 0.9 } do
				ghost(ball(c, "Heart", x, 5.6, -4.2, 2.4, t.A, NEON))
			end
			local tip = nb(c, -1.2, 3.6, -4.3, 1.2, 6, -4.1, t.A)
			tip.CFrame = at(c, 0, 4.6, -4.2) * CFrame.Angles(0, 0, math.pi / 4)
			tip.Size = Vector3.new(2.4, 2.4, 0.3) * S
		end,
		function(c, t)
			for i, x in { -4.4, 4.4 } do
				local b = bx(c, "LikeBox", x - 0.8, 4.5 + i * 0.6, -4.3, x + 0.8, 6.1 + i * 0.6, -4.1, K.Dark)
				surfaceText(b, FRONT, "👍", t.B)
			end
		end,
	},
	phone = {
		function(c, t)
			bx(c, "Phone", -1.6, 1.6, -4.35, 1.6, 7.4, -4.1, K.Dark)
			nb(c, -1.4, 1.8, -4.12, 1.4, 7.2, -4.05, t.A).Transparency = 0.3
			nb(c, -1.8, 7.4, -4.35, 1.8, 7.6, -4.1, t.B)
		end,
		function(c, t)
			for _, x in { -4.4, 4.4 } do
				local b = bx(c, "Clip", x - 0.9, 3, -4.3, x + 0.9, 6.2, -4.1, K.Dark)
				surfaceText(b, FRONT, "▶", t.B)
			end
		end,
	},
	live = {
		function(c, t)
			local b = bx(c, "LiveSign", -2.5, 5.4, -4.35, 2.5, 7, -4.1, K.Dark)
			surfaceText(b, FRONT, "● LIVE", t.A)
			lamp(b, t.A, 10, 0.8)
		end,
		function(c, t)
			cyl(c, "MicStand", -4.5, 0.6, 2.6, 0.18, 3.4, K.Metal, METALM)
			ball(c, "Mic", -4.5, 4.2, 2.6, 0.6, t.B, NEON)
			cyl(c, "MicStand", 4.5, 0.6, 2.6, 0.18, 3.4, K.Metal, METALM)
			ball(c, "Mic", 4.5, 4.2, 2.6, 0.6, t.B, NEON)
		end,
	},
	podcast = {
		function(c, t)
			local b = bx(c, "OnAir", -2.5, 5.4, -4.35, 2.5, 7, -4.1, K.Dark)
			surfaceText(b, FRONT, "ON AIR", t.A)
			bx(c, "PodTable", -5, 0.6, -3.8, 5, 1.6, -2.6, K.Body2)
		end,
		function(c, t)
			for _, x in { -3.5, 0, 3.5 } do
				cyl(c, "Arm", x, 1.6, -3.2, 0.15, 1, K.Metal, METALM)
				ball(c, "PodMic", x, 2.8, -3.2, 0.55, t.B, NEON)
			end
		end,
	},
	gaming = {
		function(c, t)
			bx(c, "Desk", -5, 0.6, -4.3, 5, 1.7, -3, K.Body2)
			nb(c, -5, 1.7, -3.1, 5, 1.8, -2.9, t.A)
		end,
		function(c, t)
			for i, x in { -3.4, 0, 3.4 } do
				bx(c, "Monitor", x - 1.4, 2, -4.3, x + 1.4, 3.8, -4.1, K.Dark)
				nb(c, x - 1.3, 2.1, -4.1, x + 1.3, 3.7, -4.05, if i == 2 then t.B else t.A)
			end
		end,
	},
	music = {
		function(c, t)
			for _, x in { -4.4, 4.4 } do
				bx(c, "Speaker", x - 1, 0.6, -4.4, x + 1, 5, -3, K.Dark)
				cylZ(c, "Woofer", x, 2, -2.95, 1.4, 0.1, t.A, NEON)
				cylZ(c, "Tweeter", x, 4, -2.95, 0.8, 0.1, t.B, NEON)
			end
		end,
		function(c, t)
			bx(c, "Keyboard", -2.5, 1.8, -4, 2.5, 2.2, -3, K.White)
			for i = 0, 6 do
				nb(c, -2.3 + i * 0.7, 2.2, -3.9, -2 + i * 0.7, 2.25, -3.4, t.A)
			end
			cyl(c, "KeysStand", 0, 0.6, -3.5, 0.3, 1.2, K.Metal, METALM)
		end,
	},
	holo = {
		function(c, t)
			ringY(c, 0, 0.75, 0.5, 2.6, 0.2, t.A, 16)
			ringY(c, 0, 7.8, 0.5, 2.6, 0.2, t.A, 16)
		end,
		function(c, t)
			local col = cyl(c, "HoloField", 0, 0.8, 0.5, 5, 7, t.B, NEON)
			col.Transparency = 0.85
			ghost(col)
			for _, x in { -4.6, 4.6 } do
				cyl(c, "Emitter", x, 0.6, -3.6, 0.8, 1.2, K.Metal, METALM)
				glowBall(c, x, 2, -3.6, 0.6, t.A)
			end
		end,
	},
	star = {
		function(c, t)
			for i = 0, 4 do
				local p = nb(c, -0.3, 0, -0.1, 0.3, 3, 0.1, t.A)
				p.CFrame = at(c, 0, 5.4, -4.2) * CFrame.Angles(0, 0, i * 2 * math.pi / 5) * cn(0, 1.2, 0)
				p.Size = Vector3.new(1, 2.6, 0.3) * S
			end
			glowBall(c, 0, 5.4, -4.2, 1.4, t.A, 12)
		end,
		function(c, t)
			bx(c, "RedCarpet", -1.4, 0.6, 2.2, 1.4, 0.65, 5, K.Red)
			for _, x in { -2, 2 } do
				cyl(c, "Rope", x, 0.6, 4.6, 0.25, 1.4, K.Gold, NEON)
			end
		end,
	},
}

local function studioBuilder(id: string)
	local t = STUDIO[id]
	return function(c0: Ctx, lvl: number)
		local c = sub(c0, t.Lot[1], t.Lot[2], t.Lot[3])
		if lvl == 1 then
			bx(c, "PodFloor", -6, 0, -5, 6, 0.6, 5, K.Body2)
			nb(c, -6, 0.3, 4.95, 6, 0.65, 5.25, t.A)
			bx(c, "PodBack", -6, 0.6, -5, 6, 8, -4.4, K.Body2)
			local glow = nb(c, -5.4, 1.2, -4.42, 5.4, 6.6, -4.36, t.A)
			glow.Transparency = 0.72
			nb(c, -6, 7, -4.45, 6, 7.3, -4.3, t.A)
			lamp(glow, t.A, 12, 0.6)
			pad(c, 0, 0.6, 0.6, t.A)
		elseif lvl == 2 then
			for _, sx in { -1, 1 } do
				bx(c, "PodSide", sx * 6 - 0.3, 0.6, -4.4, sx * 6 + 0.3, 8, 5, K.Body)
				gl(c, sx * 6 - 0.35, 2.5, -2.8, sx * 6 + 0.35, 6.5, 3.2, 0.3)
				nb(c, sx * 6 - 0.4, 0.6, 4.9, sx * 6 + 0.4, 8, 5.3, t.A)
			end
			bx(c, "PodRoof", -6.4, 8, -5.2, 6.4, 8.6, 5.4, K.Body2)
			nb(c, -6.4, 8.3, 5.35, 6.4, 8.65, 5.6, t.B)
			PROPS[t.Prop][1](c, t)
		elseif lvl == 3 then
			pad(c, -3.6, 0.6, 0.6, t.A)
			PROPS[t.Prop][2](c, t)
			glowBall(c, 0, 7.6, 0, 0.6, K.White, 14)
		elseif lvl == 4 then
			board(c, -5, 8.9, 5, 11.4, 5, t.Title, t.A, t.B)
			for _, x in { -5.8, 5.8 } do
				bx(c, "SignPost", x - 0.15, 8.6, 4.4, x + 0.15, 11.4, 4.7, K.Metal, METALM)
			end
		elseif lvl == 5 then
			pad(c, 3.6, 0.6, 0.6, t.A)
			cyl(c, "Beacon", 0, 8.6, -2.5, 0.5, 3, K.Metal, METALM)
			local b = glowBall(c, 0, 12, -2.5, 1.2, t.B, 20)
			b.Name = "Beacon"
			ringY(c, 0, 12, -2.5, 1.6, 0.2, t.A, 12)
			for _, x in { -5.4, 5.4 } do
				glowBall(c, x, 8.9, 5.2, 0.5, K.Gold, 8)
			end
		end
	end
end
for id in STUDIO do
	L[id] = studioBuilder(id)
end

-- Garages ---------------------------------------------------------------
-- garage lots face -X (towards the circles at X 25): local width X -6..6 (= world Z), depth Z -6..6
L.garage = function(c0, lvl)
	local c = sub(c0, 38, 9, FACE_NX)
	if lvl == 1 then
		bx(c, "GarageFloor", -6, 0, -6, 6, 0.4, 6, K.Body2)
		bx(c, "GarageBack", -6, 0.4, -6, 6, 8, -5.4, K.Body)
		for _, sx in { -1, 1 } do
			bx(c, "GarageSide", sx * 6 - 0.3, 0.4, -5.4, sx * 6 + 0.3, 8, 6, K.Body)
			nb(c, sx * 6 - 0.4, 0.4, 5.9, sx * 6 + 0.4, 8, 6.2, K.Green)
		end
		bx(c, "GarageRoof", -6.4, 8, -6.2, 6.4, 8.6, 6.4, K.Body2)
		nb(c, -6.4, 8.3, 6.3, 6.4, 8.65, 6.55, K.Green)
		board(c, -3.5, 8.9, 3.5, 10.6, 6, "GARAGE", K.Green)
	elseif lvl == 2 then
		for i = 0, 3 do
			local y = 5.4 + i * 0.6
			bx(c, "DoorSlat", -5.6, y, 5.6, 5.6, y + 0.5, 5.8, K.Metal, METALM)
		end
		nb(c, -5.6, 5.1, 5.85, 5.6, 5.3, 5.95, K.Green)
		bx(c, "CarLift", -2.6, 0.4, -4, 2.6, 0.7, 3, K.Metal, METALM)
		car(c, 0, 0.7, -0.5, K.Red, K.Cyan)
	elseif lvl == 3 then
		nb(c, -5.6, 0.42, -5, 5.6, 0.5, -4.7, K.Green)
		nb(c, -5.6, 0.42, 4.7, 5.6, 0.5, 5, K.Green)
		for _, x in { -4.8, 4.8 } do
			bx(c, "Toolbox", x - 0.6, 0.4, -5.2, x + 0.6, 2.2, -4.2, K.Red)
		end
		glowBall(c, 0, 10.9, 6, 0.6, K.White, 16)
		glowBall(c, 0, 7.5, 0, 0.8, K.White, 16)
	end
end

L.garage_under = function(c0, lvl)
	local c = sub(c0, -70, 22, FACE_PX)
	if lvl == 1 then
		bx(c, "PitFrame", -4.5, 0, -6, 4.5, 0.4, 5, K.Body2)
		nb(c, -3.6, 0.38, -5.4, 3.6, 0.42, 1, K.Dark).Color = C(4, 4, 10)
		rampZ(c, 4.6, 0.4, -4, -3, 0, 6, K.Body2)
		for _, sx in { -1, 1 } do
			nb(c, sx * 3.7 - 0.15, 0.4, -5.4, sx * 3.7 + 0.15, 0.55, 4.6, K.Cyan)
			bx(c, "PortalPost", sx * 4.2 - 0.4, 0.4, 4.4, sx * 4.2 + 0.4, 6, 5, K.Metal, METALM)
		end
		bx(c, "PortalBeam", -4.6, 6, 4.4, 4.6, 6.8, 5, K.Body)
	elseif lvl == 2 then
		for i, z in { 4.7, 1, -2.7 } do
			ringZ(c, 0, 0.4, z, 3.8, 0.3, if i == 2 then K.Pink else K.Cyan, 10, 0, math.pi)
		end
		board(c, -1.2, 7, 1.2, 9, 4.7, "P", K.Cyan)
	elseif lvl == 3 then
		bx(c, "Lift", -6, 0.4, -5.5, -4.6, 3.5, 4, K.Metal, METALM)
		car(c, 5.6, 0.4, -1, K.Purple, K.Pink)
		glowBall(c, 0, 6.9, 4.9, 0.7, K.White, 16)
	end
end

L.garage_lux = function(c0, lvl)
	local c = sub(c0, 38, 22.5, FACE_NX)
	if lvl == 1 then
		bx(c, "ShowFloor", -6, 0, -6, 6, 0.4, 6, K.Dark)
		for _, x in { -5.6, 5.6 } do
			for _, z in { -5.6, 5.6 } do
				bx(c, "ShowPost", x - 0.4, 0.4, z - 0.4, x + 0.4, 8, z + 0.4, K.Metal, METALM)
			end
		end
		bx(c, "ShowRoof", -6.3, 8, -6.3, 6.3, 8.6, 6.3, K.Body2)
	elseif lvl == 2 then
		gl(c, -5.2, 0.4, -5.9, 5.2, 8, -5.6, 0.4)
		for _, sx in { -1, 1 } do
			gl(c, sx * 5.75 - 0.15, 0.4, -5.2, sx * 5.75 + 0.15, 8, 5.2, 0.4)
		end
		nb(c, -6.3, 8.3, 6.25, 6.3, 8.65, 6.5, K.Gold)
		nb(c, -6.3, 8.3, -6.5, 6.3, 8.65, -6.25, K.Gold)
	elseif lvl == 3 then
		cyl(c, "Turntable", 0, 0.4, -0.5, 9, 0.4, K.Body2)
		ringY(c, 0, 0.85, -0.5, 4.5, 0.2, K.Gold, 20)
		car(c, 0, 0.8, -0.5, K.Gold, K.Pink)
	elseif lvl == 4 then
		board(c, -4, 8.9, 4, 10.6, 6, "LUXURY", K.Gold, K.Pink)
		for _, x in { -4.5, 4.5 } do
			glowBall(c, x, 7.4, 5, 0.6, K.White, 14)
		end
	elseif lvl == 5 then
		nb(c, -6, 0.4, 5.6, 6, 0.5, 6, K.Gold)
		for _, x in { -5.6, 5.6 } do
			nb(c, x - 0.45, 0.4, 5.55, x + 0.45, 8, 5.7, K.Gold)
		end
		glowBall(c, 0, 7.7, -0.5, 1, K.Gold, 18)
	end
end

L.helipad = function(c0, lvl)
	local c = sub(c0, 38, 22.5, FACE_NX, 8.6)
	if lvl == 1 then
		cyl(c, "Helipad", 0, 0, 0, 11, 0.3, K.Body)
		ringY(c, 0, 0.35, 0, 5, 0.25, K.Gold, 20)
		nb(c, -1.6, 0.3, -2, -1, 0.38, 2, K.White)
		nb(c, 1, 0.3, -2, 1.6, 0.38, 2, K.White)
		nb(c, -1, 0.3, -0.3, 1, 0.38, 0.3, K.White)
	elseif lvl == 2 then
		for i = 0, 7 do
			local a = i / 8 * 2 * math.pi
			glowBall(c, 5.2 * math.cos(a), 0.6, 5.2 * math.sin(a), 0.5, if i % 2 == 0 then K.Green else K.Red, 6)
		end
		cyl(c, "WindPole", 5.4, 0, 5.4, 0.15, 3, K.Metal, METALM)
		bx(c, "WindSock", 5.4, 2.4, 5.3, 6.8, 2.9, 5.5, K.Orange, NEON)
	elseif lvl == 3 then
		local body = ball(c, "HeliBody", 0, 2, 0.5, 3.2, K.Body2)
		body.Size = Vector3.new(3, 2.6, 4.4) * S
		gl(c, -1, 1.6, 2, 1, 3, 2.8, 0.3)
		bx(c, "HeliTail", -0.3, 2.2, -5.5, 0.3, 2.8, -1.4, K.Body2)
		bx(c, "Rotor", -4.5, 3.4, 0.35, 4.5, 3.5, 0.65, K.Metal, METALM)
		bx(c, "Rotor", -0.15, 3.4, -4, 0.15, 3.5, 5, K.Metal, METALM)
		for _, x in { -1, 1 } do
			bx(c, "Skid", x - 0.1, 0.3, -1.5, x + 0.1, 0.5, 2.5, K.Metal, METALM)
		end
		nb(c, -1.4, 0.6, -1, 1.4, 0.7, 2, K.Cyan)
	end
end

L.garage_future = function(c0, lvl)
	local c = sub(c0, 66, -62, FACE_PZ)
	if lvl == 1 then
		bx(c, "HangarFloor", -9, 0, -6, 9, 0.5, 6, K.Body2)
		nb(c, -9, 0.3, 5.9, 9, 0.6, 6.2, K.Cyan)
		for _, z in { -5.5, -2, 1.5, 5 } do
			ringZ(c, 0, 0.5, z, 8, 0.45, K.Cyan, 10, 0, math.pi, METALM)
			ringZ(c, 0, 0.5, z + 0.3, 8.2, 0.15, K.Cyan, 10, 0, math.pi)
		end
	elseif lvl == 2 then
		local segs = 8
		for i = 0, segs - 1 do
			local a = (i + 0.5) / segs * math.pi
			local p = bx(c, "HangarPanel", -0.1, 0, -6, 0.1, 1, 4, K.Body)
			p.Size = Vector3.new(0.4, 8 * math.pi / segs * 1.05, 10) * S
			p.CFrame = at(c, 8 * math.cos(a), 0.5 + 8 * math.sin(a), -1)
		end
	elseif lvl == 3 then
		car(c, 0, 2.2, 0, K.White, K.Cyan)
		cyl(c, "HoverPad", 0, 0.5, 0, 6, 0.2, K.Cyan, NEON)
	elseif lvl == 4 then
		for i = 0, 4 do
			glowBall(c, -8 + i * 4, 0.9, 7, 0.6, K.Cyan, 6)
		end
		board(c, -4, 9, 4, 10.8, 5.5, "FUTURE GARAGE", K.Cyan, K.Purple)
	elseif lvl == 5 then
		car(c, -5, 2.4, -1, K.Gold, K.Pink)
		for _, x in { -6, 6 } do
			cyl(c, "Antenna", x, 6, -5.5, 0.2, 5, K.Metal, METALM)
			glowBall(c, x, 11.3, -5.5, 0.6, K.Red, 10)
		end
	end
end

-- Crate center (East wing lots face -X) -----------------------------------
L.storage = function(c0, lvl)
	local c = sub(c0, 70, -6, FACE_NX)
	if lvl == 1 then
		bx(c, "StoreFloor", -6, 0, -6, 6, 0.4, 6, K.Body2)
		for _, x in { -5.4, -1.8, 1.8, 5.4 } do
			bx(c, "Rack", x - 0.2, 0.4, -5.5, x + 0.2, 7, -2.5, K.Metal, METALM)
		end
		for _, y in { 2.6, 4.8 } do
			bx(c, "Shelf", -5.6, y, -5.5, 5.6, y + 0.2, -2.5, K.Metal, METALM)
			nb(c, -5.6, y - 0.05, -2.55, 5.6, y + 0.05, -2.45, K.Gold)
		end
	elseif lvl == 2 then
		local cols = { K.Gold, K.Pink, K.Cyan, K.Green, K.Purple, K.Orange }
		local i = 0
		for _, y in { 0.4, 2.8, 5 } do
			for x = -4.6, 4.6, 3.1 do
				i += 1
				bx(c, "Crate", x - 1, y, -5.2, x + 1, y + 1.8, -3, cols[(i % #cols) + 1])
			end
		end
	elseif lvl == 3 then
		bx(c, "StoreRoof", -6.3, 7, -6.3, 6.3, 7.6, 6.3, K.Body)
		for _, x in { -5.8, 5.8 } do
			bx(c, "StorePost", x - 0.3, 0.4, 5.4, x + 0.3, 7, 6, K.Metal, METALM)
		end
		nb(c, -6.3, 7.3, 6.25, 6.3, 7.65, 6.5, K.Gold)
	elseif lvl == 4 then
		board(c, -4, 7.9, 4, 9.6, 6, "📦 STORAGE", K.Gold)
	elseif lvl == 5 then
		bx(c, "Forklift", 1.5, 0.4, 0, 4, 2.2, 3, K.Orange)
		bx(c, "ForkMast", 2.2, 0.4, 3, 3.3, 4, 3.3, K.Metal, METALM)
		local gold = bx(c, "GoldCrate", -3.5, 0.4, 0.5, -1, 2.9, 3, K.Gold, NEON)
		lamp(gold, K.Gold, 12, 1)
	end
end

L.conveyor = function(c, lvl)
	-- elevated belt in front of the East wing lots (X 61..64.5, y 9), posts at X 62.8
	local spans = { { -12, 0 }, { 2, 14 }, { 16, 28 } }
	local y = 9
	if lvl <= 3 then
		local s = spans[lvl]
		bx(c, "Belt", 61, y, s[1] - 1, 64.5, y + 0.5, s[2] + 1, K.Dark)
		nb(c, 60.9, y + 0.1, s[1] - 1, 61.1, y + 0.7, s[2] + 1, K.Gold)
		nb(c, 64.4, y + 0.1, s[1] - 1, 64.6, y + 0.7, s[2] + 1, K.Gold)
		for _, z in { s[1], s[2] } do
			bx(c, "BeltPost", 62.4, 0, z - 0.4, 63.2, y, z + 0.4, K.Metal, METALM)
		end
		for z = s[1], s[2], 4 do
			bx(c, "BeltCrate", 61.8, y + 0.5, z - 0.9, 63.7, y + 2.3, z + 0.9, if (z // 4) % 2 == 0 then K.Gold else K.Pink)
		end
	else
		for _, s in spans do
			for z = s[1] + 2, s[2], 4 do
				glowBall(c, 62.75, y + 3, z, 0.45, K.Cyan, 8)
			end
		end
		nb(c, 61, y - 0.15, -13, 64.5, y, 29, K.Cyan)
	end
end

L.machine = function(c0, lvl)
	local c = sub(c0, 70, 8, FACE_NX)
	if lvl == 1 then
		bx(c, "MachineBase", -6, 0, -6, 6, 0.6, 6, K.Body2)
		cyl(c, "Drum", 0, 0.6, -1.5, 7, 6, K.Body)
		ringY(c, 0, 0.9, -1.5, 3.6, 0.3, K.Gold, 18)
		-- auto-open feed: CrateService writes what the machine opened on this screen ("UnboxFeed")
		cyl(c, "FeedPost", -4.3, 0.6, 5.7, 0.4, 3, K.Metal, METALM)
		local feed = bx(c, "UnboxFeed", -6, 3.4, 5.5, -2.6, 7.4, 5.9, K.Dark)
		feed.Name = "UnboxFeed"
		nb(c, -6.1, 7.4, 5.45, -2.5, 7.6, 5.95, K.Gold)
		nb(c, -6.1, 3.2, 5.45, -2.5, 3.4, 5.95, K.Gold)
	elseif lvl == 2 then
		local f = bx(c, "Hopper", -2, 6.6, -3.5, 2, 8, 0.5, K.Metal, METALM)
		f.Name = "Hopper"
		for _, x in { -4.8, 4.8 } do
			cyl(c, "Pipe", x, 0.6, -4.5, 0.8, 7, K.Metal, METALM)
			nb(c, x - 0.45, 4, -4.95, x + 0.45, 4.3, -4.05, K.Pink)
		end
	elseif lvl == 3 then
		local s = bx(c, "MachineScreen", -2.4, 2.5, 2, 2.4, 5, 2.2, K.Dark)
		surfaceText(s, FRONT, "🎰 777", K.Gold)
		for _, y in { 2, 4.2, 6.4 } do
			ringY(c, 0, y, -1.5, 3.65, 0.2, K.Pink, 18)
		end
	elseif lvl == 4 then
		rampZ(c, 2, 2, 5.5, 0.6, 0, 2.4, K.Metal)
		local gift = bx(c, "Gift", -0.9, 0.6, 4.4, 0.9, 2.4, 6, K.Pink, NEON)
		lamp(gift, K.Pink, 10, 0.8)
		nb(c, -0.12, 0.6, 4.35, 0.12, 2.45, 6.05, K.Gold)
	elseif lvl == 5 then
		glowBall(c, 0, 7.2, -1.5, 1.5, K.Gold, 22)
		for _, x in { -5.4, 5.4 } do
			glowBall(c, x, 7.7, -4.5, 0.6, K.Cyan, 8)
		end
	end
end

L.timer = function(c0, lvl)
	local c = sub(c0, 70, 8, FACE_NX)
	if lvl == 1 then
		cyl(c, "ClockPost", 4.4, 0.6, 1.5, 0.6, 9, K.Metal, METALM)
		cylZ(c, "ClockFace", 4.4, 11, 1.5, 4, 0.4, K.Dark)
		ringZ(c, 4.4, 11, 1.75, 2, 0.25, K.Cyan, 16)
	elseif lvl == 2 then
		nb(c, 4.3, 11, 1.8, 4.5, 12.6, 1.9, K.White)
		local h = nb(c, 4.3, 11, 1.8, 4.5, 12, 1.9, K.Pink)
		h.CFrame = at(c, 4.4, 11, 1.85) * CFrame.Angles(0, 0, -1.2) * cn(0, 0.5, 0)
	elseif lvl == 3 then
		ringZ(c, 4.4, 11, 1.8, 2.5, 0.2, K.Gold, 12, math.pi / 2, math.pi * 1.9)
	elseif lvl == 4 then
		local glass = ball(c, "Hourglass", 4.4, 14.3, 1.5, 1.4, K.Glass, GLASS)
		glass.Transparency = 0.4
		ball(c, "Hourglass", 4.4, 15.5, 1.5, 1.4, K.Glass, GLASS).Transparency = 0.4
		glowBall(c, 4.4, 14.1, 1.5, 0.7, K.Gold)
	elseif lvl == 5 then
		for i = 0, 1 do
			local b = nb(c, 0, 0, 0, 0.4, 2.2, 0.2, K.Gold)
			b.CFrame = at(c, 2.2 + i * 4.4, 12, 1.5) * CFrame.Angles(0, 0, if i == 0 then 0.5 else -0.5)
			b.Size = Vector3.new(0.4, 2.4, 0.3) * S
			lamp(b, K.Gold, 8, 0.8)
		end
	end
end

L.vault = function(c0, lvl)
	local c = sub(c0, 70, 22, FACE_NX)
	if lvl == 1 then
		bx(c, "VaultBody", -6, 0, -6, 6, 8, 5, K.Metal, METALM)
		bx(c, "VaultRoof", -6.3, 8, -6.3, 6.3, 8.4, 5.3, K.Body2)
	elseif lvl == 2 then
		cylZ(c, "VaultDoor", 0, 4, 5.3, 6, 0.6, C(170, 175, 190), METALM)
		cylZ(c, "VaultWheel", 0, 4, 5.7, 1.4, 0.3, K.Gold, NEON)
		for i = 0, 3 do
			local s = bx(c, "Spoke", -0.1, 0, 0, 0.1, 1, 0.1, K.Gold, NEON)
			s.Size = Vector3.new(0.2, 2.8, 0.2) * S
			s.CFrame = at(c, 0, 4, 5.8) * CFrame.Angles(0, 0, i * math.pi / 4)
			ghost(s)
		end
	elseif lvl == 3 then
		ringZ(c, 0, 4, 5.4, 3.2, 0.3, K.Gold, 18)
		nb(c, -6.05, 0.2, 4.9, 6.05, 0.5, 5.2, K.Gold)
		nb(c, -6.05, 7.6, 4.9, 6.05, 7.9, 5.2, K.Gold)
	elseif lvl == 4 then
		for i = 0, 3 do
			nb(c, -5.5, 1 + i * 1.6, 6.2, 5.5, 1.1 + i * 1.6, 6.3, K.Red)
		end
		for _, x in { -5.8, 5.8 } do
			bx(c, "LaserPost", x - 0.3, 0, 5.9, x + 0.3, 6.5, 6.5, K.Body, METALM)
		end
	elseif lvl == 5 then
		board(c, -3, 8.6, 3, 10, 5, "🏦 VAULT", K.Gold)
		glowBall(c, -5.4, 8.9, -5.4, 0.6, K.Gold, 10)
	end
end

L.cratelab = function(c0, lvl)
	local c = sub(c0, 70, 22, FACE_NX, 8.4)
	if lvl == 1 then
		gl(c, -5, 0, -5.5, 5, 5, 1.5, 0.55)
		bx(c, "LabRoof", -5.3, 5, -5.8, 5.3, 5.5, 1.8, K.Body2)
		nb(c, -5.3, 5.2, 1.75, 5.3, 5.55, 1.95, K.Green)
	elseif lvl == 2 then
		for _, x in { -3.5, 0, 3.5 } do
			local tube = cyl(c, "Tube", x, 0, -4, 1.4, 4, K.Green, GLASS)
			tube.Transparency = 0.3
			glowBall(c, x, 2, -4, 0.8, K.Green, 6)
		end
	elseif lvl == 3 then
		bx(c, "LabTable", -3, 0, -1.5, 3, 1.2, 0.5, K.White)
		for i, col in { K.Pink, K.Cyan, K.Gold } do
			ghost(ball(c, "Flask", -2 + i * 1, 1.6, -0.5, 0.7, col, NEON))
		end
	elseif lvl == 4 then
		cyl(c, "Tesla", 4, 5.5, -4.5, 0.5, 3, K.Metal, METALM)
		glowBall(c, 4, 9, -4.5, 1.2, K.Purple, 14)
		ringY(c, 4, 8, -4.5, 1, 0.15, K.Purple, 10)
	elseif lvl == 5 then
		local crate = bx(c, "MysteryCrate", -1, 1.4, -1.4, 1, 3.4, 0.6, K.Pink, NEON)
		lamp(crate, K.Pink, 14, 1.2)
		ringY(c, 0, 2.4, -0.4, 1.8, 0.15, K.Cyan, 14)
		ringY(c, 0, 3.2, -0.4, 1.5, 0.15, K.Green, 12)
	end
end

-- Armory & security (West wing lots face +X) --------------------------------
L.armory = function(c0, lvl)
	local c = sub(c0, -70, -6, FACE_PX)
	if lvl == 1 then
		bx(c, "ArmoryFloor", -6, 0, -6, 6, 0.4, 6, K.Body2)
		bx(c, "ArmoryBack", -6, 0.4, -6, 6, 9, -5.2, K.Body)
		for _, sx in { -1, 1 } do
			bx(c, "ArmorySide", sx * 6 - 0.4, 0.4, -5.2, sx * 6 + 0.4, 9, 6, K.Body)
			nb(c, sx * 6 - 0.5, 0.4, 5.9, sx * 6 + 0.5, 9, 6.2, K.Orange)
		end
		bx(c, "ArmoryRoof", -6.4, 9, -6.4, 6.4, 9.6, 6.4, K.Body2)
	elseif lvl == 2 then
		for i = 0, 3 do
			local x = -4.2 + i * 2.8
			bx(c, "Rack", x - 0.9, 1, -5.2, x + 0.9, 6, -4.9, K.Dark)
			bx(c, "Gun", x - 0.15, 1.6, -4.9, x + 0.15, 5.4, -4.6, K.Metal, METALM)
			nb(c, x - 0.9, 6, -5.1, x + 0.9, 6.15, -4.8, K.Orange)
		end
		cylZ(c, "Target", 4.4, 4, -4.9, 2.4, 0.2, K.White)
		cylZ(c, "TargetEye", 4.4, 4, -4.75, 0.8, 0.1, K.Red, NEON)
	elseif lvl == 3 then
		for _, sx in { -1, 1 } do
			bx(c, "BlastDoor", sx * 4.2 - 1.4, 0.4, 5.6, sx * 4.2 + 1.4, 8.6, 6.1, K.Metal, METALM)
			for y = 1.5, 7.5, 2 do
				nb(c, sx * 4.2 - 1.4, y, 6.1, sx * 4.2 + 1.4, y + 0.3, 6.2, K.Orange)
			end
		end
		board(c, -3, 9.9, 3, 11.4, 6, "🔫 ARMORY", K.Orange)
	elseif lvl == 4 then
		local cols = { K.Orange, K.Green, K.Red }
		for i = 0, 2 do
			bx(c, "AmmoBox", -2 + i * 1.6, 0.4, 1, -0.8 + i * 1.6, 1.4, 2.6, K.Body2)
			nb(c, -2 + i * 1.6, 1.4, 1, -0.8 + i * 1.6, 1.5, 2.6, cols[i + 1])
		end
		nb(c, -5.6, 0.42, -4.8, 5.6, 0.5, -4.4, K.Orange)
	elseif lvl == 5 then
		cyl(c, "RoofTurret", -3.5, 9.6, -3.5, 2, 1, K.Metal, METALM)
		cylZ(c, "RoofGun", -3.5, 11, -2, 0.5, 3, K.Body)
		glowBall(c, 4.5, 10.3, -4.5, 0.8, K.Orange, 14)
	end
end

L.monitoring = function(c0, lvl)
	local c = sub(c0, -70, -6, FACE_PX, 9.6)
	if lvl == 1 then
		cyl(c, "DishPost", 2.5, 0, -2.5, 0.5, 2.5, K.Metal, METALM)
		local dish = cylZ(c, "Dish", 2.5, 3.6, -2.5, 3.6, 0.3, K.White)
		dish.CFrame = dish.CFrame * CFrame.Angles(0, 0, 0)
		dish.CFrame = at(c, 2.5, 3.6, -2.5) * CFrame.Angles(-0.6, 0, 0) * CFrame.Angles(0, math.pi / 2, 0)
		glowBall(c, 2.5, 4.4, -1.6, 0.4, K.Red, 6)
	elseif lvl == 2 then
		for _, x in { -5.5, 5.5 } do
			cyl(c, "CamPole", x, 0, 5.5, 0.2, 2.2, K.Metal, METALM)
			bx(c, "Cam", x - 0.3, 2.2, 5.1, x + 0.3, 2.7, 6.2, K.White)
			glowBall(c, x, 2.45, 6.25, 0.25, K.Red)
		end
	elseif lvl == 3 then
		for i = 0, 2 do
			local x = -4 + i * 2.6
			bx(c, "ScreenStand", x - 0.1, 0, -5, x + 0.1, 1.5, -4.8, K.Metal, METALM)
			bx(c, "RoofScreen", x - 1.2, 1.5, -5.1, x + 1.2, 3.1, -4.9, K.Dark)
			nb(c, x - 1.1, 1.6, -4.9, x + 1.1, 3, -4.85, if i == 1 then K.Red else K.Cyan)
		end
	elseif lvl == 4 then
		cyl(c, "RadarPost", -3, 0, 2, 0.4, 2, K.Metal, METALM)
		local radar = bx(c, "Radar", -4.8, 2, 1.8, -1.2, 3.2, 2.2, K.White)
		radar.Name = "Radar"
		ringY(c, -3, 2.1, 2, 1.4, 0.12, K.Green, 12)
	elseif lvl == 5 then
		cyl(c, "Antenna", 0, 0, 0, 0.4, 7, K.Metal, METALM)
		glowBall(c, 0, 7.4, 0, 0.9, K.Red, 14)
		ringY(c, 0, 5, 0, 1, 0.15, K.Red, 10)
	end
end

L.security = function(c0, lvl)
	local c = sub(c0, -70, 8, FACE_PX)
	if lvl == 1 then
		bx(c, "SecFloor", -6, 0, -6, 6, 0.4, 6, K.Body2)
		bx(c, "SecBack", -6, 0.4, -6, 6, 9, -5.4, K.Body)
		for _, sx in { -1, 1 } do
			bx(c, "SecSide", sx * 6 - 0.3, 0.4, -5.4, sx * 6 + 0.3, 9, 6, K.Body)
		end
		gl(c, -5.7, 0.4, 5.6, 5.7, 9, 5.9, 0.45)
		bx(c, "SecRoof", -6.4, 9, -6.4, 6.4, 9.6, 6.4, K.Body2)
		nb(c, -6.4, 9.3, 6.3, 6.4, 9.65, 6.55, K.Blue)
	elseif lvl == 2 then
		bx(c, "SecDesk", -4, 0.4, -3, 4, 1.6, -1.6, K.Body)
		for i = 0, 2 do
			local x = -2.6 + i * 2.6
			bx(c, "SecScreen", x - 1.1, 1.8, -3, x + 1.1, 3.2, -2.8, K.Dark)
			nb(c, x - 1, 1.9, -2.8, x + 1, 3.1, -2.75, K.Blue)
		end
	elseif lvl == 3 then
		board(c, -3.5, 9.9, 3.5, 11.4, 6, "🚨 SECURITY", K.Blue, K.Red)
		for _, x in { -5.6, 5.6 } do
			local s = glowBall(c, x, 10, 5.6, 0.8, if x < 0 then K.Red else K.Blue, 12)
			s.Name = "Siren"
		end
	elseif lvl == 4 then
		bx(c, "Booth", 2.8, 0.4, 1.5, 5.4, 4, 4.5, K.Body)
		gl(c, 2.6, 1.8, 1.7, 2.8, 3.6, 4.3, 0.3)
		bx(c, "BarrierArm", -4.5, 2.2, 5, 2.6, 2.5, 5.3, K.White)
		nb(c, -4.5, 2.5, 5, 2.6, 2.6, 5.3, K.Red)
	elseif lvl == 5 then
		for _, x in { -4.5, 4.5 } do
			cyl(c, "Floodlight", x, 9.6, -5, 0.3, 2.5, K.Metal, METALM)
			glowBall(c, x, 12.3, -5, 0.8, K.White, 16)
		end
	end
end

L.drones = function(c0, lvl)
	local c = sub(c0, -70, 8, FACE_PX, 9.6)
	local function drone(x: number, y: number, z: number, col: Color3)
		bx(c, "DroneBody", x - 0.6, y - 0.2, z - 0.6, x + 0.6, y + 0.2, z + 0.6, K.Body2)
		for _, dx in { -1, 1 } do
			for _, dz in { -1, 1 } do
				cyl(c, "Rotor", x + dx * 1, y + 0.2, z + dz * 1, 0.9, 0.08, K.Metal, METALM)
			end
		end
		glowBall(c, x, y - 0.3, z, 0.35, col, 6)
	end
	if lvl == 1 then
		cyl(c, "DronePad", 0, 0, 0, 7, 0.25, K.Body)
		ringY(c, 0, 0.3, 0, 3.2, 0.2, K.Blue, 16)
	elseif lvl == 2 then
		drone(0, 3.5, 0, K.Red)
	elseif lvl == 3 then
		drone(-3.5, 5, -2.5, K.Green)
	elseif lvl == 4 then
		bx(c, "Charger", 3.5, 0, -5.4, 5.5, 2.5, -4, K.Body2)
		nb(c, 3.6, 1, -4, 5.4, 1.8, -3.9, K.Green)
	elseif lvl == 5 then
		drone(3.5, 6.5, 2.5, K.Blue)
		ringY(c, 0, 0.35, 0, 2.2, 0.15, K.Red, 14)
	end
end

-- Special tech (Back deck lots face +Z, width X -7..7, depth Z -6..6) -----------
local TECH = { generator = -36, fame = -18, techlab = 0, automation = 18, viraltower = 36 }

L.generator = function(c0, lvl)
	local c = sub(c0, TECH.generator, -62, FACE_PZ)
	if lvl == 1 then
		bx(c, "GenBase", -7, 0, -6, 7, 0.8, 6, K.Body2)
		local core = cyl(c, "Core", 0, 0.8, -1, 3, 7, K.Green, NEON)
		core.Name = "Core"
		local shell = cyl(c, "CoreGlass", 0, 0.8, -1, 4.2, 7, K.Glass, GLASS)
		shell.Transparency = 0.6
		lamp(core, K.Green, 18, 1)
	elseif lvl == 2 then
		for i = 0, 5 do
			local a = i / 6 * 2 * math.pi
			local f = bx(c, "Fin", 0, 0, 0, 0.3, 6, 2, K.Metal, METALM)
			f.CFrame = at(c, 3 * math.cos(a), 4, -1 + 3 * math.sin(a)) * CFrame.Angles(0, -a, 0)
			f.Size = Vector3.new(0.3, 6, 1.6) * S
		end
	elseif lvl == 3 then
		for _, x in { -5, 5 } do
			cyl(c, "Battery", x, 0.8, 2.5, 2.2, 4, K.Body)
			nb(c, x - 1.15, 2.5, 2.5 - 0.2, x + 1.15, 4.5, 2.5 + 0.2, K.Green)
		end
	elseif lvl == 4 then
		for _, y in { 2.5, 5, 7.5 } do
			ringY(c, 0, y, -1, 2.6, 0.25, K.Cyan, 16)
		end
	elseif lvl == 5 then
		local beam = cyl(c, "EnergyBeam", 0, 7.8, -1, 1.2, 20, K.Green, NEON)
		beam.Transparency = 0.4
		ghost(beam)
		glowBall(c, 0, 28, -1, 2, K.Green, 25)
	end
end

L.fame = function(c0, lvl)
	local c = sub(c0, TECH.fame, -62, FACE_PZ)
	if lvl == 1 then
		bx(c, "FameBase", -7, 0, -6, 7, 0.6, 6, K.Body2)
		cyl(c, "Podium", 0, 0.6, -1.5, 5, 1.4, K.Dark)
		ringY(c, 0, 2.05, -1.5, 2.5, 0.2, K.Gold, 18)
	elseif lvl == 2 then
		for i = 0, 4 do
			local p = nb(c, 0, 0, 0, 1, 3, 0.4, K.Gold)
			p.CFrame = at(c, 0, 7, -1.5) * CFrame.Angles(0, 0, i * 2 * math.pi / 5) * cn(0, 1.6, 0)
			p.Size = Vector3.new(1.6, 3.6, 0.6) * S
		end
		glowBall(c, 0, 7, -1.5, 2, K.Gold, 22)
		cyl(c, "StarPost", 0, 2, -1.5, 0.5, 3.5, K.Metal, METALM)
	elseif lvl == 3 then
		for _, x in { -6, 6 } do
			cyl(c, "Spot", x, 0.6, 4.5, 0.6, 2.2, K.Metal, METALM)
			local s = glowBall(c, x, 3, 4.5, 1, K.White, 20)
			s.Name = "Spotlight"
		end
	elseif lvl == 4 then
		for i = 0, 4 do
			local tile = bx(c, "FameTile", -6 + i * 3, 0.6, 2.4, -4 + i * 3, 0.7, 4.4, K.Pink, NEON)
			surfaceText(tile, Enum.NormalId.Top, "★", K.Gold)
		end
	elseif lvl == 5 then
		cyl(c, "TrophyBase", 4.5, 0.6, -4, 1.6, 1, K.Dark)
		cyl(c, "TrophyCup", 4.5, 1.6, -4, 1.4, 2, K.Gold, NEON)
		ball(c, "TrophyTop", 4.5, 3.9, -4, 1, K.Gold, NEON)
	end
end

L.techlab = function(c0, lvl)
	local c = sub(c0, TECH.techlab, -62, FACE_PZ)
	if lvl == 1 then
		bx(c, "LabFloor", -7, 0, -6, 7, 0.5, 6, K.Body2)
		bx(c, "LabBack", -7, 0.5, -6, 7, 8, -5.4, K.Body)
		gl(c, -7, 0.5, -5.4, -6.6, 8, 6, 0.45)
		gl(c, 6.6, 0.5, -5.4, 7, 8, 6, 0.45)
		bx(c, "LabRoof", -7.3, 8, -6.3, 7.3, 8.6, 6.3, K.Body2)
		nb(c, -7.3, 8.3, 6.2, 7.3, 8.65, 6.45, K.Cyan)
	elseif lvl == 2 then
		cyl(c, "ArmBase", -3.5, 0.5, -2.5, 1.6, 1, K.Metal, METALM)
		local a1 = bx(c, "Arm", -3.8, 1.5, -2.8, -3.2, 4.5, -2.2, K.Orange)
		a1.CFrame = a1.CFrame * CFrame.Angles(0, 0, 0.3)
		glowBall(c, -2.8, 4.6, -2.5, 0.6, K.Cyan)
	elseif lvl == 3 then
		cyl(c, "HoloTable", 2.5, 0.5, 0, 3, 1.2, K.Dark)
		local holo = cyl(c, "Holo", 2.5, 1.7, 0, 2.6, 2.4, K.Cyan, NEON)
		holo.Transparency = 0.7
		ghost(holo)
		ghost(ball(c, "HoloGlobe", 2.5, 3, 0, 1.6, K.Cyan, NEON)).Transparency = 0.3
	elseif lvl == 4 then
		for i = 0, 2 do
			local x = -5.5 + i * 2.2
			bx(c, "Server", x - 0.9, 0.5, -5.3, x + 0.9, 6, -3.8, K.Dark)
			for y = 1.2, 5.4, 0.7 do
				nb(c, x - 0.7, y, -3.8, x + 0.7, y + 0.1, -3.75, if i == 1 then K.Green else K.Cyan)
			end
		end
	elseif lvl == 5 then
		cyl(c, "DishMast", 4.5, 8.6, -3, 0.4, 2, K.Metal, METALM)
		local d = cylZ(c, "Dish", 4.5, 11.3, -3, 3, 0.3, K.White)
		d.CFrame = at(c, 4.5, 11.3, -3) * CFrame.Angles(-0.5, 0, 0) * CFrame.Angles(0, math.pi / 2, 0)
		glowBall(c, 4.5, 11.8, -2.2, 0.4, K.Cyan, 8)
	end
end

L.automation = function(c0, lvl)
	local c = sub(c0, TECH.automation, -62, FACE_PZ)
	if lvl == 1 then
		bx(c, "AutoFloor", -7, 0, -6, 7, 0.5, 6, K.Body2)
		for i = 0, 3 do
			local x = -5.4 + i * 3.6
			bx(c, "Rack", x - 1.2, 0.5, -5.6, x + 1.2, 7, -4, K.Dark)
			nb(c, x - 1, 6.4, -4, x + 1, 6.6, -3.95, K.Purple)
		end
	elseif lvl == 2 then
		bx(c, "RobotBody", -1.2, 0.5, -0.8, 1.2, 4, 0.8, K.White)
		bx(c, "RobotHead", -0.9, 4, -0.7, 0.9, 5.4, 0.7, K.White)
		nb(c, -0.7, 4.5, 0.7, 0.7, 4.9, 0.8, K.Cyan)
		for _, sx in { -1, 1 } do
			bx(c, "RobotArm", sx * 1.2, 2, -0.3, sx * 1.2 + sx * 0.6, 3.8, 0.3, K.Metal, METALM)
		end
	elseif lvl == 3 then
		bx(c, "AutoBelt", -6.5, 0.5, 2, 6.5, 1.4, 3.6, K.Dark)
		nb(c, -6.5, 1.4, 2, 6.5, 1.5, 3.6, K.Purple)
		for _, x in { -3.5, 3.5 } do
			cyl(c, "ArmPost", x, 0.5, 4.6, 0.6, 3, K.Metal, METALM)
			bx(c, "ArmHead", x - 0.3, 3.5, 2.8, x + 0.3, 4, 4.6, K.Orange)
		end
	elseif lvl == 4 then
		local s = bx(c, "AutoScreen", -4, 7.6, -5.7, 4, 10.6, -5.5, K.Dark)
		surfaceText(s, FRONT, "⚙️ AUTO", K.Purple)
		for _, x in { -4, 4 } do
			bx(c, "ScreenLeg", x - 0.2, 7, -5.7, x + 0.2, 7.6, -5.5, K.Metal, METALM)
		end
	elseif lvl == 5 then
		bx(c, "AutoDrone", -1, 8.5, 0.3, 1, 8.9, 1.7, K.Body2)
		glowBall(c, 0, 8.3, 1, 0.4, K.Purple, 8)
		ringY(c, 0, 0.6, 0, 6, 0.2, K.Purple, 24)
	end
end

L.viraltower = function(c0, lvl)
	local c = sub(c0, TECH.viraltower, -62, FACE_PZ)
	local function section(y0: number, y1: number, w: number, col: Color3)
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				bx(c, "Strut", sx * w - 0.3, y0, sz * w - 0.3, sx * w + 0.3, y1, sz * w + 0.3, K.Metal, METALM)
			end
		end
		for _, y in { y0 + (y1 - y0) / 2, y1 - 0.3 } do
			nb(c, -w, y, -w, w, y + 0.25, -w + 0.2, col)
			nb(c, -w, y, w - 0.2, w, y + 0.25, w, col)
			nb(c, -w, y, -w, -w + 0.2, y + 0.25, w, col)
			nb(c, w - 0.2, y, -w, w, y + 0.25, w, col)
		end
	end
	if lvl == 1 then
		bx(c, "TowerBase", -5, 0, -5, 5, 1, 5, K.Body2)
		section(1, 12, 3.5, K.Pink)
	elseif lvl == 2 then
		section(12, 22, 2.6, K.Cyan)
	elseif lvl == 3 then
		section(22, 31, 1.8, K.Pink)
	elseif lvl == 4 then
		cyl(c, "Mast", 0, 31, 0, 0.6, 8, K.Metal, METALM)
		local top = glowBall(c, 0, 39.5, 0, 1.8, K.Red, 30)
		top.Name = "TowerLight"
	elseif lvl == 5 then
		for i, y in { 26, 33, 40 } do
			ringY(c, 0, y, 0, 3 + i * 1.5, 0.3, if i % 2 == 0 then K.Cyan else K.Pink, 20)
		end
		local b = bx(c, "ViralSign", -3, 2, 5, 3, 4, 5.3, K.Dark)
		surfaceText(b, FRONT, "📶 VIRAL", K.Pink)
	end
end

-- Extras on far lots ----------------------------------------------------------
L.hover = function(c, _lvl)
	local spots = { { -74, -60, 6 }, { -66, -52, 10 }, { -58, -60, 14 }, { -66, -66, 18 } }
	for i, s in spots do
		bx(c, "HoverPlatform", s[1] - 3, s[3] - 0.4, s[2] - 3, s[1] + 3, s[3] + 0.4, s[2] + 3, K.Body2)
		nb(c, s[1] - 3.1, s[3] - 0.6, s[2] - 3.1, s[1] + 3.1, s[3] - 0.4, s[2] + 3.1, if i % 2 == 0 then K.Pink else K.Cyan)
		local g = ghost(cyl(c, "HoverGlow", s[1], s[3] - 2.4, s[2], 3, 2, K.Cyan, NEON))
		g.Transparency = 0.7
	end
end

L.secret = function(c0, _lvl)
	local c = sub(c0, -66, -62, FACE_PZ)
	bx(c, "HatchFrame", -4, 0, -4, 4, 0.4, 4, K.Body2)
	local hole = bx(c, "Hole", -3, 0.38, -3, 3, 0.42, 3, C(2, 2, 6), NEON)
	ghost(hole)
	ringY(c, 0, 0.45, 0, 3.4, 0.2, K.Purple, 18)
	for i = 0, 4 do
		bx(c, "SecretStep", -1.5, -0.4 - i * 0.6, 2.4 - i * 1.1, 1.5, 0.4 - i * 0.6, 3.4 - i * 1.1, K.Body)
	end
	local shaft = ghost(cyl(c, "LightShaft", 0, 0.4, 0, 5.4, 9, K.Purple, NEON))
	shaft.Transparency = 0.85
	local sign = bx(c, "SecretSign", -1, 2, -4.2, 1, 4, -4, K.Dark)
	surfaceText(sign, FRONT, "?", K.Purple)
	lamp(sign, K.Purple, 12, 1)
end

-- Player power-ups (left front yard) -------------------------------------------
-- Sprint Track: a neon running lane along the left wall, X -45.6..-40.6, Z 12..24
L.sprint = function(c, lvl)
	local x0, x1, z0, z1 = -45.6, -40.6, 12, 24
	if lvl == 1 then
		bx(c, "TrackLane", x0, 0, z0, x1, 0.3, z1, K.Body2)
		nb(c, x0, 0.28, z0, x0 + 0.25, 0.36, z1, K.Cyan)
		nb(c, x1 - 0.25, 0.28, z0, x1, 0.36, z1, K.Cyan)
		nb(c, (x0 + x1) / 2 - 0.08, 0.3, z0 + 0.5, (x0 + x1) / 2 + 0.08, 0.34, z1 - 0.5, K.White)
	elseif lvl == 2 then
		-- chevrons pointing to the gate
		for z = z0 + 1.5, z1 - 2, 2.5 do
			for _, sx in { -1, 1 } do
				local p = nb(c, -0.1, 0, -0.9, 0.1, 0.08, 0.9, K.Pink)
				p.CFrame = at(c, (x0 + x1) / 2 + sx * 0.6, 0.34, z) * CFrame.Angles(0, sx * 0.9, 0)
			end
		end
	elseif lvl == 3 then
		for _, z in { z0 + 0.4, z1 - 0.4 } do
			for _, x in { x0 - 0.1, x1 + 0.1 } do
				bx(c, "ArchPost", x - 0.2, 0.3, z - 0.2, x + 0.2, 4.6, z + 0.2, K.Metal, METALM)
			end
			nb(c, x0 - 0.3, 4.6, z - 0.25, x1 + 0.3, 4.9, z + 0.25, if z < 18 then K.Green else K.Red)
		end
	elseif lvl == 4 then
		local boost = nb(c, x0 + 0.8, 0.3, 17, x1 - 0.8, 0.42, 19.5, K.Gold)
		lamp(boost, K.Gold, 10, 0.8)
		for _, z in { 15, 21.5 } do
			glowBall(c, x1 + 0.4, 1.2, z, 0.5, K.Cyan, 6)
		end
	elseif lvl == 5 then
		board(c, x0 - 0.1, 5.2, x1 + 0.1, 6.8, z1 - 0.4, "SPEED", K.Cyan, K.Pink)
		for z = z0 + 1, z1 - 1, 2.75 do
			glowBall(c, x0 - 0.1, 2.2, z, 0.35, K.Gold, nil)
		end
	end
end

-- Gravity Pad: neon trampoline, centre (-33.5, 17), radius 3.3
L.jumppad = function(c, lvl)
	local cx, cz = -33.5, 17
	if lvl == 1 then
		cyl(c, "PadFrame", cx, 0, cz, 6.6, 0.8, K.Body2)
		local top = ghost(cyl(c, "PadTop", cx, 0.8, cz, 5.4, 0.08, K.Purple, NEON))
		top.Transparency = 0.25
		ringY(c, cx, 0.85, cz, 3.2, 0.25, K.Cyan, 20)
	elseif lvl == 2 then
		for i = 0, 5 do
			local a = i / 6 * 2 * math.pi
			cyl(c, "Spring", cx + math.cos(a) * 3.6, 0, cz + math.sin(a) * 3.6, 0.5, 1.4, K.Metal, METALM)
			glowBall(c, cx + math.cos(a) * 3.6, 1.5, cz + math.sin(a) * 3.6, 0.35, K.Pink, nil)
		end
	elseif lvl == 3 then
		for k, y in { 3, 5, 7 } do
			local r = 2.2 - k * 0.35
			local g = ghost(cyl(c, "GravityRing", cx, y, cz, r * 2, 0.12, K.Cyan, NEON))
			g.Transparency = 0.35
		end
	elseif lvl == 4 then
		local beam = ghost(cyl(c, "GravityBeam", cx, 0.9, cz, 4.6, 9, K.Purple, NEON))
		beam.Transparency = 0.85
		lamp(beam, K.Purple, 14, 0.8)
	elseif lvl == 5 then
		cyl(c, "SignPost", cx - 3.9, 0, cz - 3.9, 0.3, 5, K.Metal, METALM)
		board(c, cx - 6.2, 5, cx - 1.6, 6.6, cz - 3.7, "JUMP", K.Purple, K.Gold)
		ringY(c, cx, 10.5, cz, 2.4, 0.25, K.Gold, 20)
	end
end

-- Fame Tower (TowerService): the round lobby in the front yard, centre (-16, 4.5), steps radius 7,
-- door towards the gate. The floors above the roof are drawn by every client (UI/TowerScene) from
-- the model's "RoofCF" attribute; TowerService writes the owner's record on the "TowerSign" box.
L.fametower = function(c0, _lvl)
	local c = sub(c0, -16, 4.5, FACE_PZ)
	local roof = 12
	c.Model:SetAttribute("RoofCF", at(c, 0, roof, 0))
	cyl(c, "TowerStep", 0, 0, 0, 14, 0.5, K.Body2)
	ghost(cyl(c, "TowerStepGlow", 0, 0.1, 0, 14.4, 0.25, K.Pink, NEON))
	cyl(c, "TowerStep", 0, 0.5, 0, 12.4, 0.4, K.Body)
	ghost(cyl(c, "TowerStepGlow", 0, 0.55, 0, 12.7, 0.2, K.Cyan, NEON))
	cyl(c, "TowerLobby", 0, 0.9, 0, 10.4, 6.6, K.Body, METALM)
	ghost(cyl(c, "TowerBand", 0, 6.9, 0, 10.8, 0.35, K.Pink, NEON))
	for i = 0, 7 do
		local a = math.rad(i * 45 + 22.5)
		local cf = at(c, 0, 4.2, 0) * CFrame.Angles(0, a, 0)
		part(c, "TowerColumn", Vector3.new(1, 6.6, 1), cf * cn(0, 0, 5.3), K.Metal, METALM)
		ghost(part(c, "TowerColumnGlow", Vector3.new(0.3, 5.6, 0.2), cf * cn(0, 0, 5.85), if i % 2 == 0 then K.Cyan else K.Pink, NEON))
	end
	-- door with the prompt
	bx(c, "TowerDoorFrame", -2.7, 0.9, 4.7, 2.7, 6.2, 5.7, K.Metal, METALM)
	local door = nb(c, -2.1, 0.9, 5.7, 2.1, 5.6, 5.9, K.Pink)
	door.Name = "TowerDoor"
	door.Transparency = 0.25
	lamp(door, K.Pink, 12, 1)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "TowerPrompt"
	prompt.ObjectText = "Fame Tower"
	prompt.ActionText = "Send an influencer"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 14
	prompt.RequiresLineOfSight = false
	prompt.Parent = door
	-- screens on all four sides: owner + record, readable from outside the base
	cyl(c, "TowerNeck", 0, 7.5, 0, 9, 0.4, K.Metal, METALM)
	local screen = bx(c, "TowerSign", -5.4, 7.9, -5.4, 5.4, 11.3, 5.4, K.Dark)
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Left, Enum.NormalId.Right } do
		surfaceText(screen, face, "FAME TOWER", K.White)
	end
	for _, y in { 7.75, 11.2 } do
		nb(c, -5.6, y, -5.6, 5.6, y + 0.25, 5.6, if y < 9 then K.Cyan else K.Pink)
	end
	cyl(c, "TowerRoof", 0, 11.4, 0, 12, roof - 11.4, K.Metal, METALM)
end

-- Fusion Machine (FusionService + UI/Fusion): tube A, chamber and tube B in a row along local X, lever in front of the
-- chamber, screen above. The show (Shared.FusionScene) works in studs from "MachineCF": tubes at x = +-4.9, floors at
-- y = 0.9 here have to match TUBE_X and FLOOR there.
L.fusion = function(c0, _lvl)
	local c = sub(c0, 19.2, 12.5, FACE_NX)
	c.Model:SetAttribute("MachineCF", at(c, 0, 0, 0))

	local function prompt(name: string, action: string, hold: number, x: number, y: number, z: number, parent: BasePart)
		local spot = Instance.new("Attachment")
		spot.Name = name .. "Spot"
		spot.CFrame = parent.CFrame:ToObjectSpace(at(c, x, y, z))
		spot.Parent = parent
		local p = Instance.new("ProximityPrompt")
		p.Name = name
		p.ObjectText = "Fusion Machine"
		p.ActionText = action
		p.HoldDuration = hold
		p.MaxActivationDistance = 9
		p.RequiresLineOfSight = false
		p.Parent = spot
	end
	-- glass cylinder with a floor and a lid
	local function tube(x: number, d: number, top: number, color: Color3): BasePart
		local base = cyl(c, "TubeBase", x, 0, 0, d, 0.9, K.Metal, METALM)
		local glass = cyl(c, "TubeGlass", x, 0.9, 0, d - 0.5, top - 0.9, K.Glass, GLASS)
		glass.Transparency = 0.8
		glass.CastShadow = false
		cyl(c, "TubeLid", x, top, 0, d, 0.7, K.Metal, METALM)
		ringY(c, x, 0.95, 0, d / 2 - 0.1, 0.22, color, 20)
		ringY(c, x, top - 0.05, 0, d / 2 - 0.1, 0.22, color, 20)
		local light = ghost(cyl(c, "TubeLight", x, 0.88, 0, d - 0.9, 0.06, color, NEON))
		lamp(light, color, 9, 1)
		return base
	end

	bx(c, "FusionPlate", -7.3, 0, -2.8, 7.3, 0.2, 2.9, K.Body2, METALM)
	nb(c, -7.3, 0.2, 2.75, 7.3, 0.3, 2.95, K.Purple)
	for i, side in { "A", "B" } do
		local x = if i == 1 then -4.9 else 4.9
		local color = if i == 1 then K.Cyan else K.Pink
		local base = tube(x, 4.6, 6.6, color)
		prompt("FusePrompt" .. side, "Put influencer in", 0, x, 2.4, 2.4, base)
		-- glass pipe over the top into the chamber
		local up = cyl(c, "Pipe", x, 7.3, 0, 1.3, 1.9, color, GLASS)
		local over = cylX(c, "Pipe", x / 2, 8.55, 0, 1.3, 4.9, color, GLASS)
		for _, p in { up, over } do
			p.Transparency = 0.45
			ghost(p)
		end
		ball(c, "PipeElbow", x, 8.6, 0, 1.7, K.Metal, METALM)
		-- battery with glowing cells behind the gap between tube and chamber
		bx(c, "Battery", x / 2 - 0.7, 0.2, -2.7, x / 2 + 0.7, 5, -1.8, K.Dark, METALM)
		for n = 0, 3 do
			nb(c, x / 2 - 0.5, 0.8 + n * 1.05, -1.85, x / 2 + 0.5, 1.5 + n * 1.05, -1.7, color)
		end
	end
	tube(0, 5, 7.3, K.Purple)
	cyl(c, "ChamberTop", 0, 8, 0, 3.4, 1, K.Metal, METALM)

	-- screen
	for _, x in { -2.2, 2.2 } do
		cyl(c, "ScreenPost", x, 7.9, 0.9, 0.4, 1.6, K.Metal, METALM)
	end
	local screen = board(c, -4.4, 9.5, 4.4, 12.3, 1.2, "FUSION MACHINE", K.White, K.Purple)
	screen.Name = "FuseScreen"
	for _, x in { -3.4, 3.4 } do
		cyl(c, "Antenna", x, 12.4, 0.95, 0.2, 1.5, K.Metal, METALM)
		glowBall(c, x, 14, 0.95, 0.7, if x < 0 then K.Cyan else K.Pink)
	end

	-- lever: UI/Fusion turns "LeverArm" and "LeverKnob" around "LeverCF"
	local stand = cyl(c, "LeverStand", 2.45, 0.2, 3.5, 1.3, 1.9, K.Dark, METALM)
	ringY(c, 2.45, 2.05, 3.5, 0.65, 0.16, K.Gold, 12)
	c.Model:SetAttribute("LeverCF", at(c, 2.45, 2.1, 3.5))
	ghost(cyl(c, "LeverArm", 2.45, 2.1, 3.5, 0.3, 1.7, K.Metal, METALM))
	ghost(ball(c, "LeverKnob", 2.45, 3.9, 3.5, 0.85, K.Red, NEON))
	prompt("LeverPrompt", "FUSE!", 0.6, 2.45, 2.8, 3.6, stand)
end

-- Airship (tag "Airship"): hovers in front of the HQ roof, right of the main path. X -2.5..41, Z -13..1,
-- Y 61..80. It must stay clear of the Fame Tower: that deck ends at X -7 and passes every height as
-- the tower grows. PlotService writes the texts (AirshipName / AirshipStatus) on both boards,
-- Airships.client makes it bob around HomeCF. Nothing on it collides.
L.airship = function(c0, _lvl)
	local c = sub(c0, 20, -6, FACE_PZ, 72)
	local m = c.Model
	m.ModelStreamingMode = Enum.ModelStreamingMode.Persistent -- visible from every island
	m:SetAttribute("HomeCF", at(c, 0, 0, 0))

	local function egg(name: string, x: number, y: number, sx: number, sy: number, sz: number, color: Color3, mat: Enum.Material?): BasePart
		local p = ghost(part(c, name, Vector3.new(sx, sy, sz), at(c, x, y, 0), color, mat))
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
		return p
	end
	-- hull along X, nose to the right
	egg("Hull", 0, 0, 40, 13, 13, K.White)
	egg("HullNose", 15.6, 0, 10, 8.6, 8.6, K.Pink)
	egg("HullTail", -15.6, 0, 10, 8.6, 8.6, K.Pink)
	-- glowing hoops around the hull (radius follows the ellipsoid)
	for _, x in { -12.5, 12.5 } do
		local r = 6.5 * math.sqrt(1 - (x / 20) ^ 2)
		ghost(cylX(c, "HullHoop", x, 0, 0, r * 2 + 0.5, 0.5, K.Cyan, NEON))
	end
	-- tail fins
	for i = 0, 3 do
		local cf = at(c, -18, 0, 0) * CFrame.Angles(i * math.pi / 2, 0, 0)
		ghost(part(c, "Fin", Vector3.new(6, 4, 0.5), cf * cn(0, 4, 0), K.Purple))
		ghost(part(c, "FinGlow", Vector3.new(6.2, 0.35, 0.7), cf * cn(0, 6.1, 0), K.Pink, NEON))
	end
	-- cabin with windows and two engines
	ghost(bx(c, "Cabin", -5, -9.4, -2, 5, -6, 2, K.Body2, METALM))
	nb(c, -5.1, -8.2, -2.1, 5.1, -7.2, 2.1, K.Gold)
	nb(c, -4.6, -9.6, -1.6, 4.6, -9.3, 1.6, K.Cyan)
	for _, sz in { -1, 1 } do
		ghost(bx(c, "EngineArm", -3.4, -8, sz * 2, -2.6, -7.5, sz * 3.6, K.Metal, METALM))
		ghost(cylX(c, "Engine", -3, -7.75, sz * 4, 1.6, 3, K.Metal, METALM))
		ghost(bx(c, "Propeller", -4.8, -9.75, sz * 4 - 0.25, -4.6, -5.75, sz * 4 + 0.25, K.White))
	end
	-- boards on both sides, tilted a little towards people on the ground
	for side = 0, 1 do
		local cf = at(c, 0, 0, 0) * CFrame.Angles(0, side * math.pi, 0) * CFrame.Angles(math.rad(8), 0, 0) * cn(0, -0.3, 6.3)
		ghost(part(c, "AirshipFrame", Vector3.new(23, 8.4, 0.6), cf, K.Gold, NEON))
		local screen = ghost(part(c, "AirshipBoard", Vector3.new(22.2, 7.6, 0.6), cf * cn(0, 0, 0.12), K.Dark))
		local name = surfaceText(screen, FRONT, string.upper(c.Owner), K.White)
		name.Name = "AirshipName"
		name.Position = UDim2.fromScale(0.03, 0.05)
		name.Size = UDim2.fromScale(0.94, 0.52)
		local gui = name.Parent :: SurfaceGui
		gui.MaxDistance = 4000
		local status = name:Clone()
		status.Name = "AirshipStatus"
		status.Text = ""
		status.TextColor3 = K.Gold
		status.Position = UDim2.fromScale(0.03, 0.59)
		status.Size = UDim2.fromScale(0.94, 0.34)
		status.Parent = gui
	end
	for _, x in { -17, 0, 17 } do
		ghost(ball(c, "Beacon", x, if x == 0 then 6.8 else 4.6, 0, 0.9, K.Red, NEON))
	end
	m:AddTag("Airship")
end

-- Lucky Clover shrine (right of the fountain, centre (14, -5), footprint X 11..17, Z -8..-2)
-- a neon four-leaf clover hologram that grows with every level of crate luck
local function clover(c: Ctx, x: number, y: number, z: number, size: number, color: Color3)
	for k = 0, 3 do
		local a = math.pi / 4 + k * math.pi / 2
		for _, da in { -0.38, 0.38 } do
			local la = a + da
			local b = ghost(ball(c, "CloverLeaf", x + math.cos(la) * size * 0.95, y + math.sin(la) * size * 0.95, z, size * 1.1, color, NEON))
			b.Transparency = 0.1
		end
	end
	glowBall(c, x, y, z, size * 0.7, K.Gold, nil)
	local stem = nb(c, x - size * 0.09, y - size * 2.2, z - size * 0.09, x + size * 0.09, y - size * 0.3, z + size * 0.09, color)
	stem.Transparency = 0.1
end

L.luck = function(c, lvl)
	local cx, cz = 14, -5
	if lvl == 1 then
		cyl(c, "ShrineBase", cx, 0, cz, 5.4, 0.6, K.Body2)
		ringY(c, cx, 0.65, cz, 2.6, 0.22, K.Green, 18)
		cyl(c, "ShrinePillar", cx, 0.6, cz, 1.2, 2.4, K.Metal, METALM)
		local cap = ghost(cyl(c, "ShrineCap", cx, 3, cz, 1.8, 0.2, K.Green, NEON))
		lamp(cap, K.Green, 12, 0.8)
		clover(c, cx, 5, cz, 0.6, K.Green)
	elseif lvl == 2 then
		local beam = ghost(cyl(c, "LuckBeam", cx, 3.2, cz, 2.4, 5.5, K.Green, NEON))
		beam.Transparency = 0.82
		for _, y in { 4, 6.2 } do
			ringY(c, cx, y, cz, 1.9, 0.14, K.Gold, 14)
		end
	elseif lvl == 3 then
		-- lucky coins orbiting the clover
		for i = 0, 5 do
			local a = i / 6 * 2 * math.pi
			local coin = ghost(cylZ(c, "LuckCoin", cx + math.cos(a) * 2.4, 5 + math.sin(a * 2) * 0.4, cz + math.sin(a) * 2.4, 0.8, 0.14, K.Gold, NEON))
			coin.CFrame = coin.CFrame * CFrame.Angles(0, a, 0)
		end
	elseif lvl == 4 then
		-- rainbow arch over the shrine
		local cols = { K.Red, K.Orange, K.Gold, K.Green, K.Cyan, K.Purple }
		for i, col in cols do
			ringZ(c, cx, 0.6, cz - 1.8, 4.6 - (i - 1) * 0.24, 0.22, col, 16, 0, math.pi)
		end
	elseif lvl == 5 then
		clover(c, cx, 9.6, cz, 1.1, K.Gold)
		board(c, cx - 2.3, 0.9, cx + 2.3, 2.1, cz + 3.1, "LUCK", K.Green, K.Gold)
		glowBall(c, cx, 12.6, cz, 0.6, K.White, 18)
	end
end

-- Crate drone hub (east corner deck, X 76.5..83.5, Z -65.5..-58.5). CrateDroneService docks the
-- flying drones on the "DroneDock" deck (top y 14.4).
L.cratedrones = function(c0, lvl)
	local c = sub(c0, 80, -62, FACE_PZ)
	if lvl == 1 then
		bx(c, "HubFoot", -3.5, 0, -3.5, 3.5, 0.6, 3.5, K.Body2)
		nb(c, -3.6, 0.3, -3.6, 3.6, 0.65, 3.6, K.Cyan)
		cyl(c, "HubMast", 0, 0.6, 0, 2.4, 13.4, K.Metal, METALM)
		for _, y in { 4, 8, 12 } do
			ringY(c, 0, y, 0, 1.4, 0.2, K.Cyan, 12)
		end
		local dock = bx(c, "DroneDock", -3.5, 14, -3.5, 3.5, 14.4, 3.5, K.Body2)
		dock.Name = "DroneDock"
		nb(c, -3.6, 13.8, -3.6, 3.6, 14, 3.6, K.Cyan)
		ringY(c, 0, 14.5, 0, 2.6, 0.15, K.Gold, 18)
		local sign = bx(c, "HubSign", -2.4, 1.6, 1.25, 2.4, 3.2, 1.45, K.Dark)
		surfaceText(sign, FRONT, "🚁 DRONES", K.Cyan)
	elseif lvl == 2 then
		-- side pads towards the deck centre and the circle (the outer sides hold the wall + watchtower)
		bx(c, "DockArm", -6, 13.6, -0.6, -3.5, 14, 0.6, K.Metal, METALM)
		cyl(c, "SidePad", -6.2, 13.6, 0, 2.6, 0.4, K.Body2)
		ringY(c, -6.2, 14.1, 0, 1.2, 0.12, K.Pink, 12)
		bx(c, "DockArm", -0.6, 13.6, 3.5, 0.6, 14, 6, K.Metal, METALM)
		cyl(c, "SidePad", 0, 13.6, 6.2, 2.6, 0.4, K.Body2)
		ringY(c, 0, 14.1, 6.2, 1.2, 0.12, K.Pink, 12)
	elseif lvl == 3 then
		cyl(c, "RadarPost", 0, 14.4, -2.6, 0.3, 2.4, K.Metal, METALM)
		local dish = cylZ(c, "RadarDish", 0, 17.2, -2.4, 3, 0.3, K.White)
		dish.CFrame = dish.CFrame * CFrame.Angles(0.5, 0, 0)
		glowBall(c, 0, 17.2, -2.1, 0.4, K.Red, 8)
	elseif lvl == 4 then
		board(c, -3.4, 16, 3.4, 18, 3.4, "DRONE HUB", K.Cyan, K.Pink)
		for _, sx in { -1, 1 } do
			bx(c, "SignLeg", sx * 3 - 0.15, 14.4, 3.1, sx * 3 + 0.15, 16, 3.3, K.Metal, METALM)
		end
	elseif lvl == 5 then
		for _, q in { { -3.5, -3.5 }, { 3.5, -3.5 }, { -3.5, 3.5 }, { 3.5, 3.5 } } do
			glowBall(c, q[1], 14.9, q[2], 0.5, K.Gold, 10)
		end
		ringY(c, 0, 19.5, 0, 4, 0.25, K.Gold, 24)
	end
end

-- Base expansion slabs ------------------------------------------------------------
L.expand = function(c, lvl)
	local rects = BaseBuilder.Land(lvl)
	-- the rects this level adds
	local before = #BaseBuilder.Land(lvl - 1)
	for i = before + 1, #rects do
		local r = rects[i]
		local z1 = r.Z1
		if r.Name == "West" or r.Name == "East" then
			z1 = 42 -- wings reach the plot front like the main plot
		end
		bx(c, "Deck", r.X0, -1, r.Z0, r.X1, 0, z1, K.Floor)
		local tiles = bx(c, "DeckTop", r.X0, 0, r.Z0, r.X1, 0.1, z1, K.Tile)
		tiles.Material = Enum.Material.Slate
		-- neon edges on the outside of the new land
		local mx = (r.X0 + r.X1) / 2
		if r.X0 < -47 then
			nb(c, r.X0, 0, r.Z0, r.X0 + 0.4, 0.25, z1, K.Cyan)
		end
		if r.X1 > 47 then
			nb(c, r.X1 - 0.4, 0, r.Z0, r.X1, 0.25, z1, K.Cyan)
		end
		if r.Z0 < -43 or r.Name ~= "Back" then
			nb(c, r.X0, 0, r.Z0, r.X1, 0.25, r.Z0 + 0.4, K.Cyan)
		end
		if r.Name == "West" or r.Name == "East" then
			nb(c, r.X0, 0, z1 - 0.4, r.X1, 0.25, z1, K.Cyan)
		end
		-- support pillars under the deck edge
		for z = r.Z0 + 6, z1 - 6, 18 do
			local x = if mx < 0 then r.X0 + 1 else r.X1 - 1
			if r.Name ~= "Back" then
				glowBall(c, x, 0.35, z, 0.5, K.Pink)
			end
		end
	end
end

----------------------------------------------------------------------
-- Composites (rebuilt whole)
----------------------------------------------------------------------
BaseBuilder.CompositeOf = {
	wall = "defense",
	reinforce = "defense",
	wallheight = "defense",
	towers = "defense",
	lasers = "defense",
	streetlamps = "lamps",
	neonfloor = "neonfloor",
} :: { [string]: string }
BaseBuilder.Composites = { "defense", "lamps", "neonfloor" }

local CB: { [string]: (Ctx) -> () } = {}

CB.defense = function(c)
	local exp = lvlOf(c, "expand")
	local wl, rl, hl = lvlOf(c, "wall"), lvlOf(c, "reinforce"), lvlOf(c, "wallheight")
	local tl, ll = lvlOf(c, "towers"), lvlOf(c, "lasers")
	-- wall height: 3x the v2 wall in the world at Lv.0 (Wiktor: the fence was far too low), up to ~2x more with Wall Height
	local h = 7 + 2.2 * hl
	local t = 0.8 + 0.2 * rl
	if wl > 0 then
		for _, e in landEdges(exp) do
			local alongX = e.Z0 == e.Z1
			-- wall slab sits inside the land edge (front edge centred on the gate line)
			local function seg(y0: number, y1: number, inset0: number, inset1: number): (number, number, number, number, number, number)
				if alongX then
					local z = e.Z0
					local za, zb
					if e.NZ > 0 then
						za, zb = z - t / 2 + inset0, z + t / 2 - inset1 -- front: centred on the gate line
					else
						za, zb = z + inset0, z + t - inset1
					end
					return e.X0, y0, za, e.X1, y1, zb
				else
					local x = e.X0
					local xa, xb
					if e.NX < 0 then
						xa, xb = x + inset0, x + t - inset1
					else
						xa, xb = x - t + inset1, x - inset0
					end
					return xa, y0, e.Z0, xb, y1, e.Z1
				end
			end
			local x0, y0, z0, x1, y1, z1 = seg(0, h * 0.35, 0, 0)
			bx(c, "WallBase", x0, y0, z0, x1, y1, z1, K.Body)
			x0, y0, z0, x1, y1, z1 = seg(h * 0.35, h, t * 0.25, t * 0.25)
			local g = bx(c, "WallGlass", x0, y0, z0, x1, y1, z1, K.Glass, GLASS)
			g.Transparency = 0.5
			g.CastShadow = false
			x0, y0, z0, x1, y1, z1 = seg(h, h + 0.3, 0, 0)
			nb(c, x0, y0, z0, x1, y1, z1, K.Cyan)
			if wl >= 3 then
				x0, y0, z0, x1, y1, z1 = seg(h * 0.35 - 0.15, h * 0.35 + 0.15, -0.05, -0.05)
				nb(c, x0, y0, z0, x1, y1, z1, K.Pink)
			end
			if wl >= 4 then
				x0, y0, z0, x1, y1, z1 = seg(0, 0.3, -0.08, -0.08)
				nb(c, x0, y0, z0, x1, y1, z1, K.Purple)
			end
			-- posts every ~12 studs
			local len = if alongX then e.X1 - e.X0 else e.Z1 - e.Z0
			if wl >= 2 then
				local n = math.max(1, math.floor(len / 12))
				for i = 0, n do
					local u = i / n
					local px = if alongX then e.X0 + (e.X1 - e.X0) * u else (x0 + x1) / 2
					local pz = if alongX then (z0 + z1) / 2 else e.Z0 + (e.Z1 - e.Z0) * u
					bx(c, "WallPost", px - 0.7, 0, pz - 0.7, px + 0.7, h + 0.6, pz + 0.7, K.Metal, METALM)
					if wl >= 5 then
						glowBall(c, px, h + 1.1, pz, 0.8, if i % 2 == 0 then K.Gold else K.Cyan, if i % 2 == 0 then 10 else nil)
					end
				end
			end
			-- armor plates on the outer face
			if rl > 0 then
				local ph = h * 0.3 + 0.25 * rl
				local n = math.max(1, math.floor(len / 6))
				for i = 0, n - 1 do
					local u0, u1 = (i + 0.3) / n, (i + 0.7) / n
					local ax0, az0, ax1, az1
					if alongX then
						ax0, ax1 = e.X0 + (e.X1 - e.X0) * u0, e.X0 + (e.X1 - e.X0) * u1
						local zo = if e.NZ > 0 then math.max(z0, z1) else math.min(z0, z1)
						az0, az1 = zo, zo + e.NZ * 0.35
					else
						az0, az1 = e.Z0 + (e.Z1 - e.Z0) * u0, e.Z0 + (e.Z1 - e.Z0) * u1
						local xo = if e.NX > 0 then math.max(x0, x1) else math.min(x0, x1)
						ax0, ax1 = xo, xo + e.NX * 0.35
					end
					ghost(bx(c, "ArmorPlate", ax0, 0.3, az0, ax1, ph, az1, K.Metal, METALM))
					if rl >= 3 then
						local ex0, ez0, ex1, ez1 = ax0, az0, ax1, az1
						if alongX then
							ez0, ez1 = az1, az1 + e.NZ * 0.05
						else
							ex0, ex1 = ax1, ax1 + e.NX * 0.05
						end
						nb(c, ex0, ph - 0.25, ez0, ex1, ph - 0.1, ez1, K.Red)
					end
				end
			end
			-- laser lines above the wall
			for k = 1, ll do
				x0, y0, z0, x1, y1, z1 = seg(h + 0.6 * k + 0.4, h + 0.6 * k + 0.55, t * 0.4, t * 0.4)
				nb(c, x0, y0, z0, x1, y1, z1, K.Red)
			end
		end
	end
	-- watchtowers standing on the land corners (front-left, front-right, back-left, back-right),
	-- big castle-style towers (Wiktor: 3x bigger than v2 -> k = 2 in design units, x Scale in the world)
	if tl > 0 then
		local lx0, lx1, lz0, lz1 = landBounds(exp)
		local bx0, bx1 = lx0, lx1
		if exp == 3 then
			bx0, bx1 = -48, 48 -- back deck without the corner decks
		end
		local corners = { { lx0, lz1 }, { lx1, lz1 }, { bx0, lz0 }, { bx1, lz0 } }
		local k = 2
		local th = 26 + (if tl >= 5 then 4 else 0)
		for i = 1, math.min(tl, 4) do
			local x, z = corners[i][1], corners[i][2]
			local fz = if i <= 2 then 1 else -1 -- side facing away from the base centre
			bx(c, "TowerLeg", x - 1.5 * k, 0, z - 1.5 * k, x + 1.5 * k, th, z + 1.5 * k, K.Metal, METALM)
			for _, sx in { -1, 1 } do
				nb(c, x + sx * 1.45 * k - 0.15 * k, 0.5, z + fz * 1.45 * k - 0.15 * k, x + sx * 1.45 * k + 0.15 * k, th, z + fz * 1.45 * k + 0.15 * k, K.Red)
			end
			for yy = 6, th - 4, 8 do
				nb(c, x - 1.55 * k, yy, z - 1.55 * k, x + 1.55 * k, yy + 0.4, z + 1.55 * k, K.Cyan)
			end
			bx(c, "TowerDeck", x - 2.4 * k, th, z - 2.4 * k, x + 2.4 * k, th + 0.5 * k, z + 2.4 * k, K.Body2)
			gl(c, x - 2.2 * k, th + 0.5 * k, z - 2.2 * k, x + 2.2 * k, th + 3 * k, z + 2.2 * k, 0.5)
			bx(c, "TowerRoof", x - 2.6 * k, th + 3 * k, z - 2.6 * k, x + 2.6 * k, th + 3.5 * k, z + 2.6 * k, K.Body)
			nb(c, x - 2.7 * k, th + 3.2 * k, z - 2.7 * k, x + 2.7 * k, th + 3.5 * k, z + 2.7 * k, K.Red)
			local top = th + 3.5 * k
			if i == 1 then
				local head = ball(c, "TurretHead", x, top + 1.4 * k, z, 1.8 * k, K.Metal, METALM)
				local barrel = cylZ(c, "TurretBarrel", x, top + 1.4 * k, z + 1.4 * k, 0.45 * k, 2.4 * k, K.Red, NEON)
				ghost(barrel)
				c.Out.TurretHead = head
				c.Out.TurretBarrel = barrel
			else
				glowBall(c, x, top + 1.2 * k, z, 0.8 * k, K.Red, 16)
			end
			if ll > 0 then
				-- laser emitters
				for _, dx in { -1.8, 1.8 } do
					nb(c, x + dx * k - 0.25 * k, th + 1.4 * k, z - 0.25 * k, x + dx * k + 0.25 * k, th + 1.9 * k, z + 0.25 * k, K.Red)
				end
			end
			if tl >= 5 then
				ringY(c, x, top + 2.8 * k, z, 1.6 * k, 0.2 * k, K.Gold, 14)
			end
		end
	end
end

local function lampSpots(exp: number): { { number } }
	local spots = { { -5.5, -1 }, { 5.5, -1 }, { -5.5, 11 }, { 5.5, 11 }, { -5.5, 27 }, { 5.5, 27 }, { -20, -13 }, { 20, -13 } }
	if exp >= 1 then
		for _, z in { -27, -13, 1, 15 } do
			table.insert(spots, { -61.5, z })
		end
	end
	if exp >= 2 then
		for _, z in { -27, -13 } do
			table.insert(spots, { 61, z })
		end
	end
	if exp >= 3 then
		for _, x in { -27, -9, 9, 27 } do
			table.insert(spots, { x, -49 })
		end
	end
	if exp >= 4 then
		table.insert(spots, { -75, -45 })
		table.insert(spots, { 75, -45 })
	end
	return spots
end

CB.lamps = function(c)
	if lvlOf(c, "streetlamps") <= 0 then
		return
	end
	for i, s in lampSpots(lvlOf(c, "expand")) do
		local x, z = s[1], s[2]
		cyl(c, "LampPole", x, 0, z, 0.5, 9, K.Metal, METALM)
		cyl(c, "LampFoot", x, 0, z, 1.2, 0.5, K.Body2)
		local head = glowBall(c, x, 9.5, z, 1.3, if i % 2 == 0 then K.Pink else K.Cyan, 18)
		head.Name = "LampHead"
		ringY(c, x, 9.5, z, 1, 0.15, K.White, 10)
	end
end

CB.neonfloor = function(c)
	if lvlOf(c, "neonfloor") <= 0 then
		return
	end
	local cols = { K.Cyan, K.Pink, K.Purple }
	for ri, r in BaseBuilder.Land(lvlOf(c, "expand")) do
		local col = cols[(ri - 1) % #cols + 1]
		for x = r.X0 + 6, r.X1 - 1, 12 do
			nb(c, x - 0.15, 0.1, r.Z0, x + 0.15, 0.15, r.Z1, col).Transparency = 0.15
		end
		for z = r.Z0 + 6, r.Z1 - 1, 12 do
			nb(c, r.X0, 0.1, z - 0.15, r.X1, 0.15, z + 0.15, col).Transparency = 0.15
		end
	end
end

----------------------------------------------------------------------
-- Public API
----------------------------------------------------------------------
local function newModel(name: string): Model
	local m = Instance.new("Model")
	m.Name = name
	return m
end

function BaseBuilder.IsComposite(id: string): boolean
	return BaseBuilder.CompositeOf[id] ~= nil
end

-- builds what `level` of `id` adds. base = data.Base (levels), owner = display name
function BaseBuilder.BuildLevel(id: string, level: number, frame: CFrame, base: { [string]: number }?, owner: string?): Built
	local model = newModel(string.format("Base_%s_%d", id, level))
	model:SetAttribute("BuildingId", id)
	model:SetAttribute("Level", level)
	local c = { Frame = frame, Model = model, Out = { Pads = {} }, Base = base or {}, Owner = owner or "" }
	local fn = L[id]
	if fn then
		fn(c, level)
	end
	return { Model = model, Pads = c.Out.Pads, TurretHead = c.Out.TurretHead, TurretBarrel = c.Out.TurretBarrel }
end

function BaseBuilder.BuildComposite(key: string, frame: CFrame, base: { [string]: number }?, owner: string?): Built
	local model = newModel("Base_" .. key)
	model:SetAttribute("Composite", key)
	local c = { Frame = frame, Model = model, Out = { Pads = {} }, Base = base or {}, Owner = owner or "" }
	local fn = CB[key]
	if fn then
		fn(c)
	end
	return { Model = model, Pads = c.Out.Pads, TurretHead = c.Out.TurretHead, TurretBarrel = c.Out.TurretBarrel }
end

return BaseBuilder
