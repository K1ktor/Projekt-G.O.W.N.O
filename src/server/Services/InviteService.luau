--!nonstrict
-- InviteService: nagrody za zaproszenie znajomych (Config.Invites, UI/Invite).
--
-- Zasady (Roblox: nagrody tylko za to, co gra może sprawdzić; samego wrzucenia linku na
-- Insta/X/FB nie da się zweryfikować, więc za to NIE ma nagrody):
--   * Zaproszony = nowy gracz, który wszedł z zaproszenia / linku zaproszenia
--     (player:GetJoinData().ReferredByPlayerId, LaunchData "ref=<userId>") albo dołączył do
--     znajomego (FollowUserId). Musi być nowy w grze (FirstJoin <= NewPlayerWindow temu),
--     konto min. MinAccountAgeDays dni, i nie może zaprosić sam siebie.
--   * Zaliczenie: zaproszony gra łącznie PlayMinutes minut w ciągu ExpireDays dni.
--     Wtedy zapraszający dostaje PerFriend (Squad Crate) + licznik do kamieni milowych.
--   * Zapraszający offline / na innym serwerze: wpis w DataStore "InviteInbox_v1" (klucz U_<id>)
--     + ping MessagingService; odbiór przy wejściu albo po pingu.
--   * Anty-alt: każdy UserId zaliczony raz na zawsze, max DailyCap zaliczeń / 24 h
--     (ponad limit: zaproszenie czeka w skrzynce do następnej doby), MaxPerFriendRewards.
--   * FirstInvite: jednorazowo za pierwsze wysłane zaproszenie (klient zgłasza; nagroda mała).
--   * Welcome: zaproszony dostaje jednorazowy prezent.
-- Nagrody lądują w data.Invites.Crates ({ [crateId] = n }) i gracz otwiera je w zakładce Invite.
--
-- Dane gracza: data.Invites = {
--   Friends = n, Credited = { ["<userId>"] = time }, DayStart, DayCount, PerFriendGiven,
--   Crates = { [crateId] = n }, Milestones = { ["<friends>"] = true }, FirstInviteDone,
--   ReferredBy, RefSeconds, RefDone, WelcomeDone }
-- Remote: InviteAction(action: "PromptSent"|"Claim", arg)
--
-- API: InviteService.GetSnapshot(player) -> table (pole snapshot.Invite)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DataStoreService = game:GetService("DataStoreService")
local MessagingService = game:GetService("MessagingService")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local InviteService = {}

local INBOX_STORE = "InviteInbox_v1"
local TOPIC = "InviteCredit"
local TICK = 15
local DAY = 86400
local MAX_INBOX = 50
local COL = Color3.fromRGB(60, 220, 255)

local inbox: DataStore? = nil
local actionLog: { [Player]: number } = {}
local draining: { [Player]: boolean } = {}
local claimBusy: { [Player]: boolean } = {}

local function cfg(): any
	return Config.Invites or {}
end

local function call(service: string, fn: string, ...: any): (boolean, any)
	local svc = Registry[service]
	if not svc or type(svc[fn]) ~= "function" then
		return false, nil
	end
	local ok, res = pcall(svc[fn], ...)
	if not ok then
		warn(string.format("[InviteService] %s.%s failed: %s", service, fn, tostring(res)))
	end
	return ok, res
end

local function getData(player: Player): any
	local ok, d = call("DataService", "Get", player)
	return if ok then d else nil
end

local function notify(player: Player, text: string, color: Color3?, dur: number?)
	pcall(function()
		Remotes.Event("Notify"):FireClient(player, text, color or COL, dur or 6)
	end)
end

local function inv(data: any): any
	local t = data.Invites
	if type(t) ~= "table" then
		t = {}
		data.Invites = t
	end
	if type(t.Credited) ~= "table" then
		t.Credited = {}
	end
	if type(t.Crates) ~= "table" then
		t.Crates = {}
	end
	if type(t.Milestones) ~= "table" then
		t.Milestones = {}
	end
	t.Friends = math.max(0, math.floor(tonumber(t.Friends) or 0))
	t.DayStart = tonumber(t.DayStart) or 0
	t.DayCount = math.max(0, math.floor(tonumber(t.DayCount) or 0))
	t.PerFriendGiven = math.max(0, math.floor(tonumber(t.PerFriendGiven) or 0))
	t.RefSeconds = math.max(0, tonumber(t.RefSeconds) or 0)
	return t
end

local function push(player: Player)
	call("DataService", "QueuePush", player)
end

-- Rewards -> lista do odebrania (skrzynki) albo kasa od razu. Zwraca tekst nagrody.
local function grantRewards(player: Player, t: any, rewards: any): string
	local parts = {}
	for _, r in rewards or {} do
		if type(r) == "table" then
			if r.Kind == "Crate" and Config.Crates[r.CrateId] then
				local n = math.max(1, math.floor(tonumber(r.Count) or 1))
				t.Crates[r.CrateId] = (tonumber(t.Crates[r.CrateId]) or 0) + n
				table.insert(parts, (if n > 1 then n .. "x " else "") .. Config.Crates[r.CrateId].Name)
			elseif r.Kind == "Cash" and type(r.Amount) == "number" and r.Amount > 0 then
				call("DataService", "AddCash", player, math.floor(r.Amount))
				table.insert(parts, "$" .. Config.FormatNumber(r.Amount))
			end
		end
	end
	return table.concat(parts, ", ")
end

----------------------------------------------------------------------
-- Zapraszający: zaliczenie znajomego
----------------------------------------------------------------------
-- true = zaliczone (albo już było), false = limit dzienny -> zostaw w skrzynce na później
local function applyCredit(player: Player, fromUserId: number, fromName: string?): boolean
	local data = getData(player)
	if not data then
		return false
	end
	local t = inv(data)
	local key = tostring(fromUserId)
	if fromUserId == player.UserId or t.Credited[key] then
		return true
	end
	local now = os.time()
	if now - t.DayStart >= DAY then
		t.DayStart = now
		t.DayCount = 0
	end
	local c = cfg()
	if t.DayCount >= (c.DailyCap or 5) then
		return false
	end
	t.DayCount += 1
	t.Credited[key] = now
	t.Friends += 1

	local got = {}
	if t.PerFriendGiven < (c.MaxPerFriendRewards or 100) then
		t.PerFriendGiven += 1
		local txt = grantRewards(player, t, c.PerFriend)
		if txt ~= "" then
			table.insert(got, txt)
		end
	end
	for _, m in c.Milestones or {} do
		local mk = tostring(m.Friends)
		if t.Friends >= (m.Friends or math.huge) and not t.Milestones[mk] then
			t.Milestones[mk] = true
			local txt = grantRewards(player, t, m.Rewards)
			if txt ~= "" then
				table.insert(got, txt .. " (" .. mk .. " friends!)")
			end
		end
	end
	local who = if type(fromName) == "string" and fromName ~= "" then fromName else "Your friend"
	notify(player, string.format("🤝 %s joined thanks to you! +%s. Open the Invite tab to claim!", who, table.concat(got, ", ")), COL, 8)
	pcall(function()
		Remotes.Event("Announce"):FireAllClients(string.format("🤝 %s brought a friend and got a SQUAD CRATE!", player.Name), COL)
	end)
	call("DataService", "SaveNow", player)
	push(player)
	return true
end

-- Skrzynka (DataStore) zaliczeń dla graczy offline / z innych serwerów
local function inboxKey(userId: number): string
	return "U_" .. tostring(userId)
end

local function pushToInbox(inviterId: number, fromUserId: number, fromName: string)
	if not inbox then
		return
	end
	local ok, err = pcall(function()
		(inbox :: DataStore):UpdateAsync(inboxKey(inviterId), function(old)
			local list = if type(old) == "table" then old else {}
			for _, e in list do
				if type(e) == "table" and e.From == fromUserId then
					return list
				end
			end
			if #list >= MAX_INBOX then
				return nil
			end
			table.insert(list, { From = fromUserId, Name = fromName, At = os.time() })
			return list
		end)
	end)
	if not ok then
		warn("[InviteService] inbox write failed: " .. tostring(err))
		return
	end
	pcall(function()
		MessagingService:PublishAsync(TOPIC, inviterId)
	end)
end

-- Pobiera wpisy ze skrzynki i zalicza; to, czego nie da się dziś zaliczyć (limit), wraca do skrzynki.
local function drainInbox(player: Player)
	if not inbox or draining[player] or not getData(player) then
		return
	end
	draining[player] = true
	local taken = {}
	local ok, err = pcall(function()
		(inbox :: DataStore):UpdateAsync(inboxKey(player.UserId), function(old)
			if type(old) ~= "table" or #old == 0 then
				taken = {}
				return nil
			end
			taken = old
			return {}
		end)
	end)
	if not ok then
		warn("[InviteService] inbox read failed: " .. tostring(err))
		draining[player] = nil
		return
	end
	local leftover = {}
	for _, e in taken do
		if type(e) == "table" and type(e.From) == "number" then
			if player.Parent ~= Players or not applyCredit(player, e.From, e.Name) then
				table.insert(leftover, e)
			end
		end
	end
	if #leftover > 0 then
		pcall(function()
			(inbox :: DataStore):UpdateAsync(inboxKey(player.UserId), function(old)
				local list = if type(old) == "table" then old else {}
				for _, e in leftover do
					if #list < MAX_INBOX then
						table.insert(list, e)
					end
				end
				return list
			end)
		end)
	end
	draining[player] = nil
end

local function creditInviter(invitee: Player, inviterId: number)
	local inviter = Players:GetPlayerByUserId(inviterId)
	if inviter and getData(inviter) then
		if applyCredit(inviter, invitee.UserId, invitee.DisplayName) then
			return
		end
	end
	task.spawn(pushToInbox, inviterId, invitee.UserId, invitee.DisplayName)
end

----------------------------------------------------------------------
-- Zaproszony
----------------------------------------------------------------------
local function referrerFromJoin(player: Player): number?
	local ok, jd = pcall(function()
		return player:GetJoinData()
	end)
	if not ok or type(jd) ~= "table" then
		jd = {}
	end
	local ref = tonumber(jd.ReferredByPlayerId)
	if ref and ref > 0 then
		return math.floor(ref)
	end
	local ld = jd.LaunchData
	if type(ld) == "string" and #ld <= 200 then
		local id = tonumber(ld:match("ref=(%d+)"))
		if id and id > 0 then
			return math.floor(id)
		end
	end
	if player.FollowUserId and player.FollowUserId > 0 then
		return player.FollowUserId
	end
	return nil
end

local function onLoaded(player: Player, data: any)
	local t = inv(data)
	-- zaproszony: tylko w pierwszej sesji nowego gracza
	if t.ReferredBy == nil and not t.RefDone then
		local c = cfg()
		local ref = referrerFromJoin(player)
		local firstJoin = tonumber(data.FirstJoin) or 0
		local isNew = os.time() - firstJoin <= (c.NewPlayerWindow or 900)
		if ref and ref ~= player.UserId and isNew then
			if player.AccountAge >= (c.MinAccountAgeDays or 3) then
				t.ReferredBy = ref
				t.RefSeconds = 0
				if not t.WelcomeDone then
					t.WelcomeDone = true
					local txt = grantRewards(player, t, c.Welcome)
					task.delay(8, function()
						if player.Parent == Players then
							notify(player, "🎁 A friend invited you! Welcome gift: " .. txt .. ". Claim it in the Invite tab!", COL, 8)
						end
					end)
				end
			else
				t.RefDone = true -- świeże konto: bez nagród, nie sprawdzaj więcej
			end
		elseif not isNew then
			t.RefDone = true -- stary gracz: nie może już zostać "zaproszony"
		end
	end
	push(player)
	task.delay(3, drainInbox, player)
end

local function tickReferral(player: Player)
	local data = getData(player)
	if not data then
		return
	end
	local t = inv(data)
	if t.RefDone or type(t.ReferredBy) ~= "number" then
		return
	end
	local c = cfg()
	if os.time() - (tonumber(data.FirstJoin) or 0) > (c.ExpireDays or 7) * DAY then
		t.RefDone = true
		return
	end
	t.RefSeconds += TICK
	if t.RefSeconds >= (c.PlayMinutes or 10) * 60 then
		t.RefDone = true
		call("DataService", "SaveNow", player)
		creditInviter(player, t.ReferredBy)
	end
end

----------------------------------------------------------------------
-- Akcje klienta
----------------------------------------------------------------------
local function claim(player: Player, crateId: any)
	if type(crateId) ~= "string" or not Config.Crates[crateId] or claimBusy[player] then
		return
	end
	local data = getData(player)
	if not data then
		return
	end
	local t = inv(data)
	local n = tonumber(t.Crates[crateId]) or 0
	if n <= 0 then
		return
	end
	claimBusy[player] = true
	t.Crates[crateId] = if n > 1 then n - 1 else nil
	local ok, record = call("CrateService", "OpenCrate", player, crateId, true)
	if not ok or not record then
		t.Crates[crateId] = (tonumber(t.Crates[crateId]) or 0) + 1 -- oddaj, spróbuje znowu
		notify(player, "Couldn't open the crate, try again!", Color3.fromRGB(255, 60, 80), 4)
	end
	call("DataService", "SaveNow", player)
	push(player)
	claimBusy[player] = nil
end

local function onAction(player: Player, action: any, arg: any)
	local now = os.clock()
	if now - (actionLog[player] or 0) < 0.5 then
		return
	end
	actionLog[player] = now
	if action == "Claim" then
		claim(player, arg)
	elseif action == "PromptSent" then
		-- arg = liczba odbiorców z GameInvitePromptClosed (niezweryfikowane -> mała nagroda, raz)
		local data = getData(player)
		if not data or type(arg) ~= "number" or arg < 1 then
			return
		end
		local t = inv(data)
		if t.FirstInviteDone then
			return
		end
		t.FirstInviteDone = true
		local txt = grantRewards(player, t, cfg().FirstInvite)
		notify(player, "📨 First invite sent! +" .. txt .. ". When a friend joins and plays " .. tostring(cfg().PlayMinutes or 10) .. " min you get a SQUAD CRATE!", COL, 8)
		push(player)
	end
end

----------------------------------------------------------------------
-- Snapshot dla klienta (bez listy Credited)
----------------------------------------------------------------------
function InviteService.GetSnapshot(...: any): any
	local args = { ... }
	if args[1] == InviteService then
		table.remove(args, 1)
	end
	local player = args[1]
	local data = getData(player)
	if not data then
		return nil
	end
	local t = inv(data)
	local c = cfg()
	local crates = {}
	for id, n in t.Crates do
		if Config.Crates[id] and (tonumber(n) or 0) > 0 then
			crates[id] = n
		end
	end
	local now = os.time()
	local dayCount = if now - t.DayStart >= DAY then 0 else t.DayCount
	return {
		Friends = t.Friends,
		Crates = crates,
		Milestones = table.clone(t.Milestones),
		FirstInviteDone = t.FirstInviteDone == true,
		DailyLeft = math.max(0, (c.DailyCap or 5) - dayCount),
		Invited = type(t.ReferredBy) == "number" and not t.RefDone,
		RefSeconds = t.RefSeconds,
	}
end

function InviteService:Init()
	local ok, store = pcall(function()
		return DataStoreService:GetDataStore(INBOX_STORE)
	end)
	if ok then
		inbox = store
	else
		warn("[InviteService] inbox DataStore unavailable: " .. tostring(store))
	end
	-- Loaded fires from DataService:Start, so connect here (before any player loads)
	local ds = Registry.DataService
	if ds and ds.Loaded then
		ds.Loaded:Connect(function(player: Player, data: any)
			local okL, err = pcall(onLoaded, player, data)
			if not okL then
				warn("[InviteService] onLoaded: " .. tostring(err))
			end
		end)
	end
	Remotes.Event("InviteAction").OnServerEvent:Connect(function(player: Player, action: any, arg: any)
		local ok, err = pcall(onAction, player, action, arg)
		if not ok then
			claimBusy[player] = nil
			warn("[InviteService] action error: " .. tostring(err))
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		actionLog[player] = nil
		draining[player] = nil
		claimBusy[player] = nil
	end)
end

function InviteService:Start()
	pcall(function()
		MessagingService:SubscribeAsync(TOPIC, function(msg)
			local id = tonumber(msg and msg.Data)
			local p = id and Players:GetPlayerByUserId(id)
			if p then
				task.spawn(drainInbox, p)
			end
		end)
	end)
	task.spawn(function()
		while true do
			task.wait(TICK)
			for _, p in Players:GetPlayers() do
				pcall(tickReferral, p)
			end
		end
	end)
	-- co 10 min: dokończ zaproszenia odłożone przez limit dzienny
	task.spawn(function()
		while true do
			task.wait(600)
			for _, p in Players:GetPlayers() do
				task.spawn(drainInbox, p)
			end
		end
	end)
end

return InviteService
