--!nonstrict
-- NewYear: when it is midnight where, and the big fireworks show over the hub.
-- It is New Year somewhere every full hour from 10:00 UTC on December 31 to 12:00 UTC on January 1, so everybody who
-- plays that day sees a countdown and a show, whatever their time zone. It comes back every year by itself.
-- The show is one list of shots made from the year: the server only says when it starts (NewYearService), every client
-- draws the same one (UI/NewYear).
local Fireworks = require(script.Parent.Fireworks)

local NewYear = {}

NewYear.Enabled = true
NewYear.Notice = 600 -- s before midnight: the pill with the countdown
NewYear.Call = 60 -- s before midnight: the banner and the big card
NewYear.Seconds = 46 -- length of the show
NewYear.Center = Vector3.new(0, 135, 40) -- over the plaza of the hub
NewYear.Seen = 1700 -- studs from the hub: people further away only get the countdown
-- the present, once a year, for everybody who is in the game at a midnight
NewYear.Gift = { pop = 5, heart = 1, smile = 1, party = 1 } :: { [string]: number }

-- hours ahead of UTC in winter
NewYear.Places = {
	{ 14, "Kiritimati" }, { 13, "Auckland" }, { 12, "Fiji" }, { 11, "Sydney" }, { 10, "Brisbane" }, { 9, "Tokyo" }, { 8, "Manila" },
	{ 7, "Bangkok" }, { 6, "Dhaka" }, { 5, "Karachi" }, { 4, "Dubai" }, { 3, "Istanbul" }, { 2, "Athens" }, { 1, "Warsaw" },
	{ 0, "London" }, { -1, "Cape Verde" }, { -2, "Nuuk" }, { -3, "Rio" }, { -4, "Santo Domingo" }, { -5, "New York" },
	{ -6, "Mexico City" }, { -7, "Denver" }, { -8, "Los Angeles" }, { -9, "Anchorage" }, { -10, "Honolulu" }, { -11, "Pago Pago" },
	{ -12, "Baker Island" },
} :: { { any } }

-- January 1, 00:00 UTC
local function startOf(year: number): number
	return (365 * (year - 1970) + (year - 1969) // 4 - (year - 1901) // 100 + (year - 1601) // 400) * 86400
end

-- the midnight whose show is on now, or the next one. now = unix time
function NewYear.Next(now: number): { At: number, Year: number, Place: string }
	local guess = 1970 + now // 31556952
	for year = guess, guess + 2 do
		for _, place in NewYear.Places do
			local at = startOf(year) - place[1] * 3600
			if now < at + NewYear.Seconds then
				return { At = at, Year = year, Place = place[2] }
			end
		end
	end
	error("NewYear.Next")
end

export type Shot = { T: number, Shape: string, Color: Color3, At: Vector3, R: number, Text: string?, Extra: boolean? }

-- T = s after midnight
function NewYear.Show(year: number): { Shot }
	local out: { Shot } = {}
	local seed = year * 7919 % 2147483647
	local function random(from: number, to: number): number
		seed = seed * 48271 % 2147483647
		return from + (to - from) * seed / 2147483647
	end
	local colors = Fireworks.Colors
	local function color(): Color3
		return colors[math.floor(random(1, #colors + 0.999))]
	end
	local function add(t: number, shape: string, c: Color3, x: number, y: number, z: number, r: number, extra: boolean?, text: string?)
		table.insert(out, { T = t, Shape = shape, Color = c, At = NewYear.Center + Vector3.new(x, y, z), R = r, Extra = extra, Text = text })
	end
	local gold, pink = colors[2], colors[5]

	-- midnight: the year itself
	add(0, "Text", gold, 0, 20, 0, 30, false, tostring(year))
	add(0, "Willow", gold, -170, 0, 0, 34)
	add(0, "Willow", gold, 170, 0, 0, 34)

	-- left, middle, right, with a picture every few shots
	local pictures = { "Heart", "Star", "Smile", "Cat", "Crown", "Ring" }
	local t, i = 3, 0
	while t < 35 do
		i += 1
		local x = ((i % 3) - 1) * 150 + random(-50, 50)
		if i % 5 == 0 then
			add(t, pictures[(i // 5 - 1) % #pictures + 1], color(), x * 0.5, random(10, 30), random(-30, 30), random(28, 34))
			t += 1.1
		else
			add(t, if i % 4 == 0 then "Willow" else "Ball", color(), x, random(-25, 35), random(-90, 90), random(24, 36), i % 2 == 1)
			t += 0.72
		end
	end

	-- the end: a wall of gold from both sides, then one huge ball
	for k = 0, 9 do
		local side = if k % 2 == 0 then -1 else 1
		add(36 + k * 0.45, if k % 3 == 2 then "Willow" else "Ball", if k % 2 == 0 then gold else color(), side * (260 - k * 24), 5 + k * 3, random(-40, 40), 32, k % 4 >= 2)
	end
	add(41.6, "Heart", pink, 0, 20, 0, 38)
	add(42.4, "Ring", colors[8], 0, 25, 0, 80)
	add(42.4, "Ball", gold, 0, 25, 0, 76)
	add(43.2, "Willow", gold, 0, 25, 0, 64)
	return out
end

return NewYear
