-- PrankService: whoopee cushions, KICK ME signs, pies, fake crates and toilet-papered bases (Shared/Pranks).
--   * Remote "PrankAction": ("Use", id), ("Busy", on) = my client shows a scene or the first steps, leave me alone,
--     ("Opt", on) = don't prank me at all (then I can't prank either); saved in data.Settings.NoPranks.
--   * Remote "PrankFx"(kind, at, victimUserId, fromUserId) to everybody: words, flying pie, cream on the victim's screen.
--   * The victim only gets a small hop straight up, done by their own client. Nothing is ever taken from them.
--   * Nobody is pranked in a mini-game, scene, seat or the tutorial, and everybody gets a rest after a prank.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local CrateModels = require(ReplicatedStorage.Shared.CrateModels)
local Plan = require(ReplicatedStorage.Shared.Pranks)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local SpecialArea = require(ReplicatedStorage.Shared.SpecialArea)

local PrankService = {}

local TICK = 0.15
local WHITE = Color3.new(1, 1, 1)
local BAD = Color3.fromRGB(255, 170, 60)
local FUN = Color3.fromRGB(255, 120, 200)
local FAKES = { "gold", "neon", "diamond", "galaxy" } -- worth running for
local LINES, PIECES = 6, 7 -- strips of paper over a base, and parts in each

type Prop = { Owner: Player, Id: string, Model: Model, At: Vector3, EndsAt: number }
type Sign = { From: Player, Char: Model, Part: Part, EndsAt: number, Kicks: number, KickAt: number }

local rng = Random.new()
local folder: Folder
local props: { Prop } = {}
local signs: { [Player]: Sign } = {}
local pies: { [Player]: { Char: Model, Model: Model, EndsAt: number } } = {}
local papers: { [Player]: { Model: Model, EndsAt: number } } = {}
local usedAt: { [Player]: number } = {}
local victimAt: { [Player]: number } = {}
local pairAt: { [Player]: { [Player]: number } } = {} -- [victim][prankster]
local baseAt: { [Player]: number } = {}
local inScene: { [Player]: boolean } = {}

local function notify(player: Player, text: string, color: Color3?)
	Remotes.Event("Notify"):FireClient(player, text, color or FUN, 4)
end

local function fx(kind: string, at: Vector3, victim: Player?, from: Player?)
	Remotes.Event("PrankFx"):FireAllClients(kind, at, if victim then victim.UserId else 0, if from then from.UserId else 0)
end

----------------------------------------------------------------------
-- Who can be pranked
----------------------------------------------------------------------
local function body(player: Player): (Model?, BasePart?, Humanoid?)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not char or not root or not root:IsA("BasePart") or not hum or hum.Health <= 0 then
		return nil, nil, nil
	end
	return char, root, hum
end

local function optedOut(player: Player): boolean
	local data = Registry.DataService.Get(player)
	return data == nil or type(data.Settings) == "table" and data.Settings.NoPranks == true
end

-- in a mini-game, a scene or the tutorial
local function busy(player: Player): boolean
	local char = player.Character
	if not char or SpecialArea(char) or inScene[player] then
		return true
	end
	for _, name in Plan.Busy do
		if player:GetAttribute(name) then
			return true
		end
	end
	local rewards = Registry.RewardService
	return rewards ~= nil and rewards.GetTutorialStep(player) ~= nil
end

-- on their own feet and in control of them
local function free(player: Player): boolean
	local char, root, hum = body(player)
	return char ~= nil
		and root ~= nil
		and hum ~= nil
		and not root.Anchored
		and hum.SeatPart == nil
		and not char:GetAttribute("Knocked")
		and not char:GetAttribute("Pinned")
end

local function rested(victim: Player, from: Player): boolean
	local now = os.clock()
	local pair = pairAt[victim] and pairAt[victim][from]
	return now - (victimAt[victim] or -math.huge) >= Plan.VictimRest and now - (pair or -math.huge) >= Plan.PairRest
end

local function canPrank(victim: Player, from: Player): boolean
	return victim ~= from and not optedOut(victim) and not busy(victim) and free(victim) and rested(victim, from)
end

-- session records of the victims (ShameService)
local function shame(victim: Player, kind: string)
	local wall = Registry.ShameService
	if wall then
		wall.Note(victim, kind)
	end
end

local function count(from: Player)
	local data = Registry.DataService.Get(from)
	if data and type(data.Stats) == "table" then
		data.Stats.Pranks = (tonumber(data.Stats.Pranks) or 0) + 1
	end
end

local function fooled(victim: Player)
	if Registry.StatsService then
		Registry.StatsService.Add(victim, "Pranked")
	end
end

-- the prank worked: the victim gets a rest, the prankster gets the credit
local function landed(victim: Player, from: Player)
	local now = os.clock()
	victimAt[victim] = now
	pairAt[victim] = pairAt[victim] or {}
	pairAt[victim][from] = now
	count(from)
	fooled(victim)
end

----------------------------------------------------------------------
-- Building
----------------------------------------------------------------------
local function part(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = shape or Enum.PartType.Block
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Parent = parent
	return p
end

local function text(parent: Instance, value: string, color: Color3, y: number, height: number): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Position = UDim2.fromScale(0, y)
	l.Size = UDim2.fromScale(1, height)
	l.Font = Enum.Font.FredokaOne
	l.TextScaled = true
	l.Text = value
	l.TextColor3 = color
	l.TextStrokeTransparency = 0
	l.Parent = parent
	return l
end

local function billboard(adornee: BasePart, width: number, height: number, up: number): BillboardGui
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromScale(width, height)
	bb.StudsOffsetWorldSpace = Vector3.new(0, up, 0)
	bb.MaxDistance = 120
	bb.LightInfluence = 0
	bb.Parent = adornee
	return bb
end

-- hang a finished model on a body
local function wear(model: Model, on: BasePart)
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			p.Massless = true
			local w = Instance.new("WeldConstraint")
			w.Part0, w.Part1 = on, p
			w.Parent = p
			p.Anchored = false
		end
	end
end

local function newModel(name: string, parent: Instance): Model
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end

local function buildCushion(at: Vector3): Model
	local m = newModel("WhoopeeCushion", folder)
	local pink = Color3.fromRGB(240, 90, 130)
	local lying = CFrame.new(at) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
	part(m, "Bag", Vector3.new(0.5, 2.6, 2.6), lying * CFrame.new(0, 0.25, 0) * CFrame.Angles(0, 0, math.pi / 2), pink, Enum.PartType.Cylinder)
	part(m, "Rim", Vector3.new(0.12, 2.9, 2.9), lying * CFrame.new(0, 0.2, 0) * CFrame.Angles(0, 0, math.pi / 2), pink:Lerp(Color3.new(), 0.25), Enum.PartType.Cylinder)
	part(m, "Mouth", Vector3.new(0.7, 0.2, 1.1), lying * CFrame.new(0, 0.2, 1.7), pink:Lerp(Color3.new(), 0.25))
	return m
end

local function buildCrate(at: Vector3): Model
	local crate = Config.Crates[FAKES[rng:NextInteger(1, #FAKES)]]
	local m = newModel("FakeCrate", folder)
	local ring = part(m, "GroundRing", Vector3.new(0.2, 7, 7), CFrame.new(at + Vector3.new(0, 0.15, 0)) * CFrame.Angles(0, 0, math.pi / 2), crate.Color, Enum.PartType.Cylinder)
	ring.Material = Enum.Material.Neon
	ring.Transparency = 0.45
	local visual = CrateModels.Build(crate.Id, 4)
	visual:PivotTo(CFrame.new(at + Vector3.new(0, 0.6, 0)) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0))
	visual.Parent = m
	local bb = billboard(ring, 10, 3, 7)
	text(bb, crate.Name, crate.Color, 0, 0.6)
	text(bb, "📦 100% REAL CRATE. TRUST ME.", WHITE, 0.62, 0.34) -- the fair hint
	m:AddTag(Plan.CrateTag)
	return m
end

-- the clown on a spring that was in the crate
local function buildClown(at: Vector3): Model
	local m = newModel("Clown", folder)
	for i = 0, 4 do
		part(m, "Spring", Vector3.new(0.35, 1.5, 1.5), CFrame.new(at + Vector3.new(0, 0.4 + i * 0.75, 0)) * CFrame.Angles(0, 0, math.pi / 2 + (if i % 2 == 0 then 0.18 else -0.18)), if i % 2 == 0 then Color3.fromRGB(255, 70, 90) else WHITE, Enum.PartType.Cylinder)
	end
	local head = part(m, "Head", Vector3.one * 3, CFrame.new(at + Vector3.new(0, 5.4, 0)), Color3.fromRGB(255, 225, 200), Enum.PartType.Ball)
	for _, turn in { 0, math.pi } do -- a face on both sides, so everybody gets to see one
		local face = head.CFrame * CFrame.Angles(0, turn, 0)
		part(m, "Nose", Vector3.one * 0.9, face * CFrame.new(0, 0, -1.5), Color3.fromRGB(255, 40, 50), Enum.PartType.Ball)
		for _, side in { -1, 1 } do
			part(m, "Eye", Vector3.one * 0.5, face * CFrame.new(side * 0.6, 0.55, -1.2), Color3.fromRGB(20, 20, 30), Enum.PartType.Ball)
		end
		part(m, "Smile", Vector3.new(1.3, 0.25, 0.4), face * CFrame.new(0, -0.75, -1.15), Color3.fromRGB(200, 30, 60))
	end
	for _, side in { -1, 1 } do
		part(m, "Hair", Vector3.one * 1.6, head.CFrame * CFrame.new(side * 1.5, 0.7, 0), Color3.fromRGB(60, 210, 90), Enum.PartType.Ball)
	end
	text(billboard(head, 11, 3, 3.6), "GOTCHA!", Color3.fromRGB(255, 225, 80), 0, 1)
	return m
end

local function buildSign(char: Model): Part?
	local torso = char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")
	if not torso or not torso:IsA("BasePart") then
		return nil
	end
	local m = newModel("KickMeSign", char)
	local cf = torso.CFrame * CFrame.new(0, 0, torso.Size.Z / 2 + 0.12) * CFrame.Angles(0, math.pi, math.rad(7))
	local paper = part(m, "Paper", Vector3.new(1.7, 1.2, 0.08), cf, Color3.fromRGB(255, 250, 225))
	part(m, "Tape", Vector3.new(0.5, 0.25, 0.1), cf * CFrame.new(0, 0.6, 0), Color3.fromRGB(225, 205, 120))
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 80
	gui.Parent = paper
	local l = text(gui, "KICK ME", Color3.fromRGB(220, 30, 40), 0, 1)
	l.TextStrokeTransparency = 1
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "KickMePrompt"
	prompt.ActionText = "Kick!"
	prompt.ObjectText = "KICK ME"
	prompt.KeyboardKeyCode = Enum.KeyCode.E -- UI/Pranks gives it a key of its own, so it never covers another prompt
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = Plan.KickReach - 1
	prompt.RequiresLineOfSight = false
	prompt.Parent = paper
	prompt:AddTag(Plan.KickTag)
	wear(m, torso)
	return paper
end

local function buildPie(char: Model): Model?
	local head = char:FindFirstChild("Head")
	if not head or not head:IsA("BasePart") then
		return nil
	end
	local m = newModel("PieFace", char)
	local face = head.CFrame * CFrame.new(0, 0, -head.Size.Z / 2)
	local cream = Color3.fromRGB(255, 248, 232)
	part(m, "Cream", Vector3.new(0.35, 1.35, 1.35), face * CFrame.Angles(0, math.pi / 2, 0), cream, Enum.PartType.Cylinder)
	for _, blob in { { 0.45, 0.3, 0.6 }, { -0.4, 0.35, 0.7 }, { 0.3, -0.45, 0.7 }, { -0.35, -0.4, 0.55 }, { 0, -0.75, 0.4 } } do
		part(m, "Blob", Vector3.one * blob[3], face * CFrame.new(blob[1], blob[2], -0.12), cream, Enum.PartType.Ball)
	end
	part(m, "Cherry", Vector3.one * 0.4, face * CFrame.new(0, 0.05, -0.35), Color3.fromRGB(220, 20, 50), Enum.PartType.Ball)
	wear(m, head)
	return m
end

-- strips lie on whatever the plot has there: a row of measured tops, joined by thin parts
local function buildPaper(plot: Model, base: BasePart, cleanAt: Vector3): (Model, ProximityPrompt)
	local m = newModel("ToiletPaper", folder)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { plot }
	local function top(x: number, z: number): Vector3
		local from = base.CFrame:PointToWorldSpace(Vector3.new(x, 130, z))
		for _ = 1, 6 do
			local hit = workspace:Raycast(from, Vector3.new(0, -150, 0), params)
			if not hit then
				break
			elseif hit.Instance.Transparency < 0.5 then -- not a shield or a light beam
				return hit.Position + Vector3.new(0, 0.35, 0)
			end
			from = hit.Position - Vector3.new(0, 0.05, 0)
		end
		return base.CFrame:PointToWorldSpace(Vector3.new(x, base.Size.Y / 2 + 0.35, z))
	end
	local function strip(a: Vector3, b: Vector3)
		local dir = b - a
		if dir.Magnitude > 0.4 then
			local up = if math.abs(dir.Unit.Y) > 0.98 then Vector3.xAxis else Vector3.yAxis
			part(m, "Paper", Vector3.new(2.6, 0.1, dir.Magnitude + 0.3), CFrame.lookAt(a + dir / 2, b, up), WHITE)
		end
	end
	-- over the edge of a building: along its roof, down the wall, on along the ground
	local function drape(x0: number, z0: number, a: Vector3, x1: number, z1: number, b: Vector3)
		if math.abs(a.Y - b.Y) < 2 then
			strip(a, b)
			return
		end
		local lo, hi = 0, 1
		for _ = 1, 5 do
			local mid = (lo + hi) / 2
			local y = top(x0 + (x1 - x0) * mid, z0 + (z1 - z0) * mid).Y
			if math.abs(y - a.Y) < math.abs(y - b.Y) then
				lo = mid
			else
				hi = mid
			end
		end
		local edge = a:Lerp(b, if a.Y > b.Y then hi else lo) -- on the lower side of the wall
		local overA, overB = Vector3.new(edge.X, a.Y, edge.Z), Vector3.new(edge.X, b.Y, edge.Z)
		strip(a, overA)
		strip(overA, overB)
		strip(overB, b)
	end
	local hx, hz = base.Size.X / 2 - 4, base.Size.Z / 2 - 4
	for i = 1, LINES do
		-- half of them lengthwise, half across, never quite straight
		local along = i % 2 == 0
		local a = (math.ceil(i / 2) - 0.5) / math.ceil(LINES / 2) * 2 - 1
		local lean = rng:NextNumber(-0.25, 0.25)
		local lastX, lastZ, last = 0, 0, nil :: Vector3?
		for step = 0, PIECES do
			local t = step / PIECES * 2 - 1
			local side = math.clamp(a + lean * t + rng:NextNumber(-0.04, 0.04), -1, 1)
			local x, z = if along then side * hx else t * hx, if along then t * hz else side * hz
			local at = top(x, z)
			if last then
				drape(lastX, lastZ, last, x, z, at)
			end
			lastX, lastZ, last = x, z, at
		end
		if last then
			part(m, "Roll", Vector3.new(2.6, 2.2, 2.2), CFrame.new(last + Vector3.new(0, 0.9, 0)) * CFrame.Angles(0, rng:NextNumber(0, math.pi), 0), WHITE, Enum.PartType.Cylinder)
		end
	end
	local roll = part(m, "BigRoll", Vector3.new(2.6, 3, 3), CFrame.new(cleanAt + Vector3.new(0, 1.5, 0)), WHITE, Enum.PartType.Cylinder)
	part(m, "Core", Vector3.new(2.7, 1.1, 1.1), roll.CFrame, Color3.fromRGB(190, 150, 110), Enum.PartType.Cylinder)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "CleanPaperPrompt"
	prompt.ActionText = "Clean up"
	prompt.ObjectText = "Toilet paper"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0.6
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = roll
	return m, prompt
end

----------------------------------------------------------------------
-- The pranks. Each returns a function that does it, or nil and the reason why not (then nothing is paid).
----------------------------------------------------------------------
type Act = (() -> ())?

-- nearest person in reach that can be pranked; otherwise why the nearest one can't
local function target(from: Player): (Player?, string?)
	local _, root = body(from)
	local best, bestDist = nil :: Player?, math.huge
	local near, nearDist = nil :: Player?, math.huge
	for _, p in if root then Players:GetPlayers() else {} do
		local _, other = body(p)
		if p == from or not other or (p.Character :: Model):GetAttribute("Disguise") then -- hiding: no names
			continue
		end
		local d = (other.Position - (root :: BasePart).Position).Magnitude
		if d <= Plan.Reach then
			if d < nearDist then
				near, nearDist = p, d
			end
			if d < bestDist and canPrank(p, from) then
				best, bestDist = p, d
			end
		end
	end
	if best then
		return best, nil
	elseif not near then
		return nil, "Get closer to another player!"
	elseif optedOut(near) then
		return nil, near.DisplayName .. " turned pranks off."
	elseif busy(near) or not free(near) then
		return nil, near.DisplayName .. " is busy right now."
	end
	return nil, near.DisplayName .. " was just pranked. Give them a break!"
end

local function dropSign(victim: Player)
	local s = signs[victim]
	if s then
		signs[victim] = nil
		if s.Part.Parent then
			(s.Part.Parent :: Instance):Destroy()
		end
	end
end

-- a sign or cream would give a prop away
local function hiding(victim: Player): boolean
	local char = victim.Character
	return char ~= nil and char:GetAttribute("Disguise") ~= nil
end

local function kick(by: Player, victim: Player)
	local s = signs[victim]
	local now = os.clock()
	local _, a = body(by)
	local _, b = body(victim)
	if not s or by == victim or now - s.KickAt < Plan.KickGap or not a or not b then
		return
	end
	if (a.Position - b.Position).Magnitude > Plan.KickReach + 3 or busy(by) or not free(by) or busy(victim) or not free(victim) or hiding(victim) then
		return
	end
	s.KickAt = now
	s.Kicks += 1
	shame(victim, "Kick")
	Sounds.PlayAt("Hit", b)
	Sounds.PlayAt("Oof", b)
	fx("Kick", b.Position, victim, by)
	if s.Kicks == 1 then
		notify(victim, "🦶 Somebody put a KICK ME sign on your back!")
	end
	if s.Kicks >= Plan.SignKicks then
		dropSign(victim)
		notify(victim, "🦶 The KICK ME sign fell off.")
	end
end

local function useSign(from: Player): (Act, string?)
	local victim, why = target(from)
	if not victim then
		return nil, why
	end
	return function()
		local char = victim.Character :: Model
		local paper = buildSign(char)
		if not paper then
			return
		end
		dropSign(victim)
		local now = os.clock()
		signs[victim] = { From = from, Char = char, Part = paper, EndsAt = now + Plan.SignSeconds, Kicks = 0, KickAt = -math.huge }
		local prompt = paper:FindFirstChildOfClass("ProximityPrompt") :: ProximityPrompt
		prompt.Triggered:Connect(function(by)
			kick(by, victim)
		end)
		landed(victim, from)
		Sounds.PlayAt("Click", paper)
		notify(from, "🦶 " .. victim.DisplayName .. " has no idea. Shhh!")
	end, nil
end

local function usePie(from: Player): (Act, string?)
	local victim, why = target(from)
	if not victim then
		return nil, why
	end
	return function()
		landed(victim, from) -- at the throw: two pies in the air don't hit the same face
		local _, root = body(from)
		fx("Throw", (root :: BasePart).Position, victim, from)
		Sounds.PlayAt("Swing", root)
		task.wait(Plan.PieFlight)
		local char, hit = body(victim)
		local pie = if char and not busy(victim) then buildPie(char) else nil
		if not char or not hit or not pie then
			return
		end
		local old = pies[victim]
		if old then
			old.Model:Destroy()
		end
		pies[victim] = { Char = char, Model = pie, EndsAt = os.clock() + Plan.PieSeconds }
		shame(victim, "Pie")
		Sounds.PlayAt("PieSplat", hit)
		fx("Pie", hit.Position + Vector3.new(0, 1.5, 0), victim, from)
		notify(victim, "🥧 " .. from.DisplayName .. " served you a pie!")
	end, nil
end

local function useGround(from: Player, id: string): (Act, string?)
	local _, root = body(from)
	if not root then
		return nil, "Not right now!"
	end
	local params = RaycastParams.new()
	local ignore: { Instance } = { folder }
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(ignore, p.Character)
		end
	end
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true
	local hit = workspace:Raycast(root.Position, Vector3.new(0, -7, 0), params)
	if not hit or not hit.Instance.Anchored then
		return nil, "Stand on solid ground first!"
	end
	for _, p in props do
		if (p.At - hit.Position).Magnitude < Plan.PropGap then
			return nil, "There is already a surprise here."
		end
	end
	return function()
		local mine = {}
		for i, p in props do
			if p.Owner == from then
				table.insert(mine, i)
			end
		end
		if #mine >= Plan.PropMax then -- the oldest one goes
			table.remove(props, mine[1]).Model:Destroy()
		end
		local model = if id == "crate" then buildCrate(hit.Position) else buildCushion(hit.Position)
		table.insert(props, { Owner = from, Id = id, Model = model, At = hit.Position, EndsAt = os.clock() + Plan.PropLife })
		Sounds.PlayAt("TrapPlace", hit.Position)
		notify(from, if id == "crate" then "🤡 Fake crate is ready. Act normal!" else "💨 Cushion is ready. Act normal!")
	end, nil
end

-- somebody walked into a cushion or a fake crate
local function spring(prop: Prop, victim: Player, root: BasePart)
	prop.Model:Destroy()
	landed(victim, prop.Owner)
	local name = victim.DisplayName
	if prop.Id == "crate" then
		local clown = buildClown(prop.At)
		task.delay(3, function()
			clown:Destroy()
		end)
		Sounds.PlayAt("PrankPop", prop.At)
		fx("Pop", prop.At + Vector3.new(0, 4, 0), victim, prop.Owner)
		notify(victim, "🤡 GOTCHA! That crate was a joke from " .. prop.Owner.DisplayName .. ".")
		notify(prop.Owner, "🤡 " .. name .. " fell for your Fake Crate!")
	else
		shame(victim, "Fart")
		Sounds.PlayAt("ToyFart", root, { Pitch = rng:NextNumber(0.8, 1.2), Volume = 1.5 })
		fx("Fart", prop.At, victim, prop.Owner)
		notify(victim, "💨 PFFFT! Whoopee cushion from " .. prop.Owner.DisplayName .. ".")
		notify(prop.Owner, "💨 " .. name .. " stepped on your Whoopee Cushion!")
	end
end

-- the base I stand in or next to
local function baseNear(from: Player, pos: Vector3): (Model?, Player?)
	local plots = Registry.PlotService
	for ring = 0, 2 do
		for i = 0, if ring == 0 then 0 else 7 do
			local a = i / 8 * math.pi * 2
			local r = ring / 2 * Plan.BaseReach
			local plot, owner = plots.GetPlotAt(pos + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r))
			if plot and owner and not plots.IsHome(from, pos) and owner ~= from then
				return plot, owner
			end
		end
	end
	return nil, nil
end

local function dropPaper(owner: Player)
	local p = papers[owner]
	if p then
		papers[owner] = nil
		p.Model:Destroy()
	end
end

local function usePaper(from: Player): (Act, string?)
	local _, root = body(from)
	local plot, owner = nil :: Model?, nil :: Player?
	if root then
		plot, owner = baseNear(from, root.Position)
	end
	if not plot or not owner then
		return nil, "Go to somebody else's base first!"
	end
	local base = plot.PrimaryPart or plot:FindFirstChild("Base")
	local spawnAt = Registry.PlotService.GetSpawnCFrame(owner)
	if not base or not base:IsA("BasePart") or not spawnAt then
		return nil, "Not right now!"
	elseif optedOut(owner) then
		return nil, owner.DisplayName .. " turned pranks off."
	elseif busy(owner) then
		return nil, owner.DisplayName .. " is busy right now."
	elseif os.clock() - (baseAt[owner] or -math.huge) < Plan.BaseRest then
		return nil, "This base was just wrapped. Try another one!"
	end
	return function()
		baseAt[owner] = os.clock()
		dropPaper(owner)
		local floor = base.Position.Y + base.Size.Y / 2
		local at = (spawnAt * CFrame.new(5, 0, -6)).Position
		local model, prompt = buildPaper(plot, base, Vector3.new(at.X, floor, at.Z))
		papers[owner] = { Model = model, EndsAt = os.clock() + Plan.PaperSeconds }
		prompt.Triggered:Connect(function(by)
			if papers[owner] and papers[owner].Model == model then
				dropPaper(owner)
				Sounds.PlayAt("Whoosh", at)
				notify(by, "🧻 All clean!")
			end
		end)
		count(from)
		fooled(owner)
		Sounds.PlayAt("PrankPaper", base)
		fx("Paper", base.Position + Vector3.new(0, 25, 0), nil, from)
		notify(owner, "🧻 " .. from.DisplayName .. " toilet-papered your base! It falls off in a minute.")
		notify(from, "🧻 " .. owner.DisplayName .. "'s base is a mummy now.")
	end, nil
end

----------------------------------------------------------------------
local function use(player: Player, id: string)
	local def = Plan.ById[id]
	local now = os.clock()
	if not def or now - (usedAt[player] or -math.huge) < 0.3 then
		return
	end
	local wait = math.ceil((usedAt[player] or -math.huge) + Plan.Gap - now)
	local act: Act, why: string? = nil, nil
	if optedOut(player) then
		why = "You turned pranks off."
	elseif busy(player) or not free(player) then
		why = "Finish what you're doing first!"
	elseif wait > 0 then
		why = ("Next prank in %ds"):format(wait)
	elseif def.Kind == "Ground" then
		act, why = useGround(player, id)
	elseif id == "sign" then
		act, why = useSign(player)
	elseif id == "pie" then
		act, why = usePie(player)
	else
		act, why = usePaper(player)
	end
	if act and not Registry.DataService.SpendCash(player, def.Price) then
		act, why = nil, ("You need $%s for that."):format(Config.FormatNumber(def.Price))
	end
	if not act then
		notify(player, def.Emoji .. " " .. (why or "Not right now!"), BAD)
		return
	end
	usedAt[player] = now
	act()
end

local function step()
	local now = os.clock()
	for i = #props, 1, -1 do
		local prop = props[i]
		if now >= prop.EndsAt or not prop.Model.Parent then
			prop.Model:Destroy()
			table.remove(props, i)
			continue
		end
		for _, player in Players:GetPlayers() do
			local _, root = body(player)
			if not root then
				continue
			end
			local d = root.Position - prop.At
			if Vector3.new(d.X, 0, d.Z).Magnitude <= Plan.Trigger[prop.Id] and d.Y > -1 and d.Y < 6 and canPrank(player, prop.Owner) then
				table.remove(props, i)
				spring(prop, player, root)
				break
			end
		end
	end
	for victim, s in table.clone(signs) do
		if now >= s.EndsAt or victim.Character ~= s.Char or not s.Part.Parent or busy(victim) or hiding(victim) then
			dropSign(victim)
		end
	end
	for victim, p in table.clone(pies) do
		if now >= p.EndsAt or victim.Character ~= p.Char or busy(victim) or hiding(victim) then
			pies[victim] = nil
			p.Model:Destroy()
		end
	end
	for owner, p in table.clone(papers) do
		if now >= p.EndsAt then
			dropPaper(owner)
		end
	end
end

local optAt: { [Player]: number } = {}
local function opt(player: Player, off: boolean)
	local data = Registry.DataService.Get(player)
	if not data or type(data.Settings) ~= "table" or os.clock() - (optAt[player] or -math.huge) < 0.4 then
		return
	end
	optAt[player] = os.clock()
	data.Settings.NoPranks = off
	if off then
		dropSign(player)
		dropPaper(player)
	end
	Registry.DataService.QueuePush(player)
end

-- For other jokes that move people (RedButtonService): on their feet, not in a game, scene, fight or the tutorial
function PrankService.IsFree(player: Player): boolean
	return not busy(player) and free(player)
end

-- "PRANKS OFF": others must not move this player
function PrankService.OptedOut(player: Player): boolean
	return optedOut(player)
end

function PrankService:Init()
	folder = Instance.new("Folder")
	folder.Name = "Pranks"
	folder.Parent = workspace
	Remotes.Event("PrankAction").OnServerEvent:Connect(function(player: Player, action: any, arg: any)
		if action == "Use" and type(arg) == "string" then
			use(player, arg)
		elseif action == "Busy" then
			inScene[player] = if arg == true then true else nil
		elseif action == "Opt" and type(arg) == "boolean" then
			opt(player, arg)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		for i = #props, 1, -1 do
			if props[i].Owner == player then
				table.remove(props, i).Model:Destroy()
			end
		end
		dropSign(player)
		dropPaper(player)
		pies[player], usedAt[player], victimAt[player], pairAt[player] = nil, nil, nil, nil
		baseAt[player], inScene[player], optAt[player] = nil, nil, nil
		for _, by in pairAt do
			by[player] = nil
		end
	end)
end

-- a scene (crate opening, photo mode), the tutorial or the minute after it
function PrankService.InScene(a: any, b: any): boolean
	return inScene[if a == PrankService then b else a] == true
end

function PrankService:Start()
	while true do
		local ok, err = pcall(step)
		if not ok then
			warn("[PrankService] step failed: " .. tostring(err))
		end
		task.wait(TICK)
	end
end

return PrankService
