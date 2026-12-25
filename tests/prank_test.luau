-- Pranks: the real PrankService on a fake world. Who can be pranked, what it costs, how long it lasts, and that a prank
-- never takes anything from the victim.
-- Run from the repo root with Lune: `lune run tests/prank_test`
local World = require("./lib/weapon_world")
local V3, check = World.Vector3, World.Check

World.Start("server")
local cash, notes = {}, {}
local data: any = {}
local reg = World.Registry
local oldData = reg.DataService
reg.DataService = setmetatable({
	Get = function(a, b) local p = if a == reg.DataService then b else a; data[p] = data[p] or { Settings = {}, Stats = {} }; return data[p] end,
	SpendCash = function(p, n) if (cash[p] or 0) < n then return false end cash[p] -= n; return true end,
	QueuePush = function() end,
}, { __index = oldData })
local learning: any = {}
reg.RewardService = { GetTutorialStep = function(p) return if learning[p] then "pickup_crate" else nil end }
local mine: any = nil
local plot: any, plotOwner: any = nil, nil
local function inPlot(pos: any): boolean return math.abs(pos.X - 500) <= 50 and math.abs(pos.Z) <= 50 end
reg.PlotService = setmetatable({
	GetPlotAt = function(pos) if plot and inPlot(pos) then return plot, plotOwner end return nil, nil end,
	IsHome = function(p, pos) return (p == plotOwner or p == mine) and inPlot(pos) end,
	GetSpawnCFrame = function() return World.CFrame.new(500, 3, 40) end,
}, { __index = reg.PlotService })

World.Service("PrankService")
local remote = World.Shared.Parent.Remotes
local act, notify = remote.PrankAction.OnServerEvent, remote.Notify
local tell = notify.FireClient
notify.FireClient = function(self, p, t, ...) table.insert(notes, { p, t }) return tell(self, p, t, ...) end
local function told(p: any, s: string): boolean
	for _, n in notes do if n[1] == p and string.find(n[2], s, 1, true) then return true end end
	return false
end

local a = World.Player("Ann", V3.new(0, 3, 0))
local b = World.Player("Bob", V3.new(0, 3, -8))
cash[a], cash[b] = 1e6, 1e6
local folder = World.Workspace.Pranks
local function put(p: any, x: number, z: number) World.Root(p).CFrame = World.CFrame.new(x, 3, z); World.Root(p).AssemblyLinearVelocity = V3.zero end
local function use(p: any, id: string): number -- cash paid
	local before = cash[p]
	table.clear(notes)
	act:Fire(p, "Use", id)
	World.Step(0.6)
	return before - cash[p]
end
local Plan = World.Require(World.Shared.Pranks)
local REST = { VictimRest = Plan.VictimRest, PairRest = Plan.PairRest, BaseRest = Plan.BaseRest }
-- everybody is rested again: skips the long waits, except where the waits themselves are tested
local function rest()
	for k in REST do Plan[k] = 0 end
	for _, m in folder:GetChildren() do m:Destroy() end
	World.Step(Plan.Gap + 0.5) put(a, 0, 0) put(b, 0, -8) World.Step(0.3) end
local function has(p: any, name: string): any return p.Character:FindFirstChild(name) end

-- pie: right price, right face, gone after a while, then a rest
rest()
for k, v in REST do Plan[k] = v end
check(use(a, "pie") == 500 and has(b, "PieFace") and not has(a, "PieFace"), "the pie hits Bob")
check(told(b, "Ann"), "Bob knows whose pie it was")
World.Step(7)
check(use(a, "pie") == 0 and told(a, "just pranked"), "no second pie")
World.Step(10)
check(not has(b, "PieFace"), "the cream comes off")
World.Step(60)
check(use(a, "pie") == 0, "the same prankster waits longer")
local c = World.Player("Cat", V3.new(0, 3, -14))
cash[c] = 1e6
check(use(c, "pie") == 500 and has(b, "PieFace"), "somebody else may")
World.Leave(c)
check(data[a].Stats.Pranks == 1, "counted")

-- too far, too poor, too fast, junk
rest(); World.Step(10)
put(b, 0, -40)
check(use(a, "pie") == 0 and told(a, "closer"), "out of reach")
put(b, 0, -8)
cash[a] = 499
check(use(a, "pie") == 0 and not has(b, "PieFace") and told(a, "You need"), "too poor")
cash[a] = 1e6
for _, junk in { "nope", 5, {}, false } do act:Fire(a, "Use", junk) end
act:Fire(a, 7); act:Fire(a, "Opt", "x"); act:Fire(a, "Busy", {})
check(cash[a] == 1e6, "junk is free")
check(use(a, "pie") == 500, "still works")
put(a, 200, 0)
check(use(a, "cushion") == 0 and told(a, "Next prank"), "gap between pranks")

-- nobody busy is pranked, and nobody busy pranks
local function each(who: any, attack: () -> boolean, name: string)
	for _, k in { "InViralRun", "InCloudClimb", "InColorCrunch", "OnFerry", "InHotel", "InDomainClash", "Ascending", "Knocked", "Pinned" } do
		rest()
		who.Character:SetAttribute(k, true)
		check(not attack(), name .. ": " .. k)
		who.Character:SetAttribute(k, nil)
	end
	for _, k in { "InDinoNest", "CarryingBomb", "InBooBash", "InStarHop", "InRace", "RaceLobby", "InBossFight", "Fishing", "SoupItems", "CarryingInfluencer", "CarryingSwellCrate" } do
		rest()
		who:SetAttribute(k, true)
		check(not attack(), name .. ": " .. k)
		who:SetAttribute(k, nil)
	end
	rest(); learning[who] = true
	check(not attack(), name .. ": tutorial")
	learning[who] = nil
	rest(); act:Fire(who, "Busy", true)
	check(not attack(), name .. ": scene")
	act:Fire(who, "Busy", false)
	rest(); act:Fire(who, "Opt", true)
	check(data[who].Settings.NoPranks == true and not attack(), name .. ": opted out")
	World.Step(1); act:Fire(who, "Opt", false)
	rest(); who.Character.Humanoid.SeatPart = World.Box(V3.new(0, 0, 90), V3.one)
	check(not attack(), name .. ": seat")
	who.Character.Humanoid.SeatPart = nil
	rest()
	check(attack(), name .. ": works again")
end
local function pie(): boolean return use(a, "pie") > 0 end
each(b, pie, "victim")
each(a, pie, "prankster")
local function cushion(): boolean
	put(b, 0, -60)
	use(a, "cushion")
	put(a, 60, 0); put(b, 0, 0)
	World.Step(0.5)
	return folder:FindFirstChild("WhoopeeCushion") == nil
end
rest()
each(b, function() return cushion() end, "cushion")

-- things on the ground: not for the owner, at most two, gone in time, never on something that moves
rest(); put(b, 0, -90)
check(use(a, "crate") == 1000 and folder:FindFirstChild("FakeCrate") ~= nil, "a fake crate")
World.Step(5)
check(folder:FindFirstChild("FakeCrate") ~= nil, "not for its owner")
World.Step(7)
check(use(a, "cushion") == 0 and told(a, "already"), "not on top of another one")
put(a, 40, 0); use(a, "cushion"); World.Step(7)
put(a, 80, 0); use(a, "cushion")
check(#folder:GetChildren() == 2 and folder:FindFirstChild("FakeCrate") == nil, "the oldest of three goes")
World.Step(125)
check(#folder:GetChildren() == 0, "nothing lies around forever")
local boat = World.Box(V3.new(0, 0.2, 300), V3.new(20, 0.4, 20), { Anchored = false })
put(a, 0, 300)
check(use(a, "cushion") == 0 and told(a, "solid"), "not on something that moves")
boat:Destroy()
rest(); put(b, 0, -90); use(a, "crate"); put(a, 60, 0)
local before = cash[b]
put(b, 0, 0); World.Step(0.5)
check(folder:FindFirstChild("Clown") ~= nil and told(b, "GOTCHA") and told(a, "fell for"), "the clown jumps out")
check(cash[b] == before and not World.Combat.IsKnocked(b), "nothing lost, nobody knocked down")
World.Step(4)
check(#folder:GetChildren() == 0, "the clown leaves")

-- kick me
rest()
check(use(a, "sign") == 250 and has(b, "KickMeSign"), "sign on the back")
local prompt = has(b, "KickMeSign").Paper.KickMePrompt
World.Clear()
local function kicks(): number
	local n = 0
	for _, e in World.Of("PrankFx") do n += if e.To == b and e.Args[1] == "Kick" then 1 else 0 end
	return n
end
prompt.Triggered:Fire(b)
check(kicks() == 0, "not by the victim")
prompt.Triggered:Fire(a); prompt.Triggered:Fire(a)
check(kicks() == 1, "one kick at a time")
put(a, 0, 60); World.Step(4); prompt.Triggered:Fire(a)
check(kicks() == 1, "not from far away")
put(a, 0, 0)
for _ = 1, 4 do World.Step(4); prompt.Triggered:Fire(a) end
check(kicks() == 5 and not has(b, "KickMeSign"), "falls off after five")
rest(); use(a, "sign"); b.Character:SetAttribute("InViralRun", true); World.Step(0.4)
check(not has(b, "KickMeSign"), "gone when a mini-game starts")
b.Character:SetAttribute("InViralRun", nil)
rest(); use(a, "sign"); b.Character:SetAttribute("Disguise", "plant"); World.Step(0.4)
check(not has(b, "KickMeSign"), "no sign on a plant")
b.Character:SetAttribute("Disguise", nil)
rest(); use(a, "pie"); b.Character:SetAttribute("Disguise", "plant"); World.Step(0.4)
check(not has(b, "PieFace"), "no cream on a plant")
b.Character:SetAttribute("Disguise", nil)
rest(); use(a, "sign"); World.Respawn(b, V3.new(0, 3, -8)); World.Step(0.4)
check(not has(b, "KickMeSign"), "gone with the old body")

-- toilet paper
rest()
check(use(a, "paper") == 0 and told(a, "else's base"), "needs a base")
plot, plotOwner = World.Box(V3.new(500, -0.5, 0), V3.new(100, 1, 100), { Name = "Base" }), b
local model = plot
plot = setmetatable({}, { __index = function(_, k) if k == "PrimaryPart" then return model end return model[k] end })
World.Workspace.Raycast = (function(old) return function(self, from, dir, params)
	if params and params.FilterDescendantsInstances and params.FilterDescendantsInstances[1] == plot then params.FilterDescendantsInstances = { model } end
	return old(self, from, dir, params)
end end)(World.Workspace.Raycast)
for k, v in REST do Plan[k] = v end
put(a, 435, 0)
mine = a
put(a, 460, 0)
check(use(a, "paper") == 0, "not the base of my own crew")
mine = nil
put(a, 435, 0)
check(use(a, "paper") == 2500 and folder:FindFirstChild("ToiletPaper") ~= nil and told(b, "Ann"), "from the sidewalk")
local wrap = folder.ToiletPaper
check(#wrap:GetChildren() <= 140, "not too many parts: " .. #wrap:GetChildren())
for _, p in wrap:GetChildren() do
	check(p.Anchored and not p.CanCollide and not p.CanQuery and math.abs(p.Position.X - 500) <= 52, "paper stays in the base and out of the way")
end
World.Step(10)
wrap.BigRoll.CleanPaperPrompt.Triggered:Fire(b)
check(folder:FindFirstChild("ToiletPaper") == nil, "cleaned up")
check(use(a, "paper") == 0 and told(a, "just wrapped"), "one base rests")
World.Step(301); put(a, 435, 0)
check(use(a, "paper") == 2500, "later again")
World.Step(76)
check(folder:FindFirstChild("ToiletPaper") == nil, "falls off by itself")

-- leaving
rest(); put(b, 0, -90); use(a, "crate")
World.Leave(a); World.Step(0.5)
check(#folder:GetChildren() == 0, "goes with its owner")
World.Finish("prank")
