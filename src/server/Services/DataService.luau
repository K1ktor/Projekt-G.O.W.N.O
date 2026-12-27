--!nonstrict
-- DataService (agent A)
-- Owns all persistent player data: loading/saving (DataStore with retries), autosave,
-- BindToClose, leaderstats, snapshots for the client, offline income and the data side of Rebirth.
--
-- Public API (both `DataService.Fn(player)` and `DataService:Fn(player)` work):
--   Get(player) -> data?            WaitFor(player) -> data?
--   AddCash(player, n)              SpendCash(player, n) -> boolean
--   NewUid() -> string              Push(player)
--   QueuePush(player)               (coalesced Push, max ~5/s)
--   SaveNow(player) -> boolean      (immediate save, used by MonetizationService receipts)
--   BuildSnapshot(player) -> table?
--   Loaded: Signal(player, data)    Removing: Signal(player, data)

local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local MenuList = require(ReplicatedStorage.Shared.MenuList)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Signal = require(ReplicatedStorage.Shared.Signal)
local SnapshotPatch = require(ReplicatedStorage.Shared.SnapshotPatch)
local Vacations = require(ReplicatedStorage.Shared.Vacations)
local VehiclePaint = require(ReplicatedStorage.Shared.VehiclePaint)

local DataService = {}

DataService.Loaded = Signal.new()
DataService.Removing = Signal.new()

----------------------------------------------------------------------
-- Constants
----------------------------------------------------------------------
local STORE_NAME = "InfluencerCrates_v1"
local KEY_PREFIX = "Player_"
local DATA_VERSION = 1
local AUTOSAVE_INTERVAL = 60
local MAX_ATTEMPTS = 4
local RETRY_BASE_DELAY = 1.5
local PUSH_COALESCE_DELAY = 0.2
local MAX_STORED_RECEIPTS = 50
local LOCK_TIMEOUT_SECONDS = 300 -- autosave refreshes the lock every 60 s, so an older one belongs to a crashed server
local REJOIN_WAIT_SECONDS = 45 -- how long a rejoin waits for the save of the same player's previous visit
local LOCK_RETRY_BACKOFFS = { 1, 2, 3, 4, 5 }
local PASSES_WAIT_SECONDS = 10
local SETTINGS_RATE_WINDOW = 1.0
local SETTINGS_RATE_MAX = 2
local IS_STUDIO = RunService:IsStudio()
local SESSION_ID = if game.JobId ~= "" then game.JobId else HttpService:GenerateGUID(false)

-- Fields that only live for the session and are never written to the DataStore.
local SESSION_ONLY_FIELDS = { JoinTime = true }
-- Fields that are never sent to the client.
local PRIVATE_FIELDS = { Receipts = true, _SessionLock = true, CrateUpgradePity = true, WeaponRefund = true, Invites = true, Tower = true, Coop = true, NitroFuel = true } -- Invites -> snapshot.Invite (InviteService); Coop -> snapshot.Crew (CoopService); Tower -> TowerState remote; NitroFuel -> player attribute (NitroService) -- pity threshold stays server-only
local VALID_BASE_CRATE_KEYS = {
	["1"] = true,
	["2"] = true,
	["3"] = true,
	["4"] = true,
	["5"] = true,
	["6"] = true,
}

----------------------------------------------------------------------
-- State
----------------------------------------------------------------------
type Session = {
	Data: any,
	SaveDisabled: boolean, -- true when the DataStore is unavailable (Studio) or lock was lost -> never write
	Saving: boolean,
	Closing: boolean,
	LockReleased: boolean,
	RemovingFired: boolean,
	RemovingDone: boolean,
	OfflineSeconds: number, -- seconds away since last session, computed at load
	OfflineGranted: boolean,
	PushQueued: boolean,
	Leaderstats: Folder?,
	Sent: { [string]: any }?,
}

local sessions: { [Player]: Session } = {}
local loading: { [Player]: boolean } = {}
local settingsCallTimes: { [Player]: { number } } = {}
local started = false
local startedSignal = Signal.new()
local store: DataStore? = nil
local storeAvailable = true
local uidCounter = 0

----------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------
local function notify(player: Player, text: string, color: Color3?, duration: number?)
	pcall(function()
		Remotes.Event("Notify"):FireClient(player, text, color, duration)
	end)
end

local function isFiniteNumber(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

-- Calls Registry[svc][fn](...) safely. Tries dot-call first (contract style);
-- if that errors, retries as a method call in case the service was written with `:`.
-- Only use for side-effect-free getters.
local function safeGet(svcName: string, fnName: string, ...: any): (boolean, any)
	local svc = Registry[svcName]
	if type(svc) ~= "table" then
		return false, nil
	end
	local fn = svc[fnName]
	if type(fn) ~= "function" then
		return false, nil
	end
	local ok, result = pcall(fn, ...)
	if ok then
		return true, result
	end
	local ok2, result2 = pcall(fn, svc, ...)
	if ok2 then
		return true, result2
	end
	return false, nil
end

-- Calls an action on another service exactly once (dot-call, per contract).
local function safeCall(svcName: string, fnName: string, ...: any): (boolean, any)
	local svc = Registry[svcName]
	if type(svc) ~= "table" or type(svc[fnName]) ~= "function" then
		return false, nil
	end
	local ok, result = pcall(svc[fnName], ...)
	if not ok then
		warn(string.format("[DataService] %s.%s failed: %s", svcName, fnName, tostring(result)))
	end
	return ok, result
end

local function deepCopy(t: any): any
	if type(t) ~= "table" then
		return t
	end
	local out = {}
	for k, v in t do
		out[k] = deepCopy(v)
	end
	return out
end

local function pruneReceipts(receipts: any): { [string]: number }
	if type(receipts) ~= "table" then
		return {}
	end
	local list = {}
	for id, t in receipts do
		if id ~= nil then
			local ts = if isFiniteNumber(t) and t >= 0 then t else (tonumber(t) or 0)
			if not isFiniteNumber(ts) or ts < 0 then
				ts = 0
			end
			table.insert(list, { id = tostring(id), t = ts })
		end
	end
	if #list > MAX_STORED_RECEIPTS then
		table.sort(list, function(a, b)
			if a.t ~= b.t then
				return a.t > b.t
			end
			return a.id > b.id
		end)
	end
	local kept: { [string]: number } = {}
	local limit = math.min(#list, MAX_STORED_RECEIPTS)
	for i = 1, limit do
		kept[list[i].id] = list[i].t
	end
	return kept
end

-- Prices of the pre-2026-12 tycoon buildings, refunded when an old save is loaded.
local LEGACY_BUILDING_PRICES: { [string]: number } = {
	studio1 = 100, gate1 = 300, ringlight1 = 750, studio2 = 1_500, armory = 2_500, garage = 5_000, studio3 = 8_000,
	ringlight2 = 12_000, gate2 = 20_000, server_room = 40_000, studio4 = 75_000, billboard = 100_000, turret = 200_000,
	studio5 = 350_000, cloud = 500_000, ringlight3 = 1_000_000, studio6 = 2_500_000, gate3 = 5_000_000, fence1 = 1_000,
	fence2 = 60_000, speed_pad1 = 1_200, speed_pad2 = 25_000, speed_pad3 = 250_000, wing_left = 15_000,
	studio_left1 = 30_000, studio_left2 = 180_000, wing_right = 35_000, studio_right1 = 65_000, studio_right2 = 320_000,
	studio_sky = 5_000_000,
}

-- PR #40 tiered base (2026-12-19 morning, replaced the same day by the buy-circle base v2):
-- money spent per piece up to tier 1..4, refunded once when such a save is loaded.
local TIERED_BASE_SPENT: { [string]: { number } } = {
	foundation = { 25, 320025, 4920025, 68920025 }, walls = { 75, 1175, 16175, 226175 },
	room1 = { 150, 2250, 31250, 441250 }, entrance = { 300, 4500, 63500, 883500 },
	lights = { 500, 7500, 105500, 1505500 }, room2 = { 800, 11800, 171800, 2371800 },
	fence = { 1000, 15000, 215000, 2915000 }, gym = { 1200, 18200, 258200, 3558200 },
	armory = { 1500, 22500, 312500, 4412500 }, room3 = { 2500, 37500, 527500, 7427500 },
	garage = { 3000, 45000, 635000, 8835000 }, floor1 = { 4000, 60000, 840000, 11840000 },
	room4 = { 5000, 75000, 1055000, 15055000 }, servers = { 6000, 90000, 1290000, 17290000 },
	loading = { 7500, 117500, 1617500, 22617500 }, room5 = { 9000, 139000, 1939000, 26939000 },
	generator = { 10000, 150000, 2150000, 29150000 }, turret = { 12000, 182000, 2582000, 35582000 },
	room6 = { 13000, 193000, 2693000, 38693000 }, floor2 = { 15000, 225000, 3125000, 44125000 },
	room7 = { 18000, 268000, 3768000, 52768000 }, room8 = { 22000, 332000, 4632000, 64632000 },
	roof = { 26000, 386000, 5486000, 76486000 }, sign = { 28000, 418000, 5918000, 82918000 },
	antenna = { 30000, 450000, 6350000, 88350000 },
}

local function defaultData(): any
	local now = os.time()
	return {
		Version = DATA_VERSION,
		Cash = Config.Game.StartCash,
		TotalEarned = 0,
		Pending = 0,
		Rebirths = 0,
		Influencers = {},
		Discovered = {}, -- Indeks: [influencerId] = true (zostaje na zawsze)
		DiscoveredMutations = {}, -- Indeks: [influencerId] = { [mutation] = true }
		BaseCrates = {}, -- [padIndex "1".."6"] = { Uid, CrateId, PlacedAt, UnlockAt }
		CrateStash = {}, -- { { Uid, CrateId }, ... }
		Buildings = {}, -- lustro: { [upgradeId] = true } dla zbudowanych elementów bazy
		Base = {}, -- baza v2 (kółeczka): { [upgradeId] = level } (Shared/BasePlan)
		BaseVersion = 2, -- 2 = baza z kółeczkami; brak/1 = stara baza tierowa z PR #40
		Vehicles = { scooter = true },
		VehiclePaint = {}, -- [vehicleId] = { Body, Accent, Rims, Glow = colorId, GlowOwned } (Shared/VehiclePaint)
		Horn = "stock", -- klakson wszystkich aut gracza (Shared/Horns)
		Radio = "tire", -- stacja radia we wszystkich autach gracza, "off" = wyłączone (Shared/Radio, RadioService)
		Weapons = { selfie_stick = true },
		Fishing = { Rod = 1, Log = {}, Pages = {} }, -- cloud fishing: rod level, [catchId] = { N, Kg }, paid book pages (CloudFishingService)
		Aquarium = { Fish = {} }, -- catches that swim in the base: { { Id, Name } }, Set = filled once (Shared/Aquarium, AquariumService)
		Closet = { Owned = {}, Worn = {} }, -- outfits of influencers: Owned[itemId] = true, Worn[uid] = { [slot] = itemId } (Shared/Closet)
		Vacation = { Trips = {}, Souvenirs = {}, Count = 0, Sets = {} }, -- trips of influencers and souvenirs (Shared/Vacations)
		Flex = {}, -- [itemId] = level: luxury on the Flex Lawn, kept through a rebirth (Shared/FlexPlan)
		Disguises = { Owned = {} }, -- props the player can turn into: Owned[id] = true (Shared/Disguises)
		Fireworks = { Stock = { pop = 3 }, Gift = 0 }, -- Stock[id] = count (0 stays, so the free ones come once), Gift = year of the last New Year present (FireworkService)
		Mounts = { Owned = {}, Meters = 0 }, -- Owned[mountId] = true, Last = id ridden last, Meters = distance on mounts (Shared/Mounts, MountService)
		GoldenPhones = {}, -- [phoneId] = true: hidden golden phones already found (GoldenPhoneService)
		HiddenRooms = {}, -- [roomId] = true: hidden rooms already visited (HiddenRoomService); HiddenRoomSet = true once the full set was paid
		HiddenTrophies = { Found = {}, Pets = 0, Paid = {} }, -- Found[id] = os.time() (Shared/HiddenTrophies, HiddenTrophyService)
		Titles = { Owned = {} }, -- Owned[id] = os.time(), Worn = id of the silly title over the head (Shared/Titles, TitleService)
		Races = { Best = {}, Fuel = {}, Runs = 0, Golds = 0 }, -- Best[trackId][classId] = ms (RaceService)
		Stats = {
			CratesOpened = 0,
			CratesDelivered = 0,
			Steals = 0,
			TimesRobbed = 0,
			TowerBest = 0, -- highest Fame Tower floor cleared
			TowerWins = 0, -- all Fame Tower floors cleared, repeats too
		},
		-- Fame Tower (TowerService): Tokens = paid Continues not used yet, Run = current climb (resumable after a disconnect)
		Tower = { Tokens = 0, BoostRuns = 0, Speed = 1, Upgrades = {}, PendingCrates = {} },
		Settings = {
			MusicMuted = false,
			SfxMuted = false,
			MusicVolume = 0.5,
			SfxVolume = 1,
		},
		-- shared base (CoopService): Members = my crew { [userId string] = { Name, Paid } }, Host = whose crew I am in (0 = none)
		Coop = { Host = 0, HostName = "", ChipIn = true, Members = {} },
		LastOnline = now,
		JoinTime = now,
		FirstJoin = now,
		ShieldUntil = 0,
		LuckPotionUntil = 0, -- os.time() when the x2 Luck Potion ends (LuckService)
		NitroFuel = 0, -- nitro boosts left, for any car (NitroService)
		PaidRandom = false, -- true = has bought cash / luck / crates for Robux (PaidPolicyService)
		Receipts = {}, -- [PurchaseId] = os.time() granted; idempotency for ProcessReceipt
	}
end

-- Fills in missing / wrongly typed fields from defaults (recursively for sub-tables)
-- and drops content that no longer exists in Config. Works on old saves.
local function reconcile(data: any): any
	local defaults = defaultData()
	if type(data) ~= "table" then
		return defaults
	end
	-- saves from before the tiered base have no Base table: every old building gets refunded
	local legacyBase = type(data.Base) ~= "table"
	-- saves of the PR #40 tiered base (Base table, no BaseVersion 2): refunded too
	local tieredBase = not legacyBase and data.BaseVersion ~= 2

	local function fill(target, template)
		for k, v in template do
			if target[k] == nil or type(target[k]) ~= type(v) then
				target[k] = deepCopy(v)
			elseif type(v) == "table" then
				fill(target[k], v)
			end
		end
	end
	fill(data, defaults)

	-- Numbers must be sane.
	for _, field in { "Cash", "TotalEarned", "Pending", "Rebirths", "ShieldUntil", "LuckPotionUntil", "LastOnline", "FirstJoin", "NitroFuel" } do
		if not isFiniteNumber(data[field]) or data[field] < 0 then
			data[field] = defaults[field]
		end
	end
	data.Rebirths = math.floor(data.Rebirths)
	data.Cash = math.floor(data.Cash)
	data.NitroFuel = math.floor(data.NitroFuel)

	-- Stats must be finite non-negative numbers.
	for _, statField in { "CratesOpened", "CratesDelivered", "Steals", "TimesRobbed", "TowerBest", "TowerWins" } do
		if not isFiniteNumber(data.Stats[statField]) or data.Stats[statField] < 0 then
			data.Stats[statField] = defaults.Stats[statField]
		else
			data.Stats[statField] = math.floor(data.Stats[statField])
		end
	end

	-- Settings must be valid booleans and finite clamped 0..1 volumes.
	local s = data.Settings
	data.Settings = {
		MusicMuted = s.MusicMuted == true,
		SfxMuted = s.SfxMuted == true,
		MusicVolume = if isFiniteNumber(s.MusicVolume) then math.clamp(s.MusicVolume, 0, 1) else defaults.Settings.MusicVolume,
		SfxVolume = if isFiniteNumber(s.SfxVolume) then math.clamp(s.SfxVolume, 0, 1) else defaults.Settings.SfxVolume,
		Effects = if s.Effects == "Full" or s.Effects == "Low" or s.Effects == "Off" then s.Effects else nil,
		NoPranks = if s.NoPranks == true then true else nil, -- PrankService
		NoShame = if type(s.NoShame) == "boolean" then s.NoShame else nil, -- ShameService; nil = like NoPranks
		Menu = MenuList.Clean(s.Menu), -- which Menu tiles were seen / opened
	}

	-- Receipts must remain a clean bounded map of [purchaseId] = timestamp.
	data.Receipts = pruneReceipts(data.Receipts)

	-- Influencers: keep only valid records for influencers that still exist.
	local validMutations = {}
	for _, m in Config.Mutations do
		validMutations[m.Name] = true
	end
	-- Duplikaty (ten sam Id + Mutation) łączą się w jeden rekord z Copies (gwiazdki, Config.Stars).
	-- Stare zapisy z kilkoma kopiami tego samego influencera są tu scalane; kopie ponad
	-- MaxCopies zamieniają się na kasę (wartość sprzedaży jednej kopii).
	local replaced = Config.ReplacedInfluencers
	local entries = {}
	for uid, rec in data.Influencers do
		if type(rec) == "table" and replaced[rec.Id] then
			rec.Id = replaced[rec.Id]
		end
		if type(rec) == "table" and type(rec.Id) == "string" and Config.Influencers[rec.Id] then
			table.insert(entries, {
				Uid = tostring(rec.Uid or uid),
				Id = rec.Id,
				Mutation = (type(rec.Mutation) == "string" and validMutations[rec.Mutation]) and rec.Mutation or "Normal",
				Favorite = if rec.Favorite == true then true else nil,
				Copies = Config.SanitizeCopies(rec.Copies),
			})
		end
	end
	-- kolejność: ulubione najpierw, potem stabilnie po Uid -> ten rekord zostaje "głównym"
	table.sort(entries, function(a, b)
		if (a.Favorite == true) ~= (b.Favorite == true) then
			return a.Favorite == true
		end
		return a.Uid < b.Uid
	end)
	local mutMult = {}
	for _, m in Config.Mutations do
		mutMult[m.Name] = m.Mult
	end
	local cleaned = {}
	local byKey = {}
	local overflowCash = 0
	for _, e in entries do
		local mergeKey = e.Id .. "|" .. e.Mutation
		local target = byKey[mergeKey]
		if target then
			local total = target.Copies + e.Copies
			local over = math.max(0, total - Config.Stars.MaxCopies)
			target.Copies = total - over
			if over > 0 then
				local one = math.max(10, math.floor(Config.Influencers[e.Id].Income * (mutMult[e.Mutation] or 1) * 60))
				overflowCash += one * over
			end
		elseif not cleaned[e.Uid] then
			cleaned[e.Uid] = e
			byKey[mergeKey] = e
		end
	end
	data.Influencers = cleaned
	if overflowCash > 0 then
		data.Cash = math.floor((tonumber(data.Cash) or 0) + overflowCash)
	end

	-- Indeks: tylko istniejący influencerzy/mutacje; wszystko, co gracz ma, jest odkryte (stare zapisy).
	local discovered = {}
	for id, v in data.Discovered do
		id = replaced[id] or id
		if v == true and type(id) == "string" and Config.Influencers[id] and not Config.IsLimited(id) and not Config.IsFusion(id) then
			discovered[id] = true
		end
	end
	local discoveredMuts = {}
	for id, muts in data.DiscoveredMutations do
		id = replaced[id] or id
		if type(id) == "string" and Config.Influencers[id] and not Config.IsLimited(id) and not Config.IsFusion(id) and type(muts) == "table" then
			local m = {}
			for name, v in muts do
				if v == true and validMutations[name] then
					m[name] = true
				end
			end
			discoveredMuts[id] = m
		end
	end
	for _, rec in cleaned do
		if Config.IsLimited(rec.Id) or Config.IsFusion(rec.Id) then
			continue
		end
		discovered[rec.Id] = true
		discoveredMuts[rec.Id] = discoveredMuts[rec.Id] or {}
		discoveredMuts[rec.Id][rec.Mutation] = true
	end
	data.Discovered = discovered
	data.DiscoveredMutations = discoveredMuts

	-- BaseCrates: dictionary keyed by string pad index "1".."6".
	local cleanedBaseCrates = {}
	for padKey, entry in data.BaseCrates do
		if
			type(padKey) == "string"
			and VALID_BASE_CRATE_KEYS[padKey]
			and type(entry) == "table"
			and type(entry.Uid) == "string"
			and entry.Uid ~= ""
			and type(entry.CrateId) == "string"
			and Config.Crates[entry.CrateId] ~= nil
			and isFiniteNumber(entry.PlacedAt)
			and isFiniteNumber(entry.UnlockAt)
		then
			cleanedBaseCrates[padKey] = {
				Uid = entry.Uid,
				CrateId = entry.CrateId,
				PlacedAt = entry.PlacedAt,
				UnlockAt = entry.UnlockAt,
			}
		end
	end
	data.BaseCrates = cleanedBaseCrates

	-- CrateStash: dense array of { Uid, CrateId }. Only the hard cap applies here: after a rebirth the
	-- stash can hold more than the (rebuilt from zero) base has room for, and those crates must survive.
	local stashIndices: { number } = {}
	for k in data.CrateStash do
		if isFiniteNumber(k) and k >= 1 and k == math.floor(k) then
			table.insert(stashIndices, k)
		end
	end
	table.sort(stashIndices)
	local cleanedStash = {}
	for _, idx in stashIndices do
		if #cleanedStash >= Config.Game.CrateStashHardCap then
			break
		end
		local entry = data.CrateStash[idx]
		if
			type(entry) == "table"
			and type(entry.Uid) == "string"
			and entry.Uid ~= ""
			and type(entry.CrateId) == "string"
			and Config.Crates[entry.CrateId] ~= nil
		then
			table.insert(cleanedStash, {
				Uid = entry.Uid,
				CrateId = entry.CrateId,
			})
		end
	end
	data.CrateStash = cleanedStash

	-- Tiered base (2026-12): old saves had separate studio buildings (studio1, gate1, ...). They are
	-- refunded as Cash once (PlotService shows the BaseRefund note), then the base starts from scratch.
	local legacyRefund = 0
	if tieredBase then
		for id, tier in data.Base do
			local spent = TIERED_BASE_SPENT[id]
			local t = tonumber(tier)
			if spent and t and t == t then
				legacyRefund += spent[math.clamp(math.floor(t), 1, 4)] or 0
			end
		end
		data.Base = {}
		data.Buildings = {}
	end
	data.BaseVersion = 2
	for id in data.Buildings do
		if legacyBase or not Config.Buildings[id] then
			legacyRefund += LEGACY_BUILDING_PRICES[id] or 0
			data.Buildings[id] = nil
		end
	end
	if legacyRefund > 0 then
		data.Cash += legacyRefund
		data.BaseRefund = (tonumber(data.BaseRefund) or 0) + legacyRefund
	end
	-- Base levels: clean ids/levels, then rebuild the Buildings mirror from it.
	data.Base = Config.BasePlan.Sanitize(data.Base)
	data.Buildings = {}
	for id in data.Base do
		data.Buildings[id] = true
	end
	for id in data.Vehicles do
		if not Config.Vehicles[id] then
			data.Vehicles[id] = nil
		end
	end
	data.Vacation = Vacations.Clean(data.Vacation, os.time())
	data.VehiclePaint = VehiclePaint.CleanSave(data.VehiclePaint, Config.Vehicles)
	for id in data.Weapons do
		if not Config.Weapons[id] then
			data.Weapons[id] = nil
			local price = Config.RetiredWeapons[id]
			if price then
				data.Cash += price
				data.WeaponRefund = (data.WeaponRefund or 0) + price -- CombatService tells the player once
			end
		end
	end
	data.Vehicles.scooter = true
	data.Weapons.selfie_stick = true

	data.Version = DATA_VERSION
	data.JoinTime = os.time()
	return data
end

local function isNoAccessError(err: any): boolean
	local s = tostring(err)
	return s:find("StudioAccessToApisNotAllowed") ~= nil
		or s:find("API Services") ~= nil
		or s:find("must publish") ~= nil
		or s:find("Place has to be published") ~= nil
end

-- Runs a DataStore operation with retries and exponential backoff.
local function withRetries(label: string, fn: () -> any): (boolean, any)
	local lastErr
	for attempt = 1, MAX_ATTEMPTS do
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end
		lastErr = result
		if isNoAccessError(result) then
			break -- no point retrying in Studio without API access
		end
		warn(string.format("[DataService] %s failed (attempt %d/%d): %s", label, attempt, MAX_ATTEMPTS, tostring(result)))
		if attempt < MAX_ATTEMPTS then
			task.wait(RETRY_BASE_DELAY * 2 ^ (attempt - 1))
		end
	end
	return false, lastErr
end

local function keyFor(player: Player): string
	return KEY_PREFIX .. tostring(player.UserId)
end

local function serialize(data: any): any
	local out = deepCopy(data)
	for field in SESSION_ONLY_FIELDS do
		out[field] = nil
	end
	-- Keep receipts bounded (oldest are dropped).
	local kept = pruneReceipts(out.Receipts)
	out.Receipts = kept
	if type(data.Receipts) == "table" then
		data.Receipts = deepCopy(kept)
	end
	return out
end

----------------------------------------------------------------------
-- Leaderstats
----------------------------------------------------------------------
local function setupLeaderstats(player: Player, data: any): Folder
	local existing = player:FindFirstChild("leaderstats")
	if existing then
		existing:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "leaderstats"

	local cash = Instance.new("NumberValue")
	cash.Name = "Cash"
	cash.Value = math.floor(data.Cash)
	cash.Parent = folder

	local rebirths = Instance.new("IntValue")
	rebirths.Name = "Rebirths"
	rebirths.Value = data.Rebirths
	rebirths.Parent = folder

	folder.Parent = player
	return folder
end

local function updateLeaderstats(player: Player, data: any)
	local session = sessions[player]
	local folder = session and session.Leaderstats
	if not folder or not folder.Parent then
		return
	end
	local cash = folder:FindFirstChild("Cash") :: NumberValue?
	if cash then
		cash.Value = math.floor(data.Cash)
	end
	local rebirths = folder:FindFirstChild("Rebirths") :: IntValue?
	if rebirths then
		rebirths.Value = data.Rebirths
	end
end

----------------------------------------------------------------------
-- Save / load
----------------------------------------------------------------------
local function releaseLockAsync(key: string)
	if not store then
		return
	end
	pcall(function()
		(store :: DataStore):UpdateAsync(key, function(old)
			if type(old) == "table" and type(old._SessionLock) == "table" and old._SessionLock.Id == SESSION_ID then
				local nextData = deepCopy(old)
				nextData._SessionLock = nil
				return nextData
			end
			return nil
		end)
	end)
end

local function fireRemovingOnce(player: Player, session: Session)
	if not session.RemovingFired then
		session.RemovingFired = true
		DataService.Removing:Fire(player, session.Data)
		task.wait() -- give the spawned Removing handlers a frame to run
		session.RemovingDone = true
	else
		local waited = 0
		while not session.RemovingDone and waited < 2 do
			task.wait(0.05)
			waited += 0.05
		end
	end
end

local function saveSession(player: Player, session: Session, reason: string): boolean
	local isClose = reason == "leave" or reason == "shutdown"
	if isClose then
		session.Closing = true
	end
	if session.SaveDisabled or not store then
		return IS_STUDIO -- in Studio a disabled save counts as "ok"
	end
	-- Avoid overlapping saves of the same player (autosave vs leave vs shutdown).
	local waited = 0
	while session.Saving and waited < 30 do
		task.wait(0.1)
		waited += 0.1
	end
	if session.SaveDisabled then
		return IS_STUDIO
	end
	if isClose and session.LockReleased then
		return true
	end
	if not isClose and (session.Closing or sessions[player] ~= session) then
		return reason ~= "manual"
	end

	session.Saving = true
	session.Data.LastOnline = os.time()
	local payload = serialize(session.Data)
	if isClose then
		payload._SessionLock = nil
	else
		payload._SessionLock = { Id = SESSION_ID, At = os.time() }
	end

	local key = keyFor(player)
	local lockStolen = false
	local ok, err = withRetries("Save(" .. reason .. ") " .. key, function()
		return (store :: DataStore):UpdateAsync(key, function(old)
			lockStolen = false
			if old ~= nil and type(old) == "table" then
				local lock = old._SessionLock
				if type(lock) == "table" and lock.Id ~= nil and lock.Id ~= SESSION_ID then
					lockStolen = true
					return nil
				end
			end
			return payload
		end)
	end)
	session.Saving = false

	if lockStolen then
		session.SaveDisabled = true
		warn(string.format("[DataService] Save(%s) aborted for %s: session lock taken by another server", reason, key))
		if not IS_STUDIO and not isClose and player.Parent == Players then
			player:Kick("Your data was loaded on another server. Please rejoin.")
		end
		return false
	end

	if ok then
		if isClose then
			session.LockReleased = true
			session.Data._SessionLock = nil
		else
			session.Data._SessionLock = payload._SessionLock
		end
		return true
	end

	if isNoAccessError(err) then
		session.SaveDisabled = true
	end
	warn("[DataService] Could not save " .. key .. ": " .. tostring(err))
	return false
end

-- true while the previous visit of the same person on this server is still being saved
local function hasOldSession(player: Player): boolean
	for other in sessions do
		if other ~= player and other.UserId == player.UserId then
			return true
		end
	end
	return false
end

local function loadPlayer(player: Player)
	if sessions[player] or loading[player] then
		return
	end
	loading[player] = true

	-- A quick rejoin to the same server has the same lock id, so the lock can't hold it back.
	-- Loading now would read the save from before the last minute of the previous visit.
	local waitUntil = os.clock() + REJOIN_WAIT_SECONDS
	while hasOldSession(player) do
		if player.Parent ~= Players or not loading[player] then
			loading[player] = nil
			return
		end
		if os.clock() >= waitUntil then
			loading[player] = nil
			player:Kick("Your last visit is still being saved. Please rejoin in a moment.")
			return
		end
		task.wait(0.1)
	end

	local data = nil
	local isNew = true
	local saveDisabled = false
	local claimedLock = false
	local key = keyFor(player)

	if store and storeAvailable then
		local lockRetries = 0
		local errAttempts = 0
		local lockedOut = false
		local aborted = false
		local lastErr: any = nil

		while true do
			if player.Parent ~= Players or not loading[player] then
				aborted = true
				break
			end

			local lockDenied = false
			local wasNew = false
			local ok, result = pcall(function()
				return (store :: DataStore):UpdateAsync(key, function(old)
					lockDenied = false
					wasNew = false
					local now = os.time()
					if old ~= nil and type(old) == "table" then
						local lock = old._SessionLock
						if type(lock) == "table" and lock.Id ~= nil and lock.Id ~= SESSION_ID then
							local lockAt = tonumber(lock.At) or 0
							if (now - lockAt) < LOCK_TIMEOUT_SECONDS then
								lockDenied = true
								return nil
							end
						end
						local nextData = deepCopy(old)
						nextData._SessionLock = { Id = SESSION_ID, At = now }
						return nextData
					else
						wasNew = true
						local fresh = serialize(defaultData())
						fresh._SessionLock = { Id = SESSION_ID, At = now }
						return fresh
					end
				end)
			end)

			if ok and not lockDenied and type(result) == "table" then
				data = result
				isNew = wasNew
				claimedLock = true
				break
			elseif ok and lockDenied then
				lockRetries += 1
				if lockRetries <= #LOCK_RETRY_BACKOFFS then
					local waitSec = LOCK_RETRY_BACKOFFS[lockRetries]
					warn(string.format("[DataService] Session lock active for %s (retry %d/%d in %ds)", key, lockRetries, #LOCK_RETRY_BACKOFFS, waitSec))
					local sleepUntil = os.clock() + waitSec
					while os.clock() < sleepUntil do
						if player.Parent ~= Players or not loading[player] then
							aborted = true
							break
						end
						task.wait(math.min(0.25, sleepUntil - os.clock()))
					end
					if aborted then
						break
					end
				else
					lockedOut = true
					break
				end
			else
				lastErr = if not ok then result else "unexpected nil/non-table result from UpdateAsync"
				if isNoAccessError(lastErr) then
					break
				end
				errAttempts += 1
				warn(string.format("[DataService] Load %s failed (attempt %d/%d): %s", key, errAttempts, MAX_ATTEMPTS, tostring(lastErr)))
				if errAttempts < MAX_ATTEMPTS then
					local delaySec = RETRY_BASE_DELAY * 2 ^ (errAttempts - 1)
					local sleepUntil = os.clock() + delaySec
					while os.clock() < sleepUntil do
						if player.Parent ~= Players or not loading[player] then
							aborted = true
							break
						end
						task.wait(math.min(0.25, sleepUntil - os.clock()))
					end
					if aborted then
						break
					end
				else
					break
				end
			end
		end

		if aborted or player.Parent ~= Players or not loading[player] then
			loading[player] = nil
			if claimedLock then
				releaseLockAsync(key)
			end
			return
		end

		if not claimedLock then
			if lockedOut then
				if IS_STUDIO then
					warn("[DataService] Data locked by another server in Studio for " .. key .. ", using fresh data (no saving).")
					saveDisabled = true
					data = nil
					isNew = true
				else
					loading[player] = nil
					player:Kick("Your data is currently loaded on another server. Please rejoin in a moment.")
					return
				end
			elseif IS_STUDIO then
				warn("[DataService] DataStore unavailable in Studio, using fresh data (no saving). " .. tostring(lastErr))
				saveDisabled = true
				data = nil
				isNew = true
				if isNoAccessError(lastErr) then
					storeAvailable = false
				end
			else
				-- Live server: never risk overwriting real data with a fresh profile.
				loading[player] = nil
				player:Kick("Could not load your data (Roblox DataStore issue). Please rejoin in a moment.")
				return
			end
		end
	else
		saveDisabled = true
	end

	if player.Parent ~= Players or not loading[player] then
		loading[player] = nil
		if claimedLock and not saveDisabled then
			releaseLockAsync(key)
		end
		return
	end

	data = reconcile(data)

	local offlineSeconds = 0
	if not isNew then
		offlineSeconds = math.max(0, os.time() - (data.LastOnline or os.time()))
	end
	data.LastOnline = os.time()

	local session: Session = {
		Data = data,
		SaveDisabled = saveDisabled,
		Saving = false,
		Closing = false,
		LockReleased = false,
		RemovingFired = false,
		RemovingDone = false,
		OfflineSeconds = offlineSeconds,
		OfflineGranted = isNew,
		PushQueued = false,
		Sent = nil, -- the snapshot the client has (SnapshotPatch)
		Leaderstats = nil,
	}
	sessions[player] = session
	loading[player] = nil
	session.Leaderstats = setupLeaderstats(player, data)

	DataService.Loaded:Fire(player, data)
	DataService.Push(player)

	if saveDisabled and IS_STUDIO then
		notify(player, "[TEST] Studio: DataStore off, progress will not be saved", Color3.fromRGB(255, 200, 80), 5)
	end
end

local function onPlayerRemoving(player: Player)
	settingsCallTimes[player] = nil
	local session = sessions[player]
	if not session then
		loading[player] = nil
		return
	end
	-- Let other services clean up (StealService.Drop etc.) before we save.
	fireRemovingOnce(player, session)
	saveSession(player, session, "leave")
	sessions[player] = nil
end

----------------------------------------------------------------------
-- Offline income
----------------------------------------------------------------------
local function offlineCap(data: any): number
	return Config.Game.OfflineCashCap + Config.BasePlan.Totals(data).Offline
end

local function grantOfflineIncome(player: Player)
	local session = sessions[player]
	if not session or session.OfflineGranted then
		return
	end
	-- VIP / x2 Cash count here too, so wait until Roblox says which passes the player owns
	local waitUntil = os.clock() + PASSES_WAIT_SECONDS
	while os.clock() < waitUntil do
		local ok, ready = safeGet("MonetizationService", "PassesChecked", player)
		if not ok or ready then
			break
		end
		task.wait(0.25)
	end
	if sessions[player] ~= session or session.Closing or session.RemovingFired or session.OfflineGranted then
		return
	end
	session.OfflineGranted = true

	local data = session.Data
	local seconds = session.OfflineSeconds
	if seconds < 60 then
		return
	end
	local ok, ips = safeGet("InfluencerService", "GetIncomePerSecond", player)
	if not ok or not isFiniteNumber(ips) or ips <= 0 then
		return
	end
	local cap = math.max(offlineCap(data), math.floor(ips * Config.Game.OfflineMinSeconds))
	-- influencers on vacation earned nothing until they came home
	local now = os.time()
	local earned, from = 0, now - seconds
	local returns = Vacations.Returns(data, from, now)
	table.insert(returns, now)
	for _, to in returns do
		local okThen, ipsThen = safeGet("InfluencerService", "GetIncomePerSecond", player, from)
		earned += (to - from) * (if okThen and isFiniteNumber(ipsThen) then ipsThen else 0)
		from = to
	end
	local amount = math.floor(math.min(earned * Config.Game.OfflineIncomeRate, cap))
	if amount <= 0 then
		return
	end
	data.Pending += amount
	data.TotalEarned += amount
	DataService.Push(player)
	-- Client (UI) shows a "while you were away" popup; seconds = real time away,
	-- cap = the most cash one absence can make, amount = money added to Pending.
	Remotes.Event("OfflineEarnings"):FireClient(player, amount, seconds, cap)
end

----------------------------------------------------------------------
-- Snapshot
----------------------------------------------------------------------
local function rebirthCost(data: any): number
	return Config.Game.RebirthBaseCost * (Config.Game.RebirthCostGrowth or 1) ^ data.Rebirths
end

function DataService.BuildSnapshot(player: Player): any
	local session = sessions[player]
	if not session then
		return nil
	end
	local data = session.Data
	local snap = {}
	for k, v in data do
		if not PRIVATE_FIELDS[k] then
			snap[k] = if k == "Settings" or k == "BaseCrates" or k == "CrateStash" then deepCopy(v) else v
		end
	end
	if type(snap.BaseCrates) ~= "table" then
		snap.BaseCrates = {}
	end
	if type(snap.CrateStash) ~= "table" then
		snap.CrateStash = {}
	end

	local ok, v = safeGet("InfluencerService", "GetIncomePerSecond", player)
	snap.IncomePerSecond = (ok and isFiniteNumber(v)) and v or 0
	snap.BaseIncome = snap.IncomePerSecond -- without the crown (Battle Pass cash rewards)
	local okCrown, crownMult = safeGet("CrownService", "GetIncomeMult", player)
	crownMult = (okCrown and isFiniteNumber(crownMult)) and crownMult or 1
	local okDrama, dramaMult = safeGet("DramaService", "GetIncomeMult", player)
	if okDrama and isFiniteNumber(dramaMult) then
		crownMult *= dramaMult -- both are short and only for this player
	end
	snap.IncomePerSecond *= crownMult
	ok, v = safeGet("CoopService", "GetCut", player)
	snap.IncomePerSecond += (ok and isFiniteNumber(v)) and v or 0
	ok, v = safeGet("CoopService", "GetSnapshot", player)
	snap.Crew = (ok and type(v) == "table") and v or nil

	ok, v = safeGet("PlotService", "GetSlotCount", player)
	snap.SlotCount = (ok and type(v) == "number") and v or Config.Game.BaseSlots

	ok, v = safeGet("PlotService", "GetUnboxPadCount", player)
	snap.UnboxPadCount = (ok and isFiniteNumber(v) and v >= 1) and math.floor(v) or (Config.Game.BaseUnboxPads or 4)

	ok, v = safeGet("CrateService", "GetCarrySnapshot", player)
	snap.CarriedCrates = (ok and type(v) == "table") and deepCopy(v) or { Count = 0, Max = 1, Items = {} }

	local plot
	ok, plot = safeGet("PlotService", "GetPlot", player)
	snap.PlotIndex = (ok and typeof(plot) == "Instance") and plot:GetAttribute("Index") or nil

	ok, v = safeGet("MonetizationService", "PassesSnapshot", player)
	snap.Passes = (ok and type(v) == "table") and v or {}

	ok, v = safeGet("MonetizationService", "GetLivePrices")
	snap.LivePrices = (ok and type(v) == "table") and v or { Passes = {}, Products = {} }

	-- Lock state: PlotService may expose any of these; fall back to attributes.
	local lockedUntil, lockReadyAt
	ok, v = safeGet("PlotService", "GetLockInfo", player)
	if ok and type(v) == "table" then
		lockedUntil, lockReadyAt = v.LockedUntil, v.LockReadyAt
	end
	if lockedUntil == nil then
		ok, v = safeGet("PlotService", "GetLockedUntil", player)
		if ok then
			lockedUntil = v
		end
	end
	if lockReadyAt == nil then
		ok, v = safeGet("PlotService", "GetLockReadyAt", player)
		if ok then
			lockReadyAt = v
		end
	end
	if lockedUntil == nil then
		lockedUntil = (typeof(plot) == "Instance" and plot:GetAttribute("LockedUntil")) or player:GetAttribute("LockedUntil")
	end
	if lockReadyAt == nil then
		lockReadyAt = (typeof(plot) == "Instance" and plot:GetAttribute("LockReadyAt")) or player:GetAttribute("LockReadyAt")
	end
	snap.LockedUntil = tonumber(lockedUntil) or 0
	snap.LockReadyAt = tonumber(lockReadyAt) or 0

	ok, v = safeGet("EventService", "GetServerBoostUntil")
	snap.ServerBoostUntil = (ok and type(v) == "number") and v or 0

	snap.RebirthCost = rebirthCost(data)

	ok, v = safeGet("MonetizationService", "GetIncomeMultiplier", player)
	snap.IncomeMultiplier = ((ok and isFiniteNumber(v)) and v or 1) * crownMult

	ok, v = safeGet("InfluencerService", "GetIndexBonus", player)
	snap.IndexBonus = (ok and isFiniteNumber(v)) and v or 0
	ok, v = safeGet("InfluencerService", "GetCompletedSets", player)
	snap.IndexBonuses = (ok and type(v) == "table") and v or {}
	ok, v = safeGet("InfluencerService", "GetFavoriteLimit", player)
	snap.FavoriteLimit = (ok and type(v) == "number") and v or 1
	-- Tutorial / Daily / Playtime views for the client (RewardService).
	ok, v = safeGet("RewardService", "SnapshotFields", player)
	if ok and type(v) == "table" then
		for k, val in v do
			snap[k] = val
		end
	end
	local okF, bonus, friendsOnline = pcall(function()
		local m = Registry.MonetizationService
		return m.GetFriendBonus(player)
	end)
	snap.FriendBonus = (okF and isFiniteNumber(bonus)) and bonus or 0
	snap.FriendsOnline = (okF and type(friendsOnline) == "number") and friendsOnline or 0

	ok, v = safeGet("InviteService", "GetSnapshot", player)
	snap.Invite = (ok and type(v) == "table") and v or nil

	snap.ServerTime = os.time()
	return snap
end

----------------------------------------------------------------------
-- Public API
----------------------------------------------------------------------
function DataService.Get(player: Player): any
	local session = sessions[player]
	return session and session.Data or nil
end

function DataService.WaitFor(player: Player): any
	while player.Parent == Players do
		local session = sessions[player]
		if session then
			return session.Data
		end
		task.wait(0.1)
	end
	return nil
end

function DataService.AddCash(player: Player, n: number)
	local session = sessions[player]
	if not session or not isFiniteNumber(n) or n <= 0 then
		return
	end
	-- Cash is always a whole number (multipliers can produce fractions)
	session.Data.Cash = math.floor(session.Data.Cash + n)
	updateLeaderstats(player, session.Data)
	DataService.QueuePush(player)
end

function DataService.SpendCash(player: Player, n: number): boolean
	local session = sessions[player]
	if not session or not isFiniteNumber(n) or n < 0 then
		return false
	end
	if session.Data.Cash < n then
		return false
	end
	session.Data.Cash -= n
	updateLeaderstats(player, session.Data)
	DataService.QueuePush(player)
	return true
end

function DataService.NewUid(): string
	uidCounter += 1
	local guid = HttpService:GenerateGUID(false):gsub("-", "")
	return string.lower(guid:sub(1, 12)) .. string.format("%x", uidCounter % 4096)
end

function DataService.Push(player: Player)
	local session = sessions[player]
	if not session then
		return
	end
	session.PushQueued = false
	updateLeaderstats(player, session.Data)
	local ok, snap = pcall(DataService.BuildSnapshot, player)
	if not ok then
		warn("[DataService] BuildSnapshot failed: " .. tostring(snap))
		return
	end
	if snap and player.Parent == Players then
		-- whole once, then only what changed (client/PlayerData puts it together)
		local first = session.Sent == nil
		session.Sent = session.Sent or {}
		local patch, gone = SnapshotPatch.Diff(session.Sent, snap)
		if first then
			Remotes.Event("DataUpdate"):FireClient(player, snap)
		else
			Remotes.Event("DataUpdate"):FireClient(player, patch, gone)
		end
	end
end

-- Coalesces many changes in the same moment into a single DataUpdate.
function DataService.QueuePush(player: Player)
	local session = sessions[player]
	if not session or session.PushQueued then
		return
	end
	session.PushQueued = true
	task.delay(PUSH_COALESCE_DELAY, function()
		if sessions[player] == session and session.PushQueued then
			DataService.Push(player)
		end
	end)
end

function DataService.SaveNow(player: Player): boolean
	local session = sessions[player]
	if not session then
		return false
	end
	return saveSession(player, session, "manual")
end

function DataService.IsSaveDisabled(player: Player): boolean
	local session = sessions[player]
	return session == nil or session.SaveDisabled
end

----------------------------------------------------------------------
-- Rebirth
----------------------------------------------------------------------
-- Why the player can't rebirth right now (nil = they can). free = skip the price (dev console).
function DataService.RebirthRefusal(player: Player, free: boolean?): string?
	local session = sessions[player]
	if not session then
		return "Your data is still loading!"
	end
	local cost = rebirthCost(session.Data)
	if not free and session.Data.Cash < cost then
		return "You need $" .. Config.FormatNumber(cost) .. " to Rebirth!"
	end
	local okCarry, carrying = safeGet("StealService", "IsCarrying", player)
	if okCarry and carrying then
		return "You can't Rebirth while carrying a stolen influencer!"
	end
	return nil
end

-- The data side of a rebirth. RebirthService calls it at the moment of the explosion.
function DataService.ApplyRebirth(player: Player)
	local session = sessions[player]
	if not session then
		return
	end
	local data = session.Data
	data.Cash = Config.Game.StartCash
	data.Pending = 0
	data.Buildings = {}
	data.Base = {}
	-- Kolekcja (Influencers, Indeks), auta i bronie zostają; resetuje się kasa, budynki i Fame.
	-- Sloty wracają do startowych, więc zarabia tylko top N, dopóki gracz nie odbuduje studiów.
	data.Rebirths += 1

	safeCall("LevelService", "ResetFame", player)
	safeCall("PlotService", "RebuildPlot", player)
	safeCall("InfluencerService", "RefreshPlot", player)

	updateLeaderstats(player, data)
	DataService.Push(player)
	task.spawn(saveSession, player, session, "rebirth")

	local okMult, mult = safeGet("MonetizationService", "GetIncomeMultiplier", player)
	notify(
		player,
		string.format("REBIRTH %d! Income multiplier now x%s", data.Rebirths, okMult and string.format("%.1f", mult) or "?"),
		Color3.fromRGB(255, 200, 60),
		6
	)
	pcall(function()
		Remotes.Event("Announce"):FireAllClients(
			string.format("%s reached Rebirth %d!", player.DisplayName, data.Rebirths),
			Color3.fromRGB(255, 200, 60)
		)
	end)
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------
local function onPlayerAdded(player: Player)
	if not started then
		startedSignal:Wait() -- wait until every service has Init-ed and connected to Loaded
	end
	loadPlayer(player)
end

function DataService:Init()
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	if ok then
		store = result
	else
		warn("[DataService] DataStore not available: " .. tostring(result))
		storeAvailable = false
	end

	Players.PlayerAdded:Connect(function(player)
		task.spawn(onPlayerAdded, player)
	end)
	Players.PlayerRemoving:Connect(onPlayerRemoving)

	Remotes.Function("GetSnapshot").OnServerInvoke = function(player: Player)
		if not DataService.WaitFor(player) then
			return nil
		end
		return DataService.BuildSnapshot(player)
	end

	Remotes.Event("SaveSettings").OnServerEvent:Connect(function(player: Player, incoming: any)
		local session = sessions[player]
		if not session then
			return
		end
		if type(incoming) ~= "table" then
			return
		end

		local now = os.clock()
		local times = settingsCallTimes[player]
		if not times then
			times = {}
			settingsCallTimes[player] = times
		end
		while #times > 0 and (now - times[1]) >= SETTINGS_RATE_WINDOW do
			table.remove(times, 1)
		end
		if #times >= SETTINGS_RATE_MAX then
			return
		end
		table.insert(times, now)

		local data = session.Data
		if type(data.Settings) ~= "table" then
			data.Settings = { MusicMuted = false, SfxMuted = false, MusicVolume = 0.5, SfxVolume = 1 }
		end
		local settings = data.Settings

		if type(incoming.MusicMuted) == "boolean" then
			settings.MusicMuted = incoming.MusicMuted
		end
		if type(incoming.SfxMuted) == "boolean" then
			settings.SfxMuted = incoming.SfxMuted
		end
		if isFiniteNumber(incoming.MusicVolume) then
			settings.MusicVolume = math.clamp(incoming.MusicVolume, 0, 1)
		end
		if isFiniteNumber(incoming.SfxVolume) then
			settings.SfxVolume = math.clamp(incoming.SfxVolume, 0, 1)
		end
		if incoming.Effects == "Full" or incoming.Effects == "Low" or incoming.Effects == "Off" then
			settings.Effects = incoming.Effects
		end

		DataService.Push(player)
	end)

	-- Nobody waits for the answer: the client remembers it by itself, the next snapshot carries it.
	Remotes.Event("MenuSeen").OnServerEvent:Connect(function(player: Player, incoming: any)
		local session = sessions[player]
		local fresh = if session and type(session.Data.Settings) == "table" then MenuList.Clean(incoming) else nil
		if fresh then
			local known = session.Data.Settings.Menu or {}
			for id, value in fresh do
				known[id] = math.max(known[id] or 0, value)
			end
			session.Data.Settings.Menu = known
		end
	end)

	game:BindToClose(function()
		local toSave = {}
		for player, session in sessions do
			table.insert(toSave, { player = player, session = session })
		end
		local pending = #toSave
		for _, entry in toSave do
			task.spawn(function()
				pcall(fireRemovingOnce, entry.player, entry.session)
				pcall(saveSession, entry.player, entry.session, "shutdown")
				pending -= 1
			end)
		end
		local deadline = os.clock() + 25
		while pending > 0 and os.clock() < deadline do
			task.wait(0.1)
		end
	end)
end

function DataService:Start()
	-- Offline income once the plot is assigned (slots known -> correct income/s).
	local plotService = Registry.PlotService
	if type(plotService) == "table" and type(plotService.PlotAssigned) == "table" then
		plotService.PlotAssigned:Connect(function(player: Player)
			task.wait(1) -- let InfluencerService place influencers first
			grantOfflineIncome(player)
		end)
	end
	-- Fallback: grant anyway a bit after load if PlotAssigned never comes.
	DataService.Loaded:Connect(function(player: Player)
		task.wait(10)
		grantOfflineIncome(player)
	end)

	-- Only now start loading players: every service has Init-ed and the
	-- listeners above are connected, so nobody misses Loaded.
	started = true
	startedSignal:Fire()
	for _, player in Players:GetPlayers() do
		task.spawn(loadPlayer, player)
	end

	-- Autosave loop.
	task.spawn(function()
		while true do
			task.wait(AUTOSAVE_INTERVAL)
			for player, session in sessions do
				task.spawn(saveSession, player, session, "autosave")
			end
		end
	end)
end

----------------------------------------------------------------------
-- Allow both `DataService.Fn(player)` and `DataService:Fn(player)`.
----------------------------------------------------------------------
for _, name in { "Get", "WaitFor", "AddCash", "SpendCash", "NewUid", "Push", "QueuePush", "SaveNow", "IsSaveDisabled", "BuildSnapshot" } do
	local impl = DataService[name]
	DataService[name] = function(first, ...)
		if first == DataService then
			return impl(...)
		end
		return impl(first, ...)
	end
end

return DataService
