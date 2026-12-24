-- Selfie Hook: telescopic stick with a grinning phone. selfie_hook_head = the phone alone, it flies.
-- Parts named "Phone..." are hidden in the hand while the phone is out.
return function(newBuilder)
	local CASE, NAVY, YELLOW, PINK, WHITE, STEEL = "#29b8ff", "#1d2a5c", "#ffd52e", "#ff4fa3", "#ffffff", "#d7e2f2"

	-- centred on its origin, face towards -Z, screen towards the player
	local function phone(b)
		b:at(0, 0, 0, 0, 90, 0, function()
			b:slab("PhoneCase", 0.5, 2.7, 1.9, 0.4, { 0, 0, 0 }, CASE)
		end)
		b:block("PhoneScreen", { 1.55, 2.2, 0.08 }, { 0, 0, 0.26 }, "#ff8ad0", { m = "Neon", g = "glow" })
		b:block("PhoneFace", { 1.5, 2.1, 0.08 }, { 0, 0, -0.26 }, NAVY)
		for _, s in ipairs({ -1, 1 }) do
			b:cyl("PhoneEye", "Z", 0.22, 0.66, { s * 0.36, 0.42, -0.34 }, WHITE)
			b:cyl("PhoneLens", "Z", 0.26, 0.42, { s * 0.33, 0.42, -0.38 }, NAVY)
			b:ball("PhoneGlint", 0.16, { s * 0.33 + 0.09, 0.53, -0.5 }, WHITE, { m = "Neon", g = "glow" })
			b:cyl("PhoneCheek", "Z", 0.06, 0.3, { s * 0.56, -0.12, -0.3 }, PINK)
		end
		-- one round grin
		for i = -3, 3 do
			local a = math.rad(i * 24)
			b:block("PhoneSmile", { 0.27, 0.17, 0.12 }, { math.sin(a) * 0.55, -0.22 - math.cos(a) * 0.5, -0.32 }, YELLOW, { m = "Neon", g = "glow", r = { 0, 0, i * 24 } })
		end
	end

	return {
		selfie_stick = function()
			local b = newBuilder("selfie_stick", "Selfie Hook")
			-- grip
			b:cyl("Grip", "Z", 1.5, 0.46, { 0, 0, 0.1 }, NAVY)
			for i = -1, 1 do
				b:cyl("GripRing", "Z", 0.14, 0.54, { 0, 0, 0.15 + i * 0.36 }, PINK)
			end
			b:cyl("GripCap", "Z", 0.24, 0.6, { 0, 0, 0.92 }, YELLOW)
			b:block("Button", { 0.24, 0.16, 0.34 }, { 0, 0.26, -0.42 }, "#ff3c3c", { m = "Neon", g = "glow" })
			-- telescope: every tube is thinner than the one before
			b:cyl("Collar", "Z", 0.22, 0.62, { 0, 0, -0.72 }, YELLOW)
			b:cyl("Tube", "Z", 0.9, 0.4, { 0, 0, -1.2 }, STEEL, { m = "Metal" })
			b:cyl("Collar", "Z", 0.16, 0.5, { 0, 0, -1.65 }, CASE)
			b:cyl("Tube", "Z", 0.8, 0.3, { 0, 0, -2.1 }, STEEL, { m = "Metal" })
			b:cyl("Collar", "Z", 0.16, 0.42, { 0, 0, -2.45 }, PINK)
			b:cyl("Tube", "Z", 0.5, 0.22, { 0, 0, -2.75 }, STEEL, { m = "Metal" })
			-- wrist strap
			b:block("Strap", { 0.08, 0.7, 0.08 }, { 0, -0.36, 1.0 }, PINK, { r = { -25, 0, 0 } })
			b:ball("StrapStar", 0.3, { 0, -0.72, 1.16 }, YELLOW)
			-- clamp + phone on top
			b:ball("Joint", 0.46, { 0, 0, -3.0 }, NAVY)
			b:at(0, 0.75, -3.15, 0, 0, 0, function()
				for _, s in ipairs({ -1, 1 }) do
					b:block("PhoneClampSide", { 0.14, 0.5, 0.66 }, { s * 1.0, -0.4, 0 }, NAVY)
				end
				b:block("PhoneClampBar", { 2.1, 0.16, 0.2 }, { 0, -0.75, 0.32 }, NAVY)
				phone(b)
			end)
			return b:done({ length = 4.6, muzzle = { 0, 0.4, -3.5 } })
		end,
		selfie_hook_head = function()
			local b = newBuilder("selfie_hook_head", "Flying phone")
			phone(b)
			return b:done({})
		end,
	}
end
