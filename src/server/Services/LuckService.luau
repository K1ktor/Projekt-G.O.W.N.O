-- LuckService: the player's crate luck multiplier (Wiktor 2026-12-20). Everyone starts at x1.
--
-- Sources (multiplied, total capped at Config.Luck.Max):
--   base     1 + BasePlan "Lucky Clover" bonus (buy circles in the base, up to +0.75)
--   pass     gamepass "Luck" (x2, forever)
--   potion   developer product "LuckPotion" (x2 for 15 min, time stacks, saved in data.LuckPotionUntil)
--   event    server-wide Lucky Hour (x2): free event in the EventService rotation or product "ServerLuck"
--   mega     server-wide MEGA LUCK (Config.ServerBar.LuckMult): the shared server bar got full (CrateEventService)
-- Luck multiplies rarity weights from Config.Luck.FromOrder (Epic) up: Config.LuckWeightMult. CrateService
-- rolls with GetLuck(player); the client shows the same numbers from the player attributes below.
--
-- Public API (works with "." and ":" calls):
--   LuckService.GetLuck(player) -> number
--   LuckService.GetBreakdown(player) -> { Total, Base, Pass, Potion, Event, Mega, PotionUntil, EventUntil }
--   LuckService.AddPotion(player, seconds)
--   LuckService.StartLuckEvent(seconds, byName?)   -- extends a running one
--   LuckService.StartMegaLuck(seconds) -> until    -- extends a running one; no announcement of its own
--   LuckService.GetMegaUntil() -> number            -- os.time() when it ends, 0 = not running
--   LuckService.Refresh(player)
-- Player attributes: Luck (number), LuckBase (number), LuckPass (bool), LuckPotionUntil (os.time()).
-- Workspace attributes: LuckEventUntil (os.time(), 0 = none), LuckEventMult, MegaLuckUntil, MegaLuckMult.
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local BasePlan = require(ReplicatedStorage.Shared.BasePlan)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local LuckService = {}

local GREEN = Color3.fromRGB(80, 255, 140)
local CYAN = Color3.fromRGB(80, 220, 255)

local eventUntil = 0
local eventToken = 0
local megaUntil = 0

local function cfg(): any
	return Config.Luck or {}
end

local function tryCall(svcName: string, fnName: string, ...: any): (boolean, any)
	local svc = Registry[svcName]
	if type(svc) ~= "table" or type(svc[fnName]) ~= "function" then
		return false, nil
	end
	return pcall(svc[fnName], ...)
end

local function getData(player: Player): any?
	local ok, data = tryCall("DataService", "Get", player)
	return if ok and type(data) == "table" then data else nil
end

local function megaMult(): number
	return (Config.ServerBar and Config.ServerBar.LuckMult) or 5
end

local function announce(text: string, color: Color3?)
	pcall(function()
		Remotes.Event("Announce"):FireAllClients(text, color)
	end)
end

local function finite(v: any): number?
	local n = tonumber(v)
	if n and n == n and n ~= math.huge and n ~= -math.huge then
		return n
	end
	return nil
end

----------------------------------------------------------------------
-- Luck
----------------------------------------------------------------------
function LuckService.GetBreakdown(player: Player): any
	local c = cfg()
	local now = os.time()
	local data = if typeof(player) == "Instance" and player:IsA("Player") then getData(player) else nil
	local base = 1 + (if data then BasePlan.LuckBonus(data) else 0)
	local okPass, hasPass = tryCall("MonetizationService", "HasPass", player, "Luck")
	local pass = if okPass and hasPass == true then (c.PassMult or 2) else 1
	local potionUntil = if data then (finite(data.LuckPotionUntil) or 0) else 0
	local potion = if potionUntil > now then (c.PotionMult or 2) else 1
	local event = if eventUntil > now then (c.EventMult or 2) else 1
	local mega = if megaUntil > now then megaMult() else 1
	local total = math.clamp(base * pass * potion * event * mega, 1, c.Max or 10)
	return {
		Total = math.floor(total * 100 + 0.5) / 100,
		Base = base,
		Pass = pass,
		Potion = potion,
		Event = event,
		Mega = mega,
		PotionUntil = if potionUntil > now then potionUntil else 0,
		EventUntil = if eventUntil > now then eventUntil else 0,
	}
end

function LuckService.GetLuck(player: Player?): number
	if not player then
		return 1
	end
	local ok, b = pcall(LuckService.GetBreakdown, player)
	return if ok and b then b.Total else 1
end

local function setAttr(inst: Instance, name: string, value: any)
	if inst:GetAttribute(name) ~= value then
		inst:SetAttribute(name, value)
	end
end

function LuckService.Refresh(player: Player)
	if typeof(player) ~= "Instance" or player.Parent ~= Players then
		return
	end
	local ok, b = pcall(LuckService.GetBreakdown, player)
	if not ok or not b then
		return
	end
	setAttr(player, "Luck", b.Total)
	setAttr(player, "LuckBase", math.floor(b.Base * 100 + 0.5) / 100)
	setAttr(player, "LuckPass", b.Pass > 1)
	setAttr(player, "LuckPotionUntil", b.PotionUntil)
end

local function refreshAll()
	setAttr(Workspace, "LuckEventUntil", if eventUntil > os.time() then eventUntil else 0)
	setAttr(Workspace, "LuckEventMult", cfg().EventMult or 2)
	setAttr(Workspace, "MegaLuckUntil", LuckService.GetMegaUntil())
	setAttr(Workspace, "MegaLuckMult", megaMult())
	for _, p in Players:GetPlayers() do
		LuckService.Refresh(p)
	end
end

----------------------------------------------------------------------
-- Potion (personal, saved) and Lucky Hour (server)
----------------------------------------------------------------------
function LuckService.AddPotion(player: Player, seconds: number)
	local data = getData(player)
	assert(data, "player data not loaded")
	local now = os.time()
	seconds = math.clamp(math.floor(tonumber(seconds) or 0), 1, 24 * 3600)
	data.LuckPotionUntil = math.max(now, finite(data.LuckPotionUntil) or 0) + seconds
	LuckService.Refresh(player)
	return data.LuckPotionUntil
end

function LuckService.StartLuckEvent(seconds: number, byName: string?)
	local c = cfg()
	seconds = math.clamp(math.floor(tonumber(seconds) or c.EventSeconds or 180), 1, 24 * 3600)
	local now = os.time()
	eventUntil = math.max(eventUntil, now) + seconds
	eventToken += 1
	local token = eventToken
	local mins = math.max(1, math.floor(seconds / 60 + 0.5))
	local mult = c.EventMult or 2
	if type(byName) == "string" and byName ~= "" then
		announce(string.format("🍀 %s started a LUCKY HOUR! x%d luck for EVERYONE for %d min!", byName, mult, mins), GREEN)
	else
		announce(string.format("🍀 LUCKY HOUR! x%d luck for everyone for %d minutes - open your crates NOW!", mult, mins), GREEN)
	end
	refreshAll()
	task.delay(eventUntil - now + 0.5, function()
		if token ~= eventToken then
			return
		end
		refreshAll()
		announce("Lucky Hour ended. Luck is back to normal.", CYAN)
	end)
end

-- MEGA LUCK from the shared server bar. CrateEventService shows the banner, the 1 s sweep below expires it.
function LuckService.StartMegaLuck(seconds: number): number
	seconds = math.clamp(math.floor(tonumber(seconds) or 300), 1, 24 * 3600)
	megaUntil = math.max(megaUntil, os.time()) + seconds
	refreshAll()
	return megaUntil
end

function LuckService.GetMegaUntil(): number
	return if megaUntil > os.time() then megaUntil else 0
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------
function LuckService:Init()
	setAttr(Workspace, "LuckEventUntil", 0)
	setAttr(Workspace, "LuckEventMult", cfg().EventMult or 2)
end

function LuckService:Start()
	Players.PlayerAdded:Connect(function(p)
		task.delay(1, LuckService.Refresh, p)
	end)
	-- cheap 1 s sweep: picks up base upgrades, passes, potion / event expiry
	while true do
		refreshAll()
		task.wait(1)
	end
end

----------------------------------------------------------------------
-- Allow both `.Fn(...)` and `:Fn(...)`.
----------------------------------------------------------------------
for _, name in { "GetLuck", "GetBreakdown", "Refresh", "AddPotion", "StartLuckEvent", "StartMegaLuck", "GetMegaUntil" } do
	local impl = LuckService[name]
	LuckService[name] = function(first, ...)
		if first == LuckService then
			return impl(...)
		end
		return impl(first, ...)
	end
end

return LuckService
