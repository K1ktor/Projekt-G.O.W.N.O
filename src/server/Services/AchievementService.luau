-- AchievementService: osiągnięcia w grze + odznaki Roblox (Config.Achievements).
--   * Co CheckEvery s sprawdza graczy online: wartość Stat (ścieżka w danych, Count = liczba kluczy) >= Min.
--   * Odblokowane zapisuje w data.Achievements = { [id] = os.time() } (z danymi gracza, widoczne w snapshocie).
--   * Przy odblokowaniu: Notify "🏆 Achievement unlocked" + odznaka Roblox, jeśli BadgeId > 0.
--   * Raz na sesję dogrywa odznaki Roblox dla osiągnięć odblokowanych wcześniej
--     (np. gdy BadgeId dopisano do Config później). Wszystkie wywołania BadgeService w pcall.
--
-- API:
--   AchievementService.Has(player, id) -> boolean
--   AchievementService.Unlocked: Signal(player, id)
local BadgeService = game:GetService("BadgeService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Signal = require(ReplicatedStorage.Shared.Signal)

local A = Config.Achievements
local GOLD = Color3.fromRGB(255, 214, 40)

local AchievementService = {}
AchievementService.Unlocked = Signal.new()

local syncedBadges: { [Player]: boolean } = {}

local function getData(player: Player): any
	local ds = Registry.DataService
	return ds and ds.Get(player)
end

local function readStat(data: any, path: string, count: boolean?): number
	local v = data
	for key in string.gmatch(path, "[^%.]+") do
		if type(v) ~= "table" then
			return 0
		end
		v = v[key]
	end
	if count then
		if type(v) ~= "table" then
			return 0
		end
		local n = 0
		for _ in v do
			n += 1
		end
		return n
	end
	if type(v) ~= "number" or v ~= v then
		return 0
	end
	return v
end

local function awardBadge(player: Player, badgeId: number)
	if type(badgeId) ~= "number" or badgeId <= 0 or player.UserId <= 0 then
		return
	end
	task.spawn(function()
		local okHas, has = pcall(BadgeService.UserHasBadgeAsync, BadgeService, player.UserId, badgeId)
		if okHas and has then
			return
		end
		local ok, err = pcall(BadgeService.AwardBadge, BadgeService, player.UserId, badgeId)
		if not ok then
			warn(string.format("[AchievementService] badge %d for %s failed: %s", badgeId, player.Name, tostring(err)))
		end
	end)
end

local function check(player: Player)
	local data = getData(player)
	if not data then
		return
	end
	if type(data.Achievements) ~= "table" then
		data.Achievements = {}
	end
	local got = data.Achievements

	if not syncedBadges[player] then
		syncedBadges[player] = true
		for _, def in A.List do
			if got[def.Id] and (def.BadgeId or 0) > 0 then
				awardBadge(player, def.BadgeId)
			end
		end
	end

	local fresh = {}
	for _, def in A.List do
		if not got[def.Id] and readStat(data, def.Stat, def.Count) >= def.Min then
			got[def.Id] = os.time()
			table.insert(fresh, def)
			awardBadge(player, def.BadgeId or 0)
			AchievementService.Unlocked:Fire(player, def.Id)
		end
	end
	-- old saves can unlock many at once: one summary toast instead of a flood
	local notify = Remotes.Event("Notify")
	if #fresh > 3 then
		notify:FireClient(player, string.format("🏆 %d achievements unlocked!", #fresh), GOLD, 6)
	else
		for _, def in fresh do
			notify:FireClient(player, string.format("🏆 Achievement unlocked: %s! (%s)", def.Name, def.Desc), GOLD, 6)
		end
	end
	if #fresh > 0 then
		local ds = Registry.DataService
		if ds and ds.QueuePush then
			pcall(ds.QueuePush, player)
		end
	end
end

function AchievementService.Has(...: any): boolean
	local args = { ... }
	if args[1] == AchievementService then
		table.remove(args, 1)
	end
	local data = getData(args[1])
	return data ~= nil and type(data.Achievements) == "table" and data.Achievements[args[2]] ~= nil
end

function AchievementService:Init()
	Players.PlayerRemoving:Connect(function(player: Player)
		syncedBadges[player] = nil
	end)
end

function AchievementService:Start()
	while true do
		task.wait(A.CheckEvery)
		for _, p in Players:GetPlayers() do
			local ok, err = pcall(check, p)
			if not ok then
				warn("[AchievementService] " .. tostring(err))
			end
		end
	end
end

return AchievementService
