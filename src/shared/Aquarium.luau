-- Aquarium: the tank by the gate of every base where creatures from cloud fishing swim. Looks only, it earns nothing.
-- Pure rules, used by AquariumService, Aquariums.client, UI/Aquarium and tests/aquarium_test:
--   * who may live there (Slots, Clean), under what name, how big (Radius, Giant) and with what habit (HabitOf),
--   * At(fish, time, react): where a fish is, computed from the server clock, so everybody sees the same tank and
--     nothing is sent while they swim. Tapping the glass and feeding only add two times.
-- Creatures, tiers, weights: Shared/CloudFishing. Models: Models/AquariumModels.
-- Saved: data.Aquarium = { Fish = { { Id, Name = index in Names } }, Set = true }. Append to Names, never reorder.
local Fishing = require(script.Parent.CloudFishing)

local Plan = {}

export type Habit = { Id: string, Text: string, Shy: boolean? }
export type Fish = { Id: string, Kg: number, Name: number, From: string? } -- From = crew mate it belongs to
export type Swimmer = { R: number, Habit: string, Seed: number, Index: number } -- what At needs
export type React = { Tap: number?, TapX: number?, Fed: number?, FedX: number? } -- server times, X in the tank

----------------------------------------------------------------------
-- Place. Plot-local world studs (origin = middle of the top of the plot's Base, +Z = the gate, like Shared/BaseCat):
-- free ground along the front wall, right of the gate. tests/aquarium_test checks it against a fully built base.
----------------------------------------------------------------------
Plan.X, Plan.Z = 34, 40.1
Plan.Size = Vector3.new(17, 12.6, 5) -- everything, with the sign on top
Plan.Stand = 1.7 -- the sand lies this high
Plan.Water = Vector3.new(16.4, 7, 4.6) -- where they may swim; the front glass is at -Z
Plan.CastleX = 5 -- the shy ones live behind it
Plan.PromptX = -4.5 -- where you stand to tap and feed: away from the garage's buy circle
Plan.Reach = 24 -- studs from the middle of the tank in which the server believes a tap

function Plan.TankCFrame(base: CFrame): CFrame
	return base * CFrame.new(Plan.X, 0, Plan.Z)
end

Plan.TapSeconds, Plan.TapRest = 4, 5
Plan.FeedSeconds, Plan.FeedRest = 8, 15

----------------------------------------------------------------------
-- Who lives there
----------------------------------------------------------------------
Plan.Needs = { 1, 1, 1, 10, 25, 45 } -- different catches in the book for each place

function Plan.Caught(log: any): number
	local n = 0
	for id in if type(log) == "table" then log else {} do
		if Fishing.ById[id] then
			n += 1
		end
	end
	return n
end

function Plan.Slots(log: any): number
	local caught, n = Plan.Caught(log), 0
	for _, need in Plan.Needs do
		if caught >= need then
			n += 1
		end
	end
	return n
end

-- 0 = the lightest of its kind, 1 = the heaviest there can be
function Plan.Share(id: string, kg: number): number
	local c = Fishing.ById[id]
	return math.clamp((kg - c.Kg[1]) / math.max(0.01, c.Kg[2] - c.Kg[1]), 0, 1)
end

-- a really big one of its kind wears a crown (about 1 catch in 10)
function Plan.Giant(id: string, kg: number): boolean
	return Plan.Share(id, kg) >= 0.8
end

local RADIUS = { Junk = 0.85, Treasure = 0.85, Common = 0.95, Crate = 1.1, Rare = 1.15, Epic = 1.45, Legendary = 1.85 }
-- half of the model's diagonal: a fish of this radius can turn anywhere in the water
function Plan.Radius(id: string, kg: number): number
	return RADIUS[Fishing.ById[id].Tier] * (0.85 + 0.27 * Plan.Share(id, kg))
end

local function better(a: string, aKg: number, b: string, bKg: number): boolean
	local x, y = Fishing.TierLook[Fishing.ById[a].Tier].Order, Fishing.TierLook[Fishing.ById[b].Tier].Order
	if x ~= y then
		return x > y
	end
	local p, q = Plan.Share(a, aKg), Plan.Share(b, bKg)
	return if p ~= q then p > q else a < b
end

-- all catches of the book, the most impressive first
function Plan.Sorted(log: any): { string }
	local ids = {}
	for id, e in if type(log) == "table" then log else {} do
		if Fishing.ById[id] and type(e) == "table" then
			table.insert(ids, id)
		end
	end
	table.sort(ids, function(a, b)
		return better(a, tonumber(log[a].Kg) or 0, b, tonumber(log[b].Kg) or 0)
	end)
	return ids
end

-- the pride of the tank, for the sign
function Plan.Star(list: { Fish }): Fish?
	local best: Fish? = nil
	for _, f in list do
		if not f.From and (not best or better(f.Id, f.Kg, best.Id, best.Kg)) then
			best = f
		end
	end
	return best
end

-- what is left of a saved list: only things from the book, once each, not more than there are places
function Plan.Clean(raw: any, log: any): { { Id: string, Name: number } }
	local out, seen, slots = {}, {}, Plan.Slots(log)
	for _, f in if type(raw) == "table" then raw else {} do
		local id = type(f) == "table" and f.Id
		if type(id) == "string" and Fishing.ById[id] and type(log[id]) == "table" and not seen[id] and #out < slots then
			seen[id] = true
			local name = math.floor(tonumber(f.Name) or 1)
			table.insert(out, { Id = id, Name = if Plan.Names[name] then name else 1 })
		end
	end
	return out
end

-- player attribute "Aquarium": "id:kg:name|id:kg:name"
function Plan.Encode(list: { { Id: string, Name: number } }, log: any): string
	local out = {}
	for _, f in list do
		table.insert(out, ("%s:%s:%d"):format(f.Id, tostring(tonumber(log[f.Id].Kg) or 0), f.Name))
	end
	return table.concat(out, "|")
end

function Plan.Decode(text: any): { Fish }
	local out = {}
	for _, one in if type(text) == "string" then string.split(text, "|") else {} do
		local p = string.split(one, ":")
		if Fishing.ById[p[1]] then
			table.insert(out, { Id = p[1], Kg = tonumber(p[2]) or 0, Name = tonumber(p[3]) or 1 })
		end
	end
	return out
end

----------------------------------------------------------------------
-- Names and habits
----------------------------------------------------------------------
Plan.Names = {
	"Sir Wiggles", "Bubbles Jr.", "Gary", "Fishy McFishface", "Doctor Splash", "Kevin", "Queen Blub", "Sushi (Not Food)", "Big Steve", "Nugget",
	"Captain Soggy", "Professor Gills", "Karen", "Lil Drip", "Mister Moist", "Splashley", "Finn", "Brenda", "Soggy Sam", "Lord Flopington",
	"Tuna Turner", "Bob", "Anchovy Andy", "Princess Puddle", "Uncle Barnacle", "Swim Shady", "Chad Tidewater", "Grandma", "Agent Glub", "Potato",
	"Just Dave", "Cod Father", "Salmon Ella", "Unpaid Intern", "Blub Marley", "The Landlord", "Gill Bates", "Mayor of Water", "Moby Quick", "Tax Collector",
}

-- another name than the ones already in the tank; r = 0..1
function Plan.NewName(list: { any }, r: number): number
	local used, free = {}, {}
	for _, f in list do
		used[f.Name] = true
	end
	for i in Plan.Names do
		if not used[i] then
			table.insert(free, i)
		end
	end
	return free[math.min(#free, math.floor(r * #free) + 1)]
end

Plan.HabitList = {
	{ Id = "Laps", Text = "Swims laps. Has a personal trainer." },
	{ Id = "Nap", Text = "Naps belly up. It's fine. Really." },
	{ Id = "Flip", Text = "Swims upside down. Says YOU are upside down." },
	{ Id = "Shy", Text = "Lives behind the castle. Don't look.", Shy = true },
	{ Id = "Stare", Text = "Stares at guests. Never blinks." },
	{ Id = "Dash", Text = "Stops. Thinks. ZOOM. Forgets why." },
	{ Id = "Reverse", Text = "Only knows reverse gear.", Shy = true },
	{ Id = "Roll", Text = "Does a barrel roll when nobody asks." },
	{ Id = "Bob", Text = "Goes up. Goes down. Living the dream.", Shy = true },
	{ Id = "Dance", Text = "Hears music. There is no music." },
	{ Id = "Float", Text = "Floats. That's the whole job." },
	{ Id = "Sink", Text = "Lies on the bottom. Best fish ever." },
} :: { Habit }
Plan.Habits = {} :: { [string]: Habit }
for _, h in Plan.HabitList do
	Plan.Habits[h.Id] = h
end

-- those that need a certain one; the rest get one from their id
local FIXED = {
	flipflop = "Float", pizza = "Float", duck = "Float", homework = "Float",
	charger = "Sink", boot = "Sink", toiletseat = "Sink", wallet = "Sink", crate = "Sink",
	phantomjelly = "Bob", shroomjelly = "Bob", ufojelly = "Bob",
	boofish = "Shy", sidefish = "Stare", monoclemackerel = "Stare", skelefin = "Nap", goldengold = "Laps", cumuluswhale = "Nap",
	thunderray = "Dash", rexfish = "Dance", underboss = "Stare", grumpfish = "Reverse", astronewt = "Roll", countcarp = "Flip",
	eclipsemanta = "Roll", phoenixfin = "Dash", billfish = "Laps", chocowhale = "Dance", aurorakoi = "Dance", sunflounder = "Stare", mudcousin = "Reverse",
}
local ANY = { "Laps", "Nap", "Flip", "Shy", "Stare", "Dash", "Reverse", "Roll", "Bob", "Dance" }

local function hash(text: string): number
	local h = 7
	for i = 1, #text do
		h = (h * 31 + string.byte(text, i)) % 1000003
	end
	return h
end

function Plan.HabitOf(id: string): Habit
	return Plan.Habits[FIXED[id] or ANY[hash(id) % #ANY + 1]]
end

-- said when somebody taps the glass
Plan.TapLines = {
	"HELLO?! I LIVE HERE!", "This is a library.", "Do I knock on YOUR house?", "The sign says no tapping. I ate the sign.", "New phone, who dis?",
	"I felt that in my gills.", "Wrong window.", "Did you bring snacks?", "Tap again. I dare you.", "My lawyer is a crab.",
	"You look weird from in here.", "Is it Friday yet?", "Blub. That was rude in Fish.", "Sorry, we're closed.",
}
Plan.JunkLines = { "...", "(it is just lying there)", "(awkward silence)", "(no answer)" }
Plan.FeedLines = { "SNACKS!!!", "MINE! MINE! MINE!", "Is this gluten free?", "Finally. Service.", "Five stars.", "Tastes like cardboard. MORE.", "nom nom nom", "I ate already. I lied." }

----------------------------------------------------------------------
-- Swimming
----------------------------------------------------------------------
local W = Plan.Water
local HALF = Vector3.new(W.X / 2, W.Y / 2, W.Z / 2)
local NAP, AWAKE = 14, 22 -- s
local CASTLE_BACK = 1.3

function Plan.Swimmer(fish: Fish, index: number): Swimmer
	return { R = Plan.Radius(fish.Id, fish.Kg), Habit = Plan.HabitOf(fish.Id).Id, Seed = hash(fish.Id) % 1000 / 1000, Index = index }
end

local function smooth(a: number, b: number, x: number): number
	local k = math.clamp((x - a) / (b - a), 0, 1)
	return k * k * (3 - 2 * k)
end

-- 0 -> 1 -> 0 over `seconds`; nil = never happened
local function pulse(at: number?, t: number, seconds: number): number
	if not at or t < at or t > at + seconds then
		return 0
	end
	return smooth(0, 1, t - at) * (1 - smooth(seconds - 1.2, seconds, t - at))
end

local function turn(from: number, to: number, k: number): number
	return from + ((to - from + math.pi) % (2 * math.pi) - math.pi) * k
end

-- -> CFrame of the fish's middle in the water (X, Z from the middle of the tank, Y from the sand; it looks at -Z),
--    true = asleep
function Plan.At(f: Swimmer, t: number, react: React?): (CFrame, boolean)
	local r, seed, habit = f.R, f.Seed, f.Habit
	local roomX, roomZ = HALF.X - r, math.max(0, HALF.Z - r)
	local own = t + seed * 97 -- nobody does anything at the same time
	local lane = (f.Index * 0.618 + seed * 0.2) % 1
	local spread = ((f.Index * 0.381 + 0.2) % 1 * 2 - 1) * roomX -- a place of its own along the tank
	local x, y, z = spread, r + (W.Y - 2 * r) * lane + 0.3 * math.sin(own * 0.9), 0
	local yaw, pitch, roll = 0.35 * math.sin(own * 0.7), 0, 0
	local asleep = false

	-- those that swim up and down the tank: angle on a long flat loop, it never runs backwards
	local loop: number? = nil
	local speed = 0.24 + 0.1 * seed
	if habit == "Laps" then
		loop = own * speed * 1.7
	elseif habit == "Flip" or habit == "Roll" then
		loop = own * speed
	elseif habit == "Reverse" then
		loop = own * speed * 0.8
	elseif habit == "Dash" then
		local n = own / 5
		loop = (math.floor(n) + smooth(0.62, 1, n % 1)) * 2.3 + own * 0.03
	elseif habit == "Nap" then
		local round = NAP + AWAKE
		local s = own % round
		loop = (math.floor(own / round) * AWAKE + math.min(s, AWAKE)) * speed
		local k = smooth(AWAKE - 2, AWAKE + 1, s) * (1 - smooth(round - 1.5, round, s))
		asleep = k > 0.5
		roll = math.pi * k
		y += (r + 0.15 * math.sin(own) + 0.15 - y) * k
	end

	if loop then
		local deep = math.min(roomZ, 0.9)
		x, z = roomX * math.sin(loop), deep * math.cos(loop)
		yaw = math.atan2(-roomX * math.cos(loop), deep * math.sin(loop)) + 0.1 * math.sin(own * 5)
		if habit == "Flip" then
			roll = math.pi
		elseif habit == "Roll" then
			roll = 2 * math.pi * smooth(0.8, 1, own / 7 % 1)
		elseif habit == "Reverse" then
			yaw += math.pi
		end
	elseif habit == "Shy" then
		local peek = smooth(0, 0.08, own / 17 % 1) * (1 - smooth(0.25, 0.33, own / 17 % 1))
		x = Plan.CastleX - 3.4 * peek + 0.15 * math.sin(own)
		y, z = r + 0.5 + 0.2 * math.sin(own * 0.8), CASTLE_BACK
		yaw = 0.5 * peek
	elseif habit == "Stare" then
		x += 0.5 * math.sin(own * 0.3)
		z, yaw = -HALF.Z, 0.05 * math.sin(own)
	elseif habit == "Bob" then
		x += 1.4 * math.sin(own * 0.21)
		y = W.Y / 2 + (W.Y / 2 - r) * math.sin(own * 0.45)
	elseif habit == "Dance" then
		y += 0.5 * math.abs(math.sin(own * 3))
		roll = 0.35 * math.sin(own * 3)
		yaw += 2 * math.pi * smooth(0.75, 1, own / 9 % 1)
	elseif habit == "Float" then
		x += 1.2 * math.sin(own * 0.13)
		y, yaw, roll = W.Y - r * 0.5, own * 0.12, 0.12 * math.sin(own * 1.3)
	elseif habit == "Sink" then
		y, z, yaw = r * 0.55, 0.3, seed * 6
	end

	local junk = habit == "Float" or habit == "Sink"
	if react then
		local near = ((f.Index * 2) % 5 - 2) * 1.8 -- they line up instead of ending in one spot
		local food = pulse(react.Fed, t, Plan.FeedSeconds)
		local tap = pulse(react.Tap, t, Plan.TapSeconds) * (1 - food)
		if junk then
			y += (if habit == "Sink" then 0.35 * math.abs(math.sin(t * 9)) else 0) * tap
		elseif tap > 0 and not asleep then
			local at = react.TapX or 0
			local away = Plan.Habits[habit].Shy
			local toX = if not away then at + near elseif habit == "Shy" then Plan.CastleX else (if at > 0 then -roomX else roomX)
			x += (toX - x) * tap
			z += ((if away then CASTLE_BACK else -HALF.Z) - z) * tap
			yaw = turn(yaw, if away then 0.25 * math.sin(t * 22) else 0, tap)
			roll *= 1 - tap
		end
		if food > 0 and not junk then
			asleep = false
			x += ((react.FedX or 0) + near + 0.3 * math.sin(own * 5) - x) * food
			y += (W.Y - r + 0.25 * math.sin(own * 7) - y) * food
			z += (0.5 * math.sin(own * 4) - z) * food
			yaw = turn(yaw, 0.4 * math.sin(own * 3), food)
			roll *= 1 - food
			pitch = 0.55 * food
		end
	end

	x = math.clamp(x, -roomX, roomX)
	z = math.clamp(z, -roomZ, roomZ)
	if not junk then
		y = math.clamp(y, r, W.Y - r)
	end
	return CFrame.new(x, y, z) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(pitch, 0, roll), asleep
end

return Plan
