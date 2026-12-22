-- Paid random items rules (PaidPolicyService) and what MonetizationService sells. Run from the repo root with Lune:
-- `lune run tests/paid_policy_test`. Runs the real services with fake Roblox services.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local process = require("@lune/process")

local failed = 0
local function check(ok: any, msg: string)
	if not ok then
		failed += 1
		print("FAIL " .. msg)
	end
end

local function world(info: any, studio: boolean?)
	local w: any = { Notes = {}, Prompts = {}, Retry = nil, Info = info, Data = { Rebirths = 0 } }
	local signal = { Connect = function() end }
	local Players: any = { PlayerAdded = signal, PlayerRemoving = signal }
	local attrs = {}
	local player: any = { Name = "P", UserId = 1, Parent = Players }
	function player:SetAttribute(k, v) attrs[k] = v end
	function player:GetAttribute(k) return attrs[k] end
	function player:IsFriendsWith() return false end
	function Players:GetPlayers() return { player } end
	function Players:GetPlayerByUserId() return player end
	local handlers = {}
	local Market: any = { PromptGamePassPurchaseFinished = signal }
	function Market:UserOwnsGamePassAsync(_, id) return w.Owned == id end
	function Market:GetProductInfo() return {} end
	function Market:PromptProductPurchase(_, id) table.insert(w.Prompts, id) end
	function Market:PromptGamePassPurchase(_, id) table.insert(w.Prompts, id) end
	local services: any = {
		Players = Players,
		MarketplaceService = Market,
		RunService = { IsStudio = function() return studio == true end },
		PolicyService = { GetPolicyInfoForPlayerAsync = function()
			if w.Info == nil then error("web down") end
			return w.Info
		end },
	}
	local modules: any = { Registry = { DataService = {
		Get = function() return w.Data end, Push = function() end, WaitFor = function() return w.Data end,
		AddCash = function() end, SaveNow = function() return true end,
	} } }
	modules.Remotes = { Event = function(name)
		return {
			FireClient = function(_, _, text) table.insert(w.Notes, text) end,
			OnServerEvent = { Connect = function(_, f) handlers[name] = f end },
		}
	end }
	modules.Signal = { new = function() return { Fire = function() end, Connect = signal.Connect } end }
	services.ReplicatedStorage = { Shared = { BasePlan = "BasePlan", WaitForChild = function(_, n) return n end, Config = "Config", Remotes = "Remotes", Signal = "Signal" } }
	local clock = 0
	local env: any = setmetatable({
		game = { GetService = function(_, n) return services[n] end },
		script = { Parent = { BasePlan = "BasePlan", Parent = { Registry = "Registry" } } },
		require = function(n) return modules[n] end,
		warn = function() end,
		os = setmetatable({ clock = function() clock += 10; return clock end }, { __index = os }),
		task = {
			spawn = function(f, ...)
				local co = if type(f) == "thread" then f else coroutine.create(f)
				assert(coroutine.resume(co, ...))
			end,
			wait = function() w.Retry = coroutine.running(); return coroutine.yield() end,
			delay = function() end,
		},
	}, { __index = function(_, k) return roblox[k] or getfenv()[k] end })
	for k, v in { Color3 = roblox.Color3, Vector3 = roblox.Vector3, CFrame = roblox.CFrame, Enum = roblox.Enum } :: any do env[k] = v end
	local function load(path) return luau.load(fs.readFile(path), { debugName = path, environment = env, injectGlobals = true })() end
	env.Enum = setmetatable({ InfoType = { GamePass = 1, Product = 2 }, ProductPurchaseDecision = { NotProcessedYet = "no", PurchaseGranted = "yes" } },
		{ __index = function(_, k) return roblox.Enum[k] end })
	modules.BasePlan = load("src/shared/BasePlan.luau")
	local Config = load("src/shared/Config.luau")
	modules.Config = Config
	local id = 100
	for _, list in { Config.GamePasses, Config.Products } do
		for _, def in list do id += 1; def.Id = id end
	end
	w.Config = Config
	modules.Registry.PaidPolicyService = load("src/server/Services/PaidPolicyService.luau")
	modules.Registry.MonetizationService = load("src/server/Services/MonetizationService.luau")
	w.Policy, w.Money, w.Player, w.Registry, w.Market = modules.Registry.PaidPolicyService, modules.Registry.MonetizationService, player, modules.Registry, Market
	w.Start = function()
		w.Policy:Init()
		w.Money:Init()
	end
	w.Prompt = function(kind, key)
		w.Prompts = {}
		handlers.PromptPurchase(player, kind, key)
		return #w.Prompts == 1
	end
	return w
end

local FREE = { ArePaidRandomItemsRestricted = false, IsPaidItemTradingAllowed = true }
local BLOCKED = { ArePaidRandomItemsRestricted = true, IsPaidItemTradingAllowed = false }

-- allowed player: everything is for sale
local w = world(FREE)
w.Start()
for key in w.Config.GamePasses do check(w.Prompt("Pass", key), "allowed player can buy pass " .. key) end
check(w.Prompt("Product", "TurboCrate") and w.Prompt("Product", "CashSmall"), "allowed player can buy crates and cash")
check(w.Policy.CanTrade(w.Player), "allowed player can trade")
check(w.Player:GetAttribute("PaidRandomOff") == nil and w.Player:GetAttribute("PaidTradeOff") == nil, "nothing hidden for an allowed player")

-- restricted player: nothing marked PaidRandom, the rest still sells
w = world(BLOCKED)
w.Start()
local special = { TowerContinue = true, BattlePass = true, BattlePassLevel = true, BattlePassLevels = true } -- own rules on top
for kind, list in { Pass = w.Config.GamePasses, Product = w.Config.Products } :: any do
	for key, def in list do
		if def.PaidRandom then
			check(not w.Prompt(kind, key), "restricted player can't buy " .. key)
		elseif not special[key] then
			check(w.Prompt(kind, key), "restricted player can buy " .. key)
		end
	end
end
check(w.Player:GetAttribute("PaidRandomOff") == true, "restricted player: UI hides the items")
check(not w.Policy.CanTrade(w.Player), "restricted player can't trade")
check(w.Policy.CanSpendOnRandom(w.Player), "earned cash still opens crates")
w.Data.PaidRandom = true
check(not w.Policy.CanSpendOnRandom(w.Player), "bought cash doesn't")

-- a cash pass bought on the game page counts as bought cash
w = world(BLOCKED)
w.Owned = w.Config.GamePasses.DoubleCash.Id
w.Start()
check(not w.Policy.CanSpendOnRandom(w.Player), "x2 Cash owner on a restricted account can't open crates for cash")

-- a purchase marks the account, a non-random one doesn't
w = world(FREE)
w.Start()
local function receipt(key) return w.Market.ProcessReceipt({ PlayerId = 1, ProductId = w.Config.Products[key].Id, PurchaseId = key }) end
check(receipt("Shield") == "yes" and not w.Data.PaidRandom, "shield doesn't mark the account")
check(receipt("CashSmall") == "yes" and w.Data.PaidRandom == true, "cash pack marks the account")

-- web down: blocked, then the retry opens it; Studio stays open
w = world(nil)
w.Start()
check(not w.Prompt("Product", "TurboCrate") and w.Player:GetAttribute("PaidRandomOff") == true, "unknown policy = blocked")
w.Info = FREE
assert(coroutine.resume(w.Retry))
check(w.Prompt("Product", "TurboCrate") and w.Player:GetAttribute("PaidRandomOff") == nil, "retry unlocks")
w = world(nil, true)
w.Start()
check(w.Policy.CanBuyRandom(w.Player), "Studio without policy = allowed")

-- every product that sells crates, luck, cash or the pass is marked
local RANDOM = { Crate = true, CashScaled = true, ServerBoost = true, LuckPotion = true, ServerLuck = true, ServerBar = true, BattlePass = true, BattlePassLevels = true }
for key, def in w.Config.Products do
	check((def.PaidRandom == true) == (RANDOM[def.Kind] == true), "PaidRandom mark on " .. key)
end

print(if failed == 0 then "paid_policy_test OK" else failed .. " FAILED")
process.exit(if failed == 0 then 0 else 1)
