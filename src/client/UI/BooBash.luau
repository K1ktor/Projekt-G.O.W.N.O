-- BooBash: what players see and hear of the ghost bash on Boo Hollow (server: BooBashService).
-- * ghosts and pumpkins pop out of the manor's windows; which ones comes from the seed (Shared/BooBashPlan)
-- * a tap / click hits the nearest open window on the screen, so small fingers don't have to aim well
-- * card with points and time, beam to the plaza, HUD chip
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Plan = require(Shared:WaitForChild("BooBashPlan"))
local Theme = require(script.Parent.Theme)
local Waypoint = require(script.Parent.Waypoint)
local MiniGameHud = require(script.Parent.MiniGameHud)

local BooBash = {}

local C = Config.BooBash
local player = Players.LocalPlayer
local VIOLET = Color3.fromRGB(200, 130, 255)
local GREEN = Color3.fromRGB(90, 230, 110)
local ORANGE = Color3.fromRGB(255, 160, 60)
local WHITE = Color3.new(1, 1, 1)
local DRAW_DISTANCE = 260
local JOIN_DISTANCE = 120
local AIM = 1.25 -- a tap may miss the window by this part of its size

local ctx: any
local state: Configuration
local chip: any
local card: any
local waypoint: any
local beamChoice: boolean? = nil -- set by tapping the chip; nil = automatic
local lastPhase = "Idle"
local lastTick = 0
local lastBeat = 0

type Figure = { Model: Model, Parts: { { Part: BasePart, Offset: CFrame } }, Shown: boolean }
local folder: Folder? = nil
local figures: { [string]: Figure } = {} -- "<window>_<kind>"
local hitAt: { [number]: number } = {} -- beat * 100 + window -> when I hit it

local function center(): Vector3
	return state:GetAttribute("Center") or Vector3.zero
end

local function seed(): number
	return tonumber(state:GetAttribute("Seed")) or 0
end

local function gameTime(): number
	return Theme.Now() - (tonumber(state:GetAttribute("StartAt")) or 0)
end

----------------------------------------------------------------------
-- Ghosts
----------------------------------------------------------------------
local FAR = CFrame.new(0, -5000, 0)

local function buildFigure(window: number, kind: string): Figure
	local model = Instance.new("Model")
	model.Name = kind
	local parts = {}
	local function part(shape: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?, transparency: number?)
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.CastShadow = false
		p.Color = color
		p.Material = material or Enum.Material.SmoothPlastic
		p.Transparency = transparency or 0
		p.Size = size
		if shape == "Ball" then
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = p
		elseif shape == "Cyl" then
			p.Shape = Enum.PartType.Cylinder
			offset *= CFrame.Angles(0, 0, math.pi / 2)
		end
		p.CFrame = FAR
		p.Parent = model
		table.insert(parts, { Part = p, Offset = offset })
	end
	local black = Color3.fromRGB(24, 18, 32)
	if kind == "Pumpkin" then
		part("Ball", Vector3.new(10, 8.4, 9), CFrame.new(0, 0, 0), Color3.fromRGB(255, 130, 30))
		part("Ball", Vector3.new(5, 8.8, 9.4), CFrame.new(0, 0, 0), Color3.fromRGB(226, 104, 20))
		part("Cyl", Vector3.new(2.6, 1.6, 1.6), CFrame.new(0, 4.8, 0), Color3.fromRGB(90, 140, 60))
		for _, k in { -1, 1 } do
			part("Ball", Vector3.new(2, 2.2, 1), CFrame.new(k * 2.2, 1.2, -4.2), black)
			part("Block", Vector3.new(2.6, 0.7, 0.6), CFrame.new(k * 2.2, 2.9, -4.2) * CFrame.Angles(0, 0, math.rad(k * 24)), black)
		end
		part("Block", Vector3.new(5, 1, 0.8), CFrame.new(0, -1.6, -4.5), black)
	else
		local gold = kind == "Gold"
		local c = if gold then Color3.fromRGB(255, 210, 60) else Color3.fromRGB(240, 246, 255)
		local mat = if gold then Enum.Material.Neon else Enum.Material.SmoothPlastic
		part("Ball", Vector3.new(8.4, 8.4, 6.5), CFrame.new(0, 1.2, 0), c, mat)
		part("Block", Vector3.new(8, 5, 5.6), CFrame.new(0, -1.8, 0), c, mat)
		for i = -1, 1 do
			part("Ball", Vector3.new(2.8, 3, 5), CFrame.new(i * 2.6, -4.4, 0), c, mat)
		end
		for _, k in { -1, 1 } do
			part("Ball", Vector3.new(1.7, 2.6, 1), CFrame.new(k * 1.8, 1.8, -3.1), black)
			part("Ball", Vector3.new(2, 3, 2), CFrame.new(k * 4.8, 0.4, -1) * CFrame.Angles(0, 0, math.rad(k * 40)), c, mat)
		end
		part("Ball", Vector3.new(2.2, 2, 1), CFrame.new(0, -0.8, -3.2), black)
	end
	model.Parent = folder
	return { Model = model, Parts = parts, Shown = false }
end

local function place(f: Figure, cf: CFrame, scale: number)
	for _, p in f.Parts do
		p.Part.CFrame = cf * CFrame.new(p.Offset.Position * scale) * p.Offset.Rotation
	end
	f.Shown = true
end

local function hideAll()
	for _, f in figures do
		if f.Shown then
			f.Shown = false
			for _, p in f.Parts do
				p.Part.CFrame = FAR
			end
		end
	end
end

local function draw()
	local camera = workspace.CurrentCamera
	local t = gameTime()
	local beat = if lastPhase == "Play" then Plan.BeatAt(t) else nil
	if not beat or not camera or (camera.CFrame.Position - center()).Magnitude > DRAW_DISTANCE then
		hideAll()
		return
	end
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "BooBashGhosts"
		folder.Parent = workspace
	end
	if beat ~= lastBeat then
		lastBeat = beat
		hideAll()
		if player:GetAttribute("InBooBash") then
			Theme.PlaySound("GhostPop", 0.35)
		end
	end
	local into, length = t - Plan.BeatStart(beat), Plan.BeatLength(beat)
	-- out in 0.15 s, back in at the end of the beat
	local out = math.clamp(into / 0.15, 0, 1) * math.clamp((length - into) / C.HideSeconds, 0, 1)
	for window, kind in Plan.Pops(seed(), beat) do
		local id = window .. "_" .. kind
		local f = figures[id]
		if not f then
			f = buildFigure(window, kind)
			figures[id] = f
		end
		local at = center() + Plan.Windows[window]
		local hit = hitAt[beat * 100 + window]
		if hit then -- flies away spinning
			local s = Theme.Now() - hit
			place(f, CFrame.new(at + Vector3.new(0, s * 40, -4 - s * 24)) * CFrame.Angles(s * 6, s * 14, 0), math.max(0.2, 1 - s * 1.6))
		else
			place(f, CFrame.new(at + Vector3.new(0, -7 * (1 - out) + math.sin(t * 9 + window) * 0.4, 3 - out * 6.4)) * CFrame.Angles(0, 0, math.sin(t * 7 + window) * 0.1), 1)
		end
	end
end

----------------------------------------------------------------------
-- Taps
----------------------------------------------------------------------
local function busy(): boolean
	if ctx.IsOpeningCrate and ctx.IsOpeningCrate() then
		return true
	end
	for _, p in ctx.Panels do
		if p.IsOpen then
			return true
		end
	end
	return false
end

local function onInput(input: InputObject, processed: boolean)
	local touch = input.UserInputType == Enum.UserInputType.Touch
	if processed or not (touch or input.UserInputType == Enum.UserInputType.MouseButton1) then
		return
	end
	local camera = workspace.CurrentCamera
	if lastPhase ~= "Play" or not player:GetAttribute("InBooBash") or not camera or busy() then
		return
	end
	local beat = Plan.BeatAt(gameTime())
	if not beat then
		return
	end
	local ray = if touch then camera:ScreenPointToRay(input.Position.X, input.Position.Y) else camera:ViewportPointToRay(UserInputService:GetMouseLocation().X, UserInputService:GetMouseLocation().Y)
	if ray.Direction.Z < 0.05 then
		return -- looking away from the manor
	end
	-- where the ray meets the front wall
	local wall = center().Z + Plan.Front - 3
	local at = ray.Origin + ray.Direction * ((wall - ray.Origin.Z) / ray.Direction.Z) - center()
	local best, bestD = nil, AIM
	for window in Plan.Pops(seed(), beat) do
		local w = Plan.Windows[window]
		local d = math.max(math.abs(at.X - w.X) / (Plan.WindowSize.X / 2), math.abs(at.Y - w.Y) / (Plan.WindowSize.Y / 2))
		if d < bestD and not hitAt[beat * 100 + window] then
			best, bestD = window, d
		end
	end
	if not best then
		return
	end
	hitAt[beat * 100 + best] = Theme.Now()
	local kind = Plan.Pops(seed(), beat)[best]
	Theme.PlaySound(if kind == "Pumpkin" then "PumpkinSplat" elseif kind == "Gold" then "WinRare" else "GhostHit", 0.7)
	if kind == "Pumpkin" and (ctx.Juice == nil or ctx.Juice.GetQuality() > 0) then
		ctx.Effects.Shake(0.4, 0.3)
	end
	ctx.Fire("BooHit", beat, best)
end

----------------------------------------------------------------------
-- HUD
----------------------------------------------------------------------
local function refresh()
	local phase = state:GetAttribute("Phase") or "Idle"
	if phase ~= lastPhase then
		lastPhase = phase
		if phase == "Play" then
			table.clear(hitAt)
			lastBeat = 0
		end
	end
	if player:GetAttribute("Zone") ~= C.ZoneId then
		chip.Set(nil)
		card.Hide()
		waypoint:SetTarget(nil)
		beamChoice = nil
		return
	end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local at = if root then root.Position - center() else Vector3.new(9999, 0, 0)
	local here = Plan.OnPlaza(at)
	local near = (at - Plan.Plaza).Magnitude < JOIN_DISTANCE
	local left = math.max(0, (tonumber(state:GetAttribute("EndsAt")) or 0) - Theme.Now())
	local rest = (tonumber(state:GetAttribute("ReadyAt")) or 0) - Theme.Now()

	if phase == "Play" then
		chip.Set("👻 Ghost Bash: " .. Theme.Time(math.ceil(left)))
		if player:GetAttribute("InBooBash") then
			card.Show({ Title = ("👻 %d POINTS"):format(tonumber(player:GetAttribute("BooScore")) or 0), Text = "Tap the ghosts, not the pumpkins!", Color = GREEN, Left = left / Plan.Length })
		elseif near then
			card.Show({ Title = "👻 GHOST BASH!", Text = "Run to the purple plaza, you can still join!", Color = ORANGE, Left = left / Plan.Length })
		else
			card.Hide()
		end
	elseif phase == "Warn" then
		chip.Set("👻 Ghosts in " .. Theme.Time(math.ceil(left)))
		if near then
			card.Show({ Title = ("👻 GHOSTS IN %d"):format(math.ceil(left)), Text = if here then "Look at the windows and tap the ghosts!" else "Get on the purple plaza!", Color = VIOLET, Left = left / C.WarnSeconds })
		else
			card.Hide()
		end
		if here and math.ceil(left) ~= lastTick then
			lastTick = math.ceil(left)
			Theme.PlaySound("Tick", 0.5)
		end
	else
		chip.Set(if rest > 0 then "👻 Ghosts are back in " .. Theme.Time(math.ceil(rest)) else "👻 Ghost Bash: step on the purple plaza!")
		if near and not (rest > 0) then
			card.Show({ Title = "👻 GHOST BASH", Text = "Step on the purple plaza to start!", Color = VIOLET })
		elseif here then
			card.Show({ Title = "👻 NEXT GAME " .. Theme.Time(math.ceil(rest)), Text = "The ghosts are resting", Color = WHITE })
		else
			card.Hide()
		end
	end
	local beam = beamChoice
	if beam == nil then
		beam = near and not (phase == "Idle" and rest > 0)
	end
	waypoint:SetTarget(if beam and not here then center() + Plan.Plaza + Vector3.new(0, 3, 0) else nil, "👻 PLAY HERE")
end

function BooBash.Init(c: any)
	ctx = c
	if not C.Enabled then
		return
	end
	waypoint = Waypoint.new(VIOLET)
	card = MiniGameHud.Card(ctx, "BooBashCard")
	chip = MiniGameHud.Chip(ctx, "BooBashChip", VIOLET, 8, function()
		beamChoice = if beamChoice == nil then true else not beamChoice
	end)
	task.spawn(function()
		state = ReplicatedStorage:WaitForChild("BooBashState") :: Configuration
		state:GetAttributeChangedSignal("Phase"):Connect(refresh)
		player:GetAttributeChangedSignal("BooScore"):Connect(refresh)
		UserInputService.InputBegan:Connect(onInput)
		RunService.RenderStepped:Connect(draw)
		while true do
			refresh()
			task.wait(0.1)
		end
	end)
end

return BooBash
