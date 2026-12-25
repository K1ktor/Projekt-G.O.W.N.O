-- RedButton.client: draws the gags of the DO NOT PRESS button (Shared/RedButtonPlan) for everybody who is near, and moves
-- my own character when I am part of one. RedButtonService picks the gag and who is moved, and writes the sign.
-- A gag = a function in GAGS; it runs in its own thread, puts everything into run.Folder and is over when it returns.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Plan = require(Shared:WaitForChild("RedButtonPlan"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local SpecialArea = require(Shared:WaitForChild("SpecialArea"))
local UI = script.Parent:WaitForChild("UI")
local Feel = require(UI:WaitForChild("WeaponFeel"))
local SpeechBubble = require(UI:WaitForChild("SpeechBubble"))

local me = Players.LocalPlayer
local CF = Plan.CFrame()
local FRONT = CF.LookVector
local BALL, BLOCK, TUBE = Enum.PartType.Ball, Enum.PartType.Block, Enum.PartType.Cylinder
local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2) -- a cylinder lies on its X axis
local FACING = CFrame.Angles(0, math.pi / 2, 0) -- a cylinder along Z
local GRAVITY = 196.2

local RED, WHITE, DARK, YELLOW = Color3.fromRGB(240, 36, 60), Color3.fromRGB(246, 246, 251), Color3.fromRGB(27, 29, 42), Color3.fromRGB(255, 210, 63)
local STEEL, ORANGE, SKIN, BLUE = Color3.fromRGB(141, 149, 168), Color3.fromRGB(255, 140, 40), Color3.fromRGB(255, 205, 170), Color3.fromRGB(45, 70, 150)

type Run = { Folder: Folder, Rng: Random, Moved: { Player }, Mine: boolean, Quality: string, Button: BasePart?, Beacon: BasePart?, Undo: { () -> () } }
type Thing = { Parts: { BasePart }, Offsets: { CFrame } }

local current: Run? = nil

----------------------------------------------------------------------
-- Tools
----------------------------------------------------------------------
local function alive(run: Run): boolean
	return current == run
end

-- fn(seconds since start, dt) every frame; false = somebody pressed again, stop
local function during(run: Run, seconds: number, fn: (number, number) -> ()): boolean
	local t = 0
	while t < seconds do
		local dt = RunService.Heartbeat:Wait()
		if not alive(run) then
			return false
		end
		t = math.min(t + dt, seconds)
		fn(t, dt)
	end
	return true
end

local function rest(run: Run, seconds: number): boolean
	task.wait(seconds)
	return alive(run)
end

local function part(run: Run, shape: Enum.PartType, size: Vector3, cf: CFrame, color: Color3, neon: boolean?): Part
	local p = Instance.new("Part")
	p.Shape = shape
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = if neon then Enum.Material.Neon else Enum.Material.SmoothPlastic
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Anchored = true
	p.CanCollide, p.CanTouch, p.CanQuery = false, false, false
	p.CastShadow = not neon and size.X * size.Y * size.Z > 8
	p.Parent = run.Folder
	return p
end

-- several parts that move together: { shape, size, offset, color, neon? }
local function thing(run: Run, list: { { any } }, cf: CFrame): Thing
	local out: Thing = { Parts = {}, Offsets = {} }
	for _, d in list do
		table.insert(out.Parts, part(run, d[1], d[2], cf * d[3], d[4], d[5]))
		table.insert(out.Offsets, d[3])
	end
	return out
end

local function move(th: Thing, cf: CFrame)
	for i, p in th.Parts do
		p.CFrame = cf * th.Offsets[i]
	end
end

local function drop(th: Thing)
	for _, p in th.Parts do
		p:Destroy()
	end
end

local function at(x: number, y: number, z: number): CFrame
	return CF * CFrame.new(x, y, z)
end

local function puff(run: Run, pos: Vector3, color: ColorSequence, n: number, speed: number, size: number, gravity: number, life: number)
	if run.Quality == "Off" then
		return
	end
	local p = part(run, BLOCK, Vector3.one, CFrame.new(pos), WHITE)
	p.Transparency = 1
	local e = Instance.new("ParticleEmitter")
	e.Color = color
	e.Size = NumberSequence.new(size, size * 0.6)
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.7, 0.1), NumberSequenceKeypoint.new(1, 1) })
	e.Lifetime = NumberRange.new(life * 0.6, life)
	e.Speed = NumberRange.new(speed * 0.4, speed)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-200, 200)
	e.Acceleration = Vector3.new(0, -gravity, 0)
	e.Enabled = false
	e.Parent = p
	e:Emit(if run.Quality == "Low" then n // 2 else n)
end

local CONFETTI = { RED, YELLOW, Color3.fromRGB(55, 214, 255), Color3.fromRGB(90, 230, 120), Color3.fromRGB(255, 90, 168) }
local function confetti(run: Run, pos: Vector3)
	for _, c in CONFETTI do
		puff(run, pos, ColorSequence.new(c), 14, 42, 0.6, 30, 3)
	end
end

local function easeOut(k: number): number
	return 1 - (1 - k) ^ 3
end

-- 0 -> 1 with a little too much in the middle
local function pop(k: number): number
	local x = math.clamp(k, 0, 1) - 1
	return 1 + 2.7 * x ^ 3 + 1.7 * x ^ 2
end

local function bodyOf(p: Player): (BasePart?, BasePart?)
	local char = p.Character
	local root, head = char and char:FindFirstChild("HumanoidRootPart"), char and char:FindFirstChild("Head")
	return if root and root:IsA("BasePart") then root else nil, if head and head:IsA("BasePart") then head else nil
end

----------------------------------------------------------------------
-- My own character
----------------------------------------------------------------------
local function myBody(run: Run): (Humanoid?, BasePart?)
	local char = me.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = bodyOf(me)
	if not run.Mine or not char or not hum or not root or root.Anchored or hum.Health <= 0 or hum.SeatPart or hum.PlatformStand then
		return nil, nil
	end
	if char:GetAttribute("Knocked") or char:GetAttribute("Pinned") or SpecialArea(char) then
		return nil, nil
	end
	return hum, root
end

local function ground(run: Run, root: BasePart): Vector3
	return Vector3.new(root.Position.X, Plan.Y, root.Position.Z)
end

local function hop(run: Run, up: number)
	local hum, root = myBody(run)
	if hum and root then
		hum:ChangeState(Enum.HumanoidStateType.Jumping) -- this state writes its own velocity first
		task.wait()
		local v = root.AssemblyLinearVelocity
		root.AssemblyLinearVelocity = Vector3.new(v.X, up, v.Z)
	end
end

-- in the air above `over`: no drifting away while somebody holds the stick
local function steer(root: BasePart, over: Vector3, up: number?)
	local d = over - root.Position
	root.AssemblyLinearVelocity = Vector3.new(d.X * 4, up or root.AssemblyLinearVelocity.Y, d.Z * 4)
end

-- until I am down again
local function fall(run: Run, over: Vector3)
	local t = 0
	while t < 2 do
		t += RunService.Heartbeat:Wait()
		local _, root = myBody(run)
		if not root or root.Position.Y < over.Y + 5 then
			return
		end
		steer(root, over)
	end
end

local function slap()
	local run = current
	local hum, root = nil :: Humanoid?, nil :: BasePart?
	if run then
		hum, root = myBody(run)
	end
	if not hum or not root or not Plan.InGlove(CF:PointToObjectSpace(root.Position)) then
		return
	end
	local G = Plan.Glove
	local char = me.Character :: Model
	hum.PlatformStand = true
	Feel.Launch(FRONT * G.Out + Vector3.new(0, G.Up, 0), CF.RightVector * 9)
	Feel.Kick(1)
	task.delay(G.Down, function()
		-- a weapon may have knocked me down since: then it is not mine to get up
		if me.Character == char and hum.Health > 0 and root.Parent and not char:GetAttribute("Knocked") and not hum.SeatPart then
			Feel.StandUp(hum, root)
		end
	end)
end

----------------------------------------------------------------------
-- Gags
----------------------------------------------------------------------
local GAGS: { [string]: (Run) -> () } = {}

function GAGS.glove(run)
	local G, H = Plan.Glove, Plan.Hatch
	Sounds.PlayAt("StealHold", CF * H, { Pitch = 1.4, Volume = 0.8 })
	if not rest(run, G.At) then
		return
	end
	local glove = thing(run, {
		{ BALL, Vector3.one * 4.6, CFrame.new(0, 0, 0), RED },
		{ BALL, Vector3.one * 4, CFrame.new(0, -0.5, -0.9), RED },
		{ BALL, Vector3.one * 2, CFrame.new(1.9, 0.9, -0.3), RED },
		{ TUBE, Vector3.new(1.8, 3.4, 3.4), CFrame.new(0, 0, 2.4) * FACING, WHITE },
		{ TUBE, Vector3.new(0.5, 3.7, 3.7), CFrame.new(0, 0, 3.3) * FACING, YELLOW },
	}, CF * CFrame.new(H))
	local coil = {}
	for i = 1, 9 do
		coil[i] = part(run, TUBE, Vector3.new(0.35, 2, 2), CF * CFrame.new(H), STEEL)
	end
	local function set(z: number, shake: number)
		move(glove, CF * CFrame.new(H.X + shake, H.Y, H.Z - z))
		for i, c in coil do
			c.CFrame = CF * CFrame.new(H.X, H.Y, H.Z - math.max(z - 3.4, 0) * i / #coil) * FACING * CFrame.Angles(0, 0, if i % 2 == 0 then 0.25 else -0.25)
		end
	end
	local pos = CF * (H + Vector3.new(0, 0, -G.Reach))
	Sounds.PlayAt("Swing", CF * H, { Volume = 1 })
	local hit = false
	local ok = during(run, 0.14, function(t)
		set(G.Reach * t / 0.14, 0)
		if t > 0.06 and not hit then
			hit = true
			slap()
			Sounds.PlayAt("HeavyHit", pos, { Pitch = 0.9 })
			Feel.Word(pos + Vector3.new(0, 4, 0), "POW!", YELLOW, 4)
			Feel.Impact(pos, 0.7, YELLOW)
		end
	end)
	ok = ok and during(run, 0.5, function(t)
		set(G.Reach + math.sin(t * 50) * (0.5 - t) * 2, math.sin(t * 37) * (0.5 - t))
	end)
	if ok then
		Sounds.PlayAt("ButtonSqueak", CF * H, { Pitch = 0.7 })
		during(run, 0.9, function(t)
			set(G.Reach * (1 - t / 0.9), math.sin(t * 30) * 0.15)
		end)
	end
end

function GAGS.nothing(run)
	if not rest(run, 1.4) then
		return
	end
	Sounds.PlayAt("ButtonCricket", CF * Plan.Button)
	-- tumbleweed
	local straw = Color3.fromRGB(176, 136, 78)
	local list = { { BALL, Vector3.one * 1.8, CFrame.new(), straw } }
	for i = 1, 12 do
		local a = run.Rng:NextUnitVector()
		table.insert(list, { BLOCK, Vector3.new(0.18, 0.18, 2.8), CFrame.lookAt(a * 0.4, a * 0.4 + run.Rng:NextUnitVector()), if i % 2 == 0 then straw else straw:Lerp(DARK, 0.3) })
	end
	local weed = thing(run, list, at(-16, -5, -12))
	local ok = during(run, 4.6, function(t)
		local x = -16 + 32 * t / 4.6
		local bounce = math.abs(math.sin(t * 3.4)) * 1.6
		move(weed, at(x, 1.5 + bounce, -12 + math.sin(t) * 1.5) * CFrame.Angles(0, 0, -x / 1.4))
	end)
	if ok then
		drop(weed)
		Sounds.PlayAt("ButtonCricket", CF * Plan.Button)
	end
end

local function duck(run: Run, s: number): Thing
	local eye = Vector3.one * 0.22 * s
	return thing(run, {
		{ BALL, Vector3.one * 1.7 * s, CFrame.new(0, 0.75 * s, 0), YELLOW },
		{ BALL, Vector3.one * 1.15 * s, CFrame.new(0, 1.85 * s, -0.35 * s), YELLOW },
		{ BLOCK, Vector3.new(0.6, 0.22, 0.6) * s, CFrame.new(0, 1.75 * s, -1.05 * s), ORANGE },
		{ BLOCK, Vector3.new(0.5, 0.2, 0.7) * s, CFrame.new(0, 1.05 * s, 0.85 * s) * CFrame.Angles(0.6, 0, 0), YELLOW },
		{ BALL, eye, CFrame.new(0.3 * s, 2.05 * s, -0.8 * s), DARK },
		{ BALL, eye, CFrame.new(-0.3 * s, 2.05 * s, -0.8 * s), DARK },
	}, CFrame.new(0, -500, 0))
end

local HIGH = 34
-- height t seconds after the start of a fall, with two bounces
local function dropY(t: number): number
	local v = math.sqrt(2 * GRAVITY * HIGH) * 0.35
	local y = HIGH - GRAVITY / 2 * t * t
	local start = math.sqrt(2 * HIGH / GRAVITY)
	for _ = 1, 2 do
		if t < start then
			break
		end
		y = v * (t - start) - GRAVITY / 2 * (t - start) ^ 2
		start += 2 * v / GRAVITY
		v *= 0.4
	end
	return if t >= start then 0 else math.max(y, 0)
end

local function duckRain(run: Run, n: number, seconds: number)
	local all = {}
	for i = 1, n do
		local a, r = run.Rng:NextNumber(0, 2 * math.pi), math.sqrt(run.Rng:NextNumber()) * Plan.Reach
		local x, z = math.cos(a) * r, Plan.Spot.Z + math.sin(a) * r
		if z > -7 then
			z = -14 - z -- not into the machine
		end
		all[i] = { Th = duck(run, run.Rng:NextNumber(0.8, 1.3)), Cf = at(x, 0, z) * CFrame.Angles(0, run.Rng:NextNumber(0, 6.28), 0), At = run.Rng:NextNumber(0, 2.4), Down = false, Lies = false }
	end
	during(run, seconds, function(t)
		for _, d in all do
			local own = t - d.At
			if own > 0 and not d.Lies then
				local y = dropY(own)
				move(d.Th, d.Cf * CFrame.new(0, y, 0) * CFrame.Angles(if own < 0.55 then own * 9 else 0, 0, 0))
				if y <= 0 and not d.Down then
					d.Down = true
					if run.Rng:NextNumber() < 0.5 then
						Sounds.PlayAt("ButtonQuack", d.Cf.Position, { Pitch = run.Rng:NextNumber(0.8, 1.3) })
					end
				end
				d.Lies = own > 1.6
			end
		end
	end)
end

function GAGS.ducks(run)
	task.spawn(duckRain, run, if run.Quality == "Full" then 26 else 12, 6)
	if not rest(run, 3.8) then
		return
	end
	local big = duck(run, 6)
	local cf = at(-5, 0, -13) * CFrame.Angles(0, 0.35, 0)
	local fallen = math.sqrt(2 * HIGH / GRAVITY)
	local ok = during(run, fallen, function(t)
		move(big, cf * CFrame.new(0, HIGH - GRAVITY / 2 * t * t, 0))
	end)
	if ok then
		Sounds.PlayAt("ButtonBigQuack", cf.Position)
		Feel.Word(cf.Position + Vector3.new(0, 14, 0), "QUACK.", YELLOW, 4)
		puff(run, cf.Position, ColorSequence.new(WHITE), 24, 26, 2, 0, 0.9)
		rest(run, 1.6)
	end
end

local function guardLines(run: Run): { string }
	local G = Plan.Guard
	return { G.Start[run.Rng:NextInteger(1, #G.Start)], G.Middle[run.Rng:NextInteger(1, #G.Middle)], G.End[run.Rng:NextInteger(1, #G.End)] }
end

function GAGS.guard(run)
	local B = Plan.Bin
	local navy, gold = Color3.fromRGB(35, 52, 110), Color3.fromRGB(255, 200, 60)
	local guard = thing(run, {
		{ BLOCK, Vector3.new(2, 2.4, 1.2), CFrame.new(0, 0, 0), BLUE },
		{ BLOCK, Vector3.new(0.5, 0.6, 0.1), CFrame.new(0.55, 0.5, -0.63), gold, true },
		{ BLOCK, Vector3.new(0.35, 1.5, 0.1), CFrame.new(0, 0.2, -0.63), DARK },
		{ BALL, Vector3.one * 1.9, CFrame.new(0, 2, 0), SKIN },
		{ TUBE, Vector3.new(0.7, 2, 2), CFrame.new(0, 2.8, 0) * UPRIGHT, navy },
		{ BLOCK, Vector3.new(1.7, 0.15, 0.9), CFrame.new(0, 2.5, -1), DARK },
		{ BLOCK, Vector3.new(1.2, 0.35, 0.3), CFrame.new(0, 1.65, -0.9), Color3.fromRGB(90, 55, 35) },
		{ BALL, Vector3.one * 0.3, CFrame.new(0.38, 2.15, -0.8), DARK },
		{ BALL, Vector3.one * 0.3, CFrame.new(-0.38, 2.15, -0.8), DARK },
		{ BALL, Vector3.one * 0.5, CFrame.new(0, 1.95, -0.98), SKIN:Lerp(RED, 0.3) },
		{ BLOCK, Vector3.new(0.6, 1.9, 0.7), CFrame.new(-1.3, 0.1, 0), BLUE },
	}, at(B.X, 0, B.Z))
	local arm = thing(run, { -- the one that wags its finger
		{ BLOCK, Vector3.new(0.6, 1.8, 0.7), CFrame.new(0, 0.8, 0), BLUE },
		{ BALL, Vector3.one * 0.8, CFrame.new(0, 1.9, 0), SKIN },
		{ BLOCK, Vector3.new(0.22, 0.9, 0.22), CFrame.new(0, 2.5, 0), SKIN },
	}, at(B.X, 0, B.Z))
	local beacon = run.Beacon
	if beacon then
		local color = beacon.Color
		local light = Instance.new("PointLight")
		light.Color, light.Range, light.Brightness = RED, 45, 0
		light.Parent = beacon
		table.insert(run.Undo, function()
			beacon.Color = color
			light:Destroy()
		end)
		task.spawn(function()
			during(run, 7.6, function(t)
				local on = t % 0.5 < 0.25
				beacon.Color = if on then RED else color
				light.Brightness = if on and run.Quality ~= "Off" then 3 else 0
			end)
		end)
	end
	Sounds.PlayAt("Alarm", CF * Plan.Hatch, { MaxDistance = 90 })
	local bubble = SpeechBubble.new(run.Folder)
	local lines, said = guardLines(run), 0
	local wait = Plan.GuardAt[1] - 0.3
	during(run, 8.2, function(t)
		local up = if t < 7.6 then pop((t - wait) / 0.35) else 1 - (t - 7.6) / 0.4
		local talk = math.sin(t * 13) * 0.08
		local cf = at(B.X, if t < wait then -0.4 else -0.4 + 4.2 * math.max(up, 0) + talk, B.Z) * CFrame.Angles(0, -0.35 + math.sin(t * 1.7) * 0.3, 0)
		move(guard, cf)
		move(arm, cf * CFrame.new(1.3, 0.3, -0.1) * CFrame.Angles(-0.7, 0, math.sin(t * 11) * 0.35 - 0.2))
		local n = said + 1
		if Plan.GuardAt[n] and t >= Plan.GuardAt[n] then
			said = n
			SpeechBubble.Show(bubble, lines[n], guard.Parts[4], Vector3.new(0, 1.8, 0), 0)
			Sounds.PlayAt("Notify", guard.Parts[4], { Pitch = 0.6 })
		elseif said > 0 and t > 7.6 then
			SpeechBubble.Hide(bubble)
		end
	end)
	Sounds.PlayAt("CargoLoad", at(B.X, 3, B.Z).Position, { Volume = 0.6 }) -- the lid
end

-- a black hole with two wooden flaps
local function hole(run: Run, cf: CFrame, down: boolean)
	local disc = part(run, TUBE, Vector3.new(0.12, 0.2, 0.2), cf * UPRIGHT, Color3.new(0, 0, 0))
	local rim = part(run, TUBE, Vector3.new(0.08, 0.2, 0.2), cf * UPRIGHT, YELLOW, true)
	TweenService:Create(disc, TweenInfo.new(0.2), { Size = Vector3.new(0.12, 6, 6) }):Play()
	TweenService:Create(rim, TweenInfo.new(0.2), { Size = Vector3.new(0.08, 6.8, 6.8) }):Play()
	for _, side in { -1, 1 } do
		part(run, BLOCK, Vector3.new(0.3, 3, 5), cf * CFrame.new(side * 3.4, if down then -1.5 else 1.4, 0) * CFrame.Angles(0, 0, side * -0.25), Color3.fromRGB(150, 98, 56))
	end
end

function GAGS.trapdoor(run)
	local T = Plan.Trapdoor
	Sounds.PlayAt("TrapSnap", CF * Plan.Spot)
	local spots = {}
	for _, p in run.Moved do
		local root = bodyOf(p)
		if root then
			local g = ground(run, root)
			table.insert(spots, g)
			hole(run, CFrame.new(g + Vector3.new(0, 0.3, 0)), false)
		end
	end
	if #spots == 0 then
		table.insert(spots, CF * Plan.Spot)
		hole(run, at(0, 0.3, Plan.Spot.Z), false)
	end
	if not rest(run, T.At) then
		return
	end
	for _, s in spots do
		hole(run, CFrame.new(s + Vector3.new(0, T.Height + 4, 0)), true)
		Sounds.PlayAt("Whoosh", s, { Pitch = 0.7 })
	end
	local _, root = myBody(run)
	if root then
		local over = ground(run, root)
		root.CFrame += Vector3.new(0, T.Height, 0)
		root.AssemblyLinearVelocity = Vector3.zero
		Feel.Word(root.Position, "WRONG FLOOR!", YELLOW, 2.4)
		fall(run, over)
		if alive(run) then
			Sounds.PlayAt("Land", over)
			Feel.Kick(0.7)
		end
	end
	rest(run, 1.2)
end

function GAGS.prize(run)
	local over = CF * Vector3.new(0, 12, -9)
	Sounds.PlayAt("HornFanfare", CF * Plan.Hatch)
	confetti(run, over)
	if not rest(run, 1) then
		return
	end
	confetti(run, over)
	if not rest(run, 1.4) then
		return
	end
	-- the potato comes down on a parachute, in a spotlight
	local brown, dark = Color3.fromRGB(190, 140, 80), Color3.fromRGB(130, 90, 48)
	local potato = thing(run, {
		{ BALL, Vector3.one * 2.2, CFrame.new(0, 0, 0), brown },
		{ BALL, Vector3.one * 1.8, CFrame.new(0.8, 0.15, 0), brown },
		{ BALL, Vector3.one * 1.7, CFrame.new(-0.75, -0.1, 0), brown },
		{ BALL, Vector3.one * 0.3, CFrame.new(0.2, 0.4, -0.95), dark },
		{ BALL, Vector3.one * 0.3, CFrame.new(-0.7, 0.1, -0.8), dark },
		{ BALL, Vector3.one * 0.3, CFrame.new(0.9, -0.2, -0.8), dark },
		{ BLOCK, Vector3.new(3.6, 0.3, 2.3), CFrame.new(0, 0, 0) * CFrame.Angles(0, 0, 0.1), RED },
		{ BALL, Vector3.one * 0.7, CFrame.new(0.4, 1.2, 0), RED },
		{ BALL, Vector3.one * 0.7, CFrame.new(-0.4, 1.2, 0), RED },
	}, at(0, 30, -11))
	local chute = thing(run, {
		{ TUBE, Vector3.new(0.6, 5, 5), CFrame.new(0, 5, 0) * UPRIGHT, WHITE },
		{ TUBE, Vector3.new(0.6, 3.4, 3.4), CFrame.new(0, 5.5, 0) * UPRIGHT, RED },
		{ BLOCK, Vector3.new(0.1, 4.4, 0.1), CFrame.new(1.2, 2.9, 0) * CFrame.Angles(0, 0, -0.45), DARK },
		{ BLOCK, Vector3.new(0.1, 4.4, 0.1), CFrame.new(-1.2, 2.9, 0) * CFrame.Angles(0, 0, 0.45), DARK },
	}, at(0, 30, -11))
	local ok = during(run, 1.8, function(t)
		local cf = at(math.sin(t * 3) * 1.5, 22 - 18.5 * t / 1.8, -11) * CFrame.Angles(0, 0, math.cos(t * 3) * 0.15)
		move(potato, cf)
		move(chute, cf)
	end)
	if not ok then
		return
	end
	drop(chute)
	Sounds.PlayAt("HornDisaster", at(0, 3, -11).Position)
	Feel.Word(at(0, 6, -11).Position, "...", WHITE, 3)
	ok = during(run, 2.2, function(t)
		move(potato, at(0, 3.5, -11) * CFrame.Angles(0, t * 2.5, 0))
	end)
	if ok then
		drop(potato)
		puff(run, at(0, 3.5, -11).Position, ColorSequence.new(brown), 20, 14, 1, 10, 0.8)
		Sounds.PlayAt("ButtonSqueak", at(0, 3.5, -11).Position)
		rest(run, 0.9)
	end
end

function GAGS.balloon(run)
	local B = Plan.Balloon
	local tied = {}
	for i, p in run.Moved do
		local c = CONFETTI[(i - 1) % #CONFETTI + 1]
		local list = {}
		for k, o in { Vector3.new(0, 4.6, 0), Vector3.new(1.3, 3.9, 0.4), Vector3.new(-1.2, 3.8, -0.4) } do
			table.insert(list, { BALL, Vector3.one * 2.2, CFrame.new(o), CONFETTI[(i + k) % #CONFETTI + 1] })
			table.insert(list, { BLOCK, Vector3.new(0.07, 0.07, o.Magnitude - 1), CFrame.lookAt(o / 2, o, Vector3.zAxis), WHITE })
		end
		table.insert(tied, { Player = p, Th = thing(run, list, CFrame.new(0, -500, 0)), Color = c })
	end
	if #tied == 0 then -- nobody to lift: they fly away alone
		local th = thing(run, { { BALL, Vector3.one * 2.6, CFrame.new(), RED }, { BLOCK, Vector3.new(0.08, 3, 0.08), CFrame.new(0, -2.6, 0), WHITE } }, at(0, 4, -9))
		during(run, 4, function(t)
			move(th, at(math.sin(t * 2), 4 + t * 7, -9))
		end)
		return
	end
	Sounds.PlayAt("StealHold", CF * Plan.Spot, { Pitch = 1.5 })
	local _, mine = myBody(run)
	local over = if mine then ground(run, mine) else nil
	if mine then
		task.spawn(hop, run, 20)
	end
	local ok = during(run, B.Time, function(t, dt)
		for _, b in tied do
			local _, head = bodyOf(b.Player)
			move(b.Th, if head then CFrame.new(head.Position) * CFrame.Angles(math.sin(t * 2) * 0.1, 0, math.cos(t * 1.6) * 0.1) else CFrame.new(0, -500, 0))
		end
		if over and t > 0.15 then
			local _, root = myBody(run)
			if root then
				steer(root, over, B.Rise + GRAVITY * dt / 2) -- gravity takes this back until the next frame
			else
				over = nil -- hit, dead or in a scene: not my flight any more
			end
		end
	end)
	if not ok then
		return
	end
	for _, b in tied do
		local where = b.Th.Parts[1].Position
		drop(b.Th)
		Sounds.PlayAt("PrankPop", where, { Volume = 0.6 })
		Feel.Word(where, "POP!", b.Color, 2.6)
		puff(run, where, ColorSequence.new(b.Color), 14, 24, 0.7, 40, 0.7)
	end
	if over then
		fall(run, over)
	end
	rest(run, 1)
end

function GAGS.countdown(run)
	for i = 1, 5 do
		Sounds.PlayAt("AlarmBeep", CF * Plan.Hatch, { Pitch = 0.9 + i * 0.12, Volume = 0.5 })
		Feel.Kick(i * 0.06)
		if not rest(run, 1) then
			return
		end
	end
	Sounds.PlayAt("StealHold", CF * Plan.Hatch, { Pitch = 0.6 })
	if not rest(run, 1.2) then
		return
	end
	-- a tiny flag on a tiny stick
	local H = Plan.Hatch
	local flag = thing(run, {
		{ BLOCK, Vector3.new(0.15, 0.15, 4), CFrame.new(0, 0, -2), Color3.fromRGB(170, 120, 70) },
		{ BLOCK, Vector3.new(2.6, 1.6, 0.1), CFrame.new(0, -0.9, -3.9), WHITE },
	}, CF * CFrame.new(H + Vector3.new(0, 0, 4)))
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 50
	gui.LightInfluence = 0
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = RED
	label.Text = "boom"
	label.Parent = gui
	gui.Parent = flag.Parts[2]
	Sounds.PlayAt("ButtonSqueak", CF * H)
	during(run, 1.6, function(t)
		move(flag, CF * CFrame.new(H + Vector3.new(0, 0, 4 - 4 * easeOut(math.min(t / 0.2, 1)))) * CFrame.Angles(0, 0, math.sin(t * 9) * 0.12 * (1.6 - t)))
	end)
end

function GAGS.foot(run)
	local F = Plan.Foot
	local pink, cloth = Color3.fromRGB(255, 190, 165), Color3.fromRGB(70, 90, 170)
	local list = {
		{ BLOCK, Vector3.new(7, 2.6, 11), CFrame.new(0, 1.5, 0), pink },
		{ TUBE, Vector3.new(2.6, 7, 7), CFrame.new(0, 1.5, 5.5) * UPRIGHT, pink }, -- heel
		{ TUBE, Vector3.new(16, 5.6, 5.6), CFrame.new(0, 9, 4.6) * UPRIGHT, pink },
		{ TUBE, Vector3.new(26, 8.4, 8.4), CFrame.new(0, 28, 4.6) * UPRIGHT, cloth },
		{ TUBE, Vector3.new(1.4, 9.2, 9.2), CFrame.new(0, 15.6, 4.6) * UPRIGHT, YELLOW },
	}
	for i, d in { 3, 2, 1.8, 1.6, 1.4 } do
		table.insert(list, { BALL, Vector3.one * d, CFrame.new(({ -2.3, 0, 1.4, 2.5, 3.3 })[i], 0.3 + d / 2, -5.8 + i * 0.12), pink })
	end
	local home = at(F.Spot.X, 0.1, F.Spot.Z)
	local shade = part(run, TUBE, Vector3.new(0.1, 1, 1), home * CFrame.new(0, 0.1, 0) * UPRIGHT, Color3.new(0, 0, 0))
	shade.Transparency = 0.5
	Sounds.PlayAt("Whoosh", home.Position, { Pitch = 0.4, Volume = 1 })
	local foot = thing(run, list, home * CFrame.new(0, 75, 0))
	local ok = during(run, F.At, function(t)
		local k = t / F.At
		shade.Size = Vector3.new(0.1, 1 + 13 * k, 1 + 13 * k)
		move(foot, home * CFrame.new(0, 75 * (1 - k ^ 3), 0))
	end)
	if not ok then
		return
	end
	Sounds.PlayAt("ButtonStomp", home.Position)
	Feel.Word(home.Position + Vector3.new(0, 7, 0), "STOMP!", YELLOW, 5)
	puff(run, home.Position + Vector3.new(0, 1, 0), ColorSequence.new(Color3.fromRGB(225, 215, 200)), 40, 40, 3, 0, 1)
	local root = bodyOf(me)
	if root and (root.Position - home.Position).Magnitude < 60 then
		Feel.Kick(1.2)
	end
	hop(run, F.Hop)
	ok = during(run, 1.1, function(t) -- wiggles its toes
		for i = 6, #foot.Parts do
			foot.Parts[i].CFrame = home * foot.Offsets[i] * CFrame.new(0, math.max(math.sin(t * 14 - i), 0) * 0.5, 0)
		end
	end)
	if ok then
		during(run, 0.9, function(t)
			local k = (t / 0.9) ^ 2
			move(foot, home * CFrame.new(0, 80 * k, 0))
			shade.Transparency = 0.5 + 0.5 * k
		end)
	end
end

function GAGS.legs(run)
	local B = Plan.Button
	local button = run.Button
	if button then
		button.Transparency = 1
		table.insert(run.Undo, function()
			button.Transparency = 0
		end)
	end
	local body = thing(run, {
		{ BALL, Vector3.one * 4, CFrame.new(0, 2.6, 0), RED },
		{ BALL, Vector3.one * 0.9, CFrame.new(0.7, 3.6, -1.6), WHITE },
		{ BALL, Vector3.one * 0.9, CFrame.new(-0.7, 3.6, -1.6), WHITE },
		{ BALL, Vector3.one * 0.4, CFrame.new(0.7, 3.6, -2), DARK },
		{ BALL, Vector3.one * 0.4, CFrame.new(-0.7, 3.6, -2), DARK },
	}, at(B.X, 0, B.Z))
	local legs = {}
	for i = 1, 2 do
		legs[i] = thing(run, {
			{ BLOCK, Vector3.new(0.4, 2, 0.4), CFrame.new(0, -1, 0), DARK },
			{ BLOCK, Vector3.new(0.8, 0.5, 1.4), CFrame.new(0, -2, -0.3), WHITE },
		}, at(B.X, 0, B.Z))
	end
	local top = 2.2 -- of the pedestal
	local function set(cf: CFrame, stride: number)
		move(body, cf * CFrame.new(0, 0.6 + math.abs(math.sin(stride)) * 0.4, 0))
		for i, l in legs do
			move(l, cf * CFrame.new(if i == 1 then 0.8 else -0.8, 2.1, 0) * CFrame.Angles(math.sin(stride + (i - 1) * math.pi) * 0.9, 0, 0))
		end
	end
	-- jumps down, two laps around the machine, jumps back
	local rx, rz, cz = 11.5, 10, 0
	local function lap(a: number): Vector3
		return Vector3.new(math.sin(a) * rx, 0.2, cz - math.cos(a) * rz)
	end
	local up = Vector3.new(B.X, top, B.Z)
	Sounds.PlayAt("MountSqueak", CF * B)
	local function leap(from: Vector3, to: Vector3): boolean
		return during(run, 0.5, function(t)
			local k = t / 0.5
			set(CF * CFrame.new(from:Lerp(to, k) + Vector3.new(0, math.sin(k * math.pi) * 2.5, 0)), t * 12)
		end)
	end
	local step = 0
	local ok = leap(up, lap(0)) and during(run, 3.8, function(t)
		local a = 4 * math.pi * t / 3.8
		local p, q = lap(a), lap(a + 0.05)
		set(CF * CFrame.lookAt(p, q), t * 22)
		if t - step > 0.18 then
			step = t
			Sounds.PlayAt("Tick", (CF * CFrame.new(p)).Position, { Pitch = 0.7 + (step * 10 % 2) * 0.1, Volume = 0.6 })
		end
	end) and leap(lap(0), up)
	if ok then
		Sounds.PlayAt("ButtonSqueak", CF * B)
	end
end

function GAGS.finale(run)
	Sounds.PlayAt("BattleStart", CF * Plan.Hatch)
	task.spawn(GAGS.glove, run)
	task.spawn(duckRain, run, if run.Quality == "Full" then 20 else 10, 7.5)
	if not rest(run, 2.4) then
		return
	end
	confetti(run, CF * Vector3.new(0, 12, -9))
	GAGS.foot(run)
	if alive(run) then
		confetti(run, CF * Vector3.new(0, 12, -9))
		Sounds.PlayAt("HornFanfare", CF * Plan.Hatch)
		rest(run, 1.8)
	end
end

----------------------------------------------------------------------
local function finish(run: Run)
	for _, fn in run.Undo do
		fn()
	end
	table.clear(run.Undo)
	run.Folder:Destroy()
end

local function child(model: Instance?, name: string): BasePart?
	local p = model and model:FindFirstChild(name)
	return if p and p:IsA("BasePart") then p else nil
end

local function onPress(gagId: string, seed: number, moved: { number }, _presserId: number)
	local gag = GAGS[gagId]
	if current then
		finish(current)
		current = nil
	end
	if not gag or Feel.Far(CF.Position) then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "RedButtonGag"
	folder.Parent = workspace
	local model = CollectionService:GetTagged(Plan.Tag)[1] -- nil = not streamed in
	local run: Run = {
		Folder = folder,
		Rng = Random.new(seed),
		Moved = {},
		Mine = false,
		Quality = me:GetAttribute("FxQuality") or "Full",
		Button = child(model, "Button"),
		Beacon = child(model, "Beacon"),
		Undo = {},
	}
	for _, id in moved do
		local p = Players:GetPlayerByUserId(id)
		if p then
			table.insert(run.Moved, p)
			run.Mine = run.Mine or p == me
		end
	end
	current = run

	local button = run.Button
	if button then
		local home = CF * CFrame.new(Plan.Button)
		button.CFrame = home * CFrame.new(0, -Plan.Sink, 0)
		TweenService:Create(button, TweenInfo.new(0.8, Enum.EasingStyle.Elastic), { CFrame = home }):Play()
	end
	local ok, err = pcall(gag, run)
	if not ok then
		warn("[RedButton] " .. gagId .. ": " .. tostring(err))
	end
	if current == run then
		current = nil
		finish(run)
	end
end

Remotes.Event("RedButtonFx").OnClientEvent:Connect(onPress)
