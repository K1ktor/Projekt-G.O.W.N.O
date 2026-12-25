-- CloudCatchModels: the 3D models of everything you can pull out of the clouds (Shared/CloudFishing), built from parts.
-- Build(id) -> Model with a Root in the middle of the body, front = -Z, about 3-5 studs long. Only for show:
-- anchored, no collision, no shadow. Creatures are made from one of a few bodies + extras, junk is hand-made.
-- Pictures without Studio: see "Cloud fishing" in ARCHITECTURE.md.
local ModelSpec = require(script.Parent.ModelSpec)

local Models = {}

local WHITE, INK, GOLD, PINK, RED = "#FFFFFF", "#1C1A2A", "#FFC83C", "#FF6FB0", "#F0465A"

type Kit = { Parts: { any }, Top: number, Side: number, Nose: number, Tail: number, Eye: { number } }

local function add(k: Kit, s: string, size: { number }, p: { number }, c: string, r: { number }?, m: string?, t: number?)
	table.insert(k.Parts, { s = s, size = size, p = p, c = c, r = r, m = m, t = t })
end
local function both(k: Kit, s: string, size: { number }, p: { number }, c: string, r: { number }?, m: string?, t: number?)
	add(k, s, size, p, c, r, m, t)
	add(k, s, size, { -p[1], p[2], p[3] }, c, r and { r[1], -r[2], -r[3] }, m, t)
end

-- white ball, dark pupil, small light; `sad` puts a lid over it
local function eyes(k: Kit, x: number, y: number, z: number, d: number)
	k.Eye = { x, y, z, d }
	both(k, "Ball", { d, d, d }, { x, y, z }, WHITE)
	both(k, "Ball", { d * 0.62, d * 0.62, d * 0.62 }, { x + d * 0.24, y, z - d * 0.2 }, INK)
	both(k, "Ball", { d * 0.22, d * 0.22, d * 0.22 }, { x + d * 0.42, y + d * 0.2, z - d * 0.38 }, WHITE, nil, "Neon")
end

----------------------------------------------------------------------
-- Bodies: (kit, main colour, second colour, light belly)
----------------------------------------------------------------------
local Bodies = {} :: { [string]: (Kit, string, string, string) -> () }

function Bodies.fish(k, a, b, c)
	add(k, "Ellipsoid", { 1.5, 2, 3.2 }, { 0, 0, 0 }, a)
	add(k, "Ellipsoid", { 1.3, 1.3, 2.6 }, { 0, -0.42, -0.1 }, c)
	add(k, "Ellipsoid", { 0.35, 1.5, 1 }, { 0, 0.55, 2 }, b, { -40, 0, 0 })
	add(k, "Ellipsoid", { 0.35, 1.5, 1 }, { 0, -0.55, 2 }, b, { 40, 0, 0 })
	add(k, "Ellipsoid", { 0.3, 1.1, 1.6 }, { 0, 1, 0.2 }, b, { -20, 0, 0 })
	both(k, "Ellipsoid", { 1.1, 0.2, 0.7 }, { 1, -0.35, 0 }, b, { 0, -25, -25 })
	add(k, "Ellipsoid", { 0.6, 0.26, 0.3 }, { 0, -0.3, -1.52 }, b)
	eyes(k, 0.52, 0.32, -1, 0.62)
	k.Top, k.Side, k.Nose, k.Tail = 1, 0.75, -1.6, 2.4
end

function Bodies.slim(k, a, b, c)
	add(k, "Ellipsoid", { 0.95, 1.15, 4.4 }, { 0, 0, 0 }, a)
	add(k, "Ellipsoid", { 0.8, 0.7, 3.6 }, { 0, -0.28, -0.1 }, c)
	add(k, "Ellipsoid", { 0.6, 0.5, 1.6 }, { 0, -0.02, -2.1 }, a)
	add(k, "Ellipsoid", { 0.25, 1.2, 0.8 }, { 0, 0.45, 2.5 }, b, { -40, 0, 0 })
	add(k, "Ellipsoid", { 0.25, 1.2, 0.8 }, { 0, -0.45, 2.5 }, b, { 40, 0, 0 })
	add(k, "Ellipsoid", { 0.22, 0.9, 1 }, { 0, 0.6, 1 }, b, { -25, 0, 0 })
	both(k, "Ellipsoid", { 0.9, 0.16, 0.55 }, { 0.7, -0.25, -0.4 }, b, { 0, -25, -25 })
	eyes(k, 0.36, 0.24, -1.45, 0.5)
	k.Top, k.Side, k.Nose, k.Tail = 0.6, 0.48, -2.9, 2.8
end

function Bodies.puff(k, a, b, c)
	add(k, "Ball", { 2.7, 2.7, 2.7 }, { 0, 0, 0 }, a)
	add(k, "Ellipsoid", { 2.3, 1.7, 2.3 }, { 0, -0.55, -0.05 }, c)
	add(k, "Ellipsoid", { 0.3, 1.1, 0.8 }, { 0, 0.1, 1.55 }, b)
	both(k, "Ellipsoid", { 0.9, 0.7, 0.3 }, { 1.5, 0, 0.1 }, b, { 0, 25, 20 })
	add(k, "Ellipsoid", { 0.62, 0.36, 0.3 }, { 0, -0.18, -1.32 }, b)
	eyes(k, 0.62, 0.42, -1.02, 0.7)
	k.Top, k.Side, k.Nose, k.Tail = 1.35, 1.3, -1.45, 1.9
end

function Bodies.box(k, a, b, c)
	add(k, "Block", { 2, 2, 2 }, { 0, 0, 0 }, a)
	add(k, "Block", { 1.6, 1.6, 2.06 }, { 0, 0, 0 }, c)
	add(k, "Ellipsoid", { 0.3, 1.3, 0.8 }, { 0, 0.35, 1.45 }, b, { -35, 0, 0 })
	add(k, "Ellipsoid", { 0.3, 1.3, 0.8 }, { 0, -0.35, 1.45 }, b, { 35, 0, 0 })
	both(k, "Ellipsoid", { 0.9, 0.2, 0.7 }, { 1.25, -0.2, 0 }, b, { 0, -20, -25 })
	add(k, "Ellipsoid", { 0.6, 0.26, 0.24 }, { 0, -0.3, -1.05 }, b)
	eyes(k, 0.5, 0.32, -0.92, 0.62)
	k.Top, k.Side, k.Nose, k.Tail = 1, 1, -1.1, 2
end

function Bodies.ray(k, a, b, c)
	add(k, "Ellipsoid", { 1.7, 0.95, 2.7 }, { 0, 0, 0 }, a)
	both(k, "Ellipsoid", { 2.9, 0.34, 1.7 }, { 1.5, 0.12, 0.1 }, a, { 0, -14, 12 })
	both(k, "Ellipsoid", { 1.3, 0.3, 0.9 }, { 2.55, 0.36, 0.42 }, b, { 0, -28, 14 })
	add(k, "Ellipsoid", { 1.5, 0.5, 2.4 }, { 0, -0.3, -0.05 }, c)
	add(k, "Ellipsoid", { 0.24, 0.24, 2.6 }, { 0, 0.1, 2.3 }, b)
	add(k, "Ellipsoid", { 0.5, 0.5, 0.7 }, { 0, 0.1, 3.5 }, b)
	both(k, "Ellipsoid", { 0.28, 0.28, 0.8 }, { 0.5, 0, -1.4 }, b, { 0, 12, 0 })
	eyes(k, 0.52, 0.42, -0.85, 0.56)
	k.Top, k.Side, k.Nose, k.Tail = 0.5, 0.85, -1.35, 3.5
end

function Bodies.eel(k, a, b, c)
	local last = { 0, 0, -1.7 }
	for i = 0, 7 do -- a wave of balls that get smaller
		local d = 1.15 - i * 0.09
		last = { math.sin(i * 0.95) * 0.75, -0.1 + math.cos(i * 0.8) * 0.12, -1.7 + i * 0.68 }
		add(k, "Ball", { d, d, d }, last, if i % 2 == 0 then a else c)
	end
	add(k, "Ellipsoid", { 0.2, 0.9, 0.9 }, { last[1], last[2], last[3] + 0.5 }, b)
	add(k, "Ellipsoid", { 1.05, 0.8, 1 }, { 0, -0.05, -2.05 }, a)
	add(k, "Ellipsoid", { 0.5, 0.2, 0.24 }, { 0, -0.2, -2.5 }, b)
	add(k, "Ellipsoid", { 0.2, 0.8, 1 }, { 0.1, 0.65, -1.2 }, b, { -20, 0, 0 })
	eyes(k, 0.38, 0.3, -2.1, 0.5)
	k.Top, k.Side, k.Nose, k.Tail = 0.55, 0.55, -2.5, 3.6
end

function Bodies.jelly(k, a, b, c)
	add(k, "Ellipsoid", { 2.9, 2.1, 2.9 }, { 0, 0.5, 0 }, a, nil, nil, 0.15)
	add(k, "Ellipsoid", { 3.1, 0.6, 3.1 }, { 0, -0.05, 0 }, b)
	add(k, "Ellipsoid", { 1.6, 1.1, 1.6 }, { 0, 0.35, 0 }, c, nil, "Neon", 0.2)
	for i = 0, 5 do
		local ang = i / 6 * math.pi * 2
		local x, z = math.cos(ang) * 0.9, math.sin(ang) * 0.9
		add(k, "Ellipsoid", { 0.32, 1.7, 0.32 }, { x, -0.95, z }, if i % 2 == 0 then a else b, { i * 7 - 18, 0, 10 - i * 5 })
		add(k, "Ball", { 0.36, 0.36, 0.36 }, { x * 1.15, -1.8, z * 1.15 }, c)
	end
	add(k, "Ellipsoid", { 0.5, 0.24, 0.2 }, { 0, 0.12, -1.52 }, INK)
	eyes(k, 0.55, 0.55, -1.22, 0.62)
	k.Top, k.Side, k.Nose, k.Tail = 1.5, 1.3, -1.5, 1.5
end

function Bodies.whale(k, a, b, c)
	add(k, "Ellipsoid", { 2.9, 2.6, 4 }, { 0, 0, 0 }, a)
	add(k, "Ellipsoid", { 2.6, 1.6, 3.5 }, { 0, -0.6, -0.15 }, c)
	add(k, "Ellipsoid", { 1, 0.9, 1.8 }, { 0, 0.35, 2.1 }, a, { 20, 0, 0 })
	both(k, "Ellipsoid", { 1.4, 0.3, 0.9 }, { 0.65, 0.85, 3 }, b, { 0, -30, 10 })
	both(k, "Ellipsoid", { 1.4, 0.26, 0.9 }, { 1.6, -0.7, -0.3 }, b, { 0, -25, -25 })
	add(k, "Ellipsoid", { 1.3, 0.16, 0.3 }, { 0, -0.2, -1.93 }, INK)
	eyes(k, 1.12, 0.25, -1.2, 0.55)
	k.Top, k.Side, k.Nose, k.Tail = 1.3, 1.4, -2, 3.2
end

function Bodies.newt(k, a, b, c)
	add(k, "Ellipsoid", { 1.3, 1.2, 2.6 }, { 0, 0, 0.3 }, a)
	add(k, "Ellipsoid", { 1.1, 0.7, 2.2 }, { 0, -0.32, 0.3 }, c)
	add(k, "Ellipsoid", { 1.8, 1.35, 1.5 }, { 0, 0.22, -1.2 }, a)
	add(k, "Ellipsoid", { 0.4, 0.8, 2.2 }, { 0, 0.1, 2.2 }, a)
	add(k, "Ellipsoid", { 0.14, 1.1, 1.9 }, { 0, 0.2, 2.2 }, b)
	both(k, "Ellipsoid", { 0.4, 0.9, 0.4 }, { 0.65, -0.65, -0.4 }, a, { 0, 0, 20 })
	both(k, "Ellipsoid", { 0.4, 0.9, 0.4 }, { 0.6, -0.65, 1 }, a, { 0, 0, 20 })
	for i = -1, 1 do -- gills
		both(k, "Ellipsoid", { 0.9, 0.22, 0.24 }, { 1.1, 0.4 + i * 0.35, -0.95 }, b, { 0, 0, i * 28 })
	end
	add(k, "Ellipsoid", { 0.7, 0.14, 0.2 }, { 0, -0.02, -1.92 }, INK)
	eyes(k, 0.6, 0.42, -1.62, 0.46)
	k.Top, k.Side, k.Nose, k.Tail = 0.85, 0.9, -1.95, 3.2
end

----------------------------------------------------------------------
-- Extras: (kit, colour)
----------------------------------------------------------------------
local Extras = {} :: { [string]: (Kit, string) -> () }

function Extras.halo(k, c)
	for i = 0, 9 do
		local a = i / 10 * math.pi * 2
		add(k, "Ellipsoid", { 0.2, 0.2, 0.52 }, { math.cos(a) * 0.7, k.Top + 0.65, k.Eye[3] * 0.6 + math.sin(a) * 0.7 }, c, { 0, -math.deg(a), 0 }, "Neon")
	end
end
function Extras.antenna(k, c)
	both(k, "Cylinder", { 1.2, 0.12, 0.12 }, { 0.42, k.Top + 0.4, k.Eye[3] * 0.6 }, INK, { 0, 0, 70 })
	both(k, "Ball", { 0.36, 0.36, 0.36 }, { 0.62, k.Top + 1, k.Eye[3] * 0.6 }, c, nil, "Neon")
end
function Extras.spikes(k, c)
	for i = 0, 11 do
		local a, h = i * 2.4, 0.75 - i / 11 * 1.15
		local r = math.sqrt(math.max(0, 1 - h * h))
		local x, y, z = math.cos(a) * r, h, math.sin(a) * r
		if z > -0.75 then
			add(k, "Ellipsoid", { 0.2, 0.95, 0.2 }, { x * k.Side * 1.08, y * k.Top * 1.08, z * (-k.Nose) * 1.02 }, c, { math.deg(math.atan2(z, math.max(0.2, math.abs(y)))) * (if y < 0 then -1 else 1), 0, -math.deg(math.atan2(x, math.max(0.2, math.abs(y)))) * (if y < 0 then -1 else 1) })
		end
	end
end
function Extras.horns(k, c)
	both(k, "Ellipsoid", { 0.34, 1.2, 0.34 }, { 0.5, k.Top + 0.25, k.Eye[3] * 0.75 }, c, { 20, 0, -25 })
	both(k, "Ellipsoid", { 0.22, 0.6, 0.22 }, { 0.78, k.Top + 0.8, k.Eye[3] * 0.75 - 0.1 }, c, { 10, 0, 10 })
end
function Extras.nosehorn(k, c)
	add(k, "Ellipsoid", { 0.34, 0.9, 0.34 }, { 0, 0.2, k.Nose + 0.05 }, c, { -50, 0, 0 })
end
function Extras.frill(k, c)
	for i = 0, 6 do
		local a = math.rad(-20 + i * 220 / 6)
		add(k, "Ellipsoid", { 0.75, 0.75, 0.24 }, { math.cos(a) * 1.15, 0.15 + math.sin(a) * 1.25, k.Eye[3] + 0.45 }, c)
	end
end
function Extras.shades(k, c)
	local x, y, z, d = k.Eye[1], k.Eye[2], k.Eye[3], k.Eye[4]
	both(k, "Block", { d * 1.45, d * 0.95, 0.16 }, { x + d * 0.12, y, z - d * 0.62 }, c, { 0, -12, 0 })
	add(k, "Block", { x * 2, 0.13, 0.14 }, { 0, y + d * 0.3, z - d * 0.68 }, c)
	both(k, "Block", { d * 0.4, 0.1, 0.04 }, { x + d * 0.3, y + d * 0.2, z - d * 0.76 }, WHITE, { 0, -12, 20 })
end
function Extras.monocle(k, c)
	local x, y, z, d = k.Eye[1], k.Eye[2], k.Eye[3], k.Eye[4]
	for i = 0, 9 do
		local a = i / 10 * math.pi * 2
		add(k, "Ball", { 0.19, 0.19, 0.19 }, { x + d * 0.25 + math.cos(a) * d * 0.72, y + math.sin(a) * d * 0.72, z - d * 0.48 }, c)
	end
	for i = 1, 5 do
		add(k, "Ball", { 0.1, 0.1, 0.1 }, { x + d * 0.85 + i * 0.03, y - d * 0.6 - i * 0.17, z - d * 0.3 }, c)
	end
end
function Extras.tophat(k, c)
	add(k, "Cylinder", { 0.14, 1.7, 1.7 }, { 0, k.Top + 0.06, k.Eye[3] * 0.45 }, INK, { 0, 0, 90 })
	add(k, "Cylinder", { 1, 1.05, 1.05 }, { 0, k.Top + 0.6, k.Eye[3] * 0.45 }, INK, { 0, 0, 90 })
	add(k, "Cylinder", { 0.24, 1.1, 1.1 }, { 0, k.Top + 0.28, k.Eye[3] * 0.45 }, c, { 0, 0, 90 })
end
function Extras.crown(k, c)
	add(k, "Cylinder", { 0.4, 1.2, 1.2 }, { 0, k.Top + 0.15, k.Eye[3] * 0.45 }, c, { 0, 0, 90 })
	for i = 0, 5 do
		local a = i / 6 * math.pi * 2
		add(k, "Ellipsoid", { 0.24, 0.6, 0.24 }, { math.cos(a) * 0.5, k.Top + 0.5, k.Eye[3] * 0.45 + math.sin(a) * 0.5 }, c)
		add(k, "Ball", { 0.2, 0.2, 0.2 }, { math.cos(a) * 0.5, k.Top + 0.84, k.Eye[3] * 0.45 + math.sin(a) * 0.5 }, if i % 2 == 0 then RED else "#4FC3FF")
	end
end
function Extras.beanie(k, c)
	add(k, "Ellipsoid", { 1.35, 1.1, 1.35 }, { 0, k.Top + 0.02, k.Eye[3] * 0.4 }, c)
	add(k, "Cylinder", { 0.32, 1.45, 1.45 }, { 0, k.Top - 0.12, k.Eye[3] * 0.4 }, WHITE, { 0, 0, 90 })
	add(k, "Ball", { 0.5, 0.5, 0.5 }, { 0, k.Top + 0.68, k.Eye[3] * 0.4 }, WHITE)
end
function Extras.bowtie(k, c)
	both(k, "Ellipsoid", { 0.62, 0.55, 0.24 }, { 0.36, -0.86, k.Nose * 0.8 }, c, { 0, 0, 15 })
	add(k, "Ball", { 0.3, 0.3, 0.3 }, { 0, -0.86, k.Nose * 0.8 - 0.08 }, WHITE)
end
function Extras.fangs(k, _c)
	both(k, "Ellipsoid", { 0.17, 0.5, 0.17 }, { 0.2, -0.56, k.Nose + 0.12 }, WHITE)
end
function Extras.teeth(k, _c)
	for i = -2, 2 do
		add(k, "Ellipsoid", { 0.17, 0.4, 0.15 }, { i * 0.2, -0.45, k.Nose + 0.12 + math.abs(i) * 0.08 }, WHITE)
	end
end
function Extras.moustache(k, c)
	both(k, "Ellipsoid", { 0.95, 0.24, 0.22 }, { 0.46, -0.22, k.Nose + 0.02 }, c, { 0, -10, -14 })
	both(k, "Ellipsoid", { 0.4, 0.2, 0.2 }, { 0.95, -0.2, k.Nose + 0.14 }, c, { 0, -10, 35 })
end
function Extras.whiskers(k, c)
	for i = 0, 1 do
		both(k, "Ellipsoid", { 1.7, 0.13, 0.13 }, { 0.95, -0.35 - i * 0.22, k.Nose + 0.3 }, c, { 0, 20, -14 - i * 16 })
	end
end
function Extras.stripes(k, c)
	for i = 0, 2 do
		local z = -0.25 + i * 0.6
		local s = math.sqrt(math.max(0.1, 1 - (z / (k.Nose * 1.25)) ^ 2))
		add(k, "Ellipsoid", { k.Side * 2 * s + 0.08, k.Top * 1.96 * s + 0.08, 0.26 }, { 0, 0.02, z }, c)
	end
end
function Extras.dots(k, c)
	for i, p in { { 0.8, 0.45, 0.1, 0.5 }, { 0.75, -0.1, 0.75, 0.38 }, { 0.5, 0.8, 0.5, 0.42 }, { 0.92, 0.05, -0.2, 0.32 } } do
		local d = p[4]
		both(k, "Ball", { d, d, d }, { p[1] * k.Side * 0.92, p[2] * k.Top * 0.92, p[3] }, c, nil, if i > 9 then "Neon" else nil)
	end
end
function Extras.glow(k, c)
	both(k, "Ellipsoid", { 0.16, 0.24, 2 }, { k.Side * 0.98, 0.05, 0.1 }, c, nil, "Neon")
	add(k, "Ellipsoid", { 0.3, 0.2, 1.8 }, { 0, k.Top * 0.98, 0.1 }, c, nil, "Neon")
end
function Extras.lure(k, c)
	add(k, "Ellipsoid", { 0.13, 1.1, 0.13 }, { 0, k.Top + 0.4, k.Nose * 0.65 }, INK, { 25, 0, 0 })
	add(k, "Ellipsoid", { 0.13, 0.13, 0.9 }, { 0, k.Top + 0.85, k.Nose * 0.65 - 0.6 }, INK, { -12, 0, 0 })
	add(k, "Ball", { 0.55, 0.55, 0.55 }, { 0, k.Top + 0.7, k.Nose * 0.65 - 1.1 }, c, nil, "Neon")
end
function Extras.crystals(k, c)
	for i = 0, 3 do
		add(k, "Block", { 0.42, 1.1 - i * 0.14, 0.42 }, { (i % 2 - 0.5) * 0.35, k.Top * 0.95 + 0.2, -0.7 + i * 0.55 }, c, { -15 + i * 14, 45, (i % 2 - 0.5) * -34 }, nil, 0.1)
	end
end
function Extras.flames(k, c)
	for i = 0, 3 do
		add(k, "Ellipsoid", { 0.4, 1.3 - i * 0.18, 0.55 }, { 0, k.Top * 0.9 + 0.3, -0.7 + i * 0.6 }, if i % 2 == 0 then c else "#FFD84A", { 35, 0, 0 }, "Neon")
	end
	add(k, "Ellipsoid", { 0.4, 0.8, 1.3 }, { 0, 0, k.Tail }, c, nil, "Neon")
	add(k, "Ellipsoid", { 0.44, 0.4, 0.8 }, { 0, 0, k.Tail + 0.1 }, "#FFD84A", nil, "Neon")
end
function Extras.wings(k, c)
	for i = 0, 2 do
		both(k, "Ellipsoid", { 1.9 - i * 0.35, 0.2, 0.65 }, { k.Side + 0.62 - i * 0.1, 0.75 - i * 0.3, 0.15 + i * 0.4 }, c, { 0, -20, 38 - i * 16 })
	end
end
function Extras.leaves(k, c)
	for i = 0, 3 do
		add(k, "Ellipsoid", { 0.7, 0.14, 1.3 }, { (i % 2 - 0.5) * 0.8, k.Top * 0.95, -0.6 + i * 0.5 }, c, { 20, (i % 2 - 0.5) * 70, (i % 2 - 0.5) * -40 })
	end
	add(k, "Ball", { 0.4, 0.4, 0.4 }, { 0, k.Top + 0.15, -0.3 }, PINK)
end
function Extras.arms(k, c) -- far too small
	both(k, "Ellipsoid", { 0.24, 0.62, 0.24 }, { 0.6, -0.7, k.Nose * 0.62 }, c, { -40, 0, 14 })
	both(k, "Ball", { 0.24, 0.24, 0.24 }, { 0.68, -0.86, k.Nose * 0.62 - 0.26 }, WHITE)
end
function Extras.bones(k, c)
	for i = 0, 3 do
		add(k, "Ellipsoid", { 0.2, 1.6 - i * 0.28, 0.2 }, { 0, 0, -0.25 + i * 0.6 }, c)
	end
end
function Extras.holes(k, c)
	for _, p in { { 1, 0.3, 0.2, 0.55 }, { 0.92, -0.35, 0.6, 0.4 }, { 0.85, 0.35, 0.95, 0.35 }, { 0.98, -0.2, -0.3, 0.32 } } do
		both(k, "Cylinder", { 0.12, p[4], p[4] }, { k.Side * p[1] * 0.98, p[2], p[3] }, c)
	end
	add(k, "Cylinder", { 0.12, 0.5, 0.5 }, { 0, k.Top, 0.3 }, c, { 0, 0, 90 })
end
function Extras.puffs(k, c)
	for i, p in { { 0.6, 0.75, 0.3, 1.1 }, { -0.5, 0.85, -0.2, 1.2 }, { 0.1, 0.95, 0.75, 1 }, { 0.85, 0.35, 0.85, 0.9 }, { -0.85, 0.4, 0.75, 0.95 } } do
		add(k, "Ball", { p[4], p[4], p[4] }, { p[1] * k.Side, p[2] * k.Top, p[3] }, if i % 2 == 0 then WHITE else c)
	end
end
function Extras.spout(k, c)
	add(k, "Ellipsoid", { 0.3, 1, 0.3 }, { 0, k.Top + 0.4, -0.3 }, c)
	both(k, "Ball", { 0.75, 0.75, 0.75 }, { 0.4, k.Top + 1, -0.3 }, c)
	add(k, "Ball", { 0.85, 0.85, 0.85 }, { 0, k.Top + 1.25, -0.3 }, WHITE)
end
function Extras.brows(k, c)
	local x, y, z, d = k.Eye[1], k.Eye[2], k.Eye[3], k.Eye[4]
	both(k, "Block", { d * 1.4, d * 0.42, d * 0.7 }, { x, y + d * 0.42, z - d * 0.2 }, c, { 0, 0, 22 })
end
function Extras.drip(k, c)
	add(k, "Ellipsoid", { k.Side * 1.7, 0.6, 2.4 }, { 0, k.Top * 0.86, 0.1 }, c)
	for i = 0, 3 do
		both(k, "Ellipsoid", { 0.3, 0.8 + (i % 2) * 0.4, 0.4 }, { k.Side * 0.86, k.Top * 0.4, -0.75 + i * 0.55 }, c)
	end
end
function Extras.swirl(k, c)
	for i = 0, 8 do
		local a, r = i * 0.8, 0.12 + i * 0.085
		both(k, "Ball", { 0.24, 0.24, 0.24 }, { k.Side * 0.98, math.sin(a) * r, 0.15 + math.cos(a) * r }, c)
	end
end
function Extras.bills(k, c)
	for i = 0, 3 do
		both(k, "Block", { 0.1, 0.62, 1.1 }, { k.Side * (1 - math.abs(i - 1) * 0.1), 0.25 - (i % 2) * 0.5, -0.55 + i * 0.55 }, c, { i * 9 - 12, 0, 0 })
		both(k, "Cylinder", { 0.14, 0.34, 0.34 }, { k.Side * (1 - math.abs(i - 1) * 0.1), 0.25 - (i % 2) * 0.5, -0.55 + i * 0.55 }, "#E8FFE0")
	end
end
function Extras.ring(k, c)
	for i = 0, 13 do
		local a = i / 14 * math.pi * 2
		add(k, "Ellipsoid", { 0.42, 0.22, 0.95 }, { math.cos(a) * 2, 0, math.sin(a) * 2 }, c, { 0, -math.deg(a), 0 }, "Neon")
	end
end
function Extras.helmet(k, c)
	add(k, "Ball", { 2.5, 2.5, 2.5 }, { 0, 0.25, -1.2 }, c, nil, "Glass", 0.72)
	add(k, "Cylinder", { 0.3, 1.7, 1.7 }, { 0, 0, -0.1 }, WHITE, { 0, 90, 0 })
end
function Extras.cape(k, c)
	both(k, "Ellipsoid", { 0.24, 2.2, 1.9 }, { k.Side + 0.22, 0.05, 0.7 }, c, { 0, -14, -16 })
	both(k, "Ellipsoid", { 0.22, 1.1, 0.7 }, { 0.6, 0.55, -0.1 }, c, { 0, 0, -28 })
end
function Extras.suit(k, c)
	add(k, "Ellipsoid", { k.Side * 2.08, k.Top * 1.7, 2.2 }, { 0, -0.18, 0.5 }, c)
	add(k, "Ellipsoid", { 0.32, 0.9, 0.3 }, { 0, -0.7, k.Nose * 0.72 }, RED)
end

----------------------------------------------------------------------
-- Creatures: { body, main, second, belly, extras..., Scale, T = transparency }
----------------------------------------------------------------------
local Creatures = {
	fluffin = { "puff", "#F2F6FF", "#F3B36B", "#E09A54", { { "puffs", "#DDE9FF" } } },
	wifish = { "fish", "#38B6FF", "#1D6FE0", "#D8F3FF", { { "antenna", "#7CFF6B" } } },
	sidefish = { "fish", "#FF7EB6", "#FFD23F", "#FFE3F0", { { "shades", INK }, { "dots", "#FFD23F" } } },
	hashray = { "ray", "#7B5CFF", "#37D6FF", "#E2DBFF", { { "glow", "#37D6FF" } } },
	cumuluswhale = { "whale", "#8FC7FF", "#5A9BEF", "#FFFFFF", { { "puffs", "#E3EFFF" }, { "spout", "#E3EFFF" } } },

	cactuna = { "puff", "#4FAE57", "#2F8447", "#8FD48A", { { "spikes", "#F6F2C8" }, { "leaves", PINK } } },
	sandalfish = { "fish", "#E8C07A", "#B9804A", "#F7E4BC", { { "stripes", "#B9804A" } } },
	mirage = { "slim", "#8FF0E6", "#FFFFFF", "#D9FFFB", {}, T = 0.45 },
	duneeel = { "eel", "#FF8A3C", "#40E8FF", "#FFD23F", { { "antenna", "#40E8FF" } } },
	sunflounder = { "ray", "#FFC22E", "#FF8A1E", "#FFF1A8", { { "shades", INK }, { "flames", "#FF8A1E" } } },

	jackpuffer = { "puff", "#FF8B24", "#5A8F3C", "#FFA94D", { { "stripes", "#E06D10" }, { "leaves", "#5A8F3C" }, { "teeth", WHITE } } },
	boofish = { "fish", "#F4F1FF", "#CFC4FF", "#FFFFFF", {}, T = 0.25 },
	skelefin = { "slim", "#3A3550", "#EDE8DC", "#2A263C", { { "bones", "#EDE8DC" }, { "teeth", WHITE } } },
	phantomjelly = { "jelly", "#A56BFF", "#6A35D0", "#6BFFD5", {}, T = 0.3 },
	countcarp = { "fish", "#7D7A9C", "#3B2E58", "#C9C4E0", { { "cape", "#B3173A" }, { "fangs", WHITE }, { "brows", INK } } },

	leafloach = { "slim", "#69B84C", "#3E8A35", "#D6EFA6", { { "leaves", "#3E8A35" } } },
	noodlevine = { "eel", "#4FA047", "#8BD35A", "#74BE4E", { { "leaves", "#2F7A34" } } },
	bananacuda = { "slim", "#FFD93B", "#8A5A2B", "#FFF3B0", { { "teeth", WHITE }, { "brows", "#8A5A2B" } } },
	tricerasnapper = { "fish", "#5FB7A5", "#E8743B", "#D7F2E4", { { "frill", "#E8743B" }, { "horns", "#FFF4DA" }, { "nosehorn", "#FFF4DA" } } },
	rexfish = { "whale", "#6FBF3F", "#3F7F2B", "#E6F2B4", { { "teeth", WHITE }, { "arms", "#6FBF3F" }, { "brows", "#3F7F2B" }, { "stripes", "#4F9A31" } } },

	icecube = { "box", "#A8E6FF", "#5CC4F2", "#D9F6FF", {}, T = 0.12 },
	beaniefish = { "fish", "#6FA8DC", "#3F78B8", "#E3F0FF", { { "beanie", RED } } },
	snowpuffer = { "puff", "#FFFFFF", "#FF9A3C", "#EAF4FF", { { "dots", "#2B2B3A" }, { "tophat", RED } } },
	iciclepike = { "slim", "#7FD6FF", "#3C8FE0", "#E6FAFF", { { "crystals", "#C9F3FF" }, { "teeth", WHITE } } },
	aurorakoi = { "fish", "#3BE8B0", "#B45CFF", "#EAFBFF", { { "glow", "#7CFFD8" }, { "whiskers", "#B45CFF" }, { "crystals", "#D59CFF" } } },

	grumpfish = { "puff", "#8A9A4A", "#5E6B2E", "#C4CE8A", { { "brows", "#3E4820" }, { "dots", "#6E7C38" } } },
	mudsniffer = { "fish", "#8B6242", "#5C3D28", "#C79C74", { { "whiskers", "#3C281A" } } },
	bubblenewt = { "newt", "#7BC86C", "#FF8FC4", "#E9FFD0", { { "dots", "#4E9A45" } } },
	shroomjelly = { "jelly", "#E5484D", "#FFF3E0", "#FFE9C7", { { "dots", "#FFFFFF" } } },
	mudcousin = { "whale", "#6E6A4E", "#4A4632", "#C9BF8E", { { "whiskers", "#3A3626" }, { "brows", "#3A3626" }, { "moustache", "#3A3626" } } },

	gummyguppy = { "fish", "#FF4F6D", "#FFB02E", "#FF8FA3", {}, T = 0.18 },
	jellybean = { "puff", "#9B5CFF", "#5FE0C8", "#C39BFF", { { "swirl", "#FFFFFF" } } },
	lolliel = { "eel", "#FF5FA8", "#FFFFFF", "#FFFFFF", { { "swirl", "#FF5FA8" } } },
	cottonray = { "ray", "#FFA6D5", "#8FD8FF", "#FFE0F1", { { "puffs", "#FFC4E4" } } },
	chocowhale = { "whale", "#7A4A2B", "#4F2C17", "#F0D2A8", { { "drip", "#FF9ACB" }, { "dots", "#FFE066" } } },

	emberfry = { "fish", "#FF6A2A", "#FFC23A", "#FFD98A", { { "flames", "#FF7A1E" } } },
	toastfish = { "box", "#B9763A", "#8A5424", "#F2C987", { { "drip", "#FFE27A" } } },
	cindercarp = { "fish", "#4A3A42", "#FF5A1E", "#8A4A3A", { { "stripes", "#FF7A2A" }, { "whiskers", "#FF7A2A" } } },
	obsidianangler = { "puff", "#2A2536", "#FF5A2A", "#4A4058", { { "lure", "#FFB02E" }, { "teeth", WHITE }, { "crystals", "#5A4A78" } } },
	phoenixfin = { "fish", "#FF3D3D", "#FFB02E", "#FFE27A", { { "wings", "#FFB02E" }, { "flames", "#FF6A1E" } } },

	chilishrimp = { "eel", "#E8283A", "#3E9A3A", "#FF5A5A", { { "antenna", "#3E9A3A" } } },
	smoldersmelt = { "slim", "#C23A5A", "#5A1E3C", "#FFB0A0", { { "glow", "#FF7A4A" } } },
	hornedgrouper = { "fish", "#D8303F", "#6A1230", "#FFB38A", { { "horns", "#2A1420" }, { "brows", "#6A1230" } } },
	brimray = { "ray", "#6A1E4A", "#FF5A2A", "#FFB04A", { { "horns", "#FFE0A0" }, { "glow", "#FFB02E" } } },
	underboss = { "whale", "#B03A5A", "#5A1430", "#FFC0A8", { { "suit", "#23202F" }, { "tophat", "#F0465A" }, { "shades", INK }, { "horns", "#FFE0A0" } } },

	featherfin = { "fish", "#FFFFFF", "#FFD98A", "#F1F5FF", { { "wings", "#FFFFFF" } } },
	haloguppy = { "fish", "#FFE9A8", "#FFFFFF", "#FFFDF0", { { "halo", "#FFD23F" } } },
	royalpuff = { "puff", "#E8E2FF", "#8A5CFF", "#FFFFFF", { { "crown", GOLD }, { "puffs", "#D6CCFF" } } },
	thunderray = { "ray", "#4A5A9A", "#FFE23A", "#C4D0FF", { { "puffs", "#7A88B8" }, { "glow", "#FFE23A" } } },
	goldengold = { "fish", "#FFC21E", "#FF9A1E", "#FFE98A", { { "crown", "#FFE14A" }, { "wings", "#FFF0B0" }, { "glow", "#FFF6C0" } } },

	cheddarfish = { "box", "#FFC93A", "#F09A1E", "#FFD968", { { "holes", "#D98A12" } } },
	cratercod = { "fish", "#A9ADBE", "#747A92", "#DADDE8", { { "holes", "#7F859C" } } },
	astronewt = { "newt", "#FF9CC8", "#FF5A9A", "#FFE3EF", { { "helmet", "#BFE9FF" } } },
	ufojelly = { "jelly", "#7CFFB2", "#9AA3BC", "#EAFF6B", { { "ring", "#6BFFE0" }, { "antenna", "#FF5AE0" } } },
	eclipsemanta = { "ray", "#1E1A3A", "#FFB83A", "#4A3F86", { { "ring", "#FFC84A" }, { "horns", "#FFB83A" }, { "dots", "#FFFFFF" } } },

	bowtietetra = { "fish", "#2F2D42", "#E8E8F4", "#FFFFFF", { { "bowtie", RED } } },
	monoclemackerel = { "slim", "#4F86B0", "#2B4F78", "#E6F0F8", { { "monocle", GOLD }, { "stripes", "#2B4F78" } } },
	bubblybutler = { "puff", "#CFEFFF", "#2B2B3C", "#FFFFFF", { { "tophat", GOLD }, { "moustache", "#2B2B3C" }, { "bowtie", INK } } },
	diamondbetta = { "fish", "#6FE8FF", "#C9A2FF", "#F0FDFF", { { "crystals", "#D8FBFF" }, { "wings", "#C9A2FF" } } },
	billfish = { "slim", "#4FA85A", "#2F7A42", "#CFEFC4", { { "bills", "#8FD88A" }, { "nosehorn", GOLD }, { "monocle", GOLD } } },
} :: { [string]: any }

----------------------------------------------------------------------
-- Junk
----------------------------------------------------------------------
local Junk = {} :: { [string]: (Kit) -> () }

function Junk.flipflop(k)
	add(k, "Ellipsoid", { 1.6, 0.4, 3.6 }, { 0, 0, 0 }, "#2FB8E8")
	add(k, "Ellipsoid", { 1.45, 0.4, 3.4 }, { 0, 0.12, 0 }, "#FFE27A")
	both(k, "Ellipsoid", { 0.24, 0.24, 1.7 }, { 0.36, 0.55, -0.35 }, PINK, { 18, 24, 0 })
	add(k, "Ball", { 0.4, 0.4, 0.4 }, { 0, 0.5, -1.05 }, WHITE)
end
function Junk.pizza(k)
	for i = 0, 5 do -- a triangle out of strips
		add(k, "Block", { 2.6 - i * 0.44, 0.24, 0.52 }, { 0, 0, 1.1 - i * 0.5 }, "#FFCB4F")
	end
	add(k, "Cylinder", { 2.9, 0.55, 0.55 }, { 0, 0.08, 1.5 }, "#C98440")
	for _, p in { { 0.5, 0.6 }, { -0.55, 0.5 }, { 0, -0.35 }, { 0.1, -1.05 } } do
		add(k, "Cylinder", { 0.16, 0.6, 0.6 }, { p[1], 0.14, p[2] }, "#C8342E", { 0, 0, 90 })
	end
	both(k, "Ellipsoid", { 0.24, 0.8, 0.24 }, { 0.75, -0.4, 0.8 }, "#FFE08A")
end
function Junk.charger(k)
	for i = 0, 27 do
		local a = i * 0.62
		local r = 1.1 + math.sin(i * 1.7) * 0.28
		add(k, "Ball", { 0.3, 0.3, 0.3 }, { math.cos(a) * r, math.sin(i * 0.9) * 0.4, math.sin(a) * r }, "#F2F2F8")
	end
	add(k, "Block", { 1, 1, 0.8 }, { 0, 0.1, -1.7 }, WHITE)
	both(k, "Block", { 0.12, 0.4, 0.5 }, { 0.22, 0.1, -2.3 }, "#9AA0B4")
	add(k, "Block", { 0.5, 0.24, 0.7 }, { 1.3, 0.2, 1.5 }, "#9AA0B4", { 0, 35, 0 })
end
function Junk.duck(k)
	add(k, "Ellipsoid", { 2, 1.5, 2.6 }, { 0, 0, 0.3 }, "#FFD83A")
	add(k, "Ball", { 1.5, 1.5, 1.5 }, { 0, 1.1, -0.6 }, "#FFD83A")
	add(k, "Ellipsoid", { 0.8, 0.28, 0.7 }, { 0, 0.95, -1.4 }, "#FF8A1E")
	add(k, "Ellipsoid", { 0.8, 0.7, 0.8 }, { 0, 0.45, 1.5 }, "#FFD83A", { -35, 0, 0 })
	both(k, "Ellipsoid", { 0.4, 0.8, 1.4 }, { 0.95, 0.15, 0.4 }, "#F5BE1E")
	both(k, "Ball", { 0.3, 0.3, 0.3 }, { 0.42, 1.35, -1.15 }, INK)
end
function Junk.boot(k)
	add(k, "Cylinder", { 2, 1.4, 1.4 }, { 0, 0.7, 0.6 }, "#8A5A36", { 0, 0, 90 })
	add(k, "Ellipsoid", { 1.45, 1.2, 2.8 }, { 0, -0.4, -0.3 }, "#8A5A36")
	add(k, "Block", { 1.4, 0.3, 2.8 }, { 0, -0.95, -0.2 }, "#3A2A20")
	add(k, "Cylinder", { 0.36, 1.6, 1.6 }, { 0, 1.7, 0.6 }, "#C08A58", { 0, 0, 90 })
	for i = 0, 2 do
		add(k, "Block", { 0.9, 0.12, 0.12 }, { 0, 0.25 + i * 0.42, -0.14 }, WHITE, { 0, 0, if i % 2 == 0 then 12 else -12 })
	end
	add(k, "Ellipsoid", { 0.6, 0.24, 0.4 }, { 0, -0.35, -1.68 }, INK) -- a hole with a toe of air
end
function Junk.homework(k)
	add(k, "Block", { 2.4, 0.1, 3.1 }, { 0.12, -0.08, 0.1 }, "#D9DDEA", { 0, 7, 0 })
	add(k, "Block", { 2.4, 0.1, 3.1 }, { 0, 0.04, 0 }, "#FFFDF4")
	for i = 0, 5 do
		add(k, "Block", { if i % 3 == 2 then 1.2 else 1.8, 0.04, 0.09 }, { if i % 3 == 2 then -0.3 else 0, 0.1, -0.6 + i * 0.34 }, "#7FA8E0")
	end
	add(k, "Block", { 0.5, 0.05, 0.14 }, { 0.75, 0.11, -1.15 }, RED) -- F
	add(k, "Block", { 0.14, 0.05, 0.6 }, { 0.55, 0.11, -0.95 }, RED)
	add(k, "Block", { 0.36, 0.05, 0.12 }, { 0.7, 0.11, -0.92 }, RED)
end
function Junk.toiletseat(k)
	for i = 0, 15 do
		local a = i / 16 * math.pi * 2
		add(k, "Ellipsoid", { 0.62, 0.4, 0.95 }, { math.cos(a) * 1.15, 0, math.sin(a) * 1.5 }, "#F7F7FF", { 0, -math.deg(math.atan2(math.sin(a) * 1.15, math.cos(a) * 1.5)), 0 })
	end
	add(k, "Block", { 1.6, 0.36, 0.5 }, { 0, 0, 1.75 }, "#DDE0EE")
	both(k, "Cylinder", { 0.5, 0.3, 0.3 }, { 0.5, 0.1, 1.95 }, GOLD)
end
function Junk.wallet(k)
	add(k, "Block", { 2.8, 0.5, 2 }, { 0, 0, 0 }, "#7A4A2B")
	add(k, "Block", { 2.7, 0.3, 1.9 }, { 0, 0.12, -0.14 }, "#5FBF66")
	add(k, "Block", { 2.8, 0.24, 1.9 }, { 0, 0.4, 0.08 }, "#94592F")
	add(k, "Cylinder", { 0.14, 0.6, 0.6 }, { 0, 0.55, -0.5 }, GOLD, { 0, 0, 90 })
	for i = 0, 2 do
		add(k, "Cylinder", { 0.16, 0.8, 0.8 }, { 1.1 - i * 0.9, -0.05 + i * 0.12, -1.35 }, GOLD, { 0, 0, 90 }, nil)
	end
end
function Junk.crate(k)
	add(k, "Block", { 2.6, 2.6, 2.6 }, { 0, 0, 0 }, "#C98C4F")
	for _, x in { -1.2, 1.2 } do
		for _, z in { -1.2, 1.2 } do
			add(k, "Block", { 0.5, 2.8, 0.5 }, { x, 0, z }, "#8A5A30")
		end
		add(k, "Block", { 0.5, 0.5, 2.8 }, { x, 1.2, 0 }, "#8A5A30")
		add(k, "Block", { 2.8, 0.5, 0.5 }, { 0, 1.2, x }, "#8A5A30")
	end
	for i, p in { { 0.4, 1.6, 0.4, 1.2 }, { -0.6, 1.5, -0.3, 1 }, { 1.1, 1.35, -0.7, 0.9 } } do
		add(k, "Ball", { p[4], p[4], p[4] }, { p[1], p[2], p[3] }, if i == 2 then "#DDE9FF" else WHITE)
	end
end

----------------------------------------------------------------------
local specs: { [string]: any } = {}

function Models.Spec(id: string): any
	if specs[id] then
		return specs[id]
	end
	local k: Kit = { Parts = {}, Top = 1, Side = 1, Nose = -1.5, Tail = 1.5, Eye = { 0.5, 0.3, -1, 0.6 } }
	local creature = Creatures[id]
	if creature then
		Bodies[creature[1]](k, creature[2], creature[3], creature[4])
		if creature.T then -- see-through body, solid face
			for i, p in k.Parts do
				if p.c == creature[2] or p.c == creature[3] or p.c == creature[4] then
					p.t = creature.T
				end
			end
		end
		for _, e in creature[5] do
			Extras[e[1]](k, e[2])
		end
	elseif Junk[id] then
		Junk[id](k)
	else
		return nil
	end
	specs[id] = { id = id, title = id, parts = k.Parts }
	return specs[id]
end

-- middle and half size of the drawn parts (for cameras and for scaling)
function Models.Frame(id: string): (Vector3, number)
	local low, high = Vector3.one * math.huge, -Vector3.one * math.huge
	for _, p in Models.Spec(id).parts do
		local at = Vector3.new(p.p[1], p.p[2], p.p[3])
		local half = Vector3.new(p.size[1], p.size[2], p.size[3]) * 0.45
		low, high = low:Min(at - half), high:Max(at + half)
	end
	return (low + high) / 2, (high - low).Magnitude / 2
end

function Models.Build(id: string): Model?
	local spec = Models.Spec(id)
	if not spec then
		return nil
	end
	local model = ModelSpec.Build(spec, { name = "CloudCatch" })
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
			d.CastShadow = false
		end
	end
	return model
end

return Models
