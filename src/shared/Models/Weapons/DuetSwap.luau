-- Duet Swap models: a fat phone split into a teal and a pink half with a film clapper on top, and the frame it shoots.
local TEAL, PINK, DARK, WHITE = "#25d9bd", "#ff3f97", "#2b1d4a", "#ffffff"
local TEAL_GLOW, PINK_GLOW = "#6dffe6", "#ff8cc6"
local HALVES = { { -1, TEAL, TEAL_GLOW }, { 1, PINK, PINK_GLOW } }

return function(newBuilder)
	return {
		duet_swap = function()
			local b = newBuilder("duet_swap", "Duet Swap")
			b:grip(DARK, PINK)
			b:slab("Receiver", 0.7, 0.8, 1.3, 0.22, { 0, 1, -0.05 }, DARK)
			b:cyl("Knob", "X", 0.86, 0.46, { 0, 1.02, 0.1 }, "#ffd23c")
			b:cyl("Neck", "Z", 0.5, 0.8, { 0, 1.02, -0.85 }, "#ffd23c")
			b:at(0, 1.5, -1.4, 0, 0, 0, function()
				for _, h in ipairs(HALVES) do
					local s, main, glow = h[1], h[2], h[3]
					local g = { m = "Neon", g = "glow" }
					-- half a phone with rounded outer corners
					b:block("Phone", { 0.75, 2.9, 0.62 }, { s * 0.42, 0, 0 }, main)
					b:block("Phone", { 0.36, 2.2, 0.62 }, { s * 0.96, 0, 0 }, main)
					for _, y in ipairs({ -1.1, 1.1 }) do
						b:cyl("Phone", "Z", 0.62, 0.7, { s * 0.79, y, 0 }, main)
					end
					-- front: glowing screen with somebody on it
					b:block("Screen", { 0.86, 2.3, 0.1 }, { s * 0.52, 0, -0.32 }, glow, g)
					b:cyl("FanHead", "Z", 0.1, 0.44, { s * 0.52, 0.22, -0.4 }, WHITE)
					b:cyl("FanBody", "Z", 0.1, 0.72, { s * 0.52, -0.42, -0.4 }, WHITE)
					b:block("FanLegs", { 0.72, 0.5, 0.1 }, { s * 0.52, -0.67, -0.4 }, WHITE)
					-- back: arrow to the other side
					b:block("Arrow", { 1.1, 0.2, 0.1 }, { 0, s * 0.19 + 0.42, 0.35 }, WHITE)
					for _, a in ipairs({ -1, 1 }) do
						b:block("ArrowTip", { 0.44, 0.17, 0.11 }, { s * 0.5, s * 0.19 + 0.42 + a * 0.11, 0.35 }, WHITE, { r = { 0, 0, -s * a * 45 } })
					end
				end
				-- lightning split down the middle
				for i = 0, 3 do
					b:block("Split", { 0.13, 0.84, 0.74 }, { 0, 1.08 - i * 0.72, 0 }, WHITE, { m = "Neon", g = "glow", r = { 0, 0, if i % 2 == 0 then 18 else -18 } })
				end
				-- back camera
				b:slab("CameraBump", 0.9, 0.5, 0.2, 0.09, { -0.55, 1.12, 0.36 }, DARK)
				for _, x in ipairs({ -0.77, -0.33 }) do
					b:cyl("Lens", "Z", 0.14, 0.34, { x, 1.12, 0.45 }, "#8fe9ff", { m = "Neon", g = "glow" })
				end
				-- clapper: fixed stick and an open one
				b:cyl("ClapHinge", "Z", 0.8, 0.52, { -1.08, 1.75, 0 }, "#ffd23c")
				for _, stick in ipairs({ { 0, 1.62, "ClapStick" }, { 24, 1.95, "ClapOpen" } }) do
					b:at(-1.08, stick[2], 0, 0, 0, stick[1], function()
						b:block(stick[3], { 2.3, 0.32, 0.5 }, { 1.12, 0, 0 }, DARK)
						for i = 0, 3 do
							b:block(stick[3], { 0.26, 0.33, 0.54 }, { 0.4 + i * 0.54, 0, 0 }, WHITE)
						end
					end)
				end
			end)
			return b:done({ length = 2.6, muzzle = { 0, 1.5, -2.1 } })
		end,

		duet_frame = function()
			local b = newBuilder("duet_frame", "Duet frame")
			for _, h in ipairs(HALVES) do
				local s, main, glow = h[1], h[2], h[3]
				local neon = { m = "Neon" }
				b:block(if s < 0 then "TealSide" else "PinkSide", { 0.34, 3.5, 0.4 }, { s * 1.35, 0, 0 }, main, { m = "Neon", light = { range = 14, brightness = 2 } })
				for _, y in ipairs({ -1.95, 1.95 }) do
					b:block("Bar", { 1.1, 0.34, 0.4 }, { s * 0.55, y, 0 }, main, neon)
					b:block("Corner", { 0.34, 0.5, 0.4 }, { s * 1.23, if y > 0 then 1.83 else -1.83, 0 }, main, { m = "Neon", r = { 0, 0, if y > 0 then s * 45 else -s * 45 } })
				end
				b:block("Pane", { 1.2, 3.6, 0.08 }, { s * 0.6, 0, 0 }, glow, { m = "Neon", t = 0.7 })
				b:cyl("FanHead", "Z", 0.16, 0.66, { s * 0.66, 0.45, 0 }, WHITE)
				b:cyl("FanBody", "Z", 0.16, 1, { s * 0.66, -0.5, 0 }, WHITE)
				b:block("FanLegs", { 1, 0.7, 0.16 }, { s * 0.66, -0.85, 0 }, WHITE)
			end
			for i = 0, 4 do
				b:block("Split", { 0.14, 0.84, 0.44 }, { 0, 1.44 - i * 0.72, 0 }, WHITE, { m = "Neon", r = { 0, 0, if i % 2 == 0 then 18 else -18 } })
			end
			return b:done({ length = 0.4 })
		end,
	}
end
