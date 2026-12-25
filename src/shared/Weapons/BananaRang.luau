-- Banana-rang numbers + the flight, shared by server (hits) and client (the banana you see).
local T = {
	Speed = 62,
	SpeedPerStreak = 7, -- every catch in a row makes the next throw faster
	MaxStreak = 6,
	MinDistance = 16,
	Curve = 8, -- how far it swings out to the side
	Radius = 3.4,
	CatchRadius = 16, -- click while the returning banana is this close
	HandRadius = 3.5, -- it is back
	MaxFlight = 5,
	CatchCooldown = 0.25,
	Color = Color3.fromRGB(255, 220, 60),
}

-- One step of the flight. f = { Origin, Dir, Dist, Speed, Age, Pos, Back }. home = where the thrower is now.
-- cast(from, delta) -> hit?; a wall sends it back, on the way back it flies over everything.
function T.Step(f: any, dt: number, home: Vector3, cast: (Vector3, Vector3) -> any): Vector3
	f.Age += dt
	if not f.Back then
		local a = math.min(1, f.Age * f.Speed / f.Dist)
		local side = Vector3.new(-f.Dir.Z, 0, f.Dir.X)
		local to = f.Origin + f.Dir * f.Dist * a + side * math.sin(a * math.pi) * T.Curve
		if cast(f.Pos, to - f.Pos) then
			f.Back = true
		else
			f.Pos = to
			f.Back = a >= 1
		end
	else
		local d = home - f.Pos
		f.Pos += if d.Magnitude > 0.01 then d.Unit * math.min(d.Magnitude, f.Speed * dt) else Vector3.zero
	end
	return f.Pos
end

function T.New(origin: Vector3, target: Vector3, range: number, streak: number): any
	local d = target - origin
	return { Origin = origin, Dir = d.Unit, Dist = math.clamp(d.Magnitude, T.MinDistance, range), Speed = T.Speed + T.SpeedPerStreak * streak, Age = 0, Pos = origin, Back = false }
end

return T
