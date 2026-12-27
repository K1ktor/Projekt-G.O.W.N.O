-- RacePlan: car race tracks, car classes and medal times (RaceService, UI/Race, IslandDecor/RaceStart, tests/race_test).
-- A track runs on roads that MapService builds; every number here is a world X / Z. Heights come from the islands.
--   Line  = start line { X, Z }, Dir = driving direction there, Width = road width
--   Path  = { X, Z } corner points, { X, Z, true } = checkpoint. The last point is the finish.
--   Zones = islands on the way; the player needs the level for all of them
-- Kickers on the roads only work one way, so tracks have to follow their direction.
local Config = require(script.Parent.Config)

local RacePlan = {}

local C = Config.Races

export type Track = {
	Id: string,
	Name: string,
	Emoji: string,
	Color: Color3,
	Zones: { string },
	Line: Vector2,
	Dir: Vector2,
	Width: number,
	MinCash: number, -- smallest gold prize
	BoardSide: number, -- 1 = the record board stands on the right of the road, -1 = left
	Path: { { any } },
	-- filled in below
	Gates: { { P: Vector2, D: Vector2, Half: number } },
	Length: number,
}

RacePlan.BoxLength = 52 -- the parking box behind the start line
RacePlan.BoxGap = 3 -- between the box and the line
RacePlan.SlotBack = 13 -- car centre behind the line at the start
RacePlan.LateStart = 1 -- s after GO when the clock starts even if the car has not crossed the line

RacePlan.Tracks = {
	{
		Id = "block", Name = "Block Run", Emoji = "🏁", Color = Color3.fromRGB(70, 220, 120), Zones = { "hub" },
		Line = Vector2.new(-390, 130), Dir = Vector2.new(0, 1), Width = 36, MinCash = 400, BoardSide = 1,
		Path = { { -390, 255 }, { -320, 255, true }, { 0, 255, true }, { 390, 255 }, { 390, 185, true }, { 390, -60, true }, { 390, -255 }, { 320, -255, true }, { 0, -255, true }, { -390, -255 }, { -390, -185, true }, { -390, 130, true } },
	},
	{
		Id = "loop", Name = "Grand Loop", Emoji = "🌀", Color = Color3.fromRGB(80, 180, 255), Zones = { "hub" },
		Line = Vector2.new(780, 60), Dir = Vector2.new(0, -1), Width = 36, MinCash = 700, BoardSide = -1,
		Path = {
			{ 780, -60, true }, { 780, -135 }, { 745, -220 }, { 660, -255 }, { 500, -255, true }, { 0, -255, true }, { -560, -255, true }, { -660, -255 }, { -745, -220 }, { -780, -135 },
			{ -780, 0, true }, { -780, 135 }, { -745, 220 }, { -660, 255 }, { -560, 255, true }, { 0, 255, true }, { 560, 255, true }, { 660, 255 }, { 745, 220 }, { 780, 135 }, { 780, 60, true },
		},
	},
	{
		Id = "drag", Name = "Desert Drag", Emoji = "🌵", Color = Color3.fromRGB(255, 160, 50), Zones = { "hub", "desert" },
		Line = Vector2.new(860, 0), Dir = Vector2.new(1, 0), Width = 44, MinCash = 1_000, BoardSide = 1,
		Path = { { 1090, 0, true }, { 1560, 0, true }, { 1980, 0, true } },
	},
	{
		Id = "ice", Name = "Ice Ring", Emoji = "❄️", Color = Color3.fromRGB(130, 230, 255), Zones = { "frost" },
		Line = Vector2.new(-1095, 100), Dir = Vector2.new(0, 1), Width = 32, MinCash = 3_000, BoardSide = 1,
		Path = {
			{ -1095, 185 }, { -1136, 284 }, { -1235, 325 }, { -1330, 325, true }, { -1790, 325, true }, { -1885, 325 }, { -1984, 284 }, { -2025, 185 }, { -2025, 0, true },
			{ -2025, -185 }, { -1984, -284 }, { -1885, -325 }, { -1790, -325, true }, { -1330, -325, true }, { -1235, -325 }, { -1136, -284 }, { -1095, -185 }, { -1095, -60, true }, { -1095, 100, true },
		},
	},
	{
		Id = "sky", Name = "Sky Highway", Emoji = "☁️", Color = Color3.fromRGB(255, 215, 90), Zones = { "hub", "frost", "cloud" },
		Line = Vector2.new(-860, 0), Dir = Vector2.new(-1, 0), Width = 44, MinCash = 12_000, BoardSide = 1,
		Path = { { -1090, 0, true }, { -1560, 0, true }, { -2030, 0, true }, { -2370, 0, true }, { -2780, 0, true }, { -3120, 0, true } },
	},
} :: { Track }

RacePlan.ById = {} :: { [string]: Track }
for _, t in RacePlan.Tracks do
	RacePlan.ById[t.Id] = t
	t.Gates, t.Length = {}, 0
	local prev = t.Line
	for _, p in t.Path do
		local at = Vector2.new(p[1], p[2])
		t.Length += (at - prev).Magnitude
		if p[3] then
			table.insert(t.Gates, { P = at, D = (at - prev).Unit, Half = t.Width / 2 + 9 })
		end
		prev = at
	end
end

-- unit vector to the right of a driving direction (X / Z plane)
function RacePlan.Right(d: Vector2): Vector2
	return Vector2.new(-d.Y, d.X)
end

function RacePlan.Flat(v: Vector3): Vector2
	return Vector2.new(v.X, v.Z)
end

-- where the record board stands (X / Z)
function RacePlan.Board(t: Track): Vector2
	return t.Line + RacePlan.Right(t.Dir) * (t.BoardSide * (t.Width / 2 + 24)) - t.Dir * 2
end

-- is a car at `at` in the parking box? (right island level is the caller's job)
function RacePlan.InBox(t: Track, at: Vector2): boolean
	local rel = at - t.Line
	local along, side = rel:Dot(t.Dir), rel:Dot(RacePlan.Right(t.Dir))
	return along < 0 and along > -(RacePlan.BoxGap + RacePlan.BoxLength) and math.abs(side) <= t.Width / 2
end

-- where car number i of n waits for GO, all side by side on one line (racing cars don't collide)
function RacePlan.Slot(t: Track, i: number, n: number): Vector2
	local gap = if n > 1 then math.min(9, (t.Width - 9) / (n - 1)) else 0
	return t.Line - t.Dir * RacePlan.SlotBack + RacePlan.Right(t.Dir) * ((i - (n + 1) / 2) * gap)
end

-- part 0..1 of the way from `a` to `b` where the plane through `p` was crossed forwards, nil = not crossed
function RacePlan.Cross(p: Vector2, d: Vector2, half: number, a: Vector2, b: Vector2): number?
	local da, db = (a - p):Dot(d), (b - p):Dot(d)
	if da >= 0 or db < 0 then
		return nil
	end
	local k = da / (da - db)
	return if math.abs((a + (b - a) * k - p):Dot(RacePlan.Right(d))) <= half then k else nil
end

----------------------------------------------------------------------
-- Classes and medals
----------------------------------------------------------------------
function RacePlan.ClassOf(vehicleId: string): any
	local speed = Config.Vehicles[vehicleId].MaxSpeed
	for _, class in C.Classes do
		if speed <= class.MaxSpeed then
			return class
		end
	end
	return C.Classes[#C.Classes]
end

-- seconds a clean run takes: full throttle, slower in tight corners. No nitro.
function RacePlan.Estimate(t: Track, vehicleId: string): number
	local car, h = Config.Vehicles[vehicleId], Config.VehicleHandling[vehicleId]
	local pts = { t.Line }
	for _, p in t.Path do
		table.insert(pts, Vector2.new(p[1], p[2]))
	end
	-- top speed at every point
	local limit = {}
	for i = 1, #pts do
		limit[i] = car.MaxSpeed
		if i > 1 and i < #pts then
			local a, b = pts[i] - pts[i - 1], pts[i + 1] - pts[i]
			local angle = math.acos(math.clamp(a.Unit:Dot(b.Unit), -1, 1))
			if angle > 0.05 then
				local r = math.max(45, math.min(a.Magnitude, b.Magnitude) / 2 / math.tan(angle / 2))
				limit[i] = math.min(limit[i], math.sqrt(h.LatGrip * r), h.MaxYaw * r)
			end
		end
	end
	local brake = car.Accel * 1.5
	local time, v, step = 0, 0, 2
	for i = 1, #pts - 1 do
		local len = (pts[i + 1] - pts[i]).Magnitude
		local done = 0
		while done < len do
			local ds = math.min(step, len - done)
			local push = car.Accel * (1 - (1 - h.TopEnd) * math.min(1, v / car.MaxSpeed) ^ h.AccelCurve)
			local fast = math.sqrt(v * v + 2 * push * ds)
			local before = math.sqrt(limit[i + 1] ^ 2 + 2 * brake * (len - done - ds))
			local nextV = math.min(fast, before, car.MaxSpeed)
			time += ds / math.max(1, (v + nextV) / 2)
			v = nextV
			done += ds
		end
	end
	return time
end

local medalCache: { [string]: { [string]: number } } = {}

-- { Gold, Silver, Bronze } in seconds. Measured on the slowest car of the class, so everybody can win gold.
function RacePlan.Medals(trackId: string, classId: string): { [string]: number }
	local key = trackId .. "/" .. classId
	local out = medalCache[key]
	if not out then
		local slowest = 0
		for _, v in Config.VehicleList do
			if RacePlan.ClassOf(v.Id).Id == classId then
				slowest = math.max(slowest, RacePlan.Estimate(RacePlan.ById[trackId], v.Id))
			end
		end
		out = {}
		for _, m in C.Medals do
			out[m.Id] = math.round(slowest * m.Time * 2) / 2
		end
		medalCache[key] = out
	end
	return out
end

-- cut = seconds that nitro took off the medal times (RaceService)
function RacePlan.MedalFor(trackId: string, classId: string, seconds: number, cut: number?): any?
	seconds += cut or 0
	local times = RacePlan.Medals(trackId, classId)
	for _, m in C.Medals do
		if seconds <= times[m.Id] then
			return m
		end
	end
	return nil
end

-- 83.456 -> "1:23.45"
function RacePlan.Clock(seconds: number): string
	local cs = math.floor(math.max(0, seconds) * 100 + 1e-6)
	return string.format("%d:%02d.%02d", cs // 6000, cs // 100 % 60, cs % 100)
end

function RacePlan.Ordinal(n: number): string
	return n .. (if n % 100 >= 11 and n % 100 <= 13 then "th" elseif n % 10 == 1 then "st" elseif n % 10 == 2 then "nd" elseif n % 10 == 3 then "rd" else "th")
end

return RacePlan
