-- Disguises: the props as models, buying and wearing, and everything that makes a disguise pop off.
-- Run from the repo root: `lune run tests/disguise_test`
-- `lune run tests/disguise_test dump DIR` writes the props as JSON for a picture.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Game = require("./lib/island_game")
local V3 = roblox.Vector3

local failed = 0
local function check(ok: any, msg: string)
	if not ok then
		failed += 1
		print("FAIL " .. msg)
	end
end

----------------------------------------------------------------------
-- Models
----------------------------------------------------------------------
local Models = luau.load(fs.readFile("src/shared/Models/DisguiseModels.luau"), { debugName = "DisguiseModels" })()
local w = Game.new({ Id = "hub", Name = "Creator Island", MinLevel = 0, Center = V3.new(0, 0, 0), HalfX = 900, HalfZ = 340 })
local D = w.load("Disguises")
local price, seen = 0, {}
for _, def in D.List do
	check(not seen[def.Id], def.Id .. ": id used twice")
	seen[def.Id] = true
	check(def.Price > price, def.Id .. ": costs more than the one before")
	price = def.Price
	local spec = Models.Spec(def.Id)
	check(spec and #spec.parts <= 45, `{def.Id}: {spec and #spec.parts} parts`)
	local low, high, eyes = math.huge, 0, 0
	for _, p in spec.parts do
		local tall = if p.s == "Cylinder" and p.r and p.r[3] == 90 then p.size[1] else p.size[2]
		if p.g == "eyes" then
			eyes += 1
		elseif not p.r or p.r[3] == 90 then
			low, high = math.min(low, p.p[2] - tall / 2), math.max(high, p.p[2] + tall / 2)
		end
	end
	check(math.abs(low) < 0.15, `{def.Id}: stands on the ground ({low})`)
	check(high > 2.8 and high < 6.5, `{def.Id}: about as big as a player ({high})`)
	check(eyes == 4, def.Id .. ": two eyes with pupils")
	if process.args[1] == "dump" then
		fs.writeFile(`{process.args[2]}/{def.Id}.json`, serde.encode("json", spec))
	end
end
check(Models.Spec("nope") == nil, "unknown prop")
local open = 0
for t = 0, 899 do
	open += if D.Peeking(7, t / 10) then 1 else 0
end
check(open > 40 and open < 100, `a still prop peeks, but rarely ({open} of 900)`)

----------------------------------------------------------------------
-- Server
----------------------------------------------------------------------
local function signal(): any
	local fns = {}
	return { Connect = function(_, f) table.insert(fns, f) end, Fire = function(_, ...) for _, f in fns do f(...) end end }
end
local saves: any, danced = {}, 0
local reg = w.registry
reg.DataService.Get = function(_, p) return saves[p] end
reg.DataService.QueuePush = function() end
reg.DataService.SpendCash = function(_, p, n)
	if saves[p].Cash < n then return false end
	saves[p].Cash -= n
	return true
end
reg.CombatService.PlayerKnocked = signal()
reg.EmoteService = { Stop = function() danced += 1 end }
w.replicated.PromptButtonHoldBegan = signal()
local service = w.load("DisguiseService")
service:Init()
pcall(service.Start, service) -- connects, then the fake task.wait stops the loop

local p = w.player("A", V3.new(0, 3, 0))
saves[p] = { Cash = 50_000 }
local tools = 0
local function hum(): any
	local h = p.Character:FindFirstChildOfClass("Humanoid")
	h.UnequipTools = function() tools += 1 end
	return h
end
hum()
local function act(action: any, id: any): any
	w.remote("DisguiseAction").OnServerEvent:Fire(p, action, id)
	return p.Character:GetAttribute("Disguise")
end
local function later(seconds: number): any
	w.run(service, seconds)
	return p.Character:GetAttribute("Disguise")
end
local function fresh(): any -- in a box again
	later(20)
	act("Wear", nil)
	later(2)
	return act("Wear", "box")
end

check(act("Wear", "box") == nil, "not bought yet")
check(act("Buy", "box") == "box" and saves[p].Cash == 47_500, "bought and put on")
check(danced == 1 and tools == 1, "stops the dance and puts the weapon away")
later(2)
act("Buy", "box")
check(saves[p].Cash == 47_500, "nobody pays twice")
check(act("Buy", "toilet") == "box" and saves[p].Cash == 47_500 and w.told(p, "Not enough cash"), "too expensive")
check(act("Buy", "nope") == "box" and act("Wear", 5) == "box" and act({}, {}) == "box", "junk is ignored")
later(2)
check(act("Buy", "plant") == "plant", "changes into another one")
later(2)
check(later(120) == "plant", "stays on")
check(act("Wear", nil) == nil and act("Wear", "box") == nil, "no flickering on and off")
later(2)
check(act("Wear", "box") == "box", "and on again")

local closed: any = nil
reg.DomainClashService = { Close = function(_, who) closed = who end }
later(20) act("Wear", nil) later(2) act("Wear", "box")
check(closed == p, "an open domain closes")

local function popsOff(name: string, on: () -> (), off: () -> (), gap: number)
	check(fresh() == "box", name .. ": wears it before")
	on()
	check(later(0.2) == nil, name .. " pops it off")
	check(act("Wear", "box") == nil, name .. " keeps it off")
	off()
	later(gap - 1)
	check(act("Wear", "box") == nil, name .. ": cooldown")
	later(1.5)
	check(act("Wear", "box") == "box", name .. ": fine after the cooldown")
end
local function attribute(name: string, player: boolean, gap: number, value: any)
	popsOff(name, function()
		(if player then p else p.Character):SetAttribute(name, value or true)
	end, function()
		(if player then p else p.Character):SetAttribute(name, nil)
	end, gap)
end
for _, name in { "Knocked", "Pinned", "Ascending", "StatusKind" } do
	attribute(name, false, D.HitGap)
end
attribute("CarryingInfluencer", true, D.HitGap, "x")
for _, name in { "InRace", "InStarHop", "InBooBash", "InDinoNest", "CarryingBomb", "HasCrown", "InBossFight", "CarryingSwellCrate", "CarryingOwn", "SoupItems" } do
	attribute(name, true, D.SwitchGap)
end
for _, name in { "InViralRun", "InCloudClimb", "InDomainClash", "OnFerry", "InHotel" } do
	attribute(name, false, D.SwitchGap)
end
popsOff("a seat", function() hum().SeatPart = p.Character end, function() hum().SeatPart = nil end, D.SwitchGap)
popsOff("a crate", function() p.carrying = true end, function() p.carrying = false end, D.SwitchGap)
popsOff("losing health", function() hum().Health = 60 end, function() end, D.HitGap)
local tool: any
popsOff("a weapon", function() tool = w.inst("Tool", "Tool", p.Character) end, function() tool:Destroy() end, D.FightGap)

-- stealing: gone the moment the prompt is held, and no second try from behind a plant
check(fresh() == "box", "sneaks in")
w.replicated.PromptButtonHoldBegan:Fire({ Name = "OtherPrompt" }, p)
check(p.Character:GetAttribute("Disguise") == "box", "other prompts are fine")
w.replicated.PromptButtonHoldBegan:Fire({ Name = "StealPrompt" }, p)
check(p.Character:GetAttribute("Disguise") == nil, "holding a steal prompt shows who it is")
later(D.HitGap - 1)
check(act("Wear", "box") == nil, "no hiding right after")

-- knocked while not disguised
later(20)
act("Wear", nil)
later(2)
reg.CombatService.PlayerKnocked:Fire(p)
later(D.HitGap - 1)
check(act("Wear", "box") == nil, "no hiding right after a knock")

-- health that went down before doesn't matter, healing neither
hum().Health = 40
check(fresh() == "box" and later(1) == "box", "hurt before = no problem")
hum().Health = 90
check(later(1) == "box", "healing keeps it on")

-- death + respawn
hum().Health = 0
check(later(0.2) == nil, "dead people are no plants")
hum().Health = 100
fresh()
p.Character = w.inst("Model", "A")
w.inst("Humanoid", "Humanoid", p.Character).Health = 100
hum()
w.inst("Part", "HumanoidRootPart", p.Character).CFrame = roblox.CFrame.new(0, 3, 0)
later(2)
check(act("Wear", "box") == "box", "works after a respawn")
service.Drop(p)
check(service.Of(p) == nil and p.Character:GetAttribute("Disguise") == nil, "Drop")
later(2)
act("Wear", "box")
check(service:Of(p) == "box", "Of")
service:Drop(p)
check(service:Of(p) == nil, "Drop with a colon")
w.kick(p)
later(1)
check(w.warnings == 0, "no warnings")

print(if failed == 0 then "disguise_test: all ok" else ("disguise_test: %d failed"):format(failed))
process.exit(if failed == 0 then 0 else 1)
