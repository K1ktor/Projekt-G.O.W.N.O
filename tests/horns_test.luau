-- Car horns: every horn has a real sound shorter than the cooldown, and the AudioService rules (who may honk, spam, saving).
-- Run from the repo root with Lune: `lune run tests/horns_test`
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")

local failed = 0
local function check(ok: any, msg: string)
	if not ok then
		failed += 1
		print("FAIL " .. msg)
	end
end

local clock = 100
local handlers: any, played: any, services: any, cache: any = {}, {}, {}, {}
local pushes = 0
local player: any = {}
local function noop() end
local any: any = setmetatable({}, { __index = function() return { Connect = noop } end })
local game = { GetService = function(_, name)
	return if name == "ReplicatedStorage" then { Shared = { Horns = "Horns", Sounds = "Sounds", Remotes = "Remotes" } } else any
end }
local function load(name: any): any
	if name == "Registry" then return services end
	if name == "Remotes" then
		return { Event = function(event) return { OnServerEvent = { Connect = function(_, fn) handlers[event] = fn end } } end }
	end
	if cache[name] == nil then
		local path = (if name == "AudioService" then "src/server/Services/" else "src/shared/") .. name .. ".luau"
		cache[name] = luau.load(fs.readFile(path), { debugName = path, injectGlobals = true, environment = {
			game = game, workspace = any, require = load, script = { Parent = { Parent = { Registry = "Registry" } } },
			os = setmetatable({ clock = function() return clock end }, { __index = os }),
			typeof = function(v) return if type(v) == "table" and v.ClassName then "Instance" else typeof(v) end,
		} })()
	end
	return cache[name]
end
local Horns, Sounds = load("Horns"), load("Sounds")

-- list
local ids = {}
for _, h in Horns.List do
	check(not ids[h.Id], h.Id .. ": duplicate id")
	ids[h.Id] = true
	for _, key in { h.Sound, h.BigSound } do
		local e = Sounds.Library[key]
		check(e, h.Id .. ": no sound " .. key)
		for _, layer in e and e.Layers or {} do
			check(Sounds.Library[layer[1]], key .. ": no layer " .. layer[1])
			check((layer[2] or 0) + (layer[5] or 0) <= 1.6, key .. ": longer than the cooldown")
		end
	end
end
check(Horns.Get("gone").Id == "stock" and Horns.Get(nil).Id == "stock" and Horns.Get(5).Id == "stock", "unknown horn = normal")

-- server
local data: any = { Horn = "stock" }
local cargo = 1
local model: any = { ClassName = "Model", Parent = true, PrimaryPart = "chassis", GetAttribute = function() return cargo end }
local seat: any = { IsDescendantOf = function(_, m) return m == model end }
local hum: any = { SeatPart = seat }
player.Character = { FindFirstChildOfClass = function() return hum end }
services.VehicleService = { GetVehicle = function() return model end }
services.DataService = { Get = function() return data end, QueuePush = function() pushes += 1 end }
Sounds.PlayAt = function(key) table.insert(played, key) end
Sounds.Group, Sounds.Watch = noop, noop
load("AudioService"):Init()

local function honk(): string?
	table.clear(played)
	handlers.Horn(player)
	return played[1]
end
check(honk() == "Horn", "normal horn")
clock += 1
check(honk() == nil, "spam inside the cooldown")
clock += 1
cargo = 6
check(honk() == "TruckHorn", "big car keeps the truck horn")
for _, bad in { "nope", 5, {} } :: { any } do
	handlers.SetHorn(player, bad)
end
check(data.Horn == "stock" and pushes == 0, "bad horn ids are ignored")
handlers.SetHorn(player, "clown")
handlers.SetHorn(player, "clown")
check(data.Horn == "clown" and pushes == 1, "horn saved once")
clock += 2
check(honk() == "HornClown", "picked horn, big car too")
clock += 2
hum.SeatPart = nil
check(honk() == nil, "no horn on foot")
hum.SeatPart = { IsDescendantOf = function() return false end }
check(honk() == nil, "no horn from another car")

print(if failed == 0 then "horns_test OK" else failed .. " failed")
process.exit(if failed == 0 then 0 else 1)
