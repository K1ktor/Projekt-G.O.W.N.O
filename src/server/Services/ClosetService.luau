-- ClosetService: outfits of the influencers (items, prices and THE RULE about stolen / sold / fused ones: Shared/Closet).
--   * Remote "ClosetAction" (client): ("Buy", itemId, uid?) = unlock for cash and put it on uid;
--     ("Wear", uid, slot, itemId | nil) = put on / take off. InfluencerService.RefreshPlot draws it (bases + retinue).
--   * Lost Hat Box: one at a time somewhere on the islands, the first player to touch it gets a found-only item.
-- API: ForceBox(player?) -> zone name or nil (dev console: a new box at once, next to the player)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(script.Parent.Parent.Registry)
local IslandGame = require(script.Parent.Parent.IslandGame)
local Closet = require(ReplicatedStorage.Shared.Closet)
local Config = require(ReplicatedStorage.Shared.Config)
local WorldText = require(ReplicatedStorage.Shared.WorldText)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sounds = require(ReplicatedStorage.Shared.Sounds)

local ClosetService = {}

local B = Closet.Box
local PINK = Color3.fromRGB(255, 120, 200)
local RED = Color3.fromRGB(255, 90, 90)
local TICK = 0.25
local ACTIONS_PER_SECOND = 8

local g = IslandGame.new("ClosetService", "🎩", PINK)
local actions: { [Player]: { At: number, N: number } } = setmetatable({}, { __mode = "k" }) :: any
local box: { Model: Model, At: Vector3, Zone: any, EndsAt: number }? = nil
local nextBoxAt = math.huge

----------------------------------------------------------------------
-- Closet
----------------------------------------------------------------------
-- data.Closet, repaired in place (nil until the save is loaded)
local function closetOf(player: Player): (any, any)
	local data = g.call("DataService", "Get", player)
	if type(data) ~= "table" or type(data.Influencers) ~= "table" then
		return nil, nil
	end
	if type(data.Closet) ~= "table" then
		data.Closet = {}
	end
	for _, key in { "Owned", "Worn" } do
		if type(data.Closet[key]) ~= "table" then
			data.Closet[key] = {}
		end
	end
	return data.Closet, data
end

local function wear(player: Player, uid: any, slot: any, id: any): boolean
	local closet, data = closetOf(player)
	if not closet or type(uid) ~= "string" or type(data.Influencers[uid]) ~= "table" or not table.find(Closet.Slots, slot) then
		return false
	end
	if id ~= nil then
		local item = type(id) == "string" and Closet.Items[id]
		if not item or item.Slot ~= slot or not Closet.Owns(data, id) then
			return false
		end
	end
	local worn = if type(closet.Worn[uid]) == "table" then closet.Worn[uid] else {}
	if worn[slot] == id then
		return true
	end
	worn[slot] = id
	closet.Worn[uid] = if next(worn) then worn else nil
	g.call("InfluencerService", "RefreshPlot", player)
	return true
end

local function buy(player: Player, id: any, uid: any)
	local closet, data = closetOf(player)
	local item = type(id) == "string" and Closet.Items[id]
	if not closet or not item or not item.Price or Closet.Owns(data, id) then
		return
	end
	if g.call("DataService", "SpendCash", player, item.Price) ~= true then
		g.notify(player, "Not enough cash for the " .. item.Name .. "!", RED)
		return
	end
	closet.Owned[id] = true
	wear(player, uid, item.Slot, id)
	g.notify(player, item.Name .. " is yours forever!")
end

local function onAction(player: Player, action: any, a: any, b: any, c: any)
	local now = os.clock()
	local window = actions[player]
	if not window or now - window.At >= 1 then
		window = { At = now, N = 0 }
		actions[player] = window
	end
	window.N += 1
	if window.N > ACTIONS_PER_SECOND then
		return
	end
	if action == "Buy" then
		buy(player, a, b)
	elseif action == "Wear" then
		wear(player, a, b, c)
	else
		return
	end
	g.call("DataService", "QueuePush", player) -- also after a refusal, the panel shows the truth again
end
ClosetService._action = onAction -- for tests/closet_test

-- outfits of influencers that are gone for good
local function clean(player: Player)
	local closet, data = closetOf(player)
	for uid in if closet then table.clone(closet.Worn) else {} do
		if not data.Influencers[uid] then
			closet.Worn[uid] = nil
		end
	end
end
ClosetService._clean = clean

----------------------------------------------------------------------
-- Lost Hat Box
----------------------------------------------------------------------
local function buildBox(at: Vector3): Model
	local model = Instance.new("Model")
	model.Name = "LostHatBox"
	local function part(size: Vector3, y: number, color: Color3, material: Enum.Material?, round: boolean?): Part
		local p = Instance.new("Part")
		p.Size = if round then Vector3.new(size.Y, size.X, size.Z) else size
		p.CFrame = CFrame.new(at + Vector3.new(0, y, 0)) * (if round then CFrame.Angles(0, 0, math.pi / 2) else CFrame.new())
		if round then
			p.Shape = Enum.PartType.Cylinder
		end
		p.Color = color
		p.Material = material or Enum.Material.SmoothPlastic
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.CastShadow = false
		p.Parent = model
		return p
	end
	local cream, ink = Color3.fromRGB(255, 240, 215), Color3.fromRGB(30, 26, 40)
	local body = part(Vector3.new(4, 2.4, 4), 1.2, PINK, nil, true)
	model.PrimaryPart = body
	part(Vector3.new(4.1, 0.5, 4.1), 1.2, cream, nil, true)
	part(Vector3.new(4.4, 0.6, 4.4), 2.6, cream, nil, true)
	part(Vector3.new(3, 0.2, 3), 3, ink, nil, true)
	part(Vector3.new(1.9, 1.7, 1.9), 3.9, ink, nil, true)
	part(Vector3.new(2, 0.4, 2), 3.3, PINK, Enum.Material.Neon, true)
	local beam = part(Vector3.new(1.6, 90, 1.6), 50, PINK, Enum.Material.Neon, true)
	beam.Transparency = 0.7

	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(220, 44)
	bb.StudsOffsetWorldSpace = Vector3.new(0, 5.5, 0)
	bb.MaxDistance = 200
	WorldText.Label(bb, WorldText.Priority.Event)
	bb.LightInfluence = 0
	bb.AlwaysOnTop = true
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.LuckiestGuy
	label.TextScaled = true
	label.TextColor3 = cream
	label.TextStrokeTransparency = 0
	label.Text = "LOST HAT BOX"
	label.Parent = bb
	bb.Parent = body
	model.Parent = workspace
	return model
end

local function removeBox()
	if box then
		box.Model:Destroy()
		box = nil
	end
	nextBoxAt = g.now() + B.Interval
end

local function dropBox(zone: any, at: Vector3)
	removeBox()
	box = { Model = buildBox(at), At = at, Zone = zone, EndsAt = g.now() + B.Lifetime }
	for _, player in Players:GetPlayers() do
		local closet, data = closetOf(player)
		-- only for players who can get there and have somebody to dress
		if closet and next(data.Influencers) and g.call("MapService", "CanEnter", player, zone.Id) == true then
			g.notify(player, ("Somebody lost a hat box on %s! Follow the pink light!"):format(zone.Name))
		end
	end
end

-- a random crate spot on a random island that somebody here can enter (more players = more likely)
local function pickSpot(): (any, Vector3?)
	local spots: { [string]: { Vector3 } } = {}
	for _, p in g.call("MapService", "GetCrateSpawnPoints") or {} do
		local zone = g.call("MapService", "GetZoneAt", p) -- nil on bridges
		if zone then
			spots[zone.Id] = spots[zone.Id] or {}
			table.insert(spots[zone.Id], p)
		end
	end
	local tickets = {}
	for _, zone in g.call("MapService", "GetZones") or {} do
		for _, player in if spots[zone.Id] then Players:GetPlayers() else {} do
			if g.call("MapService", "CanEnter", player, zone.Id) == true then
				table.insert(tickets, zone)
			end
		end
	end
	if #tickets == 0 then
		return nil, nil
	end
	local zone = tickets[math.random(#tickets)]
	return zone, spots[zone.Id][math.random(#spots[zone.Id])]
end

local function open(player: Player, closet: any, data: any)
	local at = (box :: any).At
	removeBox()
	Sounds.PlayAt("WinRare", at)
	g.call("LevelService", "AddXP", player, B.Fame, "HatBox")
	local missing = Closet.Missing(data)
	if #missing > 0 then
		local id = missing[math.random(#missing)]
		closet.Owned[id] = true
		g.notify(player, ("You found the %s! Put it on in your Closet!"):format(Closet.Items[id].Name))
	else
		local income = tonumber(g.call("InfluencerService", "GetIncomePerSecond", player)) or 0
		local cash = math.max(B.CashMin, math.floor(income * B.CashSeconds))
		g.call("DataService", "AddCash", player, cash)
		g.notify(player, ("You have every lost hat, so there was $%s inside!"):format(Config.FormatNumber(cash)))
	end
	g.call("DataService", "QueuePush", player)
end

local function step()
	local now = g.now()
	if not box then
		if now >= nextBoxAt then
			local zone, at = pickSpot()
			if zone and at then
				dropBox(zone, at)
			else
				nextBoxAt = now + 10
			end
		end
		return
	end
	if now >= box.EndsAt then
		removeBox()
		return
	end
	for _, player in Players:GetPlayers() do
		local _, _, root = g.parts(player)
		if root and (root.Position - box.At).Magnitude <= B.Reach and g.call("MapService", "CanEnter", player, box.Zone.Id) == true then
			local closet, data = closetOf(player)
			if closet then
				open(player, closet, data)
				return
			end
		end
	end
end
ClosetService._step = step

----------------------------------------------------------------------
-- API + lifecycle
----------------------------------------------------------------------
function ClosetService.ForceBox(a: any, b: any): string?
	local player: Player? = if a == ClosetService then b else a
	local _, _, root = nil, nil, nil
	if player then
		_, _, root = g.parts(player)
	end
	local zone = root and g.call("MapService", "GetZoneAt", root.Position)
	local at: Vector3? = nil
	if root and zone then
		local nearest = math.huge
		for _, p in g.call("MapService", "GetCrateSpawnPoints") or {} do
			local d = (p - root.Position).Magnitude
			if d > B.Reach + 3 and d < nearest and (g.call("MapService", "GetZoneAt", p) or {}).Id == zone.Id then
				at, nearest = p, d
			end
		end
	end
	if not at then
		zone, at = pickSpot()
	end
	if not zone or not at then
		return nil
	end
	dropBox(zone, at)
	return zone.Name
end

function ClosetService:Init()
	if not Closet.Enabled then
		return
	end
	Remotes.Event("ClosetAction").OnServerEvent:Connect(function(player, ...)
		local ok, err = pcall(onAction, player, ...)
		if not ok then
			warn("[ClosetService] action: " .. tostring(err))
		end
	end)
	Registry.DataService.Loaded:Connect(clean)
end

function ClosetService:Start()
	if not Closet.Enabled then
		return
	end
	nextBoxAt = g.now() + B.Interval / 2
	while true do
		local ok, err = pcall(step)
		if not ok then
			warn("[ClosetService] step: " .. tostring(err))
		end
		task.wait(TICK)
	end
end

return ClosetService
