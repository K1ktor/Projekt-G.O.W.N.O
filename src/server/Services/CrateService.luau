-- CrateService (Ochne Pixel)
-- Biome-tiered map crates, car trunk & on-foot crate hauling, base auto-delivery,
-- 6 unboxing pads with real timers & stash queue, physical reveal triggers, and crate shop purchases.
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ProximityPromptService = game:GetService("ProximityPromptService")
local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local CrateModels = require(ReplicatedStorage.Shared.CrateModels)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local WorldText = require(ReplicatedStorage.Shared.WorldText)

local CrateService = {}

----------------------------------------------------------------------
-- Constants
----------------------------------------------------------------------
local MAP_DESPAWN = 120 -- s, standard map crate
local EVENT_DESPAWN = 180 -- s, event drop crate
local CRATE_SIZE = 4
local PAD_CRATE_SIZE = 3.6
local CARRY_CRATE_SIZE = 2.2
local HITBOX_SIZE = Vector3.new(6, 7, 6)
local HOVER_HEIGHT = 3.2
local FREE_RADIUS = 22
local CUTSCENE_LOCK_SECONDS = 30 -- interactive hammer scene; client clears it early via CrateCutsceneDone
local ORPHAN_SWEEP_INTERVAL = 10
local REEL_LENGTH = 30
local REEL_WIN_INDEX = 25
local BUY_RATE_MAX = 4
local BUY_RATE_WINDOW = 1
local RARE_ORDER = 4
local LABEL_NAME_H, LABEL_LINE_H = 28, 20 -- pixels, the label over a crate on the map
local ANNOUNCE_MAX_DELAY = 150 -- announce fires when the opener's scene ends (or after this; an AFK opener needs ~60 s + cutscene)
local DELIVERY_INTERVAL = 0.35
local PAD_TICK_INTERVAL = 1.0
local TOAST_COOLDOWN = 2.5
local PROMPT_MAX_VERIFY_DIST = 26

local COL_AMBER = Color3.fromRGB(255, 185, 45)
local COL_READY_GREEN = Color3.fromRGB(90, 255, 125)
local COL_READY_GOLD = Color3.fromRGB(255, 225, 80)
local COL_INFO = Color3.fromRGB(120, 210, 255)
local COL_ERR = Color3.fromRGB(255, 80, 80)

local rng = Random.new()

----------------------------------------------------------------------
-- Types & State
----------------------------------------------------------------------
type CrateInfo = {
	Model: Model,
	CrateId: string,
	IsEvent: boolean,
	Landed: boolean,
	Claimed: boolean,
	HubExtra: boolean?, -- from the hub top-up loop, not counted in MapCrateMax
	Position: Vector3,
	Tweens: { Tween },
	Owner: Player?, -- only this player may load it until OwnerUntil (os.clock)
	OwnerUntil: number?,
}

type SpawnOpts = {
	FromSky: boolean?, -- default true when a position is given
	Hint: string?, -- second line of the label
	Owner: Player?,
	OwnerSeconds: number?,
}

type CarriedCrate = {
	Uid: string,
	CrateId: string,
	Visual: Model?,
}

type PadVisual = {
	Uid: string,
	CrateId: string,
	PlacedAt: number,
	UnlockAt: number,
	Model: Model,
	Prompt: ProximityPrompt,
	StatusLbl: TextLabel,
	FillBar: Frame,
	Pillar: Beam?,
	Rim: BasePart?,
	PadPos: Vector3,
}

local active: { [Model]: CrateInfo } = {}
local carriedCrates: { [Player]: CarriedCrate } = {}
local padModels: { [Player]: { [number]: PadVisual } } = {}
local readyNotified: { [string]: boolean } = {}
local openPadBusy: { [Player]: boolean } = {}
local toastCooldowns: { [Player]: { [string]: number } } = {}
local buyLog: { [Player]: { number } } = {}
local buyBusy: { [Player]: boolean } = {}
local openingUntil: { [Player]: number } = {}
type PendingAnnounce = { Uid: string, Send: () -> (), Sent: boolean }
local pendingAnnounce: { [Player]: { PendingAnnounce } } = {}
local leaving: { [Player]: boolean } = {}
local defaultRimColors: { [BasePart]: Color3 } = setmetatable({}, { __mode = "k" }) :: any

local cratesFolder: Folder
local touchOverlapParams: OverlapParams? = nil

----------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------
local function svc(name: string): any
	return Registry[name]
end

local function tryCall(serviceName: string, fnName: string, ...: any): (boolean, any)
	local s = svc(serviceName)
	if not s or type(s[fnName]) ~= "function" then
		return false, nil
	end
	return pcall(s[fnName], ...)
end

local function newUid(): string
	local ok, uid = tryCall("DataService", "NewUid")
	if ok and type(uid) == "string" and #uid > 0 then
		return uid
	end
	return string.lower(HttpService:GenerateGUID(false):gsub("-", ""):sub(1, 16))
end

local function notify(player: Player, text: string, color: Color3?, duration: number?)
	if player.Parent == Players then
		Remotes.Event("Notify"):FireClient(player, text, color, duration)
	end
end

local function notifyRateLimited(player: Player, key: string, text: string, color: Color3?, duration: number?)
	local perPlayer = toastCooldowns[player]
	if not perPlayer then
		perPlayer = {}
		toastCooldowns[player] = perPlayer
	end
	local now = os.clock()
	if (perPlayer[key] or 0) > now then
		return
	end
	perPlayer[key] = now + TOAST_COOLDOWN
	notify(player, text, color, duration)
end

local function formatDuration(seconds: number): string
	local s = math.max(0, math.floor(seconds))
	if s < 60 then
		return string.format("%ds", s)
	end
	if s >= 3600 then
		local mins = s % 3600 // 60
		return if mins == 0 then string.format("%dh", s // 3600) else string.format("%dh %dm", s // 3600, mins)
	end
	local m = s // 60
	local rem = s % 60
	if rem == 0 then
		return string.format("%dm", m)
	end
	return string.format("%dm %ds", m, rem)
end

local function formatMMSS(seconds: number): string
	local s = math.max(0, math.floor(seconds))
	if s >= 3600 then
		return string.format("%d:%02d:%02d", s // 3600, s % 3600 // 60, s % 60)
	end
	return string.format("%02d:%02d", s // 60, s % 60)
end

local function formatShortTimer(seconds: number): string
	local s = math.max(0, math.floor(seconds))
	return string.format("%d:%02d", s // 60, s % 60)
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

local function lighten(c: Color3, a: number): Color3
	return c:Lerp(Color3.new(1, 1, 1), a)
end

local function brightness(c: Color3): number
	return 0.299 * c.R + 0.587 * c.G + 0.114 * c.B
end

-- crate luck multiplier (x1 = none), see LuckService / Config.Luck
local function getLuck(player: Player?): number
	if not player then
		return 1
	end
	local ok, res = tryCall("LuckService", "GetLuck", player)
	if ok and type(res) == "number" and res == res then
		return math.clamp(res, 1, (Config.Luck and Config.Luck.Max) or 10)
	end
	return 1
end

local function ensureCrateData(data: any)
	if type(data.BaseCrates) ~= "table" then
		data.BaseCrates = {}
	end
	if type(data.CrateStash) ~= "table" then
		data.CrateStash = {}
	end
	if type(data.Stats) ~= "table" then
		data.Stats = {}
	end
end

local function getUnboxPadCount(player: Player): number
	local ok, n = tryCall("PlotService", "GetUnboxPadCount", player)
	if ok and type(n) == "number" and n >= 1 then
		return math.floor(n)
	end
	return Config.Game.BaseUnboxPads or 4
end

local function getUnboxPadCFrames(player: Player): { CFrame }
	local ok, cfs = tryCall("PlotService", "GetUnboxPadCFrames", player)
	if ok and type(cfs) == "table" then
		return cfs
	end
	return {}
end

-- crate stash size: base + Crate Storage / Premium Vault in the player's base
local function maxStashFor(player: Player): number
	local base = Config.Game.MaxCrateStash or 20
	local ok, bonus = tryCall("PlotService", "GetStashBonus", player)
	if ok and type(bonus) == "number" and bonus > 0 then
		return base + math.floor(bonus)
	end
	return base
end

local function calcOpenTime(player: Player, crateId: string): number
	local crate = Config.Crates[crateId]
	local base = crate and tonumber(crate.OpenTime) or 0
	if base <= 0 then
		return 0
	end
	-- the very first crate opens right away, also when it is a gold one: no waiting in the first minute
	local ds = svc("DataService")
	local data = ds and ds.Get(player)
	local stats = data and data.Stats
	if type(stats) == "table" and (tonumber(stats.CratesOpened) or 0) == 0 and (tonumber(stats.CratesDelivered) or 0) == 0 then
		return 0
	end
	-- Timer Booster in the player's base (PlotService, up to -25%)
	local okB, bonus = tryCall("PlotService", "GetUnboxSpeedBonus", player)
	if okB and type(bonus) == "number" and bonus > 0 then
		base *= 1 - math.clamp(bonus, 0, 0.5)
	end
	local ok, isVip = tryCall("MonetizationService", "HasPass", player, "VIP")
	if ok and isVip == true then
		local mult = Config.Game.VipUnboxSpeedMult or 0.75
		return math.max(1, math.floor(base * mult))
	end
	return math.max(1, math.floor(base))
end

local function getVehicleModel(player: Player): Model?
	local ok, veh = tryCall("VehicleService", "GetVehicle", player)
	if ok and typeof(veh) == "Instance" and veh:IsA("Model") and veh.Parent ~= nil then
		return veh
	end
	return nil
end

local function getVehicleTrunk(player: Player): { any }
	local ok, trunk = tryCall("VehicleService", "GetCrateTrunk", player)
	if ok and type(trunk) == "table" then
		return trunk
	end
	return {}
end

local function getVehicleCrateCap(player: Player, veh: Model?): number
	local ok, cap = tryCall("VehicleService", "GetCrateCapacity", player)
	if ok and type(cap) == "number" then
		return math.max(0, math.floor(cap))
	end
	if veh then
		local attr = tonumber(veh:GetAttribute("CrateTrunkMax")) or tonumber(veh:GetAttribute("CrateCapacity"))
		if attr then
			return math.max(0, math.floor(attr))
		end
		local vid = veh:GetAttribute("VehicleId")
		local vdef = type(vid) == "string" and Config.Vehicles[vid]
		if vdef and type(vdef.CrateSlots) == "number" then
			return math.max(0, math.floor(vdef.CrateSlots))
		end
	end
	return 1
end

local function buildCarrySnapshot(player: Player): { Count: number, Max: number, Items: { string } }
	if typeof(player) ~= "Instance" or not player:IsA("Player") then
		return { Count = 0, Max = 1, Items = {} }
	end
	local veh = getVehicleModel(player)
	local carried = carriedCrates[player]
	if veh then
		local trunk = getVehicleTrunk(player)
		local cap = getVehicleCrateCap(player, veh)
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local seated = hum ~= nil and hum.SeatPart ~= nil and hum.SeatPart:IsDescendantOf(veh)
		if #trunk > 0 or seated then
			local items: { string } = {}
			for _, item in trunk do
				if type(item) == "table" and type(item.CrateId) == "string" then
					table.insert(items, item.CrateId)
				elseif type(item) == "string" then
					table.insert(items, item)
				end
			end
			if carried then
				table.insert(items, carried.CrateId)
				return { Count = #items, Max = math.max(cap, #items), Items = items }
			end
			return { Count = #trunk, Max = cap, Items = items }
		elseif carried then
			return { Count = 1, Max = 1, Items = { carried.CrateId } }
		else
			return { Count = 0, Max = cap, Items = {} }
		end
	elseif carried then
		return { Count = 1, Max = 1, Items = { carried.CrateId } }
	end
	return { Count = 0, Max = 1, Items = {} }
end

local function syncCarryAttributes(player: Player)
	if player.Parent ~= Players then
		return
	end
	local snap = buildCarrySnapshot(player)
	local prevCount = player:GetAttribute("CrateCarryCount")
	local prevMax = player:GetAttribute("CrateCarryMax")
	local changed = false
	if prevCount ~= snap.Count then
		player:SetAttribute("CrateCarryCount", snap.Count)
		if prevCount ~= nil then
			changed = true
		end
	end
	if prevMax ~= snap.Max then
		player:SetAttribute("CrateCarryMax", snap.Max)
		if prevMax ~= nil then
			changed = true
		end
	end
	if changed then
		tryCall("DataService", "QueuePush", player)
	end
end

----------------------------------------------------------------------
-- Rolling
----------------------------------------------------------------------
local function rollRarity(crate: any, luck: number): string
	local entries = {}
	for rarityName, w in crate.Odds do
		local r = Config.Rarities[rarityName]
		if r then
			local weight = w * Config.LuckWeightMult(r.Order, luck)
			table.insert(entries, { value = rarityName, weight = weight })
		end
	end
	table.sort(entries, function(a, b)
		return Config.Rarities[a.value].Order < Config.Rarities[b.value].Order
	end)
	return weightedPick(entries) or "Common"
end

-- Only the crate's own characters (Config.CratePool); if a rarity is empty, the nearest one below, then above.
local function pickInfluencer(rarityName: string, crateId: string): any
	local order = Config.Rarities[rarityName] and Config.Rarities[rarityName].Order or 1
	local tries = { order }
	for i = order - 1, 1, -1 do
		table.insert(tries, i)
	end
	for i = order + 1, #Config.RarityList do
		table.insert(tries, i)
	end
	for _, i in tries do
		local pool = Config.CratePool(crateId, Config.RarityList[i])
		if #pool > 0 then
			return pool[rng:NextInteger(1, #pool)]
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

-- Dev console overrides (DevService, Studio/creator only; reset on server restart)
local devUpgradeChance: number? = nil -- 0..1 per hit, nil = Config.CrateUpgrade.ChancePerHit
local devNoPity = false

-- Hidden pity for hammer upgrades, saved in data.CrateUpgradePity = { Count, Threshold }
-- (DataService keeps it out of the client snapshot).
local function newPityThreshold(): number
	local cu = Config.CrateUpgrade or {}
	local lo = math.floor(tonumber(cu.PityMin) or 10)
	local hi = math.max(lo, math.floor(tonumber(cu.PityMax) or 30))
	return rng:NextInteger(lo, hi)
end

local function getPity(data: any): { Count: number, Threshold: number }
	local cu = Config.CrateUpgrade or {}
	local lo = math.floor(tonumber(cu.PityMin) or 10)
	local hi = math.max(lo, math.floor(tonumber(cu.PityMax) or 30))
	local p = data.CrateUpgradePity
	if type(p) ~= "table" then
		p = { Count = 0, Threshold = newPityThreshold() }
		data.CrateUpgradePity = p
	end
	local c = tonumber(p.Count)
	local t = tonumber(p.Threshold)
	p.Count = if c and c == c and c ~= math.huge then math.clamp(math.floor(c), 0, 10_000) else 0
	p.Threshold = if t and t == t and t ~= math.huge then math.clamp(math.floor(t), lo, hi) else newPityThreshold()
	return p
end

-- Hammer upgrades: decided here, up front, so the client can't influence them.
-- Returns the final crate id and a list { {Hit = n, CrateId = id} } for the client animation.
local function rollUpgrades(crateId: string, data: any?): (string, { { Hit: number, CrateId: string } })
	local cu = Config.CrateUpgrade
	local ups = {}
	if type(cu) ~= "table" or type(cu.Next) ~= "table" then
		return crateId, ups
	end
	local pity = if type(data) == "table" and not devNoPity then getPity(data) else nil
	local chancePerHit = devUpgradeChance or cu.ChancePerHit or 0
	local cur = crateId
	for hit = 1, cu.Hits or 4 do
		if #ups >= (cu.MaxUpgrades or 1) then
			break
		end
		local nextId = cu.Next[cur]
		local nextCrate = nextId and Config.Crates[nextId]
		if nextCrate and Config.Crates[cur] and not nextCrate.RobuxProduct and (nextCrate.RequiresRebirths or 0) <= 0 then
			local forced = pity ~= nil and pity.Count >= pity.Threshold
			if forced or rng:NextNumber() < chancePerHit then
				cur = nextId
				table.insert(ups, { Hit = hit, CrateId = nextId })
				if pity then
					pity.Count = 0
					pity.Threshold = newPityThreshold()
				end
			elseif pity then
				pity.Count += 1
			end
		end
	end
	return cur, ups
end

local function sendAnnounce(a: PendingAnnounce)
	if not a.Sent then
		a.Sent = true
		a.Send()
	end
end

-- onlyUid: the opener finished this reveal but stays in the scene (OPEN AGAIN), so keep the queued ones secret
local function flushAnnounces(player: Player, onlyUid: string?)
	local list = pendingAnnounce[player]
	if not list then
		return
	end
	local keep: { PendingAnnounce } = {}
	for _, a in list do
		if onlyUid and a.Uid ~= onlyUid then
			table.insert(keep, a)
		else
			sendAnnounce(a)
		end
	end
	pendingAnnounce[player] = if #keep > 0 then keep else nil
end

-- Legendary+ banner for everyone. A Secret stops the whole server instead (CrateEventService).
local function announcePull(player: Player, infId: string, mutation: string?, crateId: string, text: string, color: Color3)
	tryCall("NewsService", "Drop", player, infId, crateId) -- joke headline on the hub screens, a bit later
	if Config.Influencers[infId].Rarity == "Secret" then
		local ok, shown = tryCall("CrateEventService", "SecretPulled", player, infId, mutation, crateId)
		if ok and shown == true then
			return
		end
	end
	Remotes.Event("Announce"):FireAllClients(text, color)
end

local function roll(crateId: string, player: Player?, luckOverride: number?): (string?, string?)
	local crate = Config.Crates[crateId]
	if not crate then
		return nil, nil
	end
	local luck = if type(luckOverride) == "number" then luckOverride else getLuck(player)
	local rarity = rollRarity(crate, luck)
	local inf = pickInfluencer(rarity, crateId)
	return inf.Id, rollMutation(crate)
end

----------------------------------------------------------------------
-- Opening
----------------------------------------------------------------------
-- quiet = no cutscene (no reel / reveal model / CrateOpened to the client), e.g. Missions "Claim All"
local function openCrateInternal(player: Player, crateId: string, free: boolean?, padPos: Vector3?, skipPush: boolean?, source: string?, quiet: boolean?): any?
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

	local luck = getLuck(player)
	local finalCrateId, upgrades = rollUpgrades(crateId, data)
	local finalCrate = Config.Crates[finalCrateId] or crate
	local infId, mutation = roll(finalCrateId, player, luck)
	if not infId then
		if not free and crate.Price > 0 and not crate.RobuxProduct then
			tryCall("DataService", "AddCash", player, crate.Price)
		end
		return nil
	end

	local wasDiscovered = type(data.Discovered) == "table" and data.Discovered[infId] == true

	data.Stats = data.Stats or {}
	data.Stats.CratesOpened = (data.Stats.CratesOpened or 0) + 1

	local is = svc("InfluencerService")
	local ok, record, dupe = false, nil, nil
	if is and is.AddInfluencer then
		-- Quiet: duplikat (+1★) pokazuje scena otwierania, nie powiadomienie
		ok, record, dupe = pcall(is.AddInfluencer, player, infId, mutation, { Quiet = true })
	end
	if not ok or not record then
		warn("[CrateService] AddInfluencer failed:", record)
		data.Stats.CratesOpened -= 1
		if not free and crate.Price > 0 and not crate.RobuxProduct then
			tryCall("DataService", "AddCash", player, crate.Price)
		end
		notify(player, "Crate opening failed, try again!", COL_ERR)
		return nil
	end

	tryCall("CrateEventService", "CrateOpened", player) -- shared server luck bar

	if quiet then
		if not skipPush then
			tryCall("DataService", "Push", player)
		end
		local inf = Config.Influencers[infId]
		local rarity = inf and Config.Rarities[inf.Rarity]
		if inf and rarity and rarity.Order >= Config.Game.AnnounceRarityOrder then
			local mutText = if mutation and mutation ~= "Normal" then mutation .. " " else ""
			local color = if rarity.Name == "Secret" then Color3.fromRGB(255, 0, 255) else rarity.Color
			announcePull(player, infId, mutation, finalCrateId, string.format("%s pulled %s %s%s from %s!", player.Name, string.upper(rarity.Name), mutText, inf.Name, finalCrate.Name), color)
		end
		return record, { IsNew = not wasDiscovered, CrateId = finalCrateId, Dupe = if type(dupe) == "table" and dupe.Duplicate then dupe else nil }
	end

	-- Reel: 30 ids, winner at index 25
	local reelIds = table.create(REEL_LENGTH)
	for i = 1, REEL_LENGTH do
		if i == REEL_WIN_INDEX then
			reelIds[i] = infId
		else
			reelIds[i] = (roll(finalCrateId, player, luck)) or infId
		end
	end

	-- Reveal template in ReplicatedStorage.CrateReveals[uid] for client animation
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
		local m = isv.BuildInfluencerModel(infId, record.Mutation or mutation, { Copies = record.Copies })
		for _, d in m:GetDescendants() do
			if d:IsA("ProximityPrompt") or d:IsA("Script") then
				d:Destroy()
			end
		end
		m.Name = tostring(record.Uid)
		m.Parent = folder
		Debris:AddItem(m, 120) -- interactive scene + queued crates can take a while
	end)

	openingUntil[player] = os.clock() + CUTSCENE_LOCK_SECONDS
	Remotes.Event("CrateOpened"):FireClient(player, crateId, {
		Uid = record.Uid,
		Id = record.Id or infId,
		Mutation = record.Mutation or mutation,
		IsNew = not wasDiscovered,
		CrateId = finalCrateId,
		Upgrades = upgrades,
		Luck = luck, -- luck used for this roll (client "1 in N")
		Dupe = if type(dupe) == "table" and dupe.Duplicate then dupe else nil, -- duplicate merged: +1★ info
		Copies = if type(dupe) == "table" then dupe.Copies else 1,
		Gacha = true, -- big drops play the crate's own gacha cutscene, and the music never ducks
		Source = source, -- "shop" = bought with cash via BuyCrate -> client offers OPEN AGAIN
	}, reelIds, padPos)

	if not skipPush then
		tryCall("DataService", "Push", player)
	end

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
			finalCrate.Name
		)
		local color = rarity.Color
		if rarity.Name == "Secret" then
			color = Color3.fromRGB(255, 0, 255)
		end
		-- Don't spoil the opener's suspense cutscene: fire when their scene ends (CrateCutsceneDone)
		local pa: PendingAnnounce = {
			Uid = tostring(record.Uid),
			Sent = false,
			Send = function()
				announcePull(player, infId, mutation, finalCrateId, text, color)
			end,
		}
		local list = pendingAnnounce[player] or {}
		pendingAnnounce[player] = list
		table.insert(list, pa)
		task.delay(ANNOUNCE_MAX_DELAY, sendAnnounce, pa)
	end

	return record
end

----------------------------------------------------------------------
-- Base Unboxing Pads + Stash + Auto-Delivery
----------------------------------------------------------------------
local function findPadRim(player: Player, plot: Model, padIndex: number, padCF: CFrame): BasePart?
	local okPart, padPart = tryCall("PlotService", "GetUnboxPadPart", player, padIndex)
	if okPart and typeof(padPart) == "Instance" then
		local rim = padPart:FindFirstChild("Rim") or padPart:FindFirstChild("Glow")
		if rim and rim:IsA("BasePart") then
			return rim
		end
		if padPart:IsA("BasePart") then
			return padPart
		end
	end

	local unboxFolder = plot:FindFirstChild("UnboxCrates")
	local direct = plot:FindFirstChild("UnboxPad_" .. tostring(padIndex), true)
		or plot:FindFirstChild("UnboxPad" .. tostring(padIndex), true)
	if direct and (not unboxFolder or not direct:IsDescendantOf(unboxFolder)) then
		local rim = direct:FindFirstChild("Rim") or direct:FindFirstChild("Glow")
		if rim and rim:IsA("BasePart") then
			return rim
		end
		if direct:IsA("BasePart") then
			return direct
		end
	end

	local bestRim: BasePart? = nil
	local bestDist = 3.0
	for _, d in plot:GetDescendants() do
		if unboxFolder and d:IsDescendantOf(unboxFolder) then
			continue
		end
		local attrIdx = d:GetAttribute("UnboxPadIndex") or d:GetAttribute("PadIndex")
		if attrIdx == padIndex and d:GetAttribute("CrateId") == nil and d:GetAttribute("SlotIndex") == nil then
			local rim = d:FindFirstChild("Rim") or d:FindFirstChild("Glow")
			if rim and rim:IsA("BasePart") then
				return rim
			elseif d:IsA("BasePart") then
				return d
			end
		end
		if d:IsA("BasePart") and (d.Name == "UnboxPad" or d.Name:sub(1, 8) == "UnboxPad") then
			local dist = (d.Position - padCF.Position).Magnitude
			if dist < bestDist then
				bestDist = dist
				local rim = d:FindFirstChild("Rim") or d:FindFirstChild("Glow")
				bestRim = if rim and rim:IsA("BasePart") then rim else d
			end
		end
	end
	return bestRim
end

local function setRimState(rim: BasePart?, state: "empty" | "locked" | "ready")
	if not rim or not rim.Parent then
		return
	end
	if defaultRimColors[rim] == nil then
		defaultRimColors[rim] = rim.Color
	end
	if state == "ready" then
		rim.Color = COL_READY_GREEN
	elseif state == "locked" then
		rim.Color = COL_AMBER
	else
		local padParent = rim.Parent
		local unlocked = padParent and padParent:GetAttribute("Unlocked")
		if unlocked == true then
			rim.Color = Color3.fromRGB(0, 220, 255)
		elseif unlocked == false then
			rim.Color = Color3.fromRGB(60, 64, 78)
		else
			rim.Color = defaultRimColors[rim]
		end
	end
end

local function clearPadVisual(player: Player, padIndex: number)
	local slots = padModels[player]
	if not slots then
		return
	end
	local pv = slots[padIndex]
	if not pv then
		return
	end
	slots[padIndex] = nil
	if pv.Model and pv.Model.Parent then
		pv.Model:Destroy()
	end
	setRimState(pv.Rim, "empty")
end

local function clearAllPadVisuals(player: Player)
	local slots = padModels[player]
	if slots then
		for idx in slots do
			clearPadVisual(player, idx)
		end
		padModels[player] = nil
	end
	local okPlot, plot = tryCall("PlotService", "GetPlot", player)
	if okPlot and typeof(plot) == "Instance" then
		local f = plot:FindFirstChild("UnboxCrates")
		if f then
			f:ClearAllChildren()
		end
	end
end

local function updatePadVisual(pv: PadVisual, now: number): boolean
	local placedAt = pv.PlacedAt
	local unlockAt = pv.UnlockAt
	local ready = now >= unlockAt
	local remaining = math.max(0, unlockAt - now)
	local duration = math.max(0, unlockAt - placedAt)
	local progress = if ready or duration <= 0 then 1 else math.clamp((now - placedAt) / duration, 0, 1)

	pv.Prompt.Enabled = ready
	if pv.Pillar then
		pv.Pillar.Enabled = ready
	end
	setRimState(pv.Rim, if ready then "ready" else "locked")

	if ready then
		pv.StatusLbl.Text = "✨ READY! [E] OPEN"
		pv.StatusLbl.TextColor3 = COL_READY_GOLD
		pv.FillBar.Size = UDim2.fromScale(1, 1)
		pv.FillBar.BackgroundColor3 = COL_READY_GREEN
	else
		pv.StatusLbl.Text = "⏳ " .. formatMMSS(remaining)
		pv.StatusLbl.TextColor3 = COL_AMBER
		pv.FillBar.Size = UDim2.fromScale(progress, 1)
		pv.FillBar.BackgroundColor3 = COL_AMBER
	end
	return ready
end

local function buildPadVisual(player: Player, plot: Model, unboxFolder: Folder, padIndex: number, padCF: CFrame, entry: any): PadVisual?
	local crate = Config.Crates[entry.CrateId]
	if not crate then
		return nil
	end
	local model = CrateModels.Build(entry.CrateId, PAD_CRATE_SIZE)
	model.Name = "BaseCrate_" .. tostring(padIndex)
	model:SetAttribute("OwnerUserId", player.UserId)
	model:SetAttribute("PadIndex", padIndex)
	model:SetAttribute("CrateId", entry.CrateId)
	model:SetAttribute("CrateUid", entry.Uid)
	model:PivotTo(padCF)

	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
		end
	end

	local rootPart = model.PrimaryPart :: BasePart?
	if not rootPart then
		rootPart = model:FindFirstChildWhichIsA("BasePart", true)
	end
	if not rootPart then
		model:Destroy()
		return nil
	end

	local _, ext = model:GetBoundingBox()
	local height = math.max(ext.Y, 2.6)

	local promptAtt = Instance.new("Attachment")
	promptAtt.Name = "OpenPromptAttachment"
	promptAtt.Position = Vector3.new(0, height * 0.65, 0)
	promptAtt.Parent = rootPart

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "OpenBaseCratePrompt"
	prompt.ActionText = "OPEN"
	prompt.ObjectText = "" -- the label right above says which crate
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("OwnerUserId", player.UserId)
	prompt:SetAttribute("PadIndex", padIndex)
	prompt.Parent = promptAtt

	local bb = Instance.new("BillboardGui")
	bb.Name = "PadStatusGui"
	bb.Adornee = rootPart
	bb.Size = UDim2.fromOffset(220, 74)
	bb.StudsOffsetWorldSpace = Vector3.new(0, height + 1.8, 0)
	bb.MaxDistance = 50
	bb.LightInfluence = 0
	bb.AlwaysOnTop = false
	WorldText.Label(bb, WorldText.Priority.Crate)
	bb.Parent = model

	local nameLbl = Instance.new("TextLabel")
	nameLbl.Name = "CrateName"
	nameLbl.BackgroundTransparency = 1
	nameLbl.Position = UDim2.fromScale(0, 0)
	nameLbl.Size = UDim2.fromScale(1, 0.38)
	nameLbl.Font = Enum.Font.FredokaOne
	nameLbl.TextScaled = true
	nameLbl.Text = crate.Name
	nameLbl.TextColor3 = if brightness(crate.Color) < 0.2 then lighten(crate.Color, 0.55) else crate.Color
	WorldText.Detail(nameLbl, 18)
	nameLbl.Parent = bb
	local stroke1 = Instance.new("UIStroke")
	stroke1.Thickness = 2
	stroke1.Color = Color3.new(0, 0, 0)
	stroke1.Parent = nameLbl

	local statusLbl = Instance.new("TextLabel")
	statusLbl.Name = "StatusText"
	statusLbl.BackgroundTransparency = 1
	statusLbl.Position = UDim2.fromScale(0, 0.38)
	statusLbl.Size = UDim2.fromScale(1, 0.34)
	statusLbl.Font = Enum.Font.GothamBlack
	statusLbl.TextScaled = true
	statusLbl.Text = ""
	statusLbl.TextColor3 = COL_AMBER
	statusLbl.Parent = bb
	local stroke2 = Instance.new("UIStroke")
	stroke2.Thickness = 2
	stroke2.Color = Color3.new(0, 0, 0)
	stroke2.Parent = statusLbl

	local track = Instance.new("Frame")
	track.Name = "ProgressTrack"
	track.BackgroundColor3 = Color3.fromRGB(20, 20, 28)
	track.BackgroundTransparency = 0.15
	track.BorderSizePixel = 0
	track.Position = UDim2.fromScale(0.08, 0.78)
	track.Size = UDim2.fromScale(0.84, 0.16)
	track.ClipsDescendants = true
	track.Parent = bb
	local trackCorner = Instance.new("UICorner")
	trackCorner.CornerRadius = UDim.new(1, 0)
	trackCorner.Parent = track
	local trackStroke = Instance.new("UIStroke")
	trackStroke.Thickness = 1.5
	trackStroke.Color = Color3.new(0, 0, 0)
	trackStroke.Parent = track

	local fillBar = Instance.new("Frame")
	fillBar.Name = "Fill"
	fillBar.BackgroundColor3 = COL_AMBER
	fillBar.BorderSizePixel = 0
	fillBar.Size = UDim2.fromScale(0, 1)
	fillBar.Parent = track
	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(1, 0)
	fillCorner.Parent = fillBar

	-- Vertical light pillar shown when crate is ready
	local b0 = Instance.new("Attachment")
	b0.Name = "ReadyBeamBottom"
	b0.Position = Vector3.new(0, 0.2, 0)
	b0.Parent = rootPart
	local b1 = Instance.new("Attachment")
	b1.Name = "ReadyBeamTop"
	b1.Position = Vector3.new(0, 32, 0)
	b1.Parent = rootPart

	local pillar = Instance.new("Beam")
	pillar.Name = "ReadyPillar"
	pillar.Attachment0 = b0
	pillar.Attachment1 = b1
	pillar.FaceCamera = true
	pillar.LightEmission = 1
	pillar.LightInfluence = 0
	pillar.Width0 = 3.0
	pillar.Width1 = 0.9
	pillar.Segments = 1
	pillar.Color = ColorSequence.new(COL_READY_GREEN, COL_READY_GOLD)
	pillar.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	pillar.Enabled = false
	pillar.Parent = rootPart

	model.Parent = unboxFolder

	local rim = findPadRim(player, plot, padIndex, padCF)
	local placedAt = tonumber(entry.PlacedAt) or os.time()
	local unlockAt = tonumber(entry.UnlockAt) or placedAt
	local pv: PadVisual = {
		Uid = tostring(entry.Uid),
		CrateId = entry.CrateId,
		PlacedAt = placedAt,
		UnlockAt = unlockAt,
		Model = model,
		Prompt = prompt,
		StatusLbl = statusLbl,
		FillBar = fillBar,
		Pillar = pillar,
		Rim = rim,
		PadPos = padCF.Position,
	}
	updatePadVisual(pv, os.time())
	return pv
end

local function promoteStashToPads(player: Player, data: any): boolean
	ensureCrateData(data)
	if #data.CrateStash == 0 then
		return false
	end
	local padCount = getUnboxPadCount(player)
	local promoted = false
	local now = os.time()
	for i = 1, padCount do
		local key = tostring(i)
		if data.BaseCrates[key] == nil and #data.CrateStash > 0 then
			local nextItem = table.remove(data.CrateStash, 1)
			if type(nextItem) == "table" and type(nextItem.CrateId) == "string" and Config.Crates[nextItem.CrateId] then
				local uid = if type(nextItem.Uid) == "string" and #nextItem.Uid > 0 then nextItem.Uid else newUid()
				local openSec = calcOpenTime(player, nextItem.CrateId)
				local entry = {
					Uid = uid,
					CrateId = nextItem.CrateId,
					PlacedAt = now,
					UnlockAt = now + openSec,
				}
				data.BaseCrates[key] = entry
				if openSec <= 0 then
					readyNotified[uid] = true
				end
				promoted = true
			end
		end
	end
	return promoted
end

local function refreshBasePads(player: Player)
	if player.Parent ~= Players then
		clearAllPadVisuals(player)
		return
	end
	local ds = svc("DataService")
	local data = ds and ds.Get(player)
	local okPlot, plot = tryCall("PlotService", "GetPlot", player)
	if not data or not okPlot or typeof(plot) ~= "Instance" or not plot:IsA("Model") then
		clearAllPadVisuals(player)
		return
	end

	ensureCrateData(data)
	local padCFrames = getUnboxPadCFrames(player)
	local padCount = math.min(getUnboxPadCount(player), #padCFrames)
	local maxPads = Config.Game.MaxUnboxPads or 6
	local relocated = false

	-- Relocate any crate stranded on pads that are now locked (e.g. after Rebirth)
	for k = padCount + 1, maxPads do
		local key = tostring(k)
		local stranded = data.BaseCrates[key]
		if type(stranded) == "table" and type(stranded.CrateId) == "string" and Config.Crates[stranded.CrateId] then
			local movedToPad = false
			for j = 1, padCount do
				local jKey = tostring(j)
				if data.BaseCrates[jKey] == nil then
					data.BaseCrates[jKey] = stranded
					data.BaseCrates[key] = nil
					movedToPad = true
					relocated = true
					break
				end
			end
			if not movedToPad and #data.CrateStash < Config.Game.CrateStashHardCap then
				local uid = if type(stranded.Uid) == "string" and #stranded.Uid > 0 then stranded.Uid else newUid()
				table.insert(data.CrateStash, 1, { Uid = uid, CrateId = stranded.CrateId })
				data.BaseCrates[key] = nil
				relocated = true
			end
		elseif stranded ~= nil then
			data.BaseCrates[key] = nil
			relocated = true
		end
	end

	local promoted = promoteStashToPads(player, data)

	local unboxFolder = plot:FindFirstChild("UnboxCrates") :: Folder?
	if not unboxFolder then
		unboxFolder = Instance.new("Folder")
		;(unboxFolder :: Folder).Name = "UnboxCrates"
		;(unboxFolder :: Folder).Parent = plot
	end

	local slots = padModels[player]
	if not slots then
		slots = {}
		padModels[player] = slots
	end

	-- Remove visuals for pads that are no longer unlocked (e.g. after Rebirth)
	for existingIdx in slots do
		if existingIdx < 1 or existingIdx > padCount then
			clearPadVisual(player, existingIdx)
		end
	end

	local now = os.time()
	for i = 1, padCount do
		local key = tostring(i)
		local entry = data.BaseCrates[key]
		local padCF = padCFrames[i]
		if type(entry) ~= "table" or type(entry.CrateId) ~= "string" or not Config.Crates[entry.CrateId] then
			if entry ~= nil then
				data.BaseCrates[key] = nil
			end
			clearPadVisual(player, i)
			setRimState(findPadRim(player, plot, i, padCF), "empty")
		else
			if type(entry.Uid) ~= "string" or #entry.Uid == 0 then
				entry.Uid = newUid()
			end
			local cur = slots[i]
			if cur and cur.Uid == entry.Uid and cur.CrateId == entry.CrateId and cur.Model.Parent == unboxFolder and (cur.PadPos - padCF.Position).Magnitude < 0.25 then
				cur.PlacedAt = tonumber(entry.PlacedAt) or cur.PlacedAt
				cur.UnlockAt = tonumber(entry.UnlockAt) or cur.UnlockAt
				if not cur.Rim or not cur.Rim.Parent then
					cur.Rim = findPadRim(player, plot, i, padCF)
				end
				updatePadVisual(cur, now)
			else
				clearPadVisual(player, i)
				local pv = buildPadVisual(player, plot, unboxFolder :: Folder, i, padCF, entry)
				if pv then
					slots[i] = pv
				end
			end
		end
	end

	if promoted or relocated then
		tryCall("DataService", "Push", player)
	end
end

local function triggerDeliverSFX(player: Player)
	local okDz, dropZone = tryCall("PlotService", "GetCrateDropZone", player)
	if okDz and typeof(dropZone) == "Instance" and dropZone.Parent then
		if CollectionService:HasTag(dropZone, "SFX:CrateDeliver") then
			CollectionService:RemoveTag(dropZone, "SFX:CrateDeliver")
		end
		CollectionService:AddTag(dropZone, "SFX:CrateDeliver")
		return
	end
	local pos: Vector3? = nil
	if okDz and typeof(dropZone) == "CFrame" then
		pos = dropZone.Position
	elseif okDz and typeof(dropZone) == "Vector3" then
		pos = dropZone
	else
		local okPlot, plot = tryCall("PlotService", "GetPlot", player)
		if okPlot and typeof(plot) == "Instance" then
			local dz = plot:FindFirstChild("CrateDropZone", true) or plot:FindFirstChild("Entrance", true) or (plot :: Model).PrimaryPart
			if dz and dz:IsA("BasePart") then
				if CollectionService:HasTag(dz, "SFX:CrateDeliver") then
					CollectionService:RemoveTag(dz, "SFX:CrateDeliver")
				end
				CollectionService:AddTag(dz, "SFX:CrateDeliver")
				return
			end
		end
	end
	if pos then
		local holder = Instance.new("Part")
		holder.Name = "CrateDeliverSFX"
		holder.Size = Vector3.new(0.2, 0.2, 0.2)
		holder.Transparency = 1
		holder.Anchored = true
		holder.CanCollide = false
		holder.CanTouch = false
		holder.CanQuery = false
		holder.Position = pos
		holder.Parent = workspace
		CollectionService:AddTag(holder, "SFX:CrateDeliver")
		Debris:AddItem(holder, 1)
	end
end

local function countFreeBaseSlots(player: Player, data: any): number
	ensureCrateData(data)
	local padCount = getUnboxPadCount(player)
	local freePads = 0
	for i = 1, padCount do
		if data.BaseCrates[tostring(i)] == nil then
			freePads += 1
		end
	end
	local maxStash = maxStashFor(player)
	local freeStash = math.max(0, maxStash - #data.CrateStash)
	return freePads + freeStash
end

local function deliverCratesToBase(player: Player, items: { any }, silent: boolean?): ({ { PadIndex: number, Entry: any } }, { any }, { any })
	local placed: { { PadIndex: number, Entry: any } } = {}
	local stashed: { any } = {}
	local overflow: { any } = {}
	if type(items) ~= "table" or #items == 0 then
		return placed, stashed, overflow
	end
	local ds = svc("DataService")
	local data = ds and ds.Get(player)
	if not data then
		return placed, stashed, items
	end
	ensureCrateData(data)

	local padCount = getUnboxPadCount(player)
	local maxStash = maxStashFor(player)
	local now = os.time()

	for _, raw in items do
		if type(raw) ~= "table" or type(raw.CrateId) ~= "string" or not Config.Crates[raw.CrateId] then
			continue
		end
		local crateId = raw.CrateId
		local uid = if type(raw.Uid) == "string" and #raw.Uid > 0 then raw.Uid else newUid()

		local placedIdx: number? = nil
		for i = 1, padCount do
			if data.BaseCrates[tostring(i)] == nil then
				placedIdx = i
				break
			end
		end

		if placedIdx then
			local openSec = calcOpenTime(player, crateId)
			local entry = {
				Uid = uid,
				CrateId = crateId,
				PlacedAt = now,
				UnlockAt = now + openSec,
			}
			data.BaseCrates[tostring(placedIdx)] = entry
			if openSec <= 0 then
				readyNotified[uid] = true
			end
			table.insert(placed, { PadIndex = placedIdx, Entry = entry })
		elseif #data.CrateStash < maxStash then
			local stEntry = { Uid = uid, CrateId = crateId }
			table.insert(data.CrateStash, stEntry)
			table.insert(stashed, stEntry)
		else
			table.insert(overflow, { Uid = uid, CrateId = crateId })
		end
	end

	local deliveredCount = #placed + #stashed
	if deliveredCount > 0 then
		data.Stats.CratesDelivered = (tonumber(data.Stats.CratesDelivered) or 0) + deliveredCount
		refreshBasePads(player)
		if not silent then
			triggerDeliverSFX(player)
		end
		syncCarryAttributes(player)
		tryCall("DataService", "Push", player)
	end

	return placed, stashed, overflow
end

local function openBaseCrate(player: Player, padIndex: any, requireNearPad: boolean?)
	if typeof(player) ~= "Instance" or not player:IsA("Player") or player.Parent ~= Players then
		return
	end
	if type(padIndex) ~= "number" or padIndex ~= padIndex then
		return
	end
	padIndex = math.floor(padIndex)
	local padCount = getUnboxPadCount(player)
	if padIndex < 1 or padIndex > padCount then
		return
	end
	if openPadBusy[player] then
		return
	end

	local ds = svc("DataService")
	local data = ds and ds.Get(player)
	if not data then
		return
	end
	ensureCrateData(data)

	local key = tostring(padIndex)
	local entry = data.BaseCrates[key]
	if type(entry) ~= "table" or type(entry.CrateId) ~= "string" then
		return
	end
	local crate = Config.Crates[entry.CrateId]
	if not crate then
		data.BaseCrates[key] = nil
		refreshBasePads(player)
		return
	end

	local now = os.time()
	local unlockAt = tonumber(entry.UnlockAt) or 0
	if now < unlockAt then
		notifyRateLimited(player, "pad_locked_" .. key, string.format("⏳ %s unlocks in %s!", crate.Name, formatMMSS(unlockAt - now)), COL_AMBER, 3)
		return
	end

	local slots = padModels[player]
	local pv = slots and slots[padIndex]
	local cfs = getUnboxPadCFrames(player)
	local padWorldPos: Vector3? = if cfs[padIndex] then cfs[padIndex].Position elseif pv then pv.PadPos else nil

	if requireNearPad and padWorldPos then
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if not root or not hum or hum.Health <= 0 or (root.Position - padWorldPos).Magnitude > PROMPT_MAX_VERIFY_DIST then
			return
		end
	end

	if os.clock() < (openingUntil[player] or 0) then
		notifyRateLimited(player, "crate_cutscene_busy", "⏳ Wait for the current crate cutscene to finish!", COL_AMBER, 3)
		return
	end

	openPadBusy[player] = true
	data.BaseCrates[key] = nil
	if type(entry.Uid) == "string" then
		readyNotified[entry.Uid] = nil
	end
	clearPadVisual(player, padIndex)

	local record = openCrateInternal(player, entry.CrateId, true, padWorldPos, true)
	if not record then
		data.BaseCrates[key] = entry
		refreshBasePads(player)
		openPadBusy[player] = nil
		return
	end

	-- Immediately promote next crate from stash onto the freed pad (starts its timer now!)
	if #data.CrateStash > 0 then
		local nextItem = table.remove(data.CrateStash, 1)
		if type(nextItem) == "table" and type(nextItem.CrateId) == "string" and Config.Crates[nextItem.CrateId] then
			local now2 = os.time()
			local uid2 = if type(nextItem.Uid) == "string" and #nextItem.Uid > 0 then nextItem.Uid else newUid()
			local openSec = calcOpenTime(player, nextItem.CrateId)
			data.BaseCrates[key] = {
				Uid = uid2,
				CrateId = nextItem.CrateId,
				PlacedAt = now2,
				UnlockAt = now2 + openSec,
			}
			if openSec <= 0 then
				readyNotified[uid2] = true
			end
		end
	end

	refreshBasePads(player)
	tryCall("DataService", "Push", player)
	openPadBusy[player] = nil
end

----------------------------------------------------------------------
-- Shop Purchase (Opens Immediately)
----------------------------------------------------------------------
local function onBuyCrate(player: Player, crateId: any)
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
	if crate.RewardOnly then
		notify(player, crate.Name .. " can't be bought: invite friends to get it!", Color3.fromRGB(60, 200, 255))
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
		notify(player, string.format("%s unlocks at Rebirth %d!", crate.Name, needRebirths), COL_ERR)
		return
	end

	-- Roblox rules: no random items for cash bought with Robux on accounts where they are restricted
	local policy = svc("PaidPolicyService")
	local allowed, why = false, "Crates are not ready yet, try again in a moment."
	if policy then
		allowed, why = policy.CanSpendOnRandom(player)
	end
	if not allowed then
		notify(player, why, COL_ERR)
		return
	end

	if os.clock() < (openingUntil[player] or 0) then
		notifyRateLimited(player, "crate_cutscene_busy", "⏳ Wait for the current crate cutscene to finish!", COL_AMBER, 3)
		return
	end

	buyBusy[player] = true
	local okSpend, spent = pcall(ds.SpendCash, player, crate.Price)
	if not okSpend or not spent then
		buyBusy[player] = nil
		notify(player, "Not enough cash for " .. crate.Name .. "!", COL_ERR)
		return
	end

	local okOpen, record = pcall(openCrateInternal, player, crateId, false, nil, false, "shop")
	buyBusy[player] = nil
	if not okOpen then
		warn("[CrateService] BuyCrate open error:", record)
		if crate.Price > 0 then
			tryCall("DataService", "AddCash", player, crate.Price)
		end
		notify(player, "Crate opening failed, try again!", COL_ERR)
		return
	end
end

----------------------------------------------------------------------
-- On-Foot Carry Visuals & Character Lifecycle
----------------------------------------------------------------------
local function destroyCarriedVisual(carried: CarriedCrate?)
	if carried and carried.Visual and carried.Visual.Parent then
		carried.Visual:Destroy()
	end
	if carried then
		carried.Visual = nil
	end
end

local function attachCarriedVisual(player: Player, crateId: string): Model?
	local char = player.Character
	if not char then
		return nil
	end
	local hrp = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hrp then
		return nil
	end
	local visual = CrateModels.Build(crateId, CARRY_CRATE_SIZE)
	visual.Name = "CarriedCrate"
	for _, d in visual:GetDescendants() do
		if d:IsA("ProximityPrompt") or d:IsA("Script") or d:IsA("LocalScript") or d:IsA("BillboardGui") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.CastShadow = false
		end
	end
	-- Position cleanly above/behind character torso (backpack-style so it doesn't collide with head/stolen influencer)
	visual:PivotTo(hrp.CFrame * CFrame.new(0, 0.35, 1.55))
	CrateModels.WeldTo(visual, hrp)
	visual.Parent = char
	return visual
end

local function tryTransferCarryToVehicle(player: Player, hum: Humanoid)
	local carried = carriedCrates[player]
	if not carried then
		return
	end
	local seat = hum.SeatPart
	if not seat then
		return
	end
	local veh = getVehicleModel(player)
	if not veh or not seat:IsDescendantOf(veh) then
		return
	end
	local okLoad, loaded = tryCall("VehicleService", "LoadCrate", player, { Uid = carried.Uid, CrateId = carried.CrateId })
	if okLoad and loaded == true then
		destroyCarriedVisual(carried)
		carriedCrates[player] = nil
		local pos = (veh.PrimaryPart and veh.PrimaryPart.Position) or seat.Position
		Sounds.PlayAt("CargoLoad", pos)
		syncCarryAttributes(player)
		tryCall("DataService", "Push", player)
	else
		syncCarryAttributes(player)
	end
end

local function hookPlayerCharacter(player: Player, char: Model)
	task.spawn(function()
		local hrp = char:WaitForChild("HumanoidRootPart", 5)
		local hum = char:WaitForChild("Humanoid", 5) :: Humanoid?
		if not hrp or not hum or player.Parent ~= Players then
			return
		end
		local carried = carriedCrates[player]
		if carried then
			destroyCarriedVisual(carried)
			carried.Visual = attachCarriedVisual(player, carried.CrateId)
		end
		hum:GetPropertyChangedSignal("SeatPart"):Connect(function()
			tryTransferCarryToVehicle(player, hum)
			syncCarryAttributes(player)
		end)
		syncCarryAttributes(player)
	end)
end

-- Crates that have nowhere else to go (the player leaves with them, or the car they were in is gone):
-- they go to the stash also when it is full, so none is lost. It just takes no new ones until it empties.
local function stashItemsIntoData(data: any, items: { any })
	if type(data) ~= "table" or #items == 0 then
		return
	end
	ensureCrateData(data)
	for _, raw in items do
		if type(raw) ~= "table" or type(raw.CrateId) ~= "string" or not Config.Crates[raw.CrateId] then
			continue
		end
		if #data.CrateStash >= Config.Game.CrateStashHardCap then
			break
		end
		local uid = if type(raw.Uid) == "string" and #raw.Uid > 0 then raw.Uid else newUid()
		table.insert(data.CrateStash, { Uid = uid, CrateId = raw.CrateId })
	end
end

----------------------------------------------------------------------
-- Map Crate Model
----------------------------------------------------------------------
local function raycastGround(pos: Vector3): RaycastResult?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude: { Instance } = { cratesFolder }
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(exclude, p.Character)
		end
	end
	local vf = workspace:FindFirstChild("Vehicles")
	if vf then
		table.insert(exclude, vf)
	end
	params.FilterDescendantsInstances = exclude
	params.IgnoreWater = true
	return workspace:Raycast(pos + Vector3.new(0, 25, 0), Vector3.new(0, -60, 0), params)
end

local function hasGroundAt(pos: Vector3): Vector3?
	local result = raycastGround(pos)
	if result and result.Position.Y >= pos.Y - 10 then
		return result.Position
	end
	return nil
end

local function groundAt(pos: Vector3): Vector3
	local result = raycastGround(pos)
	if result and result.Position.Y >= pos.Y - 10 then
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

local function buildCrateModel(crate: any, isEvent: boolean, startCF: CFrame): (Model, Part, Part, Motor6D, Part)
	local model = Instance.new("Model")
	model.Name = "MapCrate_" .. crate.Id
	model:SetAttribute("CrateId", crate.Id)
	model:SetAttribute("IsEvent", isEvent)

	local trimColor = lighten(crate.Color, 0.35)
	if brightness(crate.Color) < 0.15 then
		trimColor = Color3.fromRGB(170, 90, 255)
	end

	local root = makePart({
		Name = "Root",
		Size = HITBOX_SIZE,
		Transparency = 1,
		Anchored = true,
		CanCollide = false,
		CanTouch = true,
		CanQuery = false,
		CFrame = startCF,
	})
	root.Parent = model
	model.PrimaryPart = root

	local box = makePart({
		Name = "Box",
		Size = Vector3.new(CRATE_SIZE, CRATE_SIZE, CRATE_SIZE),
		Color = crate.Color,
		Material = crateMaterial(crate.Id),
		Anchored = false,
		Massless = true,
		CanCollide = false,
		CanTouch = false,
		CanQuery = false,
		Reflectance = if crate.Id == "diamond" or crate.Id == "gold" then 0.15 else 0,
		CFrame = startCF,
	})
	box.Transparency = 1
	box.Parent = model

	local motor = Instance.new("Motor6D")
	motor.Name = "Spin"
	motor.Part0 = root
	motor.Part1 = box
	motor.C0 = CFrame.new()
	motor.C1 = CFrame.new()
	motor.Parent = root

	local visual = CrateModels.Build(crate.Id, CRATE_SIZE)
	visual.Name = "Visual"
	visual:PivotTo(box.CFrame * CFrame.new(0, -CRATE_SIZE / 2, 0))
	CrateModels.WeldTo(visual, box)
	visual.Parent = model

	local light = Instance.new("PointLight")
	light.Color = trimColor
	light.Range = 12
	light.Brightness = 1.2
	light.Shadows = false
	light.Parent = box

	-- From afar only the name, and only for crates worth a detour. The timer comes up close to it, the "how to" only for
	-- beginners. The lines stand on the bottom edge, so a hidden one leaves no gap.
	local bb = Instance.new("BillboardGui")
	bb.Name = "Label"
	bb.Size = UDim2.fromOffset(220, LABEL_NAME_H + 2 * LABEL_LINE_H)
	bb.StudsOffset = Vector3.new(0, 3.4, 0)
	bb.SizeOffset = Vector2.new(0, 0.5)
	bb.MaxDistance = if crate.Order >= RARE_ORDER or isEvent then 130 else 60
	bb.LightInfluence = 0
	bb.AlwaysOnTop = false
	local list = Instance.new("UIListLayout")
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.VerticalAlignment = Enum.VerticalAlignment.Bottom
	list.Parent = bb
	WorldText.Label(bb, if isEvent then WorldText.Priority.Event else WorldText.Priority.Crate, false, LABEL_NAME_H)
	bb.Parent = root

	local function line(order: number, height: number, text: string, color: Color3, font: Enum.Font): TextLabel
		local l = Instance.new("TextLabel")
		l.LayoutOrder = order
		l.BackgroundTransparency = 1
		l.Size = UDim2.new(1, 0, 0, height)
		l.Font = font
		l.TextScaled = true
		l.Text = text
		l.TextColor3 = color
		l.Parent = bb
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 2
		stroke.Color = if brightness(color) > 0.25 then Color3.new(0, 0, 0) else Color3.new(1, 1, 1)
		stroke.Parent = l
		return l
	end
	line(1, LABEL_NAME_H, crate.Name, if brightness(crate.Color) < 0.15 then trimColor else crate.Color, Enum.Font.FredokaOne)
	local openTime = tonumber(crate.OpenTime) or 0
	if openTime > 0 then
		WorldText.Detail(line(2, LABEL_LINE_H, "⏳ " .. formatDuration(openTime), COL_AMBER, Enum.Font.GothamBlack), 30)
	end
	local hint = line(3, LABEL_LINE_H, "👣 TOUCH OR DRIVE IN", Color3.new(1, 1, 1), Enum.Font.GothamBold)
	hint.Name = "Hint"
	WorldText.Detail(hint, 30, true)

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

-- Bobbing and spinning is done by every client for the crates near it (client/IdleAnims). As server tweens it was
-- sent to everybody all the time, for up to 44 crates.
local function startIdleAnimation(model: Model)
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	model:AddTag("AnimCrate")
end

local function stopTweens(info: CrateInfo)
	for _, tw in info.Tweens do
		tw:Cancel()
	end
	table.clear(info.Tweens)
end

----------------------------------------------------------------------
-- Effects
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
	if not model or not model.Parent then
		return
	end
	model:SetAttribute("DespawningAt", os.clock())
	local root = model.PrimaryPart
	if root then
		root.CanTouch = false
		root.CanCollide = false
		root.CanQuery = false
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanTouch = false
			d.CanCollide = false
			d.CanQuery = false
			if d.Transparency < 1 then
				TweenService:Create(d, TweenInfo.new(0.45), { Transparency = 1 }):Play()
			end
		elseif
			d:IsA("BillboardGui")
			or d:IsA("SurfaceGui")
			or d:IsA("Beam")
			or d:IsA("PointLight")
			or d:IsA("SpotLight")
			or d:IsA("SurfaceLight")
			or d:IsA("ParticleEmitter")
		then
			(d :: any).Enabled = false
		elseif d:IsA("Sound") then
			d:Stop()
		end
	end
	Debris:AddItem(model, 0.7)
	task.delay(0.55, function()
		if model.Parent then
			model:Destroy()
		end
	end)
end

----------------------------------------------------------------------
-- Touch / Pickup into Vehicle Trunk or On-Foot Carry
----------------------------------------------------------------------
local function resolveTouch(hit: BasePart): (Player?, boolean)
	local vehFolder = workspace:FindFirstChild("Vehicles")
	local node: Instance? = hit
	while node and node ~= workspace do
		if node:IsA("Model") then
			local p = Players:GetPlayerFromCharacter(node)
			if p then
				local hum = node:FindFirstChildOfClass("Humanoid")
				if hum and hum.Health > 0 then
					local seat = hum.SeatPart
					if seat then
						local ownVeh = getVehicleModel(p)
						if (ownVeh and seat:IsDescendantOf(ownVeh)) or (vehFolder and seat:IsDescendantOf(vehFolder)) then
							local seatModel: Instance? = seat
							while seatModel and seatModel ~= workspace do
								if seatModel:IsA("Model") and seatModel:GetAttribute("OwnerUserId") == p.UserId then
									return p, true
								end
								seatModel = seatModel.Parent
							end
						end
					end
					return p, false
				end
				return nil, false
			end

			local ownerId = node:GetAttribute("OwnerUserId")
			if ownerId ~= nil and node:GetAttribute("InfluencerId") == nil and node:GetAttribute("Index") == nil then
				local isVeh = (vehFolder ~= nil and node:IsDescendantOf(vehFolder))
					or node:GetAttribute("VehicleId") ~= nil
					or node:FindFirstChildWhichIsA("VehicleSeat", true) ~= nil
				if isVeh then
					local uid = tonumber(ownerId)
					local owner = if uid then Players:GetPlayerByUserId(uid) else nil
					if owner and owner.Parent == Players then
						local char = owner.Character
						local hum = char and char:FindFirstChildOfClass("Humanoid")
						if hum and hum.Health > 0 then
							return owner, true
						end
					end
					return nil, false
				end
			end
		end
		node = node.Parent
	end
	return nil, false
end

local function isReserved(info: CrateInfo): boolean
	return info.OwnerUntil ~= nil and os.clock() < info.OwnerUntil
end

-- the crate goes into the player's car or hands; false = it stays where it is
local function takeCrate(info: CrateInfo, player: Player, viaVehicle: boolean): boolean
	if player:GetAttribute("InRace") then
		return false -- racers drive past crates (RaceService)
	end
	local ds = svc("DataService")
	if not ds or not ds.Get(player) then
		return false
	end
	local crate = Config.Crates[info.CrateId]
	if not crate then
		return false
	end
	if isReserved(info) and info.Owner ~= player then
		notifyRateLimited(player, "crate_reserved", "🔒 Not yours yet! Free for everyone in a few seconds.", COL_AMBER, 2.5)
		return false
	end

	if viaVehicle then
		local okLoad, loaded = tryCall("VehicleService", "LoadCrate", player, {
			Uid = newUid(),
			CrateId = info.CrateId,
		})
		if not okLoad or loaded == false then
			notifyRateLimited(player, "trunk_full", "📦 Trunk FULL! Deliver crates to your Base Drop-Off!", COL_AMBER, 3)
			return false
		end
	else
		if carriedCrates[player] ~= nil then
			notifyRateLimited(player, "hands_full", "📦 Hands FULL (1/1)! Return to base or spawn a car (F)!", COL_AMBER, 3)
			return false
		end
		local visual = attachCarriedVisual(player, info.CrateId)
		carriedCrates[player] = {
			Uid = newUid(),
			CrateId = info.CrateId,
			Visual = visual,
		}
	end

	info.Claimed = true
	active[info.Model] = nil

	local root = info.Model.PrimaryPart
	local pos = if root then root.Position else info.Position
	pickupEffect(pos, crate.Color or Color3.new(1, 1, 1))
	Sounds.PlayAt("CargoLoad", pos)
	fadeAndDestroy(info)

	syncCarryAttributes(player)
	tryCall("DataService", "Push", player)
	notify(player, "📦 Loaded " .. crate.Name .. "! Deliver to your Base!", COL_READY_GREEN, 3.5)
	return true
end

local function onCrateTouched(info: CrateInfo, hit: BasePart)
	if info.Claimed or not info.Landed then
		return
	end
	local player, viaVehicle = resolveTouch(hit)
	if player then
		takeCrate(info, player, viaVehicle)
	end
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
-- Spawning (Biome-Tiered)
----------------------------------------------------------------------
local function xzDist(a: Vector3, b: Vector3): number
	local dx = a.X - b.X
	local dz = a.Z - b.Z
	return math.sqrt(dx * dx + dz * dz)
end

local function isFree(pos: Vector3): boolean
	for _, info in active do
		if xzDist(info.Position, pos) < FREE_RADIUS then
			return false
		end
		local root = info.Model and info.Model.PrimaryPart
		if root and xzDist(root.Position, pos) < FREE_RADIUS then
			return false
		end
	end
	if cratesFolder then
		for _, child in cratesFolder:GetChildren() do
			if child:IsA("Model") then
				local p = if child.PrimaryPart then child.PrimaryPart.Position else child:GetPivot().Position
				if xzDist(p, pos) < FREE_RADIUS then
					return false
				end
			end
		end
	end
	return true
end

local function isInsideAnyPlot(pos: Vector3): boolean
	local ok, plot = tryCall("PlotService", "GetPlotAt", pos)
	return ok and plot ~= nil
end

local function findFreeNear(pos: Vector3): Vector3?
	if isFree(pos) then
		return pos
	end
	local baseAngle = rng:NextNumber(0, math.pi * 2)
	for attempt = 1, 24 do
		local angle = baseAngle + (attempt - 1) * (math.pi * 2 / 12) + rng:NextNumber(-0.18, 0.18)
		local radius = rng:NextNumber(24, 38)
		local candidate = Vector3.new(pos.X + math.cos(angle) * radius, pos.Y, pos.Z + math.sin(angle) * radius)
		local ground = hasGroundAt(candidate)
		if ground and isFree(ground) and not isInsideAnyPlot(ground) then
			return ground
		end
	end
	return nil
end

local function findSpawnPoint(): Vector3?
	local ok, points = tryCall("MapService", "GetCrateSpawnPoints")
	if ok and type(points) == "table" and #points > 0 then
		for _ = 1, 24 do
			local p = points[rng:NextInteger(1, #points)]
			if typeof(p) == "CFrame" then
				p = p.Position
			end
			if typeof(p) == "Vector3" and isFree(p) then
				return p
			end
		end
	end
	for _ = 1, 12 do
		local ok2, p = tryCall("MapService", "GetRandomRoadPoint")
		if ok2 and typeof(p) == "Vector3" and isFree(p) then
			return p
		end
	end
	for _ = 1, 8 do
		local fallback = Vector3.new(rng:NextNumber(-250, 250), 0, rng:NextNumber(-250, 250))
		local ground = hasGroundAt(fallback)
		if ground and isFree(ground) and not isInsideAnyPlot(ground) then
			return ground
		end
	end
	return nil
end

local function pickMapCrateId(pos: Vector3?): string
	local biomePool: { [string]: number }? = nil
	if typeof(pos) == "Vector3" and type(Config.BiomeCrates) == "table" then
		local okZone, zone = tryCall("MapService", "GetZoneAt", pos)
		if okZone and type(zone) == "table" and type(zone.Id) == "string" then
			biomePool = Config.BiomeCrates[zone.Id]
		end
		if not biomePool then
			biomePool = Config.BiomeCrates.hub
		end
	elseif type(Config.BiomeCrates) == "table" then
		biomePool = Config.BiomeCrates.hub
	end

	local entries: { { value: string, weight: number } } = {}
	if type(biomePool) == "table" then
		for crateId, w in biomePool do
			local c = Config.Crates[crateId]
			if c and not c.RobuxProduct and type(w) == "number" and w > 0 then
				table.insert(entries, { value = crateId, weight = w })
			end
		end
	end

	if #entries == 0 then
		for _, c in Config.CrateList do
			if (c.MapSpawnWeight or 0) > 0 and not c.RobuxProduct then
				table.insert(entries, { value = c.Id, weight = c.MapSpawnWeight :: number })
			end
		end
	else
		table.sort(entries, function(a, b)
			local ca, cb = Config.Crates[a.value], Config.Crates[b.value]
			return (ca and ca.Order or 0) < (cb and cb.Order or 0)
		end)
	end

	return weightedPick(entries) or "cardboard"
end

local function spawnCrate(crateId: string, position: Vector3, isEvent: boolean, fromSky: boolean, hubExtra: boolean?, lifetime: number?, opts: SpawnOpts?): Model?
	local crate = Config.Crates[crateId]
	if not crate then
		return nil
	end
	local ground = groundAt(position)
	local restCF = CFrame.new(ground + Vector3.new(0, HOVER_HEIGHT, 0)) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
	local startCF = if fromSky then restCF + Vector3.new(0, 180, 0) else restCF - Vector3.new(0, 4, 0)
	local model, root, _box, _motor, ring = buildCrateModel(crate, isEvent, startCF)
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
		Landed = not fromSky,
		Claimed = false,
		HubExtra = hubExtra,
		Position = ground,
		Tweens = {},
	}

	local hint = model:FindFirstChild("Hint", true) :: TextLabel?
	local freeHint = opts and opts.Hint or (hint and hint.Text) or ""
	local newbieOnly = hint and hint:GetAttribute("NewbieOnly")
	if hint then
		hint.Text = freeHint
	end
	if opts and opts.Owner and opts.OwnerSeconds then
		info.Owner = opts.Owner
		info.OwnerUntil = os.clock() + opts.OwnerSeconds
		if hint then
			hint.Text = ("🔒 %s first!"):format(opts.Owner.DisplayName)
			hint:SetAttribute("NewbieOnly", nil) -- everybody has to know why it does not load
		end
		task.delay(opts.OwnerSeconds + 0.05, function()
			if info.Claimed or not model.Parent then
				return
			end
			if hint then
				hint.Text = freeHint
				hint:SetAttribute("NewbieOnly", newbieOnly)
			end
			checkOverlap(info) -- somebody may already be standing in it
		end)
	end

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

	local idleStarted = false
	local function finishLanding(playLandFX: boolean)
		if info.Claimed or model.Parent == nil then
			return
		end
		if not info.Landed then
			info.Landed = true
			if playLandFX then
				landingEffect(ground, trimColor)
			end
		end
		if not idleStarted then
			idleStarted = true
			table.clear(info.Tweens)
			root.CFrame = restCF
			startIdleAnimation(model)
			checkOverlap(info)
		end
	end

	if not fromSky then
		checkOverlap(info)
	end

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
		finishLanding(fromSky)
	end)

	if fromSky then
		task.delay(3.0, function()
			if info.Claimed or model.Parent == nil then
				return
			end
			if not info.Landed or not idleStarted then
				stopTweens(info)
				finishLanding(not info.Landed)
			end
		end)
	else
		task.delay(1.2, function()
			if not info.Claimed and model.Parent ~= nil and not idleStarted then
				stopTweens(info)
				finishLanding(false)
			end
		end)
	end

	task.delay(lifetime or (if isEvent then EVENT_DESPAWN else MAP_DESPAWN), function()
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
		if not info.IsEvent and not info.HubExtra then
			n += 1
		end
	end
	return n
end

----------------------------------------------------------------------
-- Extra crates on the main island (Config.Game.HubCrate*)
----------------------------------------------------------------------
local hubPoints: { Vector3 }? = nil

local function isOnHub(pos: Vector3): boolean
	local ok, zone = tryCall("MapService", "GetZoneAt", pos)
	return ok and type(zone) == "table" and zone.Id == "hub"
end

local function getHubPoints(): { Vector3 }
	if hubPoints then
		return hubPoints
	end
	local out: { Vector3 } = {}
	local ok, points = tryCall("MapService", "GetCrateSpawnPoints")
	if ok and type(points) == "table" then
		for _, p in points do
			if typeof(p) == "Vector3" and isOnHub(p) then
				table.insert(out, p)
			end
		end
	end
	if #out > 0 then
		hubPoints = out
	end
	return out
end

-- every regular crate lying on the hub (extra or not), without event drops
local function countHubCrates(): number
	local n = 0
	for _, info in active do
		if not info.IsEvent and isOnHub(info.Position) then
			n += 1
		end
	end
	return n
end

local function spawnHubExtra(lifetime: number?)
	if countHubCrates() >= Config.Game.HubCrateMax then
		return
	end
	local points = getHubPoints()
	if #points == 0 then
		return
	end
	local entries: { { value: string, weight: number } } = {}
	for crateId, w in Config.HubExtraCrates do
		table.insert(entries, { value = crateId, weight = w })
	end
	for _ = 1, 24 do
		local p = points[rng:NextInteger(1, #points)]
		if isFree(p) then
			spawnCrate(weightedPick(entries) or "cardboard", p, false, false, true, lifetime)
			return
		end
	end
end

----------------------------------------------------------------------
-- Delivery & Timer Loops
----------------------------------------------------------------------
local function isPlayerAtDeliveryZone(player: Player): boolean
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local veh = getVehicleModel(player)
	local vehPos = if veh then (veh.PrimaryPart and veh.PrimaryPart.Position or veh:GetPivot().Position) else nil

	local function checkPos(pos: Vector3?): boolean
		if not pos then
			return false
		end
		local ps = svc("PlotService")
		if ps and type(ps.IsAtDeliveryZone) == "function" then
			local ok, hit = pcall(ps.IsAtDeliveryZone, player, pos)
			if ok and hit == true then
				return true
			end
			return false
		end
		local ok2, inPlot = tryCall("PlotService", "IsInPlot", player, pos)
		return ok2 and inPlot == true
	end

	return checkPos(hrp and hrp.Position or nil) or checkPos(vehPos)
end

local function stepDelivery()
	for _, player in Players:GetPlayers() do
		local ds = svc("DataService")
		local data = ds and ds.Get(player)
		if not data then
			continue
		end

		syncCarryAttributes(player)

		local carried = carriedCrates[player]
		local trunk = getVehicleTrunk(player)
		if not carried and #trunk == 0 then
			continue
		end

		if not isPlayerAtDeliveryZone(player) then
			continue
		end

		local freeSlots = countFreeBaseSlots(player, data)
		if freeSlots <= 0 then
			notifyRateLimited(player, "base_full", "📦 Base Unboxing Pads & Stash FULL! Open ready crates first!", COL_ERR, 4)
			continue
		end

		local items: { any } = {}
		if carried and #items < freeSlots then
			table.insert(items, { Uid = carried.Uid, CrateId = carried.CrateId })
			destroyCarriedVisual(carried)
			carriedCrates[player] = nil
		end

		if #trunk > 0 and #items < freeSlots then
			local okUnload, unloaded = tryCall("VehicleService", "UnloadAllCrates", player)
			if okUnload and type(unloaded) == "table" then
				for _, item in unloaded do
					if #items < freeSlots then
						table.insert(items, item)
					else
						-- Put excess items back in trunk so none are lost
						tryCall("VehicleService", "LoadCrate", player, item)
					end
				end
			end
		end

		if #items == 0 then
			continue
		end

		local placed, stashed, overflow = deliverCratesToBase(player, items, false)
		if #overflow > 0 then
			-- Restore any unexpected overflow back to trunk/carry
			for _, ov in overflow do
				local okBack, loadedBack = tryCall("VehicleService", "LoadCrate", player, ov)
				if (not okBack or loadedBack ~= true) and not carriedCrates[player] then
					local vis = attachCarriedVisual(player, ov.CrateId)
					carriedCrates[player] = { Uid = ov.Uid, CrateId = ov.CrateId, Visual = vis }
				end
			end
		end

		local totalDelivered = #placed + #stashed
		if totalDelivered == 1 and #placed == 1 then
			local pInfo = placed[1]
			local crate = Config.Crates[pInfo.Entry.CrateId]
			local cName = crate and crate.Name or pInfo.Entry.CrateId
			local waitSec = math.max(0, (tonumber(pInfo.Entry.UnlockAt) or 0) - (tonumber(pInfo.Entry.PlacedAt) or 0))
			if waitSec <= 0 then
				notify(player, string.format("🎁 %s ready on Pad #%d — press [E]!", cName, pInfo.PadIndex), COL_READY_GREEN, 4)
			else
				notify(player, string.format("📦 %s placed on Pad #%d — unlocks in %s!", cName, pInfo.PadIndex, formatDuration(waitSec)), COL_AMBER, 4)
			end
		elseif totalDelivered > 0 then
			notify(player, string.format("📦 Delivered %d crate%s to your Base!", totalDelivered, if totalDelivered == 1 then "" else "s"), COL_READY_GREEN, 4)
		end

		syncCarryAttributes(player)
	end
end

local function stepPadTimers()
	local now = os.time()
	for player, slots in padModels do
		if player.Parent ~= Players then
			clearAllPadVisuals(player)
			continue
		end
		for _, pv in slots do
			local ready = updatePadVisual(pv, now)
			if ready and pv.UnlockAt > pv.PlacedAt and not readyNotified[pv.Uid] then
				readyNotified[pv.Uid] = true
				if Sounds.Library and Sounds.Library.CrateReady then
					Sounds.PlayAt("CrateReady", pv.PadPos)
				else
					Sounds.PlayAt("Unlock", pv.PadPos)
				end
				local crate = Config.Crates[pv.CrateId]
				notify(player, string.format("🎁 Your %s is READY to open at your base!", crate and crate.Name or "Crate"), COL_READY_GREEN, 5)
			end
		end
	end
end

----------------------------------------------------------------------
-- Public API (dot & colon safe)
----------------------------------------------------------------------
function CrateService.OpenCrate(a: any, b: any, c: any, d: any): any?
	if a == CrateService then
		return openCrateInternal(b, c, d, nil, false)
	end
	return openCrateInternal(a, b, c, nil, false)
end

-- Opens a free crate with no cutscene. Returns (record, { IsNew, CrateId, Dupe }) or nil.
function CrateService.OpenCrateQuiet(a: any, b: any, c: any): (any?, any?)
	if a == CrateService then
		return openCrateInternal(b, c, true, nil, false, nil, true)
	end
	return openCrateInternal(a, b, true, nil, false, nil, true)
end

function CrateService.Roll(a: any, b: any, c: any): (string?, string?)
	if a == CrateService then
		return roll(b, c)
	end
	return roll(a, b)
end

function CrateService.SpawnMapCrate(a: any, b: any, c: any, d: any): Model?
	local crateId, position, extra = a, b, c
	if a == CrateService then
		crateId, position, extra = b, c, d
	end
	if type(crateId) ~= "string" or not Config.Crates[crateId] then
		warn("[CrateService] SpawnMapCrate: unknown crate", crateId)
		return nil
	end
	if typeof(position) == "CFrame" then
		position = position.Position
	end
	-- extra = SpawnOpts, or true = landed: the caller showed its own flight (VolcanoService): the crate pops up exactly here, and it is
	-- meant for players on the spot, so base drones leave it alone
	local opts: SpawnOpts? = if type(extra) == "table" then extra else nil
	if extra == true and typeof(position) == "Vector3" then
		local model = spawnCrate(crateId, position, true, false)
		if model then
			model:SetAttribute("NoDrones", true)
		end
		return model
	end
	if typeof(position) == "Vector3" then
		local chosen = findFreeNear(position) or findSpawnPoint()
		if not chosen then
			return nil
		end
		return spawnCrate(crateId, chosen, true, not (opts and opts.FromSky == false), nil, nil, opts)
	end
	local p = findSpawnPoint()
	if not p then
		return nil
	end
	return spawnCrate(crateId, p, true, false)
end

function CrateService.GetActiveCrates(...: any): { Model }
	local out = {}
	for m in active do
		table.insert(out, m)
	end
	return out
end

function CrateService.GetCarrySnapshot(a: any, b: any): { Count: number, Max: number, Items: { string } }
	local player = if a == CrateService then b else a
	return buildCarrySnapshot(player)
end

function CrateService.RefreshBasePads(a: any, b: any)
	local player = if a == CrateService then b else a
	if typeof(player) == "Instance" and player:IsA("Player") then
		refreshBasePads(player)
	end
end

-- Dev console: per-hit upgrade chance override (percent 0..100, nil = back to Config) and pity on/off.
function CrateService.DevSetUpgradeChance(a: any, b: any)
	local pct = if a == CrateService then b else a
	local n = tonumber(pct)
	if n and n == n and n ~= math.huge and n ~= -math.huge then
		devUpgradeChance = math.clamp(n, 0, 100) / 100
	else
		devUpgradeChance = nil
	end
end

function CrateService.DevSetUpgradePity(a: any, b: any)
	local on = if a == CrateService then b else a
	devNoPity = on == false
end

function CrateService.DevGetUpgradeInfo(...: any): (number, boolean, boolean)
	local cu = Config.CrateUpgrade or {}
	return (devUpgradeChance or cu.ChancePerHit or 0) * 100, not devNoPity, devUpgradeChance ~= nil
end

----------------------------------------------------------------------
-- Automation API (CrateDroneService: Unboxing Machine auto-open + Crate Drones)
----------------------------------------------------------------------
local function playerArg(a: any, b: any): Player?
	local p = if a == CrateService then b else a
	if typeof(p) == "Instance" and p:IsA("Player") and p.Parent == Players then
		return p
	end
	return nil
end

-- Opens every finished pad crate in the background: same server roll, no cutscene, no reel.
-- Returns { { Id, Mutation, CrateId, IsNew } } of what came out (empty when nothing was ready).
function CrateService.AutoOpenReady(a: any, b: any): { any }
	local opened = {}
	local player = playerArg(a, b)
	if not player or openPadBusy[player] then
		return opened
	end
	local ds = svc("DataService")
	local data = ds and ds.Get(player)
	if not data then
		return opened
	end
	ensureCrateData(data)
	local is = svc("InfluencerService")
	if not (is and is.AddInfluencer) then
		return opened
	end
	openPadBusy[player] = true
	local now = os.time()
	local padCount = getUnboxPadCount(player)
	for i = 1, padCount do
		local key = tostring(i)
		local entry = data.BaseCrates[key]
		if type(entry) == "table" and type(entry.CrateId) == "string" and now >= (tonumber(entry.UnlockAt) or 0) then
			local crate = Config.Crates[entry.CrateId]
			if not crate then
				data.BaseCrates[key] = nil
				continue
			end
			local infId, mutation = roll(entry.CrateId, player, getLuck(player))
			if not infId then
				continue
			end
			local wasDiscovered = type(data.Discovered) == "table" and data.Discovered[infId] == true
			local ok, record, dupe = pcall(is.AddInfluencer, player, infId, mutation)
			if not ok or not record then
				warn("[CrateService] auto-open AddInfluencer failed:", record)
				continue
			end
			data.BaseCrates[key] = nil
			if type(entry.Uid) == "string" then
				readyNotified[entry.Uid] = nil
			end
			clearPadVisual(player, i)
			data.Stats.CratesOpened = (tonumber(data.Stats.CratesOpened) or 0) + 1
			tryCall("CrateEventService", "CrateOpened", player) -- shared server luck bar
			table.insert(opened, {
				Id = record.Id or infId,
				Mutation = record.Mutation or mutation or "Normal",
				CrateId = entry.CrateId,
				IsNew = not wasDiscovered,
				Dupe = if type(dupe) == "table" and dupe.Duplicate then dupe else nil,
			})
			local inf = Config.Influencers[infId]
			local rarity = inf and Config.Rarities[inf.Rarity]
			if inf and rarity and rarity.Order >= Config.Game.AnnounceRarityOrder then
				local mutText = if mutation and mutation ~= "Normal" then mutation .. " " else ""
				local color = if rarity.Name == "Secret" then Color3.fromRGB(255, 0, 255) else rarity.Color
				announcePull(
					player,
					infId,
					mutation,
					entry.CrateId,
					string.format("%s's Unboxing Machine pulled %s %s%s from %s!", player.Name, string.upper(rarity.Name), mutText, inf.Name, crate.Name),
					color
				)
			end
		end
	end
	if #opened > 0 then
		promoteStashToPads(player, data)
		refreshBasePads(player)
		tryCall("DataService", "Push", player)
	end
	openPadBusy[player] = nil
	return opened
end

-- landed, unclaimed map crates a drone may take: { { Model, CrateId, Position } }
function CrateService.ListMapCrates(...: any): { any }
	local out = {}
	for m, info in active do
		if info.Landed and not info.Claimed and m.Parent and not isReserved(info) and not m:GetAttribute("NoDrones") then
			local root = m.PrimaryPart
			table.insert(out, { Model = m, CrateId = info.CrateId, Position = if root then root.Position else info.Position })
		end
	end
	return out
end

-- a drone grabs a map crate: returns its CrateId, or nil if someone was faster
function CrateService.ClaimMapCrate(a: any, b: any): string?
	local model = if a == CrateService then b else a
	local info = active[model]
	if not info or info.Claimed or not info.Landed or isReserved(info) then
		return nil
	end
	info.Claimed = true
	active[model] = nil
	local crate = Config.Crates[info.CrateId]
	local root = info.Model.PrimaryPart
	local pos = if root then root.Position else info.Position
	pickupEffect(pos, crate and crate.Color or Color3.new(1, 1, 1))
	fadeAndDestroy(info)
	return info.CrateId
end

-- a car pulls a map crate into its trunk from a distance (VehicleAbilities, Beam)
function CrateService.PullMapCrate(a: any, b: any, c: any): boolean
	local player, model = a, b
	if a == CrateService then
		player, model = b, c
	end
	local info = active[model]
	return info ~= nil and not info.Claimed and info.Landed and takeCrate(info, player, true)
end

-- free pad + stash places for one more crate
function CrateService.FreeBaseSpace(a: any, b: any): number
	local player = playerArg(a, b)
	local ds = svc("DataService")
	local data = player and ds and ds.Get(player)
	if not player or not data then
		return 0
	end
	return countFreeBaseSlots(player, data)
end

-- put crates straight into the base (pads, then stash); returns how many fit
function CrateService.DeliverToBase(a: any, b: any, c: any): number
	local player, items
	if a == CrateService then
		player, items = b, c
	else
		player, items = a, b
	end
	if not playerArg(player) or type(items) ~= "table" then
		return 0
	end
	local placed, stashed = deliverCratesToBase(player, items, true)
	return #placed + #stashed
end

-- is the player carrying a crate on foot right now (car trunk does not count)
function CrateService.IsCarryingOnFoot(a: any, b: any): boolean
	local player = playerArg(a, b)
	return player ~= nil and carriedCrates[player] ~= nil
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------
function CrateService:Init()
	cratesFolder = workspace:FindFirstChild("MapCrates") :: Folder
	if not cratesFolder then
		cratesFolder = Instance.new("Folder")
		cratesFolder.Name = "MapCrates"
		cratesFolder.Parent = workspace
	end

	Remotes.Event("BuyCrate").OnServerEvent:Connect(function(player, crateId)
		local ok, err = pcall(onBuyCrate, player, crateId)
		if not ok then
			buyBusy[player] = nil
			warn("[CrateService] BuyCrate error:", err)
		end
	end)

	Remotes.Event("OpenBaseCrate").OnServerEvent:Connect(function(player, padIndex)
		local ok, err = pcall(openBaseCrate, player, padIndex, false)
		if not ok then
			openPadBusy[player] = nil
			warn("[CrateService] OpenBaseCrate error:", err)
		end
	end)

	ProximityPromptService.PromptTriggered:Connect(function(prompt, player)
		if prompt.Name ~= "OpenBaseCratePrompt" then
			return
		end
		local ownerUserId = prompt:GetAttribute("OwnerUserId")
		local padIndex = prompt:GetAttribute("PadIndex")
		if ownerUserId ~= player.UserId then
			return
		end
		local ok, err = pcall(openBaseCrate, player, padIndex, true)
		if not ok then
			openPadBusy[player] = nil
			warn("[CrateService] OpenBaseCratePrompt error:", err)
		end
	end)

	Remotes.Event("CrateCutsceneDone").OnServerEvent:Connect(function(player, uid)
		if typeof(player) == "Instance" and player:IsA("Player") then
			openingUntil[player] = nil
			flushAnnounces(player, if type(uid) == "string" then uid else nil)
		end
	end)

	local function onPlayerAdded(player: Player)
		syncCarryAttributes(player)
		player.CharacterAdded:Connect(function(char)
			hookPlayerCharacter(player, char)
		end)
		if player.Character then
			hookPlayerCharacter(player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, p in Players:GetPlayers() do
		onPlayerAdded(p)
	end

	Players.PlayerRemoving:Connect(function(player)
		leaving[player] = true
		buyLog[player] = nil
		buyBusy[player] = nil
		openPadBusy[player] = nil
		openingUntil[player] = nil
		flushAnnounces(player)
		toastCooldowns[player] = nil
		-- Defer carried/pad cleanup slightly so DataService.Removing always saves carried/trunk items first
		task.defer(function()
			local carried = carriedCrates[player]
			if carried then
				destroyCarriedVisual(carried)
				carriedCrates[player] = nil
			end
			clearAllPadVisuals(player)
		end)
		task.delay(5, function()
			leaving[player] = nil
		end)
	end)
end

function CrateService:Start()
	-- DataService hooks
	local ds = svc("DataService")
	if ds then
		if type(ds.Loaded) == "table" and ds.Loaded.Connect then
			ds.Loaded:Connect(function(player)
				task.defer(refreshBasePads, player)
				syncCarryAttributes(player)
			end)
		end
		if type(ds.Removing) == "table" and ds.Removing.Connect then
			ds.Removing:Connect(function(player, data)
				local toStash: { any } = {}
				local carried = carriedCrates[player]
				if carried then
					table.insert(toStash, { Uid = carried.Uid, CrateId = carried.CrateId })
					destroyCarriedVisual(carried)
					carriedCrates[player] = nil
				end
				local okUnload, trunkItems = tryCall("VehicleService", "UnloadAllCrates", player)
				if okUnload and type(trunkItems) == "table" then
					for _, item in trunkItems do
						table.insert(toStash, item)
					end
				end
				if #toStash > 0 then
					stashItemsIntoData(data, toStash)
				end
				clearAllPadVisuals(player)
			end)
		end
	end

	-- PlotService hooks (pads rebuild whenever plot assigns, pads unlock, or rebirth happens)
	local ps = svc("PlotService")
	if ps then
		for _, sigName in { "PlotAssigned", "UnboxPadsChanged", "SlotsChanged" } do
			local sig = ps[sigName]
			if type(sig) == "table" and sig.Connect then
				sig:Connect(function(player)
					task.defer(refreshBasePads, player)
				end)
			end
		end
	end

	-- VehicleService crate trunk ejection safety
	local vs = svc("VehicleService")
	if vs and type(vs.CrateTrunkEjected) == "table" and vs.CrateTrunkEjected.Connect then
		vs.CrateTrunkEjected:Connect(function(player, items, reason)
			if typeof(player) ~= "Instance" or not player:IsA("Player") then
				return
			end
			if type(items) ~= "table" or #items == 0 then
				syncCarryAttributes(player)
				return
			end
			local dsvc = svc("DataService")
			local data = dsvc and dsvc.Get(player)
			if data then
				if reason == "leave" or reason == "shutdown" or leaving[player] or player.Parent ~= Players then
					stashItemsIntoData(data, items)
					return
				end
				local placed, stashed, overflow = deliverCratesToBase(player, items, true)
				stashItemsIntoData(data, overflow) -- the car is gone, so there is nowhere else to keep them
				if (#placed + #stashed + #overflow) > 0 and player.Parent == Players then
					notify(player, "📦 Crates saved to your base!", COL_INFO, 4)
				end
			end
			syncCarryAttributes(player)
		end)
	end

	task.wait(2) -- Allow MapService & PlotService to finish setup

	for _, player in Players:GetPlayers() do
		pcall(refreshBasePads, player)
		syncCarryAttributes(player)
	end

	-- Initial map crate population
	for _ = 1, math.min(5, Config.Game.MapCrateMax) do
		local p = findSpawnPoint()
		if p then
			spawnCrate(pickMapCrateId(p), p, false, false)
		end
	end

	-- The hub starts full; mixed lifetimes so the first batch does not vanish all at once
	for _ = 1, Config.Game.HubCrateStart do
		local ok, err = pcall(spawnHubExtra, rng:NextNumber(MAP_DESPAWN / 2, MAP_DESPAWN))
		if not ok then
			warn("[CrateService] hub spawn error:", err)
		end
	end

	-- Map crate overlap check (for fast cars & standing players)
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

	-- Base delivery check loop (0.35s)
	task.spawn(function()
		while true do
			task.wait(DELIVERY_INTERVAL)
			local ok, err = pcall(stepDelivery)
			if not ok then
				warn("[CrateService] delivery step error:", err)
			end
		end
	end)

	-- Live 1s countdown & ready transition loop
	task.spawn(function()
		while true do
			task.wait(PAD_TICK_INTERVAL)
			local ok, err = pcall(stepPadTimers)
			if not ok then
				warn("[CrateService] timer step error:", err)
			end
		end
	end)

	-- Periodic orphan sweep (10s) to clean up any stray/ghost models in MapCrates
	task.spawn(function()
		while true do
			task.wait(ORPHAN_SWEEP_INTERVAL)
			if cratesFolder then
				local now = os.clock()
				for _, child in cratesFolder:GetChildren() do
					if child:IsA("Model") then
						if not active[child] then
							local despawnAt = tonumber(child:GetAttribute("DespawningAt"))
							if not despawnAt or (now - despawnAt) > 1.0 then
								child:Destroy()
							end
						end
					else
						child:Destroy()
					end
				end
			end
		end
	end)

	-- Main island top-up loop
	task.spawn(function()
		while true do
			task.wait(Config.Game.HubCrateRespawn)
			local ok, err = pcall(spawnHubExtra)
			if not ok then
				warn("[CrateService] hub spawn error:", err)
			end
		end
	end)

	-- Map crate respawn loop
	while true do
		task.wait(Config.Game.MapCrateRespawn)
		if countMapCrates() < Config.Game.MapCrateMax then
			local ok, err = pcall(function()
				local p = findSpawnPoint()
				if p then
					spawnCrate(pickMapCrateId(p), p, false, false)
				end
			end)
			if not ok then
				warn("[CrateService] spawn error:", err)
			end
		end
	end
end

return CrateService
