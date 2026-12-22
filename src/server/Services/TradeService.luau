-- TradeService: wymiana influencerów między graczami (Config.Trade).
--   * Zaproszenie: TradeAction("Request", targetUserId) -> target dostaje TradeRequest(fromUserId, fromName, expiresIn).
--     TradeAction("Respond", fromUserId, accept) -> start wymiany (wzajemne zaproszenie też startuje od razu).
--   * Oferta: TradeAction("SetOffer", { uid, ... }) -> max MaxItems, tylko własne influencery z data.Influencers.
--     Każda zmiana oferty zdejmuje akceptację OBU stron i przerywa odliczanie.
--   * TradeAction("Accept", bool): gdy obie strony akceptują -> odliczanie ConfirmSeconds -> commit.
--   * TradeAction("Cancel") / wyjście z gry / walka na arenie / IdleTimeout -> anulowanie.
--
-- Zabezpieczenie przed duplikacją (commit):
--   1. synchroniczna walidacja: obaj w tej samej wymianie, każdy oferowany uid nadal w danych właściciela;
--   2. najpierw ZDEJMUJEMY wszystkie rekordy (InfluencerService.RemoveInfluencer); jeśli którykolwiek zniknął
--      (sprzedany/ukradziony w międzyczasie) -> wszystkie zdjęte wracają do właścicieli, wymiana anulowana;
--   3. dopiero potem AddRecord do nowych właścicieli (gdy się nie uda -> rekord wraca do starego właściciela);
--   4. SaveNow obu graczy od razu po wymianie.
--   Rekord istnieje zawsze w dokładnie jednym miejscu; commit jest jednorazowy (trade.Committing).
--
-- API:
--   TradeService.IsTrading(player) -> boolean
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local T = Config.Trade
local GREEN = Color3.fromRGB(90, 230, 120)
local ORANGE = Color3.fromRGB(255, 170, 40)
local RED = Color3.fromRGB(255, 80, 80)

local TradeService = {}

type Trade = {
	Id: number,
	A: Player,
	B: Player,
	Offers: { [Player]: { string } },
	Accept: { [Player]: boolean },
	CountdownToken: number,
	CountdownEnd: number?,
	LastActivity: number,
	Committing: boolean,
	Ended: boolean,
}

local trades: { [Player]: Trade } = {}
local requests: { [Player]: { [number]: number } } = {} -- target -> { [fromUserId] = expireAt (os.clock) }
local lastRequest: { [Player]: number } = {}
local nextId = 0

local NotifyEvent: RemoteEvent
local StateEvent: RemoteEvent
local RequestEvent: RemoteEvent

----------------------------------------------------------------------
-- Pomocnicze
----------------------------------------------------------------------
local function call(service: string, fn: string, ...: any): (boolean, any)
	local svc = Registry[service]
	if not svc or type(svc[fn]) ~= "function" then
		return false, nil
	end
	local ok, res = pcall(svc[fn], ...)
	if not ok then
		warn(string.format("[TradeService] %s.%s failed: %s", service, fn, tostring(res)))
	end
	return ok, res
end

local function notify(player: Player, text: string, color: Color3?)
	if player.Parent == Players then
		NotifyEvent:FireClient(player, text, color, 4)
	end
end

local function getData(player: Player): any
	local ok, data = call("DataService", "Get", player)
	return if ok then data else nil
end

local function inBattle(player: Player): boolean
	local ok, res = call("ArenaService", "IsInBattle", player)
	return ok and res == true
end

local function other(trade: Trade, player: Player): Player
	return if trade.A == player then trade.B else trade.A
end

local function recordsOf(player: Player, uids: { string }): { any }
	local data = getData(player)
	local out = {}
	for _, uid in uids do
		local rec = data and type(data.Influencers) == "table" and data.Influencers[uid]
		if type(rec) == "table" then
			table.insert(out, { Uid = uid, Id = rec.Id, Mutation = rec.Mutation or "Normal", Copies = Config.SanitizeCopies(rec.Copies) })
		end
	end
	return out
end

local function sendState(trade: Trade)
	for _, p in { trade.A, trade.B } do
		if p.Parent == Players then
			local o = other(trade, p)
			StateEvent:FireClient(p, {
				Id = trade.Id,
				Partner = { UserId = o.UserId, Name = o.DisplayName },
				Mine = recordsOf(p, trade.Offers[p]),
				Theirs = recordsOf(o, trade.Offers[o]),
				MyAccept = trade.Accept[p] == true,
				TheirAccept = trade.Accept[o] == true,
				Countdown = if trade.CountdownEnd then math.max(0, trade.CountdownEnd - os.clock()) else nil,
				MaxItems = T.MaxItems,
			})
		end
	end
end

local function endTrade(trade: Trade, reason: string?, color: Color3?)
	if trade.Ended then
		return
	end
	trade.Ended = true
	trade.CountdownToken += 1
	for _, p in { trade.A, trade.B } do
		if trades[p] == trade then
			trades[p] = nil
		end
		if p.Parent == Players then
			StateEvent:FireClient(p, nil)
			if reason then
				notify(p, reason, color)
			end
		end
	end
end

local function canTrade(player: Player): (boolean, string?)
	if not T.Enabled then
		return false, "Trading is disabled."
	end
	if player.Parent ~= Players or not getData(player) then
		return false, "Still loading..."
	end
	local policy = Registry.PaidPolicyService
	if policy then
		local allowed, why = policy.CanTrade(player) -- Roblox rules for paid items
		if not allowed then
			return false, why
		end
	end
	if trades[player] then
		return false, "Already in a trade."
	end
	if inBattle(player) then
		return false, "Can't trade during an Arena battle."
	end
	return true
end

----------------------------------------------------------------------
-- Start / zaproszenia
----------------------------------------------------------------------
local function startTrade(a: Player, b: Player)
	local okA, whyA = canTrade(a)
	local okB, whyB = canTrade(b)
	if not okA or not okB then
		notify(a, if okA then b.DisplayName .. " can't trade right now." else (whyA :: string), ORANGE)
		notify(b, if okB then a.DisplayName .. " can't trade right now." else (whyB :: string), ORANGE)
		return
	end
	if requests[a] then
		requests[a][b.UserId] = nil
	end
	if requests[b] then
		requests[b][a.UserId] = nil
	end
	nextId += 1
	local trade: Trade = {
		Id = nextId,
		A = a,
		B = b,
		Offers = { [a] = {}, [b] = {} },
		Accept = { [a] = false, [b] = false },
		CountdownToken = 0,
		CountdownEnd = nil,
		LastActivity = os.clock(),
		Committing = false,
		Ended = false,
	}
	trades[a] = trade
	trades[b] = trade
	sendState(trade)
end

local function onRequest(player: Player, targetUserId: any)
	if type(targetUserId) ~= "number" then
		return
	end
	local target = Players:GetPlayerByUserId(targetUserId)
	if not target or target == player then
		return
	end
	local now = os.clock()
	if now - (lastRequest[player] or 0) < T.RequestCooldown then
		notify(player, "Slow down!", ORANGE)
		return
	end
	lastRequest[player] = now
	local ok, why = canTrade(player)
	if not ok then
		notify(player, why :: string, ORANGE)
		return
	end
	local okT = canTrade(target)
	if not okT then
		notify(player, target.DisplayName .. " can't trade right now.", ORANGE)
		return
	end
	-- wzajemne zaproszenie = start od razu
	local mine = requests[player]
	if mine and mine[target.UserId] and mine[target.UserId] > now then
		startTrade(target, player)
		return
	end
	requests[target] = requests[target] or {}
	requests[target][player.UserId] = now + T.RequestTimeout
	RequestEvent:FireClient(target, player.UserId, player.DisplayName, T.RequestTimeout)
	notify(player, "Trade request sent to " .. target.DisplayName .. "!", GREEN)
end

local function onRespond(player: Player, fromUserId: any, accept: any)
	if type(fromUserId) ~= "number" then
		return
	end
	local list = requests[player]
	local expireAt = list and list[fromUserId]
	if list then
		list[fromUserId] = nil
	end
	local from = Players:GetPlayerByUserId(fromUserId)
	if not expireAt or expireAt < os.clock() or not from then
		notify(player, "That trade request expired.", ORANGE)
		return
	end
	if accept == true then
		startTrade(from, player)
	else
		notify(from, player.DisplayName .. " declined your trade request.", ORANGE)
	end
end

----------------------------------------------------------------------
-- Oferta / akceptacja / commit
----------------------------------------------------------------------
local function resetAccepts(trade: Trade)
	trade.Accept[trade.A] = false
	trade.Accept[trade.B] = false
	trade.CountdownToken += 1
	trade.CountdownEnd = nil
end

local function onSetOffer(player: Player, uids: any)
	local trade = trades[player]
	if not trade or trade.Committing or type(uids) ~= "table" then
		return
	end
	local data = getData(player)
	if not data or type(data.Influencers) ~= "table" then
		return
	end
	local clean, seen = {}, {}
	for _, uid in uids do
		if #clean >= T.MaxItems then
			break
		end
		if type(uid) == "string" and not seen[uid] and type(data.Influencers[uid]) == "table" then
			seen[uid] = true
			table.insert(clean, uid)
		end
	end
	trade.Offers[player] = clean
	trade.LastActivity = os.clock()
	resetAccepts(trade)
	sendState(trade)
end

local function commit(trade: Trade)
	if trade.Ended or trade.Committing then
		return
	end
	trade.Committing = true
	local a, b = trade.A, trade.B
	if trades[a] ~= trade or trades[b] ~= trade or a.Parent ~= Players or b.Parent ~= Players then
		endTrade(trade, "Trade cancelled.", ORANGE)
		return
	end
	if inBattle(a) or inBattle(b) then
		endTrade(trade, "Trade cancelled (Arena battle).", ORANGE)
		return
	end
	if #trade.Offers[a] == 0 and #trade.Offers[b] == 0 then
		endTrade(trade, "Trade cancelled (empty).", ORANGE)
		return
	end
	-- 1. walidacja (synchronicznie, bez yieldów)
	for _, p in { a, b } do
		local data = getData(p)
		if not data or type(data.Influencers) ~= "table" then
			endTrade(trade, "Trade cancelled.", ORANGE)
			return
		end
		for _, uid in trade.Offers[p] do
			if type(data.Influencers[uid]) ~= "table" then
				endTrade(trade, "Trade cancelled: an influencer is no longer available.", ORANGE)
				return
			end
		end
	end

	-- 2. zdejmij wszystko; przy jakimkolwiek braku -> zwrot do właścicieli
	local removed: { [Player]: { any } } = { [a] = {}, [b] = {} }
	local failed = false
	for _, p in { a, b } do
		for _, uid in trade.Offers[p] do
			local ok, rec = call("InfluencerService", "RemoveInfluencer", p, uid)
			if ok and type(rec) == "table" then
				table.insert(removed[p], rec)
			else
				failed = true
				break
			end
		end
		if failed then
			break
		end
	end
	if failed then
		for owner, recs in removed do
			for _, rec in recs do
				local ok, res = call("InfluencerService", "AddRecord", owner, rec)
				if not ok or res ~= true then
					warn(string.format("[TradeService] rollback failed for %s uid %s", owner.Name, tostring(rec.Uid)))
				end
			end
		end
		endTrade(trade, "Trade cancelled: an influencer is no longer available.", ORANGE)
		return
	end

	-- 3. przekaż nowym właścicielom
	for from, recs in removed do
		local to = other(trade, from)
		for _, rec in recs do
			local ok, res = call("InfluencerService", "AddRecord", to, rec)
			if not ok or res ~= true then
				warn(string.format("[TradeService] give to %s failed, returning to %s", to.Name, from.Name))
				call("InfluencerService", "AddRecord", from, rec)
			end
		end
	end

	-- 4. zapis od razu
	for _, p in { a, b } do
		local data = getData(p)
		if data then
			data.Stats = data.Stats or {}
			data.Stats.Trades = (tonumber(data.Stats.Trades) or 0) + 1
		end
		task.spawn(call, "DataService", "SaveNow", p)
	end
	local nA, nB = #removed[a], #removed[b]
	endTrade(trade, nil)
	notify(a, string.format("🤝 Trade complete with %s! (gave %d, got %d)", b.DisplayName, nA, nB), GREEN)
	notify(b, string.format("🤝 Trade complete with %s! (gave %d, got %d)", a.DisplayName, nB, nA), GREEN)
end

local function onAccept(player: Player, on: any)
	local trade = trades[player]
	if not trade or trade.Committing or type(on) ~= "boolean" then
		return
	end
	trade.Accept[player] = on
	trade.LastActivity = os.clock()
	if not on then
		resetAccepts(trade)
		sendState(trade)
		return
	end
	if trade.Accept[trade.A] and trade.Accept[trade.B] then
		trade.CountdownToken += 1
		local token = trade.CountdownToken
		trade.CountdownEnd = os.clock() + T.ConfirmSeconds
		sendState(trade)
		task.delay(T.ConfirmSeconds, function()
			if not trade.Ended and trade.CountdownToken == token and trade.Accept[trade.A] and trade.Accept[trade.B] then
				commit(trade)
			end
		end)
	else
		sendState(trade)
	end
end

local function onCancel(player: Player)
	local trade = trades[player]
	if trade and not trade.Committing then
		endTrade(trade, player.DisplayName .. " cancelled the trade.", ORANGE)
	end
end

----------------------------------------------------------------------
-- API
----------------------------------------------------------------------
function TradeService.IsTrading(...: any): boolean
	local args = { ... }
	local p = if args[1] == TradeService then args[2] else args[1]
	return trades[p] ~= nil
end

----------------------------------------------------------------------
-- Init / Start
----------------------------------------------------------------------
function TradeService:Init()
	NotifyEvent = Remotes.Event("Notify")
	StateEvent = Remotes.Event("TradeState")
	RequestEvent = Remotes.Event("TradeRequest")

	Remotes.Event("TradeAction").OnServerEvent:Connect(function(player: Player, action: any, arg: any, arg2: any)
		local handlers = {
			Request = function()
				onRequest(player, arg)
			end,
			Respond = function()
				onRespond(player, arg, arg2)
			end,
			SetOffer = function()
				onSetOffer(player, arg)
			end,
			Accept = function()
				onAccept(player, arg)
			end,
			Cancel = function()
				onCancel(player)
			end,
		}
		local fn = type(action) == "string" and handlers[action]
		if fn then
			local ok, err = pcall(fn)
			if not ok then
				warn("[TradeService] " .. tostring(err))
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		local trade = trades[player]
		if trade and not trade.Committing then
			endTrade(trade, player.DisplayName .. " left the game. Trade cancelled.", ORANGE)
		end
		trades[player] = nil
		requests[player] = nil
		lastRequest[player] = nil
	end)
end

function TradeService:Start()
	while true do
		task.wait(2)
		local now = os.clock()
		local seen = {}
		for p, trade in trades do
			if not seen[trade] then
				seen[trade] = true
				if not trade.Committing then
					if now - trade.LastActivity > T.IdleTimeout then
						endTrade(trade, "Trade timed out.", RED)
					elseif inBattle(trade.A) or inBattle(trade.B) then
						endTrade(trade, "Trade cancelled (Arena battle).", ORANGE)
					end
				end
			end
			local _ = p
		end
		for target, list in requests do
			for from, at in list do
				if at < now then
					list[from] = nil
				end
			end
			if next(list) == nil then
				requests[target] = nil
			end
		end
	end
end

return TradeService
