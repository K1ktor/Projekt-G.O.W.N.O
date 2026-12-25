--!nonstrict
-- Accessories: hats, face wear and flying buddies of the influencers' closet (names and prices: Shared/Closet).
-- Pure Luau on PartSpec (see ModelSpec). Accessories.Dress(spec, wear) puts them on ANY influencer spec, hybrids and duos
-- too: it measures the head by shooting rays at its parts, so a new look needs no extra work.
-- The added parts are in the group "head", so they bob with it. Test: tests/closet_test.
local Accessories = {}

local WHITE, INK, GOLD, RED = "#FFFFFF", "#1B1A22", "#FFC02E", "#E8323C"

----------------------------------------------------------------------
-- Items. add(shape, size, position, colour, opts { m, r, t }), front = -Z
----------------------------------------------------------------------
-- upright / facing-the-viewer cylinders
local function up(add, h, d, y, c, o)
	o = o or {}
	add("Cylinder", { h, d, d }, { o.x or 0, y, o.z or 0 }, c, { m = o.m, t = o.t, r = o.r or { 0, 0, 90 } })
end
local function disc(add, d, x, y, z, c, m, depth)
	add("Cylinder", { depth or 0.06, d, d }, { x, y, z }, c, { m = m, r = { 0, 90, 0 } })
end

-- y = 0 is the top of the head, 1 unit = the width of the head
local HATS = {
	cone = function(add)
		add("Block", { 1.12, 0.09, 1.12 }, { 0, 0.04, 0 }, "#FF6A1A")
		for i, c in { "#FF6A1A", WHITE, "#FF6A1A", WHITE, "#FF6A1A" } do
			up(add, 0.22, 0.86 - i * 0.14, 0.2 * i - 0.02, c)
		end
	end,
	party = function(add)
		for i, c in { "#FF4FA3", "#FFD93B", "#38C6FF", "#8CE04B", "#FF4FA3" } do
			up(add, 0.21, 0.86 - i * 0.14, 0.19 * i - 0.1, c)
		end
		add("Ball", { 0.26, 0.26, 0.26 }, { 0, 1.02, 0 }, WHITE, { m = "Fabric" })
	end,
	pan = function(add)
		up(add, 0.2, 1.24, 0.1, "#2B2D34", { m = "Metal" })
		up(add, 0.05, 1.1, 0.22, "#44474F", { m = "Metal" })
		add("Block", { 1.0, 0.1, 0.2 }, { -1.05, 0.14, 0 }, "#2B2D34", { r = { 0, 0, -8 } })
		add("Block", { 0.3, 0.13, 0.24 }, { -1.5, 0.2, 0 }, RED, { r = { 0, 0, -8 } })
	end,
	plunger = function(add)
		up(add, 0.12, 0.92, 0.04, "#A62B22")
		add("Ellipsoid", { 0.84, 0.62, 0.84 }, { 0, 0.12, 0 }, "#C63A2E")
		up(add, 1.05, 0.13, 0.88, "#C98F4E", { m = "Wood" })
		add("Ball", { 0.18, 0.18, 0.18 }, { 0, 1.42, 0 }, "#B57B3C")
	end,
	propeller = function(add)
		add("Ellipsoid", { 1.14, 0.8, 1.14 }, { 0, -0.02, 0 }, "#2F7BFF")
		add("Ellipsoid", { 0.5, 0.82, 1.16 }, { 0, -0.01, 0 }, RED)
		add("Block", { 0.8, 0.07, 0.42 }, { 0, -0.02, -0.68 }, "#FFD23F")
		up(add, 0.26, 0.09, 0.48, "#8A8F9A")
		add("Block", { 0.62, 0.05, 0.17 }, { 0.32, 0.6, 0 }, "#FFD23F", { r = { 18, 0, 0 } })
		add("Block", { 0.62, 0.05, 0.17 }, { -0.32, 0.6, 0 }, "#4CD964", { r = { -18, 0, 0 } })
		add("Ball", { 0.15, 0.15, 0.15 }, { 0, 0.62, 0 }, RED)
	end,
	egg = function(add)
		add("Ellipsoid", { 1.5, 0.16, 1.2 }, { 0.04, 0.05, 0 }, WHITE)
		add("Ellipsoid", { 0.8, 0.15, 1.45 }, { -0.25, 0.04, -0.05 }, "#FBFBF6")
		add("Ellipsoid", { 0.62, 0.5, 0.62 }, { 0.02, 0.12, -0.06 }, "#FFB81C")
		add("Ellipsoid", { 0.16, 0.1, 0.12 }, { -0.1, 0.33, -0.18 }, "#FFF0B8")
	end,
	cactus = function(add)
		up(add, 0.36, 0.56, 0.18, "#C8683A")
		up(add, 0.12, 0.68, 0.38, "#DB7C4B")
		add("Ellipsoid", { 0.42, 0.98, 0.42 }, { 0, 0.84, 0 }, "#3FA650")
		add("Block", { 0.3, 0.13, 0.13 }, { 0.26, 0.78, 0 }, "#3FA650")
		add("Ellipsoid", { 0.18, 0.42, 0.18 }, { 0.42, 0.92, 0 }, "#4CBB5E")
		add("Ellipsoid", { 0.16, 0.34, 0.16 }, { -0.3, 1.0, 0 }, "#4CBB5E", { r = { 0, 0, 35 } })
		add("Ball", { 0.2, 0.2, 0.2 }, { 0.03, 1.33, -0.03 }, "#FF5FA8")
		for _, x in { -0.09, 0.09 } do
			add("Ball", { 0.08, 0.08, 0.08 }, { x, 0.95, -0.19 }, INK)
		end
	end,
	duck = function(add)
		add("Ellipsoid", { 0.86, 0.6, 1.06 }, { 0, 0.24, 0.06 }, "#FFD92E")
		add("Ellipsoid", { 0.3, 0.3, 0.4 }, { 0, 0.44, 0.52 }, "#FFD92E", { r = { 35, 0, 0 } })
		add("Ball", { 0.58, 0.58, 0.58 }, { 0, 0.74, -0.26 }, "#FFE04A")
		add("Ellipsoid", { 0.3, 0.12, 0.3 }, { 0, 0.69, -0.58 }, "#FF8A1F")
		for _, x in { -1, 1 } do
			add("Ball", { 0.11, 0.11, 0.11 }, { x * 0.15, 0.84, -0.49 }, INK)
			add("Ellipsoid", { 0.12, 0.3, 0.55 }, { x * 0.42, 0.28, 0.1 }, "#F5C518")
		end
	end,
	viking = function(add)
		add("Ellipsoid", { 1.16, 0.95, 1.16 }, { 0, -0.04, 0 }, "#AEB6C2", { m = "Metal" })
		up(add, 0.16, 1.2, -0.02, "#B07A2E")
		add("Block", { 0.13, 0.5, 1.0 }, { 0, 0.24, 0 }, "#B07A2E")
		for _, x in { -1, 1 } do
			add("Cylinder", { 0.36, 0.28, 0.28 }, { x * 0.68, 0.14, 0 }, "#F3E9D2", { r = { 0, 0, x * 15 } })
			add("Cylinder", { 0.36, 0.2, 0.2 }, { x * 0.9, 0.34, 0 }, "#F3E9D2", { r = { 0, 0, x * 60 } })
			add("Cylinder", { 0.3, 0.12, 0.12 }, { x * 0.93, 0.62, 0 }, "#D8C9A2", { r = { 0, 0, x * 95 } })
		end
	end,
	wizard = function(add)
		up(add, 0.08, 1.7, 0.03, "#5B34C9")
		up(add, 0.16, 0.98, 0.13, GOLD)
		up(add, 0.32, 0.88, 0.32, "#6A40DC")
		up(add, 0.3, 0.68, 0.6, "#6A40DC")
		up(add, 0.3, 0.46, 0.85, "#6A40DC", { x = 0.03, r = { 0, 0, 82 } })
		up(add, 0.32, 0.25, 1.1, "#6A40DC", { x = 0.12, r = { 0, 0, 62 } })
		for _, r in { 0, 45 } do
			add("Block", { 0.24, 0.24, 0.06 }, { 0, 0.42, -0.43 }, "#FFE36B", { m = "Neon", r = { 0, 0, r } })
		end
	end,
	aquarium = function(add)
		add("Ball", { 1.04, 1.04, 1.04 }, { 0, 0.5, 0 }, "#BFEBFF", { m = "Glass", t = 0.55 })
		add("Ellipsoid", { 0.94, 0.7, 0.94 }, { 0, 0.4, 0 }, "#3FA9F5", { t = 0.5 })
		add("Ellipsoid", { 0.7, 0.14, 0.7 }, { 0, 0.1, 0 }, "#F2D48A")
		up(add, 0.07, 0.62, 0.96, "#E8F8FF")
		add("Ellipsoid", { 0.4, 0.24, 0.16 }, { -0.04, 0.46, -0.1 }, "#FF7A1A")
		add("Block", { 0.16, 0.2, 0.05 }, { 0.2, 0.46, -0.1 }, "#FFA23F", { r = { 0, 0, 45 } })
		add("Ball", { 0.07, 0.07, 0.07 }, { -0.15, 0.5, -0.19 }, INK)
	end,
	volcano = function(add)
		for i = 1, 4 do
			up(add, 0.22, 1.24 - i * 0.18, 0.2 * i - 0.12, if i % 2 == 0 then "#5A3B32" else "#6B473B", { m = "Slate" })
		end
		up(add, 0.08, 0.44, 0.8, "#FF5A1F", { m = "Neon" })
		add("Ellipsoid", { 0.16, 0.62, 0.12 }, { 0.1, 0.52, -0.37 }, "#FF7A2A", { m = "Neon", r = { -24, 0, 6 } })
		add("Ellipsoid", { 0.13, 0.42, 0.12 }, { -0.2, 0.6, -0.27 }, "#FFB02E", { m = "Neon", r = { -24, 0, -10 } })
		add("Ball", { 0.28, 0.28, 0.28 }, { 0.02, 1.02, 0 }, "#9A9AA4")
		add("Ball", { 0.38, 0.38, 0.38 }, { 0.14, 1.26, 0.04 }, "#B9B9C2")
	end,
	pigeon = function(add)
		up(add, 0.2, 1.1, 0.08, "#8A6237", { m = "Fabric" })
		up(add, 0.12, 1.24, 0.18, "#A67A48", { m = "Fabric" })
		add("Ellipsoid", { 0.56, 0.5, 0.82 }, { 0.06, 0.46, 0.05 }, "#8D97A8")
		add("Ellipsoid", { 0.32, 0.42, 0.34 }, { 0.06, 0.72, -0.26 }, "#4C9C8A")
		add("Ball", { 0.36, 0.36, 0.36 }, { 0.06, 0.96, -0.32 }, "#7B8698")
		add("Block", { 0.1, 0.08, 0.2 }, { 0.06, 0.93, -0.55 }, "#F0A84A")
		for _, x in { -1, 1 } do
			add("Ball", { 0.12, 0.12, 0.12 }, { 0.06 + x * 0.14, 1.01, -0.42 }, "#FF7A2A")
			add("Ball", { 0.06, 0.06, 0.06 }, { 0.06 + x * 0.16, 1.01, -0.475 }, INK)
		end
		add("Ellipsoid", { 0.2, 0.26, 0.2 }, { -0.32, 0.32, -0.26 }, WHITE)
	end,
	disco = function(add)
		up(add, 0.1, 0.5, 0.04, INK)
		add("Ball", { 1.1, 1.1, 1.1 }, { 0, 0.58, 0 }, "#C9D3E2", { m = "Foil" })
		for i, c in { "#FF4FD8", "#4FE3FF", "#FFE14F", "#7CFF5A", "#FF7A4F", "#A36BFF", "#4FE3FF" } do
			local a, h = math.rad(i * 48 - 190), ({ 0.24, -0.02, 0.3, -0.24, 0.1, 0.3, -0.2 })[i]
			local r = math.sqrt(0.55 ^ 2 - h * h)
			add("Block", { 0.2, 0.2, 0.08 }, { math.sin(a) * r, 0.58 + h, -math.cos(a) * r }, c, { m = "Neon", r = { 0, -math.deg(a), 0 } })
		end
	end,
	ufo = function(add)
		up(add, 0.62, 0.72, 0.28, "#9BFFB0", { m = "Neon", t = 0.7 })
		add("Ellipsoid", { 1.5, 0.36, 1.5 }, { 0, 0.72, 0 }, "#AEB6C6", { m = "Metal" })
		add("Ellipsoid", { 0.8, 0.72, 0.8 }, { 0, 0.88, 0 }, "#8CFFC9", { m = "Glass", t = 0.45 })
		add("Ellipsoid", { 0.3, 0.38, 0.3 }, { 0, 0.98, 0 }, "#58D94A")
		for i, c in { "#FF4F6D", "#FFE14F", "#4FC8FF", "#FF4F6D", "#FFE14F" } do
			local a = math.rad(i * 40 - 120)
			add("Ball", { 0.15, 0.15, 0.15 }, { math.sin(a) * 0.7, 0.7, -math.cos(a) * 0.7 }, c, { m = "Neon" })
		end
	end,
	toilet = function(add)
		up(add, 0.22, 0.56, 0.1, "#E0A41C")
		add("Ellipsoid", { 0.82, 0.62, 0.98 }, { 0, 0.36, -0.08 }, GOLD)
		add("Cylinder", { 0.1, 0.92, 0.92 }, { 0, 0.62, -0.1 }, "#FFD66B", { r = { 0, 0, 90 } })
		add("Cylinder", { 0.12, 0.6, 0.6 }, { 0, 0.625, -0.1 }, "#4FB8F0", { r = { 0, 0, 90 } })
		add("Block", { 0.84, 0.66, 0.26 }, { 0, 0.86, 0.48 }, GOLD)
		add("Block", { 0.92, 0.1, 0.34 }, { 0, 1.22, 0.48 }, "#FFD66B")
		add("Block", { 0.2, 0.07, 0.08 }, { 0.24, 1.02, 0.33 }, WHITE)
	end,
}

-- y = 0 is the eye line, z = 0 the skin in front of the eyes, 1 unit = the distance between the eyes.
-- f = { nose = { y, z }, mouth = { y, z }, side = x of the ear, back = z of the ear }
local function arms(add, f, c)
	for _, x in { -1, 1 } do
		add("Block", { 0.08, 0.1, f.back + 0.08 }, { x * f.side, 0.1, f.back / 2 - 0.04 }, c)
	end
	add("Block", { f.side * 2 + 0.08, 0.1, 0.07 }, { 0, 0.18, -0.03 }, c)
end
local function rims(add, c, w, h, thick)
	for _, x in { -0.5, 0.5 } do
		add("Block", { w, thick, 0.1 }, { x, h / 2, -0.08 }, c)
		add("Block", { w, thick, 0.1 }, { x, -h / 2, -0.08 }, c)
		for _, s in { -1, 1 } do
			add("Block", { thick, h, 0.1 }, { x + s * (w - thick) / 2, 0, -0.08 }, c)
		end
		add("Block", { w - thick, h, 0.03 }, { x, 0, -0.06 }, "#BFE6FF", { t = 0.65 })
	end
end
local FACES = {
	clown = function(add, f)
		add("Ball", { 0.62, 0.62, 0.62 }, { 0, f.nose[1], f.nose[2] - 0.16 }, "#F5222D")
		add("Ball", { 0.13, 0.13, 0.13 }, { -0.13, f.nose[1] + 0.15, f.nose[2] - 0.4 }, "#FFC9CC")
	end,
	mustache = function(add, f)
		local y, z = f.mouth[1] + 0.2, f.mouth[2] - 0.08
		for _, x in { -1, 1 } do
			add("Ellipsoid", { 0.72, 0.3, 0.24 }, { x * 0.3, y, z }, "#3A2418", { r = { 0, 0, x * -12 } })
			add("Ellipsoid", { 0.44, 0.17, 0.17 }, { x * 0.7, y + 0.06, z }, "#3A2418", { r = { 0, 0, x * 42 } })
			add("Ball", { 0.13, 0.13, 0.13 }, { x * 0.85, y + 0.22, z }, "#3A2418")
		end
	end,
	nerd = function(add, f)
		arms(add, f, INK)
		rims(add, INK, 0.94, 0.72, 0.13)
		add("Block", { 0.18, 0.2, 0.16 }, { 0, 0.04, -0.09 }, WHITE)
	end,
	hearts = function(add, f)
		arms(add, f, "#C4166A")
		for _, x in { -0.5, 0.5 } do
			for _, s in { -0.16, 0.16 } do
				disc(add, 0.46, x + s, 0.1, -0.1, "#FF3D94", nil, 0.12)
			end
			add("Block", { 0.44, 0.44, 0.12 }, { x, -0.02, -0.1 }, "#FF3D94", { r = { 0, 0, 45 } })
			disc(add, 0.13, x - 0.2, 0.17, -0.165, "#FFD0E6")
		end
	end,
	monocle = function(add, f)
		disc(add, 1.02, 0.5, 0, -0.05, GOLD, "Metal", 0.1)
		disc(add, 0.84, 0.5, 0, -0.08, WHITE, nil, 0.1)
		disc(add, 0.36, 0.46, 0, -0.11, INK, nil, 0.1)
		disc(add, 0.12, 0.38, 0.09, -0.14, WHITE, nil, 0.1)
		add("Block", { 0.05, math.max(0.9, 0.4 - f.mouth[1]), 0.05 }, { 1.02, -0.5, -0.04 }, GOLD, { r = { 0, 0, 6 } })
	end,
	pixel = function(add, f)
		arms(add, f, INK)
		add("Block", { 2.1, 0.24, 0.12 }, { 0, 0.2, -0.1 }, INK)
		for _, x in { -0.5, 0.5 } do
			add("Block", { 0.86, 0.24, 0.12 }, { x, 0, -0.1 }, INK)
			add("Block", { 0.58, 0.22, 0.12 }, { x, -0.2, -0.1 }, INK)
			add("Block", { 0.17, 0.17, 0.05 }, { x - 0.26, 0.16, -0.16 }, WHITE)
			add("Block", { 0.17, 0.17, 0.05 }, { x - 0.09, 0, -0.16 }, WHITE)
		end
	end,
	stars = function(add, f)
		arms(add, f, "#E0951A")
		for _, x in { -0.5, 0.5 } do
			for _, r in { 0, 30, 60 } do
				add("Block", { 0.66, 0.66, 0.1 }, { x, 0, -0.1 - r / 3000 }, GOLD, { r = { 0, 0, r } })
			end
			disc(add, 0.56, x, 0, -0.14, "#4A2A00", nil, 0.1)
			disc(add, 0.14, x - 0.13, 0.12, -0.18, "#FFF0B8", nil, 0.06)
		end
	end,
	laser = function(add)
		for _, x in { -0.5, 0.5 } do
			add("Ball", { 0.52, 0.52, 0.52 }, { x, 0, 0.02 }, "#FF2A2A", { m = "Neon" })
			add("Cylinder", { 2.6, 0.24, 0.24 }, { x, -0.12, -1.3 }, "#FF2A2A", { m = "Neon", t = 0.25, r = { 0, 90, -5 } })
			add("Cylinder", { 2.6, 0.1, 0.1 }, { x, -0.12, -1.32 }, "#FFE0E0", { m = "Neon", r = { 0, 90, -5 } })
		end
	end,
	hypno = function(add, f)
		arms(add, f, INK)
		for _, x in { -0.5, 0.5 } do
			for i, d in { 1.0, 0.8, 0.6, 0.4, 0.2 } do
				disc(add, d, x + (i % 2 - 0.5) * 0.04, 0, -0.05 - i * 0.03, if i % 2 == 1 then INK else WHITE, nil, 0.08)
			end
		end
	end,
	disguise = function(add, f)
		arms(add, f, INK)
		rims(add, INK, 0.94, 0.72, 0.13)
		add("Ellipsoid", { 0.5, 0.66, 0.6 }, { 0, f.nose[1] + 0.05, f.nose[2] - 0.2 }, "#F0A98C")
		for _, x in { -1, 1 } do
			add("Block", { 0.72, 0.2, 0.16 }, { x * 0.52, 0.56, -0.1 }, "#2A1A12", { r = { 0, 0, x * -10 } })
			add("Ellipsoid", { 0.62, 0.32, 0.26 }, { x * 0.24, f.mouth[1] + 0.2, f.mouth[2] - 0.1 }, "#2A1A12", { r = { 0, 0, x * -16 } })
		end
	end,
}
-- these sit in front of the eyes, so the influencer's own glasses come off
local COVERS_EYES = { nerd = true, hearts = true, pixel = true, stars = true, laser = true, hypno = true, disguise = true }

-- the middle of the buddy is 0, it floats next to the head
local BUDDIES = {
	balloon = function(add)
		add("Ellipsoid", { 0.95, 1.15, 0.95 }, { 0, 0.55, 0 }, "#FF3B5C")
		add("Ellipsoid", { 0.16, 0.26, 0.1 }, { -0.24, 0.82, -0.36 }, "#FFC2CC")
		add("Ball", { 0.16, 0.16, 0.16 }, { 0, -0.06, 0 }, "#D91E42")
		add("Block", { 0.04, 1.5, 0.04 }, { 0.05, -0.8, 0 }, WHITE, { r = { 0, 0, 4 } })
	end,
	raincloud = function(add)
		add("Ellipsoid", { 1.3, 0.55, 0.7 }, { 0, 0.3, 0 }, "#6F7A8E")
		add("Ball", { 0.66, 0.66, 0.66 }, { -0.2, 0.52, 0 }, "#7F8A9E")
		add("Ball", { 0.5, 0.5, 0.5 }, { 0.3, 0.46, 0 }, "#7F8A9E")
		for i, x in { -0.42, -0.14, 0.14, 0.42 } do
			add("Ellipsoid", { 0.1, 0.26, 0.1 }, { x, if i % 2 == 0 then -0.32 else -0.12, 0 }, "#4FB4FF", { m = "Neon" })
		end
		for _, x in { -0.16, 0.16 } do
			add("Ball", { 0.11, 0.11, 0.11 }, { x, 0.36, -0.34 }, INK)
		end
	end,
	drone = function(add)
		add("Ellipsoid", { 0.62, 0.36, 0.62 }, { 0, 0.1, 0 }, "#F2F4F8")
		for _, r in { 45, -45 } do
			add("Block", { 1.3, 0.08, 0.12 }, { 0, 0.2, 0 }, "#3A3F4C", { r = { 0, r, 0 } })
		end
		for _, x in { -0.46, 0.46 } do
			for _, z in { -0.46, 0.46 } do
				up(add, 0.04, 0.5, 0.3, "#9FE8FF", { x = x, z = z, t = 0.35 })
			end
		end
		add("Ball", { 0.28, 0.28, 0.28 }, { 0, 0.02, -0.26 }, INK)
		add("Ball", { 0.13, 0.13, 0.13 }, { 0, 0.02, -0.38 }, "#FF2E4D", { m = "Neon" })
	end,
	goldfish = function(add)
		add("Ellipsoid", { 0.5, 0.66, 1.0 }, { 0, 0.1, 0 }, "#FF8A1F")
		add("Ellipsoid", { 0.3, 0.3, 0.3 }, { 0, 0, -0.42 }, "#FFB25C")
		add("Ellipsoid", { 0.1, 0.62, 0.3 }, { 0, 0.32, 0.66 }, "#FF6A00", { r = { 40, 0, 0 } })
		add("Ellipsoid", { 0.1, 0.62, 0.3 }, { 0, -0.1, 0.66 }, "#FF6A00", { r = { -40, 0, 0 } })
		add("Ellipsoid", { 0.1, 0.36, 0.6 }, { 0, 0.44, 0.08 }, "#FF6A00")
		for _, x in { -1, 1 } do
			add("Ball", { 0.24, 0.24, 0.24 }, { x * 0.2, 0.22, -0.3 }, WHITE)
			add("Ball", { 0.13, 0.13, 0.13 }, { x * 0.27, 0.22, -0.37 }, INK)
			add("Ellipsoid", { 0.06, 0.2, 0.36 }, { x * 0.3, 0, 0.1 }, "#FFA94A", { r = { 20, x * 30, 0 } })
		end
		add("Ball", { 0.16, 0.16, 0.16 }, { 0.12, 0.5, -0.66 }, "#CFF1FF", { t = 0.4 })
	end,
	planet = function(add)
		add("Ball", { 0.86, 0.86, 0.86 }, { 0, 0.1, 0 }, "#B45CFF")
		add("Ellipsoid", { 0.88, 0.18, 0.88 }, { 0, 0.22, 0 }, "#D79BFF", { r = { 0, 0, 14 } })
		add("Cylinder", { 0.05, 1.6, 1.6 }, { 0, 0.1, 0 }, "#FFD66B", { r = { 12, 0, 104 } })
		add("Ball", { 0.24, 0.24, 0.24 }, { -0.62, 0.62, -0.2 }, "#E8ECF4")
	end,
	ghost = function(add)
		add("Ball", { 0.84, 0.84, 0.84 }, { 0, 0.34, 0 }, "#F6F7FF", { t = 0.08 })
		up(add, 0.52, 0.84, 0.08, "#F6F7FF", { t = 0.08 })
		for _, x in { -0.27, 0, 0.27 } do
			add("Ball", { 0.3, 0.3, 0.3 }, { x, -0.2, -0.06 }, "#F6F7FF", { t = 0.08 })
		end
		for _, x in { -1, 1 } do
			add("Ellipsoid", { 0.16, 0.24, 0.1 }, { x * 0.17, 0.38, -0.39 }, INK)
			add("Ellipsoid", { 0.28, 0.16, 0.16 }, { x * 0.48, 0.12, -0.1 }, "#F6F7FF", { r = { 0, 0, x * 30 } })
		end
		add("Ellipsoid", { 0.16, 0.2, 0.1 }, { 0, 0.14, -0.41 }, "#E8527A")
	end,
	cash = function(add)
		add("Block", { 0.9, 0.5, 0.26 }, { 0, 0.1, 0 }, "#3FBF5B", { r = { 0, 0, 8 } })
		add("Block", { 0.2, 0.53, 0.29 }, { 0, 0.1, 0 }, "#F4EBC8", { r = { 0, 0, 8 } })
		disc(add, 0.26, -0.28, 0.06, -0.12, "#D8FFD8")
		disc(add, 0.26, 0.28, 0.14, -0.12, "#D8FFD8")
		for _, x in { -1, 1 } do
			add("Ellipsoid", { 0.72, 0.24, 0.12 }, { x * 0.72, 0.42, 0.06 }, WHITE, { r = { 0, 0, x * 32 } })
			add("Ellipsoid", { 0.5, 0.2, 0.1 }, { x * 0.66, 0.22, 0.06 }, "#E6EEFA", { r = { 0, 0, x * 14 } })
		end
	end,
}
Accessories.Builders = { Hat = HATS, Face = FACES, Buddy = BUDDIES }

----------------------------------------------------------------------
-- Measuring a head
----------------------------------------------------------------------
local function base(name)
	return (string.gsub(name or "", "%-?%d+$", ""))
end

local OWN_HAT = { Bill = true, CutBeanie = true, Halo = true, HornBase = true, HornTip = true }
local function isOwnHat(name)
	return OWN_HAT[name] or string.find(name, "^Cap") or string.find(name, "^CutCap") or string.find(name, "^Beanie") or string.find(name, "^Crown") or string.find(name, "^Hat")
end
local function isOwnGlasses(name)
	return string.find(name, "^Glass") or string.find(name, "^Shade")
end

local function frameOf(ps)
	local r = ps.r or { 0, 0, 0 }
	return CFrame.new(ps.p[1], ps.p[2], ps.p[3]) * CFrame.Angles(math.rad(r[1]), math.rad(r[2]), math.rad(r[3]))
end

-- half size along the world axes
local function halfSize(ps)
	local cf, s = frameOf(ps), ps.size
	local round = ps.s == "Ball" or ps.s == "Ellipsoid"
	local function along(axis)
		local x, y, z = cf.XVector[axis] * s[1] / 2, cf.YVector[axis] * s[2] / 2, cf.ZVector[axis] * s[3] / 2
		return if round then math.sqrt(x * x + y * y + z * z) else math.abs(x) + math.abs(y) + math.abs(z)
	end
	return along("X"), along("Y"), along("Z")
end

-- how far along the ray the first of the parts is (nil = missed all)
local function ray(parts, from, dir)
	local best = nil
	for _, ps in parts do
		local cf = frameOf(ps)
		local o, d = cf:PointToObjectSpace(from), cf:VectorToObjectSpace(dir)
		local sx, sy, sz = ps.size[1] / 2, ps.size[2] / 2, ps.size[3] / 2
		local hit = nil
		if ps.s == "Ball" or ps.s == "Ellipsoid" then
			local ox, oy, oz, dx, dy, dz = o.X / sx, o.Y / sy, o.Z / sz, d.X / sx, d.Y / sy, d.Z / sz
			local a, b, c = dx * dx + dy * dy + dz * dz, ox * dx + oy * dy + oz * dz, ox * ox + oy * oy + oz * oz - 1
			local q = b * b - a * c
			if q >= 0 then
				hit = (-b - math.sqrt(q)) / a
			end
		else
			local near, far = -math.huge, math.huge
			for _, e in { { o.X, d.X, sx }, { o.Y, d.Y, sy }, { o.Z, d.Z, sz } } do
				if math.abs(e[2]) < 1e-6 then
					if math.abs(e[1]) > e[3] then
						near = math.huge
					end
				else
					local t1, t2 = (-e[3] - e[1]) / e[2], (e[3] - e[1]) / e[2]
					near, far = math.max(near, math.min(t1, t2)), math.min(far, math.max(t1, t2))
				end
			end
			if near <= far then
				hit = near
			end
		end
		if hit and hit > 0 and (not best or hit < best) then
			best = hit
		end
	end
	return best
end

local SKULLS = { Head = true, Skull = true, PhoneBody = true, CupBowl = true, Px_h = true, Px_s = true }
local EYES = { { "Eye", "EyeWhite" }, { "MaskEye" }, { "Print_w" } }
local MOUTHS = { Mouth = true, Smile = true, SmileL = true, SmileR = true, Grin = true, Lips = true, Smirk = true, MouthSeam = true, Print_m = true, MaskSmile = true }

-- parts = the head group of one person. Returns the box of the skull and where things go on it.
local function measure(parts)
	local skull, top, biggest, volume = {}, -math.huge, nil, 0
	for _, ps in parts do
		local name = base(ps.n)
		if string.sub(name, 1, 3) == "Px_" then
			table.insert(skull, ps)
		elseif SKULLS[name] then
			if ps.p[2] > top then -- a hybrid can carry its small head on top of a big one
				skull, top = { ps }, ps.p[2]
			end
		end
		local v = ps.size[1] * ps.size[2] * ps.size[3]
		if v > volume and (ps.t or 0) < 0.5 then
			biggest, volume = ps, v
		end
	end
	if #skull == 0 then
		skull = { biggest }
	end
	local lo, hi = { math.huge, math.huge, math.huge }, { -math.huge, -math.huge, -math.huge }
	for _, ps in skull do
		for i, h in { halfSize(ps) } do
			lo[i], hi[i] = math.min(lo[i], ps.p[i] - h), math.max(hi[i], ps.p[i] + h)
		end
	end
	local w, h, d = hi[1] - lo[1], hi[2] - lo[2], hi[3] - lo[3]
	local cx, cz = (lo[1] + hi[1]) / 2, (lo[3] + hi[3]) / 2

	local a = { x = cx, z = cz, w = w, h = h, d = d, top = hi[2], left = lo[1] }

	-- eyes
	local eyes = {}
	for _, names in EYES do
		for _, ps in parts do
			if table.find(names, base(ps.n)) and ps.p[2] > lo[2] - 0.2 and ps.p[2] < hi[2] + 0.5 then
				table.insert(eyes, ps)
			end
		end
		if #eyes > 0 then
			break
		end
	end
	local ex, ey, gap = 0, 0, 0
	for _, ps in eyes do
		ex, ey = ex + ps.p[1] / #eyes, ey + ps.p[2] / #eyes
	end
	for _, ps in eyes do
		gap += 2 * math.abs(ps.p[1] - ex) / #eyes
	end
	if #eyes == 0 then
		ex, ey = cx, lo[2] + h * 0.55
	end
	a.eyeX, a.eyeY, a.gap = ex, ey, math.clamp(gap, w * 0.4, w * 0.62)

	local my, n = 0, 0
	for _, ps in parts do
		if MOUTHS[base(ps.n)] and ps.p[2] < ey and ps.p[2] > lo[2] - 0.3 then
			my, n = my + ps.p[2], n + 1
		end
	end
	a.mouthY = if n > 0 then math.min(my / n, ey - 0.45 * a.gap) else ey - 0.33 * h
	return a
end

local function append(out, builder, origin, k, extra)
	builder(function(shape, size, p, c, o)
		o = o or {}
		table.insert(out, {
			n = "Acc", s = shape, c = c, m = o.m, t = o.t, r = o.r, g = "head",
			size = { size[1] * k, size[2] * k, size[3] * k },
			p = { origin[1] + p[1] * k, origin[2] + p[2] * k, origin[3] + p[3] * k },
		})
	end, extra)
end

local function dressHead(parts, wear, out)
	local function without(test)
		local kept, removed = {}, false
		for _, ps in parts do
			if test(base(ps.n)) then
				removed = true
			else
				table.insert(kept, ps)
			end
		end
		parts = kept
		return removed
	end

	local a = measure(parts)
	local hat, face, buddy = HATS[wear.Hat], FACES[wear.Face], BUDDIES[wear.Buddy]
	if hat then
		local pixels, hair = false, nil
		for _, ps in parts do
			pixels = pixels or string.sub(ps.n, 1, 3) == "Px_"
			hair = if base(ps.n) == "HairBack" then ps.c else hair
		end
		-- the influencer's own hat comes off (pixel people have theirs drawn into the head)
		if not pixels and without(isOwnHat) and hair then
			local bald = true
			for _, ps in parts do
				bald = bald and base(ps.n) ~= "HairTop"
			end
			if bald then -- the styles draw no hair under a hat
				table.insert(parts, { n = "AccHair", s = "Ellipsoid", size = { a.w * 1.03, a.h * 0.6, a.d * 1.05 }, p = { a.x, a.top - a.h * 0.14, a.z + a.d * 0.04 }, c = hair, g = "head" })
			end
		end
		local hits = {}
		for _, o in { { 0, 0 }, { 0.2, 0 }, { -0.2, 0 }, { 0, 0.2 }, { 0, -0.2 } } do
			local t = ray(parts, Vector3.new(a.x + o[1] * a.w, 100, a.z + o[2] * a.d), Vector3.new(0, -1, 0))
			table.insert(hits, if t then 100 - t else a.top)
		end
		table.sort(hits)
		local y = (hits[2] + hits[3] + hits[4]) / 3
		a.hatY = math.clamp(y, a.top - 0.25 * a.h, a.top + 0.6 * a.h) - 0.03 * a.w
	end
	if face then
		if COVERS_EYES[wear.Face] then
			without(isOwnGlasses)
		end
		local function skin(x, y)
			local t = ray(parts, Vector3.new(x, y, a.z - 50), Vector3.new(0, 0, 1))
			return if t then a.z - 50 + t else a.z - a.d / 2
		end
		local z = math.min(skin(a.eyeX - a.gap / 2, a.eyeY), skin(a.eyeX + a.gap / 2, a.eyeY))
		local k, noseY = a.gap, (a.eyeY + a.mouthY) / 2
		append(out, face, { a.eyeX, a.eyeY, z }, k, {
			nose = { (noseY - a.eyeY) / k, (skin(a.eyeX, noseY) - z) / k },
			mouth = { (a.mouthY - a.eyeY) / k, (skin(a.eyeX, a.mouthY) - z) / k },
			side = math.max(a.w / 2 / k, 0.96),
			back = math.max((a.z - z) / k, 0.1),
		})
	end
	if hat then
		append(out, hat, { a.x, a.hatY, a.z }, math.clamp(if a.d < a.w * 0.5 then a.w * 0.82 else math.min(a.w, a.d * 1.35), 0.9, 2.3)) -- flat = a sticker
	end
	if buddy then
		local k = math.clamp(a.w * 0.55, 0.75, 1.1)
		append(out, buddy, { a.left - 1.05 * k - 0.35, a.top - a.h * 0.15, a.z }, k)
	end
	for _, ps in parts do
		table.insert(out, ps)
	end
end

-- Returns a new spec wearing wear = { Hat, Face, Buddy = item ids } (the given one when there is nothing to put on).
function Accessories.Dress(spec, wear)
	if not wear or not (HATS[wear.Hat] or FACES[wear.Face] or BUDDIES[wear.Buddy]) then
		return spec
	end
	local new = table.clone(spec)
	new.parts = {}
	local heads = { {}, {} }
	for _, ps in spec.parts do
		if ps.g == "head" then
			table.insert(heads[if spec.duo and ps.p[1] < 0 then 2 else 1], ps)
		else
			table.insert(new.parts, ps)
		end
	end
	for i, parts in heads do
		if #parts > 0 then
			-- one buddy is enough for two people; it floats on the free side
			local last = i == 2 or #heads[2] == 0
			dressHead(parts, if last then wear else { Hat = wear.Hat, Face = wear.Face }, new.parts)
		end
	end
	return new
end

-- The item alone, about 1 to 2 studs big, for pictures in the UI. Returns nil for an unknown item.
function Accessories.ItemSpec(id)
	local builder = HATS[id] or FACES[id] or BUDDIES[id]
	if not builder then
		return nil
	end
	local parts = {}
	append(parts, builder, { 0, 0, 0 }, 1, { nose = { -0.45, 0 }, mouth = { -0.85, 0 }, side = 0.98, back = 0.7 })
	return { id = id, parts = parts }
end

return Accessories
