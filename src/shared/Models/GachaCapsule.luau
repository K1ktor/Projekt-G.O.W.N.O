--!nonstrict
-- Gacha capsule (test capsule in the showroom + UI/GachaScene). Pure-Luau spec for ModelSpec.Build.
-- Feet on y = 0, front = -Z, about 7 studs tall. Groups:
--   "base" = pedestal, "shell" = lower half, "top" = glass half + knob (flies away), "core" = glowing star inside.
local GachaCapsule = {}

GachaCapsule.Center = 4.1 -- height of the middle of the capsule

local GOLD, DARK, WHITE = "#ffcf4a", "#1b1734", "#f6f3ff"

function GachaCapsule.build(color: string?)
	local main = color or "#7a3cff"
	local parts = {}
	local function add(g, n, s, size, p, c, m, extra)
		local part = { g = g, n = n, s = s, size = size, p = p, c = c, m = m }
		for k, v in extra or {} do
			part[k] = v
		end
		table.insert(parts, part)
	end
	-- flat disc: cylinders point along X, so turn them upright
	local function disc(g, n, y, h, d, c, m, extra)
		local e = { r = { 0, 0, 90 } }
		for k, v in extra or {} do
			e[k] = v
		end
		add(g, n, "Cylinder", { h, d, d }, { 0, y, 0 }, c, m, e)
	end

	disc("base", "Step1", 0.25, 0.5, 6.4, DARK, "SmoothPlastic")
	disc("base", "StepRim", 0.52, 0.08, 6, GOLD, "Neon")
	disc("base", "Step2", 0.8, 0.6, 4.6, "#2c2455", "SmoothPlastic")
	disc("base", "Cup", 1.35, 0.6, 3, GOLD, "Metal")
	for i = 0, 3 do
		local a = math.rad(45 + i * 90)
		add("base", "Claw", "Block", { 0.35, 1.7, 0.35 }, { math.cos(a) * 1.75, 1.95, math.sin(a) * 1.75 }, GOLD, "Metal", { r = { math.deg(math.sin(a)) * 0.35, 0, -math.deg(math.cos(a)) * 0.35 } })
	end

	-- lower half: stacked discs that follow a sphere of radius 2.3
	local cy, rad, n = GachaCapsule.Center, 2.3, 9
	for i = 1, n do
		local top = (i - 1) / n
		local d = 2 * rad * math.sqrt(1 - ((i - 0.5) / n) ^ 2)
		disc("shell", "Shell", cy - (top + 0.5 / n) * rad, rad / n + 0.02, d, if i == 5 then WHITE else main, "SmoothPlastic")
	end
	disc("shell", "Belt", cy, 0.34, 4.9, GOLD, "Metal")
	add("shell", "Button", "Cylinder", { 0.3, 1.2, 1.2 }, { 0, cy, -2.45 }, DARK, "SmoothPlastic", { r = { 0, 90, 0 } })
	add("shell", "ButtonGlow", "Cylinder", { 0.34, 0.8, 0.8 }, { 0, cy, -2.48 }, WHITE, "Neon", { r = { 0, 90, 0 } })

	add("top", "Glass", "Ball", { 4.5, 4.5, 4.5 }, { 0, cy, 0 }, "#cfe6ff", "Glass", { t = 0.62 })
	add("top", "Knob", "Ball", { 0.7, 0.7, 0.7 }, { 0, cy + 2.35, 0 }, GOLD, "Metal")
	-- star inside: three crossed diamonds
	for i = 0, 2 do
		add("core", "Star", "Block", { 1, 1, 0.3 }, { 0, cy + 0.85, 0 }, WHITE, "Neon", { r = { 0, i * 60, 45 }, light = if i == 0 then { range = 14, brightness = 2 } else nil })
	end
	return { id = "gacha_capsule", title = "Gacha Capsule", parts = parts }
end

return GachaCapsule
