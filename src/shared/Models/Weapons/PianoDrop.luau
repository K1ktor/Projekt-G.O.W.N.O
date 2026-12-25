-- Piano Delivery: the red phone, the four things that fall (y = 0 is their bottom), and the pancake.
local RED, GOLD, DARK, CREAM, WHITE = "#ff4a3a", "#ffd23c", "#241a2e", "#fff3dc", "#ffffff"

return function(newBuilder)
	local function piano(b)
		b:block("Case", { 6.4, 1.3, 4.2 }, { 0, 3.1, 0.6 }, DARK)
		b:cyl("Curve", "Y", 1.3, 4.2, { -1.1, 3.1, 2.4 }, DARK)
		b:block("Gold", { 6.5, 0.14, 4.3 }, { 0, 2.5, 0.6 }, GOLD)
		b:block("KeyBed", { 6.4, 0.4, 1.4 }, { 0, 2.65, -2.0 }, DARK)
		b:block("Keys", { 5.8, 0.2, 1.0 }, { 0, 2.93, -2.05 }, WHITE)
		for i = 0, 9 do
			if i % 4 ~= 3 then
				b:block("BlackKey", { 0.28, 0.24, 0.6 }, { -2.5 + i * 0.56, 3.05, -1.85 }, DARK)
			end
		end
		b:block("Lid", { 5.6, 0.22, 4.4 }, { -0.9, 5.0, 1.0 }, DARK, { r = { 0, 0, -38 } })
		b:block("LidGold", { 5.3, 0.1, 4.1 }, { -0.96, 4.86, 1.0 }, GOLD, { r = { 0, 0, -38 } })
		b:block("Stand", { 3.4, 1.1, 0.15 }, { 0, 4.3, -1.1 }, "#3d2a4d", { r = { -14, 0, 0 } })
		b:block("Notes", { 1.6, 0.9, 0.17 }, { 0, 4.35, -1.17 }, CREAM, { r = { -14, 0, 0 } })
		for _, p in ipairs({ { -2.6, -1.4 }, { 2.6, -1.4 }, { -1.1, 3.4 } }) do
			b:cyl("Leg", "Y", 2.1, 0.55, { p[1], 1.4, p[2] }, DARK)
			b:ball("Wheel", 0.6, { p[1], 0.3, p[2] }, GOLD)
		end
	end
	return {
		piano_drop = function()
			local b = newBuilder("piano_drop", "Piano Delivery")
			b:slab("Phone", 0.8, 3.2, 1.5, 0.3, { 0, 1.0, 0 }, RED)
			b:at(0, 1.25, -0.72, 0, 0, 0, function()
				b:block("Screen", { 0.68, 1.7, 0.16 }, { 0, 0.3, 0 }, "#8ff0ff", { m = "Neon", g = "glow" })
				b:block("Button", { 0.5, 0.3, 0.18 }, { 0, -0.95, 0 }, "#4be06a", { m = "Neon", g = "glow" })
			end)
			b:cyl("Antenna", "Y", 1.3, 0.16, { 0, 3.2, 0.4 }, "#c9ced8")
			b:ball("AntennaTip", 0.36, { 0, 3.9, 0.4 }, GOLD, { m = "Neon", g = "glow" })
			-- courier's parcel on the back with a tiny piano
			b:block("Parcel", { 1.1, 1.1, 0.9 }, { 0, 1.7, 1.1 }, "#d49a5a")
			b:block("Tape", { 0.25, 1.12, 0.92 }, { 0, 1.7, 1.1 }, CREAM)
			b:block("MiniCase", { 1.3, 0.34, 0.8 }, { 0, 2.62, 1.1 }, DARK)
			b:block("MiniKeys", { 1.2, 0.1, 0.24 }, { 0, 2.66, 0.62 }, WHITE)
			b:block("MiniLid", { 1.15, 0.08, 0.85 }, { -0.15, 3.0, 1.12 }, DARK, { r = { 0, 0, -36 } })
			for _, s in ipairs({ -1, 1 }) do
				b:cyl("MiniLeg", "Y", 0.24, 0.14, { s * 0.5, 2.36, 1.1 }, GOLD)
				b:cyl("Wing", "X", 0.1, 0.9, { s * 0.66, 1.75, 1.2 }, WHITE)
			end
			return b:done({ length = 2 })
		end,
		drop_piano = function()
			local b = newBuilder("drop_piano", "Piano")
			piano(b)
			return b:done({})
		end,
		drop_fridge = function()
			local b = newBuilder("drop_fridge", "Fridge")
			b:block("Body", { 4, 7.4, 3.6 }, { 0, 3.9, 0 }, "#7fe3d4")
			b:block("DoorTop", { 3.8, 2.2, 0.3 }, { 0, 6.3, -1.9 }, "#a4f2e6")
			b:block("DoorLow", { 3.8, 4.5, 0.3 }, { 0, 2.8, -1.9 }, "#a4f2e6")
			b:block("Handle", { 0.25, 1.2, 0.3 }, { 1.5, 6.2, -2.15 }, WHITE)
			b:block("Handle", { 0.25, 2.0, 0.3 }, { 1.5, 3.6, -2.15 }, WHITE)
			b:block("Note", { 0.9, 0.9, 0.08 }, { -0.7, 4.0, -2.08 }, GOLD, { r = { 0, 0, 8 } })
			b:ball("Magnet", 0.4, { -0.7, 4.4, -2.1 }, RED)
			b:ball("Magnet", 0.4, { 0.4, 2.6, -2.1 }, "#5a7dff")
			for _, x in ipairs({ -1.5, 1.5 }) do
				for _, z in ipairs({ -1.3, 1.3 }) do
					b:cyl("Foot", "Y", 0.3, 0.5, { x, 0.15, z }, DARK)
				end
			end
			return b:done({})
		end,
		drop_duck = function()
			local b = newBuilder("drop_duck", "Giant rubber duck")
			b:ell("Body", { 6, 4.2, 7 }, { 0, 2.1, 0.4 }, "#ffd92e")
			b:ell("Tail", { 2.4, 1.6, 2.6 }, { 0, 3.6, 3.4 }, "#ffd92e", { r = { -40, 0, 0 } })
			b:ball("Head", 3.9, { 0, 5.2, -1.7 }, "#ffd92e")
			b:ell("Beak", { 2.1, 0.6, 1.8 }, { 0, 4.95, -3.9 }, "#ff8a1f")
			b:ell("BeakLow", { 1.7, 0.4, 1.4 }, { 0, 4.55, -3.7 }, "#e8741a")
			for _, s in ipairs({ -1, 1 }) do
				b:ball("Eye", 0.95, { s * 0.95, 5.9, -3.15 }, WHITE)
				b:ball("Pupil", 0.5, { s * 0.98, 5.9, -3.5 }, DARK)
				b:ell("Wing", { 0.9, 2.2, 3.4 }, { s * 2.8, 2.6, 0.8 }, "#f5c51c", { r = { -14, 0, s * 12 } })
			end
			return b:done({})
		end,
		drop_bathtub = function()
			local b = newBuilder("drop_bathtub", "Bathtub")
			b:slab("Tub", 3.6, 2.4, 7, 1.0, { 0, 2.2, 0 }, WHITE)
			b:slab("Rim", 4.2, 0.4, 7.6, 0.18, { 0, 3.5, 0 }, "#ffd6ec")
			b:ell("Water", { 3.4, 0.5, 6.6 }, { 0, 3.62, 0 }, "#7fdcff")
			for i = 0, 8 do
				local a = i * 2.4
				b:ball("Foam", 0.9 + (i % 3) * 0.3, { math.cos(a) * 1.1, 3.85, math.sin(a) * 2.5 }, WHITE)
			end
			b:cyl("Tap", "Y", 1.4, 0.3, { 0, 4.3, 3.6 }, GOLD)
			b:cyl("Spout", "Z", 1.0, 0.3, { 0, 4.9, 3.2 }, GOLD)
			for _, x in ipairs({ -1.3, 1.3 }) do
				for _, z in ipairs({ -2.6, 2.6 }) do
					b:ball("Foot", 1.0, { x, 0.5, z }, GOLD)
				end
			end
			return b:done({})
		end,
		status_flat = function() -- a pancake with the victim's colours, seen from above; -Z is where the head is
			local b = newBuilder("status_flat", "Pancake")
			local skin, shirt = { g = "skin" }, { g = "shirt" }
			b:cyl("Body", "Y", 0.24, 3.4, { 0, 0.14, 0.7 }, "#5a7dff", shirt)
			b:cyl("Head", "Y", 0.3, 2.8, { 0, 0.18, -1.7 }, "#ffd2a0", skin)
			for _, s in ipairs({ -1, 1 }) do
				b:block("Arm", { 2.2, 0.2, 0.8 }, { s * 2.2, 0.13, 0.1 }, "#ffd2a0", { g = "skin", r = { 0, s * 24, 0 } })
				b:cyl("Hand", "Y", 0.22, 1.0, { s * 3.2, 0.14, -0.35 }, "#ffd2a0", skin)
				b:block("Leg", { 0.95, 0.2, 2.2 }, { s * 0.95, 0.12, 2.9 }, DARK, { r = { 0, s * 16, 0 } })
				b:cyl("Eye", "Y", 0.34, 0.85, { s * 0.55, 0.22, -1.95 }, WHITE)
				b:cyl("Pupil", "Y", 0.38, 0.36, { s * 0.42, 0.22, -2.05 }, DARK)
			end
			b:cyl("Mouth", "Y", 0.34, 0.6, { 0, 0.2, -1.05 }, DARK)
			b:cyl("Tongue", "Y", 0.36, 0.34, { 0.05, 0.2, -0.95 }, RED)
			return b:done({})
		end,
	}
end
