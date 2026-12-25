-- Guard Goose: a goose with a security cap. Held under the arm, or walking (y = 0 is the ground).
local WHITE, SHADE, ORANGE, NAVY, GOLD, DARK = "#fdfdfa", "#dfe4ea", "#ff9330", "#24376b", "#ffd23c", "#231a30"

return function(newBuilder)
	local H = { g = "head" }
	-- body centre at (0, 1.7, 0.3); everything from the neck up has g = "head" (it stretches for a bite)
	local function goose(b, legs)
		b:ell("Body", { 1.9, 1.65, 2.9 }, { 0, 1.75, 0.35 }, WHITE)
		b:ell("Chest", { 1.6, 1.5, 1.4 }, { 0, 1.9, -0.6 }, WHITE)
		b:ell("Tail", { 0.9, 0.5, 1.2 }, { 0, 2.1, 1.75 }, SHADE, { r = { -24, 0, 0 } })
		for _, s in ipairs({ -1, 1 }) do
			b:ell("Wing", { 0.35, 1.15, 2.2 }, { s * 0.95, 1.95, 0.5 }, SHADE, { r = { -8, 0, s * 8 } })
			if legs then
				b:cyl("Leg", "Y", 0.8, 0.22, { s * 0.42, 0.55, 0.3 }, ORANGE)
				b:block("Foot", { 0.62, 0.14, 0.85 }, { s * 0.42, 0.08, 0.05 }, ORANGE)
			end
		end
		-- security vest
		b:cyl("Vest", "Z", 0.5, 1.72, { 0, 1.8, -0.15 }, NAVY)
		b:ball("Badge", 0.34, { 0.42, 2.15, -1.2 }, GOLD)
		for i = 0, 4 do
			b:ball("Neck", 0.82 - i * 0.035, { 0, 2.35 + i * 0.44, -0.95 - math.sin(i * 0.8) * 0.16 }, WHITE, H)
		end
		b:ell("Head", { 0.98, 0.95, 1.2 }, { 0, 4.45, -1.1 }, WHITE, H)
		b:ell("BeakTop", { 0.55, 0.3, 1.0 }, { 0, 4.45, -1.95 }, ORANGE, H)
		b:ell("BeakLow", { 0.45, 0.2, 0.8 }, { 0, 4.2, -1.85 }, "#e87a1a", H)
		for _, s in ipairs({ -1, 1 }) do
			b:ball("Eye", 0.32, { s * 0.38, 4.62, -1.48 }, "#ffffff", H)
			b:ball("Pupil", 0.17, { s * 0.4, 4.62, -1.61 }, DARK, H)
			b:block("Brow", { 0.4, 0.11, 0.14 }, { s * 0.36, 4.82, -1.56 }, DARK, { g = "head", r = { 0, 0, s * 26 } })
		end
		b:cyl("Cap", "Y", 0.34, 1.05, { 0, 5.0, -1.0 }, NAVY, H)
		b:cyl("CapTop", "Y", 0.16, 1.25, { 0, 5.22, -0.98 }, NAVY, H)
		b:block("CapBrim", { 0.9, 0.1, 0.5 }, { 0, 4.88, -1.6 }, DARK, H)
		b:ball("CapBadge", 0.26, { 0, 5.05, -1.52 }, GOLD, H)
	end
	return {
		guard_goose = function()
			local b = newBuilder("guard_goose", "Guard Goose")
			-- carried by the belly, looking ahead
			b:at(0, -1.0, -0.6, 0, 0, 0, function()
				goose(b, true)
			end)
			return b:done({ length = 3 })
		end,
		goose_walking = function()
			local b = newBuilder("goose_walking", "Goose")
			goose(b, true)
			return b:done({})
		end,
	}
end
