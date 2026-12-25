--!nonstrict
-- Fireworks: everything a player can buy and shoot, and the pictures they draw in the sky.
-- Server: FireworkService (stock, prices, limits). Drawing: client UI/FireworkSky. Shop: UI/Fireworks.
-- Only for show: no damage, no income, no Fame, no Robux. Bought with cash, one use each.
--
-- Save: data.Fireworks = { Stock = { [id] = count }, Gift = year of the last New Year present }
-- A shot = { T = s after the first burst, Shape, Color, X?, Y?, R?, Text?, Extra? }. X / Y = studs beside / above the middle,
-- R = radius (text: half the height), Extra = left out on Low effects.
local Fireworks = {}

export type Shot = { T: number, Shape: string, Color: Color3, X: number?, Y: number?, R: number?, Text: string?, Extra: boolean? }
export type Firework = { Id: string, Name: string, Joke: string, Price: number, Shots: { Shot } }

local rgb = Color3.fromRGB
local RED, PINK, GOLD, GREEN, BLUE, PURPLE, ORANGE, CYAN, WHITE =
	rgb(255, 50, 60), rgb(255, 70, 170), rgb(255, 196, 40), rgb(60, 230, 90), rgb(60, 130, 255), rgb(170, 80, 255), rgb(255, 130, 30), rgb(40, 225, 255), rgb(255, 255, 255)
Fireworks.Colors = { RED, GOLD, GREEN, BLUE, PINK, PURPLE, ORANGE, CYAN }

Fireworks.MaxStock = 99 -- of one kind
Fireworks.Rest = 1.5 -- s between the last burst and the player's next launch
Fireworks.MaxInAir = 8 -- on the whole server at once
Fireworks.Rise = 1.1 -- s a rocket flies
Fireworks.Ahead = 70 -- studs in front of the player ...
Fireworks.Height = 58 -- ... and above their feet: in the picture without looking straight up

-- cheapest first. Ids are saved: never rename or reuse one.
Fireworks.List = {
	{ Id = "pop", Name = "Pop Rocket", Joke = "Small. Loud. Proud.", Price = 250, Shots = {
		{ T = 0, Shape = "Ball", Color = RED, R = 18 },
	} },
	{ Id = "willow", Name = "Golden Noodles", Joke = "Do not eat.", Price = 2_500, Shots = {
		{ T = 0, Shape = "Willow", Color = GOLD, R = 24 },
	} },
	{ Id = "planet", Name = "Lost Planet", Joke = "It had a ring before you did.", Price = 15_000, Shots = {
		{ T = 0, Shape = "Ring", Color = ORANGE, R = 24 },
		{ T = 0, Shape = "Ball", Color = PURPLE, R = 11 },
	} },
	{ Id = "heart", Name = "Sky Crush", Joke = "Say it with explosives.", Price = 75_000, Shots = {
		{ T = 0, Shape = "Heart", Color = PINK, R = 20 },
	} },
	{ Id = "smile", Name = "Big Smile", Joke = "It saw your outfit.", Price = 400_000, Shots = {
		{ T = 0, Shape = "Smile", Color = GOLD, R = 20 },
	} },
	{ Id = "cat", Name = "Meow Blast", Joke = "Lands on its feet.", Price = 2_000_000, Shots = {
		{ T = 0, Shape = "Cat", Color = CYAN, R = 22 },
		{ T = 0.7, Shape = "Ball", Color = PINK, X = -40, Y = -12, R = 12 },
		{ T = 1, Shape = "Ball", Color = PINK, X = 40, Y = -12, R = 12, Extra = true },
	} },
	{ Id = "party", Name = "Party Box", Joke = "Eight neighbours are awake now.", Price = 10_000_000, Shots = {
		{ T = 0, Shape = "Ball", Color = RED, X = -45, R = 16 },
		{ T = 0.45, Shape = "Ball", Color = BLUE, X = 45, R = 16 },
		{ T = 0.9, Shape = "Ring", Color = GREEN, Y = 10, R = 20 },
		{ T = 1.35, Shape = "Ball", Color = ORANGE, X = -28, Y = 14, R = 16, Extra = true },
		{ T = 1.8, Shape = "Ball", Color = PURPLE, X = 28, Y = 14, R = 16, Extra = true },
		{ T = 2.4, Shape = "Star", Color = GOLD, Y = 6, R = 24 },
		{ T = 3, Shape = "Willow", Color = GOLD, X = -40, R = 22 },
		{ T = 3.2, Shape = "Willow", Color = GOLD, X = 40, R = 22 },
	} },
	{ Id = "crown", Name = "Sky Royalty", Joke = "Bow down. Then look up.", Price = 50_000_000, Shots = {
		{ T = 0, Shape = "Willow", Color = PURPLE, X = -48, R = 22 },
		{ T = 0.3, Shape = "Willow", Color = PURPLE, X = 48, R = 22 },
		{ T = 1.1, Shape = "Crown", Color = GOLD, Y = 6, R = 26 },
		{ T = 1.6, Shape = "Ball", Color = RED, X = -46, Y = 8, R = 13, Extra = true },
		{ T = 1.9, Shape = "Ball", Color = RED, X = 46, Y = 8, R = 13, Extra = true },
	} },
	{ Id = "viral", Name = "Gone Viral", Joke = "Now the clouds know your name. Almost.", Price = 250_000_000, Shots = {
		{ T = 0, Shape = "Ball", Color = CYAN, X = -100, R = 18 },
		{ T = 0.4, Shape = "Ball", Color = PINK, X = 100, R = 18 },
		{ T = 1.1, Shape = "Text", Text = "VIRAL", Color = PINK, Y = 8, R = 16 },
		{ T = 2.2, Shape = "Ball", Color = GOLD, X = -100, Y = 6, R = 16, Extra = true },
		{ T = 2.6, Shape = "Ball", Color = GOLD, X = 100, Y = 6, R = 16, Extra = true },
		{ T = 3.9, Shape = "Heart", Color = RED, Y = 4, R = 22 },
	} },
	{ Id = "bigone", Name = "The Big One", Joke = "The mayor would like a word.", Price = 1_000_000_000, Shots = {
		{ T = 0, Shape = "Ball", Color = BLUE, X = -70, R = 18 },
		{ T = 0.35, Shape = "Ball", Color = GREEN, X = -35, Y = 8, R = 18, Extra = true },
		{ T = 0.7, Shape = "Ball", Color = GOLD, Y = 14, R = 18 },
		{ T = 1.05, Shape = "Ball", Color = ORANGE, X = 35, Y = 8, R = 18, Extra = true },
		{ T = 1.4, Shape = "Ball", Color = RED, X = 70, R = 18 },
		{ T = 3.4, Shape = "Text", Text = "WOW", Color = CYAN, Y = 10, R = 18 },
		{ T = 4.8, Shape = "Willow", Color = GOLD, X = -60, Y = 10, R = 28 },
		{ T = 5, Shape = "Willow", Color = GOLD, X = 60, Y = 10, R = 28 },
		{ T = 6, Shape = "Ring", Color = WHITE, Y = 24, R = 46 },
		{ T = 6, Shape = "Ball", Color = PURPLE, Y = 24, R = 44 },
		{ T = 6.8, Shape = "Willow", Color = PINK, Y = 24, R = 40 },
	} },
} :: { Firework }

Fireworks.ById = {} :: { [string]: Firework }
for _, def in Fireworks.List do
	Fireworks.ById[def.Id] = def
end

-- s from the launch to the last burst
function Fireworks.Seconds(def: Firework): number
	local last = 0
	for _, shot in def.Shots do
		last = math.max(last, shot.T)
	end
	return Fireworks.Rise + last
end

function Fireworks.Count(data: any, id: string): number
	local f = type(data) == "table" and data.Fireworks
	local n = type(f) == "table" and type(f.Stock) == "table" and tonumber(f.Stock[id])
	return if n and n == n then math.clamp(math.floor(n), 0, Fireworks.MaxStock) else 0
end

-- where a shot of a player's firework bursts; feet = ground under the player, look = flat unit vector
function Fireworks.BurstAt(feet: Vector3, look: Vector3, shot: Shot): Vector3
	local right = Vector3.new(-look.Z, 0, look.X)
	return feet + look * Fireworks.Ahead + right * (shot.X or 0) + Vector3.new(0, Fireworks.Height + (shot.Y or 0), 0)
end

----------------------------------------------------------------------
-- Pictures: lines in a square from -1 to 1 (X right, Y up)
----------------------------------------------------------------------
type Line = { Vector2 }
local V = Vector2.new

local function arc(cx: number, cy: number, rx: number, ry: number, from: number, to: number): Line
	local out = {}
	local n = math.max(6, math.ceil(math.abs(to - from) / 15))
	for i = 0, n do
		local a = math.rad(from + (to - from) * i / n)
		table.insert(out, V(cx + math.cos(a) * rx, cy + math.sin(a) * ry))
	end
	return out
end

local function heart(): Line
	local out = {}
	for i = 0, 40 do
		local a = i / 40 * math.pi * 2
		table.insert(out, V(16 * math.sin(a) ^ 3 / 16, (13 * math.cos(a) - 5 * math.cos(2 * a) - 2 * math.cos(3 * a) - math.cos(4 * a) + 2) / 16))
	end
	return out
end

local function star(): Line
	local out = {}
	for i = 0, 10 do
		local r = if i % 2 == 0 then 1 else 0.42
		local a = math.rad(90 + i * 36)
		table.insert(out, V(math.cos(a) * r, math.sin(a) * r))
	end
	return out
end

Fireworks.Pictures = {
	Ring = { arc(0, 0, 1, 1, 0, 360) },
	Heart = { heart() },
	Star = { star() },
	Smile = { arc(0, 0, 1, 1, 0, 360), arc(-0.36, 0.3, 0.09, 0.16, 0, 360), arc(0.36, 0.3, 0.09, 0.16, 0, 360), arc(0, -0.05, 0.58, 0.55, 200, 340) },
	Cat = {
		arc(0, -0.15, 0.85, 0.75, 128, 412), -- head, open between the ears
		{ V(-0.68, 0.3), V(-0.72, 0.98), V(-0.24, 0.58), V(0.24, 0.58), V(0.72, 0.98), V(0.68, 0.3) },
		arc(-0.34, 0, 0.07, 0.14, 0, 360),
		arc(0.34, 0, 0.07, 0.14, 0, 360),
		{ V(-0.22, -0.42), V(0, -0.28), V(0.22, -0.42) },
		{ V(0.5, -0.25), V(1.2, -0.12) },
		{ V(0.5, -0.4), V(1.2, -0.48) },
		{ V(-0.5, -0.25), V(-1.2, -0.12) },
		{ V(-0.5, -0.4), V(-1.2, -0.48) },
	},
	Crown = { { V(-0.8, -0.7), V(-1, 0.55), V(-0.5, 0), V(0, 0.85), V(0.5, 0), V(1, 0.55), V(0.8, -0.7), V(-0.8, -0.7) }, { V(-0.8, -0.42), V(0.8, -0.42) } },
} :: { [string]: { Line } }

-- letters: 1.2 wide, 2 high
local O = { V(0, -0.6), V(0, 0.6), V(0.3, 1), V(0.9, 1), V(1.2, 0.6), V(1.2, -0.6), V(0.9, -1), V(0.3, -1), V(0, -0.6) }
local LETTERS: { [string]: { Line } } = {
	A = { { V(0, -1), V(0.6, 1), V(1.2, -1) }, { V(0.25, -0.3), V(0.95, -0.3) } },
	I = { { V(0.6, 1), V(0.6, -1) } },
	L = { { V(0, 1), V(0, -1), V(1.1, -1) } },
	O = { O },
	R = { { V(0, -1), V(0, 1), V(0.8, 1), V(1.15, 0.7), V(1.15, 0.3), V(0.8, 0), V(0, 0) }, { V(0.6, 0), V(1.2, -1) } },
	V = { { V(0, 1), V(0.6, -1), V(1.2, 1) } },
	W = { { V(0, 1), V(0.3, -1), V(0.65, 0.5), V(1, -1), V(1.3, 1) } },
	["0"] = { O },
	["1"] = { { V(0.2, 0.55), V(0.65, 1), V(0.65, -1) } },
	["2"] = { { V(0, 0.55), V(0.3, 1), V(0.9, 1), V(1.2, 0.6), V(1.1, 0.15), V(0, -1), V(1.2, -1) } },
	["3"] = { { V(0, 1), V(1.15, 1), V(0.5, 0.2), V(1, 0.1), V(1.2, -0.4), V(0.9, -1), V(0.3, -1), V(0, -0.7) } },
	["4"] = { { V(0.9, -1), V(0.9, 1), V(0, -0.35), V(1.2, -0.35) } },
	["5"] = { { V(1.1, 1), V(0.1, 1), V(0, 0.1), V(0.8, 0.2), V(1.2, -0.3), V(0.9, -1), V(0, -0.9) } },
	["6"] = { { V(1, 1), V(0.4, 0.8), V(0, 0), V(0, -0.6), V(0.3, -1), V(0.9, -1), V(1.2, -0.6), V(0.9, -0.05), V(0.05, -0.1) } },
	["7"] = { { V(0, 1), V(1.2, 1), V(0.4, -1) } },
	["8"] = { arc(0.6, 0.5, 0.48, 0.48, -90, 270), arc(0.6, -0.5, 0.6, 0.5, 90, 450) },
	["9"] = { { V(0.2, -1), V(0.8, -0.8), V(1.2, 0), V(1.2, 0.6), V(0.9, 1), V(0.3, 1), V(0, 0.6), V(0.3, 0.05), V(1.15, 0.1) } },
}
local ADVANCE = 1.85

local function textLines(text: string): { Line }
	local out = {}
	local shift = (#text * ADVANCE - (ADVANCE - 1.2)) / 2
	for i = 1, #text do
		for _, line in LETTERS[string.sub(text, i, i)] or {} do
			local moved = {}
			for _, p in line do
				table.insert(moved, V(p.X + (i - 1) * ADVANCE - shift, p.Y))
			end
			table.insert(out, moved)
		end
	end
	return out
end

local function lengthOf(line: Line): number
	local sum = 0
	for i = 2, #line do
		sum += (line[i] - line[i - 1]).Magnitude
	end
	return sum
end

-- points this far apart along a line; both ends included, once when the line is closed
local function walk(line: Line, gap: number, out: { Vector2 })
	local total = lengthOf(line)
	local closed = (line[1] - line[#line]).Magnitude < 0.01
	local n = math.max(if closed then 4 else 1, math.floor(total / gap + 0.5))
	local i, passed = 2, 0
	for k = 0, if closed then n - 1 else n do
		local want = total * k / n
		while i < #line and passed + (line[i] - line[i - 1]).Magnitude < want do
			passed += (line[i] - line[i - 1]).Magnitude
			i += 1
		end
		local a, b = line[i - 1], line[i]
		table.insert(out, a:Lerp(b, math.clamp((want - passed) / math.max(1e-6, (b - a).Magnitude), 0, 1)))
	end
end

-- the dots of a picture; density 1 = Full effects
function Fireworks.Dots(shape: string, text: string?, density: number): { Vector2 }
	local lines = if shape == "Text" then textLines(text or "") else Fireworks.Pictures[shape] or {}
	local out = {}
	for _, line in lines do
		walk(line, (if shape == "Text" then 0.27 else 0.17) / density, out)
	end
	return out
end

return Fireworks
