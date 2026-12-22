-- VipFerry: draws the flying yacht S.S. Clout with everybody on it, and shows the trip HUD.
-- The yacht is never simulated: its position is a function of the server time (Shared/VipFerryPlan), so it
-- is smooth for everyone. Riders are anchored by the server; here their characters are put on the deck
-- every frame. Contract with the server: header of VipFerryService.
-- HUD: chip in the StatusRow during a trip (time left, gifts), beam to the yacht when it is time to go back,
-- live price and countdown on the piers.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Plan = require(Shared:WaitForChild("VipFerryPlan"))
local Theme = require(script.Parent.Theme)
local Waypoint = require(script.Parent.Waypoint)

local VipFerry = {}

local player = Players.LocalPlayer
local TIMES = Config.VipFerry.Times
local ROOT_OFFSET = CFrame.new(0, -3, 0) -- the yacht's root part sits under the deck
local HURRY = 20 -- s before departure the beam shows the way back
local GOLD = Color3.fromRGB(255, 205, 70)
local RED = Color3.fromRGB(255, 90, 100)
local GLASS_BG = Color3.fromRGB(11, 14, 24)

local ctx: any
local state: Configuration
local yachtRoot: BasePart
local chip: Frame
local chipLabel: TextLabel
local chipStroke: UIStroke
local waypoint: any
local lastBeep = 0

local function elapsed(): number
	return Theme.Now() - (state:GetAttribute("StartAt") :: number)
end

----------------------------------------------------------------------
-- World
----------------------------------------------------------------------
local function draw()
	local boat = Plan.BoatCFrame(state:GetAttribute("HubDock") :: CFrame, state:GetAttribute("IslandDock") :: CFrame, elapsed(), TIMES)
	yachtRoot.CFrame = boat * ROOT_OFFSET
	for _, p in Players:GetPlayers() do
		local spot = p:GetAttribute("FerrySpot")
		local char = spot and p.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		-- not anchored (yet) = the server has not put this character on board
		if root and hum and root:IsA("BasePart") and root.Anchored then
			local height = (if hum.RigType == Enum.HumanoidRigType.R6 then 2 else hum.HipHeight) + root.Size.Y / 2
			root.CFrame = Plan.RiderCFrame(boat, spot :: number, height)
		end
	end
end

local function spinGifts()
	local folder = workspace:FindFirstChild("VipFerry")
	if not folder or player:GetAttribute("VipTrip") ~= "Island" then
		return
	end
	local turn = CFrame.Angles(0, 0.06, 0)
	for _, m in folder:GetChildren() do
		if m:IsA("Model") and m.PrimaryPart then
			m:PivotTo(m:GetPivot() * turn)
		end
	end
end

-- countdown boards and prompts on both piers
local function updatePiers()
	local t = elapsed()
	local function status(pier: string): (string, string)
		local dock: Plan.Phase = if pier == "Hub" then "HubDock" else "IslandDock"
		local phase, _, left = Plan.At(t, TIMES)
		if phase == dock then
			return "leaves in", Theme.Time(math.ceil(left))
		end
		return "arrives in", Theme.Time(math.ceil(Plan.Until(dock, t, TIMES)))
	end
	for _, label in CollectionService:GetTagged("FerryClock") do
		local hub = label:FindFirstAncestor("FerryPierHub") ~= nil
		local what, time = status(if hub then "Hub" else "Island")
		label.Text = (if hub then "🛥️ BILLIONAIRE BAY" else "🛥️ CREATOR ISLAND") .. "\n" .. string.upper(what) .. " " .. time
	end
	local folder = workspace:FindFirstChild("VipFerry")
	for _, pier in { "Hub", "Island" } do
		local part = folder and folder:FindFirstChild("FerryPrompt" .. pier)
		local prompt = part and part:FindFirstChild("FerryBoardPrompt")
		if prompt and prompt:IsA("ProximityPrompt") then
			local what, time = status(pier)
			prompt.ObjectText = "S.S. Clout " .. what .. " " .. time
			if pier == "Hub" then
				local fare = player:GetAttribute("VipFare")
				prompt.ActionText = if fare then ("Fly for %s (%s)"):format(Theme.Money(fare), tostring(player:GetAttribute("VipClass"))) else "Fly to Billionaire Bay"
				prompt.Enabled = player:GetAttribute("VipTrip") == nil
			else
				prompt.Enabled = player:GetAttribute("VipTrip") == "Island"
			end
		end
	end
end

----------------------------------------------------------------------
-- HUD
----------------------------------------------------------------------
local function buildChip()
	chip = Theme.new("Frame", {
		Name = "VipFerryChip",
		BackgroundColor3 = GLASS_BG,
		BackgroundTransparency = 0.22,
		Size = UDim2.fromOffset(0, 22),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 0,
		Visible = false,
		Parent = ctx.HudTop:WaitForChild("StatusRow"),
	})
	Theme.new("UIPadding", { PaddingLeft = UDim.new(0, 9), PaddingRight = UDim.new(0, 9), Parent = chip })
	Theme.Corner(chip, 11)
	chipStroke = Theme.Stroke(chip, GOLD, 1, 0.2)
	chipLabel = Theme.Label({
		Text = "",
		Font = Theme.FontBody,
		TextSize = 12,
		TextStrokeTransparency = 0.85,
		TextWrapped = false,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 22),
		Parent = chip,
	})
end

local function updateHud()
	local trip = player:GetAttribute("VipTrip")
	chip.Visible = trip ~= nil
	if not trip then
		waypoint:SetTarget(nil)
		return
	end
	local t = elapsed()
	local phase, _, left = Plan.At(t, TIMES)
	local seconds = math.ceil(left)
	local bag = player:GetAttribute("VipBag")
	local count = if type(bag) == "string" then #string.split(bag, ",") else 0
	local color, text, showWay = GOLD, "", false
	if trip == "Out" then
		text = if phase == "HubDock" then "🛥️ Take-off in " .. Theme.Time(seconds) else "🛥️ Billionaire Bay in " .. Theme.Time(seconds)
	elseif trip == "Back" then
		text = if phase == "IslandDock" then ("🛥️ Flying home in %s · 🎁 %d"):format(Theme.Time(seconds), count) else ("🛥️ Home in %s · 🎁 %d"):format(Theme.Time(seconds), count)
	elseif phase == "IslandDock" then
		local missed = player:GetAttribute("VipMissed") == true
		local hurry = seconds <= HURRY
		showWay = hurry or missed or count >= Config.VipFerry.Picks
		color = if hurry then RED else GOLD
		text = ("🛥️ Yacht leaves in %s · 🎁 %d"):format(Theme.Time(seconds), count)
		if seconds <= 10 and seconds ~= lastBeep then
			lastBeep = seconds
			Theme.PlaySound("Tick", 0.6)
		end
	else
		text = ("🛥️ Next yacht in %s · 🎁 %d"):format(Theme.Time(math.ceil(Plan.Until("IslandDock", t, TIMES))), count)
	end
	chipLabel.Text = text
	chipLabel.TextColor3 = if color == RED then RED else Color3.new(1, 1, 1)
	chipStroke.Color = color
	waypoint:SetTarget(if showWay then (state:GetAttribute("IslandDock") :: CFrame).Position + Vector3.new(0, 5, 14) else nil, "🛥️ YACHT")
end

function VipFerry.Init(c: any)
	ctx = c
	waypoint = Waypoint.new(GOLD)
	buildChip()
	task.spawn(function()
		state = ReplicatedStorage:WaitForChild("VipFerryState") :: Configuration
		local model = state:WaitForChild("VipYacht"):Clone() :: Model
		yachtRoot = model:WaitForChild("Root") :: BasePart
		model.Parent = workspace
		-- before the camera, so the view of a rider does not shake
		RunService:BindToRenderStep("VipFerry", Enum.RenderPriority.Camera.Value - 1, draw)
		local n = 0
		while true do
			n += 1
			spinGifts()
			if n % 4 == 0 then
				updateHud()
				updatePiers()
			end
			task.wait(0.05)
		end
	end)
end

return VipFerry
