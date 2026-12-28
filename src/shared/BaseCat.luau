--!strict
-- BaseCat: the cat that lives in every occupied base (decoration only: no income, no combat).
-- Pure rules, used by client/BaseCats.client.luau and tests/base_cat_test:
--   * Look(userId, custom?): coat, collar and name of a player's cat: always the same cat for the same player, until its
--     owner picks another name, fur or collar (CatService, UI/Cat).
--   * Route(userId) + At(route, time): the whole day of the cat as a loop computed from the server clock,
--     so every client shows the same cat in the same place and nothing is sent over the network.
--   * Parts(look) + Pose(mood, time): the model (about 30 small parts on 9 joints) and its animation.
-- The cat walks only between NODES: ground of the starting plot that no upgrade ever builds on, clear of
-- buy circles, slots and unboxing pads, never outside the gate. New base models: run the test.
-- Units: world studs, plot-local (origin = middle of the top of the plot's Base, +Z = the gate).

local BaseCat = {}

----------------------------------------------------------------------
-- Where it may go
----------------------------------------------------------------------
type Node = { X: number, Z: number, To: { string }, Rest: boolean? }
BaseCat.Nodes = {
	-- line in front of the HQ circles
	mid = { X = 0, Z = -14.6, To = { "midL", "midR" }, Rest = true },
	midL = { X = -26, Z = -14.6, To = { "left" } },
	midR = { X = 26, Z = -14.6, To = { "right", "crew" } },
	-- alley between the left studios and the HQ
	left = { X = -33.8, Z = -14.6, To = { "leftBack" }, Rest = true },
	leftBack = { X = -33.8, Z = -43, To = { "leftEnd" }, Rest = true },
	leftEnd = { X = -31, Z = -57, To = {}, Rest = true },
	-- alley behind the Crew Stage
	crew = { X = 26, Z = -29.2, To = { "rightBack" } },
	rightBack = { X = 33.6, Z = -29.2, To = { "rightEnd" }, Rest = true },
	rightEnd = { X = 33.6, Z = -44, To = {}, Rest = true },
	-- right yard and the front of the base
	right = { X = 43.6, Z = -14.6, To = { "rightYard" } },
	rightYard = { X = 43.6, Z = 1, To = { "garage" }, Rest = true },
	garage = { X = 43.6, Z = 18.2, To = { "front" }, Rest = true },
	front = { X = 34, Z = 30.4, To = { "fusion" } },
	fusion = { X = 24.5, Z = 30.4, To = { "frontMid" } },
	frontMid = { X = 19, Z = 28.6, To = { "frontL" }, Rest = true },
	frontL = { X = -24, Z = 28.6, To = {}, Rest = true },
} :: { [string]: Node }
local HOME = "mid"
local FLOOR = 0.1 -- top of the floor tiles
local PATH_HALF, PATH_TOP = 4.6, 0.3 -- the glowing main path is a little higher

BaseCat.Speed = 4.2 -- studs per second
BaseCat.Radius = 0.8 -- free space it needs on both sides

-- both directions, sorted (same order on every client)
local links: { [string]: { string } } = {}
local names: { string } = {}
for id in BaseCat.Nodes do
	links[id] = {}
	table.insert(names, id)
end
table.sort(names)
for _, id in names do
	for _, to in BaseCat.Nodes[id].To do
		table.insert(links[id], to)
		table.insert(links[to], id)
	end
end
local rests: { string } = {}
for _, id in names do
	table.sort(links[id])
	if BaseCat.Nodes[id].Rest then
		table.insert(rests, id)
	end
end

local function pointOf(id: string): Vector3
	local n = BaseCat.Nodes[id]
	return Vector3.new(n.X, 0, n.Z)
end

-- shortest way in steps, without the start
function BaseCat.Way(from: string, to: string): { string }
	local prev: { [string]: string } = { [from] = from }
	local queue, head = { from }, 1
	while queue[head] and not prev[to] do
		local at = queue[head]
		head += 1
		for _, n in links[at] do
			if not prev[n] then
				prev[n] = at
				table.insert(queue, n)
			end
		end
	end
	local out: { string } = {}
	local at = to
	while at ~= from do
		table.insert(out, 1, at)
		at = prev[at]
	end
	return out
end

----------------------------------------------------------------------
-- Look
----------------------------------------------------------------------
export type Coat = { Id: string, Fur: Color3, Light: Color3, Mark: Color3, Pattern: string, Eye: Color3 }
local rgb = Color3.fromRGB
-- Pattern: stripes / patches / socks / point (dark ears, legs and tail) / plain
BaseCat.Coats = {
	{ Id = "ginger", Fur = rgb(240, 150, 62), Light = rgb(255, 232, 200), Mark = rgb(202, 104, 34), Pattern = "stripes", Eye = rgb(110, 200, 90) },
	{ Id = "black", Fur = rgb(48, 46, 60), Light = rgb(66, 64, 80), Mark = rgb(36, 34, 46), Pattern = "plain", Eye = rgb(255, 205, 60) },
	{ Id = "snow", Fur = rgb(245, 244, 250), Light = rgb(255, 255, 255), Mark = rgb(225, 224, 235), Pattern = "plain", Eye = rgb(80, 180, 255) },
	{ Id = "tabby", Fur = rgb(150, 152, 166), Light = rgb(232, 232, 240), Mark = rgb(92, 94, 110), Pattern = "stripes", Eye = rgb(150, 220, 90) },
	{ Id = "calico", Fur = rgb(250, 244, 234), Light = rgb(255, 255, 255), Mark = rgb(232, 138, 52), Pattern = "patches", Eye = rgb(120, 200, 110) },
	{ Id = "tuxedo", Fur = rgb(44, 43, 56), Light = rgb(250, 250, 255), Mark = rgb(250, 250, 255), Pattern = "socks", Eye = rgb(130, 225, 110) },
	{ Id = "siamese", Fur = rgb(240, 222, 194), Light = rgb(250, 238, 218), Mark = rgb(96, 68, 58), Pattern = "point", Eye = rgb(84, 170, 255) },
	{ Id = "chocolate", Fur = rgb(122, 78, 56), Light = rgb(226, 190, 156), Mark = rgb(88, 54, 40), Pattern = "stripes", Eye = rgb(255, 190, 70) },
	{ Id = "bluegrey", Fur = rgb(112, 128, 158), Light = rgb(150, 164, 192), Mark = rgb(92, 106, 134), Pattern = "socks", Eye = rgb(255, 176, 50) },
	{ Id = "bubblegum", Fur = rgb(255, 146, 200), Light = rgb(255, 224, 242), Mark = rgb(120, 232, 255), Pattern = "stripes", Eye = rgb(110, 80, 235) },
} :: { Coat }
BaseCat.Collars = { rgb(0, 225, 255), rgb(255, 70, 150), rgb(170, 90, 255), rgb(120, 255, 90), rgb(255, 70, 70), rgb(255, 205, 60) }
BaseCat.CatNames = {
	"Mochi", "Pixel", "Biscuit", "Noodle", "Waffles", "Glitch", "Pickle", "Sushi", "Nugget", "Boba",
	"Turbo", "Beans", "Pancake", "Wifi", "Taco", "Toast", "Ziggy", "Muffin", "Socks", "Captain Fluff",
}

-- small seeded generator (0..1), identical on every client
local function rng(seed: number): () -> number
	local s = math.floor(math.abs(seed)) % 2147483647 + 1
	local function roll(): number
		s = (s * 48271) % 2147483647
		return s / 2147483647
	end
	for _ = 1, 4 do
		roll()
	end
	return roll
end

local function pick(roll: () -> number, list: { any }): any
	return list[math.min(#list, math.floor(roll() * #list) + 1)]
end

BaseCat.CoatById = {} :: { [string]: Coat }
for _, coat in BaseCat.Coats do
	BaseCat.CoatById[coat.Id] = coat
end

BaseCat.MaxName = 14 -- characters

-- cuts a name down to MaxName whole characters (utf8), "" when it is no text at all
function BaseCat.Shorten(text: string): string
	if not utf8.len(text) then
		return ""
	end
	local stop = utf8.offset(text, BaseCat.MaxName + 1)
	return if stop then text:sub(1, stop - 1) else text
end

-- one line without spaces around it; nil = nothing left
function BaseCat.CleanName(text: string): string?
	local clean = text:gsub("%c", " "):gsub("%s+", " ")
	clean = BaseCat.Shorten(clean:match("^%s*(.-)%s*$") :: string):gsub("%s+$", "")
	return if clean ~= "" then clean else nil
end

export type Look = { Coat: Coat, Collar: Color3, Name: string }
export type Custom = { Coat: string?, Collar: number?, Name: string? }
function BaseCat.Look(userId: number, custom: Custom?): Look
	local roll = rng(userId)
	local look = { Coat = pick(roll, BaseCat.Coats), Collar = pick(roll, BaseCat.Collars), Name = pick(roll, BaseCat.CatNames) }
	if custom then
		look.Coat = custom.Coat and BaseCat.CoatById[custom.Coat] or look.Coat
		look.Collar = custom.Collar and BaseCat.Collars[custom.Collar] or look.Collar
		look.Name = custom.Name or look.Name
	end
	return look
end

----------------------------------------------------------------------
-- The day of the cat
----------------------------------------------------------------------
export type Leg = { At: number, Time: number, Mood: string, From: Vector3, To: Vector3 }
export type Route = { Legs: { Leg }, Time: number }
local STOPS = 14

function BaseCat.Route(userId: number): Route
	local roll = rng(userId * 7 + 13)
	local legs: { Leg } = {}
	local clock = 0
	local function add(mood: string, time: number, from: Vector3, to: Vector3)
		table.insert(legs, { At = clock, Time = time, Mood = mood, From = from, To = to })
		clock += time
	end
	local at = HOME
	for i = 1, STOPS do
		local goal = HOME -- the last stop closes the loop
		if i < STOPS then
			repeat
				goal = pick(roll, rests)
			until goal ~= at and (i < STOPS - 1 or goal ~= HOME)
		end
		for _, id in BaseCat.Way(at, goal) do
			local a, b = pointOf(at), pointOf(id)
			add("Walk", (b - a).Magnitude / BaseCat.Speed, a, b)
			at = id
		end
		local spot = pointOf(at)
		add("Sit", 4 + roll() * 7, spot, spot)
		if roll() < 0.45 then
			add("Nap", 18 + roll() * 22, spot, spot)
			add("Sit", 3, spot, spot)
		end
	end
	return { Legs = legs, Time = clock }
end

local function legAt(route: Route, t: number): (Leg, number)
	t %= route.Time
	local lo, hi = 1, #route.Legs
	while lo < hi do
		local mid = (lo + hi + 1) // 2
		if route.Legs[mid].At <= t then
			lo = mid
		else
			hi = mid - 1
		end
	end
	return route.Legs[lo], t - route.Legs[lo].At
end

local function spotAt(route: Route, t: number): Vector3
	local leg, into = legAt(route, t)
	return leg.From:Lerp(leg.To, math.clamp(into / leg.Time, 0, 1))
end

-- mood, plot-local place on the ground, walking direction (nil while it stays)
function BaseCat.At(route: Route, t: number): (string, Vector3, Vector3?)
	local leg = legAt(route, t)
	local p = spotAt(route, t)
	local top = FLOOR + (PATH_TOP - FLOOR) * math.clamp(PATH_HALF + 0.5 - math.abs(p.X), 0, 0.5) * 2
	local dir: Vector3? = nil
	if leg.Mood == "Walk" then
		-- looking a bit ahead makes it take the corners softly
		local d = spotAt(route, t + 0.3) - spotAt(route, t - 0.1)
		dir = if d.Magnitude > 0.05 then d.Unit else (leg.To - leg.From).Unit
	end
	return leg.Mood, Vector3.new(p.X, top, p.Z), dir
end

----------------------------------------------------------------------
-- Model: parts on joints. The cat looks towards -Z, its feet stand at Y = 0.
----------------------------------------------------------------------
export type PartDef = { Joint: string, Name: string, Size: Vector3, CF: CFrame, Color: Color3, Neon: boolean?, Shape: string? }
BaseCat.Joints = { "Body", "Head", "Eyes", "LegFL", "LegFR", "LegBL", "LegBR", "Tail", "TailTip" }

function BaseCat.Parts(look: Look): { PartDef }
	local out: { PartDef } = {}
	local coat = look.Coat
	local pattern = coat.Pattern
	local function add(joint: string, name: string, x: number, y: number, z: number, sx: number, sy: number, sz: number, color: Color3, extra: any?)
		local cf = CFrame.new(x, y, z)
		if extra and extra.Turn then
			cf *= CFrame.Angles(0, extra.Turn, 0)
		end
		table.insert(out, { Joint = joint, Name = name, Size = Vector3.new(sx, sy, sz), CF = cf, Color = color, Neon = extra and extra.Neon, Shape = extra and extra.Shape })
	end
	local point = pattern == "point"
	local dark = if point then coat.Mark else coat.Fur

	-- body, origin in its middle
	add("Body", "Torso", 0, 0, 0, 1.05, 0.95, 2.1, coat.Fur)
	add("Body", "Belly", 0, -0.12, -0.86, 0.75, 0.8, 0.5, coat.Light)
	if pattern == "stripes" then
		for i = -1, 1 do
			add("Body", "Stripe", 0, 0.12, 0.1 + i * 0.5, 1.09, 0.76, 0.2, coat.Mark)
		end
	elseif pattern == "patches" then
		add("Body", "Patch", 0.2, 0.18, 0.55, 0.72, 0.65, 0.75, coat.Mark)
		add("Body", "Patch", -0.24, 0.2, -0.25, 0.64, 0.61, 0.6, rgb(60, 54, 62))
	end

	-- head, origin at the neck
	add("Head", "Skull", 0, 0.42, -0.4, 1.3, 1.05, 1.05, coat.Fur)
	add("Head", "Muzzle", 0, 0.16, -0.97, 0.62, 0.36, 0.2, if point then coat.Mark else coat.Light)
	add("Head", "Nose", 0, 0.32, -1.07, 0.2, 0.13, 0.08, rgb(255, 130, 150))
	add("Head", "Collar", 0, -0.14, -0.2, 0.98, 0.18, 0.9, look.Collar, { Neon = true })
	add("Head", "Bell", 0, -0.26, -0.7, 0.28, 0.28, 0.28, rgb(255, 210, 60), { Shape = "Ball" })
	for _, s in { -1, 1 } do
		-- a wedge turned sideways = a pointy ear, straight on the outside
		local turn = -s * math.pi / 2
		add("Head", "Ear", s * 0.43, 1.15, -0.35, 0.3, 0.5, 0.44, dark, { Shape = "Wedge", Turn = turn })
		add("Head", "EarIn", s * 0.45, 1.09, -0.49, 0.06, 0.32, 0.28, rgb(255, 160, 180), { Shape = "Wedge", Turn = turn })
		add("Head", "Lid", s * 0.33, 0.45, -0.925, 0.32, 0.07, 0.04, rgb(24, 20, 30)) -- seen when the eyes are closed
		add("Eyes", "Eye", s * 0.33, 0.48, -0.93, 0.32, 0.36, 0.08, coat.Eye)
		add("Eyes", "Pupil", s * 0.33, 0.48, -0.96, 0.13, 0.3, 0.06, rgb(16, 14, 22))
	end
	if pattern == "stripes" then
		add("Head", "Stripe", 0, 0.86, -0.42, 0.22, 0.22, 1.09, coat.Mark)
	elseif pattern == "patches" then
		add("Head", "Patch", -0.38, 0.72, -0.28, 0.6, 0.5, 0.9, coat.Mark)
	elseif pattern == "socks" then
		add("Head", "Blaze", 0, 0.62, -0.92, 0.18, 0.55, 0.06, coat.Light)
	end

	-- legs, origin at the hip
	for _, leg in { "LegFL", "LegFR", "LegBL", "LegBR" } do
		add(leg, "Leg", 0, -0.28, 0, 0.36, 0.72, 0.38, dark)
		local paw = if pattern == "socks" or pattern == "stripes" then coat.Light else dark
		add(leg, "Paw", 0, -0.61, -0.06, 0.4, 0.18, 0.5, paw)
	end

	-- tail, origin at its root, pointing up
	add("Tail", "TailA", 0, 0.45, 0, 0.3, 1, 0.3, dark)
	add("TailTip", "TailB", 0, 0.38, 0, 0.28, 0.86, 0.28, if pattern == "plain" or pattern == "point" then dark else coat.Mark)
	return out
end

----------------------------------------------------------------------
-- Animation: joint -> CFrame from the ground point under the cat. t = seconds (any clock).
-- Moods: Walk, Sit, Nap, Happy (being petted)
----------------------------------------------------------------------
local A = CFrame.Angles
local function at(x: number, y: number, z: number): CFrame
	return CFrame.new(x, y, z)
end
local HIP: { [string]: { number } } = { LegFL = { -0.32, -0.72 }, LegFR = { 0.32, -0.72 }, LegBL = { -0.32, 0.76 }, LegBR = { 0.32, 0.76 } }
local SHUT = at(0, 0, 0.14) -- eyes slide into the head, the dark lids stay

function BaseCat.Pose(mood: string, t: number): { [string]: CFrame }
	local pose: { [string]: CFrame } = {}
	local head: CFrame
	local shut = false
	if mood == "Walk" then
		local w = t * 9
		local bob = math.abs(math.sin(w)) * 0.05
		pose.Body = at(0, 1.08 + bob, 0) * A(0, math.sin(w) * 0.04, 0)
		head = at(0, 1.42 + bob, -0.88) * A(math.sin(w * 2) * 0.03, -math.sin(w) * 0.04, 0)
		for leg, h in HIP do
			local phase = if leg == "LegFL" or leg == "LegBR" then 0 else math.pi
			pose[leg] = at(h[1], 0.7, h[2]) * A(math.sin(w + phase) * 0.55, 0, 0)
		end
		pose.Tail = at(0, 1.4, 1) * A(0.35, 0, math.sin(t * 2.5) * 0.18)
		pose.TailTip = pose.Tail * at(0, 0.85, 0) * A(0.4, 0, math.sin(t * 2.5 - 0.8) * 0.3)
	elseif mood == "Nap" then
		-- a loaf: legs tucked in, chin down, tail around the side
		local breath = math.sin(t * 1.6) * 0.03
		pose.Body = at(0, 0.5 + breath, 0)
		head = at(0, 0.36 + breath, -0.92) * A(-0.06, 0, 0.1)
		shut = true
		for leg, h in HIP do
			pose[leg] = at(h[1], 0.32, h[2] - (if h[2] < 0 then 0.1 else 0.3)) * A(math.pi / 2, 0, 0)
		end
		pose.Tail = at(0.2, 0.2, 1.05) * A(0, 0, -math.pi / 2)
		pose.TailTip = at(0.8, 0.2, 1.05) * A(-math.pi / 2, 0, 0) * A(0, 0, math.sin(t * 0.9) * 0.08)
	else -- Sit, Happy
		local happy = mood == "Happy"
		pose.Body = at(0, 0.92, 0.12) * A(0.62, 0, 0)
		pose.LegFL = at(-0.3, 0.7, -0.62)
		pose.LegFR = at(0.3, 0.7, -0.62)
		pose.LegBL = at(-0.44, 0.24, 0.72) * A(math.pi / 2, 0.15, 0)
		pose.LegBR = at(0.44, 0.24, 0.72) * A(math.pi / 2, -0.15, 0)
		local up = at(0, 1.68, -0.62)
		if happy then
			shut = true
			head = up * A(0.16 + math.sin(t * 5) * 0.05, math.sin(t * 2.5) * 0.22, math.sin(t * 2.5) * 0.2)
			pose.Tail = at(0, 0.45, 1.05) * A(0.25, 0, math.sin(t * 4) * 0.15)
			pose.TailTip = pose.Tail * at(0, 0.85, 0) * A(-0.5, 0, math.sin(t * 4 - 1) * 0.35)
		else
			head = up * A(math.sin(t * 0.6) * 0.06, math.sin(t * 0.45) * 0.55, 0)
			shut = t % 4.3 < 0.16 -- blink
			pose.Tail = at(0, 0.24, 1.15) * A(math.pi / 2 - 0.15, 0, 0)
			pose.TailTip = pose.Tail * at(0, 0.85, 0) * A(-0.35, 0, math.sin(t * 1.7) * 0.5)
		end
	end
	pose.Head = head
	pose.Eyes = if shut then head * SHUT else head
	return pose
end

return BaseCat
