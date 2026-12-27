-- BlackMarketService: event "Mysterious Dealer" (czarny rynek).
-- Co Config.BlackMarket.IntervalMin..Max sekund na mapie pojawia się tajemniczy dealer na
-- Config.BlackMarket.Duration sekund. Sprzedaje kilku konkretnych influencerów za cash.
-- Cena = status influencera (Income $/s) * PriceSeconds * humor dealera (Config.BlackMarketPrice),
-- NIE etykieta rzadkości. Każda oferta ma zapas na serwer + limit na gracza. Wszystko liczy serwer.
--
-- Public API (works with "." and ":" calls):
--   BlackMarketService.ForceVisit(seconds?)  -- dealer pojawia się od razu (dev console)
--   BlackMarketService.IsActive() -> boolean
--   BlackMarketService.GetState(player?) -> state (jak w remote BlackMarketState)
-- Workspace attributes: BlackMarketEndsAt (0 gdy nie ma dealera), BlackMarketNextAt (unix time).
-- Remotes: BlackMarketState (s->c: state, openShop?), BlackMarketBuy (c->s: slot).
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local WorldText = require(ReplicatedStorage.Shared.WorldText)

local BlackMarketService = {}

local CFG = Config.BlackMarket
local PURPLE = Color3.fromRGB(170, 70, 255)
local GOLD = Color3.fromRGB(255, 200, 40)
local COL_ERR = Color3.fromRGB(255, 80, 80)
local COL_OK = Color3.fromRGB(110, 255, 120)
local BUY_RANGE_EXTRA = 14 -- serwer akceptuje zakup do PromptDistance + tyle studów od dealera

type Offer = { Slot: number, Id: string, Price: number, Stock: number, MaxStock: number, Band: number }

local active = false
local endsAt = 0
local nextAt = 0
local mood = 1
local offers: { Offer } = {}
local bought: { [number]: { [number]: number } } = {} -- userId -> slot -> count
local busy: { [Player]: boolean } = {}
local dealerModel: Model? = nil
local dealerPos: Vector3? = nil
local timerLabel: TextLabel? = nil
local visitToken = 0

----------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------
local function tryCall(svcName: string, fnName: string, ...: any): (boolean, ...any)
	local svc = Registry[svcName]
	if type(svc) ~= "table" or type(svc[fnName]) ~= "function" then
		return false, nil
	end
	return pcall(svc[fnName], ...)
end

local function strip(...: any): ...any
	if (...) == BlackMarketService then
		return select(2, ...)
	end
	return ...
end

local function notify(player: Player, text: string, color: Color3?, duration: number?)
	pcall(function()
		Remotes.Event("Notify"):FireClient(player, text, color, duration)
	end)
end

local function announce(text: string, color: Color3?)
	pcall(function()
		Remotes.Event("Announce"):FireAllClients(text, color)
	end)
end

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function fmtTime(sec: number): string
	sec = math.max(0, math.floor(sec))
	return string.format("%d:%02d", sec // 60, sec % 60)
end

local function setAttributes()
	Workspace:SetAttribute("BlackMarketEndsAt", if active then endsAt else 0)
	Workspace:SetAttribute("BlackMarketNextAt", nextAt)
end

local function stateFor(player: Player?): any
	local mine = if player then bought[player.UserId] else nil
	local list = {}
	if active then
		for _, o in offers do
			table.insert(list, {
				Slot = o.Slot,
				Id = o.Id,
				Price = o.Price,
				Stock = o.Stock,
				MaxStock = o.MaxStock,
				Bought = if mine then (mine[o.Slot] or 0) else 0,
			})
		end
	end
	return {
		Active = active,
		EndsAt = if active then endsAt else 0,
		NextAt = nextAt,
		Position = if active then dealerPos else nil,
		Mood = mood,
		PerPlayerLimit = CFG.PerPlayerLimit,
		Offers = list,
	}
end

local function sendState(player: Player, openShop: boolean?)
	pcall(function()
		Remotes.Event("BlackMarketState"):FireClient(player, stateFor(player), openShop == true)
	end)
end

local function broadcast()
	for _, p in Players:GetPlayers() do
		sendState(p, false)
	end
end

----------------------------------------------------------------------
-- Offers (status-based prices)
----------------------------------------------------------------------
local function rollOffers()
	offers = {}
	bought = {}
	mood = CFG.MoodMin + math.random() * (CFG.MoodMax - CFG.MoodMin)
	mood = math.floor(mood * 100 + 0.5) / 100
	local used: { [string]: boolean } = {}
	for bandIndex, band in CFG.Bands do
		if math.random() <= (band.Chance or 1) then
			local pool = {}
			for _, inf in Config.InfluencerList do
				if inf.Income >= band.MinIncome and inf.Income <= band.MaxIncome and not used[inf.Id] then
					table.insert(pool, inf)
				end
			end
			if #pool > 0 then
				local inf = pool[math.random(1, #pool)]
				used[inf.Id] = true
				table.insert(offers, {
					Slot = #offers + 1,
					Id = inf.Id,
					Price = Config.BlackMarketPrice(inf.Id, mood),
					Stock = band.Stock,
					MaxStock = band.Stock,
					Band = bandIndex,
				})
			end
		end
	end
end

----------------------------------------------------------------------
-- Dealer NPC (pure parts, anchored)
----------------------------------------------------------------------
local function part(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	if shape then
		p.Shape = shape
	end
	p.Parent = parent
	return p
end

local function findGround(pos: Vector3, ignore: { Instance }): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	local hit = Workspace:Raycast(pos + Vector3.new(0, 6, 0), Vector3.new(0, -30, 0), params)
	if hit then
		return hit.Position
	end
	return pos
end

local function pickSpawn(): Vector3
	local points = CFG.SpawnPoints
	if type(points) == "table" and #points > 0 then
		local p = points[math.random(1, #points)]
		if typeof(p) == "Vector3" then
			return p
		end
	end
	local ok, p = tryCall("MapService", "GetRandomRoadPoint")
	if ok and typeof(p) == "Vector3" then
		return p
	end
	return Vector3.new(0, 2, 60)
end

local function buildDealer(groundPos: Vector3): Model
	local model = Instance.new("Model")
	model.Name = "BlackMarketDealer"

	local yaw = math.rad(math.random(0, 359))
	local base = CFrame.new(groundPos) * CFrame.Angles(0, yaw, 0)
	local coat = Color3.fromRGB(22, 20, 28)
	local skin = Color3.fromRGB(120, 95, 80)
	local neon = PURPLE

	-- dark rug + neon ring on the ground
	part(model, "Rug", Vector3.new(0.2, 15, 15), base * CFrame.new(0, 0.1, 0) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(30, 10, 40), Enum.Material.Fabric, Enum.PartType.Cylinder)
	local ring = part(model, "Ring", Vector3.new(0.15, 15.6, 15.6), base * CFrame.new(0, 0.05, 0) * CFrame.Angles(0, 0, math.rad(90)), neon, Enum.Material.Neon, Enum.PartType.Cylinder)
	ring.Transparency = 0.35

	-- dealer (blocky, hooded, sunglasses, gold chain)
	local hip = base * CFrame.new(0, 2, 0)
	part(model, "LegL", Vector3.new(0.9, 2, 0.9), hip * CFrame.new(-0.5, -1, 0), coat)
	part(model, "LegR", Vector3.new(0.9, 2, 0.9), hip * CFrame.new(0.5, -1, 0), coat)
	local torso = part(model, "Torso", Vector3.new(2, 2.2, 1.1), hip * CFrame.new(0, 1.1, 0), coat, Enum.Material.Fabric)
	part(model, "CoatTail", Vector3.new(2.1, 1.2, 1.15), hip * CFrame.new(0, -0.4, 0), coat, Enum.Material.Fabric)
	part(model, "ArmL", Vector3.new(0.8, 2, 0.8), hip * CFrame.new(-1.4, 1.1, 0), coat, Enum.Material.Fabric)
	part(model, "ArmR", Vector3.new(0.8, 2, 0.8), hip * CFrame.new(1.4, 1.2, -0.4) * CFrame.Angles(math.rad(-35), 0, 0), coat, Enum.Material.Fabric)
	local head = part(model, "Head", Vector3.new(1.2, 1.2, 1.2), hip * CFrame.new(0, 2.85, 0), skin)
	part(model, "Hood", Vector3.new(1.55, 1.5, 1.45), hip * CFrame.new(0, 3, 0.12), coat, Enum.Material.Fabric)
	part(model, "Shades", Vector3.new(1.05, 0.25, 0.1), hip * CFrame.new(0, 2.95, -0.62), Color3.fromRGB(5, 5, 5), Enum.Material.Glass)
	part(model, "ShadeGlow", Vector3.new(1.06, 0.06, 0.11), hip * CFrame.new(0, 3.05, -0.63), neon, Enum.Material.Neon)
	part(model, "Chain", Vector3.new(1.3, 0.15, 0.08), hip * CFrame.new(0, 1.55, -0.58), GOLD, Enum.Material.Metal)
	part(model, "ChainPendant", Vector3.new(0.35, 0.35, 0.08), hip * CFrame.new(0, 1.35, -0.6), GOLD, Enum.Material.Neon)

	-- open briefcase in the right hand
	local caseCF = hip * CFrame.new(1.4, 1.0, -1.5)
	part(model, "Case", Vector3.new(1.8, 0.3, 1.2), caseCF, Color3.fromRGB(35, 25, 20), Enum.Material.Leather)
	part(model, "CaseLid", Vector3.new(1.8, 1.2, 0.15), caseCF * CFrame.new(0, 0.6, 0.6), Color3.fromRGB(35, 25, 20), Enum.Material.Leather)
	local glow = part(model, "CaseGlow", Vector3.new(1.6, 0.1, 1.0), caseCF * CFrame.new(0, 0.17, 0), neon, Enum.Material.Neon)
	local light = Instance.new("PointLight")
	light.Color = neon
	light.Range = 14
	light.Brightness = 2.5
	light.Parent = glow

	-- smoke under his feet
	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.Color = ColorSequence.new(Color3.fromRGB(90, 40, 140))
	smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2), NumberSequenceKeypoint.new(1, 5) })
	smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 1) })
	smoke.Lifetime = NumberRange.new(2, 3)
	smoke.Rate = 6
	smoke.Speed = NumberRange.new(0.5, 1.5)
	smoke.SpreadAngle = Vector2.new(180, 0)
	smoke.LightEmission = 0.3
	smoke.Parent = ring

	-- billboard with name + real countdown
	local bb = Instance.new("BillboardGui")
	bb.Name = "DealerTag"
	bb.Size = UDim2.fromOffset(240, 70)
	bb.StudsOffset = Vector3.new(0, 3, 0)
	bb.AlwaysOnTop = false
	bb.MaxDistance = 200
	WorldText.Label(bb, WorldText.Priority.Event)
	bb.LightInfluence = 0
	bb.Adornee = head
	bb.Parent = head
	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Size = UDim2.new(1, 0, 0.55, 0)
	title.Font = Enum.Font.FredokaOne
	title.TextScaled = true
	title.Text = "🕶️ BLACK MARKET"
	title.TextColor3 = Color3.fromRGB(220, 170, 255)
	title.TextStrokeTransparency = 0
	title.Parent = bb
	local timer = Instance.new("TextLabel")
	timer.BackgroundTransparency = 1
	timer.Position = UDim2.fromScale(0, 0.55)
	timer.Size = UDim2.new(1, 0, 0.45, 0)
	timer.Font = Enum.Font.GothamBold
	timer.TextScaled = true
	timer.Text = ""
	timer.TextColor3 = Color3.new(1, 1, 1)
	timer.TextStrokeTransparency = 0
	WorldText.Detail(timer, 60)
	timer.Parent = bb
	timerLabel = timer

	-- prompt
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "BlackMarketPrompt"
	prompt.ActionText = "Browse deals"
	prompt.ObjectText = ""
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = CFG.PromptDistance
	prompt.RequiresLineOfSight = false
	prompt.Parent = torso
	prompt.Triggered:Connect(function(player: Player)
		if active then
			sendState(player, true)
		end
	end)

	model.PrimaryPart = torso
	model.Parent = Workspace
	return model
end

----------------------------------------------------------------------
-- Visit lifecycle
----------------------------------------------------------------------
local function despawn(reason: string?)
	if not active then
		return
	end
	active = false
	endsAt = 0
	timerLabel = nil
	if dealerModel then
		dealerModel:Destroy()
		dealerModel = nil
	end
	dealerPos = nil
	offers = {}
	bought = {}
	setAttributes()
	broadcast()
	if reason then
		announce(reason, PURPLE)
	end
end

local function spawnVisit(seconds: number?)
	if active then
		despawn(nil)
	end
	visitToken += 1
	local token = visitToken
	rollOffers()
	if #offers == 0 then
		return
	end
	local ground = findGround(pickSpawn(), {})
	dealerModel = buildDealer(ground)
	dealerPos = ground
	active = true
	local dur = math.clamp(tonumber(seconds) or CFG.Duration, 10, 3600)
	endsAt = now() + dur
	setAttributes()
	broadcast()

	local best = offers[#offers]
	local bestInf = Config.Influencers[best.Id]
	announce(
		string.format(
			"🕶️ A MYSTERIOUS DEALER appeared! Black Market open for %s - he's selling %s and more. Follow the purple beam!",
			fmtTime(dur),
			if bestInf then bestInf.Name else "rare influencers"
		),
		PURPLE
	)

	task.spawn(function()
		while active and token == visitToken do
			local left = endsAt - now()
			if left <= 0 then
				break
			end
			if timerLabel then
				timerLabel.Text = "Leaves in " .. fmtTime(left)
			end
			task.wait(1)
		end
		if token == visitToken then
			despawn("💨 The Mysterious Dealer vanished into the smoke... Black Market closed.")
		end
	end)
end

----------------------------------------------------------------------
-- Purchase (server-authoritative)
----------------------------------------------------------------------
local function nearDealer(player: Player): boolean
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root or not dealerPos then
		return false
	end
	return (root.Position - dealerPos).Magnitude <= CFG.PromptDistance + BUY_RANGE_EXTRA
end

local function onBuy(player: Player, slot: any)
	if busy[player] then
		return
	end
	if not active then
		notify(player, "🕶️ The dealer is gone. Wait for his next visit!", COL_ERR)
		sendState(player, false)
		return
	end
	slot = tonumber(slot)
	if not slot or slot ~= math.floor(slot) then
		return
	end
	local offer: Offer? = nil
	for _, o in offers do
		if o.Slot == slot then
			offer = o
			break
		end
	end
	if not offer then
		return
	end
	local inf = Config.Influencers[offer.Id]
	if not inf then
		return
	end
	if offer.Stock <= 0 then
		notify(player, "❌ " .. inf.Name .. " is SOLD OUT!", COL_ERR)
		sendState(player, false)
		return
	end
	local mine = bought[player.UserId] or {}
	if (mine[slot] or 0) >= CFG.PerPlayerLimit then
		notify(player, "🕶️ \"One per customer, kid.\"", COL_ERR)
		return
	end
	if not nearDealer(player) then
		notify(player, "🕶️ Walk up to the dealer to buy!", COL_ERR)
		return
	end

	busy[player] = true
	local okSpend, spent = tryCall("DataService", "SpendCash", player, offer.Price)
	if not okSpend or not spent then
		busy[player] = nil
		notify(player, "💸 Not enough cash for " .. inf.Name .. "!", COL_ERR)
		return
	end
	-- re-check stock after the (non-yielding) spend; refund if someone was faster
	if offer.Stock <= 0 or not active then
		tryCall("DataService", "AddCash", player, offer.Price)
		busy[player] = nil
		notify(player, "❌ " .. inf.Name .. " just sold out! Cash refunded.", COL_ERR)
		sendState(player, false)
		return
	end
	local okAdd, record, dupe = tryCall("InfluencerService", "AddInfluencer", player, offer.Id, "Normal", { Quiet = true })
	if not okAdd or type(record) ~= "table" then
		tryCall("DataService", "AddCash", player, offer.Price)
		busy[player] = nil
		warn("[BlackMarketService] AddInfluencer failed:", record)
		notify(player, "Purchase failed, cash refunded. Try again!", COL_ERR)
		return
	end
	offer.Stock -= 1
	mine[slot] = (mine[slot] or 0) + 1
	bought[player.UserId] = mine
	busy[player] = nil

	if type(dupe) == "table" and dupe.Duplicate then
		local extra = if dupe.OverflowCash > 0
			then string.format("already MAX ★, +$%s", Config.FormatNumber(dupe.OverflowCash))
			else string.format("DUPLICATE! now %s", Config.StarText(dupe.Stars))
		notify(player, string.format("🕶️ Deal! %s for %s (%s)", inf.Name, "$" .. Config.FormatNumber(offer.Price), extra), COL_OK, 5)
	else
		notify(player, string.format("🕶️ Deal! %s joined your crew for %s.", inf.Name, "$" .. Config.FormatNumber(offer.Price)), COL_OK, 5)
	end
	if offer.Band >= 3 then
		announce(string.format("🕶️ %s bought %s from the Black Market!", player.DisplayName, inf.Name), GOLD)
	end
	broadcast()
end

----------------------------------------------------------------------
-- Public API
----------------------------------------------------------------------
function BlackMarketService.ForceVisit(...: any)
	local seconds = strip(...)
	spawnVisit(tonumber(seconds))
end

function BlackMarketService.IsActive(...: any): boolean
	return active
end

function BlackMarketService.GetState(...: any): any
	local player = strip(...)
	return stateFor(if typeof(player) == "Instance" and player:IsA("Player") then player else nil)
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------
function BlackMarketService:Init()
	setAttributes()
	Remotes.Event("BlackMarketBuy").OnServerEvent:Connect(function(player: Player, slot: any)
		local ok, err = pcall(onBuy, player, slot)
		if not ok then
			busy[player] = nil
			warn("[BlackMarketService] buy error: " .. tostring(err))
		end
	end)
	Players.PlayerAdded:Connect(function(player)
		task.delay(6, function()
			if player.Parent then
				sendState(player, false)
			end
		end)
	end)
	Players.PlayerRemoving:Connect(function(player)
		busy[player] = nil
	end)
end

function BlackMarketService:Start()
	if not CFG.Enabled then
		return
	end
	nextAt = now() + CFG.FirstVisitAfter
	setAttributes()
	while true do
		-- wait for the next visit (also yields while a forced visit is running)
		while now() < nextAt - CFG.WarningBefore or active do
			task.wait(1)
		end
		if #Players:GetPlayers() > 0 then
			pcall(function()
				Remotes.Event("Notify"):FireAllClients("🕶️ Psst... a Mysterious Dealer arrives in " .. CFG.WarningBefore .. " seconds!", PURPLE, 5, true)
			end)
		end
		while now() < nextAt do
			task.wait(0.5)
		end
		if #Players:GetPlayers() > 0 and not active then
			local ok, err = pcall(spawnVisit, nil)
			if not ok then
				warn("[BlackMarketService] visit failed: " .. tostring(err))
			end
		end
		while active do
			task.wait(1)
		end
		nextAt = now() + math.random(CFG.IntervalMin, CFG.IntervalMax)
		setAttributes()
	end
end

return BlackMarketService
