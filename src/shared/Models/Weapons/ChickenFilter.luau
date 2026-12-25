-- Chicken Filter: an instant camera with a beak and a comb, the chicken it makes, and the traffic cone.
local YELLOW, ORANGE, RED, WHITE, DARK = "#ffd83c", "#ff8a1f", "#f0384a", "#fffaf0", "#2b1d3a"

return function(newBuilder)
	local function comb(b, x, y, z, k)
		for i = 0, 2 do
			b:ball("Comb", (0.5 + (i % 2) * 0.16) * k, { x, y + (i % 2) * 0.1 * k, z + (i - 1) * 0.36 * k }, RED)
		end
	end
	return {
		chicken_filter = function()
			local b = newBuilder("chicken_filter", "Chicken Filter")
			b:grip(DARK, YELLOW)
			b:at(0, 1.45, -0.5, 0, 90, 0, function() -- the slab is thin along X: turn it to face forward
				b:slab("Camera", 1.1, 1.7, 2.3, 0.35, { 0, 0, 0 }, YELLOW)
				b:slab("Stripe", 1.12, 0.42, 2.32, 0.18, { 0, -0.42, 0 }, WHITE)
			end)
			-- lens inside a beak
			b:cyl("LensRing", "Z", 0.3, 1.2, { 0, 1.55, -1.15 }, DARK)
			b:cyl("LensGold", "Z", 0.34, 0.98, { 0, 1.55, -1.17 }, WHITE)
			b:cyl("Lens", "Z", 0.36, 0.72, { 0, 1.55, -1.2 }, "#7fe6ff", { m = "Neon", g = "glow" })
			b:wedge("BeakTop", { 0.8, 0.45, 0.9 }, { 0, 2.12, -1.4 }, ORANGE, { r = { 12, 0, 0 } })
			b:wedge("BeakBottom", { 0.62, 0.32, 0.6 }, { 0, 0.95, -1.3 }, ORANGE, { r = { 0, 0, 180 } })
			for _, s in ipairs({ -1, 1 }) do
				b:ball("Eye", 0.46, { s * 0.8, 1.95, -1.05 }, "#ffffff")
				b:ball("Pupil", 0.22, { s * 0.76, 1.95, -1.25 }, DARK)
				b:at(s * 1.25, 1.35, -0.4, 0, 0, s * 18, function()
					for i = 0, 2 do
						b:ell("Wing", { 0.2, 0.5, 0.95 - i * 0.2 }, { 0, -i * 0.3, i * 0.12 }, WHITE)
					end
				end)
			end
			b:block("Flash", { 0.6, 0.34, 0.2 }, { 0, 2.5, -0.95 }, "#ffffff", { m = "Neon", g = "glow", light = { range = 8, brightness = 1 } })
			comb(b, 0, 2.75, -0.5, 1)
			b:ball("Wattle", 0.3, { -0.15, 0.7, -1.2 }, RED)
			b:ball("Wattle", 0.3, { 0.15, 0.7, -1.2 }, RED)
			-- a photo coming out at the back
			b:block("Photo", { 1.2, 1.0, 0.06 }, { 0, 1.75, 0.14 }, "#ffffff", { r = { -14, 0, 0 } })
			b:block("PhotoPicture", { 0.95, 0.65, 0.07 }, { 0, 1.85, 0.17 }, "#6fd1ff", { r = { -14, 0, 0 } })
			b:cyl("Shutter", "Y", 0.2, 0.4, { 0.75, 2.38, -0.5 }, RED)
			return b:done({ length = 2, muzzle = { 0, 1.55, -1.6 } })
		end,

		status_chicken = function() -- y = 0 is the ground
			local b = newBuilder("status_chicken", "Chicken")
			b:ell("Body", { 2.5, 2.3, 2.9 }, { 0, 1.95, 0.1 }, WHITE)
			b:ell("Chest", { 2.0, 2.0, 1.6 }, { 0, 2.25, -0.75 }, WHITE)
			b:ell("Neck", { 1.25, 1.7, 1.25 }, { 0, 3.2, -0.95 }, WHITE)
			b:ball("Head", 1.45, { 0, 4.0, -1.05 }, WHITE)
			comb(b, 0, 4.75, -1.05, 1)
			b:wedge("Beak", { 0.55, 0.3, 0.7 }, { 0, 4.0, -1.98 }, ORANGE)
			b:wedge("BeakLow", { 0.42, 0.2, 0.5 }, { 0, 3.75, -1.9 }, "#e8741a", { r = { 0, 0, 180 } })
			b:ell("Wattle", { 0.3, 0.55, 0.3 }, { 0, 3.35, -1.72 }, RED)
			for _, s in ipairs({ -1, 1 }) do
				b:ball("Eye", 0.52, { s * 0.42, 4.2, -1.55 }, "#ffffff")
				b:ball("Pupil", 0.26, { s * 0.44, 4.2, -1.76 }, DARK)
				b:ell("Wing", { 0.4, 1.3, 1.9 }, { s * 1.25, 2.1, 0.2 }, "#f0e6d2", { r = { 12, 0, s * 10 } })
				b:cyl("Leg", "Y", 0.9, 0.24, { s * 0.5, 0.5, 0.1 }, ORANGE)
				for i = -1, 1 do
					b:block("Toe", { 0.2, 0.16, 0.75 }, { s * 0.5 + i * 0.2, 0.09, -0.2 }, ORANGE, { r = { 0, -i * 25, 0 } })
				end
			end
			for i = -1, 1 do
				b:ell("Tail", { 0.35, 1.5, 0.8 }, { i * 0.35, 2.9, 1.5 }, if i == 0 then WHITE else "#f0e6d2", { r = { 32, 0, -i * 14 } })
			end
			return b:done({})
		end,

		status_cone = function()
			local b = newBuilder("status_cone", "Traffic cone")
			b:block("Base", { 3.2, 0.35, 3.2 }, { 0, 0.18, 0 }, "#e85a10")
			for i = 0, 9 do
				b:cyl("Cone", "Y", 0.46, 2.4 - i * 0.21, { 0, 0.55 + i * 0.44, 0 }, if i == 3 or i == 4 or i == 7 then "#ffffff" else "#ff6a1a")
			end
			for _, s in ipairs({ -1, 1 }) do -- it looks around when nobody watches
				b:ball("Eye", 0.42, { s * 0.27, 2.55, -0.66 }, "#ffffff")
				b:ball("Pupil", 0.2, { s * 0.27, 2.55, -0.84 }, DARK)
			end
			return b:done({})
		end,
	}
end
