--!strict
-- ViralRunPlan: pure geometry + timing of the Viral Run track, shared by the server
-- (ViralRunService builds and referees it) and the client (ViralRun.client draws the hater wave,
-- moves the sliding blocks, applies mud/boost). No Instances here, so it can run in plain Luau
-- (tests/viral_run_test.luau).
--
-- Track coordinates: x = sideways (-HalfWidth..HalfWidth), s = distance from the start line.
-- Stage i = [StageStart(i), StageStart(i) + StageLen), then its safe zone (SafeLen long).
local Config = require(script.Parent.Config)

local Plan = {}

Plan.HalfWidth = 32
Plan.StageLen = 160
Plan.SafeLen = 30
Plan.LobbyDepth = 180 -- south edge of the island -> start line
Plan.EndMargin = 80 -- behind the last safe zone (finale stage)
Plan.Count = #Config.ViralRun.Stages
Plan.Pitch = Plan.StageLen + Plan.SafeLen
Plan.Length = Plan.Pitch * Plan.Count
Plan.IslandLength = Plan.LobbyDepth + Plan.Length + Plan.EndMargin
Plan.ExitX = -22 -- EXIT portal in every safe zone
Plan.WaveBack = 4 -- the wave starts this far behind the stage start

export type Box = { Kind: string, X: number, S: number, W: number, H: number, L: number, Amp: number?, Period: number?, Phase: number? }
export type Pad = { X: number, S: number, W: number, L: number }

function Plan.StageStart(i: number): number
	return (i - 1) * Plan.Pitch
end

-- which stage an s belongs to, and whether it is that stage's safe zone
function Plan.Locate(s: number): (number, boolean)
	local i = math.clamp(math.floor(s / Plan.Pitch) + 1, 1, Plan.Count)
	return i, s - Plan.StageStart(i) >= Plan.StageLen
end

function Plan.RunSpeed(level: number, baseBonus: number?): number
	local c = Config.ViralRun
	return math.min(c.SpeedMax, c.SpeedBase + c.SpeedPerLevel * level + c.SpeedFromBase * (baseBonus or 0))
end

-- Front of the hater wave of stage i. t0 = server time when the runner entered the stage.
-- nil while the head start is still running (nobody can be caught yet).
function Plan.WaveAt(i: number, t0: number, now: number): number?
	local st = Config.ViralRun.Stages[i]
	local t = now - t0 - st.HeadStart
	if t < 0 then
		return nil
	end
	local s0 = Plan.StageStart(i)
	return math.min(s0 - Plan.WaveBack + st.WaveSpeed * t, s0 + Plan.StageLen - 1)
end

----------------------------------------------------------------------
-- Obstacles: four rows per stage at ROWS, mud / boost pads and loot between them.
----------------------------------------------------------------------
local ROWS = { 32, 64, 96, 128 }

-- "hurdle" = low wall, jump over it | {gates} = tall wall with gaps (centres, gap width)
-- "pillars" = posts | {mover} = sliding blocks (count, seconds per cycle)
local LAYOUT: { any } = {
	{ Rows = { "hurdle", { Gaps = { -14, 14 }, Gap = 18 }, "hurdle", "pillars" }, Boost = { { 80, 0 } } },
	{ Rows = { { Gaps = { 0 }, Gap = 20 }, "hurdle", "pillars", { Gaps = { -18, 18 }, Gap = 16 } }, Mud = { { 48, 10, 28, 14 }, { 80, -14, 30, 14 }, { 112, -10, 30, 12 } } },
	{ Rows = { { Movers = 2, Period = 3.6 }, { Gaps = { -20 }, Gap = 16 }, { Movers = 2, Period = 3.4 }, { Gaps = { 20 }, Gap = 16 } }, Boost = { { 80, -20 } } },
	{ Rows = { "pillars", { Movers = 2, Period = 3.2 }, "hurdle", { Gaps = { 0 }, Gap = 14 } }, Mud = { { 80, 14, 34, 14 } }, Boost = { { 48, 16 } } },
	{ Rows = { { Gaps = { -20, 20 }, Gap = 14 }, "hurdle", { Movers = 3, Period = 3.4 }, { Gaps = { 0 }, Gap = 14 } }, Mud = { { 80, 0, 40, 12 } }, Boost = { { 48, 20 } } },
	{ Rows = { { Gaps = { 20 }, Gap = 14 }, { Movers = 2, Period = 3 }, { Gaps = { -20 }, Gap = 14 }, "hurdle" }, Mud = { { 112, -10, 34, 14 } }, Boost = { { 48, 20 } } },
	{ Rows = { { Movers = 3, Period = 3.2 }, "pillars", { Movers = 3, Period = 3 }, { Gaps = { 22 }, Gap = 13 } }, Mud = { { 48, 12, 32, 12 } }, Boost = { { 80, -8 } } },
	{ Rows = { "hurdle", { Gaps = { -22 }, Gap = 13 }, { Movers = 3, Period = 2.8 }, { Gaps = { 22 }, Gap = 13 } }, Mud = { { 112, -8, 36, 12 } }, Boost = { { 80, -10 } } },
	{ Rows = { { Gaps = { 22 }, Gap = 13 }, { Movers = 3, Period = 2.8 }, { Gaps = { -8 }, Gap = 14 }, { Movers = 3, Period = 2.6 } }, Mud = { { 48, 12, 34, 12 }, { 80, 14, 32, 12 } }, Boost = { { 112, -20 } } },
	{ Rows = { { Movers = 3, Period = 2.6 }, { Gaps = { -22 }, Gap = 12 }, { Movers = 3, Period = 2.4 }, { Gaps = { 0 }, Gap = 12 } }, Mud = { { 48, 12, 32, 12 }, { 112, -10, 32, 12 } }, Boost = { { 80, -14 } } },
}

local function buildBoxes(i: number): { Box }
	local out: { Box } = {}
	local s0 = Plan.StageStart(i)
	local hw = Plan.HalfWidth
	for k, row in LAYOUT[i].Rows do
		local s = s0 + ROWS[k]
		if row == "hurdle" then
			table.insert(out, { Kind = "Hurdle", X = 0, S = s, W = hw * 2, H = 3, L = 1.6 })
		elseif row == "pillars" then
			for x = -26, 26, 13 do
				table.insert(out, { Kind = "Pillar", X = x, S = s, W = 5, H = 13, L = 5 })
			end
		elseif row.Movers then
			local n = row.Movers
			local w = if n == 2 then 14 else 12
			local gap = if n == 2 then 32 else 21
			for m = 1, n do
				table.insert(out, {
					Kind = "Mover", X = (m - (n + 1) / 2) * gap, S = s, W = w, H = 9, L = 4,
					Amp = if n == 2 then 9 else 5, Period = row.Period, Phase = k * 1.7 + (if n == 2 then 0 else m * 0.6),
				})
			end
		else
			-- wall pieces between the gaps
			local from = -hw
			local gaps = table.clone(row.Gaps)
			table.sort(gaps)
			for _, g in gaps do
				local a = g - row.Gap / 2
				if a - from > 0.5 then
					table.insert(out, { Kind = "Wall", X = (from + a) / 2, S = s, W = a - from, H = 13, L = 2 })
				end
				from = g + row.Gap / 2
			end
			if hw - from > 0.5 then
				table.insert(out, { Kind = "Wall", X = (from + hw) / 2, S = s, W = hw - from, H = 13, L = 2 })
			end
		end
	end
	return out
end

local function pads(list: { any }?, i: number, w: number?, l: number?): { Pad }
	local out: { Pad } = {}
	for _, p in list or {} do
		table.insert(out, { S = Plan.StageStart(i) + p[1], X = p[2], W = p[3] or w, L = p[4] or l })
	end
	return out
end

Plan.Boxes = {} :: { { Box } }
Plan.Mud = {} :: { { Pad } }
Plan.Boost = {} :: { { Pad } }
for i = 1, Plan.Count do
	Plan.Boxes[i] = buildBoxes(i)
	Plan.Mud[i] = pads(LAYOUT[i].Mud, i)
	Plan.Boost[i] = pads(LAYOUT[i].Boost, i, 12, 9)
end

-- loot spots per stage (off the fast line, so grabbing costs time)
Plan.LootSpots = {
	{ X = -24, S = 48, Kind = "Crate" },
	{ X = 24, S = 112, Kind = "Crate" },
	{ X = -18, S = 146, Kind = "Influencer" },
}

function Plan.MoverX(b: Box, now: number): number
	return b.X + (b.Amp or 0) * math.sin((now % ((b.Period or 1) * 1000)) / (b.Period or 1) * math.pi * 2 + (b.Phase or 0))
end

local function hits(list: { Pad }, x: number, s: number): boolean
	for _, p in list do
		if math.abs(x - p.X) <= p.W / 2 and math.abs(s - p.S) <= p.L / 2 then
			return true
		end
	end
	return false
end

function Plan.OnMud(x: number, s: number): boolean
	return hits(Plan.Mud[(Plan.Locate(s))], x, s)
end

function Plan.OnBoost(x: number, s: number): boolean
	return hits(Plan.Boost[(Plan.Locate(s))], x, s)
end

return Plan
