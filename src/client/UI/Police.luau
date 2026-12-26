-- Police: what players see of the silly police chases (server: PoliceService, numbers, lines, model: Shared/PolicePlan).
--   * chip with the wanted meter while it fills up
--   * the DONUT PATROL behind a chased driver, for everybody near: the server sends one point ten times a second, this
--     file drives the model along these points a moment later. Local parts, no physics, nothing collides.
--   * the driver: card with the stars, the time left and the radio, then a joke ticket or the green "you got away" card
--   * Effects: Low = drawn only from close, Off = no smoke
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Plan = require(Shared:WaitForChild("PolicePlan"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local Theme = require(script.Parent.Theme)
local MiniGameHud = require(script.Parent.MiniGameHud)
local SpeechBubble = require(script.Parent.SpeechBubble)

local Police = {}

local player = Players.LocalPlayer
local DIST, DIST_LOW = 420, 220
local LATE = 0.18 -- s behind the server: always two points to move between
local SIREN = 0.55 -- s per tone
local TALK = { 3.2, 4.6 } -- s between radio lines
local RESULT_SECONDS = 7
local RED, BLUE = Color3.fromRGB(255, 80, 90), Color3.fromRGB(110, 170, 255)
local GREEN = Color3.fromRGB(90, 230, 110)
local PAPER, INK = Color3.fromRGB(255, 244, 204), Color3.fromRGB(44, 40, 60)

type Car = {
	Folder: Configuration,
	Mine: boolean,
	Model: Model,
	Root: BasePart,
	Defs: { Plan.Part },
	Parts: { BasePart },
	Points: { { T: number, P: Vector3 } },
	Pos: Vector3,
	Rot: CFrame,
	Driven: number, -- studs, turns the square wheel
	Phase: string,
	Oops: number, -- OopsAt already shown
	SpinAt: number?,
	Tone: number,
	NextTalk: number,
	Bubble: SpeechBubble.Bubble,
	BubbleUntil: number,
	Line: string, -- for the card
}

local ctx: any
local rng = Random.new()
local folder: Folder
local cars: { [Configuration]: Car } = {}
local chip: any
local card: any
local result: any
local resultId = 0
local lastLine: { [string]: number } = {}

----------------------------------------------------------------------
-- The patrol car
----------------------------------------------------------------------
local function text(p: BasePart, words: string, faces: { string })
	for _, face in faces do
		local gui = Instance.new("SurfaceGui")
		gui.Face = (Enum.NormalId :: any)[face]
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 40
		gui.MaxDistance = 120
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(0.94, 0.9)
		label.Position = UDim2.fromScale(0.03, 0.05)
		label.Font = Enum.Font.FredokaOne
		label.TextScaled = true
		label.TextColor3 = INK
		label.Text = words
		label.Parent = gui
		gui.Parent = p
	end
end

local function decor(p: BasePart)
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
end

local function build(state: Configuration): Car
	local model = Instance.new("Model")
	model.Name = "DonutPatrol"
	local root = Instance.new("Part") -- sounds and the bubble
	root.Name = "Root"
	root.Size = Vector3.one
	root.Transparency = 1
	decor(root)
	root.Parent = model
	local defs = Plan.Parts(tonumber(state:GetAttribute("Level")) or 1)
	local parts = {}
	for i, def in defs do
		local p = Instance.new("Part")
		p.Name = def.Name
		if def.Shape then
			p.Shape = (Enum.PartType :: any)[def.Shape]
		end
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Size = def.Size
		p.Color = def.Color
		p.Material = if def.Neon then Enum.Material.Neon else Enum.Material.SmoothPlastic
		decor(p)
		if def.Text then
			text(p, def.Text, def.Faces or {})
		end
		p.Parent = model
		parts[i] = p
	end
	local at = state:GetAttribute("At") :: Vector3
	local bubble = SpeechBubble.new(folder)
	bubble.Gui.MaxDistance = 200
	return {
		Folder = state, Mine = state.Name == tostring(player.UserId), Model = model, Root = root, Defs = defs, Parts = parts,
		Points = { { T = os.clock(), P = at } }, Pos = at, Rot = CFrame.new(), Driven = 0, Phase = "", Oops = 0, SpinAt = nil,
		Tone = 0, NextTalk = 0, Bubble = bubble, BubbleUntil = 0, Line = "",
	}
end

local function smoke(at: Vector3)
	if player:GetAttribute("FxQuality") == "Off" then
		return
	end
	local holder = Instance.new("Part")
	holder.Name = "PoliceSmoke"
	holder.Size = Vector3.one
	holder.Transparency = 1
	holder.CFrame = CFrame.new(at + Vector3.new(0, 3, 0))
	decor(holder)
	local e = Instance.new("ParticleEmitter")
	e.Rate = 0
	e.Speed = NumberRange.new(6, 14)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Lifetime = NumberRange.new(0.5, 1)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 3), NumberSequenceKeypoint.new(1, 7) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	e.Color = ColorSequence.new(Color3.fromRGB(245, 245, 250))
	e.Parent = holder
	holder.Parent = folder
	e:Emit(16)
	Debris:AddItem(holder, 1.5)
end

local function say(c: Car, kind: string)
	local list = Plan.Radio[kind]
	local i = rng:NextInteger(1, #list)
	if i == lastLine[kind] and #list > 1 then
		i = i % #list + 1
	end
	lastLine[kind] = i
	local who, line = list[i][1], list[i][2]
	c.Line = (if who == "D" then "📻 " else "👮 ") .. line
	if who == "O" and c.Model.Parent then
		SpeechBubble.Show(c.Bubble, line, c.Root, Vector3.new(0, 6, 0), 0)
		c.BubbleUntil = os.clock() + 2.6
	end
	c.NextTalk = os.clock() + rng:NextNumber(TALK[1], TALK[2])
end

-- where the car was LATE seconds ago
local function pointAt(c: Car, now: number): Vector3
	local t = now - LATE
	while #c.Points > 2 and c.Points[2].T <= t do
		table.remove(c.Points, 1)
	end
	local a, b = c.Points[1], c.Points[2]
	return if b then a.P:Lerp(b.P, math.clamp((t - a.T) / math.max(1e-3, b.T - a.T), 0, 1)) else a.P
end

local function moveCar(c: Car, now: number, dt: number, eye: Vector3, dist: number, parts: { BasePart }, cfs: { CFrame })
	local pos = pointAt(c, now)
	local step = pos - c.Pos
	c.Pos = pos
	if step.Magnitude > 0.02 and step.Magnitude < 40 then
		c.Driven += step.Magnitude
		if (step * Vector3.new(1, 0, 1)).Magnitude > 0.01 then
			c.Rot = c.Rot:Lerp(CFrame.lookAt(Vector3.zero, step), math.min(1, dt * 9))
		end
	end
	if (pos - eye).Magnitude > dist then
		if c.Model.Parent then
			c.Model.Parent = nil
			SpeechBubble.Hide(c.Bubble)
		end
		return
	end

	-- the square wheel makes it hop, a dropped donut makes it spin
	local moving = step.Magnitude > 0.02
	local hop = if moving then math.abs(math.sin(c.Driven / 2.6)) * 0.35 else 0
	local spin = 0
	if c.SpinAt then
		local k = (now - c.SpinAt) / Plan.Oops.Seconds
		if k < 1 then
			spin = k * k * (3 - 2 * k) * 2 * math.pi
		else
			c.SpinAt = nil
		end
	end
	local base = c.Rot * CFrame.Angles(0, spin, if moving then math.sin(c.Driven / 5.2) * 0.04 else 0) + pos + Vector3.new(0, hop, 0)
	local lit = math.floor(now / 0.25) % 2 + 1
	local chasing = c.Phase == "Chase"
	for i, def in c.Defs do
		local cf = def.CF
		if def.Spin then
			cf *= CFrame.Angles(-c.Driven / def.Spin, 0, 0)
		elseif def.Duck then
			cf = CFrame.new(math.sin(now * 5 - def.Duck * 0.9) * 0.45 * def.Duck, math.abs(math.sin(now * 8 + def.Duck)) * 0.5, 0) * cf
		elseif def.Light then
			c.Parts[i].Transparency = if chasing and def.Light ~= lit then 0.7 else 0
		end
		table.insert(parts, c.Parts[i])
		table.insert(cfs, base * cf)
	end
	table.insert(parts, c.Root)
	table.insert(cfs, CFrame.new(pos + Vector3.new(0, 4, 0)))
	if not c.Model.Parent then
		c.Model.Parent = folder
	end

	if chasing and now - c.Tone > SIREN then
		c.Tone = now
		Sounds.PlayAt(if math.floor(now / SIREN) % 2 == 0 then "PoliceWee" else "PoliceWoo", c.Root)
	end
end

local function talk(c: Car, now: number)
	local phase = c.Folder:GetAttribute("Phase") :: string
	if phase ~= c.Phase then
		c.Phase = phase
		say(c, if phase == "Chase" then "Start" else phase)
		return
	end
	if c.BubbleUntil > 0 and now > c.BubbleUntil then
		c.BubbleUntil = 0
		SpeechBubble.Hide(c.Bubble)
	end
	if phase ~= "Chase" then
		return
	end
	local oops = tonumber(c.Folder:GetAttribute("OopsAt")) or 0
	if oops ~= c.Oops then
		c.Oops = oops
		c.SpinAt = now
		if c.Model.Parent then
			Sounds.PlayAt("PoliceOops", c.Root)
		end
		say(c, "Oops")
	elseif now > c.NextTalk then
		local char = if c.Mine then player.Character else nil
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local gap = if root and root:IsA("BasePart") then (root.Position - c.Pos).Magnitude else 60
		say(c, if gap < 30 and rng:NextNumber() < 0.6 then "Close" elseif gap > 110 and rng:NextNumber() < 0.6 then "Far" else "Chase")
	end
end

local function drop(state: Configuration)
	local c = cars[state]
	if not c then
		return
	end
	cars[state] = nil
	if c.Model.Parent then
		smoke(c.Pos)
		Sounds.PlayAt("CarSpawn", c.Pos)
	end
	c.Bubble.Gui:Destroy()
	c.Model:Destroy()
	if c.Mine then
		card.Hide()
	end
end

----------------------------------------------------------------------
-- HUD of the driver
----------------------------------------------------------------------
local function showCard(c: Car)
	local now = Theme.Now()
	local level = tonumber(c.Folder:GetAttribute("Level")) or 1
	local startAt, endsAt = tonumber(c.Folder:GetAttribute("StartAt")) or now, tonumber(c.Folder:GetAttribute("EndsAt")) or now
	if c.Phase ~= "Chase" then
		card.Hide()
		return
	end
	local left = math.max(0, endsAt - now)
	card.Show({
		Title = ("🚨 %s  %d s"):format(Plan.Stars(level), math.ceil(left)),
		Text = if now - startAt < 3.5 then "Don't stop until the time is up!" else c.Line,
		Color = if math.floor(now / 0.5) % 2 == 0 then RED else BLUE,
		Left = left / math.max(1, endsAt - startAt),
	})
end

local function showChip()
	local heat = tonumber(player:GetAttribute("PoliceHeat")) or 0
	if heat < Plan.ShowFrom then
		chip.Set(nil)
		return
	end
	chip.Set(("👮 WANTED %d%%  %s"):format(heat, Plan.Deeds[player:GetAttribute("PoliceDeed") or ""] or "Drive nicely!"))
end

local function pick(list: { string }): string
	return list[rng:NextInteger(1, #list)]
end

local function showResult(r: any)
	if r.Kind ~= "Caught" and r.Kind ~= "Escaped" then
		return -- he just goes home
	end
	local caught = r.Kind == "Caught"
	local color = if caught then RED else GREEN
	result.Title.Text = if caught then ("🧾 TICKET No. %04d"):format(rng:NextInteger(1, 9999)) else "😎 YOU GOT AWAY!"
	result.Title.TextColor3 = if caught then RED else Color3.fromRGB(40, 150, 70)
	result.Reason.Text = if caught then pick(Plan.Reasons) else pick(Plan.Excuses)
	result.Cash.Text = if caught
		then (if r.Cash > 0 then "Fine: $" .. Config.FormatNumber(r.Cash) else "Fine: $0 (he lost his pen)")
		else ("+$%s   +%d Fame"):format(Config.FormatNumber(r.Cash), r.Fame or 0)
	result.Cash.TextColor3 = result.Title.TextColor3
	result.Foot.Text = if caught
		then "Signed: Deputy Doze (asleep)"
		elseif r.Level < #Plan.Levels then ("Next time: %d stars!"):format(r.Level + 1)
		else "Top of the wanted list!"
	result.UIStroke.Color = color
	result.Rotation = if caught then -2 else 0
	result.Visible = true
	Theme.PlaySound(if caught then "Robbed" else "WinRare", 0.7)
	resultId += 1
	local id = resultId
	task.delay(RESULT_SECONDS, function()
		if id == resultId then
			result.Visible = false
		end
	end)
end

local function buildResult()
	local b: any = Theme.new("TextButton", {
		Name = "PoliceTicket", Text = "", AutoButtonColor = false, Visible = false,
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.42), Size = UDim2.fromOffset(330, 156),
		BackgroundColor3 = PAPER, ZIndex = 20, Parent = ctx.Gui,
	})
	Theme.AutoScale(b, 330, 156)
	Theme.Corner(b, 12)
	Theme.Stroke(b, RED, 4, 0)
	local function line(name: string, y: number, h: number, size: number, font: Enum.Font?)
		Theme.Label({
			Name = name, Text = "", Font = font or Theme.FontBody, TextSize = size, TextColor3 = INK, TextStrokeTransparency = 1, TextWrapped = false,
			Position = UDim2.fromOffset(10, y), Size = UDim2.new(1, -20, 0, h), ZIndex = 21, Parent = b,
		})
	end
	line("Title", 10, 34, 27, Theme.FontTitle)
	line("Reason", 48, 24, 16)
	line("Cash", 76, 36, 25, Theme.Font)
	line("Foot", 118, 24, 14)
	b.Activated:Connect(function()
		b.Visible = false
	end)
	result = b
end

----------------------------------------------------------------------
-- Loop
----------------------------------------------------------------------
local function onFrame(dt: number)
	if not next(cars) then
		return
	end
	local now = os.clock()
	local cam = Workspace.CurrentCamera
	local eye = if cam then cam.CFrame.Position else Vector3.zero
	local dist = if player:GetAttribute("FxQuality") == "Low" then DIST_LOW else DIST
	local parts: { BasePart }, cfs: { CFrame } = {}, {}
	for _, c in cars do
		moveCar(c, now, dt, eye, dist, parts, cfs)
		talk(c, now)
		if c.Mine then
			showCard(c)
		end
	end
	if #parts > 0 then
		Workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

function Police.Init(c: any)
	ctx = c
	if not Plan.Enabled then
		return
	end
	folder = Instance.new("Folder")
	folder.Name = "Police"
	folder.Parent = Workspace
	chip = MiniGameHud.Chip(ctx, "PoliceChip", BLUE, 8, function() end)
	card = MiniGameHud.Card(ctx, "PoliceCard")
	buildResult()
	player:GetAttributeChangedSignal("PoliceHeat"):Connect(showChip)
	player:GetAttributeChangedSignal("PoliceDeed"):Connect(showChip)
	showChip()
	task.spawn(function()
		Remotes.Event("PoliceResult").OnClientEvent:Connect(showResult)
		local state = ReplicatedStorage:WaitForChild("PoliceState")
		local function onChase(child: Instance)
			local f = child :: Configuration
			if cars[f] or typeof(f:GetAttribute("At")) ~= "Vector3" then
				return
			end
			local car = build(f)
			cars[f] = car
			f:GetAttributeChangedSignal("At"):Connect(function()
				local at = f:GetAttribute("At")
				if typeof(at) == "Vector3" then
					local now, last = os.clock(), car.Points[#car.Points]
					if now - last.T > 0.3 then -- he was standing: don't glide through the whole break
						table.insert(car.Points, { T = now - 0.1, P = last.P })
					end
					table.insert(car.Points, { T = now, P = at })
				end
			end)
			if car.Mine then
				result.Visible = false
			end
		end
		state.ChildAdded:Connect(onChase)
		state.ChildRemoved:Connect(function(child)
			drop(child :: Configuration)
		end)
		for _, child in state:GetChildren() do
			onChase(child)
		end
		RunService.RenderStepped:Connect(onFrame)
	end)
end

return Police
