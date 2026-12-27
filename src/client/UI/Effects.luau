-- Effects: camera shake, blur, screen flash, floating text, confetti, knocked overlay.
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")

local Theme = require(script.Parent.Theme)

local Effects = {}

local ctx: any
local layer: ScreenGui -- flash and confetti: over the HUD and over the crate scene, which hides the HUD
local flashFrame: Frame
local knockLabel: TextLabel
local shakeUntil = 0
local shakeIntensity = 0
local blur: BlurEffect?

function Effects.Init(c: any)
	ctx = c
	local gui = ctx.Gui
	layer = Theme.new("ScreenGui", {
		Name = "EffectsUI",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 28,
		Parent = gui.Parent,
	})

	flashFrame = Theme.new("Frame", {
		Name = "Flash",
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 90,
		Active = false,
		Parent = layer,
	})

	knockLabel = Theme.Label({
		Name = "KnockLabel",
		Text = "💫 KNOCKED OUT! 💫",
		TextSize = 64,
		TextColor3 = Theme.Colors.Yellow,
		TextStrokeTransparency = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.35),
		Size = UDim2.fromOffset(800, 90),
		Visible = false,
		ZIndex = 91,
		Parent = gui,
	})
	Theme.AutoScale(knockLabel, 800, nil)

	-- camera shake: offset camera after the default camera update
	RunService:BindToRenderStep("InfluencerCratesShake", Enum.RenderPriority.Camera.Value + 1, function()
		local now = os.clock()
		if now < shakeUntil then
			local cam = workspace.CurrentCamera
			if cam then
				local left = shakeUntil - now
				local k = shakeIntensity * math.clamp(left, 0, 1)
				local rx = (math.noise(now * 18, 1) * 2) * k
				local ry = (math.noise(now * 18, 2) * 2) * k
				local rz = (math.noise(now * 18, 3) * 2) * k
				cam.CFrame = cam.CFrame * CFrame.Angles(math.rad(rx), math.rad(ry), math.rad(rz))
			end
		end
	end)
end

function Effects.Shake(duration: number, intensity: number?)
	shakeUntil = math.max(shakeUntil, os.clock() + duration)
	shakeIntensity = intensity or 2
end

local function getBlur(): BlurEffect
	if blur and blur.Parent then
		return blur
	end
	local b = Instance.new("BlurEffect")
	b.Name = "InfluencerCratesBlur"
	b.Size = 0
	b.Parent = Lighting
	blur = b
	return b
end

function Effects.Blur(size: number, time: number?)
	Theme.Tween(getBlur(), time or 0.25, { Size = size })
end

function Effects.Flash(color: Color3?, strength: number?, time: number?)
	flashFrame.BackgroundColor3 = color or Color3.new(1, 1, 1)
	flashFrame.BackgroundTransparency = 1 - (strength or 0.6)
	Theme.Tween(flashFrame, time or 0.5, { BackgroundTransparency = 1 })
end

-- Knocked: shake + blur + label
local knockToken = 0
function Effects.Knocked(seconds: number?)
	local dur = seconds or 2.5
	knockToken += 1
	local token = knockToken
	Effects.Shake(dur * 0.8, 4)
	Effects.Blur(20, 0.15)
	Effects.Flash(Color3.fromRGB(255, 255, 255), 0.7, 0.4)
	Theme.PlaySound("Hit", 0.8, 0.9)
	knockLabel.Visible = true
	knockLabel.Rotation = -6
	Theme.Tween(knockLabel, 0.3, { Rotation = 6 }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	task.spawn(function()
		local t0 = os.clock()
		while os.clock() - t0 < dur and token == knockToken do
			knockLabel.Rotation = math.sin((os.clock() - t0) * 10) * 6
			task.wait()
		end
		if token == knockToken then
			knockLabel.Visible = false
			Effects.Blur(0, 0.6)
		end
	end)
end

-- Floating text that rises and fades (e.g. "+$120")
function Effects.FloatText(text: string, color: Color3?, position: UDim2?, parent: Instance?)
	local lbl = Theme.Label({
		Text = text,
		TextSize = 34,
		TextColor3 = color or Theme.Colors.Cash,
		TextStrokeTransparency = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = position or UDim2.fromScale(0.5, 0.15),
		Size = UDim2.fromOffset(300, 40),
		ZIndex = 80,
		Parent = parent or ctx.Gui,
	})
	local target = (position or UDim2.fromScale(0.5, 0.15)) + UDim2.fromOffset(math.random(-30, 30), -70)
	Theme.Tween(lbl, 1.1, { Position = target, TextTransparency = 1, TextStrokeTransparency = 1 })
	task.delay(1.2, function()
		lbl:Destroy()
	end)
end

-- Confetti burst of colored squares from screen center
function Effects.Confetti(count: number?, colors: { Color3 }?)
	local palette = colors
		or { Theme.Colors.Yellow, Theme.Colors.Pink, Theme.Colors.Cyan, Theme.Colors.Green, Theme.Colors.Purple, Theme.Colors.Orange }
	for _ = 1, count or 40 do
		local sz = math.random(8, 18)
		local f = Theme.new("Frame", {
			BackgroundColor3 = palette[math.random(1, #palette)],
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.45),
			Size = UDim2.fromOffset(sz, sz),
			Rotation = math.random(0, 360),
			BorderSizePixel = 0,
			ZIndex = 95,
			Parent = layer,
		})
		local angle = math.random() * math.pi * 2
		local dist = math.random(200, 600)
		local target = UDim2.new(0.5, math.cos(angle) * dist, 0.45, math.sin(angle) * dist * 0.7 + 200)
		local t = math.random(9, 16) / 10
		Theme.Tween(f, t, { Position = target, Rotation = f.Rotation + math.random(-360, 360), BackgroundTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		task.delay(t + 0.05, function()
			f:Destroy()
		end)
	end
end

return Effects
