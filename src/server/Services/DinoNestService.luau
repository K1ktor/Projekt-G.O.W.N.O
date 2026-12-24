-- DinoNestService: the Dino Jungle mini-game. A T-Rex sleeps around its nest; sneak in, take an egg and get out.
--
-- The rex runs in a loop while anybody is on the island: Sleep (walk) -> Stir (last chance to stop) -> Look (eyes open).
--   Whoever moves in the den during Look (after Grace) is thrown out, and an egg on their back goes back to the nest.
--   Standing still is safe, also with an egg and also while holding E at one.
-- An egg is not loot yet: it hatches into a normal map crate (reserved for the thief for OwnerSeconds) when they
--   leave the den. Every other way out (death, BASE button, knocked by a player) puts it back.
-- Geometry and rules: Shared/DinoNestPlan, numbers: Config.DinoNest, the den: IslandDecor/DinoJungleDecor.
--
-- State for clients: ReplicatedStorage.DinoNestState (Configuration) attributes: Phase "Sleep"|"Stir"|"Look",
--   PhaseEndsAt (server time), Center, Eggs (ready ones), Golden (bool: is the golden egg in the nest).
-- Player attributes: InDinoNest (true inside the den), CarryingDinoEgg (egg name).
-- Remote: DinoNestCaught(at) to everybody close enough to see it.
-- API: ForceReset() (dev console: all eggs are back)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local Plan = require(ReplicatedStorage.Shared.DinoNestPlan)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sounds = require(ReplicatedStorage.Shared.Sounds)

local DinoNestService = {}

local C = Config.DinoNest
local TICK = 0.1
local JUMP = 25 -- studs in one tick: that was a teleport, not running
local ORANGE = Color3.fromRGB(255, 170, 60)
local GOLD = Color3.fromRGB(255, 215, 60)
local GREEN = Color3.fromRGB(90, 230, 110)
local RED = Color3.fromRGB(255, 90, 90)
local SHELL = Color3.fromRGB(240, 232, 205)
local SPOTS = Color3.fromRGB(110, 170, 80)

type Egg = {
	Def: any, -- entry of Config.DinoNest.Eggs
	Position: Vector3, -- bottom of the egg in the nest
	ReadyAt: number, -- server time
	Model: Model?,
	Thief: Player?,
}
type Visit = { At: Vector3, Anchor: Vector3? }

local zone: any = nil
local state: Configuration
local folder: Folder
local eggs: { Egg } = {}
local visits: { [Player]: Visit } = {}
local phase, phaseAt, phaseEnds = "Sleep", 0, 0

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
		warn(("[DinoNestService] %s.%s: %s"):format(svcName, fnName, tostring(res)))
		return nil
	end
	return res
end

local function now(): number
	return workspace:GetServerTimeNow()
end

local function notify(player: Player, text: string, color: Color3?)
	Remotes.Event("Notify"):FireClient(player, "🦖 " .. text, color or ORANGE, 4)
end

local function parts(player: Player): (Model?, Humanoid?, BasePart?)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not char or not hum or hum.Health <= 0 or not root or not root:IsA("BasePart") then
		return nil, nil, nil
	end
	return char, hum, root
end

local function onIsland(at: Vector3): boolean
	local d = at - zone.Center
	return math.abs(d.X) < zone.HalfX and math.abs(d.Z) < zone.HalfZ and math.abs(d.Y) < 150
end

local function eggOf(player: Player): Egg?
	for _, egg in eggs do
		if egg.Thief == player then
			return egg
		end
	end
	return nil
end

----------------------------------------------------------------------
-- Eggs
----------------------------------------------------------------------
local function buildEgg(golden: boolean): Model
	local model = Instance.new("Model")
	model.Name = if golden then "GoldenDinoEgg" else "DinoEgg"
	local function ball(name: string, size: Vector3, offset: Vector3, color: Color3, material: Enum.Material): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.Color = color
		p.Material = material
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.Massless = true
		p.CastShadow = name == "Shell"
		p.CFrame = CFrame.new(offset)
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
		p.Parent = model
		return p
	end
	local shell = ball("Shell", Vector3.new(4, 5.4, 4), Vector3.zero, if golden then GOLD else SHELL, if golden then Enum.Material.Foil else Enum.Material.SmoothPlastic)
	for i, o in { Vector3.new(1.5, 0.9, -0.9), Vector3.new(-1.4, -0.4, -1.2), Vector3.new(0.3, 1.9, 0.9), Vector3.new(-0.9, 0.6, 1.6), Vector3.new(1.2, -1.1, 1.3) } do
		ball("Spot", Vector3.one * (1.1 + i % 3 * 0.25), o, if golden then Color3.fromRGB(255, 245, 180) else SPOTS, if golden then Enum.Material.Neon else Enum.Material.SmoothPlastic)
	end
	if golden then
		local light = Instance.new("PointLight")
		light.Color = GOLD
		light.Range = 18
		light.Brightness = 2
		light.Parent = shell
	end
	model.PrimaryPart = shell
	return model
end

local function publishEggs()
	local ready, golden = 0, false
	for _, egg in eggs do
		if egg.Model and not egg.Thief then
			ready += 1
			golden = golden or egg.Def.Golden == true
		end
	end
	state:SetAttribute("Eggs", ready)
	state:SetAttribute("Golden", golden)
end

local function dropModel(egg: Egg)
	if egg.Model then
		egg.Model:Destroy()
		egg.Model = nil
	end
end

local onGrab: (Player, Egg) -> ()

local function layEgg(egg: Egg)
	dropModel(egg)
	local model = buildEgg(egg.Def.Golden == true)
	model:PivotTo(CFrame.new(egg.Position + Vector3.new(0, 2.5, 0)))
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "DinoEggPrompt"
	prompt.ObjectText = egg.Def.Name
	prompt.ActionText = "Steal"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = C.HoldSeconds
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = model.PrimaryPart
	prompt.Triggered:Connect(function(player: Player)
		onGrab(player, egg)
	end)
	model.Parent = folder
	egg.Model = model
end

-- the thief lost it: back in the nest at once
local function returnEgg(egg: Egg)
	local thief = egg.Thief
	egg.Thief = nil
	if thief then
		thief:SetAttribute("CarryingDinoEgg", nil)
	end
	layEgg(egg)
	publishEggs()
end

local function putOnBack(egg: Egg, char: Model, root: BasePart)
	dropModel(egg)
	local model = buildEgg(egg.Def.Golden == true)
	local shell = model.PrimaryPart :: BasePart
	model:PivotTo(root.CFrame * CFrame.new(0, 1, 2.4))
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") then
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = if p == shell then root else shell
			weld.Part1 = p
			weld.Parent = p
			p.Anchored = false
		end
	end
	model.Parent = char
	egg.Model = model
end

-- why this player can't take an egg now; "" = no message needed
local function refusal(player: Player, egg: Egg): string?
	local char, hum, root = parts(player)
	if not char or not hum or not root or (root.Position - egg.Position).Magnitude > 20 then
		return ""
	end
	if call("CombatService", "IsKnocked", player) == true then
		return ""
	end
	if eggOf(player) then
		return "One egg at a time!"
	end
	if hum.SeatPart then
		return "Get out of the car first!"
	end
	if player:GetAttribute("CarryingInfluencer") ~= nil or player:GetAttribute("CarryingSwellCrate") ~= nil or call("CrateService", "IsCarryingOnFoot", player) == true then
		return "Your hands are full! Bring your loot home first."
	end
	if player:GetAttribute("InDomainClash") == true or not call("DataService", "Get", player) then
		return "Not right now!"
	end
	if call("MapService", "CanEnter", player, zone.Id) == false then
		return ("You need level %d for this island!"):format(zone.MinLevel)
	end
	return nil
end

function onGrab(player: Player, egg: Egg)
	if egg.Thief or not egg.Model then
		return
	end
	local why = refusal(player, egg)
	if why then
		if why ~= "" then
			notify(player, why)
		end
		return
	end
	local char, _, root = parts(player)
	egg.Thief = player
	player:SetAttribute("CarryingDinoEgg", egg.Def.Name)
	putOnBack(egg, char :: Model, root :: BasePart)
	publishEggs()
	Sounds.PlayAt("StealGrab", egg.Position)
	notify(player, ("You have the %s! Sneak out of the den, it hatches outside!"):format(egg.Def.Name), if egg.Def.Golden then GOLD else GREEN)
end

local function hatch(player: Player, egg: Egg)
	local def = egg.Def
	egg.Thief = nil
	egg.ReadyAt = now() + def.Respawn
	dropModel(egg)
	player:SetAttribute("CarryingDinoEgg", nil)
	publishEggs()

	local crateId = Plan.PickCrate(def.Crates, math.random())
	local at = zone.Center + Plan.Drop
	local crate = call("CrateService", "SpawnMapCrate", crateId, at, { FromSky = false, Owner = player, OwnerSeconds = C.OwnerSeconds })
	local got: string
	if crate then
		crate:SetAttribute("NoDrones", true)
		got = Config.Crates[crateId].Name
	else -- no room for a crate: never leave a thief with nothing
		local cash = math.max(5_000, math.floor((tonumber(call("InfluencerService", "GetIncomePerSecond", player)) or 0) * 120))
		call("DataService", "AddCash", player, cash)
		got = "$" .. Config.FormatNumber(cash)
	end
	call("LevelService", "AddXP", player, def.Fame, "dinonest")
	Sounds.PlayAt(if def.Golden then "WinLegendary" else "CrateReady", at)
	notify(player, ("The %s hatched: %s! +%d Fame"):format(def.Name, got, def.Fame), if def.Golden then GOLD else GREEN)
	if def.Golden then
		for _, other in Players:GetPlayers() do
			if other ~= player and call("MapService", "CanEnter", other, zone.Id) == true then
				notify(other, ("%s stole the GOLDEN EGG from the T-Rex: %s!"):format(player.DisplayName, got), GOLD)
			end
		end
	end
end

----------------------------------------------------------------------
-- The rex
----------------------------------------------------------------------
local function setPhase(name: string, seconds: number)
	phase = name
	phaseAt = now()
	phaseEnds = phaseAt + seconds
	state:SetAttribute("PhaseEndsAt", phaseEnds)
	state:SetAttribute("Phase", name)
	for _, visit in visits do
		visit.Anchor = nil
	end
end

local function nextPhase()
	if phase == "Sleep" then
		setPhase("Stir", C.StirSeconds)
	elseif phase == "Stir" then
		setPhase("Look", Plan.LookSeconds(math.random()))
	else
		setPhase("Sleep", Plan.SleepSeconds(math.random()))
	end
end

local function caught(player: Player, char: Model, root: BasePart)
	local egg = eggOf(player)
	if egg then
		returnEgg(egg)
	end
	local at = root.Position
	char:PivotTo(CFrame.new(zone.Center + Plan.Exit) * CFrame.Angles(0, math.rad(180), 0))
	root.AssemblyLinearVelocity = Vector3.zero
	call("CombatService", "Knock", player, nil, if egg then C.KnockDamage else nil)
	notify(player, if egg then "It saw you! The egg is back in the nest." else "It saw you! Don't move while its eyes are open.", RED)
	for _, other in Players:GetPlayers() do
		local _, _, r = parts(other)
		if r and onIsland(r.Position) then
			Remotes.Event("DinoNestCaught"):FireClient(other, at)
		end
	end
end

local function leave(player: Player)
	visits[player] = nil
	if player:GetAttribute("InDinoNest") then
		player:SetAttribute("InDinoNest", nil)
	end
end

local function stepPlayer(player: Player)
	local char, hum, root = parts(player)
	local egg = eggOf(player)
	local visit = visits[player]
	if not char or not hum or not root then
		if egg then
			returnEgg(egg)
		end
		leave(player)
		return
	end
	local pos = root.Position
	local jumped = visit ~= nil and (pos - visit.At).Magnitude > JUMP
	local knocked = call("CombatService", "IsKnocked", player) == true
	if egg and (jumped or knocked or hum.SeatPart ~= nil or player:GetAttribute("InDomainClash") == true) then
		returnEgg(egg)
		notify(player, "You lost the egg! It is back in the nest.", RED)
		egg = nil
	end
	if not Plan.InDen(zone.Center, pos) then
		leave(player)
		if egg then
			hatch(player, egg)
		end
		return
	end
	if not visit then
		visit = { At = pos }
		visits[player] = visit
		player:SetAttribute("InDinoNest", true)
	end
	local v = visit :: Visit
	v.At = pos
	if phase ~= "Look" or now() < phaseAt + C.Grace then
		return
	end
	-- being knocked over by somebody is not moving
	if not v.Anchor or knocked then
		v.Anchor = pos
	elseif Plan.Moved(v.Anchor, pos) then
		caught(player, char, root)
		leave(player)
	end
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------
local function step()
	local t = now()
	local audience = false
	for _, player in Players:GetPlayers() do
		local _, _, root = parts(player)
		if root and onIsland(root.Position) then
			audience = true
			break
		end
	end
	if audience and t >= phaseEnds then
		nextPhase()
	elseif not audience and phase ~= "Sleep" then
		setPhase("Sleep", C.SleepMin)
	end
	for _, player in Players:GetPlayers() do
		stepPlayer(player)
	end
	for _, egg in eggs do
		if not egg.Model and t >= egg.ReadyAt then
			layEgg(egg)
			publishEggs()
			if egg.Def.Golden then
				for _, player in Players:GetPlayers() do
					local _, _, root = parts(player)
					if root and onIsland(root.Position) then
						notify(player, "A GOLDEN EGG is in the T-Rex nest!", GOLD)
					end
				end
			end
		end
	end
end
DinoNestService._step = step -- for tests/dino_nest_test

function DinoNestService.ForceReset(): boolean
	if not zone then
		return false
	end
	for _, egg in eggs do
		if not egg.Thief then
			egg.ReadyAt = 0
			layEgg(egg)
		end
	end
	publishEggs()
	return true
end

function DinoNestService:Init()
	if not C.Enabled then
		return
	end
	for _, z in call("MapService", "GetZones") or {} do
		if z.Id == C.ZoneId then
			zone = z
		end
	end
	if not zone then
		warn("[DinoNestService] no '" .. C.ZoneId .. "' island in MapService")
		return
	end
	state = Instance.new("Configuration")
	state.Name = "DinoNestState"
	state:SetAttribute("Center", zone.Center)
	folder = Instance.new("Folder")
	folder.Name = "DinoEggs"
	folder.Parent = workspace
	for _, def in C.Eggs do
		for _, spot in def.Spots do
			local egg: Egg = { Def = def, Position = zone.Center + Plan.EggSpots[spot] + Vector3.new(0, Plan.NestHeight, 0), ReadyAt = 0 }
			table.insert(eggs, egg)
			layEgg(egg)
		end
	end
	publishEggs()
	setPhase("Sleep", C.SleepMax)
	state.Parent = ReplicatedStorage
	Players.PlayerRemoving:Connect(function(player)
		local egg = eggOf(player)
		if egg then
			returnEgg(egg)
		end
		visits[player] = nil
	end)
end

function DinoNestService:Start()
	while zone do
		task.wait(TICK)
		local ok, err = pcall(step)
		if not ok then
			warn("[DinoNestService] step: " .. tostring(err))
		end
	end
end

return DinoNestService
