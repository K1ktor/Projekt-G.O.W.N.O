--!nonstrict
-- Car showroom (dev only, not wired into the shop): builds every generator in ReplicatedStorage.Shared.Models.Cars
-- on one platform, side by side, each with a name label. Wiktor inspects them and decides which stay.
-- Next to the bot arena: the 10 influencer styles (Shared.Models.InfluencerStyles), same 3 characters in each.
-- On the other side of the bot arena: test drops (gacha capsule, one crate per rarity, trade-up). They give nothing.
-- Get there: type showroom (or /showroom) in chat, styles for the influencer styles, tests for the test drops, gacha for the gacha animation of every crate, back with back, or in Studio fly the camera to SHOWROOM_ORIGIN.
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
local stylesPos = nil -- set once the influencer style gallery is built
local testsPos = nil -- set once the test drops are built
local gachaPos = nil -- the row with one gacha crate per crate type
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
	if where == "showroom" or where == "styles" or where == "tests" or where == "gacha" then
		local pos = (where == "styles" and stylesPos) or (where == "tests" and testsPos) or (where == "gacha" and gachaPos) or spawnPos
		char:PivotTo(CFrame.lookAt(pos + Vector3.new(0, 4, 0), pos + Vector3.new(0, 4, 10)))
	elseif where == "back" then
		char:PivotTo(backCF)
	end
end
remote.OnServerEvent:Connect(function(player, where)
	if where == "showroom" or where == "styles" or where == "tests" or where == "gacha" or where == "back" then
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

-- Influencer style gallery: a two-level stand left of the bot arena (seen from the visitor side), styles 1-5
-- in the front row and 6-10 on the balcony. Who uses which style in the game: Shared.Models.InfluencerLooks.
local function boardText(board, text, color, height, y)
	local sg = board:FindFirstChildOfClass("SurfaceGui")
	if not sg then
		sg = Instance.new("SurfaceGui")
		sg.Face = Enum.NormalId.Front
		sg.LightInfluence = 0
		sg.PixelsPerStud = 40
		sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		sg.Parent = board
	end
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(0.96, height)
	t.Position = UDim2.fromScale(0.02, y)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.GothamBlack
	t.TextScaled = true
	t.TextColor3 = color
	t.Text = text
	t.Parent = sg
end

local function buildStyleGallery()
	local styles = {}
	for _, mod in ipairs(Models:WaitForChild("InfluencerStyles"):GetChildren()) do
		if mod:IsA("ModuleScript") and mod.Name ~= "StyleKit" then
			local ok, gen = pcall(require, mod)
			if ok and type(gen) == "table" and type(gen.build) == "function" then
				table.insert(styles, gen)
			else
				warn("[Showroom] bad influencer style " .. mod.Name .. ": " .. tostring(gen))
			end
		end
	end
	table.sort(styles, function(a, b)
		return a.info.order < b.info.order
	end)

	local PER_ROW, SPACING, BOOTH = 5, 7.4, 25
	local FLOOR2, BALCONY_D, PAD_D = 8, 17, 62
	local RAMP_W = 6
	local rowW = PER_ROW * BOOTH
	local padW = rowW + 2 * RAMP_W + 2
	local cx = SHOWROOM_ORIGIN.X - arenaW / 2 - 1 - padW / 2
	local y = SHOWROOM_ORIGIN.Y
	local back = frontEdge - 1.5 -- the pad ends just before the car platform's rim
	local dark, yellow = Color3.fromRGB(34, 36, 46), Color3.fromRGB(255, 200, 40)

	local gallery = Instance.new("Model")
	gallery.Name = "InfluencerStyles"
	newPart(gallery, "Floor", Vector3.new(padW, 3, PAD_D), CFrame.new(cx, y - 1.5, back - PAD_D / 2), Color3.fromRGB(58, 61, 74), Enum.Material.Concrete)
	newPart(gallery, "Balcony", Vector3.new(padW, FLOOR2, BALCONY_D), CFrame.new(cx, y + FLOOR2 / 2, back - BALCONY_D / 2), Color3.fromRGB(70, 74, 92), Enum.Material.Concrete)
	newPart(gallery, "BalconyEdge", Vector3.new(padW, 0.3, 0.3), CFrame.new(cx, y + FLOOR2 - 0.15, back - BALCONY_D - 0.15), yellow, Enum.Material.Neon).CanCollide = false
	newPart(gallery, "Wall", Vector3.new(padW, 26, 1), CFrame.new(cx, y + 13, back - 0.5), dark)
	for _, sx in ipairs({ -1, 1 }) do
		local ramp = Instance.new("WedgePart") -- slope rises towards +Z
		ramp.Name = "Ramp"
		ramp.Anchored = true
		ramp.Size = Vector3.new(RAMP_W, FLOOR2, 20)
		ramp.CFrame = CFrame.new(cx + sx * (padW / 2 - RAMP_W / 2), y + FLOOR2 / 2, back - BALCONY_D - 10)
		ramp.Color = Color3.fromRGB(88, 93, 114)
		ramp.Material = Enum.Material.Concrete
		ramp.Parent = gallery
	end
	local pad = newPart(gallery, "StylesSpawn", Vector3.new(6, 0.2, 6), CFrame.new(cx, y + 0.1, back - PAD_D + 8), yellow, Enum.Material.Neon)
	pad.CanCollide = false
	stylesPos = pad.Position

	for i, gen in ipairs(styles) do
		local upper = i > PER_ROW
		local col = (i - 1) % PER_ROW
		local bx = cx + rowW / 2 - (col + 0.5) * BOOTH -- the visitor looks along +Z, so their left is +X
		local base = if upper then y + FLOOR2 else y
		local fz = if upper then back - 6 else back - BALCONY_D - 7
		newPart(gallery, "Stage", Vector3.new(BOOTH - 2, 0.6, 7), CFrame.new(bx, base + 0.3, fz), if i % 2 == 0 then Color3.fromRGB(226, 229, 238) else Color3.fromRGB(206, 211, 226))
		local mostParts = 0
		for c, params in ipairs(gen.samples) do
			local ok, res = pcall(function()
				local spec = gen.build(params)
				mostParts = math.max(mostParts, #spec.parts)
				return ModelSpec.Build(spec, { origin = CFrame.new(bx + (2 - c) * SPACING, base + 0.6, fz), anchored = true })
			end)
			if ok then
				res.Parent = gallery
			else
				warn("[Showroom] influencer style " .. gen.info.name .. " failed: " .. tostring(res))
			end
		end
		-- front row: tilted board at the visitor's feet; balcony: board on the wall above the figures
		local board
		if upper then
			board = newPart(gallery, "StyleSign", Vector3.new(BOOTH - 3, 4, 0.4), CFrame.new(bx, base + 13.5, back - 1.2), dark)
		else
			board = newPart(gallery, "StyleSign", Vector3.new(BOOTH - 5, 3.4, 0.4), CFrame.new(bx, base + 0.8, fz - 5.6) * CFrame.Angles(math.rad(66), 0, 0), dark)
		end
		boardText(board, string.format("%d. %s", gen.info.order, gen.info.name), yellow, 0.62, 0.03)
		boardText(board, string.format("%s · max %d parts", gen.info.note, mostParts), Color3.new(1, 1, 1), 0.28, 0.67)
		local lamp = newPart(gallery, "Lamp", Vector3.new(BOOTH - 6, 0.3, 0.6), CFrame.new(bx, base + (if upper then 17 else 0.3), fz - (if upper then 4 else 3.9)), Color3.fromRGB(255, 245, 220), Enum.Material.Neon)
		lamp.CanCollide = false
		local l = Instance.new("PointLight")
		l.Range = 24
		l.Brightness = 0.8
		l.Parent = lamp
	end
	gallery.Parent = workspace
	print(string.format("[Showroom] %d influencer styles on show. Chat /styles to go there.", #styles))
end
do
	local ok, err = pcall(buildStyleGallery)
	if not ok then
		warn("[Showroom] influencer style gallery failed: " .. tostring(err))
	end
end

-- Test drops: a pad right of the bot arena (seen from the visitor side). Nothing here touches player data.
--   * gacha capsule -> prompt handled on the client (UI/ShowroomTests -> UI/GachaScene)
--   * hammer + gacha crate -> the same scene with result.Gacha: Legendary+ goes on in UI/GachaScene, the rest pops out
--   * 8 crates, each always drops its rarity -> the normal CrateOpened scene with a made-up result
--   * trade-up stand -> prompt handled on the client (UI/TradeUp.OpenTest)
local TEST_CRATES = { -- crate that really has this rarity and shows its odds
	{ rarity = "Common", crate = "cardboard" },
	{ rarity = "Uncommon", crate = "basic" },
	{ rarity = "Rare", crate = "silver" },
	{ rarity = "Epic", crate = "neon" },
	{ rarity = "Legendary", crate = "diamond" },
	{ rarity = "Mythic", crate = "galaxy" },
	{ rarity = "Godly", crate = "void" },
	{ rarity = "Secret", crate = "celebrity" },
}
local GACHA_INFLUENCER = "galaxy_creator" -- who always drops from the test capsule

-- every second opening is a big one, so both endings are easy to see
local MIX_CRATE = "bedrock"
local MIX_ORDER = { "Uncommon", "Legendary", "Rare", "Mythic", "Epic", "Godly", "Uncommon", "Secret" }

local function testDrop(player, def)
	local Config = require(Shared:WaitForChild("Config"))
	local influencers = require(script.Parent:WaitForChild("Registry")).InfluencerService
	local pool = Config.CratePool(def.crate, def.rarity)
	if not influencers or #pool == 0 then
		warn("[Showroom] no test drop for " .. def.rarity)
		return
	end
	local id = pool[math.random(1, #pool)].Id
	local uid = "showroom_" .. game:GetService("HttpService"):GenerateGUID(false)
	-- the scene looks for the model in ReplicatedStorage.CrateReveals[uid], like after a real opening
	local folder = ReplicatedStorage:FindFirstChild("CrateReveals")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "CrateReveals"
		folder.Parent = ReplicatedStorage
	end
	local model = influencers.BuildInfluencerModel(id, "Normal")
	model.Name = uid
	model.Parent = folder
	game:GetService("Debris"):AddItem(model, 120)
	require(Shared:WaitForChild("Remotes")).Event("CrateOpened"):FireClient(player, def.crate, {
		Uid = uid,
		Id = id,
		Mutation = "Normal",
		IsNew = false,
		CrateId = def.crate,
		Upgrades = {},
		Luck = 1,
		Copies = 1,
		Gacha = true, -- like CrateService
		Test = true, -- the scene says that nothing is added to the collection
	})
end

local function buildTests()
	local Config = require(Shared:WaitForChild("Config"))
	local CrateModels = require(Shared:WaitForChild("CrateModels"))
	local GachaCapsule = require(Models:WaitForChild("GachaCapsule"))
	local SPACING, PAD_W, PAD_D = 12, 152, 50
	local cx = SHOWROOM_ORIGIN.X + arenaW / 2 + 1 + PAD_W / 2
	local y = SHOWROOM_ORIGIN.Y
	local back = frontEdge - 18 -- room behind the wall for the camera of someone looking at the cars
	local rowZ = back - 10
	local dark, yellow = Color3.fromRGB(34, 36, 46), Color3.fromRGB(255, 200, 40)

	local pad = Instance.new("Model")
	pad.Name = "TestDrops"
	newPart(pad, "Floor", Vector3.new(PAD_W, 3, PAD_D + 16.5), CFrame.new(cx, y - 1.5, back + 8.25 - PAD_D / 2), Color3.fromRGB(58, 61, 74), Enum.Material.Concrete)
	newPart(pad, "Wall", Vector3.new(PAD_W, 22, 1), CFrame.new(cx, y + 11, back - 0.5), dark)
	local title = newPart(pad, "Title", Vector3.new(90, 4, 0.4), CFrame.new(cx, y + 18.5, back - 1.2), dark)
	boardText(title, "TEST DROPS  (you keep nothing)", yellow, 0.9, 0.05)
	local spawn = newPart(pad, "TestsSpawn", Vector3.new(6, 0.2, 6), CFrame.new(cx, y + 0.1, back - PAD_D + 8), yellow, Enum.Material.Neon)
	spawn.CanCollide = false

	-- the visitor looks along +Z, so their left is +X
	local function standAt(x, rowZ, boardCF, color, name, sub, action)
		local plinth = newPart(pad, "Plinth", Vector3.new(9, 1.2, 9), CFrame.new(x, y + 0.6, rowZ), dark)
		newPart(pad, "PlinthRim", Vector3.new(9.4, 0.25, 9.4), CFrame.new(x, y + 1, rowZ), color, Enum.Material.Neon).CanCollide = false
		local board = newPart(pad, "Sign", Vector3.new(SPACING - 1, 3.6, 0.4), boardCF, dark)
		boardText(board, name, color, 0.58, 0.04)
		boardText(board, sub, Color3.new(1, 1, 1), 0.3, 0.64)
		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = action
		prompt.ObjectText = name
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = 12
		prompt.RequiresLineOfSight = false
		prompt.Parent = plinth
		return CFrame.new(x, y + 1.2, rowZ), prompt
	end
	local function stand(i, color, name, sub, action)
		local x = cx + (6 - i) * SPACING + (if i <= 2 then 5 elseif i == 11 then -5 else 0)
		return standAt(x, rowZ, CFrame.new(x, y + 13, back - 1.2), color, name, sub, action)
	end

	local cf, prompt = stand(1, Color3.fromRGB(255, 90, 230), "GACHA", "always " .. Config.Influencers[GACHA_INFLUENCER].Name, "Summon")
	ModelSpec.Build(GachaCapsule.build(), { origin = cf, anchored = true, parent = pad })
	prompt:SetAttribute("ShowroomTest", "gacha")
	prompt:SetAttribute("Influencer", GACHA_INFLUENCER)

	local lastDrop = {}
	Players.PlayerRemoving:Connect(function(player)
		lastDrop[player] = nil
	end)
	-- nextDef(player) -> { rarity, crate } decides what comes out
	local function fillStand(at, open, crateId, nextDef)
		local crate = CrateModels.Build(crateId, 5)
		crate:PivotTo(at)
		crate.Parent = pad
		open.Triggered:Connect(function(player)
			local now = os.clock()
			if now - (lastDrop[player] or -10) < 3 then
				return
			end
			lastDrop[player] = now
			testDrop(player, nextDef(player))
		end)
	end
	local function crateStand(i, color, name, sub, crateId, nextDef)
		local at, open = stand(i, color, name, sub, "Open")
		fillStand(at, open, crateId, nextDef)
	end

	local mixCount = {}
	Players.PlayerRemoving:Connect(function(player)
		mixCount[player] = nil
	end)
	crateStand(2, Color3.fromRGB(255, 140, 60), "HAMMER + GACHA", "every 2nd: Legendary+", MIX_CRATE, function(player)
		local n = (mixCount[player] or 0) % #MIX_ORDER + 1
		mixCount[player] = n
		return { rarity = MIX_ORDER[n], crate = MIX_CRATE }
	end)
	for i, def in ipairs(TEST_CRATES) do
		local color = Config.Rarities[def.rarity].Color
		if def.rarity == "Secret" then
			color = Color3.fromRGB(255, 0, 255) -- the real one is almost black
		end
		crateStand(i + 2, color, string.upper(def.rarity), "100% " .. def.rarity, def.crate, function()
			return def
		end)
	end

	local tcf, trade = stand(11, Color3.fromRGB(150, 80, 255), "TRADE-UP", "fake inventory", "Try it")
	local colors = { Color3.fromRGB(70, 150, 255), Color3.fromRGB(180, 80, 255), Color3.fromRGB(255, 180, 30), Color3.fromRGB(255, 60, 90) }
	newPart(pad, "WheelStand", Vector3.new(1, 4, 1), tcf * CFrame.new(0, 2, 1), Color3.fromRGB(90, 94, 112))
	for ring, d in ipairs({ 7, 6.2 }) do
		local disc = newPart(pad, "Wheel", Vector3.new(0.4 + ring * 0.1, d, d), tcf * CFrame.new(0, 5, 0) * CFrame.Angles(0, math.rad(90), 0), if ring == 1 then yellow else Color3.fromRGB(44, 34, 80))
		disc.Shape = Enum.PartType.Cylinder
	end
	for i = 0, 7 do
		newPart(pad, "WheelField", Vector3.new(1.3, 1.3, 0.2), tcf * CFrame.new(0, 5, -0.35) * CFrame.Angles(0, 0, math.rad(i * 45)) * CFrame.new(0, 2.1, 0), colors[i % 4 + 1], Enum.Material.Neon)
	end
	local hub = newPart(pad, "WheelHub", Vector3.new(0.9, 1.6, 1.6), tcf * CFrame.new(0, 5, 0) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(70, 220, 90))
	hub.Shape = Enum.PartType.Cylinder
	trade:SetAttribute("ShowroomTest", "tradeup")

	-- in front of it: every crate of the game with a drop big enough for its own gacha animation
	local PER_ROW, STEP, DEPTH = 10, 15, 62
	local south = back - PAD_D - DEPTH
	newPart(pad, "GachaFloor", Vector3.new(PAD_W, 3, DEPTH), CFrame.new(cx, y - 1.5, south + DEPTH / 2), Color3.fromRGB(46, 38, 74), Enum.Material.Concrete)
	local gachaSpawn = newPart(pad, "GachaSpawn", Vector3.new(6, 0.2, 6), CFrame.new(cx, y + 0.1, south + 6), yellow, Enum.Material.Neon)
	gachaSpawn.CanCollide = false
	for i, crate in ipairs(Config.CrateList) do
		local rarities = {}
		for _, rarity in ipairs(Config.RarityList) do
			if (crate.Odds[rarity] or 0) > 0 and Config.IsGachaDrop(crate.Id, Config.Rarities[rarity].Order) then
				table.insert(rarities, rarity)
			end
		end
		local row = math.floor((i - 1) / PER_ROW)
		local x, z = cx + (PER_ROW / 2 - 0.5 - (i - 1) % PER_ROW) * STEP, south + 24 + row * 26
		local color = crate.Color:Lerp(Color3.new(1, 1, 1), 0.3)
		local at, open = standAt(x, z, CFrame.new(x, y + 9.5 + row * 5, z + 5), color, string.upper(crate.Name), "always its gacha", "Open")
		local count = 0
		fillStand(at, open, crate.Id, function()
			count += 1
			return { rarity = rarities[(count - 1) % #rarities + 1], crate = crate.Id }
		end)
	end

	pad.Parent = workspace
	testsPos, gachaPos = spawn.Position, gachaSpawn.Position
	print("[Showroom] test drops ready. Chat /tests or /gacha to go there.")
end
do
	local ok, err = pcall(buildTests)
	if not ok then
		warn("[Showroom] test drops failed: " .. tostring(err))
	end
end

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
