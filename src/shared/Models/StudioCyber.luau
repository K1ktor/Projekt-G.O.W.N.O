-- StudioCyber: Style A "Cyber RGB Gaming Pod" (pure-Luau PartSpec)
-- Footprint: 14 wide (X) x 10 deep (Z), ground floor at y = 0, centered around x = 0, z = 0.
-- Front glass facade & open cyber doorway face -Z (matching ModelSpec conventions).
local G = {}

local function hex(c)
	if c == nil then
		return nil
	end
	if type(c) == "string" then
		return c
	end
	return "#" .. c:ToHex()
end

local function rd(v)
	return math.floor(v * 1000 + 0.5) / 1000
end

local TIER_PALETTES = {
	[1] = { primary = "#00f0ff", secondary = "#ff22d8", dark = "#171b24", chrome = "#2b3242" }, -- Cyber Cyan / Pink
	[2] = { primary = "#00f0ff", secondary = "#2d7dff", dark = "#151a26", chrome = "#28334a" }, -- Cyan / Electric Blue
	[3] = { primary = "#a855ff", secondary = "#00f0ff", dark = "#191626", chrome = "#2f2a45" }, -- Cyber Violet / Cyan
	[4] = { primary = "#ff22a8", secondary = "#00f0ff", dark = "#1c1624", chrome = "#362a42" }, -- Hot Pink / Cyan
	[5] = { primary = "#22ff99", secondary = "#00f0ff", dark = "#121f20", chrome = "#223b3c" }, -- Neon Emerald / Cyan
	[6] = { primary = "#ffd038", secondary = "#00f0ff", dark = "#1a1814", chrome = "#3a3426" }, -- Penthouse Gold / Cyan
}

function G.build(params)
	params = params or {}
	local tier = math.max(1, math.min(6, math.floor(tonumber(params.tier) or 1)))
	local pal = TIER_PALETTES[tier] or TIER_PALETTES[1]

	local dark = hex(params.dark) or pal.dark
	local chrome = hex(params.chrome) or pal.chrome
	local floorCol = "#1d222e"
	local cyan = hex(params.accent or params.cyan) or pal.primary
	local pink = hex(params.accent2 or params.pink) or pal.secondary
	local glass = "#2c7eb0"
	local screen = "#70f0ff"

	local includeSteps = params.includeSteps ~= false
	local includeRoofHolo = params.includeRoofHolo ~= false
	local includeDoor = params.includeDoor == true
	local includeInterior = params.includeInterior == true
	local supportToY = tonumber(params.supportToY)

	local parts = {}
	local function P(n, s, size, p, c, m, r, t, g, col)
		local q = {
			n = n,
			s = s or "Block",
			size = size,
			p = p,
			c = c,
			m = m or "SmoothPlastic",
			g = g or "studio",
			col = col == true,
		}
		if r then
			q.r = r
		end
		if t then
			q.t = t
		end
		table.insert(parts, q)
		return q
	end

	-- 1. CHAMFERED OCTAGONAL PLINTH BASE & WALKABLE INTERIOR FLOOR (y = 0 .. 0.50)
	-- InteriorFloorZ + non-overlapping Side wings share exact top Y = 0.50 so Slot pads sit flush without z-fighting.
	P("PlinthMainZ", "Block", { 9.4, 0.44, 9.6 }, { 0, 0.22, 0 }, dark, "Metal", nil, nil, "studio", true)
	P("PlinthMainX", "Block", { 14.0, 0.38, 4.8 }, { 0, 0.19, 0 }, dark, "Metal", nil, nil, "studio", true)
	P("InteriorFloorZ", "Block", { 8.6, 0.08, 8.6 }, { 0, 0.46, 0 }, floorCol, "SmoothPlastic", nil, nil, "studio", true)
	P("InteriorFloorSideL", "Block", { 2.2, 0.08, 4.4 }, { 5.4, 0.46, 0 }, floorCol, "SmoothPlastic", nil, nil, "studio", true)
	P("InteriorFloorSideR", "Block", { 2.2, 0.08, 4.4 }, { -5.4, 0.46, 0 }, floorCol, "SmoothPlastic", nil, nil, "studio", true)

	if includeSteps then
		P("StepLower", "Block", { 4.8, 0.18, 0.9 }, { 0, 0.09, -5.25 }, chrome, "Metal", nil, nil, "studio", true)
		P("StepUpper", "Block", { 4.4, 0.34, 0.55 }, { 0, 0.17, -4.85 }, chrome, "Metal", nil, nil, "studio", true)
		P("StepGlowPink", "Block", { 4.0, 0.08, 0.10 }, { 0, 0.20, -5.68 }, pink, "Neon", nil, nil, "studio", false)
		P("StepGlowCyan", "Block", { 3.8, 0.08, 0.10 }, { 0, 0.36, -5.12 }, cyan, "Neon", nil, nil, "studio", false)
		for _, sx in ipairs({ -1, 1 }) do
			local sd = sx > 0 and "L" or "R"
			P("StepCurb" .. sd, "Block", { 0.35, 0.48, 1.35 }, { sx * 2.35, 0.24, -5.05 }, dark, "Metal", nil, nil, "studio", true)
		end
	end

	for _, sx in ipairs({ -1, 1 }) do
		local sd = sx > 0 and "L" or "R"
		P("PlinthChamfer" .. sd .. "F", "Block", { 3.35, 0.40, 0.65 }, { sx * 5.75, 0.20, -3.55 }, dark, "Metal", { 0, -sx * 45, 0 }, nil, "studio", true)
		P("PlinthChamfer" .. sd .. "B", "Block", { 3.35, 0.40, 0.65 }, { sx * 5.75, 0.20, 3.55 }, dark, "Metal", { 0, sx * 45, 0 }, nil, "studio", true)
		P("PlinthGlowSide" .. sd, "Block", { 0.14, 0.14, 4.6 }, { sx * 7.04, 0.26, 0 }, cyan, "Neon", nil, nil, "studio", false)
	end
	P("PlinthGlowBack", "Block", { 9.0, 0.14, 0.14 }, { 0, 0.26, 4.84 }, pink, "Neon", nil, nil, "studio", false)

	-- 2. CHAMFERED POD WALLS, PILLARS, GLASS FACADE & OPEN WALK-THROUGH DOORWAY (-Z FRONT)
	-- Wall height raised +0.50 over concept sketch so Roblox avatars walk through the doorway cleanly (5.55 clearance).
	P("BackWall", "Block", { 9.0, 6.10, 0.55 }, { 0, 3.47, 4.55 }, dark, "SmoothPlastic", nil, nil, "studio", true)
	P("BackWallRib", "Block", { 8.4, 0.35, 0.2 }, { 0, 5.60, 4.88 }, chrome, "Metal", nil, nil, "studio", true)

	-- Side front windows & knee walls flanking the 3.48-stud wide open cyber portal
	P("FrontKneeL", "Block", { 2.06, 0.72, 0.35 }, { 3.17, 0.80, -4.55 }, chrome, "Metal", nil, nil, "studio", true)
	P("FrontKneeR", "Block", { 2.06, 0.72, 0.35 }, { -3.17, 0.80, -4.55 }, chrome, "Metal", nil, nil, "studio", true)
	P("FrontGlassL", "Block", { 2.04, 5.34, 0.12 }, { 3.17, 3.83, -4.55 }, glass, "Glass", nil, 0.56, "studio", false)
	P("FrontGlassR", "Block", { 2.04, 5.34, 0.12 }, { -3.17, 3.83, -4.55 }, glass, "Glass", nil, 0.56, "studio", false)

	-- Walk-through cyber doorway (-Z center: 3.48 wide x 5.55 tall above floor)
	if includeDoor then
		P("DoorGlass", "Block", { 3.48, 5.55, 0.10 }, { 0, 3.275, -4.52 }, glass, "Glass", nil, 0.64, "studio", false)
	end
	P("DoorHeader", "Block", { 4.32, 0.46, 0.44 }, { 0, 6.28, -4.60 }, chrome, "Metal", nil, nil, "studio", true)
	P("DoorHeaderGlow", "Block", { 3.80, 0.12, 0.12 }, { 0, 6.28, -4.85 }, cyan, "Neon", nil, nil, "studio", false)

	for _, sx in ipairs({ -1, 1 }) do
		local sd = sx > 0 and "L" or "R"
		P("DoorPost" .. sd, "Block", { 0.42, 5.75, 0.44 }, { sx * 1.95, 3.30, -4.60 }, chrome, "Metal", nil, nil, "studio", true)
		P("DoorNeon" .. sd, "Block", { 0.14, 5.30, 0.14 }, { sx * 1.95, 3.20, -4.86 }, sx > 0 and pink or cyan, "Neon", nil, nil, "studio", false)
		-- Front structural corner buttress pillars
		P("FrontPillar" .. sd, "Block", { 0.75, 6.25, 0.75 }, { sx * 4.55, 3.55, -4.55 }, chrome, "Metal", nil, nil, "studio", true)
		P("FrontPillarNeon" .. sd, "Block", { 0.16, 5.40, 0.16 }, { sx * 4.55, 3.55, -4.96 }, sx > 0 and cyan or pink, "Neon", nil, nil, "studio", false)
		-- Front-side joint corner pillars at (+-6.8, -2.3)
		P("SideCornerPillar" .. sd, "Block", { 0.68, 6.25, 0.68 }, { sx * 6.80, 3.55, -2.30 }, chrome, "Metal", nil, nil, "studio", true)
		-- 45-deg front chamfered windows
		P("ChamferFrontKnee" .. sd, "Block", { 3.25, 0.80, 0.35 }, { sx * 5.65, 0.84, -3.45 }, chrome, "Metal", { 0, -sx * 45, 0 }, nil, "studio", true)
		P("ChamferFrontGlass" .. sd, "Block", { 3.15, 5.26, 0.12 }, { sx * 5.65, 3.87, -3.45 }, glass, "Glass", { 0, -sx * 45, 0 }, 0.56, "studio", false)
		P("ChamferFrontNeon" .. sd, "Block", { 2.95, 0.12, 0.16 }, { sx * 5.77, 1.24, -3.57 }, pink, "Neon", { 0, -sx * 45, 0 }, nil, "studio", false)
		-- Side wall windows
		P("SideKnee" .. sd, "Block", { 0.38, 0.82, 4.5 }, { sx * 6.8, 0.85, 0 }, chrome, "Metal", nil, nil, "studio", true)
		P("SideGlass" .. sd, "Block", { 0.12, 5.24, 4.2 }, { sx * 6.8, 3.88, 0 }, glass, "Glass", nil, 0.56, "studio", false)
		P("SideSillNeon" .. sd, "Block", { 0.14, 0.12, 4.0 }, { sx * 6.94, 1.26, 0 }, cyan, "Neon", nil, nil, "studio", false)
		-- Rear armored 45-deg chamfer walls
		P("ChamferRearWall" .. sd, "Block", { 3.35, 6.10, 0.45 }, { sx * 5.65, 3.47, 3.45 }, dark, "SmoothPlastic", { 0, sx * 45, 0 }, nil, "studio", true)
		P("RearPillar" .. sd, "Block", { 0.72, 6.25, 0.72 }, { sx * 6.8, 3.55, 2.3 }, chrome, "Metal", nil, nil, "studio", true)
		P("RearPillarNeon" .. sd, "Block", { 0.14, 5.30, 0.14 }, { sx * 7.20, 3.55, 2.3 }, pink, "Neon", nil, nil, "studio", false)
	end

	-- 3. BACK-WALL CYBER HEX DECOR & CEILING TRIM (always kept) + OPTIONAL FURNITURE
	P("WallHexL", "Block", { 1.05, 1.05, 0.10 }, { -2.2, 4.4, 4.20 }, pink, "Neon", { 0, 0, 45 }, nil, "studio", false)
	P("WallHexR", "Block", { 1.05, 1.05, 0.10 }, { 2.6, 4.4, 4.20 }, cyan, "Neon", { 0, 0, 45 }, nil, "studio", false)
	P("InteriorBackTrim", "Block", { 8.2, 0.12, 0.12 }, { 0, 6.28, 4.20 }, cyan, "Neon", nil, nil, "studio", false)
	P("InteriorCeilingGlow", "Block", { 5.4, 0.10, 0.14 }, { 0, 6.42, 0 }, pink, "Neon", nil, nil, "studio", false)

	if includeInterior then
		P("DeskTop", "Block", { 4.4, 0.20, 1.75 }, { 1.25, 2.15, 1.55 }, dark, "SmoothPlastic", nil, nil, "studio", true)
		P("DeskGlow", "Block", { 4.44, 0.08, 0.08 }, { 1.25, 2.15, 0.65 }, cyan, "Neon", nil, nil, "studio", false)
		P("DeskLegL", "Block", { 0.24, 1.7, 1.5 }, { 3.25, 1.25, 1.55 }, chrome, "Metal", nil, nil, "studio", true)
		P("DeskLegR", "Block", { 0.24, 1.7, 1.5 }, { -0.75, 1.25, 1.55 }, chrome, "Metal", nil, nil, "studio", true)
		P("MonitorL", "Block", { 1.85, 1.15, 0.12 }, { 0.30, 3.05, 1.92 }, dark, "SmoothPlastic", { 0, 18, 0 }, nil, "studio", false)
		P("MonitorScreenL", "Block", { 1.72, 1.02, 0.08 }, { 0.31, 3.05, 1.87 }, screen, "Neon", { 0, 18, 0 }, nil, "studio", false)
		P("MonitorR", "Block", { 1.85, 1.15, 0.12 }, { 2.20, 3.05, 1.92 }, dark, "SmoothPlastic", { 0, -18, 0 }, nil, "studio", false)
		P("MonitorScreenR", "Block", { 1.72, 1.02, 0.08 }, { 2.19, 3.05, 1.87 }, screen, "Neon", { 0, -18, 0 }, nil, "studio", false)
		P("KeyboardGlow", "Block", { 1.35, 0.06, 0.45 }, { 1.25, 2.28, 1.18 }, pink, "Neon", nil, nil, "studio", false)
		P("PCTower", "Block", { 0.72, 1.35, 1.25 }, { 2.95, 2.92, 1.55 }, dark, "Metal", nil, nil, "studio", true)
		P("PCGlow", "Block", { 0.08, 1.1, 0.9 }, { 2.58, 2.92, 1.55 }, pink, "Neon", nil, nil, "studio", false)

		P("ChairBase", "Cylinder", { 0.14, 1.25, 1.25 }, { 1.25, 0.55, 0.25 }, chrome, "Metal", { 0, 0, 90 }, nil, "studio", false)
		P("ChairStem", "Cylinder", { 0.75, 0.22, 0.22 }, { 1.25, 0.98, 0.25 }, chrome, "Metal", { 0, 0, 90 }, nil, "studio", false)
		P("ChairSeat", "Block", { 1.35, 0.24, 1.25 }, { 1.25, 1.45, 0.25 }, dark, "Fabric", nil, nil, "studio", true)
		P("ChairBack", "Block", { 1.25, 1.65, 0.24 }, { 1.25, 2.38, -0.32 }, dark, "Fabric", nil, nil, "studio", true)
		P("ChairTrim", "Block", { 1.30, 0.14, 0.08 }, { 1.25, 3.05, -0.46 }, pink, "Neon", nil, nil, "studio", false)

		P("RingLightBase", "Cylinder", { 0.12, 1.1, 1.1 }, { -1.65, 0.52, 1.45 }, dark, "Metal", { 0, 0, 90 }, nil, "studio", true)
		P("RingLightPole", "Cylinder", { 3.3, 0.16, 0.16 }, { -1.65, 2.15, 1.45 }, chrome, "Metal", { 0, 0, 90 }, nil, "studio", true)
		for i = 0, 5 do
			local a = math.rad(i * 60)
			local r = 0.62
			P("RingSeg" .. i, "Block", { 0.68, 0.14, 0.14 }, { -1.65 + r * math.cos(a), 4.18 + r * math.sin(a), 1.42 }, (i % 2 == 0) and cyan or pink, "Neon", { 0, 0, i * 60 + 90 }, nil, "studio", false)
		end

		P("LoungeBeanbag", "Ellipsoid", { 2.2, 1.25, 2.1 }, { -3.55, 0.98, 1.5 }, "#252b3d", "Fabric", nil, nil, "studio", true)
	end

	-- 4. CHAMFERED OCTAGONAL ROOF CROWN, RGB EDGE STRIPS & VENTS (y = 6.50 .. 7.825)
	P("RoofMain", "Block", { 9.2, 0.48, 9.4 }, { 0, 6.74, 0 }, chrome, "Metal", nil, nil, "studio", true)
	P("RoofWing", "Block", { 13.8, 0.42, 4.8 }, { 0, 6.71, 0 }, chrome, "Metal", nil, nil, "studio", true)
	P("RoofUpperDeck", "Block", { 7.4, 0.85, 6.4 }, { 0, 7.40, 0 }, dark, "Metal", nil, nil, "studio", true)
	P("RoofFrontBevel", "Wedge", { 7.4, 0.85, 1.55 }, { 0, 7.40, -3.98 }, chrome, "Metal", nil, nil, "studio", true)
	P("RoofBackBevel", "Wedge", { 7.4, 0.85, 1.55 }, { 0, 7.40, 3.98 }, chrome, "Metal", { 0, 180, 0 }, nil, "studio", true)
	P("RoofLeftBevel", "Wedge", { 6.4, 0.85, 1.65 }, { 4.52, 7.40, 0 }, chrome, "Metal", { 0, -90, 0 }, nil, "studio", true)
	P("RoofRightBevel", "Wedge", { 6.4, 0.85, 1.65 }, { -4.52, 7.40, 0 }, chrome, "Metal", { 0, 90, 0 }, nil, "studio", true)

	P("RoofNeonFront", "Block", { 8.9, 0.16, 0.16 }, { 0, 6.68, -4.74 }, cyan, "Neon", nil, nil, "studio", false)
	P("RoofNeonBack", "Block", { 8.9, 0.16, 0.16 }, { 0, 6.68, 4.74 }, pink, "Neon", nil, nil, "studio", false)
	for _, sx in ipairs({ -1, 1 }) do
		local sd = sx > 0 and "L" or "R"
		P("RoofChamferDeck" .. sd .. "F", "Block", { 3.35, 0.42, 0.85 }, { sx * 5.45, 6.71, -3.35 }, chrome, "Metal", { 0, -sx * 45, 0 }, nil, "studio", true)
		P("RoofChamferDeck" .. sd .. "B", "Block", { 3.35, 0.42, 0.85 }, { sx * 5.45, 6.71, 3.35 }, chrome, "Metal", { 0, sx * 45, 0 }, nil, "studio", true)
		P("RoofNeonSide" .. sd, "Block", { 0.16, 0.16, 4.6 }, { sx * 6.94, 6.68, 0 }, sx > 0 and pink or cyan, "Neon", nil, nil, "studio", false)
		P("RoofNeonChamferF" .. sd, "Block", { 3.30, 0.16, 0.16 }, { sx * 5.75, 6.68, -3.55 }, cyan, "Neon", { 0, -sx * 45, 0 }, nil, "studio", false)
		P("RoofNeonChamferB" .. sd, "Block", { 3.30, 0.16, 0.16 }, { sx * 5.75, 6.68, 3.55 }, pink, "Neon", { 0, sx * 45, 0 }, nil, "studio", false)
		P("RoofLouver" .. sd, "Block", { 1.75, 0.35, 0.95 }, { sx * 2.45, 7.62, -3.55 }, dark, "Metal", { -24, 0, 0 }, nil, "studio", true)
	end

	-- 5. OPTIONAL FLOOR-2 CORNER SUPPORT PILLARS (when Floor 2 sits above at supportToY = 10.0)
	local maxY = 7.825
	if supportToY and supportToY > 6.98 then
		local baseH = 6.90
		local pilH = rd(supportToY - baseH)
		local pilY = rd(baseH + pilH / 2)
		for _, sx in ipairs({ -1, 1 }) do
			for _, sz in ipairs({ -1, 1 }) do
				local tag = (sz < 0 and "F" or "B") .. (sx > 0 and "L" or "R")
				local px, pz = sx * 4.35, sz * 4.35
				P("SupportPillar" .. tag, "Block", { 0.72, pilH, 0.72 }, { px, pilY, pz }, chrome, "Metal", nil, nil, "studio", true)
				P("SupportPillarNeon" .. tag, "Block", { 0.16, rd(math.max(0.4, pilH - 0.30)), 0.16 }, { sx * 4.66, pilY, sz * 4.66 }, cyan, "Neon", nil, nil, "studio", false)
			end
		end
		maxY = math.max(maxY, supportToY)
	end

	-- 6. OPTIONAL ROOFTOP HOLOGRAM PROJECTOR, ANTENNAS & PLAY-TRIANGLE EMBLEM
	if includeRoofHolo then
		P("Antenna1", "Cylinder", { 1.4, 0.14, 0.14 }, { 3.3, 8.50, 2.5 }, chrome, "Metal", { 0, 0, 90 }, nil, "studio", false)
		P("Antenna2", "Cylinder", { 0.9, 0.10, 0.10 }, { 2.9, 8.25, 2.8 }, chrome, "Metal", { 0, 0, 90 }, nil, "studio", false)
		P("HoloEmitterBase", "Cylinder", { 0.36, 3.0, 3.0 }, { 0, 8.00, -0.2 }, dark, "Metal", { 0, 0, 90 }, nil, "studio", false)
		P("HoloEmitterPad", "Cylinder", { 0.18, 2.2, 2.2 }, { 0, 8.20, -0.2 }, cyan, "Neon", { 0, 0, 90 }, nil, "studio", false)
		for i = 0, 3 do
			local a = math.rad(i * 90 + 45)
			P("HoloClaw" .. i, "Block", { 0.36, 0.45, 0.72 }, { 1.42 * math.cos(a), 8.16, -0.2 + 1.42 * math.sin(a) }, chrome, "Metal", { 0, -(i * 90 + 45) + 90, 0 }, nil, "studio", false)
		end

		local hy = 9.75
		local hz = -0.20
		P("HoloPlayOuterV", "Block", { 0.20, 2.50, 0.20 }, { 0.675, hy, hz }, cyan, "Neon", nil, nil, "studio", false)
		P("HoloPlayOuterT", "Block", { 2.50, 0.20, 0.20 }, { -0.338, hy + 0.585, hz }, cyan, "Neon", { 0, 0, 30 }, nil, "studio", false)
		P("HoloPlayOuterB", "Block", { 2.50, 0.20, 0.20 }, { -0.338, hy - 0.585, hz }, cyan, "Neon", { 0, 0, -30 }, nil, "studio", false)

		local hz2 = -0.34
		P("HoloPlayInnerV", "Block", { 0.15, 1.56, 0.15 }, { 0.425, hy, hz2 }, pink, "Neon", nil, nil, "studio", false)
		P("HoloPlayInnerT", "Block", { 1.56, 0.15, 0.15 }, { -0.212, hy + 0.368, hz2 }, pink, "Neon", { 0, 0, 30 }, nil, "studio", false)
		P("HoloPlayInnerB", "Block", { 1.56, 0.15, 0.15 }, { -0.212, hy - 0.368, hz2 }, pink, "Neon", { 0, 0, -30 }, nil, "studio", false)

		P("HoloSpark1", "Block", { 0.14, 0.14, 0.14 }, { 1.45, hy + 0.9, hz }, cyan, "Neon", nil, nil, "studio", false)
		maxY = math.max(maxY, 11.00)
	end

	return {
		id = params.id or ("studio_cyber_t" .. tier),
		title = params.title or ("Tycoon Streamer Studio T" .. tier),
		parts = parts,
		meta = {
			floorTopY = 0.50,
			interiorWidth = 12.6,
			width = 14.0,
			height = rd(maxY),
			roofTopY = 7.825,
			ceilingY = 6.50,
			depth = 10.0,
			slotZ = 0.40,
			doorWidth = 3.48,
			doorHeight = 5.55,
		},
	}
end

G.samples = {
	{ id = "studio_cyber", title = "Tycoon Streamer Studio (Style A Cyber)", includeDoor = true, includeInterior = true },
}

return G
