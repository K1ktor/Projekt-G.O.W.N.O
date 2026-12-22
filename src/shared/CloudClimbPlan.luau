-- CloudClimbPlan: pure geometry and timing of the Cloud Climb, shared by CloudClimbService, UI/CloudClimb
-- and tests/cloud_climb_test. Numbers live in Config.CloudClimb.
--
-- Local space of Plan.Origin: x = right, y = up from the island's ground, s = distance out over the void
-- (world = Origin * CFrame.new(x, y, -s)). The clouds spiral up around (0, CENTER_S) and end at its top.
local Config = require(script.Parent.Config)

local C = Config.CloudClimb

local RADIUS = 52 -- of the spiral
local CENTER_S = RADIUS + 17
local PAD_R = 8 -- checkpoint clouds
local FALL_BELOW = 12 -- studs under the lowest cloud of the stage = fell

export type Cloud = {
	Pos: Vector3, -- x, y (top surface), s
	R: number,
	Kind: string, -- "Puff" vanishes after you step on it, "Blink" comes and goes, "Rest" always there
	Stage: number,
	Phase: number, -- Blink only
}
export type Pad = { Pos: Vector3, R: number }

local Plan = {}

-- start dock: straddles the island's edge fence (2.75 high)
Plan.DockTop = 4
Plan.DockHalfX = 8
Plan.DockFrom = -10
Plan.DockTo = 8
Plan.ReturnS = -26 -- where people are put back on the island
Plan.StageCount = #C.Stages
Plan.OffsetZ = -58 -- from the island's centre line: beside the drag strip, inside the loop road
Plan.FinishR = 16

function Plan.Origin(center: Vector3, halfX: number): CFrame
	return CFrame.new(center.X - halfX, center.Y, center.Z + Plan.OffsetZ) * CFrame.Angles(0, math.pi / 2, 0)
end

function Plan.World(origin: CFrame, pos: Vector3): Vector3
	return origin * Vector3.new(pos.X, pos.Y, -pos.Z)
end

function Plan.Local(origin: CFrame, world: Vector3): Vector3
	local p = origin:PointToObjectSpace(world)
	return Vector3.new(p.X, p.Y, -p.Z)
end

local clouds: { Cloud } = {}
-- Pads[i] = where stage i starts (1 = the dock), Pads[StageCount + 1] = the finish
local pads: { Pad } = { { Pos = Vector3.new(0, Plan.DockTop, Plan.DockTo - 4), R = 4 } }

do
	local last, lastR = pads[1].Pos, pads[1].R
	local angle = 0
	local function flatDist(a: Vector3, b: Vector3): number
		return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
	end
	-- the next spot on the spiral whose edge is exactly `gap` away from the last one
	local function step(r: number, gap: number, up: number, side: number): Vector3
		local want = lastR + gap + r
		local rad = RADIUS + side
		local function at(a: number): Vector3
			return Vector3.new(math.sin(a) * rad, last.Y + up, CENTER_S - math.cos(a) * rad)
		end
		local lo, hi = angle, angle + 1
		for _ = 1, 40 do
			local mid = (lo + hi) / 2
			if flatDist(at(mid), last) < want then
				lo = mid
			else
				hi = mid
			end
		end
		angle = hi
		last, lastR = at(hi), r
		return last
	end
	for i, st in C.Stages do
		for k = 1, st.Count do
			local kind = if st.Life then "Puff" elseif k % 3 == 0 then "Rest" else "Blink"
			local pos = step(st.R, st.Gap, st.Up, if k % 2 == 0 then st.Side else -st.Side)
			table.insert(clouds, { Pos = pos, R = st.R, Kind = kind, Stage = i, Phase = (k % 3) * (st.Wave or 0) })
		end
		if i < #C.Stages then
			table.insert(pads, { Pos = step(PAD_R, st.Gap, st.Up, 0), R = PAD_R })
		else
			-- the finish sits in the middle: walk straight in from the last cloud
			local center = Vector3.new(0, last.Y + st.Up, CENTER_S)
			local n = 0
			while flatDist(last, center) - lastR - Plan.FinishR > st.Gap + 0.01 do
				n += 1
				local dist = flatDist(last, center)
				local move = math.min(lastR + st.Gap + st.R, dist - Plan.FinishR - st.Gap - st.R)
				-- too close for one more cloud: a shorter hop is fine
				move = math.max(move, st.R * 2 + 1)
				local dir = Vector3.new(center.X - last.X, 0, center.Z - last.Z).Unit
				last = last + dir * move + Vector3.new(0, st.Up, 0)
				lastR = st.R
				table.insert(clouds, { Pos = last, R = st.R, Kind = "Puff", Stage = i, Phase = 0 })
				assert(n < 10, "CloudClimbPlan: finish never reached")
			end
			table.insert(pads, { Pos = Vector3.new(0, last.Y + st.Up, CENTER_S), R = Plan.FinishR })
		end
	end
end
Plan.Clouds = clouds
Plan.Pads = pads

-- below this height (local y of the feet) a player on this stage has fallen
function Plan.FallY(stage: number): number
	local pad = pads[math.min(stage, #pads)]
	return pad.Pos.Y - FALL_BELOW
end

-- standing on (or jumping over) pad i? `feet` in local space
function Plan.OnPad(i: number, feet: Vector3): boolean
	local pad = pads[i]
	if i == 1 then
		return math.abs(feet.X) <= Plan.DockHalfX and feet.Z >= Plan.DockFrom and feet.Z <= Plan.DockTo + 1 and math.abs(feet.Y - Plan.DockTop) < 3
	end
	local dx, dz = feet.X - pad.Pos.X, feet.Z - pad.Pos.Z
	return dx * dx + dz * dz <= (pad.R + 1) ^ 2 and feet.Y > pad.Pos.Y - 1.5 and feet.Y < pad.Pos.Y + 9
end

-- studs along the clouds from pad `stage` to the next one
function Plan.StageLength(stage: number): number
	local total, last = 0, pads[stage].Pos
	for _, c in clouds do
		if c.Stage == stage then
			total += (c.Pos - last).Magnitude
			last = c.Pos
		end
	end
	return total + (pads[stage + 1].Pos - last).Magnitude - pads[stage + 1].R
end

-- nobody gets over a stage faster than this (server check against teleporting)
function Plan.MinSeconds(stage: number): number
	return Plan.StageLength(stage) / C.WalkSpeed * 0.6
end

-- Blink clouds: solid right now? + seconds until that changes. t = workspace:GetServerTimeNow()
function Plan.Blink(cloud: Cloud, t: number): (boolean, number)
	local st = C.Stages[cloud.Stage]
	local on, period = st.On :: number, (st.On + st.Off) :: number
	local at = (t - cloud.Phase) % period
	if at < on then
		return true, on - at
	end
	return false, period - at
end

return Plan
