--!nonstrict
-- TEMPORARY DEV CONSOLE SERVICE (Studio & game.CreatorId only — remove before final public launch)
-- Handles DevCommand remote events from the Studio/Creator dev console UI.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local DevService = {}

local DEV_COLOR = Color3.fromRGB(120, 220, 255)

----------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------
local function isAuthorized(player: Player): boolean
	if typeof(player) ~= "Instance" or not player:IsA("Player") or player.Parent ~= Players then
		return false
	end
	return RunService:IsStudio() or (game.CreatorId > 0 and player.UserId == game.CreatorId)
end

local function isFiniteNumber(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

local function callService(svcName: string, fnName: string, ...: any): (boolean, any)
	local svc = Registry[svcName]
	if type(svc) ~= "table" or type(svc[fnName]) ~= "function" then
		return false, nil
	end
	local ok, res = pcall(svc[fnName], ...)
	if not ok then
		warn(string.format("[DevService] %s.%s failed: %s", svcName, fnName, tostring(res)))
	end
	return ok, res
end

local function notify(player: Player, text: string, color: Color3?)
	if player.Parent ~= Players then
		return
	end
	pcall(function()
		Remotes.Event("Notify"):FireClient(player, text, color or DEV_COLOR)
	end)
end

----------------------------------------------------------------------
-- Command Handlers
----------------------------------------------------------------------
local function handleSetLevel(player: Player, data: any, arg1: any)
	local raw = tonumber(arg1)
	if not isFiniteNumber(raw) then
		raw = 1
	end
	local maxLv = (Config.Levels and Config.Levels.MaxLevel) or 100
	local lv = math.clamp(math.floor(raw :: number), 1, maxLv)

	data.Level = lv
	data.XP = 0

	callService("LevelService", "Refresh", player)
	callService("DataService", "Push", player)
	notify(player, "🛠️ [DEV] Level set to " .. lv)
end

local function handleAddCash(player: Player, _data: any, arg1: any)
	local amt = tonumber(arg1)
	if not isFiniteNumber(amt) or (amt :: number) <= 0 or (amt :: number) > 1e15 then
		return
	end
	callService("DataService", "AddCash", player, amt)
	callService("DataService", "Push", player)
	notify(player, "🛠️ [DEV] Added $" .. Config.FormatNumber(amt :: number))
end

local function handleFinishTimers(player: Player, data: any)
	if type(data.BaseCrates) == "table" then
		local finishAt = os.time() - 1
		for _, entry in data.BaseCrates do
			if type(entry) == "table" then
				entry.UnlockAt = finishAt
			end
		end
	end
	callService("CrateService", "RefreshBasePads", player)
	callService("DataService", "Push", player)
	notify(player, "🛠️ [DEV] All base crate timers finished!")
end

local function handleUnlockVehicles(player: Player, data: any)
	if type(data.Vehicles) ~= "table" then
		data.Vehicles = {}
	end
	for _, v in Config.VehicleList do
		data.Vehicles[v.Id] = true
	end
	callService("DataService", "Push", player)
	notify(player, "🛠️ [DEV] All vehicles unlocked!")
end

local function handleUnlockWeapons(player: Player, data: any)
	if type(data.Weapons) ~= "table" then
		data.Weapons = {}
	end
	for _, w in Config.WeaponList do
		data.Weapons[w.Id] = true
	end
	callService("CombatService", "GiveWeapons", player)
	callService("DataService", "Push", player)
	notify(player, "🛠️ [DEV] All weapons unlocked (respawn to equip)")
end

local function handleAddRebirth(player: Player, data: any)
	data.Rebirths = (tonumber(data.Rebirths) or 0) + 1
	callService("LevelService", "Refresh", player)
	callService("DataService", "Push", player)
	notify(player, "🛠️ [DEV] Rebirths set to " .. tostring(data.Rebirths))
end

-- the whole show with the real reset (base, cash, Fame), just without paying
local function handleRebirth(player: Player)
	callService("RebirthService", "Begin", player, true)
end

local function handleGiveCrate(player: Player, _data: any, arg1: any)
	local crateId = if type(arg1) == "string" and Config.Crates[arg1] then arg1 else "diamond"
	callService("CrateService", "OpenCrate", player, crateId, true)
	local crateDef = Config.Crates[crateId]
	notify(player, "🛠️ [DEV] Opened " .. (crateDef and crateDef.Name or crateId))
end

local function handleTeleportZone(player: Player, _data: any, arg1: any)
	local zoneId = tostring(arg1)
	local okZones, zones = callService("MapService", "GetZones")
	if not okZones or type(zones) ~= "table" then
		return
	end
	local targetZone: any = nil
	for _, z in zones do
		if type(z) == "table" and z.Id == zoneId then
			targetZone = z
			break
		end
	end
	if not targetZone or typeof(targetZone.Center) ~= "Vector3" then
		return
	end

	local char = player.Character
	if not char then
		return
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if hum then
		local seat = hum.SeatPart
		if seat then
			local weld = seat:FindFirstChild("SeatWeld")
			if weld then
				weld:Destroy()
			end
			hum.Sit = false
		elseif hum.Sit then
			hum.Sit = false
		end
	end

	if zoneId == "vip" then
		callService("VipFerryService", "DevVisit", player) -- free ticket
		return
	end
	-- the middle of a side island belongs to its mini-game: stand in front of it
	char:PivotTo(CFrame.new(targetZone.Center + Vector3.new(0, 6, if zoneId == "candy" then 80 elseif zoneId == "swamp" then -30 elseif zoneId == "underburn" then -45 elseif zoneId == "boo" or zoneId == "moon" then -40 else 0)))
	local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		root.AssemblyLinearVelocity = Vector3.zero
	end
	notify(player, "🛠️ [DEV] Teleported to " .. tostring(targetZone.Name))
end

local function handleMaxBase(player: Player)
	local ok, done = callService("PlotService", "DevMaxBase", player)
	if ok and done then
		notify(player, "🛠️ [DEV] Base fully upgraded (all upgrades + expansions)!")
	else
		notify(player, "🛠️ [DEV] Max base failed (no plot?)", Color3.fromRGB(255, 90, 90))
	end
end

local function handleBlackMarket(player: Player)
	local ok = callService("BlackMarketService", "ForceVisit")
	notify(player, if ok then "🛠️ [DEV] Mysterious Dealer spawned!" else "🛠️ [DEV] Black Market failed", if ok then nil else Color3.fromRGB(255, 90, 90))
end

-- next to the player, growing 10x faster, so the whole thing can be tested in under a minute
local function handleSwellCrate(player: Player)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local pos = if root and root:IsA("BasePart") then (root.CFrame * CFrame.new(0, 0, -25)).Position else nil
	local ok, done = callService("SwellCrateService", "ForceSpawn", pos, 10)
	local good = ok and done
	notify(player, if good then "🛠️ [DEV] Swelling Crate spawned (grows 10x faster)!" else "🛠️ [DEV] Swelling Crate failed", if good then nil else Color3.fromRGB(255, 90, 90))
end

-- fresh ice on Frost Peaks; standing there, the giant block lands close to the player
local function handleIceBlocks(player: Player)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local pos = if root and root:IsA("BasePart") then root.Position else nil
	local ok, count = callService("IceBlockService", "ForceSpawn", pos)
	local good = ok and count > 0
	notify(player, if good then ("🛠️ [DEV] %d fresh ice blocks on Frost Peaks!"):format(count) else "🛠️ [DEV] Ice blocks failed", if good then nil else Color3.fromRGB(255, 90, 90))
end

-- arg1 = "Supply Drop" | "Viral Hour" | "Crate Rain" | "Lucky Hour"
local function handleServerEvent(player: Player, _data: any, arg1: any)
	local ok, started = callService("EventService", "ForceEvent", arg1)
	local good = ok and started
	notify(player, if good then "🛠️ [DEV] " .. arg1 .. " started!" else "🛠️ [DEV] Unknown event", if good then nil else Color3.fromRGB(255, 90, 90))
end

-- arg1 = "Secret" (server stop with a random Secret) or "Bar" (server luck bar to 95%)
local function handleServerMoment(player: Player, _data: any, arg1: any)
	if arg1 == "Bar" then
		callService("CrateEventService", "DevSetBar", 0.95)
		notify(player, "🛠️ [DEV] Server luck bar at 95%")
		return
	end
	local secrets = {}
	for _, inf in Config.InfluencerList do
		if inf.Rarity == "Secret" then
			table.insert(secrets, inf)
		end
	end
	local inf = secrets[math.random(1, #secrets)]
	callService("CrateEventService", "SecretPulled", player, inf.Id, "Normal", inf.Crate)
end

local function upgradeInfoText(): string
	local ok, pct, pityOn, overridden = pcall(function()
		local cs = Registry.CrateService
		return cs.DevGetUpgradeInfo()
	end)
	if not ok then
		return "?"
	end
	return string.format("%.1f%% per hit%s, pity %s", tonumber(pct) or 0, if overridden then " (dev)" else " (config)", if pityOn then "ON" else "OFF")
end

-- arg1 = percent 0..100, or "reset" / nil to go back to Config.CrateUpgrade.ChancePerHit
local function handleCrateUpgradeChance(player: Player, _data: any, arg1: any)
	local n = tonumber(arg1)
	if n and isFiniteNumber(n) then
		callService("CrateService", "DevSetUpgradeChance", math.clamp(n, 0, 100))
	else
		callService("CrateService", "DevSetUpgradeChance", nil)
	end
	notify(player, "🛠️ [DEV] Crate hammer upgrade: " .. upgradeInfoText())
end

local function handleCrateUpgradePity(player: Player, _data: any, arg1: any)
	callService("CrateService", "DevSetUpgradePity", arg1 == true)
	notify(player, "🛠️ [DEV] Crate hammer upgrade: " .. upgradeInfoText())
end

local COMMANDS: { [string]: (Player, any, any, any) -> () } = {
	CrateUpgradeChance = handleCrateUpgradeChance,
	CrateUpgradePity = handleCrateUpgradePity,
	SetLevel = handleSetLevel,
	AddCash = handleAddCash,
	FinishTimers = handleFinishTimers,
	UnlockVehicles = handleUnlockVehicles,
	UnlockWeapons = handleUnlockWeapons,
	AddRebirth = handleAddRebirth,
	Rebirth = handleRebirth,
	GiveCrate = handleGiveCrate,
	TeleportZone = handleTeleportZone,
	MaxBase = handleMaxBase,
	BlackMarket = handleBlackMarket,
	CrownClash = function(player: Player)
		callService("CrownService", "ForceStart", true)
		notify(player, "🛠️ [DEV] Crown Clash is on!")
	end,
	SwellCrate = handleSwellCrate,
	IceBlocks = handleIceBlocks,
	News = function(player: Player)
		callService("NewsService", "Force")
		notify(player, "🛠️ [DEV] New headline on the hub screens!")
	end,
	Feed = function(player: Player)
		callService("FeedService", "Force", player)
		notify(player, "🛠️ [DEV] New posts on the phone!")
	end,
	ServerEvent = handleServerEvent,
	CloudClimb = function(player: Player)
		callService("CloudClimbService", "DevVisit", player)
		notify(player, "🛠️ [DEV] Cloud Climb: chest ready (needs level 50 or a rebirth)")
	end,
	Sandstorm = function(player: Player)
		local ok, done = callService("SandstormService", "ForceStart", 0)
		notify(player, if ok and done then "🛠️ [DEV] The sandstorm is here!" else "🛠️ [DEV] Sandstorm failed", if ok and done then nil else Color3.fromRGB(255, 90, 90))
	end,
	Volcano = function(player: Player)
		local ok, started = callService("VolcanoService", "ForceStart", 0, true)
		notify(player, if ok and started then "🛠️ [DEV] The volcano erupts!" else "🛠️ [DEV] Volcano failed")
	end,
	DinoNest = function(player: Player)
		local ok, done = callService("DinoNestService", "ForceReset")
		notify(player, if ok and done then "🛠️ [DEV] T-Rex nest: all eggs are back" else "🛠️ [DEV] T-Rex nest failed")
		if ok and done then
			handleTeleportZone(player, nil, "jungle")
		end
	end,
	ColorCrunch = function(player: Player)
		handleTeleportZone(player, nil, "candy") -- out of the car first
		local ok, started = callService("ColorCrunchService", "ForceStart", 2, player)
		notify(player, if ok and started then "🛠️ [DEV] Color Crunch starts!" else "🛠️ [DEV] Color Crunch failed")
	end,
	SwampSoup = function(player: Player)
		local ok, done = callService("SwampSoupService", "ForceReset")
		notify(player, if ok and done then "🛠️ [DEV] Mudrick wants a new soup!" else "🛠️ [DEV] Swamp soup failed")
		if ok and done then
			handleTeleportZone(player, nil, "swamp")
		end
	end,
	VipHotel = function(player: Player)
		handleTeleportZone(player, nil, "vip") -- out of the car first
		local ok, done = callService("VipHotelService", "ForceStart", player)
		notify(player, if ok and done then "🛠️ [DEV] Free ride in the golden elevator!" else "🛠️ [DEV] Hotel elevator failed (hands full or knocked?)", if ok and done then nil else Color3.fromRGB(255, 90, 90))
	end,
	BombRun = function(player: Player)
		local ok, done = callService("BombRunService", "ForceReset")
		notify(player, if ok and done then "🛠️ [DEV] The vault is sealed, take a bomb!" else "🛠️ [DEV] Bomb run failed")
		if ok and done then
			handleTeleportZone(player, nil, "underburn")
		end
	end,
	GoldenPhone = function(player: Player)
		local ok, text = callService("GoldenPhoneService", "DevNext", player)
		notify(player, "🛠️ [DEV] " .. (if ok then tostring(text) else "Golden phones failed"))
	end,
	HiddenRoom = function(player: Player)
		local ok, text = callService("HiddenRoomService", "DevNext", player)
		notify(player, "🛠️ [DEV] " .. (if ok then tostring(text) else "Hidden rooms failed"))
	end,
	HiddenTrophy = function(player: Player)
		local ok, text = callService("HiddenTrophyService", "DevNext", player)
		notify(player, "🛠️ [DEV] " .. (if ok then tostring(text) else "Hidden trophies failed"))
	end,
	Titles = function(player: Player)
		local ok, text = callService("TitleService", "DevAll", player)
		notify(player, "🛠️ [DEV] " .. (if ok then tostring(text) else "Titles failed"))
	end,
	CloudFishing = function(player: Player)
		local ok, done = callService("CloudFishingService", "ForceBite", player)
		notify(player, if ok and done then "🛠️ [DEV] A legendary is on the hook, tap!" else "🛠️ [DEV] Fishing failed (hands full or knocked?)")
	end,
	Aquarium = function(player: Player)
		local ok, done = callService("AquariumService", "DevShow", player)
		notify(player, if ok and done then "🛠️ [DEV] Your aquarium is full of giants, look right of your gate" else "🛠️ [DEV] Aquarium failed")
	end,
	Flex = function(player: Player)
		local ok, done = callService("FlexService", "DevGive", player)
		notify(player, if ok and done then "🛠️ [DEV] Flex Lawn: everything is yours, look in front of your base" else "🛠️ [DEV] Flex Lawn failed")
	end,
	NewYear = function(player: Player)
		local ok, done = callService("NewYearService", "ForceStart")
		notify(player, if ok and done then "🛠️ [DEV] Happy New Year! Look up over the hub" else "🛠️ [DEV] New Year show failed")
	end,
	RedButton = function(player: Player)
		local ok, gag = callService("RedButtonService", "Force", player)
		notify(player, "🛠️ [DEV] " .. (if ok and gag then "DO NOT PRESS: " .. tostring(gag) .. " (press again for the next gag)" else "Red button failed"))
	end,
	Shame = function(player: Player)
		local ok, gag = callService("ShameService", "Force", player)
		notify(player, "🛠️ [DEV] " .. (if ok and gag then "Wall of Shame: it's all you. Gag: " .. tostring(gag) else "Wall of Shame failed"))
	end,
	Chaos = function(player: Player, _data: any, arg1: any)
		local ok, done = callService("ChaosService", "ForceStart", arg1)
		if not (ok and done) then
			notify(player, "🛠️ [DEV] Chaos failed", Color3.fromRGB(255, 90, 90))
		elseif arg1 == "clones" and #Players:GetPlayers() < 2 then
			notify(player, "🛠️ [DEV] Clone Day needs 2 players to see anything")
		end
	end,
	WildPotato = function(player: Player)
		local ok, zone = callService("MountService", "ForceWild", player)
		notify(player, if ok and zone then "🛠️ [DEV] Wild potato on " .. tostring(zone) else "🛠️ [DEV] No place for a potato")
	end,
	Vacation = function(player: Player)
		local ok, n = callService("VacationService", "ReturnAll", player)
		notify(player, if ok and (tonumber(n) or 0) > 0 then "🛠️ [DEV] Back from vacation: " .. tostring(n) else "🛠️ [DEV] Nobody is on vacation, send somebody first (Menu, Travel)")
	end,
	HatBox = function(player: Player)
		local ok, zone = callService("ClosetService", "ForceBox", player)
		notify(player, if ok and zone then "🛠️ [DEV] Lost Hat Box on " .. tostring(zone) else "🛠️ [DEV] No place for a hat box")
	end,
	BooBash = function(player: Player)
		handleTeleportZone(player, nil, "boo")
		local ok, done = callService("BooBashService", "ForceStart", player)
		notify(player, if ok and done then "🛠️ [DEV] Ghost Bash starts!" else "🛠️ [DEV] Ghost Bash failed (level too low?)")
	end,
	StarHop = function(player: Player)
		handleTeleportZone(player, nil, "moon")
		local ok, done = callService("StarHopService", "ForceStart", player)
		notify(player, if ok and done then "🛠️ [DEV] Star Hop starts!" else "🛠️ [DEV] Star Hop failed (level too low?)")
	end,
	Boss = function(player: Player)
		handleTeleportZone(player, nil, "hub") -- out of the car first
		local ok, done = callService("BossService", "ForceStart", player)
		notify(player, if ok and done then "🛠️ [DEV] KING CRABARAZZI is here!" else "🛠️ [DEV] Boss failed", if ok and done then nil else Color3.fromRGB(255, 90, 90))
	end,
	Concert = function(player: Player)
		handleTeleportZone(player, nil, "hub") -- out of the car first
		local ok, done = callService("ConcertService", "ForceStart", player)
		notify(player, if ok and done then "🛠️ [DEV] Your band is on stage!" else "🛠️ [DEV] No concert (you need 2 influencers)", if ok and done then nil else Color3.fromRGB(255, 90, 90))
	end,
	Roast = function(player: Player)
		handleTeleportZone(player, nil, "hub") -- out of the car first
		local ok, done = callService("RoastService", "ForceStart", player)
		notify(player, if ok and done then "🛠️ [DEV] Roast battle against the kitchen!" else "🛠️ [DEV] No battle (you need an influencer in the base and free hands)", if ok and done then nil else Color3.fromRGB(255, 90, 90))
	end,
	Race = function(player: Player)
		local svc = Registry.RaceService
		local started, why = svc.ForceStart(player)
		notify(player, if started then "🛠️ [DEV] Race: GO!" else "🛠️ [DEV] No race: " .. tostring(why), if started then nil else Color3.fromRGB(255, 90, 90))
	end,
	Police = function(player: Player)
		local ok, why = Registry.PoliceService.ForceStart(player)
		notify(player, if ok then "🛠️ [DEV] Wee-woo! Drive!" else "🛠️ [DEV] No chase: " .. tostring(why), if ok then nil else Color3.fromRGB(255, 90, 90))
	end,
	ServerMoment = handleServerMoment,
	SponsorCall = function(player: Player)
		local ok, done = callService("SponsorService", "ForceCall", player)
		if not (ok and done) then
			notify(player, "🛠️ [DEV] No call: finish the tutorial and place an influencer first", Color3.fromRGB(255, 90, 90))
		end
	end,
	Drama = function(player: Player)
		local char = player.Character
		local okHome, home = callService("PlotService", "IsInPlot", player, if char then char:GetPivot().Position else Vector3.zero)
		local okSpawn, spawn = callService("PlotService", "GetSpawnCFrame", player)
		if char and okSpawn and spawn and not (okHome and home) then
			handleTeleportZone(player, nil, "hub") -- out of the car first
			char:PivotTo(spawn)
		end
		local ok, done = callService("DramaService", "ForceStart", player)
		if not (ok and done) then
			notify(player, "🛠️ [DEV] No drama: you need two different influencers in your base", Color3.fromRGB(255, 90, 90))
		end
	end,
	-- arg1 = id from Config.LiveEvents.List, "" = stop. Goes to ALL servers (in Studio only to this one)
	LiveEvent = function(player: Player, _data: any, arg1: any)
		local ok, done = callService("LiveEventService", "StartGlobal", arg1)
		local good = ok and done
		notify(player, if not good then "🛠️ [DEV] Live event was not saved: servers opened later won't have it" elseif arg1 == "" then "🛠️ [DEV] Live event stopped" else "🛠️ [DEV] Live event started!", if good then nil else Color3.fromRGB(255, 90, 90))
	end,
	-- arg1 = CLOUT to add, or "Premium" / "Reset"
	BattlePass = function(player: Player, data: any, arg1: any)
		if arg1 == "Premium" then
			callService("BattlePassService", "GrantPremium", player)
		elseif arg1 == "Reset" then
			data.BattlePass = nil
			callService("DataService", "Push", player)
			notify(player, "🛠️ [DEV] Battle Pass reset")
		elseif isFiniteNumber(arg1) and arg1 > 0 and arg1 <= 1e6 then
			callService("BattlePassService", "AddPoints", player, arg1, "Dev")
		end
	end,
}

local function onDevCommand(player: Player, cmd: any, arg1: any, arg2: any)
	if not isAuthorized(player) then
		return
	end
	if type(cmd) ~= "string" then
		return
	end
	local handler = COMMANDS[cmd]
	if not handler then
		return
	end

	local okData, data = callService("DataService", "Get", player)
	if not okData or type(data) ~= "table" then
		return
	end

	local ok, err = pcall(handler, player, data, arg1, arg2)
	if not ok then
		warn(string.format("[DevService] Command %s failed for %s: %s", cmd, player.Name, tostring(err)))
	end
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------
function DevService:Init()
	Remotes.Event("DevCommand").OnServerEvent:Connect(onDevCommand)
end

function DevService:Start()
	-- No background loops needed for temporary dev console.
end

return DevService
