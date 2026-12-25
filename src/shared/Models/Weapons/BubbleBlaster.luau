-- Bubblegum Blaster: a gumball machine turned into a blaster, with a smile and a bubble at the lips.
local RED, GOLD, CREAM, DARK, GUM = "#ff3d6e", "#ffd23c", "#fff3dc", "#3a2352", "#ff8ccf"
local BALLS = { "#ff4f6d", "#4fd1ff", "#ffe14f", "#7dff8a", "#b67dff", "#ff9d3c" }

return function(newBuilder)
	return {
		bubble_blaster = function()
			local b = newBuilder("bubble_blaster", "Bubblegum Blaster")
			b:grip(RED, GOLD)
			b:slab("Body", 1.0, 1.0, 2.0, 0.28, { 0, 1.05, -0.35 }, RED)
			b:cyl("BackCap", "Z", 0.2, 0.8, { 0, 1.05, 0.7 }, GOLD)
			-- glass globe full of gum on top
			b:cyl("GlobeBase", "Y", 0.3, 1.15, { 0, 1.65, -0.2 }, GOLD)
			for i = 0, 11 do
				local a, r = i * 2.4, 0.22 + (i % 3) * 0.17
				b:ball("Gum", 0.42, { math.cos(a) * r, 2.0 + math.floor(i / 4) * 0.36, -0.2 + math.sin(a) * r }, BALLS[i % #BALLS + 1])
			end
			b:ball("Globe", 1.75, { 0, 2.35, -0.2 }, "#dff6ff", { m = "Glass", t = 0.65 })
			b:cyl("GlobeCap", "Y", 0.22, 0.8, { 0, 3.18, -0.2 }, RED)
			b:ball("GlobeKnob", 0.3, { 0, 3.38, -0.2 }, GOLD)
			-- crank
			b:cyl("Crank", "X", 0.2, 0.6, { 0.55, 1.05, -0.2 }, GOLD)
			b:block("CrankBar", { 0.14, 0.18, 0.7 }, { 0.68, 1.05, -0.2 }, CREAM)
			-- barrel = blown-up cheeks and big lips
			b:cyl("Neck", "Z", 0.7, 0.85, { 0, 1.05, -1.65 }, CREAM)
			b:ring("Lips", 12, 0.62, 0.34, 0.42, { 0, 1.05, -2.1 }, GUM)
			b:cyl("Mouth", "Z", 0.1, 1.0, { 0, 1.05, -2.02 }, DARK)
			b:ball("Bubble", 0.95, { 0, 1.05, -2.45 }, GUM, { m = "Glass", t = 0.25, g = "glow" })
			b:ball("Shine", 0.2, { -0.2, 1.3, -2.8 }, "#ffffff", { m = "Neon", g = "glow" })
			for _, s in ipairs({ -1, 1 }) do
				b:ball("Eye", 0.5, { s * 0.36, 1.72, -1.4 }, "#ffffff")
				b:ball("Pupil", 0.24, { s * 0.36, 1.74, -1.6 }, DARK)
				b:ball("Cheek", 0.42, { s * 0.5, 1.0, -1.5 }, GUM)
			end
			return b:done({ length = 3, muzzle = { 0, 1.05, -2.9 } })
		end,
	}
end
