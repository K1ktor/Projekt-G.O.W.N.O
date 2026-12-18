-- CodeService: kody do wpisania (Config.Codes), np. z opisu gry / Discorda / filmów.
--   * RemoteFunction RedeemCode(code) -> (ok, message). Kod: trim + WIELKIE litery, max 32 znaki.
--   * Każdy kod raz na konto: data.RedeemedCodes = { [CODE] = os.time() } (zapisywane z danymi gracza).
--   * Limit prób: min. 1 s między próbami i max 8 prób na minutę (przeciw zgadywaniu kodów).
--   * Nagrody: Cash -> DataService.AddCash, Crate -> CrateService.OpenCrate(player, id, true).
--
-- API:
--   CodeService.Redeem(player, code) -> (ok: boolean, message: string)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local CodeService = {}

local MIN_GAP = 1
local MAX_PER_MINUTE = 8
local MAX_LEN = 32

local attempts: { [Player]: { number } } = {}
local busy: { [Player]: boolean } = {}

local function call(service: string, fn: string, ...: any): any
	local svc = Registry[service]
	if not svc or type(svc[fn]) ~= "function" then
		warn(string.format("[CodeService] %s.%s missing", service, fn))
		return nil
	end
	local ok, res = pcall(svc[fn], ...)
	if not ok then
		warn(string.format("[CodeService] %s.%s failed: %s", service, fn, tostring(res)))
		return nil
	end
	return res
end

local function normalize(code: any): string?
	if type(code) ~= "string" or #code > 64 then
		return nil
	end
	local c = string.upper((code:gsub("^%s+", ""):gsub("%s+$", "")))
	if c == "" or #c > MAX_LEN or not c:match("^[%w_%-]+$") then
		return nil
	end
	return c
end

-- true = wolno próbować teraz
local function rateOk(player: Player): (boolean, string?)
	local now = os.clock()
	local list = attempts[player] or {}
	attempts[player] = list
	local fresh = {}
	for _, t in list do
		if now - t < 60 then
			table.insert(fresh, t)
		end
	end
	attempts[player] = fresh
	local last = fresh[#fresh]
	if last and now - last < MIN_GAP then
		return false, "Slow down!"
	end
	if #fresh >= MAX_PER_MINUTE then
		return false, "Too many tries. Wait a minute!"
	end
	table.insert(fresh, now)
	return true
end

local function rewardText(r: any): string
	if r.Kind == "Crate" then
		local crate = Config.Crates[r.CrateId]
		return if crate then crate.Name else "Crate"
	end
	return "$" .. Config.FormatNumber(r.Amount or 0)
end

local function validReward(r: any): boolean
	if type(r) ~= "table" then
		return false
	end
	if r.Kind == "Cash" then
		return type(r.Amount) == "number" and r.Amount > 0
	elseif r.Kind == "Crate" then
		return Config.Crates[r.CrateId] ~= nil
	end
	return false
end

local function redeem(player: Player, raw: any): (boolean, string)
	local code = normalize(raw)
	if not code then
		return false, "Enter a valid code."
	end
	local okRate, why = rateOk(player)
	if not okRate then
		return false, why :: string
	end
	if busy[player] then
		return false, "Slow down!"
	end
	local data = call("DataService", "Get", player)
	if not data then
		return false, "Your data is still loading, try again."
	end
	local def = (Config.Codes or {})[code]
	if not def then
		return false, "Invalid code."
	end
	if def.Active == false or (type(def.Expires) == "number" and os.time() > def.Expires) then
		return false, "This code has expired."
	end
	if type(data.RedeemedCodes) ~= "table" then
		data.RedeemedCodes = {}
	end
	if data.RedeemedCodes[code] then
		return false, "You already used this code."
	end

	busy[player] = true
	data.RedeemedCodes[code] = os.time()
	local parts = {}
	for _, r in def.Rewards or {} do
		if validReward(r) then
			if r.Kind == "Cash" then
				call("DataService", "AddCash", player, math.floor(r.Amount))
			else
				call("CrateService", "OpenCrate", player, r.CrateId, true)
			end
			table.insert(parts, rewardText(r))
		else
			warn("[CodeService] bad reward in code " .. code)
		end
	end
	busy[player] = nil
	call("DataService", "QueuePush", player)

	local msg = "Code redeemed! +" .. (if #parts > 0 then table.concat(parts, ", ") else "nothing")
	Remotes.Event("Notify"):FireClient(player, "🎁 " .. msg, Color3.fromRGB(90, 255, 140), 5)
	return true, msg
end

function CodeService.Redeem(...: any): (boolean, string)
	local args = { ... }
	if args[1] == CodeService then
		table.remove(args, 1)
	end
	return redeem(args[1], args[2])
end

function CodeService:Init()
	Remotes.Function("RedeemCode").OnServerInvoke = function(player: Player, code: any)
		local ok, a, b = pcall(redeem, player, code)
		if not ok then
			warn("[CodeService] " .. tostring(a))
			busy[player] = nil
			return false, "Something went wrong, try again."
		end
		return a, b
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		attempts[player] = nil
		busy[player] = nil
	end)
end

return CodeService
