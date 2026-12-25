-- Chaos minutes, server and maths: rules come in random order without repeats, never next to a bigger event, people in the
-- middle of something are left out, everything is cleared at the end; stand-ins stand on the ground and stay in one piece.
-- Run from the repo root: `lune run tests/chaos_test`
local roblox = require("@lune/roblox")
local Game = require("./lib/island_game")
local V3, CF = roblox.Vector3, roblox.CFrame

local failed = 0
local function check(ok: any, msg: string)
	if not ok then
		failed += 1
		print("FAIL " .. msg)
	end
end

local w = Game.new({ Id = "hub", Name = "Creator Island", MinLevel = 0, Center = V3.new(0, 0, 0), HalfX = 900, HalfZ = 340 })
local ws, reg = w.workspace, w.registry
w.env.os = setmetatable({ time = function() return math.floor(w.clock) end }, { __index = os })
local tutorial: any = {}
reg.RewardService = { GetTutorialStep = function(_, p) return tutorial[p] end }
local owner: any = nil -- of the base everybody stands in
reg.PlotService = { GetPlotAt = function() return nil, owner end, IsHome = function() return false end }
local newYear = false
reg.NewYearService = { Busy = function() return newYear end }
local Chaos = w.load("Chaos")
local service = w.load("ChaosService")
service:Init()
pcall(service.Start, service) -- the fake task.wait stops the loop

local a, b = w.player("A", V3.new(0, 3, 0)), w.player("B", V3.new(9, 3, 0))
a.UserId, b.UserId = 1, 2
local function id(): any return ws:GetAttribute("ChaosId") end
local function look(p: any): any return p:GetAttribute("ChaosLook") end
local function run(s: number) w.run(service, s) end

----------------------------------------------------------------------
-- The rhythm
----------------------------------------------------------------------
run(Chaos.First - 5)
check(id() == nil and look(a) == nil, "calm at first")
local seen, order, on, was, long = {}, {}, 0, nil, 0
w.run(service, 11 * 700, function()
	local now = id()
	if now then on += 0.1 end
	if now ~= was then
		if now then
			seen[now] = (seen[now] or 0) + 1
			table.insert(order, now)
			check(now ~= order[#order - 1], "the same rule twice in a row: " .. now)
			long = w.clock
		else
			check(math.abs(w.clock - long - Chaos.Seconds) < 0.5, `lasts {w.clock - long} s`)
			check(look(a) == nil and look(b) == nil and ws:GetAttribute("ChaosWho") == nil and ws:GetAttribute("ChaosEndsAt") == nil, "nothing is left behind")
		end
		was = now
	end
end)
check(#order >= 12, `{#order} minutes`)
for _, rule in Chaos.List do
	check(seen[rule.Id], rule.Id .. " never came")
end
if id() then service.Stop() end

----------------------------------------------------------------------
-- Bigger events
----------------------------------------------------------------------
local function calm(why: string)
	local n = 0
	w.run(service, 1500, function() n += if id() then 1 else 0 end)
	check(n == 0, "started during: " .. why)
end
ws:SetAttribute("BossActive", true)
calm("boss")
ws:SetAttribute("BossActive", nil)
ws:SetAttribute("ConcertActive", true)
calm("concert")
ws:SetAttribute("ConcertActive", nil)
ws:SetAttribute("CrownEndsAt", w.clock + 5000)
calm("crown")
ws:SetAttribute("CrownEndsAt", 0)
ws:SetAttribute("LiveEventEndAt", w.clock + 5000)
calm("live event")
ws:SetAttribute("LiveEventEndAt", 0)
newYear = true
calm("new year")
newYear = false
local volcano = w.inst("Configuration", "VolcanoState", w.replicated)
volcano:SetAttribute("Phase", "Warning")
calm("volcano")
volcano:SetAttribute("Phase", "Idle")
local boss = w.inst("Configuration", "BossState", w.replicated)
boss:SetAttribute("NextAt", w.clock + 1530) -- close enough at every try
ws:SetAttribute("CrownNextAt", w.clock + 20)
w.run(service, 15, function() check(id() == nil, "right before the crown") end)
ws:SetAttribute("CrownNextAt", w.clock + 900)
run(15)
check(id() ~= nil, "goes on when it is calm")
ws:SetAttribute("BossActive", true)
run(0.2)
check(id() == nil and look(a) == nil, "a bigger event ends it at once")
check(service.ForceStart("heads") and id() == "heads", "the dev console starts it anyway")
run(5)
check(id() == "heads", "and it stays")
check(service:ForceStart("tiny") and id() == "tiny" and not service.ForceStart("nope"), "another one right away")
run(Chaos.Seconds + 1)
check(id() == nil, "forced ones end too")
ws:SetAttribute("BossActive", nil)

----------------------------------------------------------------------
-- Who is left out
----------------------------------------------------------------------
local function out(what: string, set: (boolean) -> ())
	service.ForceStart("heads")
	run(0.2)
	check(look(a) == true, "takes part before: " .. what)
	set(true)
	run(0.2)
	check(look(a) == nil and look(b) == true, "left out: " .. what)
	set(false)
	run(0.2)
	check(look(a) == true, "back after: " .. what)
end
for _, name in { "InRace", "InBooBash", "InStarHop", "CloudClimbStartAt", "InBossFight", "CarryingInfluencer", "CarryingSwellCrate", "Fishing", "RaceLobby" } do
	out(name, function(yes) a:SetAttribute(name, if yes then true else nil) end)
end
for _, name in { "InViralRun", "InDomainClash", "Knocked", "Disguise", "Mount", "FoodEffect", "StatusKind" } do
	out(name, function(yes) a.Character:SetAttribute(name, if yes then "x" else nil) end)
end
local hum = a.Character:FindFirstChildOfClass("Humanoid")
out("a car", function(yes) hum.SeatPart = if yes then w.inst("Seat") else nil end)
out("the tutorial", function(yes) tutorial[a] = if yes then "crate" else nil end)
out("loot", function(yes) a.carrying = yes end)
local tool: any = nil
out("a weapon", function(yes)
	if yes then tool = w.inst("Tool", "Tool", a.Character) else tool.Parent = nil end
end)
owner = b
service.ForceStart("tiny")
run(0.2)
check(look(a) == nil and look(b) == true, "a visitor in somebody's base looks normal")
owner = nil
hum.Health = 60
run(0.2)
check(look(a) == nil, "a hit ends it")
run(Chaos.HitRest + 0.5)
check(look(a) == true, "for a few seconds")
hum.Health = 0
run(0.2)
check(look(a) == nil, "dead")
hum.Health = 100
run(0.2)
check(look(a) == true, "alive again")
w.kick(b)
local late = w.player("C", V3.new(0, 3, 5))
late.UserId = 3
run(0.2)
check(look(late) == true, "somebody joins halfway")
service.Stop()
check(look(late) == nil and look(a) == nil, "over for everybody")
service.ForceStart("clones")
check(ws:GetAttribute("ChaosWho") == 1 or ws:GetAttribute("ChaosWho") == 3, "clone day has a star")
service.Stop()

----------------------------------------------------------------------
-- The maths
----------------------------------------------------------------------
local BODY = { Head = { 4.6, 1.2 }, UpperTorso = { 3.2, 1.6 }, LowerTorso = { 2.2, 0.4 }, LeftHand = { 1.9, 0.3 }, LeftFoot = { 0.15, 0.3 } } -- centre, height
local TALL = 5.2
for _, rule in Chaos.List do
	if not rule.Body then continue end
	local low, high = math.huge, -math.huge
	for limb, d in BODY do
		local rel = CF.new(if string.find(limb, "Left") then -1.5 else 0, d[1], 0) * CF.Angles(0.2, 0, 0)
		local at = Chaos.Pose(rule.Id, limb, rel, d[2] / 2, TALL)
		local half = d[2] / 2 * Chaos.Scale(rule.Id, limb).Y
		low, high = math.min(low, at.Position.Y - half), math.max(high, at.Position.Y + half)
		check(math.abs(at.RightVector:Cross(at.UpVector):Dot(-at.LookVector) - 1) < 1e-3, `{rule.Id} {limb}: a proper rotation`)
	end
	check(low > -0.6 and low < 0.25, `{rule.Id}: stands on the ground ({low})`)
	check(math.abs(high - TALL - Chaos.TagLift(rule.Id, TALL, 0.6)) < 0.35, `{rule.Id}: name tag over the head ({high})`)
end
local flat = Chaos.Pose("paper", "LeftHand", CF.new(0, 2, -1.5) * CF.Angles(1.57, 0, 0), 0.5, TALL)
check(math.abs(flat.LookVector.Z) > 0.99 and math.abs(flat.Position.Z) < 0.2, "a stretched arm is flat too")
local turned = Chaos.Turned(V3.new(1, 2, 3), CF.Angles(0, math.pi / 2, 0))
check((turned - V3.new(3, 2, 1)).Magnitude < 1e-3, "a turned hat grows the right way")
local hops, up = 0, 50
while true do
	up = Chaos.Hop(up)
	if up == 0 then break end
	hops += 1
	check(up < 50, "never as high as a jump")
end
check(hops >= 2 and hops <= 5 and Chaos.Hop(400) <= 38 and Chaos.Hop(10) == 0, `{hops} bounces, then it is over`)

check(w.warnings == 0, "warnings")
print(if failed == 0 then "chaos_test OK" else `chaos_test: {failed} failed`)
if failed > 0 then error("failed") end
