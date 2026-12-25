-- Piano Delivery (client, everybody sees it): target on the ground, a growing shadow, a falling whistle, then CRASH.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SpecialArea = require(Shared:WaitForChild("SpecialArea"))
local T = require(Shared:WaitForChild("Weapons"):WaitForChild("PianoDrop"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local ModelLibrary = require(Shared:WaitForChild("Models"):WaitForChild("ModelLibrary"))
local Feel = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("WeaponFeel"))

local PianoDrop = {}
local kit: any
local me = Players.LocalPlayer
local readyAt = 0
local UP = Vector3.new(0, 1, 0)

function PianoDrop.Init(_ctx: any, k: any)
	kit = k
	local A = function(x: number, y: number?, z: number?): CFrame
		return CFrame.Angles(math.rad(x), math.rad(y or 0), math.rad(z or 0))
	end
	-- phone to the ear, the other hand points at the sky
	Feel.Styles.OrderCall = {
		{ 0.1, { RightShoulder = A(45, 25), RightElbow = A(70), LeftShoulder = A(170, 0, -10), Neck = A(12, 0, -10) } },
		{ 0.5, { RightShoulder = A(45, 25), RightElbow = A(70), LeftShoulder = A(170, 0, -10), Neck = A(12, 0, -10) } },
		{ 0.7, {} },
	}
end

local function nearness(pos: Vector3, range: number): number
	return 1 - math.clamp((workspace.CurrentCamera.CFrame.Position - pos).Magnitude / range, 0, 1)
end

local function disc(pos: Vector3, size: number, color: Color3, transparency: number): Part
	return Feel.Part(Enum.PartType.Cylinder, Vector3.new(0.12, size, size), CFrame.new(pos + UP * 0.15) * CFrame.Angles(0, 0, math.rad(90)), color, transparency)
end

local function crash(pos: Vector3, item: number, model: Model?)
	Sounds.PlayAt("Smash", pos, { Pitch = 0.7, Volume = 1, MaxDistance = 220 })
	Sounds.PlayAt("HeavyHit", pos, { Pitch = 0.6, Volume = 1, MaxDistance = 220 })
	if T.Items[item] == "piano" then -- a broken chord
		for i, pitch in { 0.5, 0.63, 0.75, 1.06 } do
			task.delay(i * 0.03, Sounds.PlayAt, "Notify", pos, { Pitch = pitch, Volume = 1, NoJitter = true })
		end
	elseif T.Items[item] == "duck" then
		Sounds.PlayAt("HornDuck", pos, { Pitch = 0.6, Volume = 1 })
	end
	Feel.Impact(pos + UP * 2, 1, T.Color)
	Feel.Word(pos + UP * 7, T.Prices[math.random(#T.Prices)], T.Color, 3)
	Feel.Kick(nearness(pos, 90))
	local ring = disc(pos, T.Radius, Color3.fromRGB(235, 225, 205), 0.3)
	Feel.Tween(ring, 0.45, { Size = Vector3.new(0.1, T.Gust * 2, T.Gust * 2), Transparency = 1 })
	Debris:AddItem(ring, 0.5)
	for i = 1, 10 do -- dust
		local a = i * 0.63
		local out = Vector3.new(math.cos(a), 0.35, math.sin(a))
		local puff = Feel.Part(Enum.PartType.Ball, Vector3.one * 2.5, CFrame.new(pos + out * 4), Color3.fromRGB(225, 215, 195), 0.35)
		puff.Material = Enum.Material.SmoothPlastic
		Feel.Tween(puff, 0.6, { CFrame = CFrame.new(pos + out * 12), Size = Vector3.one * 5, Transparency = 1 })
		Debris:AddItem(puff, 0.65)
	end
	if model and model.PrimaryPart then
		-- it bounces once, tips over a bit and is gone
		local root = model.PrimaryPart
		local rest = CFrame.new(pos) * root.CFrame.Rotation
		Feel.Tween(root, 0.14, { CFrame = rest + UP * 1.6 })
		task.delay(0.14, function()
			TweenService:Create(root, TweenInfo.new(0.2, Enum.EasingStyle.Bounce), { CFrame = rest * CFrame.Angles(0, 0, math.rad(6)) }):Play()
		end)
		task.delay(2.2, function()
			Feel.Impact(pos + UP * 3, 0.6, Color3.new(1, 1, 1))
			Sounds.PlayAt("Whoosh", pos, { Pitch = 1.3 })
			model:Destroy()
		end)
	end
end

local function order(pos: Vector3, item: number)
	if Feel.Far(pos) then
		return
	end
	-- the exact danger zone, a second ring closing in on it, and the shadow
	local zone = disc(pos, T.Radius * 2, T.Color, 0.7)
	local closing = disc(pos + UP * 0.05, T.Gust * 2.5, T.Color, 0.8)
	Feel.Tween(closing, T.Fall, { Size = Vector3.new(0.12, 2, 2), Transparency = 0.3 })
	local shadow = disc(pos + UP * 0.1, 2, Color3.new(0, 0, 0), 0.6)
	shadow.Material = Enum.Material.SmoothPlastic
	Feel.Tween(shadow, T.Fall, { Size = Vector3.new(0.12, 11, 11), Transparency = 0.35 })
	for _, p in { zone, closing, shadow } do
		Debris:AddItem(p, T.Fall)
	end
	local whistle = Sounds.PlayAt("Lock", pos, { Pitch = 2.6, Volume = 0.8, Duration = T.Fall, MaxDistance = 160 })
	if whistle then
		TweenService:Create(whistle, TweenInfo.new(T.Fall, Enum.EasingStyle.Linear), { PlaybackSpeed = 0.6 }):Play()
	end
	local yaw = CFrame.Angles(0, math.random() * 6.28, 0)
	local model = ModelLibrary.Weapon("drop_" .. T.Items[item], { anchored = false, origin = CFrame.new(pos + UP * T.Height) * yaw })
	if model and model.PrimaryPart then
		model.PrimaryPart.Anchored = true
		for _, p in model:GetDescendants() do
			if p:IsA("BasePart") then
				p.CanQuery = false
			end
		end
		model.Parent = workspace.CurrentCamera
	end
	local started = os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local a = math.min(1, (os.clock() - started) / T.Fall)
		if model and model.PrimaryPart then
			model.PrimaryPart.CFrame = CFrame.new(pos + UP * T.Height * (1 - a * a)) * yaw * CFrame.Angles((1 - a) * 5, 0, (1 - a) * 3)
		end
		if a >= 1 then
			conn:Disconnect()
			crash(pos, item, model)
		end
	end)
end

function PianoDrop.Begin(button: string, aim: any)
	local char = me.Character
	if button ~= "Primary" or not char or SpecialArea(char) or os.clock() < readyAt then
		return
	end
	local cooldown = kit.Def().Cooldown
	readyAt = os.clock() + cooldown
	kit.SetCooldown("Primary", cooldown)
	Feel.Play(char, "OrderCall")
	Sounds.PlayAt("Click", (char:FindFirstChild("HumanoidRootPart") :: BasePart).Position)
	kit.Send("Order", aim.Position)
end

function PianoDrop.OnFx(kind: string, attacker: Player?, data: any)
	if kind == "Refuse" then
		readyAt = 0
		kit.SetCooldown("Primary", 0)
	elseif kind == "Order" then
		if attacker and attacker ~= me then
			Feel.Play(attacker.Character, "OrderCall")
		end
		order(data.Pos, data.Item)
	end
end

return PianoDrop
