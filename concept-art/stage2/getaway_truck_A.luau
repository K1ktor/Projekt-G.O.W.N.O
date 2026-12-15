-- Getaway Truck + Trailer — Style A "Tactical Neon Heist Rig" (Stage 2 pure-Luau PartSpec)
-- Ground at y = 0, front faces -Z.
-- Wheels tagged g = "wheel" (10 wheels total: 6 on tractor, 4 on trailer, WheelR = 1.6 at y = 1.6).
local G = {}

function G.build(params)
	params = params or {}
	local graphite = params.graphite or "#2b313c"
	local steel = params.steel or "#1b1f27"
	local gunmetal = "#525b6b"
	local silver = "#8c96a6"
	local dark = "#111419"
	local cyan = params.cyan or "#00e8ff"
	local cyanDim = "#1da8cc"
	local glass = "#1a2e42"
	local red = "#ff243c"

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
		if r then q.r = r end
		if t then q.t = t end
		table.insert(parts, q)
		return q
	end

	-- 1. WHEELS (g = "wheel", WheelR = 1.6 -> y = 1.6, x = +-3.15)
	local axles = {
		{ tag = "TrF", z = -6.0 },
		{ tag = "TrM", z = 2.4 },
		{ tag = "TrR", z = 5.6 },
		{ tag = "TlF", z = 14.6 },
		{ tag = "TlR", z = 17.8 },
	}
	for _, ax in ipairs(axles) do
		for _, sx in ipairs({ -1, 1 }) do
			local x, y, z = sx * 3.15, 1.6, ax.z
			local tag = ax.tag .. (sx > 0 and "L" or "R")
			P("Tyre" .. tag, "Cylinder", { 1.25, 3.2, 3.2 }, { x, y, z }, dark, "Rubber", nil, nil, "wheel")
			P("RimCyan" .. tag, "Cylinder", { 0.14, 2.2, 2.2 }, { sx * 3.74, y, z }, cyan, "Neon", nil, nil, "wheel")
			P("RimPlate" .. tag, "Cylinder", { 0.18, 1.6, 1.6 }, { sx * 3.76, y, z }, silver, "Metal", nil, nil, "wheel")
		end
	end

	-- 2. SEMI TRACTOR CHASSIS, FRONT BUMPER & ARMORED GRILLE
	P("ChassisFrame", "Block", { 3.6, 0.85, 16.0 }, { 0, 1.75, -1.0 }, steel, "Metal")
	P("FrontBumper", "Block", { 7.4, 1.2, 1.25 }, { 0, 1.35, -8.75 }, steel, "Metal")
	P("FrontBumperSkid", "Block", { 3.2, 0.55, 0.24 }, { 0, 1.15, -9.42 }, graphite, "Metal")
	P("HoodMain", "Block", { 4.8, 2.3, 4.4 }, { 0, 3.15, -6.4 }, graphite, "SmoothPlastic")
	P("HoodSlant", "Wedge", { 4.76, 0.55, 4.2 }, { 0, 4.55, -6.3 }, graphite, "SmoothPlastic")
	P("HoodScoop", "Block", { 2.1, 0.36, 1.6 }, { 0, 4.72, -5.6 }, steel, "Metal")
	P("GrilleFrame", "Block", { 3.7, 2.15, 0.28 }, { 0, 3.05, -8.65 }, dark, "Metal")
	for i = 1, 3 do
		P("GrilleSlat" .. i, "Block", { 3.1, 0.20, 0.18 }, { 0, 2.0 + i * 0.5, -8.82 }, graphite, "Metal")
	end

	for _, sx in ipairs({ -1, 1 }) do
		local sd = sx > 0 and "L" or "R"
		P("BumperPlate" .. sd, "Block", { 1.6, 0.72, 0.22 }, { sx * 2.6, 1.35, -9.40 }, cyanDim, "SmoothPlastic")
		P("Headlight" .. sd, "Block", { 1.2, 0.44, 0.16 }, { sx * 2.55, 2.25, -8.76 }, cyan, "Neon")
		P("FrontFender" .. sd, "Block", { 1.65, 0.42, 3.3 }, { sx * 3.05, 3.45, -6.0 }, graphite, "SmoothPlastic")
		-- Sleek outer edge trim instead of covering the entire fender top
		P("FrontFenderTrim" .. sd, "Block", { 0.14, 0.14, 3.36 }, { sx * 3.85, 3.56, -6.0 }, cyan, "Neon")
		P("StepPlate" .. sd, "Block", { 1.2, 0.35, 2.1 }, { sx * 3.05, 1.45, -3.1 }, steel, "Metal")
		P("FuelTank" .. sd, "Cylinder", { 2.4, 1.25, 1.25 }, { sx * 2.75, 1.7, -1.6 }, graphite, "Metal", { 0, 90, 0 })
		P("TankStrap" .. sd, "Cylinder", { 0.28, 1.32, 1.32 }, { sx * 2.75, 1.7, -1.6 }, cyan, "Neon", { 0, 90, 0 })
	end

	-- 3. ARMORED CAB, SLEEPER, LIGHTBAR & DUAL EXHAUST STACKS
	P("CabLower", "Block", { 5.8, 2.6, 4.8 }, { 0, 3.5, -1.8 }, graphite, "SmoothPlastic")
	P("Windshield", "Block", { 5.3, 1.75, 0.2 }, { 0, 5.55, -4.18 }, glass, "Glass", nil, 0.4)
	P("WindshieldDivider", "Block", { 0.22, 1.8, 0.28 }, { 0, 5.55, -4.20 }, steel, "Metal")
	P("CabSleeperRear", "Block", { 5.8, 2.3, 3.2 }, { 0, 5.85, -1.0 }, graphite, "SmoothPlastic")
	P("CabVisor", "Block", { 6.0, 0.42, 0.85 }, { 0, 6.65, -4.45 }, steel, "Metal")
	P("VisorLightbar", "Block", { 4.8, 0.18, 0.16 }, { 0, 6.68, -4.90 }, cyan, "Neon")
	P("SleeperCap", "Block", { 5.4, 1.25, 3.2 }, { 0, 7.55, -1.0 }, graphite, "SmoothPlastic")
	P("SleeperFairing", "Wedge", { 5.4, 1.25, 1.45 }, { 0, 7.55, -3.32 }, graphite, "SmoothPlastic")

	for _, sx in ipairs({ -1, 1 }) do
		local sd = sx > 0 and "L" or "R"
		P("CabWindow" .. sd, "Block", { 0.14, 1.5, 1.8 }, { sx * 2.91, 5.55, -3.1 }, glass, "Glass", nil, 0.4)
		P("CabMirror" .. sd, "Block", { 0.45, 0.95, 0.32 }, { sx * 3.35, 5.35, -3.8 }, dark, "SmoothPlastic")
		P("RoofPod" .. sd, "Block", { 0.75, 0.32, 0.65 }, { sx * 1.65, 6.98, -4.15 }, cyan, "Neon")
		P("SleeperAccent" .. sd, "Block", { 0.08, 0.35, 2.6 }, { sx * 2.95, 5.45, -1.1 }, cyan, "Neon")
		-- Upright cylinder exhaust stack (r={0,0,90})
		P("ExhaustStack" .. sd, "Cylinder", { 6.4, 0.46, 0.46 }, { sx * 3.05, 6.0, 0.75 }, gunmetal, "Metal", { 0, 0, 90 })
		P("ExhaustTip" .. sd, "Cylinder", { 0.45, 0.50, 0.50 }, { sx * 3.05, 9.25, 0.75 }, cyan, "Neon", { 0, 0, 90 })
	end

	-- 4. REAR TRACTOR DECK, FIFTH-WHEEL HITCH & FENDERS
	P("TractorRearBed", "Block", { 4.4, 0.4, 6.4 }, { 0, 2.35, 4.0 }, steel, "Metal")
	P("FifthWheelPlate", "Cylinder", { 0.45, 3.4, 3.4 }, { 0, 2.85, 3.8 }, dark, "Metal", { 0, 0, 90 })
	for _, sx in ipairs({ -1, 1 }) do
		local sd = sx > 0 and "L" or "R"
		P("RearFenderDeck" .. sd, "Block", { 1.65, 0.36, 6.4 }, { sx * 3.05, 3.42, 4.0 }, graphite, "SmoothPlastic")
		P("TractorTaillight" .. sd, "Block", { 0.8, 0.32, 0.16 }, { sx * 1.5, 1.85, 7.15 }, red, "Neon")
	end

	-- 5. LONG FLATBED CARGO TRAILER WITH HEIST-CAGE SECURITY RAILS
	P("TrailerDeck", "Block", { 6.8, 0.75, 17.2 }, { 0, 3.85, 11.2 }, graphite, "DiamondPlate")
	P("TrailerKingpin", "Cylinder", { 0.65, 0.9, 0.9 }, { 0, 3.15, 3.8 }, silver, "Metal", { 0, 0, 90 })
	P("TrailerUnderFrame", "Block", { 3.6, 0.65, 10.6 }, { 0, 3.15, 13.8 }, steel, "Metal")
	for _, sx in ipairs({ -1, 1 }) do
		local sd = sx > 0 and "L" or "R"
		P("LandingLeg" .. sd, "Block", { 0.4, 1.9, 0.4 }, { sx * 2.1, 2.3, 6.8 }, steel, "Metal")
		P("TrailerFender" .. sd, "Block", { 1.65, 0.36, 6.4 }, { sx * 3.05, 3.42, 16.2 }, graphite, "SmoothPlastic")
		P("Taillight" .. sd, "Block", { 1.1, 0.42, 0.18 }, { sx * 2.55, 3.85, 19.85 }, red, "Neon")
	end

	-- Structural dark-graphite cage frame (3 bays per side)
	local postZ = { 2.85, 8.4, 13.95, 19.55 }
	for _, sx in ipairs({ -1, 1 }) do
		local sd = sx > 0 and "L" or "R"
		for i, pz in ipairs(postZ) do
			P("CagePost" .. sd .. i, "Block", { 0.44, 4.95, 0.44 }, { sx * 3.18, 6.7, pz }, steel, "Metal")
		end
		P("CageTopRail" .. sd, "Block", { 0.46, 0.44, 17.15 }, { sx * 3.18, 9.18, 11.2 }, steel, "Metal")
	end
	for i, pz in ipairs(postZ) do
		P("CageCrossBeam" .. i, "Block", { 6.8, 0.44, 0.44 }, { 0, 9.18, pz }, steel, "Metal")
	end

	-- Glowing cyan neon heist-cage laser bars (kept crisp and within 120-part budget)
	for _, sx in ipairs({ -1, 1 }) do
		local sd = sx > 0 and "L" or "R"
		for j, ry in ipairs({ 5.3, 6.7, 8.1 }) do
			P("CageLaserSide" .. sd .. j, "Cylinder", { 16.3, 0.20, 0.20 }, { sx * 3.18, ry, 11.2 }, cyan, "Neon", { 0, 90, 0 })
		end
	end
	for i, rx in ipairs({ -1.5, 1.5 }) do
		P("CageLaserFront" .. i, "Cylinder", { 4.6, 0.20, 0.20 }, { rx, 6.7, 2.85 }, cyan, "Neon", { 0, 0, 90 })
		P("CageLaserRoof" .. i, "Cylinder", { 16.3, 0.20, 0.20 }, { rx, 9.18, 11.2 }, cyan, "Neon", { 0, 90, 0 })
	end

	-- Wide rear loading ramp / tailgate + glowing lock bar
	P("RearRampGate", "Block", { 6.0, 3.2, 0.34 }, { 0, 5.75, 19.65 }, steel, "DiamondPlate", { -12, 0, 0 })
	P("RearGateNeonLock", "Block", { 4.8, 0.24, 0.16 }, { 0, 7.2, 19.45 }, cyan, "Neon")

	-- Tactical heist cargo crates locked inside the trailer
	P("HeistCrate1", "Block", { 2.8, 2.2, 2.8 }, { 0, 5.32, 8.6 }, graphite, "Metal")
	P("HeistCrate1Glow", "Block", { 2.92, 0.22, 2.92 }, { 0, 5.5, 8.6 }, cyan, "Neon")
	P("HeistCrate2", "Block", { 3.2, 2.6, 3.2 }, { 0, 5.52, 14.1 }, graphite, "Metal")
	P("HeistCrate2Glow", "Block", { 3.32, 0.24, 3.32 }, { 0, 5.75, 14.1 }, cyan, "Neon")

	return {
		id = params.id or "getaway_cyber",
		title = params.title or "Getaway Truck + Trailer (Style A Cyber)",
		parts = parts,
	}
end

G.samples = {
	{ id = "getaway_cyber", title = "Getaway Truck + Trailer (Style A Cyber)" },
}

return G
