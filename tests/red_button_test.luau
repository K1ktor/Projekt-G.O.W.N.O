-- DO NOT PRESS button. Run from the repo root: `lune run tests/red_button_test`
-- Checks the texts, the bag of gags, that nobody can land in a base, the rules of RedButtonService and runs every gag
-- of the real RedButton.client on small stand-ins (also when it is cut off by the next press).
-- `lune run tests/red_button_test <file.json>` also writes the parts of every gag at a few moments, for pictures.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local V3, CF = roblox.Vector3, roblox.CFrame

local failed = 0
local function check(ok: any, msg: string)
	if not ok then
		failed += 1
		print("FAIL " .. msg)
	end
end

----------------------------------------------------------------------
-- Clock and threads
----------------------------------------------------------------------
local DT = 1 / 30
local clock = 100
local sleeping: { { At: number, Co: thread, From: number } } = {}
local function resume(co: thread, ...: any)
	local ok, err = coroutine.resume(co, ...)
	check(ok, "error: " .. tostring(err))
end
local function wait(t: number?): number
	table.insert(sleeping, { At = clock + math.max(t or 0, DT), Co = coroutine.running(), From = clock })
	return coroutine.yield()
end
local function spawn(fn: any, ...: any)
	resume(coroutine.create(fn), ...)
end
local onFrame: (() -> ())? = nil
local function advance(seconds: number)
	local stop = clock + seconds
	while clock < stop do
		clock += DT
		local due = {}
		for i = #sleeping, 1, -1 do
			if sleeping[i].At <= clock + 1e-6 then
				table.insert(due, 1, table.remove(sleeping, i))
			end
		end
		for _, s in due do
			resume(s.Co, clock - s.From)
		end
		if onFrame then
			onFrame()
		end
	end
end

----------------------------------------------------------------------
-- Stand-ins
----------------------------------------------------------------------
local function signal(): any
	local fns = {}
	return {
		Connect = function(_, fn) table.insert(fns, fn) end,
		Fire = function(_, ...) for _, fn in fns do spawn(fn, ...) end end,
		Wait = function() return wait(DT) end,
	}
end
local made = 0
local M: any = {}
local function inst(class: string, props: any?): any
	local raw: any = { ClassName = class, Name = class, Kids = {}, Attrs = {}, Triggered = signal() }
	made += 1
	local o
	o = setmetatable({}, {
		__index = function(_, k)
			if k == "Position" and raw.CFrame then return raw.CFrame.Position end
			if raw[k] ~= nil then return raw[k] end
			return M[k]
		end,
		__newindex = function(_, k, v)
			if k == "Parent" then
				if raw.Parent then
					local at = table.find(raw.Parent.Kids, o)
					if at then table.remove(raw.Parent.Kids, at) end
				end
				if v then table.insert(v.Kids, o) end
			elseif k == "CFrame" then
				local p = v.Position
				check(p.X == p.X and p.Y == p.Y and p.Z == p.Z, "a part at NaN")
			end
			raw[k] = v
		end,
	})
	for k, v in props or {} do o[k] = v end
	return o
end
function M:FindFirstChild(n) for _, k in self.Kids do if k.Name == n then return k end end return nil end
M.WaitForChild = M.FindFirstChild
function M:FindFirstChildOfClass(c) for _, k in self.Kids do if k.ClassName == c then return k end end return nil end
function M:FindFirstChildWhichIsA(c) for _, k in self.Kids do
	local hit = if k.ClassName == c then k else k:FindFirstChildWhichIsA(c)
	if hit then return hit end
end return nil end
function M:IsA(c) return self.ClassName == c or c == "BasePart" and self.ClassName == "Part" end
function M:GetAttribute(k) return self.Attrs[k] end
function M:SetAttribute(k, v) self.Attrs[k] = v end
function M:Destroy() self.Parent = nil; self.Gone = true end
function M:PivotTo(cf) self:FindFirstChild("HumanoidRootPart").CFrame = cf end
function M:ChangeState() end
function M:Emit(n) check(n > 0, "emits nothing") end
function M:RequestStreamAroundAsync() end

local random = Random
if not random then
	random = { new = function(seed)
		local s = (seed or 7) % 2147483647 + 1
		local function nxt() s = s * 48271 % 2147483647; return s / 2147483647 end
		return {
			NextNumber = function(_, a, b) a, b = a or 0, b or 1; return a + (b - a) * nxt() end,
			NextInteger = function(_, a, b) return a + math.floor(nxt() * (b - a + 1)) end,
			NextUnitVector = function() return V3.new(nxt() - 0.5, nxt() - 0.5, nxt() + 0.01).Unit end,
		}
	end } :: any
end

local workspaceStub = inst("Workspace")
local people: { any } = {}
local function newPlayer(name: string, id: number, pos: any): any
	local char = inst("Model", { Name = name })
	inst("Part", { Name = "HumanoidRootPart", Parent = char, CFrame = CF.new(pos), AssemblyLinearVelocity = V3.zero, Anchored = false })
	inst("Part", { Name = "Head", Parent = char, CFrame = CF.new(pos + V3.new(0, 1.5, 0)) })
	inst("Humanoid", { Parent = char, Health = 100, PlatformStand = false })
	return inst("Player", { Name = name, DisplayName = name, UserId = id, Character = char })
end
local function rootOf(p: any): any
	return p.Character:FindFirstChild("HumanoidRootPart")
end

local tagged: { any } = {}
local sounds: { [string]: number } = {}
local remotes: any = {}
local function event(name: string): any
	remotes[name] = remotes[name] or { OnClientEvent = signal(), Sent = {} }
	local r = remotes[name]
	r.FireAllClients = function(_, ...) table.insert(r.Sent, { ... }) end
	r.FireClient = function(_, ...) table.insert(r.Sent, { ... }) end
	return r
end
local services: any = {
	Players = { GetPlayers = function() return people end, PlayerRemoving = signal(), GetPlayerByUserId = function(_, id) for _, p in people do if p.UserId == id then return p end end return nil end },
	CollectionService = { AddTag = function(_, m) table.insert(tagged, m) end, GetTagged = function() return tagged end },
	RunService = { Heartbeat = signal() },
	TweenService = { Create = function(_, i, _, goal) return { Play = function() for k, v in goal do i[k] = v end end } end },
}
local modules: any = {}
local function node(path: string): any
	return setmetatable({}, { __index = function(_, k)
		if k == "Parent" then return node((path:gsub("/[^/]+$", ""))) end
		if k == "WaitForChild" then return function(_, n) return node(path .. "/" .. n) end end
		if k == "Path" then return path end
		return node(path .. "/" .. k)
	end })
end
services.ReplicatedStorage = node("RS")

local env: any = {}
for k, v in roblox :: any do env[k] = v end
env.CFrame = setmetatable({ lookAt = function(p, q, up) -- Lune's own one is transposed
	local l = (q - p).Unit
	up = up or V3.yAxis
	if math.abs(l:Dot(up)) > 0.9999 then up = V3.xAxis end
	local r = l:Cross(up).Unit
	return CF.fromMatrix(p, r, r:Cross(l), -l)
end }, { __index = CF }) :: any
env.Random = random
env.TweenInfo = { new = function() return {} end }
env.Instance = { new = inst }
env.typeof = function(v) return if type(v) == "table" then "Instance" else typeof(v) end
env.game = { GetService = function(_, n) return services[n] end }
env.workspace = workspaceStub
env.warn = function(...) check(false, "warning: " .. table.concat({ ... }, " ")) end
env.os = { clock = function() return clock end }
env.task = { wait = wait, spawn = function(fn, ...) if type(fn) == "thread" then resume(fn, ...) else spawn(fn, ...) end end, delay = function(t, fn) spawn(function() wait(t); fn() end) end }
env.require = function(n) return assert(modules[n.Path], "no module " .. n.Path) end
local function run(path: string, where: string): any
	local e = table.clone(env)
	e.script = node(where)
	return luau.load(fs.readFile(path), { debugName = path, environment = e, injectGlobals = true })()
end

local Plan = run("src/shared/RedButtonPlan.luau", "RS/Shared/RedButtonPlan")
local Sounds = fs.readFile("src/shared/Sounds.luau")
modules["RS/Shared/RedButtonPlan"] = Plan
modules["RS/Shared/Remotes"] = { Event = event }
modules["RS/Shared/Sounds"] = { PlayAt = function(key, where)
	check(Sounds:find("\n\t" .. key .. " = {"), "no sound " .. key)
	check(where ~= nil, "sound nowhere: " .. key)
	sounds[key] = (sounds[key] or 0) + 1
end }
check(fs.readFile("src/shared/Remotes.luau"):find('"RedButtonFx"', 1, true), "remote missing")

----------------------------------------------------------------------
-- Texts, bag, place
----------------------------------------------------------------------
local function text(t: string)
	check(#t <= Plan.MaxText, `{#t} characters: {t}`)
	check(not t:find("[^\32-\126]"), "plain characters only: " .. t)
end
for _, list in { Plan.After, Plan.Quiet, Plan.Guard.Start, Plan.Guard.Middle, Plan.Guard.End, { Plan.First, Plan.StreakLong } } do
	for _, t in list do text(t) end
end
for _, t in Plan.Milestones do text(t) end
local all = table.clone(Plan.Gags)
table.insert(all, Plan.Finale)
for _, g in all do
	local last = -1
	for _, l in g.Lines do
		text(l[2])
		check(l[1] > last and l[1] < g.Time, g.Id .. ": line at a wrong time")
		last = l[1]
	end
	check(g.Lines[1][1] == 0, g.Id .. ": the sign says nothing at the press")
end
local dice = random.new(5)
local function roll(n: number): number return dice:NextInteger(1, n) end
do
	local bag, seen, last = {}, {}, nil
	for i = 1, 200 do
		local g = Plan.Next(bag, i, last, roll)
		check(g.Id ~= last, "the same gag twice in a row: " .. g.Id)
		check((g == Plan.Finale) == (i % Plan.FinaleEvery == 0), "finale at " .. i)
		seen[g.Id] = (seen[g.Id] or 0) + 1
		last = g.Id
	end
	for _, g in all do check((seen[g.Id] or 0) >= 8, g.Id .. " is rare") end
	check(Plan.Verdict(1, 1, "Bob", "", roll) == Plan.Milestones[1], "milestone")
	check(Plan.Verdict(12, 5, "Bob", "", roll) == "Bob, WE NEED TO TALK", "streak")
	check(Plan.Verdict(12, 5, "%1", "", roll) == "%1, WE NEED TO TALK", "name with %")
	check(Plan.Verdict(12, 5, string.rep("W", 40), "", roll) == Plan.StreakLong, "long name")
	for _ = 1, 100 do
		check(Plan.Pick(Plan.After, Plan.After[3], roll) ~= Plan.After[3], "the sign repeats itself")
	end
end

-- the map: bases start at x = 84 (|z| 45..221), boulevard |z| < 24, G = 196.2, 20 walking + 16 Sprint Track
local PLOT, ROAD, G, SPEED = 84, 24, 196.2, 36
local home = Plan.CFrame()
local center = Plan.Center()
check(home.LookVector.X < -0.99, "the machine looks away from the spawn")
check(center.X + Plan.Reach < PLOT and math.abs(center.Z) - Plan.Reach > ROAD, "the crowd stands in a base or on the road")
check(Plan.X + Plan.Radius < PLOT, "the machine stands in a base")
local gl = Plan.Glove
local flight = 2 * gl.Up / G
check(gl.Down > flight, "stands up in the air")
check(home.LookVector.X * gl.Out < 0 and center.X - Plan.Reach - gl.Out * gl.Down > -PLOT, "the glove throws into a base")
local hopTime = 2 * Plan.Foot.Hop / G
check(center.X + Plan.Reach + hopTime * SPEED < PLOT + 4, "the foot throws into a base")

----------------------------------------------------------------------
-- RedButtonService
----------------------------------------------------------------------
local busyPeople, optedOut = {}, {}
local dataOf: any = {}
local dismounted: any = {}
modules["Srv/Registry"] = {
	MountService = { Dismount = function(p) dismounted[p] = true; return true end },
	PrankService = { IsFree = function(p) return not busyPeople[p] end, OptedOut = function(p) return optedOut[p] == true end },
	DataService = { Get = function(p) dataOf[p] = dataOf[p] or { Stats = {} }; return dataOf[p] end },
}
local map, decor, machine = inst("Folder", { Name = "Map", Parent = workspaceStub }), inst("Folder", { Name = "Decor" }), inst("Model", { Name = "RedButtonMachine" })
decor.Parent, machine.Parent = map, decor
local button = inst("Part", { Name = "Button", Parent = machine, CFrame = home * CF.new(Plan.Button), Transparency = 0 })
local beacon = inst("Part", { Name = "Beacon", Parent = machine, CFrame = home * CF.new(0, 21, 2), Color = roblox.Color3.new(1, 0.5, 0) })
local labels = {}
for _, n in { "Screen", "Counter" } do
	labels[n] = inst("TextLabel", { Parent = inst("SurfaceGui", { Parent = inst("Part", { Name = n, Parent = machine }) }), Text = "" })
end
local a = newPlayer("Ann", 1, center + V3.new(3, 3, 0))
local b = newPlayer("Bob", 2, center + V3.new(-3, 3, 4))
local far = newPlayer("Far", 3, center + V3.new(-40, 3, 0))
people = { a, b, far }
local service = run("src/server/Services/RedButtonService.luau", "Srv/Services/RedButtonService")
service:Init()
spawn(function() service:Start() end)
local prompt = button:FindFirstChildOfClass("ProximityPrompt")
local fx = event("RedButtonFx")
local function press(p: any): any
	local before = #fx.Sent
	prompt.Triggered:Fire(p)
	return if #fx.Sent > before then fx.Sent[#fx.Sent] else nil
end
check(#tagged == 1, "the machine has no tag")
check(not press(far) and prompt.Enabled ~= false, "pressed from far away")
busyPeople[a] = true
check(not press(a) and #event("Notify").Sent == 1, "a busy player presses")
press(a)
check(#event("Notify").Sent == 1, "the refusal is spammed")
busyPeople[a] = nil

local first = press(a)
check(first and labels.Counter.Text == "TIMES PRESSED: 1" and dataOf[a].Stats.RedButton == 1, "press does not count")
check(not press(b) and prompt.Enabled == false, "no break between presses")
advance(9 + Plan.Rest)
check(labels.Screen.Text == Plan.Milestones[1] and prompt.Enabled, "the machine does not wake up again")

-- who is thrown: the one who pressed always, others once in BystanderRest and never with pranks off, busy or hidden
local moves = {}
for _, g in all do moves[g.Id] = g.Moves == true end
local lastBob = -math.huge
local bobs, anns = 0, 0
for _ = 1, 60 do
	local sent = press(a)
	check(sent, "no press")
	if sent then
		local ids = sent[3]
		check(moves[sent[1]] or #ids == 0, sent[1] .. " throws people")
		check(not table.find(ids, 3), "thrown from far away")
		if moves[sent[1]] then
			check(table.find(ids, 1), "the one who pressed is left out")
			anns += 1
		end
		if table.find(ids, 2) then
			bobs += 1
			check(clock - lastBob >= Plan.BystanderRest, "Bob gets no rest")
			lastBob = clock
		end
	end
	advance(9 + Plan.Rest)
end
check(dismounted[a] and dismounted[b] and not dismounted[far], "riders stay on their mounts")
check(bobs > 3 and anns > bobs, "bystanders: " .. bobs)
check(labels.Counter.Text == "TIMES PRESSED: 61", "counter")
local function thrown(p: any): boolean
	advance(Plan.BystanderRest + 9)
	for _ = 1, 12 do
		local sent = press(a)
		if sent and moves[sent[1]] then
			advance(12)
			return table.find(sent[3], p.UserId) ~= nil
		end
		advance(12)
	end
	return false
end
check(thrown(b), "Bob is fine")
optedOut[b] = true
check(not thrown(b), "thrown with pranks off")
optedOut[b] = nil
b.Character:SetAttribute("Disguise", "box")
check(not thrown(b), "a hidden player is thrown")
b.Character:SetAttribute("Disguise", nil)
busyPeople[b] = true
check(not thrown(b), "a busy player is thrown")
busyPeople[b] = nil
advance(Plan.QuietAfter + 5)
check(table.find(Plan.Quiet, labels.Screen.Text), "the sign is never bored: " .. labels.Screen.Text)
-- dev console: every gag in order, at once, also during another one
for i, g in all do
	check(service.Force(a) == g.Id, "Force " .. i)
	advance(0.5)
end
check(labels.Screen.Text == Plan.Finale.Lines[1][2], "an old gag still writes on the sign")
check(service.Force(far) and Plan.Near(rootOf(far).Position), "Force does not bring the player")
advance(12)
check(prompt.Enabled, "the button stays off")

----------------------------------------------------------------------
-- RedButton.client
----------------------------------------------------------------------
local stood, launched = 0, nil
modules["RS/Shared/SpecialArea"] = function(char) return char:GetAttribute("InRace") == true end
modules["Cl/UI/WeaponFeel"] = {
	Far = function() return false end, Kick = function() end, Impact = function() end, Word = function(p) check(p, "word nowhere") end,
	Launch = function(v) launched = v; rootOf(a).AssemblyLinearVelocity = v end,
	StandUp = function(hum) hum.PlatformStand = false; stood += 1 end,
}
local said = {}
modules["Cl/UI/SpeechBubble"] = {
	new = function(parent) return inst("BillboardGui", { Parent = parent }) end,
	Show = function(_, t, head) check(head and head.Parent, "bubble without a head"); table.insert(said, t) end,
	Hide = function() end,
}
services.Players.LocalPlayer = a
run("src/client/RedButton.client.luau", "Cl/RedButton")

local hum = a.Character:FindFirstChildOfClass("Humanoid")
local FLOOR = Plan.Y + 3
local high, drift, start = 0, 0, V3.zero
local folderParts = 0
onFrame = function() -- gravity for my character
	local r = rootOf(a)
	local v = r.AssemblyLinearVelocity - V3.new(0, G * DT, 0)
	local p = r.Position + (r.AssemblyLinearVelocity + v) / 2 * DT
	if p.Y <= FLOOR then
		p = V3.new(p.X, FLOOR, p.Z)
		v = V3.zero
	end
	r.CFrame = CF.new(p)
	a.Character:FindFirstChild("Head").CFrame = CF.new(p + V3.new(0, 1.5, 0))
	r.AssemblyLinearVelocity = v
	high = math.max(high, p.Y - FLOOR)
	drift = math.max(drift, V3.new(p.X - start.X, 0, p.Z - start.Z).Magnitude)
	local f = workspaceStub:FindFirstChild("RedButtonGag")
	folderParts = math.max(folderParts, if f then #f.Kids else 0)
end
local function put()
	start = home * V3.new(0.5, 0, -9)
	rootOf(a).CFrame = CF.new(start.X, FLOOR, start.Z)
	rootOf(a).AssemblyLinearVelocity = V3.zero
	hum.PlatformStand = false
	high, drift, folderParts = 0, 0, 0
end
local function clean(what: string)
	check(not workspaceStub:FindFirstChild("RedButtonGag"), what .. ": leaves things behind")
	check(button.Transparency == 0, what .. ": the button is gone")
	check(beacon.Color.G > 0.4 and #beacon.Kids == 0, what .. ": the beacon stays red")
	check(not hum.PlatformStand, what .. ": still lying down")
end

local HEIGHT = { glove = { 3, 8 }, trapdoor = { 30, 36 }, balloon = { 15, 26 }, foot = { 3, 6 } }
local SHOTS = { glove = { 0.72 }, nothing = { 3.6 }, ducks = { 4.6 }, guard = { 4 }, trapdoor = { 0.7 }, prize = { 3.4 }, balloon = { 2.4 }, countdown = { 6.6 }, foot = { 1.4 }, legs = { 1.4 }, finale = { 3.8 } }
local frames: any = {}
local function dump(name: string)
	local f = workspaceStub:FindFirstChild("RedButtonGag")
	local list = {}
	local function add(p, color)
		if p.ClassName == "Part" and p.Size and (p.Transparency or 0) < 0.99 then
			table.insert(list, { s = (p.Shape or roblox.Enum.PartType.Block).Name, size = { p.Size.X, p.Size.Y, p.Size.Z }, cf = { p.CFrame:GetComponents() }, c = "#" .. (color or p.Color):ToHex(), m = p.Material and p.Material.Name or "SmoothPlastic", t = p.Transparency or 0, sh = true, hide = button.Transparency == 1 })
		end
	end
	for _, p in if f then f.Kids else {} do add(p) end
	for i, o in { V3.new(0, 0, 0), V3.new(0, 1.9, 0), V3.new(0, -2, 0) } do -- me
		add({ ClassName = "Part", Size = ({ V3.new(2, 2, 1), V3.new(1.3, 1.3, 1.3), V3.new(1.9, 2, 1) })[i], CFrame = CF.new(rootOf(a).Position + o), Color = roblox.Color3.new() } , roblox.Color3.fromHex(({ "#2F9BFF", "#FFD3A6", "#2B3A67" })[i]))
	end
	frames[name] = list
end
local most = 0
for _, g in all do
	for _, mine in if g.Moves then { true, false } else { false } do
		for _, quality in { "Full", "Low", "Off" } do
			put()
			a:SetAttribute("FxQuality", quality)
			spawn(function() fx.OnClientEvent:Fire(g.Id, 4242, if mine then { 1, 2 } else {}, 1) end)
			local t0 = 0
			if quality == "Full" and (mine or not g.Moves) then
				for _, at in SHOTS[g.Id] do
					advance(at - t0)
					t0 = at
					dump(g.Id)
				end
			end
			advance(g.Time + 1.5 - t0)
			clean(g.Id)
			most = math.max(most, folderParts)
			local h = HEIGHT[g.Id]
			if h and mine then
				check(high > h[1] and high < h[2], `{g.Id}: {high} studs high`)
			elseif not mine then
				check(high < 0.1 and drift < 0.1, g.Id .. " moves somebody it should not")
			end
			if mine and g.Id ~= "glove" and g.Id ~= "finale" then
				check(drift < 1, `{g.Id}: drifts {drift} studs`)
			end
		end
	end
	-- cut off in the middle by the next one
	for _, at in { 0.3, 1.2, 2.6 } do
		put()
		a:SetAttribute("FxQuality", "Full")
		spawn(function() fx.OnClientEvent:Fire(g.Id, 1, if g.Moves then { 1 } else {}, 1) end)
		advance(at)
		spawn(function() fx.OnClientEvent:Fire("nothing", 1, {}, 1) end)
		advance(9)
		clean(g.Id .. " cut off")
	end
end
check(launched and launched.X < -40 and stood > 0, "the glove misses")
check(#said >= 9, "the guard is silent")
for _, t in said do text(t) end
check(most < 420, "too many parts: " .. most)
-- somebody who stands next to the glove, sits, or is in a race is left alone
local function untouched(what: string)
	launched = nil
	spawn(function() fx.OnClientEvent:Fire("glove", 1, { 1 }, 1) end)
	advance(4)
	check(launched == nil, "the glove hits " .. what)
end
put()
rootOf(a).CFrame = home * CF.new(9, FLOOR, -9)
untouched("next to it")
put()
hum.SeatPart = {}
untouched("somebody sitting")
hum.SeatPart = nil
a.Character:SetAttribute("InRace", true)
untouched("somebody in a race")

if process.args[1] then
	fs.writeFile(process.args[1], serde.encode("json", frames))
end
if failed > 0 then
	print(failed .. " checks failed")
	process.exit(1)
end
print(`red button: all checks passed ({most} parts at most)`)
