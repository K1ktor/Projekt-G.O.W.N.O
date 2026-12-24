-- Clout Vacuum: the held cannon and the things it shoots. Slot1..3 in the tank are recoloured by the server module.
return function(newBuilder)
	local sin, cos, rad = math.sin, math.cos, math.rad
	local ORANGE, YELLOW, PURPLE, DARK, CYAN, WHITE = "#ff8a1e", "#ffd52e", "#5b2a9d", "#2b2140", "#35dcff", "#ffffff"
	local M = {}

	function M.clout_vacuum()
		local b = newBuilder("clout_vacuum", "Clout Vacuum")
		local Y = 1.2
		b:grip(DARK, CYAN)
		-- motor body
		b:cyl("Body", "Z", 1.7, 1.4, { 0, Y, 0 }, ORANGE)
		b:cyl("BodyBand", "Z", 0.2, 1.5, { 0, Y, 0.45 }, YELLOW)
		b:cyl("BodyBand", "Z", 0.2, 1.5, { 0, Y, -0.55 }, YELLOW)
		-- turbine at the back
		b:ring("TurbineRing", 8, 0.72, 0.2, 0.42, { 0, Y, 1.02 }, PURPLE)
		b:cyl("TurbineGlow", "Z", 0.08, 1.24, { 0, Y, 0.9 }, CYAN, { m = "Neon", g = "glow" })
		for i = 0, 2 do
			b:block("Blade", { 1.2, 0.2, 0.08 }, { 0, Y, 1.05 }, WHITE, { r = { 0, 0, i * 60 }, g = "spin" })
		end
		b:ball("TurbineHub", 0.42, { 0, Y, 1.1 }, YELLOW, { g = "spin" })
		-- see-through tank with three slots
		b:cyl("Tank", "Z", 1.75, 0.95, { 0, Y + 1.12, 0 }, "#c9f6ff", { m = "Glass", t = 0.6 })
		b:cyl("TankCap", "Z", 0.2, 1.08, { 0, Y + 1.12, 0.92 }, PURPLE)
		b:cyl("TankCap", "Z", 0.2, 1.08, { 0, Y + 1.12, -0.92 }, PURPLE)
		for i = 1, 3 do
			b:ball("Slot" .. i, 0.52, { 0, Y + 1.12, 0.56 - (i - 1) * 0.56 }, WHITE, { t = 0.9 })
		end
		-- ribbed hose from the motor round to the neck
		for i = 0, 7 do
			local a = rad(180 / 7 * i)
			b:at(-0.55 - 0.85 * sin(a), Y - 0.1, 0.95 * cos(a) - 0.4, 0, math.deg(math.atan2(0.85 * cos(a), 0.95 * sin(a))), 0, function()
				b:cyl("Hose", "Z", 0.44, if i % 2 == 0 then 0.52 else 0.4, { 0, 0, 0 }, if i % 2 == 0 then DARK else YELLOW)
			end)
		end
		-- neck and the big flared mouth
		b:cyl("Neck", "Z", 0.5, 0.8, { 0, Y, -1.05 }, DARK)
		for i, d in { 1, 1.35, 1.75, 2.2 } do
			b:cyl("Flare", "Z", 0.3, d, { 0, Y, -1.1 - i * 0.27 }, if i % 2 == 0 then YELLOW else ORANGE)
		end
		b:ring("Lip", 12, 1.28, 0.34, 0.5, { 0, Y, -2.55 }, PURPLE)
		b:cyl("Mouth", "Z", 0.06, 2.3, { 0, Y, -2.42 }, "#170b2b")
		b:ring("MouthGlow", 6, 0.62, 0.1, 0.06, { 0, Y, -2.47 }, CYAN, { m = "Neon", g = "glow" })
		for i, x in { -0.62, 0, 0.62 } do
			b:block("Tooth", { 0.42, if i == 2 then 0.46 else 0.38, 0.16 }, { x, Y + (if i == 2 then 0.9 else 0.72), -2.68 }, WHITE)
		end
		-- grumpy eyes on top of the mouth
		for _, s in { -1, 1 } do
			b:ball("Eye", 0.84, { s * 0.5, Y + 1.5, -2.45 }, WHITE)
			b:ell("Pupil", { 0.34, 0.4, 0.2 }, { s * 0.42, Y + 1.46, -2.82 }, DARK)
			b:block("Brow", { 0.98, 0.26, 0.36 }, { s * 0.5, Y + 1.83, -2.62 }, DARK, { r = { 0, 0, s * 24 } })
		end
		return b:done({ length = 4, muzzle = { 0, Y, -2.9 } })
	end

	-- ammo: centred on the origin, front -Z
	function M.vacuum_barrel()
		local b = newBuilder("vacuum_barrel", "Barrel shot")
		b:cyl("Barrel", "Y", 2.6, 1.9, { 0, 0, 0 }, "#dc281e")
		for _, y in { -0.8, 0.8 } do
			b:cyl("Band", "Y", 0.2, 2.02, { 0, y, 0 }, YELLOW)
		end
		b:cyl("Fuse", "Y", 0.5, 0.18, { 0, 1.5, 0 }, DARK)
		b:ball("Spark", 0.5, { 0, 1.8, 0 }, "#ffe95a", { m = "Neon" })
		return b:done({ length = 2 })
	end

	function M.vacuum_duck()
		local b = newBuilder("vacuum_duck", "Rubber duck")
		local BEAK = "#ff7a1a"
		b:ell("Body", { 1.7, 1.3, 2.1 }, { 0, -0.35, 0.1 }, YELLOW)
		b:ell("Tail", { 0.8, 0.5, 0.9 }, { 0, 0.05, 1.1 }, YELLOW, { r = { 40, 0, 0 } })
		b:ball("Head", 1.25, { 0, 0.7, -0.5 }, YELLOW)
		b:ell("Beak", { 0.75, 0.24, 0.7 }, { 0, 0.62, -1.2 }, BEAK)
		for _, s in { -1, 1 } do
			b:ell("Wing", { 0.3, 0.8, 1.2 }, { s * 0.8, -0.25, 0.25 }, "#ffbe1e", { r = { 15, 0, 0 } })
			b:ball("Eye", 0.26, { s * 0.36, 0.92, -0.98 }, DARK)
		end
		return b:done({ length = 2.2 })
	end

	function M.vacuum_cone()
		local b = newBuilder("vacuum_cone", "Traffic cone")
		b:block("Base", { 2, 0.25, 2 }, { 0, -1.1, 0 }, "#e2590f")
		for i, d in { 1.5, 1.22, 0.94, 0.66, 0.4 } do
			b:cyl("Cone", "Y", 0.46, d, { 0, -1.2 + i * 0.44, 0 }, if i % 2 == 0 then WHITE else "#ff6a13")
		end
		return b:done({ length = 2 })
	end

	function M.vacuum_ringlight()
		local b = newBuilder("vacuum_ringlight", "Broken ring light")
		-- one piece of the ring is missing
		for i = 0, 8 do
			local a = 36 * i
			b:block("Ring", { 0.34, 0.62, 0.3 }, { 0.92 * cos(rad(a)), 0.4 + 0.92 * sin(rad(a)), 0 }, if i % 4 == 3 then "#8a93a6" else "#eafcff", { r = { 0, 0, a }, m = if i % 4 == 3 then nil else "Neon" })
		end
		b:cyl("Stand", "Y", 1.3, 0.2, { 0, -1.1, 0.1 }, DARK)
		b:block("Clamp", { 0.5, 0.3, 0.4 }, { 0, -0.55, 0.05 }, "#ff4fa3")
		return b:done({ length = 2 })
	end

	return M
end
