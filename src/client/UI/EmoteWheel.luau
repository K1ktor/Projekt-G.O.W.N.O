-- EmoteWheel: DANCE button (key T) and the wheel with the emotes of Shared/Emotes. Picking one asks the server
-- (EmoteService); Emotes.client shows it. Also says how many people nearby do the same dance.
-- The wheel is a small panel of its own: no backdrop, so the thumbstick keeps working around it.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Emotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Emotes"))
local Theme = require(script.Parent.Theme)

local EmoteWheel = {}

local me = Players.LocalPlayer
local SIZE = 440
local ITEM = 104
local RING = 158 -- distance of the buttons from the middle

local function pressable(b: GuiButton, cb: () -> ())
	local sc = Theme.new("UIScale", { Name = "PressScale", Parent = b })
	b.MouseEnter:Connect(function()
		if not Theme.IsTouch() then
			Theme.Tween(sc, 0.12, { Scale = 1.1 }, Enum.EasingStyle.Back)
		end
	end)
	b.MouseLeave:Connect(function()
		Theme.Tween(sc, 0.12, { Scale = 1 })
	end)
	b.Activated:Connect(function()
		Theme.PlaySound("Click", 0.4)
		cb()
	end)
end

local function text(parent: Instance, value: string, size: number, pos: UDim2, box: UDim2)
	local l = Theme.Label({
		Text = value,
		Font = Theme.FontTitle,
		TextSize = size,
		TextScaled = true,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = pos,
		Size = box,
		ZIndex = 4,
		Parent = parent,
	})
	Theme.new("UITextSizeConstraint", { MinTextSize = 9, MaxTextSize = size, Parent = l })
	Theme.Outline(l, 2)
	return l
end

local function round(parent: Instance, className: string, name: string, size: number, pos: UDim2, color: Color3): any
	local b = Theme.new(className, {
		Name = name,
		BackgroundColor3 = Color3.new(1, 1, 1),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = pos,
		Size = UDim2.fromOffset(size, size),
		ZIndex = 3,
		Parent = parent,
	})
	if b:IsA("TextButton") then
		b.Text = ""
		b.AutoButtonColor = false
	end
	Theme.Corner(b, size)
	Theme.Stroke(b, Color3.new(1, 1, 1), 3, 0)
	Theme.Gradient(b, Theme.Lighten(color, 0.2), Theme.Darken(color, 0.25), 90)
	return b
end

local function myRoot(p: Player): BasePart?
	local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- people around me doing the same dance (gestures don't count)
local function partners(): number
	local id = me.Character and me.Character:GetAttribute("Emote")
	local def = if type(id) == "string" then Emotes.ById[id] else nil
	local root = myRoot(me)
	if not def or def.Seconds or not root then
		return 0
	end
	local n = 0
	for _, p in Players:GetPlayers() do
		local other = if p ~= me then myRoot(p) else nil
		if other and p.Character:GetAttribute("Emote") == id and (other.Position - root.Position).Magnitude <= Emotes.SYNC_DISTANCE then
			n += 1
		end
	end
	return n
end

function EmoteWheel.Init(ctx: any)
	local panel: any = { IsOpen = false }

	-- the button, right above DOMAIN (DomainClash.client). The slot is hidden by cutscenes, the button while seated.
	local slot = Theme.new("Frame", {
		Name = "EmoteSlot",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(1, -158, 0.52, -54),
		Size = UDim2.fromOffset(68, 68),
		Parent = ctx.Gui,
	})
	local open = round(slot, "TextButton", "EmoteButton", 64, UDim2.fromScale(0.5, 0.5), Color3.fromRGB(150, 90, 255))
	text(open, "💃", 30, UDim2.fromScale(0.5, 0.38), UDim2.fromScale(0.7, 0.5))
	text(open, if Theme.IsTouch() then "DANCE" else "DANCE [T]", 13, UDim2.fromScale(0.5, 0.8), UDim2.fromScale(0.98, 0.26))
	pressable(open, function()
		ctx.TogglePanel("Emotes")
	end)

	local wheel = Theme.new("Frame", {
		Name = "EmoteWheel",
		BackgroundColor3 = Color3.fromRGB(24, 20, 52),
		BackgroundTransparency = 0.35,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(SIZE, SIZE),
		Visible = false,
		ZIndex = 20,
		Parent = ctx.Gui,
	})
	Theme.Corner(wheel, SIZE)
	Theme.Stroke(wheel, Color3.new(1, 1, 1), 3, 0.2)
	Theme.CustomScale(wheel, function(sc, vp)
		sc.Scale = math.clamp(math.min(vp.X, vp.Y) * 0.8 / SIZE, 0.6, 1.2)
	end)

	local function moving(): boolean
		local hum = me.Character and me.Character:FindFirstChildOfClass("Humanoid")
		return hum ~= nil and hum.MoveDirection.Magnitude > 0.1
	end

	for i, e in Emotes.List do
		local a = (i - 1) / #Emotes.List * math.pi * 2
		local b = round(wheel, "TextButton", e.Id, ITEM, UDim2.new(0.5, math.sin(a) * RING, 0.5, -math.cos(a) * RING), e.Color)
		text(b, e.Emoji, 46, UDim2.fromScale(0.5, 0.38), UDim2.fromScale(0.7, 0.5))
		text(b, e.Name:upper(), 16, UDim2.fromScale(0.5, 0.76), UDim2.fromScale(0.9, 0.24))
		pressable(b, function()
			if moving() then
				ctx.Toast("🕺 Stand still to dance!", Theme.Colors.Orange)
				return
			end
			panel:Close()
			ctx.Fire("Emote", e.Id)
		end)
	end
	local close = round(wheel, "TextButton", "Close", 92, UDim2.fromScale(0.5, 0.5), Color3.fromRGB(230, 60, 80))
	text(close, "CLOSE", 20, UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.8, 0.4))
	pressable(close, function()
		panel:Close()
	end)

	function panel:Open()
		panel.IsOpen = true
		wheel.Visible = true
	end
	function panel:Close()
		panel.IsOpen = false
		wheel.Visible = false
	end
	ctx.RegisterPanel("Emotes", panel)

	task.spawn(function()
		local last = 0
		while true do
			task.wait(0.5)
			local hum = me.Character and me.Character:FindFirstChildOfClass("Humanoid")
			open.Visible = not (hum and hum.SeatPart)
			local n = partners()
			if n > last then
				ctx.Toast(("🕺 IN SYNC! %d of you doing the same dance"):format(n + 1), Theme.Colors.Green)
			end
			last = n
		end
	end)
end

return EmoteWheel
