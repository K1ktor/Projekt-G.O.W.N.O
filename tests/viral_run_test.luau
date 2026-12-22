-- Viral Run balance check. Run from the repo root with Lune: `lune run tests/viral_run_test`
-- For every stage: a player exactly at the stage's Fame level, with no upgrades, runs the fastest path
-- through the real moving hazards (12% slower than perfect, waits when something is in the way, a
-- small cost per jump), at several moments of the hazards' cycles. "lead" = seconds left before the
-- hater wave would catch them; getting hit once costs about HIT seconds.
-- "spare" = how many hits a runner can take and still make it; it has to fall from stage to stage
-- (mega easy -> mega hard).
-- Fails if a stage can't be beaten with one hit to spare, the ramp is broken, or a layout is broken.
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

local SKILL, JUMP_COST, HIT = 1.12, 0.12, 1.3
local GX, GS, COLS = 3, 2, 12 -- x = -36..36
local STARTS = { 1000.3, 1003.9, 1010.1, 1017.7 }
local failed = false
local function check(ok: boolean, msg: string)
	if not ok then
		failed = true
		print("FAIL " .. msg)
	end
end

local function inside(b: any, x: number, s: number, pad: number): boolean
	return math.abs(x - b.X) < b.W / 2 + pad and math.abs(s - b.S) < b.L / 2 + pad
end

-- what the runner meets at s: walls, platforms (land on them or get zapped), hazards
local function slice(i: number, s: number)
	local walls, stones, hazards = {}, {}, {}
	local hurdle = false
	for _, b in Plan.Boxes[i] do
		if math.abs(s - b.S) < b.L / 2 + 1.3 then
			if b.Kind == "Stone" then
				if math.abs(s - b.S) < b.L / 2 - 1 then
					table.insert(stones, b)
				end
			elseif b.Kind == "Hurdle" then
				hurdle = true
			else
				table.insert(walls, b)
			end
		end
	end
	for _, h in Plan.Hazards[i] do
		if math.abs(s - h.S) < math.max(h.L, if h.Kind == "Spinner" then h.W else 0) / 2 + 2 then
			table.insert(hazards, h)
		end
	end
	return walls, stones, hazards, hurdle
end

-- smallest lead (seconds) over the wave on the best path that visits the given loot spots (nil = no path),
-- and the lead at the end of the stage
local function lead(i: number, speed: number, start: number, visit: { any }): (number?, number)
	local s0 = Plan.StageStart(i)
	local def = Config.ViralRun.Stages[i]
	local wave = Plan.WaveSpeed(i, speed)
	local cost = {}
	for c = -COLS, COLS do
		cost[c] = 0
	end
	local worst, final = math.huge, 0
	for step = 2, Plan.StageLen / GS do
		local s = s0 + step * GS
		local walls, stones, hazards, hurdle = slice(i, s)
		local nextCost = {}
		for c = -COLS, COLS do
			local x = c * GX
			local free = #stones == 0
			for _, b in stones do
				free = free or math.abs(x - b.X) < b.W / 2 - 1
			end
			for _, b in walls do
				if inside(b, x, s, 1.3) then
					free = false
				end
			end
			if not free then
				continue
			end
			local belt = Plan.OnBelt(x, s)
			local v = speed * (if Plan.OnMud(x, s) then Config.ViralRun.MudMult else 1) + (if belt then belt.V.Z else 0)
			local t: number? = nil
			for d = -3, 3 do
				local from = cost[c + d]
				if from then
					local at = from + math.sqrt((d * GX) ^ 2 + GS * GS) / v * SKILL
					if not t or at < t then
						t = at
					end
				end
			end
			if not t then
				continue
			end
			for _ = 1, 120 do -- wait until nothing is in the way (now and a moment later)
				local clear = true
				for _, h in hazards do
					local feet = if h.Kind == "Spinner" then 3 else 0 -- bars are jumped
					if Plan.Hit(h, x, s, feet, start + t) or Plan.Hit(h, x, s, feet, start + t + 0.12) then
						clear = false
						break
					end
				end
				if clear then
					break
				end
				t += 0.1
			end
			nextCost[c] = t
		end
		if hurdle or #stones > 0 then
			for c, t in nextCost do
				nextCost[c] = t + JUMP_COST / 4
			end
		end
		for _, spot in visit do
			if math.abs(s - spot.S) <= GS / 2 then
				for c in table.clone(nextCost) do
					if math.abs(c * GX - spot.X) > 5 then
						nextCost[c] = nil
					end
				end
			end
		end
		local best = math.huge
		for _, t in nextCost do
			best = math.min(best, t)
		end
		if best == math.huge then
			return nil, -99
		end
		final = def.HeadStart + (step * GS + Plan.WaveBack) / wave - best
		worst = math.min(worst, final)
		cost = nextCost
	end
	return worst, final
end

local spare: { number } = {}
for i, st in Config.ViralRun.Stages do
	local speed = Plan.RunSpeed(st.Level, 0)
	local line = {}
	local spots = Plan.Loot[i]
	for k, visit in { {}, { spots[1] }, { spots[2] }, spots } do
		local name = ({ "no loot", "crate", "influencer", "all loot" })[k]
		local low, finish = math.huge, math.huge
		for _, start in STARTS do
			local l, e = lead(i, speed, start, visit)
			check(l ~= nil, string.format("stage %d, %s: no path", i, name))
			low, finish = math.min(low, l or -99), math.min(finish, e)
		end
		table.insert(line, string.format("%s %+.1fs (end %+.1fs)", name, low, finish))
		if k == 1 then
			spare[i] = finish / HIT
			check(low > HIT, string.format("stage %d is too hard: lead %.2f", i, low))
		elseif k < 4 then
			check(low > 0.5, string.format("stage %d, %s: lead %.2f", i, name, low))
		end
	end
	print(string.format("stage %2d spare %.1f lv%2d speed %.1f wave %.1f, %2d hazards | %s", i, spare[i], st.Level, speed, Plan.WaveSpeed(i, speed), #Plan.Hazards[i], table.concat(line, ", ")))
	local s0 = Plan.StageStart(i)
	for _, spot in spots do
		check(spot.S > s0 and spot.S < s0 + Plan.StageLen - 6, "loot outside stage " .. i)
		for _, b in Plan.Boxes[i] do
			check(not inside(b, spot.X, spot.S, 3), "loot inside an obstacle on stage " .. i)
		end
		for _, h in Plan.Hazards[i] do
			check(math.abs(spot.S - h.S) > h.L / 2 + 3, "loot inside a hazard on stage " .. i)
		end
		check(not Plan.OnZap(spot.X, spot.S), "loot on the glitch floor on stage " .. i)
	end
	for _, list in { Plan.Mud[i], Plan.Boost[i], Plan.Belts[i], Plan.Zaps[i] } do
		for _, p in list do
			check(math.abs(p.X) + p.W / 2 <= Plan.HalfWidth + 0.01, "pad off the track on stage " .. i)
			check(p.S - p.L / 2 > s0 and p.S + p.L / 2 < s0 + Plan.StageLen, "pad outside stage " .. i)
		end
	end
	for _, b in Plan.Boxes[i] do
		check(b.W > 0 and math.abs(b.X) + b.W / 2 <= Plan.HalfWidth + 0.01, "box off the track on stage " .. i)
	end
	for _, h in Plan.Hazards[i] do
		if h.Kind == "Door" and h.Index == 1 then
			for slot = 0, 200 do
				local open = 0
				for _, o in Plan.Hazards[i] do
					if o.Kind == "Door" and o.S == h.S and Plan.DoorOpen(o, slot * h.Period + 1) then
						open += 1
					end
				end
				check(open == h.Open, string.format("stage %d: %d open doors", i, open))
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
for i = 2, #spare do
	check(spare[i] < spare[i - 1], string.format("stage %d is not harder than stage %d", i, i - 1))
end
check(spare[1] >= 7 and spare[#spare] <= 2, "stage 1 must be mega easy and the last one mega hard")
for s = 0, Plan.Length - 1, 0.5 do
	local i, safe = Plan.Locate(s)
	local rel = s - Plan.StageStart(i)
	check(rel >= 0 and rel < Plan.Pitch and safe == (rel >= Plan.StageLen), "Locate " .. s)
end
print(if failed then "FAILED" else "OK")
process.exit(if failed then 1 else 0)
