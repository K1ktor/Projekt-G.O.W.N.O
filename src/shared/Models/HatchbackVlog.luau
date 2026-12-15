-- Vlog Hatchback, variant C "Vlog-mobile": compact hatch turned into a rolling content studio.
local G = {}

local function hex2rgb(h)
	h = h:gsub("#", "")
	return tonumber(h:sub(1, 2), 16), tonumber(h:sub(3, 4), 16), tonumber(h:sub(5, 6), 16)
end
local function rgb2hex(r, g, b)
	local function cl(v) return math.max(0, math.min(255, math.floor(v + 0.5))) end
	return string.format("#%02x%02x%02x", cl(r), cl(g), cl(b))
end
local function shade(h, k) -- k<1 darker, k>1 lighter (towards white)
	local r, g, b = hex2rgb(h)
	if k <= 1 then return rgb2hex(r * k, g * k, b * k) end
	local t = k - 1
	return rgb2hex(r + (255 - r) * t, g + (255 - g) * t, b + (255 - b) * t)
end

function G.build(params)
	local body = params.color or "#E63C3C"
	local acc = params.accent or "#FFD23F"
	local dark = "#23232b"
	local trim = "#3a3a44"
	local glass = "#9fd8ff"
	local parts = {}
	local function P(t) t.g = t.g or "body"; t.m = t.m or "SmoothPlastic"; table.insert(parts, t) end
	-- box helper from min/max
	local function B(n, x0, x1, y0, y1, z0, z1, c, m, extra)
		local t = { n = n, size = { x1 - x0, y1 - y0, z1 - z0 }, p = { (x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2 }, c = c, m = m }
		if extra then for k, v in pairs(extra) do t[k] = v end end
		P(t)
	end

	-- WHEELS ----------------------------------------------------------------
	for _, wx in ipairs({ 3.0, -3.0 }) do
		for _, wz in ipairs({ -3.4, 3.4 }) do
			local tag = (wz < 0 and "F" or "R") .. (wx > 0 and "L" or "R")
			P({ n = "Tyre" .. tag, s = "Cylinder", size = { 1.1, 2.8, 2.8 }, p = { wx, 1.4, wz }, c = "#1c1c20", m = "Plastic", g = "wheel" })
			P({ n = "Rim" .. tag, s = "Cylinder", size = { 1.16, 1.8, 1.8 }, p = { wx, 1.4, wz }, c = acc, m = "SmoothPlastic", g = "wheel" })
			P({ n = "Hub" .. tag, s = "Cylinder", size = { 1.24, 0.6, 0.6 }, p = { wx, 1.4, wz }, c = "#f4f4f4", m = "Metal", g = "wheel" })
		end
	end

	-- LOWER BODY ------------------------------------------------------------
	local TOP = 3.6
	B("CoreBody", -2.3, 2.3, 0.6, TOP, -6.0, 6.0, body)
	B("NoseBody", -3.4, 3.4, 0.6, TOP, -6.0, -4.95, body)
	B("TailBody", -3.4, 3.4, 0.6, TOP, 4.95, 6.0, body)
	for _, sgn in ipairs({ 1, -1 }) do
		local x0, x1 = 2.3, 3.4
		if sgn < 0 then x0, x1 = -3.4, -2.3 end
		local sd = sgn > 0 and "L" or "R"
		B("DoorSill" .. sd, x0, x1, 0.6, TOP, -1.85, 1.85, body)
		B("ArchF" .. sd, x0, x1, 3.1, TOP, -4.95, -1.85, body)
		B("ArchR" .. sd, x0, x1, 3.1, TOP, 1.85, 4.95, body)
		-- wrap stripe running the full length at the shoulder
		B("WrapStripe" .. sd, sgn * 3.4 - 0.04, sgn * 3.4 + 0.04, 3.2, 3.45, -6.0, 6.0, acc, "Neon")
		-- side mirror
		B("Mirror" .. sd, sgn * 3.15 - 0.3, sgn * 3.15 + 0.3, 3.9, 4.35, -0.9, -0.4, body)
	end
	-- twin wrap stripes over the hood
	B("HoodStripeL", 0.35, 0.85, TOP, TOP + 0.04, -6.0, -2.75, acc)
	B("HoodStripeR", -0.85, -0.35, TOP, TOP + 0.04, -6.0, -2.75, acc)
	-- nose / tail details
	B("Bumper_F", -3.45, 3.45, 0.45, 1.25, -6.35, -5.9, trim)
	B("Bumper_R", -3.45, 3.45, 0.45, 1.25, 5.9, 6.35, trim)
	B("Grille", -1.3, 1.3, 1.6, 2.4, -6.08, -5.98, dark)
	for _, sgn in ipairs({ 1, -1 }) do
		local sd = sgn > 0 and "L" or "R"
		P({ n = "Headlight" .. sd, size = { 1.3, 0.55, 0.1 }, p = { sgn * 2.35, 2.85, -6.03 }, c = "#fff6cf", m = "Neon" })
		P({ n = "Taillight" .. sd, size = { 1.2, 0.5, 0.1 }, p = { sgn * 2.4, 2.85, 6.03 }, c = "#ff2a3c", m = "Neon" })
	end

	-- CABIN ----------------------------------------------------------------
	P({ n = "Windshield", s = "Wedge", size = { 5.8, 3.0, 2.2 }, p = { 0, 5.1, -1.7 }, c = glass, m = "Glass", t = 0.55 })
	P({ n = "HatchGlass", s = "Wedge", size = { 5.8, 3.0, 2.0 }, p = { 0, 5.1, 4.6 }, r = { 0, 180, 0 }, c = glass, m = "Glass", t = 0.55 })
	B("Roof", -3.0, 3.0, 6.6, 7.0, -0.75, 3.75, body)
	B("Spoiler", -2.9, 2.9, 6.85, 7.15, 3.5, 4.3, acc)
	for _, sgn in ipairs({ 1, -1 }) do
		local sd = sgn > 0 and "L" or "R"
		B("SideGlass" .. sd, sgn * 2.88 - 0.06, sgn * 2.88 + 0.06, TOP, 6.6, -0.6, 3.6, glass, "Glass", { t = 0.55 })
		-- A pillar along windshield slope (53.7 deg)
		P({ n = "APillar" .. sd, size = { 0.26, 0.26, 3.75 }, p = { sgn * 2.92, 5.1, -1.7 }, r = { -53.7, 0, 0 }, c = body })
		P({ n = "CPillar" .. sd, size = { 0.26, 0.26, 3.6 }, p = { sgn * 2.92, 5.1, 4.6 }, r = { 56.3, 0, 0 }, c = body })
	end

	-- INTERIOR -------------------------------------------------------------
	B("SeatBase", -0.9, 0.9, 2.4, 2.9, 0.0, 1.7, dark, "Fabric")
	B("SeatBack", -0.9, 0.9, 2.9, 5.2, 1.6, 2.0, dark, "Fabric")
	B("Dash", -2.7, 2.7, TOP, 4.1, -2.3, -1.3, dark)
	P({ n = "SteeringWheel", s = "Cylinder", size = { 0.15, 1.1, 1.1 }, p = { 0, 4.5, -0.75 }, r = { 0, 90, 30 }, c = trim })
	B("PhoneScreen", 0.85, 1.55, 4.1, 5.3, -1.38, -1.28, "#2ee6ff", "Neon")

	-- HOOD MIC -------------------------------------------------------------
	P({ n = "MicStand", s = "Cylinder", size = { 1.0, 0.16, 0.16 }, p = { -1.7, 4.1, -4.6 }, r = { 0, 0, 90 }, c = trim, m = "Metal" })
	P({ n = "MicFoam", s = "Ellipsoid", size = { 0.55, 0.8, 0.55 }, p = { -1.7, 4.85, -4.6 }, c = "#2b2b33", m = "Fabric" })

	-- STICKERS (fictional shapes) ------------------------------------------
	local function play(sd, sgn, zc, yc, h, d, col)
		local x = sgn * 3.43
		P({ n = "PlayStkTop" .. sd, s = "Wedge", size = { 0.06, h / 2, d }, p = { x, yc + h / 4, zc }, c = col })
		P({ n = "PlayStkBot" .. sd, s = "Wedge", size = { 0.06, h / 2, d }, p = { x, yc - h / 4, zc }, r = { 0, 0, 180 }, c = col })
	end
	local function heart(sd, sgn, zc, yc, col)
		local x = sgn * 3.43
		P({ n = "HeartL" .. sd, s = "Cylinder", size = { 0.06, 0.62, 0.62 }, p = { x, yc + 0.18, zc - 0.22 }, c = col })
		P({ n = "HeartR" .. sd, s = "Cylinder", size = { 0.06, 0.62, 0.62 }, p = { x, yc + 0.18, zc + 0.22 }, c = col })
		P({ n = "HeartTip" .. sd, size = { 0.05, 0.62, 0.62 }, p = { x, yc - 0.06, zc }, r = { 45, 0, 0 }, c = col })
	end
	local function star(sd, sgn, zc, yc, col)
		local x = sgn * 3.43
		P({ n = "StarA" .. sd, size = { 0.06, 0.8, 0.8 }, p = { x, yc, zc }, c = col })
		P({ n = "StarB" .. sd, size = { 0.05, 0.8, 0.8 }, p = { x, yc, zc }, r = { 45, 0, 0 }, c = col })
	end
	play("L", 1, -0.8, 1.95, 1.5, 1.3, "#ffffff")
	heart("L", 1, 1.0, 1.85, "#ff4f8b")
	star("R", -1, -0.8, 1.9, "#ffe100")
	play("R", -1, 0.9, 1.95, 1.5, 1.3, "#ffffff")

	-- ROOF STUDIO -----------------------------------------------------------
	for _, sgn in ipairs({ 1, -1 }) do
		B("RackRail" .. (sgn > 0 and "L" or "R"), sgn * 2.45 - 0.1, sgn * 2.45 + 0.1, 7.0, 7.2, -0.6, 3.6, trim, "Metal")
	end
	B("CrossbarF", -2.6, 2.6, 7.2, 7.35, -0.35, -0.05, trim, "Metal")
	B("CrossbarR", -2.6, 2.6, 7.2, 7.35, 2.85, 3.15, trim, "Metal")
	-- LIVE box sign
	local SY, SZ = 7.95, -0.2
	B("LiveBox", -2.1, 2.1, 7.35, 8.55, SZ - 0.25, SZ + 0.25, "#16161c")
	local FZ = SZ - 0.29 -- front face of letters
	local neon = "#ff2f6d"
	local function L(n, u, y, w, h, rz)
		-- u = viewer-left->right coordinate seen from the front (x = -u)
		P({ n = n, size = { w, h, 0.08 }, p = { -u, SY + y, FZ }, r = rz and { 0, 0, rz } or nil, c = neon, m = "Neon" })
	end
	-- L
	L("Neon_L1", -1.58, 0, 0.12, 0.8)
	L("Neon_L2", -1.4, -0.34, 0.48, 0.12)
	-- I
	L("Neon_I", -0.85, 0, 0.12, 0.8)
	-- V
	L("Neon_V1", -0.22, 0, 0.12, 0.85, -19)
	L("Neon_V2", 0.06, 0, 0.12, 0.85, 19)
	-- E
	L("Neon_E1", 0.6, 0, 0.12, 0.8)
	L("Neon_E2", 0.82, 0.34, 0.44, 0.12)
	L("Neon_E3", 0.79, 0, 0.38, 0.12)
	L("Neon_E4", 0.82, -0.34, 0.44, 0.12)
	-- REC dot
	P({ n = "RecDot", s = "Cylinder", size = { 0.08, 0.32, 0.32 }, p = { -1.65, SY, FZ }, r = { 0, 90, 0 }, c = "#ff1e1e", m = "Neon" })

	-- Ring light on the rear crossbar
	local RC = { 0, 8.75, 3.0 }
	local R = 0.95
	P({ n = "RingPost", s = "Cylinder", size = { 0.5, 0.16, 0.16 }, p = { 0, 7.55, 3.0 }, r = { 0, 0, 90 }, c = trim, m = "Metal" })
	for i = 0, 7 do
		local a = math.rad(i * 45)
		P({ n = "RingSeg" .. i, size = { 2 * R * math.sin(math.rad(22.5)) + 0.12, 0.2, 0.2 },
			p = { RC[1] + R * math.cos(a), RC[2] + R * math.sin(a), RC[3] }, r = { 0, 0, i * 45 + 90 }, c = "#fffbe8", m = "Neon" })
	end

	-- Camera gimbal arm reaching over the windshield, filming the driver
	P({ n = "GimbalPost", s = "Cylinder", size = { 1.6, 0.18, 0.18 }, p = { 2.45, 7.95, 1.2 }, r = { 0, 0, 90 }, c = trim, m = "Metal" })
	B("GimbalArm", 2.36, 2.54, 8.66, 8.84, -2.6, 1.3, trim, "Metal")
	B("GimbalYoke", 2.36, 2.54, 8.2, 8.75, -2.6, -2.42, trim, "Metal")
	B("CameraBody", 2.15, 2.75, 7.7, 8.2, -2.9, -2.1, dark)
	P({ n = "CameraLens", s = "Cylinder", size = { 0.4, 0.38, 0.38 }, p = { 2.45, 7.95, -1.9 }, r = { 0, 90, 0 }, c = "#101018", m = "Glass" })

	return { id = params.id, title = "Vlog Hatchback", parts = parts }
end

G.samples = {
	{ id = "hatch_red", color = "#E63C3C", accent = "#FFD23F" },
	{ id = "hatch_mint", color = "#35CFAE", accent = "#FF4FA3" },
	{ id = "hatch_purple", color = "#7B4BFF", accent = "#3CF0FF" },
}

return G
