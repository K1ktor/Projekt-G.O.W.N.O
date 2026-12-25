-- SandstormService: the Neon Desert mini-game. Every few minutes a sandstorm rolls over the island and
-- uncovers buried treasure; players look for it with a hot/cold compass and dig it up.
--
-- Warning (Plan.Warn s) -> Storm (Plan.Cross s, mounds appear one by one behind the cloud) -> Hunt (Plan.Hunt s)
--   -> the sand covers what is left -> pause. It ends early once everything is dug up.
-- A mound belongs to whoever finishes holding E first. What is inside is rolled at that moment: cash, or a crate
--   that pops out right there and is carried home like any other map crate. One mound per storm is the
--   Pharaoh's Chest: a better crate + cash.
-- Numbers and rules: Shared/SandstormPlan. The usual crate spawns of the island are untouched.
--
-- State for clients: ReplicatedStorage.SandstormState (Configuration) attributes, times are
--   workspace:GetServerTimeNow(): Phase "Idle"|"Warning"|"Storm"|"Hunt", StormAt, EndsAt, NextAt (Idle), Dir (1/-1 =
--   wind along +X/-X), Center, HalfX, HalfZ, Total, Left (mounds not dug yet, also the still buried ones).
--   One child Configuration per uncovered mound: Position (ground), Royal, Dug (set right before removal).
-- API: ForceStart(warningSeconds?) -> boolean (dev console: 0 = at once)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local Plan = require(ReplicatedStorage.Shared.SandstormPlan)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sounds = require(ReplicatedStorage.Shared.Sounds)

local SandstormService = {}

local TICK = 0.25
local SAND = Color3.fromRGB(255, 190, 90)
local GOLD = Color3.fromRGB(255, 215, 60)
local GREEN = Color3.fromRGB(90, 230, 110)

type Mound = {
	Position: Vector3,
	Royal: boolean,
	RevealAt: number,
	Part: Part?, -- nil = still under the sand
	Info: Configuration?,
}

local zone: any = nil
local state: Configuration
local folder: Folder
local mounds: { Mound } = {}
local phase = "Idle"
local stormAt, endsAt = 0, 0
local nextAt = math.huge -- when the next warning starts
local lastKnock: { [Player]: number } = {}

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
		warn(("[SandstormService] %s.%s: %s"):format(svcName, fnName, tostring(res)))
		return nil
	end
	return res
end

local function now(): number
	return workspace:GetServerTimeNow()
end

local function notify(player: Player, text: string, color: Color3?)
	Remotes.Event("Notify"):FireClient(player, text, color or SAND, 5)
end

local function canEnter(player: Player): boolean
	return call("MapService", "CanEnter", player, zone.Id) == true
end

-- only players who can get to the desert hear about it
local function notifyEligible(text: string, color: Color3?)
	for _, player in Players:GetPlayers() do
		if canEnter(player) then
			notify(player, text, color)
		end
	end
end

local function rootOf(player: Player): (Humanoid?, BasePart?)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not hum or hum.Health <= 0 or not root or not root:IsA("BasePart") then
		return nil, nil
	end
	return hum, root
end

local function onIsland(player: Player): boolean
	local _, root = rootOf(player)
	local here = root and call("MapService", "GetZoneAt", root.Position)
	return here ~= nil and here.Id == zone.Id
end

local function setPhase(name: string)
	phase = name
	state:SetAttribute("StormAt", stormAt)
	state:SetAttribute("EndsAt", endsAt)
	state:SetAttribute("NextAt", nextAt)
	state:SetAttribute("Total", #mounds)
	state:SetAttribute("Left", #mounds)
	state:SetAttribute("Phase", name)
end

----------------------------------------------------------------------
-- Where treasure can lie: bare sand of the island with room around it
----------------------------------------------------------------------
local function pickSpots(count: number): { Vector3 }
	local ignore: { Instance } = {}
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(ignore, p.Character)
		end
	end
	for _, name in { "Vehicles", "MapCrates" } do
		local f = workspace:FindFirstChild(name)
		if f then
			table.insert(ignore, f)
		end
	end
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.FilterDescendantsInstances = ignore
	local boxParams = OverlapParams.new()
	boxParams.FilterType = Enum.RaycastFilterType.Exclude
	boxParams.FilterDescendantsInstances = ignore
	boxParams.MaxParts = 1

	-- a crate that pops out next to a regular one would be moved away by CrateService
	local crateSpawns = {}
	for _, p in call("MapService", "GetCrateSpawnPoints") or {} do
		if math.abs(p.X - zone.Center.X) < zone.HalfX and math.abs(p.Z - zone.Center.Z) < zone.HalfZ then
			table.insert(crateSpawns, p)
		end
	end
	local function near(list: { Vector3 }, p: Vector3, dist: number): boolean
		for _, q in list do
			if (Vector3.new(q.X, p.Y, q.Z) - p).Magnitude < dist then
				return true
			end
		end
		return false
	end

	local spots: { Vector3 } = {}
	local hx, hz = zone.HalfX - Plan.EdgeMargin, zone.HalfZ - Plan.EdgeMargin
	for try = 1, 600 do
		if #spots >= count then
			break
		end
		local from = zone.Center + Vector3.new((math.random() * 2 - 1) * hx, 100, (math.random() * 2 - 1) * hz)
		local spacing = Plan.Spacing * (if try > 400 then 0.5 else 1)
		local ground = Vector3.new(from.X, zone.Center.Y, from.Z)
		if near(spots, ground, spacing) or near(crateSpawns, ground, 26) then
			continue
		end
		local hit = workspace:Raycast(from, Vector3.new(0, -110, 0), rayParams)
		if not hit or hit.Material ~= Enum.Material.Sand or math.abs(hit.Position.Y - zone.Center.Y) > 0.3 then
			continue
		end
		if #workspace:GetPartBoundsInBox(CFrame.new(hit.Position + Vector3.new(0, 4, 0)), Vector3.new(14, 7, 14), boxParams) == 0 then
			table.insert(spots, hit.Position)
		end
	end
	return spots
end

----------------------------------------------------------------------
-- Mounds
----------------------------------------------------------------------
local function removeMound(m: Mound, dug: boolean)
	if m.Info then
		m.Info:SetAttribute("Dug", dug)
		m.Info:Destroy()
	end
	if m.Part then
		m.Part:Destroy()
	end
	local i = table.find(mounds, m)
	if i then
		table.remove(mounds, i)
	end
	state:SetAttribute("Left", #mounds)
end

local function finish()
	for _, m in table.clone(mounds) do
		removeMound(m, false)
	end
	nextAt = now() + math.random(Plan.PauseMin, Plan.PauseMax)
	setPhase("Idle")
end

-- why this player can't dig right now; "" = no message needed
local function refusal(player: Player, m: Mound): string?
	local hum, root = rootOf(player)
	if not hum or not root or (root.Position - m.Position).Magnitude > Plan.Reach + 8 then
		return ""
	end
	if hum.Sit then
		return "Get out of your car to dig!"
	end
	local hold = if m.Royal then Plan.RoyalHold else Plan.Hold
	if call("CombatService", "IsKnocked", player) == true or now() - (lastKnock[player] or -math.huge) < hold then
		return "You got knocked, dig again!"
	end
	if player:GetAttribute("InDomainClash") == true then
		return "Not right now!"
	end
	if not canEnter(player) then
		return ("You need level %d for this island!"):format(zone.MinLevel)
	end
	return nil
end

local function onDig(player: Player, m: Mound)
	if not table.find(mounds, m) then
		return
	end
	local why = refusal(player, m)
	if why then
		if why ~= "" then
			notify(player, "🏜️ " .. why)
		end
		return
	end
	if not call("DataService", "Get", player) then
		return
	end
	removeMound(m, true)

	local income = tonumber(call("InfluencerService", "GetIncomePerSecond", player)) or 0
	local crateId, cash = Plan.Roll(m.Royal, income, math.random(), math.random())
	local def = if m.Royal then Plan.Rewards.Royal else Plan.Rewards.Mound
	if crateId and not call("CrateService", "SpawnMapCrate", crateId, m.Position, true) then
		crateId = nil
		cash = math.max(cash, def.CashMin, math.floor(income * def.CashSeconds))
	end
	local found = {}
	if cash > 0 then
		call("DataService", "AddCash", player, cash)
		table.insert(found, "$" .. Config.FormatNumber(cash))
	end
	if crateId then
		table.insert(found, Config.Crates[crateId].Name)
	end
	call("LevelService", "AddXP", player, def.Fame, "sandstorm")

	Sounds.PlayAt(if m.Royal then "WinLegendary" else "StealGrab", m.Position)
	if cash > 0 then
		Sounds.PlayAt("Coins", m.Position)
	end
	local text = table.concat(found, " + ")
	notify(player, ("%s You dug up %s! +%d Fame"):format(if m.Royal then "👑" else "🏜️", text, def.Fame), GREEN)
	if m.Royal then
		for _, other in Players:GetPlayers() do
			if other ~= player and canEnter(other) then
				notify(other, ("👑 %s dug up the PHARAOH'S CHEST: %s!"):format(player.DisplayName, text), GOLD)
			end
		end
	end
	if #mounds == 0 then
		notifyEligible("🏜️ All desert treasure has been found! Wait for the next sandstorm.")
		if phase == "Hunt" then
			finish()
		end
	end
end

local function reveal(m: Mound)
	local p = Instance.new("Part")
	p.Name = "SandstormMound"
	p.Size = Vector3.new(4, 4, 4)
	p.Position = m.Position + Vector3.new(0, 2.5, 0)
	p.Transparency = 1
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "SandstormPrompt"
	prompt.ActionText = "Dig"
	prompt.ObjectText = if m.Royal then "Pharaoh's Chest" else "Buried treasure"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = if m.Royal then Plan.RoyalHold else Plan.Hold
	prompt.MaxActivationDistance = Plan.Reach
	prompt.RequiresLineOfSight = false
	prompt.Parent = p
	prompt.Triggered:Connect(function(player: Player)
		onDig(player, m)
	end)
	m.Part = p
	p.Parent = folder

	local info = Instance.new("Configuration")
	info.Name = "Mound"
	info:SetAttribute("Position", m.Position)
	info:SetAttribute("Royal", m.Royal)
	m.Info = info
	info.Parent = state
end

----------------------------------------------------------------------
-- Phases
----------------------------------------------------------------------
local function startWarning(seconds: number)
	stormAt = now() + seconds
	endsAt = stormAt + Plan.Cross + Plan.Hunt
	state:SetAttribute("Dir", if math.random() < 0.5 then 1 else -1)
	setPhase("Warning")
	if seconds < 1 then
		return
	end
	notifyEligible(("🌪️ A SANDSTORM hits the %s in %d seconds! It uncovers buried treasure, get there and dig it up!"):format(zone.Name, math.floor(seconds)))
end

local function startStorm()
	local here = 0
	for _, player in Players:GetPlayers() do
		if onIsland(player) then
			here += 1
		end
	end
	local dir = state:GetAttribute("Dir")
	mounds = {}
	for i, spot in pickSpots(Plan.MoundCount(here) + 1) do
		table.insert(mounds, {
			Position = spot,
			Royal = i == 1,
			RevealAt = stormAt + Plan.RevealAt((spot.X - zone.Center.X) * dir, zone.HalfX),
		})
	end
	if #mounds == 0 then
		warn("[SandstormService] no free sand for treasure")
	end
	setPhase("Storm")
end

local function startHunt()
	setPhase("Hunt")
	if #mounds == 0 then
		finish()
		return
	end
	for _, player in Players:GetPlayers() do
		if onIsland(player) then
			notify(player, ("🧭 The storm is gone! %d treasures left, follow the compass over your head!"):format(#mounds), GOLD)
		end
	end
end

local function step()
	local t = now()
	if phase == "Idle" then
		if t < nextAt then
			return
		end
		for _, player in Players:GetPlayers() do
			if canEnter(player) then
				startWarning(Plan.Warn)
				return
			end
		end
		return -- nobody can get there: wait for somebody who can
	end
	if phase == "Warning" and t >= stormAt then
		startStorm()
	end
	if phase == "Storm" then
		for _, m in mounds do
			if not m.Part and t >= m.RevealAt then
				reveal(m)
			end
		end
		if t >= stormAt + Plan.Cross then
			startHunt()
		end
	elseif phase == "Hunt" and t >= endsAt then
		notifyEligible("🏜️ The sand covered the desert treasure again. See you after the next storm!")
		finish()
	end
end
SandstormService._step = step -- for tests/sandstorm_test
SandstormService._pickSpots = pickSpots

----------------------------------------------------------------------
-- API + lifecycle
----------------------------------------------------------------------
-- a new storm after the given seconds (0 = at once), whatever is going on now
function SandstormService.ForceStart(a: any, b: any): boolean
	local seconds = if a == SandstormService then b else a
	if not zone then
		return false
	end
	finish()
	startWarning(math.max(0, tonumber(seconds) or 6))
	return true
end

function SandstormService:Init()
	state = Instance.new("Configuration")
	state.Name = "SandstormState"
	state:SetAttribute("Phase", "Idle")
	state:SetAttribute("Dir", 1)
	state.Parent = ReplicatedStorage
	folder = Instance.new("Folder")
	folder.Name = "SandstormTreasure"
	folder.Parent = workspace
	Players.PlayerRemoving:Connect(function(player)
		lastKnock[player] = nil
	end)
end

function SandstormService:Start()
	for _, z in call("MapService", "GetZones") or {} do
		if z.Id == Plan.ZoneId then
			zone = z
		end
	end
	if not zone then
		warn("[SandstormService] no desert island on this map")
		return
	end
	state:SetAttribute("Center", zone.Center)
	state:SetAttribute("HalfX", zone.HalfX)
	state:SetAttribute("HalfZ", zone.HalfZ)
	Registry.CombatService.PlayerKnocked:Connect(function(player: Player)
		lastKnock[player] = now()
	end)
	if not Plan.Enabled then
		zone = nil
		return
	end
	nextAt = now() + Plan.FirstAfter
	setPhase("Idle")
	while true do
		task.wait(TICK)
		local ok, err = pcall(step)
		if not ok then
			warn("[SandstormService] step: " .. tostring(err))
		end
	end
end

return SandstormService
