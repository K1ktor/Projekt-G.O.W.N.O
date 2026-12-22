-- VipFerryService: the flying yacht S.S. Clout and trips to the VIP island (zone "vip", Billionaire Bay).
--   * The yacht runs on a timetable for the whole server (Config.VipFerry.Times): hub pier -> island -> back.
--     Hold E on the hub pier while it is docked = pay the fare in cash and get on board. The way back is free.
--   * While the yacht is docked at the island, gifts lie around. A ticket allows Config.VipFerry.Picks of
--     them, plus the golden jackpot gift for whoever reaches it first. What is inside is rolled from the
--     picker's own VIP class (Fame level / rebirths), so the loot always fits the fare they paid.
--   * Everybody standing on the island pier when the yacht leaves is taken along. Who misses it waits for the
--     next one, but the gifts are gone. Home = crates go straight to the base (ViralRunService.SendHome).
--   * Falling off the island puts you back on its pier with everything you have. Dying or resetting ends
--     the trip and the gifts of this trip are lost, unless you are already on the yacht. Leaving the game
--     saves them.
--   * Nobody simulates the yacht. Riders are anchored; the server moves them along the shared path
--     (Shared/VipFerryPlan) a few times a second, every client draws yacht and riders each frame.
--
-- Contract with UI/VipFerry:
--   ReplicatedStorage.VipFerryState (Configuration): StartAt (server time of cycle 0), HubDock, IslandDock
--     (CFrames of the moored yacht), child Model VipYacht (template).
--   Player attributes: VipFare, VipClass (price and class shown on the pier), VipTrip ("Out" | "Island" |
--     "Back"), VipBag ("id,id,..."), VipMissed (true = the yacht left without them), FerrySpot (place on the
--     deck while riding), OnFerry (also on the character).
--   Prompts "FerryBoardPrompt" (attribute Pier = "Hub" | "Island").
--
-- Public API ("." and ":" both work): HomeRefusal(player) -> string?, DevVisit(player)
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
local PICK_RADIUS = 6
local PROMPT_REACH = 24
local FALL_DEPTH = 25 -- studs below the island top = fell off

local GOLD = Color3.fromRGB(255, 205, 70)
local GREEN = Color3.fromRGB(90, 230, 110)
local RED = Color3.fromRGB(255, 80, 90)
local TEAL = Color3.fromRGB(64, 224, 208)

type Trip = {
	State: string, -- "Out" | "Island" | "Back"
	Char: Model,
	Tier: any,
	Bag: { string },
	Picks: number,
	Visit: number, -- number of the island stop this ticket is for
	Spot: number?,
}
type Gift = { Model: Model, Position: Vector3, Jackpot: boolean }

local trips: { [Player]: Trip } = {}
local gifts: { Gift } = {}
local busyUntil: { [Player]: number } = {}
local tipShown: { [Player]: boolean } = {}
local visit = 0 -- counts island stops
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

local function crateName(id: string): string
	local c = Config.Crates[id]
	return if c then c.Name else id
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

local function showBag(player: Player, trip: Trip?)
	player:SetAttribute("VipBag", if trip and #trip.Bag > 0 then table.concat(trip.Bag, ",") else nil)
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
	root.AssemblyLinearVelocity = Vector3.zero
	root.Anchored = true
	char:PivotTo(Plan.RiderCFrame(Plan.BoatCFrame(hubDock, islandDock, elapsed(), V.Times), spot, rootHeight(hum, root)))
	char:SetAttribute("OnFerry", true)
	player:SetAttribute("OnFerry", true)
	player:SetAttribute("FerrySpot", spot)
	player:SetAttribute("VipTrip", tripState)
	player:SetAttribute("VipMissed", nil)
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
	player:SetAttribute("VipMissed", nil)
	showBag(player, nil)
end

local function sendHome(player: Player, trip: Trip)
	if #trip.Bag == 0 then
		return
	end
	local data = getData(player)
	if not data then
		return
	end
	local names = {}
	for _, id in trip.Bag do
		table.insert(names, crateName(id))
	end
	local waiting = tonumber(call("ViralRunService", "SendHome", player, data, trip.Bag)) or 0
	trip.Bag = {}
	showBag(player, nil)
	call("DataService", "QueuePush", player)
	notify(player, "🛥️ Delivered to your base: " .. table.concat(names, ", ") .. "!", GREEN, 7)
	if waiting > 0 then
		notify(player, ("📦 Your base is full: %d crates arrive as soon as you make space."):format(waiting), GOLD, 6)
	end
end

----------------------------------------------------------------------
-- Tickets
----------------------------------------------------------------------
local function fareOf(player: Player): number
	return Plan.Fare(tierOf(player), tonumber(call("InfluencerService", "GetIncomePerSecond", player)) or 0, V.FareIncomeSeconds)
end

local function boardRefusal(player: Player, data: any): string?
	if player:GetAttribute("CarryingInfluencer") ~= nil or player:GetAttribute("CarryingSwellCrate") ~= nil then
		return "Your hands are full! Bring your loot home first."
	end
	local why = call("HomeService", "BusyReason", player)
	if why then
		return why
	end
	if (tonumber(call("ViralRunService", "PendingRoom", data)) or 0) < V.Picks + 1 then
		return "Too many crates are waiting for space in your base. Open some first!"
	end
	return nil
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
	-- the gifts are random, so Roblox rules for paid random items apply (PaidPolicyService)
	local policy = Registry.PaidPolicyService
	if policy then
		local allowed, no = policy.CanSpendOnRandom(player)
		if not allowed then
			notify(player, "🛥️ " .. no, RED)
			return
		end
	end
	-- never more than the price tag the player saw
	local fare = math.min(fareOf(player), tonumber(player:GetAttribute("VipFare")) or math.huge)
	if (tonumber(data.Cash) or 0) < fare or call("DataService", "SpendCash", player, fare) ~= true then
		notify(player, "🛥️ You can't afford this ticket yet!", RED)
		return
	end
	local trip: Trip = { State = "Out", Char = char, Tier = tierOf(player), Bag = {}, Picks = 0, Visit = visit + 1, Spot = nil }
	trips[player] = trip
	if not board(player, trip, "Out") then
		trips[player] = nil
		call("DataService", "AddCash", player, fare)
		notify(player, "🛥️ The yacht is full, take the next one!", RED)
		return
	end
	call("DataService", "QueuePush", player)
	notify(player, ("🛥️ Welcome aboard, %s! Next stop: Billionaire Bay."):format(trip.Tier.Name), GOLD, 5)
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

----------------------------------------------------------------------
-- Gifts
----------------------------------------------------------------------
local function giftModel(pos: Vector3, jackpot: boolean): Model
	local s = if jackpot then 5 else 3.6
	local m = Instance.new("Model")
	m.Name = if jackpot then "VipJackpot" else "VipGift"
	local function box(size: Vector3, y: number, color: Color3, mat: Enum.Material): Part
		local p = Instance.new("Part")
		p.Size = size * s
		p.CFrame = CFrame.new(pos + Vector3.new(0, y * s + 0.6, 0))
		p.Color = color
		p.Material = mat
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Parent = m
		return p
	end
	local body = if jackpot then GOLD else Color3.fromRGB(250, 248, 242)
	local ribbon = if jackpot then Color3.fromRGB(190, 25, 50) else GOLD
	local core = box(Vector3.new(1, 0.8, 1), 0.4, body, if jackpot then Enum.Material.Foil else Enum.Material.SmoothPlastic)
	box(Vector3.new(1.12, 0.24, 1.12), 0.86, body, Enum.Material.Foil)
	box(Vector3.new(0.24, 1.02, 1.15), 0.5, ribbon, Enum.Material.Neon)
	box(Vector3.new(1.15, 1.02, 0.24), 0.5, ribbon, Enum.Material.Neon)
	box(Vector3.new(0.5, 0.3, 0.2), 1.12, ribbon, Enum.Material.Neon)
	box(Vector3.new(0.2, 0.3, 0.5), 1.12, ribbon, Enum.Material.Neon)
	local light = Instance.new("PointLight")
	light.Color = GOLD
	light.Range = if jackpot then 30 else 12
	light.Parent = core
	if jackpot then
		local beam = box(Vector3.new(0.3, 30, 0.3), 16, GOLD, Enum.Material.Neon)
		beam.Transparency = 0.5
	end
	m.PrimaryPart = core
	return m
end

local function clearGifts()
	for _, g in gifts do
		g.Model:Destroy()
	end
	gifts = {}
end

local function dropGifts(passengers: number)
	clearGifts()
	local spots = table.clone(info.Gifts)
	local function add(pos: Vector3, jackpot: boolean)
		local m = giftModel(pos, jackpot)
		m.Parent = folder
		table.insert(gifts, { Model = m, Position = pos, Jackpot = jackpot })
	end
	for _ = 1, math.min(#spots, passengers * V.Picks + V.SpareGifts) do
		add(table.remove(spots, rng:NextInteger(1, #spots)) :: Vector3, false)
	end
	add(info.Jackpots[rng:NextInteger(1, #info.Jackpots)], true)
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

local function tryPick(player: Player, trip: Trip, root: BasePart)
	if trip.Visit ~= visit then
		return
	end
	local feet = root.Position - Vector3.new(0, 3, 0)
	for i, g in gifts do
		local d = g.Position - feet
		if math.abs(d.Y) < 5 and Vector2.new(d.X, d.Z).Magnitude < PICK_RADIUS and (g.Jackpot or trip.Picks < V.Picks) then
			table.remove(gifts, i)
			g.Model:Destroy()
			local id = if g.Jackpot then trip.Tier.Jackpot else roll(trip.Tier.Crates)
			table.insert(trip.Bag, id)
			showBag(player, trip)
			if g.Jackpot then
				Sounds.PlayAt("RankUp", g.Position)
				for other, t in trips do
					if t.State == "Island" then
						notify(other, ("👑 %s found the JACKPOT gift: %s!"):format(player.DisplayName, crateName(id)), GOLD, 5)
					end
				end
			else
				trip.Picks += 1
				Sounds.PlayAt("CratePickup", g.Position)
				notify(player, ("🎁 %s! (%d/%d)"):format(crateName(id), trip.Picks, V.Picks), Config.Crates[id].Color:Lerp(Color3.new(1, 1, 1), 0.3), 3)
				if trip.Picks == V.Picks then
					notify(player, "🎁 That's all your ticket covers. Grab the golden jackpot or get back to the yacht!", GOLD, 5)
				end
			end
			return
		end
	end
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
				sendHome(player, trip)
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
		visit += 1
		horn(islandDock)
		local arrived = 0
		for player, trip in trips do
			if trip.State == "Out" then
				arrived += 1
				trip.Visit = visit
				trip.State = "Island"
				disembark(player, trip, info.IslandEdge, OUT_ISLAND)
				player:SetAttribute("VipTrip", "Island")
				notify(player, ("🌴 Grab %d gifts and be back at the yacht in %d s!"):format(V.Picks, V.Times.IslandDock), GOLD, 6)
			elseif trip.State == "Island" then
				notify(player, "🛥️ The yacht is here. Hop on, it's free!", TEAL, 5)
			end
		end
		if arrived > 0 then
			dropGifts(arrived)
		end
	elseif phase == "Back" then
		clearGifts()
		horn(islandDock)
		for player, trip in trips do
			if trip.State == "Island" then
				local _, _, root = parts(player)
				if not (root and onPier(root.Position, info.IslandEdge, OUT_ISLAND) and board(player, trip, "Back")) then
					player:SetAttribute("VipMissed", true)
					notify(player, "🛥️ You missed the yacht! Your gifts are safe, take the next one home.", RED, 6)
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
		if trip.State == "Back" then
			sendHome(player, trip) -- already on board: the gifts travel without you
		elseif #trip.Bag > 0 then
			notify(player, "🌴 Trip over! The gifts stayed on the island.", RED, 5)
		end
		endTrip(player)
		return
	end
	if trip.Spot then
		-- keeps streaming and the zone checks at the right place; clients draw the smooth position
		root.CFrame = Plan.RiderCFrame(Plan.BoatCFrame(hubDock, islandDock, elapsed(), V.Times), trip.Spot, rootHeight(hum, root))
		return
	end
	if os.clock() < (busyUntil[player] or 0) then
		return
	end
	local pos = root.Position
	if not overIsland(pos, 120) then
		endTrip(player) -- went home with the BASE button
	elseif pos.Y < zone.Center.Y - FALL_DEPTH then
		place(char, pierCF(info.IslandEdge, OUT_ISLAND, 0))
		busyUntil[player] = os.clock() + 1
		notify(player, "🌴 Careful! Security pulled you back up. Your gifts are safe.", TEAL)
	else
		tryPick(player, trip, root)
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
	return if #trip.Bag > 0 then "Your gifts only fly home on the yacht!" else nil
end

-- dev console: straight to the island with a free ticket and fresh gifts
function VipFerryService.DevVisit(a: any, b: any)
	local player = if a == VipFerryService then b else a
	local char = parts(player)
	if not char or trips[player] then
		return
	end
	trips[player] = { State = "Island", Char = char, Tier = tierOf(player), Bag = {}, Picks = 0, Visit = visit, Spot = nil }
	player:SetAttribute("VipTrip", "Island")
	busyUntil[player] = os.clock() + 2
	place(char, pierCF(info.IslandEdge, OUT_ISLAND, 0))
	if #gifts == 0 then
		dropGifts(1)
	end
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

	state = Instance.new("Configuration")
	state.Name = "VipFerryState"
	state:SetAttribute("StartAt", startAt)
	state:SetAttribute("HubDock", hubDock)
	state:SetAttribute("IslandDock", islandDock)
	require(script.Parent.Parent.IslandDecor.VipYacht)().Parent = state
	state.Parent = ReplicatedStorage

	Registry.DataService.Removing:Connect(function(player: Player, data: any)
		local trip = trips[player]
		if trip then
			trips[player] = nil
			call("ViralRunService", "SendHome", player, data, trip.Bag)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		busyUntil[player] = nil
		tipShown[player] = nil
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
