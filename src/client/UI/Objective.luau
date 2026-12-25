-- Objective bar (top center, under the status/timer pills; big ✕ hides it for good), one slot for two things:
--  * Tutorial (snapshot.Tutorial = { Id, Index, Total, Reward?, Text? }): current step, reward,
--    a beam to the target in the world and a glow on the HUD button to press.
--  * After the tutorial: "next goal" progress bar, cash vs. the cheapest building you can buy next
--    ("$420 / $750 -> Ring Light Tower (+10% income)"), or Rebirth when everything is built.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Theme = require(script.Parent.Theme)
local Waypoint = require(script.Parent.Waypoint)

local BasePlan = Config.BasePlan
local CLAIM_HINT_LEVEL = 10 -- below this level the goals bar reminds of unclaimed rewards

local Objective = {}

local player = Players.LocalPlayer
local ctx: any
local bar: Frame
local track: Frame
local fill: Frame
local fillGrad: UIGradient
local stepChip: Frame
local stepLabel: TextLabel
local textLabel: TextLabel
local rewardLabel: TextLabel
local skipBtn: TextButton
local toggleBtn: TextButton
local waypoint: any
local collapsed = false
local inTutorial = false
local glow: UIStroke? = nil
local lastStepId: string? = nil -- step + what the bar points at
local lastIndex = 0
local lastGoalWaypointKey: string? = nil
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

-- the base is built with buy circles on the floor: "BuyButton_<id>" models in my plot
local function buyButton(buildingId: string): () -> Instance?
	return function()
		local plot = myPlot()
		return plot and plot:FindFirstChild("BuyButton_" .. buildingId, true)
	end
end

-- Can I walk there? A crate behind a level gate is no goal.
local function reachable(pos: Vector3): boolean
	local map = workspace:FindFirstChild("Map")
	local zones = map and map:FindFirstChild("Zones")
	if zones then
		for _, z in zones:GetChildren() do
			local c, hx, hz = z:GetAttribute("Center"), z:GetAttribute("HalfX"), z:GetAttribute("HalfZ")
			if c and hx and hz and pos.Y >= c.Y - 40 and math.abs(pos.X - c.X) <= hx and math.abs(pos.Z - c.Z) <= hz then
				return Config.PlayerFameUnlocked(player, z:GetAttribute("MinLevel") or 0)
			end
		end
	end
	return true
end

-- asked every frame by the beam, so the answer is kept for a moment
local crateFound: Instance? = nil
local crateFoundAt = -1
local function nearestMapCrate(): Instance?
	if os.clock() - crateFoundAt < 0.3 and (not crateFound or crateFound.Parent) then
		return crateFound
	end
	crateFoundAt, crateFound = os.clock(), nil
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
			if d < bestDist and reachable(part.Position) then
				best, bestDist = m, d
			end
		end
	end
	crateFound = best
	return best
end

local function crateDropZone(): Instance?
	local plot = myPlot()
	if not plot then
		return nil
	end
	return plot:FindFirstChild("CrateDropZone") or plot:FindFirstChild("CrateDropZone", true)
end

local function iterBaseCrates(s: any): { { padIdx: number, crateId: string, unlockAt: number } }
	local out = {}
	if not s or type(s.BaseCrates) ~= "table" then
		return out
	end
	local padLimit = tonumber(s.UnboxPadCount) or (Config.Game.BaseUnboxPads or 4)
	for k, entry in s.BaseCrates do
		if type(entry) == "table" and (entry.CrateId or entry.Id) then
			local idx = tonumber(entry.PadIndex) or tonumber(k) or 1
			if idx >= 1 and idx <= padLimit then
				table.insert(out, {
					padIdx = idx,
					crateId = tostring(entry.CrateId or entry.Id),
					unlockAt = tonumber(entry.UnlockAt) or 0,
				})
			end
		end
	end
	table.sort(out, function(a, b)
		return a.padIdx < b.padIdx
	end)
	return out
end

local function findUnboxPad(padIdx: number?): Instance?
	local plot = myPlot()
	if not plot then
		return nil
	end
	if padIdx then
		local direct = plot:FindFirstChild("UnboxPad_" .. tostring(padIdx), true)
		if direct then
			return direct
		end
		local pads = plot:FindFirstChild("UnboxPads", true)
		if pads then
			for _, child in pads:GetChildren() do
				if tonumber(child:GetAttribute("PadIndex")) == padIdx or child.Name == tostring(padIdx) or child.Name == ("UnboxPad_" .. tostring(padIdx)) then
					return child
				end
			end
		end
		local crates = plot:FindFirstChild("UnboxCrates", true)
		if crates then
			for _, child in crates:GetChildren() do
				if tonumber(child:GetAttribute("PadIndex")) == padIdx then
					return child
				end
			end
		end
	end
	return nil
end

local function readyUnboxPad(): Instance?
	local plot = myPlot()
	if not plot then
		return nil
	end
	local now = Theme.Now()
	local s = ctx and ctx.Snapshot
	if s then
		for _, entry in iterBaseCrates(s) do
			if now >= entry.unlockAt then
				local pad = findUnboxPad(entry.padIdx)
				if pad then
					return pad
				end
			end
		end
	end
	local cratesFolder = plot:FindFirstChild("UnboxCrates", true)
	if cratesFolder then
		local firstChild: Instance? = nil
		for _, child in cratesFolder:GetChildren() do
			if not firstChild then
				firstChild = child
			end
			local unlockAt = tonumber(child:GetAttribute("UnlockAt"))
			if child:GetAttribute("Ready") == true or (unlockAt and now >= unlockAt) then
				return child
			end
		end
		if firstChild then
			return firstChild
		end
	end
	local padsFolder = plot:FindFirstChild("UnboxPads", true)
	if padsFolder then
		for _, child in padsFolder:GetChildren() do
			local unlockAt = tonumber(child:GetAttribute("UnlockAt"))
			local prompt = child:FindFirstChildWhichIsA("ProximityPrompt", true)
			if child:GetAttribute("Ready") == true or (unlockAt and now >= unlockAt) or child:GetAttribute("Occupied") == true or (prompt and prompt.Enabled) then
				return child
			end
		end
		local firstPad = padsFolder:FindFirstChildWhichIsA("BasePart") or padsFolder:FindFirstChildWhichIsA("Model")
		if firstPad then
			return firstPad
		end
	end
	return crateDropZone()
end

local function isNearOwnPlot(): boolean
	local plot = myPlot()
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not plot or not root then
		return false
	end
	local dz = crateDropZone()
	local refPos = if dz and dz:IsA("BasePart") then dz.Position elseif dz and dz:IsA("Model") then dz:GetPivot().Position else plot:GetPivot().Position
	return (root.Position - refPos).Magnitude <= 95
end

local function nearestMapCrateDistance(): number
	local m = nearestMapCrate()
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not m or not root then
		return math.huge
	end
	local part = if m:IsA("Model") then (m.PrimaryPart or m:FindFirstChildWhichIsA("BasePart", true)) elseif m:IsA("BasePart") then m else nil
	return if part then (part.Position - root.Position).Magnitude else math.huge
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
-- Build = the step wants this base upgrade: while it is too expensive the bar leads to the money instead
type Step = { Text: string, Target: (() -> Instance?)?, Label: string?, Button: { string }?, Build: string? }
local MISSIONS_BUTTON = { "Menu", "Dock", "Missions" }

local function steps(): { [string]: Step }
	return {
		pickup_crate = { Text = "Grab a free crate lying on the road!", Target = nearestMapCrate, Label = "📦 FREE CRATE" },
		deliver_crate = { Text = "Bring your crate back to your Base Drop-Off!", Target = crateDropZone, Label = "🏠 DROP OFF" },
		open_base_crate = { Text = "Press [E] on your glowing Unboxing Pad to open it!", Target = readyUnboxPad, Label = "🎁 OPEN CRATE" },
		see_influencer = { Text = "Go see your new influencer at your base", Target = myInfluencer, Label = "🎥 YOUR INFLUENCER" },
		collect_cash = { Text = "Step on the green pad to collect your cash", Target = collector, Label = "💰 COLLECT" },
		claim_rewards = { Text = "Open Missions and claim your rewards!", Button = MISSIONS_BUTTON },
		buy_studio = { Build = "studio_basic", Text = "Step into the glowing Starter Studio circle in your base", Target = buyButton("studio_basic"), Label = "🎥 BUILD STUDIO" },
		buy_crate = { Text = "Buy a Cardboard Crate in the Crate Shop" .. Theme.KeyHint("C"), Target = shopZone, Label = "🛒 CRATE SHOP", Button = { "Menu", "Dock", "Crates" } },
		buy_gate_lock = { Build = "gate", Text = "Step into the Main Gate circle, then lock your base" .. Theme.KeyHint("L"), Target = buyButton("gate"), Label = "🚪 GATE", Button = { "ActionBar", "Inner", "Lock" } },
		ride_scooter = { Text = "Spawn your scooter and ride it" .. Theme.KeyHint("F"), Button = { "ActionBar", "Inner", "Car" } },
		buy_hq = { Build = "main", Text = "Build your HQ to earn even more!", Target = buyButton("main"), Label = "🏢 BUILD HQ" },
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

-- returns (title, price) of the next thing to save up for
-- cheapest base upgrade available right now, shaped like a building def (Id, Name, Price, Perk)
local function nextBaseUpgrade(s: any): any
	local id, level, price = BasePlan.Cheapest(s)
	if not id then
		return nil
	end
	return { Id = id, Name = BasePlan.StepName(id, level), Price = price, Perk = BasePlan.Describe(id, level) }
end

-- returns (title, price) of the next thing to save up for
function Objective.NextGoal(s: any): (string, number)
	local best = nextBaseUpgrade(s)
	if best then
		return string.format("%s (%s)", best.Name, best.Perk), best.Price
	end
	local cost = s.RebirthCost or Config.Game.RebirthBaseCost * ((s.Rebirths or 0) + 1)
	return "Rebirth (permanent income boost)", cost
end

----------------------------------------------------------------------
-- Rendering
----------------------------------------------------------------------
local function setGoalWaypoint(key: string, target: any, label: string?, button: { string }?)
	if lastGoalWaypointKey ~= key then
		lastGoalWaypointKey = key
		setGlow(if button then hudButton(button) else nil)
		waypoint:SetTarget(target, label)
	elseif label and waypoint.Label ~= label then
		waypoint.Label = label
	end
end

-- rewards waiting in Missions (tutorial steps, level-ups)
local function pendingRewards(s: any): number
	local m = s.Missions
	return if type(m) == "table" and type(m.Pending) == "table" then #m.Pending else 0
end

local BAR_W = 480

-- One fixed layout (no collapsing into a 🎯 icon any more). The big X is always there:
-- it skips the tutorial / hides the goals bar for good (server saves ObjectiveHidden).
local function applyCollapseLayout()
	collapsed = false
	bar.Size = UDim2.new(0, BAR_W, 1, 0)
	textLabel.Visible = true
	track.Visible = true
	if not inTutorial then
		textLabel.Position = UDim2.fromOffset(14, 0)
		textLabel.Size = UDim2.new(1, -62, 1, -8)
		textLabel.TextXAlignment = Enum.TextXAlignment.Center
	end
	toggleBtn.Visible = false
	skipBtn.Visible = true
end

local function showTutorial(t: any, s: any)
	lastGoalWaypointKey = nil
	inTutorial = true
	applyCollapseLayout()
	local defs = steps()
	local id = tostring(t.Id or "")
	serverTarget = if typeof(t.Target) == "Vector3" then t.Target else nil
	local def: Step? = defs[id]
	local text = if type(t.Text) == "string" and t.Text ~= "" then t.Text elseif def then def.Text else id
	-- where to point: the step itself, or the money for it
	local mode, target, label, button = "step", def and def.Target, def and def.Label, def and def.Button
	if def and def.Build and BasePlan.Level(s, def.Build) == 0 then
		button = nil -- the Lock button only makes sense with a gate
		local price, cash = BasePlan.Price(def.Build, 1) or 0, s.Cash or 0
		if cash < price then
			local name = BasePlan.ById[def.Build].Name
			if pendingRewards(s) > 0 then
				mode, target, label, button = "claim", nil, nil, MISSIONS_BUTTON
				text = string.format("%s costs %s. Claim rewards in Missions!", name, Theme.Money(price))
			else
				mode, target, label = "save", collector, "💰 COLLECT"
				text = string.format("%s %s / %s. Use the green pad!", name, Theme.Money(cash), Theme.Money(price))
			end
		end
	elseif def and def.Build then
		target, label = nil, nil -- built, only the button is left
	end
	if Theme.IsTouch() then
		-- no keyboard: "Press [E] on" -> "Tap", drop "(F)" and "(L)"
		text = text:gsub("Press %[E%] on", "Tap"):gsub(" %(%u%)", "")
	end
	stepChip.Visible = true
	stepLabel.Text = string.format("%d/%d", tonumber(t.Index) or 1, tonumber(t.Total) or 8)
	local reward = if t.Reward ~= nil then tostring(t.Reward) else ""
	rewardLabel.Text = if reward ~= "" then "🎁 " .. reward else ""
	rewardLabel.Visible = reward ~= ""
	skipBtn.Visible = true
	textLabel.Text = text
	textLabel.Position = UDim2.fromOffset(64, 0)
	textLabel.Size = UDim2.new(1, if reward ~= "" then -190 else -110, 1, -6)
	textLabel.TextXAlignment = Enum.TextXAlignment.Left
	local idx, total = tonumber(t.Index) or 1, math.max(1, tonumber(t.Total) or 8)
	fill.Size = UDim2.fromScale(math.clamp((idx - 1) / total, 0, 1), 1)
	fillGrad.Color = ColorSequence.new(Theme.Colors.Yellow, Theme.Colors.Orange)

	local key = id .. ":" .. mode .. ":" .. (if button then "button" else "")
	if key ~= lastStepId then
		if idx > lastIndex and lastIndex > 0 then
			Theme.PlaySound("Win", 0.35, 1.4)
			ctx.Effects.FloatText("✅ STEP DONE!", Theme.Colors.Yellow, UDim2.new(0.5, 0, 0, 115))
		end
		lastStepId, lastIndex = key, idx
		local pop = bar:FindFirstChild("Pop") :: UIScale
		pop.Scale = 1.12
		Theme.Tween(pop, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
		waypoint:SetTarget(function()
			local inst = if target then target() else nil
			return inst or (if mode == "step" then serverTarget else nil)
		end, label)
		setGlow(if button then hudButton(button) else nil)
	end
end

local function bestCheapestBuilding(s: any): any
	return nextBaseUpgrade(s)
end

local function bestNextHauler(s: any): any
	if not ctx.HasBuildingKind("Garage") then
		return nil
	end
	local ownedVehicles = if type(s.Vehicles) == "table" then s.Vehicles else {}
	local passes = if type(s.Passes) == "table" then s.Passes else {}
	local maxOwnedSlots = 1
	for _, v in Config.VehicleList do
		if ownedVehicles[v.Id] or (v.GamePass and passes[v.GamePass]) then
			maxOwnedSlots = math.max(maxOwnedSlots, tonumber(v.CrateSlots) or 1)
		end
	end
	local best = nil
	for _, v in Config.VehicleList do
		if not v.GamePass and not ownedVehicles[v.Id] and (v.CrateSlots or 0) > maxOwnedSlots then
			if not best or v.Price < best.Price then
				best = v
			end
		end
	end
	return best
end

local function showGoal(s: any)
	inTutorial = false
	stepChip.Visible = false
	rewardLabel.Visible = false
	applyCollapseLayout()
	if lastStepId ~= nil then
		lastStepId = nil
		setGlow(nil)
		waypoint:SetTarget(nil)
		lastGoalWaypointKey = nil
	end

	local now = Theme.Now()
	local baseCrates = iterBaseCrates(s)

	-- Priority 1: ready crate at base unboxing pad
	for _, entry in baseCrates do
		if now >= entry.unlockAt then
			local crate = Config.Crates[entry.crateId]
			local crateName = if crate then crate.Name else "Crate"
			Theme.Tween(fill, 0.3, { Size = UDim2.fromScale(1, 1) })
			fillGrad.Color = ColorSequence.new(Theme.Colors.Green, Theme.Colors.GreenDark)
			textLabel.Text = "🎁 " .. crateName .. " READY at your base! Go open it!"
			local padIdx = entry.padIdx
			setGoalWaypoint("ready:" .. tostring(padIdx), function()
				return findUnboxPad(padIdx) or crateDropZone()
			end, "🎁 OPEN!")
			return
		end
	end

	-- Priority 2: carrying crates in trunk
	local carried = if type(s.CarriedCrates) == "table" then s.CarriedCrates else nil
	local carriedCount = if carried then (tonumber(carried.Count) or 0) else 0
	if carriedCount > 0 then
		local carriedMax = math.max(1, tonumber(carried and carried.Max) or 1)
		if carriedCount >= carriedMax then
			Theme.Tween(fill, 0.3, { Size = UDim2.fromScale(1, 1) })
			fillGrad.Color = ColorSequence.new(Theme.Colors.Yellow, Theme.Colors.Green)
			textLabel.Text = string.format("🏠 Trunk FULL (%d/%d)! Drive to Base Drop-Off!", carriedCount, carriedMax)
			setGoalWaypoint("full_trunk", crateDropZone, "🏠 DROP OFF")
		else
			Theme.Tween(fill, 0.3, { Size = UDim2.fromScale(math.clamp(carriedCount / carriedMax, 0.1, 1), 1) })
			fillGrad.Color = ColorSequence.new(Theme.Colors.Cyan, Theme.Colors.Blue)
			textLabel.Text = string.format("📦 Carrying %d/%d crates — grab more or deliver to Base!", carriedCount, carriedMax)
			if isNearOwnPlot() or nearestMapCrate() == nil then
				setGoalWaypoint("carry_dropoff", crateDropZone, "🏠 DROP OFF")
			else
				setGoalWaypoint("carry_crate", function()
					return nearestMapCrate() or crateDropZone()
				end, "📦 FREE CRATE")
			end
		end
		return
	end

	-- Priority 3: a new player learns that level-ups pay out in Missions
	local waiting = pendingRewards(s)
	if waiting > 0 and (tonumber(s.Level) or 1) < CLAIM_HINT_LEVEL then
		Theme.Tween(fill, 0.3, { Size = UDim2.fromScale(1, 1) })
		fillGrad.Color = ColorSequence.new(Theme.Colors.Yellow, Theme.Colors.Orange)
		textLabel.Text = if waiting == 1 then "🎁 A reward is waiting for you in Missions!" else string.format("🎁 %d rewards are waiting for you in Missions!", waiting)
		setGoalWaypoint("claim", nil, nil, MISSIONS_BUTTON)
		return
	end

	-- Priority 4: smart progression milestone (next building or next hauler vehicle)
	local cash = s.Cash or 0
	local bestBuilding = bestCheapestBuilding(s)
	local bestHauler = bestNextHauler(s)
	local title, price
	if bestHauler and (not bestBuilding or (cash < bestBuilding.Price and bestHauler.Price <= bestBuilding.Price * 1.25) or bestHauler.Price < bestBuilding.Price) then
		title = string.format("%s (%d Crate Trunk!)", bestHauler.Name, bestHauler.CrateSlots)
		price = bestHauler.Price
	elseif bestBuilding then
		title = string.format("%s (%s)", bestBuilding.Name, bestBuilding.Perk)
		price = bestBuilding.Price
	else
		title, price = Objective.NextGoal(s)
	end

	local p = if price > 0 then math.clamp(cash / price, 0, 1) else 1
	Theme.Tween(fill, 0.3, { Size = UDim2.fromScale(p, 1) })
	if cash >= price then
		textLabel.Text = "🔨 BUILD NOW: " .. title
		fillGrad.Color = ColorSequence.new(Theme.Colors.Green, Theme.Colors.GreenDark)
	else
		textLabel.Text = string.format("%s / %s  →  %s", Theme.Money(cash), Theme.Money(price), title)
		fillGrad.Color = ColorSequence.new(Theme.Colors.Cash, Theme.Colors.Green)
	end

	if bestBuilding and cash >= bestBuilding.Price then
		setGoalWaypoint("build:" .. bestBuilding.Id, buyButton(bestBuilding.Id), "🔨 " .. string.upper(bestBuilding.Name))
	elseif #baseCrates == 0 and nearestMapCrateDistance() <= 400 then
		setGoalWaypoint("map_crate", nearestMapCrate, "📦 FREE CRATE")
	else
		setGoalWaypoint("none", nil)
	end
end

local hiddenApplied = false
local hiddenLocally = false

local function refresh(s: any)
	if s.ObjectiveHidden == true or hiddenLocally then
		if not hiddenApplied then
			hiddenApplied = true
			bar.Visible = false
			setGlow(nil)
			waypoint:SetTarget(nil)
			lastStepId = nil
			lastGoalWaypointKey = nil
		end
		return
	end
	if type(s.Tutorial) == "table" and s.Tutorial.Id then
		hadTutorial = true
		showTutorial(s.Tutorial, s)
	else
		if hadTutorial then
			hadTutorial = false
			setGlow(nil)
			ctx.Effects.Confetti(50)
			Theme.PlaySound("Win", 0.5)
			ctx.Toast("🎉 Tutorial complete! Your prize is waiting in Missions!", Theme.Colors.Yellow, 6)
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
		BackgroundTransparency = 0.05,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.new(0, BAR_W, 1, 0),
		Visible = false,
		Parent = slot,
	})
	Theme.Corner(bar, 14)
	Theme.Gradient(bar, Color3.fromRGB(52, 78, 170), Color3.fromRGB(24, 36, 88), 90)
	Theme.Stroke(bar, Theme.Colors.Yellow, 2.5, 0)
	Theme.new("UIScale", { Name = "Pop", Parent = bar })

	-- Razor-thin 2px progress hairline along bottom edge
	track = Theme.new("Frame", {
		Name = "Track",
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.8,
		BorderSizePixel = 0,
		Position = UDim2.new(0, 14, 1, -9),
		Size = UDim2.new(1, -46, 0, 6),
		ClipsDescendants = true,
		ZIndex = 2,
		Parent = bar,
	})
	Theme.Corner(track, 2)
	fill = Theme.new("Frame", {
		Name = "Fill",
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.05,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(0, 1),
		ZIndex = 3,
		Parent = track,
	})
	Theme.Corner(fill, 2)
	fillGrad = Theme.new("UIGradient", { Parent = fill })

	stepChip = Theme.new("Frame", {
		Name = "StepChip",
		BackgroundColor3 = Theme.Colors.Yellow,
		BackgroundTransparency = 0.84,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 8, 0.5, 0),
		Size = UDim2.fromOffset(48, 26),
		Visible = false,
		ZIndex = 2,
		Parent = bar,
	})
	Theme.Corner(stepChip, 8)
	Theme.Stroke(stepChip, Theme.Colors.Yellow, 1, 0.35)
	stepLabel = Theme.Label({
		Text = "1/8",
		Font = Theme.FontTitle,
		TextSize = 16,
		TextColor3 = Color3.fromRGB(255, 224, 102),
		TextStrokeTransparency = 1,
		TextWrapped = false,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 3,
		Parent = stepChip,
	})

	textLabel = Theme.Label({
		Text = "",
		Font = Theme.Font, -- Fredoka: long steps stay readable and fit
		TextSize = 20,
		TextColor3 = Color3.fromRGB(255, 255, 255),
		TextStrokeTransparency = 1,
		TextScaled = true,
		ZIndex = 2,
		Parent = bar,
	})

	Theme.Outline(textLabel, 1.8)
	Theme.new("UITextSizeConstraint", { MinTextSize = 11, MaxTextSize = 20, Parent = textLabel })

	rewardLabel = Theme.Label({
		Text = "",
		Font = Theme.FontTitle,
		TextSize = 15,
		TextColor3 = Color3.fromRGB(255, 218, 86),
		TextStrokeTransparency = 1,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -50, 0.5, 0),
		Size = UDim2.fromOffset(96, 22),
		Visible = false,
		ZIndex = 2,
		Parent = bar,
	})

	Theme.Outline(rewardLabel, 1.8)

	skipBtn = Theme.new("TextButton", {
		Name = "Skip",
		AutoButtonColor = false,
		BackgroundColor3 = Theme.Colors.Red,
		BackgroundTransparency = 0,
		Text = "✕",
		Font = Theme.FontTitle,
		TextSize = 22,
		TextColor3 = Color3.new(1, 1, 1),
		TextStrokeTransparency = 1,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 6, 0.5, 0),
		Size = UDim2.fromOffset(38, 38),
		Visible = false,
		ZIndex = 3,
		Parent = bar,
	})
	Theme.Corner(skipBtn, 19)
	Theme.Stroke(skipBtn, Color3.new(1, 1, 1), 2.5, 0)
	skipBtn.Activated:Connect(function()
		Theme.PlaySound("Click", 0.4)
		local title = if inTutorial then "SKIP TUTORIAL?" else "HIDE GOALS BAR?"
		local body = if inTutorial
			then "The tutorial bar disappears for good. Your earned rewards stay in Missions."
			else "The goals bar disappears for good."
		ctx.Confirm(title, body, if inTutorial then "SKIP" else "HIDE", Theme.Colors.Grey, function()
			-- hide right away; the server saves it (ObjectiveHidden) so it stays hidden after rejoin
			hiddenLocally = true
			bar.Visible = false
			setGlow(nil)
			waypoint:SetTarget(nil)
			ctx.Fire("TutorialSkip")
		end)
	end)

	toggleBtn = Theme.new("TextButton", {
		Name = "CollapseToggle",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Text = "–",
		Font = Theme.FontTitle,
		TextSize = 13,
		TextColor3 = Color3.fromRGB(154, 166, 204),
		TextStrokeTransparency = 1,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -4, 0.5, 0),
		Size = UDim2.fromOffset(20, 18),
		Visible = false,
		ZIndex = 3,
		Parent = bar,
	})
	toggleBtn.MouseEnter:Connect(function()
		toggleBtn.TextColor3 = Color3.new(1, 1, 1)
	end)
	toggleBtn.MouseLeave:Connect(function()
		toggleBtn.TextColor3 = Color3.fromRGB(154, 166, 204)
	end)
	toggleBtn.Activated:Connect(function()
		if inTutorial then
			return
		end
		Theme.PlaySound("Click", 0.4)
		collapsed = not collapsed
		applyCollapseLayout()
	end)

	ctx.SnapshotChanged:Connect(function(s)
		pcall(refresh, s)
	end)
	if ctx.Snapshot then
		pcall(refresh, ctx.Snapshot)
	end
	task.spawn(function()
		while true do
			task.wait(1)
			if ctx.Snapshot then
				pcall(refresh, ctx.Snapshot)
			end
		end
	end)
end

return Objective
