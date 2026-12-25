-- HotelPlan: geometry, floors and pure rules of the golden elevator in the Meow Palace (VIP island mini-game).
-- Shared by VipHotelService (who is hit, who grabs what), UI/VipHotel + HotelSets (draw it), IslandDecor/VipHotel
-- (builds the elevator, the room and the slide) and tests/vip_hotel_test. Numbers: Config.VipHotel.
--
-- Room frame: origin = middle of the elevator door on the room floor, +Z into the room, -Z = elevator cab.
-- There is ONE real room on top of the tower; while the doors are shut clients swap what is inside.
-- Hazards are pure functions of the seconds since the doors opened, so nothing about them is sent.
local Config = require(script.Parent.Config)

local C = Config.VipHotel

local Plan = {}

Plan.Origin = Vector3.new(0, 0, 66) -- from the island centre: the same spot in the lobby (y = 0) ...
Plan.SuiteY = 84 -- ... and this much higher in the suite
Plan.RoomHalfX, Plan.RoomDepth, Plan.RoomHeight = 44, 72, 30
Plan.CabHalfX, Plan.CabDepth, Plan.CabHeight = 15, 24, 15
Plan.DoorHalfX = 13
Plan.HatchHalfX = 6 -- the way out to the slide, middle of the cab's back wall
Plan.Pool = Vector3.new(-96, 0, -6) -- the slide ends here (from the island centre)

export type Hazard = {
	X: number, Z: number, -- centre
	R: number?, -- circle ...
	HX: number?, HZ: number?, A: number?, -- ... or rectangle (half sizes, turned by A around Y)
	Y0: number, Y1: number, -- feet between these heights are hit
	Hot: boolean, -- hurts now
	Warn: number, -- 0..1: how close it is to getting hot (1 = now)
	Shown: boolean,
}
export type Loot = { X: number, Y: number, Z: number, Value: number, Kind: string }

----------------------------------------------------------------------
-- Random numbers that are the same everywhere
----------------------------------------------------------------------
local function rnd(seed: number, a: number, b: number): number
	local h = (seed * 40503 + a * 30011 + b * 65537 + 12345) % 4294967296
	for _ = 1, 3 do
		h = bit32.bxor(h, bit32.rshift(h, 15))
		h = (h * 48271 + 40692) % 4294967296
	end
	h = bit32.bxor(h, bit32.rshift(h, 16))
	return h / 4294967296
end
local function between(seed: number, a: number, b: number, lo: number, hi: number): number
	return lo + (hi - lo) * rnd(seed, a, b)
end
-- 0..1..0..1 without a jump
local function triangle(x: number): number
	return math.abs((x % 2) - 1)
end

local function circle(x: number, z: number, r: number, y1: number, hot: boolean, warn: number?, shown: boolean?): Hazard
	return { X = x, Z = z, R = r, Y0 = -3, Y1 = y1, Hot = hot, Warn = warn or 1, Shown = shown ~= false }
end
local function rect(x: number, z: number, hx: number, hz: number, angle: number, y1: number): Hazard
	return { X = x, Z = z, HX = hx, HZ = hz, A = angle, Y0 = -3, Y1 = y1, Hot = true, Warn = 1, Shown = true }
end

----------------------------------------------------------------------
-- Things that fall: drop n lands at n * every + warn. `slots` = how many are visible at the same time
----------------------------------------------------------------------
local function drops(t: number, seed: number, every: number, warn: number, hot: number, r: number, zMax: number): { Hazard }
	local slots = math.ceil((warn + hot) / every) + 1
	local out = {}
	local newest = math.floor(t / every)
	for k = 0, slots - 1 do
		local n = newest - k
		local age = t - n * every
		local x, z = between(seed, n, 1, -38, 38), between(seed, n, 2, 11, zMax)
		local on = n >= 1 and age <= warn + hot
		-- the slot belongs to the drop, so one model falls from start to end
		out[n % slots + 1] = circle(x, z, r, 20, on and age > warn, math.clamp(age / warn, 0, 1), on)
	end
	return out
end

----------------------------------------------------------------------
-- Floors. f = speed (grows with the floor number), t = seconds since the doors opened
----------------------------------------------------------------------
Plan.SodaPads = {} :: { Vector3 } -- donuts in the soda
for i, z in { 14, 26, 38, 50, 62 } do
	for _, x in if i % 2 == 1 then { -30, -10, 10, 30 } else { -36, -20, 0, 20, 36 } do
		table.insert(Plan.SodaPads, Vector3.new(x, 2, z))
	end
end
Plan.PadRadius = 5.5
Plan.SodaEdge = 9 -- dry floor in front of the elevator

Plan.Floors = {
	luggage = {
		Name = "LUGGAGE CHAOS", Icon = "🧳", Hint = "Dodge the runaway suitcases!", Danger = 1,
		Hazards = function(t: number, f: number, seed: number): { Hazard }
			local out = {}
			for lane, z in { 15, 30, 45, 60 } do
				local dir = if (lane + seed) % 2 == 0 then 1 else -1
				local speed = (19 + lane) * f
				for k = 0, 1 do
					local x = (speed * t + between(seed, lane, 3, 0, 50) + k * 52) % 104 - 52
					table.insert(out, rect(x * dir, z, 5, 3, 0, 8))
				end
			end
			return out
		end,
	},
	golf = {
		Name = "GOLF GONE WRONG", Icon = "⛳", Hint = "Giant golf balls are rolling at you!", Danger = 1,
		Hazards = function(t: number, f: number, seed: number): { Hazard }
			local out = {}
			for i, x in { -34, -17, 0, 17, 34 } do
				local run = ((23 + 5 * rnd(seed, i, 1)) * f * t + between(seed, i, 2, 0, 90)) % 100
				local z = Plan.RoomDepth + 2 - run
				table.insert(out, circle(x + 3 * math.sin(run / 9 + i), z, 5, 10, z > 6, 1, z > 6))
			end
			return out
		end,
	},
	vacuum = {
		Name = "ROBOT VACUUMS", Icon = "🤖", Hint = "Jump over the hungry vacuums!", Danger = 1,
		Hazards = function(t: number, f: number, seed: number): { Hazard }
			local out = {}
			for i = 1, 6 do
				local x = -36 + 72 * triangle(t * f * between(seed, i, 1, 0.22, 0.34) + rnd(seed, i, 2) * 2)
				local z = 14 + 50 * triangle(t * f * between(seed, i, 3, 0.24, 0.4) + rnd(seed, i, 4) * 2)
				table.insert(out, circle(x, z, 5, 2.4, true))
			end
			return out
		end,
	},
	steam = {
		Name = "STEAMY SPA", Icon = "♨️", Hint = "Red vents blow steam. Get off them!", Danger = 2,
		Hazards = function(t: number, f: number, seed: number): { Hazard }
			local beat = 1.9 / f
			local n, into = t // beat, (t % beat) / beat
			local out = {}
			for row = 0, 3 do
				for col = 0, 4 do
					local on = rnd(seed, n, row * 5 + col) < 0.55
					table.insert(out, circle(-35 + col * 17.5, 14 + row * 16, 8.4, 18, on and into > 0.55, math.min(1, into / 0.55), on))
				end
			end
			return out
		end,
	},
	paparazzi = {
		Name = "PAPARAZZI HALL", Icon = "📸", Hint = "Stay out of the spotlights!", Danger = 2,
		Hazards = function(t: number, f: number, seed: number): { Hazard }
			local out = {}
			for i = 1, 5 do
				local x = 34 * math.sin(t * f * between(seed, i, 1, 0.5, 0.85) + between(seed, i, 2, 0, 6.28))
				local z = 39 + 25 * math.sin(t * f * between(seed, i, 3, 0.45, 0.8) + between(seed, i, 4, 0, 6.28))
				table.insert(out, circle(x, z, 7, 30, true))
			end
			return out
		end,
	},
	soda = {
		Name = "SODA FLOOD", Icon = "🥤", Hint = "Jump from donut to donut!", Danger = 2,
		Hazards = function(_t: number, _f: number, _seed: number): { Hazard }
			local middle = (Plan.SodaEdge + Plan.RoomDepth) / 2
			return { rect(0, middle, Plan.RoomHalfX, Plan.RoomDepth - middle, 0, 1) }
		end,
	},
	disco = {
		Name = "DISCO FEVER", Icon = "🪩", Hint = "Jump over the spinning lasers!", Danger = 2,
		Hazards = function(t: number, f: number, seed: number): { Hazard }
			local dir = if seed % 2 == 0 then 1 else -1
			local a = dir * (t * 0.85 * f + rnd(seed, 1, 1) * 3)
			return { rect(0, 38, 34, 0.7, a, 2.2), rect(0, 38, 34, 0.7, a + math.pi / 2, 2.2) }
		end,
	},
	cakes = {
		Name = "CAKE BOMBERS", Icon = "🎂", Hint = "Watch the shadows: cakes are falling!", Danger = 3,
		Hazards = function(t: number, f: number, seed: number): { Hazard }
			return drops(t, seed, 0.27 / f, 1.05, 0.3, 7, 66)
		end,
	},
	gallery = {
		Name = "LASER GALLERY", Icon = "🖼️", Hint = "Run through the gaps in the lasers!", Danger = 3,
		Hazards = function(t: number, f: number, seed: number): { Hazard }
			local out = {}
			local gap, wall = 8, Plan.RoomHalfX
			for i, z in { 17, 36, 55 } do
				local g = 28 * math.sin(t * f * (0.6 + 0.1 * i) + between(seed, i, 1, 0, 6.28))
				local left, right = (g - gap + wall) / 2, (wall - g - gap) / 2
				table.insert(out, rect(-wall + left, z, left, 0.6, 0, 14))
				table.insert(out, rect(wall - right, z, right, 0.6, 0, 14))
			end
			return out
		end,
	},
	penthouse = {
		Name = "LORD MEOWSWORTH", Icon = "👑", Hint = "Steal the crown! Dodge his paws!", Danger = 3,
		Hazards = function(t: number, f: number, seed: number): { Hazard }
			local out = drops(t, seed, 0.46 / f, 1, 0.35, 9, 60)
			-- the tail sweeps low in front of him
			local a = 1.05 * math.sin(t * 1.5 + rnd(seed, 1, 9) * 6)
			table.insert(out, rect(math.sin(a) * 14, 71 - math.cos(a) * 14, 1.4, 14, -a, 2.2))
			return out
		end,
	},
} :: { [string]: any }

----------------------------------------------------------------------
-- A run: floor ids, "mods" and speed from one seed
----------------------------------------------------------------------
Plan.Mods = {
	Double = { Name = "DOUBLE GOLD!", Value = 2, Speed = 1 },
	Turbo = { Name = "TURBO! x2 GOLD", Value = 2, Speed = 1.3 },
	Dark = { Name = "LIGHTS OUT! x2 GOLD", Value = 2, Speed = 1 },
}
local MOD_ORDER = { "Double", "Turbo", "Dark" }

function Plan.Route(seed: number): { { Floor: string, Mod: string? } }
	local pools: { { string } } = { {}, {}, {} }
	for id, floor in Plan.Floors do
		if id ~= "penthouse" then
			table.insert(pools[floor.Danger], id)
		end
	end
	for _, pool in pools do
		table.sort(pool)
	end
	local out = {}
	for i, danger in C.Danger do
		if danger == 0 then
			table.insert(out, { Floor = "penthouse" })
		else
			local pool = pools[danger]
			local id = table.remove(pool, math.floor(rnd(seed, i, 50) * #pool) + 1) :: string
			local mod: string? = nil
			if i > 1 and rnd(seed, i, 51) < C.ModChance then
				mod = MOD_ORDER[math.floor(rnd(seed, i, 52) * #MOD_ORDER) + 1]
			end
			table.insert(out, { Floor = id, Mod = mod })
		end
	end
	return out
end

function Plan.Speed(level: number, mod: string?): number
	return (1 + C.SpeedPerFloor * (level - 1)) * (if mod then Plan.Mods[mod].Speed else 1)
end

function Plan.Multiplier(level: number, mod: string?): number
	return C.Multiplier[level] * (if mod then Plan.Mods[mod].Value else 1)
end

function Plan.Hazards(floorId: string, level: number, mod: string?, seed: number, t: number): { Hazard }
	return Plan.Floors[floorId].Hazards(math.max(0, t), Plan.Speed(level, mod), seed + level)
end

-- (x, z) in the room frame, y = height of the feet, shrink = studs taken off every hazard
function Plan.HitBy(h: Hazard, x: number, y: number, z: number, shrink: number): boolean
	if not h.Hot or y < h.Y0 or y > h.Y1 then
		return false
	end
	local dx, dz = x - h.X, z - h.Z
	if h.R then
		local r = h.R - shrink
		return dx * dx + dz * dz < r * r
	end
	local a = h.A :: number
	local c, s = math.cos(a), math.sin(a)
	-- into the rectangle's own axes (CFrame.Angles(0, a, 0))
	local u, v = c * dx - s * dz, s * dx + c * dz
	return math.abs(u) < (h.HX :: number) + 1 - shrink and math.abs(v) < (h.HZ :: number) + 1 - shrink
end

function Plan.Hit(floorId: string, level: number, mod: string?, seed: number, t: number, x: number, y: number, z: number, shrink: number): boolean
	for _, h in Plan.Hazards(floorId, level, mod, seed, t) do
		if Plan.HitBy(h, x, y, z, shrink) then
			return true
		end
	end
	return false
end

----------------------------------------------------------------------
-- Gold on a floor: cheap coins near the doors, the gem at the far end
----------------------------------------------------------------------
function Plan.Loot(floorId: string, level: number, mod: string?, seed: number): { Loot }
	local mult = Plan.Multiplier(level, mod)
	local s = seed + level * 7
	local out: { Loot } = {}
	local free = table.clone(Plan.SodaPads)
	local function add(kind: string, value: number, z0: number, z1: number)
		local x, y, z = 0, 0, 0
		if floorId == "soda" then
			local fits = {}
			for _, p in free do
				if p.Z >= z0 - 6 and p.Z <= z1 + 6 then
					table.insert(fits, p)
				end
			end
			local p = fits[math.floor(rnd(s, #out, 3) * #fits) + 1] or free[1]
			table.remove(free, table.find(free, p) :: number)
			x, y, z = p.X, p.Y, p.Z
		else
			for try = 1, 25 do
				x, z = between(s, #out * 31 + try, 1, -37, 37), between(s, #out * 31 + try, 2, z0, z1)
				local ok = floorId ~= "disco" or math.abs(x) > 8 or math.abs(z - 38) > 8 -- the disco ball stands there
				for _, other in out do
					ok = ok and (other.X - x) ^ 2 + (other.Z - z) ^ 2 > 100
				end
				if ok then
					break
				end
			end
		end
		table.insert(out, { X = x, Y = y, Z = z, Value = value * mult, Kind = kind })
	end
	if floorId == "penthouse" then
		table.insert(out, { X = 0, Y = 0, Z = 61, Value = 0, Kind = "Crown" })
		for _ = 1, 6 do
			add("Bar", C.Gold.Bar, 12, 50)
		end
		add("Gem", C.Gold.Gem, 50, 64)
	else
		for _ = 1, 5 do
			add("Coin", C.Gold.Coin, 8, 30)
		end
		for _ = 1, 3 do
			add("Bar", C.Gold.Bar, 32, 52)
		end
		add("Gem", C.Gold.Gem, 56, 65)
	end
	return out
end

-- how many crates this much gold is worth, and the gold for the next one (nil = all of them)
function Plan.Crates(gold: number): (number, number?)
	local n = 0
	for i, need in C.Prizes do
		if gold < need then
			return n, need
		end
		n = i
	end
	return n, nil
end

----------------------------------------------------------------------
-- Places
----------------------------------------------------------------------
-- `at` = position in the room frame
function Plan.InCab(at: Vector3, slack: number): boolean
	return math.abs(at.X) < Plan.CabHalfX + slack and at.Z < slack and at.Z > -Plan.CabDepth - 3 and at.Y > -4 and at.Y < Plan.CabHeight + 2
end
-- through the opening, not only next to it: nobody cashes out by accident
function Plan.AtHatch(at: Vector3): boolean
	return math.abs(at.X) < Plan.HatchHalfX + 1 and at.Z < -Plan.CabDepth - 1 and at.Z > -Plan.CabDepth - 12 and at.Y > -4 and at.Y < Plan.CabHeight
end

----------------------------------------------------------------------
-- The slide: out of the hatch, a big spiral, splash into the pool. Points from the island centre
----------------------------------------------------------------------
local TURNS, SPIRAL_R = 2, 27
Plan.Spiral = Vector3.new(-58, 0, 2) -- axis of the spiral
local points: { Vector3 } = {}
do
	local y0 = Plan.SuiteY - 1
	table.insert(points, Vector3.new(0, y0 + 1.5, Plan.Origin.Z - Plan.CabDepth + 2))
	table.insert(points, Vector3.new(0, y0, Plan.Origin.Z - Plan.CabDepth - 5))
	table.insert(points, Vector3.new(-5, y0 - 3, 24))
	table.insert(points, Vector3.new(-18, y0 - 6, 8))
	local n = 16 * TURNS
	for i = 0, n do -- enters on the east side, turns towards the pier first
		local a = i / 16 * math.pi * 2
		table.insert(points, Plan.Spiral + Vector3.new(math.cos(a) * SPIRAL_R, (y0 - 10) + (6 - (y0 - 10)) * i / n, -math.sin(a) * SPIRAL_R - 4))
	end
	table.insert(points, Vector3.new(-38, 4, -28))
	table.insert(points, Vector3.new(-62, 3, -26))
	table.insert(points, Plan.Pool + Vector3.new(6, 2, -4))
end
Plan.SlidePoints = points

-- Catmull-Rom through the points, measured in studs so that everybody slides at an even speed
local function curve(x: number): Vector3
	local i = math.min(math.floor(x), #points - 2)
	local u = x - i
	local a, b = points[i + 1], points[i + 2]
	local p, q = points[i] or a, points[i + 3] or b
	return (a * 2 + (b - p) * u + (p * 2 - a * 5 + b * 4 - q) * (u * u) + (a * 3 - p - b * 3 + q) * (u * u * u)) * 0.5
end
local SAMPLES = 320
local path: { { At: Vector3, Length: number } } = {}
for i = 0, SAMPLES do
	local at = curve((#points - 1) * i / SAMPLES)
	local before = path[i]
	table.insert(path, { At = at, Length = if before then before.Length + (at - before.At).Magnitude else 0 })
end
Plan.SlideLength = path[#path].Length

-- position (from the island centre) and direction at 0..1 of the slide
function Plan.Slide(alpha: number): (Vector3, Vector3)
	local goal = math.clamp(alpha, 0, 1) * Plan.SlideLength
	local lo, hi = 1, #path
	while hi - lo > 1 do
		local mid = (lo + hi) // 2
		if path[mid].Length <= goal then
			lo = mid
		else
			hi = mid
		end
	end
	local a, b = path[lo], path[hi]
	local step = b.At - a.At
	return a.At + step * ((goal - a.Length) / math.max(1e-6, b.Length - a.Length)), step.Unit
end

-- root part of somebody sliding, `centre` = island centre
function Plan.SlideCFrame(centre: Vector3, alpha: number): CFrame
	local pos, dir = Plan.Slide(alpha)
	local at = centre + pos + Vector3.new(0, 2.2, 0)
	return CFrame.lookAt(at, at + dir)
end

return Plan
