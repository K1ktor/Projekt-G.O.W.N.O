-- Hub locals. Run from the repo root: `lune run tests/hub_npcs_test`
-- Checks every line (length, plain ASCII, no duplicates), that nobody walks into plots, posts or the Crown Clash
-- arena, the models and poses, Kevin's and the statue's rules, and runs the real HubNpcs.client on small stand-ins.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local failed = 0
local function check(ok: any, msg: string)
	if not ok then
		failed += 1
		print("FAIL " .. msg)
	end
end

local base: any = {}
for k, v in roblox :: any do
	base[k] = v
end
local function run(path: string, env: any): any
	return luau.load(fs.readFile(path), { debugName = path, environment = env, injectGlobals = true })()
end
local N = run("src/shared/HubNpcs.luau", base)

----------------------------------------------------------------------
-- Lines
----------------------------------------------------------------------
local seen, count = {}, 0
local function line(where: string, text: string)
	count += 1
	check(#text > 0 and #text <= N.MAX_LENGTH, `{where}: {#text} characters: "{text}"`)
	check(not text:find("[^\32-\126]"), `{where}: plain characters only: "{text}"`)
	check(text:find("theory") or not seen[text], "said twice: " .. text)
	seen[text] = true
	local filled = N.Fill(text, "%1 Name_of_20_letters", 12, math.random)
	check(#filled <= N.MAX_LENGTH and not filled:find("[{}]"), `{where}: filled "{filled}"`)
end
for _, npc in N.List do
	for _, key in { "Idle", "Hello", "Dance", "Car", "Loot", "Crown" } do
		for _, text in npc[key] or {} do
			line(npc.Id .. "." .. key, text)
		end
	end
	check(#npc.Idle >= 4 and npc.Hello[1] and npc.Dance[1], npc.Id .. ": too few lines")
	for _, talks in { npc.Act.Talks, npc.Act.Enough } do
		check(#talks > 0, npc.Id .. ": no talks")
		for _, talk in talks do
			local last = -1
			for _, say in talk do
				line(npc.Id .. ".Act", say.Text)
				check(say.At > last and say.At < npc.Act.Time - 0.5, npc.Id .. ": line at a wrong time")
				last = say.At
			end
		end
	end
	for _, fx in npc.Act.Fx or {} do
		check(fx.At < npc.Act.Time, npc.Id .. ": effect after the end")
	end
end
for _, text in N.GaveUp do
	line("GaveUp", text)
end
for _, who in N.Theory.Who do
	for _, does in N.Theory.Does do
		for _, what in N.Theory.What do
			local text = `{who} {does} {what}.`
			check(#text <= N.MAX_LENGTH, "theory too long: " .. text)
		end
	end
end
check(N.Fill("Hi {name}!", "Bob", 1, math.random) == "Hi Bob!", "name")
check(N.Fill("Hi {name}!", string.rep("x", 60), 1, math.random) == "Hi friend!", "long name")

----------------------------------------------------------------------
-- Where they go. The map (MapService, HubDecor, Config.Leaderboards):
----------------------------------------------------------------------
local PLOT_X, PLOT_Z, PLOT_HALF = 218, { 45, 221 }, 134 -- land with all expansions
local ARENA = { X = 0, Z = -104, R = 58 }
local ROAD = 24 -- boulevard half width
local posts = { -- x, z, radius of what stands there
	{ -5, 26, 0.6 }, { 65, 26, 0.6 }, { -75, 26, 0.6 }, { -110, -26, 0.6 }, { -40, -26, 0.6 }, { 30, -26, 0.6 }, { 100, -26, 0.6 }, -- lamps
	{ -84, 34, 0.6 }, { -58, 34, 0.6 }, { -32, 34, 0.6 }, { 32, 34, 0.6 }, { 58, 34, 0.6 }, { 84, 34, 0.6 }, -- signposts
	{ 20, 60, 2.5 }, { -20, 60, 2.5 }, -- market arch
	{ 17, 48, 5 }, -- community chest
	{ 67, 50, 9 }, -- DO NOT PRESS machine
	{ -80, 52, 3 }, { -75, 54.5, 3 }, { -71, 56.5, 3 }, { -66, 59, 3 }, { -61, 61, 3 }, -- Wall of Shame
	{ -48, -42.5, 3.5 }, { 48, -42.5, 3.5 }, -- benches
	{ 74, -60, 4 }, { -74, -60, 4 }, { 76, -150, 4 }, { -76, -150, 4 }, -- trees
	{ 0, -199, 20 }, { 52, -206, 10 }, { -52, -206, 10 }, -- pond, food trucks
	{ -66, -40, 6 }, { 66, -40, 6 }, -- tower leaderboard, crown rules
}
local function free(who: string, x: number, z: number, body: number)
	local ax, az = math.abs(x), math.abs(z)
	check(not (ax > PLOT_X - PLOT_HALF - body and ax < PLOT_X + PLOT_HALF and az > PLOT_Z[1] and az < PLOT_Z[2]), `{who} in a base at {x}, {z}`)
	check(math.sqrt((x - ARENA.X) ^ 2 + (z - ARENA.Z) ^ 2) > ARENA.R + body, `{who} in the arena at {x}, {z}`)
	for _, p in posts do
		check(math.sqrt((x - p[1]) ^ 2 + (z - p[2]) ^ 2) > p[3] + body, `{who} walks into the thing at {p[1]}, {p[2]}`)
	end
end
for _, npc in N.List do
	local route = N.Route(npc)
	if route then
		for t = 0, route.Time, 0.2 do
			local _, p = N.At(route, t)
			free(npc.Id, p.X, p.Z, 1)
			check(npc.Id == "larry" or math.abs(p.Z) > ROAD + 1, npc.Id .. " walks on the road")
		end
		local _, a = N.At(route, 0)
		local _, b = N.At(route, route.Time - 1e-4)
		check((a - b).Magnitude < 0.1, npc.Id .. ": the way is not a loop")
		check((a - Vector3.new(npc.X, 0, npc.Z)).Magnitude < 0.5, npc.Id .. ": starts somewhere else")
	else
		free(npc.Id, npc.X, npc.Z, 1.4)
	end
end
for x = N.Statue.MinX, N.Statue.MaxX do
	for z = N.Statue.MinZ, N.Statue.MaxZ do
		free("statue", x, z, 1.4)
	end
end
check(N.Fan.MinZ > ROAD + 2, "Kevin on the road")

----------------------------------------------------------------------
-- Models and poses
----------------------------------------------------------------------
local total = 0
for _, npc in N.List do
	local parts = N.Parts(npc)
	total += #parts
	check(#parts <= 50, `{npc.Id}: {#parts} parts`)
	for _, d in parts do
		check(table.find(N.Joints, d.Joint), `{npc.Id}: joint {d.Joint}`)
	end
	for _, mood in { "Idle", "Walk", "Run", "Near", "Dance", "Act" } do
		for stand = 1, if npc.Id == "statue" then N.Statue.Poses else 1 do
			for t = 0, 12, 0.13 do
				if mood == "Act" and t > npc.Act.Time then break end
				local pose = N.Pose(npc, mood, t, stand)
				for _, j in N.Joints do
					local cf = pose[j]
					local p = cf and cf.Position
					check(cf and p.X == p.X and p.Magnitude < 9, `{npc.Id} {mood} {t}: joint {j}`)
				end
				if mood ~= "Act" then -- feet above the ground, not flying
					local low = math.huge
					for _, d in parts do
						if d.Name == "Shoe" or d.Name == "Toe" then
							low = math.min(low, (pose[d.Joint] * d.CF).Position.Y)
						end
					end
					check(low > -0.45 and low < 1.4, `{npc.Id} {mood} {t}: feet at {low}`)
				end
			end
		end
	end
end

----------------------------------------------------------------------
-- Kevin and the statue
----------------------------------------------------------------------
local F = N.Fan
local fan = { Pos = Vector3.new(-16, 0, 38), Following = false, Since = 0, RestUntil = 0 }
local events, now = {}, 0
local function chase(player: any, seconds: number): string
	local mood
	for _ = 1, seconds * 30 do
		now += 1 / 30
		local event
		mood, event = N.FanStep(fan, player, now, 1 / 30)
		if event then table.insert(events, event) end
		check(fan.Pos.X >= F.MinX and fan.Pos.X <= F.MaxX and fan.Pos.Z >= F.MinZ and fan.Pos.Z <= F.MaxZ, "Kevin left the plaza")
	end
	return mood
end
check(chase(nil, 2) == "Idle", "Kevin runs after nobody")
check(chase(Vector3.new(-40, 3, 45), 5) == "Idle" and events[1] == "Found", "Kevin doesn't notice you")
check(math.abs((fan.Pos - Vector3.new(-40, 0, 45)).Magnitude - F.Near) < 1.5, "Kevin stops at a wrong distance")
chase(Vector3.new(-40, 3, 45), 25)
check(events[2] == "GaveUp" and #events == 2, "Kevin never gives up")
check((fan.Pos - Vector3.new(-16, 0, 38)).Magnitude < 1, "Kevin doesn't go home")
chase(Vector3.new(-40, 3, 45), 45)
check(events[3] == "Found", "Kevin never comes back")
chase(Vector3.new(-40, 3, -60), 3)
check(not fan.Following and #events == 3, "Kevin follows across the road")

local S = N.Statue
local st = { Pos = Vector3.new(-76, 0, -92), Pose = 1, HiddenFor = 0, Moved = false }
local you = Vector3.new(-74, 3, -130)
for _ = 1, 100 do check(not N.StatueStep(st, you, true, 0.1), "the statue moves while watched") end
local moves = 0
for _ = 1, 40 do if N.StatueStep(st, you, false, 0.1) then moves += 1 end end
check(moves == 1, `the statue moved {moves} times in one look away`)
for _ = 1, 12 do
	N.StatueStep(st, you, true, 0.1)
	for _ = 1, 8 do N.StatueStep(st, you, false, 0.1) end
	check(st.Pos.X >= S.MinX and st.Pos.X <= S.MaxX and st.Pos.Z >= S.MinZ and st.Pos.Z <= S.MaxZ, "the statue left its lawn")
	check((st.Pos - Vector3.new(you.X, 0, you.Z)).Magnitude > S.Near - 0.1, "the statue stands on you")
end
check((st.Pos - Vector3.new(you.X, 0, you.Z)).Magnitude < S.Near + 0.5, "the statue never arrives")

----------------------------------------------------------------------
-- The real client on stand-ins
----------------------------------------------------------------------
local clock = 1000
local M: any = {}
local function signal(): any
	local fns = {}
	return { Connect = function(_, fn) table.insert(fns, fn) end, Fire = function(...) for _, fn in fns do fn(...) end end }
end
local function new(class: string, name: string?, parent: any?): any
	local p: any = { ClassName = class, Name = name or class, Triggered = signal() }
	local self = { kids = {}, attrs = {} }
	local obj
	obj = setmetatable(self, {
		__index = function(_, k)
			if k == "Position" and p.CFrame then return p.CFrame.Position end
			if p[k] ~= nil then return p[k] end
			if M[k] then return M[k] end
			for _, c in self.kids do if c.Name == k then return c end end
			return nil
		end,
		__newindex = function(_, k, v)
			if k == "Parent" then
				local old = p.Parent
				if old then table.remove(old.kids, table.find(old.kids, obj)) end
				if v then table.insert(v.kids, obj) end
			end
			p[k] = v
		end,
	})
	if parent then obj.Parent = parent end
	return obj
end
function M:IsA(c) return self.ClassName == c or (c == "BasePart" and self.ClassName == "Part") end
function M:FindFirstChild(n) for _, c in self.kids do if c.Name == n then return c end end return nil end
function M:FindFirstChildOfClass(n) for _, c in self.kids do if c.ClassName == n then return c end end return nil end
function M:WaitForChild(n) return self:FindFirstChild(n) or error("no child " .. n) end
function M:AddTag() end
function M:GetAttribute(k) return self.attrs[k] end
function M:SetAttribute(k, v) self.attrs[k] = v end
function M:Clone() return new(self.ClassName, self.Name) end

local world = new("Workspace")
new("Folder", "Map", world)
local cam = new("Camera")
cam.CameraType, cam.CFrame = roblox.Enum.CameraType.Custom, CFrame.new(0, 10, 40)
cam.FieldOfView, cam.ViewportSize = 70, { X = 1024, Y = 768 }
local watched = true
function M:WorldToViewportPoint() return Vector3.zero, watched end
world.CurrentCamera = cam
function M:GetServerTimeNow() return clock end
function M:Raycast() return { Position = Vector3.new(0, 0.5, 0) } end
local moved = 0
function M:BulkMoveTo(parts, cfs)
	check(#parts == #cfs, "parts and places don't match")
	moved = #parts
	for i, p in parts do p.CFrame = cfs[i] end
end
local me = new("Player")
me.DisplayName = "Wiktor"
local char = new("Model")
me.Character = char
local root = new("Part", "HumanoidRootPart", char)
root.AssemblyLinearVelocity = Vector3.zero
local head = new("Part", "Head", char)
local hum = new("Humanoid", "Humanoid", char)
local function go(x: number, z: number)
	root.CFrame, head.CFrame = CFrame.new(x, 3, z), CFrame.new(x, 4.5, z)
	cam.CFrame = CFrame.new(x, 10, z - 12)
end
local shared, client = new("Folder", "Shared"), new("Folder", "Client")
local ui = new("Folder", "UI", client)
for n, path in { HubNpcs = "src/shared/HubNpcs.luau", WorldText = "src/shared/WorldText.luau", SpeechBubble = "src/client/UI/SpeechBubble.luau" } do
	new("ModuleScript", n, if n ~= "SpeechBubble" then shared else ui).Path = path
end
new("ModuleScript", "Sounds", shared)
new("ModuleScript", "Keys", ui)
local library = fs.readFile("src/shared/Sounds.luau")
local played = {}
local heartbeat = signal()
local rep = new("ReplicatedStorage")
shared.Parent = rep
local services = {
	Players = { LocalPlayer = me }, ReplicatedStorage = rep, Workspace = world, RunService = { Heartbeat = heartbeat },
	Debris = { AddItem = function(_, i) i.Parent = nil end },
	TextService = { GetTextSize = function(_, text) return { X = #text * 9, Y = 18 } end },
	TweenService = { Create = function(_, o, _, goal) return { Play = function() for k, v in goal do o[k] = v end end } end },
}
local env = table.clone(base)
env.Instance = { new = function(c) return new(c) end }
env.workspace = world
env.os = { clock = function() return clock end }
env.TweenInfo = { new = function() return {} end }
env.RaycastParams = { new = function() return {} end }
env.Random = { new = function()
	return {
		NextNumber = function(_, a, b) return (a or 0) + math.random() * ((b or 1) - (a or 0)) end,
		NextInteger = function(_, a, b) return math.random(a, b) end,
	}
end }
env.game = { GetService = function(_, n) return services[n] or error("service " .. n) end }
env.require = function(m)
	if m.Name == "Sounds" then
		return { PlayAt = function(key)
			check(library:find("\n\t" .. key .. " = "), "no sound " .. key)
			played[key] = true
		end }
	elseif m.Name == "Keys" then
		return { Get = function() return {} end }
	end
	return run(m.Path, env)
end
local clientEnv = table.clone(env)
clientEnv.script = new("LocalScript", "HubNpcs", client)
go(-16, 60)
run("src/client/HubNpcs.client.luau", clientEnv)
local folder = world.HubNpcs

local said = {}
local function live(seconds: number)
	said = {}
	for _ = 1, seconds * 30 do
		clock += 1 / 30
		heartbeat.Fire(1 / 30)
		for _, g in folder.kids do
			if g.Name == "ChatterBubble" and g.Enabled then
				said[g.Body.Box.Text.Text] = true
			end
		end
	end
end
local function size(t: any): number
	local n = 0
	for _ in t do n += 1 end
	return n
end
live(20)
check(moved > 0 and folder:FindFirstChild("kevin"), "nobody on the hub")
check(size(said) >= 2, "silence on the plaza")
for _, npc in N.List do -- talk to everybody
	local kevin = npc.Id == "kevin"
	if not kevin then
		local route = N.Route(npc)
		local p = Vector3.new(npc.X, 0, npc.Z)
		if route then local _; _, p = N.At(route, clock) end
		go(p.X + 3, p.Z)
	end
	live(2)
	local model = folder:FindFirstChild(npc.Id)
	check(model, npc.Id .. " is not there")
	if model then
		local prompt = model.Root.TalkPrompt
		check(prompt.Enabled ~= false, npc.Id .. ": no button")
		prompt.Triggered.Fire()
		check(prompt.Enabled == false, npc.Id .. ": the button stays")
		live(npc.Act.Time - 0.3)
		check(size(said) >= 1, npc.Id .. " doesn't answer")
		live(0.5)
		check(prompt.Enabled, npc.Id .. ": the button doesn't come back")
		for _ = 1, 5 do prompt.Triggered.Fire(); live(npc.Act.Time + 0.2) end
		local enough = false
		for _, s in npc.Act.Enough[1] do for text in said do enough = enough or text == N.Fill(s.Text, "Wiktor", 6, math.random) end end
		check(enough, npc.Id .. " never has enough")
	end
end
for _, key in { "Camera", "NpcBonk", "NpcFeathers", "NpcWhistle" } do check(played[key], "never heard: " .. key) end
-- a fast car next to the granny
go(45, 15)
hum.SeatPart, root.AssemblyLinearVelocity = root, Vector3.new(90, 0, 0)
live(40)
local shouted = false
for _, list in { N.ById.gertrude.Car, N.ById.larry.Car } do for _, text in list do shouted = shouted or said[text] end end
check(shouted, "nobody shouts at the car")
check(size(said) <= 5, "they talk to a car as if you walked")
hum.SeatPart = nil
-- Effects off, a scene, far away
me:SetAttribute("FxQuality", "Off")
live(10); live(20)
check(size(said) == 0, "Off: they talk")
me:SetAttribute("FxQuality", nil)
cam.CameraType = roblox.Enum.CameraType.Scriptable
live(1); live(10)
check(size(said) == 0, "they talk in a scene")
cam.CameraType = roblox.Enum.CameraType.Custom
go(2000, 0)
live(1)
moved = 0
live(1)
check(moved == 0 and not folder:FindFirstChild("gary"), "they move while nobody is near")
-- parts moved per frame on the plaza: only who is in the picture moves every frame, the rest every 4th
local function load(at: Vector3, turn: number): number
	go(at.X, at.Z)
	cam.CFrame = CFrame.new(at) * CFrame.Angles(0, turn, 0) * CFrame.Angles(-0.15, 0, 0)
	live(1)
	local sum = 0
	for _ = 1, 40 do
		moved = 0
		clock += 1 / 60
		heartbeat.Fire(1 / 60)
		sum += moved
	end
	return sum / 40
end
for name, at in { market = Vector3.new(0, 10, 60), south = Vector3.new(0, 10, -60) } do
	local sum = 0
	for i = 0, 7 do
		sum += load(at, i * math.pi / 4)
	end
	print(`{name}: {math.floor(sum / 8)} parts moved per frame on average`)
	check(sum / 8 < total * 0.6, name .. ": locals outside the picture move every frame")
end
print(`{count} lines, {#N.List} locals, {total} parts`)
if failed > 0 then
	print(failed .. " checks failed")
	process.exit(1)
end
print("OK")
