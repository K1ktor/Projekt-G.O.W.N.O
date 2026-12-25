-- Emotes: our own dances (loops, no jumps, feet on the floor) and the rules of EmoteService on a small fake Roblox.
-- Run from the repo root: lune run tests/emotes_test
-- `lune run tests/emotes_test dump out.json` writes the poses of a blocky R15 body for a picture.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local CF, V3 = roblox.CFrame, roblox.Vector3

local failed = 0
local function check(ok: any, msg: string)
	if not ok then
		failed += 1
		print("FAIL " .. msg)
	end
end
local function load(path: string, env: any): any
	env.CFrame, env.Color3 = CF, roblox.Color3
	return luau.load(fs.readFile(path), { debugName = path, environment = env, injectGlobals = true })()
end
local Emotes = load("src/shared/Emotes.luau", {})

----------------------------------------------------------------------
-- Poses on a blocky R15 body: joint = { parent, place in the parent, place in the child }, sizes of the parts
----------------------------------------------------------------------
local BODY = {
	{ "LowerTorso", "Root", "HumanoidRootPart", V3.new(0, -1, 0), V3.new(0, -0.2, 0), V3.new(2, 0.4, 1) },
	{ "UpperTorso", "Waist", "LowerTorso", V3.new(0, 0.2, 0), V3.new(0, -0.8, 0), V3.new(2, 1.6, 1) },
	{ "Head", "Neck", "UpperTorso", V3.new(0, 0.8, 0), V3.new(0, -0.5, 0), V3.new(1.2, 1.2, 1.2) },
}
for side, x in { Right = 1, Left = -1 } do
	table.insert(BODY, { side .. "UpperArm", side .. "Shoulder", "UpperTorso", V3.new(x, 0.56, 0), V3.new(-0.5 * x, 0.39, 0), V3.new(1, 1.17, 1) })
	table.insert(BODY, { side .. "LowerArm", side .. "Elbow", side .. "UpperArm", V3.new(0, -0.33, 0), V3.new(0, 0.26, 0), V3.new(1, 1.05, 1) })
	table.insert(BODY, { side .. "Hand", "", side .. "LowerArm", V3.new(0, -0.5, 0), V3.new(0, 0.13, 0), V3.new(1, 0.3, 1) })
	table.insert(BODY, { side .. "UpperLeg", side .. "Hip", "LowerTorso", V3.new(0.5 * x, -0.2, 0), V3.new(0, 0.42, 0), V3.new(1, 1.2, 1) })
	table.insert(BODY, { side .. "LowerLeg", side .. "Knee", side .. "UpperLeg", V3.new(0, -0.4, 0), V3.new(0, 0.38, 0), V3.new(1, 1.2, 1) })
	table.insert(BODY, { side .. "Foot", "", side .. "LowerLeg", V3.new(0, -0.55, 0), V3.new(0, 0.1, 0), V3.new(1, 0.3, 1) })
end
local function body(pose: any): { [string]: any }
	local out = { HumanoidRootPart = CF.new(0, 0, 0) }
	for _, j in BODY do
		out[j[1]] = out[j[3]] * CF.new(j[4]) * (pose[j[2]] or CF.new()) * CF.new(j[5]):Inverse()
	end
	return out
end
local function soles(parts: any): number -- lowest foot, middle of the sole
	return math.min((parts.RightFoot * CF.new(0, -0.15, 0)).Position.Y, (parts.LeftFoot * CF.new(0, -0.15, 0)).Position.Y)
end
local floor = soles(body({}))

local known = {}
for _, name in Emotes.JOINTS do
	known[name] = true
end
local dump = {}
check(#Emotes.List == 8, "eight emotes on the wheel")
for _, e in Emotes.List do
	check(Emotes.ById[e.Id] == e, e.Id .. ": unique id")
	check((e.Pose == nil) ~= (e.Default == nil), e.Id .. ": own dance or a default one")
	if e.Pose then
		check(e.Fallback ~= nil, e.Id .. ": fallback for R6")
		local low, high, fastest = math.huge, -math.huge, 0
		local before = body(e.Pose(0))
		for i = 1, Emotes.LOOP * 60 do
			local b = i / 60
			local pose = e.Pose(b)
			for name in pose do
				check(known[name], e.Id .. ": unknown joint " .. name)
			end
			local now = body(pose)
			local s = soles(now) - floor
			low, high = math.min(low, s), math.max(high, s)
			for name, cf in now do
				fastest = math.max(fastest, (cf.Position - before[name].Position).Magnitude)
			end
			before = now
		end
		print(("%-7s soles %.2f .. %.2f studs from the floor, fastest part %.2f studs per 1/60 beat"):format(e.Id, low, high, fastest))
		check(low > -0.25 and high < 0.45, e.Id .. ": feet stay on the floor")
		check(fastest < 0.45, e.Id .. ": no jump inside the dance")
		local a, z = body(e.Pose(0)), body(e.Pose(Emotes.LOOP))
		for name in a do
			check((a[name].Position - z[name].Position).Magnitude < 1e-3, e.Id .. ": repeats after the loop")
		end
		local shots = {}
		for i = 0, 7 do
			local parts = {}
			local pose = body(e.Pose(i + 0.5))
			for _, j in BODY do
				table.insert(parts, { Name = j[1], Size = { j[6].X, j[6].Y, j[6].Z }, CF = { pose[j[1]]:GetComponents() } })
			end
			table.insert(shots, parts)
		end
		table.insert(dump, { Name = e.Name, Shots = shots })
	end
end
check(Emotes.Beats(1_800_000_000.25) == 0.5, "beats follow the server clock")
if process.args[1] == "dump" then
	fs.writeFile(process.args[2], serde.encode("json", dump))
end

----------------------------------------------------------------------
-- EmoteService
----------------------------------------------------------------------
local clock = 100
local function signal(): any
	local fns = {}
	return { Connect = function(_, f) table.insert(fns, f) end, Fire = function(_, ...) for _, f in fns do f(...) end end }
end
local function thing(): any
	local t: any = { Attr = {} }
	function t:GetAttribute(k) return self.Attr[k] end
	function t:SetAttribute(k, v) self.Attr[k] = v end
	return t
end
local function character(): any
	local c = thing()
	c.Hum = { Health = 100, Sit = false, UnequipTools = function() c.Tool = nil end }
	function c:FindFirstChildOfClass(n) return if n == "Humanoid" then self.Hum else self.Tool end
	return c
end
local remotes, notes = { Emote = { OnServerEvent = signal() }, Notify = {} }, 0
function remotes.Notify:FireClient() notes += 1 end
local players = { PlayerRemoving = signal() }
local tick: thread? = nil
local carrying = false
local shared = { Emotes = Emotes, Remotes = { Event = function(n) return remotes[n] end } }
local Service = load("src/server/Services/EmoteService.luau", {
	game = { GetService = function(_, n) return if n == "Players" then players else { Shared = shared } end },
	script = { Parent = { Parent = { Registry = { CrateService = { IsCarryingOnFoot = function() return carrying end } } } } },
	require = function(m) return m end,
	workspace = { GetServerTimeNow = function() return clock end },
	os = { clock = function() return clock end },
	task = { wait = function() tick = coroutine.running() return coroutine.yield() end },
	warn = function(m) check(false, m) end,
})
Service:Init()
coroutine.wrap(function() Service:Start() end)()
local function pass(seconds: number)
	for _ = 1, math.ceil(seconds / 0.2) do
		clock += 0.2
		coroutine.resume(tick :: thread)
	end
end
local p = thing()
p.Character = character()
local function emote(id: any): any
	pass(0.4)
	remotes.Emote.OnServerEvent:Fire(p, id)
	return p.Character.Attr.Emote
end
check(emote("robot") == "robot" and p.Character.Attr.EmoteAt == clock, "a dance starts")
pass(60)
check(p.Character.Attr.Emote == "robot", "a dance goes on")
check(emote("noodle") == "noodle", "switch in the middle")
check(emote(nil) == nil and p.Character.Attr.EmoteAt == nil, "moving ends it")
emote("wave")
pass(3)
check(p.Character.Attr.Emote == nil, "a gesture ends by itself")
check(emote("nope") == nil and emote(5) == nil and emote({}) == nil, "junk is ignored")
emote("robot")
remotes.Emote.OnServerEvent:Fire(p, "crate")
check(p.Character.Attr.Emote == "robot", "no spamming")
for _, name in { "Knocked", "Pinned", "Ascending", "InDomainClash" } do
	emote("robot")
	p.Character.Attr[name] = true
	pass(0.3)
	check(p.Character.Attr.Emote == nil, name .. " ends the dance")
	check(emote("robot") == nil, name .. " blocks a new one")
	p.Character.Attr[name] = nil
end
emote("robot")
p.Attr.CarryingInfluencer = "x"
pass(0.3)
check(p.Character.Attr.Emote == nil and emote("robot") == nil, "loot in the hands")
p.Attr.CarryingInfluencer = nil
carrying = true
check(emote("robot") == nil, "crate in the hands")
carrying = false
p.Character.Tool = {}
check(emote("robot") == "robot" and p.Character.Tool == nil, "the weapon is put away")
p.Character.Tool = {}
pass(0.3)
check(p.Character.Attr.Emote == nil, "drawing a weapon ends the dance")
emote("robot")
p.Character = character()
pass(0.3)
check(emote("robot") == "robot", "works after a respawn")
check(notes > 0, "the player hears why not")
players.PlayerRemoving:Fire(p)
pass(1)

print(if failed == 0 then "emotes_test: all ok" else ("emotes_test: %d failed"):format(failed))
process.exit(if failed == 0 then 0 else 1)
