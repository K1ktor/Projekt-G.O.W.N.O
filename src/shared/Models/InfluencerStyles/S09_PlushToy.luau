--!nonstrict
-- Influencer style: hand-sewn plush toy: fabric, button eyes, stitches and patches.
local K = require(script.Parent.StyleKit)
local G = {}
G.info = { order = 9, name = "PLUSH TOY", note = "sewn fabric, button eyes, stitches" }

G.shoulder = { 0.9, 3.2, 0 } -- the raised arm swings around this point
local SKIP = { "Stitch", "PatchStitch", "Blush", "Tag", "PhoneCam" } -- details left out in the game (P.lite)

function G.build(P)
	local b = K.new("Fabric")
	local thread = K.light(P.color, 0.65)
	local H = { g = "head" }
	-- stubby legs with round soles facing the viewer
	for i, sx in ipairs({ -1, 1 }) do
		b:ell("Leg" .. i, { 1.15, 1.7, 1.15 }, { sx * 0.68, 0.95, 0 }, P.pants)
		b:ell("Paw" .. i, { 1.2, 0.95, 1.5 }, { sx * 0.74, 0.46, -0.32 }, P.shoe)
		b:ell("PawPad" .. i, { 0.62, 0.5, 0.14 }, { sx * 0.76, 0.5, -1.03 }, P.accent)
	end
	local bc, bs = { 0, 2.45, 0 }, { 2.5, 2.7, 2.05 }
	b:ell("Body", bs, bc, P.color)
	-- belly seam stitches and a sewn-on patch
	for i = 0, 4 do
		local dy = 0.75 - i * 0.36
		b:box("Stitch" .. i, { 0.32, 0.07, 0.08 }, { 0.1, bc[2] + dy, K.front(bc, bs, 0.1, dy) - 0.01 }, thread, { r = { 0, 0, i % 2 == 0 and 14 or -14 } })
	end
	local pz = K.front(bc, bs, 0.6, -0.2)
	b:box("Patch", { 0.62, 0.62, 0.12 }, { -0.62, 2.3, pz }, P.accent, { r = { 0, 34, 8 } })
	b:box("PatchStitchA", { 0.5, 0.06, 0.08 }, { -0.66, 2.3, pz - 0.05 }, K.WHITE, { r = { 0, 34, 53 } })
	b:box("PatchStitchB", { 0.5, 0.06, 0.08 }, { -0.66, 2.3, pz - 0.05 }, K.WHITE, { r = { 0, 34, -37 } })
	-- arms
	b:limb("Ellipsoid", "ArmL", { -0.9, 3.3, 0 }, { -2.0, 2.0, -0.2 }, 0.85, 0.85, P.color)
	b:ball("HandL", 0.8, { -1.95, 1.95, -0.25 }, P.skin)
	b:limb("Ellipsoid", "ArmR", { 0.9, 3.2, 0 }, { 2.05, 3.0, -1.0 }, 0.85, 0.85, P.color, { g = "armR" })
	b:ball("HandR", 0.8, { 1.95, 3.0, -1.0 }, P.skin, { g = "armR" })
	b:phone({ 1.95, 3.75, -1.15 }, P.accent, { scale = 1.05 })
	b:prop(P, { -2.0, 1.75, -0.35 }, { scale = 1.05 })
	-- soft wide head
	local c, s = { 0, 4.75, -0.05 }, { 2.9, 2.35, 2.3 }
	b:ell("Head", s, c, P.skin, H)
	b:ell("Snout", { 1.05, 0.72, 0.6 }, { 0, 4.35, -1.06 }, K.light(P.skin, 0.3), H)
	b:ell("Nose", { 0.36, 0.26, 0.24 }, { 0, 4.6, -1.34 }, "#2A1C1C", H)
	b:box("MouthSeam", { 0.06, 0.26, 0.08 }, { 0, 4.38, -1.36 }, "#2A1C1C", H)
	for i, sx in ipairs({ -1, 1 }) do
		b:box("MouthEnd" .. i, { 0.28, 0.06, 0.08 }, { sx * 0.12, 4.23, -1.33 }, "#2A1C1C", { g = "head", r = { 0, 0, sx * 25 } })
		-- button eyes with cross thread; one button is a different colour
		local z = K.front(c, s, 0.68, 0.15)
		local ry = -sx * 28
		local btn = i == 1 and "#1C1A20" or K.dark(P.accent, 0.35)
		b:part("Cylinder", "Button" .. i, { 0.16, 0.6, 0.6 }, { sx * 0.68, 4.9, z - 0.04 }, btn, { g = "head", m = "SmoothPlastic", r = { 0, 90 + ry, 0 } })
		b:box("ThreadA" .. i, { 0.34, 0.07, 0.07 }, { sx * 0.71, 4.9, z - 0.13 }, K.WHITE, { g = "head", r = { 0, ry, 45 } })
		b:box("ThreadB" .. i, { 0.34, 0.07, 0.07 }, { sx * 0.71, 4.9, z - 0.13 }, K.WHITE, { g = "head", r = { 0, ry, -45 } })
		b:ell("Blush" .. i, { 0.5, 0.32, 0.2 }, { sx * 0.98, 4.4, K.front(c, s, 0.98, -0.35) + 0.03 }, K.mix(P.skin, "#FF5A7A", 0.4), H)
		if P.ears == nil then
			b:cyl("Ear" .. i, "z", 0.36, 0.8, { sx * 1.42, 4.85, 0.05 }, K.dark(P.skin, 0.08), H)
		end
		if P.evil then
			b:limb("Ellipsoid", "Brow" .. i, { sx * 0.36, 5.2, -1.12 }, { sx * 0.95, 5.5, -0.85 }, 0.18, 0.2, P.hair, H)
		end
	end
	-- wool hair: soft balls
	if K.ownHair(P) and P.hat ~= "Cap" then
		for i, q in ipairs({ { 0, 5.85, -0.35, 1.0 }, { -0.7, 5.7, -0.25, 0.95 }, { 0.7, 5.7, -0.25, 0.95 }, { -0.45, 5.75, 0.5, 1.1 }, { 0.45, 5.75, 0.5, 1.1 }, { 0, 5.2, 0.85, 1.3 } }) do
			b:ball("Wool" .. i, q[4], { q[1], q[2], q[3] }, P.hair, H)
		end
	end
	b:traits(P, { y = 4.75, z = -0.05, w = 2.7, h = 2.2, d = 2.2, top = 5.82, eye = 4.9, mouth = 4.35, ex = 0.68, fz = -1.2, mz = -1.35, round = true })
	b:hat(P, { y = if P.hat == "Cap" then 5.85 else 6.3, z = if P.hat == "Cap" then 0 else 0.05, w = if P.hat == "Cap" then 2.4 else 1.9, d = if P.hat == "Cap" then 2.0 else 1.9, round = true, m = "Fabric" })
	b:box("Tag", { 0.08, 0.5, 0.36 }, { -1.22, 2.0, 0.35 }, K.WHITE, { r = { 0, 0, -20 } })
	return K.finish(b, P, "plush", SKIP)
end

G.samples = K.Characters
return G
