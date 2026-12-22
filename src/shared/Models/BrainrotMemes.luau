--!nonstrict
-- BrainrotMemes: the "Italian brainrot" meme characters of the Brainrot Crate, one builder each, plain parts only.
-- InfluencerLooks picks one with { "meme", ..., meme = "tung" }; ModelLibrary puts it on the podium like every style.
-- Same space as InfluencerStyles: feet at y = 0, front = -Z, groups head (bobs) / armR (swings around spec.shoulder) / body.
-- To take a character out of the game (e.g. a rights claim): point its row in InfluencerLooks at another style and
-- rename it in Config. The id can stay, so nobody loses anything.
local K = require(script.Parent.InfluencerStyles.StyleKit)
local M = {}

local H, ARM = { g = "head" }, { g = "armR" }
local EYE = "#F7F7F2"
local SKIN = "#E3AE86"
local SIDES = { -1, 1 } -- the character's left, right

-- round eyes: white ball, pupil in front of it
local function eyes(b, x, y, z, d, iris)
	for i, sx in ipairs(SIDES) do
		b:ball("Eye" .. i, d, { sx * x, y, z }, EYE, H)
		if iris then
			b:ball("Iris" .. i, d * 0.66, { sx * x, y, z - d * 0.24 }, iris, H)
		end
		b:ball("Pupil" .. i, d * 0.44, { sx * x, y, z - d * 0.38 }, K.BLACK, H)
	end
end

-- a leg with a bare foot
local function bareLeg(b, i, hip, foot, w, color)
	b:tube("Leg" .. i, hip, { foot[1], foot[2] + 0.35, foot[3] }, w, color)
	b:ell("Foot" .. i, { w * 1.7, 0.5, w * 3.1 }, { foot[1], 0.25, foot[3] - w * 0.75 }, color)
	b:ell("Toes" .. i, { w * 1.9, 0.36, w * 0.9 }, { foot[1], 0.18, foot[3] - w * 2 }, K.light(color, 0.12))
end

local function sneaker(b, i, p, color)
	b:ell("Shoe" .. i, { 0.9, 0.75, 1.55 }, { p[1], 0.42, p[3] - 0.25 }, color)
	b:box("ShoeSole" .. i, { 0.84, 0.18, 1.45 }, { p[1], 0.09, p[3] - 0.25 }, K.WHITE)
	b:box("ShoeLace" .. i, { 0.42, 0.1, 0.5 }, { p[1], 0.74, p[3] - 0.42 }, K.WHITE, { r = { -18, 0, 0 } })
end

-- a wooden log with a face and a baseball bat
function M.tung(b)
	local wood, dark = "#A8703C", "#6B4220"
	local m = "Wood"
	for i, sx in ipairs(SIDES) do
		b:tube("Leg" .. i, { sx * 0.5, 2.0, 0 }, { sx * 0.58, 0.4, 0 }, 0.42, wood, { m = m })
		b:ell("Foot" .. i, { 0.75, 0.5, 1.35 }, { sx * 0.6, 0.25, -0.28 }, wood, { m = m })
	end
	b:cyl("Trunk", "y", 4.0, 2.15, { 0, 3.75, 0 }, wood, { g = "head", m = m })
	b:ell("TrunkTop", { 2.15, 1.3, 2.15 }, { 0, 5.75, 0 }, wood, { g = "head", m = m })
	b:ell("TrunkBottom", { 2.15, 0.9, 2.15 }, { 0, 1.78, 0 }, wood, { g = "head", m = m })
	eyes(b, 0.47, 4.95, -0.82, 0.9)
	for i, sx in ipairs(SIDES) do
		b:limb("Ellipsoid", "Brow" .. i, { sx * 0.2, 5.6, -1.04 }, { sx * 0.84, 5.52, -0.82 }, 0.2, 0.3, dark, { g = "head", m = m, extra = 0.15 })
		b:limb("Ellipsoid", "SmileEnd" .. i, { sx * 0.3, 3.5, -1.03 }, { sx * 0.7, 3.74, -0.82 }, 0.1, 0.14, "#3A1F0E", { g = "head", extra = 0.12 })
	end
	b:limb("Ellipsoid", "Nose", { 0, 4.85, -1.08 }, { 0, 4.3, -1.35 }, 0.4, 0.42, wood, { g = "head", m = m, extra = 0.2 })
	b:ell("Smile", { 0.8, 0.1, 0.2 }, { 0, 3.48, -1.03 }, "#3A1F0E", H)
	b:tube("ArmL", { -1.0, 3.5, 0 }, { -1.65, 2.3, -0.15 }, 0.34, wood, { m = m })
	b:ball("HandL", 0.55, { -1.7, 2.15, -0.2 }, wood, { m = m })
	b:tube("ArmR", { 1.0, 3.5, 0 }, { 1.95, 3.0, -0.75 }, 0.34, wood, { g = "armR", m = m })
	b:ball("HandR", 0.6, { 2.0, 3.05, -0.85 }, wood, { g = "armR", m = m })
	b:limb("Ellipsoid", "BatGrip", { 1.95, 2.55, -0.8 }, { 2.15, 4.2, -1.0 }, 0.26, 0.26, dark, { g = "armR", m = m, extra = 0.3 })
	b:limb("Ellipsoid", "Bat", { 2.08, 3.6, -0.93 }, { 2.4, 6.0, -1.2 }, 0.58, 0.58, "#C99A5E", { g = "armR", m = m, extra = 0.3 })
	return { 1.0, 3.5, 0 }
end

-- a shark on three legs in blue sneakers
function M.tralalero(b)
	local blue, belly = "#5E86A8", "#E6EBEE"
	b:limb("Ellipsoid", "Body", { 0, 2.75, 2.0 }, { 0, 4.3, -2.0 }, 2.3, 2.5, blue, { g = "head", extra = 0.5 })
	b:limb("Ellipsoid", "Belly", { 0, 2.5, 1.5 }, { 0, 3.7, -1.85 }, 1.95, 2.0, belly, { g = "head", extra = 0.2 })
	b:limb("Ellipsoid", "Snout", { 0, 4.15, -1.3 }, { 0, 4.75, -2.75 }, 1.6, 1.25, blue, { g = "head", extra = 0.3 })
	b:ell("Mouth", { 1.3, 0.8, 0.9 }, { 0, 3.72, -2.05 }, "#5A1420", H)
	for i = -2, 2 do
		b:box("Tooth" .. i, { 0.17, 0.26, 0.1 }, { i * 0.2, 3.98 - math.abs(i) * 0.05, -2.5 + math.abs(i) * 0.07 }, K.WHITE, { g = "head", r = { 0, 0, 45 } })
	end
	eyes(b, 0.82, 4.75, -1.55, 0.5)
	for i, sx in ipairs(SIDES) do
		for g = 0, 1 do
			b:box("Gill" .. i .. g, { 0.08, 0.7, 0.08 }, { sx * 1.14, 3.9 - g * 0.12, -0.5 + g * 0.32 }, K.dark(blue, 0.4), { g = "head", r = { 18, 0, 0 } })
		end
	end
	b:limb("Ellipsoid", "Dorsal", { 0, 4.2, -0.1 }, { 0, 5.95, 0.75 }, 0.26, 1.2, blue, H)
	b:limb("Ellipsoid", "TailUp", { 0, 2.7, 2.1 }, { 0, 4.6, 2.55 }, 0.24, 0.8, blue)
	b:limb("Ellipsoid", "TailDown", { 0, 2.9, 2.1 }, { 0, 1.7, 2.5 }, 0.24, 0.6, blue)
	b:limb("Ellipsoid", "FinL", { -0.8, 3.4, -0.5 }, { -2.3, 2.55, 0 }, 0.9, 0.26, blue)
	b:limb("Ellipsoid", "FinR", { 0.8, 3.4, -0.5 }, { 2.3, 2.55, 0 }, 0.9, 0.26, blue, ARM)
	for i, q in ipairs({ { -0.72, -0.75, 2.6 }, { 0.72, -0.75, 2.6 }, { 0, 1.35, 2.2 } }) do
		b:tube("Leg" .. i, { q[1] * 0.8, q[3], q[2] }, { q[1], 0.75, q[2] }, 0.46, blue)
		sneaker(b, i, { q[1], 0, q[2] }, "#1F5BD6")
	end
	return { 0.8, 3.4, -0.5 }
end

-- a cow whose body is Saturn, on human legs
function M.vaca(b)
	local planet = "#E0B070"
	for i, sx in ipairs(SIDES) do
		bareLeg(b, i, { sx * 0.6, 2.0, 0 }, { sx * 0.75, 0, 0 }, 0.52, SKIN)
	end
	local c = { 0, 3.05, 0.2 }
	b:ball("Planet", 2.9, c, planet)
	b:cyl("BandA", "y", 0.34, 2.8, { 0, 3.45, 0.2 }, "#C98A4E")
	b:cyl("BandB", "y", 0.26, 2.76, { 0, 2.5, 0.2 }, "#F2D09A")
	for i, q in ipairs({ { 5.3, 0.07, "#B98F5C" }, { 4.7, 0.1, "#F0D8A8" }, { 3.9, 0.13, "#A67C4C" } }) do
		b:part("Cylinder", "Ring" .. i, { q[2], q[1], q[1] }, c, q[3], { r = { 0, 0, 102 } })
	end
	b:tube("Neck", { 0, 4.0, -0.4 }, { 0, 4.9, -0.75 }, 0.95, K.WHITE, H)
	b:ell("Head", { 1.5, 1.6, 1.6 }, { 0, 5.2, -0.85 }, K.WHITE, H)
	b:ell("Patch", { 0.8, 0.95, 0.9 }, { 0.42, 5.5, -1.05 }, "#2A2626", H)
	b:ell("Muzzle", { 1.25, 0.9, 0.95 }, { 0, 4.75, -1.6 }, "#F0A6A6", H)
	for i, sx in ipairs(SIDES) do
		b:ell("Nostril" .. i, { 0.16, 0.22, 0.12 }, { sx * 0.28, 4.88, -2.05 }, "#8A4650", H)
		b:limb("Ellipsoid", "Ear" .. i, { sx * 0.6, 5.55, -0.7 }, { sx * 1.45, 5.4, -0.7 }, 0.45, 0.28, i == 1 and K.WHITE or "#2A2626", H)
		b:limb("Ellipsoid", "Horn" .. i, { sx * 0.42, 5.8, -0.7 }, { sx * 0.72, 6.5, -0.75 }, 0.26, 0.26, "#EFE3C4", H)
	end
	b:ell("Lips", { 0.7, 0.1, 0.12 }, { 0, 4.55, -2.02 }, "#8A4650", H)
	eyes(b, 0.4, 5.38, -1.5, 0.42)
end

-- a crocodile head on a twin-engine bomber
function M.bombardiro(b)
	local green, plane = "#5F7D3C", "#6C7458"
	local dark = K.dark(plane, 0.35)
	b:limb("Ellipsoid", "Fuselage", { 0, 3.4, -1.1 }, { 0, 3.7, 2.45 }, 1.7, 1.7, plane, { extra = 0.6 })
	b:box("Wing", { 5.9, 0.2, 1.35 }, { 0, 3.5, 0.3 }, plane)
	b:box("WingStripeL", { 0.3, 0.22, 1.36 }, { -2.5, 3.5, 0.3 }, K.WHITE)
	b:box("WingStripeR", { 0.3, 0.22, 1.36 }, { 2.5, 3.5, 0.3 }, K.WHITE)
	b:box("TailWing", { 2.3, 0.16, 0.7 }, { 0, 3.95, 2.15 }, plane)
	b:limb("Ellipsoid", "TailFin", { 0, 3.8, 1.9 }, { 0, 5.4, 2.35 }, 0.22, 1.0, plane)
	for i, sx in ipairs(SIDES) do
		local o = { g = i == 2 and "armR" or "body" }
		b:cyl("Engine" .. i, "z", 1.6, 0.8, { sx * 1.6, 3.4, -0.25 }, dark)
		b:box("PropA" .. i, { 0.2, 2.0, 0.08 }, { sx * 1.6, 3.4, -1.15 }, "#2A2C2E", { g = o.g, r = { 0, 0, 25 } })
		b:box("PropB" .. i, { 2.0, 0.2, 0.08 }, { sx * 1.6, 3.4, -1.15 }, "#2A2C2E", { g = o.g, r = { 0, 0, 25 } })
		b:ball("PropHub" .. i, 0.36, { sx * 1.6, 3.4, -1.2 }, "#D8A020", o)
		b:tube("Gear" .. i, { sx * 1.2, 3.0, 0 }, { sx * 1.25, 0.6, 0 }, 0.2, "#9AA0A6", { open = true })
		b:cyl("Wheel" .. i, "x", 0.4, 1.1, { sx * 1.25, 0.55, 0 }, "#1D1E21")
		b:cyl("WheelHub" .. i, "x", 0.44, 0.5, { sx * 1.25, 0.55, 0 }, "#9AA0A6")
		b:ell("Bomb" .. i, { 0.6, 0.6, 1.6 }, { sx * 0.45, 2.4, 0.35 }, "#3C4238")
		b:box("BombFin" .. i, { 0.62, 0.62, 0.12 }, { sx * 0.45, 2.4, 1.05 }, "#C83A30", { r = { 0, 0, 45 } })
	end
	b:tube("TailGear", { 0, 3.1, 1.9 }, { 0, 0.5, 1.9 }, 0.16, "#9AA0A6", { open = true })
	b:cyl("TailWheel", "x", 0.24, 0.6, { 0, 0.3, 1.9 }, "#1D1E21")
	-- the head
	b:ell("Head", { 1.7, 1.55, 1.7 }, { 0, 3.75, -1.3 }, green, H)
	b:box("JawTop", { 1.15, 0.42, 1.7 }, { 0, 3.85, -2.35 }, green, { g = "head", r = { 6, 0, 0 } })
	b:box("JawLow", { 1.05, 0.3, 1.6 }, { 0, 3.1, -2.15 }, "#A9B96E", { g = "head", r = { -10, 0, 0 } })
	b:box("Throat", { 0.9, 0.5, 0.9 }, { 0, 3.45, -1.9 }, "#7A2A30", H)
	for i, sx in ipairs(SIDES) do
		for t = 0, 3 do
			b:box("Tooth" .. i .. t, { 0.13, 0.24, 0.16 }, { sx * 0.5, 3.6 - t * 0.03, -1.9 - t * 0.38 }, K.WHITE, { g = "head", r = { 45, 0, 0 } })
		end
		b:ball("Bump" .. i, 0.62, { sx * 0.45, 4.45, -1.5 }, green, H)
		b:ell("Nostril" .. i, { 0.28, 0.24, 0.3 }, { sx * 0.28, 4.08, -3.0 }, K.dark(green, 0.2), H)
	end
	eyes(b, 0.45, 4.52, -1.66, 0.46, "#E8C22A")
	return { 1.6, 3.4, -1.15 }, true
end

-- a ballerina with a cappuccino cup for a head
function M.ballerina(b)
	local pink, cup = "#F59AC0", "#F6F2EA"
	b:tube("LegR", { 0.18, 2.5, 0 }, { 0.12, 0.75, 0 }, 0.36, SKIN)
	b:limb("Ellipsoid", "ShoeR", { 0.12, 1.0, 0 }, { 0.1, 0.02, -0.05 }, 0.42, 0.46, pink)
	b:tube("ThighL", { -0.2, 2.5, 0 }, { -1.25, 2.0, -0.5 }, 0.36, SKIN)
	b:tube("ShinL", { -1.25, 2.0, -0.5 }, { -0.35, 1.35, -0.25 }, 0.32, SKIN)
	b:limb("Ellipsoid", "ShoeL", { -0.6, 1.5, -0.3 }, { 0.05, 1.05, -0.25 }, 0.38, 0.4, pink)
	b:cyl("TutuLow", "y", 0.1, 3.3, { 0, 2.62, 0 }, K.light(pink, 0.45), { r = { 0, 0, 90 } })
	b:cyl("Tutu", "y", 0.14, 2.9, { 0, 2.76, 0 }, pink)
	b:cyl("TutuTop", "y", 0.14, 2.2, { 0, 2.9, 0 }, K.light(pink, 0.3))
	b:ell("Torso", { 1.05, 1.6, 0.8 }, { 0, 3.35, 0 }, pink)
	b:cyl("Neck", "y", 0.5, 0.3, { 0, 4.15, 0 }, SKIN)
	-- arms: one over the head, one low and round
	b:tube("ArmL", { -0.45, 3.85, 0 }, { -1.35, 3.35, -0.35 }, 0.26, SKIN)
	b:tube("ForearmL", { -1.35, 3.35, -0.35 }, { -0.75, 2.95, -1.2 }, 0.23, SKIN)
	b:tube("ArmR", { 0.45, 3.85, 0 }, { 1.65, 4.6, 0 }, 0.26, SKIN, ARM)
	b:tube("ForearmR", { 1.65, 4.6, 0 }, { 1.35, 6.1, -0.1 }, 0.23, SKIN, ARM)
	-- the cup
	b:cyl("CupFoot", "y", 0.2, 1.1, { 0, 4.42, 0 }, cup, H)
	b:ell("CupBowl", { 2.0, 1.5, 2.0 }, { 0, 5.1, 0 }, cup, H)
	b:cyl("Cup", "y", 0.85, 2.0, { 0, 5.5, 0 }, cup, H)
	b:cyl("Coffee", "y", 0.06, 1.8, { 0, 5.94, 0 }, "#8A5530", H)
	b:ell("Foam", { 1.1, 0.14, 1.1 }, { 0, 5.97, 0 }, "#F3E2C8", H)
	b:cyl("Handle", "z", 0.24, 0.95, { -1.15, 5.3, 0 }, cup, H)
	b:cyl("HandleHole", "z", 0.26, 0.5, { -1.22, 5.3, 0 }, "#B9AFA0", H)
	eyes(b, 0.4, 5.45, -0.86, 0.38)
	for i, sx in ipairs(SIDES) do
		b:limb("Ellipsoid", "Lash" .. i, { sx * 0.26, 5.7, -1.0 }, { sx * 0.72, 5.74, -0.84 }, 0.09, 0.12, K.BLACK, H)
		b:ell("Blush" .. i, { 0.3, 0.18, 0.12 }, { sx * 0.6, 5.12, -0.8 }, pink, H)
	end
	b:ell("Lips", { 0.36, 0.18, 0.16 }, { 0, 5.0, -0.99 }, "#D8345F", H)
	return { 0.45, 3.85, 0 }
end

-- a takeaway coffee cup dressed as a ninja, two katanas
function M.assassino(b)
	local black = "#1E1F26"
	for i, sx in ipairs(SIDES) do
		b:tube("Leg" .. i, { sx * 0.5, 2.0, 0 }, { sx * 0.65, 0.4, 0 }, 0.46, black)
		b:ell("Shoe" .. i, { 0.75, 0.5, 1.2 }, { sx * 0.68, 0.25, -0.22 }, black)
		b:cyl("Wrap" .. i, "y", 0.16, 0.54, { sx * 0.62, 0.85, 0 }, "#E8E4DA")
	end
	-- cup: wider towards the top
	b:cyl("CupA", "y", 1.1, 1.9, { 0, 2.35, 0 }, "#F4EFE6", H)
	b:cyl("Sleeve", "y", 1.2, 2.15, { 0, 3.25, 0 }, "#9A6A3E", H)
	b:cyl("CupB", "y", 1.4, 2.3, { 0, 4.45, 0 }, "#F4EFE6", H)
	b:cyl("Lid", "y", 0.32, 2.55, { 0, 5.25, 0 }, K.WHITE, H)
	b:cyl("LidTop", "y", 0.26, 2.1, { 0, 5.52, 0 }, K.WHITE, H)
	b:cyl("MaskLow", "y", 0.62, 2.38, { 0, 3.98, 0 }, black, H)
	b:cyl("MaskTop", "y", 0.42, 2.4, { 0, 4.9, 0 }, black, H)
	b:ball("Knot", 0.4, { 0, 4.9, 1.2 }, black, H)
	b:limb("Block", "TieA", { 0, 4.9, 1.25 }, { -0.75, 4.2, 1.6 }, 0.3, 0.07, black, H)
	b:limb("Block", "TieB", { 0, 4.9, 1.25 }, { 0.45, 4.0, 1.65 }, 0.3, 0.07, black, H)
	eyes(b, 0.44, 4.46, -0.98, 0.42)
	for i, sx in ipairs(SIDES) do
		b:limb("Block", "Brow" .. i, { sx * 0.14, 4.6, -1.2 }, { sx * 0.8, 4.82, -0.98 }, 0.14, 0.12, black, H)
	end
	b:cyl("Belt", "y", 0.26, 2.02, { 0, 2.72, 0 }, "#B8242E", H)
	local function katana(n, hand, tip, g)
		local o = { g = g }
		local function at(t)
			return { hand[1] + (tip[1] - hand[1]) * t, hand[2] + (tip[2] - hand[2]) * t, hand[3] + (tip[3] - hand[3]) * t }
		end
		b:limb("Block", "Grip" .. n, at(-0.16), at(0.12), 0.17, 0.2, "#B8242E", o)
		b:limb("Block", "Guard" .. n, at(0.12), at(0.15), 0.42, 0.42, K.GOLD, o)
		b:limb("Block", "Blade" .. n, at(0.15), at(1), 0.08, 0.24, "#DCE4EC", { g = g, m = "Metal" })
	end
	b:tube("ArmL", { -1.0, 3.5, 0 }, { -1.9, 2.7, -0.5 }, 0.42, black)
	b:ball("HandL", 0.52, { -1.95, 2.65, -0.58 }, SKIN)
	katana("L", { -1.95, 2.65, -0.62 }, { -2.75, 5.0, -1.1 }, "body")
	b:tube("ArmR", { 1.0, 3.5, 0 }, { 1.9, 3.3, -0.7 }, 0.42, black, ARM)
	b:ball("HandR", 0.52, { 1.95, 3.32, -0.8 }, SKIN, ARM)
	katana("R", { 1.95, 3.32, -0.84 }, { 2.7, 5.9, -1.3 }, "armR")
	return { 1.0, 3.5, 0 }
end

-- a goose that is also a fighter jet
function M.gusini(b)
	local jet, white, orange = "#8E99A5", "#F2F2EE", "#F08A24"
	b:limb("Ellipsoid", "Body", { 0, 2.8, -1.1 }, { 0, 3.1, 2.1 }, 1.7, 1.5, white, { extra = 0.4 })
	b:limb("Block", "JetBack", { 0, 3.35, -0.5 }, { 0, 3.45, 2.2 }, 1.2, 0.8, jet)
	for i, sx in ipairs(SIDES) do
		local g = i == 2 and "armR" or "body"
		b:box("Wing" .. i, { 2.3, 0.16, 1.3 }, { sx * 1.75, 3.0, 0.75 }, jet, { g = g, r = { 0, sx * -24, 0 } })
		b:box("WingTip" .. i, { 0.35, 0.18, 1.1 }, { sx * 2.72, 3.0, 1.15 }, "#C83A30", { g = g, r = { 0, sx * -24, 0 } })
		b:limb("Ellipsoid", "Missile" .. i, { sx * 1.6, 2.7, 1.4 }, { sx * 1.6, 2.7, -0.5 }, 0.32, 0.32, K.WHITE, { g = g })
		b:ball("MissileTip" .. i, 0.26, { sx * 1.6, 2.7, -0.42 }, "#C83A30", { g = g })
		b:limb("Block", "Fin" .. i, { sx * 0.55, 3.5, 1.7 }, { sx * 0.95, 4.7, 2.2 }, 0.12, 0.8, jet)
		b:cyl("Nozzle" .. i, "z", 0.6, 0.62, { sx * 0.38, 3.3, 2.35 }, "#3A3F46")
		b:cyl("Flame" .. i, "z", 0.12, 0.44, { sx * 0.38, 3.3, 2.62 }, "#FF9A2A", { m = "Neon" })
		b:tube("Leg" .. i, { sx * 0.5, 2.3, 0.2 }, { sx * 0.55, 0.3, 0.2 }, 0.26, orange)
		b:ell("Foot" .. i, { 0.95, 0.26, 1.2 }, { sx * 0.58, 0.13, -0.15 }, orange)
	end
	b:tube("Neck", { 0, 3.0, -1.0 }, { 0, 5.3, -1.35 }, 0.72, white, H)
	b:ell("Head", { 1.1, 1.05, 1.3 }, { 0, 5.55, -1.5 }, white, H)
	b:limb("Ellipsoid", "Beak", { 0, 5.5, -1.95 }, { 0, 5.35, -2.85 }, 0.62, 0.36, orange, { g = "head", extra = 0.2 })
	b:ell("BeakLow", { 0.5, 0.18, 0.8 }, { 0, 5.22, -2.3 }, K.dark(orange, 0.2), H)
	b:ball("Knob", 0.36, { 0, 5.78, -2.05 }, orange, H)
	eyes(b, 0.44, 5.72, -1.72, 0.34)
	return { 0.7, 3.0, 0.6 }, true
end

-- a chimp in a half-peeled banana
function M.chimpanzini(b)
	local peel, flesh, fur, face = "#F5CF2E", "#FBEFC0", "#4A3020", "#D9A37A"
	for i, sx in ipairs(SIDES) do
		b:tube("Leg" .. i, { sx * 0.45, 1.5, 0 }, { sx * 0.7, 0.35, -0.05 }, 0.42, fur)
		b:ell("Foot" .. i, { 0.7, 0.45, 1.25 }, { sx * 0.74, 0.22, -0.3 }, face)
	end
	b:limb("Ellipsoid", "BananaLow", { 0, 1.1, 0.35 }, { 0, 2.8, -0.1 }, 1.65, 1.6, peel, { extra = 0.5 })
	b:limb("Ellipsoid", "BananaMid", { 0, 2.0, -0.05 }, { 0, 4.1, 0 }, 1.9, 1.8, peel, { extra = 0.4 })
	b:limb("Ellipsoid", "BananaIn", { 0, 3.2, 0 }, { 0, 4.7, 0.1 }, 1.6, 1.5, flesh, { extra = 0.4 })
	b:ell("Stub", { 0.4, 0.5, 0.4 }, { 0, 0.85, 0.5 }, "#6B4A1E")
	-- peel flaps
	for i, a in ipairs({ 35, 145, 215, 325 }) do
		local x, z = math.cos(math.rad(a)), math.sin(math.rad(a))
		b:limb("Ellipsoid", "Flap" .. i, { x * 0.75, 4.0, z * 0.7 }, { x * 1.75, 3.1, z * 1.45 }, 0.8, 0.22, peel, { extra = 0.4 })
	end
	b:ell("Head", { 1.85, 1.75, 1.7 }, { 0, 5.35, 0 }, fur, H)
	b:ell("FaceTop", { 1.35, 0.95, 0.7 }, { 0, 5.5, -0.62 }, face, H)
	b:ell("Muzzle", { 1.2, 0.85, 0.9 }, { 0, 4.95, -0.75 }, face, H)
	b:ell("Mouth", { 0.75, 0.24, 0.16 }, { 0, 4.82, -1.18 }, "#5A2020", H)
	for i, sx in ipairs(SIDES) do
		b:ell("Ear" .. i, { 0.45, 0.7, 0.4 }, { sx * 1.0, 5.4, 0 }, face, H)
		b:ell("Nostril" .. i, { 0.1, 0.08, 0.1 }, { sx * 0.1, 5.16, -1.19 }, "#5A2F1E", H)
	end
	eyes(b, 0.32, 5.6, -0.86, 0.38)
	b:tube("ArmL", { -0.85, 3.6, -0.1 }, { -1.75, 2.4, -0.35 }, 0.42, fur)
	b:ball("HandL", 0.55, { -1.8, 2.25, -0.4 }, face)
	b:tube("ArmR", { 0.85, 3.6, -0.1 }, { 1.85, 4.5, -0.5 }, 0.42, fur, ARM)
	b:ball("HandR", 0.55, { 1.92, 4.65, -0.56 }, face, ARM)
	return { 0.85, 3.6, -0.1 }
end

-- a cactus with an elephant's head, in sandals
function M.lirili(b)
	local green, grey = "#4E9A48", "#9AA0A8"
	local rib = K.dark(green, 0.25)
	for i, sx in ipairs(SIDES) do
		b:tube("Leg" .. i, { sx * 0.6, 2.2, 0 }, { sx * 0.75, 0.55, 0 }, 0.85, green)
		b:box("Sandal" .. i, { 1.05, 0.2, 1.7 }, { sx * 0.78, 0.1, -0.2 }, "#8A5A30")
		b:ell("Foot" .. i, { 0.95, 0.6, 1.5 }, { sx * 0.78, 0.42, -0.2 }, green)
		b:box("Strap" .. i, { 1.04, 0.5, 0.26 }, { sx * 0.78, 0.46, -0.42 }, "#6B4220")
	end
	b:ell("Body", { 2.3, 3.4, 2.1 }, { 0, 3.0, 0 }, green)
	for i, x in ipairs({ -0.62, 0, 0.62 }) do
		b:ell("Rib" .. i, { 0.16, 2.9 - math.abs(x) * 0.7, 0.2 }, { x, 3.0, -1.02 + math.abs(x) * 0.28 }, rib)
		b:box("Spine" .. i, { 0.3, 0.06, 0.06 }, { x, 3.3 - i * 0.25, -1.14 + math.abs(x) * 0.28 }, "#F4F0D8", { r = { 0, 0, 40 } })
	end
	b:tube("ArmL", { -0.9, 3.1, 0 }, { -1.75, 3.1, 0 }, 0.6, green)
	b:tube("ArmL2", { -1.75, 3.1, 0 }, { -1.8, 4.0, 0 }, 0.55, green)
	b:tube("ArmR", { 0.9, 2.8, 0 }, { 1.8, 2.8, 0 }, 0.6, green, ARM)
	b:tube("ArmR2", { 1.8, 2.8, 0 }, { 1.85, 3.9, 0 }, 0.55, green, ARM)
	b:ell("Head", { 1.9, 1.75, 1.7 }, { 0, 5.3, -0.1 }, grey, H)
	for i, sx in ipairs(SIDES) do
		b:ell("Ear" .. i, { 1.35, 1.75, 0.26 }, { sx * 1.4, 5.35, 0.15 }, grey, { g = "head", r = { 0, sx * 18, 0 } })
		b:ell("EarIn" .. i, { 0.95, 1.3, 0.2 }, { sx * 1.4, 5.32, 0.05 }, "#D9A6A6", { g = "head", r = { 0, sx * 18, 0 } })
		b:limb("Ellipsoid", "Tusk" .. i, { sx * 0.42, 4.85, -0.8 }, { sx * 0.55, 4.25, -1.45 }, 0.2, 0.2, "#F6F0DC", { g = "head", extra = 0.15 })
	end
	b:tube("TrunkA", { 0, 5.1, -0.8 }, { 0, 4.3, -1.35 }, 0.58, grey, H)
	b:tube("TrunkB", { 0, 4.3, -1.35 }, { 0, 3.3, -1.45 }, 0.46, grey, H)
	b:tube("TrunkC", { 0, 3.3, -1.45 }, { 0, 2.95, -1.95 }, 0.38, grey, H)
	eyes(b, 0.45, 5.6, -0.8, 0.36)
	return { 0.9, 2.8, 0 }
end

-- half tree, half long-nosed monkey, huge feet
function M.patapim(b)
	local bark, leaf, face = "#6E4A2C", "#3E8A3A", "#D49A6C"
	local W = { m = "Wood" }
	for i, sx in ipairs(SIDES) do
		b:tube("Leg" .. i, { sx * 0.5, 2.2, 0 }, { sx * 0.85, 0.5, 0 }, 0.5, bark, W)
		b:ell("Foot" .. i, { 1.25, 0.6, 2.1 }, { sx * 0.92, 0.3, -0.5 }, face)
		for t = -1, 1 do
			b:ball("Toe" .. i .. t, 0.4, { sx * 0.92 + t * 0.38, 0.22, -1.5 + math.abs(t) * 0.12 }, K.light(face, 0.1))
		end
		b:limb("Ellipsoid", "Root" .. i, { sx * 0.4, 2.0, 0.3 }, { sx * 1.0, 0.7, 0.9 }, 0.3, 0.3, bark, W)
	end
	b:cyl("Trunk", "y", 2.4, 1.5, { 0, 3.0, 0 }, bark, W)
	for i, q in ipairs({ { 0, 2.2, -0.35, 1.9 }, { -0.75, 2.7, 0.1, 1.4 }, { 0.75, 2.7, 0.1, 1.4 }, { 0, 3.3, 0.6, 1.7 } }) do
		b:ball("Bush" .. i, q[4], { q[1], q[2], q[3] }, i % 2 == 0 and leaf or K.light(leaf, 0.12), { m = "LeafyGrass" })
	end
	b:ell("Head", { 1.9, 1.8, 1.7 }, { 0, 5.0, 0 }, "#A8683A", H)
	b:ell("Face", { 1.45, 1.4, 0.8 }, { 0, 4.95, -0.6 }, face, H)
	b:limb("Ellipsoid", "Nose", { 0, 5.1, -0.95 }, { 0, 4.1, -1.75 }, 0.62, 0.66, K.mix(face, "#E07858", 0.35), { g = "head", extra = 0.35 })
	b:ell("Mouth", { 0.8, 0.2, 0.2 }, { 0, 4.42, -0.88 }, "#5A2A20", H)
	eyes(b, 0.36, 5.32, -0.88, 0.4)
	for i, sx in ipairs(SIDES) do
		b:ell("Ear" .. i, { 0.35, 0.55, 0.35 }, { sx * 0.98, 5.0, 0 }, face, H)
	end
	for i, q in ipairs({ { -0.5, 5.85, 0.1, 1.0 }, { 0.5, 5.85, 0.1, 1.0 }, { 0, 6.1, 0, 1.1 } }) do
		b:ball("Leaves" .. i, q[4], { q[1], q[2], q[3] }, i == 3 and K.light(leaf, 0.12) or leaf, { g = "head", m = "LeafyGrass" })
	end
	b:tube("ArmL", { -0.7, 3.8, 0 }, { -1.9, 2.2, -0.3 }, 0.34, bark, W)
	b:ball("HandL", 0.62, { -1.98, 2.0, -0.35 }, face)
	b:tube("ArmR", { 0.7, 3.8, 0 }, { 1.95, 4.4, -0.5 }, 0.34, bark, { g = "armR", m = "Wood" })
	b:ball("HandR", 0.62, { 2.08, 4.55, -0.55 }, face, ARM)
	return { 0.7, 3.8, 0 }
end

-- a frog's head on a car tyre, on human legs
function M.boneca(b)
	local green = "#6BA644"
	for i, sx in ipairs(SIDES) do
		bareLeg(b, i, { sx * 0.6, 2.0, 0 }, { sx * 0.75, 0, 0 }, 0.56, SKIN)
	end
	b:cyl("Tyre", "z", 1.15, 3.1, { 0, 2.95, 0.05 }, "#232427")
	b:cyl("TyreRim", "z", 1.25, 1.9, { 0, 2.95, 0.05 }, "#3A3C40")
	b:cyl("Hub", "z", 1.32, 1.5, { 0, 2.95, 0.05 }, "#B4BAC0", { m = "Metal" })
	b:cyl("HubCap", "z", 1.4, 0.6, { 0, 2.95, 0.05 }, "#7C838A", { m = "Metal" })
	for i = 0, 7 do -- tread blocks
		local a = math.rad(i * 45 + 22.5)
		b:box("Tread" .. i, { 0.4, 0.16, 1.2 }, { math.cos(a) * 1.55, 2.95 + math.sin(a) * 1.55, 0.05 }, "#17181A", { r = { 0, 0, i * 45 + 22.5 - 90 } })
	end
	b:ell("Head", { 2.5, 1.65, 2.0 }, { 0, 5.05, -0.1 }, green, H)
	b:ell("Chin", { 2.2, 0.95, 1.8 }, { 0, 4.72, -0.22 }, "#D9E2A0", H)
	b:ell("Mouth", { 1.7, 0.1, 0.5 }, { 0, 4.95, -0.98 }, "#4A2A20", H)
	for i, sx in ipairs(SIDES) do
		b:ball("EyeBump" .. i, 0.85, { sx * 0.7, 5.8, -0.2 }, green, H)
		b:ell("Nostril" .. i, { 0.1, 0.08, 0.1 }, { sx * 0.18, 5.3, -1.04 }, "#38561F", H)
	end
	eyes(b, 0.7, 5.86, -0.42, 0.62, "#E8B820")
end

-- a camel with a fridge for a body, in boots
function M.camelo(b)
	local fur, steel = "#C99A5C", "#DDE3E8"
	for i, q in ipairs({ { -0.8, -0.55 }, { 0.8, -0.55 }, { -0.8, 0.95 }, { 0.8, 0.95 } }) do
		b:tube("Leg" .. i, { q[1], 2.0, q[2] }, { q[1], 0.7, q[2] }, 0.42, fur, { open = true })
		b:cyl("Boot" .. i, "y", 0.75, 0.66, { q[1], 0.55, q[2] }, "#6B3F20")
		b:ell("BootToe" .. i, { 0.68, 0.46, 1.0 }, { q[1], 0.23, q[2] - 0.22 }, "#6B3F20")
	end
	b:box("Fridge", { 2.4, 2.9, 2.1 }, { 0, 3.3, 0.25 }, steel)
	b:box("DoorLow", { 2.3, 1.75, 0.12 }, { 0, 2.8, -0.85 }, K.WHITE)
	b:box("DoorTop", { 2.3, 0.95, 0.12 }, { 0, 4.23, -0.85 }, K.WHITE)
	b:box("HandleLow", { 0.12, 0.9, 0.16 }, { -0.9, 2.95, -0.98 }, "#7C858E", { m = "Metal" })
	b:box("HandleTop", { 0.12, 0.5, 0.16 }, { -0.9, 4.2, -0.98 }, "#7C858E", { m = "Metal" })
	b:box("Magnet1", { 0.26, 0.26, 0.06 }, { 0.5, 4.35, -0.94 }, "#E8484A", { r = { 0, 0, 12 } })
	b:box("Magnet2", { 0.3, 0.2, 0.06 }, { 0.7, 3.2, -0.94 }, "#3C8CE8", { r = { 0, 0, -8 } })
	b:ell("Hump", { 1.6, 1.5, 1.4 }, { 0, 4.8, 0.65 }, fur)
	b:tube("NeckA", { 0, 4.4, -0.3 }, { 0, 4.75, -1.0 }, 0.7, fur, H)
	b:tube("NeckB", { 0, 4.75, -1.0 }, { 0, 5.9, -1.1 }, 0.62, fur, H)
	b:ell("Head", { 0.95, 0.95, 1.2 }, { 0, 6.1, -1.25 }, fur, H)
	b:ell("Muzzle", { 0.8, 0.66, 0.95 }, { 0, 5.92, -1.85 }, K.light(fur, 0.2), H)
	b:ell("Mouth", { 0.6, 0.08, 0.3 }, { 0, 5.78, -2.2 }, "#6B4220", H)
	for i, sx in ipairs(SIDES) do
		b:limb("Ellipsoid", "Ear" .. i, { sx * 0.3, 6.45, -1.0 }, { sx * 0.62, 6.85, -0.95 }, 0.24, 0.16, fur, { g = "head", extra = 0.1 })
		b:ell("Nostril" .. i, { 0.1, 0.12, 0.1 }, { sx * 0.18, 6.05, -2.27 }, "#6B4220", H)
	end
	b:ell("Tuft", { 0.6, 0.4, 0.6 }, { 0, 6.6, -1.1 }, K.dark(fur, 0.3), H)
	eyes(b, 0.36, 6.28, -1.6, 0.34)
end

-- a cat with a shrimp's body
function M.trippi(b)
	local pink, fur = "#F28C6A", "#B9AFA6"
	local path = { { 0, 4.4, -0.2, 1.7 }, { 0, 3.5, 0.35, 1.9 }, { 0, 2.5, 0.55, 1.8 }, { 0, 1.6, 0.35, 1.5 }, { 0, 0.95, -0.2, 1.15 } }
	for i, q in ipairs(path) do
		b:ell("Shell" .. i, { q[4], 1.25, q[4] * 0.95 }, { q[1], q[2], q[3] }, i % 2 == 0 and K.light(pink, 0.28) or pink)
	end
	for i, sx in ipairs(SIDES) do
		b:limb("Ellipsoid", "TailFan" .. i, { sx * 0.15, 0.7, -0.6 }, { sx * 0.8, 0.2, -1.6 }, 0.62, 0.24, "#E0603C", { extra = 0.2 })
		for t = 0, 2 do
			b:limb("Ellipsoid", "Leg" .. i .. t, { sx * 0.5, 3.4 - t * 0.7, -0.35 + t * 0.15 }, { sx * 1.0, 2.8 - t * 0.7, -1.0 + t * 0.1 }, 0.2, 0.2, "#E0603C", { extra = 0.15 })
		end
		b:limb("Ellipsoid", "Ear" .. i, { sx * 0.5, 5.75, -0.4 }, { sx * 0.82, 6.6, -0.35 }, 0.6, 0.3, fur, { g = "head", extra = 0.2 })
		b:limb("Ellipsoid", "EarIn" .. i, { sx * 0.54, 5.85, -0.54 }, { sx * 0.78, 6.42, -0.5 }, 0.34, 0.16, "#F0A6A6", H)
		for w = 0, 1 do
			b:box("Whisker" .. i .. w, { 0.9, 0.05, 0.05 }, { sx * 0.95, 5.0 + w * 0.16, -1.25 }, K.WHITE, { g = "head", r = { 0, 0, sx * (w * 14 - 6) } })
		end
	end
	b:tube("FeelerL", { -0.3, 5.9, -0.7 }, { -1.3, 6.9, -0.9 }, 0.09, "#E0603C", H)
	b:tube("FeelerR", { 0.3, 5.9, -0.7 }, { 1.3, 6.9, -0.9 }, 0.09, "#E0603C", H)
	b:ell("Head", { 1.95, 1.6, 1.6 }, { 0, 5.25, -0.45 }, fur, H)
	b:ell("Muzzle", { 0.95, 0.6, 0.6 }, { 0, 4.95, -1.1 }, "#F2EDE6", H)
	b:ell("Nose", { 0.24, 0.17, 0.16 }, { 0, 5.14, -1.4 }, "#E8748A", H)
	b:ell("Mouth", { 0.4, 0.07, 0.1 }, { 0, 4.88, -1.4 }, "#5A3A34", H)
	eyes(b, 0.44, 5.45, -1.04, 0.46, "#7CC84A")
end

-- a muscular orange with a face and a leaf, straight from the gym
function M.udin(b)
	local orange = "#F28A1E"
	local skin = K.mix(SKIN, orange, 0.45)
	for i, sx in ipairs(SIDES) do
		b:tube("Leg" .. i, { sx * 0.55, 1.9, 0 }, { sx * 0.65, 0.65, 0 }, 0.6, skin)
		sneaker(b, i, { sx * 0.68, 0, 0 }, "#E8E8EC")
	end
	b:ell("Shorts", { 1.9, 1.15, 1.35 }, { 0, 1.95, 0 }, "#23262E")
	b:ell("Waist", { 1.6, 1.5, 1.2 }, { 0, 2.7, 0 }, skin)
	for i, sx in ipairs(SIDES) do
		b:ell("Pec" .. i, { 1.35, 1.0, 1.1 }, { sx * 0.58, 3.5, -0.18 }, skin)
		b:ball("Shoulder" .. i, 1.05, { sx * 1.4, 3.65, 0 }, skin, { g = i == 2 and "armR" or "body" })
		for t = 0, 1 do
			b:ball("Abs" .. i .. t, 0.44, { sx * 0.24, 2.85 - t * 0.42, -0.5 }, K.light(skin, 0.1))
		end
	end
	b:tube("ArmL", { -1.5, 3.5, 0 }, { -1.95, 2.3, -0.25 }, 0.62, skin)
	b:ball("HandL", 0.58, { -2.0, 2.0, -0.3 }, skin)
	b:dumbbell({ -2.0, 1.9, -0.4 }, { scale = 0.8 })
	b:tube("ArmR", { 1.5, 3.6, 0 }, { 2.35, 3.5, -0.1 }, 0.66, skin, ARM)
	b:tube("ForearmR", { 2.35, 3.5, -0.1 }, { 2.15, 4.7, -0.3 }, 0.54, skin, ARM)
	b:ball("HandR", 0.62, { 2.12, 4.95, -0.34 }, skin, ARM)
	b:ball("Head", 2.3, { 0, 5.15, -0.05 }, orange, { g = "head", m = "Plastic" })
	b:limb("Ellipsoid", "Leaf", { 0.05, 6.25, 0 }, { 0.95, 6.75, -0.1 }, 0.5, 0.12, "#3E9A3A", { g = "head", extra = 0.2 })
	b:cyl("Stem", "y", 0.4, 0.16, { 0, 6.4, 0 }, "#5A3A1C", H)
	eyes(b, 0.4, 5.4, -1.0, 0.42)
	for i, sx in ipairs(SIDES) do
		b:limb("Ellipsoid", "Brow" .. i, { sx * 0.16, 5.66, -1.12 }, { sx * 0.72, 5.8, -0.92 }, 0.14, 0.16, "#7A3A10", H)
	end
	b:ell("Nose", { 0.34, 0.4, 0.4 }, { 0, 5.1, -1.2 }, K.dark(orange, 0.12), H)
	b:ell("Mouth", { 0.8, 0.34, 0.2 }, { 0, 4.68, -1.04 }, "#5A2010", H)
	b:box("Teeth", { 0.56, 0.12, 0.1 }, { 0, 4.76, -1.13 }, K.WHITE, H)
	return { 1.4, 3.6, 0 }
end

function M.build(P)
	local b = K.new()
	local shoulder, flat = M[P.meme](b)
	local spec = K.finish(b, P, "meme", {})
	spec.shoulder, spec.flat = shoulder, flat
	return spec
end

return M
