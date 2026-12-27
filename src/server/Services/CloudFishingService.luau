-- CloudFishingService: fishing over the edge of the islands. Stand at the edge, cast into the clouds, wait for a bite,
-- tap in time, then hit the green field a few times. The catch is paid at once and written into the fishing book.
-- Rules, creatures, odds: Shared/CloudFishing. Numbers: Config.CloudFishing. Client: UI/CloudFishing (own game),
-- UI/FishingBook (creatures + rods), CloudFishingView.client (rod, line and float of everybody).
--
-- The server rolls the catch, the waiting time and the green fields and judges every tap by the time the client says
-- it happened, at most Slack seconds ago. Nothing is caught without taps: no tap at the bite = it swims away,
-- a tap too early = you reel in an empty line, so an auto clicker gets nothing.
--
-- Remote FishAction (client -> server): "Cast", "Tap" (time), "Stop", "BuyRod" (level).
-- Remote FishState (server -> the angler): { Phase = "Wait"|"Bite"|"Reel"|"Caught"|"Lost"|"Idle", ... }, see `send`.
-- Player attributes: Fishing (Vector3 of the float while the line is out), FishingPhase, FishingRod (level),
--   FishingCatch ("id;kg", shown over the head for a moment).
-- Saved: data.Fishing = { Rod = level, Log = { [catchId] = { N = count, Kg = record } }, Pages = { [zoneId] = true } }.
--   Everything survives a rebirth.
-- API: ForceBite(player) -> boolean (dev console: a legendary bites right now), GetHutStand() -> CFrame?
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(script.Parent.Parent.Registry)
local IslandGame = require(script.Parent.Parent.IslandGame)
local Config = require(ReplicatedStorage.Shared.Config)
local Plan = require(ReplicatedStorage.Shared.CloudFishing)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local SpecialArea = require(ReplicatedStorage.Shared.SpecialArea)

local CloudFishingService = {}

local C = Config.CloudFishing
local TICK = 0.1
local CAST_GAP = 0.8 -- s between two casts
local EARLY = 1 -- s after a cast in which a tap does nothing (double taps on the button)
local SHOW = 3.5 -- s the catch hangs over the head
local BLUE = Color3.fromRGB(120, 205, 255)
local GOLD = Color3.fromRGB(255, 215, 80)
local RED = Color3.fromRGB(255, 110, 100)

local g = IslandGame.new("CloudFishingService", "🎣", BLUE)

type Session = {
	Phase: string, -- Wait, Bite, Reel
	Char: Model,
	At: Vector3,
	Zone: any,
	Out: Vector3,
	Float: Vector3,
	Rod: any,
	Catch: any,
	CastAt: number,
	Next: number, -- when this phase is over
	Rounds: { Plan.Round },
	Round: number,
	Start: number, -- of this round
	Misses: number,
	LastTap: number,
}

local zones: { [string]: any } = {}
local sessions: { [Player]: Session } = {}
local lastCast: { [Player]: number } = {}
local spots: { [Player]: { At: Vector3, Count: number } } = {}
local shown: { [Player]: number } = {} -- until when FishingCatch stays

local function send(player: Player, state: any)
	Remotes.Event("FishState"):FireClient(player, state)
end

local function saveOf(player: Player): any
	local data = g.call("DataService", "Get", player)
	if not data then
		return nil
	end
	local f = data.Fishing
	if type(f) ~= "table" then
		f = {}
		data.Fishing = f
	end
	if type(f.Log) ~= "table" then
		f.Log = {}
	end
	if type(f.Pages) ~= "table" then
		f.Pages = {}
	end
	local _, rod = Plan.Rod(f.Rod)
	f.Rod = rod
	return f, data
end

----------------------------------------------------------------------
-- Who may fish where
----------------------------------------------------------------------
local BUSY = { "Knocked", "Pinned", "Ascending", "StatusBusy" }

-- nil = fine; text = why not; false = not fishing any more, but nothing to say about it
local function refusal(player: Player, char: Model, hum: Humanoid): (string | boolean)?
	if hum.SeatPart then
		return "Get out of your seat first!"
	end
	for _, name in BUSY do
		if char:GetAttribute(name) then
			return false
		end
	end
	if g.call("CombatService", "IsKnocked", player) == true or SpecialArea(char) then
		return false
	end
	if g.handsFull(player) then
		return "Your hands are full! Bring your loot home first."
	end
	return nil
end

local function zoneAt(at: Vector3): any
	for id, z in zones do
		if math.abs(at.X - z.Center.X) <= z.HalfX and math.abs(at.Z - z.Center.Z) <= z.HalfZ and math.abs(at.Y - z.Center.Y) < 60 then
			return z
		end
	end
	return nil
end

----------------------------------------------------------------------
-- Session
----------------------------------------------------------------------
local function setPhase(player: Player, s: Session, phase: string, seconds: number)
	s.Phase = phase
	s.Next = g.now() + seconds
	player:SetAttribute("FishingPhase", phase)
end

local function stop(player: Player)
	sessions[player] = nil
	player:SetAttribute("Fishing", nil)
	player:SetAttribute("FishingPhase", nil)
end

local function lose(player: Player, why: string)
	stop(player)
	send(player, { Phase = "Lost", Text = why })
end

-- the clouds under one spot get empty after a while: a short walk along the edge fixes it
local function isEmptySpot(player: Player, at: Vector3): boolean
	local spot = spots[player]
	if not spot or (spot.At - at).Magnitude > C.SpotRadius then
		spots[player] = { At = at, Count = 0 }
		return false
	end
	return spot.Count >= C.SpotCatches
end

local function cast(player: Player, forced: string?): boolean
	local t = g.now()
	if sessions[player] or t - (lastCast[player] or -math.huge) < CAST_GAP then
		return false
	end
	lastCast[player] = t
	local char, hum, root = g.parts(player)
	local save = saveOf(player)
	if not char or not hum or not root or not save then
		return false
	end
	local why = refusal(player, char, hum)
	if why ~= nil then
		if why then
			g.nag(player, why :: string)
		end
		return false
	end
	local at = root.Position
	local zone = zoneAt(at)
	local float = zone and Plan.Spot(zone, at)
	if not zone or not float then
		g.nag(player, "Stand at the edge of an island to fish.")
		return false
	end
	if g.call("MapService", "CanEnter", player, zone.Id) == false then
		return false
	end
	local map = workspace:FindFirstChild("Map")
	if map and Plan.Blocked(map, float) then
		g.nag(player, "Something is in the way here. Walk a bit along the edge.")
		return false
	end
	hum:UnequipTools()

	local rod, level = Plan.Rod(save.Rod)
	local wait = (C.WaitMin + (C.WaitMax - C.WaitMin) * math.random()) * rod.Wait
	local empty = isEmptySpot(player, at)
	if empty then
		wait *= C.SpotSlow
	end
	local out = Plan.Edge(zone, at)
	local s: Session = {
		Phase = "Wait", Char = char, At = at, Zone = zone, Out = out, Float = float, Rod = rod,
		Catch = Plan.ById[forced or ""] or Plan.Pick(zone.Id, rod.Luck, math.random()),
		CastAt = t, Next = 0, Rounds = {}, Round = 1, Start = 0, Misses = 0, LastTap = 0,
	}
	sessions[player] = s
	shown[player] = nil
	player:SetAttribute("FishingCatch", nil)
	player:SetAttribute("FishingRod", level)
	player:SetAttribute("Fishing", float)
	setPhase(player, s, "Wait", if forced then 0.6 else wait)
	send(player, { Phase = "Wait", Empty = empty })
	Sounds.PlayAt("FishCast", root.Position)
	return true
end

local function pickCrate(zoneId: string): string
	local pool = C.Crates[zoneId] or Config.BiomeCrates[zoneId] or Config.BiomeCrates.hub
	local ids, sum = {}, 0
	for id, w in pool do
		table.insert(ids, id)
		sum += w
	end
	table.sort(ids)
	local r = math.random() * sum
	for _, id in ids do
		r -= pool[id]
		if r <= 0 then
			return id
		end
	end
	return ids[1]
end

local function caught(player: Player, s: Session)
	stop(player)
	local save, data = saveOf(player)
	if not save then
		return
	end
	local catch = s.Catch
	local zone = s.Zone.Id
	local kg = Plan.Weigh(catch, math.random())
	local tier = C.Tiers[catch.Tier]

	-- the book
	local entry = save.Log[catch.Id]
	local isNew = type(entry) ~= "table"
	if isNew then
		entry = { N = 0, Kg = 0 }
		save.Log[catch.Id] = entry
	end
	entry.N = (tonumber(entry.N) or 0) + 1
	local record = not isNew and kg > (tonumber(entry.Kg) or 0)
	entry.Kg = math.max(tonumber(entry.Kg) or 0, kg)
	if type(data.Stats) == "table" then
		data.Stats.CloudCatches = (tonumber(data.Stats.CloudCatches) or 0) + 1
	end
	local spot = spots[player]
	if spot then
		spot.Count += 1
	end

	g.call("AquariumService", "OnCatch", player, catch.Id, isNew)

	-- the prize
	local crateName: string? = nil
	if catch.Tier == "Crate" then
		local id = pickCrate(zone)
		local model = g.call("CrateService", "SpawnMapCrate", id, s.At - s.Out * 9 - Vector3.new(0, 2.5, 0), { FromSky = true, Owner = player, OwnerSeconds = C.OwnerSeconds })
		if model then
			model:SetAttribute("NoDrones", true)
			crateName = Config.Crates[id].Name
		end
	end
	local cash = 0
	if not crateName then
		cash = Plan.Pay(catch, kg, zone, tonumber(g.call("InfluencerService", "GetIncomePerSecond", player)) or 0)
		g.call("DataService", "AddCash", player, cash)
	end
	g.call("LevelService", "AddXP", player, tier.Fame + (if isNew then C.NewFame else 0), "cloudfishing")

	-- a full page
	local page = Plan.PageOf[zone]
	local pageDone = false
	if not save.Pages[zone] and Plan.Found(save.Log, page) >= #page.Catches then
		save.Pages[zone] = true
		pageDone = true
		-- waits in the Missions tab until claimed
		g.call("MissionService", "AddPending", player, "Fishing book: " .. page.Name, { Kind = "Crate", CrateId = C.PageCrates[zone] }, "CloudFishing")
		g.notify(player, page.Name .. " page complete! A crate waits in Missions!", GOLD)
	end
	if catch.Tier == "Legendary" then
		g.call("NewsService", "Report", "fish", player, { i = catch.Name })
	end
	g.call("DataService", "QueuePush", player)

	player:SetAttribute("FishingCatch", catch.Id .. ";" .. kg)
	shown[player] = g.now() + SHOW
	send(player, { Phase = "Caught", Id = catch.Id, Kg = kg, Cash = cash, Crate = crateName, New = isNew, Record = record, Page = pageDone })
	Sounds.PlayAt("FishSplash", s.Float)
end

local function sendReel(player: Player, s: Session)
	send(player, { Phase = "Reel", Tier = s.Catch.Tier, Rounds = s.Rounds, Round = s.Round, Start = s.Start, Misses = s.Misses, EndsAt = s.Next })
end

local function tap(player: Player, claimed: any)
	local s = sessions[player]
	if not s then
		return
	end
	local t = g.now()
	if s.Phase == "Wait" then
		if t - s.CastAt >= EARLY then -- reeled in with nothing on the hook
			stop(player)
			send(player, { Phase = "Idle" })
		end
	elseif s.Phase == "Bite" then
		s.Rounds = Plan.Rounds(s.Catch.Tier, s.Rod.Width, math.random)
		s.Start = t + Plan.RoundPause
		setPhase(player, s, "Reel", C.ReelSeconds)
		sendReel(player, s)
	elseif s.Phase == "Reel" then
		if type(claimed) ~= "number" or claimed ~= claimed then
			return
		end
		local at = math.clamp(claimed, t - C.Slack, t)
		if at < s.Start or at - s.LastTap < Plan.TapGap then
			return
		end
		s.LastTap = at
		if Plan.Hit(s.Rounds[s.Round], at - s.Start) then
			if s.Round >= #s.Rounds then
				caught(player, s)
				return
			end
			s.Round += 1
			s.Start = at + Plan.RoundPause
		else
			s.Misses += 1
			if s.Misses >= C.Misses then
				lose(player, "It got away! Tap when the marker is on the green field.")
				return
			end
		end
		sendReel(player, s)
	end
end

local function stepPlayer(player: Player, s: Session, t: number)
	local char, hum, root = g.parts(player)
	if not char or not hum or not root or char ~= s.Char then
		stop(player)
		send(player, { Phase = "Idle" })
		return
	end
	local why = refusal(player, char, hum)
	if why ~= nil or char:FindFirstChildOfClass("Tool") or (root.Position - s.At).Magnitude > C.MoveLimit then
		stop(player)
		send(player, { Phase = "Idle" })
		return
	end
	if t < s.Next then
		return
	end
	if s.Phase == "Wait" then
		setPhase(player, s, "Bite", C.BiteSeconds + C.Slack)
		send(player, { Phase = "Bite", EndsAt = t + C.BiteSeconds })
		Sounds.PlayAt("FishBite", s.Float)
	elseif s.Phase == "Bite" then
		lose(player, "Too slow! It took the bait and left.")
	elseif t >= s.Next + C.Slack then
		lose(player, "The line snapped! It was too tired of waiting.")
	end
end

local function step()
	local t = g.now()
	for player, s in table.clone(sessions) do
		stepPlayer(player, s, t)
	end
	for player, till in table.clone(shown) do
		if t >= till then
			shown[player] = nil
			player:SetAttribute("FishingCatch", nil)
		end
	end
end

local function buyRod(player: Player, level: any)
	local save = saveOf(player)
	local rod = type(level) == "number" and C.Rods[level]
	if not save or not rod or level <= save.Rod then
		return
	end
	-- a better rod changes the odds, so it counts as paying for something random
	local policy = Registry.PaidPolicyService
	local allowed, no = false, "Not ready yet, try again in a moment."
	if policy then
		allowed, no = policy.CanSpendOnRandom(player)
	end
	if not allowed then
		g.notify(player, no or "Rods are not available on this account.", RED)
		return
	end
	if g.call("DataService", "SpendCash", player, rod.Price) ~= true then
		g.notify(player, "Not enough cash for the " .. rod.Name .. "!", RED)
		return
	end
	save.Rod = level
	g.notify(player, "New rod: " .. rod.Name .. "!", GOLD)
	g.call("DataService", "QueuePush", player)
end

-- tests/cloud_fishing_test
CloudFishingService._step = step
CloudFishingService._act = function(player: Player, action: any, arg: any)
	if action == "Cast" then
		cast(player)
	elseif action == "Tap" then
		tap(player, arg)
	elseif action == "Stop" then
		if sessions[player] then
			stop(player)
			send(player, { Phase = "Idle" })
		end
	elseif action == "BuyRod" then
		buyRod(player, arg)
	end
end
CloudFishingService._sessions = sessions

function CloudFishingService.ForceBite(a: any, b: any): boolean
	local player: Player = if a == CloudFishingService then b else a
	local char, hum, root = g.parts(player)
	if not char or not hum or not root or not zones.hub then
		return false
	end
	stop(player)
	lastCast[player] = nil
	local zone = zoneAt(root.Position)
	if hum.SeatPart or not zone or not Plan.Spot(zone, root.Position) then
		hum.Sit = false
		zone = zones.hub
		char:PivotTo(Plan.HutStand(zone))
		root.AssemblyLinearVelocity = Vector3.zero
	end
	local page = Plan.PageOf[zone.Id]
	return cast(player, page.Catches[#page.Catches].Id)
end

-- where the TELEPORT TO HUT button of the fishing book lands (HomeService)
function CloudFishingService.GetHutStand(): CFrame?
	return if zones.hub then Plan.HutStand(zones.hub, math.random(-6, 6)) else nil
end

function CloudFishingService:Init()
	if not C.Enabled then
		return
	end
	for _, z in g.call("MapService", "GetZones") or {} do
		if Plan.PageOf[z.Id] then
			zones[z.Id] = z
		end
	end
	Remotes.Event("FishAction").OnServerEvent:Connect(function(player: Player, action: any, arg: any)
		local ok, err = pcall(CloudFishingService._act, player, action, arg)
		if not ok then
			warn("[CloudFishingService] " .. tostring(err))
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		sessions[player] = nil
		lastCast[player] = nil
		spots[player] = nil
		shown[player] = nil
	end)
end

function CloudFishingService:Start()
	while C.Enabled do
		task.wait(TICK)
		local ok, err = pcall(step)
		if not ok then
			warn("[CloudFishingService] step: " .. tostring(err))
		end
	end
end

return CloudFishingService
