-- Clapback Glove numbers, shared by server (rules) and client (prediction).
local T = {
	-- quick slap
	SlapReach = 9,
	SlapDamage = 10,
	SlapOut = 26,
	SlapUp = 9,
	ComboWindow = 1.2, -- the next slap must land within this time
	ComboHits = 3, -- this many in a row on the same target knock it over
	-- charged slap
	HoldDelay = 0.2, -- holding longer than a tap starts the charge
	MaxHold = 4, -- then the glove fizzles out
	Slack = 0.1, -- network jitter: the server is this generous with the charge time
	Recover = 0.7, -- after a charged slap
	WalkMult = 0.6,
	Slide = 0.4, -- seconds of sliding after the landing, for the void check
	-- Seconds = knocked: a bit longer than the flight, a longer one slides off the island
	-- At = seconds since the press | Out / Up = launch speed | Lunge = own step forward
	Levels = {
		{ At = 0.45, Reach = 9, Damage = 30, Out = 55, Up = 40, Seconds = 1, Power = 0.5, Lunge = 50, Color = Color3.fromRGB(110, 255, 90) },
		{ At = 0.9, Reach = 10, Damage = 45, Out = 95, Up = 65, Seconds = 1.15, Power = 0.75, Lunge = 62, Color = Color3.fromRGB(255, 200, 30) },
		{ At = 1.4, Reach = 11, Damage = 70, Out = 165, Up = 135, Seconds = 1.8, Power = 1, Lunge = 75, Color = Color3.fromRGB(255, 30, 20) },
	},
	-- let go right after level 3 starts
	PerfectWindow = 0.25,
	PerfectBoost = 1.18, -- launch speed; the core caps launches at 260
	PerfectSeconds = 0.25, -- the longer flight
	-- parry
	ParryWindow = 0.35,
	ParryMiss = 1, -- no slap and no parry for this long after a missed one
	ParryReach = 14, -- an attacker this close gets it back
	RocketReach = 13,
	-- distance shown over a home run victim
	MetersPerStud = 0.28,
	HomeRunMeters = 35,
	MaxMeters = 120,
	SplatMeters = 12,
	Color = Color3.fromRGB(255, 90, 160),
}

-- 0 (not charged) .. 3 for the seconds since the press
function T.LevelAt(seconds: number): number
	local level = 0
	for i, l in T.Levels do
		if seconds >= l.At then
			level = i
		end
	end
	return level
end

function T.IsPerfect(seconds: number): boolean
	local late = seconds - T.Levels[3].At
	return late >= 0 and late <= T.PerfectWindow
end

return T
