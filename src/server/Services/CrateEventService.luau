-- CrateEventService: server-wide moments made by crates (Wiktor 2026-12-22).
--   1. Server luck bar: every crate anyone opens fills one shared bar; full = MEGA LUCK for everyone
--      (LuckService.StartMegaLuck). The product "ServerBar" fills it at once and everyone sees who paid.
--   2. Server stop: a Secret from a crate = black sky, no music and the winner's nick across the screen.
-- Tuning: Config.ServerBar, Config.SecretMoment. Client side: UI/ServerMoments.
--
-- Public API (works with "." and ":" calls):
--   CrateEventService.CrateOpened(player)                                  -- CrateService, once per opened crate
--   CrateEventService.FillBar(player)                                      -- product "ServerBar"
--   CrateEventService.SecretPulled(player, infId, mutation, crateId) -> boolean  -- false = not shown, use Announce
--   CrateEventService.DevSetBar(fraction)
-- Workspace attributes: ServerBar (0..1), MegaLuckBy (buyer name, "" = the bar filled up by itself).
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local CrateEventService = {}

local BAR = Config.ServerBar
local MOMENT = Config.SecretMoment

local progress = 0
local credits: { [Player]: { Amount: number, At: number } } = {}
local queue: { any } = {}
local playing = false

----------------------------------------------------------------------
-- Moments: one at a time, so two Secrets in a row both get their show
----------------------------------------------------------------------
local function playMoment(moment: any)
	table.insert(queue, moment)
	if playing then
		return
	end
	playing = true
	task.spawn(function()
		while #queue > 0 do
			local m = table.remove(queue, 1)
			Remotes.Event("ServerMoment"):FireAllClients(m)
			task.wait(m.Seconds + MOMENT.Gap)
		end
		playing = false
	end)
end

function CrateEventService.SecretPulled(player: Player, infId: string, mutation: string?, crateId: string): boolean
	if not Config.Influencers[infId] or #queue >= MOMENT.MaxQueue then
		return false
	end
	playMoment({
		Kind = "Secret",
		Seconds = MOMENT.Seconds,
		UserId = player.UserId,
		Name = player.Name,
		Id = infId,
		Mutation = mutation or "Normal",
		CrateId = crateId,
	})
	return true
end

----------------------------------------------------------------------
-- Server luck bar
----------------------------------------------------------------------
local function setProgress(v: number)
	progress = math.clamp(v, 0, 1)
	Workspace:SetAttribute("ServerBar", progress)
end

-- buyer = who paid; nil = the server filled the bar together
local function startMegaLuck(buyer: Player?)
	local luck = Registry.LuckService
	assert(luck and luck.StartMegaLuck, "LuckService missing")
	luck.StartMegaLuck(BAR.Seconds)
	setProgress(0)
	Workspace:SetAttribute("MegaLuckBy", if buyer then buyer.Name else "")
	playMoment({
		Kind = "MegaLuck",
		Seconds = MOMENT.MegaSeconds,
		UserId = if buyer then buyer.UserId else nil,
		Name = if buyer then buyer.Name else nil,
		Mult = BAR.LuckMult,
		LuckSeconds = BAR.Seconds,
	})
end

local function megaRunning(): boolean
	local luck = Registry.LuckService
	return luck ~= nil and luck.GetMegaUntil() > 0
end

-- token bucket: Burst crates at once (Unboxing Machine), then one per RefillSeconds
local function takeCredit(player: Player): boolean
	local now = os.clock()
	local c = credits[player]
	if not c then
		c = { Amount = BAR.Burst, At = now }
		credits[player] = c
	end
	c.Amount = math.min(BAR.Burst, c.Amount + (now - c.At) / BAR.RefillSeconds)
	c.At = now
	if c.Amount < 1 then
		return false
	end
	c.Amount -= 1
	return true
end

function CrateEventService.CrateOpened(player: Player)
	if megaRunning() or not takeCredit(player) then
		return
	end
	setProgress(progress + 1 / (BAR.CratesPerPlayer * math.max(1, #Players:GetPlayers())))
	if progress >= 1 - 1e-6 then
		startMegaLuck(nil)
	end
end

function CrateEventService.FillBar(player: Player)
	startMegaLuck(player)
end

function CrateEventService.DevSetBar(fraction: number)
	setProgress(tonumber(fraction) or 0)
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------
function CrateEventService:Init()
	setProgress(0)
	Workspace:SetAttribute("MegaLuckBy", "")
	Players.PlayerRemoving:Connect(function(player)
		credits[player] = nil
	end)
end

function CrateEventService:Start() end

for _, name in { "CrateOpened", "FillBar", "SecretPulled", "DevSetBar" } do
	local impl = CrateEventService[name]
	CrateEventService[name] = function(first, ...)
		if first == CrateEventService then
			return impl(...)
		end
		return impl(first, ...)
	end
end

return CrateEventService
