-- BiomeKit: small part-building toolkit for island decorations (used by NeonDesertDecor + FrostPeaksDecor).
-- Decor rules baked in: everything Anchored; by default no collision / query / touch / shadow (cheap on
-- phones). Pass { solid = true } for big pieces the player or a car should bump into.
-- Builders work at Y = 0; MapService.liftIslands moves the finished island to its real height.
local WorldText = require(game:GetService("ReplicatedStorage").Shared.WorldText)

local BiomeKit = {}

export type Lane = { X0: number, X1: number, Z0: number, Z1: number } -- offsets from the island centre
export type Ctx = {
	Zone: any,
	Folder: Instance,
	Rng: Random,
	Lanes: { Lane }, -- landing lanes behind kickers: nothing solid here
	IsBlocked: (Vector3, number) -> boolean, -- near a road or something already placed
	Block: (Vector3, number) -> (),
	Breakable: (Model) -> (), -- cars smash through it, it respawns later
}
export type Opts = {
	r: { number }?, -- rotation in degrees
	solid: boolean?,
	t: number?, -- transparency
	name: string?,
	light: number?, -- PointLight range
	reflect: number?,
}
export type Shape = "Block" | "Wedge" | "Cyl" | "Ball" | "Ellipsoid"
export type Build = {
	Model: Model,
	Origin: CFrame,
	Scale: number,
	add: (Shape, { number }, { number }, Color3, Enum.Material?, Opts?) -> BasePart,
	bar: ({ number }, { number }, number, Color3, Enum.Material?, Opts?) -> BasePart,
}

-- `hooks` = the table MapService passes to Reserve / Build
function BiomeKit.context(hooks: any, seed: number, lanes: { Lane }): Ctx
	return {
		Zone = hooks.Zone,
		Folder = hooks.Parent,
		Rng = Random.new(seed),
		Lanes = lanes,
		IsBlocked = hooks.IsBlocked,
		Block = hooks.Block,
		Breakable = hooks.Breakable,
	}
end

local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2) -- Roblox cylinders lie along X; we want them along Y

-- size = {x, y, z} (Cyl: {diameter, height}, Ball: {diameter}), pos = {x, y, z} in model space.
function BiomeKit.new(name: string, origin: CFrame, scale: number?): Build
	local s = scale or 1
	local model = Instance.new("Model")
	model.Name = name

	local function make(shape: Shape, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?, o: Opts?): BasePart
		local opts: Opts = o or {}
		local p: any = Instance.new(if shape == "Wedge" then "WedgePart" else "Part")
		if shape == "Cyl" then
			p.Shape = Enum.PartType.Cylinder
			size = Vector3.new(size.Y, size.X, size.X)
			cf *= UPRIGHT
		elseif shape == "Ball" then
			p.Shape = Enum.PartType.Ball
			size = Vector3.new(size.X, size.X, size.X)
		elseif shape == "Ellipsoid" then
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = p
		end
		local solid = opts.solid == true
		p.Name = opts.name or name
		p.Anchored = true
		p.CanCollide = solid
		p.CanQuery = solid
		p.CanTouch = false
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Material = material or Enum.Material.SmoothPlastic
		p.CastShadow = solid and material ~= Enum.Material.Neon and size.X * size.Y * size.Z > 8
		p.Transparency = opts.t or 0
		p.Reflectance = opts.reflect or 0
		p.Color = color
		p.Size = size
		p.CFrame = cf
		if opts.light then
			local l = Instance.new("PointLight")
			l.Color = color
			l.Range = opts.light
			l.Brightness = 1.2
			l.Parent = p
		end
		p.Parent = model
		return p
	end

	local b = { Model = model, Origin = origin, Scale = s }
	function b.add(shape: Shape, size: { number }, pos: { number }, color: Color3, material: Enum.Material?, o: Opts?): BasePart
		local r = if o and o.r then o.r else { 0, 0, 0 }
		local cf = origin * CFrame.new(pos[1] * s, pos[2] * s, pos[3] * s) * CFrame.Angles(math.rad(r[1]), math.rad(r[2]), math.rad(r[3]))
		return make(shape, Vector3.new(size[1], size[2] or size[1], size[3] or size[1]) * s, cf, color, material, o)
	end
	-- round bar between two model-space points (ribs, poles, cables, legs)
	function b.bar(from: { number }, to: { number }, thick: number, color: Color3, material: Enum.Material?, o: Opts?): BasePart
		local p0 = origin * Vector3.new(from[1] * s, from[2] * s, from[3] * s)
		local p1 = origin * Vector3.new(to[1] * s, to[2] * s, to[3] * s)
		local len = (p1 - p0).Magnitude
		local cf = CFrame.lookAt((p0 + p1) / 2, p1) * CFrame.Angles(-math.pi / 2, 0, 0)
		return make("Cyl", Vector3.new(thick * s, len, thick * s), cf, color, material, o)
	end
	return b
end

function BiomeKit.sign(part: BasePart, face: Enum.NormalId, text: string, color: Color3, bg: Color3?)
	local sg = Instance.new("SurfaceGui")
	sg.Face = face
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 20
	sg.LightInfluence = 0
	sg.Parent = part
	WorldText.Sign(sg, text)
	local tl = Instance.new("TextLabel")
	tl.Size = UDim2.fromScale(1, 1)
	tl.BackgroundColor3 = bg or Color3.new(0, 0, 0)
	tl.BackgroundTransparency = if bg then 0 else 1
	tl.BorderSizePixel = 0
	tl.Text = text
	tl.TextScaled = true
	tl.Font = Enum.Font.FredokaOne
	tl.TextColor3 = color
	tl.Parent = sg
end

-- slow smoke / steam column
function BiomeKit.smoke(part: BasePart, color: Color3, size: number, rate: number)
	local e = Instance.new("ParticleEmitter")
	e.Rate = rate
	e.Lifetime = NumberRange.new(3, 5)
	e.Speed = NumberRange.new(3, 6)
	e.SpreadAngle = Vector2.new(12, 12)
	e.Color = ColorSequence.new(color)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size * 0.4), NumberSequenceKeypoint.new(1, size) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1) })
	e.Parent = part
end

-- finish a hand-placed piece; `radius` keeps random props and crate spawns out of it
function BiomeKit.place(ctx: Ctx, b: Build, radius: number)
	b.Model.Parent = ctx.Folder
	ctx.Block(b.Origin.Position, radius)
end

-- CFrame on the ground at an offset from the island centre
function BiomeKit.spot(ctx: Ctx, x: number, z: number, yawDeg: number?): CFrame
	return CFrame.new(ctx.Zone.Center + Vector3.new(x, 0, z)) * CFrame.Angles(0, math.rad(yawDeg or 0), 0)
end

local CORNER_R = 90 -- islands are rounded rectangles (same radius as MapService)
local function onIsland(z: any, x: number, y: number, margin: number): boolean
	local dx = math.max(0, math.abs(x) - (z.HalfX - CORNER_R))
	local dy = math.max(0, math.abs(y) - (z.HalfZ - CORNER_R))
	return math.sqrt(dx * dx + dy * dy) < CORNER_R - margin
end

function BiomeKit.isFree(ctx: Ctx, p: Vector3, margin: number, avoidLanes: boolean?): boolean
	local z = ctx.Zone
	local x, y = p.X - z.Center.X, p.Z - z.Center.Z
	if not onIsland(z, x, y, margin + 4) or ctx.IsBlocked(p, margin) then
		return false
	end
	if avoidLanes then
		for _, l in ctx.Lanes do
			if x > l.X0 - margin and x < l.X1 + margin and y > l.Z0 - margin and y < l.Z1 + margin then
				return false
			end
		end
	end
	return true
end

export type ScatterOpts = {
	count: number, -- how many clusters to try to place
	per: { number }?, -- {min, max} pieces in a cluster
	spread: number?, -- cluster radius
	margin: number, -- free space each piece needs
	solid: boolean?, -- also keep out of the kicker landing lanes
	block: number?, -- radius to reserve; leave nil for tiny details cars can roll over
	breakable: boolean?,
}

-- drops clusters of a prop on free ground; `build(origin)` returns the finished Build
function BiomeKit.scatter(ctx: Ctx, o: ScatterOpts, build: (CFrame, number) -> Build)
	local z, rng = ctx.Zone, ctx.Rng
	local per = o.per or { 1, 1 }
	local index = 0
	for _ = 1, o.count do
		for _ = 1, 12 do
			local center = z.Center + Vector3.new(rng:NextNumber(-z.HalfX, z.HalfX), 0, rng:NextNumber(-z.HalfZ, z.HalfZ))
			if not BiomeKit.isFree(ctx, center, o.margin, o.solid) then
				continue
			end
			for k = 1, rng:NextInteger(per[1], per[2]) do
				local p = center
				if k > 1 then
					local a, d = rng:NextNumber(0, math.pi * 2), (o.spread or 10) * rng:NextNumber(0.4, 1)
					p += Vector3.new(math.cos(a) * d, 0, math.sin(a) * d)
				end
				if BiomeKit.isFree(ctx, p, o.margin, o.solid) then
					index += 1
					local b = build(CFrame.new(p) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0), index)
					if o.breakable then
						ctx.Breakable(b.Model)
					else
						b.Model.Parent = ctx.Folder
					end
					if o.block then
						ctx.Block(p, o.block)
					end
				end
			end
			break
		end
	end
end

-- one prop at every free point of a list; blockR = nil for tiny details
function BiomeKit.along(ctx: Ctx, points: { Vector3 }, margin: number, blockR: number?, build: (CFrame, number) -> Build)
	for i, p in points do
		if BiomeKit.isFree(ctx, p, margin) then
			build(CFrame.new(p) * CFrame.Angles(0, ctx.Rng:NextNumber(0, math.pi * 2), 0), i).Model.Parent = ctx.Folder
			if blockR then
				ctx.Block(p, blockR)
			end
		end
	end
end

-- points along the strip between the loop road and the edge fence
function BiomeKit.rim(ctx: Ctx, step: number): { Vector3 }
	local z = ctx.Zone
	local inset = 17
	local hx, hz, r = z.HalfX - inset, z.HalfZ - inset, CORNER_R - inset
	local out = {}
	local function add(x: number, y: number)
		table.insert(out, z.Center + Vector3.new(x, 0, y))
	end
	for x = -(hx - r), hx - r, step do
		add(x + ctx.Rng:NextNumber(-8, 8), hz)
		add(x + ctx.Rng:NextNumber(-8, 8), -hz)
	end
	for y = -(hz - r), hz - r, step do
		add(hx, y + ctx.Rng:NextNumber(-8, 8))
		add(-hx, y + ctx.Rng:NextNumber(-8, 8))
	end
	for _, sx in { -1, 1 } do
		for _, sy in { -1, 1 } do
			for _, deg in { 25, 65 } do
				add(sx * (hx - r + r * math.cos(math.rad(deg))), sy * (hz - r + r * math.sin(math.rad(deg))))
			end
		end
	end
	return out
end

-- points along both shoulders of the drag strip
function BiomeKit.shoulders(ctx: Ctx, step: number): { Vector3 }
	local z = ctx.Zone
	local out = {}
	for x = -z.HalfX + 80, z.HalfX - 80, step do
		for _, side in { -1, 1 } do
			table.insert(out, z.Center + Vector3.new(x + ctx.Rng:NextNumber(-7, 7), 0, side * ctx.Rng:NextNumber(35, 46)))
		end
	end
	return out
end

return BiomeKit
