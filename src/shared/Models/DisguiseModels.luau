--!nonstrict
-- DisguiseModels: the props of Shared/Disguises as PartSpecs (see ModelSpec). Feet on y = 0, front = -Z.
-- Parts of the group "eyes" are shown only while the prop runs or peeks (Disguises.client).
local DisguiseModels = {}

local WHITE, INK, GOLD = "#FFFFFF", "#1B1A22", "#FFC02E"

local function builder(id)
	local spec = { id = id, parts = {} }
	local function add(shape, size, at, color, o)
		o = o or {}
		table.insert(spec.parts, { n = o.g or "Part", s = shape, size = size, p = at, c = color, m = o.m, r = o.r, t = o.t, g = o.g })
	end
	-- standing cylinder
	local function up(h, d, y, color, o)
		o = o or {}
		add("Cylinder", { h, d, d }, { o.x or 0, y, o.z or 0 }, color, { m = o.m, r = { 0, 0, 90 }, t = o.t })
	end
	-- cylinder facing the viewer
	local function disc(d, depth, x, y, z, color, o)
		add("Cylinder", { depth, d, d }, { x, y, z }, color, { m = o and o.m, r = { 0, 90, 0 }, g = o and o.g })
	end
	-- z = the surface the eyes sit on
	local function eyes(y, z, gap, size)
		for _, x in { -gap, gap } do
			disc(size, 0.12, x, y, z - 0.04, WHITE, { g = "eyes" })
			disc(size * 0.5, 0.12, x + size * 0.08, y - size * 0.05, z - 0.09, INK, { g = "eyes" })
		end
	end
	return spec, add, up, disc, eyes
end

local BUILD = {
	box = function(add, up, disc, eyes)
		add("Block", { 3.6, 3.2, 3.2 }, { 0, 1.6, 0 }, "#C89560")
		add("Block", { 0.6, 0.06, 3.24 }, { 0, 3.21, 0 }, "#E6CFA0")
		add("Block", { 0.6, 1, 0.06 }, { 0, 2.72, -1.61 }, "#E6CFA0")
		add("Block", { 0.6, 1, 0.06 }, { 0, 2.72, 1.61 }, "#E6CFA0")
		for _, x in { -1, 1 } do
			add("Block", { 1.55, 0.08, 3.2 }, { x * 1.0, 3.22, 0 }, "#B9854F")
			add("Block", { 0.06, 0.35, 1.1 }, { x * 1.8, 2.3, 0 }, "#5E3F22")
		end
		-- this side up
		for _, x in { 0.75, 1.25 } do
			add("Block", { 0.12, 0.55, 0.06 }, { x, 0.75, -1.61 }, "#5E3F22")
			add("Wedge", { 0.06, 0.22, 0.2 }, { x - 0.1, 1.12, -1.61 }, "#5E3F22", { r = { 0, 90, 0 } })
			add("Wedge", { 0.06, 0.22, 0.2 }, { x + 0.1, 1.12, -1.61 }, "#5E3F22", { r = { 0, -90, 0 } })
		end
		eyes(1.75, -1.6, 0.5, 0.7)
	end,
	plant = function(add, up, disc, eyes)
		up(1.3, 2, 0.75, "#C8683A")
		up(0.25, 1.7, 0.12, "#A9522A")
		up(0.45, 2.4, 1.6, "#DB7C4B")
		up(0.1, 2.05, 1.8, "#4B3222")
		up(1.6, 0.3, 2.5, "#7A5230", { m = "Wood" })
		add("Ball", { 2.1, 2.1, 2.1 }, { 0, 3.7, 0 }, "#3FA650")
		add("Ball", { 1.5, 1.5, 1.5 }, { -0.85, 3.25, 0.1 }, "#358F45")
		add("Ball", { 1.5, 1.5, 1.5 }, { 0.85, 3.35, 0.2 }, "#4CBB5E")
		add("Ball", { 1.3, 1.3, 1.3 }, { 0.2, 4.65, 0.1 }, "#4CBB5E")
		for i = 0, 6 do
			local a = i / 7 * math.pi * 2
			add("Ellipsoid", { 0.7, 0.16, 1.9 }, { math.sin(a) * 0.9, 2.6, math.cos(a) * 0.9 }, if i % 2 == 0 then "#358F45" else "#4CBB5E", { r = { 20, math.deg(a), 0 } })
		end
		eyes(3.75, -1.0, 0.38, 0.55)
	end,
	trash = function(add, up, disc, eyes)
		up(3.2, 2.5, 1.7, "#7C8894", { m = "Metal" })
		for _, y in { 0.25, 1.2, 2.2, 3.15 } do
			up(0.2, 2.72, y, "#5F6A75", { m = "Metal" })
		end
		up(0.28, 3, 3.45, "#96A2AE", { m = "Metal" })
		up(0.22, 2.2, 3.68, "#96A2AE", { m = "Metal" })
		add("Block", { 1, 0.18, 0.25 }, { 0, 4.05, 0 }, "#5F6A75", { m = "Metal" })
		for _, x in { -0.4, 0.4 } do
			add("Block", { 0.18, 0.35, 0.25 }, { x, 3.9, 0 }, "#5F6A75", { m = "Metal" })
			add("Block", { 0.25, 0.8, 0.8 }, { x * 3.4, 2.7, 0 }, "#5F6A75", { m = "Metal" })
		end
		-- lunch leftovers
		add("Ellipsoid", { 0.5, 0.16, 1.3 }, { 0.7, 3.42, -1.35 }, "#FFD92E", { r = { 35, -15, 0 } })
		eyes(2.65, -1.22, 0.45, 0.62)
	end,
	hydrant = function(add, up, disc, eyes)
		up(0.35, 2.2, 0.18, "#B3202A")
		up(2.4, 1.5, 1.5, "#E8323C")
		up(0.3, 1.9, 2.7, "#B3202A")
		add("Ball", { 1.55, 1.55, 1.55 }, { 0, 2.95, 0 }, "#E8323C")
		up(0.4, 0.5, 3.85, GOLD)
		for _, x in { -1, 1 } do
			add("Cylinder", { 0.6, 0.85, 0.85 }, { x * 0.95, 1.75, 0 }, "#E8323C")
			add("Cylinder", { 0.25, 1, 1 }, { x * 1.3, 1.75, 0 }, GOLD)
		end
		disc(1.05, 0.4, 0, 1.45, -0.8, "#E8323C")
		disc(1.2, 0.2, 0, 1.45, -1.05, GOLD)
		disc(0.4, 0.2, 0, 1.45, -1.2, "#B3202A")
		eyes(2.42, -0.74, 0.32, 0.5)
	end,
	toilet = function(add, up, disc, eyes)
		add("Block", { 1.3, 1.3, 1.9 }, { 0, 0.65, 0.15 }, "#F2F4F7")
		add("Ellipsoid", { 2.4, 1.6, 2.9 }, { 0, 1.35, -0.35 }, WHITE)
		add("Ellipsoid", { 2.5, 0.35, 3 }, { 0, 1.95, -0.35 }, "#DDE3EA")
		add("Ellipsoid", { 1.6, 0.3, 2 }, { 0, 2.02, -0.4 }, "#6FC8F0")
		add("Ellipsoid", { 2.4, 2.9, 0.3 }, { 0, 3.2, 0.72 }, "#F2F4F7", { r = { 8, 0, 0 } })
		add("Block", { 2.7, 2.1, 1 }, { 0, 2.85, 1.5 }, WHITE)
		add("Block", { 2.9, 0.25, 1.2 }, { 0, 4, 1.5 }, "#DDE3EA")
		add("Block", { 0.7, 0.14, 0.14 }, { -0.8, 3.5, 0.95 }, "#AEB7C2", { m = "Metal" })
		eyes(1.42, -1.72, 0.42, 0.55)
	end,
	vending = function(add, up, disc, eyes)
		add("Block", { 3.4, 5.8, 2.4 }, { 0, 2.9, 0 }, "#E8323C")
		add("Block", { 3.5, 0.3, 2.5 }, { 0, 0.15, 0 }, "#2B2D34")
		add("Block", { 3.2, 0.8, 0.1 }, { 0, 5.25, -1.22 }, "#FFE9A8", { m = "Neon" })
		add("Block", { 2.1, 3.2, 0.1 }, { -0.5, 3.1, -1.2 }, "#22303F")
		local colors = { "#38C6FF", "#FFD93B", "#8CE04B", "#FF4FA3", "#FF8A1F" }
		for row = 0, 3 do
			add("Block", { 2.1, 0.07, 0.16 }, { -0.5, 1.75 + row * 0.78, -1.26 }, "#8A95A3")
			for i = 0, 3 do
				up(0.5, 0.32, 2.04 + row * 0.78, colors[(row * 2 + i) % #colors + 1], { x = -1.25 + i * 0.5, z = -1.24 })
			end
		end
		add("Block", { 0.6, 0.9, 0.1 }, { 1.15, 3.6, -1.22 }, "#2B2D34")
		add("Block", { 0.4, 0.25, 0.1 }, { 1.15, 3.85, -1.26 }, "#8CE04B", { m = "Neon" })
		add("Block", { 0.12, 0.45, 0.1 }, { 1.15, 2.8, -1.22 }, INK)
		add("Block", { 2.1, 0.7, 0.1 }, { -0.5, 0.95, -1.22 }, INK)
		eyes(3.9, -1.42, 0.55, 0.85)
	end,
	crate = function(add, up, disc, eyes)
		add("Block", { 3.4, 2.5, 3 }, { 0, 1.25, 0 }, "#7C3FE0")
		add("Block", { 3.6, 0.8, 3.2 }, { 0, 2.85, 0 }, "#9A5CFF")
		for _, x in { -1.55, 1.55 } do
			for _, z in { -1.35, 1.35 } do
				add("Block", { 0.5, 2.6, 0.5 }, { x, 1.3, z }, GOLD, { m = "Metal" })
			end
			add("Block", { 0.35, 0.9, 3.3 }, { x * 0.65, 2.86, 0 }, GOLD, { m = "Metal" })
		end
		add("Block", { 3.5, 0.2, 3.1 }, { 0, 2.42, 0 }, "#FFE9A8", { m = "Neon" })
		add("Block", { 0.9, 1, 0.25 }, { 0, 2.3, -1.6 }, GOLD, { m = "Metal" })
		add("Block", { 0.2, 0.4, 0.1 }, { 0, 2.2, -1.75 }, INK)
		eyes(1.3, -1.5, 0.55, 0.7)
	end,
	gnome = function(add, up, disc, eyes)
		up(0.4, 2.2, 0.2, "#D99A1C", { m = "Metal" })
		add("Ellipsoid", { 2.2, 2.4, 1.9 }, { 0, 1.5, 0 }, GOLD, { m = "Metal" })
		up(0.25, 2.12, 1.35, "#B97A10", { m = "Metal" })
		add("Ball", { 1.5, 1.5, 1.5 }, { 0, 2.95, 0 }, "#FFD769", { m = "Metal" })
		add("Ellipsoid", { 1.3, 1.6, 0.7 }, { 0, 2.3, -0.65 }, "#FFF1C4")
		add("Ball", { 0.42, 0.42, 0.42 }, { 0, 2.95, -0.85 }, "#FFC02E", { m = "Metal" })
		for i = 0, 5 do
			up(0.42, 1.85 - i * 0.29, 3.5 + i * 0.36, if i % 2 == 0 then "#D99A1C" else GOLD, { m = "Metal" })
		end
		for _, x in { -1, 1 } do
			add("Ellipsoid", { 0.65, 1.5, 0.7 }, { x * 1.1, 1.65, -0.2 }, "#D99A1C", { m = "Metal", r = { -25, 0, x * 15 } })
		end
		eyes(3.2, -0.72, 0.3, 0.4)
	end,
} :: { [string]: any }

function DisguiseModels.Spec(id: string): any?
	local build = BUILD[id]
	if not build then
		return nil
	end
	local spec, add, up, disc, eyes = builder("disguise_" .. id)
	build(add, up, disc, eyes)
	return spec
end

return DisguiseModels
