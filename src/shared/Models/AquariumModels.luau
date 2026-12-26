-- AquariumModels: part specs (ModelSpec) of the aquarium in a base and of its inhabitants. Rules: Shared/Aquarium.
--   Tank() = stand, water and decorations; origin = floor in the middle of the tank, front = -Z. No collisions here.
--   Fish(id, radius, giant) = a creature of CloudCatchModels scaled to that radius around its middle; giants get a crown.
local Plan = require(script.Parent.Parent.Aquarium)
local Catches = require(script.Parent.CloudCatchModels)

local Models = {}

local SMALLEST = 0.13 -- studs; smaller details are left out, nobody sees them in a tank
local GOLD = "#FFC83C"

function Models.Tank(): any
	local S, W, y0 = Plan.Size, Plan.Water, Plan.Stand
	local top = y0 + W.Y
	local parts = {}
	local function add(s: string, size: { number }, p: { number }, c: string, r: { number }?, m: string?, t: number?, n: string?)
		table.insert(parts, { s = s, size = size, p = p, c = c, r = r, m = m, t = t, n = n })
	end
	add("Block", { S.X, y0 - 0.2, S.Z }, { 0, (y0 - 0.2) / 2, 0 }, "#1B1730", nil, nil, nil, "Stand")
	add("Block", { S.X + 0.2, 0.2, S.Z + 0.2 }, { 0, y0 - 0.1, 0 }, "#00DCFF", nil, "Neon")
	add("Block", { W.X, 0.5, W.Z }, { 0, y0 - 0.15, 0 }, "#F2D59A", nil, "Sand")
	add("Block", { W.X, W.Y, 0.2 }, { 0, y0 + W.Y / 2, W.Z / 2 + 0.1 }, "#1E63B8") -- back wall, so the fish stand out
	add("Block", { W.X + 0.1, W.Y, W.Z }, { 0, y0 + W.Y / 2, 0 }, "#8FE6FF", nil, nil, 0.82, "Water") -- not Glass: that hides see-through fish
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			add("Block", { 0.3, W.Y, 0.3 }, { x * (S.X / 2 - 0.15), y0 + W.Y / 2, z * (S.Z / 2 - 0.15) }, "#1B1730")
		end
	end
	add("Block", { S.X, 0.5, S.Z }, { 0, top + 0.35, 0 }, "#1B1730")
	add("Block", { S.X - 0.4, 0.14, S.Z - 0.4 }, { 0, top + 0.06, 0 }, "#D8FBFF", nil, "Neon")
	add("Block", { 13, 2.7, 0.4 }, { 0, top + 2.1, -S.Z / 2 + 0.6 }, "#120F22", nil, nil, nil, "Sign")
	add("Block", { 13.3, 0.18, 0.5 }, { 0, top + 0.68, -S.Z / 2 + 0.6 }, "#FF4FA8", nil, "Neon")

	-- the castle of the shy ones
	local cx, cz = Plan.CastleX, 0.1
	add("Block", { 3, 1.9, 1 }, { cx, y0 + 0.9, cz }, "#B9A7FF")
	add("Cylinder", { 3, 1.2, 1.2 }, { cx - 1.5, y0 + 1.4, cz }, "#CBBDFF", { 0, 0, 90 })
	add("Cylinder", { 3.7, 1.2, 1.2 }, { cx + 1.5, y0 + 1.75, cz }, "#CBBDFF", { 0, 0, 90 })
	add("Ellipsoid", { 1.5, 1.7, 1.5 }, { cx - 1.5, y0 + 3.1, cz }, "#FF6FB0")
	add("Ellipsoid", { 1.5, 1.7, 1.5 }, { cx + 1.5, y0 + 3.8, cz }, "#FF6FB0")
	add("Ellipsoid", { 1, 1.9, 0.3 }, { cx, y0 + 0.4, cz - 0.42 }, "#2B2148")
	-- weeds and stones
	for i, p in { { -7, 1.3, 3.6 }, { -6.4, 1.5, 2.6 }, { -1.2, 1.5, 3 }, { -0.7, 1.3, 2 }, { 7.6, 1.2, 4.4 } } do
		add("Ellipsoid", { 0.5, p[3], 0.3 }, { p[1], y0 + p[3] / 2 - 0.1, p[2] }, if i % 2 == 0 then "#7BE05A" else "#2FB86A", { 0, i * 40, if i % 2 == 0 then -9 else 8 })
	end
	add("Ellipsoid", { 1.7, 1, 1.2 }, { -4, y0 + 0.2, 1.3 }, "#7F86A8")
	add("Ellipsoid", { 1, 0.7, 0.9 }, { -2.9, y0 + 0.15, 1.1 }, "#9AA2C4")
	return { id = "Aquarium", title = "Aquarium", parts = parts }
end

local function bounds(parts: { any }): (Vector3, Vector3)
	local low, high = Vector3.one * math.huge, -Vector3.one * math.huge
	for _, p in parts do
		local at = Vector3.new(p.p[1], p.p[2], p.p[3])
		local half = Vector3.new(p.size[1], p.size[2], p.size[3]) * 0.45
		low, high = low:Min(at - half), high:Max(at + half)
	end
	return low, high
end

-- where a crown fits: on top of the highest part that is wide enough
local function crownSpot(parts: { any }): (number, number, number)
	local x, y, z = 0, -math.huge, 0
	for _, p in parts do
		local onSide = p.r ~= nil and math.abs(p.r[3]) > 45 -- standing cylinders are turned by 90 degrees
		local high, wide = p.size[if onSide then 1 else 2], p.size[if onSide then 2 else 1]
		local top = p.p[2] + high / 2
		if wide >= 0.8 and p.size[3] >= 0.8 and top > y then
			x, y, z = p.p[1], top, p.p[3]
		end
	end
	return x, y, z
end

function Models.Fish(id: string, radius: number, giant: boolean?): any
	local parts = table.clone(Catches.Spec(id).parts)
	if giant then
		local x, y, z = crownSpot(parts)
		table.insert(parts, { s = "Cylinder", size = { 0.4, 1.3, 1.3 }, p = { x, y + 0.08, z }, r = { 0, 0, 90 }, c = GOLD, m = "Neon" })
		for i = 0, 4 do
			local a = i / 5 * math.pi * 2
			table.insert(parts, { s = "Ellipsoid", size = { 0.32, 0.8, 0.32 }, p = { x + math.cos(a) * 0.52, y + 0.45, z + math.sin(a) * 0.52 }, c = GOLD })
		end
	end
	local low, high = bounds(parts)
	local mid, k = (low + high) / 2, radius * 2 / (high - low).Magnitude
	local out = {}
	for _, p in parts do
		if math.max(p.size[1], p.size[2], p.size[3]) * k >= SMALLEST then
			local q = table.clone(p)
			q.size = { p.size[1] * k, p.size[2] * k, p.size[3] * k }
			q.p = { (p.p[1] - mid.X) * k, (p.p[2] - mid.Y) * k, (p.p[3] - mid.Z) * k }
			table.insert(out, q)
		end
	end
	return { id = id, title = id, parts = out }
end

return Models
