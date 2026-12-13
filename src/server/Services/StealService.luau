-- StealService (agent F)
-- Kradzież influencerów: ProximityPrompt "StealPrompt" na modelu influencera -> złodziej niesie
-- model nad głową do własnej bazy. Jedyna autorytatywna tabela: `carried[player]`.
-- Rekord istnieje w dokładnie jednym miejscu: w danych właściciela ALBO w `carried` ALBO w danych złodzieja.
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local StealService = {}

local CARRY_TIMEOUT = 90
local CHECK_INTERVAL = 0.2
local TRIGGER_COOLDOWN = 1
local MAX_STEAL_DISTANCE = 16 -- prompt ma 8, zostawiamy zapas na lag
local NEARBY_NOTIFY_RADIUS = 120
local CARRY_SCALE = 0.6

local RED = Color3.fromRGB(255, 60, 60)
local GREEN = Color3.fromRGB(90, 230, 120)
local ORANGE = Color3.fromRGB(255, 170, 40)

type Carry = {
	Record: { Uid: string, Id: string, Mutation: string },
	OwnerUserId: number,
	OwnerName: string,
	StartedAt: number,
	PrevWalkSpeed: number,
	Visuals: { Instance },
	Connections: { RBXScriptConnection },
}

local carried: { [Player]: Carry } = {}
local busy: { [Player]: boolean } = {} -- trwa obsługa promptu (RemoveInfluencer może yieldować)
local lastTrigger: { [Player]: number } = {}
local leaving: { [Player]: boolean } = {}

local NotifyEvent: RemoteEvent
local AnnounceEvent: RemoteEvent
local StealAlertEvent: RemoteEvent

----------------------------------------------------------------------
-- Pomocnicze
----------------------------------------------------------------------
local function svcCall(svcName: string, fnName: string, ...: any): (boolean, any)
	local svc = Registry[svcName]
	if not svc or type(svc[fnName]) ~= "function" then
		return false, nil
	end
	local ok, res = pcall(svc[fnName], svc, ...)
	if not ok then
		warn(("[StealService] %s.%s failed: %s"):format(svcName, fnName, tostring(res)))
	end
	return ok, res
end

local function notify(player: Player, text: string, color: Color3?, duration: number?)
	if player.Parent == Players then
		NotifyEvent:FireClient(player, text, color, duration)
	end
end

local function getInfo(record: any): (string, any)
	local inf = record and Config.Influencers[record.Id]
	local name = inf and inf.Name or tostring(record and record.Id)
	local rarity = inf and Config.Rarities[inf.Rarity]
	return name, rarity
end

local function displayName(record: any): string
	local name = getInfo(record)
	if record.Mutation and record.Mutation ~= "Normal" then
		return record.Mutation .. " " .. name
	end
	return name
end

local function getHumanoid(player: Player): (Humanoid?, BasePart?, BasePart?)
	local char = player.Character
	if not char then
		return nil, nil, nil
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local head = char:FindFirstChild("Head") :: BasePart?
	return hum, root, head
end

local function isOnline(player: Player?): boolean
	if not player or player.Parent ~= Players or leaving[player] then
		return false
	end
	local ok, data = svcCall("DataService", "Get", player)
	return ok and data ~= nil
end

local function isKnocked(player: Player): boolean
	local ok, res = svcCall("CombatService", "IsKnocked", player)
	if ok and res then
		return true
	end
	local char = player.Character
	if char and (char:GetAttribute("Knocked") or player:GetAttribute("Knocked")) then
		return true
	end
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum and (hum.PlatformStand or hum.Health <= 0) then
		return true
	end
	return false
end

local function ejectFromSeat(hum: Humanoid)
	local seat = hum.SeatPart
	if seat then
		local weld = seat:FindFirstChild("SeatWeld")
		if weld then
			weld:Destroy()
		end
	end
	if hum.Sit then
		hum.Sit = false
		hum.Jump = true
	end
end

local function pushData(player: Player)
	if isOnline(player) then
		svcCall("DataService", "Push", player)
	end
end

----------------------------------------------------------------------
-- Wizualia
----------------------------------------------------------------------
local function buildCarryModel(record: any, head: BasePart, char: Model): Model?
	local ok, model = svcCall("InfluencerService", "BuildInfluencerModel", record.Id, record.Mutation)
	if not ok or typeof(model) ~= "Instance" or not model:IsA("Model") then
		return nil
	end
	model.Name = "CarriedInfluencer"
	-- usuń wszystko, co nie powinno chodzić razem ze złodziejem
	for _, d in model:GetDescendants() do
		if d:IsA("ProximityPrompt") or d:IsA("Humanoid") or d:IsA("Script") or d:IsA("LocalScript") then
			d:Destroy()
		end
	end
	pcall(function()
		model:ScaleTo(CARRY_SCALE)
	end)
	local _, size = model:GetBoundingBox()
	local target = head.CFrame * CFrame.new(0, head.Size.Y / 2 + size.Y / 2 + 0.4, 0)
	model:PivotTo(target)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = false
			d.Massless = true
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
			local w = Instance.new("WeldConstraint")
			w.Part0 = head
			w.Part1 = d
			w.Parent = d
		end
	end
	model.Parent = char
	return model
end

local function buildThiefVisuals(char: Model, head: BasePart, extraHeight: number): { Instance }
	local out = {}
	local hl = Instance.new("Highlight")
	hl.Name = "ThiefHighlight"
	hl.FillColor = RED
	hl.FillTransparency = 0.55
	hl.OutlineColor = Color3.fromRGB(255, 0, 0)
	hl.OutlineTransparency = 0
	hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	hl.Adornee = char
	hl.Parent = char
	table.insert(out, hl)

	local bb = Instance.new("BillboardGui")
	bb.Name = "ThiefBillboard"
	bb.Adornee = head
	bb.Size = UDim2.fromOffset(160, 44)
	bb.StudsOffsetWorldSpace = Vector3.new(0, extraHeight + 2.5, 0)
	bb.AlwaysOnTop = true
	bb.MaxDistance = 250
	bb.LightInfluence = 0
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = "THIEF!"
	label.TextScaled = true
	label.Font = Enum.Font.FredokaOne
	label.TextColor3 = RED
	label.TextStrokeTransparency = 0
	label.TextStrokeColor3 = Color3.new(0, 0, 0)
	label.Parent = bb
	bb.Parent = head
	table.insert(out, bb)
	return out
end

----------------------------------------------------------------------
-- Zakończenie przenoszenia (wspólne dla dostawy i upuszczenia)
----------------------------------------------------------------------
-- Zdejmuje wpis z `carried` (atomowo) i czyści wizualia/prędkość. Zwraca wpis albo nil.
local function takeCarry(player: Player): Carry?
	local c = carried[player]
	if not c then
		return nil
	end
	carried[player] = nil
	player:SetAttribute("CarryingInfluencer", nil)
	for _, conn in c.Connections do
		conn:Disconnect()
	end
	for _, v in c.Visuals do
		if v.Parent then
			v:Destroy()
		end
	end
	local hum = getHumanoid(player)
	if hum and hum.Health > 0 then
		local restore = c.PrevWalkSpeed
		if restore <= Config.Game.StealCarrySpeed then
			restore = Config.Game.NormalWalkSpeed
		end
		hum.WalkSpeed = restore
	end
	return c
end

local function deliver(thief: Player)
	local c = takeCarry(thief)
	if not c then
		return
	end
	local record = c.Record
	local ok = svcCall("InfluencerService", "AddRecord", thief, record)
	if not ok then
		-- awaria dodania: spróbuj oddać właścicielowi, żeby rekord nie zniknął
		local owner = Players:GetPlayerByUserId(c.OwnerUserId)
		if owner and isOnline(owner) then
			svcCall("InfluencerService", "AddRecord", owner, record)
		end
		return
	end

	local _, rarity = getInfo(record)
	local dname = displayName(record)

	local _, tdata = svcCall("DataService", "Get", thief)
	if tdata and tdata.Stats then
		tdata.Stats.Steals = (tdata.Stats.Steals or 0) + 1
	end
	pushData(thief)

	local owner = Players:GetPlayerByUserId(c.OwnerUserId)
	if owner and isOnline(owner) then
		local _, odata = svcCall("DataService", "Get", owner)
		if odata and odata.Stats then
			odata.Stats.TimesRobbed = (odata.Stats.TimesRobbed or 0) + 1
		end
		pushData(owner)
		notify(owner, ("%s stole your %s!"):format(thief.DisplayName, dname), RED, 5)
	end

	notify(thief, ("Stolen! %s is now yours!"):format(dname), GREEN, 4)

	if rarity and rarity.Order >= Config.Game.AnnounceRarityOrder then
		AnnounceEvent:FireAllClients(
			("%s stole %s %s from %s!"):format(thief.DisplayName, string.upper(rarity.Name), dname, c.OwnerName),
			rarity.Color
		)
	end
end

----------------------------------------------------------------------
-- Publiczne API
----------------------------------------------------------------------
function StealService:IsCarrying(player: Player): boolean
	return carried[player] ~= nil
end

function StealService:GetCarried(player: Player): any
	local c = carried[player]
	return c and c.Record or nil
end

-- Upuszczenie: rekord wraca do właściciela (jeśli jest w grze), w przeciwnym razie przepada.
function StealService:Drop(player: Player, reason: string?)
	local c = takeCarry(player)
	if not c then
		return
	end
	local record = c.Record
	local dname = displayName(record)
	local owner = Players:GetPlayerByUserId(c.OwnerUserId)
	if owner and isOnline(owner) then
		svcCall("InfluencerService", "AddRecord", owner, record)
		pushData(owner)
		notify(owner, ("%s is back at your base!"):format(dname), GREEN, 4)
	end
	local msg = if reason == "timeout"
		then ("Too slow! %s ran back home."):format(dname)
		else ("You dropped %s!"):format(dname)
	notify(player, msg, ORANGE, 4)
end

----------------------------------------------------------------------
-- Rozpoczęcie kradzieży
----------------------------------------------------------------------
local function findInfluencerModel(prompt: ProximityPrompt): Model?
	local inst: Instance? = prompt.Parent
	while inst and inst ~= workspace do
		if inst:IsA("Model") and inst:GetAttribute("Uid") ~= nil then
			return inst
		end
		inst = inst.Parent
	end
	return nil
end

local function onPromptTriggered(prompt: ProximityPrompt, thief: Player)
	if prompt.Name ~= "StealPrompt" then
		return
	end
	if busy[thief] or carried[thief] then
		if carried[thief] then
			notify(thief, "You're already carrying someone!", ORANGE, 3)
		end
		return
	end
	local now = os.clock()
	if lastTrigger[thief] and now - lastTrigger[thief] < TRIGGER_COOLDOWN then
		return
	end
	lastTrigger[thief] = now

	local model = findInfluencerModel(prompt)
	if not model then
		return
	end
	local uid = model:GetAttribute("Uid")
	local ownerUserId = model:GetAttribute("OwnerUserId")
	if type(uid) ~= "string" or type(ownerUserId) ~= "number" then
		return
	end
	if ownerUserId == thief.UserId then
		return -- swojego nie kradniemy
	end
	local owner = Players:GetPlayerByUserId(ownerUserId)
	if not owner or not isOnline(owner) then
		return
	end
	if not isOnline(thief) then
		return
	end

	local hum, root, head = getHumanoid(thief)
	if not hum or not root or not head or hum.Health <= 0 then
		return
	end
	if isKnocked(thief) then
		return
	end
	local anchorPart = prompt.Parent
	if anchorPart and anchorPart:IsA("BasePart") then
		if (anchorPart.Position - root.Position).Magnitude > MAX_STEAL_DISTANCE then
			return
		end
	end

	local okPlot, thiefPlot = svcCall("PlotService", "GetPlot", thief)
	if not okPlot or not thiefPlot then
		notify(thief, "You need your own base to steal!", ORANGE, 3)
		return
	end
	local _, locked = svcCall("PlotService", "IsLocked", owner)
	if locked then
		notify(thief, "Base is locked!", RED, 3)
		return
	end
	local _, shielded = svcCall("PlotService", "IsShielded", owner)
	if shielded then
		notify(thief, "Base is shielded!", RED, 3)
		return
	end

	busy[thief] = true
	local okRemove, record = svcCall("InfluencerService", "RemoveInfluencer", owner, uid)
	busy[thief] = nil
	if not okRemove or type(record) ~= "table" then
		return -- ktoś był szybszy / rekord już nie istnieje
	end

	-- Od tej chwili rekord żyje TYLKO w carried[thief]. Jeśli złodziej zniknął w międzyczasie -> zwrot.
	local hum2, root2, head2 = getHumanoid(thief)
	local char = thief.Character
	if not isOnline(thief) or not hum2 or not root2 or not head2 or not char or hum2.Health <= 0 or carried[thief] then
		svcCall("InfluencerService", "AddRecord", owner, record)
		pushData(owner)
		return
	end

	local c: Carry = {
		Record = record,
		OwnerUserId = owner.UserId,
		OwnerName = owner.DisplayName,
		StartedAt = os.clock(),
		PrevWalkSpeed = hum2.WalkSpeed,
		Visuals = {},
		Connections = {},
	}
	carried[thief] = c
	thief:SetAttribute("CarryingInfluencer", record.Id)

	-- wizualia (błąd w wizualiach nie może zgubić rekordu)
	local okVis, err = pcall(function()
		local carryModel = buildCarryModel(record, head2, char)
		local extra = 3
		if carryModel then
			table.insert(c.Visuals, carryModel)
			local _, size = carryModel:GetBoundingBox()
			extra = size.Y + 0.5
		end
		for _, v in buildThiefVisuals(char, head2, extra) do
			table.insert(c.Visuals, v)
		end
	end)
	if not okVis then
		warn("[StealService] visuals failed: " .. tostring(err))
	end

	hum2.WalkSpeed = Config.Game.StealCarrySpeed
	ejectFromSeat(hum2)

	table.insert(
		c.Connections,
		hum2:GetPropertyChangedSignal("Sit"):Connect(function()
			if hum2.Sit and carried[thief] == c then
				task.defer(ejectFromSeat, hum2)
			end
		end)
	)
	table.insert(
		c.Connections,
		hum2.Died:Connect(function()
			StealService:Drop(thief, "death")
		end)
	)
	table.insert(
		c.Connections,
		thief.CharacterRemoving:Connect(function()
			StealService:Drop(thief, "death")
		end)
	)

	-- powiadomienia
	local dname = displayName(record)
	StealAlertEvent:FireClient(owner, thief.DisplayName, dname)
	notify(owner, ("%s is stealing your %s! Stop them!"):format(thief.DisplayName, dname), RED, 5)
	notify(thief, ("You grabbed %s! Run to your base!"):format(dname), GREEN, 4)
	for _, p in Players:GetPlayers() do
		if p ~= thief and p ~= owner then
			local _, pr = getHumanoid(p)
			if pr and (pr.Position - root2.Position).Magnitude <= NEARBY_NOTIFY_RADIUS then
				notify(p, ("%s is stealing %s from %s!"):format(thief.DisplayName, dname, owner.DisplayName), ORANGE, 3)
			end
		end
	end
end

----------------------------------------------------------------------
-- Pętla: dostawa, timeout, utrzymanie prędkości
----------------------------------------------------------------------
local accum = 0
local function onHeartbeat(dt: number)
	accum += dt
	if accum < CHECK_INTERVAL then
		return
	end
	accum = 0
	local now = os.clock()
	for thief, c in carried do
		if thief.Parent ~= Players then
			StealService:Drop(thief, "leave")
			continue
		end
		local hum, root = getHumanoid(thief)
		if not hum or not root or hum.Health <= 0 then
			StealService:Drop(thief, "death")
			continue
		end
		if now - c.StartedAt > CARRY_TIMEOUT then
			StealService:Drop(thief, "timeout")
			continue
		end
		if hum.WalkSpeed > Config.Game.StealCarrySpeed then
			hum.WalkSpeed = Config.Game.StealCarrySpeed
		end
		if hum.Sit then
			ejectFromSeat(hum)
		end
		local ok, inPlot = svcCall("PlotService", "IsInPlot", thief, root.Position)
		if ok and inPlot and carried[thief] == c then
			deliver(thief)
		end
	end
end

----------------------------------------------------------------------
function StealService:Init()
	NotifyEvent = Remotes.Event("Notify")
	AnnounceEvent = Remotes.Event("Announce")
	StealAlertEvent = Remotes.Event("StealAlert")

	ProximityPromptService.PromptTriggered:Connect(function(prompt, player)
		if prompt.Name ~= "StealPrompt" then
			return
		end
		local ok, err = pcall(onPromptTriggered, prompt, player)
		if not ok then
			busy[player] = nil
			warn("[StealService] prompt error: " .. tostring(err))
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		leaving[player] = true
		-- złodziej wychodzi -> zwrot właścicielowi
		StealService:Drop(player, "leave")
		busy[player] = nil
		lastTrigger[player] = nil
		-- właściciel wychodzi: złodziej dalej niesie; przy dostawie zatrzyma, przy upuszczeniu rekord przepada
		task.delay(5, function()
			leaving[player] = nil
		end)
	end)

	game:BindToClose(function()
		for thief in carried do
			StealService:Drop(thief, "shutdown")
		end
	end)
end

function StealService:Start()
	RunService.Heartbeat:Connect(onHeartbeat)
end

-- Allow both StealService.X(player) and StealService:X(player) call styles
for _, name in { "IsCarrying", "GetCarried", "Drop" } do
	local f = (StealService :: any)[name]
	;(StealService :: any)[name] = function(a, ...)
		if a == StealService then
			return f(StealService, ...)
		end
		return f(StealService, a, ...)
	end
end

return StealService
