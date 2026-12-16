-- RocketCyber: Style A "Neon Cyberpunk Hypercar" (pure-Luau PartSpec)
-- Ground at y = 0, front faces -Z.
-- Wheels tagged g = "wheel" at y = 1.4, x = +-3.0, z = +-3.4 (matches HatchbackTuner coords for VehicleService).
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

local function hx(c)
	c = c:gsub("#", "")
	return tonumber(c:sub(1, 2), 16), tonumber(c:sub(3, 4), 16), tonumber(c:sub(5, 6), 16)
end

local function toHex(r, g, b)
	local function cl(v)
		return math.max(0, math.min(255, math.floor(v + 0.5)))
	end
	return string.format("#%02x%02x%02x", cl(r), cl(g), cl(b))
end

local function mix(a, b, t)
	local r1, g1, b1 = hx(a)
	local r2, g2, b2 = hx(b)
	return toHex(r1 + (r2 - r1) * t, g1 + (g2 - g1) * t, b1 + (b2 - b1) * t)
end

-- Exact XYZ Euler angles (degrees) for a beam pitched upward along +Z by alphaDeg inside a plane tilted by tiltDeg around Z.
local function edgeEuler(alphaDeg, tiltDeg)
	local a = math.rad(alphaDeg)
	local t = math.rad(tiltDeg)
	local ca, sa = math.cos(a), math.sin(a)
	local ct, st = math.cos(t), math.sin(t)
	local r00, r01, r02 = ct, -st * ca, -st * sa
	local r12, r22 = ct * sa, ca
	local ry = math.asin(math.max(-1, math.min(1, r02)))
	local rx = math.atan2(-r12, r22)
	local rz = math.atan2(-r01, r00)
	return { math.deg(rx), math.deg(ry), math.deg(rz) }
end

function G.build(params)
	params = params or {}
	local body = hex(params.body or params.color) or "#222733"
	local chrome = hex(params.chrome) or "#3a4354"
	local dark = "#12151c"
	local cyan = hex(params.cyan or params.accent) or "#00f0ff"
	local pink = hex(params.pink or params.accent2) or "#ff22d8"
	local tint = "#102a40"
	local holo = hex(params.holo) or ((params.cyan or params.accent) and mix(cyan, "#ffffff", 0.30) or "#4ad8ff")

	local parts = {}
	local function P(n, s, size, p, c, m, r, t, g)
		local q = {
			n = n,
			s = s or "Block",
			size = size,
			p = p,
			c = c,
			m = m or "SmoothPlastic",
			g = g or "body",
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

	-- 1. WHEELS (g = "wheel", exact HatchbackTuner coordinates: x=+-3.0, y=1.4, z=+-3.4)
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			local x, y, z = 3.0 * sx, 1.4, 3.4 * sz
			local tag = (sz < 0 and "F" or "R") .. (sx < 0 and "R" or "L")
			P("Tyre" .. tag, "Cylinder", { 1.2, 2.8, 2.8 }, { x, y, z }, dark, "Rubber", nil, nil, "wheel")
			P("RimCyan" .. tag, "Cylinder", { 0.14, 2.16, 2.16 }, { sx * 3.55, y, z }, cyan, "Neon", nil, nil, "wheel")
			P("RimDark" .. tag, "Cylinder", { 0.16, 1.84, 1.84 }, { sx * 3.56, y, z }, dark, "Metal", nil, nil, "wheel")
			P("RimPink" .. tag, "Cylinder", { 0.14, 1.42, 1.42 }, { sx * 3.58, y, z }, pink, "Neon", nil, nil, "wheel")
			for i = 0, 1 do
				P("Spoke" .. tag .. i, "Block", { 0.08, 1.72, 0.2 }, { sx * 3.62, y, z }, chrome, "Metal", { i * 90 + 22, 0, 0 }, nil, "wheel")
			end
			P("Hub" .. tag, "Cylinder", { 0.18, 0.56, 0.56 }, { sx * 3.64, y, z }, cyan, "Neon", nil, nil, "wheel")
		end
	end

	-- 2. LOWER CHASSIS, SPLITTER, UNDERGLOW & SIDE SKIRTS
	P("CoreTub", "Block", { 4.4, 1.75, 11.4 }, { 0, 1.42, 0 }, body, "Metal")
	P("UnderglowC", "Block", { 4.0, 0.08, 10.6 }, { 0, 0.50, 0 }, cyan, "Neon")
	P("FrontSplitter", "Block", { 7.4, 0.16, 1.4 }, { 0, 0.56, -5.85 }, dark, "SmoothPlastic")
	P("FrontSplitterLip", "Block", { 7.44, 0.08, 0.12 }, { 0, 0.56, -6.56 }, pink, "Neon")

	for _, sx in ipairs({ -1, 1 }) do
		local sd = sx > 0 and "L" or "R"
		P("SideSkirt" .. sd, "Block", { 1.35, 0.36, 3.6 }, { sx * 2.85, 0.72, 0 }, dark, "SmoothPlastic")
		P("SkirtGlowPink" .. sd, "Block", { 0.14, 0.12, 3.5 }, { sx * 3.55, 0.62, 0 }, pink, "Neon")
		P("DoorPanel" .. sd, "Block", { 1.32, 1.45, 3.5 }, { sx * 2.82, 1.68, 0 }, chrome, "Metal")
		P("DoorGlowCyan" .. sd, "Block", { 0.08, 0.16, 3.2 }, { sx * 3.51, 1.55, -0.05 }, cyan, "Neon")
		P("SideIntakeFrame" .. sd, "Block", { 0.45, 1.35, 0.9 }, { sx * 3.42, 1.75, 1.5 }, dark, "SmoothPlastic", { 18, 0, 0 })
		P("SideIntakeGlow" .. sd, "Block", { 0.12, 1.15, 0.16 }, { sx * 3.62, 1.75, 1.48 }, pink, "Neon", { 18, 0, 0 })
	end

	-- 3. FRONT WEDGE NOSE, SCULPTED FENDERS & HEADLIGHTS
	P("NoseBase", "Block", { 7.0, 0.95, 1.6 }, { 0, 1.15, -5.68 }, body, "Metal")
	P("NoseWedgeCenter", "Wedge", { 3.2, 1.15, 3.8 }, { 0, 2.05, -4.4 }, chrome, "Metal")
	P("HoodCoreNeon", "Block", { 1.35, 0.12, 2.7 }, { 0, 2.24, -4.25 }, cyan, "Neon", { 16.8, 0, 0 })
	P("FrontGrille", "Block", { 2.9, 0.72, 0.14 }, { 0, 1.10, -6.50 }, dark, "SmoothPlastic")
	P("FrontChinBar", "Block", { 2.5, 0.14, 0.16 }, { 0, 1.10, -6.56 }, cyan, "Neon")

	for _, sx in ipairs({ -1, 1 }) do
		local sd = sx > 0 and "L" or "R"
		P("FenderFront" .. sd, "Block", { 1.65, 0.34, 2.8 }, { sx * 2.78, 3.06, -3.4 }, chrome, "Metal")
		P("FenderSlopeF" .. sd, "Wedge", { 1.65, 1.30, 1.65 }, { sx * 2.78, 2.22, -5.65 }, chrome, "Metal")
		P("FenderBrow" .. sd, "Wedge", { 1.65, 0.38, 1.15 }, { sx * 2.78, 3.04, -5.18 }, body, "Metal")
		P("FenderDropR" .. sd, "Wedge", { 1.65, 0.65, 1.25 }, { sx * 2.78, 2.90, -1.42 }, chrome, "Metal", { 0, 180, 0 })
		-- Axis-aligned Headlight parts so VehicleService.addHeadlight attaches SpotLights cleanly
		P("Headlight" .. sd, "Block", { 1.45, 0.20, 0.14 }, { sx * 2.68, 1.62, -6.50 }, cyan, "Neon")
		P("FangGlow" .. sd, "Block", { 0.14, 0.72, 0.16 }, { sx * 3.46, 1.12, -6.50 }, pink, "Neon")
	end

	-- 4. CYBER COCKPIT CANOPY
	P("Windshield", "Wedge", { 4.2, 1.75, 2.55 }, { 0, 3.45, -1.35 }, tint, "Glass", nil, 0.45)
	P("RoofCenter", "Block", { 4.2, 0.35, 2.4 }, { 0, 4.15, 1.1 }, chrome, "Metal")
	P("RoofVent", "Block", { 1.6, 0.22, 1.5 }, { 0, 4.42, 0.9 }, body, "Metal")
	P("RoofTrimCyan", "Block", { 4.3, 0.08, 0.14 }, { 0, 4.32, -0.08 }, cyan, "Neon")
	P("RearEngineSlope", "Wedge", { 4.2, 1.55, 2.7 }, { 0, 3.55, 3.6 }, body, "Metal", { 0, 180, 0 })

	for _, sx in ipairs({ -1, 1 }) do
		local sd = sx > 0 and "L" or "R"
		P("SideWindow" .. sd, "Block", { 0.14, 1.45, 2.2 }, { sx * 2.08, 3.42, 0.95 }, tint, "Glass", nil, 0.45)
		P("CanopyFrameTop" .. sd, "Block", { 0.18, 0.14, 2.4 }, { sx * 2.15, 4.22, 1.05 }, chrome, "Metal")
		P("CanopyNeonSide" .. sd, "Block", { 0.08, 0.10, 2.25 }, { sx * 2.18, 2.72, 0.95 }, cyan, "Neon")
		P("APillar" .. sd, "Block", { 0.22, 0.22, 3.05 }, { sx * 2.12, 3.48, -1.35 }, chrome, "Metal", { -34.5, 0, 0 })
		P("APillarNeon" .. sd, "Block", { 0.08, 0.08, 2.95 }, { sx * 2.16, 3.50, -1.38 }, cyan, "Neon", { -34.5, 0, 0 })
	end

	-- 5. REAR FENDERS, DIFFUSER & TAILLIGHTS
	P("RearBody", "Block", { 7.0, 1.35, 1.5 }, { 0, 1.65, 5.6 }, body, "Metal")
	P("RearDiffuser", "Block", { 4.4, 0.72, 0.6 }, { 0, 0.92, 6.2 }, dark, "SmoothPlastic")
	P("RearDiffuserGlow", "Block", { 3.6, 0.10, 0.12 }, { 0, 0.65, 6.52 }, pink, "Neon")
	P("TailLightCenterBar", "Block", { 3.2, 0.14, 0.14 }, { 0, 2.45, 6.38 }, pink, "Neon")

	for _, sx in ipairs({ -1, 1 }) do
		local sd = sx > 0 and "L" or "R"
		P("FenderRear" .. sd, "Block", { 1.65, 0.42, 3.1 }, { sx * 2.78, 3.12, 3.55 }, chrome, "Metal")
		P("FenderRearRise" .. sd, "Wedge", { 1.65, 0.80, 2.0 }, { sx * 2.78, 2.72, 2.10 }, chrome, "Metal")
		P("FenderRearCap" .. sd, "Block", { 1.65, 0.72, 1.4 }, { sx * 2.78, 2.94, 5.55 }, body, "Metal")
		P("Taillight" .. sd, "Block", { 1.55, 0.28, 0.14 }, { sx * 2.55, 2.45, 6.38 }, pink, "Neon")
	end

	-- 6. OVERSIZED TWIN JET TURBINES (tilted 7 deg up toward rear +Z)
	local sinT, cosT = math.sin(math.rad(7)), math.cos(math.rad(7))
	local function tPos(cx, cy, cz, off)
		return { cx, cy + off * sinT, cz + off * cosT }
	end
	for _, sx in ipairs({ -1, 1 }) do
		local sd = sx > 0 and "L" or "R"
		local cx, cy, cz = sx * 1.32, 4.25, 4.55
		local tr = { 0, 90, -7 }
		P("TurbinePylon" .. sd, "Block", { 0.45, 1.25, 2.2 }, { cx, 3.45, cz }, dark, "Metal")
		P("TurbineShell" .. sd, "Cylinder", { 3.4, 1.85, 1.85 }, tPos(cx, cy, cz, 0), chrome, "Metal", tr)
		P("TurbineRibF" .. sd, "Cylinder", { 0.42, 2.04, 2.04 }, tPos(cx, cy, cz, -1.1), body, "Metal", tr)
		P("TurbineCyanRing" .. sd, "Cylinder", { 0.28, 2.08, 2.08 }, tPos(cx, cy, cz, -0.45), cyan, "Neon", tr)
		P("TurbinePinkRing" .. sd, "Cylinder", { 0.28, 2.08, 2.08 }, tPos(cx, cy, cz, 1.05), pink, "Neon", tr)
		P("TurbineNozzle" .. sd, "Cylinder", { 0.65, 1.65, 1.65 }, tPos(cx, cy, cz, 1.72), dark, "Metal", tr)
		P("TurbineCoreGlow" .. sd, "Cylinder", { 0.18, 1.38, 1.38 }, tPos(cx, cy, cz, 1.98), pink, "Neon", tr)
		P("TurbineCoreCone" .. sd, "Ellipsoid", { 0.68, 0.68, 1.1 }, tPos(cx, cy, cz, 2.08), cyan, "Neon", { -7, 0, 0 })
		P("TurbineTopPod" .. sd, "Block", { 0.48, 0.34, 1.15 }, { cx, 5.10, cz - 0.1 }, dark, "Metal", { 7, 0, 0 })
	end

	-- 7. HOLOGRAPHIC TWIN REAR WING FINS
	for _, sx in ipairs({ -1, 1 }) do
		local sd = sx > 0 and "L" or "R"
		local tilt = -sx * 14
		local tr = math.rad(tilt)
		local ct, st = math.cos(tr), math.sin(tr)
		local cx, cy, cz = sx * 3.32, 4.38, 5.35
		P("HoloFinMount" .. sd, "Block", { 0.26, 0.36, 1.65 }, { sx * 3.08, 3.45, 5.05 }, dark, "Metal")
		P("HoloFinPanel" .. sd, "Wedge", { 0.08, 1.75, 2.4 }, { cx, cy, cz }, holo, "Neon", { 0, 0, tilt }, 0.55)
		P("HoloFinEdgeLead" .. sd, "Block", { 0.11, 0.11, 2.97 }, { cx, cy, cz }, cyan, "Neon", edgeEuler(36.1, tilt))
		P("HoloFinEdgeBot" .. sd, "Block", { 0.11, 0.11, 2.42 }, { cx + st * 0.875, cy - ct * 0.875, cz }, pink, "Neon", { 0, 0, tilt })
		P("HoloFinEdgeBack" .. sd, "Block", { 0.11, 1.76, 0.11 }, { cx, cy, cz + 1.2 }, cyan, "Neon", { 0, 0, tilt })
	end

	-- Exact turbine nozzle exit center (off = 2.05 along 7-deg turbine axis)
	local nozzleY = math.floor((4.25 + 2.05 * sinT) * 100 + 0.5) / 100
	local nozzleZ = math.floor((4.55 + 2.05 * cosT) * 100 + 0.5) / 100

	return {
		id = params.id or "rocket_cyber",
		title = params.title or "Viral Rocket Car (Style A Cyber)",
		parts = parts,
		meta = {
			wheelR = 1.4,
			wheelX = 3.0,
			wheelZ = 3.4,
			nozzleX = 1.32,
			nozzleY = nozzleY,
			nozzleZ = nozzleZ,
			nozzlePitchDeg = 7,
			deckTopY = 4.53,
			deckZ = 1.05,
			rearBodyTopY = 2.33,
			rearBodyZ = 5.60,
			fenderFrontTopY = 3.23,
			fenderFrontX = 2.80,
			fenderFrontZ = -3.60,
			crateMounts = {
				{ -1.15, 4.53, 1.05 },
				{ 1.15, 4.53, 1.05 },
				{ -2.80, 3.23, -3.60 },
				{ 2.80, 3.23, -3.60 },
			},
			seatY = 2.60,
			seatZ = 0.95,
		},
	}
end

G.samples = {
	{ id = "rocket_cyber", title = "Viral Rocket Car (Style A Cyber)" },
}

return G
