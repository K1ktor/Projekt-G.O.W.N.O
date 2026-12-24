-- Bass Drop models: `bass_drop` = the little guy you carry by his handle, `bass_drop_speaker` = the one on the floor.
-- Groups of the floor speaker, animated by src/client/Weapons/BassDrop.luau: cone, ring, eye, lid.
local PURPLE, DEEP, DARK, PINK, YELLOW, WHITE, CYAN = "#8b3dff", "#5a1fc4", "#241138", "#ff4fb0", "#ffd52e", "#ffffff", "#35e0ff"

return function(newBuilder)
	-- rounded box standing on y = 0 (6 parts)
	local function cabinet(b, w, h, r, y, c)
		b:block("Cabinet", { w, h, w - 2 * r }, { 0, y + h / 2, 0 }, c)
		b:block("Cabinet", { w - 2 * r, h - 0.01, w }, { 0, y + h / 2, 0 }, c)
		for _, s in ipairs({ { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }) do
			b:cyl("Corner", "Y", h - 0.02, 2 * r, { s[1] * (w / 2 - r), y + h / 2, s[2] * (w / 2 - r) }, c)
		end
	end

	-- k = scale, on the plane z = 0 looking to -Z
	local function face(b, k, lids)
		for _, s in ipairs({ -1, 1 }) do
			local x = s * 0.72 * k
			b:ell("Eye", { 1.15 * k, 1.25 * k, 0.4 * k }, { x, 0.35 * k, 0 }, WHITE, { g = "eye" })
			b:ell("Pupil", { 0.58 * k, 0.7 * k, 0.3 * k }, { x - s * 0.1 * k, 0.28 * k, -0.12 * k }, "#1a0b28", { g = "eye" })
			b:ell("Shine", { 0.2 * k, 0.22 * k, 0.12 * k }, { x + 0.08 * k, 0.48 * k, -0.25 * k }, WHITE, { g = "eye" })
			b:block("Brow", { 0.95 * k, 0.22 * k, 0.3 * k }, { x, 1.08 * k, -0.08 * k }, PINK, { r = { 0, 0, s * -14 } })
			if lids then
				-- 0.99 = hidden while awake (ModelSpec drops parts with t = 1)
				b:block("Lid", { 1.1 * k, 0.16 * k, 0.5 * k }, { x, 0.25 * k, 0 }, DARK, { g = "lid", t = 0.99, r = { 0, 0, s * 8 } })
			end
		end
		b:ell("Mouth", { 1.7 * k, 0.72 * k, 0.24 * k }, { 0, -0.62 * k, 0 }, "#3a0a2c")
		b:block("Teeth", { 1.05 * k, 0.2 * k, 0.2 * k }, { 0, -0.42 * k, -0.07 * k }, WHITE)
		b:ell("Tongue", { 0.75 * k, 0.3 * k, 0.16 * k }, { 0.1 * k, -0.79 * k, -0.08 * k }, PINK)
	end

	local M = {}

	function M.bass_drop()
		local b = newBuilder("bass_drop", "Bass Drop")
		b:cyl("Handle", "Z", 1.25, 0.34, { 0, 0, 0 }, DARK)
		for _, s in ipairs({ -1, 1 }) do
			b:block("HandlePost", { 0.42, 0.62, 0.24 }, { 0, -0.14, s * 0.7 }, YELLOW)
		end
		cabinet(b, 2.1, 1.9, 0.34, -2.3, PURPLE)
		b:block("Deck", { 1.6, 0.14, 1.95 }, { 0, -0.4, 0 }, DARK)
		for _, s in ipairs({ -1, 1 }) do
			b:cyl("Rim", "X", 0.14, 1.72, { s * 1.05, -1.35, 0 }, CYAN, { m = "Neon", g = "glow" })
			b:cyl("Surround", "X", 0.16, 1.5, { s * 1.08, -1.35, 0 }, DARK)
			b:cyl("Cone", "X", 0.14, 1.12, { s * 1.12, -1.35, 0 }, PINK)
			b:ell("Cap", { 0.3, 0.6, 0.6 }, { s * 1.18, -1.35, 0 }, YELLOW)
			b:block("Foot", { 0.5, 0.2, 1.5 }, { s * 0.65, -2.36, 0 }, YELLOW)
		end
		b:at(0, -1.33, -1.06, 0, 0, 0, function()
			face(b, 0.62)
		end)
		-- cable tail with a plug
		b:cyl("Tail", "Z", 0.5, 0.16, { 0, -1.9, 1.25 }, DARK)
		b:cyl("Tail", "Y", 0.5, 0.16, { 0, -1.68, 1.48 }, DARK)
		b:block("Plug", { 0.36, 0.34, 0.3 }, { 0, -1.3, 1.48 }, YELLOW)
		b:block("Pin", { 0.08, 0.24, 0.08 }, { -0.1, -1.03, 1.48 }, WHITE)
		b:block("Pin", { 0.08, 0.24, 0.08 }, { 0.1, -1.03, 1.48 }, WHITE)
		return b:done({ length = 2.8, muzzle = { 0, -1.2, -1.5 } })
	end

	function M.bass_drop_speaker()
		local b = newBuilder("bass_drop_speaker", "Bass Drop Speaker")
		for _, s in ipairs({ { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }) do
			b:cyl("Foot", "Y", 0.3, 0.9, { s[1] * 1.5, 0.15, s[2] * 1.5 }, YELLOW)
		end
		cabinet(b, 4.4, 2.2, 0.7, 0.2, PURPLE)
		b:cyl("Deck", "Y", 0.2, 4.25, { 0, 2.42, 0 }, DARK)
		-- owner coloured ring around the cone (12 parts)
		b:at(0, 2.55, 0, 90, 0, 0, function()
			b:ring("Ring", 12, 1.95, 0.32, 0.34, { 0, 0, 0 }, CYAN, { m = "Neon", g = "ring" })
		end)
		b:cyl("Surround", "Y", 0.22, 3.5, { 0, 2.5, 0 }, DEEP, { g = "cone" })
		b:cyl("Cone", "Y", 0.26, 2.9, { 0, 2.54, 0 }, PINK, { g = "cone" })
		b:cyl("ConeInner", "Y", 0.28, 2.1, { 0, 2.58, 0 }, "#ff86cb", { g = "cone" })
		b:ell("Cap", { 1.45, 0.85, 1.45 }, { 0, 2.66, 0 }, YELLOW, { g = "cone" })
		b:ell("CapShine", { 0.4, 0.12, 0.28 }, { -0.28, 3.02, -0.24 }, WHITE, { g = "cone", r = { -20, 30, 20 } })
		b:at(0, 1.25, -2.22, 0, 0, 0, function()
			face(b, 0.95, true)
		end)
		for _, s in ipairs({ -1, 1 }) do
			b:block("SideGrip", { 0.3, 0.34, 1.5 }, { s * 2.28, 1.6, 0 }, DARK)
			b:cyl("Tweeter", "X", 0.2, 0.8, { s * 2.18, 0.85, 0 }, DARK)
			b:cyl("TweeterGlow", "X", 0.24, 0.42, { s * 2.18, 0.85, 0 }, CYAN, { m = "Neon", g = "ring" })
		end
		b:cyl("Port", "Z", 0.16, 1.1, { 0, 1.35, 2.18 }, DARK)
		b:cyl("Tail", "Z", 1.1, 0.22, { 0.9, 0.35, 2.6 }, DARK)
		b:block("Plug", { 0.5, 0.4, 0.5 }, { 0.9, 0.35, 3.3 }, YELLOW)
		return b:done({ length = 4.4 })
	end

	return M
end
