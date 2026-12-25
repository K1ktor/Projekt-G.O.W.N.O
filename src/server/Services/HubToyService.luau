-- HubToyService: runs the toy corner on the hub (Shared/HubToysPlan, models IslandDecor/HubToys).
-- Trampolines work on the client (HubToys.client). Here: the giant ball and its way home, the three silly seats, and
-- the guard that puts people back when a toy would drop them into somebody else's base.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

local Registry = require(script.Parent.Parent.Registry)
local Plan = require(ReplicatedStorage.Shared.HubToysPlan)
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local Models = require(script.Parent.Parent.IslandDecor.HubToys)

local HubToyService = {}

local TICK = 0.15
local rng = Random.new()
local spots: { Vector3 } = {} -- middles of the toys that throw people
local thrown: { [Player]: { At: number, From: Vector3 } } = {}

local function rootOf(player: Player): BasePart?
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function emitter(parent: Instance, color: Color3, size: number, up: number, spread: number): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Color = ColorSequence.new(color)
	e.Size = NumberSequence.new(size, size * 2)
	e.Transparency = NumberSequence.new(0.2, 1)
	e.Lifetime = NumberRange.new(0.6, 1.3)
	e.Speed = NumberRange.new(up * 0.6, up)
	e.SpreadAngle = Vector2.new(spread, spread)
	e.Acceleration = Vector3.new(0, -20, 0)
	e.EmissionDirection = Enum.NormalId.Top
	e.Enabled = false
	e.Parent = parent
	return e
end

local function bubble(seat: Seat): TextLabel
	local bb = Instance.new("BillboardGui")
	bb.Name = "ToyText"
	bb.Size = UDim2.fromScale(8, 3)
	bb.StudsOffsetWorldSpace = Vector3.new(0, 11, 0)
	bb.MaxDistance = 120
	bb.LightInfluence = 0
	bb.Parent = seat
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = UDim2.fromScale(1, 1)
	l.Font = Enum.Font.FredokaOne
	l.TextScaled = true
	l.Text = ""
	l.TextColor3 = Color3.fromRGB(255, 225, 80)
	l.TextStrokeTransparency = 0
	l.Parent = bb
	return l
end

----------------------------------------------------------------------
-- Seats
----------------------------------------------------------------------
-- The client of the person applies the throw (their own character); the server only opens the seat when it does not.
local function throw(seat: Seat, velocity: Vector3)
	local hum = seat.Occupant
	if not hum then
		return
	end
	seat:SetAttribute("Throw", velocity)
	seat:SetAttribute("Launch", (seat:GetAttribute("Launch") or 0) + 1)
	seat.Disabled = true
	task.delay(0.7, function()
		if hum.SeatPart == seat then
			local weld = seat:FindFirstChild("SeatWeld")
			if weld then
				weld:Destroy()
			end
			hum.Sit = false
		end
	end)
	task.delay(Plan.SeatRest, function()
		seat.Disabled = false
	end)
end

-- fn runs in its own thread for each person that sits down
local function onSit(seat: Seat, fn: (Humanoid) -> ())
	CollectionService:AddTag(seat, Plan.SeatTag)
	table.insert(spots, seat.Position)
	seat:GetPropertyChangedSignal("Occupant"):Connect(function()
		local hum = seat.Occupant
		if hum then
			fn(hum)
		end
	end)
end

local function runThrone(model: Instance)
	local seat = model:FindFirstChild("Seat") :: Seat
	local text = bubble(seat)
	local water = emitter(seat, Color3.fromRGB(120, 210, 255), 1.4, 60, 14)
	local run = 0
	onSit(seat, function(hum)
		run += 1
		local mine = run
		for left = Plan.Throne.Steps, 1, -1 do
			text.Text = tostring(left)
			Sounds.PlayAt("Tick", seat, { Pitch = 1.6 - left * 0.2, Volume = 1 })
			task.wait(Plan.Throne.Step)
			if run ~= mine then
				return -- somebody else sits here by now
			elseif seat.Occupant ~= hum then
				text.Text = ""
				return
			end
		end
		text.Text = "FLUSH!"
		water:Emit(70)
		Sounds.PlayAt("ToyFlush", seat)
		throw(seat, Plan.Throne.Throw)
		task.wait(1.2)
		if run == mine then
			text.Text = ""
		end
	end)
end

local function runChair(model: Instance)
	local C = Plan.Chair
	local seat = model:FindFirstChild("Seat") :: Seat
	local motor = seat:FindFirstChild("Motor") :: HingeConstraint
	local run = 0
	onSit(seat, function(hum)
		run += 1
		local mine = run
		local t = 0
		while t < C.Time do
			motor.AngularVelocity = C.MinSpin + (C.MaxSpin - C.MinSpin) * (t / C.Time) ^ 1.5
			if t % 1 < 0.25 then
				Sounds.PlayAt("Whoosh", seat, { Pitch = 0.7 + t / C.Time, MaxDistance = 70 })
			end
			t += task.wait(0.25)
			if run ~= mine then
				return
			elseif seat.Occupant ~= hum then
				motor.AngularVelocity = 0
				return
			end
		end
		local a = rng:NextNumber(0, 2 * math.pi)
		Sounds.PlayAt("JumpLaunch", seat)
		throw(seat, Vector3.new(math.cos(a) * C.Out, C.Up, math.sin(a) * C.Out))
		motor.AngularVelocity = 0
	end)
end

local function runCouch(model: Instance)
	local left, right = model:FindFirstChild("SeatL") :: Seat, model:FindFirstChild("SeatR") :: Seat
	for _, pair in { { left, right }, { right, left } } do
		local seat, other = pair[1], pair[2]
		local gas = emitter(seat, Color3.fromRGB(140, 220, 70), 1.2, 9, 60)
		onSit(seat, function(hum)
			gas:Emit(25)
			Sounds.PlayAt("ToyFart", seat, { Pitch = rng:NextNumber(0.85, 1.25) })
			if other.Occupant then
				Sounds.PlayAt("JumpLaunch", other)
				throw(other, Plan.Couch.Throw)
				local player = Players:GetPlayerFromCharacter(hum.Parent)
				if player and Registry.HiddenTrophyService then
					Registry.HiddenTrophyService.Note(player, "Couch")
				end
			end
		end)
	end
end

----------------------------------------------------------------------
-- Ball
----------------------------------------------------------------------
local folder: Folder
local ball: Model? = nil
local trip: Plan.BallTrip
local returning = false

local function poof(at: Vector3)
	local p = Instance.new("Part")
	p.Name = "BallPoof"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.one
	p.Position = at
	p.Parent = folder
	emitter(p, Color3.fromRGB(255, 255, 255), 4, 18, 180):Emit(25)
	game:GetService("Debris"):AddItem(p, 2)
end

local function homeCFrame(): CFrame
	return CFrame.new(Plan.Ball.Home + Vector3.new(0, Plan.Ball.Diameter / 2 + Plan.Ball.Drop, 0))
end

local function release(root: BasePart)
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	for _, d in (root.Parent :: Instance):GetChildren() do
		if d:IsA("BasePart") then
			d.Anchored = false
		end
	end
	trip = { At = root.Position, Since = os.clock() }
end

local function ballStep(now: number)
	local root = ball and ball.PrimaryPart
	if not ball or not ball.Parent or not root then -- first time, or something destroyed it
		local fresh = Models.Ball(homeCFrame())
		fresh.Parent = folder
		ball = fresh
		release(fresh.PrimaryPart :: BasePart)
		return
	end
	if returning or not Plan.BallLost(trip, root.Position, now) then
		return
	end
	returning = true
	poof(root.Position)
	Sounds.PlayAt("PropFly", root.Position)
	root.Anchored = true -- takes it back from the client that was moving it
	ball:PivotTo(homeCFrame())
	task.delay(0.4, function()
		returning = false
		if root.Parent then
			release(root)
		end
	end)
end

----------------------------------------------------------------------
-- Guard
----------------------------------------------------------------------
local function guardStep(now: number)
	local plots = Registry.PlotService
	for _, player in Players:GetPlayers() do
		local root = rootOf(player)
		if not root then
			thrown[player] = nil
			continue
		end
		local pos = root.Position
		for _, s in spots do
			if flat(pos - s).Magnitude < Plan.Reach then
				thrown[player] = { At = now, From = s }
				break
			end
		end
		local t = thrown[player]
		if t and now - t.At > Plan.GuardTime then
			thrown[player] = nil
		elseif t and plots and pos.Y > Plan.GuardHeight then
			local _, owner = plots.GetPlotAt(pos)
			if owner and owner ~= player and not plots.IsHome(player, pos) then
				thrown[player] = nil
				local char = player.Character :: Model
				char:PivotTo(CFrame.new(t.From + Vector3.new(0, 5, 14)))
				root.AssemblyLinearVelocity = Vector3.zero
			end
		end
	end
end

----------------------------------------------------------------------
function HubToyService:Init()
	folder = Instance.new("Folder")
	folder.Name = "HubToys"
	folder.Parent = workspace
	Players.PlayerRemoving:Connect(function(player)
		thrown[player] = nil
	end)
end

function HubToyService:Start()
	local map = workspace:WaitForChild("Map", 30)
	local decor = map and map:WaitForChild("Decor", 10)
	if not decor then
		warn("[HubToyService] no map, no toys")
		return
	end
	local setup = { ToyThrone = runThrone, ToyChair = runChair, ToyCouch = runCouch }
	for _, m in decor:GetChildren() do
		if m.Name == "ToyTrampoline" then
			CollectionService:AddTag(m, Plan.TrampolineTag)
			table.insert(spots, m:GetPivot().Position)
		elseif setup[m.Name] then
			setup[m.Name](m)
		end
	end
	while true do
		local now = os.clock()
		ballStep(now)
		guardStep(now)
		task.wait(TICK)
	end
end

return HubToyService
