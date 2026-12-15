-- Tycoon Streamer Studio — Style A "Cyber RGB Gaming Pod" (Stage 2 pure-Luau PartSpec)
-- Footprint: ~14 wide (X) x 10 deep (Z) x 10 tall (Y), ground floor at y = 0, centered around x = 0, z = 0.
-- Front / glass facade & entrance steps face -Z (matching ModelSpec & render.html conventions).
local G = {}

function G.build(params)
	params = params or {}
	local dark = params.dark or "#171b24"
	local chrome = params.chrome or "#2b3242"
	local floorCol = "#1d222e"
	local cyan = params.cyan or "#00f0ff"
	local pink = params.pink or "#ff22d8"
	local glass = "#2c7eb0"
	local screen = "#70f0ff"

	local parts = {}
	local function P(n, s, size, p, c, m, r, t, g)
		local q = {
			n = n,
			s = s or "Block",
			size = size,
			p = p,
			c = c,
			m = m or "SmoothPlastic",
			g = g or "studio",
		}
		if r then q.r = r end
		if t then q.t = t end
		table.insert(parts, q)
		return q
	end

	-- 1. CHAMFERED OCTAGONAL PLINTH BASE & FRONT ENTRANCE STEPS (y = 0 .. 0.45)
	-- Octagon vertices: (+-4.5, +-4.6) and (+-6.8, +-2.3). Diagonal chamfer length = 2.3 * sqrt(2) = 3.253.
	-- Front chamfers: angle = -sx*45; Rear chamfers: angle = sx*45.
	P("PlinthMainZ", "Block", { 9.4, 0.44, 9.6 }, { 0, 0.22, 0 }, dark, "Metal")
	P("PlinthMainX", "Block", { 14.0, 0.38, 4.8 }, { 0, 0.19, 0 }, dark, "Metal")
	P("InteriorFloorZ", "Block", { 8.6, 0.08, 8.6 }, { 0, 0.46, 0 }, floorCol, "SmoothPlastic")
	P("InteriorFloorX", "Block", { 13.0, 0.06, 4.2 }, { 0, 0.44, 0 }, floorCol, "SmoothPlastic")

	-- Front entrance cyber steps (-Z)
	P("StepLower", "Block", { 4.2, 0.18, 0.9 }, { 0, 0.09, -5.25 }, chrome, "Metal")
	P("StepUpper", "Block", { 3.8, 0.34, 0.55 }, { 0, 0.17, -4.85 }, chrome, "Metal")
	P("StepGlowPink", "Block", { 3.4, 0.08, 0.10 }, { 0, 0.20, -5.68 }, pink, "Neon")
	P("StepGlowCyan", "Block", { 3.2, 0.08, 0.10 }, { 0, 0.36, -5.12 }, cyan, "Neon")
	for _, sx in ipairs({ -1, 1 }) do
		local sd = sx > 0 and "L" or "R"
		P("StepCurb" .. sd, "Block", { 0.35, 0.48, 1.35 }, { sx * 2.1, 0.24, -5.05 }, dark, "Metal")
		P("PlinthChamfer" .. sd .. "F", "Block", { 3.35, 0.40, 0.65 }, { sx * 5.75, 0.20, -3.55 }, dark, "Metal", { 0, -sx * 45, 0 })
		P("PlinthChamfer" .. sd .. "B", "Block", { 3.35, 0.40, 0.65 }, { sx * 5.75, 0.20, 3.55 }, dark, "Metal", { 0, sx * 45, 0 })
		P("PlinthGlowSide" .. sd, "Block", { 0.14, 0.14, 4.6 }, { sx * 7.04, 0.26, 0 }, cyan, "Neon")
	end
	P("PlinthGlowBack", "Block", { 9.0, 0.14, 0.14 }, { 0, 0.26, 4.84 }, pink, "Neon")

	-- 2. CHAMFERED POD WALLS, PILLARS & TINTED GLASS FACADE (-Z FRONT)
	P("BackWall", "Block", { 9.0, 5.6, 0.55 }, { 0, 3.22, 4.55 }, dark, "SmoothPlastic")
	P("BackWallRib", "Block", { 8.4, 0.35, 0.2 }, { 0, 5.1, 4.88 }, chrome, "Metal")

	-- Tall tinted front glass panels & arched cyber door frame (-Z)
	P("FrontGlassTop", "Block", { 8.6, 2.0, 0.12 }, { 0, 4.95, -4.55 }, glass, "Glass", nil, 0.56)
	P("FrontKneeL", "Block", { 2.65, 0.72, 0.35 }, { 3.05, 0.80, -4.55 }, chrome, "Metal")
	P("FrontKneeR", "Block", { 2.65, 0.72, 0.35 }, { -3.05, 0.80, -4.55 }, chrome, "Metal")
	P("FrontGlassL", "Block", { 2.55, 2.95, 0.12 }, { 3.05, 2.58, -4.55 }, glass, "Glass", nil, 0.56)
	P("FrontGlassR", "Block", { 2.55, 2.95, 0.12 }, { -3.05, 2.58, -4.55 }, glass, "Glass", nil, 0.56)

	-- Entrance doorway (-Z center)
	P("DoorGlass", "Block", { 2.7, 3.15, 0.10 }, { 0, 2.02, -4.52 }, glass, "Glass", nil, 0.64)
	P("DoorHeader", "Block", { 3.4, 0.42, 0.44 }, { 0, 3.72, -4.60 }, chrome, "Metal")
	P("DoorHeaderGlow", "Block", { 2.9, 0.12, 0.12 }, { 0, 3.72, -4.85 }, cyan, "Neon")
	for _, sx in ipairs({ -1, 1 }) do
		local sd = sx > 0 and "L" or "R"
		P("DoorPost" .. sd, "Block", { 0.42, 3.4, 0.44 }, { sx * 1.55, 2.12, -4.60 }, chrome, "Metal")
		P("DoorNeon" .. sd, "Block", { 0.14, 2.95, 0.14 }, { sx * 1.55, 2.02, -4.86 }, sx > 0 and pink or cyan, "Neon")
		-- Front structural corner buttress pillars
		P("FrontPillar" .. sd, "Block", { 0.75, 5.75, 0.75 }, { sx * 4.55, 3.30, -4.55 }, chrome, "Metal")
		P("FrontPillarNeon" .. sd, "Block", { 0.16, 4.9, 0.16 }, { sx * 4.55, 3.30, -4.96 }, sx > 0 and cyan or pink, "Neon")
		-- Front-side joint corner pillars at (+-6.8, -2.3)
		P("SideCornerPillar" .. sd, "Block", { 0.68, 5.75, 0.68 }, { sx * 6.80, 3.30, -2.30 }, chrome, "Metal")
		-- 45-deg front chamfered windows (angle = -sx*45)
		P("ChamferFrontKnee" .. sd, "Block", { 3.25, 0.80, 0.35 }, { sx * 5.65, 0.84, -3.45 }, chrome, "Metal", { 0, -sx * 45, 0 })
		P("ChamferFrontGlass" .. sd, "Block", { 3.15, 4.65, 0.12 }, { sx * 5.65, 3.56, -3.45 }, glass, "Glass", { 0, -sx * 45, 0 }, 0.56)
		P("ChamferFrontNeon" .. sd, "Block", { 2.95, 0.12, 0.16 }, { sx * 5.77, 1.24, -3.57 }, pink, "Neon", { 0, -sx * 45, 0 })
		-- Side wall windows
		P("SideKnee" .. sd, "Block", { 0.38, 0.82, 4.5 }, { sx * 6.8, 0.85, 0 }, chrome, "Metal")
		P("SideGlass" .. sd, "Block", { 0.12, 4.65, 4.2 }, { sx * 6.8, 3.56, 0 }, glass, "Glass", nil, 0.56)
		P("SideSillNeon" .. sd, "Block", { 0.14, 0.12, 4.0 }, { sx * 6.94, 1.26, 0 }, cyan, "Neon")
		-- Rear armored 45-deg chamfer walls (angle = sx*45)
		P("ChamferRearWall" .. sd, "Block", { 3.35, 5.6, 0.45 }, { sx * 5.65, 3.22, 3.45 }, dark, "SmoothPlastic", { 0, sx * 45, 0 })
		P("RearPillar" .. sd, "Block", { 0.72, 5.75, 0.72 }, { sx * 6.8, 3.30, 2.3 }, chrome, "Metal")
		P("RearPillarNeon" .. sd, "Block", { 0.14, 4.8, 0.14 }, { sx * 7.20, 3.30, 2.3 }, pink, "Neon")
	end

	-- 3. INTERIOR STREAMER SETUP (visible right through front glass)
	P("WallHexL", "Block", { 1.05, 1.05, 0.10 }, { -2.2, 4.2, 4.20 }, pink, "Neon", { 0, 0, 45 })
	P("WallHexR", "Block", { 1.05, 1.05, 0.10 }, { 2.6, 4.2, 4.20 }, cyan, "Neon", { 0, 0, 45 })

	P("DeskTop", "Block", { 4.4, 0.20, 1.75 }, { 1.25, 2.15, 1.55 }, dark, "SmoothPlastic")
	P("DeskGlow", "Block", { 4.44, 0.08, 0.08 }, { 1.25, 2.15, 0.65 }, cyan, "Neon")
	P("DeskLegL", "Block", { 0.24, 1.7, 1.5 }, { 3.25, 1.25, 1.55 }, chrome, "Metal")
	P("DeskLegR", "Block", { 0.24, 1.7, 1.5 }, { -0.75, 1.25, 1.55 }, chrome, "Metal")
	P("MonitorL", "Block", { 1.85, 1.15, 0.12 }, { 0.30, 3.05, 1.92 }, dark, "SmoothPlastic", { 0, 18, 0 })
	P("MonitorScreenL", "Block", { 1.72, 1.02, 0.08 }, { 0.31, 3.05, 1.87 }, screen, "Neon", { 0, 18, 0 })
	P("MonitorR", "Block", { 1.85, 1.15, 0.12 }, { 2.20, 3.05, 1.92 }, dark, "SmoothPlastic", { 0, -18, 0 })
	P("MonitorScreenR", "Block", { 1.72, 1.02, 0.08 }, { 2.19, 3.05, 1.87 }, screen, "Neon", { 0, -18, 0 })
	P("KeyboardGlow", "Block", { 1.35, 0.06, 0.45 }, { 1.25, 2.28, 1.18 }, pink, "Neon")
	P("PCTower", "Block", { 0.72, 1.35, 1.25 }, { 2.95, 2.92, 1.55 }, dark, "Metal")
	P("PCGlow", "Block", { 0.08, 1.1, 0.9 }, { 2.58, 2.92, 1.55 }, pink, "Neon")

	-- Gaming chair
	P("ChairBase", "Cylinder", { 0.14, 1.25, 1.25 }, { 1.25, 0.55, 0.25 }, chrome, "Metal", { 0, 0, 90 })
	P("ChairStem", "Cylinder", { 0.75, 0.22, 0.22 }, { 1.25, 0.98, 0.25 }, chrome, "Metal", { 0, 0, 90 })
	P("ChairSeat", "Block", { 1.35, 0.24, 1.25 }, { 1.25, 1.45, 0.25 }, dark, "Fabric")
	P("ChairBack", "Block", { 1.25, 1.65, 0.24 }, { 1.25, 2.38, -0.32 }, dark, "Fabric")
	P("ChairTrim", "Block", { 1.30, 0.14, 0.08 }, { 1.25, 3.05, -0.46 }, pink, "Neon")

	-- Neon Ring-Light on upright pole beside the desk
	P("RingLightBase", "Cylinder", { 0.12, 1.1, 1.1 }, { -1.65, 0.52, 1.45 }, dark, "Metal", { 0, 0, 90 })
	P("RingLightPole", "Cylinder", { 3.3, 0.16, 0.16 }, { -1.65, 2.15, 1.45 }, chrome, "Metal", { 0, 0, 90 })
	for i = 0, 5 do
		local a = math.rad(i * 60)
		local r = 0.62
		P("RingSeg" .. i, "Block", { 0.68, 0.14, 0.14 }, { -1.65 + r * math.cos(a), 4.18 + r * math.sin(a), 1.42 }, (i % 2 == 0) and cyan or pink, "Neon", { 0, 0, i * 60 + 90 })
	end

	P("LoungeBeanbag", "Ellipsoid", { 2.2, 1.25, 2.1 }, { -3.55, 0.98, 1.5 }, "#252b3d", "Fabric")

	-- 4. CHAMFERED OCTAGONAL ROOF CROWN, RGB EDGE STRIPS & VENTS (y = 6.0 .. 7.4)
	P("RoofMain", "Block", { 9.2, 0.48, 9.4 }, { 0, 6.24, 0 }, chrome, "Metal")
	P("RoofWing", "Block", { 13.8, 0.42, 4.8 }, { 0, 6.21, 0 }, chrome, "Metal")
	P("RoofUpperDeck", "Block", { 7.4, 0.85, 6.4 }, { 0, 6.90, 0 }, dark, "Metal")
	P("RoofFrontBevel", "Wedge", { 7.4, 0.85, 1.55 }, { 0, 6.90, -3.98 }, chrome, "Metal")
	P("RoofBackBevel", "Wedge", { 7.4, 0.85, 1.55 }, { 0, 6.90, 3.98 }, chrome, "Metal", { 0, 180, 0 })
	P("RoofLeftBevel", "Wedge", { 6.4, 0.85, 1.65 }, { 4.52, 6.90, 0 }, chrome, "Metal", { 0, -90, 0 })
	P("RoofRightBevel", "Wedge", { 6.4, 0.85, 1.65 }, { -4.52, 6.90, 0 }, chrome, "Metal", { 0, 90, 0 })

	-- Continuous RGB neon roofline strips around chamfered perimeter
	P("RoofNeonFront", "Block", { 8.9, 0.16, 0.16 }, { 0, 6.18, -4.74 }, cyan, "Neon")
	P("RoofNeonBack", "Block", { 8.9, 0.16, 0.16 }, { 0, 6.18, 4.74 }, pink, "Neon")
	for _, sx in ipairs({ -1, 1 }) do
		local sd = sx > 0 and "L" or "R"
		P("RoofChamferDeck" .. sd .. "F", "Block", { 3.35, 0.42, 0.85 }, { sx * 5.45, 6.21, -3.35 }, chrome, "Metal", { 0, -sx * 45, 0 })
		P("RoofChamferDeck" .. sd .. "B", "Block", { 3.35, 0.42, 0.85 }, { sx * 5.45, 6.21, 3.35 }, chrome, "Metal", { 0, sx * 45, 0 })
		P("RoofNeonSide" .. sd, "Block", { 0.16, 0.16, 4.6 }, { sx * 6.94, 6.18, 0 }, sx > 0 and pink or cyan, "Neon")
		P("RoofNeonChamferF" .. sd, "Block", { 3.30, 0.16, 0.16 }, { sx * 5.75, 6.18, -3.55 }, cyan, "Neon", { 0, -sx * 45, 0 })
		P("RoofNeonChamferB" .. sd, "Block", { 3.30, 0.16, 0.16 }, { sx * 5.75, 6.18, 3.55 }, pink, "Neon", { 0, sx * 45, 0 })
		P("RoofLouver" .. sd, "Block", { 1.75, 0.35, 0.95 }, { sx * 2.45, 7.12, -3.55 }, dark, "Metal", { -24, 0, 0 })
	end
	P("Antenna1", "Cylinder", { 1.4, 0.14, 0.14 }, { 3.3, 8.0, 2.5 }, chrome, "Metal", { 0, 0, 90 })
	P("Antenna2", "Cylinder", { 0.9, 0.10, 0.10 }, { 2.9, 7.75, 2.8 }, chrome, "Metal", { 0, 0, 90 })

	-- 5. ROOFTOP HOLOGRAM PROJECTOR & PLAY-TRIANGLE EMBLEM (y = 7.3 .. 10.6)
	P("HoloEmitterBase", "Cylinder", { 0.36, 3.0, 3.0 }, { 0, 7.50, -0.2 }, dark, "Metal", { 0, 0, 90 })
	P("HoloEmitterPad", "Cylinder", { 0.18, 2.2, 2.2 }, { 0, 7.70, -0.2 }, cyan, "Neon", { 0, 0, 90 })
	for i = 0, 3 do
		local a = math.rad(i * 90 + 45)
		P("HoloClaw" .. i, "Block", { 0.36, 0.45, 0.72 }, { 1.42 * math.cos(a), 7.66, -0.2 + 1.42 * math.sin(a) }, chrome, "Metal", { 0, -(i * 90 + 45) + 90, 0 })
	end

	-- Outer cyan holographic Play-triangle frame (pointing viewer-right = -X when seen from -Z front)
	local hy = 9.25
	local hz = -0.20
	P("HoloPlayOuterV", "Block", { 0.20, 2.50, 0.20 }, { 0.675, hy, hz }, cyan, "Neon")
	P("HoloPlayOuterT", "Block", { 2.50, 0.20, 0.20 }, { -0.338, hy + 0.585, hz }, cyan, "Neon", { 0, 0, 30 })
	P("HoloPlayOuterB", "Block", { 2.50, 0.20, 0.20 }, { -0.338, hy - 0.585, hz }, cyan, "Neon", { 0, 0, -30 })

	-- Inner offset magenta Play-triangle frame
	local hz2 = -0.34
	P("HoloPlayInnerV", "Block", { 0.15, 1.56, 0.15 }, { 0.425, hy, hz2 }, pink, "Neon")
	P("HoloPlayInnerT", "Block", { 1.56, 0.15, 0.15 }, { -0.212, hy + 0.368, hz2 }, pink, "Neon", { 0, 0, 30 })
	P("HoloPlayInnerB", "Block", { 1.56, 0.15, 0.15 }, { -0.212, hy - 0.368, hz2 }, pink, "Neon", { 0, 0, -30 })

	-- Holographic spark particle around Play emblem
	P("HoloSpark1", "Block", { 0.14, 0.14, 0.14 }, { 1.45, hy + 0.9, hz }, cyan, "Neon")

	return {
		id = params.id or "studio_cyber",
		title = params.title or "Tycoon Streamer Studio (Style A Cyber)",
		parts = parts,
	}
end

G.samples = {
	{ id = "studio_cyber", title = "Tycoon Streamer Studio (Style A Cyber)" },
}

return G
