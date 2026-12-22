--!nonstrict
-- Influencer style: classic Roblox avatar in oversized streetwear.
local K = require(script.Parent.StyleKit)
local G = {}
G.info = { order = 1, name = "ROBLOX DRIP", note = "classic avatar, big clothes" }

G.shoulder = { 1.68, 3.9, 0.2 } -- the raised arm swings around this point
local SKIP = { "Tongue", "PantCuff", "CargoPocket", "String", "Pocket", "HeadTop", "CuffL", "CuffR", "PhoneCam" } -- details left out in the game (P.lite)

function G.build(P)
	local b = K.new()
	local shirtD = K.dark(P.color, 0.22)
	for i, sx in ipairs({ -1, 1 }) do
		local x = sx * 0.56
		b:box("Sole" .. i, { 1.12, 0.22, 1.7 }, { x, 0.11, -0.14 }, P.accent)
		b:box("Sneaker" .. i, { 1.06, 0.42, 1.6 }, { x, 0.43, -0.14 }, P.shoe)
		b:box("Tongue" .. i, { 0.5, 0.34, 0.3 }, { x, 0.74, -0.5 }, K.dark(P.shoe, 0.12))
		b:box("PantCuff" .. i, { 1.08, 0.3, 1.12 }, { x, 0.86, 0 }, K.light(P.pants, 0.12), { m = "Fabric" })
		b:box("Leg" .. i, { 1.0, 1.3, 1.02 }, { x, 1.6, 0 }, P.pants, { m = "Fabric" })
		b:box("CargoPocket" .. i, { 0.2, 0.55, 0.6 }, { x + sx * 0.55, 1.6, 0 }, K.light(P.pants, 0.12), { m = "Fabric" })
	end
	-- hoodie
	b:box("Hoodie", { 2.3, 1.95, 1.3 }, { 0, 3.15, 0 }, P.color)
	b:box("Hem", { 2.36, 0.24, 1.36 }, { 0, 2.24, 0 }, shirtD)
	b:box("Pocket", { 1.3, 0.55, 0.1 }, { 0, 2.72, -0.68 }, shirtD)
	if not b:chest(P, { y = 3.35, z = -0.65, w = 2.3, h = 1.6 }) then
	b:box("ChestBar", { 1.5, 0.34, 0.06 }, { 0, 3.5, -0.67 }, K.WHITE)
	b:box("ChestTag", { 0.34, 0.34, 0.08 }, { 0, 3.5, -0.7 }, P.accent, { r = { 0, 0, 45 } })
	end
	b:box("HoodCollar", { 1.7, 0.36, 1.35 }, { 0, 4.2, 0.06 }, shirtD)
	b:box("HoodBack", { 1.6, 1.0, 0.5 }, { 0, 3.95, 0.8 }, shirtD, { r = { 12, 0, 0 } })
	for i, sx in ipairs({ -1, 1 }) do
		b:box("String" .. i, { 0.09, 0.6, 0.06 }, { sx * 0.38, 3.85, -0.7 }, K.WHITE)
	end
	-- arms: left hangs, right holds the phone up
	b:box("ArmL", { 1.02, 1.75, 1.1 }, { -1.68, 3.2, 0 }, P.color)
	b:box("CuffL", { 1.08, 0.24, 1.16 }, { -1.68, 2.3, 0 }, shirtD)
	b:box("HandL", { 0.8, 0.42, 0.85 }, { -1.68, 2.0, 0 }, P.skin)
	b:limb("Block", "ArmR", { 1.68, 3.85, 0.2 }, { 1.68, 3.35, -1.25 }, 1.02, 1.1, P.color, { g = "armR" })
	b:limb("Block", "CuffR", { 1.68, 3.35, -1.25 }, { 1.68, 3.28, -1.47 }, 1.08, 1.16, shirtD, { g = "armR" })
	b:box("HandR", { 0.8, 0.75, 0.5 }, { 1.68, 3.3, -1.72 }, P.skin, { g = "armR" })
	b:phone({ 1.68, 4.0, -1.75 }, P.accent)
	b:prop(P, { -1.68, 1.85, 0 }, { scale = 1.15 })
	if P.prop == "phone" then
		b:box("Chain", { 0.9, 0.12, 0.08 }, { 0, 4.0, -0.7 }, K.GOLD, { m = "Metal" })
	end
	-- the classic round Roblox head and its simple face
	b:cyl("Head", "y", 1.45, 1.75, { 0, 5.1, 0 }, P.skin, { g = "head" })
	b:cyl("HeadTop", "y", 0.14, 1.55, { 0, 5.88, 0 }, P.skin, { g = "head" })
	local function face(n, w, h, x, y, c, rz)
		b:box(n, { w, h, 0.12 }, { x, y, -math.sqrt(0.875 ^ 2 - x * x) }, c, { g = "head", r = { 0, math.deg(math.asin(x / 0.875)), rz or 0 } })
	end
	for _, x in ipairs({ -0.3, 0.3 }) do
		face("Eye", 0.17, 0.36, x, 5.28, K.BLACK)
		face("Brow", 0.36, 0.1, x, 5.6, P.hair, (P.evil and 1 or -0.4) * (x > 0 and 18 or -18))
	end
	if not P.fem and not (P.beard == "full" or P.beard == "long" or P.beard == "stubble") then
		face("Smile", 0.42, 0.1, 0, 4.76, K.BLACK)
		face("SmileL", 0.2, 0.1, -0.29, 4.84, K.BLACK, -42)
		face("SmileR", 0.2, 0.1, 0.29, 4.84, K.BLACK, 42)
	end
	if K.ownHair(P) then
		b:cyl("HairTop", "y", 0.34, 1.9, { 0, 5.9, 0.04 }, P.hair, { g = "head" })
		b:box("HairBack", { 1.6, 1.1, 0.4 }, { 0, 5.5, 0.72 }, P.hair, { g = "head" })
		b:box("Fringe", { 1.1, 0.36, 0.3 }, { -0.12, 5.82, -0.82 }, P.hair, { g = "head", r = { 0, 0, 10 } })
	end
	b:traits(P, { y = 5.18, w = 1.75, h = 1.55, d = 1.75, top = 5.93, eye = 5.28, mouth = 4.79, ex = 0.3 })
	b:hat(P, { y = 6.0, w = 1.8, d = 1.8, round = P.hat == "Cap" })
	return K.finish(b, P, "drip", SKIP)
end

G.samples = K.Characters
return G
