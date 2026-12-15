-- Objective bar under the cash (top center), one slot for two things:
--  * Tutorial (snapshot.Tutorial = { Id, Index, Total, Reward?, Text? }): current step, reward,
--    a beam to the target in the world and a glow on the HUD button to press.
--  * After the tutorial: "next goal" progress bar, cash vs. the cheapest building you can buy next
--    ("$420 / $750 -> Ring Light Tower (+10% income)"), or Rebirth when everything is built.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Theme = require(script.Parent.Theme)
local Waypoint = require(script.Parent.Waypoint)

local Objective = {}

local player = Players.LocalPlayer
local ctx: any
local bar: Frame
local fill: Frame
local fillGrad: UIGradient
local stepChip: Frame
local stepLabel: TextLabel
local textLabel: TextLabel
local rewardLabel: TextLabel
local skipBtn: TextButton
local waypoint: any
local glow: UIStroke? = nil
local lastStepId: string? = nil
local hadTutorial = false
local serverTarget: Vector3? = nil -- snapshot.Tutorial.Target (fallback when we can't find the object)

----------------------------------------------------------------------
-- World lookups
----------------------------------------------------------------------
local function myPlot(): Model?
	local plots = workspace:FindFirstChild("Plots")
	if not plots then
		return nil
	end
	for _, p in plots:GetChildren() do
		if p:GetAttribute("OwnerUserId") == player.UserId then
			return p :: Model
		end
	end
	return nil
end

local function buyButton(buildingId: string): () -> Instance?
	return function()
		local plot = myPlot()
		return plot and plot:FindFirstChild("BuyButton_" .. buildingId, true)
	end
end

local function nearestMapCrate(): Instance?
	local folder = workspace:FindFirstChild("MapCrates")
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not folder or not root then
		return nil
	end
	local best, bestDist = nil, math.huge
	for _, m in folder:GetChildren() do
		local part = if m:IsA("Model") then (m.PrimaryPart or m:FindFirstChildWhichIsA("BasePart", true)) elseif m:IsA("BasePart") then m else nil
		if part then
			local d = (part.Position - root.Position).Magnitude
			if d < bestDist then
				best, bestDist = m, d
			end
		end
	end
	return best
end

local function myInfluencer(): Instance?
	local plot = myPlot()
	local f = plot and plot:FindFirstChild("Influencers")
	local m = f and f:FindFirstChildWhichIsA("Model")
	return m or (plot and plot:FindFirstChild("Slot", true))
end

local function collector(): Instance?
	local plot = myPlot()
	return plot and plot:FindFirstChild("Collector")
end

local function shopZone(): Instance?
	local map = workspace:FindFirstChild("Map")
	return map and map:FindFirstChild("ShopZone", true)
end

local function hudButton(path: { string }): GuiObject?
	local node: Instance? = ctx.Gui
	for _, name in path do
		node = node and node:FindFirstChild(name)
	end
	return if node and node:IsA("GuiObject") then node else nil
end

----------------------------------------------------------------------
-- Tutorial steps (client side: text + where to point). Server decides the order/progress.
----------------------------------------------------------------------
type Step = { Text: string, Target: (() -> Instance?)?, Label: string?, Button: { string }? }

local function steps(): { [string]: Step }
	return {
		pickup_crate = { Text = "Grab a free crate lying on the street", Target = nearestMapCrate, Label = "📦 FREE CRATE" },
		see_influencer = { Text = "Go see your new influencer at your base", Target = myInfluencer, Label = "🎥 YOUR INFLUENCER" },
		collect_cash = { Text = "Step on the green pad to collect your cash", Target = collector, Label = "💰 COLLECT" },
		buy_studio = { Text = "Buy Studio #1: step on the button at your base", Target = buyButton("studio1"), Label = "🏗️ STUDIO #1" },
		buy_crate = { Text = "Buy a Cardboard Crate in the Crate Shop" .. Theme.KeyHint("C"), Target = shopZone, Label = "🛒 CRATE SHOP", Button = { "Menu", "Crates" } },
		buy_gate_lock = { Text = "Buy the Gate, then lock your base" .. Theme.KeyHint("L"), Target = buyButton("gate1"), Label = "🚧 GATE", Button = { "RightButtons", "Lock" } },
		ride_scooter = { Text = "Spawn your scooter and ride it" .. Theme.KeyHint("F"), Button = { "RightButtons", "Car" } },
		buy_ringlight = { Text = "Buy the Ring Light Tower for +10% income", Target = buyButton("ringlight1"), Label = "💡 RING LIGHT" },
	}
end

local function setGlow(btn: GuiObject?)
	if glow then
		glow:Destroy()
		glow = nil
	end
	if not btn then
		return
	end
	local s = Instance.new("UIStroke")
	s.Name = "TutorialGlow"
	s.Color = Theme.Colors.Yellow
	s.Thickness = 5
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = btn
	glow = s
	task.spawn(function()
		while glow == s and s.Parent do
			s.Transparency = (math.sin(os.clock() * 8) + 1) * 0.35
			task.wait()
		end
	end)
end

----------------------------------------------------------------------
-- Next goal (after the tutorial)
----------------------------------------------------------------------
local function buildingPerk(b: any): string
	if b.Kind == "Slot" then
		return string.format("+%d slots", b.Slots or 0)
	elseif b.Kind == "Income" then
		return string.format("+%d%% income", math.floor((b.IncomeBonus or 0) * 100 + 0.5))
	elseif b.Kind == "Lock" then
		return "lock your base"
	elseif b.Kind == "Garage" then
		return "unlocks cars"
	elseif b.Kind == "Armory" then
		return "unlocks weapons"
	elseif b.Kind == "Turret" then
		return "auto-zaps thieves"
	elseif b.Kind == "Offline" then
		return "longer offline earnings"
	end
	return "looks awesome"
end

-- returns (title, price) of the next thing to save up for
function Objective.NextGoal(s: any): (string, number)
	local owned = if type(s.Buildings) == "table" then s.Buildings else {}
	local best = nil
	for _, b in Config.BuildingList do
		if not owned[b.Id] and (not b.Requires or owned[b.Requires]) then
			if not best or b.Price < best.Price then
				best = b
			end
		end
	end
	if best then
		return string.format("%s (%s)", best.Name, buildingPerk(best)), best.Price
	end
	local cost = s.RebirthCost or Config.Game.RebirthBaseCost * ((s.Rebirths or 0) + 1)
	return "Rebirth (permanent income boost)", cost
end

----------------------------------------------------------------------
-- Rendering
----------------------------------------------------------------------
local function showTutorial(t: any)
	local defs = steps()
	local id = tostring(t.Id or "")
	serverTarget = if typeof(t.Target) == "Vector3" then t.Target else nil
	local def: Step? = defs[id]
	local text = if type(t.Text) == "string" and t.Text ~= "" then t.Text elseif def then def.Text else id
	stepChip.Visible = true
	stepLabel.Text = string.format("%d/%d", tonumber(t.Index) or 1, tonumber(t.Total) or 8)
	textLabel.Text = text
	textLabel.Position = UDim2.fromOffset(78, 0)
	textLabel.Size = UDim2.new(1, -78 - 140, 1, 0)
	textLabel.TextXAlignment = Enum.TextXAlignment.Left
	local reward = if t.Reward ~= nil then tostring(t.Reward) else ""
	rewardLabel.Text = if reward ~= "" then "🎁 " .. reward else ""
	rewardLabel.Visible = reward ~= ""
	skipBtn.Visible = true
	local idx, total = tonumber(t.Index) or 1, math.max(1, tonumber(t.Total) or 8)
	fill.Size = UDim2.fromScale(math.clamp((idx - 1) / total, 0, 1), 1)
	fillGrad.Color = ColorSequence.new(Theme.Colors.Yellow, Theme.Colors.Orange)

	if id ~= lastStepId then
		if lastStepId ~= nil then
			Theme.PlaySound("Win", 0.35, 1.4)
			ctx.Effects.FloatText("✅ STEP DONE!", Theme.Colors.Yellow, UDim2.new(0.5, 0, 0, 200))
		end
		lastStepId = id
		local pop = bar:FindFirstChild("Pop") :: UIScale
		pop.Scale = 1.12
		Theme.Tween(pop, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
		local find = def and def.Target
		waypoint:SetTarget(function()
			local inst = if find then find() else nil
			return inst or serverTarget
		end, if def then def.Label else nil)
		setGlow(if def and def.Button then hudButton(def.Button) else nil)
	end
end

local function showGoal(s: any)
	stepChip.Visible = false
	skipBtn.Visible = false
	rewardLabel.Visible = false
	textLabel.Position = UDim2.fromOffset(14, 0)
	textLabel.Size = UDim2.new(1, -28, 1, 0)
	textLabel.TextXAlignment = Enum.TextXAlignment.Center
	local title, price = Objective.NextGoal(s)
	local cash = s.Cash or 0
	local p = if price > 0 then math.clamp(cash / price, 0, 1) else 1
	Theme.Tween(fill, 0.3, { Size = UDim2.fromScale(p, 1) })
	if cash >= price then
		textLabel.Text = "✅ READY: " .. title
		fillGrad.Color = ColorSequence.new(Theme.Colors.Green, Theme.Colors.GreenDark)
	else
		textLabel.Text = string.format("%s / %s  ➜  %s", Theme.Money(cash), Theme.Money(price), title)
		fillGrad.Color = ColorSequence.new(Theme.Colors.Cash, Theme.Colors.Green)
	end
	if lastStepId ~= nil then
		lastStepId = nil
		waypoint:SetTarget(nil)
		setGlow(nil)
	end
end

local function refresh(s: any)
	if type(s.Tutorial) == "table" and s.Tutorial.Id then
		hadTutorial = true
		showTutorial(s.Tutorial)
	else
		if hadTutorial then
			hadTutorial = false
			ctx.Effects.Confetti(50)
			Theme.PlaySound("Win", 0.5)
			ctx.Toast("🎉 Tutorial complete! Keep building your influencer empire!", Theme.Colors.Yellow, 6)
		end
		showGoal(s)
	end
	bar.Visible = true
end

function Objective.Init(c: any)
	ctx = c
	local slot = ctx.ObjectiveSlot
	if not slot then
		return
	end
	waypoint = Waypoint.new(Theme.Colors.Yellow)

	bar = Theme.new("Frame", {
		Name = "Objective",
		BackgroundColor3 = Theme.Colors.Bg,
		BackgroundTransparency = 0.1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.new(0, 610, 1, 0),
		Visible = false,
		Parent = slot,
	})
	Theme.Corner(bar, 14)
	Theme.Stroke(bar, Theme.Colors.Dark, 4)
	Theme.new("UIScale", { Name = "Pop", Parent = bar })

	local track = Theme.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ClipsDescendants = true,
		Parent = bar,
	})
	Theme.Corner(track, 14)
	fill = Theme.new("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.35,
		Size = UDim2.fromScale(0, 1),
		Parent = track,
	})
	Theme.Corner(fill, 14)
	fillGrad = Theme.new("UIGradient", { Parent = fill })

	stepChip = Theme.new("Frame", {
		BackgroundColor3 = Theme.Colors.Yellow,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 6, 0.5, 0),
		Size = UDim2.fromOffset(64, 32),
		Visible = false,
		ZIndex = 2,
		Parent = bar,
	})
	Theme.Corner(stepChip, 10)
	Theme.Stroke(stepChip, Theme.Colors.Dark, 2)
	stepLabel = Theme.Label({ Text = "1/8", TextSize = 20, TextColor3 = Theme.Colors.Dark, TextStrokeTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 3, Parent = stepChip })

	textLabel = Theme.Label({
		Text = "",
		TextSize = 19,
		TextStrokeTransparency = 0,
		TextWrapped = true,
		TextScaled = false,
		ZIndex = 2,
		Parent = bar,
	})
	Theme.new("UITextSizeConstraint", { MaxTextSize = 19, MinTextSize = 12, Parent = textLabel })
	textLabel.TextScaled = true

	rewardLabel = Theme.Label({
		Text = "",
		TextSize = 18,
		TextColor3 = Theme.Colors.Yellow,
		TextStrokeTransparency = 0,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -48, 0.5, 0),
		Size = UDim2.fromOffset(96, 30),
		Visible = false,
		ZIndex = 2,
		Parent = bar,
	})
	skipBtn = Theme.Button({
		Text = "✕",
		Color = Theme.Colors.Grey,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -6, 0.5, 0),
		Size = UDim2.fromOffset(34, 32),
		TextSize = 18,
		Radius = 10,
		ZIndex = 3,
		Parent = bar,
		Callback = function()
			ctx.Confirm("SKIP TUTORIAL?", "You can still find everything in the menu on the left.", "SKIP", Theme.Colors.Grey, function()
				ctx.Fire("TutorialSkip")
			end)
		end,
	})
	skipBtn.Visible = false

	ctx.SnapshotChanged:Connect(function(s)
		pcall(refresh, s)
	end)
	if ctx.Snapshot then
		pcall(refresh, ctx.Snapshot)
	end
end

return Objective
