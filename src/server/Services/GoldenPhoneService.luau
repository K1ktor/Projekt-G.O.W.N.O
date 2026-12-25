-- GoldenPhoneService: golden phones hidden on the islands. Walk up to one = found, once per player, saved forever
-- (data.GoldenPhones = { [phoneId] = true }, data.GoldenPhoneSet = true once the full set was paid; both survive a rebirth).
-- The server decides everything by where the character stands, there is no remote from the client. Each client draws only
-- the phones its player still misses (UI/GoldenPhones); their places are attributes of ReplicatedStorage.GoldenPhoneSpots.
-- Places: Shared/GoldenPhonePlan, rewards: Config.GoldenPhones.
-- API: DevNext(player) -> string (dev console: go to the next missing phone, all found = start over)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local IslandGame = require(script.Parent.Parent.IslandGame)
local Config = require(ReplicatedStorage.Shared.Config)
local Plan = require(ReplicatedStorage.Shared.GoldenPhonePlan)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local GoldenPhoneService = {}

local C = Config.GoldenPhones
local GOLD = Color3.fromRGB(255, 214, 60)
local TICK = 0.25
local RAY_ABOVE = 7 -- the ray starts this high over the island, so it also finds the ground under roofs and trees
local GROUND_STEP = 1.2 -- ground this much higher or lower than the island is somebody's roof or a hole
local BODY = Vector3.new(3.5, 4.5, 3.5) -- free space a player needs

local g = IslandGame.new("GoldenPhoneService", "📱", GOLD)
local spots: { [string]: Vector3 } = {} -- phone id -> middle of the phone

----------------------------------------------------------------------
-- Places
----------------------------------------------------------------------
local function prober(map: Instance): (Vector3) -> Vector3?
	local ray = RaycastParams.new()
	ray.FilterType = Enum.RaycastFilterType.Include
	ray.FilterDescendantsInstances = { map }
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Include
	overlap.FilterDescendantsInstances = { map }
	overlap.RespectCanCollide = true
	overlap.MaxParts = 1
	return function(at: Vector3): Vector3?
		local hit = workspace:Raycast(at + Vector3.new(0, RAY_ABOVE, 0), Vector3.new(0, -RAY_ABOVE - GROUND_STEP, 0), ray)
		if not hit or hit.Position.Y - at.Y > GROUND_STEP or hit.Material == Enum.Material.CrackedLava then
			return nil
		end
		local body = CFrame.new(hit.Position + Vector3.new(0, 1 + BODY.Y / 2, 0))
		return if #workspace:GetPartBoundsInBox(body, BODY, overlap) == 0 then hit.Position else nil
	end
end

local function place()
	local folder = Instance.new("Configuration")
	folder.Name = "GoldenPhoneSpots"
	local probe = prober(workspace:WaitForChild("Map"))
	local zones = {}
	for _, z in g.call("MapService", "GetZones") or {} do
		zones[z.Id] = z
	end
	for _, island in Plan.Islands do
		local zone = zones[island.Zone]
		for i, s in island.Spots do
			local id = island.Zone .. "_" .. i
			local at = zone and zone.Center + Vector3.new(s[1], 0, s[2])
			local ground = at and Plan.Resolve(at, probe)
			if at and not ground then
				warn("[GoldenPhoneService] no free ground for " .. id)
				ground = at
			end
			if ground then
				spots[id] = ground + Vector3.new(0, Plan.Hover, 0)
				folder:SetAttribute(id, spots[id])
			end
		end
	end
	folder.Parent = ReplicatedStorage
end

----------------------------------------------------------------------
-- Finding
----------------------------------------------------------------------
local function foundOf(data: any): { [string]: boolean }
	if type(data.GoldenPhones) ~= "table" then
		data.GoldenPhones = {}
	end
	return data.GoldenPhones
end

local function collect(player: Player, data: any, id: string)
	local found = foundOf(data)
	found[id] = true
	local zoneId = Plan.ZoneOf[id]
	local income = tonumber(g.call("InfluencerService", "GetIncomePerSecond", player)) or 0
	local cash = math.max(C.CashMin[zoneId], math.floor(income * C.CashSeconds))
	g.call("DataService", "AddCash", player, cash)
	g.call("LevelService", "AddXP", player, C.Fame, "GoldenPhone")

	local count = Plan.Count(found)
	Remotes.Event("GoldenPhoneFound"):FireClient(player, id, cash)
	if count >= Plan.Total and not data.GoldenPhoneSet then
		data.GoldenPhoneSet = true
		-- waits in the Missions tab until claimed, so it can't get lost in the middle of something
		for _, reward in C.SetRewards do
			g.call("MissionService", "AddPending", player, "All golden phones", reward, "GoldenPhones")
		end
		g.notify(player, "ALL GOLDEN PHONES FOUND! Your prizes wait in Missions!")
	end
	g.call("DataService", "QueuePush", player)
end

local function step()
	for _, player in Players:GetPlayers() do
		local _, _, root = g.parts(player)
		if not root then
			continue
		end
		for id, at in spots do
			local d = root.Position - at
			if math.abs(d.Y) > C.ReachY or d.X * d.X + d.Z * d.Z > C.Reach * C.Reach then
				continue
			end
			local data = g.call("DataService", "Get", player)
			if data and not foundOf(data)[id] and g.call("MapService", "CanEnter", player, Plan.ZoneOf[id]) == true then
				collect(player, data, id)
			end
		end
	end
end
GoldenPhoneService._step = step -- for tests/golden_phone_test
GoldenPhoneService._spots = spots

----------------------------------------------------------------------
-- API + lifecycle
----------------------------------------------------------------------
function GoldenPhoneService.DevNext(a: any, b: any): string
	local player: Player = if a == GoldenPhoneService then b else a
	local data = g.call("DataService", "Get", player)
	local char = player.Character
	if not data or not char then
		return "Golden phones: not ready yet"
	end
	local found = foundOf(data)
	for _, island in Plan.Islands do
		for i in island.Spots do
			local id = island.Zone .. "_" .. i
			if not found[id] and spots[id] then
				local hum = char:FindFirstChildOfClass("Humanoid")
				if hum then
					hum.Sit = false
				end
				char:PivotTo(CFrame.new(spots[id]))
				return "Golden phone " .. id
			end
		end
	end
	table.clear(found)
	g.call("DataService", "QueuePush", player)
	return "All golden phones found, starting over"
end

function GoldenPhoneService:Start()
	if not C.Enabled then
		return
	end
	place()
	while true do
		local ok, err = pcall(step)
		if not ok then
			warn("[GoldenPhoneService] step: " .. tostring(err))
		end
		task.wait(TICK)
	end
end

return GoldenPhoneService
