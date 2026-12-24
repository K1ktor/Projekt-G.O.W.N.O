-- Bass Drop (client). Runs for everybody, also without the weapon: builds and animates every speaker that the server
-- put in workspace.BassSpeakers, and bounces MY character on them (each player moves only themselves).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local T = require(Shared:WaitForChild("Weapons"):WaitForChild("BassDrop"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local ModelLibrary = require(Shared:WaitForChild("Models"):WaitForChild("ModelLibrary"))
local ModelSpec = require(Shared:WaitForChild("Models"):WaitForChild("ModelSpec"))
local Feel = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("WeaponFeel"))

local BassDrop = {}
local ctx: any
local kit: any
local me = Players.LocalPlayer
local throwReady, dropReady = 0, 0

local GREY = Color3.fromRGB(120, 118, 130)
local WHITE = Color3.new(1, 1, 1)
local UP = Vector3.new(0, 1, 0)

type Piece = { Part: BasePart, Offset: CFrame, Size: Vector3, Up: Vector3, Group: string?, Color: Color3 }
type Speaker = {
	Model: Model, Pieces: { Piece }, Origin: CFrame, Owner: number, Mine: boolean, Color: Color3,
	Part: BasePart?, -- the server's part; nil = still in the air or not confirmed yet
	From: Vector3, StartAt: number, LandAt: number, Landed: boolean,
	State: string, Attr: string, Hurt: number, WarnUntil: number,
	Y: number, V: number, Swell: number, Still: boolean, BoingAt: number,
}
local speakers: { Speaker } = {}
local loop: RBXScriptConnection? = nil

----------------------------------------------------------------------
-- effects
----------------------------------------------------------------------
local function word(pos: Vector3, text: string, color: Color3, size: number)
	local holder = Feel.Part(Enum.PartType.Block, Vector3.one * 0.2, CFrame.new(pos), color, 1)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromScale(size * 2.5, size)
	gui.MaxDistance = 150
	gui.LightInfluence = 0
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Text = text
	label.TextScaled = true
	label.Font = Enum.Font.FredokaOne
	label.TextColor3 = color
	label.TextStrokeTransparency = 0
	label.Rotation = math.random(-14, 14)
	label.Parent = gui
	gui.Parent = holder
	Feel.Tween(holder, 0.8, { CFrame = CFrame.new(pos + UP * 5) })
	Feel.Tween(label, 0.8, { TextTransparency = 1, TextStrokeTransparency = 1 })
	Debris:AddItem(holder, 0.85)
end

local function disc(pos: Vector3, from: number, to: number, seconds: number, color: Color3, transparency: number, style: Enum.EasingStyle, fade: boolean)
	local p = Feel.Part(Enum.PartType.Cylinder, Vector3.new(0.14, from, from), CFrame.new(pos) * CFrame.Angles(0, 0, math.rad(90)), color, transparency)
	TweenService:Create(p, TweenInfo.new(seconds, style, Enum.EasingDirection.Out), { Size = Vector3.new(0.14, to, to), Transparency = if fade then 1 else transparency }):Play()
	Debris:AddItem(p, seconds + 0.05)
end

local function nearness(pos: Vector3, range: number): number
	return 1 - math.clamp((workspace.CurrentCamera.CFrame.Position - pos).Magnitude / range, 0, 1)
end

----------------------------------------------------------------------
-- one speaker
----------------------------------------------------------------------
-- squash and stretch the whole model: Y = height, the sides keep the volume. pump lifts the cone.
local function pose(s: Speaker, at: CFrame, pump: number, coneOnly: boolean)
	local tall = s.Y * s.Swell
	local wide = s.Swell / math.sqrt(math.max(s.Y, 0.2))
	for _, piece in s.Pieces do
		local cone = piece.Group == "cone"
		if cone or not coneOnly then
			local o, up = piece.Offset, piece.Up
			piece.Part.Size = piece.Size * Vector3.new(wide + (tall - wide) * up.X, wide + (tall - wide) * up.Y, wide + (tall - wide) * up.Z)
			piece.Part.CFrame = at * (o.Rotation + Vector3.new(o.X * wide, o.Y * tall + (if cone then pump * 0.45 else 0), o.Z * wide))
		end
	end
end

local function paint(s: Speaker)
	local tired = s.State == "Tired"
	for _, piece in s.Pieces do
		local g = piece.Group
		if g == "cone" or g == "ring" then
			piece.Part.Color = if tired then piece.Color:Lerp(GREY, 0.85) else piece.Color
		elseif g == "eye" then
			piece.Part.Transparency = if tired then 1 else 0
		elseif g == "lid" then
			piece.Part.Transparency = if tired then 0 else 1
		end
	end
end

local function top(s: Speaker): Vector3
	return s.Origin.Position + UP * T.Size.Y
end

local function boing(s: Speaker, pitch: number)
	s.Y, s.V = 0.55, 0
	s.BoingAt = os.clock()
	Sounds.PlayAt("JumpLaunch", top(s), { Pitch = pitch * 1.2, NoJitter = true })
	Sounds.PlayAt("Notify", top(s), { Pitch = pitch * 0.75, NoJitter = true })
	disc(top(s), 3, 9, 0.25, s.Color, 0.3, Enum.EasingStyle.Quad, true)
end

local function landFx(s: Speaker)
	s.Landed = true
	s.Y, s.V, s.Swell = 0.4, 0, 1
	local pos = s.Origin.Position
	Sounds.PlayAt("Land", pos)
	Sounds.PlayAt("Boom", pos, { Pitch = 1.5, Volume = 0.35 })
	disc(pos + UP * 0.2, 4, 11, 0.3, s.Color, 0.35, Enum.EasingStyle.Quad, true)
	Feel.Kick(nearness(pos, 40) * 0.3)
end

local function ownerChar(s: Speaker): Model?
	local owner = Players:GetPlayerByUserId(s.Owner)
	return owner and owner.Character
end

local function warnFx(s: Speaker)
	local pos = s.Origin.Position + UP * 0.2
	local color = if s.Mine then T.Color else T.Danger
	disc(pos, T.DropRadius * 2, T.DropRadius * 2, T.DropDelay, color, 0.75, Enum.EasingStyle.Linear, false)
	disc(pos + UP * 0.05, 3, T.DropRadius * 2, T.DropDelay, color, 0.5, Enum.EasingStyle.Linear, false)
	local sound = Sounds.PlayAt("Lock", pos, { Pitch = 0.8, Volume = 0.9, Duration = T.DropDelay, MaxDistance = 120 })
	if sound then
		TweenService:Create(sound, TweenInfo.new(T.DropDelay, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { PlaybackSpeed = 2.4 }):Play()
	end
	Feel.Hold(ownerChar(s), "OverheadHold", 1) -- until the Slam in boomFx, or until the speaker breaks
end

local function boomFx(s: Speaker)
	local pos = top(s)
	s.Y, s.V, s.Swell = 1.9, 0, 1
	s.BoingAt = os.clock() + 0.5
	for i, color in { WHITE, s.Color, T.Color } do
		task.delay((i - 1) * 0.07, disc, pos - UP * (i * 0.6), 4, T.DropRadius * 2, 0.32, color, 0.2, Enum.EasingStyle.Quad, true)
	end
	Feel.Impact(pos, 1, s.Color)
	for i = 1, 3 do
		local a = i * 2.1 + math.random()
		word(pos + Vector3.new(math.cos(a) * 4, i, math.sin(a) * 4), "WUB", if i % 2 == 0 then WHITE else s.Color, 3)
	end
	Sounds.PlayAt("BeamFire", pos, { Pitch = 0.75 })
	Sounds.PlayAt("Boom", pos, { Pitch = 0.7 })
	Feel.Kick(nearness(pos, 70))
	if nearness(pos, 40) > 0 then
		Feel.Punch(10, 0.35)
	end
	Feel.Play(ownerChar(s), "Slam")
end

local function setState(s: Speaker, state: string)
	local old = s.State
	if old == state then
		return
	end
	s.State = state
	if state == "Tired" and old == "Warn" then
		task.delay(0.35, paint, s) -- full colour while it goes off, then it falls asleep
	else
		paint(s)
	end
	s.Still = false
	if state == "Warn" then
		warnFx(s)
	elseif state == "Tired" and old == "Warn" then
		boomFx(s)
	elseif state == "Idle" and old == "Tired" then
		s.Y = 1.3
		Sounds.PlayAt("Notify", top(s), { Pitch = 1.3, MaxDistance = 50 })
	end
end

local step: (number) -> ()

local function add(owner: number, origin: CFrame, from: Vector3?, flight: number): Speaker?
	local spec = ModelLibrary.WeaponSpec("bass_drop_speaker")
	if not spec then
		return nil
	end
	local model = ModelSpec.Build(spec, { anchored = true, origin = origin })
	local color = T.OwnerColor(owner)
	local pieces = {}
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			p.CanCollide, p.CanTouch, p.CanQuery = false, false, false
			local group = p:GetAttribute("Group")
			if group == "ring" then
				p.Color = color
			end
			local offset = origin:ToObjectSpace(p.CFrame)
			local up = offset:VectorToObjectSpace(UP)
			table.insert(pieces, { Part = p, Offset = offset, Size = p.Size, Up = up * up, Group = group, Color = p.Color })
		end
	end
	local now = os.clock()
	local s: Speaker = {
		Model = model, Pieces = pieces, Origin = origin, Owner = owner, Mine = owner == me.UserId, Color = color, Part = nil,
		From = from or origin.Position, StartAt = now + T.WindUp, LandAt = now + flight, Landed = from == nil,
		State = "Idle", Attr = "Idle", Hurt = 0, WarnUntil = 0, Y = 1, V = 0, Swell = 1, Still = false, BoingAt = 0,
	}
	paint(s)
	model.Parent = workspace.CurrentCamera
	table.insert(speakers, s)
	if not loop then
		loop = RunService.Heartbeat:Connect(step)
	end
	return s
end

local function drop(s: Speaker)
	local i = table.find(speakers, s)
	if i then
		table.remove(speakers, i)
	end
	if s.State == "Warn" then
		Feel.Hold(ownerChar(s), nil)
	end
	s.Model:Destroy()
	if #speakers == 0 and loop then
		loop:Disconnect()
		loop = nil
	end
end

----------------------------------------------------------------------
-- my character on the speakers
----------------------------------------------------------------------
local chain, chainAt, bouncedAt, lastVY = 0, 0, 0, 0

local function special(char: Model): boolean
	for _, name in { "InViralRun", "InCloudClimb", "OnFerry", "InDomainClash", "Ascending" } do
		if char:GetAttribute(name) then
			return true
		end
	end
	return false
end

local function body(): (Model?, Humanoid?, BasePart?)
	local char = me.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not char or not hum or not root or hum.Health <= 0 or hum.SeatPart or root.Anchored or special(char) then
		return nil, nil, nil
	end
	return char, hum, root
end

-- off the ground: the jump state writes its own velocity first
local function leap(hum: Humanoid, velocity: Vector3)
	hum:ChangeState(Enum.HumanoidStateType.Jumping)
	task.wait()
	Feel.Launch(velocity)
end

local function tryBounce(s: Speaker, hum: Humanoid, root: BasePart, dt: number)
	local now = os.clock()
	if now - bouncedAt < 0.25 then
		return
	end
	local d = root.Position - s.Origin.Position
	local flat = Vector3.new(d.X, 0, d.Z).Magnitude
	if flat > T.TopRadius then
		return
	end
	local stand = if hum.RigType == Enum.HumanoidRigType.R6 then 3 else hum.HipHeight + root.Size.Y / 2
	local gap = d.Y - stand - T.Size.Y -- feet above the cone
	local v = root.AssemblyLinearVelocity
	local fall = math.min(v.Y, lastVY)
	-- nobody who just stands there keeps bouncing on a stranger's speaker
	local slide = if s.Mine or hum.MoveDirection.Magnitude > 0.1 then Vector3.zero elseif flat > 0.2 then Vector3.new(d.X, 0, d.Z).Unit * T.IdlePush else s.Origin.LookVector * T.IdlePush
	if fall < -4 and gap > -1.2 and gap < 0.4 - fall * dt then
		chain = if now - chainAt < 2.2 then chain + 1 else 0
		chainAt, bouncedAt = now, now
		local low = me:GetAttribute("CarryingInfluencer") ~= nil or me:GetAttribute("CarryingSwellCrate") ~= nil or (s.Part and s.Part:GetAttribute("Low") == true)
		if chain >= 3 then
			v += slide
		end
		Feel.Launch(Vector3.new(v.X, T.BounceSpeed(s.Mine, hum.Jump == true, chain, low), v.Z))
		Feel.Punch(7, 0.35)
		local n = math.min(chain, T.ChainMax)
		boing(s, 1 + n * 0.14)
		word(top(s) + UP * 2, if chain == 0 then "BOING!" else "x" .. chain + 1, s.Color, 1.6 + n * 0.3)
	elseif gap < -0.3 and gap > -T.Size.Y - 1 and flat < T.SideRadius and v.Y < 5 then
		bouncedAt = now
		boing(s, 0.8)
		v += slide
		if hum.PlatformStand then
			Feel.Launch(Vector3.new(v.X, T.Hop, v.Z))
		else
			task.spawn(leap, hum, Vector3.new(v.X, T.Hop, v.Z))
		end
	end
end

----------------------------------------------------------------------
-- every frame, only while there are speakers
----------------------------------------------------------------------
local thumpAt = 0

step = function(dt: number)
	dt = math.min(dt, 1 / 30)
	local now = os.clock()
	local music = workspace:GetServerTimeNow()
	local pulse = math.exp(-(music % T.Beat) * 9)
	local eye = workspace.CurrentCamera.CFrame.Position
	local _, hum, root = body()
	local nearest: Speaker?, nearestAt = nil, 30
	for _, s in table.clone(speakers) do
		local part = s.Part
		if part then
			local attr = part:GetAttribute("State") or "Idle"
			if attr ~= s.Attr then
				s.Attr = attr
				setState(s, attr)
			elseif s.State ~= attr and now > s.WarnUntil then -- my early warning, but the server said no
				setState(s, attr)
				Feel.Hold(me.Character, nil)
				dropReady = 0
				kit.SetCooldown("Alt", 0)
			end
			local hurt = part:GetAttribute("Hurt") or 0
			if hurt ~= s.Hurt then
				s.Hurt = hurt
				s.Y, s.Still = 0.6, false -- stays crooked, see pose below
				word(top(s) + UP, "OW!", T.Danger, 1.8)
				Sounds.PlayAt("Crash", top(s), { Pitch = 1.4, Volume = 0.5 })
			end
		elseif now > s.LandAt + 1.5 then
			drop(s)
			continue
		end
		local far = (eye - s.Origin.Position).Magnitude
		if not s.Landed then
			local a = math.max(0, (now - s.StartAt) / (s.LandAt - s.StartAt))
			if a >= 1 then
				landFx(s)
			else
				s.Swell = 0.4 + 0.6 * a
				pose(s, (s.Origin.Rotation * CFrame.Angles(a * math.pi * 2, 0, 0)) + s.From:Lerp(s.Origin.Position, a) + UP * math.sin(a * math.pi) * 3.5, 0, false)
				continue
			end
		end
		if far > 110 then
			continue
		end
		if hum and root then
			tryBounce(s, hum, root, dt)
		end
		if far < 60 and now - s.BoingAt > 0.4 then
			for _, p in Players:GetPlayers() do
				local other = p ~= me and p.Character and p.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if other and other.AssemblyLinearVelocity.Y > 40 then
					local d = other.Position - s.Origin.Position
					if d.Y > 2 and d.Y < 10 and Vector3.new(d.X, 0, d.Z).Magnitude < T.TopRadius + 1 then
						boing(s, 1)
						break
					end
				end
			end
		end
		-- spring towards the resting height; tired speakers sag
		local rest = if s.State == "Tired" then 0.8 else 1
		s.V += ((rest - s.Y) * 420 - s.V * 13) * dt
		s.Y = math.clamp(s.Y + s.V * dt, 0.3, 2)
		local warn = s.State == "Warn"
		if warn then
			s.Swell = math.min(1.35, s.Swell + dt * 0.8)
			s.Y = 1 + (math.random() - 0.5) * 0.12
		else
			s.Swell = 1
		end
		local still = not warn and math.abs(s.V) < 0.02 and math.abs(s.Y - rest) < 0.002
		pose(s, if s.Hurt > 0 then s.Origin * CFrame.Angles(0, 0, math.rad(9)) else s.Origin, if s.State == "Idle" then pulse else 0, still and s.Still)
		s.Still = still
		if s.State == "Idle" and far < nearestAt then
			nearest, nearestAt = s, far
		end
	end
	local bar = math.floor(music / (T.Beat * 2))
	if bar ~= thumpAt then
		thumpAt = bar
		if nearest then
			Sounds.PlayAt("Boom", nearest.Origin.Position, { Pitch = 0.9, Volume = 0.14, MaxDistance = 35 })
		end
	end
	lastVY = if root then root.AssemblyLinearVelocity.Y else 0
end

local function onPart(part: Instance)
	if not part:IsA("BasePart") then
		return
	end
	local origin = part.CFrame * CFrame.new(0, -T.Size.Y / 2, 0)
	local owner = part:GetAttribute("Owner") or 0
	local mine: Speaker? = nil
	for _, s in speakers do
		if not s.Part and s.Owner == owner and (s.Origin.Position - origin.Position).Magnitude < 5 then
			mine = s -- the one that is flying there right now
			break
		end
	end
	local s = mine or add(owner, origin, nil, 0)
	if s then
		s.Part, s.Origin, s.Still = part, origin, false
		s.Hurt = part:GetAttribute("Hurt") or 0
		s.Attr = part:GetAttribute("State") or "Idle"
		setState(s, s.Attr)
	end
end

function BassDrop.Init(c: any, k: any)
	ctx, kit = c, k
	task.spawn(function()
		local folder = workspace:WaitForChild(T.Folder)
		folder.ChildAdded:Connect(onPart)
		folder.ChildRemoved:Connect(function(part)
			for _, s in table.clone(speakers) do
				if s.Part == part then
					drop(s)
				end
			end
		end)
		for _, part in folder:GetChildren() do
			onPart(part)
		end
	end)
end

----------------------------------------------------------------------
-- the weapon
----------------------------------------------------------------------
local function castParams(): RaycastParams
	local exclude: { Instance } = {}
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(exclude, p.Character)
		end
	end
	local effects = workspace:FindFirstChild("CombatFX")
	if effects then
		table.insert(exclude, effects)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	params.FilterDescendantsInstances = exclude
	return params
end

-- the little guy leaves the hand for a moment
local function hideTool()
	local tool = kit.Tool()
	local hidden = {}
	for _, p in if tool then tool:GetDescendants() else {} do
		if p:IsA("BasePart") then
			p.LocalTransparencyModifier = 1
			table.insert(hidden, p)
		end
	end
	task.delay(0.7, function()
		for _, p in hidden do
			p.LocalTransparencyModifier = 0
		end
	end)
end

local function deny(text: string)
	Sounds.Play("Denied")
	ctx.Toast(text)
end

local function throw(aim: any)
	local now = os.clock()
	if now < throwReady then
		return
	end
	throwReady = now + 0.4
	local char, _, root = body()
	local head = char and char:FindFirstChild("Head") :: BasePart?
	if not char or not root or not head then
		return
	end
	local params = castParams()
	local def = kit.Def()
	local ground = T.FindSpot(root.Position, head.Position, aim.Position, def.Range, function(from, delta)
		return workspace:Raycast(from, delta, params)
	end)
	if not ground then
		return deny("Throw it on flat ground!")
	end
	throwReady = now + def.Cooldown
	kit.SetCooldown("Primary", def.Cooldown)
	kit.Send("Throw", ground.Position)
	Feel.Play(char, "Throw")
	Feel.Punch(4, 0.2)
	Sounds.PlayAt("Swing", root.Position)
	add(me.UserId, T.Origin(root.CFrame, ground.Position), kit.Muzzle(kit.Tool()) or head.Position, T.FlightTime((ground.Position - root.Position).Magnitude))
	hideTool()
end

local function dropTheBass()
	local now = os.clock()
	local char = me.Character
	if now < dropReady or not char or special(char) then
		return
	end
	local ready, any = {}, false
	for _, s in speakers do
		any = any or s.Mine
		if s.Mine and s.Part and s.State == "Idle" then
			table.insert(ready, s)
		end
	end
	if #ready == 0 then
		return deny(if any then "The speakers are still asleep!" else "Throw a speaker first!")
	end
	dropReady = now + T.DropCooldown
	kit.SetCooldown("Alt", T.DropCooldown)
	kit.Send("Drop")
	for _, s in ready do
		s.WarnUntil = now + 1.2
		setState(s, "Warn")
	end
end

function BassDrop.Begin(button: string, aim: any)
	if button == "Alt" then
		dropTheBass()
	else
		throw(aim)
	end
end

function BassDrop.Equip()
	local left = dropReady - os.clock()
	if left > 0 then
		kit.SetCooldown("Alt", left)
	end
end

function BassDrop.Unequip()
	Feel.Hold(me.Character, nil)
end

-- launched by a drop: a somersault without the core knock, so the next weapon can still hit
local tumbles = 0
local function tumble()
	local char, hum, root = body()
	if not char or not hum or not root then
		return
	end
	tumbles += 1
	local token = tumbles
	hum.PlatformStand = true
	root.AssemblyAngularVelocity = root.CFrame.RightVector * (if math.random() < 0.5 then -11 else 11)
	Feel.Kick(0.7)
	Sounds.PlayAt("Oof", root.Position)
	word(root.Position + UP * 3, "WUB!", T.Color, 2.5)
	task.delay(T.Tumble, function()
		if token ~= tumbles or me.Character ~= char or not root.Parent or char:GetAttribute("Knocked") then
			return -- knocked in the air: the core stands them up
		end
		hum.PlatformStand = false
		if not root.Anchored then
			root.AssemblyAngularVelocity = Vector3.zero
			local look = root.CFrame.LookVector
			local flat = Vector3.new(look.X, 0, look.Z)
			root.CFrame = CFrame.lookAt(root.Position, root.Position + (if flat.Magnitude > 0.05 then flat.Unit else Vector3.new(0, 0, -1)))
			hum:ChangeState(Enum.HumanoidStateType.Freefall)
		end
	end)
end

function BassDrop.OnFx(kind: string, attacker: Player?, data: any)
	if kind == "Throw" and attacker and typeof(data) == "CFrame" and nearness(data.Position, 250) > 0 then
		local head = attacker.Character and attacker.Character:FindFirstChild("Head") :: BasePart?
		local from = if head then head.Position else data.Position + UP * 4
		Feel.Play(attacker.Character, "Throw")
		Sounds.PlayAt("Swing", from)
		add(attacker.UserId, data, from, T.FlightTime((data.Position - from).Magnitude))
	elseif kind == "Refused" then
		for _, s in table.clone(speakers) do
			if s.Mine and not s.Part then
				Feel.Impact(s.Origin.Position + UP * 2, 0.3, GREY)
				drop(s)
			end
		end
		throwReady = os.clock() + 0.4
		kit.SetCooldown("Primary", 0)
	elseif kind == "Tumble" then
		tumble()
	elseif kind == "Combo" and type(data) == "table" and typeof(data.Pos) == "Vector3" then
		word(data.Pos + UP * 5, tostring(data.Count) .. "x BASS!", Color3.fromRGB(255, 230, 60), 4)
		Sounds.Play("WinRare", { Pitch = 0.9 + math.min(tonumber(data.Count) or 2, 6) * 0.1 })
	elseif kind == "Ride" and typeof(data) == "Vector3" then
		local _, hum = body()
		if hum then
			Feel.Punch(12, 0.5)
			leap(hum, data)
		end
	elseif kind == "Break" and typeof(data) == "Vector3" then
		Feel.Impact(data, 0.8, T.Color)
		word(data + UP * 2, "BZZT!", T.Danger, 2.5)
		Sounds.PlayAt("Smash", data, { Pitch = 1.1, Volume = 0.8 })
	elseif kind == "Poof" and typeof(data) == "Vector3" then
		Feel.Impact(data, 0.25, WHITE)
		Sounds.PlayAt("Notify", data, { Pitch = 0.6, MaxDistance = 60 })
	end
end

return BassDrop
