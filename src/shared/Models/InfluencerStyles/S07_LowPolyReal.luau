--!nonstrict
-- Influencer style: realistic human proportions with flat low-poly facets.
local K = require(script.Parent.StyleKit)
local G = {}
G.info = { order = 7, name = "LOW POLY REAL", note = "real human proportions, sharp facets" }

G.shoulder = { 0.98, 5.1, 0 } -- the raised arm swings around this point
local SKIP = { "ThighFacet", "JacketEdge", "JacketHem", "Ear", "PhoneCam" } -- details left out in the game (P.lite)

function G.build(P)
	local b = K.new()
	local jean, jeanD = P.pants, K.dark(P.pants, 0.2)
	local coat, coatD = P.color, K.dark(P.color, 0.18)
	-- relaxed stance: weight on one leg
	for i, sx in ipairs({ -1, 1 }) do
		local k = if i == 1 then 0 else 1
		local hip, knee, ank = { sx * 0.3, 3.35, 0 }, { sx * (0.34 + 0.12 * k), 1.85, -0.1 * k }, { sx * (0.32 + 0.2 * k), 0.35, 0.05 }
		b:limb("Block", "Thigh" .. i, hip, knee, 0.56, 0.62, jean, { m = "Fabric", extra = 0.1 })
		b:limb("Block", "ThighFacet" .. i, { hip[1] + sx * 0.06, hip[2] - 0.1, 0.1 }, { knee[1] + sx * 0.05, knee[2] + 0.25, knee[3] + 0.08 }, 0.54, 0.6, jeanD, { m = "Fabric" })
		b:limb("Block", "Shin" .. i, knee, ank, 0.42, 0.46, jean, { m = "Fabric" })
		b:box("Heel" .. i, { 0.42, 0.34, 0.5 }, { ank[1], 0.2, 0.08 }, P.shoe)
		b:wedge("Toe" .. i, { 0.42, 0.3, 0.6 }, { ank[1], 0.18, -0.46 }, P.shoe)
		b:box("Sole" .. i, { 0.46, 0.08, 1.14 }, { ank[1], 0.04, -0.2 }, P.accent)
	end
	b:box("Pelvis", { 1.08, 0.42, 0.66 }, { 0, 3.42, 0 }, jeanD, { m = "Fabric" })
	-- jacket over a t-shirt, or just the shirt (jersey, tee, dress)
	local open = not (P.top == "jersey" or P.top == "plain" or P.top == "band" or P.top == "bolt" or P.top == "play" or P.top == "chain")
	local shirt = if open then P.inner or "#F0F1F3" else coat
	b:box("Waist", { 1.12, 0.7, 0.66 }, { 0, 3.92, 0 }, shirt, { m = "Fabric" })
	b:box("Chest", { 1.4, 0.95, 0.78 }, { 0, 4.65, 0 }, shirt, { m = "Fabric" })
	if P.top == "suit" then
		b:box("Tie", { 0.17, 1.1, 0.08 }, { 0, 4.5, -0.42 }, P.tie or "#B01E2E")
	elseif not open then
		b:chest(P, { y = 4.45, z = -0.4, w = 1.3, h = 1.4 })
	end
	if open then
	b:box("JacketBack", { 1.52, 1.6, 0.3 }, { 0, 4.35, 0.36 }, coat)
	for i, sx in ipairs({ -1, 1 }) do
		b:box("JacketSide" .. i, { 0.42, 1.62, 0.86 }, { sx * 0.6, 4.34, -0.02 }, coat)
		b:box("JacketEdge" .. i, { 0.1, 1.55, 0.08 }, { sx * 0.36, 4.34, -0.46 }, coatD)
		b:wedge("Shoulder" .. i, { 0.9, 0.24, 0.55 }, { sx * 0.46, 5.2, 0 }, coat, { r = { 0, sx * 90, 0 } })
		b:box("Collar" .. i, { 0.14, 0.34, 0.6 }, { sx * 0.34, 5.28, 0 }, coatD, { r = { 0, 0, sx * -20 } })
	end
	b:box("JacketHem", { 1.64, 0.16, 0.92 }, { 0, 3.58, 0.02 }, coatD)
	b:box("ZipGlow", { 0.5, 0.1, 0.06 }, { -0.6, 4.75, -0.47 }, P.accent, { m = "Neon" })
	end
	if P.dress then
		b:box("SkirtTop", { 1.3, 0.8, 0.95 }, { 0, 3.3, 0 }, coat, { m = "Fabric" })
		b:box("Skirt", { 1.6, 1.0, 1.2 }, { 0, 2.5, 0 }, coat, { m = "Fabric" })
	end
	local fore = if open then coatD else P.skin
	-- arms
	b:limb("Block", "UpperArmL", { -0.98, 5.05, 0 }, { -1.18, 3.95, 0.12 }, 0.46, 0.5, coat, { extra = 0.1 })
	b:limb("Block", "ForearmL", { -1.18, 3.95, 0.12 }, { -1.14, 3.05, -0.18 }, 0.38, 0.42, fore)
	b:box("HandL", { 0.24, 0.44, 0.34 }, { -1.14, 2.84, -0.24 }, P.skin)
	b:limb("Block", "UpperArmR", { 0.98, 5.05, 0 }, { 1.24, 4.1, -0.2 }, 0.46, 0.5, coat, { g = "armR", extra = 0.1 })
	b:limb("Block", "ForearmR", { 1.24, 4.1, -0.2 }, { 1.12, 4.55, -1.1 }, 0.38, 0.42, fore, { g = "armR" })
	b:box("HandR", { 0.3, 0.36, 0.34 }, { 1.1, 4.66, -1.28 }, P.skin, { g = "armR" })
	b:phone({ 1.1, 5.08, -1.34 }, P.accent, { scale = 0.72 })
	b:prop(P, { -1.14, 2.75, -0.24 }, { scale = 0.85 })
	-- faceted head
	local H = { g = "head" }
	local skinD = K.dark(P.skin, 0.12)
	b:box("Neck", { 0.42, 0.5, 0.44 }, { 0, 5.4, 0.04 }, skinD)
	b:box("Skull", { 0.88, 0.72, 0.95 }, { 0, 6.2, 0.04 }, P.skin, H)
	b:box("Cheeks", { 0.8, 0.42, 0.82 }, { 0, 5.82, -0.04 }, P.skin, H)
	b:box("Jaw", { 0.58, 0.26, 0.7 }, { 0, 5.6, -0.1 }, skinD, H)
	b:wedge("Nose", { 0.16, 0.32, 0.18 }, { 0, 5.98, -0.52 }, skinD, H)
	b:box("Lips", { 0.26, 0.07, 0.06 }, { 0, 5.72, -0.46 }, K.mix(P.skin, "#A03A3A", 0.5), H)
	for i, sx in ipairs({ -1, 1 }) do
		b:box("EyeWhite" .. i, { 0.2, 0.1, 0.04 }, { sx * 0.21, 6.13, -0.45 }, K.WHITE, H)
		b:box("Eye" .. i, { 0.09, 0.1, 0.05 }, { sx * 0.2, 6.13, -0.46 }, "#2A2024", H)
		b:box("Brow" .. i, { 0.28, 0.07, 0.08 }, { sx * 0.21, 6.27, -0.46 }, P.hair, { g = "head", r = { 0, 0, sx * (P.evil and 14 or 4) } })
		b:box("Ear" .. i, { 0.08, 0.24, 0.16 }, { sx * 0.47, 6.05, 0.05 }, skinD, H)
	end
	if P.hairStyle == nil then
	b:box("HairBack", { 0.94, 0.72, 0.3 }, { 0, 6.22, 0.44 }, P.hair, H)
	end
	if K.ownHair(P) and P.hat ~= "Cap" then
		b:box("HairTop", { 0.96, 0.24, 0.9 }, { 0, 6.62, 0.08 }, P.hair, H)
		b:wedge("HairSweep", { 0.8, 0.3, 0.75 }, { 0.04, 6.76, 0.05 }, K.light(P.hair, 0.12), { g = "head", r = { 0, 180, 0 } })
		b:wedge("HairSide", { 0.3, 0.3, 0.5 }, { -0.38, 6.55, -0.3 }, P.hair, { g = "head", r = { 0, 0, 20 } })
	end
	b:traits(P, { y = 6.05, z = 0.02, w = 0.92, h = 1.05, d = 0.96, top = 6.55, eye = 6.13, mouth = 5.72, ex = 0.21, fz = -0.46, mz = -0.47 })
	b:hat(P, { y = if P.hat == "Cap" then 6.55 elseif P.hat == "Crown" then 6.8 else 6.7, z = 0.04, w = 0.95, d = 1.0 })
	return K.finish(b, P, "lowpoly", SKIP)
end

G.samples = K.Characters
return G
