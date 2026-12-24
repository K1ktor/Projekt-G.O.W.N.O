-- Clout Vacuum numbers, shared by server (rules) and client (prediction).
local T = {
	Range = 26,
	ConeCos = math.cos(math.rad(30)),
	ConeTan = math.tan(math.rad(30)),
	TapTime = 0.2, -- a shorter press only shoots, nothing is sucked in yet
	SendEvery = 0.125, -- the client repeats "Suck" with its aim
	AimTimeout = 1, -- no "Suck" for this long = let go

	TankSize = 3,
	GrabEvery = 0.35,
	GroundJunkAfter = 0.8, -- nothing to grab: junk pops out of the ground
	PropRespawn = 20,
	MaxBorrowed = 40, -- props missing from the map at once, whole server
	BarrelRespawn = 30,

	TugEvery = 0.2,
	TugFar = 9, -- studs/s added per tug at the end of the cone / at the nozzle
	TugNear = 22,
	TugMax = 30,
	SwallowRange = 7, -- victim to shooter
	SwallowAfter = 0.45, -- sucking this long before somebody can go in
	HoldTime = 0.8,
	VictimRest = 4,
	SpitSpeed = 95,

	ShotSpeed = 130,
	ShotGravity = 60,
	ShotLift = 8,
	ShotLife = 2.5,
	HitRadius = 3.5,
	BlastRadius = 14,
	BlastDamage = 75,
	PuffRange = 11,

	Recoil = 30,
	RecoilUp = 42, -- shooting straight down
	FullSlow = 0.85,
	Color = Color3.fromRGB(255, 150, 40),
}

T.Items = {
	barrel = { Model = "vacuum_barrel", Color = Color3.fromRGB(255, 60, 45), Pitch = 0.6 },
	rocket = { Model = "drama_rocket_shell", Color = Color3.fromRGB(255, 70, 190), Pitch = 0.8 },
	duck = { Model = "vacuum_duck", Color = Color3.fromRGB(255, 220, 40), Pitch = 1.7 },
	cone = { Model = "vacuum_cone", Color = Color3.fromRGB(255, 130, 30), Pitch = 1.1 },
	ringlight = { Model = "vacuum_ringlight", Color = Color3.fromRGB(120, 235, 255), Pitch = 1.35 },
}
T.Junk = { "duck", "cone", "ringlight" }

-- A camera behind you looks down, so the suction never points steeper than this into the ground.
function T.SuckDir(dir: Vector3): Vector3
	return Vector3.new(dir.X, math.max(dir.Y, -0.3), dir.Z).Unit
end

function T.InCone(from: Vector3, dir: Vector3, point: Vector3): boolean
	local d = point - from
	local len = d.Magnitude
	return len <= T.Range and (len < 0.1 or d:Dot(dir) >= len * T.ConeCos)
end

function T.ShotVelocity(dir: Vector3): Vector3
	return dir * T.ShotSpeed + Vector3.new(0, T.ShotLift, 0)
end

return T
