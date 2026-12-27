-- Client entry: builds the ScreenGui, inits UI modules, wires remotes and keybinds.
-- All game logic lives on the server; the client is UI + input only.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Signal = require(Shared:WaitForChild("Signal"))

local PlayerData = require(script.Parent:WaitForChild("PlayerData"))
local UI = script.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local Effects = require(UI:WaitForChild("Effects"))
local Notifications = require(UI:WaitForChild("Notifications"))
local HUD = require(UI:WaitForChild("HUD"))
local Menu = require(UI:WaitForChild("Menu"))
local HomeButton = require(UI:WaitForChild("HomeButton"))
local CrateShop = require(UI:WaitForChild("CrateShop"))
local CrateMarket = require(UI:WaitForChild("CrateMarket"))
local CrateOpening = require(UI:WaitForChild("CrateOpening"))
local Inventory = require(UI:WaitForChild("Inventory"))
local Closet = require(UI:WaitForChild("Closet"))
local Vacations = require(UI:WaitForChild("Vacations"))
local Garage = require(UI:WaitForChild("Garage"))
local Weapons = require(UI:WaitForChild("Weapons"))
local Store = require(UI:WaitForChild("Store"))
local Objective = require(UI:WaitForChild("Objective"))
local Rewards = require(UI:WaitForChild("Rewards"))
local Index = require(UI:WaitForChild("Index"))
local Achievements = require(UI:WaitForChild("Achievements"))
local HiddenTrophies = require(UI:WaitForChild("HiddenTrophies"))
local Stats = require(UI:WaitForChild("Stats"))
local Titles = require(UI:WaitForChild("Titles"))
local Missions = require(UI:WaitForChild("Missions"))
local BattlePass = require(UI:WaitForChild("BattlePass"))
local PassPromo = require(UI:WaitForChild("PassPromo"))
local OfferPromo = require(UI:WaitForChild("OfferPromo"))
local Trade = require(UI:WaitForChild("Trade"))
local TradeUp = require(UI:WaitForChild("TradeUp"))
local Fusion = require(UI:WaitForChild("Fusion"))
local GachaScene = require(UI:WaitForChild("GachaScene"))
local ShowroomTests = require(UI:WaitForChild("ShowroomTests"))
local Settings = require(UI:WaitForChild("Settings"))
local OfflineEarnings = require(UI:WaitForChild("OfflineEarnings"))
local ZoneLock = require(UI:WaitForChild("ZoneLock"))
local DevConsole = require(UI:WaitForChild("DevConsole"))
local Juice = require(UI:WaitForChild("Juice"))
local RebirthFx = require(UI:WaitForChild("RebirthFx"))
local RebirthPanel = require(UI:WaitForChild("RebirthPanel"))
local Invite = require(UI:WaitForChild("Invite"))
local Coop = require(UI:WaitForChild("Coop"))
local BlackMarket = require(UI:WaitForChild("BlackMarket"))
local SwellCrate = require(UI:WaitForChild("SwellCrate"))
local IceBlocks = require(UI:WaitForChild("IceBlocks"))
local VipFerry = require(UI:WaitForChild("VipFerry"))
local VipHotel = require(UI:WaitForChild("VipHotel"))
local CloudClimb = require(UI:WaitForChild("CloudClimb"))
local Sandstorm = require(UI:WaitForChild("Sandstorm"))
local Volcano = require(UI:WaitForChild("Volcano"))
local DinoNest = require(UI:WaitForChild("DinoNest"))
local ColorCrunch = require(UI:WaitForChild("ColorCrunch"))
local SwampSoup = require(UI:WaitForChild("SwampSoup"))
local BombRun = require(UI:WaitForChild("BombRun"))
local BooBash = require(UI:WaitForChild("BooBash"))
local StarHop = require(UI:WaitForChild("StarHop"))
local Boss = require(UI:WaitForChild("Boss"))
local Roast = require(UI:WaitForChild("Roast"))
local Race = require(UI:WaitForChild("Race"))
local GoldenPhones = require(UI:WaitForChild("GoldenPhones"))
local HiddenRooms = require(UI:WaitForChild("HiddenRooms"))
local FishingBook = require(UI:WaitForChild("FishingBook"))
local CloudFishing = require(UI:WaitForChild("CloudFishing"))
local Aquarium = require(UI:WaitForChild("Aquarium"))
local Fireworks = require(UI:WaitForChild("Fireworks"))
local NewYear = require(UI:WaitForChild("NewYear"))
local Chaos = require(UI:WaitForChild("Chaos"))
local Tower = require(UI:WaitForChild("Tower"))
local ServerMoments = require(UI:WaitForChild("ServerMoments"))
local SponsorPhone = require(UI:WaitForChild("SponsorPhone"))
local Drama = require(UI:WaitForChild("Drama"))
local Feed = require(UI:WaitForChild("Feed"))
local WorldNumber = require(UI:WaitForChild("WorldNumber"))
local LiveEvent = require(UI:WaitForChild("LiveEvent"))
local Community = require(UI:WaitForChild("Community"))
local EmoteWheel = require(UI:WaitForChild("EmoteWheel"))
local Mounts = require(UI:WaitForChild("Mounts"))
local Disguise = require(UI:WaitForChild("Disguise"))
local Pranks = require(UI:WaitForChild("Pranks"))
local FoodMenu = require(UI:WaitForChild("FoodMenu"))
local NitroStation = require(UI:WaitForChild("NitroStation"))
local Police = require(UI:WaitForChild("Police"))
local RadioDisplay = require(UI:WaitForChild("Radio"))
local PhotoMode = require(UI:WaitForChild("PhotoMode"))
local Keys = require(UI:WaitForChild("Keys"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

----------------------------------------------------------------------
-- ScreenGui
----------------------------------------------------------------------
local old = playerGui:FindFirstChild("InfluencerCratesUI")
if old then
	old:Destroy()
end
local gui = Instance.new("ScreenGui")
gui.Name = "InfluencerCratesUI"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.DisplayOrder = 5
gui.Parent = playerGui

----------------------------------------------------------------------
-- Shared client context passed to every UI module
----------------------------------------------------------------------
local ctx: any = {
	Config = Config,
	Theme = Theme,
	Effects = Effects,
	Gui = gui,
	Snapshot = nil,
	SnapshotChanged = Signal.new(),
	Panels = {},
	LastVehicle = nil,
}

function ctx.Fire(name: string, ...: any)
	local args = table.pack(...)
	task.spawn(function()
		local ok, err = pcall(function()
			Remotes.Event(name):FireServer(table.unpack(args, 1, args.n))
		end)
		if not ok then
			warn("[Client] FireServer failed", name, err)
		end
	end)
end

function ctx.RegisterPanel(name: string, panel: any)
	ctx.Panels[name] = panel
end

function ctx.CloseAll(except: string?)
	for name, p in ctx.Panels do
		if name ~= except and p.IsOpen then
			p:Close()
		end
	end
end

function ctx.OpenPanel(name: string)
	local p = ctx.Panels[name]
	if not p then
		return
	end
	if ctx.IsOpeningCrate and ctx.IsOpeningCrate() then
		return
	end
	ctx.CloseAll(name)
	p:Open()
end

function ctx.TogglePanel(name: string)
	local p = ctx.Panels[name]
	if not p then
		return
	end
	if p.IsOpen then
		p:Close()
	else
		ctx.OpenPanel(name)
	end
end

function ctx.HasBuildingKind(kind: string): boolean
	local s = ctx.Snapshot
	if not s or type(s.Buildings) ~= "table" then
		return false
	end
	for id, owned in s.Buildings do
		local b = Config.Buildings[id]
		if owned and b and b.Kind == kind then
			return true
		end
	end
	return false
end

-- The tutorial is on screen. X = the player doesn't want to be led.
function ctx.IsLearning(): boolean
	local s = ctx.Snapshot
	return s ~= nil and type(s.Tutorial) == "table" and s.Tutorial.Id ~= nil and s.ObjectiveHidden ~= true
end

-- In the tutorial and one minute after it: news from the map, cards and beams of other systems wait.
local SETTLE = 60
local learnedAt = -math.huge
function ctx.IsNewcomer(): boolean
	return ctx.IsLearning() or os.clock() - learnedAt < SETTLE
end

-- fallbacks (overwritten by modules during Init)
ctx.Toast = function(text: string)
	print("[Toast]", text)
end
ctx.Announce = ctx.Toast
ctx.Confirm = function(_t, _x, _y, _c, onYes)
	onYes()
end
ctx.SpawnLastVehicle = function() end

----------------------------------------------------------------------
-- Init modules (each isolated so one failure doesn't kill the UI)
----------------------------------------------------------------------
local modules = {
	{ "Effects", Effects },
	{ "Notifications", Notifications },
	{ "HUD", HUD },
	{ "Menu", Menu }, -- right after HUD: the others put badges on its tiles (ctx.MenuButtons)
	{ "HomeButton", HomeButton },
	{ "CrateShop", CrateShop },
	{ "CrateMarket", CrateMarket },
	{ "CrateOpening", CrateOpening },
	{ "Inventory", Inventory },
	{ "Closet", Closet },
	{ "Vacations", Vacations },
	{ "Garage", Garage },
	{ "Weapons", Weapons },
	{ "Store", Store },
	{ "Objective", Objective },
	{ "Rewards", Rewards },
	{ "Index", Index },
	{ "HiddenTrophies", HiddenTrophies }, -- before Achievements: its list is a tab there
	{ "Achievements", Achievements },
	{ "Stats", Stats },
	{ "Titles", Titles },
	{ "Missions", Missions },
	{ "BattlePass", BattlePass },
	{ "PassPromo", PassPromo },
	{ "OfferPromo", OfferPromo },
	{ "Trade", Trade },
	{ "TradeUp", TradeUp },
	{ "GachaScene", GachaScene }, -- after TradeUp: wraps ctx.IsOpeningCrate
	{ "Fusion", Fusion }, -- after GachaScene: wraps ctx.IsOpeningCrate too
	{ "ShowroomTests", ShowroomTests },
	{ "Settings", Settings },
	{ "OfflineEarnings", OfflineEarnings },
	{ "ZoneLock", ZoneLock },
	{ "DevConsole", DevConsole },
	{ "Juice", Juice },
	{ "RebirthFx", RebirthFx },
	{ "RebirthPanel", RebirthPanel },
	{ "Invite", Invite },
	{ "Coop", Coop },
	{ "BlackMarket", BlackMarket },
	{ "SwellCrate", SwellCrate },
	{ "IceBlocks", IceBlocks },
	{ "VipFerry", VipFerry },
	{ "VipHotel", VipHotel },
	{ "CloudClimb", CloudClimb },
	{ "Sandstorm", Sandstorm },
	{ "Volcano", Volcano },
	{ "DinoNest", DinoNest },
	{ "ColorCrunch", ColorCrunch },
	{ "SwampSoup", SwampSoup },
	{ "BombRun", BombRun },
	{ "BooBash", BooBash },
	{ "StarHop", StarHop },
	{ "Boss", Boss },
	{ "Roast", Roast },
	{ "Race", Race },
	{ "GoldenPhones", GoldenPhones },
	{ "HiddenRooms", HiddenRooms },
	{ "FishingBook", FishingBook },
	{ "CloudFishing", CloudFishing },
	{ "Aquarium", Aquarium },
	{ "Fireworks", Fireworks },
	{ "NewYear", NewYear },
	{ "Chaos", Chaos },
	{ "Tower", Tower },
	{ "ServerMoments", ServerMoments },
	{ "SponsorPhone", SponsorPhone }, -- after OfferPromo: uses ctx.IsCalm
	{ "Drama", Drama }, -- after OfferPromo: uses ctx.IsCalm
	{ "Feed", Feed },
	{ "WorldNumber", WorldNumber },
	{ "LiveEvent", LiveEvent },
	{ "Community", Community },
	{ "EmoteWheel", EmoteWheel },
	{ "Disguise", Disguise },
	{ "Pranks", Pranks },
	{ "Mounts", Mounts },
	{ "FoodMenu", FoodMenu },
	{ "NitroStation", NitroStation },
	{ "Police", Police },
	{ "Radio", RadioDisplay },
	{ "PhotoMode", PhotoMode },
}
for _, m in modules do
	local ok, err = pcall(m[2].Init, ctx)
	if not ok then
		warn("[Client] UI module failed to init:", m[1], err)
	end
end

----------------------------------------------------------------------
-- Snapshot handling
----------------------------------------------------------------------
-- changed = names of the fields that are new, nil = anything (PlayerData)
local function applySnapshot(s: any, changed: { [string]: boolean }?)
	if type(s) ~= "table" then
		return
	end
	local wasLearning = ctx.IsLearning()
	ctx.Snapshot = s
	if wasLearning and not ctx.IsLearning() and s.ObjectiveHidden ~= true then
		learnedAt = os.clock()
	end
	ctx.SnapshotChanged:Fire(s, changed)
	gui:SetAttribute("Ready", true) -- the loading screen (src/first) waits for this
end

----------------------------------------------------------------------
-- Remotes (server -> client)
----------------------------------------------------------------------
local function onEvent(name: string, fn: (...any) -> ())
	task.spawn(function()
		local ev = Remotes.Event(name)
		ev.OnClientEvent:Connect(function(...)
			local ok, err = pcall(fn, ...)
			if not ok then
				warn("[Client] handler error", name, err)
			end
		end)
	end)
end

PlayerData.Changed:Connect(applySnapshot)
if PlayerData.Current then
	applySnapshot(PlayerData.Current)
end

onEvent("Notify", function(text: string, color: Color3?, duration: number?, worldNews: boolean?)
	if worldNews and ctx.IsNewcomer() then
		return
	end
	Notifications.Notify(tostring(text), if typeof(color) == "Color3" then color else nil, if type(duration) == "number" then duration else nil, worldNews == true)
end)

onEvent("Announce", function(text: string, color: Color3?)
	-- a newcomer only gets the banners about themselves
	if ctx.IsNewcomer() and not string.find(tostring(text), player.Name, 1, true) and not string.find(tostring(text), player.DisplayName, 1, true) then
		return
	end
	ctx.Announce(tostring(text), if typeof(color) == "Color3" then color else nil)
end)

onEvent("CrateOpened", function(crateId: string, result: any, reelIds: { string }?, padPos: Vector3?)
	CrateOpening.Play(
		crateId,
		if type(result) == "table" then result else {},
		if type(reelIds) == "table" then reelIds else nil,
		if typeof(padPos) == "Vector3" then padPos else nil
	)
end)

onEvent("StealAlert", function(thiefName: string, influencerName: string, thiefUserId: number?)
	Notifications.StealAlert(tostring(thiefName), tostring(influencerName), if type(thiefUserId) == "number" then thiefUserId else nil)
end)

onEvent("OfflineEarnings", function(amount: number, seconds: number, cap: number)
	if type(amount) == "number" and amount > 0 then
		OfflineEarnings.Show(amount, tonumber(seconds) or 0, tonumber(cap) or 0)
	end
end)

onEvent("Knocked", function(seconds: number?)
	Effects.Knocked(if type(seconds) == "number" then seconds else Config.Game.KnockdownSeconds)
end)

----------------------------------------------------------------------
-- Keybinds
----------------------------------------------------------------------
-- the list of keys lives in UI/Keys; M, T, P, Q and the car keys are bound by their own features
for _, name in { "Crates", "Inventory", "Garage", "Feed" } do
	Keys.OnPress(name, function()
		ctx.TogglePanel(name)
	end)
end
Keys.OnPress("Lock", HUD.ToggleLock)
Keys.OnPress("Home", HomeButton.Press)
Keys.OnPress("Car", function()
	ctx.SpawnLastVehicle()
end)
Keys.OnPress("DevConsole", function()
	if ctx.Panels.DevConsole then
		ctx.TogglePanel("DevConsole")
	end
end)
