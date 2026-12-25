-- InfluencerService (agent D)
-- Dochód z influencerów, modele NPC na slotach działki, zbieranie kasy i sprzedaż.
-- Publiczne funkcje działają zarówno jako InfluencerService.X(...) jak i InfluencerService:X(...).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local ModelLibrary = require(ReplicatedStorage.Shared.Models.ModelLibrary)
local Retinue = require(ReplicatedStorage.Shared.Retinue)
local Closet = require(ReplicatedStorage.Shared.Closet)

local InfluencerService = {}

type Record = { Uid: string, Id: string, Mutation: string, Copies: number? }

local DEFAULT_SKIN = Color3.fromRGB(255, 205, 160)
local SELL_SECONDS = 60
local SELL_MIN = 10
local SELL_COOLDOWN = 0.3
local PUSH_INTERVAL = 1
local GREEN = Color3.fromRGB(90, 230, 120)

local MUTATIONS: { [string]: any } = {}
for _, m in Config.Mutations do
	MUTATIONS[m.Name] = m
end

-- stan
local plotModels: { [Player]: { [string]: { Model: Model, Slot: number, Key: string, Tweens: { Tween } } } } = {}
local lastPush: { [Player]: number } = {}
local pushQueued: { [Player]: boolean } = {}
local lastSell: { [Player]: number } = {}
local sellBusy: { [Player]: boolean } = {}
local lastFav: { [Player]: number } = {}

-- animowane elementy (słabe klucze – zniszczone instancje znikają same)
local rainbowItems: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local liveLabels: { [Instance]: { Views: number, Rate: number, Rec: TextLabel?, ViewsLabel: TextLabel } } =
	setmetatable({}, { __mode = "k" }) :: any
-- maszyna do fuzji (FusionService): kto chwilowo zszedł ze stojaka i czy właściciel ma maszynę
local fusion: { [Player]: { Enabled: boolean, Away: { [string]: boolean } } } = {}
local animParts: { [Model]: { Bob: { BasePart }, Arm: BasePart? } } = setmetatable({}, { __mode = "k" }) :: any

local NotifyEvent: RemoteEvent? = nil

----------------------------------------------------------------------
-- Pomocnicze
----------------------------------------------------------------------
-- pozwala wołać zarówno kropką jak i dwukropkiem
local function strip(...: any): ...any
	if (...) == InfluencerService then
		return select(2, ...)
	end
	return ...
end

-- Woła funkcję innego serwisu niezależnie od tego, czy zdefiniowano ją kropką, czy dwukropkiem.
-- expected = liczba argumentów bez self.
local function svcCall(svcName: string, fnName: string, expected: number, ...: any): (boolean, any)
	local svc = Registry[svcName]
	if not svc then
		return false, nil
	end
	local fn = svc[fnName]
	if type(fn) ~= "function" then
		return false, nil
	end
	local useSelf = true
	local okInfo, nparams, variadic = pcall(debug.info, fn, "a")
	if okInfo and type(nparams) == "number" then
		if nparams == expected and not (variadic and nparams == 0) then
			useSelf = false
		elseif nparams == 0 and variadic then
			useSelf = true
		elseif nparams < expected then
			useSelf = false
		end
	end
	local ok, res
	if useSelf then
		ok, res = pcall(fn, svc, ...)
	else
		ok, res = pcall(fn, ...)
	end
	if not ok then
		warn(("[InfluencerService] %s.%s failed: %s"):format(svcName, fnName, tostring(res)))
	end
	return ok, res
end

local function getData(player: Player): any
	local ok, data = svcCall("DataService", "Get", 1, player)
	if ok and type(data) == "table" then
		return data
	end
	return nil
end

local function notify(player: Player, text: string, color: Color3?)
	if NotifyEvent and player.Parent then
		NotifyEvent:FireClient(player, text, color, 3)
	end
end

local function push(player: Player)
	if not player.Parent then
		return
	end
	lastPush[player] = os.clock()
	pushQueued[player] = nil
	svcCall("DataService", "Push", 1, player)
end

local function pushThrottled(player: Player)
	local now = os.clock()
	local last = lastPush[player] or 0
	if now - last >= PUSH_INTERVAL then
		push(player)
	elseif not pushQueued[player] then
		pushQueued[player] = true
		task.delay(PUSH_INTERVAL - (now - last), function()
			if pushQueued[player] then
				push(player)
			end
		end)
	end
end

local function mutationOf(name: string?): any
	return MUTATIONS[name or "Normal"] or MUTATIONS.Normal
end

local function toHex(c: Color3): string
	return c:ToHex()
end

local function darken(c: Color3, f: number): Color3
	return Color3.new(c.R * f, c.G * f, c.B * f)
end

local function hashString(s: string): number
	local h = 7
	for i = 1, #s do
		h = (h * 31 + string.byte(s, i)) % 1000003
	end
	return h
end

----------------------------------------------------------------------
-- Matematyka dochodu
----------------------------------------------------------------------
function InfluencerService.GetRecordIncome(...: any): number
	local record = strip(...)
	if type(record) ~= "table" then
		return 0
	end
	local inf = Config.Influencers[record.Id]
	if not inf then
		return 0
	end
	return inf.Income * mutationOf(record.Mutation).Mult * Config.StarMult(record.Copies)
end

local function getSlotCount(player: Player): number
	local ok, n = svcCall("PlotService", "GetSlotCount", 1, player)
	if ok and type(n) == "number" then
		return n
	end
	return Config.Game.BaseSlots
end

local function sortedRecords(data: any): { Record }
	local out = {}
	if type(data) ~= "table" or type(data.Influencers) ~= "table" then
		return out
	end
	for _, rec in data.Influencers do
		if type(rec) == "table" and Config.Influencers[rec.Id] then
			table.insert(out, rec)
		end
	end
	table.sort(out, function(a, b)
		local ia, ib = InfluencerService.GetRecordIncome(a), InfluencerService.GetRecordIncome(b)
		if ia ~= ib then
			return ia > ib
		end
		return tostring(a.Uid) < tostring(b.Uid)
	end)
	return out
end

-- pierwsze N (N = liczba slotów) najlepszych – reszta "w magazynie"
function InfluencerService.GetPlaced(...: any): { Record }
	local player = strip(...)
	local data = getData(player)
	if not data then
		return {}
	end
	local all = sortedRecords(data)
	local n = getSlotCount(player)
	local out = {}
	for i = 1, math.min(n, #all) do
		out[i] = all[i]
	end
	return out
end

function InfluencerService.GetStored(...: any): { Record }
	local player = strip(...)
	local data = getData(player)
	if not data then
		return {}
	end
	local all = sortedRecords(data)
	local n = getSlotCount(player)
	local out = {}
	for i = n + 1, #all do
		table.insert(out, all[i])
	end
	return out
end

function InfluencerService.IsPlaced(...: any): boolean
	local player, uid = strip(...)
	for _, rec in InfluencerService.GetPlaced(player) do
		if rec.Uid == uid then
			return true
		end
	end
	return false
end

-- zdjęty ze stojaka (w rękach, w maszynie do fuzji)
local function isAway(player: Player, uid: string): boolean
	local st = fusion[player]
	return st ~= nil and st.Away[uid] == true
end

function InfluencerService.GetBaseIncome(...: any): number
	local player = strip(...)
	local sum = 0
	for _, rec in InfluencerService.GetPlaced(player) do
		if not isAway(player, rec.Uid) then
			sum += InfluencerService.GetRecordIncome(rec)
		end
	end
	return sum
end

----------------------------------------------------------------------
-- Indeks kolekcji (data.Discovered / data.DiscoveredMutations)
----------------------------------------------------------------------
local function setMembers(set: any): { any }
	local out = {}
	for _, inf in Config.InfluencerList do
		if set.Kind == "All"
			or (set.Kind == "Crate" and inf.Crate == set.Value)
		then
			table.insert(out, inf)
		end
	end
	return out
end

-- Zestawy skompletowane: { [Key] = true }
function InfluencerService.GetCompletedSets(...: any): { [string]: boolean }
	local player = strip(...)
	local data = getData(player)
	local out = {}
	if not data or type(data.Discovered) ~= "table" then
		return out
	end
	for _, set in Config.IndexSets do
		local members = setMembers(set)
		local done = #members > 0
		for _, inf in members do
			if not data.Discovered[inf.Id] then
				done = false
				break
			end
		end
		if done then
			out[set.Key] = true
		end
	end
	return out
end

-- Stały bonus do dochodu z Indeksu (0.35 = +35%)
function InfluencerService.GetIndexBonus(...: any): number
	local player = strip(...)
	local data = getData(player)
	if not data then
		return 0
	end
	local bonus = 0
	local completed = InfluencerService.GetCompletedSets(player)
	for _, set in Config.IndexSets do
		if completed[set.Key] then
			bonus += set.Bonus
		end
	end
	if type(data.DiscoveredMutations) == "table" then
		local pairCount = 0
		for _, muts in data.DiscoveredMutations do
			if type(muts) == "table" then
				for name in muts do
					if name ~= "Normal" then
						pairCount += 1
					end
				end
			end
		end
		bonus += pairCount * (Config.IndexMutationBonus or 0)
	end
	return bonus
end

function InfluencerService.GetDiscoveredCount(...: any): number
	local player = strip(...)
	local data = getData(player)
	local n = 0
	if data and type(data.Discovered) == "table" then
		for id in data.Discovered do
			if Config.Influencers[id] then
				n += 1
			end
		end
	end
	return n
end

local notifyNow = notify
-- Zapisuje odkrycie; zwraca true, gdy to nowy influencer w Indeksie.
-- delay: o ile sekund opóźnić powiadomienia (gdy klient najpierw pokazuje animację z wynikiem).
local function discover(player: Player, data: any, id: string, mutation: string, delay: number?): boolean
	local function notify(p: Player, text: string, color: Color3?)
		if delay then
			task.delay(delay, notifyNow, p, text, color)
		else
			notifyNow(p, text, color)
		end
	end
	if type(data.Discovered) ~= "table" then
		data.Discovered = {}
	end
	if type(data.DiscoveredMutations) ~= "table" then
		data.DiscoveredMutations = {}
	end
	if Config.IsLimited(id) or Config.IsFusion(id) then
		return false -- limited characters and hybrids are not part of the Index
	end
	local isNew = not data.Discovered[id]
	data.Discovered[id] = true
	local muts = data.DiscoveredMutations[id]
	if type(muts) ~= "table" then
		muts = {}
		data.DiscoveredMutations[id] = muts
	end
	local newMutation = not muts[mutation]
	muts[mutation] = true
	if isNew then
		-- które zestawy właśnie się domknęły
		data.Discovered[id] = nil
		local before = InfluencerService.GetCompletedSets(player)
		data.Discovered[id] = true
		local after = InfluencerService.GetCompletedSets(player)
		local inf = Config.Influencers[id]
		notify(
			player,
			string.format(
				"NEW in Index: %s (%d/%d)",
				inf and inf.Name or id,
				InfluencerService.GetDiscoveredCount(player),
				#Config.InfluencerList
			),
			Color3.fromRGB(120, 220, 255)
		)
		for _, set in Config.IndexSets do
			if after[set.Key] and not before[set.Key] then
				notify(
					player,
					string.format("Index page complete: %s! +%d%% income forever", set.Name, math.floor(set.Bonus * 100 + 0.5)),
					Color3.fromRGB(255, 215, 0)
				)
			end
		end
	elseif newMutation and mutation ~= "Normal" then
		local inf = Config.Influencers[id]
		notify(player, string.format("New mutation badge: %s %s", mutation, inf and inf.Name or id), Color3.fromRGB(120, 220, 255))
	end
	return isNew
end

----------------------------------------------------------------------
-- Ulubieni (nie do ukradzenia)
----------------------------------------------------------------------
function InfluencerService.GetFavoriteLimit(...: any): number
	local player = strip(...)
	local data = getData(player)
	local rebirths = data and tonumber(data.Rebirths) or 0
	local g = Config.Game
	local n = (g.FavoriteBase or 1) + math.floor(rebirths / math.max(1, g.FavoritePerRebirths or 2))
	return math.min(n, g.FavoriteMax or 3)
end

-- Ulubiony albo limitowany (Battle Pass): takiego nie da się ukraść.
function InfluencerService.IsProtected(...: any): boolean
	local player, uid = strip(...)
	local data = getData(player)
	local rec = data and type(data.Influencers) == "table" and data.Influencers[uid]
	return type(rec) == "table" and (rec.Favorite == true or Config.IsLimited(rec.Id))
end

function InfluencerService.IsFavorite(...: any): boolean
	local player, uid = strip(...)
	local data = getData(player)
	local rec = data and type(data.Influencers) == "table" and data.Influencers[uid]
	return type(rec) == "table" and rec.Favorite == true
end

function InfluencerService.SetFavorite(...: any): boolean
	local player, uid, on = strip(...)
	local data = getData(player)
	if not data or type(uid) ~= "string" or type(data.Influencers) ~= "table" then
		return false
	end
	local rec = data.Influencers[uid]
	if type(rec) ~= "table" then
		return false
	end
	if on and Config.IsLimited(rec.Id) then
		return false -- already protected, don't waste a favorite place on them
	end
	if on then
		if rec.Favorite then
			return true
		end
		local count = 0
		for _, r in data.Influencers do
			if type(r) == "table" and r.Favorite then
				count += 1
			end
		end
		local limit = InfluencerService.GetFavoriteLimit(player)
		if count >= limit then
			notify(player, string.format("Favorite limit reached (%d). Unfavorite someone first.", limit), Color3.fromRGB(255, 90, 90))
			return false
		end
		rec.Favorite = true
	else
		rec.Favorite = nil
	end
	task.spawn(InfluencerService.RefreshPlot, player)
	push(player)
	return true
end

function InfluencerService.GetIncomePerSecond(...: any): number
	local player = strip(...)
	local base = InfluencerService.GetBaseIncome(player)
	if base <= 0 then
		return 0
	end
	local bonus = InfluencerService.GetIndexBonus(player)
	local okB, b = svcCall("PlotService", "GetIncomeBonus", 1, player)
	if okB and type(b) == "number" then
		bonus += b
	end
	local mult = 1
	local okM, m = svcCall("MonetizationService", "GetIncomeMultiplier", 1, player)
	if okM and type(m) == "number" then
		mult = m
	end
	return base * (1 + bonus) * mult
end

----------------------------------------------------------------------
-- Budowa modelu
----------------------------------------------------------------------
local function newPart(model: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CastShadow = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = model
	return p
end

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(radius, 0)
	c.Parent = parent
end

local function frame(parent: Instance, pos: UDim2, size: UDim2, color: Color3, round: number?): Frame
	local f = Instance.new("Frame")
	f.Position = pos
	f.Size = size
	f.BackgroundColor3 = color
	f.BorderSizePixel = 0
	f.Parent = parent
	if round then
		corner(f, round)
	end
	return f
end

local function buildFace(head: BasePart, inf: any, rarityOrder: number)
	local sg = Instance.new("SurfaceGui")
	sg.Name = "Face"
	sg.Face = Enum.NormalId.Front
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 50
	sg.LightInfluence = 1
	sg.CanvasSize = Vector2.new(100, 100)
	sg.Parent = head

	local secret = inf.Rarity == "Secret"
	local eyeColor = secret and Color3.fromRGB(255, 30, 30) or Color3.fromRGB(25, 25, 35)
	-- oczy
	for _, x in { 0.27, 0.59 } do
		local eye = frame(sg, UDim2.fromScale(x, 0.34), UDim2.fromScale(0.14, 0.2), eyeColor, 0.5)
		frame(eye, UDim2.fromScale(0.15, 0.12), UDim2.fromScale(0.4, 0.3), Color3.new(1, 1, 1), 0.5)
	end
	-- okulary dla Legendary+ (poza Secret, który ma świecące oczy)
	if rarityOrder >= 5 and not secret then
		frame(sg, UDim2.fromScale(0.18, 0.33), UDim2.fromScale(0.64, 0.07), Color3.fromRGB(15, 15, 15))
		frame(sg, UDim2.fromScale(0.2, 0.35), UDim2.fromScale(0.27, 0.19), Color3.fromRGB(15, 15, 15), 0.3)
		frame(sg, UDim2.fromScale(0.53, 0.35), UDim2.fromScale(0.27, 0.19), Color3.fromRGB(15, 15, 15), 0.3)
		frame(sg, UDim2.fromScale(0.25, 0.38), UDim2.fromScale(0.08, 0.05), Color3.fromRGB(200, 200, 255), 0.5)
	end
	-- rumieńce
	for _, x in { 0.14, 0.72 } do
		local b = frame(sg, UDim2.fromScale(x, 0.56), UDim2.fromScale(0.14, 0.08), Color3.fromRGB(255, 130, 150), 0.5)
		b.BackgroundTransparency = 0.35
	end
	-- uśmiech (otwarta buzia)
	local mouth = frame(sg, UDim2.fromScale(0.36, 0.62), UDim2.fromScale(0.28, 0.16), Color3.fromRGB(120, 20, 40), 0.5)
	frame(mouth, UDim2.fromScale(0.15, 0.0), UDim2.fromScale(0.7, 0.35), Color3.new(1, 1, 1), 0.3)
end

-- czapki – wszystkie części trafiają do listy bob (ruszają się razem z głową)
local function buildHat(model: Model, hat: string?, headCF: CFrame, color: Color3, bob: { BasePart }, hairColor: Color3)
	local top = headCF * CFrame.new(0, 1, 0) -- górna powierzchnia głowy
	local function add(p: BasePart)
		table.insert(bob, p)
	end
	if hat == nil then
		-- fryzura
		add(newPart(model, "Hair", Vector3.new(2.1, 0.5, 2.1), top * CFrame.new(0, 0.1, 0.05), hairColor))
		add(newPart(model, "HairBack", Vector3.new(2.1, 1.1, 0.4), headCF * CFrame.new(0, 0.3, 0.9), hairColor))
		add(newPart(model, "Fringe", Vector3.new(1.4, 0.35, 0.3), top * CFrame.new(-0.3, -0.2, -0.95) * CFrame.Angles(0, 0, math.rad(-12)), hairColor))
	elseif hat == "Cap" then
		local c = darken(color, 0.8)
		add(newPart(model, "CapDome", Vector3.new(2.15, 0.6, 2.15), top * CFrame.new(0, 0.2, 0), c))
		add(newPart(model, "CapBrim", Vector3.new(1.9, 0.15, 1.1), top * CFrame.new(0, 0, -1.45), c))
		add(newPart(model, "CapButton", Vector3.new(0.3, 0.15, 0.3), top * CFrame.new(0, 0.55, 0), Color3.new(1, 1, 1)))
	elseif hat == "Crown" then
		local gold = Color3.fromRGB(255, 200, 40)
		add(newPart(model, "CrownBand", Vector3.new(2.1, 0.45, 2.1), top * CFrame.new(0, 0.2, 0), gold, Enum.Material.Foil))
		for _, off in { Vector3.new(-0.8, 0, -0.8), Vector3.new(0.8, 0, -0.8), Vector3.new(-0.8, 0, 0.8), Vector3.new(0.8, 0, 0.8), Vector3.new(0, 0, -0.85) } do
			add(newPart(model, "CrownSpike", Vector3.new(0.4, 0.55, 0.4), top * CFrame.new(off.X, 0.65, off.Z) * CFrame.Angles(0, math.rad(45), 0), gold, Enum.Material.Foil))
		end
		add(newPart(model, "CrownGem", Vector3.new(0.35, 0.35, 0.1), top * CFrame.new(0, 0.2, -1.08), Color3.fromRGB(255, 40, 90), Enum.Material.Neon))
	elseif hat == "Headset" then
		local dark = Color3.fromRGB(30, 30, 35)
		add(newPart(model, "HeadsetBand", Vector3.new(2.4, 0.25, 0.45), top * CFrame.new(0, 0.12, 0), dark))
		for _, x in { -1, 1 } do
			add(newPart(model, "HeadsetSide", Vector3.new(0.25, 0.9, 0.45), headCF * CFrame.new(x * 1.12, 0.6, 0), dark))
			add(newPart(model, "EarCup", Vector3.new(0.35, 0.8, 0.8), headCF * CFrame.new(x * 1.15, 0, 0), color))
		end
		add(newPart(model, "Mic", Vector3.new(0.12, 0.12, 1.0), headCF * CFrame.new(-1.15, -0.3, -0.5), dark))
		add(newPart(model, "MicTip", Vector3.new(0.25, 0.25, 0.25), headCF * CFrame.new(-1.0, -0.35, -1.0), Color3.fromRGB(255, 60, 60), Enum.Material.Neon))
	elseif hat == "Halo" then
		local halo = newPart(model, "Halo", Vector3.new(0.15, 2.0, 2.0), top * CFrame.new(0, 0.8, 0) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(255, 240, 140), Enum.Material.Neon)
		halo.Shape = Enum.PartType.Cylinder
		halo.Transparency = 0.15
		halo.CastShadow = false
		add(halo)
		local inner = newPart(model, "HaloInner", Vector3.new(0.17, 1.4, 1.4), halo.CFrame, Color3.fromRGB(255, 255, 230), Enum.Material.Neon)
		inner.Shape = Enum.PartType.Cylinder
		inner.Transparency = 0.6
		inner.CastShadow = false
		add(inner)
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 240, 160)
		light.Range = 8
		light.Brightness = 1.2
		light.Parent = halo
	elseif hat == "Horns" then
		local red = Color3.fromRGB(170, 20, 20)
		for _, x in { -1, 1 } do
			local base = newPart(model, "HornBase", Vector3.new(0.45, 0.5, 0.45), top * CFrame.new(x * 0.65, 0.2, 0) * CFrame.Angles(0, 0, math.rad(-x * 15)), red)
			add(base)
			add(newPart(model, "HornTip", Vector3.new(0.3, 0.5, 0.3), base.CFrame * CFrame.new(x * 0.12, 0.45, 0) * CFrame.Angles(0, 0, math.rad(-x * 20)), Color3.fromRGB(230, 40, 30)))
		end
	elseif hat == "Beanie" then
		local c = darken(color, 0.85)
		add(newPart(model, "Beanie", Vector3.new(2.18, 0.8, 2.18), top * CFrame.new(0, 0.15, 0), c, Enum.Material.Fabric))
		add(newPart(model, "BeanieRim", Vector3.new(2.25, 0.3, 2.25), top * CFrame.new(0, -0.15, 0), darken(c, 0.75), Enum.Material.Fabric))
		local pom = newPart(model, "PomPom", Vector3.new(0.6, 0.6, 0.6), top * CFrame.new(0, 0.75, 0), Color3.new(1, 1, 1), Enum.Material.Fabric)
		pom.Shape = Enum.PartType.Ball
		add(pom)
	elseif hat == "TopHat" then
		local black = Color3.fromRGB(20, 20, 25)
		add(newPart(model, "HatBrim", Vector3.new(2.7, 0.15, 2.7), top * CFrame.new(0, 0.05, 0), black))
		add(newPart(model, "HatTop", Vector3.new(1.7, 1.5, 1.7), top * CFrame.new(0, 0.85, 0), black))
		add(newPart(model, "HatBand", Vector3.new(1.75, 0.3, 1.75), top * CFrame.new(0, 0.3, 0), color))
	end
end

local function buildCameraProp(model: Model)
	local prop = Instance.new("Model")
	prop.Name = "CameraProp"
	local dark = Color3.fromRGB(35, 35, 40)
	local base = CFrame.new(0, 0, -4) -- przed postacią (postać patrzy w -Z)
	local headY = 3.4
	for i = 0, 2 do
		local a = math.rad(i * 120 + 90)
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local foot = base.Position + dir * 0.9
		local topP = base.Position + Vector3.new(0, headY, 0)
		local mid = (foot + topP) / 2
		local len = (topP - foot).Magnitude
		newPart(prop, "TripodLeg", Vector3.new(0.12, 0.12, len), CFrame.lookAt(mid, topP), dark, Enum.Material.Metal)
	end
	local mount = newPart(prop, "Mount", Vector3.new(0.35, 0.3, 0.35), base * CFrame.new(0, headY + 0.1, 0), dark, Enum.Material.Metal)
	-- telefon: ekran od strony widzów (-Z), obiektyw w stronę postaci (+Z)
	local phoneCF = mount.CFrame * CFrame.new(0, 0.7, 0)
	newPart(prop, "Phone", Vector3.new(0.7, 1.2, 0.12), phoneCF, Color3.fromRGB(20, 20, 25))
	local screen = newPart(prop, "Screen", Vector3.new(0.6, 1.05, 0.02), phoneCF * CFrame.new(0, 0, -0.07), Color3.fromRGB(80, 170, 255), Enum.Material.Neon)
	screen.Transparency = 0.1
	newPart(prop, "Lens", Vector3.new(0.18, 0.18, 0.05), phoneCF * CFrame.new(0.18, 0.4, 0.08), Color3.fromRGB(10, 10, 10), Enum.Material.Glass)
	newPart(prop, "RecDot", Vector3.new(0.1, 0.1, 0.03), phoneCF * CFrame.new(-0.2, 0.42, -0.085), Color3.fromRGB(255, 30, 30), Enum.Material.Neon)
	-- lampka pierścieniowa za telefonem
	local ring = newPart(prop, "RingLight", Vector3.new(0.08, 1.7, 1.7), phoneCF * CFrame.new(0, 0, 0.12) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(255, 250, 235), Enum.Material.Neon)
	ring.Shape = Enum.PartType.Cylinder
	ring.Transparency = 0.5
	ring.CastShadow = false
	-- every placed influencer has one of these, so keep it soft (several of them in one studio
	-- used to blow the interior out)
	local light = Instance.new("SpotLight")
	light.Face = Enum.NormalId.Left -- oś cylindra (X) skierowana do postaci
	light.Range = 8
	light.Brightness = 0.5
	light.Angle = 70
	light.Color = Color3.fromRGB(255, 245, 230)
	light.Parent = ring
	prop.Parent = model
end

local function buildBillboard(model: Model, head: BasePart, inf: any, mutation: any, rarity: any, extraY: number, copies: number?)
	local bb = Instance.new("BillboardGui")
	bb.Name = "InfluencerBillboard"
	bb.Adornee = head
	bb.Size = UDim2.fromOffset(210, 114)
	bb.StudsOffsetWorldSpace = Vector3.new(0, 3.2 + extraY, 0)
	bb.LightInfluence = 0
	bb.MaxDistance = 70
	-- on top: influencers stand inside studio pods, the name/income must not vanish in the pod ceiling
	bb.AlwaysOnTop = true
	bb.Parent = model

	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	layout.Padding = UDim.new(0, 1)
	layout.Parent = bb

	local function label(name: string, order: number, height: number, text: string, color: Color3, font: Enum.Font): TextLabel
		local l = Instance.new("TextLabel")
		l.Name = name
		l.LayoutOrder = order
		l.Size = UDim2.new(1, 0, 0, height)
		l.BackgroundTransparency = 1
		l.Text = text
		l.TextColor3 = color
		l.TextScaled = true
		l.Font = font
		l.RichText = true
		l.Parent = bb
		local s = Instance.new("UIStroke")
		s.Thickness = 2
		s.Color = Color3.new(0, 0, 0)
		s.Parent = l
		return l
	end

	-- gwiazdki z duplikatów (Config.Stars)
	local stars = Config.StarsFromCopies(copies)
	local starsLabel = label("StarsLabel", 0, 16, Config.StarText(stars), Config.Stars.Color, Enum.Font.GothamBlack)
	if stars >= Config.Stars.Max then
		starsLabel.TextColor3 = Color3.fromRGB(255, 120, 255)
	end
	local nameLabel = label("NameLabel", 1, 28, inf.Name, rarity.Color, Enum.Font.FredokaOne)
	if inf.Rarity == "Secret" then
		local s = nameLabel:FindFirstChildOfClass("UIStroke")
		if s then
			s.Color = Color3.new(1, 1, 1)
		end
	end

	local info = `<font color="#{toHex(rarity.Color)}">{string.upper(rarity.Name)}</font>`
	if mutation.Name ~= "Normal" then
		local mc = mutation.Color or Color3.new(1, 1, 1)
		info ..= ` • <font color="#{toHex(mc)}">{string.upper(mutation.Name)}</font>`
	end
	if inf.Fusion then
		info = `<font color="#d9a0ff">🧬 HYBRID</font> • ` .. info
	end
	local infoLabel = label("InfoLabel", 2, 18, info, Color3.new(1, 1, 1), Enum.Font.GothamBold)
	if inf.Rarity == "Secret" then
		infoLabel.Text = `<font color="{if inf.Limited then "#ffd640" else "#ffffff"}">{if inf.Limited then "★ LIMITED ★" else "SECRET"}</font>` .. (mutation.Name ~= "Normal" and ` • <font color="#{toHex(mutation.Color or Color3.new(1, 1, 1))}">{string.upper(mutation.Name)}</font>` or "")
	end
	label("IncomeLabel", 3, 22, "$" .. Config.FormatNumber(inf.Income * mutation.Mult * Config.StarMult(copies)) .. "/s", GREEN, Enum.Font.FredokaOne)

	local row = Instance.new("Frame")
	row.Name = "LiveRow"
	row.LayoutOrder = 4
	row.Size = UDim2.new(1, 0, 0, 16)
	row.BackgroundTransparency = 1
	row.Parent = bb
	local rowLayout = Instance.new("UIListLayout")
	rowLayout.FillDirection = Enum.FillDirection.Horizontal
	rowLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	rowLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	rowLayout.Padding = UDim.new(0, 6)
	rowLayout.SortOrder = Enum.SortOrder.LayoutOrder
	rowLayout.Parent = row

	local function pill(name: string, order: number, width: number, text: string, bg: Color3): TextLabel
		local l = Instance.new("TextLabel")
		l.Name = name
		l.LayoutOrder = order
		l.Size = UDim2.new(0, width, 1, 0)
		l.BackgroundColor3 = bg
		l.BackgroundTransparency = 0.15
		l.Text = text
		l.TextColor3 = Color3.new(1, 1, 1)
		l.TextScaled = true
		l.Font = Enum.Font.GothamBlack
		l.Parent = row
		corner(l, 0.4)
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 4)
		pad.PaddingRight = UDim.new(0, 4)
		pad.PaddingTop = UDim.new(0, 1)
		pad.PaddingBottom = UDim.new(0, 1)
		pad.Parent = l
		return l
	end
	local rec = pill("RecLabel", 1, 50, "● REC", Color3.fromRGB(220, 30, 40))
	local rng = Random.new(hashString(inf.Id) + math.floor(os.clock() * 1000))
	local order = rarity.Order or 1
	local views = math.floor(rng:NextNumber(0.3, 1) * (10 ^ (order + 1)))
	local viewsLabel = pill("ViewsLabel", 2, 90, "👁 " .. Config.FormatNumber(views) .. " views", Color3.fromRGB(25, 25, 35))
	liveLabels[viewsLabel] = { Views = views, Rate = (order * order) * 2 + 1, Rec = rec, ViewsLabel = viewsLabel }
end

local function addMutationVisuals(model: Model, root: BasePart, torso: BasePart, mutation: any)
	if mutation.Name == "Normal" then
		return
	end
	local color = mutation.Color or Color3.new(1, 1, 1)
	local hl = Instance.new("Highlight")
	hl.Name = "MutationHighlight"
	hl.FillColor = color
	hl.OutlineColor = color
	hl.FillTransparency = 0.65
	hl.OutlineTransparency = 0.1
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Adornee = model
	hl.Parent = model

	if mutation.Name == "Gold" then
		torso.Material = Enum.Material.Foil
	elseif mutation.Name == "Diamond" then
		torso.Material = Enum.Material.Glass
		torso.Reflectance = 0.2
	end

	if mutation.Name == "Galaxy" or mutation.Name == "Rainbow" then
		local pe = Instance.new("ParticleEmitter")
		pe.Name = "MutationSparkles"
		pe.Color = ColorSequence.new(color, Color3.new(1, 1, 1))
		pe.LightEmission = 1
		pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) })
		pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
		pe.Lifetime = NumberRange.new(0.8, 1.5)
		pe.Rate = 12
		pe.Speed = NumberRange.new(0.5, 1.5)
		pe.SpreadAngle = Vector2.new(180, 180)
		pe.Acceleration = Vector3.new(0, 1.5, 0)
		pe.Rotation = NumberRange.new(0, 360)
		pe.RotSpeed = NumberRange.new(-90, 90)
		pe.Shape = Enum.ParticleEmitterShape.Box
		pe.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		pe.Parent = root
		local light = Instance.new("PointLight")
		light.Name = "MutationLight"
		light.Color = color
		light.Range = 8
		light.Brightness = 0.7
		light.Parent = root
		if mutation.Name == "Rainbow" then
			rainbowItems[hl] = true
			rainbowItems[pe] = true
			rainbowItems[light] = true
		end
	end
end

-- Buduje model influencera (Shared.Models.ModelLibrary: styl i cechy z Models/InfluencerLooks).
-- Pivot = stopy/spód (y=0), patrzy w -Z. opts.Prop = true zostawia mini studio (scenę) pod postacią
-- (na działce); opts.Wear = strój z szafy (Closet.WearOf); bez Prop zostaje sama postać (niesienie, loot, paka, arena, otwieranie skrzynki).
function InfluencerService.BuildInfluencerModel(...: any): Model
	local id, mutationName, opts = strip(...)
	opts = type(opts) == "table" and opts or {}
	local inf = Config.Influencers[id] or Config.InfluencerList[1]
	local mutation = mutationOf(mutationName)
	local rarity = Config.Rarities[inf.Rarity] or Config.Rarities.Common

	local model, rawGroups = ModelLibrary.Influencer(inf.Id, { origin = CFrame.new(), wear = opts.Wear })
	local groups: { [string]: any } = if type(rawGroups) == "table" then rawGroups else {}
	model.Name = inf.Name
	model:SetAttribute("InfluencerId", inf.Id)
	model:SetAttribute("Mutation", mutation.Name)
	local root = model.PrimaryPart :: BasePart?
	if not root then
		local existingRoot = model:FindFirstChild("Root")
		if existingRoot and existingRoot:IsA("BasePart") then
			root = existingRoot
		else
			local fallbackRoot = Instance.new("Part")
			fallbackRoot.Name = "Root"
			fallbackRoot.Size = Vector3.new(1, 1, 1)
			fallbackRoot.CFrame = CFrame.new()
			fallbackRoot.Anchored = true
			fallbackRoot.Parent = model
			root = fallbackRoot
		end
		model.PrimaryPart = root
	end
	local rootPart = root :: BasePart
	rootPart.Transparency = 1
	rootPart.CastShadow = false
	rootPart.CanTouch = false
	rootPart.CanCollide = false
	rootPart.CanQuery = false
	rootPart.Massless = true

	local includeSet = if opts.includeSet ~= nil then opts.includeSet == true else opts.Prop == true

	-- bez sceny: usuń części grupy "set" i opuść postać na ziemię
	if not includeSet then
		if type(groups.set) == "table" then
			for _, p in groups.set do
				if typeof(p) == "Instance" and p.Parent then
					p:Destroy()
				end
			end
			groups.set = nil
		end
		for _, d in model:GetDescendants() do
			if d:GetAttribute("Group") == "set" then
				d:Destroy()
			end
		end
		local floorY = tonumber(model:GetAttribute("FloorY")) or 0
		if math.abs(floorY) > 0.01 then
			for _, d in model:GetDescendants() do
				if d:IsA("BasePart") and d ~= rootPart then
					d.CFrame = d.CFrame - Vector3.new(0, floorY, 0)
				end
			end
			local shoulder = model:GetAttribute("Shoulder")
			if typeof(shoulder) == "CFrame" then
				model:SetAttribute("Shoulder", shoulder - Vector3.new(0, floorY, 0))
			end
		end
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") then
				d.Massless = true
				d.CanCollide = false
			end
		end
	end

	local function find(groupName: string, partName: string): BasePart?
		local list = groups[groupName]
		if not list then
			return nil
		end
		for _, p in list do
			if p.Name == partName and p.Parent then
				return p
			end
		end
		return list[1]
	end
	local head = find("head", "Head") or rootPart
	local torso = find("body", "Torso") or find("body", "Body") or head

	local bob: { BasePart } = {}
	for _, p in groups.head or {} do
		if p.Parent then
			table.insert(bob, p)
		end
	end
	local armParts: { BasePart } = {}
	for _, p in groups.armR or {} do
		if p.Parent then
			table.insert(armParts, p)
		end
	end

	addMutationVisuals(model, rootPart, torso, if inf.Glow then mutationOf(inf.Glow) else mutation)
	buildBillboard(model, head, inf, mutation, rarity, if opts.Wear and opts.Wear.Hat then 1.5 else 0.5, opts.Copies)
	model:SetAttribute("Copies", Config.SanitizeCopies(opts.Copies))
	model:SetAttribute("Stars", Config.StarsFromCopies(opts.Copies))

	animParts[model] = { Bob = bob, Arm = find("armR", "ArmR"), ArmParts = armParts }
	return model
end

----------------------------------------------------------------------
-- Animacje (TweenService na zakotwiczonych częściach – tylko głowa+czapka i prawa ręka)
----------------------------------------------------------------------
-- Spina grupę części: rusza się tylko pierwsza, reszta jedzie z nią na spawach. Serwer tweenuje
-- (i wysyła graczom) jedną część zamiast kilkunastu na postać.
local function weldGroup(parts: { BasePart }): BasePart?
	local driver: BasePart? = nil
	for _, p in parts do
		if not p.Parent then
			continue
		end
		if not driver then
			driver = p
		else
			local w = Instance.new("WeldConstraint")
			w.Name = "AnimWeld"
			w.Part0 = driver
			w.Part1 = p
			w.Parent = p
			p.Massless = true
			p.Anchored = false
		end
	end
	return driver
end

local function startAnimation(model: Model, seed: number): { Tween }
	local tweens = {}
	local info = animParts[model]
	if not info then
		return tweens
	end
	local rng = Random.new(seed)
	local period = rng:NextNumber(0.45, 0.65)
	local ti = TweenInfo.new(period, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true, rng:NextNumber(0, 0.4))
	local up = model:GetPivot().UpVector * 0.25
	local headDriver = weldGroup(info.Bob)
	if headDriver then
		local t = TweenService:Create(headDriver, ti, { CFrame = headDriver.CFrame + up })
		t:Play()
		table.insert(tweens, t)
	end
	local arm = info.Arm
	if arm then
		-- cała ręka (ramię, dłoń, telefon) obraca się wokół barku
		local pivot = model:GetAttribute("Shoulder")
		local shoulder = if typeof(pivot) == "CFrame" then model:GetPivot() * pivot else arm.CFrame * CFrame.new(0, arm.Size.Y / 2, 0)
		local swing = if typeof(pivot) == "CFrame" then rng:NextNumber(12, 22) else rng:NextNumber(20, 35)
		local rot = shoulder * CFrame.Angles(math.rad(swing), 0, 0) * shoulder:Inverse()
		local armTi = TweenInfo.new(period * 2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
		local armDriver = weldGroup(info.ArmParts or { arm })
		if armDriver then
			local t = TweenService:Create(armDriver, armTi, { CFrame = rot * armDriver.CFrame })
			t:Play()
			table.insert(tweens, t)
		end
	end
	return tweens
end

local function cancelTweens(entry: any)
	for _, t in entry.Tweens do
		t:Cancel()
	end
	table.clear(entry.Tweens)
end

----------------------------------------------------------------------
-- Modele na działce
----------------------------------------------------------------------
local function clearPlayerModels(player: Player)
	local map = plotModels[player]
	if not map then
		return
	end
	for _, entry in map do
		cancelTweens(entry)
		if entry.Model then
			entry.Model:Destroy()
		end
	end
	plotModels[player] = nil
end

-- Orszak: atrybut gracza "Retinue" = najlepsi influencerzy z bazy (rysuje ich Retinue.client).
local function updateRetinue(player: Player)
	if Config.Retinue.Enabled then
		local here = {}
		for _, rec in InfluencerService.GetPlaced(player) do
			if not isAway(player, rec.Uid) then
				table.insert(here, rec)
			end
		end
		local data = getData(player)
		player:SetAttribute("Retinue", Retinue.Encode(here, function(uid)
			return Closet.WearOf(data, uid)
		end))
	end
end

-- Maszyna do fuzji: enabled = stoi w bazie (własne postacie dostają "TakePrompt"), away = { [uid] = true } zdjęci ze
-- stojaka. Ich stojak stoi pusty, nie zarabiają i nie da się ich ukraść.
function InfluencerService.SetFusion(...: any)
	local player, enabled, away = strip(...)
	fusion[player] = { Enabled = enabled == true, Away = away }
	InfluencerService.RefreshPlot(player)
	push(player)
end

function InfluencerService.RefreshPlot(...: any)
	local player = strip(...)
	if typeof(player) ~= "Instance" or not player:IsA("Player") then
		return
	end
	if not player.Parent then
		clearPlayerModels(player)
		return
	end
	updateRetinue(player)
	local okPlot, plot = svcCall("PlotService", "GetPlot", 1, player)
	if not okPlot or typeof(plot) ~= "Instance" then
		clearPlayerModels(player)
		return
	end
	local folder = plot:FindFirstChild("Influencers")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Influencers"
		folder.Parent = plot
	end
	local okSlots, slots = svcCall("PlotService", "GetSlotCFrames", 1, player)
	if not okSlots or type(slots) ~= "table" then
		slots = {}
	end

	-- the best ones stand on the Crew Stage of the shared base, the rest at home (CoopService)
	local guestFolder: Instance? = nil
	local guests: { CFrame } = {}
	local okStage, stage = svcCall("CoopService", "GetGuestStage", 1, player)
	if okStage and type(stage) == "table" then
		guestFolder, guests = stage.Folder, stage.CFrames
	end

	local placed = InfluencerService.GetPlaced(player)
	local data = getData(player)
	local map = plotModels[player]
	if not map then
		map = {}
		plotModels[player] = map
	end

	local keep: { [string]: boolean } = {}
	for i, rec in placed do
		local away = i <= #guests
		local cf = if away then guests[i] else slots[i - #guests]
		local parent: Instance = if away and guestFolder then guestFolder else folder
		if typeof(cf) ~= "CFrame" then
			continue -- brak slotu fizycznego (nie powinno się zdarzyć)
		end
		if isAway(player, rec.Uid) then
			continue
		end
		local canTake = not away and fusion[player] ~= nil and fusion[player].Enabled and Config.CanFuse(rec)
		local wear = Closet.WearOf(data, rec.Uid)
		local key = `{Closet.Encode(wear)}|{rec.Id}|{rec.Mutation}|{Config.SanitizeCopies(rec.Copies)}|{i}|{tostring(cf)}|{parent:GetFullName()}|{rec.Favorite and "F" or ""}{canTake and "T" or ""}`
		local entry = map[rec.Uid]
		if entry and (entry.Key ~= key or not entry.Model.Parent) then
			cancelTweens(entry)
			entry.Model:Destroy()
			map[rec.Uid] = nil
			entry = nil
		end
		if not entry then
			local model = InfluencerService.BuildInfluencerModel(rec.Id, rec.Mutation, { Prop = true, Copies = rec.Copies, Wear = wear })
			model.Name = "Influencer_" .. rec.Uid
			model:SetAttribute("OwnerUserId", player.UserId)
			model:SetAttribute("Uid", rec.Uid)
			model:SetAttribute("InfluencerId", rec.Id)
			model:SetAttribute("SlotIndex", i)
			model:PivotTo(cf)

			local protected = rec.Favorite == true or Config.IsLimited(rec.Id)
			model:SetAttribute("Favorite", protected) -- true = no stealing
			local inf = Config.Influencers[rec.Id]
			if not protected and model.PrimaryPart then
				local promptAnchor = Instance.new("Attachment")
				promptAnchor.Name = "PromptAnchor"
				promptAnchor.Position = Vector3.new(0, 3.2, 0)
				promptAnchor.Parent = model.PrimaryPart

				local prompt = Instance.new("ProximityPrompt")
				prompt.Name = "StealPrompt"
				prompt.ActionText = "Steal"
				prompt.ObjectText = inf and inf.Name or rec.Id
				prompt.HoldDuration = Config.Game.StealHoldTime
				prompt.MaxActivationDistance = 8
				prompt.RequiresLineOfSight = false
				prompt.KeyboardKeyCode = Enum.KeyCode.E
				prompt.Parent = promptAnchor

				if canTake then
					-- widzi go tylko właściciel (HideOwnStealPrompts), obsługuje FusionService
					local take = Instance.new("ProximityPrompt")
					take.Name = "TakePrompt"
					take.ActionText = "Take to fusion"
					take.ObjectText = inf.Name
					take.MaxActivationDistance = 8
					take.RequiresLineOfSight = false
					take.Parent = promptAnchor
				end
			end

			model.Parent = parent
			local newEntry = { Model = model, Slot = i, Key = key, Tweens = {} :: { Tween } }
			newEntry.Tweens = startAnimation(model, hashString(rec.Uid))
			map[rec.Uid] = newEntry
		end
		keep[rec.Uid] = true
	end

	for uid, entry in map do
		if not keep[uid] then
			cancelTweens(entry)
			entry.Model:Destroy()
			map[uid] = nil
		end
	end
	-- sprzątanie obcych modeli w folderze (np. po przebudowie działki)
	for _, child in folder:GetChildren() do
		local uid = child:GetAttribute("Uid")
		if not uid or not map[uid] or map[uid].Model ~= child then
			child:Destroy()
		end
	end
end

----------------------------------------------------------------------
-- Dodawanie / usuwanie
----------------------------------------------------------------------
local function afterChange(player: Player)
	task.spawn(InfluencerService.RefreshPlot, player)
	push(player)
end

-- Rekord tego samego influencera z tą samą mutacją (cel scalenia duplikatu).
local function findMergeTarget(data: any, id: string, mutation: string, exceptUid: string?): any
	local best = nil
	for uid, rec in data.Influencers do
		if type(rec) == "table" and rec.Id == id and (rec.Mutation or "Normal") == mutation and uid ~= exceptUid then
			if not best or Config.SanitizeCopies(rec.Copies) > Config.SanitizeCopies(best.Copies)
				or (Config.SanitizeCopies(rec.Copies) == Config.SanitizeCopies(best.Copies) and tostring(uid) < tostring(best.Uid)) then
				best = rec
			end
		end
	end
	return best
end

-- wartość sprzedaży jednej kopii (bez gwiazdek)
local function copyValue(id: string, mutation: string?): number
	local inf = Config.Influencers[id]
	if not inf then
		return SELL_MIN
	end
	return math.max(SELL_MIN, math.floor(inf.Income * mutationOf(mutation).Mult * SELL_SECONDS))
end

-- Dolicza kopie do istniejącego rekordu. Kopie ponad MaxCopies -> kasa.
-- Zwraca info o ulepszeniu (dla UI otwierania skrzynek / powiadomień).
local function mergeInto(player: Player, data: any, target: any, copies: number): any
	local before = Config.SanitizeCopies(target.Copies)
	local starsBefore = Config.StarsFromCopies(before)
	local total = before + math.max(1, math.floor(copies))
	local over = math.max(0, total - Config.Stars.MaxCopies)
	target.Copies = total - over
	local cash = 0
	if over > 0 then
		cash = copyValue(target.Id, target.Mutation) * over
		data.Cash = math.floor((tonumber(data.Cash) or 0) + cash)
	end
	local starsAfter = Config.StarsFromCopies(target.Copies)
	local _, have, need = Config.StarProgress(target.Copies)
	return {
		Duplicate = true,
		Uid = target.Uid,
		CopiesBefore = before,
		Copies = target.Copies,
		StarsBefore = starsBefore,
		Stars = starsAfter,
		StarUp = starsAfter > starsBefore,
		Progress = have,
		Need = need,
		OverflowCash = cash,
	}
end

local function newRecordInfo(rec: any): any
	local copies = Config.SanitizeCopies(rec.Copies)
	local stars, have, need = Config.StarProgress(copies)
	return {
		Duplicate = false,
		Uid = rec.Uid,
		CopiesBefore = 0,
		Copies = copies,
		StarsBefore = 0,
		Stars = stars,
		StarUp = false,
		Progress = have,
		Need = need,
		OverflowCash = 0,
	}
end

local function notifyMerge(player: Player, id: string, mutation: string, info: any)
	local inf = Config.Influencers[id]
	local name = (mutation ~= "Normal" and (mutation .. " ") or "") .. (inf and inf.Name or id)
	if info.OverflowCash > 0 then
		notify(player, string.format("%s is MAX ★! Duplicate turned into $%s", name, Config.FormatNumber(info.OverflowCash)), Config.Stars.Color)
	elseif info.StarUp then
		notify(player, string.format("⭐ %s upgraded to %d★! (x%s income)", name, info.Stars, tostring(Config.Stars.Mult[info.Stars])), Config.Stars.Color)
	else
		notify(player, string.format("Duplicate! %s %d/%d to %d★", name, info.Progress, info.Need, info.Stars + 1), Config.Stars.Color)
	end
end

-- Nowy influencer (skrzynka, Black Market, nagrody). Duplikat (ten sam Id + mutacja) ulepsza
-- istniejący rekord zamiast tworzyć nowy. Zwraca (rekord, info) – info.Duplicate, info.Stars itd.
-- opts.NotifyDelay = sekundy: opóźnia powiadomienie o nowym w Indeksie (koło fortuny trade-upu).
-- opts.Quiet = true: bez powiadomienia o duplikacie (np. skrzynki pokazują to w scenie otwierania).
function InfluencerService.AddInfluencer(...: any): (Record?, any)
	local player, id, mutation, opts = strip(...)
	local data = getData(player)
	if not data or not Config.Influencers[id] then
		warn("[InfluencerService] AddInfluencer failed", player, id)
		return nil, nil
	end
	if type(mutation) ~= "string" or not MUTATIONS[mutation] then
		mutation = "Normal"
	end
	data.Influencers = data.Influencers or {}
	local notifyDelay = if type(opts) == "table" then tonumber(opts.NotifyDelay) else nil
	local target = findMergeTarget(data, id, mutation)
	if target then
		local info = mergeInto(player, data, target, 1)
		local isNew = discover(player, data, id, mutation, notifyDelay)
		svcCall("WorldCountService", "Pulled", 1, player, id, isNew, notifyDelay)
		if not (type(opts) == "table" and opts.Quiet) then
			notifyMerge(player, id, mutation, info)
		end
		afterChange(player)
		return target, info
	end
	local okUid, uid = svcCall("DataService", "NewUid", 0)
	if not okUid or type(uid) ~= "string" then
		uid = game:GetService("HttpService"):GenerateGUID(false)
	end
	local record = { Uid = uid, Id = id, Mutation = mutation, Copies = 1 }
	data.Influencers[uid] = record
	local isNew = discover(player, data, id, mutation, notifyDelay)
	svcCall("WorldCountService", "Pulled", 1, player, id, isNew, notifyDelay)
	afterChange(player)
	return record, newRecordInfo(record)
end

-- Gotowy rekord (kradzież, wymiana, zwrot). Zachowuje Copies; jeśli gracz ma już ten sam
-- Id + mutację, kopie się sumują (gwiazdki rosną), nadwyżka ponad MAX -> kasa.
function InfluencerService.AddRecord(...: any)
	local player, record = strip(...)
	local data = getData(player)
	if not data or type(record) ~= "table" or not Config.Influencers[record.Id] then
		return false
	end
	data.Influencers = data.Influencers or {}
	local mutation = MUTATIONS[record.Mutation] and record.Mutation or "Normal"
	local copies = Config.SanitizeCopies(record.Copies)
	local target = findMergeTarget(data, record.Id, mutation)
	if target then
		local info = mergeInto(player, data, target, copies)
		discover(player, data, record.Id, mutation)
		notifyMerge(player, record.Id, mutation, info)
		afterChange(player)
		return true, info
	end
	local uid = record.Uid
	if type(uid) ~= "string" or data.Influencers[uid] then
		local okUid, newUid = svcCall("DataService", "NewUid", 0)
		uid = (okUid and type(newUid) == "string") and newUid or game:GetService("HttpService"):GenerateGUID(false)
	end
	local rec = { Uid = uid, Id = record.Id, Mutation = mutation, Copies = copies }
	data.Influencers[uid] = rec
	discover(player, data, record.Id, mutation)
	afterChange(player)
	return true, newRecordInfo(rec)
end

function InfluencerService.RemoveInfluencer(...: any): Record?
	local player, uid = strip(...)
	local data = getData(player)
	if not data or type(uid) ~= "string" or type(data.Influencers) ~= "table" then
		return nil
	end
	local record = data.Influencers[uid]
	if not record then
		return nil
	end
	data.Influencers[uid] = nil
	-- natychmiast usuń model (żeby prompt nie zadziałał drugi raz)
	local map = plotModels[player]
	if map and map[uid] then
		cancelTweens(map[uid])
		map[uid].Model:Destroy()
		map[uid] = nil
	end
	afterChange(player)
	return { Uid = record.Uid, Id = record.Id, Mutation = record.Mutation, Copies = Config.SanitizeCopies(record.Copies) }
end

-- Zabiera kopie z wielu rekordów naraz (trade-up): picks = { [uid] = ile kopii }. Wszystko albo nic.
-- Rekord bez kopii znika. Bez yieldów.
function InfluencerService.TakeCopies(...: any): boolean
	local player, picks = strip(...)
	local data = getData(player)
	if not data or type(data.Influencers) ~= "table" or type(picks) ~= "table" then
		return false
	end
	for uid, n in picks do
		local rec = data.Influencers[uid]
		if type(rec) ~= "table" or type(n) ~= "number" or n < 1 or n % 1 ~= 0 or n > Config.SanitizeCopies(rec.Copies) then
			return false
		end
	end
	local map = plotModels[player]
	for uid, n in picks do
		local rec = data.Influencers[uid]
		local left = Config.SanitizeCopies(rec.Copies) - n
		if left > 0 then
			rec.Copies = left
		else
			data.Influencers[uid] = nil
			-- natychmiast usuń model (żeby prompt kradzieży nie zadziałał)
			if map and map[uid] then
				cancelTweens(map[uid])
				map[uid].Model:Destroy()
				map[uid] = nil
			end
		end
	end
	afterChange(player)
	return true
end

----------------------------------------------------------------------
-- Zbieranie
----------------------------------------------------------------------
local function cashBurst(player: Player, amount: number)
	local okPlot, plot = svcCall("PlotService", "GetPlot", 1, player)
	local pos: Vector3? = nil
	if okPlot and typeof(plot) == "Instance" then
		local collector = plot:FindFirstChild("Collector", true)
		if collector and collector:IsA("BasePart") then
			pos = collector.Position + Vector3.new(0, 1, 0)
		end
	end
	if not pos then
		local char = player.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		if hrp and hrp:IsA("BasePart") then
			pos = hrp.Position
		end
	end
	if not pos then
		return
	end
	local anchor = Instance.new("Part")
	anchor.Name = "CashBurst"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanTouch = false
	anchor.CanQuery = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(4, 1, 4)
	anchor.CFrame = CFrame.new(pos)
	anchor.Parent = workspace

	local pe = Instance.new("ParticleEmitter")
	pe.Color = ColorSequence.new(Color3.fromRGB(255, 215, 60), Color3.fromRGB(120, 255, 120))
	pe.LightEmission = 0.6
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 0.2) })
	pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.8, 0), NumberSequenceKeypoint.new(1, 1) })
	pe.Lifetime = NumberRange.new(0.8, 1.3)
	pe.Speed = NumberRange.new(14, 22)
	pe.SpreadAngle = Vector2.new(35, 35)
	pe.EmissionDirection = Enum.NormalId.Top
	pe.Acceleration = Vector3.new(0, -35, 0)
	pe.Rotation = NumberRange.new(0, 360)
	pe.RotSpeed = NumberRange.new(-300, 300)
	pe.Rate = 0
	pe.Parent = anchor
	pe:Emit(math.clamp(math.floor(math.log10(math.max(amount, 1)) * 8), 10, 60))

	local snd = Instance.new("Sound")
	snd.SoundId = "rbxasset://sounds/electronicpingshort.wav"
	snd.Volume = 0.8
	snd.PlaybackSpeed = 1.2
	snd.RollOffMaxDistance = 80
	snd.Parent = anchor
	snd:Play()

	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(200, 50)
	bb.StudsOffset = Vector3.new(0, 2, 0)
	bb.AlwaysOnTop = true
	bb.LightInfluence = 0
	bb.MaxDistance = 100
	bb.Parent = anchor
	local l = Instance.new("TextLabel")
	l.Size = UDim2.fromScale(1, 1)
	l.BackgroundTransparency = 1
	l.Text = "+$" .. Config.FormatNumber(amount)
	l.TextColor3 = GREEN
	l.TextScaled = true
	l.Font = Enum.Font.FredokaOne
	l.Parent = bb
	local s = Instance.new("UIStroke")
	s.Thickness = 2.5
	s.Parent = l
	TweenService:Create(bb, TweenInfo.new(1.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { StudsOffset = Vector3.new(0, 7, 0) }):Play()
	TweenService:Create(l, TweenInfo.new(0.6, Enum.EasingStyle.Linear, Enum.EasingDirection.In, 0, false, 0.8), { TextTransparency = 1 }):Play()
	TweenService:Create(s, TweenInfo.new(0.6, Enum.EasingStyle.Linear, Enum.EasingDirection.In, 0, false, 0.8), { Transparency = 1 }):Play()
	Debris:AddItem(anchor, 2)
end

function InfluencerService.Collect(...: any): number
	local player = strip(...)
	local data = getData(player)
	if not data then
		return 0
	end
	local amount = tonumber(data.Pending) or 0
	if amount < 1 then
		return 0
	end
	amount = math.floor(amount)
	data.Pending = (tonumber(data.Pending) or 0) - amount
	data.Cash = (tonumber(data.Cash) or 0) + amount
	task.spawn(cashBurst, player, amount)
	push(player)
	return amount
end

----------------------------------------------------------------------
-- Sprzedaż
----------------------------------------------------------------------
-- wartość sprzedaży = wartość jednej kopii × liczba kopii (scalone duplikaty nic nie tracą)
function InfluencerService.GetSellValue(...: any): number
	local record = strip(...)
	if type(record) ~= "table" or not Config.Influencers[record.Id] then
		return SELL_MIN
	end
	return copyValue(record.Id, record.Mutation) * Config.SanitizeCopies(record.Copies)
end

function InfluencerService.Sell(...: any): number?
	local player, uid = strip(...)
	if typeof(player) ~= "Instance" or not player:IsA("Player") or player.Parent ~= Players then
		return nil
	end
	if type(uid) ~= "string" or #uid == 0 or #uid > 80 then
		return nil
	end
	local now = os.clock()
	if sellBusy[player] or (lastSell[player] and now - lastSell[player] < SELL_COOLDOWN) then
		return nil
	end
	lastSell[player] = now
	sellBusy[player] = true

	local okCarried, carriedRec = svcCall("StealService", "GetCarried", 1, player)
	if okCarried and type(carriedRec) == "table" and carriedRec.Uid == uid then
		sellBusy[player] = nil
		return nil
	end

	local data = getData(player)
	local rec = data and type(data.Influencers) == "table" and data.Influencers[uid]
	if type(rec) ~= "table" or type(rec.Id) ~= "string" or not Config.Influencers[rec.Id] then
		sellBusy[player] = nil
		return nil
	end
	if Config.IsLimited(rec.Id) then
		sellBusy[player] = nil
		notify(player, "Limited influencers can't be sold!", Color3.fromRGB(255, 90, 90))
		return nil
	end
	local refund = InfluencerService.GetSellValue(rec)
	local record = InfluencerService.RemoveInfluencer(player, uid)
	if not record then
		sellBusy[player] = nil
		return nil
	end
	data.Cash = math.floor(tonumber(data.Cash) or 0) + refund
	sellBusy[player] = nil
	local inf = Config.Influencers[record.Id]
	notify(player, `Sold {inf and inf.Name or record.Id} for ${Config.FormatNumber(refund)}`, GREEN)
	push(player)
	return refund
end

----------------------------------------------------------------------
-- Pętle
----------------------------------------------------------------------
-- ułamki dochodu trzymamy w sesji, do danych trafiają tylko całe dolary
local incomeRemainder: { [Player]: number } = setmetatable({}, { __mode = "k" }) :: any
local cashFrac: { [Player]: number } = {}
Players.PlayerRemoving:Connect(function(p)
	cashFrac[p] = nil
	fusion[p] = nil
end)

local function incomeTick(dt: number)
	for _, player in Players:GetPlayers() do
		local data = getData(player)
		if data then
			local ips = InfluencerService.GetIncomePerSecond(player)
			local okCrown, crownMult = svcCall("CrownService", "GetIncomeMult", 1, player)
			if okCrown and type(crownMult) == "number" then
				ips *= crownMult
			end
			local okCut, cut = svcCall("CoopService", "GetCut", 1, player)
			if okCut and type(cut) == "number" then
				ips += cut
			end
			if ips > 0 then
				local exact = ips * dt + (incomeRemainder[player] or 0)
				local amount = math.floor(exact)
				incomeRemainder[player] = exact - amount
				if amount <= 0 then
					continue
				end
				-- stare zapisy mogą mieć ułamki: wyrównaj
				data.Pending = math.floor(tonumber(data.Pending) or 0)
				data.TotalEarned = math.floor(tonumber(data.TotalEarned) or 0)
				local okPass, auto = svcCall("MonetizationService", "HasPass", 2, player, "AutoCollect")
				if okPass and auto == true then
					-- keep Cash whole; carry the fraction to the next tick
					local total = (cashFrac[player] or 0) + amount
					local whole = math.floor(total)
					cashFrac[player] = total - whole
					data.Cash = math.floor(tonumber(data.Cash) or 0) + whole
				else
					data.Pending = (tonumber(data.Pending) or 0) + amount
				end
				data.TotalEarned = (tonumber(data.TotalEarned) or 0) + amount
				pushThrottled(player)
			end
		end
	end
end

local function liveLabelTick(blink: boolean, updateViews: boolean)
	for key, st in liveLabels do
		if not key.Parent then
			liveLabels[key] = nil
			continue
		end
		if st.Rec then
			st.Rec.TextTransparency = blink and 0.6 or 0
		end
		if updateViews then
			st.Views += math.random(1, 5) * st.Rate
			st.ViewsLabel.Text = "👁 " .. Config.FormatNumber(st.Views) .. " views"
		end
	end
end

local function rainbowTick(t: number)
	local c = Color3.fromHSV((t * 0.15) % 1, 0.85, 1)
	for item in rainbowItems do
		if not item.Parent then
			rainbowItems[item] = nil
		elseif item:IsA("Highlight") then
			item.FillColor = c
			item.OutlineColor = c
		elseif item:IsA("ParticleEmitter") then
			item.Color = ColorSequence.new(c, Color3.new(1, 1, 1))
		elseif item:IsA("PointLight") then
			item.Color = c
		end
	end
end

----------------------------------------------------------------------
-- Init / Start
----------------------------------------------------------------------
function InfluencerService:Init()
	NotifyEvent = Remotes.Event("Notify")
	Remotes.Event("SellInfluencer").OnServerEvent:Connect(function(player: Player, uid: any)
		if type(uid) ~= "string" or #uid == 0 or #uid > 80 then
			return
		end
		InfluencerService.Sell(player, uid)
	end)
	Remotes.Event("SetFavorite").OnServerEvent:Connect(function(player: Player, uid: any, on: any)
		if type(uid) ~= "string" or #uid == 0 or #uid > 80 then
			return
		end
		local now = os.clock()
		if lastFav[player] and now - lastFav[player] < 0.2 then
			return
		end
		lastFav[player] = now
		InfluencerService.SetFavorite(player, uid, on == true)
	end)
	Players.PlayerRemoving:Connect(function(player)
		clearPlayerModels(player)
		lastPush[player] = nil
		pushQueued[player] = nil
		lastSell[player] = nil
		sellBusy[player] = nil
		lastFav[player] = nil
	end)
end

function InfluencerService:Start()
	local plotSvc = Registry.PlotService
	if plotSvc then
		for _, sigName in { "PlotAssigned", "SlotsChanged" } do
			local sig = plotSvc[sigName]
			if type(sig) == "table" and sig.Connect then
				sig:Connect(function(player)
					task.wait() -- pozwól PlotService skończyć budowę slotów
					InfluencerService.RefreshPlot(player)
				end)
			end
		end
	end
	local monSvc = Registry.MonetizationService
	if monSvc and type(monSvc.PassGranted) == "table" and monSvc.PassGranted.Connect then
		monSvc.PassGranted:Connect(function(player, key)
			if key == "ExtraSlots" then
				task.wait(0.2)
				InfluencerService.RefreshPlot(player)
			end
		end)
	end

	-- dla graczy, którzy już mają działkę (gdyby sygnał przeszedł przed Start)
	task.delay(2, function()
		for _, player in Players:GetPlayers() do
			if not plotModels[player] then
				InfluencerService.RefreshPlot(player)
			end
		end
	end)

	-- animacje billboardów / tęczy
	task.spawn(function()
		local blink = false
		local n = 0
		while true do
			task.wait(0.5)
			blink = not blink
			n += 1
			liveLabelTick(blink, n % 4 == 0)
		end
	end)
	task.spawn(function()
		local t0 = os.clock()
		while true do
			task.wait(0.15)
			rainbowTick(os.clock() - t0)
		end
	end)

	-- dochód
	local tick = Config.Game.IncomeTick or 1
	local last = os.clock()
	while true do
		task.wait(tick)
		local now = os.clock()
		local dt = math.min(now - last, tick * 3)
		last = now
		local ok, err = pcall(incomeTick, dt)
		if not ok then
			warn("[InfluencerService] income tick error: " .. tostring(err))
		end
	end
end

return InfluencerService
