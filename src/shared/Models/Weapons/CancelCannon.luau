-- "Deleted user": the grey nobody a cancelled player turns into (y = 0 is the ground, front -Z).
-- The cannon itself is in WeaponModels.
return function(newBuilder)
	return {
		status_cancelled = function()
			local GREY, LIGHT, DARK, RED = "#8d95a3", "#c3c9d3", "#5b6270", "#ff2a55"
			local b = newBuilder("status_cancelled", "Deleted user")
			for _, s in ipairs({ -1, 1 }) do
				b:block("Leg", { 0.92, 1.9, 0.92 }, { s * 0.5, 0.95, 0 }, DARK)
				b:block("Arm", { 0.85, 2, 0.9 }, { s * 1.46, 2.95, 0 }, LIGHT)
			end
			b:block("Torso", { 2, 2.1, 1 }, { 0, 2.95, 0 }, GREY)
			b:cyl("Head", "Y", 1.25, 1.35, { 0, 4.65, 0 }, LIGHT)
			-- face: a question mark
			b:block("Mark", { 0.62, 0.17, 0.12 }, { 0, 5.05, -0.68 }, DARK)
			b:block("Mark", { 0.17, 0.34, 0.12 }, { -0.24, 4.86, -0.68 }, DARK)
			b:block("Mark", { 0.42, 0.17, 0.12 }, { -0.1, 4.66, -0.68 }, DARK)
			b:block("Mark", { 0.17, 0.3, 0.12 }, { 0, 4.48, -0.68 }, DARK)
			b:ball("MarkDot", 0.2, { 0, 4.2, -0.68 }, DARK)
			-- the prohibited sign stamped on the chest and the back
			for _, z in ipairs({ -0.55, 0.55 }) do
				b:at(0, 2.95, z, 0, 0, 0, function()
					b:cyl("StampRing", "Z", 0.1, 1.5, { 0, 0, 0 }, RED)
					b:cyl("StampInner", "Z", 0.12, 1.1, { 0, 0, 0 }, GREY)
					b:block("StampSlash", { 0.22, 1.3, 0.14 }, { 0, 0, 0 }, RED, { r = { 0, 0, 45 } })
				end)
			end
			return b:done({})
		end,
	}
end
