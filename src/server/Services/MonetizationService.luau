--!nonstrict
-- MonetizationService (agent A)
-- Game pass ownership (cached), income multiplier, purchase prompts,
-- developer product receipts (idempotent via data.Receipts) and Studio simulation.
--
-- Public API (both `.Fn(player)` and `:Fn(player)` work):
--   HasPass(player, key) -> boolean
--   GetIncomeMultiplier(player) -> number (passes, server boost, rebirths, friend bonus)
--   GetFriendBonus(player) -> (bonus: number, friendsOnline: number)  e.g. 0.2, 2
--   Also sets player attributes FriendsOnline (int) and FriendBonus (0..FriendBonusMax) for the UI.
--   PassesSnapshot(player) -> {[key]=true}
--   GetLivePrices() -> { Passes = {[key]=number}, Products = {[key]=number} }
--   PassGranted: Signal(player, key)

local Players = game:GetService("Players")
local MarketplaceService = game:GetService("MarketplaceService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Signal = require(ReplicatedStorage.Shared.Signal)

local MonetizationService = {}
MonetizationService.PassGranted = Signal.new()

local IS_STUDIO = RunService:IsStudio()
local PROMPT_COOLDOWN = 1
local OWNERSHIP_ATTEMPTS = 3
local PRICE_FETCH_ATTEMPTS = 3

-- Minimum cash for scaled cash packs (Config comments: S min 5000, L min 50000).
local CASH_MIN_DEFAULT = { CashSmall = 5_000, CashLarge = 50_000 }

local COLOR_OK = Color3.fromRGB(90, 255, 120)
local COLOR_TEST = Color3.fromRGB(255, 200, 80)
local COLOR_ERR = Color3.fromRGB(255, 90, 90)

----------------------------------------------------------------------
-- State
----------------------------------------------------------------------
local owned: { [Player]: { [string]: boolean } } = {}
local passesChecked: { [Player]: boolean } = {} -- Roblox answered (or gave up) about every pass
local lastPrompt: { [Player]: number } = {}
local passKeyById: { [number]: string } = {}
-- friends[a][b] = true when a and b are Roblox friends and both are in this server (symmetric).
local friends: { [Player]: { [Player]: boolean } } = {}
local productKeyById: { [number]: string } = {}
local livePassPrices: { [string]: number } = {}
local liveProductPrices: { [string]: number } = {}
local livePricesStarted = false

for key, pass in Config.GamePasses do
	livePassPrices[key] = pass.Price or 0
	if pass.Id and pass.Id > 0 then
		passKeyById[pass.Id] = key
	end
end
for key, product in Config.Products do
	liveProductPrices[key] = product.Price or 0
	if product.Id and product.Id > 0 then
		productKeyById[product.Id] = key
	end
end

----------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------
local function notify(player: Player, text: string, color: Color3?, duration: number?)
	pcall(function()
		Remotes.Event("Notify"):FireClient(player, text, color, duration)
	end)
end

local function dataService()
	return Registry.DataService
end

local function push(player: Player)
	local ds = dataService()
	if ds then
		pcall(ds.Push, player)
	end
end

-- Side-effect-free getter on another service; tolerant of `.` vs `:` definitions.
local function safeGet(svcName: string, fnName: string, ...: any): (boolean, any)
	local svc = Registry[svcName]
	if type(svc) ~= "table" or type(svc[fnName]) ~= "function" then
		return false, nil
	end
	local ok, result = pcall(svc[fnName], ...)
	if ok then
		return true, result
	end
	local ok2, result2 = pcall(svc[fnName], svc, ...)
	if ok2 then
		return true, result2
	end
	return false, nil
end

local function ownedTable(player: Player): { [string]: boolean }
	local t = owned[player]
	if not t then
		t = {}
		owned[player] = t
	end
	return t
end

-- Marks a pass as owned and lets other services react (RocketCar, BanHammer, ExtraSlots...).
local function grantPass(player: Player, key: string, silent: boolean?)
	local t = ownedTable(player)
	if t[key] then
		return
	end
	t[key] = true
	MonetizationService.PassGranted:Fire(player, key)
	if not silent then
		local pass = Config.GamePasses[key]
		notify(player, "Thanks! " .. (pass and pass.Name or key) .. " unlocked!", COLOR_OK, 5)
	end
	push(player)
end

local function fetchOwnership(player: Player)
	local t = ownedTable(player)
	for key, pass in Config.GamePasses do
		if pass.Id and pass.Id > 0 and not t[key] then
			for attempt = 1, OWNERSHIP_ATTEMPTS do
				local ok, result = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, pass.Id)
				if ok then
					if result and player.Parent == Players then
						grantPass(player, key, true)
					end
					break
				end
				warn(string.format("[Monetization] UserOwnsGamePassAsync %s failed (%d): %s", key, attempt, tostring(result)))
				task.wait(attempt)
			end
		end
		if player.Parent ~= Players then
			return
		end
	end
	passesChecked[player] = true
end

----------------------------------------------------------------------
-- Public API
----------------------------------------------------------------------
-- false = still asking Roblox which passes this player owns, HasPass may turn true in a moment
function MonetizationService.PassesChecked(player: Player): boolean
	return passesChecked[player] == true
end

function MonetizationService.HasPass(player: Player, key: string): boolean
	local t = owned[player]
	return t ~= nil and t[key] == true
end

function MonetizationService.PassesSnapshot(player: Player): { [string]: boolean }
	local out = {}
	local t = owned[player]
	if t then
		for key, has in t do
			if has then
				out[key] = true
			end
		end
	end
	return out
end

local function queuePushAll()
	local ds = dataService()
	if not ds then
		return
	end
	for _, p in Players:GetPlayers() do
		if ds.QueuePush then
			pcall(ds.QueuePush, p)
		elseif ds.Push then
			pcall(ds.Push, p)
		end
	end
end

local function fetchLivePrice(id: number, infoType: Enum.InfoType, label: string): number?
	for attempt = 1, PRICE_FETCH_ATTEMPTS do
		local ok, info = pcall(MarketplaceService.GetProductInfo, MarketplaceService, id, infoType)
		if ok then
			if type(info) == "table" and type(info.PriceInRobux) == "number" and info.PriceInRobux == info.PriceInRobux and info.PriceInRobux >= 0 then
				return info.PriceInRobux
			end
			return nil
		end
		local errStr = tostring(info)
		if errStr:find("HTTP 400") or errStr:find("HTTP 404") or errStr:find("Invalid") then
			warn(string.format("[Monetization] GetProductInfo %s (%d) failed: %s", label, id, errStr))
			return nil
		end
		if attempt < PRICE_FETCH_ATTEMPTS then
			task.wait(attempt)
		else
			warn(string.format("[Monetization] GetProductInfo %s (%d) failed: %s", label, id, errStr))
		end
	end
	return nil
end

local function fetchAllLivePrices()
	for key, pass in Config.GamePasses do
		if pass.Id and pass.Id > 0 then
			task.spawn(function()
				local price = fetchLivePrice(pass.Id, Enum.InfoType.GamePass, "Pass:" .. key)
				if price ~= nil and livePassPrices[key] ~= price then
					livePassPrices[key] = price
					queuePushAll()
				end
			end)
		end
	end
	for key, product in Config.Products do
		if product.Id and product.Id > 0 then
			task.spawn(function()
				local price = fetchLivePrice(product.Id, Enum.InfoType.Product, "Product:" .. key)
				if price ~= nil and liveProductPrices[key] ~= price then
					liveProductPrices[key] = price
					queuePushAll()
				end
			end)
		end
	end
end

local function ensureLivePricesFetch()
	if not livePricesStarted then
		livePricesStarted = true
		task.spawn(fetchAllLivePrices)
	end
end

function MonetizationService.GetLivePrices(): { Passes: { [string]: number }, Products: { [string]: number } }
	ensureLivePricesFetch()
	local passes: { [string]: number } = {}
	for key, pass in Config.GamePasses do
		local cached = livePassPrices[key]
		passes[key] = if type(cached) == "number" then cached else (pass.Price or 0)
	end
	local products: { [string]: number } = {}
	for key, product in Config.Products do
		local cached = liveProductPrices[key]
		products[key] = if type(cached) == "number" then cached else (product.Price or 0)
	end
	return {
		Passes = passes,
		Products = products,
	}
end

----------------------------------------------------------------------
-- Friend bonus: +FriendBonusPerFriend income per friend in this server, capped.
-- IsFriendsWith yields (web call), so results are cached per pair on join and
-- GetIncomeMultiplier stays cheap and non-yielding.
----------------------------------------------------------------------
local function friendCount(player: Player): number
	local n = 0
	local set = friends[player]
	if set then
		for other in set do
			if other.Parent == Players then
				n += 1
			end
		end
	end
	return n
end

function MonetizationService.GetFriendBonus(player: Player): (number, number)
	local n = friendCount(player)
	local per = Config.Game.FriendBonusPerFriend or 0.1
	local cap = Config.Game.FriendBonusMax or 0.3
	return math.min(n * per, cap), n
end

local function refreshFriendState(player: Player)
	if player.Parent ~= Players then
		return
	end
	local bonus, n = MonetizationService.GetFriendBonus(player)
	player:SetAttribute("FriendsOnline", n)
	player:SetAttribute("FriendBonus", bonus)
	push(player) -- income/IncomeMultiplier in the snapshot changed
end

function MonetizationService.IsFriend(a: Player, b: Player): boolean
	return friends[a] ~= nil and friends[a][b] == true
end

local function setFriends(a: Player, b: Player, value: boolean?)
	if friends[a] then
		friends[a][b] = value
	end
	if friends[b] then
		friends[b][a] = value
	end
end

local function checkFriendsOnJoin(player: Player)
	friends[player] = friends[player] or {}
	for _, other in Players:GetPlayers() do
		if other ~= player then
			local ok, isFriend = pcall(player.IsFriendsWith, player, other.UserId)
			if ok and isFriend and player.Parent == Players and other.Parent == Players then
				friends[other] = friends[other] or {}
				setFriends(player, other, true)
				refreshFriendState(other)
			end
		end
	end
	refreshFriendState(player)
end

local function clearFriends(player: Player)
	local set = friends[player]
	friends[player] = nil
	if set then
		for other in set do
			if friends[other] then
				friends[other][player] = nil
				refreshFriendState(other)
			end
		end
	end
end

function MonetizationService.GetIncomeMultiplier(player: Player): number
	local mult = 1
	for key, passMult in Config.PassIncomeMult do
		if MonetizationService.HasPass(player, key) then
			mult *= passMult
		end
	end

	local ok, boost = safeGet("EventService", "GetServerBoostMult")
	if ok and type(boost) == "number" and boost > 0 then
		mult *= boost
	end

	local ds = dataService()
	local data = ds and ds.Get(player)
	if data then
		mult *= 1 + (data.Rebirths or 0) * Config.Game.RebirthMultiplierStep
	end

	mult *= 1 + (MonetizationService.GetFriendBonus(player))
	local okCrew, crew = safeGet("CoopService", "GetHostBonus", player)
	if okCrew and type(crew) == "number" then
		mult *= 1 + crew
	end
	return mult
end

----------------------------------------------------------------------
-- Product granting
----------------------------------------------------------------------
-- Applies a developer product. Errors (thrown) mean "not granted" -> receipt is retried.
local function grantProduct(player: Player, key: string)
	local product = Config.Products[key]
	assert(product, "unknown product " .. tostring(key))
	local ds = dataService()
	local data = ds and ds.Get(player)
	assert(data, "player data not loaded")
	local now = os.time()

	if product.Kind == "Crate" then
		local crateService = Registry.CrateService
		assert(crateService and crateService.OpenCrate, "CrateService missing")
		-- nil = nothing was granted: throw, so the receipt is retried instead of eating the Robux
		assert(crateService.OpenCrate(player, product.Crate or "viral", true), "crate opening failed")
	elseif product.Kind == "CashScaled" then
		local _, ips = safeGet("InfluencerService", "GetIncomePerSecond", player)
		ips = (type(ips) == "number" and ips == ips) and ips or 0
		local minimum = product.Min or CASH_MIN_DEFAULT[key] or 0
		local amount = math.floor(math.max(minimum, ips * (product.Seconds or 0)))
		ds.AddCash(player, amount)
		notify(player, "+$" .. Config.FormatNumber(amount) .. " added to your wallet!", COLOR_OK, 5)
	elseif product.Kind == "Shield" then
		data.ShieldUntil = math.max(now, tonumber(data.ShieldUntil) or 0) + (product.Seconds or 0)
		notify(player, string.format("Base shield active for %d min!", math.floor((data.ShieldUntil - now) / 60)), COLOR_OK, 5)
	elseif product.Kind == "SkipLock" then
		local plotService = Registry.PlotService
		assert(plotService and plotService.ResetLockCooldown, "PlotService missing")
		plotService.ResetLockCooldown(player)
		notify(player, "Lock cooldown reset!", COLOR_OK, 4)
	elseif product.Kind == "ServerBoost" then
		local eventService = Registry.EventService
		assert(eventService and eventService.StartServerBoost, "EventService missing")
		eventService.StartServerBoost(product.Seconds or 600, player.Name)
	elseif product.Kind == "LuckPotion" then
		local luckService = Registry.LuckService
		assert(luckService and luckService.AddPotion, "LuckService missing")
		local untilT = luckService.AddPotion(player, product.Seconds or 900)
		notify(player, string.format("🍀 x%d Luck Potion active for %d min!", (Config.Luck and Config.Luck.PotionMult) or 2, math.floor((untilT - now) / 60 + 0.5)), COLOR_OK, 5)
	elseif product.Kind == "ServerLuck" then
		local luckService = Registry.LuckService
		assert(luckService and luckService.StartLuckEvent, "LuckService missing")
		luckService.StartLuckEvent(product.Seconds or 600, player.Name)
	elseif product.Kind == "ServerBar" then
		local crateEvents = Registry.CrateEventService
		assert(crateEvents and crateEvents.FillBar, "CrateEventService missing")
		crateEvents.FillBar(player)
	elseif product.Kind == "TowerContinue" then
		local tower = Registry.TowerService
		assert(tower and tower.GrantContinue, "TowerService missing")
		tower.GrantContinue(player)
	elseif product.Kind == "TowerBoost" then
		local tower = Registry.TowerService
		assert(tower and tower.GrantBoost, "TowerService missing")
		tower.GrantBoost(player, product.Runs or 1)
	elseif product.Kind == "BattlePass" then
		local bp = Registry.BattlePassService
		assert(bp and bp.GrantPremium, "BattlePassService missing")
		assert(bp.GrantPremium(player), "no season to unlock")
	elseif product.Kind == "BattlePassLevels" then
		local bp = Registry.BattlePassService
		assert(bp and bp.GrantLevels, "BattlePassService missing")
		assert(bp.GrantLevels(player, product.Levels or 1), "no season to level up")
	elseif product.Kind == "ViralBoost" then
		local viral = Registry.ViralRunService
		assert(viral and viral.GrantBoost, "ViralRunService missing")
		viral.GrantBoost(player, product.Boost, product.Runs or 1)
	elseif product.Kind == "NitroFuel" then
		local nitro = Registry.NitroService
		assert(nitro and nitro.Grant, "NitroService missing")
		nitro.Grant(player, product.Boosts)
	else
		error("unknown product kind " .. tostring(product.Kind))
	end
	push(player)
end

local function applyProduct(player: Player, key: string)
	grantProduct(player, key)
	if Config.Products[key].PaidRandom and Registry.PaidPolicyService then
		Registry.PaidPolicyService.MarkPaid(player)
	end
end

-- Why this player may not buy it (Roblox rules for paid random items), nil = fine.
local function policyRefusal(player: Player, def: any): string?
	if not def.PaidRandom then
		return nil
	end
	local policy = Registry.PaidPolicyService
	if not policy then
		return "This is not available right now."
	end
	local ok, why = policy.CanBuyRandom(player)
	return if ok then nil else why
end

local function processReceipt(receiptInfo): Enum.ProductPurchaseDecision
	local player = Players:GetPlayerByUserId(receiptInfo.PlayerId)
	if not player then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local key = productKeyById[receiptInfo.ProductId]
	if not key then
		warn("[Monetization] Unknown product id " .. tostring(receiptInfo.ProductId))
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	local ds = dataService()
	local data = ds and ds.WaitFor(player)
	if not data then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	data.Receipts = data.Receipts or {}
	local purchaseId = tostring(receiptInfo.PurchaseId)

	if not data.Receipts[purchaseId] then
		local ok, err = pcall(applyProduct, player, key)
		if not ok then
			warn("[Monetization] Granting " .. key .. " failed: " .. tostring(err))
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		data.Receipts[purchaseId] = os.time()
	end

	-- Persist before confirming; if the save fails Roblox will retry and the
	-- PurchaseId check above prevents granting twice.
	if ds.SaveNow and not ds.SaveNow(player) then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

----------------------------------------------------------------------
-- Prompting
----------------------------------------------------------------------
local function onPromptPurchase(player: Player, kind: any, key: any)
	if type(kind) ~= "string" or type(key) ~= "string" then
		return
	end
	local now = os.clock()
	if lastPrompt[player] and now - lastPrompt[player] < PROMPT_COOLDOWN then
		notify(player, "Slow down! Try again in a second.", Color3.fromRGB(255, 200, 60), 2)
		return
	end
	lastPrompt[player] = now

	if kind == "Pass" then
		local pass = Config.GamePasses[key]
		if not pass then
			return
		end
		if MonetizationService.HasPass(player, key) then
			notify(player, "You already own " .. pass.Name .. "!", COLOR_OK)
			return
		end
		local refusal = policyRefusal(player, pass)
		if refusal then
			notify(player, refusal, COLOR_ERR, 5)
			return
		end
		if pass.Id == 0 then
			if IS_STUDIO then
				grantPass(player, key, true)
				notify(player, "[TEST] Simulated pass purchase: " .. pass.Name, COLOR_TEST, 5)
			else
				notify(player, pass.Name .. " is not available yet.", COLOR_ERR)
			end
			return
		end
		local ok, err = pcall(MarketplaceService.PromptGamePassPurchase, MarketplaceService, player, pass.Id)
		if not ok then
			warn("[Monetization] PromptGamePassPurchase failed: " .. tostring(err))
		end
	elseif kind == "Product" then
		local product = Config.Products[key]
		if not product then
			return
		end
		local policyWhy = policyRefusal(player, product)
		if policyWhy then
			notify(player, policyWhy, COLOR_ERR, 5)
			return
		end
		if product.Kind == "TowerContinue" then
			-- only sell a Continue when it can be used right now
			local tower = Registry.TowerService
			if not (tower and tower.CanBuyContinue and tower.CanBuyContinue(player)) then
				notify(player, "You can't use a Continue right now.", COLOR_ERR)
				return
			end
		end
		if product.Kind == "BattlePass" or product.Kind == "BattlePassLevels" then
			-- never sell a pass twice or levels that don't exist
			local bp = Registry.BattlePassService
			local refusal = if bp and bp.BuyRefusal then bp.BuyRefusal(player, product.Kind, product.Levels) else "The Battle Pass is not ready yet."
			if refusal then
				notify(player, refusal, COLOR_ERR)
				return
			end
		end
		if product.Id == 0 then
			if IS_STUDIO then
				local ok, err = pcall(applyProduct, player, key)
				if ok then
					notify(player, "[TEST] Simulated purchase: " .. product.Name, COLOR_TEST, 5)
				else
					warn("[Monetization] Simulated product failed: " .. tostring(err))
					notify(player, "[TEST] Purchase failed: " .. tostring(err), COLOR_ERR, 5)
				end
			else
				notify(player, product.Name .. " is not available yet.", COLOR_ERR)
			end
			return
		end
		local ok, err = pcall(MarketplaceService.PromptProductPurchase, MarketplaceService, player, product.Id)
		if not ok then
			warn("[Monetization] PromptProductPurchase failed: " .. tostring(err))
		end
	end
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------
function MonetizationService:Init()
	Players.PlayerAdded:Connect(function(player)
		ownedTable(player)
		task.spawn(fetchOwnership, player)
		task.spawn(checkFriendsOnJoin, player)
	end)
	for _, player in Players:GetPlayers() do
		ownedTable(player)
		task.spawn(fetchOwnership, player)
		task.spawn(checkFriendsOnJoin, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		clearFriends(player)
		-- Keep the cache briefly so Removing/save handlers can still query it.
		task.delay(5, function()
			if player.Parent ~= Players then
				owned[player] = nil
				passesChecked[player] = nil
				lastPrompt[player] = nil
			end
		end)
	end)

	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player: Player, passId: number, purchased: boolean)
		if not purchased then
			return
		end
		local key = passKeyById[passId]
		if key then
			grantPass(player, key)
		end
	end)

	MarketplaceService.ProcessReceipt = processReceipt

	Remotes.Event("PromptPurchase").OnServerEvent:Connect(onPromptPurchase)
	ensureLivePricesFetch()
end

function MonetizationService:Start() end

----------------------------------------------------------------------
-- Allow both `.Fn(player)` and `:Fn(player)`.
----------------------------------------------------------------------
for _, name in { "HasPass", "PassesSnapshot", "GetIncomeMultiplier", "GetFriendBonus", "GetLivePrices" } do
	local impl = MonetizationService[name]
	MonetizationService[name] = function(first, ...)
		if first == MonetizationService then
			return impl(...)
		end
		return impl(first, ...)
	end
end

return MonetizationService
