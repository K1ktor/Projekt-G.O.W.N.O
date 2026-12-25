-- VipFerryService: the flying yacht S.S. Clout, trips to the VIP island (zone "vip", Billionaire Bay) and tickets.
--   * The yacht runs on a timetable for the whole server (Config.VipFerry.Times): hub pier -> island -> back.
--     Hold E on the hub pier while it is docked = pay the fare in cash and get on board. The way back is free.
--   * A ticket includes one ride in the golden elevator of the Meow Palace (VipHotelService): that is where the
--     loot is. Another ride can be bought at the front desk for the same fare. An unused ride is kept while the
--     player stays on the server: they fly again for free.
--   * What is in the crates is rolled from the player's VIP class (Fame level / rebirths), so the loot always
--     fits the fare they paid. Crates go straight to the base (ViralRunService.SendHome).
--   * Everybody standing on the island pier when the yacht leaves is taken along. The BASE button works too.
--   * Falling off the island puts you back on its pier.
--   * Nobody simulates the yacht. Riders are anchored; the server moves them along the shared path
--     (Shared/VipFerryPlan) a few times a second, every client draws yacht and riders each frame.
--
-- Contract with UI/VipFerry:
--   ReplicatedStorage.VipFerryState (Configuration): StartAt (server time of cycle 0), HubDock, IslandDock
--     (CFrames of the moored yacht), child Model VipYacht (template).
--   Player attributes: VipFare, VipClass (price and class shown on the pier and at the front desk), VipRide (true =
--     has an unused elevator ride), VipTrip ("Out" | "Island" | "Back"), FerrySpot (place on the deck while
--     riding), OnFerry (also on the character).
--   Prompts "FerryBoardPrompt" (attribute Pier = "Hub" | "Island"), "HotelRidePrompt" (front desk).
--
-- Public API ("." and ":" both work): HomeRefusal(player) -> string?, DevVisit(player);
--   for VipHotelService: OnTrip(player), HasRide(player) -> boolean, UseRide(player) -> tier?, RollCrate(tier) -> crateId,
--   SendCrates(player, data, crateIds)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Plan = require(ReplicatedStorage.Shared.VipFerryPlan)
local Sounds = require(ReplicatedStorage.Shared.Sounds)

local VipFerryService = {}

local V = Config.VipFerry
local TICK = 0.2
local PROMPT_REACH = 24
local FALL_DEPTH = 25 -- studs below the island top = fell off

local GOLD = Color3.fromRGB(255, 205, 70)
local RED = Color3.fromRGB(255, 80, 90)
local TEAL = Color3.fromRGB(64, 224, 208)

type Trip = {
	State: string, -- "Out" | "Island" | "Back"
	Char: Model,
	Spot: number?,
}

local trips: { [Player]: Trip } = {}
local rides: { [Player]: any } = {} -- VIP class of an unused elevator ride ...
local refund: { [Player]: number } = setmetatable({}, { __mode = "k" }) :: any -- ... and what it cost: given back to who leaves the game
local busyUntil: { [Player]: number } = {}
local tipShown: { [Player]: boolean } = {}
local lastPhase: string? = nil
local info: any -- MapService.GetVipInfo()
local zone: any
local hubDock, islandDock = CFrame.new(), CFrame.new()
local startAt = 0
local state: Configuration
local folder: Folder
local rng = Random.new()

----------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------
local function call(svcName: string, fnName: string, ...: any): any
	local s = Registry[svcName]
	if type(s) ~= "table" or type(s[fnName]) ~= "function" then
		return nil
	end
	local ok, res = pcall(s[fnName], ...)
	if not ok then
		warn(("[VipFerryService] %s.%s: %s"):format(svcName, fnName, tostring(res)))
		return nil
	end
	return res
end

local function notify(player: Player, text: string, color: Color3?, duration: number?)
	Remotes.Event("Notify"):FireClient(player, text, color or GOLD, duration or 4)
end

local function elapsed(): number
	return Workspace:GetServerTimeNow() - startAt
end

local function getData(player: Player): any
	local data = call("DataService", "Get", player)
	return if type(data) == "table" then data else nil
end

local function parts(player: Player): (Model?, Humanoid?, BasePart?)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not char or not hum or hum.Health <= 0 or not root or not root:IsA("BasePart") then
		return nil, nil, nil
	end
	return char, hum, root
end

-- root centre above the feet
local function rootHeight(hum: Humanoid, root: BasePart): number
	return (if hum.RigType == Enum.HumanoidRigType.R6 then 2 else hum.HipHeight) + root.Size.Y / 2
end

local function tierOf(player: Player): any
	local i = Plan.TierFor(V.Tiers, function(level)
		return Config.PlayerFameUnlocked(player, level)
	end, tonumber(player:GetAttribute("Rebirths")) or 0)
	return V.Tiers[i]
end

local function setRide(player: Player, tier: any, paid: number?)
	rides[player] = tier
	refund[player] = paid
	player:SetAttribute("VipRide", if tier then true else nil)
end

-- standing place on a pier, facing `inward`
local function pierCF(edge: Vector3, out: Vector3, x: number): CFrame
	local p = edge + out * 14 + Vector3.new(x, 4, 0)
	return CFrame.lookAt(p, p - out)
end
local OUT_HUB, OUT_ISLAND = Vector3.new(0, 0, 1), Vector3.new(0, 0, -1)

local function onPier(pos: Vector3, edge: Vector3, out: Vector3): boolean
	local d = pos - edge
	local depth = d:Dot(out)
	return math.abs(d.X) <= Plan.PierHalfWidth + 2 and depth > -8 and depth < Plan.PierDepth + 4 and math.abs(d.Y) < 25
end

----------------------------------------------------------------------
-- Getting on and off
----------------------------------------------------------------------
local function place(char: Model, cf: CFrame)
	char:PivotTo(cf)
	local root = char:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		root.AssemblyLinearVelocity = Vector3.zero
	end
end

local function board(player: Player, trip: Trip, tripState: string): boolean
	local char, hum, root = parts(player)
	if not char or not hum or not root then
		return false
	end
	local taken = {}
	for _, t in trips do
		if t.Spot then
			taken[t.Spot] = true
		end
	end
	local spot: number? = nil
	for i = 1, #Plan.Spots do
		if not taken[i] then
			spot = i
			break
		end
	end
	if not spot then
		return false
	end
	trip.Spot = spot
	trip.State = tripState
	call("MountService", "Dismount", player) -- the seat height below is for somebody on foot
	root.AssemblyLinearVelocity = Vector3.zero
	root.Anchored = true
	char:PivotTo(Plan.RiderCFrame(Plan.BoatCFrame(hubDock, islandDock, elapsed(), V.Times), spot, rootHeight(hum, root)))
	char:SetAttribute("OnFerry", true)
	player:SetAttribute("OnFerry", true)
	player:SetAttribute("FerrySpot", spot)
	player:SetAttribute("VipTrip", tripState)
	Sounds.PlayAt("Unlock", root.Position)
	return true
end

local function release(player: Player, trip: Trip)
	trip.Spot = nil
	player:SetAttribute("FerrySpot", nil) -- first: the client stops writing the root position
	player:SetAttribute("OnFerry", nil)
	if trip.Char.Parent then
		trip.Char:SetAttribute("OnFerry", nil)
	end
end

local function disembark(player: Player, trip: Trip, edge: Vector3, out: Vector3)
	local x = ((trip.Spot or 1) - 1) % 6 * 4 - 10
	release(player, trip)
	local char = trip.Char
	place(char, pierCF(edge, out, x))
	busyUntil[player] = os.clock() + 1
	task.delay(0.15, function()
		local root = char:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			root.Anchored = false
		end
	end)
end

local function endTrip(player: Player)
	local trip = trips[player]
	if not trip then
		return
	end
	trips[player] = nil
	if trip.Spot then
		release(player, trip)
		local root = trip.Char:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			root.Anchored = false
		end
	end
	player:SetAttribute("VipTrip", nil)
end

----------------------------------------------------------------------
-- Tickets
----------------------------------------------------------------------
local function fareOf(player: Player): number
	return Plan.Fare(tierOf(player), tonumber(call("InfluencerService", "GetIncomePerSecond", player)) or 0, V.FareIncomeSeconds, V.FareMaxMult)
end

local function boardRefusal(player: Player, data: any): string?
	if player:GetAttribute("CarryingInfluencer") ~= nil or player:GetAttribute("CarryingSwellCrate") ~= nil then
		return "Your hands are full! Bring your loot home first."
	end
	local why = call("HomeService", "BusyReason", player)
	if why then
		return why
	end
	if (tonumber(call("ViralRunService", "PendingRoom", data)) or 0) < #Config.VipHotel.Prizes + 1 then
		return "Too many crates are waiting for space in your base. Open some first!"
	end
	return nil
end

-- pays the fare and hands out an elevator ride
local function buyRide(player: Player, data: any): boolean
	-- the crates are random, so Roblox rules for paid random items apply (PaidPolicyService)
	local policy = Registry.PaidPolicyService
	if policy then
		local allowed, no = policy.CanSpendOnRandom(player)
		if not allowed then
			notify(player, "🛥️ " .. no, RED)
			return false
		end
	end
	-- never more than the price tag the player saw
	local fare = math.min(fareOf(player), tonumber(player:GetAttribute("VipFare")) or math.huge)
	if (tonumber(data.Cash) or 0) < fare or call("DataService", "SpendCash", player, fare) ~= true then
		notify(player, "🛥️ You can't afford this ticket yet!", RED)
		return false
	end
	setRide(player, tierOf(player), fare)
	call("DataService", "QueuePush", player)
	return true
end

local function onHubPrompt(player: Player)
	local char, hum, root = parts(player)
	local data = getData(player)
	if not char or not hum or not root or not data or trips[player] or hum.SeatPart then
		return
	end
	if not onPier(root.Position, info.HubEdge, OUT_HUB) then
		return
	end
	local phase = Plan.At(elapsed(), V.Times)
	if phase ~= "HubDock" then
		notify(player, ("🛥️ The yacht is away. It docks here in %d s."):format(math.ceil(Plan.Until("HubDock", elapsed(), V.Times))), TEAL)
		return
	end
	local why = boardRefusal(player, data)
	if why then
		notify(player, "🛥️ " .. why, RED)
		return
	end
	local paid = false
	if not rides[player] then
		if not buyRide(player, data) then
			return
		end
		paid = true
	end
	local trip: Trip = { State = "Out", Char = char, Spot = nil }
	trips[player] = trip
	if not board(player, trip, "Out") then
		trips[player] = nil
		notify(player, "🛥️ The yacht is full! Your ticket is good for the next one.", RED)
		return
	end
	notify(player, if paid then ("🛥️ Welcome aboard, %s! Next stop: Billionaire Bay."):format(rides[player].Name) else "🛥️ Welcome back! Your ticket is still good.", GOLD, 5)
end

-- front desk of the hotel: once more
local function onDeskPrompt(player: Player)
	local _, _, root = parts(player)
	local trip = trips[player]
	local data = getData(player)
	if not root or not trip or trip.State ~= "Island" or not data then
		return
	end
	if rides[player] then
		notify(player, "🛗 You already have a ride. Step into the elevator!", TEAL)
		return
	end
	if call("VipHotelService", "Refusal", player) then
		return
	end
	local why = boardRefusal(player, data)
	if why then
		notify(player, "🛗 " .. why, RED)
	elseif buyRide(player, data) then
		Sounds.PlayAt("Cash", root.Position)
		notify(player, "🛗 One more ride! The golden elevator is waiting.", GOLD, 5)
	end
end

local function onIslandPrompt(player: Player)
	local trip = trips[player]
	local _, _, root = parts(player)
	if not trip or trip.State ~= "Island" or not root or not onPier(root.Position, info.IslandEdge, OUT_ISLAND) then
		return
	end
	if Plan.At(elapsed(), V.Times) ~= "IslandDock" then
		notify(player, ("🛥️ The yacht is away. It docks here in %d s."):format(math.ceil(Plan.Until("IslandDock", elapsed(), V.Times))), TEAL)
	elseif not board(player, trip, "Back") then
		notify(player, "🛥️ The yacht is full, take the next one!", RED)
	end
end

local function roll(weights: { [string]: number }): string
	local ids, total = {}, 0
	for id, w in weights do
		table.insert(ids, id)
		total += w
	end
	table.sort(ids)
	local x = rng:NextNumber() * total
	for _, id in ids do
		x -= weights[id]
		if x <= 0 then
			return id
		end
	end
	return ids[#ids]
end

----------------------------------------------------------------------
-- Timetable
----------------------------------------------------------------------
local function horn(dock: CFrame)
	Sounds.PlayAt("TruckHorn", dock.Position)
end

local function enterPhase(phase: string)
	if phase == "HubDock" then
		horn(hubDock)
		for player, trip in table.clone(trips) do
			if trip.State == "Back" then
				disembark(player, trip, info.HubEdge, OUT_HUB)
				endTrip(player)
			end
		end
	elseif phase == "Out" then
		horn(hubDock)
		for player, trip in trips do
			if trip.State == "Out" then
				task.spawn(function()
					pcall(function()
						player:RequestStreamAroundAsync(info.IslandEdge, V.Times.Fly)
					end)
				end)
			end
		end
	elseif phase == "IslandDock" then
		horn(islandDock)
		for player, trip in trips do
			if trip.State == "Out" then
				trip.State = "Island"
				disembark(player, trip, info.IslandEdge, OUT_ISLAND)
				player:SetAttribute("VipTrip", "Island")
				notify(player, "🌴 Welcome to Billionaire Bay! Follow the red carpet to the golden elevator.", GOLD, 6)
			end
		end
	elseif phase == "Back" then
		horn(islandDock)
		for player, trip in trips do
			if trip.State == "Island" then
				local _, _, root = parts(player)
				if root and not root.Anchored and onPier(root.Position, info.IslandEdge, OUT_ISLAND) then
					board(player, trip, "Back")
				end
			end
			if trip.State == "Back" then
				task.spawn(function()
					pcall(function()
						player:RequestStreamAroundAsync(info.HubEdge, V.Times.Fly)
					end)
				end)
			end
		end
	end
end

local function overIsland(pos: Vector3, margin: number): boolean
	return math.abs(pos.X - zone.Center.X) <= zone.HalfX + margin and math.abs(pos.Z - zone.Center.Z) <= zone.HalfZ + margin
end

local function stepTrip(player: Player, trip: Trip)
	local char, hum, root = parts(player)
	if not char or not hum or not root or char ~= trip.Char then
		endTrip(player)
		return
	end
	if trip.Spot then
		-- keeps streaming and the zone checks at the right place; clients draw the smooth position
		root.CFrame = Plan.RiderCFrame(Plan.BoatCFrame(hubDock, islandDock, elapsed(), V.Times), trip.Spot, rootHeight(hum, root))
		return
	end
	if os.clock() < (busyUntil[player] or 0) or player:GetAttribute("InHotel") then
		return
	end
	local pos = root.Position
	if not overIsland(pos, 120) then
		endTrip(player) -- went home with the BASE button
	elseif pos.Y < zone.Center.Y - FALL_DEPTH then
		place(char, pierCF(info.IslandEdge, OUT_ISLAND, 0))
		busyUntil[player] = os.clock() + 1
		notify(player, "🌴 Careful! Security pulled you back up.", TEAL)
	end
end

local fareAt = 0
local function step()
	local phase = Plan.At(elapsed(), V.Times)
	if phase ~= lastPhase then
		lastPhase = phase
		enterPhase(phase)
	end
	for _, player in Players:GetPlayers() do
		local trip = trips[player]
		if trip then
			stepTrip(player, trip)
		else
			-- no ticket, no island
			local char, hum, root = parts(player)
			if char and hum and root and overIsland(root.Position, 10) and math.abs(root.Position.Y - zone.Center.Y) < 60 and os.clock() >= (busyUntil[player] or 0) then
				hum.Sit = false
				place(char, pierCF(info.HubEdge, OUT_HUB, 0))
				busyUntil[player] = os.clock() + 1
				notify(player, "🛥️ Billionaire Bay is for ticket holders only!", RED)
			end
		end
	end
	if os.clock() >= fareAt then
		fareAt = os.clock() + 4
		for _, player in Players:GetPlayers() do
			local data = getData(player)
			if data then
				local fare = fareOf(player)
				player:SetAttribute("VipFare", fare)
				player:SetAttribute("VipClass", tierOf(player).Name)
				if not tipShown[player] and not trips[player] and call("RewardService", "GetTutorialStep", player) == nil and (tonumber(data.Cash) or 0) >= fare * 1.5 then
					tipShown[player] = true
					notify(player, "🛥️ You can afford a VIP trip! The flying yacht to Billionaire Bay leaves from the north pier.", GOLD, 7)
				end
			end
		end
	end
end

----------------------------------------------------------------------
-- API + lifecycle
----------------------------------------------------------------------
-- why the BASE button (and other "are you free?" checks) must wait
function VipFerryService.HomeRefusal(a: any, b: any): string?
	local trip = trips[if a == VipFerryService then b else a]
	if not trip then
		return nil
	end
	if trip.State ~= "Island" then
		return "Enjoy the flight first!"
	end
	return nil
end

function VipFerryService.OnTrip(a: any, b: any): boolean
	local trip = trips[if a == VipFerryService then b else a]
	return trip ~= nil and trip.State == "Island"
end

function VipFerryService.HasRide(a: any, b: any): boolean
	local player = if a == VipFerryService then b else a
	return rides[player] ~= nil and VipFerryService.OnTrip(player)
end

-- takes the ride and returns the VIP class it was paid for
function VipFerryService.UseRide(a: any, b: any): any
	local player = if a == VipFerryService then b else a
	if not VipFerryService.HasRide(player) then
		return nil
	end
	local tier = rides[player]
	setRide(player, nil)
	return tier
end

function VipFerryService.RollCrate(a: any, b: any): string
	return roll((if a == VipFerryService then b else a).Crates)
end

-- `data` is passed in because a leaving player is saved this way too
function VipFerryService.SendCrates(a: any, b: any, c: any, d: any)
	local player, data, ids = a, b, c
	if a == VipFerryService then
		player, data, ids = b, c, d
	end
	local waiting = tonumber(call("ViralRunService", "SendHome", player, data, ids)) or 0
	call("DataService", "QueuePush", player)
	if waiting > 0 then
		notify(player, ("📦 Your base is full: %d crates arrive as soon as you make space."):format(waiting), GOLD, 6)
	end
end

-- dev console: straight to the island with a free ticket
function VipFerryService.DevVisit(a: any, b: any)
	local player = if a == VipFerryService then b else a
	local char = parts(player)
	if not char then
		return
	end
	setRide(player, tierOf(player))
	if trips[player] then
		return
	end
	trips[player] = { State = "Island", Char = char, Spot = nil }
	player:SetAttribute("VipTrip", "Island")
	busyUntil[player] = os.clock() + 2
	place(char, pierCF(info.IslandEdge, OUT_ISLAND, 0))
end

local function makePrompt(pier: string, edge: Vector3, out: Vector3, action: string, onTriggered: (Player) -> ())
	local p = Instance.new("Part")
	p.Name = "FerryPrompt" .. pier
	p.Size = Vector3.new(2, 2, 2)
	p.CFrame = CFrame.new(edge + out * (Plan.PierDepth - 3) + Vector3.new(0, 4, 0))
	p.Transparency = 1
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	local pr = Instance.new("ProximityPrompt")
	pr.Name = "FerryBoardPrompt"
	pr:SetAttribute("Pier", pier)
	pr.ObjectText = "S.S. Clout"
	pr.ActionText = action
	pr.HoldDuration = 0.5
	pr.MaxActivationDistance = PROMPT_REACH
	pr.RequiresLineOfSight = false
	pr.KeyboardKeyCode = Enum.KeyCode.E
	pr.Triggered:Connect(onTriggered)
	pr.Parent = p
	p.Parent = folder
end

function VipFerryService:Init()
	info = call("MapService", "GetVipInfo")
	for _, z in call("MapService", "GetZones") or {} do
		if z.Id == "vip" then
			zone = z
		end
	end
	if not info or not zone then
		warn("[VipFerryService] no VIP island on the map, the yacht stays home")
		return
	end
	hubDock = Plan.Dock(info.HubEdge, OUT_HUB)
	islandDock = Plan.Dock(info.IslandEdge, OUT_ISLAND)
	startAt = Workspace:GetServerTimeNow()

	folder = Instance.new("Folder")
	folder.Name = "VipFerry"
	folder.Parent = Workspace
	makePrompt("Hub", info.HubEdge, OUT_HUB, "Fly to Billionaire Bay", onHubPrompt)
	makePrompt("Island", info.IslandEdge, OUT_ISLAND, "Fly home (free)", onIslandPrompt)
	local desk = Workspace:FindFirstChild("Map") and Workspace.Map:FindFirstChild("HotelDesk", true)
	if desk then
		local pr = Instance.new("ProximityPrompt")
		pr.Name = "HotelRidePrompt"
		pr.ObjectText = "Front desk"
		pr.ActionText = "One more ride"
		pr.HoldDuration = 0.5
		pr.MaxActivationDistance = 14
		pr.RequiresLineOfSight = false
		pr.KeyboardKeyCode = Enum.KeyCode.E
		pr.Triggered:Connect(onDeskPrompt)
		pr.Parent = desk
	end

	state = Instance.new("Configuration")
	state.Name = "VipFerryState"
	state:SetAttribute("StartAt", startAt)
	state:SetAttribute("HubDock", hubDock)
	state:SetAttribute("IslandDock", islandDock)
	require(script.Parent.Parent.IslandDecor.VipYacht)().Parent = state
	state.Parent = ReplicatedStorage

	Registry.DataService.Removing:Connect(function(player: Player, data: any)
		data.Cash = (tonumber(data.Cash) or 0) + (refund[player] or 0)
		refund[player] = nil
	end)
	Players.PlayerRemoving:Connect(function(player)
		busyUntil[player] = nil
		tipShown[player] = nil
		trips[player] = nil
		rides[player] = nil
	end)
end

function VipFerryService:Start()
	if not folder then
		return
	end
	while true do
		task.wait(TICK)
		local ok, err = pcall(step)
		if not ok then
			warn("[VipFerryService] step: " .. tostring(err))
		end
	end
end
VipFerryService._step = step -- for tests/vip_ferry_test

return VipFerryService
