-- BooBashPlan: geometry and pure rules of the ghost bash on Boo Hollow, shared by BooBashService, UI/BooBash,
-- IslandDecor/BooHollowDecor (it builds the manor) and tests/boo_bash_test.
-- Numbers live in Config.BooBash. Offsets are studs from the island centre; the bridge comes from -Z.
--
-- Which window shows what is a pure function of the seed of the game, so nothing has to be sent during it.
local Config = require(script.Parent.Config)

local C = Config.BooBash

local Plan = {}

Plan.Plaza = Vector3.new(0, 0, 14) -- players stand here
Plan.PlazaRadius = 24
Plan.Front = 62 -- Z of the manor's front wall, it faces -Z
Plan.PrizeRadius = 34
Plan.WindowSize = Vector3.new(13, 11, 0)
Plan.Windows = {} :: { Vector3 } -- middle of each window
for _, y in { 11, 26, 41 } do
	for _, x in { -34.5, -11.5, 11.5, 34.5 } do
		table.insert(Plan.Windows, Vector3.new(x, y, Plan.Front))
	end
end

export type Pops = { [number]: string } -- window -> "Ghost" | "Gold" | "Pumpkin"

function Plan.BeatLength(beat: number): number
	return C.BeatFirst + (C.BeatLast - C.BeatFirst) * (beat - 1) / (C.Beats - 1)
end

-- s from the start of the game to the start of this beat (1..Beats + 1)
local starts = { 0 }
for beat = 1, C.Beats do
	starts[beat + 1] = starts[beat] + Plan.BeatLength(beat)
end
function Plan.BeatStart(beat: number): number
	return starts[beat]
end
Plan.Length = starts[C.Beats + 1]

function Plan.BeatAt(t: number): number?
	if t < 0 then
		return nil
	end
	for beat = 1, C.Beats do
		if t < starts[beat + 1] then
			return beat
		end
	end
	return nil
end

local cache: { [number]: { Pops } } = {}
local function roll(seed: number): { Pops }
	local state = (seed * 7919 + 13) % 2147483647
	local function pick(n: number): number
		state = state * 48271 % 2147483647
		return state % n + 1
	end
	local out: { Pops } = {}
	local before: Pops = {}
	for beat = 1, C.Beats do
		local kinds = { "Ghost" }
		if beat > 3 then
			table.insert(kinds, "Ghost")
		end
		if beat > 14 then
			table.insert(kinds, "Ghost")
		end
		if beat % 8 == 0 then
			table.insert(kinds, "Gold")
		end
		if beat > 5 then
			table.insert(kinds, "Pumpkin")
		end
		if beat > 18 then
			table.insert(kinds, "Pumpkin")
		end
		-- never a window that was just open: a late tap must not hit the next one
		local free = {}
		for i in Plan.Windows do
			if not before[i] then
				table.insert(free, i)
			end
		end
		local pops: Pops = {}
		for _, kind in kinds do
			pops[table.remove(free, pick(#free)) :: number] = kind
		end
		out[beat] = pops
		before = pops
	end
	return out
end

function Plan.Pops(seed: number, beat: number): Pops
	if not cache[seed] then
		cache = { [seed] = roll(seed) }
	end
	return cache[seed][beat] or {}
end

-- may this window be hit at time t (s from the start)? A bit of lateness is forgiven.
function Plan.CanHit(seed: number, beat: number, window: number, t: number): string?
	if beat < 1 or beat > C.Beats or beat % 1 ~= 0 or t < starts[beat] - 0.1 or t > starts[beat + 1] + C.Slack then
		return nil
	end
	return Plan.Pops(seed, beat)[window]
end

function Plan.Points(kind: string): number
	return if kind == "Gold" then C.GoldPoints elseif kind == "Pumpkin" then C.PumpkinPoints else 1
end

function Plan.OnPlaza(at: Vector3): boolean
	local d = at - Plan.Plaza
	return Vector3.new(d.X, 0, d.Z).Magnitude < Plan.PlazaRadius and d.Y > -5 and d.Y < 30
end

function Plan.Prize(count: number): any
	local best = nil
	for _, p in C.Prizes do
		if count >= p.Count then
			best = p
		end
	end
	return best
end

return Plan
