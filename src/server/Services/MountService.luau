-- MountService: rideable mounts (Shared/Mounts). Who owns what, getting on and off, speed / jump / height of the rider,
-- and the wild potato. Drawing and the odd ways of moving are on the clients (client/Mounts.client).
--   * Remote "MountAction": ("Buy", id) | ("Ride", id) | ("Off").
--   * On a mount the character has the attributes Mount (id), MountSpeed, MountJump, MountWalk + MountFoot (speed
--     and jump on foot) and an invisible part "MountFeet" at the ground, so circles and crates still feel a step.
--   * One tick takes people off as soon as they are busy (mini-game, race, boss, scene, seat, loot or crate in the hands,
--     weapon out), hurt, or in somebody else's base.
--   * Wild potato: workspace.WildPotato (Configuration) with From, To, StartAt, Time, Dizzy; drawn by the clients.
-- API: Dismount(player, settle?) -> boolean: off now, for code that is about to freeze or move the character
--      (settle = put the body on the ground at once), IsRiding(player), ForceWild(player?) -> zone name (dev console).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(script.Parent.Parent.Registry)
local IslandGame = require(script.Parent.Parent.IslandGame)
local Config = require(ReplicatedStorage.Shared.Config)
local Plan = require(ReplicatedStorage.Shared.Mounts)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local SpecialArea = require(ReplicatedStorage.Shared.SpecialArea)

local MountService = {}

local W = Plan.Wild
local TICK = 0.1
local GOLD = Color3.fromRGB(255, 205, 90)
local BAD = Color3.fromRGB(255, 170, 60)
local g = IslandGame.new("MountService", "🐴", GOLD)

type Ride = { Def: Plan.Mount, Char: Model, Hum: Humanoid, Speed: number, Jump: number, Hip: number, Feet: Part, Pos: Vector3, Health: number }
local rides: { [Player]: Ride } = {}
local restUntil: { [Player]: number } = {}
local actedAt: { [Player]: number } = {}

type Wild = { Info: Configuration, Zone: any, Spots: { Vector3 }, From: Vector3, To: Vector3, StartAt: number, Time: number, Runs: number, Dizzy: boolean, EndsAt: number }
local wild: Wild? = nil
local nextWildAt = math.huge

-- data.Mounts, repaired in place (nil until the save is loaded)
local function saveOf(player: Player): (any, any)
	local data = g.call("DataService", "Get", player)
	if type(data) ~= "table" then
		return nil, nil
	end
	if type(data.Mounts) ~= "table" then
		data.Mounts = {}
	end
	if type(data.Mounts.Owned) ~= "table" then
		data.Mounts.Owned = {}
	end
	return data.Mounts, data
end

local function grant(player: Player, id: string): boolean
	local save = saveOf(player)
	if not save or save.Owned[id] then
		return false
	end
	save.Owned[id] = true
	save.Last = id
	g.call("DataService", "QueuePush", player)
	return true
end

----------------------------------------------------------------------
-- On and off
----------------------------------------------------------------------
-- why somebody can't ride now (nil = free to ride)
local function refusal(player: Player, char: Model, hum: Humanoid, root: BasePart): string?
	if hum.SeatPart or hum.Sit then
		return "Get out of your seat first!"
	elseif player:GetAttribute("CarryingInfluencer") or g.call("CrateService", "IsCarryingOnFoot", player) == true then
		return "You need both hands for your loot. No riding!"
	elseif SpecialArea(char) or root.Anchored then
		return "Not right now!"
	end
	for _, name in Plan.BusyCharacter do
		if char:GetAttribute(name) then
			return "Not right now!"
		end
	end
	for _, name in Plan.Busy do
		if player:GetAttribute(name) then
			return "Finish what you're doing first!"
		end
	end
	local plots = Registry.PlotService
	local _, owner = plots.GetPlotAt(root.Position)
	if owner and owner ~= player and not plots.IsHome(player, root.Position) then
		return "No animals in other people's bases!"
	end
	return nil
end

-- what the player has on foot
local function onFoot(player: Player): (number, number)
	local walk, jump = Registry.PlotService.GetSpeedBonus(player)
	return Config.Game.NormalWalkSpeed + walk, 50 + jump
end

local function setPace(player: Player, r: Ride)
	local walk, jump = onFoot(player)
	r.Speed, r.Jump = Plan.Speed(r.Def, walk), Plan.JumpPower(r.Def, jump)
	r.Char:SetAttribute("MountWalk", walk)
	r.Char:SetAttribute("MountFoot", jump)
	r.Char:SetAttribute("MountSpeed", r.Speed)
	r.Char:SetAttribute("MountJump", r.Jump)
	r.Hum.WalkSpeed = r.Speed
	r.Hum.UseJumpPower = true
	r.Hum.JumpPower = r.Jump
	-- the property is a 32-bit float: remember what it really became, to see later if somebody else changed it
	r.Speed, r.Jump = r.Hum.WalkSpeed, r.Hum.JumpPower
end

local function off(player: Player, settle: boolean?): boolean
	local r = rides[player]
	if not r then
		return false
	end
	rides[player] = nil
	restUntil[player] = math.max(restUntil[player] or 0, os.clock() + Plan.Rest)
	r.Feet:Destroy()
	if not r.Hum.Parent then
		return true
	end
	r.Char:SetAttribute("Mount", nil) -- first: the rider's client stops steering before its speed changes
	local walk, jump = onFoot(player)
	if r.Hum.WalkSpeed == r.Speed then -- otherwise somebody else (loot, crown, a run) has set it meanwhile
		r.Hum.WalkSpeed = walk
	end
	if r.Hum.JumpPower == r.Jump then
		r.Hum.JumpPower = jump
	end
	r.Hum.HipHeight = r.Hip
	local root = r.Char:FindFirstChild("HumanoidRootPart")
	if r.Def.Lift > 0 and root and root:IsA("BasePart") and (settle or root.Anchored) then
		r.Char:PivotTo(r.Char:GetPivot() - Vector3.new(0, r.Def.Lift, 0))
	end
	return true
end

local function on(player: Player, id: string)
	local def = Plan.ById[id]
	local save, data = saveOf(player)
	local char, hum, root = g.parts(player)
	if not def or not save or not char or not hum or not root then
		return
	elseif not Plan.Owns(data, id) then
		g.notify(player, "You don't have " .. def.Name .. " yet!", BAD)
		return
	end
	local old = rides[player]
	if old and old.Def == def then
		return
	end
	local wait = (restUntil[player] or 0) - os.clock()
	local why = refusal(player, char, hum, root)
	if why or (wait > 0 and not old) then
		g.nag(player, why or (if wait > Plan.Rest then "Ouch! Give it a few seconds." else "One moment!"), BAD)
		return
	end
	off(player)
	g.call("DisguiseService", "Drop", player) -- a plant on a chicken fools nobody
	hum:UnequipTools()

	local stand = (if hum.RigType == Enum.HumanoidRigType.R6 then 2 else hum.HipHeight) + root.Size.Y / 2
	local feet = Instance.new("Part")
	feet.Name = "MountFeet"
	feet.Size = Vector3.new(1.6, 1, 1.6)
	feet.Transparency = 1
	feet.CanCollide = false
	feet.CanQuery = false
	feet.CastShadow = false
	feet.Massless = true
	feet.CFrame = root.CFrame * CFrame.new(0, 0.6 - stand - def.Lift, 0)
	local weld = Instance.new("WeldConstraint")
	weld.Part0, weld.Part1 = root, feet
	weld.Parent = feet
	feet.Parent = char

	local r: Ride = { Def = def, Char = char, Hum = hum, Speed = 0, Jump = 0, Hip = hum.HipHeight, Feet = feet, Pos = root.Position, Health = hum.Health }
	rides[player] = r
	setPace(player, r)
	hum.HipHeight = r.Hip + def.Lift
	char:SetAttribute("Mount", id) -- last: the numbers are there when the clients see it
	Sounds.PlayAt(def.Voice, root, { Pitch = def.Pitch })
	if save.Last ~= id then
		save.Last = id
		g.call("DataService", "QueuePush", player)
	end
end

function MountService.IsRiding(a: any, b: any): boolean
	return rides[if a == MountService then b else a] ~= nil
end

function MountService.Dismount(a: any, b: any, c: any): boolean
	if a == MountService then
		return off(b, c == true)
	end
	return off(a, b == true)
end

local function buy(player: Player, id: string)
	local def = Plan.ById[id]
	local save = saveOf(player)
	if not def or not def.Price or not save or save.Owned[id] then
		return
	end
	if g.call("DataService", "SpendCash", player, def.Price) ~= true then
		g.notify(player, ("You need $%s for %s!"):format(Config.FormatNumber(def.Price), def.Name), BAD)
		return
	end
	grant(player, id)
	g.notify(player, def.Name .. " is yours! Hop on!")
end

local function tickRider(player: Player, r: Ride, dt: number)
	local char, hum, root = g.parts(player)
	if char ~= r.Char or not char or not hum or not root then
		off(player)
		return
	end
	local hurt = hum.Health < r.Health - 0.5
	r.Health = hum.Health
	if hurt or char:GetAttribute("Knocked") then
		off(player)
		restUntil[player] = os.clock() + Plan.HitRest
		g.notify(player, "You fell off! " .. r.Def.Name .. " ran home.", BAD)
		return
	end
	local why = refusal(player, char, hum, root)
	if why or char:FindFirstChildOfClass("Tool") then
		off(player)
		if why and not hum.SeatPart and not SpecialArea(char) then
			g.nag(player, why, BAD)
		end
		return
	end
	if hum.WalkSpeed ~= r.Speed or hum.JumpPower ~= r.Jump then -- a new sprint upgrade, for example
		setPace(player, r)
	end
	local d = root.Position - r.Pos
	r.Pos = root.Position
	local way = Vector3.new(d.X, 0, d.Z).Magnitude
	if way > 90 * dt + 2 then -- a teleport
		return
	end
	local save, data = saveOf(player)
	if save then
		save.Meters = Plan.Meters(data) + way * Plan.MetersPerStud
		if save.Meters >= Plan.LlamaMeters and grant(player, "llama") then
			Sounds.PlayAt("WinRare", root.Position)
			g.notify(player, "5 km in the saddle! The Moonwalk Llama wants to join you!")
		end
	end
end

----------------------------------------------------------------------
-- The wild potato
----------------------------------------------------------------------
local function removeWild()
	if wild then
		wild.Info:Destroy()
		wild = nil
	end
	nextWildAt = g.now() + W.Interval
end

local function publish(w: Wild)
	w.Info:SetAttribute("From", w.From)
	w.Info:SetAttribute("To", w.To)
	w.Info:SetAttribute("Time", w.Time)
	w.Info:SetAttribute("Dizzy", w.Dizzy)
	w.Info:SetAttribute("StartAt", w.StartAt) -- last
end

local function dropWild(zone: any, spots: { Vector3 }, at: Vector3)
	removeWild()
	local info = Instance.new("Configuration")
	info.Name = W.Tag
	local w: Wild = { Info = info, Zone = zone, Spots = spots, From = at, To = at, StartAt = g.now(), Time = 0, Runs = 0, Dizzy = false, EndsAt = g.now() + W.Lifetime }
	wild = w
	publish(w)
	info.Parent = workspace
	for _, player in Players:GetPlayers() do
		local _, data = saveOf(player)
		if data and g.call("MapService", "CanEnter", player, zone.Id) == true then
			-- 5th: news about the world, new players don't get it
			Remotes.Event("Notify"):FireClient(player, ("🥔 A wild potato is running around on %s! Catch it!"):format(zone.Name), GOLD, 5, true)
		end
	end
end

-- islands with crate places somebody here can go to (more players = more likely); on = this zone only
local function pickIsland(on: string?): (any, { Vector3 })
	local spots: { [string]: { Vector3 } } = {}
	for _, p in g.call("MapService", "GetCrateSpawnPoints") or {} do
		local zone = g.call("MapService", "GetZoneAt", p) -- nil on bridges
		if zone then
			spots[zone.Id] = spots[zone.Id] or {}
			table.insert(spots[zone.Id], p)
		end
	end
	local tickets = {}
	for _, zone in g.call("MapService", "GetZones") or {} do
		if spots[zone.Id] and #spots[zone.Id] >= 3 and (on == nil or on == zone.Id) then
			for _, player in Players:GetPlayers() do
				if g.call("MapService", "CanEnter", player, zone.Id) == true then
					table.insert(tickets, zone)
				end
			end
		end
	end
	if #tickets == 0 then
		return nil, {}
	end
	local zone = tickets[math.random(#tickets)]
	return zone, spots[zone.Id]
end

local function caught(player: Player, at: Vector3)
	removeWild()
	Sounds.PlayAt("WinRare", at)
	if grant(player, "potato") then
		g.notify(player, "Caught! The Rolling Potato is yours. Hop on!")
		return
	end
	local income = tonumber(g.call("InfluencerService", "GetIncomePerSecond", player)) or 0
	local cash = math.max(W.CashMin, math.floor(income * W.CashSeconds))
	g.call("DataService", "AddCash", player, cash)
	g.call("DataService", "QueuePush", player)
	g.notify(player, ("Caught another one! It paid $%s to be let go."):format(Config.FormatNumber(cash)))
end

local function tickWild(now: number)
	local w = wild
	if not w then
		if now >= nextWildAt then
			local zone, spots = pickIsland(nil)
			if zone then
				dropWild(zone, spots, spots[math.random(#spots)])
			else
				nextWildAt = now + 15
			end
		end
		return
	elseif now >= w.EndsAt then
		removeWild()
		return
	end
	local a = if w.Time > 0 then math.clamp((now - w.StartAt) / w.Time, 0, 1) else 1
	local at = w.From:Lerp(w.To, a)
	local hunter, dist, pos = nil :: Player?, math.huge, Vector3.zero
	for _, player in Players:GetPlayers() do
		local char, hum, root = g.parts(player)
		-- on foot or on a mount; a car would be too easy
		if char and hum and root and not hum.SeatPart and not SpecialArea(char) and math.abs(root.Position.Y - at.Y) < 14 then
			local d = root.Position - at
			local flat = Vector3.new(d.X, 0, d.Z).Magnitude
			if flat < dist and g.call("MapService", "CanEnter", player, w.Zone.Id) == true and saveOf(player) then
				hunter, dist, pos = player, flat, root.Position
			end
		end
	end
	if not hunter then
		return
	end
	if dist <= W.Catch and (w.Dizzy or a < 1) then
		caught(hunter, at)
	elseif a >= 1 and not w.Dizzy and dist <= W.Scare then
		local to = if w.Runs < W.Runs then Plan.NextSpot(at, pos, w.Spots) else nil
		if to then
			w.Runs += 1
			w.From, w.To, w.StartAt, w.Time = at, to, now, (to - at).Magnitude / W.Speed
			Sounds.PlayAt("MountRumble", at)
		else
			w.Dizzy = true
		end
		publish(w)
	end
end

function MountService.ForceWild(a: any, b: any): string?
	local player: Player? = if a == MountService then b else a
	local zone, spots = nil, {}
	local root: BasePart? = nil
	if player then
		local _, _, r = g.parts(player)
		root = r
		local here = root and g.call("MapService", "GetZoneAt", root.Position)
		if here then
			zone, spots = pickIsland(here.Id)
		end
	end
	if not zone then
		zone, spots = pickIsland(nil)
	end
	if not zone then
		return nil
	end
	local at, best = spots[1], math.huge
	for _, p in spots do -- close, but not in the face
		local d = if root then (p - root.Position).Magnitude else 0
		if d > W.Scare + 4 and d < best then
			at, best = p, d
		end
	end
	dropWild(zone, spots, at)
	return zone.Name
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------
local function step(dt: number)
	for player, r in table.clone(rides) do
		tickRider(player, r, dt)
	end
	tickWild(g.now())
end
MountService._step = step

function MountService:Init()
	Remotes.Event("MountAction").OnServerEvent:Connect(function(player: Player, action: any, id: any)
		local now = os.clock()
		if now - (actedAt[player] or -math.huge) < 0.2 then
			return
		end
		actedAt[player] = now
		if action == "Off" then
			off(player)
		elseif action == "Ride" and type(id) == "string" then
			on(player, id)
		elseif action == "Buy" and type(id) == "string" then
			buy(player, id)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		rides[player], restUntil[player], actedAt[player] = nil, nil, nil
	end)
end

function MountService:Start()
	nextWildAt = g.now() + W.First
	local dt = TICK
	while true do
		local ok, err = pcall(step, dt)
		if not ok then
			warn("[MountService] step failed: " .. tostring(err))
		end
		dt = task.wait(TICK)
	end
end

return MountService
