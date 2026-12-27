-- CloudClimb: client side of the Cloud Climb (server: CloudClimbService, course: Shared/CloudClimbPlan).
-- * builds the vanishing clouds. They are local: only your own steps make them vanish, so nothing waits
--   for the server and other players can't ruin your jump
-- * keeps your speed and jump at Config.CloudClimb while you climb and gives the normal ones back after it
-- * signs over the dock and the chest, HUD chips in the StatusRow: stage, time and falls + LEAVE while
--   climbing, "chest ready" on the island (tap = beam to the dock)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Plan = require(Shared:WaitForChild("CloudClimbPlan"))
local Theme = require(script.Parent.Theme)
local Waypoint = require(script.Parent.Waypoint)
local WorldText = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("WorldText"))

local CloudClimb = {}

local player = Players.LocalPlayer
local C = Config.CloudClimb
local WHITE = Color3.fromRGB(255, 255, 255)
local GOLD = Color3.fromRGB(255, 200, 60)
local RED = Color3.fromRGB(255, 80, 80)
local GLASS_BG = Color3.fromRGB(11, 14, 24)
local THICK = 1
local BLINK_WARN = 0.5 -- s of flicker before a blinking cloud goes
local ACTIVE_DIST = 400 -- studs from the course: further away nothing is animated

type Part = { Part: BasePart, Offset: CFrame }
type Cloud = {
	Def: any,
	Color: Color3,
	Disc: BasePart,
	Parts: { Part },
	Home: CFrame,
	SteppedAt: number?, -- Puff: when you stepped on it
	GoneAt: number?, -- Puff: when it vanished
	Shown: number, -- 0..1 what is drawn now
}

local ctx: any
local origin: CFrame
local middle: Vector3
local clouds: { Cloud } = {}
local byDisc: { [BasePart]: Cloud } = {}
local overlap = OverlapParams.new()
local waypoint: any
local beamOn = false
local infoChip: TextButton
local infoLabel: TextLabel
local leaveChip: TextButton
local signs: { TextLabel } = {}

local function parts(): (Humanoid?, BasePart?)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if hum and hum.Health > 0 and root and root:IsA("BasePart") then
		return hum, root
	end
	return nil, nil
end

----------------------------------------------------------------------
-- Clouds
----------------------------------------------------------------------
local function buildCloud(def: any, parent: Instance)
	local color = if def.Kind == "Rest" then GOLD else C.Stages[def.Stage].Color
	local home = CFrame.new(Plan.World(origin, def.Pos))
	local list: { Part } = {}
	local function add(size: Vector3, offset: CFrame, c: Color3, shape: Enum.PartType, mat: Enum.Material): BasePart
		local p = Instance.new("Part")
		p.Name = "Cloud"
		p.Shape = shape
		p.Size = size
		p.Color = c
		p.Material = mat
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.CFrame = home * offset
		p.Parent = parent
		table.insert(list, { Part = p, Offset = offset })
		return p
	end
	local lay = CFrame.Angles(0, 0, math.pi / 2)
	local r = def.R
	local disc = add(Vector3.new(THICK, r * 2, r * 2), CFrame.new(0, -THICK / 2, 0) * lay, WHITE:Lerp(color, 0.25), Enum.PartType.Cylinder, Enum.Material.SmoothPlastic)
	disc.CanCollide = true
	disc.CanQuery = true
	disc.CastShadow = true
	-- glowing rim: tells the kind and, from above, how far the edge is
	add(Vector3.new(0.4, r * 2 + 0.6, r * 2 + 0.6), CFrame.new(0, -0.5, 0) * lay, color, Enum.PartType.Cylinder, Enum.Material.Neon)
	for i = 1, 4 do
		local a = i / 4 * math.pi * 2 + def.Pos.X
		local d = r * (0.9 + 0.2 * (i % 2))
		add(Vector3.one * d, CFrame.new(math.cos(a) * r * 0.5, -0.7 - d / 2, math.sin(a) * r * 0.5), WHITE:Lerp(color, 0.1 * (i % 2)), Enum.PartType.Ball, Enum.Material.SmoothPlastic)
	end
	local cloud: Cloud = { Def = def, Color = color, Disc = disc, Parts = list, Home = home, SteppedAt = nil, GoneAt = nil, Shown = 1 }
	table.insert(clouds, cloud)
	byDisc[disc] = cloud
end

local function show(cloud: Cloud, amount: number)
	if math.abs(amount - cloud.Shown) < 0.02 and amount ~= 0 and amount ~= 1 or amount == cloud.Shown then
		return
	end
	cloud.Shown = amount
	for _, p in cloud.Parts do
		p.Part.Transparency = 1 - amount
	end
end

local function setSolid(cloud: Cloud, solid: boolean)
	if cloud.Disc.CanCollide ~= solid then
		cloud.Disc.CanCollide = solid
	end
end

local function place(cloud: Cloud, cf: CFrame)
	for _, p in cloud.Parts do
		p.Part.CFrame = cf * p.Offset
	end
end

local function reset(cloud: Cloud)
	if cloud.SteppedAt then
		cloud.SteppedAt, cloud.GoneAt = nil, nil
		cloud.Parts[2].Part.Color = cloud.Color
		place(cloud, cloud.Home)
		setSolid(cloud, true)
		show(cloud, 1)
	end
end

local function drawPuff(cloud: Cloud, t: number)
	local stepped = cloud.SteppedAt
	if not stepped then
		return
	end
	local gone = cloud.GoneAt
	if gone then
		local since = t - gone
		if since > C.BackSeconds then
			reset(cloud)
		else
			show(cloud, math.max(0, 0.6 - since * 3))
			if since < 0.25 then
				place(cloud, cloud.Home * CFrame.new(0, -since * 14, 0))
			end
		end
		return
	end
	local k = (t - stepped) / C.Stages[cloud.Def.Stage].Life
	if k >= 1 then
		cloud.GoneAt = t
		setSolid(cloud, false)
		Theme.PlaySound("Whoosh", 0.3, 1.5)
		return
	end
	-- only the looks shake: the disc you stand on stays put
	local shake = k * k * 0.35
	for i = 2, #cloud.Parts do
		local p = cloud.Parts[i]
		p.Part.CFrame = cloud.Home * CFrame.new(math.sin(t * 47 + i) * shake, 0, math.cos(t * 53 + i) * shake) * p.Offset
	end
	cloud.Parts[2].Part.Color = cloud.Color:Lerp(RED, k)
	show(cloud, 1 - k * 0.4)
end

local function drawBlink(cloud: Cloud)
	local on, left = Plan.Blink(cloud.Def, Theme.Now())
	setSolid(cloud, on)
	if not on then
		-- a hint of where it comes back
		show(cloud, if left < 0.4 then 0.35 else 0.1)
	elseif left < BLINK_WARN then
		show(cloud, if left * 8 % 1 < 0.5 then 0.45 else 0.8)
	else
		show(cloud, 1)
	end
end

-- the clouds under your feet (a box, not a ray: people land with half a foot on the edge)
local function stepOn(hum: Humanoid, root: BasePart, t: number)
	if hum.FloorMaterial == Enum.Material.Air then
		return
	end
	local down = root.Size.Y / 2 + (if hum.RigType == Enum.HumanoidRigType.R6 then 2 else hum.HipHeight)
	local at = CFrame.new(root.Position - Vector3.new(0, down, 0)) * root.CFrame.Rotation
	for _, p in workspace:GetPartBoundsInBox(at, Vector3.new(2, 1.2, 1.2), overlap) do
		local cloud = byDisc[p :: BasePart]
		if cloud and cloud.Def.Kind == "Puff" and not cloud.SteppedAt then
			cloud.SteppedAt = t
			Theme.PlaySound("Tick", 0.4, 1 + cloud.Def.Stage * 0.15)
		end
	end
end

----------------------------------------------------------------------
-- Signs + HUD
----------------------------------------------------------------------
local function chestText(): (string, boolean)
	local left = (tonumber(player:GetAttribute("CloudChestReadyAt")) or 0) - Theme.Now()
	if left > 0 then
		return "Chest fills up in " .. Theme.Time(math.ceil(left)), false
	end
	return "CHEST READY!", true
end

-- `how` = one more line at the bottom: what to do here
local function buildSign(pos: Vector3, title: string, parent: Instance, how: string?)
	local anchor = Instance.new("Part")
	anchor.Name = "CloudClimbSign"
	anchor.Transparency = 1
	anchor.Size = Vector3.one
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Position = Plan.World(origin, pos)
	anchor.Parent = parent
	local bb = Theme.new("BillboardGui", {
		Name = "CloudClimbSign",
		Adornee = anchor,
		Size = UDim2.new(22, 0, if how then 9.5 else 7, 0),
		LightInfluence = 0,
		MaxDistance = 180,
		ResetOnSpawn = false,
		Parent = player:WaitForChild("PlayerGui"),
	})
	WorldText.Label(bb, WorldText.Priority.Event)
	Theme.Label({ Text = title, TextScaled = true, TextColor3 = GOLD, TextStrokeTransparency = 0, Size = UDim2.fromScale(1, if how then 0.42 else 0.55), Parent = bb })
	if how then
		Theme.Label({ Text = how, TextScaled = true, TextStrokeTransparency = 0, Position = UDim2.fromScale(0, 0.43), Size = UDim2.fromScale(1, 0.27), Parent = bb })
	end
	table.insert(signs, Theme.Label({ Text = "", TextScaled = true, TextStrokeTransparency = 0, Position = UDim2.fromScale(0, if how then 0.72 else 0.58), Size = UDim2.fromScale(1, if how then 0.27 else 0.36), Parent = bb }))
end

local function buildChip(name: string, color: Color3, order: number, onTap: () -> ()): (TextButton, TextLabel)
	local b: TextButton = Theme.new("TextButton", {
		Name = name,
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = GLASS_BG,
		BackgroundTransparency = 0.22,
		Size = UDim2.fromOffset(0, 26),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = order,
		Visible = false,
		Parent = ctx.HudTop:WaitForChild("StatusRow"),
	})
	Theme.new("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10), Parent = b })
	Theme.Corner(b, 13)
	Theme.Stroke(b, color, 1, 0.2)
	local label = Theme.Label({
		Text = "",
		Font = Theme.FontBody,
		TextSize = 13,
		TextStrokeTransparency = 0.85,
		TextWrapped = false,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 26),
		Parent = b,
	})
	b.Activated:Connect(function()
		Theme.PlaySound("Click", 0.4)
		onTap()
	end)
	return b, label
end

local function refresh()
	local text, ready = chestText()
	for _, l in signs do
		l.Text = text
		l.TextColor3 = if ready then Color3.fromRGB(120, 255, 150) else WHITE
	end
	local stage = tonumber(player:GetAttribute("InCloudClimb"))
	leaveChip.Visible = stage ~= nil
	infoChip.Visible = stage ~= nil or player:GetAttribute("Zone") == "cloud"
	if not infoChip.Visible then
		beamOn = false
	end
	if stage then
		beamOn = false
		if stage > Plan.StageCount then
			infoLabel.Text = "☁️ TOP!  " .. text
		else
			local since = Theme.Now() - (tonumber(player:GetAttribute("CloudClimbStartAt")) or Theme.Now())
			infoLabel.Text = ("☁️ STAGE %d/%d %s   ⏱ %s   💥 %d"):format(
				stage, Plan.StageCount, C.Stages[stage].Name, Theme.Time(math.max(0, math.floor(since))), tonumber(player:GetAttribute("CloudClimbFalls")) or 0)
		end
	else
		infoLabel.Text = "☁️ Cloud Climb: " .. text
	end
	waypoint:SetTarget(if beamOn then Plan.World(origin, Vector3.new(0, 3, -20)) else nil, "☁️ CLOUD CLIMB")
end

----------------------------------------------------------------------
-- Run
----------------------------------------------------------------------
local function onStage()
	local stage = tonumber(player:GetAttribute("InCloudClimb"))
	if stage and stage > Plan.StageCount then
		Theme.PlaySound("WinEpic", 0.6)
	elseif stage and stage > 1 then
		Theme.PlaySound("WinRare", 0.5)
	elseif not stage then
		local hum = parts()
		if hum then
			hum.WalkSpeed = tonumber(player:GetAttribute("CloudClimbWalk")) or hum.WalkSpeed
			hum.JumpPower = tonumber(player:GetAttribute("CloudClimbJump")) or hum.JumpPower
		end
	end
	refresh()
end

local function onFalls()
	if (tonumber(player:GetAttribute("CloudClimbFalls")) or 0) > 0 then
		Theme.PlaySound("Robbed", 0.5)
	end
	for _, cloud in clouds do
		reset(cloud)
	end
end

local function step()
	local hum, root = parts()
	local climbing = player:GetAttribute("InCloudClimb") ~= nil
	if climbing and hum then
		hum.UseJumpPower = true
		hum.WalkSpeed = C.WalkSpeed
		hum.JumpPower = C.JumpPower
	end
	local camera = workspace.CurrentCamera
	if not camera or (camera.CFrame.Position - middle).Magnitude > ACTIVE_DIST then
		return
	end
	local t = os.clock()
	if climbing and hum and root then
		stepOn(hum, root, t)
	end
	for _, cloud in clouds do
		if cloud.Def.Kind == "Puff" then
			drawPuff(cloud, t)
		elseif cloud.Def.Kind == "Blink" then
			drawBlink(cloud)
		end
	end
end

local function start()
	-- the island's real place comes from the server; the course follows it
	local zones = workspace:WaitForChild("Map"):WaitForChild("Zones")
	local zone = zones:WaitForChild("cloud")
	while typeof(zone:GetAttribute("Center")) ~= "Vector3" or not zone:GetAttribute("HalfX") do
		task.wait(0.2)
	end
	origin = Plan.Origin(zone:GetAttribute("Center"), zone:GetAttribute("HalfX"))
	local top = Plan.Pads[Plan.StageCount + 1].Pos
	middle = Plan.World(origin, Vector3.new(0, top.Y / 2, top.Z))

	local folder = Instance.new("Folder")
	folder.Name = "CloudClimbClouds"
	folder.Parent = workspace
	overlap.FilterType = Enum.RaycastFilterType.Include
	overlap.FilterDescendantsInstances = { folder }
	for _, def in Plan.Clouds do
		buildCloud(def, folder)
	end
	buildSign(Vector3.new(0, Plan.DockTop + 17.5, Plan.DockFrom + 2), "☁️ CLOUD CLIMB", folder, "JUMP UP THE CLOUDS TO THE CHEST!")
	buildSign(top + Vector3.new(0, 12, 0), "🎁 " .. string.upper(Config.Crates[C.Reward].Name), folder)

	waypoint = Waypoint.new(GOLD)
	infoChip, infoLabel = buildChip("CloudClimbChip", GOLD, 8, function()
		beamOn = not beamOn and player:GetAttribute("InCloudClimb") == nil
		refresh()
	end)
	local leaveLabel
	leaveChip, leaveLabel = buildChip("CloudClimbLeave", RED, 9, function()
		ctx.Fire("CloudClimbLeave")
	end)
	leaveLabel.Text = "✖ LEAVE"

	player:GetAttributeChangedSignal("InCloudClimb"):Connect(onStage)
	player:GetAttributeChangedSignal("CloudClimbFalls"):Connect(onFalls)
	RunService.PreSimulation:Connect(step)
	while true do
		refresh()
		task.wait(0.25)
	end
end

function CloudClimb.Init(c: any)
	ctx = c
	if C.Enabled then
		task.spawn(start)
	end
end

return CloudClimb
