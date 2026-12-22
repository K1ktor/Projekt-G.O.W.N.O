--!nonstrict
-- Influencer style: slim anime hero: spiky hair, huge eyes, long coat.
local K = require(script.Parent.StyleKit)
local G = {}
G.info = { order = 2, name = "ANIME HERO", note = "spiky hair, huge eyes, long coat" }

G.shoulder = { 0.98, 4.6, 0 } -- the raised arm swings around this point
local SKIP = { "EyeShine", "BootStrap", "Buckle", "TailTrim", "CollarBack", "PhoneCam" } -- details left out in the game (P.lite)

function G.build(P)
	local b = K.new()
	local coat, coatD = P.color, K.dark(P.color, 0.3)
	-- long slim legs in a power stance
	for i, sx in ipairs({ -1, 1 }) do
		local hip, knee, foot = { sx * 0.33, 3.1, 0 }, { sx * 0.52, 1.75, -0.08 }, { sx * 0.66, 0.5, 0.05 }
		b:limb("Block", "Thigh" .. i, hip, knee, 0.56, 0.6, P.pants, { extra = 0.12 })
		b:limb("Block", "Shin" .. i, knee, foot, 0.44, 0.48, P.pants)
		b:box("Boot" .. i, { 0.58, 0.72, 0.64 }, { sx * 0.67, 0.46, 0.05 }, P.shoe)
		b:box("BootToe" .. i, { 0.58, 0.34, 0.6 }, { sx * 0.67, 0.17, -0.45 }, P.shoe)
		b:box("BootStrap" .. i, { 0.64, 0.12, 0.7 }, { sx * 0.67, 0.66, 0.05 }, P.accent)
	end
	b:box("Belt", { 1.12, 0.2, 0.74 }, { 0, 3.12, 0 }, K.BLACK)
	b:box("Buckle", { 0.28, 0.24, 0.08 }, { 0, 3.12, -0.4 }, K.GOLD, { m = "Metal" })
	b:box("Waist", { 0.95, 0.75, 0.62 }, { 0, 3.55, 0 }, P.inner or "#26262E")
	b:box("Chest", { 1.3, 0.85, 0.76 }, { 0, 4.25, 0 }, P.inner or "#26262E")
	-- open coat: two front panels, back and flying tails
	b:box("CoatBack", { 1.6, 1.7, 0.2 }, { 0, 3.85, 0.45 }, coat)
	for i, sx in ipairs({ -1, 1 }) do
		b:box("CoatFront" .. i, { 0.42, 1.65, 0.92 }, { sx * 0.68, 3.88, -0.04 }, coat)
		b:box("Lapel" .. i, { 0.16, 1.2, 0.1 }, { sx * 0.45, 4.1, -0.5 }, P.accent, { r = { 0, 0, sx * -8 } })
		b:limb("Block", "CoatTail" .. i, { sx * 0.62, 3.15, 0.3 }, { sx * 1.05, 1.1, 1.0 }, 0.9, 0.14, coat)
		b:limb("Block", "TailTrim" .. i, { sx * 1.05, 1.1, 1.0 }, { sx * 1.09, 0.92, 1.06 }, 0.92, 0.17, P.accent)
	end
	if P.top == "suit" then
		b:box("Shirt", { 0.8, 1.5, 0.1 }, { 0, 3.95, -0.36 }, P.inner or K.WHITE)
		b:box("Tie", { 0.2, 1.1, 0.1 }, { 0, 4.05, -0.42 }, P.tie or "#B01E2E")
	else
		b:chest(P, { y = 4.0, z = -0.38, w = 0.92, h = 1.4 })
	end
	b:box("CollarBack", { 1.25, 0.5, 0.16 }, { 0, 4.85, 0.45 }, coatD, { r = { -10, 0, 0 } })
	b:box("CollarL", { 0.16, 0.45, 0.7 }, { -0.58, 4.82, 0.1 }, coatD, { r = { 0, 0, 14 } })
	b:box("CollarR", { 0.16, 0.45, 0.7 }, { 0.58, 4.82, 0.1 }, coatD, { r = { 0, 0, -14 } })
	b:cyl("Neck", "y", 0.4, 0.42, { 0, 4.8, 0 }, P.skin)
	-- left hand on the hip, right hand with the phone
	b:limb("Block", "UpperArmL", { -0.98, 4.5, 0 }, { -1.55, 3.7, 0.25 }, 0.5, 0.54, coat, { extra = 0.15 })
	b:limb("Block", "ForearmL", { -1.55, 3.7, 0.25 }, { -0.98, 3.2, -0.2 }, 0.46, 0.5, coat, { extra = 0.1 })
	b:box("HandL", { 0.36, 0.34, 0.4 }, { -0.88, 3.12, -0.3 }, P.skin)
	b:limb("Block", "UpperArmR", { 0.98, 4.5, 0 }, { 1.45, 3.75, -0.3 }, 0.5, 0.54, coat, { g = "armR", extra = 0.15 })
	b:limb("Block", "ForearmR", { 1.45, 3.75, -0.3 }, { 1.6, 4.45, -1.0 }, 0.46, 0.5, coat, { g = "armR", extra = 0.1 })
	b:box("HandR", { 0.34, 0.4, 0.34 }, { 1.63, 4.68, -1.2 }, P.skin, { g = "armR" })
	b:phone({ 1.63, 5.2, -1.28 }, P.accent, { scale = 0.85 })
	-- head
	local c, s = { 0, 5.72, 0 }, { 1.62, 1.6, 1.5 }
	b:ell("Head", s, c, P.skin, { g = "head" })
	b:ell("Chin", { 0.9, 0.85, 0.9 }, { 0, 5.2, -0.2 }, P.skin, { g = "head" })
	for i, sx in ipairs({ -1, 1 }) do
		local x, y = sx * 0.36, 5.64
		local z = K.front(c, s, 0.36, -0.08)
		local ry = sx * 22
		b:ell("EyeWhite" .. i, { 0.46, 0.62, 0.16 }, { x, y, z }, K.WHITE, { g = "head", r = { 0, -ry, 0 } })
		b:ell("Iris" .. i, { 0.34, 0.52, 0.12 }, { x, y - 0.02, z - 0.06 }, P.accent, { g = "head", r = { 0, -ry, 0 } })
		b:ell("Pupil" .. i, { 0.17, 0.32, 0.1 }, { x, y - 0.02, z - 0.1 }, K.BLACK, { g = "head" })
		b:ball("EyeShine" .. i, 0.12, { x + 0.08, y + 0.14, z - 0.14 }, K.WHITE, { g = "head", m = "Neon" })
		b:box("Lash" .. i, { 0.54, 0.1, 0.12 }, { x, y + 0.31, z - 0.03 }, K.BLACK, { g = "head", r = { 0, -ry, sx * (P.evil and 18 or -5) } })
	end
	b:box("Mouth", { 0.26, 0.07, 0.06 }, { 0.04, 5.12, -0.64 }, "#7A2A2A", { g = "head", r = { 0, 0, 10 } })
	-- hair: a cap plus long spikes swept up and back
	local own = K.ownHair(P)
	local cap = P.hat == "Cap"
	if own or cap then
		b:ell("HairCap", { 1.78, 1.2, 1.68 }, { 0, 6.1, 0.14 }, if cap then P.hatColor else P.hair, { g = "head" })
	end
	local spikes = {
		{ -0.5, 6.35, -0.2, -1.35, 7.0, -0.3 }, { 0.5, 6.35, -0.2, 1.35, 7.05, -0.2 }, { 0, 6.45, -0.1, -0.25, 7.55, 0.1 },
		{ 0.3, 6.4, 0.1, 0.75, 7.45, 0.35 }, { -0.4, 6.4, 0.3, -0.85, 7.3, 0.7 }, { -0.6, 6.0, 0.3, -1.5, 6.3, 0.75 },
		{ 0.6, 6.0, 0.3, 1.5, 6.35, 0.75 }, { 0, 6.1, 0.6, 0.1, 6.7, 1.5 }, { 0.3, 5.7, 0.5, 0.65, 5.3, 1.25 }, { -0.3, 5.7, 0.5, -0.65, 5.3, 1.25 },
	}
	if own then
		for i, q in ipairs(spikes) do
			b:limb("Ellipsoid", "Spike" .. i, { q[1], q[2], q[3] }, { q[4], q[5], q[6] }, 0.62, 0.62, P.hair, { g = "head", extra = 0.3 })
		end
	elseif cap then -- cap worn backwards, hair spikes stick out in front and below
		b:box("CapBill", { 1.1, 0.1, 0.8 }, { 0, 5.95, 1.2 }, K.dark(P.hatColor, 0.25), { g = "head", r = { 14, 0, 0 } })
		for i = 8, if P.hairStyle then 7 else 10 do
			local q = spikes[i]
			b:limb("Ellipsoid", "Spike" .. i, { q[1], q[2] - 0.25, q[3] - 0.05 }, { q[4] * 0.8, q[5] - (i == 8 and 1.45 or 0.2), q[6] - 0.2 }, 0.6, 0.5, P.hair, { g = "head", extra = 0.2 })
		end
	end
	for i, q in ipairs(if not (own or (cap and not P.hairStyle)) then {} else { { -0.45, -0.72, -0.62 }, { -0.1, -0.12, -0.82 }, { 0.32, 0.5, -0.72 } }) do
		b:limb("Ellipsoid", "Bang" .. i, { q[1], 6.4, q[3] + 0.1 }, { q[2], 5.82, q[3] - 0.12 }, 0.42, 0.26, P.hair, { g = "head", extra = 0.1 })
	end
	b:traits(P, { y = 5.72, w = 1.62, h = 1.6, d = 1.5, top = 6.48, eye = 5.64, mouth = 5.12, ex = 0.36, mz = -0.62, round = true })
	if P.hat == "Crown" then
		b:hat(P, { y = if own then 6.85 else 6.62, w = 1.35, d = 1.35 })
	elseif P.hat == "Horns" then
		b:hat(P, { y = 6.5, z = -0.35, w = 1.7, d = 1.6, round = true })
	end
	return K.finish(b, P, "anime", SKIP)
end

G.samples = K.Characters
return G
