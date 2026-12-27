-- StealService (agent F)
-- Kradzież influencerów: ProximityPrompt "StealPrompt" na modelu influencera -> złodziej niesie
-- model nad głową do własnej bazy. Jedyna autorytatywna tabela: `carried[player]`.
-- Rekord istnieje w dokładnie jednym miejscu: w danych właściciela ALBO w `carried` ALBO na pace auta złodzieja
-- (VehicleService cargo) ALBO jako leżący loot (`pickups`) ALBO w danych nowego właściciela.
-- Śmierć złodzieja: łup zabójcy wraca do jego bazy, łup z innych baz leży na ziemi dla zabójcy (LOOT_LIFETIME s).
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local WorldText = require(ReplicatedStorage.Shared.WorldText)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local StealService = {}

local CARRY_TIMEOUT = 90
local CHECK_INTERVAL = 0.2
local TRIGGER_COOLDOWN = 1
local MAX_STEAL_DISTANCE = 16 -- prompt ma 8, zostawiamy zapas na lag
local NEARBY_NOTIFY_RADIUS = 120
local CARRY_SCALE = 0.6
local LOOT_LIFETIME = 30 -- sekundy; nieodebrany loot wraca do właściciela
local CARGO_TIMEOUT = 240 -- łup na pace dłużej niż tyle -> wraca do właścicieli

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
		name = record.Mutation .. " " .. name
	end
	local stars = Config.StarsFromCopies(record.Copies)
	if stars > 1 then
		name ..= " " .. stars .. "★"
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
	local ok, model = svcCall("InfluencerService", "BuildInfluencerModel", record.Id, record.Mutation, { includeSet = false })
	if not ok or typeof(model) ~= "Instance" or not model:IsA("Model") then
		return nil
	end
	model.Name = "CarriedInfluencer"
	-- usuń wszystko, co nie powinno chodzić razem ze złodziejem
	for _, d in model:GetDescendants() do
		if d:IsA("ProximityPrompt") or d:IsA("Humanoid") or d:IsA("Script") or d:IsA("LocalScript") or d:IsA("JointInstance") or d:IsA("WeldConstraint") then
			d:Destroy()
		end
	end
	pcall(function()
		model:ScaleTo(CARRY_SCALE)
	end)
	-- pivot modelu jest na stopach (y=0), więc kładziemy stopy tuż nad głową złodzieja
	local target = head.CFrame * CFrame.new(0, head.Size.Y / 2 + 0.35, 0)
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

-- także FusionService: własny influencer niesiony do maszyny
StealService.BuildCarryModel = buildCarryModel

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
	bb.MaxDistance = 200
	WorldText.Label(bb, WorldText.Priority.Alert)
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
		local okSpeed, bonus = svcCall("PlotService", "GetSpeedBonus", player)
		local walkBonus = if okSpeed and type(bonus) == "number" then bonus else 0
		hum.WalkSpeed = Config.Game.NormalWalkSpeed + walkBonus
	end
	return c
end

----------------------------------------------------------------------
-- Łup w drodze: Item = { Record, OwnerUserId, OwnerName }
-- Rekord żyje w dokładnie jednym miejscu: dane właściciela, carried[thief],
-- paka auta złodzieja (VehicleService cargo), leżący loot (pickups) albo dane nowego właściciela.
----------------------------------------------------------------------
type Item = { Record: { Uid: string, Id: string, Mutation: string }, OwnerUserId: number, OwnerName: string }
type Pickup = { Item: Item, Model: Model?, Killer: Player, ExpiresAt: number }

local pickups: { [string]: Pickup } = {} -- [uid]
local cargoSince: { [Player]: number } = {} -- kiedy złodziej załadował pierwszy łup na pakę
local lastCompensation: { [number]: number } = {} -- [ownerUserId] = os.clock()

local pickupFolder: Folder? = nil

local function getCargo(player: Player): { Item }
	local ok, res = svcCall("VehicleService", "GetCargo", player)
	if ok and type(res) == "table" then
		return res
	end
	return {}
end

local function getVehicle(player: Player): Model?
	local ok, v = svcCall("VehicleService", "GetVehicle", player)
	if ok and typeof(v) == "Instance" and v:IsA("Model") then
		return v
	end
	return nil
end

local function vehiclePosition(vehicle: Model): Vector3
	local pp = vehicle.PrimaryPart
	return if pp then pp.Position else vehicle:GetPivot().Position
end

local function isSeatedIn(player: Player, vehicle: Model?): boolean
	if not vehicle then
		return false
	end
	local hum = getHumanoid(player)
	local seat = hum and hum.SeatPart
	return seat ~= nil and seat:IsDescendantOf(vehicle)
end

local function itemFromCarry(c: Carry): Item
	return { Record = c.Record, OwnerUserId = c.OwnerUserId, OwnerName = c.OwnerName }
end

-- Wkłada rekord prosto do danych gracza (używane przy wychodzeniu właściciela, gdy serwisy już sprzątają).
local function putIntoData(data: any, record: any)
	if type(data) ~= "table" or type(record) ~= "table" then
		return
	end
	data.Influencers = data.Influencers or {}
	local uid = record.Uid
	if type(uid) ~= "string" or data.Influencers[uid] then
		uid = game:GetService("HttpService"):GenerateGUID(false)
	end
	-- Copies zostają; ewentualny duplikat scali DataService przy następnym wczytaniu (reconcile)
	data.Influencers[uid] = { Uid = uid, Id = record.Id, Mutation = record.Mutation or "Normal", Copies = record.Copies }
end

-- Zwrot do bazy właściciela. Właściciel offline nie powinien się zdarzyć (patrz onOwnerRemoving).
local function returnToOwner(item: Item, quiet: boolean?)
	local owner = Players:GetPlayerByUserId(item.OwnerUserId)
	if owner and isOnline(owner) then
		svcCall("InfluencerService", "AddRecord", owner, item.Record)
		pushData(owner)
		if not quiet then
			notify(owner, ("%s is back at your base!"):format(displayName(item.Record)), GREEN, 4)
		end
		return true
	end
	-- Jeśli właściciel właśnie wychodzi, ale DataService jeszcze nie zapisał sesji -> włóż prosto do danych
	if owner then
		local okData, odata = svcCall("DataService", "Get", owner)
		if okData and type(odata) == "table" then
			putIntoData(odata, item.Record)
			return true
		end
	end
	warn("[StealService] owner offline, record lost: " .. tostring(item.Record.Id))
	return false
end

-- Okradziony naprawdę stracił influencera: statystyka, tarcza, rekompensata.
local function finalizeLoss(item: Item, newOwner: Player, how: string)
	local dname = displayName(item.Record)
	local owner = Players:GetPlayerByUserId(item.OwnerUserId)
	if not owner or not isOnline(owner) then
		return
	end
	local _, odata = svcCall("DataService", "Get", owner)
	local comp = 0
	if odata then
		odata.Stats = odata.Stats or {}
		odata.Stats.TimesRobbed = (odata.Stats.TimesRobbed or 0) + 1
		local shield = Config.Game.StealVictimShield or 0
		if shield > 0 then
			odata.ShieldUntil = math.max(tonumber(odata.ShieldUntil) or 0, os.time() + shield)
		end
		local now = os.clock()
		local cooldown = Config.Game.StealCompensationCooldown or 0
		local last = lastCompensation[owner.UserId]
		if not last or now - last >= cooldown then
			local _, inc = svcCall("InfluencerService", "GetRecordIncome", item.Record)
			comp = math.floor((tonumber(inc) or 0) * (Config.Game.StealCompensationSeconds or 0))
			if comp > 0 then
				lastCompensation[owner.UserId] = now
				svcCall("DataService", "AddCash", owner, comp)
			end
		end
	end
	pushData(owner)
	local msg = if how == "loot"
		then ("%s took your %s as loot!"):format(newOwner.DisplayName, dname)
		else ("%s stole your %s!"):format(newOwner.DisplayName, dname)
	if comp > 0 then
		msg ..= (" Insurance paid $%s."):format(Config.FormatNumber(comp))
	end
	local shield = Config.Game.StealVictimShield or 0
	if shield > 0 then
		msg ..= (" Base shielded for %ds."):format(shield)
	end
	notify(owner, msg, RED, 6)
end

----------------------------------------------------------------------
-- Leżący loot (po śmierci złodzieja)
----------------------------------------------------------------------
local function removePickup(uid: string): Pickup?
	local p = pickups[uid]
	if not p then
		return nil
	end
	pickups[uid] = nil
	if p.Model and p.Model.Parent then
		p.Model:Destroy()
	end
	return p
end

local function lootGroundPos(target: Vector3): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local excl: { Instance } = {}
	if pickupFolder then
		table.insert(excl, pickupFolder)
	end
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(excl, p.Character)
		end
	end
	params.FilterDescendantsInstances = excl
	params.IgnoreWater = true
	local hit = workspace:Raycast(target + Vector3.new(0, 4, 0), Vector3.new(0, -40, 0), params)
	if hit then
		return hit.Position
	end
	return target - Vector3.new(0, 2.5, 0)
end

local function spawnPickup(item: Item, position: Vector3, killer: Player, index: number)
	local uid = item.Record.Uid
	removePickup(uid)
	local p: Pickup = { Item = item, Model = nil, Killer = killer, ExpiresAt = os.clock() + LOOT_LIFETIME }
	pickups[uid] = p

	local ok, err = pcall(function()
		local _, model = svcCall("InfluencerService", "BuildInfluencerModel", item.Record.Id, item.Record.Mutation, { includeSet = false, Copies = item.Record.Copies })
		if typeof(model) ~= "Instance" or not model:IsA("Model") then
			return
		end
		model.Name = "DroppedInfluencer"
		for _, d in model:GetDescendants() do
			if d:IsA("ProximityPrompt") or d:IsA("Script") or d:IsA("LocalScript") then
				d:Destroy()
			elseif d:IsA("BasePart") then
				d.Anchored = true
				d.Massless = true
				d.CanCollide = false
				d.CanTouch = false
				d.CanQuery = false
			end
		end
		pcall(function()
			model:ScaleTo(0.8)
		end)
		local angle = index * 2.4
		local offset = Vector3.new(math.cos(angle) * 3, 0, math.sin(angle) * 3)
		local ground = lootGroundPos(position + offset)
		model:PivotTo(CFrame.new(ground))
		model:SetAttribute("LootUid", uid)
		model:SetAttribute("KillerUserId", killer.UserId)

		local anchor = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart")
		if anchor then
			local prompt = Instance.new("ProximityPrompt")
			prompt.Name = "LootPrompt"
			prompt.ActionText = "Take loot"
			prompt.ObjectText = displayName(item.Record)
			prompt.HoldDuration = 0.5
			prompt.MaxActivationDistance = 10
			prompt.RequiresLineOfSight = false
			prompt.KeyboardKeyCode = Enum.KeyCode.E
			prompt.Parent = anchor

			local bb = Instance.new("BillboardGui")
			bb.Size = UDim2.fromOffset(200, 40)
			bb.StudsOffsetWorldSpace = Vector3.new(0, 4, 0)
			bb.AlwaysOnTop = true
			bb.MaxDistance = 120
			WorldText.Label(bb, WorldText.Priority.Event)
			bb.LightInfluence = 0
			local label = Instance.new("TextLabel")
			label.Size = UDim2.fromScale(1, 1)
			label.BackgroundTransparency = 1
			label.TextScaled = true
			label.Font = Enum.Font.FredokaOne
			label.TextColor3 = Color3.fromRGB(255, 215, 0)
			label.TextStrokeTransparency = 0
			label.Text = ("💰 LOOT for %s"):format(killer.DisplayName)
			label.Parent = bb
			bb.Parent = anchor

			local light = Instance.new("PointLight")
			light.Color = Color3.fromRGB(255, 215, 0)
			light.Range = 10
			light.Brightness = 2
			light.Parent = anchor
		end
		model.Parent = pickupFolder
		p.Model = model
	end)
	if not ok then
		warn("[StealService] loot visual failed: " .. tostring(err))
	end
end

-- crew mates (and people who just split up) can't rob each other, not even with loot grabbed earlier
local function areCrew(player: Player, ownerUserId: number): boolean
	local ok, crew = svcCall("CoopService", "AreProtected", player.UserId, ownerUserId)
	return ok and crew == true
end

local function claimPickup(uid: string, player: Player)
	local p = pickups[uid]
	if not p then
		return
	end
	if not isOnline(player) then
		return
	end
	local hum, root = getHumanoid(player)
	if not hum or not root or hum.Health <= 0 or isKnocked(player) then
		return
	end
	if p.Model and p.Model.Parent then
		if (p.Model:GetPivot().Position - root.Position).Magnitude > 18 then
			return
		end
	end
	if p.Killer ~= player then
		notify(player, ("This loot belongs to %s!"):format(p.Killer.DisplayName), ORANGE, 3)
		return
	end
	if carried[player] then
		notify(player, "Drop what you're carrying first!", ORANGE, 3)
		return
	end
	removePickup(uid)
	if areCrew(player, p.Item.OwnerUserId) then
		returnToOwner(p.Item)
		return
	end
	local ok, added = svcCall("InfluencerService", "AddRecord", player, p.Item.Record)
	if not ok or not added then
		returnToOwner(p.Item)
		return
	end
	local _, pdata = svcCall("DataService", "Get", player)
	if pdata and pdata.Stats then
		pdata.Stats.Steals = (pdata.Stats.Steals or 0) + 1
	end
	pushData(player)
	notify(player, ("Looted %s! It's yours now."):format(displayName(p.Item.Record)), GREEN, 4)
	finalizeLoss(p.Item, player, "loot")
end

-- Rozstrzyga los łupu złodzieja, który zginął / upuścił.
-- killer: łup zabójcy wraca do jego bazy, łup z innych baz leży na ziemi dla zabójcy.
-- bez zabójcy: wszystko wraca do właścicieli.
local function settle(items: { Item }, killer: Player?, position: Vector3?)
	local i = 0
	for _, item in items do
		if type(item) ~= "table" or type(item.Record) ~= "table" then
			continue
		end
		if killer and isOnline(killer) and position and item.OwnerUserId ~= killer.UserId and not areCrew(killer, item.OwnerUserId) then
			i += 1
			spawnPickup(item, position, killer, i)
		else
			returnToOwner(item)
		end
	end
	if killer and i > 0 then
		notify(killer, ("%d influencer(s) dropped! Grab your loot (E) within %ds."):format(i, LOOT_LIFETIME), GREEN, 5)
	end
end

local function unloadAllCargo(player: Player): { Item }
	cargoSince[player] = nil
	local ok, items = svcCall("VehicleService", "UnloadCargo", player)
	if ok and type(items) == "table" then
		return items
	end
	return {}
end

----------------------------------------------------------------------
-- Dostawa
----------------------------------------------------------------------
local function deliverItem(thief: Player, item: Item): boolean
	if areCrew(thief, item.OwnerUserId) then
		returnToOwner(item)
		return false
	end
	local ok, added = svcCall("InfluencerService", "AddRecord", thief, item.Record)
	if not ok or not added then
		returnToOwner(item)
		return false
	end
	local _, tdata = svcCall("DataService", "Get", thief)
	if tdata and tdata.Stats then
		tdata.Stats.Steals = (tdata.Stats.Steals or 0) + 1
	end
	finalizeLoss(item, thief, "steal")
	svcCall("NewsService", "Steal", thief, item.Record.Id) -- joke headline on the hub screens

	local _, rarity = getInfo(item.Record)
	if rarity and rarity.Order >= Config.Game.AnnounceRarityOrder then
		AnnounceEvent:FireAllClients(
			("%s stole %s %s from %s!"):format(thief.DisplayName, string.upper(rarity.Name), displayName(item.Record), item.OwnerName),
			rarity.Color
		)
	end
	return true
end

local function deliver(thief: Player)
	local c = takeCarry(thief)
	if not c then
		return
	end
	local item = itemFromCarry(c)
	if deliverItem(thief, item) then
		pushData(thief)
		notify(thief, ("Stolen! %s is now yours!"):format(displayName(item.Record)), GREEN, 4)
	end
end

local function deliverCargo(thief: Player)
	local items = unloadAllCargo(thief)
	local n = 0
	for _, item in items do
		if type(item) == "table" and type(item.Record) == "table" and deliverItem(thief, item) then
			n += 1
		end
	end
	if n > 0 then
		pushData(thief)
		notify(thief, ("Delivered %d stolen influencer(s) from your truck!"):format(n), GREEN, 5)
	end
end

----------------------------------------------------------------------
-- Publiczne API
----------------------------------------------------------------------
-- Złodziej = niesie łup w rękach albo siedzi w swoim aucie z łupem na pace.
function StealService:IsCarrying(player: Player): boolean
	if carried[player] ~= nil then
		return true
	end
	if cargoSince[player] and #getCargo(player) > 0 then
		return isSeatedIn(player, getVehicle(player))
	end
	return false
end

function StealService:GetCarried(player: Player): any
	local c = carried[player]
	return c and c.Record or nil
end

-- Upuszczenie łupu z rąk (i z paki, jeśli siedzi w aucie).
-- killer: patrz settle(). Bez zabójcy wszystko wraca do właścicieli.
function StealService:Drop(player: Player, reason: string?, killer: Player?)
	if killer ~= nil and (typeof(killer) ~= "Instance" or not killer:IsA("Player") or killer == player) then
		killer = nil
	end
	local items: { Item } = {}
	local _, root = getHumanoid(player)
	local position = root and root.Position
	local c = takeCarry(player)
	if c then
		table.insert(items, itemFromCarry(c))
	end
	local vehicle = getVehicle(player)
	if vehicle and (reason == "leave" or reason == "shutdown" or isSeatedIn(player, vehicle)) then
		position = position or vehiclePosition(vehicle)
		for _, item in unloadAllCargo(player) do
			table.insert(items, item)
		end
	end
	if #items == 0 then
		return
	end
	settle(items, killer, position)
	local msg = if reason == "timeout"
		then "Too slow! Your loot ran back home."
		elseif killer then ("%s took you out! You dropped your loot."):format(killer.DisplayName)
		else "You dropped your loot!"
	notify(player, msg, ORANGE, 4)
end

----------------------------------------------------------------------
-- Paka auta (kontrakt z VehicleService)
----------------------------------------------------------------------
local function onCargoLoadRequested(player: Player)
	local c = carried[player]
	if not c then
		notify(player, "Steal an influencer first, then load it here!", ORANGE, 3)
		return
	end
	local okCap, cap = svcCall("VehicleService", "GetCargoCapacity", player)
	cap = (okCap and tonumber(cap)) or 0
	if cap <= 0 then
		notify(player, "This car has no cargo space!", ORANGE, 3)
		return
	end
	if #getCargo(player) >= cap then
		notify(player, ("Cargo full (%d/%d)! Drive home to deliver."):format(cap, cap), ORANGE, 3)
		return
	end
	local taken = takeCarry(player)
	if not taken then
		return
	end
	local item = itemFromCarry(taken)
	local okLoad, loaded = svcCall("VehicleService", "LoadCargo", player, item)
	if not okLoad or not loaded then
		returnToOwner(item)
		notify(player, "Loading failed, the influencer ran home.", ORANGE, 3)
		return
	end
	cargoSince[player] = cargoSince[player] or os.clock()
	notify(
		player,
		("Loaded %s (%d/%d). Steal more or drive home!"):format(displayName(item.Record), #getCargo(player), cap),
		GREEN,
		4
	)
end

local function onCargoEjected(player: Player, items: any, reason: any, position: any)
	if type(items) ~= "table" or #items == 0 then
		return
	end
	if #getCargo(player) == 0 then
		cargoSince[player] = nil
	end
	local killer = nil
	if reason == "driver_died" then
		local ok, k = svcCall("CombatService", "GetLastAttacker", player)
		if ok and typeof(k) == "Instance" and k:IsA("Player") and k ~= player then
			killer = k
		end
	end
	settle(items, killer, if typeof(position) == "Vector3" then position else nil)
end

----------------------------------------------------------------------
-- Okradziony wychodzi z gry: wszystko, co jest jego, wraca do jego danych przed zapisem.
----------------------------------------------------------------------
local function onOwnerRemoving(owner: Player, data: any)
	local uid = owner.UserId
	for thief, c in carried do
		if c.OwnerUserId == uid then
			local taken = takeCarry(thief)
			if taken then
				putIntoData(data, taken.Record)
				notify(thief, ("%s left the game, %s went home."):format(taken.OwnerName, displayName(taken.Record)), ORANGE, 4)
			end
		end
	end
	local checkedThieves: { [Player]: boolean } = {}
	local function restoreCargoFrom(thief: Player)
		if thief == owner or checkedThieves[thief] then
			return
		end
		checkedThieves[thief] = true
		for _, item in getCargo(thief) do
			if type(item) == "table" and item.OwnerUserId == uid and type(item.Record) == "table" then
				local ok, removed = svcCall("VehicleService", "RemoveCargo", thief, item.Record.Uid)
				if ok and removed then
					putIntoData(data, item.Record)
				end
			end
		end
	end
	for _, thief in Players:GetPlayers() do
		restoreCargoFrom(thief)
	end
	for thief in cargoSince do
		restoreCargoFrom(thief)
	end
	for puid, p in pickups do
		if p.Item.OwnerUserId == uid then
			removePickup(puid)
			putIntoData(data, p.Item.Record)
		end
	end
	local now = os.clock()
	local cooldown = Config.Game.StealCompensationCooldown or 0
	for k, t in lastCompensation do
		if now - t >= cooldown then
			lastCompensation[k] = nil
		end
	end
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
	if thief:GetAttribute("CarryingSwellCrate") ~= nil then
		notify(thief, "Your hands are full with the Swelling Crate!", ORANGE, 3)
		return
	end
	local now = os.clock()
	if lastTrigger[thief] and now - lastTrigger[thief] < TRIGGER_COOLDOWN then
		return
	end
	lastTrigger[thief] = now

	local model = findInfluencerModel(prompt)
	if not model or not model:IsDescendantOf(workspace) then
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
	if model:GetAttribute("Favorite") == true then
		notify(thief, "That influencer is protected, it can't be stolen!", ORANGE, 3)
		return
	end
	if areCrew(thief, ownerUserId) then
		notify(thief, "That's your crew! You can't steal from them.", ORANGE, 3)
		return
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
	local anchorPos: Vector3? = nil
	local promptParent = prompt.Parent
	if promptParent then
		if promptParent:IsA("BasePart") then
			anchorPos = promptParent.Position
		elseif promptParent:IsA("Attachment") then
			anchorPos = promptParent.WorldPosition
		end
	end
	if not anchorPos then
		anchorPos = model:GetPivot().Position
	end
	if (anchorPos - root.Position).Magnitude > MAX_STEAL_DISTANCE then
		return
	end

	local okPlot, thiefPlot = svcCall("PlotService", "GetPlot", thief)
	if not okPlot or not thiefPlot then
		notify(thief, "You need your own base to steal!", ORANGE, 3)
		return
	end
	-- influencers on a Crew Stage stand in the host's base: its lock and shield cover them too
	local okBase, baseOwner = svcCall("CoopService", "GetBaseOwner", owner, model)
	if not okBase or typeof(baseOwner) ~= "Instance" then
		baseOwner = owner
	end
	local _, locked = svcCall("PlotService", "IsLocked", baseOwner)
	if locked then
		notify(thief, "Base is locked!", RED, 3)
		return
	end
	local _, shielded = svcCall("PlotService", "IsShielded", owner)
	local _, baseShielded = svcCall("PlotService", "IsShielded", baseOwner)
	if shielded or baseShielded then
		notify(thief, "Base is shielded!", RED, 3)
		return
	end

	busy[thief] = true
	local _, fav = svcCall("InfluencerService", "IsProtected", owner, uid)
	if fav == true then
		busy[thief] = nil
		notify(thief, "That influencer is protected, it can't be stolen!", ORANGE, 3)
		return
	end
	local okRemove, record = svcCall("InfluencerService", "RemoveInfluencer", owner, uid)
	busy[thief] = nil
	if not okRemove or type(record) ~= "table" then
		return -- ktoś był szybszy / rekord już nie istnieje
	end

	-- Od tej chwili rekord żyje TYLKO w carried[thief]. Jeśli złodziej zniknął w międzyczasie -> zwrot.
	local hum2, root2, head2 = getHumanoid(thief)
	local char = thief.Character
	if not isOnline(thief) or not hum2 or not root2 or not head2 or not char or hum2.Health <= 0 or isKnocked(thief) or carried[thief] then
		svcCall("InfluencerService", "AddRecord", owner, record)
		pushData(owner)
		return
	end

	svcCall("MountService", "Dismount", thief) -- before the speed: a rider's client keeps setting its own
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
			local _, killer = svcCall("CombatService", "GetLastAttacker", thief)
			if typeof(killer) ~= "Instance" or not killer:IsA("Player") then
				killer = nil
			end
			StealService:Drop(thief, "death", killer)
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
	StealAlertEvent:FireClient(owner, thief.DisplayName, dname, thief.UserId)
	notify(owner, ("%s is stealing your %s! Stop them!"):format(thief.DisplayName, dname), RED, 5)
	svcCall("CoopService", "OnTheft", baseOwner, owner, thief, dname)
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
-- Pętla: dostawa, timeouty, utrzymanie prędkości, wygasanie lootu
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
		if not hum or not root then
			StealService:Drop(thief, "death")
			continue
		end
		if hum.Health <= 0 then
			continue -- Died handler rozstrzyga (z zabójcą)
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
		local ok, inPlot = svcCall("PlotService", "IsHome", thief, root.Position)
		if ok and inPlot and carried[thief] == c then
			deliver(thief)
		end
	end
	-- paka: dostawa autem do własnej bazy / timeout
	for thief, since in cargoSince do
		if thief.Parent ~= Players then
			cargoSince[thief] = nil
			continue
		end
		local cargo = getCargo(thief)
		if #cargo == 0 then
			cargoSince[thief] = nil
			continue
		end
		local vehicle = getVehicle(thief)
		if not vehicle then
			continue
		end
		if now - since > CARGO_TIMEOUT then
			settle(unloadAllCargo(thief), nil, nil)
			notify(thief, "Too slow! Your cargo escaped back home.", ORANGE, 4)
			continue
		end
		local ok, inPlot = svcCall("PlotService", "IsHome", thief, vehiclePosition(vehicle))
		if ok and inPlot then
			deliverCargo(thief)
		end
	end
	-- loot: wygasa albo zabójca wyszedł -> wraca do właściciela
	for uid, p in pickups do
		if now > p.ExpiresAt or p.Killer.Parent ~= Players then
			removePickup(uid)
			returnToOwner(p.Item)
		end
	end
end

----------------------------------------------------------------------
function StealService:Init()
	NotifyEvent = Remotes.Event("Notify")
	AnnounceEvent = Remotes.Event("Announce")
	StealAlertEvent = Remotes.Event("StealAlert")

	local folder = Instance.new("Folder")
	folder.Name = "StolenLoot"
	folder.Parent = workspace
	pickupFolder = folder

	ProximityPromptService.PromptTriggered:Connect(function(prompt, player)
		if prompt.Name == "LootPrompt" then
			local model = prompt:FindFirstAncestorWhichIsA("Model")
			local uid = model and model:GetAttribute("LootUid")
			if type(uid) == "string" then
				local ok, err = pcall(claimPickup, uid, player)
				if not ok then
					warn("[StealService] loot error: " .. tostring(err))
				end
			end
			return
		end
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
		-- złodziej wychodzi -> łup z rąk i z paki wraca do właścicieli
		StealService:Drop(player, "leave")
		busy[player] = nil
		lastTrigger[player] = nil
		cargoSince[player] = nil
		task.delay(5, function()
			leaving[player] = nil
		end)
	end)

	game:BindToClose(function()
		for thief in carried do
			StealService:Drop(thief, "shutdown")
		end
		for thief in cargoSince do
			settle(unloadAllCargo(thief), nil, nil)
		end
		for uid, p in pickups do
			removePickup(uid)
			returnToOwner(p.Item, true)
		end
	end)
end

function StealService:Start()
	RunService.Heartbeat:Connect(onHeartbeat)

	-- właściciel wychodzi: jego rekordy w drodze wracają do jego danych przed zapisem
	local ds = Registry.DataService
	if ds and type(ds.Removing) == "table" and ds.Removing.Connect then
		ds.Removing:Connect(function(player, data)
			local ok, err = pcall(onOwnerRemoving, player, data)
			if not ok then
				warn("[StealService] owner removing error: " .. tostring(err))
			end
		end)
	end

	-- paka auta (bez API w VehicleService po prostu nie ma paki)
	local vs = Registry.VehicleService
	if vs then
		if type(vs.CargoLoadRequested) == "table" and vs.CargoLoadRequested.Connect then
			vs.CargoLoadRequested:Connect(function(player)
				local ok, err = pcall(onCargoLoadRequested, player)
				if not ok then
					warn("[StealService] cargo load error: " .. tostring(err))
				end
			end)
		end
		if type(vs.CargoEjected) == "table" and vs.CargoEjected.Connect then
			vs.CargoEjected:Connect(function(player, items, reason, position)
				local ok, err = pcall(onCargoEjected, player, items, reason, position)
				if not ok then
					warn("[StealService] cargo eject error: " .. tostring(err))
				end
			end)
		end
	end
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
