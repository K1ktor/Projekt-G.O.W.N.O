--!nonstrict
-- Building + scattering helpers for the Lava Rift / Cloud Kingdom decorations.
-- Everything is built at Y = 0; MapService.liftIslands moves the finished models to the island height.
--
-- Mobile rules baked in: every part is Anchored; decor does not collide, is not hit by raycasts and
-- casts no shadow unless the model asks for it ({ solid = true } / { shadow = true }).
--
-- ctx (from MapService) = { Zone, Parent, Block(p, r), IsBlocked(p, margin), Breakable(model), LavaPool(p, r)? }
local Kit = {}

local CORNER_R = 90 -- same corner radius as MapService.islandBody

export type Opts = { mat: Enum.Material?, solid: boolean?, shadow: boolean?, alpha: number?, name: string? }

local Builder = {}
Builder.__index = Builder

-- New model whose local space is `cf` (feet on y = 0, front = -Z); `scale` multiplies all sizes/offsets.
function Kit.model(name: string, cf: CFrame, scale: number?)
	local m = Instance.new("Model")
	m.Name = name
	return setmetatable({ Model = m, CF = cf, S = scale or 1 }, Builder)
end

function Builder:_part(class: string, shape: Enum.PartType?, size: Vector3, cf: CFrame, color: Color3, o: Opts?): BasePart
	local opts: Opts = o or {}
	local p: any = Instance.new(class)
	p.Name = opts.name or "Decor"
	p.Anchored = true
	if shape then
		p.Shape = shape
	end
	p.Size = size * self.S
	p.CFrame = self.CF * (CFrame.new(cf.Position * self.S) * cf.Rotation)
	p.Color = color
	p.Material = opts.mat or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Transparency = opts.alpha or 0
	local solid = opts.solid == true
	p.CanCollide = solid
	p.CanQuery = solid
	p.CanTouch = false
	p.CastShadow = opts.shadow == true
	p.Parent = self.Model
	return p
end

function Builder:box(size: Vector3, cf: CFrame, color: Color3, o: Opts?): BasePart
	return self:_part("Part", nil, size, cf, color, o)
end

-- high edge at local +Z
function Builder:wedge(size: Vector3, cf: CFrame, color: Color3, o: Opts?): BasePart
	return self:_part("WedgePart", nil, size, cf, color, o)
end

-- cylinder standing along the Y axis of `cf`
function Builder:cyl(height: number, diameter: number, cf: CFrame, color: Color3, o: Opts?): BasePart
	return self:_part("Part", Enum.PartType.Cylinder, Vector3.new(height, diameter, diameter), cf * CFrame.Angles(0, 0, math.pi / 2), color, o)
end

function Builder:ball(diameter: number, pos: Vector3, color: Color3, o: Opts?): BasePart
	return self:_part("Part", Enum.PartType.Ball, Vector3.one * diameter, CFrame.new(pos), color, o)
end

-- stretched sphere (SpecialMesh); keep for big shapes only
function Builder:egg(size: Vector3, cf: CFrame, color: Color3, o: Opts?): BasePart
	local p = self:_part("Part", nil, size, cf, color, o)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
	return p
end

-- square bar from a to b
function Builder:bar(a: Vector3, b: Vector3, thick: number, color: Color3, o: Opts?, thickY: number?): BasePart
	local d = b - a
	local up = if math.abs(d.Unit.Y) > 0.99 then Vector3.xAxis else Vector3.yAxis
	return self:box(Vector3.new(thick, thickY or thick, d.Magnitude), CFrame.lookAt((a + b) / 2, b, up), color, o)
end

-- 5-point star made of 5 diamonds, in the local XY plane of `cf`
function Builder:star(radius: number, cf: CFrame, color: Color3, o: Opts?)
	for i = 0, 4 do
		local arm = cf * CFrame.Angles(0, 0, math.rad(i * 72)) * CFrame.new(0, radius * 0.56, 0) * CFrame.Angles(0, 0, math.pi / 4)
		self:box(Vector3.new(radius * 0.62, radius * 0.62, radius * 0.3), arm, color, o)
	end
end

function Builder:light(part: BasePart, color: Color3, range: number, brightness: number)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Shadows = false
	l.Parent = part
end

function Builder:particles(part: BasePart, c0: Color3, c1: Color3, rate: number, speed: number, size: number, life: number)
	local e = Instance.new("ParticleEmitter")
	e.Rate = rate
	e.Speed = NumberRange.new(speed * 0.6, speed)
	e.Lifetime = NumberRange.new(life * 0.6, life)
	e.SpreadAngle = Vector2.new(25, 25)
	e.Size = NumberSequence.new(size, 0)
	e.Color = ColorSequence.new(c0, c1)
	e.LightEmission = 0.7
	e.EmissionDirection = Enum.NormalId.Top
	e.Parent = part
end

function Builder:done(parent: Instance): Model
	self.Model.Parent = parent
	return self.Model
end

----------------------------------------------------------------------
-- Placement
----------------------------------------------------------------------
-- distance from p to the rounded island edge (> 0 = inside)
local function edgeDistance(zone: any, p: Vector3): number
	local qx = math.abs(p.X - zone.Center.X) - (zone.HalfX - CORNER_R)
	local qz = math.abs(p.Z - zone.Center.Z) - (zone.HalfZ - CORNER_R)
	local outside = math.sqrt(math.max(qx, 0) ^ 2 + math.max(qz, 0) ^ 2)
	return CORNER_R - outside - math.min(math.max(qx, qz), 0)
end

-- true when a prop of `radius` fits at p: on the island, off the roads, away from everything
-- blocked so far and away from the bridge heads / level gates at both ends of the strip
function Kit.free(ctx: any, p: Vector3, radius: number, gap: number): boolean
	local z = ctx.Zone
	if edgeDistance(z, p) < radius + 5 then
		return false
	end
	if math.abs(p.X - z.Center.X) > z.HalfX - 70 and math.abs(p.Z - z.Center.Z) < 48 + radius then
		return false
	end
	return not ctx.IsBlocked(p, radius + gap)
end

-- kinds = { { count, radius, build(cf, scale, rng) -> Builder, scale = {min, max}?, breakable = true?,
--            gap = number?, ghost = true? (flat ground detail: does not reserve its spot) } }
-- Tries hard to place `count` of each kind on free ground, in clusters around random anchors so the
-- island reads as groups of props with open ground between them (not as uniform noise).
function Kit.scatter(ctx: any, rng: Random, kinds: { any }, anchorCount: number)
	local z = ctx.Zone
	local function anywhere(): Vector3
		return z.Center + Vector3.new(rng:NextNumber(-z.HalfX, z.HalfX), 0, rng:NextNumber(-z.HalfZ, z.HalfZ))
	end
	local anchors = {}
	for _ = 1, anchorCount * 20 do
		if #anchors >= anchorCount then
			break
		end
		local p = anywhere()
		local ok = Kit.free(ctx, p, 6, 0)
		for _, q in anchors do
			ok = ok and (q - p).Magnitude > 55
		end
		if ok then
			table.insert(anchors, p)
		end
	end
	for _, k in kinds do
		local placed, tries = 0, 0
		while placed < k.count and tries < k.count * 30 do
			tries += 1
			local p = anywhere()
			if #anchors > 0 and rng:NextNumber() < 0.6 then
				local a = rng:NextNumber(0, math.pi * 2)
				local r = rng:NextNumber(4, 34)
				p = anchors[rng:NextInteger(1, #anchors)] + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
			end
			local s = if k.scale then rng:NextNumber(k.scale[1], k.scale[2]) else 1
			if Kit.free(ctx, p, k.radius * s, k.gap or 1.5) then
				local b = k.build(CFrame.new(p) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0), s, rng)
				if k.breakable then
					ctx.Breakable(b.Model)
				else
					b:done(ctx.Parent)
				end
				if not k.ghost then
					ctx.Block(p, k.radius * s)
				end
				placed += 1
			end
		end
	end
end

-- Landmarks have fixed spots: reserve them before MapService drops its own random props ...
function Kit.reserve(ctx: any, landmarks: { any })
	for _, l in landmarks do
		ctx.Block(ctx.Zone.Center + Vector3.new(l.x, 0, l.z), l.r)
	end
end

-- ... and build them afterwards, facing the drag strip (or `face`, an XZ offset from the island centre)
function Kit.buildLandmarks(ctx: any, landmarks: { any })
	for _, l in landmarks do
		local c = ctx.Zone.Center
		local p = c + Vector3.new(l.x, 0, l.z)
		local target = if l.face then c + Vector3.new(l.face[1], 0, l.face[2]) else Vector3.new(p.X, 0, c.Z)
		local ok, err = pcall(function()
			l.build(CFrame.lookAt(p, target), ctx):done(ctx.Parent)
		end)
		if not ok then
			warn("[IslandDecor] landmark at " .. tostring(p) .. " failed: " .. tostring(err))
		end
	end
end

return Kit
