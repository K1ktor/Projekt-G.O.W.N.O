-- DinoNest: what players see and hear of the T-Rex nest on Dino Jungle (server: DinoNestService).
-- * the rex: its head (model RexHead of DinoJungleDecor) breathes, wakes up and looks around, lids and eye colour
-- * a sign over its head (sleeping / waking / watching) and the GO / STOP / FREEZE card while you are in the den
-- * HUD chip with the number of eggs while you are on the island; tap = beam to the nest
-- The rules run on the server; the head is only a picture of the phase it announces.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Plan = require(Shared:WaitForChild("DinoNestPlan"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Theme = require(script.Parent.Theme)
local Waypoint = require(script.Parent.Waypoint)
local MiniGameHud = require(script.Parent.MiniGameHud)
local WorldText = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("WorldText"))

local DinoNest = {}

local C = Config.DinoNest
local player = Players.LocalPlayer
local GREEN = Color3.fromRGB(90, 230, 110)
local ORANGE = Color3.fromRGB(255, 170, 50)
local RED = Color3.fromRGB(255, 70, 60)
local EYE = Color3.fromRGB(255, 215, 60)
local DRAW_DISTANCE = 450 -- studs from the nest: further away the head stands still
local HEAR_DISTANCE = 200
local ROAR_SECONDS = 1.4

local ctx: any
local state: Configuration
local chip: any
local card: any
local waypoint: any
local beamOn = false
local lastPhase = "Sleep"
local phaseSince = 0
local roarUntil = 0

type Rex = { Model: Model, Base: CFrame, Lids: { BasePart }, Eyes: { BasePart }, Jaw: BasePart?, JawOffset: CFrame, Sign: TextLabel }
local rex: Rex? = nil
local pitch, yaw = 0, 0

local function nestAt(): Vector3
	return (state:GetAttribute("Center") or Vector3.zero) + Plan.Nest
end

local function distance(): number
	local camera = workspace.CurrentCamera
	return if camera then (camera.CFrame.Position - nestAt()).Magnitude else math.huge
end

----------------------------------------------------------------------
-- The rex
----------------------------------------------------------------------
local function findRex(): Rex?
	if rex and rex.Model.Parent then
		return rex
	end
	rex = nil
	local map = workspace:FindFirstChild("Map")
	local model = map and map:FindFirstChild("RexHead", true)
	if not model or not model:IsA("Model") or not model.PrimaryPart then
		return nil
	end
	local found: Rex = { Model = model, Base = model:GetPivot(), Lids = {}, Eyes = {}, Jaw = nil, JawOffset = CFrame.identity, Sign = nil :: any }
	for _, p in model:GetChildren() do
		if p.Name == "Lid" then
			table.insert(found.Lids, p)
		elseif p.Name == "Eye" then
			table.insert(found.Eyes, p)
		elseif p.Name == "Jaw" then
			found.Jaw = p
			found.JawOffset = found.Base:ToObjectSpace(p.CFrame)
		end
	end
	local bb = Theme.new("BillboardGui", {
		Name = "RexSign",
		Size = UDim2.fromScale(26, 11),
		StudsOffsetWorldSpace = Vector3.new(0, 19, 0),
		LightInfluence = 0,
		MaxDistance = 260,
		Adornee = model.PrimaryPart,
		Parent = model.PrimaryPart,
	})
	WorldText.Label(bb, WorldText.Priority.Alert, true)
	found.Sign = Theme.Label({ Text = "", TextScaled = true, Size = UDim2.fromScale(1, 1), Parent = bb })
	rex = found
	return found
end

local function dressRex(r: Rex, phase: string)
	local awake = phase == "Look"
	for _, lid in r.Lids do
		lid.Transparency = if awake then 1 else 0
	end
	for _, eye in r.Eyes do
		eye.Color = if awake then RED else EYE
	end
	-- the rules hang in the world: a new player sees them before walking in
	r.Sign.Text = if awake then "👁️ FREEZE! 👁️" elseif phase == "Stir" then "❗ STOP! ❗" else "💤\nSNEAK IN AND STEAL AN EGG!"
	r.Sign.TextColor3 = if awake then RED elseif phase == "Stir" then ORANGE else Color3.new(1, 1, 1)
end

local function moveRex(dt: number)
	if distance() > DRAW_DISTANCE then
		return
	end
	local r = findRex()
	if not r then
		return
	end
	local t = Theme.Now()
	local wantPitch, wantYaw, shake, jaw = 0, 0, 0, 0
	if t < roarUntil then
		wantPitch, shake, jaw = 24, 1.2, 24
	elseif lastPhase == "Look" then
		wantPitch = 17
		wantYaw = math.sin((t - phaseSince) * 2.4) * 24
	elseif lastPhase == "Stir" then
		wantPitch, shake = 4, 0.8
	else
		wantPitch = math.sin(t * 1.6) * 1.3 -- breathing
	end
	local k = 1 - math.exp(-dt * 9)
	pitch += (wantPitch - pitch) * k
	yaw += (wantYaw - yaw) * k
	local cf = r.Base * CFrame.Angles(math.rad(pitch), math.rad(yaw), math.rad(math.sin(t * 45) * shake))
	r.Model:PivotTo(cf)
	if r.Jaw then
		-- hinge at the back of the mouth
		local hinge = CFrame.new(0, 0, r.Jaw.Size.Z / 2)
		r.Jaw.CFrame = cf * r.JawOffset * hinge * CFrame.Angles(math.rad(-jaw), 0, 0) * hinge:Inverse()
	end
end

local function onCaught(at: any)
	roarUntil = Theme.Now() + ROAR_SECONDS
	if typeof(at) ~= "Vector3" or distance() > HEAR_DISTANCE * 1.5 then
		return
	end
	Theme.PlaySound("RexRoar", 0.9)
	if ctx.Juice == nil or ctx.Juice.GetQuality() > 0 then
		ctx.Effects.Shake(0.7, 1.2)
	end
end

----------------------------------------------------------------------
-- HUD
----------------------------------------------------------------------
local function refresh()
	local phase = state:GetAttribute("Phase") or "Sleep"
	local near = distance() < HEAR_DISTANCE
	if phase ~= lastPhase then
		lastPhase = phase
		phaseSince = Theme.Now()
		if near and phase == "Stir" then
			Theme.PlaySound("RexGrowl", 0.6)
		elseif player:GetAttribute("InDinoNest") and phase == "Look" then
			Theme.PlaySound("AlarmBeep", 0.35, 0.8)
		elseif player:GetAttribute("InDinoNest") and phase == "Sleep" then
			Theme.PlaySound("Select", 0.5)
		end
	end
	local r = if near or distance() < DRAW_DISTANCE then findRex() else nil
	if r then
		dressRex(r, phase)
	end

	if player:GetAttribute("InDinoNest") then
		local egg = player:GetAttribute("CarryingDinoEgg")
		if phase == "Look" then
			local left = (tonumber(state:GetAttribute("PhaseEndsAt")) or 0) - Theme.Now()
			card.Show({ Title = "🛑 FREEZE!", Text = "Don't move, it is looking!", Color = RED, Left = left / C.LookMax })
		elseif phase == "Stir" then
			card.Show({ Title = "⚠️ STOP!", Text = "It is waking up...", Color = ORANGE })
		else
			card.Show({ Title = "🏃 GO!", Text = if egg then "Get the egg out of the den!" else "Sneak to an egg while it sleeps", Color = GREEN })
		end
	else
		card.Hide()
	end

	if player:GetAttribute("Zone") == C.ZoneId then
		local eggs = tonumber(state:GetAttribute("Eggs")) or 0
		chip.Set(if eggs == 0 then "🥚 T-Rex nest: new eggs soon" else ("🥚 T-Rex nest: %d egg%s%s"):format(eggs, if eggs == 1 then "" else "s", if state:GetAttribute("Golden") then " + 👑 GOLDEN" else ""))
	else
		chip.Set(nil)
		beamOn = false
	end
	waypoint:SetTarget(if beamOn and not player:GetAttribute("InDinoNest") then nestAt() else nil, "🥚 T-REX NEST")
end

function DinoNest.Init(c: any)
	ctx = c
	if not C.Enabled then
		return
	end
	waypoint = Waypoint.new(ORANGE)
	card = MiniGameHud.Card(ctx, "DinoNestCard")
	chip = MiniGameHud.Chip(ctx, "DinoNestChip", ORANGE, 8, function()
		beamOn = not beamOn
	end)
	task.spawn(function()
		state = ReplicatedStorage:WaitForChild("DinoNestState") :: Configuration
		Remotes.Event("DinoNestCaught").OnClientEvent:Connect(onCaught)
		-- the warning must not wait for the next tick
		state:GetAttributeChangedSignal("Phase"):Connect(refresh)
		player:GetAttributeChangedSignal("InDinoNest"):Connect(refresh)
		RunService.RenderStepped:Connect(moveRex)
		while true do
			refresh()
			task.wait(0.1)
		end
	end)
end

return DinoNest
