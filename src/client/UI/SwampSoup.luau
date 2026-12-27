-- SwampSoup: what players see and hear of Mudrick's soup on Grumble Swamp (server: SwampSoupService).
-- * Mudrick (model of GrumbleSwampDecor): breathes, shouts his order over his head, eats, sleeps
-- * card with the recipe and what to do next, close to the pot or with ingredients on your head
-- * beam to the nearest ingredient he still wants, or to the pot; tap the HUD chip = beam on / off
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Plan = require(Shared:WaitForChild("SwampSoupPlan"))
local Theme = require(script.Parent.Theme)
local Waypoint = require(script.Parent.Waypoint)
local MiniGameHud = require(script.Parent.MiniGameHud)
local WorldText = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("WorldText"))

local SwampSoup = {}

local C = Config.SwampSoup
local player = Players.LocalPlayer
local LIME = Color3.fromRGB(200, 255, 90)
local GREEN = Color3.fromRGB(90, 230, 110)
local WHITE = Color3.new(1, 1, 1)
local DRAW_DISTANCE = 450
local HEAR_DISTANCE = 220
local JOIN_DISTANCE = 130 -- this close to the pot the card and the beam come up by themselves
local SHOUT_SECONDS = 9
local SHOUTS = { "WHERE IS MY SOUP?!", "I SMELL A VISITOR. GOOD. CARRY THIS!", "NOT THAT ONE! ...OK, THAT ONE.", "GET OFF MY MUD! AFTER THE SOUP!", "HURRY UP, I AM GETTING THIN!" }

local ctx: any
local state: Configuration
local chip: any
local card: any
local waypoint: any
local beamChoice: boolean? = nil -- set by tapping the chip; nil = automatic
local lastPhase = "Nap"
local shoutAt = 0
local shoutIndex = 0

type Beast = { Model: Model, Base: CFrame, Jaw: BasePart?, JawOffset: CFrame, Lids: { BasePart }, Bubble: TextLabel }
local beast: Beast? = nil

local function potAt(): Vector3
	return (state:GetAttribute("Center") or Vector3.zero) + Plan.Pot
end

local function distance(): number
	local camera = workspace.CurrentCamera
	return if camera then (camera.CFrame.Position - potAt()).Magnitude else math.huge
end

local function rootPart(): BasePart?
	local char = player.Character
	return char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function recipe(): string
	local list = {}
	for i, def in Plan.Ingredients do
		local need = tonumber(state:GetAttribute("Need_" .. i)) or 0
		local have = tonumber(state:GetAttribute("Have_" .. i)) or 0
		if need > 0 then
			table.insert(list, if have >= need then def.Icon .. "✅" else ("%s %d/%d"):format(def.Icon, have, need))
		end
	end
	return table.concat(list, "  ")
end

----------------------------------------------------------------------
-- Mudrick
----------------------------------------------------------------------
local function findBeast(): Beast?
	if beast and beast.Model.Parent then
		return beast
	end
	beast = nil
	local map = workspace:FindFirstChild("Map")
	local model = map and map:FindFirstChild("Mudrick", true)
	if not model or not model:IsA("Model") or not model.PrimaryPart then
		return nil
	end
	local base = model:GetPivot()
	local jaw = model:FindFirstChild("MudrickJaw") :: BasePart?
	local lids = {}
	for _, p in model:GetChildren() do
		if p.Name == "MudrickLid" then
			table.insert(lids, p)
		end
	end
	local bb = Theme.new("BillboardGui", {
		Name = "MudrickBubble",
		Size = UDim2.fromScale(62, 9),
		StudsOffsetWorldSpace = Vector3.new(0, 24, 0),
		LightInfluence = 0,
		MaxDistance = 320,
		Adornee = model.PrimaryPart,
		Parent = model.PrimaryPart,
	})
	WorldText.Label(bb, WorldText.Priority.Alert, true)
	local bubble = Theme.Label({ Text = "", TextScaled = true, TextColor3 = LIME, Size = UDim2.fromScale(1, 1), Parent = bb })
	beast = { Model = model, Base = base, Jaw = jaw, JawOffset = if jaw then base:ToObjectSpace(jaw.CFrame) else CFrame.identity, Lids = lids, Bubble = bubble }
	return beast
end

local function moveBeast()
	if distance() > DRAW_DISTANCE then
		return
	end
	local b = findBeast()
	if not b then
		return
	end
	local t = Theme.Now()
	local lift, tilt, open = math.sin(t * 1.4) * 0.5, 0, 0
	if lastPhase == "Cook" then
		lift, open = math.abs(math.sin(t * 7)) * 1.5, math.abs(math.sin(t * 9)) * 5
	elseif lastPhase == "Collect" and t < shoutAt + 1.6 then
		tilt, open = math.sin(t * 24) * 1.4, 2 + math.abs(math.sin(t * 11)) * 4
	end
	local cf = b.Base * CFrame.new(0, lift, 0) * CFrame.Angles(0, 0, math.rad(tilt))
	b.Model:PivotTo(cf)
	if b.Jaw then
		b.Jaw.CFrame = cf * b.JawOffset * CFrame.new(0, -open, 0)
	end
end

local function talk()
	local b = if distance() < DRAW_DISTANCE then findBeast() else nil
	if not b then
		return
	end
	local t = Theme.Now()
	local text = ""
	if lastPhase == "Nap" then
		text = "💤 z z z"
	elseif lastPhase == "Cook" then
		text = "😋 NOM NOM NOM"
	else
		if t > shoutAt + SHOUT_SECONDS then
			shoutAt = t
			shoutIndex = shoutIndex % #SHOUTS + 1
			if distance() < HEAR_DISTANCE and shoutIndex % 2 == 1 then
				Theme.PlaySound("MudrickShout", 0.35)
			end
		end
		text = if t < shoutAt + 4 then SHOUTS[math.max(1, shoutIndex)] else recipe()
	end
	if b.Bubble.Text ~= text then
		b.Bubble.Text = text
	end
	for _, lid in b.Lids do -- closed eyes = a big lid
		lid.Size = if lastPhase == "Nap" then Vector3.new(11.6, 10.6, 11.4) else Vector3.new(10.6, 6, 10.4)
	end
end

----------------------------------------------------------------------
-- HUD
----------------------------------------------------------------------
-- closest ingredient to pick up
local function nearestItem(from: Vector3): Vector3?
	local folder = workspace:FindFirstChild("SwampIngredients")
	local best, bestD = nil, math.huge
	for _, m in if folder then folder:GetChildren() else {} do
		local at = m:GetPivot().Position
		local d = (at - from).Magnitude
		if d < bestD then
			best, bestD = at, d
		end
	end
	return best
end

local function refresh()
	local phase = state:GetAttribute("Phase") or "Nap"
	if phase ~= lastPhase then
		if phase == "Collect" then
			shoutAt = 0
		end
		lastPhase = phase
	end
	talk()

	if player:GetAttribute("Zone") ~= C.ZoneId then
		chip.Set(nil)
		card.Hide()
		waypoint:SetTarget(nil)
		beamChoice = nil
		return
	end
	local root = rootPart()
	local from = if root then root.Position else Vector3.zero
	local items = tonumber(player:GetAttribute("SoupItems")) or 0
	local joined = items > 0 or (root ~= nil and (from - potAt()).Magnitude < JOIN_DISTANCE)
	local left = (tonumber(state:GetAttribute("EndsAt")) or 0) - Theme.Now()

	local target, label = nil, ""
	if phase == "Collect" then
		chip.Set("🍲 Mudrick wants: " .. recipe())
		local item = if root then nearestItem(from) else nil
		if items >= C.CarryMax or (items > 0 and not item) then
			target, label = potAt() + Vector3.new(0, Plan.PotTop, 0), "🍲 THROW THEM IN"
		elseif item then
			target, label = item, "PICK UP"
		end
		if joined then
			card.Show({
				Title = recipe(),
				Text = if items >= C.CarryMax then "🏃 Bring them to the pot!" elseif items > 0 then ("You carry %d/%d, get more or go to the pot"):format(items, C.CarryMax) else "Find these and throw them in the pot!",
				Color = if items > 0 then GREEN else LIME,
			})
		else
			card.Hide()
		end
	elseif phase == "Cook" then
		chip.Set("🍲 Mudrick is eating...")
		if joined then
			card.Show({ Title = "😋 SOUP IS READY!", Text = "Prizes come flying out in a moment...", Color = GREEN, Left = left / C.CookSeconds })
		else
			card.Hide()
		end
	else
		chip.Set(if left > 0 then "💤 Mudrick is hungry again in " .. Theme.Time(math.ceil(left)) else "💤 Mudrick is asleep")
		card.Hide()
	end
	local beam = beamChoice
	if beam == nil then
		beam = joined
	end
	waypoint:SetTarget(if beam then target else nil, label)
end

function SwampSoup.Init(c: any)
	ctx = c
	if not C.Enabled then
		return
	end
	waypoint = Waypoint.new(LIME)
	card = MiniGameHud.Card(ctx, "SwampSoupCard")
	chip = MiniGameHud.Chip(ctx, "SwampSoupChip", LIME, 8, function()
		if beamChoice == nil then
			local root = rootPart()
			beamChoice = not ((tonumber(player:GetAttribute("SoupItems")) or 0) > 0 or (root ~= nil and (root.Position - potAt()).Magnitude < JOIN_DISTANCE))
		else
			beamChoice = not beamChoice
		end
	end)
	task.spawn(function()
		state = ReplicatedStorage:WaitForChild("SwampSoupState") :: Configuration
		RunService.RenderStepped:Connect(moveBeast)
		while true do
			refresh()
			task.wait(0.15)
		end
	end)
end

return SwampSoup
