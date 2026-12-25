-- ConcertShow: everything in the world during an influencer concert, drawn by each client for itself (state from
-- ConcertService, places and texts from Shared/ConcertPlan): the band and its instruments, lyrics in speech bubbles, a
-- crowd of little fans, flying roses and tomatoes, light beams and the equaliser on the stage.
-- Nothing exists while there is no concert or the camera is further than SEEN.
-- Settings "Effects": Low = fewer fans and no beams, Off = only the band and what people throw.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Emotes = require(Shared:WaitForChild("Emotes"))
local Plan = require(Shared:WaitForChild("ConcertPlan"))
local Retinue = require(Shared:WaitForChild("Retinue"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local Models = Shared:WaitForChild("Models")
local ModelLibrary = require(Models:WaitForChild("ModelLibrary"))
local ModelSpec = require(Models:WaitForChild("ModelSpec"))
local SpeechBubble = require(script.Parent.SpeechBubble)

local ConcertShow = {}

local C = Config.Concert
local TAU = math.pi * 2
local SEEN = 320 -- studs from the camera to the stage
local FLY = 0.7 -- s a rose or tomato is in the air
local SPLAT = 4 -- s a tomato stays on somebody
local FANS = { Full = 16, Low = 7, Off = 0 }
local rgb = Color3.fromRGB
local FAN_COLORS = { "#FF5AA8", "#37D6FF", "#A964FF", "#FFD23F", "#4FE3A1", "#FF9A3C" }

type Member = { Model: Model, Root: BasePart, Height: number, Front: number, HitAt: number, HitKind: string }
type Fan = { Model: Model, Root: BasePart, At: Vector3, Phase: number, From: number }
type Shot = { Part: BasePart, From: Vector3, Target: number, Kind: string, At: number }

local folder: Folder
local built: string? = nil -- which show is standing now
local members: { Member } = {}
local fans: { Fan } = {}
local shots: { Shot } = {}
local splats: { { Part: BasePart, Until: number } } = {}
local beams: { BasePart } = {}
local lyric: SpeechBubble.Bubble
local answer: SpeechBubble.Bubble
local lyricNumber = -1
local answerUntil = 0

local mutationColor: { [string]: Color3 } = {}
for _, m in Config.Mutations do
	mutationColor[m.Name] = m.Color
end

local function quality(): string
	local q = Players.LocalPlayer:GetAttribute("FxQuality")
	return if q == "Low" or q == "Off" then q else "Full"
end

local function ghost(size: Vector3, color: Color3, shape: Enum.PartType?, material: Enum.Material?): Part
	local p = Instance.new("Part")
	if shape then
		p.Shape = shape
	end
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.Parent = folder
	return p
end

----------------------------------------------------------------------
-- Band
----------------------------------------------------------------------
-- guitar held in front of the belly, neck to the player's left hand
local function guitar(parts: { any }, y: number, z: number)
	local function add(shape: string, size: { number }, at: { number }, color: string, r: { number }?)
		table.insert(parts, { n = "Guitar", s = shape, size = size, p = at, c = color, r = r })
	end
	add("Cylinder", { 0.35, 1.5, 1.5 }, { 0.35, y, z }, "#F2495C", { 0, 90, 0 })
	add("Cylinder", { 0.35, 1.15, 1.15 }, { -0.35, y + 0.3, z }, "#F2495C", { 0, 90, 0 })
	add("Cylinder", { 0.4, 0.5, 0.5 }, { 0.1, y + 0.12, z - 0.02 }, "#23263A", { 0, 90, 0 })
	add("Block", { 2.6, 0.26, 0.24 }, { -1.7, y + 0.92, z }, "#8A5A34", { 0, 0, -25 })
	add("Block", { 0.6, 0.42, 0.26 }, { -3, y + 1.52, z }, "#23263A", { 0, 0, -25 })
end

-- how far the belly sticks out: instruments and splats go in front of it
local function bellyOf(parts: { any }, height: number): number
	local front = 0
	for _, p in parts do
		if p.p[2] > height * 0.25 and p.p[2] < height * 0.7 then
			front = math.max(front, p.size[3] / 2 - p.p[3])
		end
	end
	return math.min(front, 2.5)
end

local function buildBand(text: any)
	for i, entry in Retinue.Decode(text, #Plan.Roles) do
		local spec, height = Retinue.FigureSpec(ModelLibrary.InfluencerSpec(entry.Id, entry.Wear), C.Scale)
		local front = bellyOf(spec.parts, height)
		if Plan.Roles[i].Id == "Guitar" then
			guitar(spec.parts, height * 0.38, -front - 0.2)
		end
		local model = ModelSpec.Build(spec, { name = "BandMember", origin = Plan.Spot(i) })
		ModelSpec.Rig(model, mutationColor[entry.Mutation])
		model.Parent = folder
		members[i] = { Model = model, Root = model.PrimaryPart :: BasePart, Height = height, Front = front, HitAt = -math.huge, HitKind = "" }
	end
end

-- b = beats, power = 0.6 (nobody cares) .. 1.4 (the crowd is wild)
local function dance(role: string, b: number, power: number): CFrame
	local beat = math.abs(math.sin(math.pi * b))
	local sway = math.sin(math.pi * b)
	if role == "Vocals" then
		-- a full spin at the end of every 16 beats
		local bar = b % 16
		local spin = if bar > 15 then (bar - 15) * TAU else 0
		return CFrame.new(sway * 0.5 * power, beat * 0.5 * power, 0) * CFrame.Angles(0, math.sin(b * TAU / 8) * 0.4 + spin, sway * 0.1 * power)
	elseif role == "Guitar" then
		return CFrame.new(math.sin(b * TAU / 8) * 1.6, beat * 0.3 * power, 0) * CFrame.Angles(0.16 * power * math.sin(b * TAU / 4), 0.15, sway * 0.12 * power)
	elseif role == "Drums" then
		return CFrame.new(0, math.abs(math.sin(TAU * b)) * 0.25 * power, 0) * CFrame.Angles(-0.08 - 0.1 * beat * power, 0, math.sin(TAU * b) * 0.12 * power)
	end
	return CFrame.new(sway * 0.8 * power, beat * 0.2, 0) * CFrame.Angles(-0.08, -0.15, sway * 0.16 * power)
end

local function moveBand(now: number, s: any)
	local since = now - s.StartAt
	local power = 0.6 + 0.8 * s.Hype
	for i, m in members do
		local spot = Plan.Spot(i)
		local pose: CFrame
		if s.Phase == "Intro" then
			-- one after another they drop out of the sky and squash a little
			local t = since - (i - 1) * 0.7
			pose = if t < 0.5 then CFrame.new(0, 60 * (1 - math.max(t, 0) / 0.5) ^ 2, 0) else CFrame.new(0, math.max(0, math.sin((t - 0.5) * 9) * math.exp(-(t - 0.5) * 4)) * 1.5, 0)
		elseif s.Phase == "Show" then
			pose = dance(Plan.Roles[i].Id, now / Emotes.BEAT, power)
		else
			-- they bow, slightly out of time
			local t = math.clamp((since - i * 0.15) / 0.5, 0, 1)
			local up = math.clamp((since - 3 - i * 0.15) / 0.5, 0, 1)
			pose = CFrame.Angles(-0.8 * (t - up), 0, 0)
		end
		local hit = now - m.HitAt
		if hit < 0.6 then
			local a = 1 - hit / 0.6
			if m.HitKind == "Tomato" then
				pose *= CFrame.Angles(0.55 * a, 0, math.sin(hit * 40) * 0.12 * a)
			else
				pose *= CFrame.new(0, math.sin(hit / 0.6 * math.pi) * 1.4, 0)
			end
		end
		m.Root.CFrame = spot * pose
	end
end

----------------------------------------------------------------------
-- Little fans
----------------------------------------------------------------------
local function buildFan(i: number)
	local color = FAN_COLORS[i % #FAN_COLORS + 1]
	local glow = FAN_COLORS[(i * 5 + 2) % #FAN_COLORS + 1]
	local spec = { id = "fan", parts = {
		{ s = "Cylinder", size = { 1.5, 1.6, 1.6 }, p = { 0, 0.75, 0 }, r = { 0, 0, 90 }, c = color },
		{ s = "Ball", size = { 1.6, 1.6, 1.6 }, p = { 0, 1.6, 0 }, c = color },
		{ s = "Ball", size = { 0.32, 0.32, 0.32 }, p = { -0.32, 1.8, -0.7 }, c = "#15172A" },
		{ s = "Ball", size = { 0.32, 0.32, 0.32 }, p = { 0.32, 1.8, -0.7 }, c = "#15172A" },
		{ s = "Block", size = { 0.18, 1.5, 0.18 }, p = { 1, 2.3, 0 }, r = { 0, 0, -15 }, c = glow, m = "Neon" },
	} }
	local model = ModelSpec.Build(spec, { name = "LittleFan" })
	ModelSpec.Rig(model)
	-- three rows close to the stage, players stand behind them
	local row, col = (i - 1) % 3, (i - 1) // 3
	local x = -9 + col * 3.6 + (if row == 1 then 1.8 else 0)
	local at = Plan.Stage:PointToWorldSpace(Vector3.new(x, 0.25, -11.6 - row * 2.1))
	table.insert(fans, { Model = model, Root = model.PrimaryPart :: BasePart, At = at, Phase = (i * 0.37) % 1, From = os.clock() })
	model.Parent = folder
end

local function moveFans(now: number, s: any)
	local want = math.floor(FANS[quality()] * (if s.Phase == "Intro" then 0.25 else 0.25 + 0.75 * s.Hype) + 0.5)
	if #fans < want then
		buildFan(#fans + 1) -- at most one per frame
	end
	local height = 0.3 + 1.6 * s.Hype
	for _, f in fans do
		local pop = math.min(1, (os.clock() - f.From) / 0.3)
		local b = now / Emotes.BEAT + f.Phase * 0.3
		local jump = math.abs(math.sin(math.pi * b)) * height
		f.Root.CFrame = CFrame.lookAlong(f.At + Vector3.new(0, jump - 2.5 * (1 - pop), 0), Plan.Stage.ZVector) * CFrame.Angles(0, 0, math.sin(math.pi * b + f.Phase) * 0.15)
	end
end

----------------------------------------------------------------------
-- Lights and equaliser
----------------------------------------------------------------------
local bars: { { Part: BasePart, Home: CFrame, Size: Vector3 } } = {}

local function buildLights()
	if quality() == "Full" then
		for i, color in { rgb(255, 90, 168), rgb(55, 214, 255), rgb(255, 210, 63), rgb(169, 100, 255) } do
			local p = ghost(Vector3.new(26, 2.2, 2.2), color, Enum.PartType.Cylinder, Enum.Material.Neon)
			p.Transparency = 0.86
			beams[i] = p
		end
	end
	local map = workspace:FindFirstChild("Map")
	local stage = map and map:FindFirstChild("ConcertStage", true)
	for i = 1, 9 do
		local p = stage and stage:FindFirstChild("EqBar_" .. i)
		if p and p:IsA("BasePart") then
			table.insert(bars, { Part = p, Home = p.CFrame, Size = p.Size })
		end
	end
end

local function moveLights(now: number, s: any)
	for i, p in beams do
		local from = Plan.Stage * Vector3.new(-12.5 + i * 5, 15.3, -7.4)
		local swing = math.sin(now * 1.3 + i * 1.7)
		local to = Plan.Stage * Vector3.new(swing * 12, 0, -14 - 7 * math.cos(now * 0.9 + i))
		p.CFrame = CFrame.lookAt(from, to) * CFrame.new(0, 0, -13) * CFrame.Angles(0, math.pi / 2, 0)
	end
	-- loudness of the real music when this player hears it, otherwise a made-up beat
	local music = SoundService:FindFirstChild("Music_Concert")
	local loud = if music and music:IsA("Sound") and music.IsPlaying then math.clamp(music.PlaybackLoudness / 350, 0, 1) else 0
	if loud < 0.05 then
		loud = 0.35 + 0.5 * (1 - now / Emotes.BEAT % 1)
	end
	for i, b in bars do
		if s.Phase == "Show" then
			local h = 0.8 + 11 * loud * (0.55 + 0.45 * math.sin(now * (5 + i % 4) + i * 2.1))
			b.Part.Size = Vector3.new(b.Size.X, h, b.Size.Z)
			b.Part.CFrame = b.Home * CFrame.new(0, (h - b.Size.Y) / 2, 0)
		else
			b.Part.Size, b.Part.CFrame = b.Size, b.Home
		end
	end
end

----------------------------------------------------------------------
-- Roses and tomatoes
----------------------------------------------------------------------
function ConcertShow.Throw(userId: number, kind: string, target: number, now: number)
	local m = members[target]
	local thrower = Players:GetPlayerByUserId(userId)
	local root = thrower and thrower.Character and thrower.Character:FindFirstChild("HumanoidRootPart")
	if not built or not m or not root or not root:IsA("BasePart") then
		return
	end
	local part: BasePart
	if kind == "Tomato" then
		part = ghost(Vector3.new(1.1, 1.1, 1.1), rgb(230, 50, 40), Enum.PartType.Ball)
	else
		part = ghost(Vector3.new(0.22, 2, 0.22), rgb(70, 170, 80))
		local bloom = ghost(Vector3.new(0.9, 0.9, 0.9), rgb(255, 40, 90), Enum.PartType.Ball)
		bloom.Parent = part
		bloom.CFrame = part.CFrame * CFrame.new(0, 1.1, 0)
		local w = Instance.new("WeldConstraint")
		w.Part0, w.Part1 = part, bloom
		w.Parent = bloom
		bloom.Anchored = false
		bloom.Massless = true
	end
	Sounds.PlayAt("Whoosh", root, { Volume = 0.3, Pitch = 1.4 })
	table.insert(shots, { Part = part, From = root.Position + Vector3.new(0, 2, 0), Target = target, Kind = kind, At = now })
end

local function face(m: Member): CFrame
	return m.Root.CFrame * CFrame.new(0, m.Height * 0.62, -m.Front - 0.1)
end

local function land(shot: Shot, m: Member, now: number)
	m.HitAt, m.HitKind = now, shot.Kind
	local lines = Plan.RoseLines
	if shot.Kind == "Tomato" then
		lines = Plan.TomatoLines
		Sounds.PlayAt("PumpkinSplat", m.Root, { Volume = 0.6, Pitch = 1.2 })
		local size = 1.3 + math.random() * 0.7
		local p = ghost(Vector3.new(0.25, size, size), rgb(230, 50, 40), Enum.PartType.Cylinder)
		p.CFrame = face(m) * CFrame.new((math.random() - 0.5) * 1.2, (math.random() - 0.5) * m.Height * 0.4, 0) * CFrame.Angles(0, math.pi / 2, 0)
		local w = Instance.new("WeldConstraint")
		w.Part0, w.Part1 = m.Root, p
		w.Parent = p
		p.Massless = true
		p.Anchored = false
		table.insert(splats, { Part = p, Until = now + SPLAT })
	else
		Sounds.PlayAt("StarGrab", m.Root, { Volume = 0.5 })
	end
	if now > answerUntil and math.random() < 0.5 and (shot.Target ~= 1 or lyric.Gui.Adornee == nil) then
		answerUntil = now + 2.2
		SpeechBubble.Show(answer, lines[math.random(1, #lines)], m.Root, Vector3.new(0, m.Height + 0.6, 0), 0)
	end
end

local function moveShots(now: number)
	for i = #shots, 1, -1 do
		local shot = shots[i]
		local m = members[shot.Target]
		local t = (now - shot.At) / FLY
		if not m or t >= 1 then
			table.remove(shots, i)
			shot.Part:Destroy()
			if m then
				land(shot, m, now)
			end
		else
			local at = shot.From:Lerp(face(m).Position, t) + Vector3.new(0, 4 * t * (1 - t) * 7, 0)
			shot.Part.CFrame = CFrame.new(at) * CFrame.Angles(t * 11, 0, t * 5)
		end
	end
	for i = #splats, 1, -1 do
		if now > splats[i].Until then
			table.remove(splats, i).Part:Destroy()
		end
	end
	if answer.Gui.Enabled and now > answerUntil then
		SpeechBubble.Hide(answer)
	end
end

----------------------------------------------------------------------
-- Lyrics: the same line for everybody, the last bit of each slot is a breath
----------------------------------------------------------------------
local function sing(now: number, s: any)
	local singer = members[1]
	local text, number = Plan.Lyric(s.Seed, now - s.StartAt)
	local breath = (now - s.StartAt) % Plan.LyricSeconds > Plan.LyricSeconds - 0.5
	if s.Phase ~= "Show" or not singer or breath then
		if lyric.Gui.Enabled then
			SpeechBubble.Hide(lyric)
		end
		return
	end
	if number ~= lyricNumber then
		lyricNumber = number
		SpeechBubble.Show(lyric, text, singer.Root, Vector3.new(0, singer.Height + 0.6, 0), 0)
	end
end

----------------------------------------------------------------------
local function clear()
	built = nil
	SpeechBubble.Hide(lyric)
	SpeechBubble.Hide(answer)
	lyricNumber, answerUntil = -1, 0
	for _, b in bars do
		b.Part.Size, b.Part.CFrame = b.Size, b.Home
	end
	for _, m in members do
		m.Model:Destroy()
	end
	for _, f in fans do
		f.Model:Destroy()
	end
	for _, shot in shots do
		shot.Part:Destroy()
	end
	for _, s in splats do
		s.Part:Destroy()
	end
	for _, p in beams do
		p:Destroy()
	end
	for _, list in { members, fans, shots, splats, beams, bars } :: { any } do
		table.clear(list)
	end
end

-- every frame. s = { Phase, StartAt, Band, Seed, Hype }
function ConcertShow.Update(now: number, s: any)
	local camera = workspace.CurrentCamera
	local near = camera ~= nil and (camera.CFrame.Position - Plan.Stage.Position).Magnitude < SEEN
	local key = if s.Phase ~= "Idle" and near then `{s.Band}|{s.Seed}` else nil
	if key ~= built then
		clear()
		if key then
			built = key
			buildBand(s.Band)
			buildLights()
		end
	end
	if built then
		moveBand(now, s)
		moveFans(now, s)
		moveLights(now, s)
		moveShots(now)
		sing(now, s)
	end
end

function ConcertShow.Init()
	folder = Instance.new("Folder")
	folder.Name = "ConcertFx"
	folder.Parent = workspace
	lyric, answer = SpeechBubble.new(folder), SpeechBubble.new(folder)
end

return ConcertShow
