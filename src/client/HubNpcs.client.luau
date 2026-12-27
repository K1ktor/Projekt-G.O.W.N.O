-- HubNpcs.client: draws the weird locals of Creator Island, lets them talk and react to the local player.
-- Decoration only and local only: the server knows nothing about them, no part collides or answers raycasts.
-- Who they are, lines, models, poses and ways: Shared/HubNpcs.
--   * Walkers follow the server clock (they wait while you stand next to them, then hurry after it).
--     Kevin the fan and the statue are different for every player.
--   * Cost: ~35 parts each, only near the camera (DIST), one BulkMoveTo. Far ones and those outside the picture move
--     every 4th frame.
--   * Settings "Effects": Low = shorter distance and longer breaks, Off = they only talk when you press the button.
--   * Button = the key of the base cat, so E stays free for crates, cars and stealing.
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local HubNpcs = require(Shared:WaitForChild("HubNpcs"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local WorldText = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("WorldText"))
local UI = script.Parent:WaitForChild("UI")
local Keys = require(UI:WaitForChild("Keys"))
local SpeechBubble = require(UI:WaitForChild("SpeechBubble"))

local localPlayer = Players.LocalPlayer
local rng = Random.new()

local DIST, DIST_LOW = 240, 130
local SMOOTH = 90 -- further away = every 4th frame
local EDGE = 12 -- studs around the picture that still count as seen: hats, arms and shadows
local NEAR = 11 -- they turn to you
local HEAR = 28
local DANCE = 18
local CAR_HEAR, CAR_SPEED = 45, 50
local WAIT_MAX = 14 -- seconds a walker waits for you
local CATCH_UP = 0.6
local GREET_AGAIN = 90
local BREAK = { Full = { 5, 9 }, Low = { 10, 16 } } -- s of silence between lines
local ANGRY_CLICKS = 5 -- this many talks within a minute = the "Enough" line
local TOPIC_REST = 20 -- s before the same remark about your car, crown, loot or dance
local PLATE = 20 -- pixels

type Actor = {
	Npc: HubNpcs.Npc,
	Route: HubNpcs.Route?,
	Slot: number, -- which of 4 frames is theirs when they move rarely, so the work is spread out
	Model: Model,
	Root: BasePart, -- invisible, follows the head: prompt, name, bubble, sounds
	Prompt: ProximityPrompt,
	Top: number, -- from the neck to the top of the hat
	Parts: { BasePart },
	PartJoint: { string },
	Offsets: { CFrame },
	Joints: { [string]: CFrame },
	Pos: Vector3, -- Y = ground
	Rot: CFrame,
	Lag: number,
	GroundAt: Vector3?,
	Stood: number, -- how long you have been standing there
	ActAt: number?,
	LastTalk: number,
	Clicks: { number },
	GreetedAt: number,
	Topics: { [string]: number },
	Bubble: SpeechBubble.Bubble?,
	BubbleUntil: number,
	Script: { { At: number, Text: string } }, -- the rest of the current talk
	Fx: { { At: number, Kind: string } },
	Last: { [string]: string }, -- last line of every list
}

local folder = Instance.new("Folder")
folder.Name = "HubNpcs"
folder.Parent = Workspace

local actors: { Actor } = {}
local byId: { [string]: Actor } = {}

local function roll(): number
	return rng:NextNumber()
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function decor(p: BasePart)
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
end

----------------------------------------------------------------------
-- Talking
----------------------------------------------------------------------
local nextAt = 0 -- when somebody may speak on their own

local function hush(a: Actor)
	if a.Bubble and a.BubbleUntil > 0 then
		SpeechBubble.Hide(a.Bubble)
	end
	a.BubbleUntil = 0
end

local function say(a: Actor, text: string)
	text = HubNpcs.Fill(text, localPlayer.DisplayName, #a.Clicks, roll)
	local b = a.Bubble
	if not b then
		b = SpeechBubble.new(folder)
		a.Bubble = b
	end
	local read = 1.6 + #text * 0.045
	SpeechBubble.Show(b :: SpeechBubble.Bubble, text, a.Root, Vector3.new(0, a.Top + 0.4, 0), PLATE)
	a.BubbleUntil = os.clock() + read
	nextAt = math.max(nextAt, a.BubbleUntil + 1)
end

-- a line of the list, not the same as last time
local function pick(a: Actor, key: string, list: { string }): string
	local text = list[rng:NextInteger(1, #list)]
	if text == a.Last[key] and #list > 1 then
		text = list[(table.find(list, text) :: number) % #list + 1]
	end
	a.Last[key] = text
	return text
end

local function onStage(): boolean -- crate opening and other scenes take the camera
	local cam = Workspace.CurrentCamera
	return cam ~= nil and cam.CameraType ~= Enum.CameraType.Scriptable
end

----------------------------------------------------------------------
-- Small effects
----------------------------------------------------------------------
local function bits(pos: Vector3, colors: { Color3 }, n: number, size: Vector3, up: number, time: number)
	for i = 1, n do
		local p = Instance.new("Part")
		p.Name = "NpcBit"
		decor(p)
		p.CastShadow = false
		p.Size = size
		p.Color = colors[(i - 1) % #colors + 1]
		p.Material = Enum.Material.SmoothPlastic
		p.CFrame = CFrame.new(pos) * CFrame.Angles(roll() * 6, roll() * 6, roll() * 6)
		p.Parent = folder
		local a = i / n * 2 * math.pi + roll()
		local out = Vector3.new(math.cos(a), 0, math.sin(a)) * (1.5 + roll() * 2)
		local high = CFrame.new(pos + out * 0.7 + Vector3.new(0, up * (0.6 + roll() * 0.4), 0)) * CFrame.Angles(roll() * 6, roll() * 6, 0)
		local low = CFrame.new(pos + out + Vector3.new(0, -4, 0)) * CFrame.Angles(roll() * 6, 0, roll() * 6)
		TweenService:Create(p, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { CFrame = high }):Play()
		TweenService:Create(p, TweenInfo.new(time - 0.3, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 0, false, 0.3), { CFrame = low, Transparency = 1 }):Play()
		Debris:AddItem(p, time + 0.1)
	end
end

local STAR = Color3.fromRGB(255, 215, 70)
local function stars(head: BasePart) -- you got bonked
	for i = 1, 4 do
		local gui = Instance.new("BillboardGui")
		gui.Name = "BonkStar"
		gui.Adornee = head
		gui.Size = UDim2.fromScale(0.9, 0.9)
		gui.LightInfluence = 0
		gui.MaxDistance = 80
		local a = i / 4 * 2 * math.pi
		gui.StudsOffsetWorldSpace = Vector3.new(math.cos(a) * 0.5, 1.2, math.sin(a) * 0.5)
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, 1)
		label.Text = "★"
		label.TextScaled = true
		label.Font = Enum.Font.GothamBlack
		label.TextColor3 = STAR
		label.TextStrokeTransparency = 0.4
		label.Parent = gui
		gui.Parent = folder
		local b = a + 1.6
		TweenService:Create(gui, TweenInfo.new(1.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { StudsOffsetWorldSpace = Vector3.new(math.cos(b) * 2, 2.2, math.sin(b) * 2) }):Play()
		TweenService:Create(label, TweenInfo.new(0.4, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, 0, false, 0.9), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		Debris:AddItem(gui, 1.4)
	end
end

local FEATHERS = { Color3.fromRGB(136, 146, 172), Color3.fromRGB(100, 108, 132), Color3.fromRGB(240, 240, 248) }
local DUST = { Color3.fromRGB(186, 188, 196), Color3.fromRGB(150, 152, 162) }

local function effect(a: Actor, kind: string)
	local pos = a.Root.Position
	if kind == "Flash" then -- a small glow at the phone, nothing over the screen
		Sounds.PlayAt("Camera", a.Root)
		for i, p in a.Parts do
			if p.Name == "Phone" then
				local glow = Instance.new("Part")
				glow.Name = "NpcFlash"
				glow.Shape = Enum.PartType.Ball
				decor(glow)
				glow.CastShadow = false
				glow.Material = Enum.Material.Neon
				glow.Color = Color3.new(1, 1, 1)
				glow.Transparency = 0.2
				glow.Size = Vector3.one * 0.6
				glow.CFrame = a.Rot + a.Pos
				glow.CFrame *= a.Joints[a.PartJoint[i]] * a.Offsets[i]
				glow.Parent = folder
				TweenService:Create(glow, TweenInfo.new(0.35), { Size = Vector3.one * 2.6, Transparency = 1 }):Play()
				Debris:AddItem(glow, 0.5)
			end
		end
	elseif kind == "Bonk" then
		Sounds.PlayAt("NpcBonk", a.Root)
		local char = localPlayer.Character
		local head = char and char:FindFirstChild("Head")
		if head and head:IsA("BasePart") and (head.Position - pos).Magnitude < NEAR + 4 then
			stars(head)
		end
	elseif kind == "Feathers" then
		Sounds.PlayAt("NpcFeathers", a.Root)
		bits(pos, FEATHERS, 12, Vector3.new(0.14, 0.6, 0.24), 3, 2)
	elseif kind == "Poof" then
		Sounds.PlayAt("Land", a.Root, { Volume = 0.3, Pitch = 1.6 })
		bits(pos, DUST, 8, Vector3.new(0.24, 0.24, 0.24), 1, 0.9)
	elseif kind == "Whistle" then
		Sounds.PlayAt("NpcWhistle", a.Root)
	end
end

----------------------------------------------------------------------
-- The button
----------------------------------------------------------------------
local function act(a: Actor)
	if a.ActAt then
		return
	end
	local now = os.clock()
	local def = a.Npc.Act
	while a.Clicks[1] and now - a.Clicks[1] > 60 do
		table.remove(a.Clicks, 1)
	end
	table.insert(a.Clicks, now)
	local talks = if #a.Clicks >= ANGRY_CLICKS then def.Enough else def.Talks
	local i = rng:NextInteger(1, #talks)
	if i == a.LastTalk and #talks > 1 then
		i = i % #talks + 1
	end
	a.LastTalk = i
	a.Script = table.clone(talks[i])
	a.Fx = table.clone(def.Fx or {})
	a.GreetedAt = now
	a.ActAt = now
	a.Prompt.Enabled = false
	hush(a)
	nextAt = now + def.Time
end

----------------------------------------------------------------------
-- Building
----------------------------------------------------------------------
local function label(p: BasePart, text: string)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 50
	gui.MaxDistance = 90
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(0.9, 0.9)
	t.Position = UDim2.fromScale(0.05, 0.05)
	t.Text = text
	t.TextScaled = true
	t.Font = Enum.Font.FredokaOne
	local c = p.Color
	t.TextColor3 = if c.R + c.G + c.B < 1.2 then Color3.new(1, 1, 1) else Color3.fromRGB(28, 24, 38)
	t.Parent = gui
	gui.Parent = p
end

local function newActor(npc: HubNpcs.Npc): Actor
	local model = Instance.new("Model")
	model.Name = npc.Id
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(0.4, 0.4, 0.4)
	root.Transparency = 1
	root.CastShadow = false
	decor(root)
	root.Parent = model

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "TalkPrompt"
	prompt.ObjectText = "" -- the plate has the name
	prompt.ActionText = npc.Act.Prompt
	prompt.KeyboardKeyCode = Keys.Get("PetCat").Key
	prompt.GamepadKeyCode = Keys.Get("PetCat").Pad
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = root

	local a: Actor = {
		Npc = npc, Route = HubNpcs.Route(npc), Slot = #actors, Model = model, Root = root, Prompt = prompt, Top = 0,
		Parts = {}, PartJoint = {}, Offsets = {}, Joints = {},
		Pos = Vector3.new(npc.X, 0.5, npc.Z), Rot = CFrame.Angles(0, math.rad(npc.Yaw), 0), Lag = 0, GroundAt = nil,
		Stood = 0, ActAt = nil, LastTalk = 0, Clicks = {}, GreetedAt = -GREET_AGAIN, Topics = {},
		Bubble = nil, BubbleUntil = 0, Script = {}, Fx = {}, Last = {},
	}
	for _, def in HubNpcs.Parts(npc) do
		local p = Instance.new("Part")
		p.Name = def.Name
		if def.Shape == "Ball" then
			p.Shape = Enum.PartType.Ball
		elseif def.Shape == "Cylinder" then
			p.Shape = Enum.PartType.Cylinder
		end
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Size = def.Size
		p.Color = def.Color
		p.Transparency = def.Alpha or 0
		p.Material = if def.Neon then Enum.Material.Neon else Enum.Material.SmoothPlastic
		p.CastShadow = def.Shadow == true
		decor(p)
		if def.Text then
			label(p, def.Text)
		end
		p.Parent = model
		table.insert(a.Parts, p)
		table.insert(a.PartJoint, def.Joint)
		table.insert(a.Offsets, def.CF)
		if def.Joint == "Head" then
			a.Top = math.max(a.Top, def.CF.Position.Y + def.Size.Y / 2)
		end
	end

	local plate = Instance.new("BillboardGui")
	plate.Name = "NamePlate"
	plate.Adornee = root
	plate.Size = UDim2.fromOffset(200, PLATE)
	plate.StudsOffsetWorldSpace = Vector3.new(0, a.Top + 0.4, 0)
	plate.SizeOffset = Vector2.new(0, 0.5)
	plate.LightInfluence = 0
	plate.MaxDistance = 28
	WorldText.Label(plate, WorldText.Priority.Ambient)
	local name = Instance.new("TextLabel")
	name.BackgroundTransparency = 1
	name.Size = UDim2.fromScale(1, 1)
	name.Text = npc.Name
	name.TextSize = 15
	name.Font = Enum.Font.FredokaOne
	name.TextColor3 = Color3.fromRGB(255, 236, 150)
	name.TextStrokeTransparency = 0.3
	name.Parent = plate
	plate.Parent = root

	prompt.Triggered:Connect(function()
		act(a)
	end)
	return a -- parented by the first step near the camera, already in its place
end

for _, npc in HubNpcs.List do
	local a = newActor(npc)
	table.insert(actors, a)
	byId[npc.Id] = a
end

----------------------------------------------------------------------
-- Moving
----------------------------------------------------------------------
local fan: HubNpcs.FanState = { Pos = flat(byId.kevin.Pos), Following = false, Since = 0, RestUntil = 0 }
local statue: HubNpcs.StatueState = { Pos = flat(byId.statue.Pos), Pose = 1, HiddenFor = 0, Moved = false }

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include

-- the hub is flat, only pavements, roads and the plaza differ a little
local function ground(a: Actor, p: Vector3): number
	local last = a.GroundAt
	if last and (flat(last) - p).Magnitude < 1 then
		return last.Y
	end
	local map = Workspace:FindFirstChild("Map")
	if not map then
		return a.Pos.Y
	end
	rayParams.FilterDescendantsInstances = { map }
	local hit = Workspace:Raycast(p + Vector3.new(0, 3, 0), Vector3.new(0, -5, 0), rayParams)
	if not hit then -- not streamed in yet: ask again next time
		return a.Pos.Y
	end
	local y = math.clamp(hit.Position.Y, 0, 1.2)
	a.GroundAt = Vector3.new(p.X, y, p.Z)
	return y
end

local frame = 0

local function inPicture(cam: Camera, p: Vector3): boolean
	local at = cam.CFrame:PointToObjectSpace(p)
	local ahead = math.max(0, -at.Z)
	local view = cam.ViewportSize
	local high = math.tan(math.rad(cam.FieldOfView / 2)) * ahead
	return at.Z < EDGE and math.abs(at.Y) < high * 1.05 + EDGE and math.abs(at.X) < high * 1.05 * view.X / math.max(1, view.Y) + EDGE
end

local function move(a: Actor, dt: number, now: number, me: Vector3?, dancing: boolean, cam: Camera, dist: number, parts: { BasePart }, cfs: { CFrame })
	local npc = a.Npc
	local eye = cam.CFrame.Position
	local acting = a.ActAt ~= nil
	if a.ActAt and now - a.ActAt > npc.Act.Time then
		a.ActAt, acting = nil, false
		a.Prompt.Enabled = true
	end

	-- where
	local near = me ~= nil and (flat(me) - flat(a.Pos)).Magnitude < NEAR
	a.Stood = if near then a.Stood + dt else 0
	local mood = "Idle"
	local pos, dir = flat(a.Pos), nil :: Vector3?
	if npc.Id == "kevin" then
		if not acting then
			local before = fan.Pos
			local event
			mood, event = HubNpcs.FanStep(fan, me, now, dt)
			pos = fan.Pos
			dir = if mood ~= "Idle" then pos - before else nil
			local quiet = localPlayer:GetAttribute("FxQuality") == "Off" or not onStage()
			if event == "Found" and not quiet then
				a.GreetedAt = now
				say(a, pick(a, "Hello", npc.Hello))
			elseif event == "GaveUp" and not quiet then
				say(a, pick(a, "GaveUp", HubNpcs.GaveUp))
			end
		end
	elseif npc.Id == "statue" then
		if not acting then
			local _, seen = cam:WorldToViewportPoint(a.Pos + Vector3.new(0, 3, 0))
			if HubNpcs.StatueStep(statue, me, seen, dt) and me then
				local look = flat(me) - statue.Pos
				if look.Magnitude > 0.5 then
					a.Rot = CFrame.lookAt(Vector3.zero, look)
				end
				table.clear(a.Joints) -- no gliding: nobody saw it move
				if look.Magnitude < NEAR and a.Model.Parent then
					Sounds.PlayAt("Land", a.Root, { Volume = 0.2, Pitch = 0.7 })
				end
			end
			pos = statue.Pos
		end
	elseif a.Route then
		local wait = acting or (near and a.Lag < WAIT_MAX)
		if wait then
			a.Lag += dt
		elseif not near then
			a.Lag = math.max(0, a.Lag - dt * CATCH_UP)
		end
		local walking, p, d = HubNpcs.At(a.Route, Workspace:GetServerTimeNow() - a.Lag)
		pos = p
		if walking and not wait then
			mood, dir = "Walk", d
		end
	end

	-- hidden far away
	local far = (pos - flat(eye)).Magnitude
	if far > dist or math.abs(eye.Y) > dist then
		a.Pos = Vector3.new(pos.X, a.Pos.Y, pos.Z)
		if a.Model.Parent then
			a.Model.Parent = nil
			hush(a)
		end
		return
	end
	local fresh = a.Model.Parent == nil
	if not fresh and (far > SMOOTH or not inPicture(cam, a.Pos + Vector3.new(0, 3, 0))) then
		if (frame + a.Slot) % 4 ~= 0 then
			a.Pos = Vector3.new(pos.X, a.Pos.Y, pos.Z)
			return
		end
		dt *= 4
	end
	local y = ground(a, pos)
	a.Pos = Vector3.new(pos.X, if fresh then y else a.Pos.Y + (y - a.Pos.Y) * math.min(1, dt * 12), pos.Z)

	-- what
	local t = now
	if a.ActAt then
		mood, t = "Act", now - a.ActAt
	elseif mood == "Idle" and me and (flat(me) - pos).Magnitude < DANCE and dancing then
		mood = "Dance"
	elseif mood == "Idle" and near then
		mood = "Near"
	end

	-- facing
	if not npc.Still then
		local want: CFrame? = nil
		if (near or acting or mood == "Dance") and me and mood ~= "Walk" and mood ~= "Run" then
			local d = flat(me) - pos
			want = if d.Magnitude > 0.5 then CFrame.lookAt(Vector3.zero, d) else nil
		elseif dir and dir.Magnitude > 0.001 then
			want = CFrame.lookAt(Vector3.zero, dir)
		elseif not a.Route then
			want = CFrame.Angles(0, math.rad(npc.Yaw), 0)
		end
		if want then
			a.Rot = if fresh then want else a.Rot:Lerp(want, math.min(1, dt * 8))
		end
	end

	-- pose, joints glide from one to the next
	local at = a.Rot + a.Pos
	local blend = if fresh or npc.Id == "statue" then 1 else math.min(1, dt * (if mood == "Idle" then 8 else 18))
	for joint, target in HubNpcs.Pose(npc, mood, t, statue.Pose) do
		local old = a.Joints[joint]
		a.Joints[joint] = if old and blend < 1 then old:Lerp(target, blend) else target
	end
	for i, p in a.Parts do
		table.insert(parts, p)
		table.insert(cfs, at * a.Joints[a.PartJoint[i]] * a.Offsets[i])
	end
	table.insert(parts, a.Root)
	table.insert(cfs, CFrame.new((at * a.Joints.Head).Position))
	if fresh then
		a.Model.Parent = folder
	end
end

----------------------------------------------------------------------
-- What they say on their own
----------------------------------------------------------------------
local function remark(a: Actor, topic: string, list: { string }?, now: number): boolean
	if not list or now - (a.Topics[topic] or -TOPIC_REST) < TOPIC_REST then
		return false
	end
	a.Topics[topic] = now
	say(a, pick(a, topic, list))
	return true
end

local function chat(now: number, me: Vector3, root: BasePart, dancing: boolean, quality: any)
	local best, bestDist = nil :: Actor?, math.huge
	for _, a in actors do
		local d = (flat(me) - flat(a.Pos)).Magnitude
		if a.Model.Parent and not a.ActAt and d < bestDist and math.abs(me.Y - a.Pos.Y) < 20 then
			best, bestDist = a, d
		end
	end
	if not best or bestDist > CAR_HEAR then
		return
	end
	local a, npc = best :: Actor, (best :: Actor).Npc
	local hum = root.Parent and root.Parent:FindFirstChildOfClass("Humanoid")
	if hum and hum.SeatPart then -- in a car: only the angry shouting, at once
		if root.AssemblyLinearVelocity.Magnitude > CAR_SPEED then
			remark(a, "Car", npc.Car, now)
		end
		return
	end
	if bestDist > HEAR or now < nextAt or a.BubbleUntil > 0 then
		return
	end
	local pause = if quality == "Low" then BREAK.Low else BREAK.Full
	nextAt = now + rng:NextNumber(pause[1], pause[2])
	if now - a.GreetedAt > GREET_AGAIN and bestDist < NEAR + 6 then
		a.GreetedAt = now
		say(a, pick(a, "Hello", npc.Hello))
	elseif dancing and bestDist < DANCE and remark(a, "Dance", npc.Dance, now) then
		return
	elseif localPlayer:GetAttribute("CarryingInfluencer") and remark(a, "Loot", npc.Loot, now) then
		return
	elseif localPlayer:GetAttribute("HasCrown") and remark(a, "Crown", npc.Crown, now) then
		return
	else
		say(a, pick(a, "Idle", npc.Idle))
	end
	nextAt = math.max(nextAt, a.BubbleUntil + rng:NextNumber(pause[1], pause[2]) / 2)
end

RunService.Heartbeat:Connect(function(dt)
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	frame += 1
	local now = os.clock()
	local quality = localPlayer:GetAttribute("FxQuality")
	local dist = if quality == "Low" or quality == "Off" then DIST_LOW else DIST
	local char = localPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local me: Vector3? = nil
	if root and root:IsA("BasePart") and math.abs(root.Position.Y) < 25 then
		me = root.Position
	end
	local walker = if hum and hum.SeatPart then nil else me -- nobody waits for a car
	local dancing = char ~= nil and char:GetAttribute("Emote") ~= nil

	local parts: { BasePart }, cfs: { CFrame } = {}, {}
	for _, a in actors do
		move(a, dt, now, walker, dancing, cam, dist, parts, cfs)
	end
	if #parts > 0 then
		Workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
	end

	local stage = onStage()
	for _, a in actors do
		local into = if a.ActAt then now - a.ActAt else math.huge
		while a.Script[1] and into >= a.Script[1].At do
			local line = table.remove(a.Script, 1) :: any
			if stage and a.Model.Parent then
				say(a, line.Text)
			end
		end
		while a.Fx[1] and into >= a.Fx[1].At do
			local fx = table.remove(a.Fx, 1) :: any
			if stage and a.Model.Parent then
				effect(a, fx.Kind)
			end
		end
		if a.BubbleUntil > 0 and (now >= a.BubbleUntil or not stage) then
			hush(a)
		end
	end
	if stage and quality ~= "Off" and me and root and root:IsA("BasePart") and frame % 10 == 0 then
		chat(now, me, root, dancing, quality)
	end
end)
