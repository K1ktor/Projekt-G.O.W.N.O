-- HubToysPlan: numbers + maths of the hub toys (trampolines, giant ball, silly seats). Free props: no score, no rewards.
-- Models: server/IslandDecor/HubToys (placed by HubDecor). Server: HubToyService. Own character: client/HubToys.client.
local Plan = {
	TrampolineTag = "HubTrampoline", -- model, attributes Radius + Power
	SeatTag = "HubToySeat", -- Seat; attribute Launch (counter) throws out whoever sits on it with velocity Throw
	Reach = 14, -- on / above a toy: this close to its middle

	-- X, Z, mat radius, first bounce speed (sorted small -> big)
	Trampolines = {
		{ X = 50, Z = -300, Radius = 4, Power = 75 },
		{ X = 66, Z = -312, Radius = 5, Power = 88 },
		{ X = 82, Z = -298, Radius = 6, Power = 100 },
	},
	MatTop = 0.9, -- low enough to walk onto
	ChainBonus = 8, -- per bounce in a row
	ChainMax = 4,
	LowBounce = 50, -- carrying a stolen influencer or the Swelling Crate: a normal jump, no escape tool

	Throne = { X = 124, Z = -304, Steps = 3, Step = 0.6, Throw = Vector3.new(0, 140, 0) },
	Chair = { X = 138, Z = -298, Time = 5, MinSpin = 2, MaxSpin = 20, Out = 40, Up = 60 },
	Couch = { X = 147, Z = -312, Throw = Vector3.new(0, 80, 0) },
	Sign = { X = 66, Z = -327 },
	SeatRest = 3, -- a seat takes nobody for this long after a throw

	Ball = {
		Diameter = 12,
		Home = Vector3.new(108, 0, -297), -- ground point
		Drop = 10, -- comes back falling from this height
		-- the south strip of the hub: loop road + the grass behind it. No plots, spawn, boulevard or cross streets in it.
		MinX = -140, MaxX = 340, MinZ = -342, MaxZ = -238, MinY = -4,
		RoadZ = -276, -- further north = on the loop road
		Near = 20, -- lying this close to home is fine
		Moved = 4, -- less than this = did not move
		IdleRoad = 6, -- seconds without moving before it goes home
		IdleGrass = 20,
	},

	-- after a toy threw somebody they can't come down inside somebody else's base
	GuardTime = 2.5,
	GuardHeight = 7, -- lower than this = walked in normally
}

-- upward speed of a trampoline bounce. fall = speed of the landing (>= 0), active = moving or holding jump
function Plan.Bounce(power: number, chain: number, fall: number, active: boolean, low: boolean): number
	local full = if low then Plan.LowBounce else power + math.min(chain, Plan.ChainMax) * Plan.ChainBonus
	if active then
		return full
	end
	local rest = math.min(full, fall * 0.7) -- doing nothing: every bounce is lower, then you stand
	return if rest < 18 then 0 else rest
end

export type BallTrip = { At: Vector3, Since: number }

-- true when the ball has to go home. trip remembers where it last lay still
function Plan.BallLost(trip: BallTrip, pos: Vector3, now: number): boolean
	local B = Plan.Ball
	if pos.X < B.MinX or pos.X > B.MaxX or pos.Z < B.MinZ or pos.Z > B.MaxZ or pos.Y < B.MinY then
		return true
	end
	if (pos - trip.At).Magnitude > B.Moved then
		trip.At, trip.Since = pos, now
		return false
	end
	if Vector3.new(pos.X - B.Home.X, 0, pos.Z - B.Home.Z).Magnitude < B.Near then
		return false
	end
	return now - trip.Since > (if pos.Z > B.RoadZ then B.IdleRoad else B.IdleGrass)
end

return Plan
