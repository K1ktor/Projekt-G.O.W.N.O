--!strict
-- ViralRunPlan: pure geometry + timing of the Viral Run track, shared by the server
-- (ViralRunService builds and referees it) and the client (ViralRun.client draws the hater wave and
-- the moving hazards and detects hits). No Instances here, so it can run in plain Luau
-- (tests/viral_run_test.luau).
--
-- Track coordinates: x = sideways (-HalfWidth..HalfWidth), s = distance from the start line.
-- Stage i = [StageStart(i), StageStart(i) + StageLen), then its safe zone (SafeLen long).
--
-- Every stage is a chain of obstacle rows (MIX, repeated until the stage is full) with an empty gap
-- between them. Everything gets harder from stage 1 to stage 10: shorter gaps (2.4 s -> 0.8 s of
-- running), more rows per obstacle, narrower holes, faster and bigger hazards. All positions are deterministic: the hazards are
-- functions of the server time, so every player sees the same hammer at the same angle.
local Config = require(script.Parent.Config)

local Plan = {}

Plan.HalfWidth = 40
Plan.StageLen = 335
Plan.SafeLen = 45
Plan.LobbyDepth = 180 -- south edge of the island -> start gate
Plan.EndMargin = 80 -- behind the last safe zone (finale stage)
Plan.IslandHalfWidth = 130
Plan.Count = #Config.ViralRun.Stages
Plan.Pitch = Plan.StageLen + Plan.SafeLen
Plan.Length = Plan.Pitch * Plan.Count
Plan.IslandLength = Plan.LobbyDepth + Plan.Length + Plan.EndMargin
Plan.ExitX = -24 -- EXIT portal in every safe zone
Plan.WaveBack = 6 -- the wave starts this far behind the stage start

export type Box = { Kind: string, X: number, S: number, W: number, H: number, L: number }
export type Pad = { X: number, S: number, W: number, L: number, V: Vector3? }
export type Hazard = {
	Kind: string, X: number, S: number, W: number, H: number, L: number,
	Period: number, Phase: number, Index: number, Count: number, Open: number,
}
export type LootSpot = { X: number, S: number, Kind: string }

function Plan.StageStart(i: number): number
	return (i - 1) * Plan.Pitch
end

-- which stage an s belongs to, and whether it is that stage's safe zone
function Plan.Locate(s: number): (number, boolean)
	local i = math.clamp(math.floor(s / Plan.Pitch) + 1, 1, Plan.Count)
	return i, s - Plan.StageStart(i) >= Plan.StageLen
end

function Plan.RunSpeed(level: number, baseBonus: number?, rebirths: number?): number
	local c = Config.ViralRun
	return math.min(c.SpeedMax, c.SpeedBase + c.SpeedPerLevel * level + c.SpeedFromBase * (baseBonus or 0) + Config.RebirthBonus(rebirths).RunSpeed)
end

-- the wave also keeps up with fast runners (KeepUp grows from stage to stage), so Fame helps but never
-- turns a late stage into a free walk
function Plan.WaveSpeed(i: number, runSpeed: number): number
	return math.max(Config.ViralRun.Stages[i].WaveSpeed, runSpeed * Config.ViralRun.Stages[i].KeepUp)
end

-- Front of the hater wave of stage i. t0 = server time when the runner entered the stage.
-- nil while the head start is still running (nobody can be caught yet).
function Plan.WaveAt(i: number, t0: number, now: number, speed: number?): number?
	local st = Config.ViralRun.Stages[i]
	local t = now - t0 - st.HeadStart
	if t < 0 then
		return nil
	end
	local s0 = Plan.StageStart(i)
	return math.min(s0 - Plan.WaveBack + (speed or st.WaveSpeed) * t, s0 + Plan.StageLen - 1)
end

----------------------------------------------------------------------
-- Obstacle rows
----------------------------------------------------------------------
-- solid:   hurdle (jump), gate (wall with gaps), stones (jump over a "404" pool on platforms)
-- hazards: ban (sliding blocks), rollers (hate comments rolling at you), hammers (swinging BAN HAMMERS),
--          spinners (sweeping bars, jump them), crushers (slamming DISLIKES), lasers (COPYRIGHT STRIKE),
--          doors (CLICKBAIT: the shaking ones are fake)
-- ground:  belts (the algorithm pushes you back or sideways)
local MIX: { { string } } = {
	{ "hurdle", "gate", "rollers" },
	{ "stones", "gate", "rollers", "hurdle" },
	{ "doors", "ban", "stones", "gate" },
	{ "hammers", "belts", "gate", "ban" },
	{ "spinners", "hammers", "gate", "rollers" },
	{ "crushers", "stones", "hammers", "gate" },
	{ "lasers", "doors", "crushers", "spinners" },
	{ "belts", "rollers", "lasers", "hammers", "spinners" },
	{ "doors", "crushers", "spinners", "stones", "hammers", "lasers" },
	{ "lasers", "hammers", "crushers", "spinners", "doors", "ban", "stones", "gate" },
}

Plan.Boxes = {} :: { { Box } }
Plan.Hazards = {} :: { { Hazard } }
Plan.Zaps = {} :: { { Pad } } -- glitch floor, hurts unless you are in the air / on a platform
Plan.Belts = {} :: { { Pad } }
Plan.Mud = {} :: { { Pad } }
Plan.Boost = {} :: { { Pad } }
Plan.Loot = {} :: { { LootSpot } }

local HAMMER_PIVOT, HAMMER_ARM, HAMMER_SWING = 25, 20, 1.05
Plan.HammerPivot, Plan.HammerArm = HAMMER_PIVOT, HAMMER_ARM

local function buildStage(i: number)
	local boxes: { Box }, hazards: { Hazard } = {}, {}
	local zaps: { Pad }, belts: { Pad }, mud: { Pad }, boost: { Pad } = {}, {}, {}, {}
	local loot: { LootSpot } = {}
	local hw = Plan.HalfWidth
	local s0 = Plan.StageStart(i)
	local k = (i - 1) / math.max(1, Plan.Count - 1) -- 0 = first stage, 1 = last
	local speed = Plan.RunSpeed(Config.ViralRun.Stages[i].Level, 0)

	-- own generator: the layout must be identical on server, client and in the test
	local seed = 7919 * i + 13
	local function rnd(a: number, b: number): number
		seed = (seed * 48271) % 2147483647
		return a + (b - a) * (seed / 2147483647)
	end
	local function lerp(a: number, b: number): number
		return a + (b - a) * k
	end
	local function steps(a: number, b: number): number
		return math.floor(lerp(a, b) + 0.5)
	end
	local function hazard(kind: string, x: number, s: number, w: number, h: number, l: number, period: number, phase: number, index: number?, count: number?, open: number?)
		table.insert(hazards, { Kind = kind, X = x, S = s, W = w, H = h, L = l, Period = period, Phase = phase, Index = index or 1, Count = count or 1, Open = open or 0 })
	end

	-- each builder gets the row's first s and returns how deep the row is
	local rows: { [string]: (number) -> number } = {}
	function rows.hurdle(s)
		table.insert(boxes, { Kind = "Hurdle", X = 0, S = s + 1, W = hw * 2, H = lerp(2.2, 3.4), L = 2 })
		return 2
	end
	function rows.gate(s)
		local n = if k < 0.5 then 2 else 1
		local gap = lerp(24, 10)
		local from = -hw
		for g = 1, n do
			local cell = hw * 2 / n
			local centre = -hw + cell * (g - 0.5) + rnd(-1, 1) * (cell / 2 - gap / 2 - 3)
			local a = centre - gap / 2
			table.insert(boxes, { Kind = "Wall", X = (from + a) / 2, S = s + 1, W = a - from, H = 13, L = 2 })
			from = centre + gap / 2
		end
		table.insert(boxes, { Kind = "Wall", X = (from + hw) / 2, S = s + 1, W = hw - from, H = 13, L = 2 })
		return 2
	end
	function rows.stones(s)
		local n = steps(1, 3)
		-- a jump at the stage's speed covers ~0.51 s of running
		local gap, len = speed * lerp(0.24, 0.36), lerp(14, 10)
		local depth = n * len + (n + 1) * gap
		table.insert(zaps, { X = 0, S = s + depth / 2, W = hw * 2, L = depth })
		for r = 1, n do
			local count = if k < 0.5 then 3 else 2
			local cell = hw * 2 / count
			local w = lerp(21, 13)
			for c = 1, count do
				table.insert(boxes, {
					Kind = "Stone", X = -hw + cell * (c - 0.5) + rnd(-1, 1) * (cell - w) / 2, S = s + r * gap + (r - 0.5) * len,
					W = w, H = 1.4, L = len,
				})
			end
		end
		return depth
	end
	function rows.ban(s)
		local n = steps(1, 2)
		for r = 0, n - 1 do
			local phase = rnd(0, 6)
			for m = 1, 2 do
				hazard("Mover", -hw + 40 * (m - 0.5), s + 3 + r * 20, lerp(13, 21), 9, 5, lerp(5, 2.3) * (if r == 0 then 1 else 1.15), phase + r * math.pi)
			end
		end
		return 6 + (n - 1) * 20
	end
	function rows.rollers(s)
		local len = 100
		local period = len / lerp(20, 60)
		local n = steps(2, 3)
		local cell = hw * 2 / n
		for m = 1, n do
			hazard("Roller", -hw + cell * (m - 0.5), s + len / 2, lerp(10, 15), 0, len, period, rnd(0, 1))
		end
		return len
	end
	function rows.hammers(s)
		local n = steps(1, 2)
		local across = steps(2, 3)
		local cell = hw * 2 / across
		for r = 0, n - 1 do
			for m = 1, across do
				hazard("Hammer", -hw + cell * (m - 0.5), s + 5 + r * 24, lerp(10, 14), 9, 8, lerp(5, 2.1), m * 1.9 + r * 2.4 + rnd(0, 1))
			end
		end
		return 10 + (n - 1) * 24
	end
	function rows.spinners(s)
		for m = 1, 2 do
			hazard("Spinner", -hw + 40 * (m - 0.5), s + 19.5, 39, 2.4, 1.8, lerp(7, 2.7) * (if m % 2 == 0 then 1 else -1), rnd(0, 6))
			table.insert(boxes, { Kind = "Post", X = -hw + 40 * (m - 0.5), S = s + 19.5, W = 4, H = 7, L = 4 })
		end
		return 39
	end
	function rows.crushers(s)
		local n = steps(1, 3)
		for r = 0, n - 1 do
			for m = 1, 4 do
				hazard("Crusher", -hw + 20 * (m - 0.5), s + 8 + r * 17, 18, 5, 15, lerp(4.4, 2.3), ((m + r) % 2) * 0.5 + rnd(-0.08, 0.08))
			end
		end
		return 16 + (n - 1) * 17
	end
	function rows.lasers(s)
		local n = steps(1, 3)
		for r = 0, n - 1 do
			for m = 1, 2 do
				hazard("Laser", -hw + 40 * (m - 0.5), s + 1 + r * 16, 40, 11, 1.4, lerp(3.6, 1.9), ((m + r) % 2) * 0.5 + rnd(-0.06, 0.06))
			end
		end
		return 2 + (n - 1) * 16
	end
	function rows.doors(s)
		local n = 4
		local phase = math.floor(rnd(1, 9999))
		for m = 1, n do
			hazard("Door", -hw + 20 * (m - 0.5), s + 1.5, 20, 14, 2, 11, phase, m, n, if k < 0.5 then 2 else 1)
		end
		return 3
	end
	function rows.belts(s)
		local v = lerp(6, 17)
		local good = math.floor(rnd(1, 2.99))
		for m = 1, 2 do
			local out = if m == 1 then 1 else -1
			local dir = if m == good then Vector3.new(0, 0, v) else Vector3.new(out * v, 0, -v * 0.6)
			table.insert(belts, { X = -hw + 40 * (m - 0.5), S = s + 25, W = 39, L = 50, V = dir })
		end
		return 50
	end

	local s = s0 + lerp(48, 26)
	local gap = speed * lerp(2.4, 0.8)
	local last = s0 + Plan.StageLen - 20
	local n = 0
	local gaps: { number } = { s0 + 18 } -- gaps[j] = free space in front of row j
	local kinds: { string } = {}
	while true do
		local mix = MIX[i]
		local kind = mix[n % #mix + 1]
		-- dry run of the depth: the row must fit in front of the safe zone
		local marks = { #boxes, #hazards, #zaps, #belts }
		local depth = rows[kind](s)
		if s + depth > last then
			for j, list in { boxes, hazards, zaps, belts } :: { any } do
				while #list > marks[j] do
					table.remove(list)
				end
			end
			break
		end
		n += 1
		kinds[n] = kind
		s += depth
		-- the free space after the row
		local mid = s + gap / 2
		if s + gap <= last then
			if n % 4 == 1 then
				table.insert(mud, { X = rnd(-18, 18), S = mid, W = 40, L = math.min(16, gap * 0.55) })
			elseif n % 4 == 3 then
				table.insert(boost, { X = rnd(-28, 28), S = mid, W = 14, L = 10 })
			end
		end
		table.insert(gaps, mid)
		s += gap
	end

	-- loot stands in the gaps, close to a side wall, so grabbing it costs time
	local used: { [number]: boolean } = {}
	for j, spec in { { 0.3, "Crate" }, { 0.65, "Influencer" }, { 1, "Crate" } } :: { any } do
		-- one item per gap, and not right next to a row of doors if possible: the open door may be on
		-- the far side of the track
		local want = math.clamp(math.floor(#gaps * spec[1] + 0.5), 2, #gaps)
		local at, bestScore = want, math.huge
		for a = 2, #gaps do
			local nearDoors = kinds[a] == "doors" or kinds[a - 1] == "doors"
			local score = math.abs(a - want) + (if nearDoors then 2.5 else 0) + (if used[a] then 100 else 0)
			if score < bestScore then
				at, bestScore = a, score
			end
		end
		used[at] = true
		local g = gaps[at]
		table.insert(loot, { X = (if (i + j) % 2 == 0 then 1 else -1) * rnd(18, 30), S = math.min(g, last + 8), Kind = spec[2] })
	end
	table.sort(loot, function(a, b)
		return a.S < b.S
	end)
	Plan.Boxes[i], Plan.Hazards[i], Plan.Zaps[i], Plan.Belts[i] = boxes, hazards, zaps, belts
	Plan.Mud[i], Plan.Boost[i], Plan.Loot[i] = mud, boost, loot
end
for i = 1, Plan.Count do
	buildStage(i)
end

----------------------------------------------------------------------
-- Hazard motion (now = server time) and hit tests
----------------------------------------------------------------------
local TAU = math.pi * 2

local function wave(h: Hazard, now: number): number
	return math.sin((now % h.Period) / h.Period * TAU + h.Phase)
end

function Plan.MoverX(h: Hazard, now: number): number
	return h.X + 10 * wave(h, now)
end

-- angle from hanging straight down
function Plan.HammerAngle(h: Hazard, now: number): number
	return HAMMER_SWING * wave(h, now)
end

function Plan.SpinnerAngle(h: Hazard, now: number): number
	local p = math.abs(h.Period)
	return (now % p) / p * TAU * math.sign(h.Period) + h.Phase
end

-- s of the ball; it rolls from the far end towards the runner
function Plan.RollerS(h: Hazard, now: number): number
	return h.S + h.L / 2 - ((now / h.Period + h.Phase) % 1) * h.L
end

-- height of the crusher's underside, and whether it is about to slam
function Plan.CrusherY(h: Hazard, now: number): (number, boolean)
	local u = (now / h.Period + h.Phase) % 1
	local top = 17
	if u < 0.45 then
		return top, false
	elseif u < 0.62 then
		return top, true
	elseif u < 0.67 then
		return top * (1 - (u - 0.62) / 0.05), false
	elseif u < 0.8 then
		return 0, false
	end
	return top * (u - 0.8) / 0.2, false
end

-- 0 = off, 1 = warming up (harmless), 2 = on
function Plan.LaserState(h: Hazard, now: number): number
	local u = (now / h.Period + h.Phase) % 1
	return if u < 0.4 then 0 elseif u < 0.55 then 1 else 2
end

-- which doors of a row are real changes every Period seconds
function Plan.DoorOpen(h: Hazard, now: number): boolean
	local slot = math.floor(now / h.Period)
	local x = ((slot % 100003) * 7919 + h.Phase * 104729 + 17) % 2147483647
	x = (x * 48271) % 2147483647
	local first = x % h.Count
	local step = 1 + (x // 97) % 2 * 2 -- odd, so it visits different doors
	for o = 0, h.Open - 1 do
		if (first + o * step) % h.Count == h.Index - 1 then
			return true
		end
	end
	return false
end

-- does the hazard touch a runner at (x, s) whose feet are `feet` studs above the track?
function Plan.Hit(h: Hazard, x: number, s: number, feet: number, now: number): boolean
	local ds = math.abs(s - h.S)
	local kind = h.Kind
	if kind == "Roller" then
		if ds > h.L / 2 + 8 or math.abs(x - h.X) > h.W / 2 + 1 then
			return false
		end
		local r = h.W / 2
		return Vector3.new(x - h.X, feet + 2.5 - r, s - Plan.RollerS(h, now)).Magnitude < r + 0.6
	elseif kind == "Spinner" then
		if ds > h.W / 2 or feet > h.H then
			return false
		end
		local dx, dz = x - h.X, s - h.S
		if dx * dx + dz * dz > (h.W / 2) ^ 2 then
			return false
		end
		local a = Plan.SpinnerAngle(h, now)
		return math.abs(dx * math.sin(a) - dz * math.cos(a)) < h.L / 2 + 0.7
	end
	if ds > h.L / 2 + 0.8 then
		return false
	end
	if kind == "Mover" then
		return feet < h.H and math.abs(x - Plan.MoverX(h, now)) < h.W / 2 + 0.8
	elseif kind == "Hammer" then
		local a = Plan.HammerAngle(h, now)
		local hx, hy = h.X + math.sin(a) * HAMMER_ARM, HAMMER_PIVOT - math.cos(a) * HAMMER_ARM
		return math.abs(x - hx) < h.W / 2 + 0.6 and hy - h.H / 2 < feet + 4.6 and hy + h.H / 2 > feet
	end
	if math.abs(x - h.X) > h.W / 2 + (if kind == "Crusher" then 0.6 else 0) then
		return false
	end
	if kind == "Crusher" then
		local y = Plan.CrusherY(h, now)
		return y < feet + 4.6 and y + h.H > feet
	elseif kind == "Laser" then
		return feet < h.H and Plan.LaserState(h, now) == 2
	elseif kind == "Door" then
		return feet < h.H and not Plan.DoorOpen(h, now)
	end
	return false
end

local function hits(list: { Pad }, x: number, s: number): Pad?
	for _, p in list do
		if math.abs(x - p.X) <= p.W / 2 and math.abs(s - p.S) <= p.L / 2 then
			return p
		end
	end
	return nil
end

function Plan.OnMud(x: number, s: number): boolean
	return hits(Plan.Mud[(Plan.Locate(s))], x, s) ~= nil
end

function Plan.OnBoost(x: number, s: number): boolean
	return hits(Plan.Boost[(Plan.Locate(s))], x, s) ~= nil
end

function Plan.OnBelt(x: number, s: number): Pad?
	return hits(Plan.Belts[(Plan.Locate(s))], x, s)
end

function Plan.OnZap(x: number, s: number): boolean
	return hits(Plan.Zaps[(Plan.Locate(s))], x, s) ~= nil
end

return Plan
