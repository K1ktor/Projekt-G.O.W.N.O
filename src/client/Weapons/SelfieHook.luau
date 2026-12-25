-- Selfie Hook (client). Press = the phone flies out at once. What it grabs decides the rest:
-- scenery + tap = zip there, scenery + hold = swing (Jump or letting go launches you), person = yanked to you + selfie.
-- The stick (rope) is drawn for everybody; moving is done only for the local character, which this client owns.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SpecialArea = require(Shared:WaitForChild("SpecialArea"))
local T = require(Shared:WaitForChild("Weapons"):WaitForChild("SelfieHook"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local ModelLibrary = require(Shared:WaitForChild("Models"):WaitForChild("ModelLibrary"))
local Feel = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("WeaponFeel"))

local SelfieHook = {}
local ctx: any
local kit: any
local me = Players.LocalPlayer
local readyAt = 0
local chain = 0 -- hooks in a row without touching the ground

local UP = Vector3.new(0, 1, 0)
local STOP_TEXT = {
	Loot = "🎒 No swinging with stolen stuff!",
	Base = "🛡️ You can't hook into this base!",
	Level = "🔒 That island is locked for you!",
	Seat = "🚗 Get out of the car first!",
	Area = "🚫 No swinging here!",
}
local CAPTIONS = { "SAY CHEESE!", "NEW BESTIE", "CAUGHT IN 4K", "#BLESSED", "NO FILTER", "TAGGED!" }

local function A(x: number, y: number?, z: number?): CFrame
	return CFrame.Angles(math.rad(x), math.rad(y or 0), math.rad(z or 0))
end
Feel.Styles.HookCast = {
	{ 0.04, { RightShoulder = A(12, 12), Waist = A(-10, 18), LeftShoulder = A(-30, 0, -25) } },
	{ 0.2, { RightShoulder = A(8, 8), Waist = A(-8, 14), LeftShoulder = A(-25, 0, -20) } },
	{ 0.4, {} },
}
-- pull them in, then arm out and a peace sign for the camera
Feel.Styles.HookYank = {
	{ 0.07, { RightShoulder = A(60, -35), Waist = A(18, -35), LeftShoulder = A(45) } },
	{ 0.28, { RightShoulder = A(50, -40), Waist = A(16, -38), LeftShoulder = A(40) } },
	{ 0.42, { RightShoulder = A(35, 25), Waist = A(8, 22), LeftShoulder = A(150, 0, -25), Neck = A(0, -15, 14) } },
	{ 1, { RightShoulder = A(35, 25), Waist = A(8, 22), LeftShoulder = A(155, 0, -25), Neck = A(0, -15, 14) } },
	{ 1.2, {} },
}

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end
local function unit(v: Vector3, other: Vector3): Vector3
	return if v.Magnitude > 0.05 then v.Unit else other
end
local function rootOf(char: Model?): BasePart?
	return char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
end

----------------------------------------------------------------------
-- the stick: telescopic tubes from the hand to the flying phone, one per character
----------------------------------------------------------------------
local TUBES = 5
local TUBE_COLORS = { Color3.fromRGB(215, 226, 242), Color3.fromRGB(41, 184, 255), Color3.fromRGB(255, 79, 163) }
type Rope = {
	Char: Model,
	Tool: Tool,
	Head: Model,
	Tubes: { BasePart },
	Pos: Vector3,
	Goal: Vector3,
	Follow: BasePart?,
	Phase: string, -- "Out" | "Stuck" | "Back"
	Until: number, -- latest end of "Stuck"
	OnHit: () -> (),
}
local ropes: { [Model]: Rope } = {}
local ropeConn: RBXScriptConnection? = nil
local headTemplate: Model? = nil

local function showPhone(tool: Tool, shown: boolean)
	for _, p in tool:GetChildren() do
		if p:IsA("BasePart") and string.sub(p.Name, 1, 5) == "Phone" then
			p.LocalTransparencyModifier = if shown then 0 else 1
		end
	end
end

local function dropRope(char: Model)
	local r = ropes[char]
	if r then
		ropes[char] = nil
		r.Head:Destroy()
		for _, t in r.Tubes do
			t:Destroy()
		end
		showPhone(r.Tool, true)
	end
end

local function drawRopes(dt: number)
	local now = os.clock()
	for char, r in ropes do
		if not char.Parent or r.Tool.Parent ~= char then
			dropRope(char)
			continue
		end
		local hand = kit.Muzzle(r.Tool)
		if not hand then
			dropRope(char)
			continue
		end
		if r.Phase == "Stuck" then
			if r.Follow and r.Follow.Parent then
				r.Goal = r.Follow.Position
			end
			r.Pos = r.Goal
			if now > r.Until then
				r.Phase = "Back"
			end
		else
			local out = r.Phase == "Out"
			if out and r.Follow and r.Follow.Parent then
				r.Goal = r.Follow.Position
			end
			local goal = if out then r.Goal else hand
			local left = goal - r.Pos
			local step = (if out then T.HookSpeed else T.BackSpeed) * dt
			if left.Magnitude > step then
				r.Pos += left.Unit * step
			elseif out then
				r.Pos = goal
				r.Phase = "Stuck"
				r.OnHit()
			else
				dropRope(char)
				continue
			end
		end
		local line = r.Pos - hand
		local len = line.Magnitude
		local dir = unit(line, Vector3.new(0, 0, -1))
		local look = CFrame.lookAt(r.Pos, r.Pos + dir)
		r.Head:PivotTo(look * CFrame.Angles(0, 0, if r.Phase == "Stuck" then 0 else now * 25))
		for i, tube in r.Tubes do
			local width = 0.42 - i * 0.055
			tube.Size = Vector3.new(len / TUBES + 0.1, width, width)
			tube.CFrame = CFrame.lookAt(hand + dir * len * (i - 0.5) / TUBES, r.Pos + dir) * A(0, 90)
		end
	end
	if next(ropes) == nil and ropeConn then
		ropeConn:Disconnect()
		ropeConn = nil
	end
end

-- follow = a body the phone chases; onHit runs when it gets there
local function throwRope(char: Model, tool: Tool, goal: Vector3, follow: BasePart?, stuck: number, onHit: () -> ()): Rope?
	dropRope(char)
	if not headTemplate then
		headTemplate = ModelLibrary.Weapon("selfie_hook_head", { anchored = true })
		for _, p in if headTemplate then headTemplate:GetDescendants() else {} do
			if p:IsA("BasePart") then
				p.CanQuery = false -- or the aim ray would hit it
			end
		end
	end
	local hand = kit.Muzzle(tool)
	if not headTemplate or not hand then
		return nil
	end
	local head = headTemplate:Clone()
	head:PivotTo(CFrame.new(hand))
	head.Parent = workspace.CurrentCamera
	local tubes = {}
	for i = 1, TUBES do
		local tube = Feel.Part(Enum.PartType.Cylinder, Vector3.new(0.1, 0.3, 0.3), CFrame.new(hand), TUBE_COLORS[(i - 1) % #TUBE_COLORS + 1], 0)
		tube.Material = Enum.Material.SmoothPlastic
		table.insert(tubes, tube)
	end
	local rope: Rope = { Char = char, Tool = tool, Head = head, Tubes = tubes, Pos = hand, Goal = goal, Follow = follow, Phase = "Out", Until = os.clock() + stuck + 0.3, OnHit = onHit }
	ropes[char] = rope
	showPhone(tool, false)
	if not ropeConn then
		ropeConn = RunService.RenderStepped:Connect(drawRopes)
	end
	return rope
end

-- the phone stays on a yanked person until they have arrived
local function hold(from: Vector3, to: Vector3): number
	return (to - from).Magnitude / T.HookSpeed + 0.45
end

local function ropeBack(char: Model?)
	local r = char and ropes[char]
	if r then
		r.Phase = "Back"
	end
end

----------------------------------------------------------------------
-- moving the local character. We keep our own velocity (Move.V), because a falling Humanoid brakes hard;
-- when the real one differs a lot, something hit us (a wall, a weapon) and the real one wins.
----------------------------------------------------------------------
type Move = {
	Char: Model,
	Root: BasePart,
	Hum: Humanoid,
	Mode: string, -- "Zip" | "Swing" | "Glide"
	Button: string,
	V: Vector3,
	Extra: Vector3, -- added to V this frame only: no sagging in a zip, the stick's pull in a swing
	At: number, -- start of the mode
	Point: Vector3,
	Goal: Vector3,
	Hop: Vector3, -- velocity at the end of a zip
	Vault: Vector3?, -- keep pushing over the ledge
	Best: number, -- zip: closest so far, and when
	BestAt: number,
	Speed: number,
	Length: number, -- swing
	MaxLength: number,
	Taut: boolean,
}
local move: Move? = nil
local moveConns: { RBXScriptConnection } = {}
local released: { [string]: boolean } = {} -- buttons let go since their press
local pressedAt: { [string]: number } = {}

local function endMove()
	if not move then
		return
	end
	move = nil
	for _, c in moveConns do
		c:Disconnect()
	end
	table.clear(moveConns)
	Feel.Hold(me.Character, nil)
	ropeBack(me.Character)
	kit.Send("Land")
end

local function blocked(char: Model, hum: Humanoid, root: BasePart): boolean
	if hum.Health <= 0 or hum.PlatformStand or hum.SeatPart or root.Anchored or not root.Parent or char:GetAttribute("Knocked") then
		return true
	end
	return SpecialArea(char)
end

local function carrying(): boolean
	return me:GetAttribute("CarryingInfluencer") ~= nil or me:GetAttribute("CarryingSwellCrate") ~= nil
end

-- chaining hooks raises the limit
local function capped(v: Vector3, limit: number): Vector3
	limit += math.min(chain, T.ChainMax) * T.ChainSpeed
	return if v.Magnitude > limit then v.Unit * limit else v
end

local function glide(m: Move, velocity: Vector3, vault: Vector3?)
	m.Vault = vault
	m.Mode, m.At = "Glide", os.clock()
	m.V = capped(velocity, T.MaxSpeed)
	Feel.Hold(m.Char, nil)
	ropeBack(m.Char)
	kit.Send("Release")
	Sounds.PlayAt("Whoosh", m.Root.Position, { Pitch = 1.25 })
	if m.V.Magnitude > 45 then
		Feel.Trail(m.Root, 0.6, T.Color, 2.5)
	end
end

local function jumpOut(m: Move)
	glide(m, m.V * T.JumpGain + UP * T.JumpUp)
	Feel.Punch(10, 0.4)
	Sounds.PlayAt("JumpLaunch", m.Root.Position, { Pitch = 1.3 })
end

local function zipStep(m: Move, now: number, dt: number): Vector3
	local to = m.Goal - m.Root.Position
	local d = to.Magnitude
	if d < m.Best - 0.5 then
		m.Best, m.BestAt = d, now
	end
	m.Speed = math.min(T.ZipSpeed, m.Speed + T.ZipAccel * dt)
	if d < math.max(3, m.Speed * dt * 1.5) or now - m.BestAt > 0.2 then
		glide(m, m.Hop, m.Vault)
		return m.V
	end
	return (to + UP * d * T.ZipLift).Unit * m.Speed
end

local function swingStep(m: Move, now: number, dt: number, v: Vector3): Vector3
	local arm = m.Root.Position - m.Point
	local dist = arm.Magnitude
	local out = unit(arm, -UP)
	local rate = if m.Length > m.MaxLength then 45 else T.SwingReel
	m.Length = math.max(math.min(T.SwingMinLength, m.Length), m.Length - rate * dt)
	local steer = m.Hum.MoveDirection
	v += (steer - out * steer:Dot(out)) * T.SwingAccel * dt
	if dist > m.Length then
		local speed = v.Magnitude
		v -= out * math.max(0, v:Dot(out))
		if not m.Taut then -- the first pull turns the fall into a swing instead of eating it
			m.Taut = true
			v = unit(v, Vector3.zero) * math.max(v.Magnitude, speed * 0.85)
		end
		m.Extra = out * -math.min((dist - m.Length) * 8, 45)
	end
	v = capped(v, T.SwingMax)
	if v.Magnitude < T.PumpBelow and out.Y < -0.5 then
		v += unit(v, Vector3.zero) * T.SwingPump * dt
	end
	m.V = v
	local minimum = if m.Button == "Alt" then T.AltMinSwing else 0
	if (released[m.Button] and now - m.At >= minimum) or now - m.At > T.SwingSeconds then
		glide(m, v)
	end
	return m.V
end

local function glideStep(m: Move, now: number, dt: number, v: Vector3): Vector3?
	local state = m.Hum:GetState()
	if state == Enum.HumanoidStateType.Climbing or state == Enum.HumanoidStateType.Swimming then
		return nil
	end
	if now - m.At > T.GlideSeconds or (now - m.At > 0.15 and m.Hum.FloorMaterial ~= Enum.Material.Air) then
		if v.Magnitude > 45 then
			Sounds.PlayAt("Land", m.Root.Position)
			Feel.Kick(0.15)
		end
		chain = 0
		return nil
	end
	if m.Vault and now - m.At < 0.6 then
		return m.Vault + UP * v.Y
	end
	local side = flat(v)
	local speed = side.Magnitude
	side += m.Hum.MoveDirection * 55 * dt
	if side.Magnitude > math.max(speed, 24) then
		side = side.Unit * math.max(speed, 24)
	end
	return side * (1 - 0.25 * dt) + UP * v.Y
end

local function step(dt: number)
	local m = move
	if not m then
		return
	end
	if me.Character ~= m.Char or blocked(m.Char, m.Hum, m.Root) then
		endMove()
		return
	end
	local now = os.clock()
	local g = UP * workspace.Gravity * dt
	local v = m.V - g -- what gravity should have made of it
	local real = m.Root.AssemblyLinearVelocity
	if now - m.At > 0.1 and (real - v - m.Extra).Magnitude > math.max(14, v.Magnitude * 0.25) then
		v = real
	end
	m.Extra = Vector3.zero
	local nextV: Vector3? = v
	if m.Mode == "Zip" then
		nextV = zipStep(m, now, dt)
		m.Extra = if m.Mode == "Zip" then g else Vector3.zero
	elseif m.Mode == "Swing" then
		nextV = swingStep(m, now, dt, v)
	else
		nextV = glideStep(m, now, dt, v)
	end
	if not nextV then
		endMove()
		return
	end
	m.V = nextV
	m.Root.AssemblyLinearVelocity = nextV + m.Extra
	if m.Mode ~= "Zip" and nextV.Magnitude > 45 then
		Feel.Punch(math.min((nextV.Magnitude - 45) / 6, 11), 0.25) -- the view widens with speed
	end
end

-- where a zip ends and the hop that gets you onto the thing you hit
local function zipPlan(root: BasePart, point: Vector3, normal: Vector3): (Vector3, Vector3, Vector3?)
	local ahead = unit(flat(point - root.Position), root.CFrame.LookVector)
	if normal.Y > 0.6 then
		return point + UP * 3, ahead * 24 + UP * 20, nil
	elseif normal.Y < -0.5 then
		return point - UP * 4, ahead * 20, nil
	end
	local out = unit(flat(normal), -ahead)
	local goal = point + out * 2.2
	local above = point - out * 1.5 + UP * T.LedgeReach
	local top = T.Cast(above, point - out * 1.5)
	if top and top.Normal.Y > 0.6 then
		local y = top.Position.Y + 3.5
		local clear = T.Cast(Vector3.new(goal.X, y, goal.Z), Vector3.new(above.X, y, above.Z)) == nil
		if clear then
			local rise = math.max(y - goal.Y, 0) + 1
			return goal, UP * math.sqrt(2 * workspace.Gravity * rise), out * -20
		end
	end
	return goal, out * 8 + UP * 34, nil
end

local function startMove(button: string, point: Vector3, normal: Vector3)
	local char = me.Character
	local root = rootOf(char)
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not char or not root or not hum or blocked(char, hum, root) then
		ropeBack(char)
		return
	end
	local now = os.clock()
	local grounded = hum.FloorMaterial ~= Enum.Material.Air
	chain = if grounded then 0 else chain + 1
	if grounded then
		hum:ChangeState(Enum.HumanoidStateType.Jumping)
	end
	local goal, hop, vault = zipPlan(root, point, normal)
	local dist = (point - root.Position).Magnitude
	local ahead = unit(flat(point - root.Position), root.CFrame.LookVector)
	local v = root.AssemblyLinearVelocity
	-- the lowest point of the swing stays above the ground
	local floor = T.Cast(point - UP * 0.5, point - UP * 120)
	local maxLength = if floor then math.max(T.SwingMinLength, point.Y - floor.Position.Y - 5) else 120
	local m: Move = {
		Char = char, Root = root, Hum = hum, Mode = "Zip", Button = button, V = v, Extra = Vector3.zero, At = now, Point = point, Goal = goal, Hop = hop, Vault = vault,
		Best = math.huge, BestAt = now, Speed = math.clamp(v:Dot(ahead), T.ZipStart, T.ZipSpeed), Length = dist, MaxLength = maxLength, Taut = false,
	}
	-- swinging needs something above you
	if (button == "Alt" or not released[button]) and point.Y > root.Position.Y + 6 then
		m.Mode = "Swing"
		if grounded then
			m.V = v + ahead * 40 + UP * 42
		end
	end
	Feel.Hold(char, "Hang", 1)
	Feel.Punch(9, 0.35)
	Sounds.PlayAt("JumpLaunch", root.Position, { Pitch = 1.1 + math.min(chain, T.ChainMax) * 0.12 })
	move = m
	table.insert(moveConns, RunService.PreSimulation:Connect(step))
	-- holding the jump key repeats the request, only a fresh press counts
	local lastJump = now
	table.insert(moveConns, UserInputService.JumpRequest:Connect(function()
		local t = os.clock()
		local fresh = t - lastJump > 0.12
		lastJump = t
		if fresh and move == m and m.Mode ~= "Glide" then
			jumpOut(m)
		end
	end))
end

----------------------------------------------------------------------
-- firing
----------------------------------------------------------------------
-- the person nearest to the line of the throw
local function pickTarget(from: Vector3, dir: Vector3, reach: number, assist: number): (Model?, BasePart?)
	local best, model, part = assist, nil, nil
	local function try(m: Model, root: BasePart?)
		if root then
			local along, beside = T.Beside(from, dir, root.Position)
			if along > 1 and along < reach + 2 and beside < best then
				best, model, part = beside, m, root
			end
		end
	end
	for _, p in Players:GetPlayers() do
		local char = p.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if p ~= me and char and hum and hum.Health > 0 and not char:GetAttribute("Knocked") then
			try(char, rootOf(char))
		end
	end
	local dummies = workspace:FindFirstChild("HaterDummies")
	for _, d in if dummies then dummies:GetChildren() else {} do
		local root = d:FindFirstChild("Root") :: BasePart?
		if root and root.Anchored then -- a beaten one is loose
			try(d :: Model, root)
		end
	end
	return model, part
end

local function cooldown(seconds: number)
	readyAt = os.clock() + seconds
	kit.SetCooldown("Primary", seconds)
end

local function clank(pos: Vector3)
	Feel.Impact(pos, 0.1, T.Color)
	Sounds.PlayAt("Tick", pos, { Pitch = 0.7 })
end

local function shutter(pos: Vector3)
	Feel.Impact(pos, 0.25, Color3.new(1, 1, 1))
	Sounds.PlayAt("Camera", pos)
end

-- what a throw would grab: a person, scenery or nothing
type Grab = { Model: Model?, Part: BasePart?, Hit: RaycastResult?, Anchor: boolean, Point: Vector3 }
local function grab(aim: any, range: number): Grab
	local from, dir = aim.Origin, aim.Direction
	local hit = T.Cast(from, from + dir * range)
	local model, part = pickTarget(from, dir, if hit then hit.Distance else range, if aim.Touch then T.AssistTouch else T.AssistMouse)
	local giant = hit and hit.Instance:FindFirstAncestor("HaterDummy")
	if giant and giant:GetAttribute("Giant") then -- the server boss is hit wherever the stick touches him
		model, part = giant :: Model, giant:FindFirstChild("Root") :: BasePart?
	end
	return {
		Model = model,
		Part = part,
		Hit = hit,
		Anchor = not part and hit ~= nil and T.IsAnchor(hit.Instance :: BasePart),
		Point = if part then part.Position elseif hit then hit.Position else from + dir * range,
	}
end

-- the dot, only while the stick is in the hand
local marker: Part? = nil
local markerColor = { Anchor = T.Color, Person = Color3.fromRGB(255, 79, 163) }
local function runMarker(range: number)
	local dot = Feel.Part(Enum.PartType.Ball, Vector3.one, CFrame.new(), T.Color, 1)
	dot.Name = "HookMarker"
	marker = dot
	while marker == dot do
		local g = grab(kit.Aim(range), range)
		dot.Transparency = if (g.Part or g.Anchor) and kit.CanUse() then 0.15 else 1
		dot.Color = if g.Part then markerColor.Person else markerColor.Anchor
		dot.Position = if g.Part then g.Point + UP * 4 else g.Point
		dot.Size = Vector3.one * math.clamp((g.Point - workspace.CurrentCamera.CFrame.Position).Magnitude * 0.018, 0.5, 1.6)
		task.wait(0.05)
	end
	dot:Destroy()
end

local function shoot(button: string, aim: any)
	local char, tool, def = me.Character, kit.Tool(), kit.Def()
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not char or not tool or not hum then
		return
	end
	if hum.SeatPart then
		ctx.Toast(STOP_TEXT.Seat)
		return
	end
	endMove() -- a new hook out of a glide keeps the speed, the body still has it
	local g = grab(aim, def.Range)
	local from, point, part, hit, anchor = aim.Origin, g.Point, g.Part, g.Hit, g.Anchor
	kit.Send("Fire", { From = from, Point = point, Target = g.Model, Anchor = anchor })
	cooldown(if part or anchor then def.Cooldown else T.MissCooldown)

	Feel.Play(char, "HookCast")
	Sounds.PlayAt("Whoosh", from, { Pitch = 1.5 })
	throwRope(char, tool, point, part, if part then hold(from, point) elseif anchor then T.SwingSeconds else 0, function()
		if part then
			shutter(part.Position)
			Feel.Play(char, "HookYank")
			Feel.Kick(0.2)
		elseif anchor and hit then
			shutter(point)
			if carrying() then
				ctx.Toast(STOP_TEXT.Loot)
				ropeBack(char)
			else
				startMove(button, point, hit.Normal)
			end
		else
			if hit then
				clank(point)
			else
				Sounds.PlayAt("Robbed", point, { Volume = 0.35, Pitch = 1.2 })
			end
			ropeBack(char)
		end
	end)
end

function SelfieHook.Init(c: any, k: any)
	ctx, kit = c, k
end

function SelfieHook.Begin(button: string, aim: any)
	if move and move.Mode ~= "Glide" then
		return
	end
	released[button], pressedAt[button] = false, os.clock()
	local wait = readyAt - os.clock()
	if wait <= 0 then
		shoot(button, aim)
	elseif wait < 0.2 then -- pressed a moment too early: it still counts
		task.delay(wait, function()
			if kit.CanUse() and os.clock() >= readyAt then
				shoot(button, kit.Aim(kit.Def().Range, aim.Touch))
			end
		end)
	end
end

function SelfieHook.End(button: string)
	released[button] = true
	local m = move
	if m and m.Mode == "Swing" and m.Button == button and button == "Primary" and os.clock() - pressedAt[button] < T.TapTime then
		m.Mode, m.At, m.BestAt = "Zip", os.clock(), os.clock() -- it was a tap after all
	end
end

SelfieHook.Cancel = SelfieHook.End

function SelfieHook.Equip(_tool: Tool, def: any)
	chain = 0
	task.spawn(runMarker, def.Range)
end

function SelfieHook.Unequip()
	marker = nil
	endMove()
	if me.Character then
		dropRope(me.Character)
	end
end

----------------------------------------------------------------------
-- from the server
----------------------------------------------------------------------
-- the victim's own client flies them exactly to the shooter
local yankToken = 0
local function beYanked(velocity: Vector3, seconds: number)
	endMove()
	local root = rootOf(me.Character)
	if not root or root.Anchored then
		return
	end
	yankToken += 1
	local token = yankToken
	local ends = os.clock() + seconds
	root.AssemblyLinearVelocity = velocity
	local conn: RBXScriptConnection
	conn = RunService.PreSimulation:Connect(function()
		local v = root.AssemblyLinearVelocity
		if token ~= yankToken or not root.Parent or root.Anchored or flat(v).Magnitude < flat(velocity).Magnitude * 0.5 then
			conn:Disconnect() -- a wall in the way, or a newer pull
		elseif os.clock() >= ends then
			conn:Disconnect()
			root.AssemblyLinearVelocity = UP * 14
		else
			root.AssemblyLinearVelocity = flat(velocity) + UP * v.Y
		end
	end)
end

local function polaroid(root: BasePart, userId: number)
	local bb = Instance.new("BillboardGui")
	bb.Name = "SelfiePolaroid"
	bb.Size = UDim2.fromScale(4.2, 5)
	bb.StudsOffset = Vector3.new(0, 5, 0)
	bb.MaxDistance = 120
	bb.Adornee = root
	local card = Instance.new("Frame")
	card.Size = UDim2.fromScale(1, 1)
	card.Rotation = math.random(-14, 14)
	card.BackgroundColor3 = Color3.new(1, 1, 1)
	card.BorderSizePixel = 0
	card.Parent = bb
	local photo: any = Instance.new(if userId > 0 then "ImageLabel" else "TextLabel")
	photo.Position = UDim2.fromScale(0.08, 0.07)
	photo.Size = UDim2.fromScale(0.84, 0.68)
	photo.BackgroundColor3 = T.Color
	photo.BorderSizePixel = 0
	if userId > 0 then
		photo.Image = "rbxthumb://type=AvatarHeadShot&id=" .. userId .. "&w=150&h=150"
	else
		photo.Text = "😡"
		photo.TextScaled = true
	end
	photo.Parent = card
	local caption = Instance.new("TextLabel")
	caption.Position = UDim2.fromScale(0.05, 0.78)
	caption.Size = UDim2.fromScale(0.9, 0.18)
	caption.BackgroundTransparency = 1
	caption.Font = Enum.Font.FredokaOne
	caption.TextScaled = true
	caption.TextColor3 = Color3.fromRGB(40, 40, 60)
	caption.Text = CAPTIONS[math.random(#CAPTIONS)]
	caption.Parent = card
	bb.Parent = workspace.CurrentCamera
	Feel.Tween(bb, 1.4, { StudsOffset = Vector3.new(0, 8, 0) })
	Debris:AddItem(bb, 1.6)
end

local function selfie(attacker: Player?, data: any)
	task.delay(tonumber(data.After) or 0, function()
		local char = attacker and attacker.Character
		local at = rootOf(char)
		local root = data.Root
		if typeof(root) ~= "Instance" or not root.Parent then
			return
		end
		local cam = workspace.CurrentCamera
		if (cam.CFrame.Position - root.Position).Magnitude > 200 then
			return
		end
		Feel.Flash(char, nil, 0.35)
		Feel.Flash(root.Parent, nil, 0.35)
		Feel.Impact(if at then at.Position:Lerp(root.Position, 0.5) + UP * 2 else root.Position, 0.5, Color3.new(1, 1, 1))
		Sounds.PlayAt("Camera", root.Position, { Pitch = 0.9 })
		polaroid(root, tonumber(data.UserId) or 0)
		if attacker == me or root.Parent == me.Character then
			ctx.Effects.Flash(Color3.new(1, 1, 1), 0.22, 0.3)
		end
	end)
end

function SelfieHook.OnFx(kind: string, attacker: Player?, data: any)
	local char = attacker and attacker.Character
	if kind == "Fire" and char and typeof(data.Point) == "Vector3" then
		local tool = char:FindFirstChildOfClass("Tool")
		local hand = tool and kit.Muzzle(tool)
		if not tool or not hand or (workspace.CurrentCamera.CFrame.Position - hand).Magnitude > 250 then
			return
		end
		Feel.Play(char, "HookCast")
		Sounds.PlayAt("Whoosh", hand, { Pitch = 1.5 })
		throwRope(char, tool, data.Point, data.Root, if data.Stay then T.SwingSeconds elseif data.Root then hold(hand, data.Point) else 0, function()
			if data.Root then
				shutter(data.Root.Position)
				Feel.Play(char, "HookYank")
			elseif data.Stay then
				shutter(data.Point)
				Feel.Hold(char, "Hang", 1)
			else
				ropeBack(char)
			end
		end)
	elseif kind == "Release" and char then
		Feel.Hold(char, nil)
		ropeBack(char)
	elseif kind == "Yank" and typeof(data.Velocity) == "Vector3" then
		beYanked(data.Velocity, tonumber(data.Time) or 0.4)
	elseif kind == "Selfie" then
		selfie(attacker, data)
	elseif kind == "Stop" then
		ropeBack(me.Character)
		local root = rootOf(me.Character)
		if move and root and typeof(data.To) == "Vector3" then -- bounce off the invisible border
			local away = unit(flat(data.To - root.Position), Vector3.zero)
			root.CFrame = root.CFrame.Rotation + data.To
			root.AssemblyLinearVelocity = away * 30 + UP * 20
		end
		endMove()
		if STOP_TEXT[data.Reason] then
			ctx.Toast(STOP_TEXT[data.Reason])
			Sounds.Play("Denied")
		end
	end
end

return SelfieHook
