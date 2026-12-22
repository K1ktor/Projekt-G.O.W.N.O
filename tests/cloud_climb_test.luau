-- Cloud Climb: every jump must be possible, every stage harder than the last, plus the server flow on
-- mocked Roblox APIs. Run from the repo root with Lune: `lune run tests/cloud_climb_test`
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local process = require("@lune/process")
local V3, CF = roblox.Vector3, roblox.CFrame

local failed = 0
local function check(ok: any, msg: string)
	if not ok then
		failed += 1
		print("FAIL " .. msg)
	end
end

----------------------------------------------------------------------
-- Mocks
----------------------------------------------------------------------
local clock = 100000
local function signal(): any
	local s = { fns = {} }
	function s:Connect(fn) table.insert(self.fns, fn) end
	function s:Fire(...) for _, fn in self.fns do fn(...) end end
	return s
end
local made: { any } = {}
local function inst(class: string, props: any?): any
	local o = props or {}
	o.ClassName, o.attrs, o.Triggered = class, {}, signal()
	function o:SetAttribute(k, v) self.attrs[k] = v end
	function o:GetAttribute(k) return self.attrs[k] end
	function o:IsA(c) return c == class or (c == "BasePart" and class == "Part") end
	function o:Destroy() self.Parent = nil end
	function o:FindFirstChild() return nil end
	table.insert(made, o)
	return o
end
local players: any = { list = {}, PlayerRemoving = signal() }
function players:GetPlayers() return table.clone(self.list) end
local toasts, leave = {}, signal()
local remotes = { Event = function(name)
	return {
		FireClient = function(_, p, text) table.insert(toasts, tostring(text)) end,
		FireAllClients = function() end,
		OnServerEvent = if name == "CloudClimbLeave" then leave else signal(),
	}
end }
local registry: any = {}
local cache: any = {}
local env: any
local function load(name: any): any
	if name == "Registry" then return registry end
	if name == "Remotes" then return remotes end
	if name == "Sounds" then return { PlayAt = function() end } end
	if cache[name] == nil then
		cache[name] = luau.load(fs.readFile("src/shared/" .. name .. ".luau"), { debugName = name, environment = env, injectGlobals = true })()
	end
	return cache[name]
end
local names = setmetatable({}, { __index = function(_, k) return k end })
local replicated = setmetatable({}, { __index = function() return names end })
local stop = {}
env = {
	Color3 = roblox.Color3, Vector3 = V3, CFrame = CF, Enum = roblox.Enum,
	script = { Parent = setmetatable({ Parent = names }, { __index = function(_, k) return k end }) },
	require = load, workspace = { GetServerTimeNow = function() return clock end, FindFirstChild = function() return nil end },
	game = { GetService = function(_, n) return if n == "Players" then players else replicated end },
	Instance = { new = function(c) return inst(c) end },
	os = { clock = function() return clock end, time = function() return math.floor(clock) end },
	task = { wait = function() error(stop) end, spawn = function(f, ...) f(...) end },
	typeof = function(v) return if type(v) == "table" and v.ClassName then "Instance" else typeof(v) end,
	warn = function(...) failed += 1; print("WARN", ...) end,
}
local Config = load("Config")
local Plan = load("CloudClimbPlan")
local C = Config.CloudClimb

----------------------------------------------------------------------
-- Course: jumps
----------------------------------------------------------------------
local G = 196.2
-- edge to edge distance a jump covers when it lands `up` studs higher (nil = too high)
local function reach(up: number): number?
	local d = C.JumpPower ^ 2 - 2 * G * up
	return if d > 0 then (C.JumpPower + math.sqrt(d)) / G * C.WalkSpeed else nil
end
local function gap(a, b): number
	return V3.new(a.Pos.X - b.Pos.X, 0, a.Pos.Z - b.Pos.Z).Magnitude - a.R - b.R
end

-- one player who waits `react` seconds on every cloud before going on; false = a cloud was gone
local function survives(stage: number, react: number, t0: number): boolean
	local st = C.Stages[stage]
	local t = t0
	local prev: any = Plan.Pads[stage]
	local route = {}
	for _, c in Plan.Clouds do
		if c.Stage == stage then table.insert(route, c) end
	end
	table.insert(route, Plan.Pads[stage + 1])
	for i, c in route do
		-- leave prev: walk over it, then fly
		local air = reach(c.Pos.Y - prev.Pos.Y) :: number / C.WalkSpeed
		local walk = if i == 1 then 0 else prev.R * 2 / C.WalkSpeed
		local stay = walk + (if i == 1 then 0 else react)
		if prev.Kind == "Puff" and stay > st.Life then
			return false
		end
		if c.Kind == "Blink" and prev.Kind ~= "Blink" then
			-- from a safe spot you wait for the cloud to come back
			while true do
				local on, left = Plan.Blink(c, t + stay + air)
				if on and left > (st.On :: number) * 0.7 then break end
				t += 0.05
			end
		elseif prev.Kind == "Blink" then
			local _, left = Plan.Blink(prev, t)
			if stay > left then return false end
			if c.Kind == "Blink" and not Plan.Blink(c, t + stay + air) then return false end
		end
		t += stay + air
		prev = c
	end
	return true
end

local last: any = Plan.Pads[1]
local lastStage, spareBefore, hardBefore = 0, math.huge, 0
local clouds = {}
for _, c in Plan.Clouds do table.insert(clouds, c) end
for i = 1, Plan.StageCount do
	last = Plan.Pads[i]
	local worst, count = 0, 0
	for _, c in clouds do
		if c.Stage == i then
			count += 1
			local r = reach(c.Pos.Y - last.Pos.Y)
			check(r and gap(c, last) > 1, ("stage %d cloud %d: bad step"):format(i, count))
			worst = math.max(worst, gap(c, last) / (r or 0.01))
			last = c
		end
	end
	local pad = Plan.Pads[i + 1]
	worst = math.max(worst, gap(pad, last) / (reach(pad.Pos.Y - last.Pos.Y) or 0.01))
	-- longest wait per cloud that still works
	local spare = 0
	for r = 0, 3, 0.05 do
		local ok = true
		for k = 0, 9 do ok = ok and survives(i, r, 1000 + k * 0.37) end
		if not ok then break end
		spare = r
	end
	print(("stage %d %-15s %2d clouds, height %3.0f, longest jump %2.0f%% of max, spare time per cloud %.2fs, walk %3.0fs"):format(
		i, C.Stages[i].Name, count, pad.Pos.Y, worst * 100, spare, Plan.StageLength(i) / C.WalkSpeed))
	check(worst <= 0.8, "jump too long for a phone on stage " .. i)
	check(worst > hardBefore, "jumps must get longer, stage " .. i)
	check(spare >= 0.4, "not enough time on stage " .. i)
	check(spare < spareBefore, "time must get shorter, stage " .. i)
	hardBefore, spareBefore = worst, spare
end
-- falling from a stage must not land on something lower before the reset
for _, a in clouds do
	for _, b in clouds do
		local d = V3.new(a.Pos.X - b.Pos.X, 0, a.Pos.Z - b.Pos.Z).Magnitude
		if a ~= b and a.Pos.Y > b.Pos.Y and d < a.R + b.R + 1 then
			check(b.Pos.Y < Plan.FallY(a.Stage), ("stage %d hangs over stage %d"):format(a.Stage, b.Stage))
			check(a.Pos.Y - b.Pos.Y > 16, "no head room")
		end
	end
	check(a.Pos.Z - a.R > 4, "cloud over the island")
end

----------------------------------------------------------------------
-- Server flow
----------------------------------------------------------------------
local zone = { Id = "cloud", Name = "Cloud Kingdom", MinLevel = 50, Center = V3.new(-2780, 44, 0), HalfX = 460, HalfZ = 340 }
local origin = Plan.Origin(zone.Center, zone.HalfX)
local out = Plan.World(origin, V3.new(0, 0, 50))
check(math.abs(out.X - -3290) < 0.01 and math.abs(out.Z - -58) < 0.01 and math.abs(out.Y - 44) < 0.01, "goes west over the void")
check((Plan.Local(origin, out) - V3.new(0, 0, 50)).Magnitude < 0.01, "Local undoes World")

local opened, xp, cash, busy, openOk = {}, 0, 0, false, true
local datas: any = {}
registry.MapService = { GetZones = function() return { zone } end, CanEnter = function(_, p) return p.level >= 50 end }
registry.DataService = { Get = function(p) return datas[p] end, AddCash = function(_, n) cash += n end }
registry.CrateService = {
	OpenCrate = function(_, p, id, free) if openOk then table.insert(opened, { p, id, free }) return {} end return nil end,
	IsCarryingOnFoot = function() return busy end,
}
registry.LevelService = { AddXP = function(_, _, n) xp += n end }
registry.InfluencerService = { GetIncomePerSecond = function() return 10 end }

local Svc = luau.load(fs.readFile("src/server/Services/CloudClimbService.luau"), { debugName = "CloudClimbService", environment = env, injectGlobals = true })()
Svc:Init()
pcall(Svc.Start, Svc)
local prompt
for _, o in made do if o.ClassName == "ProximityPrompt" then prompt = o end end
check(prompt, "chest prompt")

local function newPlayer(level: number): any
	local p = inst("Player", { DisplayName = "P" .. #players.list, UserId = #players.list + 1, level = level, Parent = players })
	local hum = inst("Humanoid", { Health = 100, WalkSpeed = 36, JumpPower = 75, HipHeight = 2, RigType = roblox.Enum.HumanoidRigType.R15 })
	local root = inst("Part", { Position = V3.new(0, 0, 0), Size = V3.new(2, 2, 1) })
	local char = inst("Model", { Parent = {} })
	char.FindFirstChildOfClass = function() return hum end
	char.FindFirstChild = function(_, n) return if n == "HumanoidRootPart" then root else nil end
	char.PivotTo = function(_, cf) root.Position = cf.Position end
	p.Character, p.root, p.hum = char, root, hum
	datas[p] = {}
	table.insert(players.list, p)
	return p
end
local function put(p, l) p.root.Position = Plan.World(origin, l + V3.new(0, 3, 0)) end
local function run(s: number) for _ = 1, math.ceil(s / 0.1) do clock += 0.1; Svc._step() end end
local function pad(i) return Plan.Pads[i].Pos end
local function where(p) return Plan.Local(origin, p.root.Position) end

local low = newPlayer(10)
put(low, pad(1)); run(1)
check(low:GetAttribute("InCloudClimb") == nil, "level gate")
table.remove(players.list)

local ann = newPlayer(60)
busy = true
put(ann, pad(1)); run(1)
check(ann:GetAttribute("InCloudClimb") == nil, "not with a crate in hands")
busy = false
run(0.2)
check(ann:GetAttribute("InCloudClimb") == 1, "stepping on the dock starts it")
check(ann:GetAttribute("CloudClimbWalk") == 36 and ann:GetAttribute("CloudClimbJump") == 75, "remembers the normal speed")
put(ann, V3.new(0, 0, -20)); run(0.2)
check(ann:GetAttribute("InCloudClimb") == nil, "walking back to the island ends it")

local function climb(p, falls: number)
	put(p, pad(1)); run(0.2)
	for i = 1, Plan.StageCount do
		local cloud
		for _, c in clouds do if c.Stage == i then cloud = c end end
		for _ = 1, falls do
			put(p, cloud.Pos); run(1)
			put(p, V3.new(cloud.Pos.X, Plan.FallY(i) - 1, cloud.Pos.Z)); run(0.1)
			check((where(p) - pad(i)).Magnitude < 7, "a fall goes back to the start of stage " .. i)
			check(p:GetAttribute("InCloudClimb") == i, "still on the course")
		end
		put(p, cloud.Pos); run(Plan.MinSeconds(i) + 0.2)
		put(p, pad(i + 1)); run(0.2)
		check(p:GetAttribute("InCloudClimb") == i + 1, "reached pad " .. i + 1)
	end
end
put(ann, pad(1)); run(0.2)
put(ann, pad(2)); run(0.2)
check(ann:GetAttribute("InCloudClimb") == 1 and (where(ann) - pad(1)).Magnitude < 7, "too fast = teleport, back to the pad")
put(ann, pad(Plan.StageCount + 1)); run(0.2)
prompt.Triggered:Fire(ann)
check(#opened == 0, "no chest without climbing")

put(ann, V3.new(0, 0, -20)); run(0.2)
climb(ann, 1)
check(ann:GetAttribute("CloudClimbFalls") == Plan.StageCount, "falls are counted")
openOk = false
prompt.Triggered:Fire(ann)
check((ann:GetAttribute("CloudChestReadyAt") or 0) <= clock, "a failed opening doesn't use up the chest")
openOk = true
prompt.Triggered:Fire(ann)
prompt.Triggered:Fire(ann)
check(#opened == 1 and opened[1][2] == C.Reward and opened[1][3] == true, "one chest")
check(xp == C.Fame and cash == 0, "no perfect bonus after a fall")
check(datas[ann].CloudClimb.ReadyAt == ann:GetAttribute("CloudChestReadyAt"), "cooldown is saved")
put(ann, V3.new(0, pad(Plan.StageCount + 1).Y - 14, Plan.Pads[Plan.StageCount + 1].Pos.Z)); run(0.2)
check(ann:GetAttribute("InCloudClimb") == nil and where(ann).Z < Plan.DockFrom, "jumping off the top brings you back to the island")

climb(ann, 0)
prompt.Triggered:Fire(ann)
check(#opened == 1, "still on cooldown")
leave:Fire(ann)
check(ann:GetAttribute("InCloudClimb") == nil and where(ann).Z < Plan.DockFrom, "LEAVE")
clock += C.Cooldown
climb(ann, 0)
prompt.Triggered:Fire(ann)
check(#opened == 2 and xp == C.Fame * 2 + C.PerfectFame and cash == C.PerfectSeconds * 10, "perfect run bonus")

leave:Fire(ann)
put(ann, pad(1)); run(0.2)
ann.hum.Health = 0; run(0.2)
check(ann:GetAttribute("InCloudClimb") == nil, "death ends it")
ann.hum.Health = 100
put(ann, pad(1)); run(0.2)
ann.root.Position = V3.new(0, 5, 0); run(0.2)
check(ann:GetAttribute("InCloudClimb") == nil and ann.root.Position.X == 0, "BASE button ends it and doesn't pull you back")

print(if failed == 0 then "cloud_climb_test OK" else failed .. " FAILED")
process.exit(if failed == 0 then 0 else 1)
