--!nonstrict
-- Influencer style: android with a giant phone for a head, the screen shows its face.
local K = require(script.Parent.StyleKit)
local G = {}
G.info = { order = 8, name = "PHONE HEAD", note = "robot with a phone screen face" }

G.shoulder = { 1.32, 3.95, 0 } -- the raised arm swings around this point
local SKIP = { "Volume", "CameraLens", "SideIcon", "ChargeCable", "FootGlow" } -- details left out in the game (P.lite)

function G.build(P)
	local b = K.new()
	local shell, dark, glow = "#F1F3F7", "#23252E", P.accent
	if P.evil then
		shell = "#34343E"
	end
	local N = { m = "Neon" }
	for i, sx in ipairs({ -1, 1 }) do
		local x = sx * 0.52
		b:box("Foot" .. i, { 0.8, 0.36, 1.25 }, { x, 0.2, -0.16 }, shell)
		b:box("FootGlow" .. i, { 0.84, 0.09, 1.29 }, { x, 0.08, -0.16 }, glow, N)
		b:tube("Shin" .. i, { x, 0.35, 0 }, { x, 1.35, 0 }, 0.4, dark, { open = true })
		b:box("ShinPlate" .. i, { 0.62, 0.72, 0.62 }, { x, 0.9, -0.02 }, P.color)
		b:cyl("Knee" .. i, "x", 0.6, 0.42, { x, 1.42, 0 }, glow, N)
		b:box("Thigh" .. i, { 0.62, 0.72, 0.66 }, { x, 1.95, 0 }, shell)
	end
	b:box("Hips", { 1.35, 0.4, 0.8 }, { 0, 2.42, 0 }, dark)
	b:cyl("Spine", "y", 0.4, 0.6, { 0, 2.75, 0 }, glow, N)
	b:box("Torso", { 1.9, 1.35, 1.1 }, { 0, 3.55, 0 }, P.color)
	b:box("ChestPlate", { 1.45, 0.9, 0.16 }, { 0, 3.65, -0.58 }, shell)
	-- play button on the chest
	b:cyl("PlayDisc", "z", 0.12, 0.72, { 0, 3.65, -0.66 }, dark)
	b:part("Wedge", "PlayMark", { 0.08, 0.24, 0.24 }, { -0.03, 3.65, -0.76 }, glow, { m = "Neon", r = { 0, 90, 0 } })
	b:box("BackPack", { 1.2, 1.0, 0.4 }, { 0, 3.6, 0.7 }, dark)
	b:box("BatteryBar", { 0.8, 0.2, 0.06 }, { 0, 3.8, 0.92 }, glow, N)
	b:box("ChargeCable", { 0.14, 1.9, 0.14 }, { 0.3, 2.3, 0.85 }, K.WHITE, { r = { 8, 0, 6 } })
	-- arms
	for i, sx in ipairs({ -1, 1 }) do
		local g = i == 2 and "armR" or "body"
		b:ball("Shoulder" .. i, 0.85, { sx * 1.32, 3.95, 0 }, shell, { g = g })
	end
	b:tube("UpperArmL", { -1.4, 3.8, 0 }, { -1.55, 3.0, 0 }, 0.34, dark, { open = true })
	b:ball("ElbowL", 0.46, { -1.55, 2.95, 0 }, glow, N)
	b:limb("Block", "ForearmL", { -1.55, 2.85, 0 }, { -1.55, 2.0, -0.2 }, 0.58, 0.6, P.color)
	b:box("HandL", { 0.5, 0.42, 0.5 }, { -1.55, 1.75, -0.26 }, dark)
	b:tube("UpperArmR", { 1.4, 3.8, 0 }, { 1.75, 3.15, -0.2 }, 0.34, dark, { open = true, g = "armR" })
	b:ball("ElbowR", 0.46, { 1.78, 3.1, -0.22 }, glow, { m = "Neon", g = "armR" })
	b:limb("Block", "ForearmR", { 1.8, 3.15, -0.3 }, { 1.95, 3.85, -0.85 }, 0.58, 0.6, P.color, { g = "armR" })
	-- selfie stick with a heart sign: the phone is already the head
	b:box("HandR", { 0.5, 0.42, 0.5 }, { 2.0, 4.05, -1.0 }, dark, { g = "armR" })
	b:cyl("Stick", "y", 1.5, 0.14, { 2.0, 4.7, -1.0 }, "#C8CDD6", { g = "armR", m = "Metal" })
	for i, sx in ipairs({ -1, 1 }) do
		b:ball("Heart" .. i, 0.5, { 2.0 + sx * 0.18, 5.65, -1.0 }, "#FF3C78", { g = "armR", m = "Neon" })
	end
	b:box("HeartTip", { 0.42, 0.42, 0.3 }, { 2.0, 5.46, -1.0 }, "#FF3C78", { g = "armR", m = "Neon", r = { 0, 0, 45 } })
	b:prop(P, { -1.55, 1.68, -0.28 }, { scale = 1.05 })
	-- the phone head
	local function H(m)
		return { g = "head", m = m }
	end
	b:cyl("Neck", "y", 0.4, 0.5, { 0, 4.4, 0 }, dark, H())
	b:box("PhoneBody", { 2.05, 3.0, 0.5 }, { 0, 6.0, 0 }, shell, H())
	b:box("Bezel", { 1.92, 2.86, 0.1 }, { 0, 6.0, -0.24 }, K.BLACK, H())
	b:box("Screen", { 1.74, 2.62, 0.08 }, { 0, 6.0, -0.29 }, K.mix(P.color, "#0A0A18", 0.55), H())
	b:box("Notch", { 0.6, 0.14, 0.06 }, { 0, 7.2, -0.34 }, K.BLACK, H())
	b:box("LivePill", { 0.5, 0.2, 0.05 }, { 0.52, 6.98, -0.34 }, "#FF2540", H("Neon"))
	for i, sx in ipairs({ -1, 1 }) do
		if P.evil then
			b:box("Eye" .. i, { 0.58, 0.24, 0.06 }, { sx * 0.4, 6.3, -0.35 }, K.WHITE, { g = "head", m = "Neon", r = { 0, 0, sx * 24 } })
		elseif P.hat == "Crown" and i == 1 then
			b:box("Wink", { 0.5, 0.13, 0.06 }, { sx * 0.4, 6.3, -0.35 }, K.WHITE, H("Neon"))
		else
			b:cyl("Eye" .. i, "z", 0.06, 0.46, { sx * 0.4, 6.3, -0.35 }, K.WHITE, H("Neon"))
		end
		b:box("SmileEnd" .. i, { 0.34, 0.14, 0.06 }, { sx * 0.38, 5.68, -0.35 }, K.WHITE, { g = "head", m = "Neon", r = { 0, 0, sx * 38 } })
		b:box("Volume" .. i, { 0.1, 0.4, 0.2 }, { sx * 1.05, 6.6, 0 }, dark, H())
	end
	b:box("Smile", { 0.56, 0.14, 0.06 }, { 0, 5.57, -0.35 }, K.WHITE, H("Neon"))
	for i = 1, 3 do -- like / comment / share dots
		b:cyl("SideIcon" .. i, "z", 0.05, 0.18, { -0.7, 5.6 - i * 0.24, -0.34 }, i == 1 and "#FF3C78" or K.WHITE, H("Neon"))
	end
	b:box("CameraBump", { 0.7, 0.7, 0.14 }, { -0.55, 7.0, 0.3 }, dark, H())
	b:cyl("CameraLens", "z", 0.1, 0.3, { -0.7, 7.15, 0.4 }, "#5A7CC0", H())
	b:cyl("CameraLens2", "z", 0.1, 0.3, { -0.4, 6.85, 0.4 }, "#5A7CC0", H())
	b:traits(P, { y = 6, w = 2.05, h = 1.7, d = 0.6, top = 7.5, eye = 6.3, mouth = 5.6, ex = 0.4 })
	b:hat(P, { y = if P.hat == "Cap" then 7.85 else 7.5, w = if P.hat == "Horns" then 1.9 else 1.5, d = 0.9, round = P.hat ~= "Crown" })
	return K.finish(b, P, "phone", SKIP)
end

G.samples = K.Characters
return G
