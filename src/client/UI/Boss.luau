-- Boss: everything a player sees and hears of the server boss KING CRABARAZZI (server: BossService, model: Shared/BossModel).
-- * the crab himself, built and moved by each client, only while an event is on and the platform is not too far away
-- * attack warnings on the floor: red circles with falling phones, the cone of the flash, the shock wave
-- * a big health bar over his head, a card with what to do now (only on the platform), a JOIN button for everybody else
-- The warnings are gameplay, so they stay with Effects set to Off. Only confetti, shaking and flashes go away.
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local Plan = require(Shared:WaitForChild("BossPlan"))
local BossModel = require(Shared:WaitForChild("BossModel"))
local Theme = require(script.Parent.Theme)
local Waypoint = require(script.Parent.Waypoint)
local MiniGameHud = require(script.Parent.MiniGameHud)

local Boss = {}

local B = Config.Boss
local player = Players.LocalPlayer
local rgb = Color3.fromRGB
local CORAL, RED, GOLD, GREEN, ORANGE, WHITE = rgb(255, 92, 104), rgb(255, 40, 40), rgb(255, 205, 60), rgb(90, 230, 110), rgb(255, 170, 50), rgb(255, 255, 255)
local SEEN = 1300 -- studs from the camera: further away he is not drawn
local FEEL = 260 -- shaking and flashes
local BIG_BUTTON = 25 -- s the big JOIN button shows at the start of a phase, then only the chip is left
local WARN = { Phones = B.Phones.Warn, Flash = B.Flash.Warn, Flop = B.Flop.Warn, Low = 0.6 }

local ctx: any
local state: Configuration
local chip: any
local card: any
local waypoint: any
local joinButton: TextButton
local folder: Folder

local rig: any = nil
local bar: any = nil
local yaw = math.pi
local current: any = nil -- the newest attack, for his moves
type Effect = { Ends: number, Draw: (now: number) -> (), Stop: () -> () }
local effects: { Effect } = {}
local lastPhase = "Idle"
local phaseSeen = 0
local landed = false
local seenHealth = 1
local bump = 0 -- he twitches when hit
local beam = false

local function get(name: string, default: any): any
	local v = state:GetAttribute(name)
	return if v == nil then default else v
end

local function distance(): number
	local camera = workspace.CurrentCamera
	return if camera then (camera.CFrame.Position - Plan.FloorCenter).Magnitude else math.huge
end

local function feel(): boolean
	return (ctx.Juice == nil or ctx.Juice.GetQuality() > 0) and distance() < FEEL
end

local function onPlatform(): boolean
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	return root ~= nil and Plan.Inside(root.Position)
end

local function ghost(size: Vector3, color: Color3, transparency: number, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	if shape then
		p.Shape = shape
	end
	p.Size = size
	p.Color = color
	p.Transparency = transparency
	p.Material = Enum.Material.Neon
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.Parent = folder
	return p
end

----------------------------------------------------------------------
-- The crab
----------------------------------------------------------------------
local function buildBar(): any
	local anchor = ghost(Vector3.one, WHITE, 1)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromScale(46, 9)
	gui.LightInfluence = 0
	gui.MaxDistance = SEEN
	gui.AlwaysOnTop = false
	gui.Parent = anchor
	local function text(y: number, h: number, color: Color3): TextLabel
		local t = Theme.Label({ Text = "", TextScaled = true, TextColor3 = color, Position = UDim2.fromScale(0, y), Size = UDim2.fromScale(1, h), Parent = gui })
		return t
	end
	local name = text(0, 0.5, CORAL)
	name.Text = "👑 " .. B.Name
	local back = Theme.new("Frame", { Position = UDim2.fromScale(0.04, 0.54), Size = UDim2.fromScale(0.92, 0.42), BackgroundColor3 = rgb(40, 20, 40), BorderSizePixel = 0, Parent = gui })
	Theme.new("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = back })
	local fill = Theme.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = CORAL, BorderSizePixel = 0, Parent = back })
	Theme.new("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = fill })
	local percent = Theme.Label({ Text = "", TextScaled = true, Size = UDim2.fromScale(1, 0.9), Position = UDim2.fromScale(0, 0.05), ZIndex = 3, Parent = back })
	return { Anchor = anchor, Gui = gui, Fill = fill, Percent = percent }
end

local function removeCrab()
	if rig then
		rig.Model:Destroy()
		bar.Anchor:Destroy()
		rig, bar = nil, nil
	end
end

local function drawCrab(now: number, dt: number)
	local phase = lastPhase
	local start = get("StartAt", 0)
	local show = (phase == "Fight" or phase == "Down" or phase == "Gone") and distance() < SEEN
	if not show then
		removeCrab()
		return
	end
	if not rig then
		rig = BossModel.Build()
		rig.Model.Parent = folder
		bar = buildBar()
		yaw = get("Yaw", math.pi)
	end
	local turn = (get("Yaw", math.pi) - yaw + math.pi) % (2 * math.pi) - math.pi
	yaw += turn * math.min(1, dt * 6)
	local offset, joints, glow = BossModel.Animate(now, { Phase = phase, StartAt = start, Attack = current, Rage = get("Rage", false), Warn = WARN, Drop = B.DropSeconds })
	bump = math.max(0, bump - dt * 6)
	local root = CFrame.new(Plan.FloorCenter) * CFrame.Angles(0, yaw, 0) * offset * CFrame.new(math.sin(now * 70) * bump * 0.5, 0, 0)
	workspace:BulkMoveTo(rig.Parts, BossModel.Pose(rig, root, joints), Enum.BulkMoveMode.FireCFrameChanged)
	for _, p in rig.Glow do
		p.Transparency = 1 - glow
	end
	local low = current ~= nil and current.Kind == "Low" and now < current.Ends
	for _, p in rig.Screen do
		p.Color = if low then (if now % 0.6 < 0.3 then RED else rgb(70, 20, 30)) else rgb(130, 255, 90)
	end
	local health = get("Health", 1)
	bar.Gui.Enabled = phase == "Fight" and now - start > B.DropSeconds
	bar.Anchor.Position = Plan.FloorCenter + Vector3.new(0, 55 + math.max(0, offset.Position.Y), 0)
	bar.Fill.Size = UDim2.fromScale(math.max(0.03, health), 1)
	bar.Fill.BackgroundColor3 = if low then GOLD elseif health < B.RageBelow then RED else CORAL
	bar.Percent.Text = if low then "🪫 LOW BATTERY! HITS x" .. B.LowMult else ("%d%%"):format(math.ceil(health * 100))
end

----------------------------------------------------------------------
-- Attack warnings
----------------------------------------------------------------------
local function addEffect(ends: number, parts: { Instance }, draw: (number) -> (), stop: (() -> ())?)
	table.insert(effects, {
		Ends = ends,
		Draw = draw,
		Stop = function()
			for _, p in parts do
				p:Destroy()
			end
			if stop then
				stop()
			end
		end,
	})
end

local function clearEffects()
	for _, e in effects do
		e.Ends = -1
	end
end

local function sparks(at: Vector3, color: Color3, amount: number)
	if not feel() then
		return
	end
	local p = ghost(Vector3.new(4, 0.5, 4), color, 1)
	p.Position = at
	local e = Instance.new("ParticleEmitter")
	e.Color = ColorSequence.new(WHITE, color)
	e.LightEmission = 0.8
	e.Size = NumberSequence.new(1.6, 0)
	e.Lifetime = NumberRange.new(0.4, 0.9)
	e.Speed = NumberRange.new(18, 44)
	e.Acceleration = Vector3.new(0, -70, 0)
	e.SpreadAngle = Vector2.new(70, 70)
	e.EmissionDirection = Enum.NormalId.Top
	e.Rate = 0
	e.Parent = p
	e:Emit(amount)
	Debris:AddItem(p, 1.2)
end

local function disc(at: Vector3, radius: number, lift: number, transparency: number): Part
	local p = ghost(Vector3.new(0.2, radius * 2, radius * 2), RED, transparency, Enum.PartType.Cylinder)
	p.CFrame = CFrame.new(at.X, Plan.Floor + lift, at.Z) * CFrame.Angles(0, 0, math.pi / 2)
	return p
end

local function showPhones(a: any)
	local hit = a.At + B.Phones.Warn
	for _, spot in a.Spots do
		local ring, fill = disc(spot, B.Phones.Radius, 0.2, 0.6), disc(spot, 0.5, 0.35, 0.25)
		local case = ghost(Vector3.new(7, 13, 1.4), rgb(30, 32, 50), 0)
		case.Material = Enum.Material.SmoothPlastic
		local screen = ghost(Vector3.new(6, 11.4, 1.6), rgb(90, 210, 255), 0)
		local spin = math.random() * 6
		addEffect(hit, { ring, fill, case, screen }, function(now)
			local t = math.clamp((now - a.At) / B.Phones.Warn, 0, 1)
			local width = math.max(1, B.Phones.Radius * 2 * t)
			fill.Size = Vector3.new(0.2, width, width)
			local cf = CFrame.new(spot + Vector3.new(0, 6 + 190 * (1 - t), 0)) * CFrame.Angles(0, spin, 0) * CFrame.Angles((1 - t) * 9, 0, 0)
			case.CFrame, screen.CFrame = cf, cf
		end, function()
			if lastPhase == "Fight" then
				sparks(spot, rgb(90, 210, 255), 18)
				Sounds.PlayAt("Smash", spot, { Volume = 0.5 })
			end
		end)
	end
end

-- flat right-angled triangle: M = the right angle, along = leg to the outside (length h), side = the other leg (length s)
local function flatTriangle(m: Vector3, along: Vector3, h: number, side: Vector3, s: number): WedgePart
	local w = Instance.new("WedgePart")
	w.Size = Vector3.new(0.2, s, h)
	w.CFrame = CFrame.fromMatrix(m - along * (h / 2) + side * (s / 2), side:Cross(along), side, along)
	w.Color = RED
	w.Material = Enum.Material.Neon
	w.Anchored = true
	w.CanCollide, w.CanQuery, w.CanTouch, w.CastShadow = false, false, false, false
	w.Parent = folder
	return w
end

local function showFlash(a: any)
	local hit = a.At + B.Flash.Warn
	local parts: { any } = {}
	local n = 8
	local half = math.rad(B.Flash.HalfAngle) / n
	local h, s = B.Flash.Range * math.cos(half), B.Flash.Range * math.sin(half)
	for i = 1, n do
		local along = Plan.Dir(a.Dir + (2 * i - n - 1) * half)
		local side = Vector3.new(-along.Z, 0, along.X)
		local m = Plan.FloorCenter + Vector3.new(0, 0.25, 0) + along * h
		table.insert(parts, flatTriangle(m, along, h, side, s))
		table.insert(parts, flatTriangle(m, along, h, -side, s))
	end
	Sounds.PlayAt("BeamCharge", Plan.FloorCenter + Vector3.new(0, 26, 0))
	addEffect(hit, parts, function(now)
		local t = math.clamp((now - a.At) / B.Flash.Warn, 0, 1)
		-- blinks faster and faster, like a self-timer
		local on = math.sin(t * t * 60) > 0
		for _, p in parts do
			p.Transparency = (if on then 0.45 else 0.68) - 0.15 * t
			p.Color = if t > 0.8 then WHITE else RED
		end
	end, function()
		if lastPhase == "Fight" then
			Sounds.PlayAt("Camera", Plan.FloorCenter + Vector3.new(0, 26, 0), { Pitch = 0.6 })
			if feel() then
				ctx.Effects.Flash(WHITE, 0.35, 0.35)
			end
		end
	end)
end

local function showFlop(a: any)
	local land = a.At + B.Flop.Warn
	local shadow = disc(Plan.FloorCenter, Plan.Body + 4, 0.2, 0.55)
	addEffect(land, { shadow }, function() end, function()
		if lastPhase ~= "Fight" then
			return
		end
		Sounds.PlayAt("Explosion", Plan.FloorCenter, { Pitch = 0.7 })
		if feel() then
			ctx.Effects.Shake(0.5, 1.4)
		end
		-- the ring to jump over
		local anchor = ghost(Vector3.new(1, 1, 1), ORANGE, 1)
		anchor.CFrame = CFrame.new(Plan.FloorCenter + Vector3.new(0, 1, 0)) * CFrame.Angles(math.pi / 2, 0, 0)
		local wave = Instance.new("CylinderHandleAdornment")
		wave.Adornee = anchor
		wave.Height = 2
		wave.Color3 = ORANGE
		wave.Transparency = 0.15
		wave.ZIndex = 1
		wave.Parent = anchor
		addEffect(land + Plan.WaveSeconds(), { anchor }, function(now)
			local r = Plan.Wave(now - land)
			wave.Radius, wave.InnerRadius = r + 0.6, math.max(0, r - 1.4)
		end)
	end)
end

local function onAttack(a: any)
	if type(a) ~= "table" or type(a.At) ~= "number" or lastPhase ~= "Fight" or distance() > SEEN then
		return
	end
	current = a
	if a.Kind == "Phones" and type(a.Spots) == "table" then
		showPhones(a)
	elseif a.Kind == "Flash" and type(a.Dir) == "number" then
		showFlash(a)
	elseif a.Kind == "Flop" then
		showFlop(a)
	elseif a.Kind == "Low" then
		Sounds.PlayAt("BattleLose", Plan.FloorCenter + Vector3.new(0, 20, 0))
	end
end

----------------------------------------------------------------------
-- HUD
----------------------------------------------------------------------
local function hint(now: number): (string, Color3)
	local a = current
	if a then
		if a.Kind == "Low" and now < a.Ends then
			return ("🪫 LOW BATTERY! Hit him now, x%d!"):format(B.LowMult), GOLD
		elseif a.Kind == "Phones" and now < a.At + B.Phones.Warn then
			return "📵 Get out of the red circles!", ORANGE
		elseif a.Kind == "Flash" and now < a.At + B.Flash.Warn then
			return "📸 Say cheese? NO! Leave the red cone!", ORANGE
		elseif a.Kind == "Flop" and now < a.At + B.Flop.Warn + Plan.WaveSeconds() then
			return "🌊 JUMP over the orange wave!", ORANGE
		end
	end
	if not player:GetAttribute("InBossFight") then
		return "Hands free and on foot, then hit him!", WHITE
	end
	local share = tonumber(player:GetAttribute("BossShare")) or 0
	local top = B.Prizes[#B.Prizes].Share
	for i, p in B.Prizes do
		if share < p.Share then
			return ("🎁 Prize %d of %d: %d%%, keep hitting!"):format(i, #B.Prizes, math.floor(share / p.Share * 100)), WHITE
		end
	end
	return if share >= top then "🎁 TOP PRIZE is yours! Finish him!" else "", GREEN
end

local function refresh()
	local now = Theme.Now()
	local phase = get("Phase", "Idle")
	if phase ~= lastPhase then
		lastPhase = phase
		phaseSeen = now
		current, seenHealth, landed = nil, 1, false
		beam = false
		clearEffects()
		if phase == "Warn" then
			Theme.PlaySound("Horn", 0.7, 0.6)
		elseif phase == "Down" and feel() then
			ctx.Effects.Shake(0.8, 1.6)
			ctx.Effects.Confetti(60)
		end
	end
	local start, left = get("StartAt", 0), math.max(0, get("EndsAt", 0) - now)
	if phase == "Fight" and not landed and now - start >= B.DropSeconds then
		landed = true
		if now - start < B.DropSeconds + 1 then
			Sounds.PlayAt("RexRoar", Plan.FloorCenter + Vector3.new(0, 20, 0))
			Sounds.PlayAt("Explosion", Plan.FloorCenter)
			sparks(Plan.FloorCenter, CORAL, 60)
			if feel() then
				ctx.Effects.Shake(0.9, 2)
			end
		end
	end
	local health = get("Health", 1)
	if health < seenHealth then
		bump = 1
	end
	seenHealth = health

	local here = onPlatform()
	if here and phase == "Warn" then
		card.Show({ Title = "🦀 HE LANDS IN " .. Theme.Time(math.ceil(left)), Text = "Grab a weapon and wait here!", Color = CORAL, Left = left / B.WarnSeconds })
	elseif here and phase == "Fight" then
		local text, color = hint(now)
		card.Show({ Title = "🦀 " .. B.Name, Text = text, Color = if color == WHITE then CORAL else color, Left = health })
	elseif here and phase == "Down" then
		card.Show({ Title = "🏆 YOU BEAT HIM!", Text = "Take your crate home!", Color = GREEN })
	elseif here and phase == "Gone" then
		card.Show({ Title = "🦀 HE GOT AWAY", Text = "More people = a stronger team", Color = ORANGE })
	else
		card.Hide()
	end

	local open = (phase == "Warn" or phase == "Fight") and not here and not ctx.IsNewcomer()
	local big = open and now - phaseSeen < BIG_BUTTON
	joinButton.Parent.Visible = big
	if big then
		joinButton.Text = if phase == "Warn" then "🦀 BOSS IN " .. Theme.Time(math.ceil(left)) .. ": JOIN!" else "🦀 BOSS FIGHT: JOIN!"
	end
	chip.Set(if not open or big then nil elseif phase == "Warn" then "🦀 Boss in " .. Theme.Time(math.ceil(left)) .. ", tap to join" else ("🦀 Boss fight, %d%% left, tap to join"):format(math.ceil(health * 100)))
	waypoint:SetTarget(if open and beam then Vector3.new(Plan.Center.X, 4, Plan.HubEdgeZ) else nil, "🦀 BOSS")
end

local function join()
	Theme.PlaySound("Click", 0.4)
	beam = true -- if the teleport is refused (loot, car) the beam shows the way
	Remotes.Event("BossJoin"):FireServer()
end

local function buildJoin()
	local holder = Theme.new("Frame", {
		Name = "BossJoin",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 50),
		LayoutOrder = 1990,
		Visible = false,
		Parent = ctx.HudTop:WaitForChild("StatusRow"),
	})
	joinButton = Theme.Button({
		Name = "Join",
		Text = "",
		Color = CORAL,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 4),
		Size = UDim2.fromOffset(270, 42),
		TextSize = 20,
		Parent = holder,
		Callback = join,
	} :: any)
end

local lastFrame = 0
local function frame()
	local now = Theme.Now()
	local dt = math.clamp(now - lastFrame, 0, 0.1)
	lastFrame = now
	drawCrab(now, dt)
	for i = #effects, 1, -1 do
		local e = effects[i]
		if now >= e.Ends then
			table.remove(effects, i)
			e.Stop()
		else
			e.Draw(now)
		end
	end
end

function Boss.Init(c: any)
	ctx = c
	if not B.Enabled then
		return
	end
	folder = Instance.new("Folder")
	folder.Name = "BossFx"
	folder.Parent = workspace
	waypoint = Waypoint.new(CORAL)
	card = MiniGameHud.Card(ctx, "BossCard")
	chip = MiniGameHud.Chip(ctx, "BossChip", CORAL, 3, join)
	buildJoin()
	task.spawn(function()
		state = ReplicatedStorage:WaitForChild("BossState") :: Configuration
		state:GetAttributeChangedSignal("Phase"):Connect(refresh)
		Remotes.Event("BossAttack").OnClientEvent:Connect(onAttack)
		RunService.RenderStepped:Connect(frame)
		while true do
			refresh()
			task.wait(0.1)
		end
	end)
end

return Boss
