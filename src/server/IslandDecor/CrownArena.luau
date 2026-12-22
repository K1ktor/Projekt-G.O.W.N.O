-- CrownArena: the Crown Clash arena in the park opposite the Crate Market (rules: Services/CrownService).
-- Build() is called by MapService before HubDecor; it makes workspace.Map.CrownArena (Model) with:
--   attributes Center (Vector3, floor level) and Radius (playable radius),
--   CrownSpot (invisible part where the crown floats), Beacon (light column, shown while the crown is out).
-- Crown(scale) makes the crown itself (PrimaryPart = Band, everything else welded to it).
local Kit = require(script.Parent.DecorKit)

local CrownArena = {}

CrownArena.CENTER = Vector3.new(0, 0, -104)
CrownArena.RADIUS = 50 -- playable floor
CrownArena.OUTER = 58 -- with the arches

local GOLD, DEEP, NAVY, NAVY2, PINK, CYAN, PURPLE, WHITE = "#FFC83D", "#E09A1A", "#1B1F33", "#2A3050", "#FF5AA8", "#37D6FF", "#A964FF", "#FFFFFF"
local FLOOR = 0.9 -- floor top

-- gold crown, about 2 studs wide at scale 1; origin = bottom of the band
local function crownParts(b: any, x: number, y: number, z: number, s: number)
	local n = 10
	for i = 0, n - 1 do
		local a = i / n * 360
		local ra = math.rad(a)
		local cx, cz = x + math.sin(ra) * 0.92 * s, z + math.cos(ra) * 0.92 * s
		b:B(cx, y + 0.28 * s, cz, 0.64 * s, 0.56 * s, 0.16 * s, GOLD, "Metal", { 0, a, 0 })
		if i % 2 == 0 then
			b:B(cx, y + 0.86 * s, cz, 0.34 * s, 0.72 * s, 0.14 * s, GOLD, "Metal", { 0, a, 0 })
			b:S(cx, y + 1.32 * s, cz, 0.32 * s, if i % 4 == 0 then PINK else CYAN, "Neon")
		else
			b:B(cx, y + 0.68 * s, cz, 0.28 * s, 0.34 * s, 0.13 * s, DEEP, "Metal", { 0, a, 0 })
			b:S(x + math.sin(ra) * 1.02 * s, y + 0.28 * s, z + math.cos(ra) * 1.02 * s, 0.24 * s, PURPLE, "Neon")
		end
	end
end

function CrownArena.Crown(scale: number): Model
	local b = Kit.new("Crown", CFrame.new())
	local band = b:C(0, 0.1 * scale, 0, 0.12 * scale, 1.7 * scale, DEEP, "Metal")
	band.Name = "Band"
	crownParts(b, 0, 0, 0, scale)
	local m: Model = b.Model
	m.PrimaryPart = band
	band.PivotOffset = band.CFrame:Inverse() -- the pivot is upright although the cylinder lies on its side
	for _, p in m:GetChildren() do
		if p:IsA("BasePart") then
			p.CastShadow = false
			p.Massless = true
			if p ~= band then
				local w = Instance.new("WeldConstraint")
				w.Part0 = band
				w.Part1 = p
				w.Parent = p
			end
		end
	end
	local light = Instance.new("PointLight")
	light.Color = Color3.fromHex(GOLD)
	light.Range = 14
	light.Brightness = 2
	light.Parent = band
	return m
end

function CrownArena.Build(parent: Instance): Model
	local C, R = CrownArena.CENTER, CrownArena.RADIUS
	local b = Kit.new("CrownArena", CFrame.new(C), true)
	local model: Model = b.Model

	-- floor: dark disc with neon rings
	b:C(0, FLOOR / 2 - 0.25, 0, FLOOR + 0.5, (R + 4) * 2, NAVY, "SmoothPlastic").Name = "ArenaFloor"
	local function ring(radius: number, width: number, color: string, y: number)
		local n = math.max(24, math.floor(radius))
		local len = 2 * math.pi * (radius + width / 2) / n + 0.05
		for i = 0, n - 1 do
			local a = i / n * 360
			local ra = math.rad(a)
			b:B(math.sin(ra) * radius, FLOOR + y, math.cos(ra) * radius, len, 0.08, width, color, "Neon", { 0, a, 0 })
		end
	end
	ring(R - 1, 1, GOLD, 0.03)
	ring(30, 0.5, PURPLE, 0.03)
	ring(14, 0.7, PINK, 0.03)

	-- low wall with four gaps; two bollards in each gap keep cars out
	local n = 40
	for i = 0, n - 1 do
		local a = (i + 0.5) / n * 360
		local off = math.abs((a + 45) % 90 - 45) -- angle to the nearest gap
		if off > 9 then
			local ra = math.rad(a)
			local x, z = math.sin(ra) * (R + 2), math.cos(ra) * (R + 2)
			local len = 2 * math.pi * (R + 3) / n + 0.1
			b:B(x, FLOOR + 1.6, z, len, 3.2, 1.6, NAVY2, "SmoothPlastic", { 0, a, 0 })
			b:B(x, FLOOR + 3.35, z, len, 0.3, 1.8, if i % 2 == 0 then GOLD else PINK, "Neon", { 0, a, 0 })
		end
	end
	for g = 0, 3 do
		local a = g * 90
		local ra = math.rad(a)
		local dir, side = Vector3.new(math.sin(ra), 0, math.cos(ra)), Vector3.new(math.cos(ra), 0, -math.sin(ra))
		for _, sx in { -1, 1 } do
			local p = dir * (R + 2) + side * (sx * 9.6)
			b:B(p.X, FLOOR + 7, p.Z, 2.2, 14, 2.2, NAVY2, "Metal", { 0, a, 0 })
			local e = p - dir * 1.2
			b:B(e.X, FLOOR + 7, e.Z, 0.5, 13, 0.2, CYAN, "Neon", { 0, a, 0 })
			e = p + dir * 1.2
			b:B(e.X, FLOOR + 7, e.Z, 0.5, 13, 0.2, CYAN, "Neon", { 0, a, 0 })
			b:S(p.X, FLOOR + 15, p.Z, 2.4, GOLD, "Metal")
			local q = dir * (R + 2) + side * (sx * 2.8)
			b:C(q.X, FLOOR + 1.3, q.Z, 2.6, 1.5, GOLD, "Metal")
		end
		local top = dir * (R + 2)
		b:B(top.X, FLOOR + 14, top.Z, 18, 4, 1.4, NAVY, "Metal", { 0, a, 0 })
		b:B(top.X, FLOOR + 16.2, top.Z, 19, 0.4, 1.7, GOLD, "Neon", { 0, a, 0 })
		b:B(top.X, FLOOR + 11.8, top.Z, 19, 0.4, 1.7, PINK, "Neon", { 0, a, 0 })
		for _, out in { 1, -1 } do
			-- DecorKit:T is readable from local -Z
			local s = top + dir * (0.8 * out)
			local sign = b:T(s.X, FLOOR + 14, s.Z, 17, 3.4, "CROWN CLASH", GOLD, NAVY)
			sign.CFrame = CFrame.new(C + s + Vector3.new(0, FLOOR + 14, 0)) * CFrame.Angles(0, ra + (if out > 0 then math.pi else 0), 0)
		end
		crownParts(b, top.X, FLOOR + 16.4, top.Z, 2.6)
	end

	-- cover to run around: four hurdles and four pillars
	for g = 0, 3 do
		local a = g * 90 + 45
		local ra = math.rad(a)
		local col = ({ PINK, CYAN, PURPLE, GOLD })[g + 1]
		local x, z = math.sin(ra) * 27, math.cos(ra) * 27
		b:B(x, FLOOR + 1.5, z, 14, 3, 3, NAVY2, "SmoothPlastic", { 0, a, 0 })
		b:B(x, FLOOR + 3.1, z, 14.3, 0.25, 3.3, col, "Neon", { 0, a, 0 })
		ra = math.rad(g * 90)
		x, z = math.sin(ra) * 33, math.cos(ra) * 33
		b:C(x, FLOOR + 4, z, 8, 4.4, NAVY2, "SmoothPlastic")
		b:C(x, FLOOR + 6.5, z, 0.5, 4.8, col, "Neon")
		b:C(x, FLOOR + 1.5, z, 0.5, 4.8, col, "Neon")
		b:C(x, FLOOR + 8.2, z, 0.5, 5.2, GOLD, "Metal")
	end

	-- throne steps and pillow stand in the middle
	b:C(0, FLOOR + 0.4, 0, 0.8, 15, NAVY2, "SmoothPlastic")
	b:C(0, FLOOR + 1.2, 0, 0.8, 11, GOLD, "Metal")
	b:C(0, FLOOR + 1.65, 0, 0.12, 9.6, PINK, "Neon")
	b:C(0, FLOOR + 3, 0, 2.8, 3.4, WHITE, "Marble")
	b:C(0, FLOOR + 4.5, 0, 0.5, 4.2, GOLD, "Metal")
	b:B(0, FLOOR + 5, 0, 2.6, 0.7, 2.6, "#C2185B", "Fabric")

	local function ghost(name: string, size: Vector3, pos: Vector3): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.CFrame = CFrame.new(C + pos)
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Transparency = 1
		p.Parent = model
		return p
	end
	ghost("CrownSpot", Vector3.new(1, 1, 1), Vector3.new(0, FLOOR + 6.2, 0))
	local beacon = ghost("Beacon", Vector3.new(260, 5, 5), Vector3.new(0, FLOOR + 136, 0))
	beacon.Shape = Enum.PartType.Cylinder
	beacon.CFrame = CFrame.new(C + Vector3.new(0, FLOOR + 136, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	beacon.Material = Enum.Material.Neon
	beacon.Color = Color3.fromHex(GOLD)

	model:SetAttribute("Center", C + Vector3.new(0, FLOOR, 0))
	model:SetAttribute("Radius", R)

	-- rules board on the boulevard side (the tower leaderboard stands on the other side)
	local rb = Kit.new("CrownRules", CFrame.new(66, 0, -40) * CFrame.Angles(0, math.rad(180), 0), true)
	for _, sx in { -1, 1 } do
		rb:B(sx * 8, 2.5, 0, 1.2, 5, 1.2, NAVY2, "Metal")
	end
	rb:B(0, 11, 0.4, 19, 13, 0.8, GOLD, "Metal")
	rb:T(0, 15.4, -0.2, 18, 3.4, "👑 CROWN CLASH", GOLD, NAVY)
	rb:T(0, 9.4, -0.2, 18, 8.4, "WEAR THE CROWN = 5x CASH\nTOUCH THE KING TO STEAL IT\nLEAVE THE ARENA = LOSE IT", WHITE, NAVY)
	rb:Done(parent)
	return b:Done(parent)
end

return CrownArena
