-- PaidPolicyService: Roblox rules for paid random items and paid item trading, per player.
-- https://create.roblox.com/docs/production/monetization/paid-random-items
--
-- Some players (country, age) may not touch paid random items, "either through Robux directly or game currency
-- bought with Robux". For them:
--   * everything marked PaidRandom in Config.Products / Config.GamePasses is not for sale and hidden in the UI,
--   * cash crates, the yacht to Billionaire Bay and the Viral Run stay open while all their cash is earned
--     (the unpaid path). Once an account has Robux-bought cash or luck (bought before the block, or a pass bought
--     on the game page), those are closed too: CanSpendOnRandom.
-- Players without IsPaidItemTradingAllowed can't trade at all: influencers don't remember if they were paid for.
--
-- The answer comes from the web, so until it is known the player counts as blocked. In Studio a failed lookup
-- counts as allowed, so everything can be tested.
--
-- Player attributes for the UI (true = blocked, nil = fine): PaidRandomOff, PaidTradeOff.
-- API (`.Fn(player)`): CanBuyRandom(player) -> (boolean, why: string?)   buy a PaidRandom product / pass
--   CanSpendOnRandom(player) -> (boolean, why: string?)                 spend cash on something random
--   CanTrade(player) -> (boolean, why: string?)
--   MarkPaid(player)                                                    this account now owns paid cash / luck
local Players = game:GetService("Players")
local PolicyService = game:GetService("PolicyService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)

local PaidPolicyService = {}

local RETRY_FIRST = 2 -- s, doubles after every failed lookup...
local RETRY_MAX = 60 -- ...up to this

local LOADING = "Still checking your account, try again in a moment."
local NO_RANDOM = "Sorry, random items for Robux are not available for your account."
local NO_SPEND = "Sorry, random rewards are not available for your account."
local NO_TRADE = "Sorry, trading is not available for your account."

type Policy = { Random: boolean, Trade: boolean } -- true = allowed
local policies: { [Player]: Policy } = {}

local function publish(player: Player)
	local p = policies[player]
	player:SetAttribute("PaidRandomOff", if p and p.Random then nil else true)
	player:SetAttribute("PaidTradeOff", if p and p.Trade then nil else true)
end

local function load(player: Player)
	publish(player) -- blocked until we know better
	local wait = RETRY_FIRST
	while player.Parent == Players do
		local ok, info = pcall(PolicyService.GetPolicyInfoForPlayerAsync, PolicyService, player)
		if ok and type(info) == "table" then
			policies[player] = {
				Random = info.ArePaidRandomItemsRestricted == false,
				Trade = info.IsPaidItemTradingAllowed == true,
			}
			break
		elseif RunService:IsStudio() then
			policies[player] = { Random = true, Trade = true }
			break
		end
		warn(string.format("[PaidPolicyService] lookup for %s failed: %s", player.Name, tostring(info)))
		task.wait(wait)
		wait = math.min(wait * 2, RETRY_MAX)
	end
	if player.Parent == Players then
		publish(player)
	else
		policies[player] = nil
	end
end

local function getData(player: Player): any
	local ds = Registry.DataService
	return ds and ds.Get(player)
end

local function hasPaid(player: Player): boolean
	local data = getData(player)
	if not data or data.PaidRandom == true then
		return true
	end
	local mon = Registry.MonetizationService
	for key, pass in Config.GamePasses do
		if pass.PaidRandom and mon and mon.HasPass(player, key) then
			return true
		end
	end
	return false
end

function PaidPolicyService.CanBuyRandom(player: Player): (boolean, string?)
	local p = policies[player]
	if not p then
		return false, LOADING
	end
	return p.Random, if p.Random then nil else NO_RANDOM
end

function PaidPolicyService.CanSpendOnRandom(player: Player): (boolean, string?)
	local p = policies[player]
	if (p and p.Random) or not hasPaid(player) then
		return true, nil
	end
	return false, if p then NO_SPEND else LOADING
end

function PaidPolicyService.CanTrade(player: Player): (boolean, string?)
	local p = policies[player]
	if not p then
		return false, LOADING
	end
	return p.Trade, if p.Trade then nil else NO_TRADE
end

function PaidPolicyService.MarkPaid(player: Player)
	local data = getData(player)
	if data then
		data.PaidRandom = true
	end
end

function PaidPolicyService:Init()
	Players.PlayerAdded:Connect(load)
	for _, player in Players:GetPlayers() do
		task.spawn(load, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		policies[player] = nil
	end)
end

function PaidPolicyService:Start() end

return PaidPolicyService
