--!nonstrict
-- CoopService: one base run together with friends ("crew"). Config.Coop, UI/Coop.
--
-- The host invites up to MaxPartners players from the server. Nobody shares a save:
--   * the base (data.Base) stays the host's; a crew mate who buys an upgrade pays with their own cash,
--   * every influencer record stays in its owner's data. A crew mate gets GuestSlots extra slots, which
--     stand on the Crew Stage of the host's base and earn for their owner,
--   * the crew mate also gets a cut of the base's income (GetCut). It is extra money, the host pays nothing
--     and earns HostBonus more per crew mate on the server.
-- So leaving, kicking or disconnecting can't take or copy anything: it only switches the extras off.
-- Crew mates can't steal from each other (also LeaveProtection seconds after splitting up).
--
-- Saved: data.Coop = { Host = userId (0 = none), HostName, ChipIn, Members = { [userId string] = { Name, Paid } } }.
-- Both sides must agree (host's Members has me, my Host is them); then the crew starts by itself whenever
-- they meet on a server. A side that no longer agrees is cleaned up at that meeting.
--
-- Player attribute CrewId = the host's UserId, on the host and every crew mate; AtCrewBase = crew mate is
-- inside the shared base. Remotes: CoopAction (client -> server), CoopInvite (server -> client).
-- API (. and :): GetHost, GetPartners, AreCrew, AreProtected(userId, userId), GetGuestSlots, GetGuestStage,
--   GetBaseOwner(owner, model), GetCut, GetHostBonus, ChipsIn, AddPaid, OnTheft, GetSnapshot.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local CoopService = {}

local C = Config.Coop
local TICK = 0.5
local MEET_DELAY = 6 -- s after getting a plot before a saved crew starts (offline earnings are paid first)
local ACTIONS_PER_SECOND = 5

local CYAN = Color3.fromRGB(60, 220, 255)
local GREEN = Color3.fromRGB(90, 230, 110)
local ORANGE = Color3.fromRGB(255, 170, 60)

local hostOf: { [Player]: Player } = {}
local seatOf: { [Player]: number } = {}
local crews: { [Player]: { Player } } = {} -- host -> crew mates on this server
local invites: { [Player]: { [Player]: number } } = {} -- target -> host -> os.clock() when it expires
local invitedAt: { [string]: number } = {} -- "host>target" -> os.clock()
local protected: { [string]: number } = {} -- pair key -> os.clock() until
local plotSince: { [Player]: number } = {}
local actions: { [Player]: { At: number, N: number } } = {}

local function strip(...: any): ...any
	if (...) == CoopService then
		return select(2, ...)
	end
	return ...
end

local function call(svcName: string, fnName: string, ...: any): any
	local svc = Registry[svcName]
	local fn = svc and svc[fnName]
	if type(fn) ~= "function" then
		return nil
	end
	local ok, res = pcall(fn, ...)
	if not ok then
		warn(("[CoopService] %s.%s: %s"):format(svcName, fnName, tostring(res)))
		return nil
	end
	return res
end

local function notify(player: Player, text: string, color: Color3?, duration: number?)
	if player.Parent == Players then
		Remotes.Event("Notify"):FireClient(player, text, color or CYAN, duration or 5)
	end
end

local function push(player: Player)
	call("DataService", "QueuePush", player)
end

-- data.Coop, repaired in place (nil until the save is loaded)
local function coop(player: Player): any
	local data = call("DataService", "Get", player)
	if not data then
		return nil
	end
	local t = data.Coop
	if type(t) ~= "table" then
		t = {}
		data.Coop = t
	end
	t.Host = tonumber(t.Host) or 0
	t.HostName = if type(t.HostName) == "string" then t.HostName else ""
	t.ChipIn = t.ChipIn ~= false
	t.Members = if type(t.Members) == "table" then t.Members else {}
	return t
end

local function count(t: any): number
	local n = 0
	for _ in t do
		n += 1
	end
	return n
end

local function pairKey(a: number, b: number): string
	return if a < b then a .. ":" .. b else b .. ":" .. a
end

----------------------------------------------------------------------
-- Joining and splitting up (session side)
----------------------------------------------------------------------
local function refreshAttributes(host: Player)
	local active = crews[host] ~= nil
	host:SetAttribute("CrewId", if active then host.UserId else nil)
	for _, p in crews[host] or {} do
		p:SetAttribute("CrewId", host.UserId)
	end
end

local function attach(host: Player, partner: Player)
	local list = crews[host] or {}
	crews[host] = list
	local used = {}
	for _, p in list do
		used[seatOf[p]] = true
	end
	local seat = 1
	while used[seat] do
		seat += 1
	end
	table.insert(list, partner)
	hostOf[partner], seatOf[partner] = host, seat
	refreshAttributes(host)
	call("PlotService", "SetCrewStage", host, true)
	task.spawn(call, "InfluencerService", "RefreshPlot", partner)
	for _, p in list do
		push(p)
	end
	push(host)
end

local function detach(partner: Player)
	local host = hostOf[partner]
	if not host then
		return
	end
	hostOf[partner], seatOf[partner] = nil, nil
	local list = crews[host]
	table.remove(list, table.find(list, partner) :: number)
	if #list == 0 then
		crews[host] = nil
		call("PlotService", "SetCrewStage", host, false)
	end
	refreshAttributes(host)
	partner:SetAttribute("CrewId", nil)
	partner:SetAttribute("AtCrewBase", nil)
	-- the influencers go back to the partner's own base (a leaving player's models are removed anyway)
	if plotSince[partner] then
		task.spawn(call, "InfluencerService", "RefreshPlot", partner)
		push(partner)
	end
	for _, p in list do
		push(p)
	end
	push(host)
end

-- for good: also removes it from both saves
local function split(hostId: number, partnerId: number)
	local host, partner = Players:GetPlayerByUserId(hostId), Players:GetPlayerByUserId(partnerId)
	protected[pairKey(hostId, partnerId)] = os.clock() + C.LeaveProtection
	if partner then
		detach(partner)
		local t = coop(partner)
		if t and t.Host == hostId then
			t.Host, t.HostName = 0, ""
		end
		push(partner)
	end
	if host then
		local t = coop(host)
		if t then
			t.Members[tostring(partnerId)] = nil
		end
		push(host)
	end
end

----------------------------------------------------------------------
-- Actions
----------------------------------------------------------------------
-- why `host` can't take `target` into the crew right now (nil = fine)
local function refusal(host: Player, target: Player): string?
	local h, t = coop(host), coop(target)
	if not h or not t or not plotSince[host] or not plotSince[target] then
		return "Still loading, try again in a moment."
	elseif h.Host ~= 0 then
		return "You already help in another base. Leave that crew first."
	elseif h.Members[tostring(target.UserId)] then
		return target.DisplayName .. " is already in your crew."
	elseif count(h.Members) >= C.MaxPartners then
		return ("The crew is full (%d friends max)."):format(C.MaxPartners)
	elseif t.Host ~= 0 or next(t.Members) then
		return target.DisplayName .. " already has a crew."
	end
	return nil
end

local function invite(host: Player, userId: any)
	local target = if type(userId) == "number" then Players:GetPlayerByUserId(userId) else nil
	if not target or target == host then
		return
	end
	local why = refusal(host, target)
	if why then
		notify(host, "👥 " .. why, ORANGE)
		return
	end
	local key, now = host.UserId .. ">" .. target.UserId, os.clock()
	if now - (invitedAt[key] or -math.huge) < C.InviteCooldown then
		return
	end
	invitedAt[key] = now
	invites[target] = invites[target] or {}
	invites[target][host] = now + C.InviteTimeout
	Remotes.Event("CoopInvite"):FireClient(target, host.UserId, host.DisplayName, C.InviteTimeout)
	notify(host, "👥 Invite sent to " .. target.DisplayName .. "!", GREEN)
end

local function respond(target: Player, hostId: any, accept: any)
	local host = if type(hostId) == "number" then Players:GetPlayerByUserId(hostId) else nil
	local mine = invites[target]
	if not host or not mine or not mine[host] then
		return
	end
	local valid = os.clock() <= mine[host]
	mine[host] = nil
	if accept ~= true then
		notify(host, target.DisplayName .. " said no to your crew.", ORANGE)
		return
	end
	if not valid then
		notify(target, "👥 That invite has expired.", ORANGE)
		return
	end
	local why = refusal(host, target)
	if why then
		notify(target, "👥 You can't join right now.", ORANGE)
		notify(host, "👥 " .. why, ORANGE)
		return
	end
	coop(host).Members[tostring(target.UserId)] = { Name = target.DisplayName, Paid = 0 }
	local t = coop(target)
	t.Host, t.HostName = host.UserId, host.DisplayName
	attach(host, target)
	notify(host, ("👥 %s joined your base! +%d%% income"):format(target.DisplayName, C.HostBonus * 100), GREEN, 7)
	notify(target, ("👥 You now run %s's base together! Stand in its circles to build with your own cash."):format(host.DisplayName), GREEN, 8)
end

local function leave(player: Player)
	local t = coop(player)
	if t and t.Host ~= 0 then
		local host = Players:GetPlayerByUserId(t.Host)
		split(t.Host, player.UserId)
		notify(player, "👥 You left the crew. Your influencers are back home.")
		if host then
			notify(host, "👥 " .. player.DisplayName .. " left your crew.")
		end
	end
end

local function kick(host: Player, userId: any)
	local t = coop(host)
	if not t or type(userId) ~= "number" or not t.Members[tostring(userId)] then
		return
	end
	split(host.UserId, userId)
	local p = Players:GetPlayerByUserId(userId)
	if p then
		notify(p, "👥 You are no longer in " .. host.DisplayName .. "'s crew. Your influencers are back home.")
	end
end

local function inSharedBase(player: Player): boolean
	local host, char = hostOf[player], player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	return host ~= nil and root ~= nil and call("PlotService", "IsInPlot", host, root.Position) == true
end

local function onAction(player: Player, action: any, arg: any, arg2: any)
	local now = os.clock()
	local a = actions[player]
	if not a or now - a.At > 1 then
		a = { At = now, N = 0 }
		actions[player] = a
	end
	a.N += 1
	if a.N > ACTIONS_PER_SECOND then
		return
	end
	if action == "Invite" then
		invite(player, arg)
	elseif action == "Respond" then
		respond(player, arg, arg2)
	elseif action == "Leave" then
		leave(player)
	elseif action == "Kick" then
		kick(player, arg)
	elseif action == "ChipIn" then
		local t = coop(player)
		if t then
			t.ChipIn = arg == true
			push(player)
		end
	elseif action == "Lock" then
		if inSharedBase(player) then
			local host = hostOf[player]
			-- a crew mate can only lock: opening the base for a thief stays with the host
			if call("PlotService", "IsLocked", host) == true then
				notify(player, "The base is already locked!", GREEN, 3)
				return
			end
			call("PlotService", "ToggleLock", host)
			if call("PlotService", "IsLocked", host) == true then
				notify(player, "🔒 You locked " .. host.DisplayName .. "'s base!", GREEN, 3)
			else
				notify(player, "The base can't be locked right now.", ORANGE, 3)
			end
		end
	end
end

----------------------------------------------------------------------
-- API
----------------------------------------------------------------------
function CoopService.GetHost(...: any): Player?
	return hostOf[(strip(...))]
end

function CoopService.GetPartners(...: any): { Player }
	return table.clone(crews[(strip(...))] or {})
end

function CoopService.AreCrew(...: any): boolean
	local a, b = strip(...)
	return a ~= b and (hostOf[a] or a) == (hostOf[b] or b)
end

function CoopService.AreProtected(...: any): boolean
	local a, b = strip(...)
	local pa, pb = Players:GetPlayerByUserId(a), Players:GetPlayerByUserId(b)
	if pa and pb and CoopService.AreCrew(pa, pb) then
		return true
	end
	local till = protected[pairKey(a, b)]
	return till ~= nil and till > os.clock()
end

function CoopService.GetGuestSlots(...: any): number
	return if hostOf[(strip(...))] then C.GuestSlots else 0
end

-- { Folder, CFrames } of the places this crew mate has in the shared base
function CoopService.GetGuestStage(...: any): any
	local player = strip(...)
	local host = hostOf[player]
	return if host then call("PlotService", "GetCrewPlaces", host, seatOf[player]) else nil
end

-- whose base an influencer model of `owner` stands in
function CoopService.GetBaseOwner(...: any): Player
	local owner, model = strip(...)
	local host = hostOf[owner]
	local plot = host and call("PlotService", "GetPlot", host)
	return if plot and model:IsDescendantOf(plot) then host else owner
end

-- $/s this crew mate gets from the shared base
function CoopService.GetCut(...: any): number
	local player = strip(...)
	local host = hostOf[player]
	if not host then
		return 0
	end
	local base = tonumber(call("InfluencerService", "GetIncomePerSecond", host)) or 0
	local own = tonumber(call("InfluencerService", "GetIncomePerSecond", player)) or 0
	return math.min(base * C.PartnerCut, math.max(C.CutMin, own * C.CutMaxOwn))
end

function CoopService.GetHostBonus(...: any): number
	return #(crews[(strip(...))] or {}) * C.HostBonus
end

function CoopService.ChipsIn(...: any): boolean
	local t = coop((strip(...)))
	return t ~= nil and t.ChipIn
end

-- `partner` paid for an upgrade in `host`'s base (PlotService)
function CoopService.AddPaid(...: any)
	local host, partner, price, name = strip(...)
	local t = coop(host)
	local m = t and t.Members[tostring(partner.UserId)]
	if m then
		m.Paid = (tonumber(m.Paid) or 0) + price
		m.Name = partner.DisplayName
	end
	local per = Config.Levels and Config.Levels.XP and Config.Levels.XP.BuildingPerLog or 10
	call("LevelService", "AddXP", partner, math.floor(per * math.log10(math.max(price, 10)) ^ 2), "BaseUpgrade")
	notify(partner, ("👥 You built %s for the crew! -$%s"):format(name, Config.FormatNumber(price)), GREEN, 4)
	notify(host, ("👥 %s paid for %s!"):format(partner.DisplayName, name), GREEN, 4)
	push(partner)
end

-- somebody steals from the shared base: call everybody to defend it (the owner gets the normal alert)
function CoopService.OnTheft(...: any)
	local baseOwner, owner, thief, name = strip(...)
	local crew = crews[baseOwner]
	if crew then
		for _, p in { baseOwner, table.unpack(crew) } do
			if p ~= owner and p ~= thief then
				notify(p, ("🚨 %s is stealing %s from your crew's base!"):format(thief.DisplayName, name), Color3.fromRGB(255, 90, 90), 6)
			end
		end
	end
end

function CoopService.GetSnapshot(...: any): any
	local player = strip(...)
	local t = coop(player)
	if not t then
		return nil
	end
	local host = hostOf[player]
	local members = {}
	for id, m in t.Members do
		local p = Players:GetPlayerByUserId(tonumber(id) or 0)
		table.insert(members, {
			UserId = tonumber(id),
			Name = if type(m) == "table" then tostring(m.Name) else "?",
			Paid = type(m) == "table" and tonumber(m.Paid) or 0,
			Online = p ~= nil and hostOf[p] == player,
		})
	end
	table.sort(members, function(a, b)
		return (a.UserId or 0) < (b.UserId or 0)
	end)
	return {
		HostId = t.Host,
		HostName = t.HostName,
		HostOnline = host ~= nil,
		ChipIn = t.ChipIn,
		Members = members,
		Cut = CoopService.GetCut(player),
		HostBonus = CoopService.GetHostBonus(player),
	}
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------
-- starts saved crews whose people are both here
local function meet(partner: Player, now: number)
	if hostOf[partner] or not plotSince[partner] or now - plotSince[partner] < MEET_DELAY then
		return
	end
	local t = coop(partner)
	local host = t and t.Host ~= 0 and Players:GetPlayerByUserId(t.Host)
	if not host or not plotSince[host] or now - plotSince[host] < MEET_DELAY then
		return
	end
	local h = coop(host)
	if not h then
		return
	end
	local m = h.Members[tostring(partner.UserId)]
	if not m or h.Host ~= 0 then
		t.Host, t.HostName = 0, "" -- kicked while away
		h.Members[tostring(partner.UserId)] = nil
		push(partner)
		return
	end
	attach(host, partner)
	notify(partner, "👥 Your crew is back together: " .. host.DisplayName .. "'s base!", GREEN)
	notify(host, "👥 " .. partner.DisplayName .. " is here, your crew is back together!", GREEN)
end

-- members of a present host who joined another crew (or left) in the meantime
local function dropStale(host: Player)
	local h = coop(host)
	if not h then
		return
	end
	for id in h.Members do
		local p = Players:GetPlayerByUserId(tonumber(id) or 0)
		local t = p and coop(p)
		if t and t.Host ~= host.UserId then
			h.Members[id] = nil
			push(host)
		end
	end
end

function CoopService:Init()
	Remotes.Event("CoopAction").OnServerEvent:Connect(onAction)
	local plots = Registry.PlotService
	if plots and plots.PlotAssigned then
		plots.PlotAssigned:Connect(function(player)
			plotSince[player] = os.clock()
		end)
	end
	Players.PlayerRemoving:Connect(function(player)
		plotSince[player] = nil
		detach(player)
		for _, p in table.clone(crews[player] or {}) do
			detach(p)
			notify(p, "👥 " .. player.DisplayName .. " left the game. Your influencers are back at your base.")
		end
		crews[player], invites[player], actions[player] = nil, nil, nil
		for _, list in invites do
			list[player] = nil
		end
	end)
end

function CoopService:Start()
	while true do
		task.wait(TICK)
		local now = os.clock()
		for player in plotSince do
			if player.Parent ~= Players then
				plotSince[player] = nil
				continue
			end
			local ok, err = pcall(function()
				dropStale(player)
				meet(player, now)
				player:SetAttribute("AtCrewBase", if inSharedBase(player) then true else nil)
			end)
			if not ok then
				warn("[CoopService] " .. tostring(err))
			end
		end
		for key, till in protected do
			if till < now then
				protected[key] = nil
			end
		end
	end
end

return CoopService
