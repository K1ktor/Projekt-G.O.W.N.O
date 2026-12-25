-- WasherPlan: pure rules of the server boss BARON SPINCYCLE, a giant washing machine that eats socks. Shared by
-- server/Bosses/Washer, client/Bosses/Washer and tests/boss_washer_test. Arena: Shared/BossPlan, numbers: Config.BossWasher.
-- An attack is { Kind, At, ... }, At = server time when its warning starts, it works from At + Warn:
--   Spin { From, Dir, Speed, Ends }        water jets turn around him like the hands of a clock, jump over them
--   Hop  { From, To }                      he jumps to another place
--   Suck { From, Pull, Ends }              everybody is pulled to him, then he burps
--   Line { Dir, Speed, Gaps = { a, b } }   a clothesline sweeps the arena, get through one of two gaps
--   Open { Ends }                          full of socks: the door is open, now hits count
--   Eat  { Who, Look } / Shut {}           for the eyes only
-- He turns the same way as the crab: yaw 0 = facing -Z.
local Arena = require(script.Parent.BossPlan)
local Config = require(script.Parent.Config)

local Plan = {}
local W = Config.BossWasher

Plan.Body = 14 -- he blocks this radius around his place
Plan.BodyHeight = 30
Plan.Segments = 14
Plan.RootHeight = Arena.RootHeight
Plan.LineFrom = -(Arena.Radius + 6)
Plan.LineLength = 2 * (Arena.Radius + 6)
Plan.SockLooks = 5

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

function Plan.Dist(at: Vector3, from: Vector3): number
	return flat(at - from).Magnitude
end

-- socks he needs to choke
function Plan.Need(fighters: number): number
	return math.min(W.SocksMax, W.SocksBase + math.ceil(fighters * W.SocksPerPlayer))
end

function Plan.CanStuff(at: Vector3, from: Vector3): boolean
	return Plan.Dist(at, from) <= Plan.Body + W.StuffReach and at.Y - Arena.Floor < 20
end

----------------------------------------------------------------------
-- Spin: `seconds` after the jets started
----------------------------------------------------------------------
function Plan.JetDir(attack: any, arm: number, seconds: number): Vector3
	return Arena.Dir(attack.Dir + arm / W.Spin.Arms * math.pi * 2 + attack.Speed * seconds)
end

-- feet = height of the feet over the floor
function Plan.InJet(at: Vector3, feet: number, attack: any, seconds: number): boolean
	local d = flat(at - attack.From)
	if feet >= W.Spin.Height or d.Magnitude < Plan.Body or d.Magnitude > W.Spin.Reach then
		return false
	end
	for arm = 1, W.Spin.Arms do
		local dir = Plan.JetDir(attack, arm, seconds)
		local along = d:Dot(dir)
		if along > 0 and (d - dir * along).Magnitude <= W.Spin.Half then
			return true
		end
	end
	return false
end

----------------------------------------------------------------------
-- Hop: where to, never on the people who just join, never where he stands
----------------------------------------------------------------------
function Plan.HopTo(from: Vector3, wish: Vector3): Vector3
	local d = flat(wish - Arena.Center)
	if d.Magnitude > W.Hop.Away then
		d = d.Unit * W.Hop.Away
	end
	local to = Arena.FloorCenter + d
	if Plan.Dist(to, from) < 18 then -- too close to be a jump: over the middle to the other side
		local back = flat(Arena.FloorCenter - from)
		to = Arena.FloorCenter + (if back.Magnitude > 1 then back.Unit else Vector3.xAxis) * W.Hop.Away * 0.6
	end
	return to
end

----------------------------------------------------------------------
-- Line: a wall of wet laundry along `side`, moving along `dir`
----------------------------------------------------------------------
function Plan.LineSide(yaw: number): Vector3
	local dir = Arena.Dir(yaw)
	return Vector3.new(-dir.Z, 0, dir.X)
end

-- how far it is along dir, `seconds` after it started
function Plan.LineAt(attack: any, seconds: number): number
	return Plan.LineFrom + math.max(0, seconds) * attack.Speed
end

function Plan.LineSeconds(attack: any): number
	return Plan.LineLength / attack.Speed
end

function Plan.InGap(attack: any, at: Vector3): boolean
	local side = flat(at - Arena.Center):Dot(Plan.LineSide(attack.Dir))
	for _, gap in attack.Gaps do
		if math.abs(side - gap) <= W.Line.Gap then
			return true
		end
	end
	return false
end

-- two gaps, one on each side of him, so he never stands in one. random = two numbers 0..1
function Plan.Gaps(yaw: number, from: Vector3, r1: number, r2: number): { number }
	local him = flat(from - Arena.Center):Dot(Plan.LineSide(yaw))
	local free = Plan.Body + W.Line.Gap + 2
	local edge = 48
	local left, right = him - free, him + free
	if left < -edge then -- no room between him and the rail: both on the other side
		return { right + r1 * 6, edge - r2 * 6 }
	elseif right > edge then
		return { -edge + r2 * 6, left - r1 * 6 }
	end
	return { left + r1 * (-edge - left), right + r2 * (edge - right) }
end

return Plan
