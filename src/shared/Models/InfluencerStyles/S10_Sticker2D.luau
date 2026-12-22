--!nonstrict
-- Influencer style: flat 2D sticker with a white die-cut outline.
local K = require(script.Parent.StyleKit)
local G = {}
G.info = { order = 10, name = "2D STICKER", note = "flat cutout with a white outline" }

local EDGE = 0.17 -- white outline width

G.shoulder = { 1.0, 3.3, 0 } -- the raised arm swings around this point
local SKIP = { "Shine", "ShoeSole", "StandSlot", "BodyShade", "Hem" } -- details left out in the game (P.lite)

function G.build(P)
	local b = K.new()
	local INK = "#17151C"
	-- flat shapes at a layer (higher = closer to the viewer). edge = also part of the die-cut silhouette.
	local function rect(n, w, h, x, y, c, layer, edge, rz, g)
		local zc, zt = K.plate(layer, edge)
		b:box(n, { w, h, zt }, { x, y, zc }, c, { r = { 0, 0, rz or 0 }, g = g })
		if edge then
			b:box("Cut" .. n, { w + 2 * EDGE, h + 2 * EDGE, 0.1 }, { x, y, 0.06 }, K.WHITE, { r = { 0, 0, rz or 0 }, g = g })
		end
	end
	local function oval(n, w, h, x, y, c, layer, edge, rz, g)
		local zc, zt = K.plate(layer, edge)
		b:ell(n, { w, h, zt }, { x, y, zc }, c, { r = { 0, 0, rz or 0 }, g = g })
		if edge then
			b:ell("Cut" .. n, { w + 2 * EDGE, h + 2 * EDGE, 0.12 }, { x, y, 0.07 }, K.WHITE, { r = { 0, 0, rz or 0 }, g = g })
		end
	end
	-- legs and body
	for i, sx in ipairs({ -1, 1 }) do
		rect("Leg" .. i, 0.62, 1.4, sx * 0.46, 1.35, P.pants, 1, true)
		oval("Shoe" .. i, 1.15, 0.6, sx * 0.62, 0.5, P.accent, 2, true)
		rect("ShoeSole" .. i, 1.0, 0.13, sx * 0.62, 0.3, INK, 3)
	end
	rect("Body", 1.75, 1.75, 0, 2.75, P.color, 2, true)
	rect("BodyShade", 0.45, 1.75, -0.65, 2.75, K.dark(P.color, 0.22), 3)
	rect("Hem", 1.75, 0.2, 0, 1.97, INK, 4)
	-- print on the shirt
	b.flat, b.lay = true, 4
	local printed = b:chest(P, { y = 2.8, z = 0, w = 1.75, h = 1.5 })
	b.flat = nil
	if not printed then
	rect("BoltA", 0.24, 0.62, 0.1, 3.0, "#FFE14A", 4, false, -24)
	rect("BoltB", 0.24, 0.62, -0.06, 2.62, "#FFE14A", 4, false, -24)
	end
	-- arms
	rect("ArmL", 0.55, 1.5, -1.2, 2.75, K.dark(P.color, 0.22), 1, true, -22)
	oval("HandL", 0.62, 0.62, -1.52, 1.98, P.skin, 2, true)
	rect("ArmR", 0.55, 1.35, 1.3, 3.05, P.color, 1, true, -58, "armR")
	oval("HandR", 0.62, 0.62, 1.95, 3.45, P.skin, 4, true, 0, "armR")
	rect("Phone", 0.72, 1.2, 2.0, 4.1, INK, 2, true, -8, "armR")
	rect("PhoneScreen", 0.56, 0.98, 2.0, 4.1, P.accent, 3, false, -8, "armR")
	if P.prop == "dumbbell" then
		rect("Bar", 1.6, 0.18, -1.55, 1.85, "#AEB4BE", 3)
		rect("PlateA", 0.34, 0.95, -2.2, 1.85, INK, 4, true)
		rect("PlateB", 0.34, 0.95, -0.95, 1.85, INK, 4)
	end
	-- head
	local H = "head"
	oval("Head", 2.5, 2.3, 0, 4.75, P.skin, 4, true, 0, H)
	oval("CheekL", 0.5, 0.32, -0.78, 4.35, K.mix(P.skin, "#FF4A6A", 0.45), 6, false, 0, H)
	oval("CheekR", 0.5, 0.32, 0.78, 4.35, K.mix(P.skin, "#FF4A6A", 0.45), 6, false, 0, H)
	for i, sx in ipairs({ -1, 1 }) do
		oval("Eye" .. i, 0.62, 0.78, sx * 0.48, 4.82, K.WHITE, 6, false, 0, H)
		oval("Pupil" .. i, 0.36, 0.52, sx * 0.44, 4.76, INK, 7, false, 0, H)
		oval("Shine" .. i, 0.15, 0.17, sx * 0.44 + 0.09, 4.92, K.WHITE, 9, false, 0, H)
		if P.hat ~= "Cap" then
			rect("Brow" .. i, 0.62, 0.15, sx * 0.5, 5.36, if P.evil then INK else P.hair, 10, false, sx * (P.evil and 20 or -8), H)
		end
	end
	if P.fem or P.beard == "full" or P.beard == "long" or P.beard == "stubble" then
		-- the traits draw this mouth
	elseif P.deadpan then
		rect("Mouth", 0.6, 0.12, 0, 4.18, INK, 7, false, 0, H)
	else
		oval("Mouth", 0.85, 0.6, 0, 4.18, INK, 7, false, 0, H)
		oval("Tongue", 0.5, 0.28, 0, 4.04, "#FF5A78", 8, false, 0, H)
		rect("Teeth", 0.58, 0.13, 0, 4.36, K.WHITE, 8.5, false, 0, H)
	end
	-- hair / hat, flat as well
	if P.hat == "Cap" then
		oval("CapDome", 2.4, 1.5, 0, 5.62, P.hatColor, 5, true, 0, H)
		rect("CapBill", 1.9, 0.26, 0.75, 5.42, K.dark(P.hatColor, 0.25), 8, true, 5, H)
		oval("CapLogo", 0.55, 0.55, 0.1, 5.9, K.WHITE, 6, false, 0, H)
	elseif K.ownHair(P) then
		oval("Hair", 2.45, 1.0, 0, 5.62, P.hair, 5, true, 0, H)
		oval("HairSweep", 1.3, 0.5, 0.45, 5.42, P.hair, 7, false, -14, H)
	end
	if P.hairStyle ~= "bald" and not P.mask then -- back of the head
		b:ell("BackHair", { 2.5, 2.3, 0.12 }, { 0, 4.78, 0.2 }, P.hair, { g = H })
	end
	if P.hat == "Crown" then
		rect("CrownBand", 1.5, 0.42, 0, 6.2, K.GOLD, 6, true, 0, H)
		for i = -1, 1 do
			rect("CrownSpike" .. i, 0.46, 0.46, i * 0.52, 6.45, K.GOLD, 6, true, 45, H)
			oval("CrownGem" .. i, 0.2, 0.2, i * 0.48, 6.2, i == 0 and P.accent or "#FF3C78", 8, false, 0, H)
		end
	elseif P.hat == "Horns" then
		for i, sx in ipairs({ -1, 1 }) do
			oval("Horn" .. i, 0.55, 1.0, sx * 1.12, 5.85, P.hatColor, 3, true, sx * -58, H)
			oval("HornTip" .. i, 0.34, 0.75, sx * 1.52, 6.25, P.accent, 2, true, sx * 6, H)
		end
	end
	b.flat, b.lay = true, 11
	b:traits(P, { y = 4.75, w = 2.35, h = 2.2, d = 0.1, top = 5.8, eye = 4.82, mouth = 4.18, ex = 0.48, flat = true, round = true })
	if P.prop ~= "dumbbell" then
		b.lay = 5
		b:prop(P, { -1.6, 1.95, 0 }, { scale = 1.1 })
	end
	b.flat = nil
	-- clear stand, like an acrylic figure
	b:cyl("Stand", "y", 0.12, 2.3, { 0, 0.06, 0 }, P.accent)
	b:box("StandSlot", { 1.4, 0.24, 0.3 }, { 0, 0.2, 0.05 }, K.WHITE)
	return K.finish(b, P, "sticker", SKIP)
end

G.samples = K.Characters
return G
