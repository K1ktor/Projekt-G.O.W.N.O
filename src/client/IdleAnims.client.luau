-- IdleAnims.client: endless small animations that every client plays for itself, only for things near the camera.
-- The server just tags the models. As server tweens each of them was sent to every player all the time: two moving
-- parts per influencer in every base, two per map crate, the pulse of every buy circle.
--   AnimInfluencer (model)  head bobs, right arm swings (parts with the attribute Anim = Head / Arm)
--                           during Influencer Disco (attribute ChaosShow on my player) the whole model dances instead
--   AnimCrate (model)       landed map crate bobs and spins
--   AnimPulse (part)        ring of a buy circle grows and fades (attribute PulseTo = diameter)
--   MutationGlow (Highlight)  outline of mutated influencers, off when far away
--   ShinyTitle (UIGradient)  colours of a legendary title over a head go round (Shared/Titles)
--   RainbowGlow             colour of the Rainbow mutation
--   LiveRow (gui row)       REC blinks, views go up
-- The server never moves these parts after tagging them; a changed influencer is a new model.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local STEP = 0.25 -- seconds between looks around
local LEAVE = 1.15 -- stops this much further away than it starts, so nothing flickers on the edge
local LABEL_DIST = 80 -- the billboard itself ends at 70

local localPlayer = Players.LocalPlayer

type Stop = () -> ()

local function loop(inst: Instance, info: TweenInfo, goal: { [string]: any }): Tween
	local t = TweenService:Create(inst, info, goal)
	t:Play()
	return t
end

----------------------------------------------------------------------
-- What each kind does. Returns the function that puts it back to rest, or nil if it is not all here yet.
----------------------------------------------------------------------
local function animInfluencer(model: Instance): Stop?
	local root = (model :: Model).PrimaryPart
	if not root then
		return nil
	end
	local head: BasePart?, arm: BasePart? = nil, nil
	for _, d in model:GetDescendants() do
		local kind = d:GetAttribute("Anim")
		if kind == "Head" then
			head = d :: BasePart
		elseif kind == "Arm" then
			arm = d :: BasePart
		end
	end
	local rng = Random.new()
	local period = rng:NextNumber(0.45, 0.65)
	local tweens, homes = {}, {}
	if head then
		homes[head] = head.CFrame
		local info = TweenInfo.new(period, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true, rng:NextNumber(0, 0.4))
		table.insert(tweens, loop(head, info, { CFrame = head.CFrame + root.CFrame.UpVector * 0.25 }))
	end
	if arm then
		homes[arm] = arm.CFrame
		-- the whole arm (hand, phone) turns around the shoulder
		local pivot = model:GetAttribute("Shoulder")
		local hasPivot = typeof(pivot) == "CFrame"
		local shoulder = if hasPivot then (model :: Model):GetPivot() * pivot else arm.CFrame * CFrame.new(0, arm.Size.Y / 2, 0)
		local swing = if hasPivot then rng:NextNumber(12, 22) else rng:NextNumber(20, 35)
		local turn = shoulder * CFrame.Angles(math.rad(swing), 0, 0) * shoulder:Inverse()
		local info = TweenInfo.new(period * 2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
		table.insert(tweens, loop(arm, info, { CFrame = turn * arm.CFrame }))
	end
	return function()
		for _, t in tweens do
			t:Cancel()
		end
		for part, home in homes do
			part.CFrame = home
		end
	end
end

-- Influencer Disco: everybody near me jumps, turns and leans on the same beat
local BEAT = 0.48 -- s
type Dancer = { Pivot: CFrame, Parts: { BasePart }, Homes: { CFrame }, Style: number }
local dancers: { [Instance]: Dancer } = {}

local function dance(model: Instance): Stop?
	local root = (model :: Model).PrimaryPart
	if not root then
		return nil
	end
	local parts, homes = {}, {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d.Anchored then -- the others are welded to these
			table.insert(parts, d)
			table.insert(homes, d.CFrame)
		end
	end
	-- turns around the spot under its feet, which is where the model starts
	local low = math.huge
	for _, d in parts do
		low = math.min(low, d.Position.Y - d.Size.Y / 2)
	end
	local at = root.Position
	dancers[model] = {
		Pivot = root.CFrame.Rotation + Vector3.new(at.X, low, at.Z), Parts = parts, Homes = homes,
		Style = math.floor(math.abs(at.X * 3 + at.Z * 7)) % 4,
	}
	return function()
		dancers[model] = nil
		for i, d in parts do
			d.CFrame = homes[i]
		end
	end
end

RunService.RenderStepped:Connect(function()
	if not next(dancers) then
		return
	end
	local beat = Workspace:GetServerTimeNow() / BEAT
	local parts, frames = {}, {}
	for _, d in dancers do
		local up = math.abs(math.sin(beat * math.pi)) * 0.7
		local lean = math.sin(beat * math.pi) * 0.2
		local turn = if d.Style == 0 then beat % 4 / 4 * math.pi * 2 -- spins
			elseif d.Style == 1 then math.floor(beat) % 2 * math.pi -- flips around on every beat
			elseif d.Style == 2 then math.sin(beat * math.pi / 2) * 0.9 -- twists
			else 0
		local move = d.Pivot * CFrame.new(if d.Style == 3 then lean * 4 else 0, up, 0) * CFrame.Angles(0, turn, lean) * d.Pivot:Inverse()
		for i, part in d.Parts do
			table.insert(parts, part)
			table.insert(frames, move * d.Homes[i])
		end
	end
	Workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
end)

local function animCrate(model: Instance): Stop?
	local root = (model :: Model).PrimaryPart
	local motor = root and root:FindFirstChild("Spin")
	if not root or not motor or not motor:IsA("Motor6D") then
		return nil
	end
	local home = root.CFrame
	local bob = loop(root, TweenInfo.new(1.4, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { CFrame = home + Vector3.new(0, 0.8, 0) })
	motor.C0 = CFrame.new()
	local spin = loop(motor, TweenInfo.new(1.6, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1), { C0 = CFrame.Angles(0, math.pi / 2, 0) })
	return function()
		bob:Cancel()
		spin:Cancel()
		root.CFrame = home
	end
end

local function animPulse(part: Instance): Stop?
	local ring = part :: BasePart
	local to = ring:GetAttribute("PulseTo")
	if type(to) ~= "number" then
		return nil
	end
	local size, transparency = ring.Size, ring.Transparency
	local t = loop(ring, TweenInfo.new(1.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, -1), { Size = Vector3.new(size.X, to, to), Transparency = 1 })
	return function()
		t:Cancel()
		ring.Size, ring.Transparency = size, transparency
	end
end

local function glow(inst: Instance): Stop?
	local h = inst :: Highlight
	h.Enabled = true
	return function()
		h.Enabled = false
	end
end

local function shine(inst: Instance): Stop?
	local gradient = inst :: UIGradient
	local rest = gradient.Rotation
	local t = loop(gradient, TweenInfo.new(2.4, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1), { Rotation = rest + 360 })
	return function()
		t:Cancel()
		gradient.Rotation = rest
	end
end

local KINDS: { [string]: { Dist: number, Start: (Instance) -> Stop? } } = {
	AnimInfluencer = { Dist = 170, Start = animInfluencer },
	AnimCrate = { Dist = 260, Start = animCrate },
	AnimPulse = { Dist = 200, Start = animPulse },
	MutationGlow = { Dist = 260, Start = glow },
	ShinyTitle = { Dist = 95, Start = shine }, -- the name tag itself ends at 90
}

----------------------------------------------------------------------
-- Near / far
----------------------------------------------------------------------
local running: { [Instance]: Stop } = {}
local resting: { [Instance]: boolean } = {} -- glows start switched on, so "far" has to be applied once

local function positionOf(inst: Instance): Vector3?
	if inst:IsA("BasePart") then
		return inst.Position
	end
	local model = if inst:IsA("Model") then inst else inst:FindFirstAncestorOfClass("Model")
	local root = model and model.PrimaryPart
	return if root then root.Position else nil
end

local disco = false
local function checkDisco()
	local on = localPlayer:GetAttribute("ChaosShow") == "disco"
	if on == disco then
		return
	end
	disco = on
	KINDS.AnimInfluencer.Start = if on then dance else animInfluencer
	for _, inst in CollectionService:GetTagged("AnimInfluencer") do
		local stop = running[inst]
		if stop then
			running[inst] = nil -- look() starts it again, the other way
			stop()
		end
	end
end

local function lowQuality(): boolean
	local q = localPlayer:GetAttribute("FxQuality")
	return q == "Low" or q == "Off"
end

local function look(eye: Vector3, scale: number)
	for tag, kind in KINDS do
		for _, inst in CollectionService:GetTagged(tag) do
			local pos = positionOf(inst)
			if not pos then
				continue
			end
			local stop = running[inst]
			local dist = (pos - eye).Magnitude
			if stop then
				if dist > kind.Dist * scale * LEAVE then
					running[inst] = nil
					resting[inst] = true
					stop()
				end
			elseif dist < kind.Dist * scale then
				running[inst] = kind.Start(inst)
				resting[inst] = nil
			elseif tag == "MutationGlow" and not resting[inst] then
				resting[inst] = true;
				(inst :: Highlight).Enabled = false
			end
		end
	end
end

for tag in KINDS do
	CollectionService:GetInstanceRemovedSignal(tag):Connect(function(inst)
		-- destroyed or streamed out: the tweens end with it, a new copy starts fresh
		running[inst], resting[inst], dancers[inst] = nil, nil, nil
	end)
end

----------------------------------------------------------------------
-- Colours and labels
----------------------------------------------------------------------
local function paintRainbow(eye: Vector3, dist: number)
	local c = Color3.fromHSV((Workspace:GetServerTimeNow() * 0.15) % 1, 0.85, 1)
	for _, item in CollectionService:GetTagged("RainbowGlow") do
		local pos = positionOf(item)
		if not pos or (pos - eye).Magnitude > dist then
			continue
		end
		if item:IsA("Highlight") then
			item.FillColor, item.OutlineColor = c, c
		elseif item:IsA("ParticleEmitter") then
			item.Color = ColorSequence.new(c, Color3.new(1, 1, 1))
		elseif item:IsA("PointLight") then
			item.Color = c
		end
	end
end

local function tickLabels(eye: Vector3, blink: boolean, count: boolean)
	for _, row in CollectionService:GetTagged("LiveRow") do
		local pos = positionOf(row)
		if not pos or (pos - eye).Magnitude > LABEL_DIST then
			continue
		end
		local rec, views = row:FindFirstChild("RecLabel"), row:FindFirstChild("ViewsLabel")
		if rec and rec:IsA("TextLabel") then
			rec.TextTransparency = if blink then 0.6 else 0
		end
		if count and views and views:IsA("TextLabel") then
			local n = (views:GetAttribute("Views") or 0) + math.random(1, 5) * (views:GetAttribute("Rate") or 1)
			views:SetAttribute("Views", n)
			views.Text = "👁 " .. Config.FormatNumber(n) .. " views"
		end
	end
end

local n = 0
while true do
	task.wait(STEP)
	local cam = Workspace.CurrentCamera
	if cam then
		n += 1
		local eye, scale = cam.CFrame.Position, if lowQuality() then 0.6 else 1
		checkDisco()
		look(eye, scale)
		paintRainbow(eye, KINDS.MutationGlow.Dist * scale)
		if n % 2 == 0 then
			tickLabels(eye, n % 4 == 0, n % 8 == 0)
		end
	end
end
