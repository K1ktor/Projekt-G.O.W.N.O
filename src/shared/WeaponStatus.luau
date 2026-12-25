-- What a weapon can turn a player into for a moment (numbers for server/WeaponStatus and UI/WeaponStatus).
--   Seconds / ThiefSeconds = how long (a thief with loot: shorter, they lose HP too)
--   Busy = no weapons meanwhile | BreakOnUse = using a weapon ends it | Taps = presses that free you early
--   Hide = the body is replaced by the model status_<kind>
return {
	Immunity = 3, -- seconds after an effect in which nobody can put a new one on you
	TapInterval = 0.09,
	Kinds = {
		Bubble = { Seconds = 4, ThiefSeconds = 1.6, Busy = true, Taps = 10, Rise = 10, Drift = 6, Ride = 15 },
		Chicken = { Seconds = 5, ThiefSeconds = 2.5, Busy = true, Hide = true },
		Cone = { Seconds = 10, ThiefSeconds = 0, BreakOnUse = true, Hide = true },
		Slip = { Seconds = 1.2, ThiefSeconds = 0.7, Busy = true, Speed = 46 },
		Lag = { Seconds = 3.5, ThiefSeconds = 1.8, Every = 0.7, Back = 0.5 }, -- every 0.7 s back to where they were 0.5 s ago
		Cancelled = { Seconds = 5, ThiefSeconds = 2.5, Busy = true, Hide = true },
		Flat = { Seconds = 2, ThiefSeconds = 1, Busy = true, Hide = true },
	},
}
