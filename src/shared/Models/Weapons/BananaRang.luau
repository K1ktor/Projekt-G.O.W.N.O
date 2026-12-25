-- Banana-rang: a grumpy banana bent like a boomerang. Held by one end; the flying one spins around its middle.
local PEEL, DARK_PEEL, TIP, DARK = "#ffdc3c", "#f2b91e", "#6b4a1e", "#2b1d3a"

return function(newBuilder)
	-- lies in the XZ plane, opens towards +Z
	local function banana(b)
		local n = 8
		for i = 0, n do
			local a = math.rad(-62 + 124 * i / n)
			local r = 2.1
			local fat = 0.86 - 0.42 * math.abs(i / n - 0.5) * 1.6
			local x, z = math.sin(a) * r, r - math.cos(a) * r - 0.7
			b:at(x, 0, z, 0, -math.deg(a), 0, function()
				b:cyl("Peel", "X", 0.66, fat, { 0, 0, 0 }, PEEL)
				b:cyl("Ridge", "X", 0.66, fat * 0.42, { 0, fat * 0.34, 0 }, DARK_PEEL)
			end)
			if i > 0 then
				local h = math.rad(-62 + 124 * (i - 0.5) / n)
				b:ball("Joint", fat * 0.98, { math.sin(h) * r, 0, r - math.cos(h) * r - 0.7 }, PEEL)
			end
			if i == 0 or i == n then
				local s = if i == 0 then -1 else 1
				b:at(x, 0, z, 0, -math.deg(a), 0, function()
					b:cyl("Tip", "X", if s < 0 then 0.55 else 0.25, 0.34, { s * 0.5, 0, 0 }, TIP)
				end)
			end
		end
		for _, s in ipairs({ -1, 1 }) do
			b:ball("Eye", 0.42, { s * 0.27, 0.32, -0.95 }, "#ffffff")
			b:ball("Pupil", 0.2, { s * 0.24, 0.35, -1.13 }, DARK)
			b:block("Brow", { 0.42, 0.12, 0.14 }, { s * 0.27, 0.58, -1.08 }, DARK, { r = { 0, 0, s * 24 } })
			b:block("Sticker", { 0.03, 0.3, 0.3 }, { s * 1.3, 0.38, -0.2 }, "#3cc7ff", { r = { 0, s * -30, 90 } })
		end
		b:block("Mouth", { 0.36, 0.09, 0.1 }, { 0, -0.02, -1.16 }, DARK)
	end
	return {
		banana_rang = function()
			local b = newBuilder("banana_rang", "Banana-rang")
			-- one end in the hand, the other up and forward
			b:at(0, 0.8, -2.1, 90, 0, 90, function()
				b:at(0, 0, 0, 0, 0, 0, function()
					banana(b)
				end)
			end)
			return b:done({ length = 3 })
		end,
		banana_flying = function()
			local b = newBuilder("banana_flying", "Banana")
			banana(b)
			return b:done({})
		end,
	}
end
