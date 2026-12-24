-- Dance Challenge numbers + pure maths, shared by server (rules) and client (prediction, beat ring).
-- Times named At / now are workspace:GetServerTimeNow(), the only clock both sides share.
local T = {
	Hand = Vector3.new(0, 1.5, 0), -- the ball starts here, seen from the root
	Gravity = 90,
	Dt = 1 / 20, -- seconds between two points of the flight path
	MaxFlight = 4,
	Bounce = 0.55, -- speed kept after hitting a wall
	BallRadius = 1,

	Fuse = 0.7, -- after landing
	Radius = 16,
	Hover = 6,
	Seconds = 3, -- dance
	MinSeconds = 1.2,
	Immunity = 4, -- after a dance

	FirstBeat = 0.6,
	Beat = 0.5,
	Good = { Window = 0.18, Cut = 0.35 },
	Perfect = { Window = 0.07, Cut = 0.6 },
	Latency = 0.5, -- how old a tap may be when it reaches the server

	Dances = 3,
	Color = Color3.fromRGB(255, 80, 220),
}

-- The whole flight at once: points every T.Dt seconds, and where the ball lands (nil = it fell into the void).
-- cast(from, delta) -> RaycastResult?
function T.Path(from: Vector3, target: Vector3, range: number, cast: (Vector3, Vector3) -> any): ({ Vector3 }, Vector3?)
	local d = target - from
	if d.Magnitude > range then
		d = d.Unit * range
	end
	local time = math.clamp(0.35 + d.Magnitude / 75, 0.45, 1.3)
	local g = Vector3.new(0, -T.Gravity, 0)
	local pos, v = from, d / time - g * time / 2
	local points = { pos }
	for _ = 1, T.MaxFlight / T.Dt do
		local delta = v * T.Dt + g * T.Dt * T.Dt / 2
		local hit = cast(pos, delta)
		v += g * T.Dt
		if hit and hit.Normal.Y > 0.6 then
			table.insert(points, hit.Position + Vector3.new(0, T.BallRadius, 0))
			return points, hit.Position
		elseif hit then
			pos = hit.Position + hit.Normal * 0.3
			v = (v - hit.Normal * 2 * v:Dot(hit.Normal)) * T.Bounce
		else
			pos += delta
		end
		table.insert(points, pos)
	end
	return points, nil
end

function T.Along(points: { Vector3 }, seconds: number): Vector3
	local i = math.clamp(seconds / T.Dt, 0, #points - 1)
	local a = math.floor(i)
	return points[a + 1]:Lerp(points[math.min(a + 2, #points)], i - a)
end

function T.BeatTime(at: number, beat: number): number
	return at + T.FirstBeat + (beat - 1) * T.Beat
end

-- A tap at time t belongs to the nearest beat; every beat takes one tap.
-- Returns that beat (nil = too early or already used) and the entry (T.Good / T.Perfect), nil = missed.
function T.Judge(at: number, lastBeat: number, t: number): (number?, any?)
	local beat = math.round((t - at - T.FirstBeat) / T.Beat) + 1
	if beat < 1 or beat <= lastBeat then
		return nil, nil
	end
	local off = math.abs(t - T.BeatTime(at, beat))
	return beat, if off <= T.Perfect.Window then T.Perfect elseif off <= T.Good.Window then T.Good else nil
end

function T.Shorten(at: number, endAt: number, cut: number): number
	return math.min(endAt, math.max(at + T.MinSeconds, endAt - cut))
end

return T
