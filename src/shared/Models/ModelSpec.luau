--!nonstrict
-- ModelSpec: turns a Staszek PartSpec table into a Roblox Model built only from Parts
-- (no asset IDs). The same spec is rendered 1:1 in the concept gallery.
--
-- spec = { id=string, title=string?, parts = { {
--   n = "Name", s = "Block"|"Ball"|"Cylinder"|"Wedge"|"CornerWedge"|"Ellipsoid",
--   size = {x,y,z}, p = {x,y,z}, r = {rxDeg, ryDeg, rzDeg}?, c = "#rrggbb",
--   m = "SmoothPlastic"|"Neon"|"Metal"|... (Enum.Material name)?, t = transparency?,
--   g = "group"? (attribute, e.g. "head" for animation), col = true? (CanCollide),
--   light = { range=number, brightness=number }? (PointLight) } } }
-- Model space: feet/wheels on y=0, front = -Z, units = studs.
local ModelSpec = {}

local function hex(s: string): Color3
	return Color3.fromHex(s)
end

local function newPart(shape: string): BasePart
	if shape == "Wedge" then
		return Instance.new("WedgePart")
	elseif shape == "CornerWedge" then
		return Instance.new("CornerWedgePart")
	end
	local p = Instance.new("Part")
	if shape == "Ball" then
		p.Shape = Enum.PartType.Ball
	elseif shape == "Cylinder" then
		p.Shape = Enum.PartType.Cylinder
	elseif shape == "Ellipsoid" then
		local m = Instance.new("SpecialMesh")
		m.MeshType = Enum.MeshType.Sphere
		m.Parent = p
	end
	return p
end

-- opts: { origin: CFrame?, anchored: boolean? (default true), parent: Instance?, name: string?,
--         collide: boolean? (true = every part with transparency < 0.5 collides; for map pieces) }
-- returns Model, and a table group -> {BasePart}
function ModelSpec.Build(...)
	local a, b = ...
	local spec, opts
	if type(a) == "table" and a.parts == nil and type(b) == "table" then spec, opts = b, select(3, ...) else spec, opts = a, b end
	opts = opts or {}
	local origin: CFrame = opts.origin or CFrame.new()
	local anchored = opts.anchored ~= false
	local model = Instance.new("Model")
	model.Name = opts.name or spec.title or spec.id or "Model"
	local groups = {}
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(1, 1, 1)
	root.Transparency = 1
	root.CanCollide = false
	root.CanQuery = false
	root.Anchored = anchored
	root.CFrame = origin
	root.Parent = model
	model.PrimaryPart = root
	for _, ps in ipairs(spec.parts) do
		local t = ps.t or 0
		if t >= 1 then continue end
		local part = newPart(ps.s or "Block")
		part.Name = ps.n or "Part"
		local sz = Vector3.new(ps.size[1], ps.size[2], ps.size[3])
		if ps.s == "Ball" then
			local d = math.min(sz.X, sz.Y, sz.Z)
			sz = Vector3.new(d, d, d)
		end
		part.Size = sz
		local r = ps.r or { 0, 0, 0 }
		part.CFrame = origin * CFrame.new(ps.p[1], ps.p[2], ps.p[3]) * CFrame.Angles(math.rad(r[1]), math.rad(r[2]), math.rad(r[3]))
		part.Color = hex(ps.c or "#a3a2a5")
		local ok, mat = pcall(function() return (Enum.Material :: any)[ps.m or "SmoothPlastic"] end)
		part.Material = ok and mat or Enum.Material.SmoothPlastic
		part.Transparency = t
		if ps.m == "Glass" and t == 0 then part.Transparency = 0.25 end
		local collide = ps.col == true or (opts.collide == true and part.Transparency < 0.5)
		part.CanCollide = collide
		part.CanTouch = collide
		part.CastShadow = ps.m ~= "Neon" and sz.X * sz.Y * sz.Z > 0.25 -- nobody sees the shadow of a button or an eye
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Anchored = anchored
		if not anchored then
			part.Massless = true
			local w = Instance.new("WeldConstraint")
			w.Part0 = root
			w.Part1 = part
			w.Parent = part
		end
		if ps.g then
			part:SetAttribute("Group", ps.g)
			groups[ps.g] = groups[ps.g] or {}
			table.insert(groups[ps.g], part)
		end
		if ps.light then
			local l = Instance.new("PointLight")
			l.Color = part.Color
			l.Range = ps.light.range or 8
			l.Brightness = ps.light.brightness or 1
			l.Parent = part
		end
		part.Parent = model
	end
	if opts.parent then model.Parent = opts.parent end
	return model, groups
end

-- For figures that clients move every frame: everything welded to the anchored root, so moving is one CFrame write.
-- No collisions, no shadows. tint = plain colour mix for mutations (Highlights are limited per screen, bases need them).
function ModelSpec.Rig(model: Model, tint: Color3?)
	local root = model.PrimaryPart :: BasePart
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
			d.CastShadow = false
			if d ~= root then
				if tint and d.Material ~= Enum.Material.Neon then
					d.Color = d.Color:Lerp(tint, 0.55)
				end
				local w = Instance.new("Weld")
				w.Part0 = root
				w.Part1 = d
				w.C0 = root.CFrame:ToObjectSpace(d.CFrame)
				w.Parent = d
				d.Massless = true
				d.Anchored = false
			end
		end
	end
end

return ModelSpec
