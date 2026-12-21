-- Viral Run balance check. Run from the repo root with Lune: `lune run tests/viral_run_test`
-- For every stage: a player exactly at the stage's Fame level, with no speed upgrades, runs the
-- fastest path around the obstacles (12% slower than perfect, +0.25 s per row of sliding blocks).
-- Fails if a stage can't be beaten, or if loot / pads overlap an obstacle.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local process = require("@lune/process")

local cache = {}
local function load(name: string): any
	if cache[name] == nil then
		local env = {
			Color3 = roblox.Color3, Vector3 = roblox.Vector3, Enum = roblox.Enum, CFrame = roblox.CFrame,
			script = { Parent = setmetatable({}, { __index = function(_, k) return k end }) },
			require = load,
		}
		cache[name] = luau.load(fs.readFile("src/shared/" .. name .. ".luau"), { debugName = name, environment = env, injectGlobals = true })()
	end
	return cache[name]
end
local Config = load("Config")
local Plan = load("ViralRunPlan")

local SKILL, MOVER_COST, BODY = 1.12, 0.25, 1.3
local GRID, COLS = 2, 15 -- x = -30..30
local failed = false
local function check(ok: boolean, msg: string)
	if not ok then
		failed = true
		print("FAIL " .. msg)
	end
end

local function solid(i: number, x: number, s: number): boolean
	for _, b in Plan.Boxes[i] do
		if (b.Kind == "Wall" or b.Kind == "Pillar") and math.abs(x - b.X) < b.W / 2 + BODY and math.abs(s - b.S) < b.L / 2 + BODY then
			return true
		end
	end
	return false
end

-- smallest lead (seconds) over the wave on the best path that visits the given loot spots; nil = no path
local function lead(i: number, speed: number, visit: { number }): number?
	local s0 = Plan.StageStart(i)
	local wave = Config.ViralRun.Stages[i]
	local cost = {}
	for c = -COLS, COLS do
		cost[c] = 0 -- any lane at the start
	end
	local worst = math.huge
	for step = 1, Plan.StageLen / GRID do
		local s = s0 + step * GRID
		local nextCost = {}
		for c = -COLS, COLS do
			if not solid(i, c * GRID, s) then
				for d = -4, 4 do
					local from = cost[c + d]
					if from then
						local v = speed * (if Plan.OnMud(c * GRID, s) then Config.ViralRun.MudMult else 1)
						local t = from + math.sqrt(d * d + 1) * GRID / v * SKILL
						if not nextCost[c] or t < nextCost[c] then
							nextCost[c] = t
						end
					end
				end
			end
		end
		for _, k in visit do
			local spot = Plan.LootSpots[k]
			if math.abs(s - s0 - spot.S) < GRID / 2 + 0.01 then
				for c in table.clone(nextCost) do
					if math.abs(c * GRID - spot.X) > 5 then
						nextCost[c] = nil
					end
				end
			end
		end
		local rows = {}
		for _, b in Plan.Boxes[i] do
			if b.Kind == "Mover" and b.S == s and not rows[b.S] then
				rows[b.S] = true
				for c, t in nextCost do
					nextCost[c] = t + MOVER_COST
				end
			end
		end
		local best = math.huge
		for _, t in nextCost do
			best = math.min(best, t)
		end
		if best == math.huge then
			return nil
		end
		worst = math.min(worst, wave.HeadStart + (step * GRID + Plan.WaveBack) / wave.WaveSpeed - best)
		cost = nextCost
	end
	return worst
end

local NAMES = { "no loot", "crate 1", "crate 2", "influencer", "all three" }
for i, st in Config.ViralRun.Stages do
	local speed = Plan.RunSpeed(st.Level, 0)
	local line = {}
	for k, visit in { {}, { 1 }, { 2 }, { 3 }, { 1, 2, 3 } } do
		local l = lead(i, speed, visit)
		table.insert(line, string.format("%s %s", NAMES[k], if l then string.format("%+.2fs", l) else "NO PATH"))
		check(l ~= nil and (k == 5 or l > 0.35), string.format("stage %d, %s: lead %s", i, NAMES[k], tostring(l)))
	end
	print(string.format("stage %2d lv%2d speed %.1f wave %.1f | %s", i, st.Level, speed, st.WaveSpeed, table.concat(line, ", ")))
	for _, spot in Plan.LootSpots do
		check(not solid(i, spot.X, Plan.StageStart(i) + spot.S), "loot inside an obstacle on stage " .. i)
	end
	for _, pads in { Plan.Mud[i], Plan.Boost[i] } do
		for _, p in pads do
			check(math.abs(p.X) + p.W / 2 <= Plan.HalfWidth, "pad off the track on stage " .. i)
			for _, b in Plan.Boxes[i] do
				check(math.abs(p.S - b.S) >= (p.L + b.L) / 2, "pad under an obstacle on stage " .. i)
			end
		end
	end
	for id in st.Crates do
		check(Config.Crates[id] ~= nil, "unknown crate " .. id)
	end
	for r in st.Rarities do
		check(Config.Rarities[r] ~= nil, "unknown rarity " .. r)
	end
	local prev = Config.ViralRun.Stages[i - 1]
	check(not prev or (st.Level > prev.Level and st.WaveSpeed > prev.WaveSpeed), "stages must get harder: " .. i)
end
for s = 0, Plan.Length - 1, 0.5 do
	local i, safe = Plan.Locate(s)
	local rel = s - Plan.StageStart(i)
	check(rel >= 0 and rel < Plan.Pitch and safe == (rel >= Plan.StageLen), "Locate " .. s)
end
print(if failed then "FAILED" else "OK")
process.exit(if failed then 1 else 0)
