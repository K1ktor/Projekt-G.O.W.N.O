-- StarHop: what players see and hear on Cheese Moon (server: StarHopService).
-- * low gravity for your own character while you are on foot on the island: a force that carries most of its weight
-- * the bounce of the hop pads (your own body is simulated here, so there is no lag)
-- * the stars: big ones while you play, small ones to show what waits; card with stars and time, beam, HUD chip
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Plan = require(Shared:WaitForChild("StarHopPlan"))
local Theme = require(script.Parent.Theme)
local Waypoint = require(script.Parent.Waypoint)
local MiniGameHud = require(script.Parent.MiniGameHud)

local StarHop = {}

local C = Config.StarHop
local player = Players.LocalPlayer
local GOLD = Color3.fromRGB(255, 215, 80)
local GREEN = Color3.fromRGB(90, 230, 110)
local RED = Color3.fromRGB(255, 80, 70)
local WHITE = Color3.new(1, 1, 1)
local DRAW_DISTANCE = 320
local JOIN_DISTANCE = 120

local ctx: any
local state: Configuration
local chip: any
local card: any
local waypoint: any
local beamChoice: boolean? = nil -- set by tapping the chip; nil = automatic
local lastMask = ""
local lastTick = 0
local bouncedAt = 0
local lift: { Force: VectorForce, Attachment: Attachment, Root: BasePart, Mass: number, MassAt: number }? = nil

local function center(): Vector3
	return state:GetAttribute("Center") or Vector3.zero
end

local function body(): (Model?, Humanoid?, BasePart?)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if char and hum and hum.Health > 0 and root and root:IsA("BasePart") then
		return char, hum, root
	end
	return nil, nil, nil
end

----------------------------------------------------------------------
-- Low gravity and bounces
----------------------------------------------------------------------
local function dropLift()
	if lift then
		lift.Force:Destroy()
		lift.Attachment:Destroy()
		lift = nil
	end
end

local function moveBody()
	local char, hum, root = body()
	if not char or not hum or not root or player:GetAttribute("Zone") ~= C.ZoneId or hum.SeatPart or root.Anchored or player:GetAttribute("InDomainClash") then
		dropLift()
		return
	end
	local l = lift
	if l and (l.Root ~= root or not l.Force.Parent) then
		dropLift()
		l = nil
	end
	if not l then
		local a = Instance.new("Attachment")
		a.Name = "MoonLift"
		a.Parent = root
		local f = Instance.new("VectorForce")
		f.Name = "MoonLift"
		f.ApplyAtCenterOfMass = true
		f.RelativeTo = Enum.ActuatorRelativeTo.World
		f.Attachment0 = a
		f.Force = Vector3.zero
		f.Parent = root
		l = { Force = f, Attachment = a, Root = root, Mass = 0, MassAt = 0 }
		lift = l
	end
	local body = l :: any
	if os.clock() - body.MassAt > 0.5 then -- weapons and things on the back change the weight
		body.MassAt = os.clock()
		body.Mass = root.AssemblyMass
		body.Force.Force = Vector3.new(0, body.Mass * workspace.Gravity * (1 - C.Gravity), 0)
	end

	local at = root.Position - center()
	if os.clock() - bouncedAt > 0.4 and root.AssemblyLinearVelocity.Y < 12 and Plan.PadAt(at) and not char:GetAttribute("Knocked") and not player:GetAttribute("CarryingInfluencer") and not player:GetAttribute("CarryingSwellCrate") then
		bouncedAt = os.clock()
		hum:ChangeState(Enum.HumanoidStateType.Freefall)
		local v = root.AssemblyLinearVelocity
		root.AssemblyLinearVelocity = Vector3.new(v.X, C.PadSpeed, v.Z)
		Theme.PlaySound("ToyBoing", 0.6, 0.8)
	end
end

----------------------------------------------------------------------
-- Stars
----------------------------------------------------------------------
local folder: Folder? = nil
local stars: { { Parts: { BasePart }, Size: number, Shown: boolean } } = {}

local function buildStars()
	local f = Instance.new("Folder")
	f.Name = "HopStars"
	for i in Plan.Stars do
		local parts = {}
		for k = 0, 2 do -- three crossed bars = a star with six points
			local p = Instance.new("Part")
			p.Name = "HopStar"
			p.Anchored = true
			p.CanCollide = false
			p.CanTouch = false
			p.CanQuery = false
			p.CastShadow = false
			p.Material = Enum.Material.Neon
			p.Color = if i > 18 then Color3.fromRGB(110, 230, 255) else GOLD
			p.Parent = f
			table.insert(parts, p)
		end
		table.insert(stars, { Parts = parts, Size = 0, Shown = true })
	end
	f.Parent = workspace
	folder = f
end

local function drawStars(dt: number)
	local camera = workspace.CurrentCamera
	local near = camera ~= nil and (camera.CFrame.Position - center() - Plan.Middle).Magnitude < DRAW_DISTANCE
	if not near then
		if folder then
			folder:Destroy()
			folder = nil
			stars = {}
		end
		return
	end
	if not folder then
		buildStars()
	end
	local mask = tostring(player:GetAttribute("StarHopMask") or "")
	local playing = player:GetAttribute("InStarHop") ~= nil
	local t = Theme.Now()
	for i, s in stars do
		local want = if string.sub(mask, i, i) == "1" then 0 elseif playing then 1 else 0.5
		s.Size += (want - s.Size) * (1 - math.exp(-dt * 10))
		if s.Size < 0.03 then
			if s.Shown then
				s.Shown = false
				for _, p in s.Parts do
					p.Transparency = 1
				end
			end
			continue
		end
		local cf = CFrame.new(center() + Plan.Stars[i] + Vector3.new(0, math.sin(t * 2 + i) * 0.5, 0)) * CFrame.Angles(0, t * 1.5 + i, 0)
		for k, p in s.Parts do
			if not s.Shown then
				p.Transparency = 0
			end
			p.Size = Vector3.new(1.3, 6.4, 1.3) * s.Size
			p.CFrame = cf * CFrame.Angles(0, 0, math.rad(k * 60))
		end
		s.Shown = true
	end
end

----------------------------------------------------------------------
-- HUD
----------------------------------------------------------------------
local function taken(): number
	local _, n = string.gsub(tostring(player:GetAttribute("StarHopMask") or ""), "1", "")
	return n
end

local function refresh()
	if player:GetAttribute("Zone") ~= C.ZoneId then
		chip.Set(nil)
		card.Hide()
		waypoint:SetTarget(nil)
		beamChoice = nil
		return
	end
	local _, _, root = body()
	local at = if root then root.Position - center() else Vector3.new(9999, 0, 0)
	local near = (at - Plan.Start).Magnitude < JOIN_DISTANCE
	local endsAt = tonumber(player:GetAttribute("InStarHop"))
	local rest = (tonumber(player:GetAttribute("StarHopReadyAt")) or 0) - Theme.Now()

	if endsAt then
		local left = math.max(0, endsAt - Theme.Now())
		chip.Set("⭐ Star Hop: " .. Theme.Time(math.ceil(left)))
		card.Show({ Title = ("⭐ %d/%d"):format(taken(), #Plan.Stars), Text = "Bounce from pad to pad through the stars!", Color = if left < 8 then RED else GOLD, Left = left / C.Seconds })
		if left < 8 and math.ceil(left) ~= lastTick then
			lastTick = math.ceil(left)
			Theme.PlaySound("Tick", 0.5, 1.4)
		end
	elseif rest > 0 then
		chip.Set("⭐ Hop again in " .. Theme.Time(math.ceil(rest)))
		if Plan.OnStart(at) then
			card.Show({ Title = "⭐ AGAIN IN " .. Theme.Time(math.ceil(rest)), Text = "Catch your breath, the pads still work", Color = WHITE })
		else
			card.Hide()
		end
	else
		chip.Set("⭐ Star Hop: step on START!")
		if near then
			card.Show({ Title = "⭐ STAR HOP", Text = "Step on START and grab the stars!", Color = GREEN })
		else
			card.Hide()
		end
	end
	local beam = beamChoice
	if beam == nil then
		beam = near and rest <= 0
	end
	waypoint:SetTarget(if beam and not endsAt then center() + Plan.Start + Vector3.new(0, 3, 0) else nil, "⭐ START")
end

local function onMask()
	local mask = tostring(player:GetAttribute("StarHopMask") or "")
	local n = taken()
	if n > 0 and mask ~= lastMask then
		Theme.PlaySound("StarGrab", 0.7, 0.9 + n * 0.03)
	end
	lastMask = mask
	refresh()
end

function StarHop.Init(c: any)
	ctx = c
	if not C.Enabled then
		return
	end
	waypoint = Waypoint.new(GOLD)
	card = MiniGameHud.Card(ctx, "StarHopCard")
	chip = MiniGameHud.Chip(ctx, "StarHopChip", GOLD, 8, function()
		beamChoice = if beamChoice == nil then true else not beamChoice
	end)
	task.spawn(function()
		state = ReplicatedStorage:WaitForChild("StarHopState") :: Configuration
		player:GetAttributeChangedSignal("StarHopMask"):Connect(onMask)
		player:GetAttributeChangedSignal("InStarHop"):Connect(refresh)
		RunService.Heartbeat:Connect(moveBody)
		RunService.RenderStepped:Connect(drawStars)
		while true do
			refresh()
			task.wait(0.1)
		end
	end)
end

return StarHop
