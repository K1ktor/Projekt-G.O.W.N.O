-- RadioService: the server side of the car radio (stations, texts and the clock: Shared/Radio).
--   * car attribute `Radio` = station id or "off": set when a car appears, changed by the driver (remote RadioTune),
--     saved in data.Radio. What a station plays at this moment follows from the server clock, so nothing else is sent.
--   * news for the DJs: what NewsService hears, some seconds later and rarely, as attributes of
--     ReplicatedStorage.RadioState: Fact (part of a sentence), Kind, FactAt (server time), Seq (set last).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Registry = require(script.Parent.Parent.Registry)
local Radio = require(ReplicatedStorage.Shared.Radio)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local RadioService = {}

local TUNE_GAP = 0.15 -- s between two clicks
local DELAY = 14 -- the banner or scene of the event is over by then (NewsService shows it after 12)
local GAP = 25 -- s between two pieces of news
local MAX_AGE = 100
local MAX_QUEUE = 4

local state: Configuration
local tunedAt: { [Player]: number } = {}
local queue: { { At: number, Kind: string, Fact: string } } = {}
local lastFact = -math.huge
local seq = 0

local function dataOf(player: Player): any
	local ds = Registry.DataService
	local data = ds and ds.Get(player)
	return if type(data) == "table" then data else nil
end

local function onTune(player: Player, id: any)
	local now = os.clock()
	if not Radio.Has(id) or now - (tunedAt[player] or -math.huge) < TUNE_GAP or player:GetAttribute("InRace") then
		return
	end
	local vs = Registry.VehicleService
	local model = vs and vs.GetVehicle(player)
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local seat = hum and hum.SeatPart
	if not model or not seat or not seat:IsDescendantOf(model) then
		return
	end
	tunedAt[player] = now
	model:SetAttribute("Radio", id)
	local data = dataOf(player)
	if data then
		data.Radio = id
	end
end

local function onCar(model: Instance)
	local owner = Players:GetPlayerByUserId(tonumber(model:GetAttribute("OwnerUserId")) or 0)
	if owner then
		local data = dataOf(owner)
		model:SetAttribute("Radio", if data and Radio.Has(data.Radio) then data.Radio else Radio.Default)
	end
end

local function onReport(kind: string, player: Player?, vars: { [string]: any }?)
	local v: { [string]: string } = {}
	if player then
		v.p = player.DisplayName
	end
	for k, x in vars or {} do
		v[k] = tostring(x)
	end
	local fact = Radio.Fact(kind, v)
	if fact then
		table.insert(queue, { At = os.clock(), Kind = kind, Fact = fact })
		if #queue > MAX_QUEUE then
			table.remove(queue, 1)
		end
	end
end

local function step()
	local now = os.clock()
	while queue[1] and now - queue[1].At > MAX_AGE do
		table.remove(queue, 1)
	end
	if queue[1] and now - queue[1].At >= DELAY and now - lastFact >= GAP then
		local item = table.remove(queue, 1) :: any
		lastFact = now
		seq += 1
		state:SetAttribute("Fact", item.Fact)
		state:SetAttribute("Kind", item.Kind)
		state:SetAttribute("FactAt", Workspace:GetServerTimeNow())
		state:SetAttribute("Seq", seq)
	end
end

function RadioService:Init()
	state = Instance.new("Configuration")
	state.Name = "RadioState"
	state.Parent = ReplicatedStorage
	Remotes.Event("RadioTune").OnServerEvent:Connect(onTune)
	Players.PlayerRemoving:Connect(function(player)
		tunedAt[player] = nil
	end)
end

function RadioService:Start()
	local folder = Workspace:WaitForChild("Vehicles")
	folder.ChildAdded:Connect(onCar)
	for _, model in folder:GetChildren() do
		onCar(model)
	end
	if Registry.NewsService then
		Registry.NewsService.Listen(onReport)
	end
	while true do
		local ok, err = pcall(step)
		if not ok then
			warn("[RadioService] " .. tostring(err))
		end
		task.wait(1)
	end
end

return RadioService
