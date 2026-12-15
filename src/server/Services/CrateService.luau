-- CrateService (agent E)
-- Skrzynki: losowanie (rzadkość / tagi / szczęście / mutacje), kupowanie w sklepie,
-- skrzynki leżące na mapie (podnoszone postacią albo autem), zrzuty z nieba dla EventService.
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local CrateModels = require(ReplicatedStorage.Shared.CrateModels)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local CrateService = {}

----------------------------------------------------------------------
-- Stałe
----------------------------------------------------------------------
local MAP_DESPAWN = 120 -- s, zwykła skrzynka na mapie
local EVENT_DESPAWN = 180 -- s, skrzynka z eventu (zrzut / deszcz)
local CRATE_SIZE = 4
local HITBOX_SIZE = Vector3.new(6, 7, 6)
local HOVER_HEIGHT = 3.2 -- środek skrzynki nad ziemią
local FREE_RADIUS = 15 -- min odległość między skrzynkami
local REEL_LENGTH = 30
local REEL_WIN_INDEX = 25
local BUY_RATE_MAX = 4 -- zakupów
local BUY_RATE_WINDOW = 1 -- na sekundę
local RARE_ORDER = 4 -- od Gold Crate w górę: filar światła
local ANNOUNCE_DELAY = 5.5 -- ogłoszenie po animacji ruletki, żeby nie spoilerować
local PICKUP_SOUND = "rbxasset://sounds/electronicpingshort.wav"

local rng = Random.new()

----------------------------------------------------------------------
-- Stan
----------------------------------------------------------------------
type CrateInfo = {
	Model: Model,
	CrateId: string,
	IsEvent: boolean,
	Landed: boolean,
	Claimed: boolean,
	Position: Vector3, -- pozycja na ziemi
	Tweens: { Tween },
}

local active: { [Model]: CrateInfo } = {}
local buyLog: { [Player]: { number } } = {}
local buyBusy: { [Player]: boolean } = {}
local cratesFolder: Folder
local touchOverlapParams: OverlapParams? = nil
local byRarity: { [string]: { any } } = {}

----------------------------------------------------------------------
-- Pomocnicze
----------------------------------------------------------------------
local function svc(name: string): any
	return Registry[name]
end

-- bezpieczne wywołanie funkcji innego serwisu (kropką, jak w kontrakcie)
local function tryCall(serviceName: string, fnName: string, ...): (boolean, any)
	local s = svc(serviceName)
	if not s or type(s[fnName]) ~= "function" then
		return false, nil
	end
	return pcall(s[fnName], ...)
end

local function notify(player: Player, text: string, color: Color3?, duration: number?)
	Remotes.Event("Notify"):FireClient(player, text, color, duration)
end

local function weightedPick<T>(entries: { { value: T, weight: number } }): T?
	local total = 0
	for _, e in entries do
		if e.weight > 0 then
			total += e.weight
		end
	end
	if total <= 0 then
		return nil
	end
	local r = rng:NextNumber() * total
	for _, e in entries do
		if e.weight > 0 then
			r -= e.weight
			if r <= 0 then
				return e.value
			end
		end
	end
	return entries[#entries].value
end

local function hasTag(inf: any, tags: { string }): boolean
	for _, t in tags do
		if table.find(inf.Tags, t) then
			return true
		end
	end
	return false
end

local function lighten(c: Color3, a: number): Color3
	return c:Lerp(Color3.new(1, 1, 1), a)
end

local function brightness(c: Color3): number
	return 0.299 * c.R + 0.587 * c.G + 0.114 * c.B
end

local function hasLuck(player: Player?): boolean
	if not player then
		return false
	end
	local ok, res = tryCall("MonetizationService", "HasPass", player, "Luck")
	return ok and res == true
end

----------------------------------------------------------------------
-- Losowanie
----------------------------------------------------------------------
local function rollRarity(crate: any, luck: boolean): string
	local entries = {}
	for rarityName, w in crate.Odds do
		local r = Config.Rarities[rarityName]
		if r then
			local weight = w
			if luck and r.Order >= 4 then
				weight *= Config.LuckPassMult
			end
			table.insert(entries, { value = rarityName, weight = weight })
		end
	end
	-- stała kolejność dla deterministycznego losowania z tą samą liczbą
	table.sort(entries, function(a, b)
		return Config.Rarities[a.value].Order < Config.Rarities[b.value].Order
	end)
	return weightedPick(entries) or "Common"
end

local function pickFromPool(pool: { any }, tags: { string }?): any?
	if #pool == 0 then
		return nil
	end
	if tags and #tags > 0 then
		local tagged = {}
		for _, inf in pool do
			if hasTag(inf, tags) then
				table.insert(tagged, inf)
			end
		end
		if #tagged > 0 then
			return tagged[rng:NextInteger(1, #tagged)]
		end
	end
	return pool[rng:NextInteger(1, #pool)]
end

local function pickInfluencer(rarityName: string, tags: { string }?): any
	local found = pickFromPool(byRarity[rarityName] or {}, tags)
	if found then
		return found
	end
	-- rzadkość pusta: schodzimy w dół, potem (awaryjnie) w górę
	local order = Config.Rarities[rarityName] and Config.Rarities[rarityName].Order or 1
	for i = order - 1, 1, -1 do
		found = pickFromPool(byRarity[Config.RarityList[i]] or {}, tags)
		if found then
			return found
		end
	end
	for i = order + 1, #Config.RarityList do
		found = pickFromPool(byRarity[Config.RarityList[i]] or {}, tags)
		if found then
			return found
		end
	end
	return Config.InfluencerList[1]
end

local function rollMutation(crate: any): string
	local boost = crate.MutationBoost or 1
	local entries = {}
	for _, m in Config.Mutations do
		local w = m.Weight
		if m.Name ~= "Normal" then
			w *= boost
		elseif crate.NoNormalMutation then
			continue
		end
		table.insert(entries, { value = m.Name, weight = w })
	end
	return weightedPick(entries) or "Normal"
end

local function roll(crateId: string, player: Player?, luckOverride: boolean?): (string?, string?)
	local crate = Config.Crates[crateId]
	if not crate then
		return nil, nil
	end
	local luck = if luckOverride ~= nil then luckOverride else hasLuck(player)
	local rarity = rollRarity(crate, luck)
	local inf = pickInfluencer(rarity, crate.Tags)
	return inf.Id, rollMutation(crate)
end

----------------------------------------------------------------------
-- Otwieranie
----------------------------------------------------------------------
local function openCrate(player: Player, crateId: string, free: boolean?): any?
	if typeof(player) ~= "Instance" or not player:IsA("Player") or player.Parent ~= Players then
		return nil
	end
	local crate = Config.Crates[crateId]
	if not crate then
		return nil
	end
	local ds = svc("DataService")
	local data = ds and ds.Get(player)
	if not data then
		return nil
	end

	local luck = hasLuck(player)
	local infId, mutation = roll(crateId, player, luck)
	if not infId then
		return nil
	end

	data.Stats = data.Stats or {}
	data.Stats.CratesOpened = (data.Stats.CratesOpened or 0) + 1

	local is = svc("InfluencerService")
	local ok, record = false, nil
	if is and is.AddInfluencer then
		ok, record = pcall(is.AddInfluencer, player, infId, mutation)
	end
	if not ok or not record then
		warn("[CrateService] AddInfluencer failed:", record)
		data.Stats.CratesOpened -= 1
		if not free and crate.Price > 0 and not crate.RobuxProduct then
			tryCall("DataService", "AddCash", player, crate.Price) -- zwrot
		end
		notify(player, "Crate opening failed, try again!", Color3.fromRGB(255, 80, 80))
		return nil
	end

	-- ruletka: 30 id, wygrany na pozycji 25
	local reelIds = table.create(REEL_LENGTH)
	for i = 1, REEL_LENGTH do
		if i == REEL_WIN_INDEX then
			reelIds[i] = infId
		else
			reelIds[i] = (roll(crateId, player, luck)) or infId
		end
	end

	-- szablon modelu do animacji otwierania u klienta (klient klonuje i animuje lokalnie)
	pcall(function()
		local isv = svc("InfluencerService")
		if not (isv and isv.BuildInfluencerModel) then
			return
		end
		local folder = ReplicatedStorage:FindFirstChild("CrateReveals")
		if not folder then
			folder = Instance.new("Folder")
			folder.Name = "CrateReveals"
			folder.Parent = ReplicatedStorage
		end
		local m = isv.BuildInfluencerModel(infId, record.Mutation or mutation)
		for _, d in m:GetDescendants() do
			if d:IsA("ProximityPrompt") or d:IsA("Script") then
				d:Destroy()
			end
		end
		m.Name = tostring(record.Uid)
		m.Parent = folder
		Debris:AddItem(m, 30)
	end)

	Remotes.Event("CrateOpened"):FireClient(player, crateId, {
		Uid = record.Uid,
		Id = record.Id or infId,
		Mutation = record.Mutation or mutation,
	}, reelIds)

	tryCall("DataService", "Push", player)

	local inf = Config.Influencers[infId]
	local rarity = inf and Config.Rarities[inf.Rarity]
	if inf and rarity and rarity.Order >= Config.Game.AnnounceRarityOrder then
		local mutText = if mutation and mutation ~= "Normal" then mutation .. " " else ""
		local text = string.format(
			"%s pulled %s %s%s from %s!",
			player.Name,
			string.upper(rarity.Name),
			mutText,
			inf.Name,
			crate.Name
		)
		local color = rarity.Color
		if rarity.Name == "Secret" then
			color = Color3.fromRGB(255, 0, 255) -- czarny baner byłby nieczytelny
		end
		task.delay(ANNOUNCE_DELAY, function()
			Remotes.Event("Announce"):FireAllClients(text, color)
		end)
	end

	return record
end

local function onBuyCrate(player: Player, crateId: any)
	-- rate limit
	local now = os.clock()
	local log = buyLog[player]
	if not log then
		log = {}
		buyLog[player] = log
	end
	while #log > 0 and now - log[1] > BUY_RATE_WINDOW do
		table.remove(log, 1)
	end
	if #log >= BUY_RATE_MAX then
		return
	end
	table.insert(log, now)

	if type(crateId) ~= "string" or #crateId == 0 or #crateId > 64 then
		return
	end
	if buyBusy[player] then
		return
	end
	local crate = Config.Crates[crateId]
	if not crate then
		return
	end
	if crate.RobuxProduct then
		notify(player, crate.Name .. " is available in the Store (Robux).", Color3.fromRGB(255, 230, 0))
		return
	end
	if type(crate.Price) ~= "number" or crate.Price < 0 then
		return
	end
	local ds = svc("DataService")
	local pdata = ds and ds.Get(player)
	if not pdata then
		return
	end
	local needRebirths = crate.RequiresRebirths or 0
	if (tonumber(pdata.Rebirths) or 0) < needRebirths then
		notify(player, string.format("%s unlocks at Rebirth %d!", crate.Name, needRebirths), Color3.fromRGB(255, 80, 80))
		return
	end
	buyBusy[player] = true
	local okSpend, spent = pcall(ds.SpendCash, player, crate.Price)
	if not okSpend or not spent then
		buyBusy[player] = nil
		notify(player, "Not enough cash for " .. crate.Name .. "!", Color3.fromRGB(255, 80, 80))
		return
	end
	openCrate(player, crateId, false)
	buyBusy[player] = nil
end

----------------------------------------------------------------------
-- Model skrzynki na mapie
----------------------------------------------------------------------
local function groundAt(pos: Vector3): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude: { Instance } = { cratesFolder }
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(exclude, p.Character)
		end
	end
	params.FilterDescendantsInstances = exclude
	params.IgnoreWater = true
	local result = workspace:Raycast(pos + Vector3.new(0, 25, 0), Vector3.new(0, -80, 0), params)
	if result then
		return result.Position
	end
	return pos
end

local function makePart(props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	for k, v in props do
		(p :: any)[k] = v
	end
	return p
end

local function crateMaterial(crateId: string): Enum.Material
	if crateId == "cardboard" then
		return Enum.Material.Wood
	elseif crateId == "silver" or crateId == "gold" then
		return Enum.Material.Metal
	elseif crateId == "diamond" then
		return Enum.Material.Glass
	elseif crateId == "bedrock" then
		return Enum.Material.Slate
	elseif crateId == "galaxy" or crateId == "void" then
		return Enum.Material.Foil
	end
	return Enum.Material.SmoothPlastic
end

local function buildCrateModel(crate: any, isEvent: boolean): (Model, Part, Part, Motor6D, Part)
	local model = Instance.new("Model")
	model.Name = "MapCrate_" .. crate.Id
	model:SetAttribute("CrateId", crate.Id)
	model:SetAttribute("IsEvent", isEvent)

	local trimColor = lighten(crate.Color, 0.35)
	if brightness(crate.Color) < 0.15 then
		trimColor = Color3.fromRGB(170, 90, 255) -- ciemne skrzynki: fioletowy neon
	end

	-- Root = niewidzialny hitbox (zakotwiczony, buja się w górę/dół)
	local root = makePart({
		Name = "Root",
		Size = HITBOX_SIZE,
		Transparency = 1,
		Anchored = true,
		CanTouch = true,
	})
	root.Parent = model
	model.PrimaryPart = root

	-- Box = widoczna skrzynka (obraca się przez Motor6D)
	local box = makePart({
		Name = "Box",
		Size = Vector3.new(CRATE_SIZE, CRATE_SIZE, CRATE_SIZE),
		Color = crate.Color,
		Material = crateMaterial(crate.Id),
		Anchored = false,
		Massless = true,
		Reflectance = if crate.Id == "diamond" or crate.Id == "gold" then 0.15 else 0,
	})
	if crate.Id == "diamond" then
		box.Transparency = 0.2
	end
	box.CFrame = root.CFrame
	box.Parent = model

	local motor = Instance.new("Motor6D")
	motor.Name = "Spin"
	motor.Part0 = root
	motor.Part1 = box
	motor.C0 = CFrame.new()
	motor.C1 = CFrame.new()
	motor.Parent = root

	-- prawdziwy model 3D skrzynki (CrateModels), przyspawany do obracającego się Box
	box.Transparency = 1
	local visual = CrateModels.Build(crate.Id, CRATE_SIZE)
	visual.Name = "Visual"
	visual:PivotTo(box.CFrame * CFrame.new(0, -CRATE_SIZE / 2, 0))
	CrateModels.WeldTo(visual, box)
	visual.Parent = model

	-- światło
	local light = Instance.new("PointLight")
	light.Color = trimColor
	light.Range = 12
	light.Brightness = 1.2
	light.Shadows = false
	light.Parent = box

	-- nazwa nad skrzynką
	local bb = Instance.new("BillboardGui")
	bb.Name = "Label"
	bb.Size = UDim2.fromOffset(220, 60)
	bb.StudsOffset = Vector3.new(0, 4.2, 0)
	bb.MaxDistance = 180
	bb.LightInfluence = 0
	bb.AlwaysOnTop = false
	bb.Parent = root

	local nameLbl = Instance.new("TextLabel")
	nameLbl.BackgroundTransparency = 1
	nameLbl.Size = UDim2.fromScale(1, 0.62)
	nameLbl.Font = Enum.Font.FredokaOne
	nameLbl.TextScaled = true
	nameLbl.Text = crate.Name
	nameLbl.TextColor3 = if brightness(crate.Color) < 0.15 then trimColor else crate.Color
	nameLbl.Parent = bb
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Color = if brightness(nameLbl.TextColor3) > 0.25 then Color3.new(0, 0, 0) else Color3.new(1, 1, 1)
	stroke.Parent = nameLbl

	local subLbl = Instance.new("TextLabel")
	subLbl.BackgroundTransparency = 1
	subLbl.Position = UDim2.fromScale(0, 0.62)
	subLbl.Size = UDim2.fromScale(1, 0.38)
	subLbl.Font = Enum.Font.GothamBold
	subLbl.TextScaled = true
	subLbl.Text = if isEvent then "SUPPLY DROP - FREE!" else "FREE - touch to open!"
	subLbl.TextColor3 = Color3.new(1, 1, 1)
	subLbl.Parent = bb
	local stroke2 = Instance.new("UIStroke")
	stroke2.Thickness = 1.5
	stroke2.Color = Color3.new(0, 0, 0)
	stroke2.Parent = subLbl

	-- iskry dla rzadszych
	if crate.Order >= RARE_ORDER or isEvent then
		local sparkles = Instance.new("ParticleEmitter")
		sparkles.Name = "Sparkles"
		sparkles.Color = ColorSequence.new(trimColor)
		sparkles.LightEmission = 1
		sparkles.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.35),
			NumberSequenceKeypoint.new(1, 0),
		})
		sparkles.Lifetime = NumberRange.new(0.8, 1.4)
		sparkles.Speed = NumberRange.new(1.5, 3)
		sparkles.SpreadAngle = Vector2.new(180, 180)
		sparkles.Rate = 8
		sparkles.Parent = box
	end

	-- krąg na ziemi (zakotwiczony, nie buja się) - nośnik filaru światła
	local ring = makePart({
		Name = "GroundRing",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.2, 7, 7),
		Color = trimColor,
		Material = Enum.Material.Neon,
		Transparency = 0.45,
		Anchored = true,
	})
	ring.Parent = model

	return model, root, box, motor, ring
end

local function addBeacon(ring: Part, color: Color3, height: number, width: number)
	local a0 = Instance.new("Attachment")
	a0.Name = "BeamBottom"
	a0.Parent = ring
	local a1 = Instance.new("Attachment")
	a1.Name = "BeamTop"
	a1.Parent = ring
	-- cylinder leży wzdłuż osi X części -> lokalne X = świat Y po obrocie
	a1.Position = Vector3.new(height, 0, 0)

	local beam = Instance.new("Beam")
	beam.Name = "Pillar"
	beam.Attachment0 = a0
	beam.Attachment1 = a1
	beam.FaceCamera = true
	beam.LightEmission = 1
	beam.LightInfluence = 0
	beam.Width0 = width
	beam.Width1 = width * 0.4
	beam.Segments = 1
	beam.Color = ColorSequence.new(color)
	beam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(1, 1),
	})
	beam.Parent = ring
end

local function startIdleAnimation(info: CrateInfo, root: Part, motor: Motor6D)
	local base = root.CFrame
	local bob = TweenService:Create(
		root,
		TweenInfo.new(1.4, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ CFrame = base + Vector3.new(0, 0.8, 0) }
	)
	-- kostka jest symetryczna co 90°, więc restart 0°->90° wygląda jak ciągły obrót
	motor.C0 = CFrame.new()
	local spin = TweenService:Create(
		motor,
		TweenInfo.new(1.6, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1, false),
		{ C0 = CFrame.Angles(0, math.pi / 2, 0) }
	)
	bob:Play()
	spin:Play()
	table.insert(info.Tweens, bob)
	table.insert(info.Tweens, spin)
end

local function stopTweens(info: CrateInfo)
	for _, tw in info.Tweens do
		tw:Cancel()
	end
	table.clear(info.Tweens)
end

----------------------------------------------------------------------
-- Efekty
----------------------------------------------------------------------
local function pickupEffect(position: Vector3, color: Color3)
	local holder = makePart({
		Name = "CratePickupFX",
		Size = Vector3.new(1, 1, 1),
		Transparency = 1,
		Anchored = true,
		Position = position,
	})
	holder.Parent = workspace

	local shell = makePart({
		Name = "Burst",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(1, 1, 1),
		Color = color,
		Material = Enum.Material.Neon,
		Transparency = 0.2,
		Anchored = true,
		Position = position,
	})
	shell.Parent = holder
	TweenService:Create(shell, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(12, 12, 12),
		Transparency = 1,
	}):Play()

	local att = Instance.new("Attachment")
	att.Parent = holder
	local pe = Instance.new("ParticleEmitter")
	pe.Color = ColorSequence.new(color, Color3.new(1, 1, 1))
	pe.LightEmission = 1
	pe.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.6),
		NumberSequenceKeypoint.new(1, 0),
	})
	pe.Lifetime = NumberRange.new(0.6, 1.1)
	pe.Speed = NumberRange.new(14, 26)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Acceleration = Vector3.new(0, -25, 0)
	pe.Rate = 0
	pe.Parent = att
	pe:Emit(45)

	local snd = Instance.new("Sound")
	snd.SoundId = PICKUP_SOUND
	snd.Volume = 0.8
	snd.RollOffMaxDistance = 120
	snd.Parent = holder
	snd:Play()

	Debris:AddItem(holder, 2)
end

local function landingEffect(position: Vector3, color: Color3)
	local wave = makePart({
		Name = "Shockwave",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.3, 2, 2),
		Color = color,
		Material = Enum.Material.Neon,
		Transparency = 0.1,
		Anchored = true,
		CFrame = CFrame.new(position + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, 0, math.pi / 2),
	})
	wave.Parent = workspace
	TweenService:Create(wave, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.3, 26, 26),
		Transparency = 1,
	}):Play()
	Debris:AddItem(wave, 1)

	local att = Instance.new("Attachment")
	att.Parent = workspace.Terrain
	att.WorldPosition = position
	local dust = Instance.new("ParticleEmitter")
	dust.Color = ColorSequence.new(Color3.fromRGB(220, 220, 220))
	dust.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.5),
		NumberSequenceKeypoint.new(1, 3),
	})
	dust.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.3),
		NumberSequenceKeypoint.new(1, 1),
	})
	dust.Lifetime = NumberRange.new(0.6, 1)
	dust.Speed = NumberRange.new(10, 18)
	dust.SpreadAngle = Vector2.new(10, 180)
	dust.EmissionDirection = Enum.NormalId.Top
	dust.Rate = 0
	dust.Parent = att
	dust:Emit(30)
	Debris:AddItem(att, 1.5)
end

local function fadeAndDestroy(info: CrateInfo)
	stopTweens(info)
	local model = info.Model
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d.Transparency < 1 then
			TweenService:Create(d, TweenInfo.new(0.5), { Transparency = 1 }):Play()
		elseif d:IsA("BillboardGui") or d:IsA("Beam") or d:IsA("PointLight") or d:IsA("ParticleEmitter") then
			(d :: any).Enabled = false
		end
	end
	Debris:AddItem(model, 0.6)
end

----------------------------------------------------------------------
-- Podnoszenie
----------------------------------------------------------------------
local function playerFromHit(hit: BasePart): Player?
	-- postać
	local node: Instance? = hit
	while node and node ~= workspace do
		if node:IsA("Model") then
			local p = Players:GetPlayerFromCharacter(node)
			if p then
				local hum = node:FindFirstChildOfClass("Humanoid")
				if hum and hum.Health > 0 then
					return p
				end
				return nil
			end
			-- pojazd: model z OwnerUserId (pomijamy działki i NPC influencerów)
			local ownerId = node:GetAttribute("OwnerUserId")
			if ownerId ~= nil and node:GetAttribute("InfluencerId") == nil and node:GetAttribute("Index") == nil then
				if node:GetAttribute("VehicleId") ~= nil or node:FindFirstChildWhichIsA("VehicleSeat", true) then
					local uid = tonumber(ownerId)
					local owner = if uid then Players:GetPlayerByUserId(uid) else nil
					if owner and owner.Parent == Players then
						local char = owner.Character
						local hum = char and char:FindFirstChildOfClass("Humanoid")
						if hum and hum.Health > 0 then
							return owner
						end
					end
					return nil
				end
			end
		end
		node = node.Parent
	end
	return nil
end

local function onCrateTouched(info: CrateInfo, hit: BasePart)
	if info.Claimed or not info.Landed then
		return
	end
	local player = playerFromHit(hit)
	if not player then
		return
	end
	local ds = svc("DataService")
	if not ds or not ds.Get(player) then
		return
	end
	info.Claimed = true
	active[info.Model] = nil

	local crate = Config.Crates[info.CrateId]
	local root = info.Model.PrimaryPart
	pickupEffect(if root then root.Position else info.Position, crate and crate.Color or Color3.new(1, 1, 1))
	fadeAndDestroy(info)

	task.spawn(openCrate, player, info.CrateId, true)
end

local function checkOverlap(info: CrateInfo)
	if info.Claimed or not info.Landed then
		return
	end
	local root = info.Model.PrimaryPart
	if not root or not root.Parent then
		return
	end
	if not touchOverlapParams then
		local op = OverlapParams.new()
		op.FilterType = Enum.RaycastFilterType.Exclude
		op.FilterDescendantsInstances = { cratesFolder }
		op.MaxParts = 20
		touchOverlapParams = op
	end
	local parts = workspace:GetPartsInPart(root, touchOverlapParams)
	for _, part in parts do
		onCrateTouched(info, part)
		if info.Claimed then
			break
		end
	end
end

----------------------------------------------------------------------
-- Spawn
----------------------------------------------------------------------
local function isFree(pos: Vector3): boolean
	for _, info in active do
		if (info.Position - pos).Magnitude < FREE_RADIUS then
			return false
		end
	end
	return true
end

local function findSpawnPoint(): Vector3?
	local ok, points = tryCall("MapService", "GetCrateSpawnPoints")
	if ok and type(points) == "table" and #points > 0 then
		for _ = 1, 12 do
			local p = points[rng:NextInteger(1, #points)]
			if typeof(p) == "CFrame" then
				p = p.Position
			end
			if typeof(p) == "Vector3" and isFree(p) then
				return p
			end
		end
		return nil
	end
	local ok2, p = tryCall("MapService", "GetRandomRoadPoint")
	if ok2 and typeof(p) == "Vector3" and isFree(p) then
		return p
	end
	-- awaryjnie (pusta mapa): losowo wokół środka
	local fallback = Vector3.new(rng:NextNumber(-250, 250), 0, rng:NextNumber(-250, 250))
	return if isFree(fallback) then fallback else nil
end

local function pickMapCrateId(): string
	local entries = {}
	for _, c in Config.CrateList do
		if (c.MapSpawnWeight or 0) > 0 and not c.RobuxProduct then
			table.insert(entries, { value = c.Id, weight = c.MapSpawnWeight :: number })
		end
	end
	return weightedPick(entries) or "cardboard"
end

local function spawnCrate(crateId: string, position: Vector3, isEvent: boolean, fromSky: boolean): Model?
	local crate = Config.Crates[crateId]
	if not crate then
		return nil
	end
	local ground = groundAt(position)
	local model, root, _box, motor, ring = buildCrateModel(crate, isEvent)
	local restCF = CFrame.new(ground + Vector3.new(0, HOVER_HEIGHT, 0)) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
	local startCF = if fromSky then restCF + Vector3.new(0, 180, 0) else restCF - Vector3.new(0, 4, 0)
	-- The model is built around the world origin. Move EVERY part (incl. the unanchored box + neon
	-- trims that hang on joints) to the start position before parenting: otherwise clients briefly
	-- render the glowing box/trims at (0,0,0) - the "glowing squares popping out of the map centre".
	model:PivotTo(startCF)
	ring.CFrame = CFrame.new(ground + Vector3.new(0, 0.12, 0)) * CFrame.Angles(0, 0, math.pi / 2)

	local trimColor = lighten(crate.Color, 0.35)
	if brightness(crate.Color) < 0.15 then
		trimColor = Color3.fromRGB(170, 90, 255)
	end
	if fromSky then
		addBeacon(ring, trimColor, 160, 4)
	elseif crate.Order >= RARE_ORDER then
		addBeacon(ring, trimColor, 70, 2.5)
	end

	local info: CrateInfo = {
		Model = model,
		CrateId = crateId,
		IsEvent = isEvent,
		Landed = false,
		Claimed = false,
		Position = ground,
		Tweens = {},
	}

	root.CFrame = startCF
	model.Parent = cratesFolder
	active[model] = info

	root.Touched:Connect(function(hit)
		onCrateTouched(info, hit)
	end)
	model.Destroying:Connect(function()
		info.Claimed = true
		stopTweens(info)
		active[model] = nil
	end)

	task.spawn(function()
		local tw
		if fromSky then
			tw = TweenService:Create(root, TweenInfo.new(2.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = restCF })
		else
			tw = TweenService:Create(root, TweenInfo.new(0.6, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { CFrame = restCF })
		end
		table.insert(info.Tweens, tw)
		tw:Play()
		tw.Completed:Wait()
		if info.Claimed or model.Parent == nil then
			return
		end
		table.clear(info.Tweens)
		if fromSky then
			landingEffect(ground, trimColor)
		end
		info.Landed = true
		startIdleAnimation(info, root, motor)
		checkOverlap(info)
	end)

	task.delay(if isEvent then EVENT_DESPAWN else MAP_DESPAWN, function()
		if not info.Claimed and model.Parent then
			info.Claimed = true
			active[model] = nil
			fadeAndDestroy(info)
		end
	end)

	return model
end

local function countMapCrates(): number
	local n = 0
	for _, info in active do
		if not info.IsEvent then
			n += 1
		end
	end
	return n
end

----------------------------------------------------------------------
-- Publiczne API (działa zarówno z kropką, jak i z dwukropkiem)
----------------------------------------------------------------------
function CrateService.OpenCrate(a: any, b: any, c: any, d: any): any?
	if a == CrateService then
		return openCrate(b, c, d)
	end
	return openCrate(a, b, c)
end

function CrateService.Roll(a: any, b: any, c: any): (string?, string?)
	if a == CrateService then
		return roll(b, c)
	end
	return roll(a, b)
end

-- position podana: skrzynka spada z nieba z filarem światła (eventy).
-- position = nil: zwykły spawn w wolnym punkcie mapy (też liczony jako event, poza limitem).
function CrateService.SpawnMapCrate(a: any, b: any, c: any): Model?
	local crateId, position = a, b
	if a == CrateService then
		crateId, position = b, c
	end
	if type(crateId) ~= "string" or not Config.Crates[crateId] then
		warn("[CrateService] SpawnMapCrate: unknown crate", crateId)
		return nil
	end
	if typeof(position) == "CFrame" then
		position = position.Position
	end
	if typeof(position) == "Vector3" then
		return spawnCrate(crateId, position, true, true)
	end
	local p = findSpawnPoint()
	if not p then
		return nil
	end
	return spawnCrate(crateId, p, true, false)
end

function CrateService.GetActiveCrates(): { Model }
	local out = {}
	for m in active do
		table.insert(out, m)
	end
	return out
end

----------------------------------------------------------------------
-- Cykl życia
----------------------------------------------------------------------
function CrateService:Init()
	for _, inf in Config.InfluencerList do
		byRarity[inf.Rarity] = byRarity[inf.Rarity] or {}
		table.insert(byRarity[inf.Rarity], inf)
	end

	cratesFolder = workspace:FindFirstChild("MapCrates") :: Folder
	if not cratesFolder then
		cratesFolder = Instance.new("Folder")
		cratesFolder.Name = "MapCrates"
		cratesFolder.Parent = workspace
	end

	Remotes.Event("BuyCrate").OnServerEvent:Connect(function(player, crateId)
		local ok, err = pcall(onBuyCrate, player, crateId)
		if not ok then
			warn("[CrateService] BuyCrate error:", err)
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		buyLog[player] = nil
		buyBusy[player] = nil
	end)
end

function CrateService:Start()
	task.wait(2) -- pozwól MapService zbudować mapę
	-- na start rozsyp kilka skrzynek od razu
	for _ = 1, math.min(5, Config.Game.MapCrateMax) do
		local p = findSpawnPoint()
		if p then
			spawnCrate(pickMapCrateId(), p, false, false)
		end
	end

	-- niezawodne wykrywanie kolizji również dla szybkich aut i graczy stojących w miejscu lądowania
	task.spawn(function()
		while true do
			task.wait(0.12)
			for _, info in active do
				if info.Landed and not info.Claimed then
					pcall(checkOverlap, info)
				end
			end
		end
	end)

	while true do
		task.wait(Config.Game.MapCrateRespawn)
		if countMapCrates() < Config.Game.MapCrateMax then
			local ok, err = pcall(function()
				local p = findSpawnPoint()
				if p then
					spawnCrate(pickMapCrateId(), p, false, false)
				end
			end)
			if not ok then
				warn("[CrateService] spawn error:", err)
			end
		end
	end
end

return CrateService
