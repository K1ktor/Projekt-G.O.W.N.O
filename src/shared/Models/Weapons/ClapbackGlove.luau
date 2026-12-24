-- Clapback Glove model. While charging the client shows a growing copy of everything outside group "arm",
-- scaled around "CuffRoll".
return function(newBuilder)
	local PINK, LIGHT, DEEP, GOLD, DARK, STEEL, WHITE = "#ff4f9a", "#ffb3d6", "#d1246f", "#ffc62e", "#47265e", "#d5dbe6", "#ffffff"
	local M = {}

	function M.clapback_glove()
		local b = newBuilder("clapback_glove", "Clapback Glove")
		b:at(0, 0, 0, -24, 0, 0, function()
			-- handle and spring: group "arm" keeps its size
			local arm = { g = "arm" }
			b:cyl("Grip", "Y", 1.2, 0.42, { 0, 0, 0 }, DARK, arm)
			b:cyl("GripBand", "Y", 0.14, 0.52, { 0, -0.32, 0 }, PINK, arm)
			b:cyl("GripBand", "Y", 0.14, 0.52, { 0, 0.32, 0 }, PINK, arm)
			b:ball("Pommel", 0.66, { 0, -0.7, 0 }, GOLD, arm)
			b:cyl("GripTop", "Y", 0.18, 0.95, { 0, 0.64, 0 }, GOLD, arm)
			b:cyl("SpringCore", "Y", 0.9, 0.24, { 0, 1.05, 0 }, DARK, arm)
			for i = 0, 3 do
				b:add("Cylinder", "Coil", { 0.12, 0.78, 0.78 }, { 0, 0.8 + i * 0.19, 0 }, STEEL, { g = "arm", r = { 0, 0, 102 } })
			end
			-- cuff
			b:cyl("Cuff", "Y", 0.4, 1.5, { 0, 1.66, 0 }, GOLD, arm)
			b:cyl("CuffRoll", "Y", 0.34, 1.85, { 0, 1.98, 0 }, WHITE, arm)
			-- palm
			b:ell("Palm", { 2.9, 2.6, 1.4 }, { 0, 3.15, 0 }, PINK)
			b:ell("Knuckles", { 3, 1.3, 1.15 }, { 0, 3.95, 0 }, PINK)
			b:ell("PalmPad", { 1.9, 1.6, 0.6 }, { 0.05, 3.1, -0.62 }, LIGHT)
			-- open, fanned, puffy fingers; the pads show where the slap comes from
			for i, f in { { -1.08, 4.1, 15, 0.95 }, { -0.37, 4.35, 5, 1.25 }, { 0.37, 4.35, -5, 1.25 }, { 1.08, 4.08, -15, 0.85 } } do
				b:at(f[1], f[2], 0, 0, 0, f[3], function()
					b:cyl("Finger", "Y", f[4], 0.76, { 0, f[4] / 2 - 0.1, 0 }, PINK)
					b:ball("FingerTip", 0.84, { 0, f[4] - 0.05, 0 }, PINK)
					b:ell("FingerPad", { 0.5, f[4], 0.3 }, { 0, f[4] / 2 + 0.12, -0.38 }, LIGHT)
					if i == 2 then
						b:cyl("Ring", "Y", 0.2, 0.92, { 0, 0.32, 0 }, GOLD)
						b:ball("RingGem", 0.42, { 0, 0.32, 0.5 }, "#7ff3ff", { m = "Neon", g = "glow" })
					end
				end)
			end
			b:at(-1.25, 2.75, -0.05, 0, 0, 55, function()
				b:cyl("Thumb", "Y", 1, 0.8, { 0, 0.35, 0 }, PINK)
				b:ball("ThumbTip", 0.88, { 0, 0.9, 0 }, PINK)
				b:ell("ThumbPad", { 0.52, 0.8, 0.3 }, { 0, 0.75, -0.4 }, LIGHT)
			end)
			-- stitches and a neon impact star on the back of the hand (the side the others see)
			for _, x in { -0.85, 0.85 } do
				b:block("Stitch", { 0.16, 0.75, 0.2 }, { x, 3.3, 0.62 }, DEEP, { r = { -4, 0, x * -9 } })
			end
			for i = 0, 2 do
				b:block("Star", { 0.24, 1.15, 0.24 }, { 0, 3.2, 0.78 }, "#ffe95c", { m = "Neon", g = "glow", r = { 0, 0, i * 60 } })
			end
		end)
		return b:done({ length = 6.1, muzzle = { 0, 2.9, -2.4 } })
	end

	return M
end
