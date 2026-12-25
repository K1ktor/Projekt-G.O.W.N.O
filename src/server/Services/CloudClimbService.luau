-- CloudClimbService: "Cloud Climb", the mini-game of the Cloud Kingdom. A spiral of vanishing clouds over
-- the void, off the west edge of the island, with a chest (Config.CloudClimb.Reward) on top.
--
-- The server builds what never changes (dock, checkpoint clouds, top with the chest), decides who is on
-- which stage and pays. The vanishing clouds exist only on clients (UI/CloudClimb): everybody has their
-- own, so there is no lag on them and nobody can ruin somebody else's jump.
--
-- Run: stepping on the dock starts it, each checkpoint cloud = next stage. A fall costs nothing but the
--   stage: back to its checkpoint. Everybody moves at the same speed here (the client sets it).
-- Chest: opens on the spot, then Cooldown seconds until the next one (saved in data.CloudClimb.ReadyAt).
--
-- Player attributes: InCloudClimb = stage 1..n, n + 1 = on top, nil = not climbing (also on the character
--   as `true`: CombatService, DomainClashService), CloudClimbFalls, CloudClimbStartAt (server time),
--   CloudClimbWalk / CloudClimbJump = normal speed + jump to restore, CloudChestReadyAt (unix time, 0 = ready).
-- Remote: CloudClimbLeave() from the LEAVE button.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Plan = require(ReplicatedStorage.Shared.CloudClimbPlan)

local CloudClimbService = {}

local C = Config.CloudClimb
local TICK = 0.1
local TOP = Plan.StageCount + 1
local FAR = 160 -- studs from the spiral's middle: left some other way (BASE button, rebirth, dev teleport)
local GOLD = Color3.fromRGB(255, 200, 60)
local WHITE = Color3.fromRGB(255, 255, 255)
local ORANGE = Color3.fromRGB(255, 170, 60)
local GREEN = Color3.fromRGB(90, 230, 110)

type Run = { Stage: number, StageAt: number, Falls: number, Char: Model }

local runs: { [Player]: Run } = {}
local notedAt: { [Player]: number } = {}
local origin: CFrame? = nil

local function call(svcName: string, fnName: string, ...: any): any
	local svc = Registry[svcName]
	local fn = svc and svc[fnName]
	if type(fn) ~= "function" then
		return nil
	end
	local ok, res = pcall(fn, svc, ...)
	if not ok then
		warn(("[CloudClimbService] %s.%s: %s"):format(svcName, fnName, tostring(res)))
		return nil
	end
	return res
end

local function getData(player: Player): any
	-- DataService.Get only takes `.` calls
	local ds = Registry.DataService
	return ds and ds.Get(player)
end

local function notify(player: Player, text: string, color: Color3?)
	Remotes.Event("Notify"):FireClient(player, text, color or ORANGE, 4)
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

local function readyAt(player: Player): number
	local data = getData(player)
	local saved = data and data.CloudClimb
	return if type(saved) == "table" then tonumber(saved.ReadyAt) or 0 else 0
end

----------------------------------------------------------------------
-- Runs
----------------------------------------------------------------------
local function endRun(player: Player)
	local run = runs[player]
	if not run then
		return
	end
	runs[player] = nil
	run.Char:SetAttribute("InCloudClimb", nil)
	player:SetAttribute("InCloudClimb", nil)
end

local function teleport(char: Model, root: BasePart, target: Vector3, forward: boolean)
	local o = origin :: CFrame
	local at = Plan.World(o, target + Vector3.new(0, 3.5, 0))
	char:PivotTo(CFrame.new(at) * o.Rotation * CFrame.Angles(0, if forward then 0 else math.pi, 0))
	root.AssemblyLinearVelocity = Vector3.zero
end

local function toPad(run: Run, root: BasePart)
	local pos = Plan.Pads[run.Stage].Pos
	run.StageAt = os.clock()
	teleport(run.Char, root, if run.Stage == 1 then Vector3.new(0, Plan.DockTop, -1) else pos, true)
end

local function toIsland(player: Player)
	local char, _, root = parts(player)
	endRun(player)
	if char and root then
		teleport(char, root, Vector3.new(0, 0, Plan.ReturnS), false)
	end
end

local function enterStage(player: Player, run: Run, stage: number)
	run.Stage = stage
	run.StageAt = os.clock()
	player:SetAttribute("InCloudClimb", stage)
end

-- why this player can't climb now
local function refusal(player: Player): string?
	if call("MapService", "CanEnter", player, "cloud") == false then
		return "Your level is too low for the Cloud Climb!"
	end
	if player:GetAttribute("CarryingInfluencer") ~= nil or player:GetAttribute("CarryingSwellCrate") ~= nil then
		return "Your hands are full! Bring your loot home first."
	end
	if call("CrateService", "IsCarryingOnFoot", player) == true then
		return "Deliver the crate in your hands first!"
	end
	if player:GetAttribute("InDomainClash") == true or not getData(player) then
		return "Not right now!"
	end
	return nil
end

local function tryStart(player: Player, char: Model, hum: Humanoid)
	if hum.SeatPart or char:GetAttribute("Knocked") or char:GetAttribute("Ascending") then
		return
	end
	local why = refusal(player)
	if why then
		if os.clock() - (notedAt[player] or -math.huge) > 5 then
			notedAt[player] = os.clock()
			notify(player, "☁️ " .. why)
		end
		return
	end
	call("MountService", "Dismount", player) -- before their speed is written down
	local run: Run = { Stage = 1, StageAt = 0, Falls = 0, Char = char }
	runs[player] = run
	player:SetAttribute("CloudClimbWalk", hum.WalkSpeed)
	player:SetAttribute("CloudClimbJump", hum.JumpPower)
	player:SetAttribute("CloudClimbFalls", 0)
	player:SetAttribute("CloudClimbStartAt", workspace:GetServerTimeNow())
	char:SetAttribute("InCloudClimb", true)
	enterStage(player, run, 1)
end

local function feetOf(hum: Humanoid, root: BasePart): Vector3
	local down = root.Size.Y / 2 + (if hum.RigType == Enum.HumanoidRigType.R6 then 2 else hum.HipHeight)
	return Plan.Local(origin :: CFrame, root.Position) - Vector3.new(0, down, 0)
end

local function stepPlayer(player: Player)
	local run = runs[player]
	local char, hum, root = parts(player)
	if not char or not hum or not root then
		endRun(player)
		return
	end
	local feet = feetOf(hum, root)
	if not run then
		if Plan.OnPad(1, feet) then
			tryStart(player, char, hum)
		end
		return
	end
	local mid = Plan.Pads[TOP].Pos
	if run.Char ~= char or math.abs(feet.X) > FAR or math.abs(feet.Z - mid.Z) > FAR then
		endRun(player)
		return
	end
	local onIsland = feet.Z < Plan.DockFrom - 1 or (feet.Z < 1 and feet.Y < Plan.DockTop - 1.5)
	if run.Stage == 1 and onIsland and feet.Y > -4 then
		endRun(player) -- walked or dropped back to the island
		return
	end
	if feet.Y < Plan.FallY(run.Stage) then
		if run.Stage == TOP then
			toIsland(player)
			return
		end
		run.Falls += 1
		player:SetAttribute("CloudClimbFalls", run.Falls)
		toPad(run, root)
		return
	end
	if run.Stage < TOP and Plan.OnPad(run.Stage + 1, feet) then
		if os.clock() - run.StageAt < Plan.MinSeconds(run.Stage) then
			toPad(run, root)
			return
		end
		enterStage(player, run, run.Stage + 1)
	end
end

----------------------------------------------------------------------
-- Chest
----------------------------------------------------------------------
local function onChest(player: Player)
	local run = runs[player]
	local data = getData(player)
	if not run or run.Stage ~= TOP or not data then
		return
	end
	local left = readyAt(player) - os.time()
	if left > 0 then
		notify(player, ("☁️ The chest is empty! It fills up in %d:%02d."):format(left // 60, left % 60))
		return
	end
	if not call("CrateService", "OpenCrate", player, C.Reward, true) then
		notify(player, "Crate opening failed, try again!")
		return
	end
	local ready = os.time() + C.Cooldown
	data.CloudClimb = { ReadyAt = ready }
	player:SetAttribute("CloudChestReadyAt", ready)
	local fame = C.Fame
	if run.Falls == 0 then
		fame += C.PerfectFame
		local cash = math.floor((tonumber(call("InfluencerService", "GetIncomePerSecond", player)) or 0) * C.PerfectSeconds)
		if cash > 0 then
			Registry.DataService.AddCash(player, cash)
		end
		notify(player, ("⭐ PERFECT CLIMB! No falls: +$%s and +%d Fame"):format(Config.FormatNumber(cash), fame), GOLD)
	else
		notify(player, ("☁️ You made it to the top! +%d Fame"):format(fame), GREEN)
	end
	call("LevelService", "AddXP", player, fame, "cloudclimb")
end

----------------------------------------------------------------------
-- World
----------------------------------------------------------------------
local function build(o: CFrame)
	local folder = Instance.new("Folder")
	folder.Name = "CloudClimb"
	local function part(size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material, solid: boolean, shape: Enum.PartType?): Part
		local p = Instance.new("Part")
		p.Name = if solid then "Solid" else "Decor"
		p.Anchored = true
		if shape then
			p.Shape = shape
		end
		p.Size = size
		p.CFrame = o * cf
		p.Color = color
		p.Material = mat
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.CanCollide = solid
		p.CanQuery = solid
		p.CanTouch = false
		p.CastShadow = solid
		p.Parent = folder
		return p
	end
	-- local (x, y, s) -> CFrame
	local function at(x: number, y: number, s: number): CFrame
		return CFrame.new(x, y, -s)
	end
	local function disc(pos: Vector3, r: number, h: number, color: Color3, mat: Enum.Material, solid: boolean)
		part(Vector3.new(h, r * 2, r * 2), at(pos.X, pos.Y - h / 2, pos.Z) * CFrame.Angles(0, 0, math.pi / 2), color, mat, solid, Enum.PartType.Cylinder)
	end
	local function puffs(pos: Vector3, r: number, count: number)
		for i = 1, count do
			local a = i / count * math.pi * 2
			local d = r * (0.75 + 0.15 * (i % 2))
			part(Vector3.one * d, at(pos.X + math.cos(a) * r * 0.72, pos.Y - 0.8 - d / 2, pos.Z + math.sin(a) * r * 0.72), if i % 2 == 0 then WHITE else Color3.fromRGB(235, 240, 255), Enum.Material.SmoothPlastic, false, Enum.PartType.Ball)
		end
	end
	local MARBLE, NEON, FOIL = Enum.Material.Marble, Enum.Material.Neon, Enum.Material.Foil
	local CREAM = Color3.fromRGB(255, 246, 228)

	-- dock over the edge fence, steps on the island side
	local top, w = Plan.DockTop, Plan.DockHalfX * 2
	local len = Plan.DockTo - Plan.DockFrom
	part(Vector3.new(w, 1, len), at(0, top - 0.5, Plan.DockFrom + len / 2), CREAM, MARBLE, true)
	part(Vector3.new(w - 2, top - 1, 7), at(0, (top - 1) / 2, Plan.DockFrom + 3.5), CREAM, MARBLE, true)
	for i = 1, 3 do
		local h = top - i
		part(Vector3.new(w, h, 2.5), at(0, h / 2, Plan.DockFrom - (i - 0.5) * 2.5), CREAM, MARBLE, true)
	end
	part(Vector3.new(w, 0.2, 0.8), at(0, top + 0.02, Plan.DockTo - 0.4), GOLD, NEON, false)
	for _, side in { -1, 1 } do
		local x = side * (Plan.DockHalfX - 1)
		part(Vector3.new(1.6, 12, 1.6), at(x, top + 6, Plan.DockFrom + 2), GOLD, FOIL, true)
		part(Vector3.one * 3, at(x, top + 13, Plan.DockFrom + 2), GOLD, NEON, false, Enum.PartType.Ball)
		part(Vector3.new(0.5, 0.5, len), at(side * (Plan.DockHalfX - 0.2), top + 0.1, Plan.DockFrom + len / 2), GOLD, NEON, false)
	end
	part(Vector3.new(w + 1, 1.4, 1.4), at(0, top + 12.4, Plan.DockFrom + 2), GOLD, FOIL, false)

	-- checkpoint clouds
	for i = 2, Plan.StageCount do
		local pad = Plan.Pads[i]
		disc(pad.Pos, pad.R, 1, CREAM, MARBLE, true)
		disc(pad.Pos - Vector3.new(0, 0.4, 0), pad.R + 0.4, 0.4, C.Stages[i].Color, NEON, false)
		puffs(pad.Pos, pad.R, 7)
	end

	-- the top: chest in the middle under a pillar of light you can see from the whole island
	local pad = Plan.Pads[TOP]
	local c = pad.Pos
	disc(c, pad.R, 1.4, CREAM, MARBLE, true)
	disc(c - Vector3.new(0, 0.5, 0), pad.R + 0.6, 0.5, GOLD, NEON, false)
	puffs(c, pad.R, 11)
	puffs(c - Vector3.new(0, 7, 0), pad.R * 0.6, 7)
	disc(c + Vector3.new(0, 1, 0), 6, 1, GOLD, FOIL, true)
	part(Vector3.new(7, 3.4, 4.6), at(c.X, c.Y + 2.7, c.Z), Color3.fromRGB(70, 35, 120), Enum.Material.SmoothPlastic, true)
	part(Vector3.new(7.2, 4.8, 4.8), at(c.X, c.Y + 4.4, c.Z), Color3.fromRGB(95, 50, 165), Enum.Material.SmoothPlastic, true, Enum.PartType.Cylinder)
	for _, x in { -2.6, 2.6 } do
		part(Vector3.new(0.7, 5.1, 5.1), at(c.X + x, c.Y + 4.4, c.Z), GOLD, FOIL, false, Enum.PartType.Cylinder)
		part(Vector3.new(0.7, 3.6, 5), at(c.X + x, c.Y + 2.8, c.Z), GOLD, FOIL, false)
	end
	for _, s in { -1, 1 } do
		part(Vector3.new(1.4, 1.6, 0.5), at(c.X, c.Y + 4.2, c.Z + s * 2.5), Color3.fromRGB(190, 120, 255), NEON, false)
	end
	local beam = part(Vector3.new(240, 5, 5), at(c.X, c.Y + 127, c.Z) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(200, 140, 255), NEON, false, Enum.PartType.Cylinder)
	beam.Transparency = 0.7
	beam.CastShadow = false

	local chest = part(Vector3.new(7, 5, 5), at(c.X, c.Y + 4, c.Z), WHITE, Enum.Material.SmoothPlastic, false)
	chest.Name = "CloudChest"
	chest.Transparency = 1
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "CloudChestPrompt"
	prompt.ObjectText = Config.Crates[C.Reward].Name
	prompt.ActionText = "Open the chest"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0.6
	prompt.MaxActivationDistance = 13
	prompt.RequiresLineOfSight = false
	prompt.Parent = chest
	prompt.Triggered:Connect(onChest)

	folder.Parent = workspace
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------
local function step()
	for _, player in Players:GetPlayers() do
		if player:GetAttribute("CloudChestReadyAt") == nil and getData(player) then
			player:SetAttribute("CloudChestReadyAt", readyAt(player))
		end
		stepPlayer(player)
	end
end
CloudClimbService._step = step -- for tests/cloud_climb_test

-- dev console: chest ready again and off to the dock
function CloudClimbService.DevVisit(a: any, b: any)
	local player = if a == CloudClimbService then b else a
	local data = getData(player)
	if origin and data then
		data.CloudClimb = nil
		player:SetAttribute("CloudChestReadyAt", 0)
		toIsland(player)
	end
end

function CloudClimbService:Init()
	if not C.Enabled then
		return
	end
	for _, zone in call("MapService", "GetZones") or {} do
		if zone.Id == "cloud" then
			origin = Plan.Origin(zone.Center, zone.HalfX)
		end
	end
	if not origin then
		warn("[CloudClimbService] no 'cloud' island in MapService")
		return
	end
	build(origin)
	Remotes.Event("CloudClimbLeave").OnServerEvent:Connect(function(player: Player)
		if runs[player] then
			toIsland(player)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		runs[player] = nil
		notedAt[player] = nil
	end)
end

function CloudClimbService:Start()
	while origin do
		task.wait(TICK)
		local ok, err = pcall(step)
		if not ok then
			warn("[CloudClimbService] step: " .. tostring(err))
		end
	end
end

return CloudClimbService
