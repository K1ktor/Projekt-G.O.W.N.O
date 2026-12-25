-- HiddenTrophyService: notices the silly things of Shared/HiddenTrophies, pays once and tells the player (UI/HiddenTrophies).
-- Saved: data.HiddenTrophies = { Found = { [id] = os.time() }, Pets = number, Paid = { ["5"] = true } }; survives a rebirth.
-- Most rules look at the state of the player every TICK. What can't be seen that way is reported:
--   * Note(player, kind, arg?) from other services: "Horn", "Fall", "Couch", "Race" (arg = medal id or nil)
--   * remotes "PetCat" (ownerUserId; the cats live on the clients) and "TrophyPoke" (10 taps on a locked trophy)
-- API: Note, DevNext(player) -> string (dev console: get the next missing one, all found = start over)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(script.Parent.Parent.Registry)
local IslandGame = require(script.Parent.Parent.IslandGame)
local Config = require(ReplicatedStorage.Shared.Config)
local DinoNestPlan = require(ReplicatedStorage.Shared.DinoNestPlan)
local Emotes = require(ReplicatedStorage.Shared.Emotes)
local HubToysPlan = require(ReplicatedStorage.Shared.HubToysPlan)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local SwampSoupPlan = require(ReplicatedStorage.Shared.SwampSoupPlan)
local Trophies = require(ReplicatedStorage.Shared.HiddenTrophies)

local HiddenTrophyService = {}

local C = Config.HiddenTrophies
local TICK = 0.25
local SLOW_EVERY = 5 -- s, rules that only read the save
local MARKET = Vector3.new(0, 0, 140) -- MapService MARKET_CENTER
local CAR_FELL_Y = -110 -- under every island
local STUDS_PER_METER = 1 / (Config.Missions.MetersPerStud or 0.28)
local REVERSE_STUDS = 200 * STUDS_PER_METER
local CAT_REACH = 130 -- from the middle of the cat's plot
local PET_GAP = 2.5

type State = {
	Horns: { number },
	Falls: { number },
	Reverse: number, -- studs
	GuestSince: number?,
	EmoteAt: number,
	PetAt: number,
	SlowAt: number,
}

local g = IslandGame.new("HiddenTrophyService", "🏆", Color3.fromRGB(190, 120, 255))
local states: { [Player]: State } = {}
local lastStep = 0

local function flatDistance(a: Vector3, b: Vector3): number
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

local function stateOf(player: Player): State
	local st = states[player]
	if not st then
		st = { Horns = {}, Falls = {}, Reverse = 0, GuestSince = nil, EmoteAt = -math.huge, PetAt = -math.huge, SlowAt = -math.huge }
		states[player] = st
	end
	return st
end

-- data.HiddenTrophies, repaired in place (nil until the save is loaded)
local function saveOf(player: Player): (any, any)
	local data = g.call("DataService", "Get", player)
	if type(data) ~= "table" then
		return nil, nil
	end
	if type(data.HiddenTrophies) ~= "table" then
		data.HiddenTrophies = {}
	end
	local save = data.HiddenTrophies
	for _, key in { "Found", "Paid" } do
		if type(save[key]) ~= "table" then
			save[key] = {}
		end
	end
	return save, data
end

local function unlock(player: Player, id: string)
	local save = saveOf(player)
	if not save or save.Found[id] then
		return
	end
	save.Found[id] = os.time()
	local income = tonumber(g.call("InfluencerService", "GetIncomePerSecond", player)) or 0
	local cash = math.max(C.CashMin, math.floor(income * C.CashSeconds))
	g.call("DataService", "AddCash", player, cash)
	g.call("LevelService", "AddXP", player, C.Fame, "HiddenTrophy")

	local count = Trophies.Count(save)
	for _, m in C.Milestones do
		local need = m.Count or Trophies.Total
		if count >= need and not save.Paid[tostring(need)] then
			save.Paid[tostring(need)] = true
			-- waits in the Missions tab until claimed
			g.call("MissionService", "AddPending", player, need .. " hidden trophies", m.Reward, "HiddenTrophies")
			g.notify(player, need .. " HIDDEN TROPHIES! Your prize waits in Missions!")
		end
	end
	Remotes.Event("HiddenTrophyFound"):FireClient(player, id, cash, count)
	g.call("DataService", "QueuePush", player)
end

-- remembers now and tells if it happened `times` times in the last `seconds`
local function often(list: { number }, times: number, seconds: number, now: number): boolean
	table.insert(list, now)
	if #list > times then
		table.remove(list, 1)
	end
	return #list == times and now - list[1] <= seconds
end

----------------------------------------------------------------------
-- What the player is doing right now
----------------------------------------------------------------------
local function isDance(emote: any): boolean
	local def = type(emote) == "string" and Emotes.ById[emote]
	return def and not def.Seconds or false
end

-- other living players within `reach` studs: their characters
local function near(player: Player, at: Vector3, reach: number): { Model }
	local out = {}
	for _, other in Players:GetPlayers() do
		if other ~= player then
			local char, _, root = g.parts(other)
			if char and root and (root.Position - at).Magnitude <= reach then
				table.insert(out, char)
			end
		end
	end
	return out
end

-- somebody else's base (not the own one and not the one of the own crew)
local function strangersPlot(player: Player, at: Vector3): boolean
	if g.call("PlotService", "IsHome", player, at) then
		return false
	end
	-- (g.call gives back only the first result)
	local _, owner = Registry.PlotService.GetPlotAt(at)
	return owner ~= nil and owner ~= player
end

local function carRules(player: Player, st: State, model: Model, root: BasePart, zone: any, dt: number)
	local at = root.Position
	local id = model:GetAttribute("VehicleId")
	if at.Y < CAR_FELL_Y then
		unlock(player, "airbag")
	end
	if id == "throne" and flatDistance(at, Vector3.new(HubToysPlan.Throne.X, 0, HubToysPlan.Throne.Z)) < 40 then
		unlock(player, "porcelain")
	elseif id == "cart" and flatDistance(at, MARKET) < 75 then
		unlock(player, "aisle_five")
	elseif id == "saucer" and zone and zone.Id == "moon" then
		unlock(player, "going_home")
	elseif id == "duck" and zone and zone.Id == "swamp" and flatDistance(at, zone.Center + SwampSoupPlan.Pot) < SwampSoupPlan.PotRadius + 30 then
		unlock(player, "duck_soup")
	end
	local chassis = model.PrimaryPart
	if chassis then
		local forward = chassis.AssemblyLinearVelocity:Dot(chassis.CFrame.LookVector)
		if forward > 6 then
			st.Reverse = 0
		elseif forward < -4 then
			st.Reverse += -forward * dt
			if st.Reverse >= REVERSE_STUDS then
				unlock(player, "reverse")
			end
		end
	end
end

local function emoteRules(player: Player, char: Model, emote: any, at: Vector3, zone: any)
	if emote == "wave" and zone and zone.Id == "jungle" and flatDistance(at, zone.Center + DinoNestPlan.Nest) < 70 then
		unlock(player, "nice_doggy")
	elseif emote == "laugh" then
		for _, other in near(player, at, 15) do
			if other:GetAttribute("Knocked") then
				unlock(player, "not_cool")
			end
		end
	end
	if not isDance(emote) then
		return
	end
	if player:GetAttribute("InBossFight") then
		unlock(player, "dance_king")
	end
	if player:GetAttribute("HasCrown") then
		unlock(player, "show_off")
	end
	if zone and zone.Id == "lava" then
		local volcano = ReplicatedStorage:FindFirstChild("VolcanoState")
		if volcano and volcano:GetAttribute("Phase") == "Erupting" then
			unlock(player, "hot_moves")
		end
	end
	local same = 0
	for _, other in near(player, at, Emotes.SYNC_DISTANCE) do
		if other:GetAttribute("Emote") == emote then
			same += 1
		end
	end
	if same >= 2 then
		unlock(player, "flash_mob")
	end
end

-- rules that only read the save
local function saveRules(player: Player, data: any)
	if (tonumber(data.Cash) or math.huge) < 100 and (tonumber(data.TotalEarned) or 0) >= 1e6 then
		unlock(player, "broke")
	end
	local log = type(data.Fishing) == "table" and data.Fishing.Log
	local flipflop = type(log) == "table" and log.flipflop
	if type(flipflop) == "table" and (tonumber(flipflop.N) or 0) >= 2 then
		unlock(player, "left_feet")
	end
	local hats: { [string]: number } = {}
	local worn = type(data.Closet) == "table" and data.Closet.Worn
	for uid, outfit in if type(worn) == "table" then worn else {} do
		local hat = type(outfit) == "table" and outfit.Hat
		if hat and type(data.Influencers) == "table" and data.Influencers[uid] then
			hats[hat] = (hats[hat] or 0) + 1
			if hats[hat] == 5 then
				unlock(player, "uniform")
			end
		end
	end
end

local function stepPlayer(player: Player, now: number, dt: number)
	local save, data = saveOf(player)
	if not save or Trophies.Count(save) >= Trophies.Total then
		return
	end
	local st = stateOf(player)
	if now - st.SlowAt >= SLOW_EVERY then
		st.SlowAt = now
		saveRules(player, data)
	end
	local char, hum, root = g.parts(player)
	if not char or not hum or not root then
		st.GuestSince = nil
		return
	end
	local at = root.Position
	local zone = g.call("MapService", "GetZoneAt", at)

	-- own car: driving it, or where it was left
	local model = g.call("VehicleService", "GetVehicle", player)
	local seat = hum.SeatPart
	local driving = model ~= nil and seat ~= nil and seat:IsA("VehicleSeat") and seat:IsDescendantOf(model)
	if driving then
		carRules(player, st, model, root, zone, dt)
	else
		st.Reverse = 0
		local carAt = if model then model:GetPivot().Position else nil
		if carAt and (carAt - at).Magnitude > 80 and strangersPlot(player, carAt) then
			unlock(player, "valet")
		end
	end

	-- the emote is taken away right after the knock, so the last look counts
	local emote = char:GetAttribute("Emote")
	if char:GetAttribute("Knocked") then
		if now - st.EmoteAt < 0.7 then
			unlock(player, "tough_crowd")
		end
	elseif emote then
		st.EmoteAt = now
		emoteRules(player, char, emote, at, zone)
	end

	if player:GetAttribute("CarryingInfluencer") or not strangersPlot(player, at) then
		st.GuestSince = nil
	else
		st.GuestSince = st.GuestSince or now
		if now - st.GuestSince >= 60 then
			unlock(player, "house_guest")
		end
	end
end

local function step()
	local now = g.now()
	local dt = math.clamp(now - lastStep, 0, 1)
	lastStep = now
	for _, player in Players:GetPlayers() do
		local ok, err = pcall(stepPlayer, player, now, dt)
		if not ok then
			warn("[HiddenTrophyService] " .. tostring(err))
		end
	end
end
HiddenTrophyService._step = step -- for tests/hidden_trophies_test

----------------------------------------------------------------------
-- Reports
----------------------------------------------------------------------
function HiddenTrophyService.Note(...: any)
	local args = { ... }
	if args[1] == HiddenTrophyService then
		table.remove(args, 1)
	end
	local player: Player, kind: string, arg: any = args[1], args[2], args[3]
	local st, now = stateOf(player), g.now()
	if kind == "Horn" then
		if often(st.Horns, 15, 40, now) then
			unlock(player, "road_rage")
		end
	elseif kind == "Fall" then
		if often(st.Falls, 3, 120, now) then
			unlock(player, "frequent_faller")
		end
	elseif kind == "Couch" then
		unlock(player, "couch_potato")
	elseif kind == "Race" and arg == nil then
		unlock(player, "sunday_driver")
	end
end

local function onPet(player: Player, ownerId: any)
	local save = saveOf(player)
	local _, _, root = g.parts(player)
	local st, now = stateOf(player), g.now()
	if not save or not root or type(ownerId) ~= "number" or now - st.PetAt < PET_GAP then
		return
	end
	local owner: Player? = nil
	for _, p in Players:GetPlayers() do
		if p.UserId == ownerId then
			owner = p
		end
	end
	local plot = owner and g.call("PlotService", "GetPlot", owner)
	if not plot or flatDistance(plot:GetPivot().Position, root.Position) > CAT_REACH then
		return
	end
	st.PetAt = now
	save.Pets = (tonumber(save.Pets) or 0) + 1
	if save.Pets >= 25 then
		unlock(player, "cat_person")
	end
	if owner ~= player and not g.call("PlotService", "IsHome", player, plot:GetPivot().Position) then
		unlock(player, "wrong_house")
	end
	if player:GetAttribute("CarryingInfluencer") then
		unlock(player, "priorities")
	end
end

function HiddenTrophyService.DevNext(a: any, b: any): string
	local player: Player = if a == HiddenTrophyService then b else a
	local save = saveOf(player)
	if not save then
		return "Hidden trophies: not ready yet"
	end
	for _, def in Trophies.List do
		if not save.Found[def.Id] then
			unlock(player, def.Id)
			return "Hidden trophy: " .. def.Name
		end
	end
	table.clear(save.Found)
	g.call("DataService", "QueuePush", player)
	return "All hidden trophies found, starting over"
end

----------------------------------------------------------------------
function HiddenTrophyService:Init()
	Remotes.Event("PetCat").OnServerEvent:Connect(onPet)
	Remotes.Event("TrophyPoke").OnServerEvent:Connect(function(player: Player)
		unlock(player, "poke")
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		states[player] = nil
	end)
end

function HiddenTrophyService:Start()
	while true do
		step()
		task.wait(TICK)
	end
end

return HiddenTrophyService
