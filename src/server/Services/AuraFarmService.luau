-- AuraFarmService: "aura farming". Stand still for a few seconds and you start farming Fame
-- (level progress, LevelService.AddXP) while particles swirl around you (AuraFarm.client).
--   * Server-authoritative: the server samples the character's root position itself; the client
--     only draws. Farming needs: alive, not seated (car / scooter / seat), not knocked down,
--     not in an arena battle, and the root moving less than Config.AuraFarm.Tolerance per sample.
--   * Fame per tick = (Base + PerLevel * level) * mult. mult ramps 1 -> RampMax over RampSeconds
--     of standing; after TiredAfter seconds of non-stop farming it drops to TiredMult until the
--     player moves again (stops whole-night AFK farms from breaking progression).
--   * Player attributes for every client's visuals: AuraFarming (boolean), AuraFarmMult (number).
--   * Each payout fires Remotes "AuraFarmTick"(fame, mult, tired) to the farming player for "+N FAME" pops.
--
-- Public API (both "." and ":" calls work):
--   AuraFarmService.IsFarming(player) -> boolean
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local AuraFarmService = {}

local A = Config.AuraFarm
local SAMPLE = 0.25

type State = {
	LastPos: Vector3?,
	StillSince: number?,
	FarmSince: number?,
	NextPay: number,
	Rest: number?, -- fraction of Fame not paid yet
}

local states: { [Player]: State } = {}

local function call(svcName: string, fnName: string, ...: any): (boolean, any)
	local s = Registry[svcName]
	if type(s) ~= "table" or type(s[fnName]) ~= "function" then
		return false, nil
	end
	local ok, res = pcall(s[fnName], ...)
	if not ok then
		warn(string.format("[AuraFarmService] %s.%s failed: %s", svcName, fnName, tostring(res)))
	end
	return ok, res
end

local function canFarm(player: Player): (boolean, BasePart?)
	local char = player.Character
	if not char or char:GetAttribute("Knocked") or char:GetAttribute("Ascending") then
		return false, nil
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local root = char:FindFirstChild("HumanoidRootPart")
	if not hum or not root or not root:IsA("BasePart") or hum.Health <= 0 or hum.SeatPart ~= nil or hum.Sit then
		return false, nil
	end
	local ok, inBattle = call("ArenaService", "IsInBattle", player)
	if ok and inBattle == true then
		return false, nil
	end
	return true, root
end

local function setFarming(player: Player, on: boolean, mult: number?)
	if player:GetAttribute("AuraFarming") ~= on then
		player:SetAttribute("AuraFarming", on)
	end
	local m = if on then math.floor((mult or 1) * 10 + 0.5) / 10 else 0
	if player:GetAttribute("AuraFarmMult") ~= m then
		player:SetAttribute("AuraFarmMult", m)
	end
end

local function multFor(now: number, s: State): (number, boolean)
	local farmFor = now - (s.FarmSince or now)
	if farmFor >= A.TiredAfter then
		return A.TiredMult, true
	end
	return 1 + (A.RampMax - 1) * math.clamp(farmFor / A.RampSeconds, 0, 1), false
end

local function step(player: Player, now: number)
	local s = states[player]
	if not s then
		s = { NextPay = 0 }
		states[player] = s
	end
	local ok, root = canFarm(player)
	if not ok or not root then
		s.LastPos, s.StillSince, s.FarmSince = nil, nil, nil
		setFarming(player, false)
		return
	end
	local pos = root.Position
	if not s.LastPos or (pos - s.LastPos).Magnitude > A.Tolerance then
		s.LastPos, s.StillSince, s.FarmSince = pos, now, nil
		setFarming(player, false)
		return
	end
	if now - (s.StillSince or now) < A.StillSeconds then
		return
	end
	if not s.FarmSince then
		s.FarmSince = now
		s.NextPay = now + A.Tick
	end
	local mult, tired = multFor(now, s)
	setFarming(player, true, mult)
	if now < s.NextPay then
		return
	end
	s.NextPay = now + A.Tick
	local okLv, level = call("LevelService", "GetLevel", player)
	level = if okLv and type(level) == "number" then level else 1
	if level >= Config.Levels.MaxLevel then
		return
	end
	local rebirth = Config.RebirthBonus(tonumber(player:GetAttribute("Rebirths"))).AuraFarm
	-- carry the fraction over: at level 1 rounding every payout would eat the rebirth bonus
	local exact = (A.Base + A.PerLevel * level) * mult * rebirth + (s.Rest or 0)
	local fame = math.max(1, math.floor(exact))
	s.Rest = math.max(0, exact - fame)
	call("LevelService", "AddXP", player, fame, "aurafarm")
	Remotes.Event("AuraFarmTick"):FireClient(player, fame, mult, tired)
end

function AuraFarmService.IsFarming(...: any): boolean
	local args = { ... }
	local player = if args[1] == AuraFarmService then args[2] else args[1]
	return typeof(player) == "Instance" and player:IsA("Player") and player:GetAttribute("AuraFarming") == true
end

function AuraFarmService:Init()
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)
	Players.PlayerAdded:Connect(function(player)
		player.CharacterAdded:Connect(function()
			states[player] = nil
			setFarming(player, false)
		end)
	end)
end

function AuraFarmService:Start()
	while true do
		task.wait(SAMPLE)
		local now = os.clock()
		for _, player in Players:GetPlayers() do
			local ok, err = pcall(step, player, now)
			if not ok then
				warn("[AuraFarmService] step failed: " .. tostring(err))
			end
		end
	end
end

return AuraFarmService
