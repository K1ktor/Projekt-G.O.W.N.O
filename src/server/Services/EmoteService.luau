-- EmoteService: who is doing which emote (Shared/Emotes). Free, for fun, pays nothing: Aura Farming keeps paying for
-- standing still exactly as without a dance.
--   * Remote "Emote"(id | nil): start / stop. The dancer's own client sends nil as soon as they move or jump.
--   * Character attributes for every client: Emote (id) and EmoteAt (server time of the start; set after Emote).
--     They sit on the character, so a respawn clears them.
--   * The server stops an emote when a gesture is over, or when the body is needed for something else (`refusal`).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(script.Parent.Parent.Registry)
local Emotes = require(ReplicatedStorage.Shared.Emotes)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local EmoteService = {}

local POLL = 0.2
local GAP = 0.3 -- seconds between two starts

local active: { [Player]: { Char: Model, EndsAt: number? } } = {}
local lastStart: { [Player]: number } = {}

local BUSY_CHARACTER = { "Knocked", "Pinned", "Ascending", "InDomainClash" }
local HANDS_FULL = { "CarryingInfluencer", "CarryingSwellCrate", "CarryingDinoEgg", "CarryingBomb" }

-- why this player can't dance right now (nil = free)
local function refusal(player: Player, char: Model): string?
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return "You need to be alive!"
	end
	if hum.SeatPart or hum.Sit then
		return "Get out of your seat first!"
	end
	if char:GetAttribute("Mount") then
		return "Hop off first!"
	end
	for _, name in BUSY_CHARACTER do
		if char:GetAttribute(name) then
			return "Not right now!"
		end
	end
	for _, name in HANDS_FULL do
		if player:GetAttribute(name) then
			return "Your hands are full!"
		end
	end
	local crates = Registry.CrateService
	if crates and crates.IsCarryingOnFoot and crates.IsCarryingOnFoot(player) then
		return "Your hands are full!"
	end
	return nil
end

local function stop(player: Player)
	local a = active[player]
	if not a then
		return
	end
	active[player] = nil
	a.Char:SetAttribute("Emote", nil)
	a.Char:SetAttribute("EmoteAt", nil)
end

local function start(player: Player, id: string)
	local def = Emotes.ById[id]
	local char = player.Character
	local now = os.clock()
	if not def or not char or now - (lastStart[player] or -math.huge) < GAP then
		return
	end
	lastStart[player] = now
	local why = refusal(player, char)
	if why then
		Remotes.Event("Notify"):FireClient(player, "🕺 " .. why, Color3.fromRGB(255, 170, 60), 3)
		return
	end
	local hum = char:FindFirstChildOfClass("Humanoid") :: Humanoid
	local disguises = Registry.DisguiseService
	if disguises then
		disguises.Drop(player) -- a prop has nothing to dance with
	end
	hum:UnequipTools() -- weapons have poses of their own
	active[player] = { Char = char, EndsAt = if def.Seconds then now + def.Seconds else nil }
	char:SetAttribute("Emote", id)
	char:SetAttribute("EmoteAt", workspace:GetServerTimeNow())
end

local function step()
	local now = os.clock()
	for player, a in table.clone(active) do
		if
			player.Character ~= a.Char
			or (a.EndsAt and now >= a.EndsAt)
			or a.Char:FindFirstChildOfClass("Tool")
			or refusal(player, a.Char)
		then
			stop(player)
		end
	end
end

-- somebody else needs the body now (DisguiseService)
function EmoteService.Stop(a: any, b: any)
	stop(if a == EmoteService then b else a)
end

function EmoteService:Init()
	Remotes.Event("Emote").OnServerEvent:Connect(function(player: Player, id: any)
		if id == nil then
			stop(player)
		elseif type(id) == "string" then
			start(player, id)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		active[player] = nil
		lastStart[player] = nil
	end)
end

function EmoteService:Start()
	while true do
		task.wait(POLL)
		local ok, err = pcall(step)
		if not ok then
			warn("[EmoteService] step failed: " .. tostring(err))
		end
	end
end

return EmoteService
