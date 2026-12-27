-- SwellCrate: draws the Swelling Crate (server: SwellCrateService) and its HUD chip.
-- The server only publishes ReplicatedStorage.SwellCrateState. Every client builds the model itself, so it
-- grows smoothly and can be seen from any island, also where the map isn't streamed in.
-- Chip in the StatusRow: what drops now + time to the next stage; tap = show / hide the beam.
-- While you carry it the beam leads to your base.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local CrateModels = require(Shared:WaitForChild("CrateModels"))
local SwellPlan = require(Shared:WaitForChild("SwellPlan"))
local Theme = require(script.Parent.Theme)
local Waypoint = require(script.Parent.Waypoint)
local WorldText = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("WorldText"))

local SwellCrate = {}

local player = Players.LocalPlayer
local PINK = Color3.fromRGB(255, 90, 200)
local GLASS_BG = Color3.fromRGB(11, 14, 24)
local BUILD_SIZE = 8
local NEAR = 250 -- studs: closer than this it wobbles every frame, further only grows
local SHAKE_BEFORE = 6 -- s before the next stage it starts shaking
local PILLAR_HEIGHT = 260

local ctx: any
local state: Configuration
local chip: TextButton
local chipLabel: TextLabel
local waypoint: any
local beamChoice: boolean? = nil -- set by tapping the chip; nil = on unless the island is locked for you or you are new
local wasActive = false

local model: Model? = nil
local modelId: string? = nil
local baseScale = 1 -- Model scale at BUILD_SIZE
local drawnSize = 0
local popAt = 0 -- os.clock() of the last stage change
local seeThrough: boolean? = nil
local pillar: Part? = nil
local tag: BillboardGui? = nil
local tagName: TextLabel
local tagTimer: TextLabel

local function crateName(id: any): string
	local def = Config.Crates[id]
	return if def then def.Name else tostring(id)
end

-- "Gold Crate" -> "GOLD"
local function shortName(id: any): string
	return string.upper((crateName(id):gsub(" Crate$", "")))
end

local function carrier(): Player?
	local id = state:GetAttribute("CarrierUserId")
	return if id and id ~= 0 then Players:GetPlayerByUserId(id) else nil
end

local function secondsLeft(): number?
	local nextAt = tonumber(state:GetAttribute("NextAt")) or 0
	return if nextAt > 0 then math.max(0, nextAt - Theme.Now()) else nil
end

local function currentProgress(): number
	local frac = tonumber(state:GetAttribute("Frac")) or 0
	local left = secondsLeft()
	if left then
		local startAt, nextAt = state:GetAttribute("StageAt") :: number, state:GetAttribute("NextAt") :: number
		frac = 1 - left / math.max(0.1, nextAt - startAt)
	end
	return SwellPlan.Progress(state:GetAttribute("Stage") :: number, state:GetAttribute("Count") :: number, frac)
end

----------------------------------------------------------------------
-- World
----------------------------------------------------------------------
local function clearModel()
	for _, inst in { model, pillar, tag } :: { any } do
		inst:Destroy()
	end
	model, modelId, pillar, tag = nil, nil, nil, nil
	seeThrough = nil
	drawnSize = 0
end

local function buildTag(adornee: BasePart)
	local bb = Theme.new("BillboardGui", {
		Name = "SwellCrateTag",
		Adornee = adornee,
		Size = UDim2.fromOffset(240, 66),
		AlwaysOnTop = true,
		LightInfluence = 0,
		MaxDistance = 350,
		ResetOnSpawn = false,
		Parent = player:WaitForChild("PlayerGui"),
	})
	tagName = Theme.Label({ Text = "", TextSize = 24, TextStrokeTransparency = 0, Size = UDim2.new(1, 0, 0, 34), Parent = bb })
	tagTimer = Theme.Label({ Text = "", TextSize = 17, TextStrokeTransparency = 0, Position = UDim2.fromOffset(0, 34), Size = UDim2.new(1, 0, 0, 26), Parent = bb })
	WorldText.Label(bb, WorldText.Priority.Event)
	tag = bb
end

local function buildModel(id: string)
	local grew = model ~= nil
	clearModel()
	local m = CrateModels.Build(id, BUILD_SIZE)
	m.Name = "SwellCrateModel"
	baseScale = m:GetScale()
	m.Parent = workspace
	model, modelId = m, id
	popAt = if grew then os.clock() else 0

	local color = CrateModels.AccentColor(id)
	local p = Instance.new("Part")
	p.Name = "SwellCratePillar"
	p.Shape = Enum.PartType.Cylinder
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Transparency = 0.6
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Parent = workspace
	pillar = p

	buildTag(m.PrimaryPart :: BasePart)
	tagName.TextColor3 = color
	tagName.Text = shortName(id) .. " CRATE"
end

local function draw()
	local id = state:GetAttribute("CrateId")
	if type(id) ~= "string" then
		return
	end
	if id ~= modelId or not model or not model.Parent then
		buildModel(id)
	end
	local m = model :: Model
	local ground = state:GetAttribute("Position") :: Vector3
	local progress = currentProgress()
	local size = SwellPlan.Size(progress)
	local t = os.clock()

	local who = carrier()
	local root = who and who.Character and who.Character:FindFirstChild("HumanoidRootPart")
	local camera = workspace.CurrentCamera
	local dist = if camera then (camera.CFrame.Position - ground).Magnitude else 0
	local near = dist < NEAR

	local cf: CFrame
	if state:GetAttribute("Phase") == "Carried" then
		size *= Config.SwellCrate.CarrySizeMult
		-- feet of the carrier + a bit more than a character, also when the character isn't streamed in
		cf = if root and root:IsA("BasePart") then root.CFrame * CFrame.new(0, 2.6, 0) else CFrame.new(ground + Vector3.new(0, 5.6, 0))
	else
		local bob = if near then math.sin(t * 2) * 0.25 else 0
		cf = CFrame.new(ground + Vector3.new(0, 0.6 + bob, 0)) * CFrame.Angles(0, t * 0.4 % (2 * math.pi), 0)
		local left = secondsLeft()
		if near and left and left < SHAKE_BEFORE then
			local power = (1 - left / SHAKE_BEFORE) * 0.07
			cf *= CFrame.Angles(math.sin(t * 41) * power, 0, math.cos(t * 37) * power)
		end
	end

	local since = t - popAt
	if since < 0.6 then
		size *= 1 + 0.35 * math.sin(since / 0.6 * math.pi)
	elseif near then
		size *= 1 + 0.025 * math.sin(t * 3.2)
	end
	-- rescaling touches every part, so skip steps nobody can see
	local change = math.abs(size - drawnSize) / math.max(drawnSize, 0.1)
	if change > (if near then 0.004 else 0.03) then
		drawnSize = size
		m:ScaleTo(baseScale * size / BUILD_SIZE)
	end
	m:PivotTo(cf)

	-- your own crate must not hide the road
	local mine = who == player
	if mine ~= seeThrough then
		seeThrough = mine
		for _, d in m:GetDescendants() do
			if d:IsA("BasePart") then
				d.LocalTransparencyModifier = if mine then 0.55 else 0
			end
		end
	end

	local p = pillar :: Part
	local carried = state:GetAttribute("Phase") == "Carried"
	local width = if carried then 1 else 1.5 + progress * 4
	p.Size = Vector3.new(PILLAR_HEIGHT, width, width)
	p.CFrame = CFrame.new(cf.Position + Vector3.new(0, size + PILLAR_HEIGHT / 2, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	local bb = tag :: BillboardGui
	bb.StudsOffsetWorldSpace = Vector3.new(0, size * 1.15 + 2, 0)
end

----------------------------------------------------------------------
-- HUD
----------------------------------------------------------------------
local function updateTexts()
	local id = state:GetAttribute("CrateId")
	local phase = state:GetAttribute("Phase")
	local left = secondsLeft()
	local who = carrier()
	local name = shortName(id)
	local chipText, timerText
	if phase == "Carried" then
		chipText = if who == player then name .. " crate: bring it home!" else (if who then who.DisplayName else "Someone") .. " has the " .. name .. " crate!"
		timerText = if who == player then "" else "KNOCK THEM DOWN!"
	elseif phase == "Dropped" then
		chipText = name .. " crate was dropped!"
		timerText = "GRAB IT!"
	elseif left then
		chipText = ("Swelling: %s %s"):format(name, Theme.Time(math.ceil(left)))
		timerText = ("%s in %s"):format(shortName(state:GetAttribute("NextCrateId")), Theme.Time(math.ceil(left)))
	else
		chipText = ("Swelling: %s MAX!"):format(name)
		timerText = "MAX SIZE!"
	end
	if player:GetAttribute("SwellCrateLocked") then
		chipText ..= (" 🔒 LVL %d"):format(tonumber(state:GetAttribute("MinLevel")) or 0)
	end
	chipLabel.Text = "🎁 " .. chipText
	if tag then
		tagTimer.Text = timerText
	end
end

local function beamOn(): boolean
	if beamChoice ~= nil then
		return beamChoice
	end
	return not player:GetAttribute("SwellCrateLocked") and not ctx.IsNewcomer() -- one beam at a time in the tutorial
end

local function updateBeam()
	local home = player:GetAttribute("CarryingSwellCrate")
	if typeof(home) == "Vector3" then
		waypoint:SetTarget(home, "🏠 YOUR BASE")
	elseif beamOn() and state:GetAttribute("Active") then
		waypoint:SetTarget((state:GetAttribute("Position") :: Vector3) + Vector3.new(0, 4, 0), "🎁 " .. shortName(state:GetAttribute("CrateId")))
	else
		waypoint:SetTarget(nil)
	end
end

local function buildChip()
	local b: TextButton = Theme.new("TextButton", {
		Name = "SwellCrateChip",
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = GLASS_BG,
		BackgroundTransparency = 0.22,
		Size = UDim2.fromOffset(0, 22),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 7,
		Visible = false,
		Parent = ctx.HudTop:WaitForChild("StatusRow"),
	})
	Theme.new("UIPadding", { PaddingLeft = UDim.new(0, 9), PaddingRight = UDim.new(0, 9), Parent = b })
	Theme.Corner(b, 11)
	Theme.Stroke(b, PINK, 1, 0.2)
	chipLabel = Theme.Label({
		Text = "",
		Font = Theme.FontBody,
		TextSize = 11,
		TextStrokeTransparency = 0.85,
		TextWrapped = false,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 22),
		Parent = b,
	})
	b.Activated:Connect(function()
		beamChoice = not beamOn()
		Theme.PlaySound("Click", 0.4)
		updateBeam()
	end)
	chip = b
end

local function refresh()
	local active = state:GetAttribute("Active") == true
	if active and not wasActive then
		beamChoice = nil
	end
	wasActive = active
	chip.Visible = active
	if active then
		updateTexts()
	end
	updateBeam()
end

function SwellCrate.Init(c: any)
	ctx = c
	waypoint = Waypoint.new(PINK)
	buildChip()
	task.spawn(function()
		state = ReplicatedStorage:WaitForChild("SwellCrateState") :: Configuration
		RunService.RenderStepped:Connect(function()
			if state:GetAttribute("Active") then
				draw()
			elseif model then
				clearModel()
			end
		end)
		while true do
			refresh()
			task.wait(0.2)
		end
	end)
end

return SwellCrate
