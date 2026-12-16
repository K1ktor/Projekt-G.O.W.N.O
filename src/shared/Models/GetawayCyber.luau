-- GetawayCyber: Style A "Tactical Neon Heist Rig" (pure-Luau PartSpec)
-- Ground at y = 0, front faces -Z.
-- Supports G.buildCab(params), G.buildTrailer(params), and G.build(params) combined preview.
-- Wheels tagged g = "wheel" (WheelR = 1.6 at y = 1.6, x = +-3.15).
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

local function rd(v)
	return math.floor(v * 1000 + 0.5) / 1000
end

local function palette(params)
	params = params or {}
	local customAccent = params.cyan or params.accent
	local cyan = hex(customAccent) or "#00e8ff"
	local cyanDim = hex(params.cyanDim) or (customAccent and mix(cyan, "#153040", 0.35) or "#1da8cc")
	return {
		graphite = hex(params.graphite or params.color) or "#2b313c",
		steel = hex(params.steel) or "#1b1f27",
		gunmetal = "#525b6b",
		silver = "#8c96a6",
		dark = "#111419",
		cyan = cyan,
		cyanDim = cyanDim,
		glass = "#1a2e42",
		red = hex(params.red) or "#ff243c",
	}
end

local function makeAdder(parts)
	return function(n, s, size, p, c, m, r, t, g)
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
end

-- Armored cyber semi tractor centered at chassis z = 0 (-8.0 .. +8.0), ground y = 0, front -Z.
function G.buildCab(params)
	params = params or {}
	local pal = palette(params)
	local parts = {}
	local P = makeAdder(parts)
	local Z = 1.0 -- shifts original tractor (-9.0..+7.0) to be centered cleanly at z = 0 (-8.0..+8.0)

	-- 1. TRACTOR WHEELS (6 wheels: front steer at z=-5.0, dual rear drive axles at z=+3.4, +6.6)
	local axles = {
		{ tag = "TrF", z = -6.0 + Z },
		{ tag = "TrM", z = 2.4 + Z },
		{ tag = "TrR", z = 5.6 + Z },
	}
	for _, ax in ipairs(axles) do
		for _, sx in ipairs({ -1, 1 }) do
			local x, y, z = sx * 3.15, 1.6, ax.z
			local tag = ax.tag .. (sx > 0 and "L" or "R")
			P("Tyre" .. tag, "Cylinder", { 1.25, 3.2, 3.2 }, { x, y, z }, pal.dark, "Rubber", nil, nil, "wheel")
			P("RimCyan" .. tag, "Cylinder", { 0.14, 2.2, 2.2 }, { sx * 3.74, y, z }, pal.cyan, "Neon", nil, nil, "wheel")
			P("RimPlate" .. tag, "Cylinder", { 0.18, 1.6, 1.6 }, { sx * 3.76, y, z }, pal.silver, "Metal", nil, nil, "wheel")
		end
	end

	-- 2. SEMI TRACTOR CHASSIS, FRONT BUMPER & ARMORED GRILLE
	P("ChassisFrame", "Block", { 3.6, 0.85, 16.0 }, { 0, 1.75, -1.0 + Z }, pal.steel, "Metal")
	P("FrontBumper", "Block", { 7.4, 1.2, 1.25 }, { 0, 1.35, -8.75 + Z }, pal.steel, "Metal")
	P("FrontBumperSkid", "Block", { 3.2, 0.55, 0.24 }, { 0, 1.15, -9.42 + Z }, pal.graphite, "Metal")
	P("HoodMain", "Block", { 4.8, 2.3, 4.4 }, { 0, 3.15, -6.4 + Z }, pal.graphite, "SmoothPlastic")
	P("HoodSlant", "Wedge", { 4.76, 0.55, 4.2 }, { 0, 4.55, -6.3 + Z }, pal.graphite, "SmoothPlastic")
	P("HoodScoop", "Block", { 2.1, 0.36, 1.6 }, { 0, 4.72, -5.6 + Z }, pal.steel, "Metal")
	P("GrilleFrame", "Block", { 3.7, 2.15, 0.28 }, { 0, 3.05, -8.65 + Z }, pal.dark, "Metal")
	for i = 1, 3 do
		P("GrilleSlat" .. i, "Block", { 3.1, 0.20, 0.18 }, { 0, 2.0 + i * 0.5, -8.82 + Z }, pal.graphite, "Metal")
	end

	for _, sx in ipairs({ -1, 1 }) do
		local sd = sx > 0 and "L" or "R"
		P("BumperPlate" .. sd, "Block", { 1.6, 0.72, 0.22 }, { sx * 2.6, 1.35, -9.40 + Z }, pal.cyanDim, "SmoothPlastic")
		P("Headlight" .. sd, "Block", { 1.2, 0.44, 0.16 }, { sx * 2.55, 2.25, -8.76 + Z }, pal.cyan, "Neon")
		P("FrontFender" .. sd, "Block", { 1.65, 0.42, 3.3 }, { sx * 3.05, 3.45, -6.0 + Z }, pal.graphite, "SmoothPlastic")
		P("FrontFenderTrim" .. sd, "Block", { 0.14, 0.14, 3.36 }, { sx * 3.85, 3.56, -6.0 + Z }, pal.cyan, "Neon")
		P("StepPlate" .. sd, "Block", { 1.2, 0.35, 2.1 }, { sx * 3.05, 1.45, -3.1 + Z }, pal.steel, "Metal")
		P("FuelTank" .. sd, "Cylinder", { 2.4, 1.25, 1.25 }, { sx * 2.75, 1.7, -1.6 + Z }, pal.graphite, "Metal", { 0, 90, 0 })
		P("TankStrap" .. sd, "Cylinder", { 0.28, 1.32, 1.32 }, { sx * 2.75, 1.7, -1.6 + Z }, pal.cyan, "Neon", { 0, 90, 0 })
	end

	-- 3. ARMORED CAB, SLEEPER, LIGHTBAR & DUAL EXHAUST STACKS
	P("CabLower", "Block", { 5.8, 2.6, 4.8 }, { 0, 3.5, -1.8 + Z }, pal.graphite, "SmoothPlastic")
	P("Windshield", "Block", { 5.3, 1.75, 0.2 }, { 0, 5.55, -4.18 + Z }, pal.glass, "Glass", nil, 0.4)
	P("WindshieldDivider", "Block", { 0.22, 1.8, 0.28 }, { 0, 5.55, -4.20 + Z }, pal.steel, "Metal")
	P("CabSleeperRear", "Block", { 5.8, 2.3, 3.2 }, { 0, 5.85, -1.0 + Z }, pal.graphite, "SmoothPlastic")
	P("CabVisor", "Block", { 6.0, 0.42, 0.85 }, { 0, 6.65, -4.45 + Z }, pal.steel, "Metal")
	P("VisorLightbar", "Block", { 4.8, 0.18, 0.16 }, { 0, 6.68, -4.90 + Z }, pal.cyan, "Neon")
	P("SleeperCap", "Block", { 5.4, 1.25, 3.2 }, { 0, 7.55, -1.0 + Z }, pal.graphite, "SmoothPlastic")
	P("SleeperFairing", "Wedge", { 5.4, 1.25, 1.45 }, { 0, 7.55, -3.32 + Z }, pal.graphite, "SmoothPlastic")

	for _, sx in ipairs({ -1, 1 }) do
		local sd = sx > 0 and "L" or "R"
		P("CabWindow" .. sd, "Block", { 0.14, 1.5, 1.8 }, { sx * 2.91, 5.55, -3.1 + Z }, pal.glass, "Glass", nil, 0.4)
		P("CabMirror" .. sd, "Block", { 0.45, 0.95, 0.32 }, { sx * 3.35, 5.35, -3.8 + Z }, pal.dark, "SmoothPlastic")
		P("RoofPod" .. sd, "Block", { 0.75, 0.32, 0.65 }, { sx * 1.65, 6.98, -4.15 + Z }, pal.cyan, "Neon")
		P("SleeperAccent" .. sd, "Block", { 0.08, 0.35, 2.6 }, { sx * 2.95, 5.45, -1.1 + Z }, pal.cyan, "Neon")
		P("ExhaustStack" .. sd, "Cylinder", { 6.4, 0.46, 0.46 }, { sx * 3.05, 6.0, 0.75 + Z }, pal.gunmetal, "Metal", { 0, 0, 90 })
		P("ExhaustTip" .. sd, "Cylinder", { 0.45, 0.50, 0.50 }, { sx * 3.05, 9.25, 0.75 + Z }, pal.cyan, "Neon", { 0, 0, 90 })
	end

	-- 4. REAR TRACTOR DECK, FIFTH-WHEEL HITCH & FENDERS
	P("TractorRearBed", "Block", { 4.4, 0.4, 6.4 }, { 0, 2.35, 4.0 + Z }, pal.steel, "Metal")
	P("FifthWheelPlate", "Cylinder", { 0.45, 3.4, 3.4 }, { 0, 2.85, 3.8 + Z }, pal.dark, "Metal", { 0, 0, 90 })
	for _, sx in ipairs({ -1, 1 }) do
		local sd = sx > 0 and "L" or "R"
		P("RearFenderDeck" .. sd, "Block", { 1.65, 0.36, 6.4 }, { sx * 3.05, 3.42, 4.0 + Z }, pal.graphite, "SmoothPlastic")
		P("TaillightCab" .. sd, "Block", { 0.8, 0.32, 0.16 }, { sx * 1.5, 1.85, 7.15 + Z }, pal.red, "Neon")
	end

	return {
		id = params.id or "getaway_cab_cyber",
		title = params.title or "Getaway Cyber Cab (Style A)",
		parts = parts,
		meta = {
			wheelR = 1.6,
			wheelX = 3.15,
			wheelAxlesZ = { -5.0, 3.4, 6.6 },
			frontWheelZ = -5.0,
			rearAxlesZ = { 3.4, 6.6 },
			rearBogieZ = 5.0,
			wheelBase = 10.0,
			cabLength = 16.77,
			chassisLength = 16.0,
			seatY = 4.20,
			seatZ = -2.25,
			hitchZ = 4.80,
			hitchY = 3.075,
			rearBedTopY = 2.55,
			rearBumperZ = 8.20,
		},
	}
end

-- Tactical neon heist-cage trailer centered at local z = 0, ground y = 0, front -Z.
-- Static CargoCrate boxes omitted so real dynamic stolen influencers and crates load inside.
function G.buildTrailer(params)
	params = params or {}
	local pal = palette(params)
	local len = math.max(8.0, tonumber(params.trailerLen) or 11.5)
	local halfLen = len / 2
	local t = math.max(0, math.min(1, (len - 11.5) / (17.2 - 11.5)))

	local kingpinZ = rd(-halfLen + 0.55 + 0.65 * t)
	local wheelRearZ = rd(halfLen - (1.65 + 0.35 * t))
	local wheelFrontZ = rd(wheelRearZ - 3.20)
	local wheelMidZ = rd((wheelFrontZ + wheelRearZ) / 2)
	local legZ = rd(math.min(wheelFrontZ - 3.20, kingpinZ + 3.00))

	local uStart = legZ + 0.45
	local uEnd = halfLen - 0.65
	local uLen = rd(math.max(1.0, uEnd - uStart))
	local uCenter = rd((uStart + uEnd) / 2)

	local parts = {}
	local P = makeAdder(parts)

	-- 1. TRAILER WHEELS (4 wheels on 2 tandem axles)
	for _, ax in ipairs({ { tag = "TlF", z = wheelFrontZ }, { tag = "TlR", z = wheelRearZ } }) do
		for _, sx in ipairs({ -1, 1 }) do
			local x, y, z = sx * 3.15, 1.6, ax.z
			local tag = ax.tag .. (sx > 0 and "L" or "R")
			P("Tyre" .. tag, "Cylinder", { 1.25, 3.2, 3.2 }, { x, y, z }, pal.dark, "Rubber", nil, nil, "wheel")
			P("RimCyan" .. tag, "Cylinder", { 0.14, 2.2, 2.2 }, { sx * 3.74, y, z }, pal.cyan, "Neon", nil, nil, "wheel")
			P("RimPlate" .. tag, "Cylinder", { 0.18, 1.6, 1.6 }, { sx * 3.76, y, z }, pal.silver, "Metal", nil, nil, "wheel")
		end
	end

	-- 2. FLATBED DECK, KINGPIN, UNDERFRAME & FENDERS
	P("TrailerDeck", "Block", { 6.8, 0.75, len }, { 0, 3.85, 0 }, pal.graphite, "DiamondPlate")
	P("TrailerKingpin", "Cylinder", { 0.65, 0.9, 0.9 }, { 0, 3.15, kingpinZ }, pal.silver, "Metal", { 0, 0, 90 })
	P("TrailerUnderFrame", "Block", { 3.6, 0.65, uLen }, { 0, 3.15, uCenter }, pal.steel, "Metal")
	for _, sx in ipairs({ -1, 1 }) do
		local sd = sx > 0 and "L" or "R"
		P("LandingLeg" .. sd, "Block", { 0.4, 1.9, 0.4 }, { sx * 2.1, 2.3, legZ }, pal.steel, "Metal")
		P("TrailerFender" .. sd, "Block", { 1.65, 0.36, 6.4 }, { sx * 3.05, 3.42, wheelMidZ }, pal.graphite, "SmoothPlastic")
		P("Taillight" .. sd, "Block", { 1.1, 0.42, 0.18 }, { sx * 2.55, 3.85, rd(halfLen + 0.05) }, pal.red, "Neon")
	end

	-- 3. STRUCTURAL DARK-GRAPHITE CAGE FRAME
	local postHalf = rd(halfLen - 0.25)
	local postZ = {}
	for i = 0, 3 do
		postZ[i + 1] = rd(-postHalf + (2 * postHalf) * (i / 3))
	end
	for _, sx in ipairs({ -1, 1 }) do
		local sd = sx > 0 and "L" or "R"
		for i, pz in ipairs(postZ) do
			P("CagePost" .. sd .. i, "Block", { 0.44, 4.95, 0.44 }, { sx * 3.18, 6.7, pz }, pal.steel, "Metal")
		end
		P("CageTopRail" .. sd, "Block", { 0.46, 0.44, rd(len - 0.05) }, { sx * 3.18, 9.18, 0 }, pal.steel, "Metal")
	end
	for i, pz in ipairs(postZ) do
		P("CageCrossBeam" .. i, "Block", { 6.8, 0.44, 0.44 }, { 0, 9.18, pz }, pal.steel, "Metal")
	end

	-- 4. GLOWING CYAN NEON HEIST-CAGE LASER BARS
	local laserLen = rd(len - 0.90)
	for _, sx in ipairs({ -1, 1 }) do
		local sd = sx > 0 and "L" or "R"
		for j, ry in ipairs({ 5.3, 6.7, 8.1 }) do
			P("CageLaserSide" .. sd .. j, "Cylinder", { laserLen, 0.20, 0.20 }, { sx * 3.18, ry, 0 }, pal.cyan, "Neon", { 0, 90, 0 })
		end
	end
	for i, rx in ipairs({ -1.5, 1.5 }) do
		P("CageLaserFront" .. i, "Cylinder", { 4.6, 0.20, 0.20 }, { rx, 6.7, -postHalf }, pal.cyan, "Neon", { 0, 0, 90 })
		P("CageLaserRoof" .. i, "Cylinder", { laserLen, 0.20, 0.20 }, { rx, 9.18, 0 }, pal.cyan, "Neon", { 0, 90, 0 })
	end

	-- 5. WIDE REAR LOADING RAMP / TAILGATE + GLOWING LOCK BAR
	P("RearRampGate", "Block", { 6.0, 3.2, 0.34 }, { 0, 5.75, rd(halfLen - 0.15) }, pal.steel, "DiamondPlate", { -12, 0, 0 })
	P("RearGateNeonLock", "Block", { 4.8, 0.24, 0.16 }, { 0, 7.2, rd(halfLen - 0.35) }, pal.cyan, "Neon")

	return {
		id = params.id or "getaway_trailer_cyber",
		title = params.title or "Getaway Cyber Trailer (Style A)",
		parts = parts,
		meta = {
			deckTopY = 4.225,
			deckW = 6.8,
			interiorW = 5.92,
			trailerLen = len,
			wheelR = 1.6,
			wheelX = 3.15,
			wheelZ = wheelMidZ,
			wheelAxlesZ = { wheelFrontZ, wheelRearZ },
			kingpinZ = kingpinZ,
			kingpinY = 2.825,
			cageTopY = 9.40,
			cageClearTopY = 8.96,
		},
	}
end

-- Combined cab + trailer preview (default trailerLen = 17.2 matching Stage 2 rig proportions)
function G.build(params)
	params = params or {}
	local cab = G.buildCab(params)
	local trailerParams = {}
	for k, v in pairs(params) do
		trailerParams[k] = v
	end
	trailerParams.trailerLen = params.trailerLen or 17.2
	local trailer = G.buildTrailer(trailerParams)

	local zOff = cab.meta.hitchZ - trailer.meta.kingpinZ
	local parts = {}
	for _, p in ipairs(cab.parts) do
		table.insert(parts, p)
	end
	for _, p in ipairs(trailer.parts) do
		local q = {}
		for k, v in pairs(p) do
			q[k] = v
		end
		q.p = { p.p[1], p.p[2], rd(p.p[3] + zOff) }
		table.insert(parts, q)
	end

	return {
		id = params.id or "getaway_cyber",
		title = params.title or "Getaway Truck + Trailer (Style A Cyber)",
		parts = parts,
		meta = {
			cab = cab.meta,
			trailer = trailer.meta,
			trailerOffsetZ = zOff,
		},
	}
end

G.samples = {
	{ id = "getaway_cyber", title = "Getaway Truck + Trailer (Style A Cyber)" },
}

return G
