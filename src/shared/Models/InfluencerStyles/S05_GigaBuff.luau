--!nonstrict
-- Influencer style: gigachad caricature: monster torso, tiny legs, huge jaw.
local K = require(script.Parent.StyleKit)
local G = {}
G.info = { order = 5, name = "GIGA BUFF", note = "monster torso, tiny legs, huge jaw" }

G.shoulder = { 1.95, 4.7, 0 } -- the raised arm swings around this point
local SKIP = { "WristL", "WristR", "PhoneCam", "BrowRidge" } -- details left out in the game (P.lite)

function G.build(P)
	local b = K.new()
	local skinD = K.dark(P.skin, 0.12)
	for i, sx in ipairs({ -1, 1 }) do
		b:tube("Thigh" .. i, { sx * 0.45, 2.0, 0 }, { sx * 0.52, 1.2, 0 }, 0.75, P.pants)
		b:tube("Shin" .. i, { sx * 0.52, 1.2, 0 }, { sx * 0.55, 0.4, 0 }, 0.42, P.skin)
		b:box("Shoe" .. i, { 0.72, 0.42, 1.2 }, { sx * 0.58, 0.21, -0.2 }, P.shoe)
	end
	b:box("Belt", { 1.5, 0.42, 1.05 }, { 0, 2.2, 0 }, "#6B3F22")
	b:box("Buckle", { 0.6, 0.5, 0.14 }, { 0, 2.2, -0.55 }, K.GOLD, { m = "Metal" })
	-- V-shaped torso in a stretched t-shirt
	b:ell("Abs", { 1.9, 1.9, 1.35 }, { 0, 2.95, 0 }, P.color)
	b:ell("Lats", { 3.6, 2.5, 1.8 }, { 0, 4.05, 0.1 }, P.color)
	for i, sx in ipairs({ -1, 1 }) do
		b:box("Pec" .. i, { 1.35, 0.95, 0.5 }, { sx * 0.7, 4.35, -0.66 }, K.light(P.color, 0.08), { r = { -8, sx * -14, sx * 6 } })
		b:limb("Ellipsoid", "Trap" .. i, { sx * 0.2, 5.45, 0.1 }, { sx * 1.5, 4.85, 0.1 }, 0.95, 1.1, P.skin)
		b:ball("Delt" .. i, 1.55, { sx * 1.95, 4.6, 0 }, P.skin, { g = i == 2 and "armR" or "body" })
		for r = 0, 1 do
			b:ell("Ab" .. i .. r, { 0.5, 0.38, 0.2 }, { sx * 0.27, 3.15 - r * 0.42, -0.66 }, K.light(P.color, 0.15))
		end
	end
	if not b:chest(P, { y = 4.3, z = -0.98, w = 2.5, h = 1.0 }) then
	b:box("ShirtPrint", { 0.5, 0.5, 0.3 }, { 0, 4.3, -0.98 }, P.accent, { r = { 0, 0, 45 } })
	end
	-- left arm hangs heavy, right arm flexes with a tiny phone
	b:limb("Ellipsoid", "BicepL", { -2.15, 4.7, 0 }, { -2.6, 3.0, -0.1 }, 1.2, 1.25, P.skin)
	b:limb("Ellipsoid", "ForearmL", { -2.6, 3.35, -0.1 }, { -2.55, 1.9, -0.35 }, 1.05, 1.05, P.skin)
	b:box("WristL", { 0.72, 0.26, 0.72 }, { -2.55, 2.12, -0.3 }, P.accent)
	b:box("FistL", { 0.95, 0.8, 0.95 }, { -2.55, 1.65, -0.38 }, skinD)
	b:limb("Ellipsoid", "BicepR", { 1.9, 4.65, 0 }, { 3.35, 4.45, -0.2 }, 1.3, 1.3, P.skin, { g = "armR" })
	b:limb("Ellipsoid", "ForearmR", { 3.15, 4.2, -0.2 }, { 3.05, 5.75, -0.45 }, 1.0, 1.0, P.skin, { g = "armR" })
	b:box("WristR", { 0.7, 0.26, 0.7 }, { 3.05, 5.5, -0.42 }, P.accent, { g = "armR" })
	b:box("FistR", { 0.9, 0.78, 0.9 }, { 3.05, 5.98, -0.45 }, skinD, { g = "armR" })
	b:phone({ 3.05, 6.6, -0.6 }, P.accent, { scale = 0.75 })
	b:prop(P, { -2.55, 1.55, -0.4 }, { scale = 1.6 })
	-- small head, enormous jaw
	b:cyl("Neck", "y", 0.7, 1.05, { 0, 5.25, 0 }, P.skin)
	b:box("Skull", { 1.15, 1.0, 1.15 }, { 0, 6.15, -0.05 }, P.skin, { g = "head" })
	b:box("Jaw", { 1.32, 0.62, 1.25 }, { 0, 5.62, -0.12 }, K.jaw(P), { g = "head" })
	b:box("Chin", { 0.62, 0.36, 0.3 }, { 0, 5.44, -0.78 }, K.jaw(P), { g = "head" })
	b:box("BrowRidge", { 1.1, 0.18, 0.2 }, { 0, 6.34, -0.66 }, skinD, { g = "head" })
	for i, sx in ipairs({ -1, 1 }) do
		b:box("Brow" .. i, { 0.42, 0.13, 0.12 }, { sx * 0.29, 6.4, -0.74 }, P.hair, { g = "head", r = { 0, 0, sx * 12 } })
		b:box("Eye" .. i, { 0.3, 0.13, 0.08 }, { sx * 0.28, 6.18, -0.64 }, K.WHITE, { g = "head" })
		b:box("Pupil" .. i, { 0.11, 0.13, 0.08 }, { sx * 0.25, 6.18, -0.67 }, K.BLACK, { g = "head" })
	end
	b:box("Nose", { 0.24, 0.38, 0.22 }, { 0, 6.02, -0.7 }, skinD, { g = "head" })
	b:box("Smirk", { 0.5, 0.1, 0.08 }, { 0.06, 5.7, -0.76 }, "#7A2A2A", { g = "head", r = { 0, 0, 8 } })
	if K.ownHair(P) and P.hat ~= "Cap" then
		b:box("HairFade", { 1.2, 0.5, 1.05 }, { 0, 6.45, 0.1 }, K.mix(P.hair, P.skin, 0.35), { g = "head" })
		b:box("HairTop", { 1.05, 0.4, 1.15 }, { 0, 6.82, -0.02 }, P.hair, { g = "head", r = { -6, 0, 0 } })
	end
	b:traits(P, { y = 6.0, z = -0.05, w = 1.22, h = 1.3, d = 1.16, top = 6.65, eye = 6.18, mouth = 5.68, ex = 0.28, fz = -0.66, mz = -0.76, jaw = true })
	b:hat(P, { y = if P.hat == "Cap" then 6.62 else 6.98, w = 1.2, d = 1.2 })
	return K.finish(b, P, "buff", SKIP)
end

G.samples = K.Characters
return G
