-- Crate generator, variant C: "Influencer PR package"
local G = {}

local function clamp(x, a, b) if x < a then return a elseif x > b then return b end return x end
local function hex2rgb(h)
	h = h:gsub("#", "")
	return tonumber(h:sub(1, 2), 16), tonumber(h:sub(3, 4), 16), tonumber(h:sub(5, 6), 16)
end
local function rgb2hex(r, g, b)
	return string.format("#%02X%02X%02X", clamp(math.floor(r + 0.5), 0, 255), clamp(math.floor(g + 0.5), 0, 255), clamp(math.floor(b + 0.5), 0, 255))
end
local function mix(a, b, t)
	local r1, g1, b1 = hex2rgb(a)
	local r2, g2, b2 = hex2rgb(b)
	return rgb2hex(r1 + (r2 - r1) * t, g1 + (g2 - g1) * t, b1 + (b2 - b1) * t)
end
local function darken(c, t) return mix(c, "#000000", t) end
local function lighten(c, t) return mix(c, "#FFFFFF", t) end
local function lum(c) local r, g, b = hex2rgb(c) return (0.3 * r + 0.59 * g + 0.11 * b) / 255 end

local function has(tags, t)
	for _, v in ipairs(tags or {}) do if v == t then return true end end
	return false
end

-- deterministic rng from id
local function rng(seed)
	local s = 0
	for i = 1, #seed do s = (s * 31 + seed:byte(i)) % 2147483647 end
	return function()
		s = (s * 1103515245 + 12345) % 2147483648
		return s / 2147483648
	end
end

function G.build(params)
	local id, order, col = params.id, params.order or 1, params.color or "#AA8250"
	local tags = params.tags or {}
	local brainrot, block, space, parody = has(tags, "brainrot"), has(tags, "block"), has(tags, "space"), has(tags, "parody")
	local R = rng(id)
	local parts = {}
	local function add(p)
		if #parts >= 45 then return end
		p.size = { p.size[1], p.size[2], p.size[3] }
		table.insert(parts, p)
	end

	local tier = order <= 2 and "ship" or order <= 4 and "gift" or order <= 8 and "neon" or "holo"
	local W = 2.9 + (order - 1) * 0.08 -- 2.9 .. 3.78
	local H = 2.1 + (order - 1) * 0.06 -- body height
	local D = W
	if tier == "ship" then D = W * 0.92 end
	local accent = col
	local dark = lum(col) < 0.12

	---------------------------------------------------------------- helpers
	-- heart facing -Z, centre (x,y,z), size s
	local function heart(nm, x, y, z, s, c, m, g, ry)
		local o = 0.27 * s
		local cr, sr = math.cos(math.rad(ry or 0)), math.sin(math.rad(ry or 0))
		add({ n = nm .. "L", s = "Ball", size = { s * 0.6, s * 0.6, s * 0.6 }, p = { x + o * cr, y + 0.12 * s, z - o * sr }, c = c, m = m, g = g })
		add({ n = nm .. "R", s = "Ball", size = { s * 0.6, s * 0.6, s * 0.6 }, p = { x - o * cr, y + 0.12 * s, z + o * sr }, c = c, m = m, g = g })
		add({ n = nm .. "Tip", size = { s * 0.56, s * 0.56, s * 0.42 }, p = { x, y - 0.1 * s, z }, r = { 0, ry or 0, 45 }, c = c, m = m, g = g })
	end
	local function star(nm, x, y, z, s, c, g)
		add({ n = nm .. "A", size = { s, s, s * 0.2 }, p = { x, y, z }, r = { 0, 0, 0 }, c = c, m = "Neon", g = g })
		add({ n = nm .. "B", size = { s, s, s * 0.2 }, p = { x, y, z }, r = { 0, 0, 45 }, c = c, m = "Neon", g = g })
	end
	-- play seal on the -Z face at plane z0 (rounded rect + triangle)
	local function playSeal(nm, cx, cy, z0, w, h, bg, fg, mbg, mfg, g)
		local rr = h * 0.22
		local th = 0.12
		local z = z0 - th / 2
		add({ n = nm .. "Mid", size = { w - 2 * rr, h, th }, p = { cx, cy, z }, c = bg, m = mbg, g = g })
		add({ n = nm .. "Side", size = { w, h - 2 * rr, th }, p = { cx, cy, z + 0.005 }, c = bg, m = mbg, g = g })
		for _, sx in ipairs({ -1, 1 }) do
			for _, sy in ipairs({ -1, 1 }) do
				add({ n = nm .. "Corner", s = "Cylinder", size = { th, 2 * rr, 2 * rr }, p = { cx + sx * (w / 2 - rr), cy + sy * (h / 2 - rr), z + 0.003 }, r = { 0, 90, 0 }, c = bg, m = mbg, g = g })
			end
		end
		local tw, th2 = h * 0.42, h * 0.25 -- triangle length (x) and half height
		local zt = z0 - th - 0.04
		add({ n = nm .. "TriTop", s = "Wedge", size = { 0.08, th2, tw }, p = { cx, cy + th2 / 2, zt }, r = { 0, 90, 0 }, c = fg, m = mfg, g = g })
		add({ n = nm .. "TriBot", s = "Wedge", size = { 0.08, th2, tw }, p = { cx, cy - th2 / 2, zt }, r = { 0, 90, 180 }, c = fg, m = mfg, g = g })
	end

	---------------------------------------------------------------- body + lid
	local bodyMat, bodyCol, lidCol, lidMat = "SmoothPlastic", col, col, "SmoothPlastic"
	if tier == "ship" then
		bodyMat, lidMat = "Fabric", "Fabric"
		lidCol = lighten(col, 0.06)
	elseif tier == "gift" then
		bodyMat = "SmoothPlastic"
		lidMat = "SmoothPlastic"
		bodyCol = order >= 4 and col or darken(col, 0.05)
		lidCol = lighten(col, 0.25)
	elseif tier == "neon" then
		bodyCol = dark and "#101018" or darken(col, 0.78)
		lidCol = darken(col, 0.7)
		if block then bodyMat = "Slate" lidMat = "Slate" bodyCol = "#3A3A40" lidCol = "#4A4A52" end
		if order == 8 and not block and not brainrot then bodyMat = "Glass" lidMat = "Glass" bodyCol = lighten(col, 0.4) lidCol = lighten(col, 0.55) end
	else -- holo
		bodyMat, lidMat = "Glass", "Glass"
		bodyCol = dark and "#1A0830" or lighten(col, 0.35)
		lidCol = dark and "#2A0E48" or lighten(col, 0.55)
		if parody then bodyMat = "SmoothPlastic" lidMat = "SmoothPlastic" bodyCol = col lidCol = lighten(col, 0.35) end
		if space then bodyCol = darken(col, 0.35) lidCol = col end
		if dark then bodyMat = "SmoothPlastic" lidMat = "SmoothPlastic" bodyCol = "#0A0014" lidCol = "#1C0830" end
	end

	local tilt = 0
	add({ n = "Body", size = { W, H, D }, p = { 0, H / 2, 0 }, c = bodyCol, m = bodyMat, g = "body" })

	local lidT = (tier == "ship") and 0.18 or 0.5
	local lidO = (tier == "ship") and 0 or 0.14
	local lidY = H + lidT / 2
	if tier == "ship" then
		-- two flaps meeting in the middle, taped shut
		add({ n = "FlapL", size = { W / 2 - 0.01, lidT, D }, p = { W / 4, lidY, 0 }, c = lidCol, m = lidMat, g = "lid" })
		add({ n = "FlapR", size = { W / 2 - 0.01, lidT, D }, p = { -W / 4, lidY, 0 }, c = lidCol, m = lidMat, g = "lid" })
	else
		add({ n = "Lid", size = { W + 2 * lidO, lidT, D + 2 * lidO }, p = { 0, lidY + (brainrot and 0.12 or 0), 0 }, r = { 0, brainrot and 6 or 0, brainrot and -5 or 0 }, c = lidCol, m = lidMat, g = "lid" })
	end
	local top = H + lidT

	---------------------------------------------------------------- inner (opening FX)
	local coreCol = dark and "#B060FF" or lighten(col, 0.3)
	add({ n = "InnerCore", s = "Ball", size = { W * 0.55, W * 0.55, W * 0.55 }, p = { 0, H * 0.55, 0 }, c = coreCol, m = "Neon", g = "inner" })
	local nRays = tier == "ship" and 4 or 6
	for i = 1, nRays do
		local a = (i - 1) * 180 / nRays
		add({ n = "BurstRay" .. i, size = { 0.18, H * 0.8, 0.18 }, p = { 0, H * 0.5, 0 }, r = { 0, a, 25 }, c = i % 2 == 0 and "#FFFFFF" or coreCol, m = "Neon", g = "inner" })
	end

	---------------------------------------------------------------- tier dressing
	local zf = -D / 2 -- front plane
	if tier == "ship" then
		local tape = order == 1 and "#D8B878" or "#E8E0C8"
		-- tape across the seam and down front/back
		add({ n = "TapeTop", size = { 0.55, 0.04, D + 0.02 }, p = { 0, top + 0.02, 0 }, c = tape, m = "SmoothPlastic", t = 0.15, g = "lid" })
		add({ n = "TapeFront", size = { 0.55, 0.7, 0.04 }, p = { 0, H - 0.35 + lidT / 2, zf - 0.02 }, c = tape, m = "SmoothPlastic", t = 0.15, g = "body" })
		add({ n = "TapeBack", size = { 0.55, 0.7, 0.04 }, p = { 0, H - 0.35 + lidT / 2, -zf + 0.02 }, c = tape, m = "SmoothPlastic", t = 0.15, g = "body" })
		-- FRAGILE band: red stripe with white blocks
		add({ n = "FragileBand", size = { W + 0.04, 0.32, D + 0.04 }, p = { 0, 0.55, 0 }, c = "#D02828", m = "SmoothPlastic", g = "body" })
		for i = -2, 2 do
			add({ n = "FragileTick", size = { 0.16, 0.2, 0.04 }, p = { i * 0.5, 0.55, zf - 0.04 }, r = { 0, 0, 30 }, c = "#FFFFFF", g = "body" })
		end
		-- shipping label: white card, barcode, address lines, coloured tier stripe
		local lx, ly = W * 0.2, H * 0.55
		add({ n = "Label", size = { 1.05, 0.8, 0.04 }, p = { lx, ly, zf - 0.03 }, c = "#F4F4EE", g = "body" })
		add({ n = "LabelStripe", size = { 1.05, 0.14, 0.04 }, p = { lx, ly + 0.33, zf - 0.05 }, c = order == 1 and "#2A6BD0" or "#28A050", g = "body" })
		for i = 0, 5 do
			local bw = (i % 3 == 0) and 0.07 or 0.04
			add({ n = "Barcode" .. i, size = { bw, 0.28, 0.03 }, p = { lx - 0.32 + i * 0.12, ly - 0.17, zf - 0.06 }, c = "#151515", g = "body" })
		end
		add({ n = "AddrLine1", size = { 0.6, 0.05, 0.03 }, p = { lx - 0.12, ly + 0.12, zf - 0.06 }, c = "#555555", g = "body" })
		add({ n = "AddrLine2", size = { 0.45, 0.05, 0.03 }, p = { lx - 0.2, ly + 0.02, zf - 0.06 }, c = "#555555", g = "body" })
		-- "this side up" arrows on the side (+X / -X)
		for _, sx in ipairs({ 1, -1 }) do
			add({ n = "UpArrowStem", size = { 0.04, 0.45, 0.14 }, p = { sx * (W / 2 + 0.02), H * 0.62, 0 }, c = "#1A1A1A", g = "body" })
			add({ n = "UpArrowHead", s = "Wedge", size = { 0.04, 0.22, 0.18 }, p = { sx * (W / 2 + 0.02), H * 0.62 + 0.32, -0.09 }, c = "#1A1A1A", g = "body" })
			add({ n = "UpArrowHead2", s = "Wedge", size = { 0.04, 0.22, 0.18 }, p = { sx * (W / 2 + 0.02), H * 0.62 + 0.32, 0.09 }, r = { 0, 180, 0 }, c = "#1A1A1A", g = "body" })
		end
		if order >= 2 then
			-- basic: extra cross tape + a little sticker heart
			add({ n = "TapeCross", size = { W + 0.02, 0.04, 0.5 }, p = { 0, top + 0.03, 0 }, c = tape, t = 0.15, g = "lid" })
			heart("Sticker", -W * 0.25, H * 0.5, zf - 0.1, 0.5, "#FF4D8D", "SmoothPlastic", "body")
		end
	elseif tier == "gift" then
		local rib = order >= 4 and "#D0202E" or "#2050C8"
		local rw = 0.5
		-- ribbon bands around body (vertical cross)
		add({ n = "RibbonX", size = { W + 0.06, H - 0.02, rw }, p = { 0, H / 2, 0 }, c = rib, m = "Fabric", g = "body" })
		add({ n = "RibbonZ", size = { rw, H - 0.02, D + 0.06 }, p = { 0, H / 2, 0 }, c = rib, m = "Fabric", g = "body" })
		add({ n = "LidRibbonX", size = { W + 2 * lidO + 0.06, lidT + 0.04, rw }, p = { 0, lidY, 0 }, c = rib, m = "Fabric", g = "lid" })
		add({ n = "LidRibbonZ", size = { rw, lidT + 0.04, D + 2 * lidO + 0.06 }, p = { 0, lidY, 0 }, c = rib, m = "Fabric", g = "lid" })
		-- bow
		local bs = 1.0 + (order - 3) * 0.15
		add({ n = "BowLoopL", s = "Ellipsoid", size = { bs * 1.1, bs * 0.7, bs * 0.45 }, p = { bs * 0.48, top + bs * 0.32, 0 }, r = { 0, 0, 28 }, c = rib, m = "Fabric", g = "lid" })
		add({ n = "BowLoopR", s = "Ellipsoid", size = { bs * 1.1, bs * 0.7, bs * 0.45 }, p = { -bs * 0.48, top + bs * 0.32, 0 }, r = { 0, 0, -28 }, c = rib, m = "Fabric", g = "lid" })
		add({ n = "BowKnot", s = "Ball", size = { bs * 0.45, bs * 0.45, bs * 0.45 }, p = { 0, top + bs * 0.2, 0 }, c = darken(rib, 0.15), m = "Fabric", g = "lid" })
		add({ n = "BowTailL", size = { 0.3, 0.06, bs * 0.8 }, p = { 0.25, top + 0.04, -bs * 0.35 }, r = { 0, 25, 0 }, c = rib, m = "Fabric", g = "lid" })
		add({ n = "BowTailR", size = { 0.3, 0.06, bs * 0.8 }, p = { -0.25, top + 0.04, -bs * 0.35 }, r = { 0, -25, 0 }, c = rib, m = "Fabric", g = "lid" })
		-- gift tag hanging on front (shipping label evolved)
		add({ n = "GiftTag", size = { 0.7, 0.45, 0.05 }, p = { W * 0.3, H * 0.62, zf - 0.06 }, r = { 0, 0, -12 }, c = "#FFFFFF", g = "body" })
		heart("TagHeart", W * 0.3, H * 0.62, zf - 0.12, 0.28, rib, "SmoothPlastic", "body")
		if order >= 4 then
			-- gold: corner studs + sparkle stars
			for _, sx in ipairs({ -1, 1 }) do
				for _, sz in ipairs({ -1, 1 }) do
					add({ n = "CornerStud", s = "Ball", size = { 0.34, 0.34, 0.34 }, p = { sx * W / 2, 0.17, sz * D / 2 }, c = "#FFF3B0", m = "Foil", g = "body" })
				end
			end
			star("Sparkle1", W * 0.65, top + 0.6, -0.3, 0.45, "#FFF6C0", "float")
			star("Sparkle2", -W * 0.6, top + 0.15, 0.4, 0.32, "#FFF6C0", "float")
		end
	else
		-- neon + holo: glossy box with play seal, neon edges
		local edge = accent
		if dark then edge = "#9A3CFF" end
		local edges = { edge, edge, edge, edge }
		if tier == "holo" then
			edges = dark and { "#9A3CFF", "#FF2E9A", "#9A3CFF", "#FF2E9A" } or { "#FF4FD8", "#3CF2FF", "#FFE94A", "#7CFF6A" }
		end
		local k = 1
		for _, sx in ipairs({ -1, 1 }) do
			for _, sz in ipairs({ -1, 1 }) do
				add({ n = "EdgeGlow" .. k, size = { 0.2, H, 0.2 }, p = { sx * (W / 2), H / 2, sz * (D / 2) }, r = { 0, tilt, 0 }, c = edges[k], m = "Neon", g = "body" })
				k += 1
			end
		end
		add({ n = "BaseGlow", size = { W + 0.12, 0.16, D + 0.12 }, p = { 0, 0.08, 0 }, r = { 0, tilt, 0 }, c = edge, m = "Neon", g = "body" })
		add({ n = "LidGlowBand", size = { W + 2 * lidO + 0.04, 0.14, D + 2 * lidO + 0.04 }, p = { 0, H + 0.1, 0 }, r = { 0, tilt, 0 }, c = tier == "holo" and "#FFFFFF" or edge, m = "Neon", g = "lid" })

		-- giant play seal on the front
		local sw, sh = W * 0.62, H * 0.5
		local sealBg = tier == "holo" and (dark and "#FF2E9A" or "#FF2E4E") or "#FF2E4E"
		if brainrot then sealBg = "#7CFF3A" end
		if block then sealBg = "#5AA0FF" end
		if dark then sealBg = "#7A20FF" end
		playSeal("PlaySeal", 0, H * 0.5, zf - (brainrot and 0.08 or 0), sw, sh, sealBg, "#FFFFFF", "SmoothPlastic", "Neon", "body")
		-- lid sticker: little play button on top too (top-tier) / hashtag-ish bars

		-- floating icons
		if tier == "neon" then
			heart("LikeHeart1", W * 0.55, top + 0.9, -0.2, 0.75, "#FF3D7F", "Neon", "float", 15)
			if order >= 6 then heart("LikeHeart2", -W * 0.6, top + 0.45, 0.3, 0.55, "#FF3D7F", "Neon", "float", -15) end
			if order >= 7 then star("NeonStar", -W * 0.15, top + 1.6, 0.2, 0.55, "#FFE94A", "float") end
		else
			-- holo: orbit of hearts / stars / mini play buttons
			heart("OrbitHeart1", W * 0.62, top + 1.0, -0.4, 0.8, "#FF3D7F", "Neon", "float", 20)
			heart("OrbitHeart2", -W * 0.62, top + 1.35, 0.4, 0.65, dark and "#C070FF" or "#FF3D7F", "Neon", "float", -20)
			if not parody then star("OrbitStar1", 0.1, top + 1.85, 0.5, 0.7, "#FFE94A", "float") end
			star("OrbitStar2", -W * 0.55, top + 0.4, -0.7, 0.45, "#FFFFFF", "float")
			-- mini play button floating
			add({ n = "MiniPlayBg", size = { 0.7, 0.5, 0.12 }, p = { W * 0.15, top + 0.55 + 0.0, -D * 0.45 }, c = "#FF2E4E", m = "Neon", g = "float" })
			add({ n = "MiniPlayTri", s = "Wedge", size = { 0.06, 0.13, 0.26 }, p = { W * 0.15, top + 0.615, -D * 0.45 - 0.08 }, r = { 0, 90, 0 }, c = "#FFFFFF", g = "float" })
			add({ n = "MiniPlayTri2", s = "Wedge", size = { 0.06, 0.13, 0.26 }, p = { W * 0.15, top + 0.485, -D * 0.45 - 0.08 }, r = { 0, 90, 180 }, c = "#FFFFFF", g = "float" })
		end
	end

	---------------------------------------------------------------- tag flavour
	if dark and tier == "holo" then
		-- void shards: black crystals with neon tips drifting around
		for i = 1, 3 do
			local a = i * 2.1 + 0.3
			local x, y, z = math.cos(a) * W * 0.6, top + 0.6 + i * 0.35, math.sin(a) * D * 0.55
			add({ n = "VoidShard" .. i, size = { 0.35, 0.8, 0.35 }, p = { x, y, z }, r = { 20 * i, 30 * i, 35 }, c = "#05000A", m = "Glass", g = "float" })
		end
	end
	if brainrot then
		-- googly eyes + tongue on the lid edge, wobbly confetti
		for _, sx in ipairs({ -1, 1 }) do
			add({ n = "GooglyEye", s = "Ball", size = { 0.75, 0.75, 0.75 }, p = { sx * W * 0.26, H * 0.88, zf - 0.1 }, c = "#FFFFFF", g = "body" })
			add({ n = "GooglyPupil", s = "Ball", size = { 0.34, 0.34, 0.34 }, p = { sx * W * 0.26 + (sx > 0 and 0.12 or -0.1), H * 0.88 - 0.12, zf - 0.4 }, c = "#111111", g = "body" })
		end
		add({ n = "Tongue", s = "Ellipsoid", size = { 0.6, 0.12, 0.7 }, p = { 0.3, H * 0.2, zf - 0.25 }, r = { -25, 0, 10 }, c = "#FF6FA8", g = "body" })
		for i = 1, 4 do
			add({ n = "Confetti" .. i, size = { 0.3, 0.12, 0.3 }, p = { (R() - 0.5) * W * 1.1, top + 0.3 + R() * 1.6, (R() - 0.5) * D }, r = { R() * 90, R() * 90, R() * 90 }, c = ({ "#7CFF3A", "#3CF2FF", "#FFE94A", "#FF8A00" })[i], m = "Neon", g = "float" })
		end
	end
	if block then
		-- pixel cubes orbiting + pixel corners
		for i = 1, 4 do
			local a = i * math.pi / 2 + 0.4
			add({ n = "PixelCube" .. i, size = { 0.45, 0.45, 0.45 }, p = { math.cos(a) * W * 0.62, top + 0.4 + (i % 2) * 0.6, math.sin(a) * D * 0.62 }, c = i % 2 == 0 and "#6A6A72" or col, m = "Slate", g = "float" })
		end
		for _, sx in ipairs({ -1, 1 }) do
			add({ n = "PixelChunk", size = { 0.6, 0.6, 0.06 }, p = { sx * W * 0.32, H * 0.2, zf - 0.03 }, c = "#24242A", m = "Slate", g = "body" })
		end
	end
	if space then
		-- ringed planet + star dots
		add({ n = "Planet", s = "Ball", size = { 0.9, 0.9, 0.9 }, p = { -W * 0.45, top + 1.45, 0.3 }, c = "#FF9A3C", m = "SmoothPlastic", g = "float" })
		add({ n = "PlanetRing", s = "Cylinder", size = { 0.06, 1.6, 1.6 }, p = { -W * 0.45, top + 1.45, 0.3 }, r = { 0, 0, 70 }, c = "#FFE0B0", m = "Neon", t = 0.2, g = "float" })
		for i = 1, 5 do
			add({ n = "StarDot" .. i, s = "Ball", size = { 0.14, 0.14, 0.14 }, p = { (R() - 0.5) * W * 0.8, H * (0.2 + R() * 0.7), zf - 0.04 }, c = "#FFFFFF", m = "Neon", g = "body" })
		end
	end
	if parody then
		-- floating creator camera + record dot
		local cx, cy, cz = -W * 0.5, top + 0.55, -0.2
		add({ n = "CamBody", size = { 0.9, 0.6, 0.55 }, p = { cx, cy, cz }, r = { 0, 25, 0 }, c = "#202024", m = "SmoothPlastic", g = "float" })
		add({ n = "CamLens", s = "Cylinder", size = { 0.35, 0.42, 0.42 }, p = { cx + 0.1, cy, cz - 0.35 }, r = { 0, 65, 0 }, c = "#3CF2FF", m = "Glass", g = "float" })
		add({ n = "CamRec", s = "Ball", size = { 0.16, 0.16, 0.16 }, p = { cx - 0.2, cy + 0.36, cz }, c = "#FF2020", m = "Neon", g = "float" })
		if order >= 12 then
			-- crown-ish trophy plaque on top: golden play award
			add({ n = "AwardPlaque", size = { 1.2, 1.0, 0.14 }, p = { 0.2, top + 1.7, 0 }, c = "#FFE600", m = "Foil", g = "float" })
			add({ n = "AwardTri", s = "Wedge", size = { 0.08, 0.22, 0.42 }, p = { 0.2, top + 1.81, -0.1 }, r = { 0, 90, 0 }, c = "#FFFFFF", m = "Neon", g = "float" })
			add({ n = "AwardTri2", s = "Wedge", size = { 0.08, 0.22, 0.42 }, p = { 0.2, top + 1.59, -0.1 }, r = { 0, 90, 180 }, c = "#FFFFFF", m = "Neon", g = "float" })
		end
	end

	return { id = id, title = params.name or id, parts = parts }
end

G.samples = {
	{ id = "cardboard", name = "Cardboard Crate", order = 1, color = "#AA8250", tags = {} },
	{ id = "silver", name = "Silver Crate", order = 3, color = "#AABED2", tags = {} },
	{ id = "gold", name = "Gold Crate", order = 4, color = "#FFC828", tags = {} },
	{ id = "neon", name = "Neon Crate", order = 5, color = "#00FFB4", tags = {} },
	{ id = "brainrot", name = "Brainrot Crate", order = 6, color = "#FF00C8", tags = { "brainrot" } },
	{ id = "galaxy", name = "Galaxy Crate", order = 9, color = "#5A28C8", tags = { "space" } },
	{ id = "void", name = "Void Crate", order = 11, color = "#0A0014", tags = {} },
	{ id = "viral", name = "Viral Crate", order = 12, color = "#FFE600", tags = { "parody" } },
}

return G
