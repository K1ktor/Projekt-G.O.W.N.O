--!nonstrict
-- Car showroom (dev only, not wired into the shop): builds every generator in ReplicatedStorage.Shared.Models.Cars
-- on one platform, side by side, each with a name label. Wiktor inspects them and decides which stay.
-- Get there: type showroom (or /showroom) in chat, back with back, or in Studio fly the camera to SHOWROOM_ORIGIN.
-- In front of the cars: Domain Clash test arena with two bots to clash solo (see the bottom of this file).
-- Turn off by setting ENABLED = false.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ENABLED = true
local SHOWROOM_ORIGIN = Vector3.new(0, 0, -1800) -- platform top centre; far from every map island
local GAP = 9 -- empty studs between neighbouring cars
local MARGIN = 14
local CATEGORY_ORDER = { sedan = 1, sports = 2, suv = 3, pickup = 4, van = 5, bus = 6, truck = 7, tanker = 8 }

if not ENABLED then
	return
end

-- UI button (src/client/ShowroomButton.client.luau) fires this to teleport there / back
local remote = Instance.new("RemoteEvent")
remote.Name = "ShowroomTeleport"
remote.Parent = ReplicatedStorage

local spawnPos = SHOWROOM_ORIGIN + Vector3.new(0, 0, -40) -- updated once the platform is built
do -- safety floor under the teleport point, in case the platform build below fails
	local f = Instance.new("Part")
	f.Name = "ShowroomSafetyFloor"
	f.Anchored = true
	f.Size = Vector3.new(16, 1, 16)
	f.CFrame = CFrame.new(spawnPos - Vector3.new(0, 0.6, 0))
	f.Color = Color3.fromRGB(40, 40, 46)
	f.Parent = workspace
end
-- teleport: UI button (remote) or chat "showroom" / "back"
local backCF = CFrame.new(0, 8, 30)
local function teleport(player, where)
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hrp then
		return
	end
	if hum and hum.SeatPart then
		hum.Sit = false
		task.wait(0.1)
	end
	if where == "showroom" then
		char:PivotTo(CFrame.lookAt(spawnPos + Vector3.new(0, 4, 0), spawnPos + Vector3.new(0, 4, 10)))
	elseif where == "back" then
		char:PivotTo(backCF)
	end
end
remote.OnServerEvent:Connect(function(player, where)
	if where == "showroom" or where == "back" then
		teleport(player, where)
	end
end)
local function hook(player)
	player.Chatted:Connect(function(m)
		local msg = string.gsub(string.lower(m), "^[/;!]", "")
		teleport(player, msg)
	end)
end
Players.PlayerAdded:Connect(hook)
for _, p in ipairs(Players:GetPlayers()) do
	hook(p)
end

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Models = Shared:WaitForChild("Models")
local ModelSpec = require(Models:WaitForChild("ModelSpec"))
local CarsFolder = Models:WaitForChild("Cars")

local function bounds(spec)
	local minX, maxX, minZ, maxZ, maxY = math.huge, -math.huge, math.huge, -math.huge, 0
	for _, ps in ipairs(spec.parts) do
		local hx, hy, hz = ps.size[1] / 2, ps.size[2] / 2, ps.size[3] / 2
		if ps.r then -- rotated part: use the bounding sphere so nothing is clipped
			local rad = math.sqrt(hx * hx + hy * hy + hz * hz)
			hx, hy, hz = rad, rad, rad
		end
		minX = math.min(minX, ps.p[1] - hx)
		maxX = math.max(maxX, ps.p[1] + hx)
		minZ = math.min(minZ, ps.p[3] - hz)
		maxZ = math.max(maxZ, ps.p[3] + hz)
		maxY = math.max(maxY, ps.p[2] + hy)
	end
	return minX, maxX, minZ, maxZ, maxY
end

local function newPart(parent, name, size, cf, color, material)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function label(parent, adornee, text, sub, offsetY)
	local gui = Instance.new("BillboardGui")
	gui.Name = "NameLabel"
	gui.Adornee = adornee
	gui.Size = UDim2.fromOffset(260, 70)
	gui.StudsOffsetWorldSpace = Vector3.new(0, offsetY, 0)
	gui.MaxDistance = 400
	gui.LightInfluence = 0
	gui.Parent = parent
	local t = Instance.new("TextLabel")
	t.Size = UDim2.new(1, 0, 0.62, 0)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.GothamBlack
	t.TextScaled = true
	t.TextColor3 = Color3.new(1, 1, 1)
	t.TextStrokeTransparency = 0.2
	t.Text = text
	t.Parent = gui
	local s = Instance.new("TextLabel")
	s.Size = UDim2.new(1, 0, 0.38, 0)
	s.Position = UDim2.new(0, 0, 0.62, 0)
	s.BackgroundTransparency = 1
	s.Font = Enum.Font.GothamBold
	s.TextScaled = true
	s.TextColor3 = Color3.fromRGB(255, 214, 90)
	s.TextStrokeTransparency = 0.3
	s.Text = sub
	s.Parent = gui
end

local function floorSign(parent, cf, width, text, number)
	local sign = newPart(parent, "Sign", Vector3.new(width, 0.2, 3), cf, Color3.fromRGB(20, 20, 26))
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Top
	sg.LightInfluence = 0
	sg.PixelsPerStud = 40
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.Parent = sign
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.GothamBlack
	t.TextScaled = true
	t.TextColor3 = Color3.new(1, 1, 1)
	t.Text = if number then string.format("#%d  %s", number, text) else text
	t.Rotation = 180 -- readable for someone standing in front of the cars (on the -Z side)
	t.Parent = sg
end

-- collect generators
local entries = {}
for _, mod in ipairs(CarsFolder:GetChildren()) do
	if mod:IsA("ModuleScript") and mod.Name ~= "CarKit" then
		local ok, gen = pcall(require, mod)
		if ok and type(gen) == "table" and type(gen.build) == "function" and type(gen.samples) == "table" then
			local okSpec, spec = pcall(gen.build, gen.samples[1])
			if okSpec and type(spec) == "table" and spec.parts then
				local info = gen.info or {}
				table.insert(entries, { name = info.name or mod.Name, category = info.category or "zzz", module = mod.Name, spec = spec })
			else
				warn("[Showroom] build failed for " .. mod.Name .. ": " .. tostring(spec))
			end
		else
			warn("[Showroom] bad generator " .. mod.Name .. ": " .. tostring(gen))
		end
	end
end
table.sort(entries, function(a, b)
	local ca, cb = CATEGORY_ORDER[a.category] or 99, CATEGORY_ORDER[b.category] or 99
	if ca ~= cb then
		return ca < cb
	end
	return a.name < b.name
end)

-- layout: one row along +X, every car's front (-Z end) on the same line, facing the visitor walkway at -Z
local totalW, maxLen = 0, 0
for _, e in ipairs(entries) do
	local minX, maxX, minZ, maxZ, maxY = bounds(e.spec)
	e.minX, e.maxX, e.minZ, e.maxZ, e.maxY = minX, maxX, minZ, maxZ, maxY
	totalW += (maxX - minX) + GAP
	maxLen = math.max(maxLen, maxZ - minZ)
end
totalW = math.max(totalW - GAP, 20)

local root = Instance.new("Model")
root.Name = "CarShowroom"
local platW, platD = totalW + 2 * MARGIN, maxLen + 2 * MARGIN + 10
local frontLine = SHOWROOM_ORIGIN.Z - platD / 2 + MARGIN + 10 -- z of every car's nose
local platCF = CFrame.new(SHOWROOM_ORIGIN.X, SHOWROOM_ORIGIN.Y - 1.5, SHOWROOM_ORIGIN.Z)
newPart(root, "Platform", Vector3.new(platW, 3, platD), platCF, Color3.fromRGB(46, 48, 56), Enum.Material.Concrete)
newPart(root, "Rim", Vector3.new(platW + 2, 2.6, platD + 2), platCF * CFrame.new(0, -0.4, 0), Color3.fromRGB(255, 200, 40), Enum.Material.Neon).CanCollide = false
newPart(root, "Walkway", Vector3.new(platW - 4, 0.1, 8), CFrame.new(SHOWROOM_ORIGIN.X, SHOWROOM_ORIGIN.Y + 0.05, frontLine - 7), Color3.fromRGB(32, 33, 40), Enum.Material.SmoothPlastic)
local spawnPad = newPart(root, "ShowroomSpawn", Vector3.new(6, 0.2, 6), CFrame.new(SHOWROOM_ORIGIN.X, SHOWROOM_ORIGIN.Y + 0.1, frontLine - 7), Color3.fromRGB(255, 200, 40), Enum.Material.Neon)
spawnPad.CanCollide = false
spawnPos = spawnPad.Position

local cars = Instance.new("Folder")
cars.Name = "Cars"
cars.Parent = root
local x = SHOWROOM_ORIGIN.X - totalW / 2
for i, e in ipairs(entries) do
	local w = e.maxX - e.minX
	local cx = x - e.minX -- model origin x so that its left edge lands on x
	local origin = CFrame.new(cx, SHOWROOM_ORIGIN.Y, frontLine - e.minZ)
	local ok, model = pcall(ModelSpec.Build, e.spec, { origin = origin, anchored = true, name = string.format("%02d %s", i, e.name) })
	if ok and model then
		model:SetAttribute("Generator", e.module)
		model:SetAttribute("Category", e.category)
		model:SetAttribute("Parts", #e.spec.parts)
		model.Parent = cars
		label(model, model.PrimaryPart, e.name, string.format("#%d · %s · %d parts", i, e.category, #e.spec.parts), e.maxY + 3)
	else
		warn("[Showroom] ModelSpec.Build failed for " .. e.module .. ": " .. tostring(model))
	end
	-- slot floor marking + sign in front of the nose
	newPart(root, "Slot", Vector3.new(w + GAP - 1, 0.06, e.maxZ - e.minZ + 4), CFrame.new(x + w / 2, SHOWROOM_ORIGIN.Y + 0.03, frontLine + (e.maxZ - e.minZ) / 2), if i % 2 == 0 then Color3.fromRGB(58, 60, 70) else Color3.fromRGB(52, 54, 63))
	floorSign(root, CFrame.new(x + w / 2, SHOWROOM_ORIGIN.Y + 0.1, frontLine - 3), math.max(w, 6), e.name, i)
	x += w + GAP
end
-- lights along the front edge
for lx = -platW / 2 + 6, platW / 2 - 6, 24 do
	local post = newPart(root, "LightPost", Vector3.new(0.6, 14, 0.6), CFrame.new(SHOWROOM_ORIGIN.X + lx, SHOWROOM_ORIGIN.Y + 7, frontLine - 12), Color3.fromRGB(30, 30, 34), Enum.Material.Metal)
	local lamp = newPart(root, "Lamp", Vector3.new(2, 0.5, 2), post.CFrame * CFrame.new(0, 7.2, 0), Color3.fromRGB(255, 245, 220), Enum.Material.Neon)
	local l = Instance.new("SpotLight")
	l.Face = Enum.NormalId.Bottom
	l.Range = 40
	l.Angle = 110
	l.Brightness = 2
	l.Parent = lamp
end
root.Parent = workspace
print(string.format("[Showroom] %d cars on the platform at %s. Chat /showroom to go there.", #entries, tostring(SHOWROOM_ORIGIN)))


-- Domain Clash test bots: a small open pad in front of the car platform with two NPC opponents
-- (Shared.DomainBots + DomainClashService). Tweak them live in Studio via the model attributes:
-- Level, BotTps (taps per second, server caps it), BotMode ("passive" = waits for your CHALLENGE,
-- "aggressive" = opens its domain when you come close and challenges you / clashes with your domain).
local CollectionService = game:GetService("CollectionService")
local BOTS = {
	{ id = -101, name = "Chill Bot", level = 5, tps = 4, mode = "passive", offset = Vector3.new(-26, 0, 4), shirt = Color3.fromRGB(90, 200, 255) },
	{ id = -102, name = "Sweaty Bot", level = 60, tps = 9, mode = "aggressive", offset = Vector3.new(26, 0, -8), shirt = Color3.fromRGB(255, 70, 120) },
}
local arenaW, arenaD = 96, 72
local frontEdge = SHOWROOM_ORIGIN.Z - platD / 2
local arenaCenter = Vector3.new(SHOWROOM_ORIGIN.X, SHOWROOM_ORIGIN.Y, frontEdge - arenaD / 2)
local botArena = Instance.new("Model")
botArena.Name = "DomainClashTestArena"
newPart(botArena, "Floor", Vector3.new(arenaW, 3, arenaD), CFrame.new(arenaCenter - Vector3.new(0, 1.5, 0)), Color3.fromRGB(38, 30, 58), Enum.Material.Concrete)
newPart(botArena, "Rim", Vector3.new(arenaW + 2, 2.6, arenaD + 2), CFrame.new(arenaCenter - Vector3.new(0, 1.9, 0)), Color3.fromRGB(170, 90, 255), Enum.Material.Neon).CanCollide = false
floorSign(botArena, CFrame.new(arenaCenter + Vector3.new(0, 0.1, arenaD / 2 - 4)) * CFrame.Angles(0, math.pi, 0), 40, "DOMAIN CLASH TEST BOTS", nil)
botArena.Parent = workspace

local function buildBot(def)
	local okDesc, model = pcall(function()
		local desc = Instance.new("HumanoidDescription")
		desc.HeadColor = Color3.fromRGB(235, 200, 160)
		desc.LeftArmColor, desc.RightArmColor = desc.HeadColor, desc.HeadColor
		desc.TorsoColor = def.shirt
		desc.LeftLegColor, desc.RightLegColor = Color3.fromRGB(40, 40, 50), Color3.fromRGB(40, 40, 50)
		return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	end)
	if not okDesc or not model then
		warn("[Showroom] bot rig failed: " .. tostring(model))
		return nil
	end
	model.Name = def.name
	local hum = model:FindFirstChildOfClass("Humanoid")
	local hrp = model:FindFirstChild("HumanoidRootPart")
	if not hum or not hrp then
		model:Destroy()
		return nil
	end
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
	hum.NameDisplayDistance = 120
	hum.DisplayName = string.format("%s  ·  Lv %d  ·  %s", def.name, def.level, def.mode)
	hum.WalkSpeed = 0
	hum.JumpPower = 0
	hum.BreakJointsOnDeath = false
	model:SetAttribute("BotUserId", def.id)
	model:SetAttribute("Level", def.level)
	model:SetAttribute("BotTps", def.tps)
	model:SetAttribute("BotMode", def.mode)
	model:SetAttribute("DomainOpen", false)
	model:SetAttribute("InDomainClash", false)
	local pos = arenaCenter + def.offset + Vector3.new(0, hum.HipHeight + hrp.Size.Y / 2 + 0.2, 0)
	model:PivotTo(CFrame.lookAt(pos, Vector3.new(spawnPos.X, pos.Y, spawnPos.Z)))
	model.Parent = botArena
	pcall(function()
		hrp:SetNetworkOwner(nil) -- server owns physics, so the clash freeze is clean
	end)
	CollectionService:AddTag(model, "DomainClashBot")
	return model
end

-- keep them alive: rebuild a bot that fell off, died or was deleted
task.spawn(function()
	local live = {}
	while true do
		for i, def in ipairs(BOTS) do
			local m = live[i]
			local hum = m and m.Parent and m:FindFirstChildOfClass("Humanoid")
			local hrp = m and m:FindFirstChild("HumanoidRootPart")
			local bad = not hum or hum.Health <= 0 or not hrp or hrp.Position.Y < SHOWROOM_ORIGIN.Y - 30
			if bad and not (m and m.Parent and m:GetAttribute("InDomainClash") == true) then
				if m then
					m:Destroy()
				end
				live[i] = buildBot(def)
			end
		end
		task.wait(3)
	end
end)
