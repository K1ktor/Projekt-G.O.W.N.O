-- Dance Challenge models: the disco ball on a stick (held) and the flying / hovering ball.
-- Everything in group "ball" is hidden on the held tool while the ball is away.
return function(newBuilder)
	local COLORS = { "#ff4fd8", "#35e6ff", "#ffe23d", "#7dff5a", "#a45bff", "#ff8a2b" }
	local SILVER, DARK, GOLD, PINK = "#e9eefc", "#3a2466", "#ffc62e", "#ff4fd8"
	local rad, cos = math.rad, math.cos

	-- mirror tiles on a sphere; every third tile glows
	local function discoBall(b, d, rows)
		b:ball("BallCore", d * 0.93, { 0, 0, 0 }, "#8d7bd6", { g = "ball", light = { range = 14, brightness = 1.6 } })
		local r, k, hue = d / 2, 0, 0
		for _, row in ipairs(rows) do
			local lat, n = row[1], row[2]
			local w = 2 * r * cos(rad(lat)) * math.tan(math.pi / n) * 0.86
			for i = 0, n - 1 do
				k += 1
				local yaw = 360 * i / n + row[3]
				b:at(0, 0, 0, 0, yaw, 0, function()
					b:at(0, 0, 0, lat, 0, 0, function()
						local glow = k % 3 == 0
						local c = SILVER
						if k % 3 ~= 1 then
							hue += 1
							c = COLORS[hue % #COLORS + 1]
						end
						b:block("Mirror", { w, row[4], 0.12 }, { 0, 0, -r * 0.97 }, c, { m = if glow then "Neon" else nil, g = "ball" })
					end)
				end)
			end
		end
	end

	local M = {}

	function M.dance_challenge()
		local b = newBuilder("dance_challenge", "Dance Challenge")
		b:at(0, 0, 0, -28, 0, 0, function()
			b:cyl("Handle", "Y", 1.3, 0.42, { 0, 0, 0 }, DARK)
			b:cyl("HandleBand", "Y", 0.14, 0.5, { 0, -0.36, 0 }, PINK)
			b:cyl("HandleBand", "Y", 0.14, 0.5, { 0, 0.02, 0 }, "#35e6ff")
			b:cyl("HandleBand", "Y", 0.14, 0.5, { 0, 0.4, 0 }, PINK)
			b:ball("Pommel", 0.62, { 0, -0.74, 0 }, GOLD)
			b:cyl("HandleTop", "Y", 0.18, 0.82, { 0, 0.72, 0 }, GOLD)
			-- two fat chain links
			b:ring("Link", 8, 0.2, 0.13, 0.13, { 0, 1, 0 }, GOLD)
			b:at(0, 1.36, 0, 0, 90, 0, function()
				b:ring("Link", 8, 0.2, 0.13, 0.13, { 0, 0, 0 }, GOLD)
			end)
			b:cyl("Cap", "Y", 0.26, 0.8, { 0, 1.72, 0 }, GOLD, { g = "ball" })
			b:at(0, 2.75, 0, 0, 0, 0, function()
				discoBall(b, 2.2, { { 54, 6, 0, 0.6 }, { 18, 10, 18, 0.62 }, { -18, 10, 0, 0.62 }, { -54, 6, 30, 0.6 } })
				b:cyl("Tip", "Y", 0.2, 0.5, { 0, 1.08, 0 }, GOLD, { g = "ball" })
			end)
		end)
		return b:done({ length = 4.6, muzzle = { 0, 2.4, -1.4 } })
	end

	function M.disco_ball()
		local b = newBuilder("disco_ball", "Disco Ball")
		b:cyl("Cap", "Y", 0.3, 0.8, { 0, 1.1, 0 }, GOLD, { g = "ball" })
		discoBall(b, 2.4, { { 48, 6, 0, 0.95 }, { 0, 9, 20, 0.95 }, { -48, 6, 30, 0.95 } })
		return b:done({ length = 2.4 })
	end

	return M
end
