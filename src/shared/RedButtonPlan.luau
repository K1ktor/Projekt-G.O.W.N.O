-- RedButtonPlan: the big red DO NOT PRESS button on the hub. Place, gags, what the sign says, all numbers.
-- Free joke: no cash, no Fame, no rewards, and only people standing next to it are part of a gag.
-- Model: server/IslandDecor/RedButton (placed by HubDecor). Server: RedButtonService. Gags are drawn by client/RedButton.client.
local Plan = {
	Tag = "RedButton", -- the machine
	X = 67, Y = 0.5, Z = 50, Yaw = 90, Radius = 8, -- on the plaza next to the spawn; the front (local -Z) looks at the spawn

	-- in the space of the machine (Plan.CFrame)
	Button = Vector3.new(0, 2.7, -4.6),
	Sink = 0.9, -- how deep the button goes
	Hatch = Vector3.new(0, 6.2, -0.6), -- the glove and the flag come out here
	Bin = Vector3.new(6.4, 0, -4.4), -- the guard lives here
	Spot = Vector3.new(0, 0, -9), -- middle of the crowd

	Reach = 14, -- this close to Spot = part of the gag
	PressReach = 9,
	Rest = 3, -- s between the end of a gag and the next press
	BystanderRest = 30, -- s before somebody else's press moves the same person again
	QuietAfter = 120, -- s without a press: the sign gets bored
	QuietEvery = 40,
	FinaleEvery = 25, -- every so many presses: everything at once
	MaxText = 46,

	-- how the own character is moved (client). Sideways it is held in place in the air, except by the glove, which only
	-- throws towards the spawn: nobody lands in a base
	Glove = { At = 0.55, Reach = 13, Half = 4.5, Out = 52, Up = 42, Down = 1.1 },
	Trapdoor = { At = 0.5, Height = 34 },
	Balloon = { Rise = 7, Time = 3 },
	Foot = { At = 1.1, Hop = 42, Spot = Vector3.new(0, 0, -19) },
}

export type Gag = { Id: string, Time: number, Moves: boolean?, Lines: { { any } } }

-- Lines = { second, text on the sign }. Moves = it throws people around.
Plan.Gags = {
	{ Id = "glove", Time = 3, Moves = true, Lines = { { 0, "I WARNED YOU." }, { 1.1, "HIGH FIVE!" } } },
	{ Id = "nothing", Time = 7, Lines = { { 0, "" }, { 2.5, "..." }, { 4.5, "WHAT DID YOU EXPECT?" } } },
	{ Id = "ducks", Time = 6, Lines = { { 0, "WEATHER UPDATE: DUCKS" }, { 3.4, "ONE BIG DUCK COMING" } } },
	{ Id = "guard", Time = 8.5, Lines = { { 0, "SECURITY!!!" }, { 2, "NOW YOU'VE DONE IT" } } },
	{ Id = "trapdoor", Time = 3.5, Moves = true, Lines = { { 0, "MIND THE GAP" }, { 1.2, "WRONG WAY. SORRY." } } },
	{ Id = "prize", Time = 7, Lines = { { 0, "YOU ARE VISITOR NO. 1,000,000!" }, { 2.2, "YOUR PRIZE..." }, { 3.6, "A POTATO. NO REFUNDS." } } },
	{ Id = "balloon", Time = 5, Moves = true, Lines = { { 0, "FREE BALLOONS!" }, { 3, "THEY WERE CHEAP ONES." } } },
	{ Id = "countdown", Time = 8, Lines = { { 0, "SELF-DESTRUCT IN 5" }, { 1, "4" }, { 2, "3" }, { 3, "2" }, { 4, "1" }, { 5, "1 AND A HALF" }, { 6.2, "OUT OF BOMBS. HERE IS A FLAG." } } },
	{ Id = "foot", Time = 4, Moves = true, Lines = { { 0, "LOOK UP." }, { 1.3, "THAT WAS MY GOOD FOOT" } } },
	{ Id = "legs", Time = 6, Lines = { { 0, "HEY! COME BACK HERE!" }, { 4.8, "GOOD BUTTON. STAY." } } },
} :: { Gag }
Plan.Finale = { Id = "finale", Time = 8, Moves = true, Lines = { { 0, "OK. YOU WANT IT ALL?" }, { 1.5, "HAVE IT ALL!" }, { 6, "I NEED A VACATION." } } } :: Gag

Plan.First = "DO NOT PRESS"

-- after press number Min exactly
Plan.Milestones = {
	[1] = "I SAID: DO NOT PRESS",
	[2] = "SERIOUSLY. STOP.",
	[3] = "CAN YOU READ?",
	[4] = "THE SIGN IS NOT A DARE",
	[5] = "THIS IS NOT A TOY",
	[10] = "TEN TIMES. TEN.",
	[25] = "25. I'M CALLING MY LAWYER.",
	[50] = "50 TIMES. ARE YOU OK?",
	[69] = "YES, I SEE THE NUMBER. STOP IT.",
	[75] = "IT'S NOT EVEN PLUGGED IN",
	[100] = "100! FINE. WE'RE FRIENDS NOW.",
	[150] = "MY THERAPIST KNOWS YOUR NAME",
	[200] = "I USED TO BE A STOP SIGN...",
	[250] = "250. THE BUTTON WANTS A RAISE.",
	[500] = "500. GO OUTSIDE. ANY OUTSIDE.",
}

-- all other presses
Plan.After = {
	"DO NOT PRESS AGAIN",
	"WHAT PART OF DO NOT?",
	"I'M TELLING YOUR MOM",
	"HANDS IN YOUR POCKETS. NOW.",
	"THIS IS WHY WE CAN'T HAVE NICE THINGS",
	"STEP AWAY FROM THE BUTTON",
	"PLEASE PRESS SOMETHING ELSE",
	"THE BUTTON IS TIRED",
	"NOTHING GOOD HAPPENS HERE",
	"OK, WHO DID THAT?",
	"I'M NOT ANGRY. JUST DISAPPOINTED.",
	"GO PRESS YOUR OWN BUTTON",
	"READ. THE. SIGN.",
	"WET PAINT! (NOT REALLY. BUT STOP.)",
	"THE NEXT ONE IS WORSE",
}

-- nobody pressed it for a while
Plan.Quiet = {
	"IT'S QUIET. TOO QUIET.",
	"YOU MISS IT, DON'T YOU?",
	"THANK YOU FOR NOT PRESSING",
	"STILL HERE. STILL RED.",
	"DON'T EVEN THINK ABOUT IT",
	"SO... NOBODY? AT ALL?",
	"IT'S VERY SHINY. BUT NO.",
}

Plan.StreakEvery = 5 -- the same person this many times in a row
Plan.Streak = "{name}, WE NEED TO TALK"
Plan.StreakLong = "YOU. YES, YOU. WE NEED TO TALK."

-- the guard says one Start, one Middle and one End
Plan.Guard = {
	Start = { "HEY! Who pressed it?!", "Freeze! Hands off the button!", "I was having LUNCH in here!", "Not again. NOT AGAIN." },
	Middle = {
		"Do you know what this button does? Me neither!",
		"One job, kid. Not pressing. ONE job.",
		"I trained six weeks for this. In a bin.",
		"That's a fine of one million fake dollars.",
		"My report will have the word 'silly' in it.",
	},
	End = { "I'm watching you. From the bin.", "Next time I call my mom.", "Move along. Slowly. Slower.", "Good day. I said GOOD DAY!" },
}
Plan.GuardAt = { 0.9, 3.2, 6 } -- s of the three lines

function Plan.CFrame(): CFrame
	return CFrame.new(Plan.X, Plan.Y, Plan.Z) * CFrame.Angles(0, math.rad(Plan.Yaw), 0)
end

function Plan.Center(): Vector3
	return (Plan.CFrame() * CFrame.new(Plan.Spot)).Position
end

-- in the crowd in front of the machine
function Plan.Near(pos: Vector3): boolean
	local d = pos - Plan.Center()
	return Vector3.new(d.X, 0, d.Z).Magnitude <= Plan.Reach and math.abs(d.Y) < 12
end

-- in front of the hatch. rel = position in the space of the machine
function Plan.InGlove(rel: Vector3): boolean
	return math.abs(rel.X) < Plan.Glove.Half and rel.Z < -0.5 and rel.Z > Plan.Hatch.Z - Plan.Glove.Reach - 1 and rel.Y < 11
end

-- Next gag: a shuffled bag, so everything comes up before anything repeats. roll(n) = random 1..n
function Plan.Next(bag: { Gag }, count: number, last: string?, roll: (number) -> number): Gag
	if count % Plan.FinaleEvery == 0 then
		return Plan.Finale
	end
	if #bag == 0 then
		for _, g in Plan.Gags do
			table.insert(bag, g)
		end
	end
	local i = roll(#bag)
	if bag[i].Id == last and #bag > 1 then
		i = i % #bag + 1
	end
	return table.remove(bag, i) :: Gag
end

-- any line but the one that is up now
function Plan.Pick(list: { string }, now: string, roll: (number) -> number): string
	local i = roll(#list)
	return if list[i] == now then list[i % #list + 1] else list[i]
end

-- what the sign says once a gag is over
function Plan.Verdict(count: number, streak: number, name: string, now: string, roll: (number) -> number): string
	if Plan.Milestones[count] then
		return Plan.Milestones[count]
	elseif streak > 0 and streak % Plan.StreakEvery == 0 then
		local text = Plan.Streak:gsub("{name}", function()
			return name
		end)
		return if #text <= Plan.MaxText then text else Plan.StreakLong
	end
	return Plan.Pick(Plan.After, now, roll)
end

return Plan
