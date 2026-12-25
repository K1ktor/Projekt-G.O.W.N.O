-- Party hat for whoever got hit (origin = middle of the head). The cannon itself is in WeaponModels.
return function(newBuilder)
	return {
		party_hat = function()
			local COLORS = { "#ff4fa3", "#ffc828", "#35c3ff", "#5dff8f" }
			local b = newBuilder("party_hat", "Party hat")
			for i = 0, 6 do
				b:cyl("Cone", "Y", 0.24, 1.15 - i * 0.16, { 0, 0.72 + i * 0.23, 0 }, COLORS[i % 4 + 1])
			end
			b:ball("Pompom", 0.46, { 0, 2.4, 0 }, "#ffffff")
			return b:done({})
		end,
	}
end
