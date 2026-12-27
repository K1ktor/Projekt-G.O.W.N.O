-- TowerScene: draws every player's Fame Tower (local parts only; the server builds the lobby in the base).
-- * each tower in ReplicatedStorage.FameTowers (see TowerService) stands as high as its owner's record,
--   so everybody on the server sees the same heights; a new record makes it grow
-- * climbing (own tower): camera on the top deck, two influencers fight there (hit list from the server),
--   the loser flies off the tower and the deck rides up one floor.
-- API: Init(ctx), Play(state, onHit), Stop(), IsPlaying()
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local FighterStats = require(Shared:WaitForChild("FighterStats"))
local WorldText = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("WorldText"))
local Models = Shared:WaitForChild("Models")
local ModelLibrary = require(Models:WaitForChild("ModelLibrary"))
local ModelSpec = require(Models:WaitForChild("ModelSpec"))
local Theme = require(script.Parent.Theme)

local Scene = {}

local T = Config.Tower
local FLOOR_H = 8
local MAX_FLOORS = 200 -- the drawn tower stops growing here (part size limit), the climb does not
local SEGMENTS = 6 -- detailed floors under the deck, everything below is one plain shaft
local WIDTH = 16
local MARK_EVERY = 10 -- glowing ring with the floor number on the plain shaft
local SIDE_X = 5
local CAMERA_BIND = "FameTowerCamera"
local RISE_TIME = 1.2

local DARK = Color3.fromRGB(26, 24, 44)
local METAL = Color3.fromRGB(58, 54, 88)
local PINK = Color3.fromRGB(255, 90, 210)
local CYAN = Color3.fromRGB(0, 235, 255)

local ctx: any
local folder: Folder
local fx: Folder

-- one per player with a tower; everything is placed relative to Roof (middle of the lobby roof, +Z = front)
type Tower = {
	Roof: CFrame,
	Folder: Folder,
	Deck: Model,
	Shaft: BasePart,
	ShaftGlow: { BasePart },
	Segments: { any },
	Marks: { Model },
	TitleGui: BillboardGui,
	Title: TextLabel,
	Floors: number, -- height it should have
	Shown: number, -- floors under the deck right now (fraction while it moves)
	Grow: RBXScriptConnection?,
}
local towers: { [Instance]: Tower } = {}

-- the fight on screen
local play: any = nil
local shake = 0

----------------------------------------------------------------------
-- parts
----------------------------------------------------------------------
local function part(parent: Instance, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if shape then
		p.Shape = shape
	end
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.CastShadow = material ~= Enum.Material.Neon
	p.Parent = parent
	return p
end

local LAY = CFrame.Angles(0, 0, math.pi / 2) -- upright cylinder

local function disc(parent: Instance, y: number, height: number, diameter: number, color: Color3, material: Enum.Material): Part
	return part(parent, Vector3.new(height, diameter, diameter), CFrame.new(0, y, 0) * LAY, color, material, Enum.PartType.Cylinder)
end

local function pivotModel(name: string): Model
	local m = Instance.new("Model")
	m.Name = name
	local root = part(m, Vector3.one, CFrame.new(), DARK, Enum.Material.SmoothPlastic)
	root.Name = "Root"
	root.Transparency = 1
	m.PrimaryPart = root
	return m
end

-- floor colour: one rarity colour per 10 floors, bosses are gold
local function floorColor(floor: number): Color3
	if floor % T.BossEvery == 0 then
		return Color3.fromRGB(255, 200, 50)
	end
	if floor < 10 then
		return CYAN -- the Common grey looks switched off
	end
	local name = Config.RarityList[math.clamp(1 + floor // 10, 1, #Config.RarityList)]
	return if name == "Secret" then PINK else Config.Rarities[name].Color
end

-- board with a floor number, front = local +Z
local function numberSign(parent: Instance, size: Vector3, cf: CFrame, text: string): TextLabel
	local sign = part(parent, size, cf, Color3.fromRGB(16, 12, 30), Enum.Material.SmoothPlastic)
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Back
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 24
	sg.LightInfluence = 0
	sg.MaxDistance = 600
	sg.Parent = sign
	return Theme.new("TextLabel", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		TextScaled = true,
		Font = Theme.Font,
		TextColor3 = Color3.new(1, 1, 1),
		Text = text,
		Parent = sg,
	})
end

-- ring at the top of `floor` on the shaft, numbers to the front and the back
local function buildMark(floor: number): Model
	local m = pivotModel("Mark")
	local color = floorColor(floor + 1)
	disc(m, 0, 1, WIDTH + 1.6, color, Enum.Material.Neon)
	disc(m, 0, 1.6, WIDTH + 1, METAL, Enum.Material.Metal)
	for i = 0, 1 do
		local cf = CFrame.Angles(0, i * math.pi, 0) * CFrame.new(0, 0, WIDTH / 2 + 0.9)
		part(m, Vector3.new(9, 5, 0.4), cf * CFrame.new(0, 0, -0.2), color, Enum.Material.Neon)
		numberSign(m, Vector3.new(8.2, 4.2, 0.4), cf, tostring(floor))
	end
	return m
end

local function buildSegment(): any
	local m = pivotModel("Floor")
	disc(m, FLOOR_H / 2, FLOOR_H, WIDTH, DARK, Enum.Material.Metal)
	local ring = disc(m, FLOOR_H - 0.5, 0.6, WIDTH + 4, PINK, Enum.Material.Neon)
	disc(m, FLOOR_H - 0.5, 0.9, WIDTH + 3.2, METAL, Enum.Material.Metal)
	local lights = { ring }
	for i = 0, 5 do
		local cf = CFrame.Angles(0, math.rad(i * 60), 0)
		part(m, Vector3.new(1.1, FLOOR_H - 1, 1.1), cf * CFrame.new(0, FLOOR_H / 2 - 0.5, WIDTH / 2 + 0.2), METAL, Enum.Material.Metal)
		table.insert(lights, part(m, Vector3.new(3.6, 3.2, 0.4), cf * CFrame.Angles(0, math.rad(30), 0) * CFrame.new(0, FLOOR_H / 2 - 0.5, WIDTH / 2 - 0.1), PINK, Enum.Material.Neon))
	end
	local label = numberSign(m, Vector3.new(5.4, 2.6, 0.4), CFrame.new(0, FLOOR_H / 2 - 0.5, WIDTH / 2 + 1), "")
	return { Model = m, Lights = lights, Label = label, Floor = 0 }
end

local function buildTower(name: string, roof: CFrame, owner: string): Tower
	local f = Instance.new("Folder")
	f.Name = name
	local shaft = part(f, Vector3.new(1, WIDTH, WIDTH), roof, DARK, Enum.Material.Metal, Enum.PartType.Cylinder)
	local shaftGlow = {}
	for i = 1, 4 do
		shaftGlow[i] = part(f, Vector3.new(0.8, 1, 0.8), roof, if i % 2 == 0 then PINK else CYAN, Enum.Material.Neon)
	end
	local segments = {}
	for i = 1, SEGMENTS do
		segments[i] = buildSegment()
	end

	local deck = pivotModel("Deck") -- pivot = standing height
	disc(deck, -0.6, 1.2, 26, METAL, Enum.Material.Metal)
	disc(deck, -0.55, 0.8, 27, CYAN, Enum.Material.Neon)
	disc(deck, 0.02, 0.1, 21, Color3.fromRGB(38, 32, 64), Enum.Material.SmoothPlastic)
	disc(deck, 0.05, 0.1, 7, PINK, Enum.Material.Neon)
	disc(deck, 0.08, 0.1, 6.2, Color3.fromRGB(38, 32, 64), Enum.Material.SmoothPlastic)
	for i = 0, 7 do
		local cf = CFrame.Angles(0, math.rad(i * 45 + 22.5), 0)
		part(deck, Vector3.new(0.7, 2.6, 0.7), cf * CFrame.new(0, 1.3, 12.2), METAL, Enum.Material.Metal)
		part(deck, Vector3.new(1.1, 1.1, 1.1), cf * CFrame.new(0, 3, 12.2), if i % 2 == 0 then CYAN else PINK, Enum.Material.Neon, Enum.PartType.Ball)
	end
	-- owner + floor above the top; keeps a readable size from far away
	local anchor = part(deck, Vector3.one, CFrame.new(0, 11, 0), PINK, Enum.Material.SmoothPlastic)
	anchor.Name = "TitleAnchor"
	anchor.Transparency = 1
	local bb = Theme.new("BillboardGui", {
		Name = "Title",
		Size = UDim2.fromScale(26, 9),
		LightInfluence = 0,
		DistanceUpperLimit = 220,
		MaxDistance = 700,
		Parent = anchor,
	})
	WorldText.Label(bb, WorldText.Priority.Player)
	Theme.new("TextLabel", {
		Size = UDim2.fromScale(1, 0.4),
		BackgroundTransparency = 1,
		TextScaled = true,
		Font = Theme.Font,
		TextColor3 = Color3.new(1, 1, 1),
		TextStrokeTransparency = 0,
		Text = string.upper(owner),
		Parent = bb,
	})
	local title = Theme.new("TextLabel", {
		Position = UDim2.fromScale(0, 0.4),
		Size = UDim2.fromScale(1, 0.6),
		BackgroundTransparency = 1,
		TextScaled = true,
		Font = Theme.Font,
		TextColor3 = Color3.fromRGB(255, 214, 40),
		TextStrokeTransparency = 0,
		Text = "",
		Parent = bb,
	})
	deck.Parent = f
	f.Parent = folder
	return {
		Roof = roof,
		Folder = f,
		Deck = deck,
		Shaft = shaft,
		ShaftGlow = shaftGlow,
		Segments = segments,
		Marks = {},
		TitleGui = bb,
		Title = title,
		Floors = 0,
		Shown = 0,
		Grow = nil,
	}
end

-- standing height of the deck above the lobby roof
local function deckY(level: number): number
	return 1.2 + math.min(level, MAX_FLOORS) * FLOOR_H
end

-- draws tower `tw` with `level` floors under the deck
local function layout(tw: Tower, level: number)
	tw.Shown = level
	level = math.min(level, MAX_FLOORS)
	local roof = tw.Roof
	tw.Deck:PivotTo(roof * CFrame.new(0, deckY(level), 0))
	local top = math.ceil(level - 1e-4)
	for i, s in tw.Segments do
		local floor = top - i + 1
		if floor < 1 then
			s.Model.Parent = nil
			continue
		end
		-- the newest floor slides out of the one below together with the deck
		s.Model:PivotTo(roof * CFrame.new(0, (math.min(floor, level) - 1) * FLOOR_H, 0))
		if s.Floor ~= floor then
			s.Floor = floor
			local color = floorColor(floor)
			for _, l in s.Lights do
				l.Color = color
			end
			s.Label.Text = tostring(floor)
		end
		s.Model.Parent = tw.Folder
	end
	local below = math.max(0, top - SEGMENTS) * FLOOR_H
	local marks = math.max(0, top - SEGMENTS - 1) // MARK_EVERY
	for i = #tw.Marks + 1, marks do
		local m = buildMark(i * MARK_EVERY)
		m:PivotTo(roof * CFrame.new(0, i * MARK_EVERY * FLOOR_H, 0))
		m.Parent = tw.Folder
		tw.Marks[i] = m
	end
	for i = #tw.Marks, marks + 1, -1 do
		tw.Marks[i]:Destroy()
		tw.Marks[i] = nil
	end
	tw.Shaft.Transparency = if below > 0 then 0 else 1
	if below > 0 then
		tw.Shaft.Size = Vector3.new(below, WIDTH, WIDTH)
		tw.Shaft.CFrame = roof * CFrame.new(0, below / 2, 0) * LAY
	end
	for i, g in tw.ShaftGlow do
		g.Transparency = tw.Shaft.Transparency
		if below > 0 then
			g.Size = Vector3.new(0.8, below, 0.8)
			g.CFrame = roof * CFrame.new(0, below / 2, 0) * CFrame.Angles(0, math.rad(i * 90 + 45), 0) * CFrame.new(0, 0, WIDTH / 2 + 0.1)
		end
	end
end

local function easeOut(x: number): number
	x = math.clamp(x, 0, 1)
	return 1 - (1 - x) ^ 3
end

local function stopGrow(tw: Tower)
	if tw.Grow then
		tw.Grow:Disconnect()
		tw.Grow = nil
	end
end

-- smoothly to the owner's record (the tower being climbed on this screen is left to the fight)
local function grow(tw: Tower)
	stopGrow(tw)
	if play and play.Tower == tw or math.abs(tw.Shown - tw.Floors) < 0.01 then
		return
	end
	local from, to, started = tw.Shown, tw.Floors, os.clock()
	tw.Grow = RunService.Heartbeat:Connect(function()
		local k = easeOut((os.clock() - started) / 1.5)
		layout(tw, from + (to - from) * k)
		if k >= 1 then
			stopGrow(tw)
		end
	end)
end

local function addTower(conf: Instance)
	if towers[conf] then
		return
	end
	local tw = buildTower(conf.Name, conf:GetAttribute("RoofCF") :: CFrame, conf:GetAttribute("Owner") :: string)
	towers[conf] = tw
	local function update()
		tw.Floors = (conf:GetAttribute("Floors") :: number?) or 0
		local live = conf:GetAttribute("Live") :: number?
		tw.Title.Text = if live then string.format("⚔️ FLOOR %d", live) else string.format("🗼 FLOOR %d", tw.Floors)
		grow(tw)
	end
	conf.AttributeChanged:Connect(function()
		if towers[conf] == tw then
			update()
		end
	end)
	layout(tw, 0)
	update()
end

local function removeTower(conf: Instance)
	local tw = towers[conf]
	if not tw then
		return
	end
	towers[conf] = nil
	if play and play.Tower == tw then
		Scene.Stop()
	end
	stopGrow(tw)
	for _, s in tw.Segments do
		s.Model:Destroy() -- hidden ones are not in the folder
	end
	tw.Folder:Destroy()
end

local function myTower(): Tower?
	local id = tostring(Players.LocalPlayer.UserId)
	for conf, tw in towers do
		if conf.Name == id then
			return tw
		end
	end
	return nil
end

----------------------------------------------------------------------
-- fighters
----------------------------------------------------------------------
-- Same model as in the bases, without the mini studio; feet at y = 0, front = -Z.
local function buildFighter(f: any): Model
	local spec = ModelLibrary.InfluencerSpec(f.Id)
	local parts = {}
	local floorY = spec.floor or math.huge
	for _, ps in spec.parts do
		if ps.g ~= "set" then
			table.insert(parts, ps)
			if not spec.floor then
				floorY = math.min(floorY, ps.p[2] - ps.size[2] / 2)
			end
		end
	end
	for i, ps in parts do
		local c = table.clone(ps)
		c.p = { ps.p[1], ps.p[2] - floorY, ps.p[3] }
		parts[i] = c
	end
	local model = ModelSpec.Build({ id = f.Id, parts = parts }, { name = "Fighter" })
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
		end
	end
	local mutation = Theme.Mutation(f.Mutation)
	if mutation and mutation.Color then
		local hl = Instance.new("Highlight")
		hl.FillColor = mutation.Color
		hl.OutlineColor = mutation.Color
		hl.FillTransparency = 0.65
		hl.OutlineTransparency = 0.1
		hl.DepthMode = Enum.HighlightDepthMode.Occluded
		hl.Parent = model
	end
	model:ScaleTo(if f.Boss then 2.1 else 1.35)
	model.Parent = folder
	return model
end

local function burst(pos: Vector3, color: Color3, amount: number, speed: number)
	local holder = part(fx, Vector3.new(0.2, 0.2, 0.2), CFrame.new(pos), color, Enum.Material.Neon)
	holder.Transparency = 1
	local pe = Instance.new("ParticleEmitter")
	pe.Color = ColorSequence.new(color, Color3.new(1, 1, 1))
	pe.LightEmission = 1
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 0) })
	pe.Lifetime = NumberRange.new(0.35, 0.8)
	pe.Speed = NumberRange.new(speed * 0.5, speed)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Drag = 2
	pe.Rate = 0
	pe.Parent = holder
	pe:Emit(amount)
	Debris:AddItem(holder, 1.2)
end

local function ring(pos: Vector3, color: Color3, size: number)
	local r = part(fx, Vector3.new(0.25, 2, 2), CFrame.new(pos) * LAY, color, Enum.Material.Neon, Enum.PartType.Cylinder)
	TweenService:Create(r, TweenInfo.new(0.45), { Size = Vector3.new(0.25, size, size), Transparency = 1 }):Play()
	Debris:AddItem(r, 0.6)
end

local function damageText(pos: Vector3, hit: any, color: Color3)
	local holder = part(fx, Vector3.new(0.2, 0.2, 0.2), CFrame.new(pos + Vector3.new(math.random(-10, 10) / 10, 0, 0)), color, Enum.Material.Neon)
	holder.Transparency = 1
	local big = hit.Crit or hit.Special
	local bb = Theme.new("BillboardGui", {
		Size = if big then UDim2.fromOffset(200, 64) else UDim2.fromOffset(130, 42),
		AlwaysOnTop = true,
		Parent = holder,
	})
	local label = Theme.Label({
		Text = (if hit.Crit then "CRIT " else "") .. Config.FormatNumber(hit.Dmg) .. (if hit.Special then "!" else ""),
		TextScaled = true,
		TextColor3 = if hit.Crit then Color3.fromRGB(255, 220, 60) else color,
		TextStrokeTransparency = 0,
		Size = UDim2.fromScale(1, 1),
		Parent = bb,
	})
	Theme.Tween(bb, 0.7, { StudsOffset = Vector3.new(0, 3.5, 0) })
	Theme.Tween(label, 0.7, { TextTransparency = 1, TextStrokeTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	Debris:AddItem(holder, 0.8)
end

----------------------------------------------------------------------
-- playback
----------------------------------------------------------------------
local function clearFighters()
	if play then
		for _, s in play.Sides do
			if s.Model then
				s.Model:Destroy()
				s.Model = nil
			end
		end
	end
	fx:ClearAllChildren()
end

-- 0..1..0 bump around a hit: wind-up before it, slide back after it
local function lungeAt(side: any, ft: number): number
	local v = 0
	if side.Next then
		v = math.max(v, 1 - (side.Next - ft) / 0.14)
	end
	if side.Last then
		v = math.max(v, 1 - (ft - side.Last) / 0.24)
	end
	v = math.clamp(v, 0, 1)
	return v * v * (3 - 2 * v)
end

local function nextHitOf(p: any, by: number, from: number): number?
	for i = from, #p.Hits do
		if p.Hits[i].By == by then
			return p.Hits[i].T
		end
	end
	return nil
end

-- calmer camera at high speed: hits and knock-outs follow each other too quickly to settle
local function addShake(p: any, amount: number)
	shake = math.max(shake, if p.Speed > 2 then amount * 0.3 else amount)
end

local lastHitSound = 0

local function onHit(p: any, index: number)
	local hit = p.Hits[index]
	local attacker, target = p.Sides[hit.By], p.Sides[3 - hit.By]
	attacker.Last = hit.T
	attacker.Next = nextHitOf(p, hit.By, index + 1)
	target.HurtAt = os.clock()
	local pos = target.Pos + Vector3.new(0, target.Height * 0.6, 0)
	local color = FighterStats.Types[attacker.F.Type].Color
	burst(pos, color, if hit.Special then 40 else 16, if hit.Special then 34 else 20)
	damageText(target.Pos + Vector3.new(0, target.Height + 1, 0), hit, if hit.By == 1 then Color3.new(1, 1, 1) else Color3.fromRGB(255, 110, 110))
	if hit.Special then
		ring(target.Pos + Vector3.new(0, 0.4, 0), color, 14)
	end
	addShake(p, if hit.Special then 0.7 elseif hit.Crit then 0.5 else 0.15)
	-- at 5x / 10x the hits come faster than their sounds can play
	local now = os.clock()
	if now - lastHitSound >= 0.09 then
		lastHitSound = now
		Theme.PlaySound(if hit.Special then "BattleSpecial" elseif hit.Crit then "BattleCrit" else "BattleHit", 0.5)
	end
	p.OnHit(hit)
end

local function step(dt: number)
	local p = play
	if not p then
		return
	end
	local now = os.clock()
	local t = (now - p.StartedAt) * p.Speed -- the speed runs the whole floor: fly-in, fight and knock-out

	-- the deck rides up after a win
	if p.RiseFrom then
		local k = easeOut(t / RISE_TIME)
		layout(p.Tower, p.RiseFrom + (p.Level - p.RiseFrom) * k)
		if k >= 1 then
			p.RiseFrom = nil
		end
	end
	-- everything below happens in the deck's own space: x = left / right, +z = towards the camera
	local center = p.Tower.Roof * CFrame.new(0, deckY(p.Tower.Shown), 0)

	-- hits
	local ft = t - T.IntroSeconds
	while p.HitIndex <= #p.Hits and ft >= p.Hits[p.HitIndex].T do
		onHit(p, p.HitIndex)
		p.HitIndex += 1
	end
	local koTime = ft - p.Duration
	if koTime >= 0 and not p.KoDone then
		p.KoDone = true
		local loser = p.Sides[if p.Win then 2 else 1]
		burst(loser.Pos + Vector3.new(0, 3, 0), Color3.fromRGB(255, 230, 120), 60, 45)
		addShake(p, 1)
		Theme.PlaySound("BattleFaint", 0.6)
	end

	-- fighters
	for i, s in p.Sides do
		if not s.Model then
			continue
		end
		local dir = if i == 1 then 1 else -1 -- side 1 stands left and looks right
		local spot = Vector3.new(-dir * SIDE_X, 0, 0)
		s.Pos = center * spot
		local cf = CFrame.lookAt(spot, spot + Vector3.new(dir, 0, 0))
		local lost = p.KoDone and (p.Win == (i == 2))
		if t < s.DropAt + 0.45 then
			-- lands on the deck from above
			local k = math.clamp((t - s.DropAt) / 0.45, 0, 1)
			cf += Vector3.new(0, 70 * (1 - k * k), 0)
		elseif not s.Landed then
			s.Landed = true
			ring(s.Pos + Vector3.new(0, 0.3, 0), FighterStats.Types[s.F.Type].Color, if s.F.Boss then 22 else 12)
			Theme.PlaySound("Summon", 0.4)
			addShake(p, if s.F.Boss then 0.9 else 0.3)
		end
		if lost then
			-- knocked off the tower
			cf = (cf + Vector3.new(-dir * 42 * koTime, 26 * koTime - 45 * koTime * koTime, -8 * koTime)) * CFrame.Angles(koTime * 11, koTime * 4, 0)
		elseif p.KoDone or (p.RiseFrom and i == 1) then
			cf += Vector3.new(0, math.abs(math.sin(now * 9)) * 1.6, 0) -- victory hops
		else
			local hop = math.abs(math.sin(now * 5 + i)) * 0.25
			local lunge = if ft > -0.2 then lungeAt(s, ft) else 0
			local hurt = if s.HurtAt then math.exp(-(now - s.HurtAt) * 9 * p.Speed) else 0
			cf += Vector3.new(dir * (lunge * (SIDE_X * 2 - 3.4) - hurt * 1.1), hop + lunge * (1 - lunge) * 5, 0)
			cf *= CFrame.Angles(-lunge * 0.35 + hurt * 0.3, 0, 0)
		end
		s.Model:PivotTo(center * cf)
	end

	-- camera (hands off while a crate scene owns it)
	if ctx.IsOpeningCrate and ctx.IsOpeningCrate() then
		return
	end
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local boss = p.Sides[2].F.Boss
	local angle = math.sin(now * 0.25) * 0.3
	local dist = (if boss then 29 else 24) + (if t < 1 and not p.Cleared then (1 - easeOut(t)) * 40 else 0)
	local look = Vector3.new(0, if boss then 5 else 3.6, 0)
	local high = 5.5 + math.max(0, dist - 29) * 0.5 -- the fly-in comes from above: clear of the base gate
	local goal = center * CFrame.lookAt(look + Vector3.new(math.sin(angle) * dist, high, math.cos(angle) * dist), look)
	shake = math.max(0, shake - dt * 2.2)
	if shake > 0 then
		goal *= CFrame.new(math.noise(now * 22, 0) * shake, math.noise(0, now * 22) * shake, 0)
	end
	cam.CameraType = Enum.CameraType.Scriptable
	cam.FieldOfView = 60
	cam.CFrame = goal
end

-- state = TowerState with Fight; onHit(hit) runs when a hit lands on screen
function Scene.Play(state: any, onHitFn: (any) -> ())
	local tw = myTower()
	if not tw then
		return
	end
	local fight = state.Fight
	local level = fight.Floor - 1
	local cont = play ~= nil and play.Tower == tw and state.Cleared ~= nil -- same climb goes on: keep the fighter on the deck
	local mine: Model? = nil
	if cont and play then
		mine = play.Sides[1].Model
		play.Sides[1].Model = nil
	else
		shake = 0
	end
	clearFighters()
	stopGrow(tw)
	tw.TitleGui.Enabled = false -- the battle HUD shows the floor
	local function side(f: any, model: Model?, dropAt: number): any
		local m = model or buildFighter(f)
		local _, size = m:GetBoundingBox()
		return { F = f, Model = m, Height = math.clamp(size.Y, 3, 14), Pos = tw.Roof.Position, DropAt = dropAt, Landed = model ~= nil }
	end
	local first = play == nil
	play = {
		Tower = tw,
		StartedAt = os.clock(),
		Level = level,
		RiseFrom = if cont then math.max(0, level - 1) else nil,
		Cleared = state.Cleared,
		Speed = fight.Speed,
		Hits = fight.Hits,
		HitIndex = 1,
		Duration = fight.Duration,
		Win = fight.Win,
		OnHit = onHitFn,
		KoDone = false,
		Sides = {
			side(fight.Me, mine, if mine then -1 else 0.5),
			side(fight.Foe, nil, 1.3),
		},
	}
	for i, s in play.Sides do
		s.Next = nextHitOf(play, i, 1)
	end
	if not cont then
		layout(tw, level)
	else
		Theme.PlaySound("Whoosh", 0.5)
	end
	if first then
		RunService:BindToRenderStep(CAMERA_BIND, Enum.RenderPriority.Camera.Value + 1, step)
	end
end

function Scene.IsPlaying(): boolean
	return play ~= nil
end

function Scene.Stop()
	if not play then
		return
	end
	RunService:UnbindFromRenderStep(CAMERA_BIND)
	clearFighters()
	local tw = play.Tower
	play = nil
	tw.TitleGui.Enabled = true
	grow(tw) -- back to the record height
	task.spawn(function()
		while ctx.IsOpeningCrate and ctx.IsOpeningCrate() do
			task.wait(0.1)
		end
		local cam = workspace.CurrentCamera
		if cam and not play then
			cam.CameraType = Enum.CameraType.Custom
			cam.FieldOfView = 70
		end
	end)
end

function Scene.Init(c: any)
	ctx = c
	folder = Instance.new("Folder")
	folder.Name = "LocalFameTowers"
	fx = Instance.new("Folder")
	fx.Name = "Fx"
	fx.Parent = folder
	folder.Parent = workspace
	task.spawn(function()
		local list = ReplicatedStorage:WaitForChild("FameTowers")
		list.ChildAdded:Connect(addTower)
		list.ChildRemoved:Connect(removeTower)
		for _, conf in list:GetChildren() do
			addTower(conf)
		end
	end)
end

return Scene
