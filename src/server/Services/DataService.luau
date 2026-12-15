--!nonstrict
-- DataService (agent A)
-- Owns all persistent player data: loading/saving (DataStore with retries), autosave,
-- BindToClose, leaderstats, snapshots for the client, offline income and Rebirth.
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
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Signal = require(ReplicatedStorage.Shared.Signal)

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
local MAX_STORED_RECEIPTS = 200
local IS_STUDIO = RunService:IsStudio()

-- Fields that only live for the session and are never written to the DataStore.
local SESSION_ONLY_FIELDS = { JoinTime = true }
-- Fields that are never sent to the client.
local PRIVATE_FIELDS = { Receipts = true }

----------------------------------------------------------------------
-- State
----------------------------------------------------------------------
type Session = {
	Data: any,
	SaveDisabled: boolean, -- true when the DataStore is unavailable (Studio) -> never write
	Saving: boolean,
	OfflineSeconds: number, -- seconds away since last session, computed at load
	OfflineGranted: boolean,
	PushQueued: boolean,
	Leaderstats: Folder?,
}

local sessions: { [Player]: Session } = {}
local loading: { [Player]: boolean } = {}
local rebirthBusy: { [Player]: boolean } = {}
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
		Buildings = {},
		Vehicles = { scooter = true },
		Weapons = { selfie_stick = true },
		Stats = { CratesOpened = 0, Steals = 0, TimesRobbed = 0 },
		LastOnline = now,
		JoinTime = now,
		FirstJoin = now,
		ShieldUntil = 0,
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
	for _, field in { "Cash", "TotalEarned", "Pending", "Rebirths", "ShieldUntil", "LastOnline", "FirstJoin" } do
		if not isFiniteNumber(data[field]) or data[field] < 0 then
			data[field] = defaults[field]
		end
	end
	data.Rebirths = math.floor(data.Rebirths)
	data.Cash = math.floor(data.Cash)

	-- Influencers: keep only valid records for influencers that still exist.
	local validMutations = {}
	for _, m in Config.Mutations do
		validMutations[m.Name] = true
	end
	local cleaned = {}
	for uid, rec in data.Influencers do
		if type(rec) == "table" and type(rec.Id) == "string" and Config.Influencers[rec.Id] then
			local key = tostring(rec.Uid or uid)
			cleaned[key] = {
				Uid = key,
				Id = rec.Id,
				Mutation = (type(rec.Mutation) == "string" and validMutations[rec.Mutation]) and rec.Mutation or "Normal",
				Favorite = if rec.Favorite == true then true else nil,
			}
		end
	end
	data.Influencers = cleaned

	-- Indeks: tylko istniejący influencerzy/mutacje; wszystko, co gracz ma, jest odkryte (stare zapisy).
	local discovered = {}
	for id, v in data.Discovered do
		if v == true and type(id) == "string" and Config.Influencers[id] then
			discovered[id] = true
		end
	end
	local discoveredMuts = {}
	for id, muts in data.DiscoveredMutations do
		if type(id) == "string" and Config.Influencers[id] and type(muts) == "table" then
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
		discovered[rec.Id] = true
		discoveredMuts[rec.Id] = discoveredMuts[rec.Id] or {}
		discoveredMuts[rec.Id][rec.Mutation] = true
	end
	data.Discovered = discovered
	data.DiscoveredMutations = discoveredMuts

	-- Buildings / vehicles / weapons: drop unknown ids.
	for id in data.Buildings do
		if not Config.Buildings[id] then
			data.Buildings[id] = nil
		end
	end
	for id in data.Vehicles do
		if not Config.Vehicles[id] then
			data.Vehicles[id] = nil
		end
	end
	for id in data.Weapons do
		if not Config.Weapons[id] then
			data.Weapons[id] = nil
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
	local receipts = out.Receipts
	if type(receipts) == "table" then
		local list = {}
		for id, t in receipts do
			table.insert(list, { id = id, t = tonumber(t) or 0 })
		end
		if #list > MAX_STORED_RECEIPTS then
			table.sort(list, function(a, b)
				return a.t > b.t
			end)
			local kept = {}
			for i = 1, MAX_STORED_RECEIPTS do
				kept[list[i].id] = list[i].t
			end
			out.Receipts = kept
			data.Receipts = deepCopy(kept)
		end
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
local function saveSession(player: Player, session: Session, reason: string): boolean
	if session.SaveDisabled or not store then
		return IS_STUDIO -- in Studio a disabled save counts as "ok"
	end
	-- Avoid overlapping saves of the same player (autosave vs leave vs shutdown).
	local waited = 0
	while session.Saving and waited < 30 do
		task.wait(0.1)
		waited += 0.1
	end
	session.Saving = true
	session.Data.LastOnline = os.time()
	local payload = serialize(session.Data)
	local key = keyFor(player)
	local ok, err = withRetries("Save(" .. reason .. ") " .. key, function()
		return (store :: DataStore):UpdateAsync(key, function(_old)
			return payload
		end)
	end)
	session.Saving = false
	if not ok then
		warn("[DataService] Could not save " .. key .. ": " .. tostring(err))
	end
	return ok
end

local function loadPlayer(player: Player)
	if sessions[player] or loading[player] then
		return
	end
	loading[player] = true

	local data
	local saveDisabled = false

	if store and storeAvailable then
		local key = keyFor(player)
		local ok, result = withRetries("Load " .. key, function()
			return (store :: DataStore):GetAsync(key)
		end)
		if ok then
			data = result
		elseif IS_STUDIO then
			warn("[DataService] DataStore unavailable in Studio, using fresh data (no saving). " .. tostring(result))
			saveDisabled = true
			if isNoAccessError(result) then
				storeAvailable = false
			end
		else
			-- Live server: never risk overwriting real data with a fresh profile.
			loading[player] = nil
			player:Kick("Could not load your data (Roblox DataStore issue). Please rejoin in a moment.")
			return
		end
	else
		saveDisabled = true
	end

	if player.Parent ~= Players then
		loading[player] = nil
		return
	end

	local isNew = data == nil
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
		OfflineSeconds = offlineSeconds,
		OfflineGranted = isNew,
		PushQueued = false,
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
	local session = sessions[player]
	if not session then
		loading[player] = nil
		return
	end
	-- Let other services clean up (StealService.Drop etc.) before we save.
	DataService.Removing:Fire(player, session.Data)
	task.wait() -- give the spawned Removing handlers a frame to run
	saveSession(player, session, "leave")
	sessions[player] = nil
	rebirthBusy[player] = nil
end

----------------------------------------------------------------------
-- Offline income
----------------------------------------------------------------------
local function offlineCap(data: any): number
	local cap = Config.Game.OfflineCapSeconds
	for id in data.Buildings do
		local b = Config.Buildings[id]
		if b and b.Kind == "Offline" and b.OfflineBonus then
			cap += b.OfflineBonus
		end
	end
	return cap
end

local function grantOfflineIncome(player: Player)
	local session = sessions[player]
	if not session or session.OfflineGranted then
		return
	end
	session.OfflineGranted = true

	local data = session.Data
	local seconds = math.min(session.OfflineSeconds, offlineCap(data))
	if seconds < 60 then
		return
	end
	local ok, ips = safeGet("InfluencerService", "GetIncomePerSecond", player)
	if not ok or not isFiniteNumber(ips) or ips <= 0 then
		return
	end
	local amount = math.floor(seconds * ips * Config.Game.OfflineIncomeRate)
	if amount <= 0 then
		return
	end
	data.Pending += amount
	data.TotalEarned += amount
	DataService.Push(player)
	-- Client (UI) shows a "while you were away" popup; seconds = real time away,
	-- capSeconds = offline cap, amount = money added to Pending.
	Remotes.Event("OfflineEarnings"):FireClient(player, amount, session.OfflineSeconds, offlineCap(data))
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
			snap[k] = v
		end
	end

	local ok, v = safeGet("InfluencerService", "GetIncomePerSecond", player)
	snap.IncomePerSecond = (ok and isFiniteNumber(v)) and v or 0

	ok, v = safeGet("PlotService", "GetSlotCount", player)
	snap.SlotCount = (ok and type(v) == "number") and v or Config.Game.BaseSlots

	local plot
	ok, plot = safeGet("PlotService", "GetPlot", player)
	snap.PlotIndex = (ok and typeof(plot) == "Instance") and plot:GetAttribute("Index") or nil

	ok, v = safeGet("MonetizationService", "PassesSnapshot", player)
	snap.Passes = (ok and type(v) == "table") and v or {}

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
	snap.IncomeMultiplier = (ok and isFiniteNumber(v)) and v or 1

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
		Remotes.Event("DataUpdate"):FireClient(player, snap)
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
local function doRebirth(player: Player)
	local session = sessions[player]
	if not session or rebirthBusy[player] then
		return
	end
	local data = session.Data
	local cost = rebirthCost(data)
	if data.Cash < cost then
		notify(player, "You need $" .. Config.FormatNumber(cost) .. " to Rebirth!", Color3.fromRGB(255, 90, 90))
		return
	end
	local okCarry, carrying = safeGet("StealService", "IsCarrying", player)
	if okCarry and carrying then
		notify(player, "You can't Rebirth while carrying a stolen influencer!", Color3.fromRGB(255, 90, 90))
		return
	end

	rebirthBusy[player] = true

	data.Cash = Config.Game.StartCash
	data.Pending = 0
	data.Buildings = {}
	-- Kolekcja (Influencers, Indeks), auta i bronie zostają; resetuje się tylko kasa i budynki.
	-- Sloty wracają do startowych, więc zarabia tylko top N, dopóki gracz nie odbuduje studiów.
	data.Rebirths += 1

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

	task.delay(1, function()
		rebirthBusy[player] = nil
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

	Remotes.Event("Rebirth").OnServerEvent:Connect(function(player: Player)
		doRebirth(player)
	end)

	game:BindToClose(function()
		local pending = 0
		for player, session in sessions do
			pending += 1
			task.spawn(function()
				pcall(saveSession, player, session, "shutdown")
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
