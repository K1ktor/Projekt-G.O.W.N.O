-- Dance Challenge (client): throw preview, the ball (every client flies its own copy of the same path), the party,
-- the dances of everybody (written into the joints) and the beat ring of the local dancer.
-- UI/Weapons loads this module for every player, so OnFx also works for people who don't own the weapon.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Def = require(Shared:WaitForChild("Config")).Weapons.dance_challenge
local T = require(Shared:WaitForChild("Weapons"):WaitForChild("DanceChallenge"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local UI = script.Parent.Parent:WaitForChild("UI")
local Feel = require(UI:WaitForChild("WeaponFeel"))
local Theme = require(UI:WaitForChild("Theme"))

local ID = "dance_challenge"
local COLORS = { Color3.fromRGB(255, 79, 216), Color3.fromRGB(53, 230, 255), Color3.fromRGB(255, 226, 61), Color3.fromRGB(125, 255, 90), Color3.fromRGB(164, 91, 255) }
local RED = Color3.fromRGB(255, 50, 60)
local SEE = 220 -- studs from the camera
local FLAT = CFrame.Angles(0, 0, math.rad(90)) -- a cylinder lying on the ground

local DanceChallenge = {}
local ctx: any
local kit: any
local me = Players.LocalPlayer
local readyAt = 0

local function A(x: number, y: number?, z: number?): CFrame
	return CFrame.Angles(math.rad(x), math.rad(y or 0), math.rad(z or 0))
end

local function rootOf(char: Model?): BasePart?
	return char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function near(pos: Vector3): boolean
	return (workspace.CurrentCamera.CFrame.Position - pos).Magnitude < SEE
end

-- the same world the server's ball sees: no characters, no dummies, nothing you can walk through
local function caster(): (Vector3, Vector3) -> any
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	local exclude: { Instance } = { workspace.CurrentCamera }
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(exclude, p.Character)
		end
	end
	for _, name in { "HaterDummies", "CombatFX" } do
		local folder = workspace:FindFirstChild(name)
		if folder then
			table.insert(exclude, folder)
		end
	end
	params.FilterDescendantsInstances = exclude
	return function(from, delta)
		return workspace:Raycast(from, delta, params)
	end
end

local function disc(at: Vector3, radius: number, color: Color3, transparency: number, lift: number): Part
	return Feel.Part(Enum.PartType.Cylinder, Vector3.new(0.1, radius * 2, radius * 2), CFrame.new(at + Vector3.new(0, lift, 0)) * FLAT, color, transparency)
end

----------------------------------------------------------------------
-- dances. b = beats since the first one (a whole number = on the beat)
----------------------------------------------------------------------
local JOINTS = { "Root", "Waist", "Neck", "RightShoulder", "RightElbow", "LeftShoulder", "LeftElbow", "RightHip", "RightKnee", "LeftHip", "LeftKnee" }

local function squat(deg: number): (CFrame, CFrame)
	return A(deg), A(-deg * 2)
end

local DANCES: { (number) -> { [string]: CFrame } } = {
	-- the chicken: wings flap on the beat, the head pecks
	function(b)
		local hit = math.abs(math.cos(math.pi * b))
		local side = math.cos(math.pi * b)
		local hip, knee = squat(15 + 30 * hit)
		return {
			Root = CFrame.new(0, -0.5 * hit, 0) * A(0, 18 * side, 0),
			Waist = A(-25),
			Neck = A(25 - 40 * hit),
			RightShoulder = A(-15, 0, 25 + 60 * hit),
			RightElbow = A(125),
			LeftShoulder = A(-15, 0, -25 - 60 * hit),
			LeftElbow = A(125),
			RightHip = hip,
			RightKnee = knee,
			LeftHip = hip,
			LeftKnee = knee,
		}
	end,
	-- disco: point at the sky, point at the floor, swing the hips
	function(b)
		local side = math.cos(math.pi * b)
		side = math.sign(side) * math.sqrt(math.abs(side)) -- holds the pose on the beat
		local up = (side + 1) / 2
		return {
			Root = CFrame.new(0.35 * side, -0.12, 0) * A(0, 0, -9 * side),
			Waist = A(-4, -22 * side, 14 * side),
			Neck = A(14 * side, 20 * side),
			RightShoulder = A(35, 0, -40):Lerp(A(165, 0, 35), up),
			LeftShoulder = A(-25, 0, -50),
			LeftElbow = A(95),
			RightHip = A(6, 0, 14),
			RightKnee = A(-30 * up),
			LeftHip = A(6, 0, -14),
			LeftKnee = A(-30 * (1 - up)),
		}
	end,
	-- the sprinkler: one hand behind the head, the other sprays, the whole body ticks around
	function(b)
		local whole = math.floor(b)
		local part = b - whole
		local turn = whole + math.min(1, part * 3)
		local hit = math.abs(math.cos(math.pi * b))
		local hip, knee = squat(12 + 14 * hit)
		return {
			Root = CFrame.new(0, -0.2 * hit, 0) * A(0, -60 * turn, 0),
			Waist = A(-10, 0, 8),
			Neck = A(12, 25),
			RightShoulder = A(95 + 12 * hit),
			LeftShoulder = A(185, 0, -12),
			LeftElbow = A(125),
			RightHip = hip * A(0, 0, 18),
			RightKnee = knee,
			LeftHip = hip * A(0, 0, -18),
			LeftKnee = knee,
		}
	end,
}
DanceChallenge.Dances = DANCES

type Dancer = { Char: Model, Joints: { [string]: any }, Written: { [string]: CFrame }, Dummy: BasePart?, Home: CFrame }

local function findJoints(char: Model): { [string]: any }
	local out = {}
	for _, d in char:GetDescendants() do
		if (d:IsA("Motor6D") or d.ClassName == "AnimationConstraint") and table.find(JOINTS, d.Name) then
			out[d.Name] = d
		end
	end
	return out
end

local function restDancer(d: Dancer)
	if d.Dummy then
		if d.Dummy.Parent and d.Dummy.Anchored then
			d.Dummy.CFrame = d.Home
		end
		return
	end
	for name, joint in d.Joints do
		if joint.Transform == d.Written[name] then -- a skipped Animator would leave our last pose there
			joint.Transform = CFrame.new()
		end
	end
end

local function poseDancer(d: Dancer, pose: { [string]: CFrame }, blend: number, b: number)
	local dummy = d.Dummy
	if dummy then
		if dummy.Parent and dummy.Anchored then
			dummy.CFrame = d.Home * CFrame.new(0, 0.9 * math.abs(math.sin(math.pi * b)), 0) * A(0, 40 * math.sin(math.pi * b / 2), 16 * math.cos(math.pi * b))
		end
		return
	end
	for name, joint in d.Joints do
		local offset = pose[name] or CFrame.new()
		joint.Transform = if blend < 1 then CFrame.new():Lerp(offset, blend) else offset
		d.Written[name] = joint.Transform
	end
end

----------------------------------------------------------------------
-- balls: flight -> fuse -> party -> gone
----------------------------------------------------------------------
type Party = { At: number, Hover: number, Beat: number, Dancers: { [Model]: Dancer }, Tiles: { { Part: Part, Hue: number, Far: number } }, Lights: { { Spot: Part, Beam: Part, Phase: number } } }
type Ball = { Id: number?, Model: Model, Points: { Vector3 }, Started: number, HandOffset: Vector3, LandOffset: Vector3, Land: Vector3?, Rings: { Part }, Landed: boolean, Party: Party? }
local balls: { Ball } = {}
local renderConn: RBXScriptConnection? = nil
local steppedConn: RBXScriptConnection? = nil
local template: Model? = nil
local endBeat: (Party) -> ()
local refund: (() -> ())? = nil

local function ballModel(): Model
	if not template then
		local model = require(Shared.Models.ModelLibrary).Weapon("disco_ball", { anchored = true })
		for _, p in model:GetDescendants() do
			if p:IsA("BasePart") then
				p.CanQuery = false
				p.CastShadow = false
			end
		end
		template = model
	end
	local model = (template :: Model):Clone()
	model.Parent = workspace.CurrentCamera
	return model
end

local function removeBall(ball: Ball)
	local i = table.find(balls, ball)
	if not i then
		return
	end
	table.remove(balls, i)
	ball.Model:Destroy()
	for _, p in ball.Rings do
		p:Destroy()
	end
	local party = ball.Party
	if party then
		for _, t in party.Tiles do
			t.Part:Destroy()
		end
		for _, l in party.Lights do
			l.Spot:Destroy()
			l.Beam:Destroy()
		end
		for _, d in party.Dancers do
			restDancer(d)
		end
		endBeat(party)
	end
	if #balls == 0 and renderConn and steppedConn then
		renderConn:Disconnect()
		steppedConn:Disconnect()
		renderConn, steppedConn = nil, nil
	end
end

local function addRings(ball: Ball, land: Vector3)
	ball.Land = land
	for _, p in ball.Rings do
		p:Destroy()
	end
	ball.Rings = { disc(land, T.Radius, T.Color, 0.85, 0.1), disc(land, T.Radius, COLORS[3], 0.6, 0.2) }
end

local function flyStep(ball: Ball)
	local t = os.clock() - ball.Started
	local flight = (#ball.Points - 1) * T.Dt
	local land = ball.Land
	if t < flight then
		local a = t / flight
		local pos = T.Along(ball.Points, t) + ball.HandOffset * math.max(0, 1 - t * 5) + ball.LandOffset * a * a
		ball.Model:PivotTo(CFrame.new(pos) * A(t * 500, t * 300, 0))
		return
	end
	if not land or t > flight + T.Fuse + 1.5 then -- the void, or the server never answered
		removeBall(ball)
		if not ball.Id and refund then -- it was our throw and the server refused it
			refund()
		end
		return
	end
	local left = math.clamp(1 - (t - flight) / T.Fuse, 0, 1)
	if not ball.Landed then
		ball.Landed = true
		Feel.Impact(land + Vector3.new(0, 0.5, 0), 0.25, T.Color)
		Sounds.PlayAt("Land", land)
		for i = 0, 3 do
			task.delay(T.Fuse * i / 4, function()
				Sounds.PlayAt("WheelTick", land, { Pitch = 1 + i * 0.25, Volume = 0.9, MaxDistance = 90 })
			end)
		end
	end
	local size = 0.5 + (T.Radius * 2 - 0.5) * left
	ball.Rings[2].Size = Vector3.new(0.1, size, size)
	-- red = you are standing in it, get out
	local root = rootOf(me.Character)
	local inside = root ~= nil and ((root.Position - land) * Vector3.new(1, 0, 1)).Magnitude <= T.Radius
	ball.Rings[1].Color = if inside then RED else T.Color
	ball.Rings[1].Transparency = 0.6 + 0.2 * math.cos(t * 30)
	local shake = (1 - left) * 0.25
	ball.Model:PivotTo(CFrame.new(land + Vector3.new(math.sin(t * 60) * shake, T.BallRadius, math.cos(t * 47) * shake)) * A(0, t * 200, 0))
end

local function onPartyBeat(ball: Ball, party: Party, beat: number)
	local land = ball.Land :: Vector3
	for _, t in party.Tiles do
		t.Part.Color = COLORS[(t.Hue + beat) % #COLORS + 1]
	end
	-- kick on every beat, a little tune on top: the music is the beat you have to hit
	Sounds.PlayAt("Boom", land, { Pitch = 1.5, Volume = 0.7, NoJitter = true, MaxDistance = 120 })
	Sounds.PlayAt("Announce", land, { Pitch = ({ 1, 1.26, 1.5, 1.26, 1.68 })[(beat - 1) % 5 + 1], Volume = 0.45, NoJitter = true, Duration = 0.3, MaxDistance = 120 })
end

local function partyStep(ball: Ball, party: Party)
	local now = workspace:GetServerTimeNow()
	local t = now - party.At
	if t > T.Seconds then
		local land = ball.Land :: Vector3
		if near(land) then
			Feel.Impact(land + Vector3.new(0, party.Hover, 0), 0.9, COLORS[2])
			Sounds.PlayAt("ConfettiShot", land)
		end
		removeBall(ball)
		return
	end
	local b = (t - T.FirstBeat) / T.Beat
	local beat = math.floor(b) + 1
	if beat > party.Beat then
		party.Beat = beat
		onPartyBeat(ball, party, beat)
	end
	local land = ball.Land :: Vector3
	local rise = math.clamp(t / 0.35, 0, 1)
	rise = 1 - (1 - rise) * (1 - rise)
	local top = land + Vector3.new(0, T.BallRadius + (party.Hover - T.BallRadius) * rise, 0)
	ball.Model:PivotTo(CFrame.new(top) * A(0, t * 220, 0))
	-- the floor rolls out from the middle
	for _, tile in party.Tiles do
		local grow = math.clamp((t - tile.Far / 60) / 0.12, 0, 1) * math.clamp((T.Seconds - t) / 0.2, 0, 1)
		if tile.Part.Size.X ~= 4.3 * grow then
			tile.Part.Size = Vector3.new(4.3 * grow, 0.12, 4.3 * grow)
		end
	end
	for _, l in party.Lights do
		local a = l.Phase + t * 1.6
		local at = land + Vector3.new(math.cos(a), 0, math.sin(a)) * T.Radius * (0.55 + 0.35 * math.sin(t * 2.3 + l.Phase)) * rise
		l.Spot.CFrame = CFrame.new(at + Vector3.new(0, 0.3, 0)) * FLAT
		local d = at - top
		l.Beam.Size = Vector3.new(0.35, 0.35, d.Magnitude)
		l.Beam.CFrame = CFrame.lookAt(top + d / 2, at)
	end
end

local function render()
	for _, ball in table.clone(balls) do
		if ball.Party then
			partyStep(ball, ball.Party)
		else
			flyStep(ball)
		end
	end
end

-- after the Animator, before physics (same moment as WeaponFeel)
local function animate()
	for _, ball in balls do
		local party = ball.Party
		if party and near(ball.Land :: Vector3) then
			local t = workspace:GetServerTimeNow() - party.At
			local b = (t - T.FirstBeat) / T.Beat
			local pose = DANCES[(ball.Id :: number) % T.Dances + 1](b)
			local blend = math.clamp(t / 0.2, 0, 1)
			for char, d in party.Dancers do
				if char.Parent then
					poseDancer(d, pose, blend, b)
				end
			end
		end
	end
end

local function addBall(id: number?, points: { Vector3 }, land: Vector3?, hand: Vector3?): Ball
	local ball: Ball = {
		Id = id,
		Model = ballModel(),
		Points = points,
		Started = os.clock(),
		HandOffset = if hand then hand - points[1] else Vector3.zero,
		LandOffset = Vector3.zero,
		Rings = {},
		Landed = false,
	}
	if land then
		addRings(ball, land)
	end
	table.insert(balls, ball)
	if not renderConn then
		renderConn = RunService.RenderStepped:Connect(render)
		steppedConn = RunService.Stepped:Connect(animate)
	end
	return ball
end

local function findBall(id: any): Ball?
	for _, ball in balls do
		if ball.Id == id then
			return ball
		end
	end
	return nil
end

----------------------------------------------------------------------
-- the beat ring of the local dancer
----------------------------------------------------------------------
local mine: { Char: Model, Party: Party, At: number, EndAt: number, LastBeat: number, Combo: number }? = nil
local beatUi: any = nil
local inputConn: RBXScriptConnection? = nil
local beatConn: RBXScriptConnection? = nil

local function buildBeatUi()
	local holder = Theme.new("Frame", { Name = "BeatRing", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.6), Size = UDim2.fromOffset(300, 300), Active = false, Visible = false, ZIndex = 80, Parent = ctx.Gui })
	Theme.CustomScale(holder, function(scale, vp)
		scale.Scale = math.clamp(math.min(vp.X, vp.Y) / 700, 0.6, 1.2)
	end)
	local function ring(size: number, color: Color3, thickness: number): (Frame, UIStroke)
		local f = Theme.new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(size, size), Active = false, ZIndex = 81, Parent = holder })
		Theme.Corner(f, 200)
		return f, Theme.Stroke(f, color, thickness)
	end
	local target, targetStroke = ring(100, Color3.new(1, 1, 1), 10)
	local approach, approachStroke = ring(220, T.Color, 7)
	Theme.Label({ Text = "TAP ON THE BEAT!", TextSize = 32, TextStrokeTransparency = 0, Size = UDim2.new(1, 0, 0, 40), Position = UDim2.fromOffset(0, -12), ZIndex = 82, Parent = holder })
	local grade = Theme.Label({ Text = "", TextSize = 30, TextStrokeTransparency = 0, Size = UDim2.fromScale(1, 1), ZIndex = 83, Parent = holder })
	local bar = Theme.new("Frame", { BackgroundColor3 = Theme.Colors.Dark, BackgroundTransparency = 0.3, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 1), Size = UDim2.fromOffset(180, 14), ZIndex = 81, Parent = holder })
	Theme.Corner(bar, 7)
	local fill = Theme.new("Frame", { BackgroundColor3 = T.Color, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 82, Parent = bar })
	Theme.Corner(fill, 7)
	beatUi = { Holder = holder, Target = target, TargetStroke = targetStroke, Approach = approach, ApproachStroke = approachStroke, Grade = grade, Fill = fill }
end

local function tap()
	local m = mine
	if not m then
		return
	end
	local now = workspace:GetServerTimeNow()
	local beat, grade = T.Judge(m.At, m.LastBeat, now)
	if not beat then
		return
	end
	m.LastBeat = beat
	local label = beatUi.Grade
	if not grade then
		m.Combo = 0
		label.Text, label.TextColor3 = if now < T.BeatTime(m.At, beat) then "EARLY" else "LATE", Color3.fromRGB(255, 110, 110)
		return
	end
	ctx.Fire("WeaponAction", ID, "Beat", now)
	m.Combo += 1
	m.EndAt = T.Shorten(m.At, m.EndAt, grade.Cut)
	local perfect = grade == T.Perfect
	local color = if perfect then COLORS[3] else COLORS[4]
	label.Text, label.TextColor3 = if perfect then "PERFECT!" else "GOOD!", color
	beatUi.TargetStroke.Color = color
	Sounds.Play(if perfect then "WinRare" else "Notify", { Pitch = 1 + m.Combo * 0.12 })
	local root = rootOf(me.Character)
	if root then
		Feel.Impact(root.Position + Vector3.new(0, 2.5, 0), if perfect then 0.4 else 0.2, color)
	end
	Feel.Punch(if perfect then -6 else -3, 0.2)
end

local function beatStep()
	local m = mine
	if not m then
		return
	end
	if me.Character ~= m.Char then
		endBeat(m.Party)
		return
	end
	local now = workspace:GetServerTimeNow()
	local b = (now - m.At - T.FirstBeat) / T.Beat
	local left = if b < 0 then -b else math.ceil(b) - b -- beats until the next one you can hit
	local size = 100 + 130 * left
	beatUi.Holder.Visible = not (ctx.IsOpeningCrate and ctx.IsOpeningCrate())
	beatUi.Approach.Size = UDim2.fromOffset(size, size)
	beatUi.TargetStroke.Thickness = 10 + (if b < 0 then 0 else 10 * math.max(0, 4 * left - 3)) -- jumps on the beat
	beatUi.Fill.Size = UDim2.fromScale(math.clamp((m.EndAt - now) / T.Seconds, 0, 1), 1)
end

endBeat = function(party: Party)
	if not mine or mine.Party ~= party then
		return
	end
	mine = nil
	beatUi.Holder.Visible = false
	ContextActionService:UnbindAction("DanceBeat")
	if inputConn and beatConn then
		inputConn:Disconnect()
		beatConn:Disconnect()
		inputConn, beatConn = nil, nil
	end
end

local function startBeat(party: Party)
	if mine then
		endBeat(mine.Party)
	end
	if not beatUi then
		buildBeatUi()
	end
	mine = { Char = me.Character :: Model, Party = party, At = party.At, EndAt = party.At + T.Seconds, LastBeat = 0, Combo = 0 }
	beatUi.Grade.Text = ""
	beatUi.TargetStroke.Color = Color3.new(1, 1, 1)
	beatUi.Holder.Visible = true
	-- Space and A would also make the character jump when the dance is over
	ContextActionService:BindActionAtPriority("DanceBeat", function(_, state)
		if state == Enum.UserInputState.Begin then
			tap()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.Space, Enum.KeyCode.ButtonA, Enum.KeyCode.ButtonR2)
	-- anywhere on the screen counts, also on the FIRE and jump buttons
	inputConn = UserInputService.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			tap()
		end
	end)
	beatConn = RunService.RenderStepped:Connect(beatStep)
end

----------------------------------------------------------------------
-- the party starts / people stop dancing
----------------------------------------------------------------------
local function startParty(data: any)
	local land = data.Land
	if not near(land) then
		local far = findBall(data.Id)
		if far then
			removeBall(far)
		end
		return
	end
	local ball = findBall(data.Id) or addBall(data.Id, { land }, nil, nil)
	for _, p in ball.Rings do
		p:Destroy()
	end
	ball.Rings, ball.Land = {}, land
	local party: Party = { At = data.At, Hover = data.Hover, Beat = 0, Dancers = {}, Tiles = {}, Lights = {} }
	ball.Party = party
	local cast = caster()
	for x = -3, 3 do
		for z = -3, 3 do
			local offset = Vector3.new(x, 0, z) * 4.6
			if offset.Magnitude <= T.Radius then
				local hit = cast(land + offset + Vector3.new(0, 4, 0), Vector3.new(0, -8, 0))
				if hit then
					local tile = Feel.Part(Enum.PartType.Block, Vector3.new(0, 0.12, 0), CFrame.new(hit.Position + Vector3.new(0, 0.08, 0)), COLORS[(x + z * 2) % #COLORS + 1], 0.25)
					table.insert(party.Tiles, { Part = tile, Hue = x + z * 2, Far = offset.Magnitude })
				end
			end
		end
	end
	for i = 1, 6 do
		local color = COLORS[i % #COLORS + 1]
		table.insert(party.Lights, {
			Spot = disc(land, 1.8, color:Lerp(Color3.new(1, 1, 1), 0.4), 0.2, 0.3),
			Beam = Feel.Part(Enum.PartType.Block, Vector3.new(0.35, 0.35, 1), CFrame.new(land), color, 0.65),
			Phase = i / 6 * math.pi * 2,
		})
	end
	Feel.Impact(land + Vector3.new(0, 2, 0), 1, T.Color)
	Sounds.PlayAt("WinEpic", land)
	for _, char in data.Dancers do
		if typeof(char) == "Instance" and char:IsA("Model") then
			local dummy = if char.Name == "HaterDummy" then char.PrimaryPart else nil
			party.Dancers[char] = { Char = char, Joints = findJoints(char), Written = {}, Dummy = dummy, Home = if dummy then dummy.CFrame else CFrame.new() }
			Feel.Hold(char, nil)
			if char == me.Character then
				Feel.Kick(0.4)
				startBeat(party)
			end
		end
	end
end

local function stopDancers(chars: any, bow: boolean)
	for _, char in chars do
		for _, ball in balls do
			local party = ball.Party
			local d = party and party.Dancers[char]
			if party and d then
				party.Dancers[char] = nil
				restDancer(d)
				local root = rootOf(char)
				if bow and root and workspace:GetServerTimeNow() < party.At + T.Seconds - 0.2 then -- danced free
					Feel.Impact(root.Position, 0.6, COLORS[3])
					Feel.Flash(char, COLORS[3], 0.3)
					Sounds.PlayAt("RankUp", root.Position, { Volume = 0.7 })
				end
				if char == me.Character then
					endBeat(party)
				end
			end
		end
		if bow then
			Feel.Play(char, "DanceBow")
		end
	end
end

----------------------------------------------------------------------
-- throwing
----------------------------------------------------------------------
local preview: { Dots: { Part }, Ring: Part, Conn: RBXScriptConnection }? = nil

local function hidePreview()
	local p = preview
	if not p then
		return
	end
	preview = nil
	p.Conn:Disconnect()
	p.Ring:Destroy()
	for _, dot in p.Dots do
		dot:Destroy()
	end
end

local function showPreview()
	hidePreview()
	local dots = {}
	for i = 1, 14 do
		dots[i] = Feel.Part(Enum.PartType.Ball, Vector3.one * 0.45, CFrame.new(), COLORS[i % #COLORS + 1], 0.15)
	end
	local ring = disc(Vector3.zero, T.Radius, T.Color, 0.75, 0)
	local cast = caster()
	local function update()
		local root = rootOf(me.Character)
		if not root then
			return
		end
		local points, land = T.Path(root.Position + T.Hand, kit.Aim(Def.Range).Position, Def.Range, cast)
		for i, dot in dots do
			dot.CFrame = CFrame.new(T.Along(points, (#points - 1) * T.Dt * i / #dots))
		end
		ring.CFrame = CFrame.new((land or Vector3.new(0, -5000, 0)) + Vector3.new(0, 0.15, 0)) * FLAT
	end
	preview = { Dots = dots, Ring = ring, Conn = RunService.RenderStepped:Connect(update) }
	update()
end

-- the held ball is gone until the cooldown is over
local function hideHeld(char: Model?, seconds: number): (() -> ())?
	local tool = char and char:FindFirstChildOfClass("Tool")
	if not tool or tool:GetAttribute("WeaponId") ~= ID then
		return nil
	end
	local function show(alpha: number)
		for _, p in tool:GetDescendants() do
			if p:IsA("BasePart") and p:GetAttribute("Group") == "ball" then
				p.LocalTransparencyModifier = alpha
			end
		end
	end
	show(1)
	local done = false
	local function back()
		if done then
			return
		end
		done = true
		show(0)
		if tool.Parent == me.Character then
			Sounds.Play("Unlock", { Volume = 0.35 })
		end
	end
	task.delay(seconds - 0.1, back) -- before the next throw is possible
	return back
end

local function throwFx(char: Model?, from: Vector3)
	Feel.Play(char, "DiscoThrow")
	Sounds.PlayAt("Swing", from)
end

local function handOf(char: Model?): Vector3?
	local tool = char and char:FindFirstChildOfClass("Tool")
	local part = tool and (tool:FindFirstChild("BallCore") or tool:FindFirstChild("Handle")) :: BasePart?
	return if part then part.Position else nil
end

local function throw(target: Vector3)
	local char = me.Character
	local root = rootOf(char)
	if not root then
		return
	end
	readyAt = os.clock() + Def.Cooldown
	kit.SetCooldown("Primary", Def.Cooldown)
	kit.Send("Throw", target)
	local from = root.Position + T.Hand
	local points, land = T.Path(from, target, Def.Range, caster())
	addBall(nil, points, land, handOf(char))
	throwFx(char, from)
	local back = hideHeld(char, Def.Cooldown)
	refund = function()
		readyAt = 0
		kit.SetCooldown("Primary", 0)
		if back then
			back()
		end
	end
end

function DanceChallenge.Init(c: any, k: any)
	ctx, kit = c, k
	Feel.Styles.DiscoThrow = {
		{ 0.04, { RightShoulder = A(100, -10), Waist = A(16, -20), LeftShoulder = A(70) } },
		{ 0.12, { RightShoulder = A(-35, 15), Waist = A(-20, 22) } },
		{ 0.28, { RightShoulder = A(-45, 20), Waist = A(-24, 26) } },
		{ 0.48, {} },
	}
	Feel.Styles.DanceBow = {
		{ 0.15, { Waist = A(-50), Neck = A(-15), RightShoulder = A(40, 60), LeftShoulder = A(-35, 0, -35) } },
		{ 0.45, { Waist = A(-55), Neck = A(-15), RightShoulder = A(40, 60), LeftShoulder = A(-40, 0, -40) } },
		{ 0.75, {} },
	}
end

function DanceChallenge.Begin(button: string)
	local char = me.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if button ~= "Primary" or os.clock() < readyAt or not char or not hum or hum.SeatPart then
		return
	end
	for _, name in { "InViralRun", "InCloudClimb", "OnFerry", "Ascending" } do
		if char:GetAttribute(name) then
			return
		end
	end
	Feel.Hold(char, "OverheadHold", 1)
	Sounds.PlayAt("Whoosh", (rootOf(char) :: BasePart).Position)
	showPreview()
end

function DanceChallenge.End(_button: string, aim: any)
	if preview then
		hidePreview()
		throw(aim.Position)
	end
end

function DanceChallenge.Cancel()
	if preview then
		hidePreview()
		Feel.Hold(me.Character, nil)
	end
end

function DanceChallenge.Equip()
	local left = readyAt - os.clock()
	if left > 0 then
		kit.SetCooldown("Primary", left)
	end
end

DanceChallenge.Unequip = DanceChallenge.Cancel

function DanceChallenge.OnFx(kind: string, attacker: Player?, data: any)
	if kind == "Throw" then
		if attacker == me then
			-- our own ball already flies: from now on it has the server's id and lands where the server says
			local ball = findBall(nil)
			if ball then
				ball.Id = data.Id
				if data.Land and ball.Land then
					ball.LandOffset = data.Land - ball.Land
					addRings(ball, data.Land)
				elseif data.Land then
					addRings(ball, data.Land)
				end
				return
			end
		end
		if near(data.From) or near(data.To) then
			local char = attacker and attacker.Character
			local points, land = T.Path(data.From, data.To, Def.Range, caster())
			local ball = addBall(data.Id, points, data.Land or land, handOf(char))
			if data.Land and land then
				ball.LandOffset = data.Land - land
			end
			throwFx(char, data.From)
			hideHeld(char, Def.Cooldown)
		end
	elseif kind == "Gone" then
		local ball = findBall(data)
		if ball then
			Feel.Impact(ball.Model:GetPivot().Position, 0.2, T.Color)
			removeBall(ball)
		end
	elseif kind == "Pop" then
		startParty(data)
	elseif kind == "Done" then
		stopDancers(data, true)
	elseif kind == "Broken" then
		stopDancers(data, false)
	end
end

return DanceChallenge
