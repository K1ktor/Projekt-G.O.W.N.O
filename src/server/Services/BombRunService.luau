-- BombRunService: the Underburn mini-game. Take a lit bomb at the forge, run between the fire jets and throw it at
-- the vault before the fuse is gone. Enough bombs = the vault bursts open and everybody who hit it gets a prize for
-- their own number of bombs; it closes again after RestSeconds.
--
-- The fire is a pure function of server time (Plan.Gap), so server and clients always agree and nothing is sent.
-- Fire or an empty fuse = boom: back to the forge, knocked over. Leaving the path or teleporting puts the bomb out.
-- Geometry and rules: Shared/BombRunPlan, numbers: Config.BombRun, the course: IslandDecor/UnderburnDecor.
--
-- State for clients: ReplicatedStorage.BombRunState (Configuration) attributes: Phase "Sealed"|"Open", EndsAt (Open:
--   when it closes, server time), Health, MaxHealth, Center.
-- Player attribute CarryingBomb = server time when it blows up (nobody can hit you, no cars, see SpecialArea).
-- Remote BombBoom(at, kind "Vault"|"Burst"|"Oops") to everybody on the island.
-- API: ForceReset() (dev console: vault closed, full health)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local IslandGame = require(script.Parent.Parent.IslandGame)
local Config = require(ReplicatedStorage.Shared.Config)
local Plan = require(ReplicatedStorage.Shared.BombRunPlan)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sounds = require(ReplicatedStorage.Shared.Sounds)

local BombRunService = {}

local C = Config.BombRun
local TICK = 0.1
local JUMP = 25 -- studs in one tick: that was a teleport, not running
local BURN_COOLDOWN = 1.5
local GREEN = Color3.fromRGB(90, 230, 110)
local ORANGE = Color3.fromRGB(255, 160, 50)
local RED = Color3.fromRGB(255, 80, 80)

local g = IslandGame.new("BombRunService", "💣", ORANGE)

type Run = { EndsAt: number, At: Vector3, Model: Model? }

local state: Configuration
local setStart: (string) -> ()
local setVault: (string) -> ()
local door: Model? = nil
local doorAt: CFrame
local runs: { [Player]: Run } = {}
local hits: { [Player]: number } = {}
local burntAt: { [Player]: number } = {}
local phase, phaseEnds = "Sealed", 0
local health, maxHealth = C.Base, C.Base

local function boom(at: Vector3, kind: string)
	for _, player in Players:GetPlayers() do
		local _, _, root = g.parts(player)
		if root and g.onIsland(root.Position) then
			Remotes.Event("BombBoom"):FireClient(player, at, kind)
		end
	end
end

----------------------------------------------------------------------
-- Vault
----------------------------------------------------------------------
local function publish()
	state:SetAttribute("Health", health)
	state:SetAttribute("MaxHealth", maxHealth)
end

local function boards()
	if phase == "Sealed" then
		setStart("💣 TAKE A BOMB, RUN TO THE VAULT!\nGREEN = SAFE, FIRE = BOOM")
		setVault(("BLOW ME UP!  💣 x%d"):format(health))
	else
		local left = math.max(0, math.ceil(phaseEnds - g.now()))
		setStart(("🏦 THE VAULT IS OPEN!\nNEXT BOMBS IN %d:%02d"):format(left // 60, left % 60))
		setVault("💰 OPEN! 💰")
	end
end

local function seal()
	phase, phaseEnds = "Sealed", 0
	maxHealth = Plan.Health(math.max(1, #g.visitors()))
	health = maxHealth
	hits = {}
	publish()
	state:SetAttribute("EndsAt", 0)
	state:SetAttribute("Phase", phase)
	if door then
		door:PivotTo(doorAt)
	end
end

local function putOut(player: Player)
	local run = runs[player]
	runs[player] = nil
	if run and run.Model then
		run.Model:Destroy()
	end
	if player:GetAttribute("CarryingBomb") then
		player:SetAttribute("CarryingBomb", nil)
	end
end

local function burst()
	phase = "Open"
	phaseEnds = g.now() + C.RestSeconds
	state:SetAttribute("EndsAt", phaseEnds)
	state:SetAttribute("Phase", phase)
	if door then -- (cylinder: X is its axis) the door lies in front of the vault, a bit to the side
		door:PivotTo(CFrame.new(g.zone.Center + Plan.Vault + Vector3.new(58, 2, -34)) * CFrame.Angles(0, 0, math.rad(90)))
	end
	for player in table.clone(runs) do
		putOut(player)
		g.notify(player, "The vault is already open!", GREEN)
	end
	boom(g.zone.Center + Plan.Vault + Vector3.new(0, 18, -4), "Burst")
	local list = {}
	for player, count in hits do
		table.insert(list, { Player = player, Count = count })
	end
	for i, e in list do
		local a = math.pi * (1 + i / (#list + 1))
		local at = g.zone.Center + Plan.Vault + Vector3.new(math.cos(a) * 24, 0, math.sin(a) * 20 - 6)
		local got = g.prize(e.Player, Plan.Prize(e.Count), e.Count, at, C.FamePerBomb, "bombrun", C.OwnerSeconds)
		g.notify(e.Player, ("The vault is open! For you: %s"):format(got), GREEN)
	end
	hits = {}
end

----------------------------------------------------------------------
-- Bombs
----------------------------------------------------------------------
local function buildBomb(root: BasePart, char: Model): Model
	local model = Instance.new("Model")
	model.Name = "LitBomb"
	local function ball(size: number, offset: Vector3, color: Color3, material: Enum.Material): Part
		local p = Instance.new("Part")
		p.Shape = Enum.PartType.Ball
		p.Size = Vector3.one * size
		p.Color = color
		p.Material = material
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.Massless = true
		p.CastShadow = false
		p.CFrame = root.CFrame * CFrame.new(offset)
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = root
		weld.Part1 = p
		weld.Parent = p
		p.Parent = model
		return p
	end
	ball(4, Vector3.new(0, 5, 0), Color3.fromRGB(24, 20, 28), Enum.Material.SmoothPlastic)
	ball(1.4, Vector3.new(0, 7, 0), Color3.fromRGB(110, 108, 120), Enum.Material.Metal)
	local spark = ball(1.1, Vector3.new(0.5, 8, 0), Color3.fromRGB(255, 200, 70), Enum.Material.Neon)
	local sparks = Instance.new("Sparkles")
	sparks.SparkleColor = Color3.fromRGB(255, 190, 60)
	sparks.Parent = spark
	model.Parent = char
	return model
end

local function refusal(player: Player): string?
	local _, hum, root = g.parts(player)
	if not hum or not root or (root.Position - (g.zone.Center + Plan.Forge)).Magnitude > 24 or runs[player] then
		return ""
	end
	if g.call("CombatService", "IsKnocked", player) == true then
		return ""
	end
	if phase ~= "Sealed" then
		return ("The vault is open! New bombs in %d s."):format(math.max(1, math.ceil(phaseEnds - g.now())))
	end
	if hum.SeatPart then
		return "Get out of the car first!"
	end
	if g.handsFull(player) then
		return "Your hands are full! Bring your loot home first."
	end
	if player:GetAttribute("InDomainClash") == true then
		return "Not right now!"
	end
	if not g.mayPlay(player) then
		return ("You need level %d for this island!"):format(g.zone.MinLevel)
	end
	return nil
end

local function take(player: Player)
	local why = refusal(player)
	if why then
		if why ~= "" then
			g.notify(player, why)
		end
		return
	end
	local char, _, root = g.parts(player)
	local endsAt = g.now() + C.Fuse
	runs[player] = { EndsAt = endsAt, At = (root :: BasePart).Position, Model = buildBomb(root :: BasePart, char :: Model) }
	player:SetAttribute("CarryingBomb", endsAt)
	Sounds.PlayAt("FuseLit", g.zone.Center + Plan.Forge)
end

-- burnt or too slow: back to the forge
local function oops(player: Player, char: Model, root: BasePart, text: string)
	putOut(player)
	burntAt[player] = g.now()
	boom(root.Position, "Oops")
	char:PivotTo(CFrame.new(g.zone.Center + Plan.Forge + Vector3.new(0, 4, -12)) * CFrame.Angles(0, math.rad(180), 0))
	root.AssemblyLinearVelocity = Vector3.zero
	g.call("CombatService", "Knock", player, nil, C.KnockDamage)
	g.notify(player, text, RED)
end

local function throw(player: Player)
	putOut(player)
	hits[player] = (hits[player] or 0) + 1
	health -= 1
	publish()
	if health <= 0 then
		burst()
		return
	end
	boom(g.zone.Center + Plan.Vault + Vector3.new(0, 18, -4), "Vault")
	g.notify(player, ("BOOM! Your hits: %d. The vault needs %d more!"):format(hits[player], health), GREEN)
end

local function stepPlayer(player: Player, t: number)
	local char, hum, root = g.parts(player)
	local run = runs[player]
	if not char or not hum or not root then
		putOut(player)
		return
	end
	local pos = root.Position
	local at = pos - g.zone.Center
	if not run then
		-- the fire is hot for everybody on foot
		if not hum.SeatPart and at.Y > -5 and Plan.Hit(at, t) and t - (burntAt[player] or 0) > BURN_COOLDOWN and g.onIsland(pos) then
			oops(player, char, root, "Ouch, fire! Green plates are safe.")
		end
		return
	end
	if (pos - run.At).Magnitude > JUMP or not g.onIsland(pos) or hum.SeatPart then
		putOut(player)
		g.notify(player, "The bomb went out! Take a new one.", RED)
		return
	end
	run.At = pos
	if Plan.OffPath(at) then
		putOut(player)
		g.notify(player, "The bomb went out! Stay on the path between the walls.", RED)
	elseif Plan.Hit(at, t) then
		oops(player, char, root, "BOOM! Fire got your bomb. Step only on green plates!")
	elseif t >= run.EndsAt then
		oops(player, char, root, "BOOM! Too slow, the fuse is gone.")
	elseif at.Z > Plan.PathTo - 6 and Vector3.new(at.X - Plan.Vault.X, 0, at.Z - Plan.Vault.Z).Magnitude < Plan.Reach then
		throw(player)
	end
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------
local lastSeen = 0
local function step()
	local t = g.now()
	local visitors = #g.visitors()
	if phase == "Open" and t >= phaseEnds then
		seal()
	elseif phase == "Sealed" then
		-- nobody has hit it yet: it fits the number of players; a vault left alone repairs itself
		if visitors > 0 then
			lastSeen = t
		end
		if (health == maxHealth and Plan.Health(math.max(1, visitors)) ~= maxHealth) or (health < maxHealth and t - lastSeen > 20) then
			seal()
		end
	end
	for _, player in Players:GetPlayers() do
		stepPlayer(player, t)
	end
	boards()
end
BombRunService._step = step -- for tests/bomb_run_test

function BombRunService.ForceReset(): boolean
	if not g.zone then
		return false
	end
	seal()
	return true
end

function BombRunService:Init()
	if not C.Enabled or not g.find(C.ZoneId) then
		return
	end
	setStart, setVault = g.board("BombBoard"), g.board("VaultBoard")
	local map = workspace:FindFirstChild("Map")
	door = map and map:FindFirstChild("VaultDoor", true) :: any
	if door then
		doorAt = door:GetPivot()
	end
	local crate = map and map:FindFirstChild("BombForge", true)
	if not crate then
		crate = Instance.new("Part") -- the decor module failed: the game still works
		crate.Name = "BombForge"
		crate.Anchored = true
		crate.Size = Vector3.new(12, 4, 9)
		crate.Position = g.zone.Center + Plan.Forge + Vector3.new(0, 2, 0)
		crate.Parent = workspace
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "TakeBombPrompt"
	prompt.ObjectText = "Bomb"
	prompt.ActionText = "Take it and RUN"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0.25
	prompt.MaxActivationDistance = 16
	prompt.RequiresLineOfSight = false
	prompt.Parent = crate
	prompt.Triggered:Connect(take)
	state = Instance.new("Configuration")
	state.Name = "BombRunState"
	state:SetAttribute("Center", g.zone.Center)
	seal()
	state.Parent = ReplicatedStorage
	Players.PlayerRemoving:Connect(function(player)
		putOut(player)
		hits[player] = nil
		burntAt[player] = nil
	end)
end

function BombRunService:Start()
	while g.zone do
		task.wait(TICK)
		local ok, err = pcall(step)
		if not ok then
			warn("[BombRunService] step: " .. tostring(err))
		end
	end
end

return BombRunService
