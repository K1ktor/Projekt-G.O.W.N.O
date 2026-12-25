-- SwellCrateService: the Swelling Crate. One per server: it appears on a random island and grows until
-- somebody takes it. Every stage turns it into a better crate (Config.SwellCrate.Ladders).
--
-- Growing: hold E to take it. The island is drawn among those at least one online player may enter, more
--   often the ones open to more players.
-- Carried: it stops growing. The carrier walks slower the bigger it is, can't use a car or the BASE button
--   and has to reach their own plot, where it opens at once. Getting knocked, dying, leaving, falling off
--   the map or any teleport drops it where they last stood.
-- Dropped: anybody can pick it up. Ignored for DroppedReturn seconds (or dropped inside somebody's
--   base) it goes back to its island and keeps growing.
--
-- State for clients: ReplicatedStorage.SwellCrateState (Configuration) attributes, times are
--   workspace:GetServerTimeNow(): Active, Phase "Growing"|"Carried"|"Dropped", CrateId, NextCrateId (nil = MAX),
--   Stage, Count, StageAt, NextAt, Frac (progress in the stage when it was taken), Position (on the ground),
--   CarrierUserId, ZoneName, MinLevel. The model is drawn by each client (UI/SwellCrate).
-- Player attributes: CarryingSwellCrate = Vector3 (spawn of their own plot, nil = not carrying),
--   SwellCrateLocked = true when the crate's island is above their level.
-- API: ForceSpawn(position?, speed?) -> boolean, GetCarrier() -> Player?
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local SwellPlan = require(ReplicatedStorage.Shared.SwellPlan)

local SwellCrateService = {}

local S = Config.SwellCrate
local TICK = 0.2
local TELEPORT_DIST = 60 -- studs in one tick: no walk or fling is that fast
local PINK = Color3.fromRGB(255, 90, 200)
local ORANGE = Color3.fromRGB(255, 170, 60)
local GREEN = Color3.fromRGB(90, 230, 110)

type Crate = {
	Phase: string,
	Ladder: { string },
	Zone: any,
	Home: Vector3, -- where it grows
	Position: Vector3,
	Stage: number,
	StageAt: number,
	NextAt: number?, -- nil = MAX or not growing right now
	Frac: number, -- stage progress frozen while it isn't growing
	Speed: number, -- growth speed, 1 except in the dev console
	Carrier: Player?,
	CarriedAt: number,
	DroppedAt: number,
	LastRoot: Vector3?,
}

local crate: Crate? = nil
local nextSpawnAt = math.huge
local lastKnock: { [Player]: number } = {}
local state: Configuration
local part: Part? = nil
local prompt: ProximityPrompt? = nil

----------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------
local function call(svcName: string, fnName: string, ...: any): any
	local svc = Registry[svcName]
	local fn = svc and svc[fnName]
	if type(fn) ~= "function" then
		return nil
	end
	local ok, res = pcall(fn, svc, ...)
	if not ok then
		warn(("[SwellCrateService] %s.%s: %s"):format(svcName, fnName, tostring(res)))
		return nil
	end
	return res
end

local function now(): number
	return workspace:GetServerTimeNow()
end

local function notify(player: Player, text: string, color: Color3?)
	Remotes.Event("Notify"):FireClient(player, text, color or ORANGE, 4)
end

local function notifyAll(text: string, color: Color3?)
	Remotes.Event("Notify"):FireAllClients(text, color or PINK, 5, true)
end

local function parts(player: Player): (Humanoid?, BasePart?)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not hum or hum.Health <= 0 or not root or not root:IsA("BasePart") then
		return nil, nil
	end
	return hum, root
end

-- ground right under a point, nil over the void
local function groundBelow(pos: Vector3): Vector3?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = {}
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(ignore, p.Character)
		end
	end
	local vehicles = workspace:FindFirstChild("Vehicles")
	if vehicles then
		table.insert(ignore, vehicles)
	end
	params.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(pos + Vector3.new(0, 2, 0), Vector3.new(0, -14, 0), params)
	return hit and hit.Position
end

local function ejectFromSeat(hum: Humanoid)
	local weld = hum.SeatPart and hum.SeatPart:FindFirstChild("SeatWeld")
	if weld then
		weld:Destroy()
	end
	if hum.Sit then
		hum.Sit = false
		hum.Jump = true
	end
end

local function crateId(c: Crate): string
	return c.Ladder[c.Stage]
end

local function crateName(c: Crate): string
	local def = Config.Crates[crateId(c)]
	return if def then def.Name else crateId(c)
end

local function progress(c: Crate): number
	return SwellPlan.Progress(c.Stage, #c.Ladder, c.Frac)
end

----------------------------------------------------------------------
-- State + prompt
----------------------------------------------------------------------
local function publish()
	local c = crate
	if not c then
		state:SetAttribute("Active", false)
		if part then
			part:Destroy()
			part = nil
			prompt = nil
		end
		return
	end
	for key, value in
		{
			Phase = c.Phase,
			CrateId = crateId(c),
			Stage = c.Stage,
			Count = #c.Ladder,
			StageAt = c.StageAt,
			NextAt = c.NextAt or 0,
			Frac = c.Frac,
			Position = c.Position,
			CarrierUserId = if c.Carrier then c.Carrier.UserId else 0,
			ZoneName = c.Zone.Name,
			MinLevel = c.Zone.MinLevel,
		} :: { [string]: any }
	do
		state:SetAttribute(key, value)
	end
	state:SetAttribute("NextCrateId", c.Ladder[c.Stage + 1])
	state:SetAttribute("Active", true)

	if part and prompt then
		local p = progress(c)
		part.Position = c.Position + Vector3.new(0, 3, 0)
		prompt.Enabled = c.Phase == "Growing" or (c.Phase == "Dropped" and now() - c.DroppedAt >= S.DropLock)
		prompt.HoldDuration = if c.Phase == "Dropped" then S.DroppedHold else SwellPlan.HoldSeconds(p)
		prompt.MaxActivationDistance = if c.Phase == "Dropped" then 12 else 8 + SwellPlan.Size(p) / 2
		prompt.ObjectText = crateName(c)
	end
end

local function updateLocked()
	for _, player in Players:GetPlayers() do
		local locked = crate ~= nil and call("MapService", "CanEnter", player, crate.Zone.Id) == false
		player:SetAttribute("SwellCrateLocked", if locked then true else nil)
	end
end

local function startStage(c: Crate, frac: number)
	c.Frac = frac
	local seconds = SwellPlan.StageSeconds(c.Stage, #c.Ladder)
	if seconds then
		seconds /= c.Speed
		c.StageAt = now() - seconds * frac
		c.NextAt = c.StageAt + seconds
	else
		c.StageAt = now()
		c.NextAt = nil
		c.Frac = 0
	end
end

----------------------------------------------------------------------
-- Carrying
----------------------------------------------------------------------
local function releaseCarrier(c: Crate)
	local player = c.Carrier
	c.Carrier = nil
	c.LastRoot = nil
	if not player then
		return
	end
	player:SetAttribute("CarryingSwellCrate", nil)
	local hum = parts(player)
	if hum then
		hum.WalkSpeed = Config.Game.NormalWalkSpeed + (tonumber(call("PlotService", "GetSpeedBonus", player)) or 0)
	end
end

local function goHome(c: Crate)
	releaseCarrier(c)
	c.Phase = "Growing"
	c.Position = c.Home
	startStage(c, c.Frac)
	publish()
	notifyAll(("🎁 The Swelling Crate is back on %s and growing again!"):format(c.Zone.Name))
end

local function drop(c: Crate)
	local player = c.Carrier
	releaseCarrier(c)
	if call("PlotService", "GetPlotAt", c.Position) then
		goHome(c) -- a locked base would keep everybody else out
		return
	end
	if player then
		notifyAll(("💥 %s dropped the %s! Grab it!"):format(player.DisplayName, crateName(c)), ORANGE)
	end
	c.Phase = "Dropped"
	c.DroppedAt = now()
	Sounds.PlayAt("LootDrop", c.Position)
	publish()
end

local function finish(respawnAfter: number)
	local c = crate
	if c then
		releaseCarrier(c)
	end
	crate = nil
	nextSpawnAt = now() + respawnAfter
	publish()
	updateLocked()
end

local function deliver(c: Crate, player: Player)
	local id, name = crateId(c), crateName(c)
	-- opens on the spot: no unboxing pad or timer for the one everybody fought over
	if not call("CrateService", "OpenCrate", player, id, true) then
		notify(player, "Crate opening failed, the Swelling Crate went back to its island.")
		goHome(c)
		return
	end
	Sounds.PlayAt("CrateDeliver", c.Position)
	finish(math.random(S.RespawnMin, S.RespawnMax))
	notifyAll(("🏆 %s brought the %s home!"):format(player.DisplayName, name), GREEN)
end

-- why this player can't take it right now; "" = no message needed
local function refusal(c: Crate, player: Player, root: BasePart): string?
	if c.Phase == "Carried" or (c.Phase == "Dropped" and now() - c.DroppedAt < S.DropLock) then
		return ""
	end
	local reach = SwellPlan.Size(progress(c)) / 2 + 20
	if (root.Position - c.Position).Magnitude > reach then
		return ""
	end
	-- a knock while holding E breaks the grab
	local hold = if c.Phase == "Dropped" then S.DroppedHold else SwellPlan.HoldSeconds(progress(c))
	if call("CombatService", "IsKnocked", player) == true or now() - (lastKnock[player] or -math.huge) < hold then
		return "You got knocked, hold it again!"
	end
	if player:GetAttribute("CarryingInfluencer") ~= nil then
		return "Your hands are full! Bring the stolen influencer home first."
	end
	if player:GetAttribute("InDomainClash") == true or player:GetAttribute("InViralRun") then
		return "Not right now!"
	end
	local zone = call("MapService", "GetZoneAt", c.Position)
	if zone and call("MapService", "CanEnter", player, zone.Id) == false then
		return ("You need level %d for this island!"):format(zone.MinLevel)
	end
	return nil
end

local function onGrab(player: Player)
	local c = crate
	local hum, root = parts(player)
	if not c or not hum or not root then
		return
	end
	local why = refusal(c, player, root)
	if why then
		if why ~= "" then
			notify(player, "🎁 " .. why)
		end
		return
	end
	local base = call("PlotService", "GetSpawnCFrame", player)
	if not base or not call("DataService", "Get", player) then
		notify(player, "🎁 You need your own base first!")
		return
	end

	if c.Phase == "Growing" then
		c.Frac = if c.NextAt then math.clamp((now() - c.StageAt) / (c.NextAt - c.StageAt), 0, 1) else 0
	end
	c.NextAt = nil
	c.Phase = "Carried"
	c.Carrier = player
	c.CarriedAt = now()
	c.LastRoot = root.Position
	c.Position = groundBelow(root.Position) or c.Position
	player:SetAttribute("CarryingSwellCrate", base.Position)
	ejectFromSeat(hum)
	call("MountService", "Dismount", player) -- first: a rider's client keeps setting the speed
	hum.WalkSpeed = math.min(hum.WalkSpeed, SwellPlan.CarrySpeed(progress(c)))
	Sounds.PlayAt("CargoLoad", root.Position)
	publish()
	notify(player, ("🎁 You got the %s! Carry it to your base, everybody can see you!"):format(crateName(c)), GREEN)
	for _, other in Players:GetPlayers() do
		if other ~= player then
			notify(other, ("🎁 %s took the %s! Knock them down and it's yours!"):format(player.DisplayName, crateName(c)), PINK)
		end
	end
end

local function stepCarried(c: Crate)
	local player = c.Carrier :: Player
	local hum, root = parts(player)
	if player.Parent ~= Players or not hum or not root then
		drop(c)
		return
	end
	local last = c.LastRoot
	if last and (root.Position - last).Magnitude > TELEPORT_DIST then
		drop(c)
		return
	end
	c.LastRoot = root.Position
	if now() - c.CarriedAt > S.CarryTimeout then
		notify(player, "🎁 Too slow! The Swelling Crate ran away.")
		goHome(c)
		return
	end
	if hum.Sit then
		ejectFromSeat(hum)
	end
	hum.WalkSpeed = math.min(hum.WalkSpeed, SwellPlan.CarrySpeed(progress(c)))
	local ground = groundBelow(root.Position)
	if ground then
		c.Position = ground
		state:SetAttribute("Position", ground)
	end
	if call("PlotService", "IsInPlot", player, root.Position) == true then
		deliver(c, player)
	end
end

----------------------------------------------------------------------
-- Spawning
----------------------------------------------------------------------
local function pickSpot(): (any, Vector3?)
	local byZone: { [string]: { Vector3 } } = {}
	for _, p in call("MapService", "GetCrateSpawnPoints") or {} do
		local zone = call("MapService", "GetZoneAt", p) -- nil on bridges
		if zone then
			byZone[zone.Id] = byZone[zone.Id] or {}
			table.insert(byZone[zone.Id], p)
		end
	end
	local options, total = {}, 0
	for _, zone in call("MapService", "GetZones") or {} do
		if SwellPlan.Ladder(zone.Id) and byZone[zone.Id] then
			local open = 0
			for _, player in Players:GetPlayers() do
				if call("MapService", "CanEnter", player, zone.Id) == true then
					open += 1
				end
			end
			if open > 0 then
				total += open
				table.insert(options, { Zone = zone, Upto = total })
			end
		end
	end
	if total == 0 then
		return nil, nil
	end
	local x = math.random(1, total)
	for _, o in options do
		if x <= o.Upto then
			local points = byZone[o.Zone.Id]
			return o.Zone, points[math.random(1, #points)]
		end
	end
	return nil, nil
end

local function spawnAt(zone: any, position: Vector3, speed: number)
	position = groundBelow(position) or position
	local c: Crate = {
		Phase = "Growing",
		Ladder = SwellPlan.Ladder(zone.Id) :: { string },
		Zone = zone,
		Home = position,
		Position = position,
		Stage = 1,
		StageAt = 0,
		NextAt = nil,
		Frac = 0,
		Speed = speed,
		Carrier = nil,
		CarriedAt = 0,
		DroppedAt = 0,
		LastRoot = nil,
	}
	startStage(c, 0)
	crate = c

	local p = Instance.new("Part")
	p.Name = "SwellCrate"
	p.Size = Vector3.new(4, 4, 4)
	p.Transparency = 1
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	local pr = Instance.new("ProximityPrompt")
	pr.Name = "SwellCratePrompt"
	pr.ActionText = "Take it"
	pr.KeyboardKeyCode = Enum.KeyCode.E
	pr.RequiresLineOfSight = false
	pr.Parent = p
	pr.Triggered:Connect(onGrab)
	part, prompt = p, pr
	publish()
	p.Parent = workspace
	updateLocked()
	Remotes.Event("Announce"):FireAllClients(
		("🎁 A SWELLING CRATE landed on %s! The longer it grows, the better the drop. Take it before someone else does!"):format(zone.Name),
		PINK
	)
end

local function trySpawn()
	local zone, position = pickSpot()
	if zone and position then
		spawnAt(zone, position, 1)
	else
		nextSpawnAt = now() + 10
	end
end

----------------------------------------------------------------------
-- Tick
----------------------------------------------------------------------
local lockedAt = 0
local function step()
	local c = crate
	if not c then
		if now() >= nextSpawnAt and #Players:GetPlayers() > 0 then
			trySpawn()
		end
		return
	end
	if now() - lockedAt > 3 then
		lockedAt = now()
		updateLocked()
	end
	if c.Phase == "Carried" then
		stepCarried(c)
	elseif c.Phase == "Dropped" then
		if now() - c.DroppedAt > S.DroppedReturn then
			goHome(c)
		elseif prompt and not prompt.Enabled and now() - c.DroppedAt >= S.DropLock then
			publish()
		end
	elseif c.NextAt and now() >= c.NextAt then
		c.Stage += 1
		startStage(c, 0)
		publish()
		Sounds.PlayAt("LevelUp", c.Position)
		if not c.NextAt then
			Remotes.Event("Announce"):FireAllClients(
				("🎁 The Swelling Crate on %s is at MAX SIZE: %s!"):format(c.Zone.Name, crateName(c)),
				PINK
			)
		end
	end
end
SwellCrateService._step = step -- for tests/swell_crate_test

----------------------------------------------------------------------
-- API + lifecycle
----------------------------------------------------------------------
-- dev console: replace the current crate with a new one right here
function SwellCrateService.ForceSpawn(a: any, b: any, c: any): boolean
	local position, speed = a, b
	if a == SwellCrateService then
		position, speed = b, c
	end
	local zone, spot = pickSpot()
	if typeof(position) == "Vector3" then
		local here = call("MapService", "GetZoneAt", position)
		if here and SwellPlan.Ladder(here.Id) and groundBelow(position) then
			zone, spot = here, position
		end
	end
	if not zone or not spot then
		return false
	end
	finish(0)
	spawnAt(zone, spot, math.clamp(tonumber(speed) or 1, 1, 100))
	return true
end

function SwellCrateService.GetCarrier(...: any): Player?
	return crate and crate.Carrier
end

function SwellCrateService:Init()
	state = Instance.new("Configuration")
	state.Name = "SwellCrateState"
	state:SetAttribute("Active", false)
	state.Parent = ReplicatedStorage

	Players.PlayerRemoving:Connect(function(player)
		if crate and crate.Carrier == player then
			drop(crate)
		end
		lastKnock[player] = nil
	end)
end

function SwellCrateService:Start()
	Registry.CombatService.PlayerKnocked:Connect(function(player: Player)
		lastKnock[player] = now()
		if crate and crate.Carrier == player then
			drop(crate)
		end
	end)
	if not S.Enabled then
		return
	end
	nextSpawnAt = now() + S.FirstAfter
	while true do
		task.wait(TICK)
		local ok, err = pcall(step)
		if not ok then
			warn("[SwellCrateService] step: " .. tostring(err))
		end
	end
end

return SwellCrateService
