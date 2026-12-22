--!nonstrict
-- Influencer style: 1930s rubber hose cartoon: noodle limbs, white gloves, pie eyes.
local K = require(script.Parent.StyleKit)
local G = {}
G.info = { order = 6, name = "RUBBER HOSE", note = "old cartoon, noodle arms, white gloves" }

local INK = "#17151A"

G.shoulder = { 0.65, 3.6, 0 } -- the raised arm swings around this point
local SKIP = { "ShoeSole", "GloveL1", "GloveRFinger", "GloveLFinger", "Cheek", "BowKnot", "PieCut", "PhoneCam" } -- details left out in the game (P.lite)

function G.build(P)
	local b = K.new()
	local function hose(name, pts, g)
		for i = 1, #pts - 1 do
			b:tube(name .. i, pts[i], pts[i + 1], 0.3, INK, { g = g })
		end
	end
	local function glove(name, p, g)
		b:ball(name, 0.78, p, K.WHITE, { g = g })
		for i = -1, 1 do
			b:ell(name .. "Finger" .. i, { 0.26, 0.5, 0.3 }, { p[1] + i * 0.24, p[2] - 0.38, p[3] }, K.WHITE, { g = g, r = { 0, 0, i * 14 } })
		end
	end
	for i, sx in ipairs({ -1, 1 }) do
		hose("Leg" .. i .. "_", { { sx * 0.4, 2.1, 0 }, { sx * 0.75, 1.5, -0.1 }, { sx * 0.6, 0.85, 0 }, { sx * 0.7, 0.45, 0 } })
		b:ell("Shoe" .. i, { 1.0, 0.75, 1.6 }, { sx * 0.8, 0.36, -0.35 }, P.accent)
		b:ell("ShoeSole" .. i, { 1.06, 0.2, 1.68 }, { sx * 0.8, 0.1, -0.35 }, INK)
	end
	-- pear body, shorts, bow tie
	b:ell("Body", { 1.6, 2.1, 1.4 }, { 0, 3.05, 0 }, P.color)
	b:ell("Shorts", { 1.78, 1.3, 1.6 }, { 0, 2.45, 0 }, P.pants)
	for i, sx in ipairs({ -1, 1 }) do
		b:ell("Bow" .. i, { 0.62, 0.46, 0.26 }, { sx * 0.32, 3.95, -0.58 }, P.accent, { r = { 0, 0, sx * 16 } })
	end
	b:ball("BowKnot", 0.26, { 0, 3.95, -0.66 }, K.dark(P.accent, 0.3))
	-- noodle arms
	hose("ArmL", { { -0.65, 3.6, 0 }, { -1.4, 3.75, 0 }, { -1.85, 3.2, -0.05 }, { -1.65, 2.55, -0.15 } })
	glove("GloveL", { -1.6, 2.25, -0.2 })
	hose("ArmR", { { 0.65, 3.6, 0 }, { 1.3, 3.2, -0.2 }, { 1.95, 3.45, -0.5 }, { 2.0, 4.1, -0.75 } }, "armR")
	b:ball("GloveR", 0.78, { 2.0, 4.4, -0.8 }, K.WHITE, { g = "armR" })
	for i = -1, 1 do
		b:ell("GloveRFinger" .. i, { 0.26, 0.42, 0.28 }, { 2.0 + i * 0.26, 4.66, -1.05 }, K.WHITE, { g = "armR", r = { 0, 0, -i * 16 } })
	end
	b:phone({ 2.0, 5.2, -0.9 }, P.accent, { scale = 0.95 })
	b:prop(P, { -1.6, 1.85, -0.2 })
	-- big round head, muzzle, tall pie eyes
	local H = { g = "head" }
	b:ball("Head", 2.3, { 0, 5.15, 0 }, P.skin, H)
	b:ell("Muzzle", { 1.75, 1.0, 1.2 }, { 0, 4.72, -0.62 }, K.light(P.skin, 0.35), H)
	b:ell("Nose", { 0.5, 0.36, 0.4 }, { 0, 5.12, -1.32 }, K.mix(P.skin, "#FF5A5A", 0.4), H)
	b:ell("Grin", { 1.15, 0.62, 0.3 }, { 0, 4.62, -1.1 }, INK, H)
	b:ell("GrinTop", { 1.22, 0.5, 0.34 }, { 0, 4.84, -1.1 }, K.light(P.skin, 0.35), H)
	b:ell("Tongue", { 0.55, 0.26, 0.16 }, { 0, 4.45, -1.2 }, "#FF5A6E", H)
	for i, sx in ipairs({ -1, 1 }) do
		local x = sx * 0.36
		b:ell("Eye" .. i, { 0.62, 1.05, 0.3 }, { x, 5.55, -0.98 }, K.WHITE, H)
		b:ell("Pupil" .. i, { 0.32, 0.6, 0.16 }, { x - sx * 0.06, 5.45, -1.12 }, INK, H)
		b:wedge("PieCut" .. i, { 0.06, 0.2, 0.2 }, { x + 0.06, 5.6, -1.2 }, K.WHITE, { g = "head", r = { 0, 90, 0 } })
		b:ball("Cheek" .. i, 0.36, { sx * 0.86, 4.95, -0.68 }, K.mix(P.skin, "#FF5A5A", 0.45), H)
		if P.hat ~= "Cap" then
			b:limb("Block", "Brow" .. i, { sx * 0.16, if P.evil then 6.0 else 6.22, -1.0 }, { sx * 0.66, if P.evil then 6.28 else 6.18, -0.86 }, 0.13, 0.13, INK, H)
		end
		b:cyl("Ear" .. i, "z", 0.24, 0.55, { sx * 1.15, 5.2, 0 }, P.skin, H)
	end
	if K.ownHair(P) and P.hat ~= "Cap" then
		b:ell("Hair", { 2.2, 1.0, 2.15 }, { 0, 6.0, 0.18 }, P.hair, H)
		if P.hat ~= "Crown" then
			b:limb("Ellipsoid", "Curl", { 0.1, 6.35, -0.4 }, { 0.55, 6.6, -1.1 }, 0.3, 0.3, P.hair, { g = "head", extra = 0.2 })
		end
	end
	b:traits(P, { y = 5.15, w = 2.15, h = 2.2, d = 2.15, top = 6.22, eye = 5.5, mouth = 4.62, ex = 0.36, fz = -1.15, mz = -1.2, round = true })
	b:hat(P, { y = 6.38, w = 1.9, d = 1.9, round = true })
	return K.finish(b, P, "hose", SKIP)
end

G.samples = K.Characters
return G
