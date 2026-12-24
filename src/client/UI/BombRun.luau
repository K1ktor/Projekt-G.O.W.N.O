-- BombRun: what players see and hear of the bomb run on The Underburn (server: BombRunService).
-- * the fire jets: drawn from Plan.Gap and server time. Green plate = safe, orange = fire comes here next, red = fire
-- * card with the fuse and what to do, beam to the forge / vault, chip with the bombs the vault still needs
-- * explosions at the vault and on burnt players (remote BombBoom)
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Plan = require(Shared:WaitForChild("BombRunPlan"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Theme = require(script.Parent.Theme)
local Waypoint = require(script.Parent.Waypoint)
local MiniGameHud = require(script.Parent.MiniGameHud)

local BombRun = {}

local C = Config.BombRun
local player = Players.LocalPlayer
local GREEN = Color3.fromRGB(60, 220, 110)
local ORANGE = Color3.fromRGB(255, 160, 50)
local RED = Color3.fromRGB(255, 50, 30)
local YELLOW = Color3.fromRGB(255, 214, 80)
local DRAW_DISTANCE = 350
local HEAR_DISTANCE = 260
local JOIN_DISTANCE = 90 -- this close to the forge the card and the beam come up by themselves
local FLAME_HEIGHT = 15

local ctx: any
local state: Configuration
local chip: any
local card: any
local waypoint: any
local beamChoice: boolean? = nil -- set by tapping the chip; nil = automatic
local lastTick = 0

type Jet = { Plate: BasePart, Row: number, Slot: number, Flames: { BasePart }, Fire: ParticleEmitter, Up: number, Look: string }
local jets: { Jet } = {}
local jetFolder: Folder? = nil

local function center(): Vector3
	return state:GetAttribute("Center") or Vector3.zero
end

local function distance(at: Vector3): number
	local camera = workspace.CurrentCamera
	return if camera then (camera.CFrame.Position - at).Magnitude else math.huge
end

----------------------------------------------------------------------
-- Fire
----------------------------------------------------------------------
local function buildJets(): boolean
	if jetFolder and #jets > 0 and jets[1].Plate.Parent then
		return true
	end
	if jetFolder then
		jetFolder:Destroy()
	end
	jets = {}
	local map = workspace:FindFirstChild("Map")
	local path = map and map:FindFirstChild("BombPath", true)
	if not path then
		return false
	end
	local folder = Instance.new("Folder")
	folder.Name = "BombRunFire"
	for row in Plan.Rows do
		for slot = 1, Plan.Slots do
			local plate = path:FindFirstChild(("FirePlate_%d_%d"):format(row, slot))
			if not plate or not plate:IsA("BasePart") then
				continue
			end
			local flames = {}
			for k = -1, 1 do
				local f = Instance.new("Part")
				f.Name = "Flame"
				f.Anchored = true
				f.CanCollide = false
				f.CanTouch = false
				f.CanQuery = false
				f.CastShadow = false
				f.Material = Enum.Material.Neon
				f.Color = if k == 0 then YELLOW else ORANGE
				f.Transparency = 1
				f.Size = Vector3.new(6, 1, 5)
				f.CFrame = plate.CFrame * CFrame.new(k * 5.6, 0, 0)
				local mesh = Instance.new("SpecialMesh")
				mesh.MeshType = Enum.MeshType.Sphere
				mesh.Parent = f
				f.Parent = folder
				table.insert(flames, f)
			end
			local e = Instance.new("ParticleEmitter")
			e.Enabled = false
			e.Rate = 30
			e.Lifetime = NumberRange.new(0.4, 0.7)
			e.Speed = NumberRange.new(18, 26)
			e.SpreadAngle = Vector2.new(8, 8)
			e.LightEmission = 0.9
			e.Color = ColorSequence.new(YELLOW, RED)
			e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 4), NumberSequenceKeypoint.new(1, 0.5) })
			e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
			e.Parent = plate
			table.insert(jets, { Plate = plate, Row = row, Slot = slot, Flames = flames, Fire = e, Up = 0, Look = "" })
		end
	end
	folder.Parent = workspace
	jetFolder = folder
	return #jets > 0
end

local asleep = true
local function moveFire(dt: number)
	if distance(center() + Vector3.new(0, 0, 80)) > DRAW_DISTANCE then
		if not asleep then
			asleep = true
			for _, j in jets do
				j.Fire.Enabled = false
			end
		end
		return
	end
	if not buildJets() then
		return
	end
	asleep = false
	local t = Theme.Now()
	local _, into = Plan.Beat(t)
	local weak = ctx.Juice ~= nil and ctx.Juice.GetQuality() == 0
	for _, j in jets do
		local on, nextOn = Plan.Burning(j.Row, j.Slot, t)
		local warn = not on and nextOn and into > C.Beat - C.Warn
		local look = if on then "fire" elseif warn then "warn" else "safe"
		if look ~= j.Look then
			j.Look = look
			j.Plate.Color = if on then RED elseif warn then ORANGE else GREEN
		end
		j.Fire.Enabled = on and not weak
		j.Up += ((if on then 1 else 0) - j.Up) * (1 - math.exp(-dt * 16))
		for k, f in j.Flames do
			if j.Up < 0.03 then
				f.Transparency = 1
			else
				local h = FLAME_HEIGHT * j.Up * (0.8 + 0.2 * math.sin(t * 17 + k * 2 + j.Slot))
				f.Transparency = 0.25
				f.Size = Vector3.new(6, h, 5)
				f.CFrame = j.Plate.CFrame * CFrame.new((k - 2) * 5.6, h * 0.42, 0)
			end
		end
	end
end

local function onBoom(at: any, kind: any)
	if typeof(at) ~= "Vector3" or distance(at) > HEAR_DISTANCE then
		return
	end
	Theme.PlaySound(if kind == "Burst" then "VaultBurst" else "BombBoom", if kind == "Oops" then 0.6 else 0.9)
	if ctx.Juice and ctx.Juice.GetQuality() == 0 then
		return
	end
	ctx.Effects.Shake(if kind == "Burst" then 1.2 else 0.5, if kind == "Burst" then 1 else 0.4)
	local size = if kind == "Burst" then 60 elseif kind == "Vault" then 34 else 20
	for i, color in { ORANGE, YELLOW } do
		local p = Instance.new("Part")
		p.Shape = Enum.PartType.Ball
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.CastShadow = false
		p.Material = Enum.Material.Neon
		p.Color = color
		p.Transparency = 0.15
		p.Size = Vector3.one * 3
		p.CFrame = CFrame.new(at)
		p.Parent = workspace
		Theme.Tween(p, 0.45 + i * 0.1, { Size = Vector3.one * size / i, Transparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		Debris:AddItem(p, 0.8)
	end
end

----------------------------------------------------------------------
-- HUD
----------------------------------------------------------------------
local function refresh()
	if player:GetAttribute("Zone") ~= C.ZoneId then
		chip.Set(nil)
		card.Hide()
		waypoint:SetTarget(nil)
		beamChoice = nil
		return
	end
	local phase = state:GetAttribute("Phase") or "Sealed"
	local fuse = tonumber(player:GetAttribute("CarryingBomb"))
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local near = root ~= nil and (root.Position - (center() + Plan.Forge)).Magnitude < JOIN_DISTANCE
	local health = tonumber(state:GetAttribute("Health")) or 0
	local left = (tonumber(state:GetAttribute("EndsAt")) or 0) - Theme.Now()

	if phase == "Open" then
		chip.Set("🏦 Vault open! Closes in " .. Theme.Time(math.max(0, math.ceil(left))))
	else
		chip.Set(("💣 Vault: %d more bomb%s"):format(health, if health == 1 then "" else "s"))
	end

	local target, label = nil, ""
	if fuse then
		local s = math.max(0, fuse - Theme.Now())
		target, label = center() + Plan.Vault + Vector3.new(0, 12, -8), "🏦 VAULT"
		card.Show({ Title = ("💣 %d"):format(math.ceil(s)), Text = "🏃 Run to the vault! Green plates = safe", Color = if s < 5 then RED else ORANGE, Left = s / C.Fuse })
		-- the fuse ticks, faster at the end
		local beat = math.ceil(s * (if s < 5 then 3 else 1))
		if beat ~= lastTick then
			lastTick = beat
			Theme.PlaySound("Tick", 0.5, if s < 5 then 1.5 else 1.1)
		end
	elseif phase == "Sealed" and near then
		target, label = center() + Plan.Forge + Vector3.new(0, 8, 0), "💣 TAKE A BOMB"
		card.Show({ Title = "💣 TAKE A BOMB!", Text = ("%d more to blow the vault open"):format(health), Color = ORANGE })
	else
		card.Hide()
		if phase == "Sealed" then
			target, label = center() + Plan.Forge + Vector3.new(0, 8, 0), "💣 BOMBS"
		end
	end
	local beam = beamChoice
	if beam == nil then
		beam = fuse ~= nil or near
	end
	waypoint:SetTarget(if beam then target else nil, label)
end

function BombRun.Init(c: any)
	ctx = c
	if not C.Enabled then
		return
	end
	waypoint = Waypoint.new(ORANGE)
	card = MiniGameHud.Card(ctx, "BombRunCard")
	chip = MiniGameHud.Chip(ctx, "BombRunChip", ORANGE, 8, function()
		beamChoice = if beamChoice == nil then true else not beamChoice
	end)
	task.spawn(function()
		state = ReplicatedStorage:WaitForChild("BombRunState") :: Configuration
		Remotes.Event("BombBoom").OnClientEvent:Connect(onBoom)
		player:GetAttributeChangedSignal("CarryingBomb"):Connect(refresh)
		RunService.RenderStepped:Connect(moveFire)
		while true do
			refresh()
			task.wait(0.1)
		end
	end)
end

return BombRun
