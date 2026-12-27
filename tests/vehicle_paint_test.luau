-- Car paint: rules, saves, and "colours never change the list of parts" (VehicleService repaints cars part by part).
-- Also the ability button of every car on the real VehicleService. Run from the repo root: `lune run tests/vehicle_paint_test`
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local process = require("@lune/process")

local cache = {}
local function load(name: string): any
	if cache[name] == nil then
		local path = "src/shared/" .. name .. ".luau"
		cache[name] = luau.load(fs.readFile(path), { debugName = path, injectGlobals = true, environment = {
			Color3 = roblox.Color3, Vector3 = roblox.Vector3, Enum = roblox.Enum, CFrame = roblox.CFrame,
			script = { Parent = setmetatable({}, { __index = function(_, k) return if k == "CarKit" then "Models/Cars/CarKit" else k end }) },
			require = load,
		} })()
	end
	return cache[name]
end
local Config = load("Config")
local Paint = load("VehiclePaint")

local failed = 0
local function check(ok: any, msg: string)
	if not ok then
		failed += 1
		print("FAIL " .. msg)
	end
end

-- client input and saves
local c = Paint.Clean({ Body = "red", Accent = "nope", Rims = 5, Glow = "black", GlowOwned = true, Evil = "red" })
check(c.Body == "red" and not c.Accent and not c.Rims and not c.Glow and c.GlowOwned == nil and c.Evil == nil, "Clean")
check(next(Paint.Clean("x")) == nil, "Clean of a non-table")
local saved = Paint.CleanSave({ van = { Glow = "lime", GlowOwned = true }, gone = { Body = "red" }, sports = 3, tuner = {} }, Config.Vehicles)
check(saved.van.Glow == "lime" and saved.van.GlowOwned and not saved.gone and not saved.sports and not saved.tuner, "CleanSave")
check(Paint.Same({ Body = "red", GlowOwned = true }, { Body = "red" }) and not Paint.Same({ Body = "red" }, nil) and Paint.Same(nil, {}), "Same")

local FILES = { hatchback = "Hatchback", tuner = "Tuner", van = "Van", getaway = "Getaway", sports = "Supercar", monster = "Monster", rocket = "Rocket",
	cart = "Cart", throne = "Throne", lowrider = "Lowrider", duck = "Duck", saucer = "Saucer", jet = "Jet" }
local function hex(color)
	return color and "#" .. color:ToHex()
end
local function where(ps): string
	return table.concat({ ps.n, ps.s, ps.g or "", table.concat(ps.size, ","), table.concat(ps.p, ","), table.concat(ps.r or {}, ",") }, "|")
end
local function compare(id: string, build: (any) -> any, v: any)
	local function parts(paint): { any }
		local col = Paint.Colors(v, paint)
		return build({ id = "t", color = hex(col.Body), accent = hex(col.Accent), rim = hex(col.Rims) }).parts
	end
	local stock = parts({})
	for _, slot in { "Body", "Accent", "Rims" } do
		for _, colour in { "mint", "black" } do
			local new, changed = parts({ [slot] = colour }), 0
			check(#new == #stock, id .. ": number of parts changed by " .. slot)
			for i, ps in stock do
				check(new[i] and where(new[i]) == where(ps), id .. ": part moved by " .. slot .. ": " .. ps.n)
				if new[i] and new[i].c ~= ps.c then
					changed += 1
				end
			end
			check(changed > 0, id .. ": " .. slot .. " changes nothing")
		end
	end
	local dims = build({ id = "t" }).dims
	check(#Paint.GlowParts(dims, roblox.Color3.fromHex("#8cf03c")) == 3 and dims.Length > 5 and dims.Width > 4, id .. ": dims for the neon")
end
for _, v in Config.VehicleList do
	check(Paint.GlowPrice(v) > 0, v.Id .. ": neon price")
	if FILES[v.Id] then
		local gen = load("Models/Cars/Drive" .. FILES[v.Id])
		compare(v.Id, gen.build, v)
		if gen.buildTrailer then
			compare(v.Id .. " trailer", gen.buildTrailer, v)
		end
	else
		check(v.Id == "scooter", v.Id .. ": no model in this test")
	end
end

----------------------------------------------------------------------
-- The real VehicleService on mocked instances: spawn, paint, pay for the neon, repaint the same car
----------------------------------------------------------------------
local V3, CF = roblox.Vector3, roblox.CFrame
local anySignal = { Connect = function() return { Disconnect = function() end } end }
local Inst, methods = {}, {}
Inst.__index = function(self, k)
	if methods[k] then
		return methods[k]
	end
	local v = rawget(self, "p")[k]
	if v ~= nil then
		return v
	end
	for _, child in rawget(self, "kids") do
		if child.p.Name == k then
			return child
		end
	end
	return if k == "Position" and self.p.CFrame then self.p.CFrame.Position elseif k == "Triggered" or k == "Died" then anySignal else nil
end
Inst.__newindex = function(self, k, v)
	if k == "Parent" then
		local old = self.p.Parent
		if old then
			table.remove(old.kids, table.find(old.kids, self))
		end
		if v then
			table.insert(v.kids, self)
		end
	end
	self.p[k] = v
end
local function new(class: string): any
	return setmetatable({ p = { ClassName = class, Name = class }, kids = {}, attrs = {} }, Inst)
end
function methods.SetAttribute(self, k, v) self.attrs[k] = v end
function methods.GetAttribute(self, k) return self.attrs[k] end
function methods.GetChildren(self) return table.clone(self.kids) end
function methods.GetDescendants(self)
	local out = {}
	for _, child in self.kids do
		table.insert(out, child)
		table.move(child:GetDescendants(), 1, 9999, #out + 1, out)
	end
	return out
end
function methods.GetPropertyChangedSignal() return anySignal end
function methods.Destroy(self) self.Parent = nil end
function methods.IsA(self, class)
	return self.p.ClassName == class or (class == "BasePart" and table.find({ "Part", "WedgePart", "VehicleSeat" }, self.p.ClassName) ~= nil)
end
function methods.FindFirstChild(self, name, deep)
	for _, child in self.kids do
		if child.p.Name == name then
			return child
		end
	end
	for _, child in if deep then self.kids else {} do
		local found = child:FindFirstChild(name, true)
		if found then
			return found
		end
	end
	return nil
end
function methods.FindFirstChildOfClass(self, class)
	for _, child in self.kids do
		if child.p.ClassName == class then
			return child
		end
	end
	return nil
end

local clock, messages, handlers = 1000, {}, {}
local workspaceMock = new("Workspace")
workspaceMock.Gravity = 196.2
methods.Raycast = function(_, from)
	return { Position = V3.new(from.X, 0, from.Z), Normal = V3.new(0, 1, 0), Instance = workspaceMock }
end
function methods.GetServerTimeNow() return clock + 5000 end
methods.GetPartBoundsInBox = function() return {} end
local root = new("Part")
root.Name, root.CFrame = "HumanoidRootPart", CF.new(0, 3, 0)
local char, hum = new("Model"), new("Humanoid")
hum.Health = 100
root.Parent, hum.Parent = char, char
local player = new("Player")
player.Name, player.UserId, player.Character, player.CharacterAdded, player.CharacterRemoving = "Tester", 1, char, anySignal, anySignal
local data = { Cash = 0, Vehicles = {}, VehiclePaint = {} }
for _, v in Config.VehicleList do
	data.Vehicles[v.Id] = true
end
local baseAhead = nil
local registry = {
	PlotService = { GetPlotAt = function(pos) return nil, if pos.Z < -15 then baseAhead else nil end },
	DataService = {
		Get = function(_) return data end,
		Push = function(_) end,
		SpendCash = function(_, n)
			if data.Cash < n then
				return false
			end
			data.Cash -= n
			return true
		end,
	},
}
local library = {
	DriveSpec = function(id, color, accent, rim)
		return FILES[id] and load("Models/Cars/Drive" .. FILES[id]).build({ id = id, color = hex(color), accent = hex(accent), rim = hex(rim) })
	end,
	DriveTrailerSpec = function(id, color, accent, len, rim)
		local gen = load("Models/Cars/Drive" .. FILES[id])
		return gen.buildTrailer and gen.buildTrailer({ id = id, color = hex(color), accent = hex(accent), trailerLen = len, rim = hex(rim) })
	end,
}
local env: any = {}
for k, v in roblox do
	env[k] = v
end
local anyModule = setmetatable({}, { __index = function(_, k) return k end })
local tags, used = {}, {}
local serviceMock = { HasTag = function() return false end, AddTag = function(_, _, tag) tags[tag] = true end, GetPlayers = function() return { player } end, GetPlayerFromCharacter = function() return player end, PlayerAdded = anySignal, PlayerRemoving = anySignal }
env.game = { GetService = function(_, n) return if n == "ReplicatedStorage" then { Shared = setmetatable({ Models = anyModule }, { __index = function(_, k) return k end }) } else serviceMock end }
env.workspace, env.Instance = workspaceMock, { new = new }
env.script = { Parent = { Parent = anyModule } }
local later = {}
env.task = { delay = function(_, fn) table.insert(later, fn) end, defer = function() end, spawn = function() end }
env.os = { clock = function() return clock end, time = os.time }
env.RaycastParams, env.OverlapParams = { new = function() return {} end }, { new = function() return {} end }
-- Lune's two-value constructors are not needed here, only something to store
env.NumberSequence, env.ColorSequence, env.NumberRange = { new = function() return {} end }, { new = function() return {} end }, { new = function() return {} end }
env.NumberSequenceKeypoint, env.ColorSequenceKeypoint = env.NumberSequence, env.NumberSequence
local expectWarn = false
env.warn = function(...)
	check(expectWarn, "warn: " .. table.concat({ ... }, " "))
end
local jetEnv = { script = { Parent = anyModule }, require = function() return registry end, workspace = workspaceMock, CFrame = CF, Vector3 = V3, Enum = roblox.Enum, RaycastParams = env.RaycastParams }
local JetFlight = luau.load(fs.readFile("src/server/JetFlight.luau"), { debugName = "JetFlight", injectGlobals = true, environment = jetEnv })()
env.require = function(name)
	if name == "JetFlight" then
		return JetFlight
	elseif name == "VehicleAbilities" then
		return setmetatable({}, { __index = function(_, kind) return function(car) used[kind] = car end end })
	elseif name == "Registry" then
		return registry
	elseif name == "ModelLibrary" then
		return library
	elseif name == "CrateModels" then
		return {}
	elseif name == "Signal" then
		return { new = function() return { Fire = function() end, Connect = function() end } end }
	elseif name == "VehicleDrive" then
		return { Constants = { DRIFT_ENTER_SPEED = 20, DRIFT_EXIT_SPEED = 15 }, Bind = function() return {} end, GetHandling = function(id) return Config.VehicleHandling[id] end }
	elseif name == "Remotes" then
		return { Event = function(n)
			return { FireClient = function(_, _, text) table.insert(messages, text) end, OnServerEvent = { Connect = function(_, fn) handlers[n] = fn end } }
		end }
	end
	return load(name)
end
local path = "src/server/Services/VehicleService.luau"
local Service = luau.load(fs.readFile(path), { debugName = path, injectGlobals = true, environment = env })()
Service:Init()

local function colours(model): { [string]: number }
	local out = {}
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") and p.Color and (p.Transparency or 0) < 1 then
			local k = string.lower(p.Color:ToHex())
			out[k] = (out[k] or 0) + 1
		end
	end
	return out
end
local function count(model, name: string): number
	local n = 0
	for _, p in model:GetChildren() do
		n += if p.Name == name then 1 else 0
	end
	return n
end
local function same(a, b): boolean
	for k, n in a do
		if b[k] ~= n then
			return false
		end
	end
	for k in b do
		if not a[k] then
			return false
		end
	end
	return true
end
local LOOK = { Body = "purple", Accent = "lime", Rims = "gold", Glow = "cyan", GlowOwned = true }
for _, v in Config.VehicleList do
	clock += 10
	data.Cash = Paint.GlowPrice(v) - 1
	local model = Service.SpawnVehicle(player, v.Id)
	check(model, v.Id .. ": spawn: " .. tostring(messages[#messages]))
	if not model then
		continue
	end
	local stock = colours(model)
	clock += 1
	handlers.PaintVehicle(player, v.Id, LOOK)
	check(data.VehiclePaint[v.Id] == nil and same(colours(model), stock), v.Id .. ": neon without the cash (or with a faked GlowOwned) must change nothing")
	data.Cash += 1
	clock += 1
	handlers.PaintVehicle(player, v.Id, LOOK)
	check(data.Cash == 0 and data.VehiclePaint[v.Id].GlowOwned, v.Id .. ": neon is paid once")
	local painted = colours(model)
	for _, hexColor in { "8c3cf0", "8cf03c", "ffc800", "00e8ff" } do
		check(painted[hexColor], v.Id .. ": colour missing on the car: " .. hexColor)
	end
	local glows = if v.Trailer then 6 else 3
	check(count(model, "PaintGlow") == glows, v.Id .. ": neon parts")
	clock += 1
	handlers.PaintVehicle(player, v.Id, { Glow = "red" })
	check(data.VehiclePaint[v.Id].Glow == "red" and count(model, "PaintGlow") == glows, v.Id .. ": another neon colour is free")
	clock += 1
	handlers.PaintVehicle(player, v.Id, {})
	check(count(model, "PaintGlow") == 0 and same(colours(model), stock), v.Id .. ": back to stock")
	check(data.VehiclePaint[v.Id].GlowOwned, v.Id .. ": the neon stays bought")
	clock += 10
	handlers.PaintVehicle(player, v.Id, LOOK)
	check(same(colours(Service.SpawnVehicle(player, v.Id)), painted), v.Id .. ": a new spawn has the saved paint")
end
-- the ability button: only the seated driver, one use per cooldown, a fresh car does not shorten it
local soundKeys = fs.readFile("src/shared/Sounds.luau")
for _, v in Config.VehicleList do
	clock += 100
	local model = Service.SpawnVehicle(player, v.Id)
	local seat = model:FindFirstChild("DriverSeat")
	model:FindFirstChild("Chassis").AssemblyLinearVelocity = V3.zero
	table.clear(used)
	table.clear(tags)
	handlers.VehicleAction(player, "Ability", true)
	check(next(tags) == nil, v.Id .. ": ability without sitting in the car")
	hum.SeatPart, seat.Occupant = seat, hum
	handlers.VehicleAction(player, "Ability", true)
	local ab = v.Ability and Config.VehicleAbilities[v.Ability]
	if not ab then
		check(next(tags) == nil, v.Id .. ": has no ability")
	else
		check(tags["SFX:" .. ab.Sound] and string.find(soundKeys, "\n\t" .. ab.Sound .. " = {"), v.Id .. ": ability sound")
		check(model:GetAttribute("AbilityReadyAt") == clock + 5000 + ab.Cooldown, v.Id .. ": cooldown")
		check((model:GetAttribute("NitroActive") == true) == (ab.Boost ~= nil), v.Id .. ": boost flag")
		check((model:GetAttribute("HopAt") ~= nil) == (ab.Jump ~= nil), v.Id .. ": hop flag")
		check((ab.Kind == nil) == (next(used) == nil) and (not ab.Kind or used[ab.Kind].Alive()), v.Id .. ": world effect")
		table.clear(tags)
		clock += ab.Cooldown - 0.1
		handlers.VehicleAction(player, "Ability", true)
		hum.SeatPart = nil
		clock += if ab.Cooldown > 5 then 0 else 1
		check(next(tags) == nil, v.Id .. ": used again too early")
	end
	local mounts = #load("Models/Cars/Drive" .. (FILES[v.Id] or "Van")).build({ id = "t" }).meta.crateMounts
	check(not v.Style or (mounts == v.CrateSlots and v.Tag and v.Perk and v.Ability and Config.VehicleHandling[v.Id]), v.Id .. ": crate places and texts")
	hum.SeatPart = nil
end
do
	clock += 100
	local model = Service.SpawnVehicle(player, "lowrider")
	local seat = model:FindFirstChild("DriverSeat")
	model:FindFirstChild("Chassis").AssemblyLinearVelocity = V3.new(0, 0, -30)
	hum.SeatPart, seat.Occupant, baseAhead = seat, hum, new("Player")
	handlers.VehicleAction(player, "Ability", true)
	check(model:GetAttribute("HopAt") == nil and string.find(messages[#messages], "bases"), "no hop into another player's base")
	baseAhead = nil
	handlers.VehicleAction(player, "Ability", true)
	check(model:GetAttribute("HopAt") ~= nil, "a refused hop costs no cooldown")
	hum.SeatPart = nil
end
do
	local jet, throne = Config.Vehicles.jet, Config.Vehicles.throne
	clock += 100
	local first = Service.SpawnVehicle(player, "throne")
	first:FindFirstChild("Chassis").AssemblyLinearVelocity = V3.zero
	local seat = first:FindFirstChild("DriverSeat")
	hum.SeatPart, seat.Occupant = seat, hum
	handlers.VehicleAction(player, "Ability", true)
	clock += 6
	local again = Service.SpawnVehicle(player, "throne")
	check(math.abs(again:GetAttribute("AbilityReadyAt") - (clock + 5000 + Config.VehicleAbilities[throne.Ability].Cooldown - 6)) < 0.01, "a respawn keeps the cooldown")
	-- in the air TAKEOFF works again after the cooldown, also with bought nitro burning and a base ahead
	clock += 100
	local model = Service.SpawnVehicle(player, "jet")
	model:FindFirstChild("Chassis").AssemblyLinearVelocity = V3.new(0, 0, -30)
	seat = model:FindFirstChild("DriverSeat")
	hum.SeatPart, seat.Occupant, baseAhead = seat, hum, new("Player")
	handlers.VehicleAction(player, "Ability", true)
	check(model:GetAttribute("HopAt") == nil, "no take-off right in front of another player's base")
	baseAhead = nil
	handlers.VehicleAction(player, "Ability", true)
	local firstHop = model:GetAttribute("HopAt")
	baseAhead = new("Player")
	clock += Config.VehicleAbilities[jet.Ability].Cooldown
	handlers.VehicleAction(player, "Ability", true)
	check(firstHop and model:GetAttribute("HopAt") == clock + 5000, "TAKEOFF again in the air")
	-- the real server step: held above the base, and put back at the take-off after coming down in it
	local frame
	serviceMock.Heartbeat = { Connect = function(_, fn) frame = fn end }
	methods.SetNetworkOwner = function() end
	methods.PivotTo = function(self, cf) self:FindFirstChild("Chassis").CFrame = cf end
	seat.ThrottleFloat, seat.SteerFloat = 0, 0
	Service:Start()
	local chassis = model:FindFirstChild("Chassis")
	local start = chassis.Position
	workspaceMock.FallenPartsDestroyHeight = -260
	local onGround = methods.Raycast
	methods.Raycast = function() return nil end
	chassis.CFrame = CF.new(0, 60, -40)
	clock += 1
	frame(1 / 60)
	check(model:GetAttribute("KeepUp") == 45 and model:GetAttribute("HopAt") ~= 0, "flying over a base is fine")
	chassis.CFrame = CF.new(0, 10, -40)
	table.clear(messages)
	frame(1 / 60)
	check(model:GetAttribute("HopAt") == 0 and model:GetAttribute("KeepUp") == nil and string.find(messages[#messages] or "", "bases"), "coming down in a base ends the flight")
	check((chassis.Position - start).Magnitude < 4 and model:GetAttribute("DriverUserId") == 0, "and the jet stands at its take-off, held by the server")
	methods.Raycast = onGround
	clock += 100
	player:SetAttribute("InRace", "block")
	handlers.VehicleAction(player, "Ability", true)
	check(model:GetAttribute("HopAt") == 0 and model:GetAttribute("NitroActive") and model:GetAttribute("AbilityReadyAt") == clock + 5011, "in a race: only the boost, with the longer cooldown")
	player:SetAttribute("InRace", nil)
	baseAhead = nil
	hum.SeatPart = nil
end
do -- a car the player could not be put into stays usable, and a broken spawn ends cleanly
	local sits = 0
	methods.Sit = function() sits += 1 end
	local function spawn(): any
		clock += 100
		table.clear(later)
		return Service.SpawnVehicle(player, "van")
	end
	local model = spawn()
	local prompt = model:FindFirstChild("DrivePrompt", true)
	check(prompt.Enabled == false, "no prompt before the player is put into the car")
	hum.Health = 0
	later[#later]()
	hum.Health = 100
	check(sits == 0 and prompt.Enabled == true, "died before sitting down: the car can still be entered")
	model = spawn()
	char:SetAttribute("InDomainClash", true)
	later[#later]()
	check(sits == 0, "nobody is seated out of a Domain Clash")
	check(spawn() == nil, "no car during a Domain Clash")
	char:SetAttribute("InDomainClash", nil)
	player:SetAttribute("InRace", "block")
	check(spawn() == nil and model.Parent ~= nil, "the car key does not end a race")
	player:SetAttribute("InRace", nil)
	model = spawn()
	later[#later]()
	check(sits == 1, "normally the owner sits down")
	local make = env.Instance.new
	env.Instance.new, expectWarn = function(class) return if class == "VehicleSeat" then error("broken") else make(class) end, true
	local ok, broken = pcall(spawn)
	env.Instance.new, expectWarn = make, false
	check(ok and broken == nil, "a car that can't be built is refused, not an error")
	check(spawn() ~= nil, "and the next spawn works")
	methods.Sit = nil
end
data.Vehicles.sports = nil
clock += 1
data.VehiclePaint = {}
handlers.PaintVehicle(player, "sports", { Body = "red" })
handlers.PaintVehicle(player, "nope", { Body = "red" })
handlers.PaintVehicle(player, "van", "red")
check(next(data.VehiclePaint) == nil, "cars you don't own and bad input")

print(if failed == 0 then "vehicle_paint_test OK" else failed .. " failed")
process.exit(if failed == 0 then 0 else 1)
