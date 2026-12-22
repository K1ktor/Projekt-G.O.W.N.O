-- ZoneGates (map area): level gates between sky islands + "entering island" banner.
-- Gates live in workspace.Map.Gates; each has a "LevelField" part with attributes ZoneId, ZoneName, MinLevel.
-- The server keeps them non-colliding; here we make them SOLID for this player only while
-- their Level (player attribute "Level", from LevelService) is below MinLevel and they never did a rebirth. Local physics of
-- the character and of the car the player drives respect that, so under-levelled players simply bump
-- into the force field. MapService also enforces it on the server (pushes you back).
-- No "Level" attribute yet -> gates open (same rule as the server).
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local map = workspace:WaitForChild("Map", 120)
if not map then
	return
end
local gates = map:WaitForChild("Gates", 60)
local zonesFolder = map:WaitForChild("Zones", 60)

local LOCKED = Color3.fromRGB(255, 60, 80)
local OPEN = Color3.fromRGB(80, 255, 140)

local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Config"))

local function refreshGates()
	if not gates then
		return
	end
	for _, field in gates:GetDescendants() do
		if field:IsA("BasePart") and field.Name == "LevelField" then
			local need = field:GetAttribute("MinLevel") or 0
			local locked = not Config.PlayerFameUnlocked(player, need)
			field.CanCollide = locked
			field.Color = if locked then LOCKED else OPEN
			field.Transparency = if locked then 0.15 else 0.75
			local parent = field.Parent
			if parent then
				for _, child in parent:GetChildren() do
					if child:IsA("BasePart") and child.Name == "GateScanLine" then
						child.Color = if locked then LOCKED else OPEN
						child.Transparency = if locked then 0.2 else 0.85
					end
				end
				local beam = parent:FindFirstChild("GateBeam")
				local label = beam and beam:FindFirstChild("GateLabel", true)
				if label and label:IsA("TextLabel") then
					local name = string.upper(tostring(field:GetAttribute("ZoneName") or ""))
					label.Text = if locked then string.format("🔒 %s\nLEVEL %d", name, need) else string.format("✅ %s\nLEVEL %d", name, need)
				end
			end
		end
	end
end

-- banner ---------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "ZoneBanner"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 5
gui.Parent = player:WaitForChild("PlayerGui")

local title = Instance.new("TextLabel")
title.AnchorPoint = Vector2.new(0.5, 0)
title.Position = UDim2.fromScale(0.5, 0.14)
title.Size = UDim2.fromScale(0.6, 0.07)
title.BackgroundTransparency = 1
title.Font = Enum.Font.FredokaOne
title.TextScaled = true
title.TextColor3 = Color3.new(1, 1, 1)
title.TextTransparency = 1
title.Text = ""
title.Parent = gui
local stroke = Instance.new("UIStroke")
stroke.Thickness = 3
stroke.Transparency = 1
stroke.Parent = title

local sub = title:Clone()
sub.Position = UDim2.fromScale(0.5, 0.21)
sub.Size = UDim2.fromScale(0.4, 0.035)
sub.Parent = gui

local function showBanner(name: string, color: Color3, minLevel: number)
	title.Text = string.upper(name)
	stroke.Color = color:Lerp(Color3.new(0, 0, 0), 0.5)
	if minLevel > 1 then
		sub.Text = if not Config.PlayerFameUnlocked(player, minLevel) then string.format("🔒 Level %d required", minLevel) else string.format("Level %d zone", minLevel)
	else
		sub.Text = ""
	end
	title.TextColor3 = color:Lerp(Color3.new(1, 1, 1), 0.4)
	for _, l in { title, sub } do
		local s = l:FindFirstChildOfClass("UIStroke")
		TweenService:Create(l, TweenInfo.new(0.35), { TextTransparency = 0 }):Play()
		if s then
			TweenService:Create(s, TweenInfo.new(0.35), { Transparency = 0.2 }):Play()
		end
	end
	task.delay(2.6, function()
		if title.Text ~= string.upper(name) then
			return
		end
		for _, l in { title, sub } do
			local s = l:FindFirstChildOfClass("UIStroke")
			TweenService:Create(l, TweenInfo.new(0.8), { TextTransparency = 1 }):Play()
			if s then
				TweenService:Create(s, TweenInfo.new(0.8), { Transparency = 1 }):Play()
			end
		end
	end)
end

local function zoneAt(pos: Vector3): Configuration?
	if not zonesFolder then
		return nil
	end
	for _, z in zonesFolder:GetChildren() do
		local c = z:GetAttribute("Center")
		local hx = z:GetAttribute("HalfX")
		local hz = z:GetAttribute("HalfZ")
		if typeof(c) == "Vector3" and type(hx) == "number" and type(hz) == "number" then
			-- islands float at different heights: below an island's top by 40+ = fell off
			if pos.Y >= c.Y - 40 and math.abs(pos.X - c.X) <= hx + 2 and math.abs(pos.Z - c.Z) <= hz + 2 then
				return z :: Configuration
			end
		end
	end
	return nil
end

player:GetAttributeChangedSignal("Level"):Connect(refreshGates)
player:GetAttributeChangedSignal("Rebirths"):Connect(refreshGates)
if gates then
	gates.DescendantAdded:Connect(function()
		task.defer(refreshGates)
	end)
end
refreshGates()

local current: Instance? = nil
while true do
	task.wait(0.4)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		local z = zoneAt(root.Position)
		if z and z ~= current then
			current = z
			local color = z:GetAttribute("Color")
			showBanner(tostring(z:GetAttribute("DisplayName") or z.Name), if typeof(color) == "Color3" then color else Color3.new(1, 1, 1), z:GetAttribute("MinLevel") or 0)
		elseif not z then
			-- on a bridge: keep `current` so a short bridge hop back does not re-trigger the banner
		end
	end
end
