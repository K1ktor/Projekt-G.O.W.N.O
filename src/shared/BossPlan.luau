-- BossPlan: arena geometry and pure rules of the server boss KING CRABARAZZI, shared by BossService, UI/Boss,
-- IslandDecor/BossArena and tests/boss_test. Numbers live in Config.Boss. No Roblox services here.
-- An attack is { Kind, At, ... }, At = server time when its warning starts. It hits at At + Warn:
--   Phones { Spots = { Vector3 } }  red circles, a giant phone lands on each
--   Flash  { Dir = yaw }            camera flash in a cone in front of him
--   Flop   {}                       he jumps and lands: a shock wave runs outwards, jump over it
--   Low    { Ends = time }          battery empty: he sleeps, hits count more
-- Yaw: 0 = facing -Z, the same as CFrame.Angles(0, yaw, 0).
local Config = require(script.Parent.Config)

local Plan = {}
local B = Config.Boss

Plan.Center = Vector3.new(-92, 0, -470) -- sky platform off the south edge of the hub; Y = 0 is the hub's ground
Plan.Floor = 0.6 -- top of the platform
Plan.Radius = 72 -- playable floor
Plan.HubEdgeZ = -340
Plan.BridgeWidth = 20
Plan.Body = 17 -- he blocks this radius
Plan.BodyHeight = 24
Plan.Segments = 16 -- his body is a ring of targets, so short weapons reach one from every side
Plan.RootHeight = 3.4 -- of a target over the floor

Plan.FloorCenter = Plan.Center + Vector3.new(0, Plan.Floor, 0)

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

function Plan.Dist(at: Vector3): number
	return flat(at - Plan.Center).Magnitude
end

function Plan.Inside(at: Vector3): boolean
	local y = at.Y - Plan.Floor
	return Plan.Dist(at) <= Plan.Radius + 3 and y > -4 and y < 80
end

function Plan.Dir(yaw: number): Vector3
	return Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
end

function Plan.YawTo(at: Vector3): number
	local d = at - Plan.Center
	return math.atan2(-d.X, -d.Z)
end

-- point on the floor, angle in radians, 0 = towards the bridge
function Plan.Around(angle: number, radius: number): Vector3
	return Plan.FloorCenter + Vector3.new(math.sin(angle) * radius, 0, math.cos(angle) * radius)
end

-- where people who tap JOIN land: spread over the side of the bridge
function Plan.JoinSpot(random: number): Vector3
	return Plan.Around((random * 2 - 1) * 0.9, 58)
end

----------------------------------------------------------------------
-- Attacks: who is hit
----------------------------------------------------------------------
function Plan.PhoneCount(fighters: number, rage: boolean): number
	local P = B.Phones
	return math.clamp(math.ceil(fighters * P.PerPlayer) + (if rage then 3 else 2), P.Min, P.Max)
end

function Plan.InCircle(at: Vector3, spot: Vector3): boolean
	return flat(at - spot).Magnitude <= B.Phones.Radius and at.Y - Plan.Floor < 14
end

function Plan.InFlash(at: Vector3, yaw: number): boolean
	local d = flat(at - Plan.Center)
	if d.Magnitude > B.Flash.Range or at.Y - Plan.Floor > 30 then
		return false
	end
	return d.Magnitude < 0.1 or d.Unit:Dot(Plan.Dir(yaw)) >= math.cos(math.rad(B.Flash.HalfAngle))
end

-- radius of the shock wave, seconds after the landing
function Plan.Wave(seconds: number): number
	return Plan.Body + math.max(0, seconds) * B.Flop.Speed
end

function Plan.WaveSeconds(): number
	return (Plan.Radius + 3 - Plan.Body) / B.Flop.Speed
end

-- feet = height of the feet over the floor
function Plan.WaveHits(feet: number): boolean
	return feet < B.Flop.Height
end

----------------------------------------------------------------------
-- Hits on him
----------------------------------------------------------------------
-- Points of one hit: the time since this player's last hit, at most a bit more than the cooldown of the weapon. So a slow
-- cannon and a fast stick are worth the same per second; strong weapons add up to 40%, a blast that touches several
-- targets at once counts as one hit and faster clicking gains nothing.
function Plan.HitValue(sinceLast: number, cooldown: number, damage: number): number
	local waited = math.clamp(sinceLast, 0, math.max(0.3, cooldown * 1.3))
	return B.HitsPerSecond * waited * (1 + 0.4 * math.clamp(damage / 100, 0, 1))
end

-- index into Config.Boss.Prizes (0 = nothing)
function Plan.Prize(share: number, won: boolean): number
	local best = 0
	for i, p in B.Prizes do
		if share >= p.Share then
			best = i
		end
	end
	return if won or best <= 1 then best else best - 1
end

-- the prize as IslandGame.prize wants it, with the crate for this level
function Plan.PrizeFor(index: number, unlocked: (minLevel: number) -> boolean): any
	local p = table.clone(B.Prizes[index])
	if p.Crate then
		local row = B.Crates[1]
		for _, r in B.Crates do
			if unlocked(r.MinLevel) then
				row = r
			end
		end
		p.Crate = row[p.Crate]
	end
	return p
end

return Plan
