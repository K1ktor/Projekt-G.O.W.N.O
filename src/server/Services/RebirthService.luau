-- RebirthService: the show around a rebirth. The player presses REBIRTH, rises and charges for
-- Config.Rebirth.ChargeSeconds, then explodes for the whole server to see.
--
-- Money is taken and data reset (DataService.ApplyRebirth) only at the explosion, so leaving, dying or
-- spending the cash while charging costs nothing. During the show the character stands anchored on the
-- server; every client lifts it and draws the effects itself (UI/RebirthFx, remote RebirthFx).
--
-- Character attributes while it lasts: Ascending = true, and InDomainClash = true, which is the flag
-- CombatService reads as "untouchable".
--
-- Public API (both "." and ":" calls work):
--   RebirthService.Begin(player, free?) -> boolean   -- free = no price (dev console)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local RebirthService = {}

local R = Config.Rebirth
local RED = Color3.fromRGB(255, 90, 90)
local SHIELD = "RebirthShield"

local busy: { [Player]: boolean } = {}

local function call(svcName: string, fnName: string, ...: any): any
	local svc = Registry[svcName]
	local fn = svc and svc[fnName]
	if type(fn) ~= "function" then
		return nil
	end
	local ok, res = pcall(fn, ...)
	if not ok then
		warn(string.format("[RebirthService] %s.%s: %s", svcName, fnName, tostring(res)))
		return nil
	end
	return res
end

local function parts(player: Player): (Model?, Humanoid?, BasePart?)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not char or not hum or hum.Health <= 0 or not root or not root:IsA("BasePart") then
		return nil, nil, nil
	end
	return char, hum, root
end

local function refusal(player: Player, free: boolean): string?
	local _, hum = parts(player)
	if not hum then
		return "You need to be alive!"
	end
	if hum.SeatPart then
		return "Get out of your vehicle first!"
	end
	return call("HomeService", "BusyReason", player) or call("DataService", "RebirthRefusal", player, free)
end

local function freeze(char: Model, root: BasePart)
	char:SetAttribute("Ascending", true)
	char:SetAttribute("InDomainClash", true)
	root.AssemblyLinearVelocity = Vector3.zero
	root.Anchored = true
	local ff = Instance.new("ForceField")
	ff.Name = SHIELD
	ff.Visible = false
	ff.Parent = char
end

local function release(char: Model, root: BasePart)
	char:SetAttribute("Ascending", nil)
	char:SetAttribute("InDomainClash", nil)
	root.Anchored = false
	local ff = char:FindFirstChild(SHIELD)
	if ff then
		ff:Destroy()
	end
end

local function show(player: Player, free: boolean, char: Model, root: BasePart)
	local fx = Remotes.Event("RebirthFx")
	local data = call("DataService", "Get", player)
	local count = (data and tonumber(data.Rebirths) or 0) + 1
	local _, color = Config.TitleFor(call("LevelService", "GetLevel", player) or 1)
	local info = {
		Pos = root.Position,
		BoomAt = workspace:GetServerTimeNow() + R.ChargeSeconds,
		Count = count,
		Color = color,
	}
	fx:FireAllClients(player.UserId, "Charge", info)
	task.wait(R.ChargeSeconds)

	local alive = parts(player)
	-- the price is checked again: the cash could be spent while charging
	local why = if player.Parent ~= Players or alive ~= char
		then "Rebirth cancelled."
		else call("DataService", "RebirthRefusal", player, free)
	if why then
		fx:FireAllClients(player.UserId, "Cancel")
		if player.Parent == Players then
			Remotes.Event("Notify"):FireClient(player, why, RED)
		end
		return
	end
	fx:FireAllClients(player.UserId, "Boom", info)
	call("DataService", "ApplyRebirth", player)
	task.wait(R.FallSeconds)
end

function RebirthService.Begin(...: any): boolean
	local args = { ... }
	if args[1] == RebirthService then
		table.remove(args, 1)
	end
	local player: Player, free = args[1], args[2] == true
	if busy[player] then
		return false
	end
	local why = refusal(player, free)
	if why then
		Remotes.Event("Notify"):FireClient(player, why, RED)
		return false
	end
	local char, _, root = parts(player)
	if not char or not root then
		return false
	end
	busy[player] = true
	call("MountService", "Dismount", player, true)
	freeze(char, root)
	task.spawn(function()
		local ok, err = pcall(show, player, free, char, root)
		if not ok then
			warn("[RebirthService] show: " .. tostring(err))
		end
		release(char, root)
		busy[player] = nil
	end)
	return true
end

function RebirthService:Init()
	Remotes.Event("Rebirth").OnServerEvent:Connect(function(player: Player)
		RebirthService.Begin(player)
	end)
end

return RebirthService
