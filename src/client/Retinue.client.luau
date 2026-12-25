-- Retinue.client: every player's best influencers run behind them (attribute "Retinue" from
-- InfluencerService). Purely cosmetic and local: the server has no models, nothing is sent back.
--   * A figure is one anchored root with everything welded to it, so moving it is a single CFrame write,
--     and a figure that stands still costs nothing.
--   * Not drawn: in your own base (the originals stand there), in a seat, carrying a stolen influencer,
--     in Viral Run (loot runs beside the player there), in a Domain Clash, when dead.
--   * Limits in Config.Retinue follow Settings "Effects" (local attribute FxQuality); under 30 FPS only
--     your own retinue stays.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Retinue = require(Shared:WaitForChild("Retinue"))

local R = Config.Retinue
if not R.Enabled then
	return
end

local Models = Shared:WaitForChild("Models")
local ModelLibrary = require(Models:WaitForChild("ModelLibrary"))
local ModelSpec = require(Models:WaitForChild("ModelSpec"))

local WHITE = Color3.new(1, 1, 1)
local REFRESH = 0.25 -- s between visibility checks
local BUILDS_PER_REFRESH = 2 -- spreads model building over time, no hitch when a crowd appears
local GROUND_CHECK = 0.12 -- s between ground raycasts of one figure
local FOLLOW = 7 -- how tightly a figure keeps its place (1/s)
local SNAP_DIST = 40 -- further than this (teleport) = appear in place
local NEAR_CAMERA = 4 -- a figure this close to the camera would fill the screen

type Figure = {
	Model: Model?, -- built on first show
	Root: BasePart?,
	Entry: Retinue.Entry,
	Slot: number,
	Height: number,
	Pos: Vector3?, -- feet
	Yaw: number,
	GroundY: number,
	Tucked: boolean, -- no floor at its place: runs right behind the leader instead
	NextGround: number,
	Moving: boolean,
	Shown: boolean,
}
type Troop = { Player: Player, Figures: { Figure }, Forward: Vector3 }

local localPlayer = Players.LocalPlayer
local troops: { [Player]: Troop } = {}

local holder = Instance.new("Folder")
holder.Name = "RetinueFX"
holder.Parent = Workspace

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.RespectCanCollide = true

local mutationColor: { [string]: Color3 } = {}
for _, m in Config.Mutations do
	mutationColor[m.Name] = m.Color
end

----------------------------------------------------------------------
-- Building
----------------------------------------------------------------------
local function label(root: BasePart, entry: Retinue.Entry, height: number)
	local inf = Config.Influencers[entry.Id]
	local rarity = Config.Rarities[inf.Rarity]
	local bb = Instance.new("BillboardGui")
	bb.Name = "RetinueLabel"
	bb.Size = UDim2.fromOffset(130, 34)
	bb.StudsOffsetWorldSpace = Vector3.new(0, height + 0.9, 0)
	bb.MaxDistance = 45
	bb.LightInfluence = 0
	local function line(text: string, color: Color3, y: number, h: number)
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.Position = UDim2.fromScale(0, y)
		l.Size = UDim2.fromScale(1, h)
		l.Font = Enum.Font.FredokaOne
		l.TextScaled = true
		l.Text = text
		l.TextColor3 = color
		l.TextStrokeTransparency = 0
		l.Parent = bb
	end
	-- Secret's own colour is almost black
	line(inf.Name, if inf.Rarity == "Secret" then WHITE else rarity.Color, 0, 0.6)
	line(Config.StarText(entry.Stars), Config.Stars.Color, 0.6, 0.4)
	bb.Parent = root
end

local function build(f: Figure, own: boolean)
	local spec, height = Retinue.FigureSpec(ModelLibrary.InfluencerSpec(f.Entry.Id, f.Entry.Wear), R.Scale)
	local model = ModelSpec.Build(spec, { name = "RetinueFigure" })
	local root = model.PrimaryPart :: BasePart
	local tint = mutationColor[f.Entry.Mutation]
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
			d.CastShadow = false
			if d ~= root then
				-- a mutation is a plain tint: Highlights are limited per screen and the bases need them
				if tint and d.Material ~= Enum.Material.Neon then
					d.Color = d.Color:Lerp(tint, 0.55)
				end
				local w = Instance.new("Weld")
				w.Part0 = root
				w.Part1 = d
				w.C0 = root.CFrame:ToObjectSpace(d.CFrame)
				w.Parent = d
				d.Massless = true
				d.Anchored = false
			end
		end
	end
	if not own then -- you know your own; their names would only cover your view
		label(root, f.Entry, height)
	end
	f.Model, f.Root, f.Height = model, root, height
end

local function hide(f: Figure)
	if f.Shown then
		f.Shown = false
		f.Pos = nil
		if f.Model then
			f.Model.Parent = nil
		end
	end
end

local function clear(t: Troop)
	for _, f in t.Figures do
		if f.Model then
			f.Model:Destroy()
		end
	end
	table.clear(t.Figures)
end

local function reload(t: Troop)
	clear(t)
	for i, e in Retinue.Decode(t.Player:GetAttribute("Retinue")) do
		t.Figures[i] = {
			Model = nil,
			Root = nil,
			Entry = e,
			Slot = i,
			Height = 0,
			Pos = nil,
			Yaw = 0,
			GroundY = 0,
			Tucked = false,
			NextGround = 0,
			Moving = false,
			Shown = false,
		}
	end
end

local function addPlayer(p: Player)
	if troops[p] then
		return
	end
	local t: Troop = { Player = p, Figures = {}, Forward = Vector3.new(0, 0, -1) }
	troops[p] = t
	p:GetAttributeChangedSignal("Retinue"):Connect(function()
		if troops[p] == t then
			reload(t)
		end
	end)
	reload(t)
end

Players.PlayerAdded:Connect(addPlayer)
Players.PlayerRemoving:Connect(function(p)
	local t = troops[p]
	if t then
		troops[p] = nil
		clear(t)
	end
end)
for _, p in Players:GetPlayers() do
	addPlayer(p)
end

----------------------------------------------------------------------
-- Who is visible
----------------------------------------------------------------------
local function leaderParts(p: Player): (BasePart?, Humanoid?)
	local char = p.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if root and root:IsA("BasePart") and hum and hum.Health > 0 then
		return root, hum
	end
	return nil, nil
end

local function inOwnBase(p: Player, pos: Vector3): boolean
	local plots = Workspace:FindFirstChild("Plots")
	for _, plot in if plots then plots:GetChildren() else {} do
		if plot:GetAttribute("OwnerUserId") == p.UserId then
			local base = plot:FindFirstChild("Base")
			if base and base:IsA("BasePart") then
				local lp = base.CFrame:PointToObjectSpace(pos)
				return math.abs(lp.X) <= base.Size.X / 2 + 4 and math.abs(lp.Z) <= base.Size.Z / 2 + 4
			end
		end
	end
	return false
end

local function allowed(p: Player, root: BasePart, hum: Humanoid): boolean
	return not hum.SeatPart
		and not p:GetAttribute("InViralRun")
		and not p:GetAttribute("OnFerry")
		and not p:GetAttribute("InHotel")
		and not p:GetAttribute("InCloudClimb")
		and not p:GetAttribute("InColorCrunch")
		and not p:GetAttribute("InDinoNest")
		and not p:GetAttribute("CarryingBomb")
		and not p:GetAttribute("InStarHop")
		and not p:GetAttribute("InRocket")
		and not p:GetAttribute("InDomainClash")
		and p:GetAttribute("CarryingInfluencer") == nil
		and not (p.Character and p.Character:GetAttribute("Disguise")) -- a plant with three fans is no plant
		and not inOwnBase(p, root.Position)
end

local fpsLow = false

local function refresh()
	local q = localPlayer:GetAttribute("FxQuality")
	local limit = if q == "Off" then nil elseif q == "Low" then R.Low else R.Full
	local cam = Workspace.CurrentCamera
	local camPos = if cam then cam.CFrame.Position else Vector3.zero
	local chars = {}
	local list = {}
	for p, t in troops do
		if p.Character then
			table.insert(chars, p.Character)
		end
		local root, hum = leaderParts(p)
		local own = p == localPlayer
		local dist = if root then (root.Position - camPos).Magnitude else math.huge
		if root and hum and limit and dist <= limit.Distance and (own or not fpsLow) and allowed(p, root, hum) then
			table.insert(list, { T = t, D = if own then -1 else dist, Own = own })
		else
			for _, f in t.Figures do
				hide(f)
			end
		end
	end
	rayParams.FilterDescendantsInstances = chars
	table.sort(list, function(a, b)
		return a.D < b.D
	end)
	local left = if limit then limit.Figures else 0
	local builds = BUILDS_PER_REFRESH
	for _, e in list do
		for _, f in e.T.Figures do
			if left <= 0 then
				hide(f)
				continue
			end
			left -= 1
			if not f.Model and builds > 0 then
				builds -= 1
				build(f, e.Own)
			end
			if f.Model then
				f.Shown = true
			end
		end
	end
end

----------------------------------------------------------------------
-- Movement
----------------------------------------------------------------------
-- floor under a point, at most a few studs above or below the leader's own floor
local function floorAt(pos: Vector3, leaderFloor: number): number?
	local hit = Workspace:Raycast(Vector3.new(pos.X, leaderFloor + 4, pos.Z), Vector3.new(0, -9, 0), rayParams)
	return if hit then hit.Position.Y else nil
end

local function moveTroop(t: Troop, now: number, dt: number, camPos: Vector3)
	local first = t.Figures[1]
	if not first or not first.Shown then -- figures are shown in order, so none is
		return
	end
	local root, hum = leaderParts(t.Player)
	if not root or not hum then
		return
	end
	local vel = root.AssemblyLinearVelocity
	local flat = Vector3.new(vel.X, 0, vel.Z)
	-- the formation turns only while running, so turning on the spot doesn't swing it around
	if flat.Magnitude > 2 or not first.Pos then
		local look = if flat.Magnitude > 2 then flat else root.CFrame.LookVector * Vector3.new(1, 0, 1)
		if look.Magnitude > 0.01 then
			t.Forward = look.Unit
		end
	end
	local leaderFloor: number? = nil
	for _, f in t.Figures do
		local model, fr = f.Model, f.Root
		if not f.Shown or not model or not fr then
			continue
		end
		local goal = Retinue.SlotPosition(root.Position, t.Forward, f.Slot)
		local tuckedGoal = root.Position - t.Forward * (2.5 + f.Slot * 2)
		if now >= f.NextGround or not f.Pos then
			f.NextGround = now + GROUND_CHECK
			if not leaderFloor then
				local hit = Workspace:Raycast(root.Position, Vector3.new(0, -16, 0), rayParams)
				leaderFloor = if hit then hit.Position.Y else root.Position.Y - root.Size.Y / 2 - hum.HipHeight
			end
			local base = leaderFloor :: number
			f.Tucked = floorAt(goal, base) == nil
			-- height comes from where the figure is now, not from where it is going
			local at = if f.Pos and (f.Pos - goal).Magnitude < SNAP_DIST then f.Pos else (if f.Tucked then tuckedGoal else goal)
			f.GroundY = floorAt(at, base) or base
		end
		if f.Tucked then
			goal = tuckedGoal
		end

		local from = f.Pos
		local pos: Vector3
		if not from or (Vector3.new(from.X, goal.Y, from.Z) - goal).Magnitude > SNAP_DIST then
			pos = Vector3.new(goal.X, f.GroundY, goal.Z)
			f.Yaw = math.atan2(-t.Forward.X, -t.Forward.Z)
			f.Moving = true -- forces the first placement
		else
			local k = 1 - math.exp(-FOLLOW * dt)
			pos = Vector3.new(
				from.X + (goal.X - from.X) * k,
				from.Y + (f.GroundY - from.Y) * (1 - math.exp(-14 * dt)),
				from.Z + (goal.Z - from.Z) * k
			)
		end
		local step = if from then pos - from else Vector3.zero
		local speed = Vector3.new(step.X, 0, step.Z).Magnitude / math.max(dt, 1 / 240)
		local moving = speed > 0.4 or math.abs(step.Y) > 0.01
		f.Pos = pos

		if (pos + Vector3.new(0, f.Height / 2, 0) - camPos).Magnitude < NEAR_CAMERA then
			model.Parent = nil
			f.Moving = true
			continue
		end
		if model.Parent ~= holder then
			model.Parent = holder
		end
		if moving or f.Moving then
			local dir = if speed > 1.5 then step else t.Forward
			local want = math.atan2(-dir.X, -dir.Z)
			local turn = (want - f.Yaw + math.pi) % (2 * math.pi) - math.pi
			f.Yaw += turn * (1 - math.exp(-10 * dt))
			local run = math.clamp(speed / 14, 0, 1)
			local phase = now * 11 + f.Slot * 1.3
			fr.CFrame = CFrame.new(pos.X, pos.Y + math.abs(math.sin(phase)) * 0.8 * run, pos.Z)
				* CFrame.Angles(0, f.Yaw, 0)
				* CFrame.Angles(-0.12 * run, 0, math.sin(phase) * 0.12 * run)
			-- keeps going until it has also finished turning
			f.Moving = moving or math.abs(turn) > 0.02
		end
	end
end

local frames, fpsClock, refreshIn = 0, os.clock(), 0
RunService.PreRender:Connect(function(dt)
	local now = os.clock()
	frames += 1
	if now - fpsClock >= 2 then
		local fps = frames / (now - fpsClock)
		frames, fpsClock = 0, now
		fpsLow = if fpsLow then fps < 40 else fps < 30
	end
	refreshIn -= dt
	if refreshIn <= 0 then
		refreshIn = REFRESH
		refresh()
	end
	local cam = Workspace.CurrentCamera
	local camPos = if cam then cam.CFrame.Position else Vector3.zero
	for _, t in troops do
		moveTroop(t, now, dt, camPos)
	end
end)
