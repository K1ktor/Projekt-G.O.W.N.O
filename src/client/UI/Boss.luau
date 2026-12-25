-- Boss: everything a player sees and hears of the server bosses (server: BossService). This file has what they share:
-- a big health bar over his head, a card with what to do now (only on the platform), a JOIN button for everybody else.
-- The boss himself and the warnings of his attacks are in client/Bosses/<Name>, drawn by each client, only while an event is
-- on and the platform is not too far away.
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
local Theme = require(script.Parent.Theme)
local Waypoint = require(script.Parent.Waypoint)
local MiniGameHud = require(script.Parent.MiniGameHud)

local Views = script.Parent.Parent:WaitForChild("Bosses")

local Boss = {}

local B = Config.Boss
local player = Players.LocalPlayer
local rgb = Color3.fromRGB
local CORAL, RED, GOLD, GREEN, ORANGE, WHITE = rgb(255, 92, 104), rgb(255, 40, 40), rgb(255, 205, 60), rgb(90, 230, 110), rgb(255, 170, 50), rgb(255, 255, 255)
local SEEN = 1300 -- studs from the camera: further away he is not drawn
local FEEL = 260 -- shaking and flashes
local BIG_BUTTON = 25 -- s the big JOIN button shows at the start of a phase, then only the chip is left

local ctx: any
local state: Configuration
local chip: any
local card: any
local waypoint: any
local joinButton: any
local folder: Folder

local views: { [string]: any } = {}
local view: any = nil -- who is on, or comes next
local shown: any = nil -- the one that is built
local bar: any = nil
type Effect = { Ends: number, Draw: (now: number) -> (), Stop: () -> () }
local effects: { Effect } = {}
local lastPhase = "Idle"
local lastBoss = ""
local lastStart = -1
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
-- The boss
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
	local name = text(0, 0.5, view.Color)
	name.Text = "👑 " .. view.Name
	local back = Theme.new("Frame", { Position = UDim2.fromScale(0.04, 0.54), Size = UDim2.fromScale(0.92, 0.42), BackgroundColor3 = rgb(40, 20, 40), BorderSizePixel = 0, Parent = gui })
	Theme.new("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = back })
	local fill = Theme.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = CORAL, BorderSizePixel = 0, Parent = back })
	Theme.new("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = fill })
	local percent = Theme.Label({ Text = "", TextScaled = true, Size = UDim2.fromScale(1, 0.9), Position = UDim2.fromScale(0, 0.05), ZIndex = 3, Parent = back })
	return { Anchor = anchor, Gui = gui, Fill = fill, Percent = percent }
end

local function draw(now: number, dt: number)
	local phase = lastPhase
	local show = (phase == "Fight" or phase == "Down" or phase == "Gone") and distance() < SEEN
	if shown and (not show or shown ~= view) then
		shown.Remove()
		bar.Anchor:Destroy()
		shown, bar = nil, nil
	end
	if not show then
		return
	end
	if not shown then
		view.Build()
		bar = buildBar()
		shown = view
	end
	bump = math.max(0, bump - dt * 6)
	local shake = CFrame.new(math.sin(now * 70) * bump * 0.5, 0, 0)
	local top, color, text = view.Draw(now, dt, shake)
	local health = get("Health", 1)
	bar.Gui.Enabled = phase == "Fight" and now - get("StartAt", 0) > B.DropSeconds
	bar.Anchor.Position = top
	bar.Fill.Size = UDim2.fromScale(math.max(0.03, health), 1)
	bar.Fill.BackgroundColor3 = color or (if get("Rage", false) then RED else view.Color)
	bar.Percent.Text = text or ("%d%%"):format(math.ceil(health * 100))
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

local function onAttack(a: any)
	if type(a) ~= "table" or type(a.At) ~= "number" or lastPhase ~= "Fight" or distance() > SEEN then
		return
	end
	view.OnAttack(a)
end

----------------------------------------------------------------------
-- What client/Bosses/<Name> may use. A view = function(kit) -> { Icon, Name, Color,
--   Build(), Remove(), Draw(now, dt, shake) -> top of his head, bar colour?, bar text?, OnAttack(attack), Clear(),
--   Hint(now) -> what to do now?, colour? (nil = own prize progress), Land() }
----------------------------------------------------------------------
local kit: any = {
	Get = get, Feel = feel, Ghost = ghost, Effect = addEffect, Sparks = sparks, Disc = disc, ClearEffects = clearEffects,
	Phase = function(): string
		return lastPhase
	end,
}

----------------------------------------------------------------------
-- HUD
----------------------------------------------------------------------
local function hint(now: number): (string, Color3)
	local text, color = view.Hint(now)
	if text then
		return text, color or ORANGE
	end
	if not player:GetAttribute("InBossFight") then
		return "Hands free and on foot, then hit him!", WHITE
	end
	local share = tonumber(player:GetAttribute("BossShare")) or 0
	for i, p in B.Prizes do
		if share < p.Share then
			return ("🎁 Prize %d of %d: %d%%, keep going!"):format(i, #B.Prizes, math.floor(share / p.Share * 100)), WHITE
		end
	end
	return "🎁 TOP PRIZE is yours! Finish him!", GREEN
end

local function refresh()
	local now = Theme.Now()
	local phase = get("Phase", "Idle")
	local id, start = get("Boss", "crab"), get("StartAt", 0)
	-- the console may start the other one in the middle of a fight: then only Boss and StartAt change
	local again = phase == lastPhase and (id ~= lastBoss or phase == "Fight" and start ~= lastStart)
	if phase ~= lastPhase or again then
		if view then
			view.Clear()
		end
		lastPhase, lastBoss = phase, id
		view = views[id]
		phaseSeen = now
		seenHealth, landed = 1, false
		beam = beam and again
		clearEffects()
		if again then
			seenHealth = get("Health", 1)
		elseif phase == "Warn" then
			Theme.PlaySound("Horn", 0.7, 0.6)
		elseif phase == "Down" and feel() then
			ctx.Effects.Shake(0.8, 1.6)
			ctx.Effects.Confetti(60)
		end
	end
	lastStart = start
	local left = math.max(0, get("EndsAt", 0) - now)
	if phase == "Fight" and not landed and now - start >= B.DropSeconds then
		landed = true
		if now - start < B.DropSeconds + 1 then
			view.Land()
			Sounds.PlayAt("Explosion", Plan.FloorCenter)
			sparks(Plan.FloorCenter, view.Color, 60)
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
		card.Show({ Title = view.Icon .. " HE LANDS IN " .. Theme.Time(math.ceil(left)), Text = "Grab a weapon and wait here!", Color = view.Color, Left = left / B.WarnSeconds })
	elseif here and phase == "Fight" then
		local text, color = hint(now)
		card.Show({ Title = view.Icon .. " " .. view.Name, Text = text, Color = if color == WHITE then view.Color else color, Left = health })
	elseif here and phase == "Down" then
		card.Show({ Title = "🏆 YOU BEAT HIM!", Text = "Take your crate home!", Color = GREEN })
	elseif here and phase == "Gone" then
		card.Show({ Title = view.Icon .. " HE GOT AWAY", Text = "More people = a stronger team", Color = ORANGE })
	else
		card.Hide()
	end

	local open = (phase == "Warn" or phase == "Fight") and not here and not ctx.IsNewcomer()
	local big = open and now - phaseSeen < BIG_BUTTON
	joinButton.Set(if not big then nil elseif phase == "Warn" then view.Icon .. " BOSS IN " .. Theme.Time(math.ceil(left)) .. ": JOIN!" else view.Icon .. " BOSS FIGHT: JOIN!")
	chip.Set(if not open or big then nil elseif phase == "Warn" then view.Icon .. " Boss in " .. Theme.Time(math.ceil(left)) .. ", tap to join" else ("%s Boss fight, %d%% left, tap to join"):format(view.Icon, math.ceil(health * 100)))
	waypoint:SetTarget(if open and beam then Vector3.new(Plan.Center.X, 4, Plan.HubEdgeZ) else nil, view.Icon .. " BOSS")
end

local function join()
	Theme.PlaySound("Click", 0.4)
	beam = true -- if the teleport is refused (loot, car) the beam shows the way
	Remotes.Event("BossJoin"):FireServer()
end

local lastFrame = 0
local function frame()
	local now = Theme.Now()
	local dt = math.clamp(now - lastFrame, 0, 0.1)
	lastFrame = now
	draw(now, dt)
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
	kit.Folder, kit.Ctx = folder, ctx
	for id, name in { crab = "Crab", washer = "Washer" } do
		views[id] = require(Views:WaitForChild(name) :: ModuleScript)(kit)
	end
	waypoint = Waypoint.new(CORAL)
	card = MiniGameHud.Card(ctx, "BossCard")
	chip = MiniGameHud.Chip(ctx, "BossChip", CORAL, 3, join)
	joinButton = MiniGameHud.Join(ctx, "BossJoin", CORAL, 1990, join)
	task.spawn(function()
		state = ReplicatedStorage:WaitForChild("BossState") :: Configuration
		refresh()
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
