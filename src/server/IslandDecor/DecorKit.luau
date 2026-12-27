-- DecorKit: small builder used by HubDecor and the other hub models.
-- A prop is a Model built from anchored parts around `cf` (ground point, local -Z = the prop's front).
-- Rules that keep it cheap on phones:
--   * a part collides only when the prop is `solid` and the part is chunky and near the ground,
--   * non-colliding parts are also invisible to raycasts and touches,
--   * only big non-neon parts cast shadows.
local WorldText = require(game:GetService("ReplicatedStorage").Shared.WorldText)

local DecorKit = {}
DecorKit.__index = DecorKit

export type Ctx = {
	Parent: Instance, -- folder for the props
	IsBlocked: (Vector3, number) -> boolean, -- near a road / a blocker of the map
	Block: (Vector3, number) -> (), -- reserve ground so no crate spawns inside a prop
	Roads: { any }, -- { A, B, W }
	Breakable: ((Model) -> ())?, -- turn a finished prop into a smashable one
}

DecorKit.PartCount = 0

local colorCache: { [string]: Color3 } = {}
local function col(hex: string): Color3
	local c = colorCache[hex]
	if not c then
		c = Color3.fromHex(hex)
		colorCache[hex] = c
	end
	return c
end

function DecorKit.new(name: string, cf: CFrame, solid: boolean?): any
	local m = Instance.new("Model")
	m.Name = name
	return setmetatable({ Model = m, CF = cf, Solid = solid == true }, DecorKit)
end

local function add(self: any, class: string, shape: Enum.PartType?, size: Vector3, rel: CFrame, hex: string, mat: string?): any
	local p = Instance.new(class) :: any
	p.Anchored = true
	if shape then
		p.Shape = shape
	end
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Size = size
	p.CFrame = self.CF * rel
	p.Color = col(hex)
	p.Material = (Enum.Material :: any)[mat or "SmoothPlastic"]
	local neon = mat == "Neon"
	local x, y, z = size.X, size.Y, size.Z
	local chunky = (if x >= 1.4 then 1 else 0) + (if y >= 1.4 then 1 else 0) + (if z >= 1.4 then 1 else 0)
	local low = rel.Position.Y - math.max(x, y, z) / 2 < 9
	local collide = self.Solid and not neon and chunky >= 2 and low
	p.CanCollide = collide
	p.CanQuery = collide
	p.CanTouch = false
	p.CastShadow = not neon and x * y * z > 60
	p.Parent = self.Model
	DecorKit.PartCount += 1
	return p
end

local function rot(r: { number }?): CFrame
	if not r then
		return CFrame.new()
	end
	return CFrame.Angles(math.rad(r[1]), math.rad(r[2]), math.rad(r[3]))
end

-- box: centre x,y,z / size / colour / material / rotation in degrees
function DecorKit:B(x: number, y: number, z: number, sx: number, sy: number, sz: number, hex: string, mat: string?, r: { number }?): any
	return add(self, "Part", nil, Vector3.new(sx, sy, sz), CFrame.new(x, y, z) * rot(r), hex, mat)
end

-- wedge: tall side at local +Z
function DecorKit:W(x: number, y: number, z: number, sx: number, sy: number, sz: number, hex: string, mat: string?, r: { number }?): any
	return add(self, "WedgePart", nil, Vector3.new(sx, sy, sz), CFrame.new(x, y, z) * rot(r), hex, mat)
end

-- cylinder standing up (height h, diameter d); `r` tilts it
function DecorKit:C(x: number, y: number, z: number, h: number, d: number, hex: string, mat: string?, r: { number }?): any
	return add(self, "Part", Enum.PartType.Cylinder, Vector3.new(h, d, d), CFrame.new(x, y, z) * rot(r) * CFrame.Angles(0, 0, math.pi / 2), hex, mat)
end

-- disc facing the front (axis = Z)
function DecorKit:D(x: number, y: number, z: number, thick: number, d: number, hex: string, mat: string?): any
	return add(self, "Part", Enum.PartType.Cylinder, Vector3.new(thick, d, d), CFrame.new(x, y, z) * CFrame.Angles(0, math.pi / 2, 0), hex, mat)
end

function DecorKit:S(x: number, y: number, z: number, d: number, hex: string, mat: string?): any
	return add(self, "Part", Enum.PartType.Ball, Vector3.new(d, d, d), CFrame.new(x, y, z), hex, mat)
end

-- ring of n boxes in the XY plane (faces the front). colours alternate
function DecorKit:Ring(x: number, y: number, z: number, radius: number, n: number, thick: number, depth: number, colors: { string }, mat: string?)
	local len = 2 * math.pi * (radius + thick / 2) / n + 0.05
	for i = 0, n - 1 do
		local a = i / n * 360
		local ra = math.rad(a)
		self:B(x + radius * math.cos(ra), y + radius * math.sin(ra), z, thick, len, depth, colors[i % #colors + 1], mat, { 0, 0, a })
	end
end

-- text panel readable from the front
function DecorKit:T(x: number, y: number, z: number, w: number, h: number, text: string, fg: string, bg: string, reach: number?): any
	local p = self:B(x, y, z, w, h, 0.4, bg)
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 16
	sg.LightInfluence = 0
	sg.Parent = p
	WorldText.Sign(sg, text, reach)
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundColor3 = col(bg)
	t.BorderSizePixel = 0
	t.Text = text
	t.TextScaled = true
	t.Font = Enum.Font.FredokaOne
	t.TextColor3 = col(fg)
	t.Parent = sg
	return p
end

function DecorKit:Done(parent: Instance): Model
	self.Model.Parent = parent
	return self.Model
end

----------------------------------------------------------------------
-- Placement
----------------------------------------------------------------------
-- distance from p to the edge of the nearest road (big number when there is none)
function DecorKit.RoadGap(ctx: Ctx, p: Vector3): number
	local best = math.huge
	local f = Vector3.new(p.X, 0, p.Z)
	for _, s in ctx.Roads do
		if s.W > 0 then
			local ab = s.B - s.A
			local l2 = ab:Dot(ab)
			local t = if l2 < 1e-6 then 0 else math.clamp((f - s.A):Dot(ab) / l2, 0, 1)
			best = math.min(best, (f - (s.A + ab * t)).Magnitude - s.W / 2)
		end
	end
	return best
end

-- Places props on one island. `inside(p, margin)` = p is on the island and not on a plot.
-- Put()     : hand-placed prop; skipped when the spot is blocked (road, plot, other thread's building).
-- Scatter() : fills what is left with small random items.
local Placer = {}
Placer.__index = Placer

export type Item = { Make: (CFrame, number) -> any, R: number, W: number, Break: boolean? }

function DecorKit.Placer(ctx: Ctx, seed: number, inside: (Vector3, number) -> boolean): any
	return setmetatable({ Ctx = ctx, Rng = Random.new(seed), Inside = inside, Taken = {}, Placed = 0, Skipped = {} }, Placer)
end

-- keep a circle free of decorations
function Placer:Reserve(x: number, z: number, r: number)
	table.insert(self.Taken, { X = x, Z = z, R = r })
end

function Placer:Free(x: number, z: number, r: number, force: boolean?): boolean
	for _, t in self.Taken do
		if math.sqrt((t.X - x) ^ 2 + (t.Z - z) ^ 2) < t.R + r then
			return false
		end
	end
	local p = Vector3.new(x, 0, z)
	if not self.Inside(p, r * 0.8) then
		return false
	end
	if force then -- known-good spot inside a coarse map blocker: only roads matter
		return DecorKit.RoadGap(self.Ctx, p) >= r
	end
	return not self.Ctx.IsBlocked(p, r)
end

-- yaw 0 = front faces -Z, 90 = -X, 180 = +Z, -90 = +X. opts: Y (height), Force, Break,
-- Air (no ground checks), Pad = { diameter, colour } (flat plaza painted under the prop)
function Placer:Put(make: (CFrame) -> any, x: number, z: number, yaw: number, r: number, opts: any?): Model?
	local o = opts or {}
	if not o.Air then
		if not self:Free(x, z, r, o.Force) then
			table.insert(self.Skipped, string.format("%d,%d", x, z))
			return nil
		end
		self:Reserve(x, z, r)
		self.Ctx.Block(Vector3.new(x, 0, z), r)
	end
	local b = make(CFrame.new(x, o.Y or 0, z) * CFrame.Angles(0, math.rad(yaw), 0))
	if o.Pad then
		b:C(0, 0.03, 0, 0.3, o.Pad[1], o.Pad[2], "Pavement").CastShadow = false
	end
	self.Placed += 1
	if o.Break and self.Ctx.Breakable then
		self.Ctx.Breakable(b.Model)
		return b.Model
	end
	return b:Done(self.Ctx.Parent)
end

function Placer:Scatter(items: { Item }, x0: number, x1: number, z0: number, z1: number, count: number)
	local total = 0
	for _, it in items do
		total += it.W
	end
	for _ = 1, count do
		local pick = self.Rng:NextNumber(0, total)
		local item = items[#items]
		for _, it in items do
			pick -= it.W
			if pick <= 0 then
				item = it
				break
			end
		end
		for _ = 1, 6 do
			local x, z = self.Rng:NextNumber(x0, x1), self.Rng:NextNumber(z0, z1)
			if self:Free(x, z, item.R) then
				local v = self.Rng:NextInteger(1, 60)
				self:Put(function(cf)
					return item.Make(cf, v)
				end, x, z, self.Rng:NextInteger(0, 359), item.R, { Break = item.Break })
				break
			end
		end
	end
end

return DecorKit
