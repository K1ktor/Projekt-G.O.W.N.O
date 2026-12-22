--!nonstrict
-- Influencer style: one giant cursed head on tiny legs.
local K = require(script.Parent.StyleKit)
local G = {}
G.info = { order = 4, name = "BRAINROT HEAD", note = "giant cursed head on tiny legs" }

G.shoulder = { 1.7, 2.7, 0 } -- the raised arm swings around this point
local SKIP = { "EyeBag", "ShoeSole", "Sock", "PhoneCam" } -- details left out in the game (P.lite)

function G.build(P)
	local b = K.new()
	local H = { g = "head" }
	for i, sx in ipairs({ -1, 1 }) do
		b:tube("Leg" .. i, { sx * 0.6, 1.6, 0 }, { sx * 0.72, 0.4, 0 }, 0.42, P.skin)
		b:tube("Sock" .. i, { sx * 0.68, 0.8, 0 }, { sx * 0.72, 0.4, 0 }, 0.5, K.WHITE, { open = true })
		b:ell("Shoe" .. i, { 0.95, 0.6, 1.5 }, { sx * 0.76, 0.3, -0.3 }, P.accent)
		b:box("ShoeSole" .. i, { 0.8, 0.12, 1.3 }, { sx * 0.76, 0.06, -0.3 }, K.WHITE)
	end
	b:ell("Shorts", { 2.5, 1.2, 2.2 }, { 0, 1.75, 0.05 }, P.color)
	-- the head is the body
	local c, s = { 0, 3.9, 0 }, { 3.7, 4.1, 3.3 }
	b:ell("Head", s, c, P.skin, H)
	b:ell("Jaw", { 3.3, 1.9, 3.1 }, { 0, 2.75, -0.15 }, P.skin, H)
	for i, sx in ipairs({ -1, 1 }) do
		b:ell("Ear" .. i, { 0.5, 1.05, 0.75 }, { sx * 1.9, 3.9, 0.1 }, K.dark(P.skin, 0.1), H)
	end
	-- mismatched bulging eyes looking in different directions
	local eyes = { { -0.72, 4.55, 1.55, -0.24, 0.14 }, { 0.78, 4.4, 1.15, 0.12, -0.2 } }
	for i, e in ipairs(eyes) do
		local z = K.front(c, s, e[1], e[2] - c[2]) - 0.02
		b:ball("Eye" .. i, e[3], { e[1], e[2], z }, K.WHITE, H)
		local r = e[3] / 2
		local ez = z - math.sqrt(r * r - e[4] ^ 2 - e[5] ^ 2)
		b:ell("Iris" .. i, { r * 0.95, r * 0.95, 0.16 }, { e[1] + e[4], e[2] + e[5], ez }, P.accent, H)
		b:ell("Pupil" .. i, { r * 0.5, r * 0.5, 0.14 }, { e[1] + e[4], e[2] + e[5], ez - 0.06 }, K.BLACK, H)
		b:ell("EyeBag" .. i, { e[3] * 0.9, 0.26, 0.4 }, { e[1], e[2] - r * 0.98, z - 0.15 }, K.mix(P.skin, "#7A3A6A", 0.35), H)
	end
	if P.hat ~= "Cap" then -- the cap bill covers the brows
		b:limb("Ellipsoid", "BrowA", { -1.3, 5.2, -1.5 }, { -0.2, if P.evil then 5.0 else 5.6, -1.75 }, 0.3, 0.4, P.hair, { g = "head", extra = 0.2 })
		b:limb("Ellipsoid", "BrowB", { 0.25, if P.evil then 4.9 else 5.3, -1.75 }, { 1.35, 5.3, -1.4 }, 0.3, 0.4, P.hair, { g = "head", extra = 0.2 })
	end
	b:ell("Nose", { 0.75, 0.7, 0.8 }, { 0, 3.75, -1.7 }, K.mix(P.skin, "#FF5A5A", 0.25), H)
	-- huge screaming mouth with crooked teeth
	b:ell("MouthLip", { 2.35, 1.6, 0.7 }, { 0, 2.75, -1.5 }, K.dark(P.skin, 0.25), H)
	b:ell("Mouth", { 2.1, 1.36, 0.7 }, { 0, 2.75, -1.6 }, "#3A0710", H)
	b:ell("Tongue", { 1.1, 0.95, 0.5 }, { 0.15, 2.3, -1.86 }, "#FF6F91", H)
	for i, q in ipairs({ { -0.62, 0.3, -6 }, { -0.22, 0.42, 4 }, { 0.2, 0.34, -3 }, { 0.6, 0.28, 10 } }) do
		b:box("Tooth" .. i, { 0.34, q[2], 0.14 }, { q[1], 3.2 - q[2] / 2, -1.93 }, i == 3 and K.GOLD or "#FFF9E6", { g = "head", r = { 0, 0, q[3] } })
	end
	-- tiny useless arms
	b:tube("ArmL", { -1.7, 2.7, -0.1 }, { -2.45, 2.2, -0.35 }, 0.32, P.skin)
	b:ball("HandL", 0.55, { -2.55, 2.15, -0.4 }, P.skin)
	b:tube("ArmR", { 1.7, 2.7, -0.1 }, { 2.4, 2.75, -0.9 }, 0.32, P.skin, { g = "armR" })
	b:ball("HandR", 0.55, { 2.45, 2.85, -1.0 }, P.skin, { g = "armR" })
	b:phone({ 2.45, 3.5, -1.1 }, P.accent)
	b:prop(P, { -2.6, 2.1, -0.4 }, { scale = 0.9 })
	if K.ownHair(P) and P.hat ~= "Cap" then
		b:ell("Hair", { 3.2, 1.5, 3.0 }, { 0, 5.5, 0.25 }, P.hair, H)
		for i, q in ipairs({ { -0.9, -1.5 }, { 0, 0.3 }, { 0.8, 1.6 } }) do
			b:limb("Ellipsoid", "HairTuft" .. i, { q[1], 5.9, -0.2 }, { q[2], 6.75, -0.1 }, 0.4, 0.4, P.hair, { g = "head", extra = 0.3 })
		end
	end
	b:traits(P, { y = 3.9, w = 3.4, h = 3.8, d = 3.1, top = 5.75, eye = 4.45, mouth = 2.75, ex = 0.75, fz = -1.9, mz = -1.7, round = true })
	b:hat(P, { y = 5.95, w = 2.7, d = 2.7, round = true })
	return K.finish(b, P, "brainrot", SKIP)
end

G.samples = K.Characters
return G
