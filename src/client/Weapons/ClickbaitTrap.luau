-- Clickbait Trap (client): placing, the snapping jaws, and the ads on the screen of whoever is stuck in it.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Debris = game:GetService("Debris")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SpecialArea = require(Shared:WaitForChild("SpecialArea"))
local T = require(Shared:WaitForChild("Weapons"):WaitForChild("ClickbaitTrap"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local UI = script.Parent.Parent:WaitForChild("UI")
local Feel = require(UI:WaitForChild("WeaponFeel"))
local Theme = require(UI:WaitForChild("Theme"))

local ClickbaitTrap = {}
local ctx: any
local kit: any
local me = Players.LocalPlayer
local readyAt = 0
local UP = Vector3.new(0, 1, 0)

-- made-up nonsense only, no real products
local ADS = {
	{ "🎁 YOU WON!!!", "1,000,000 invisible followers" },
	{ "🐸 WOW", "This frog earns more than you" },
	{ "🧦 SALE", "One sock. Only one. 99% off" },
	{ "🥔 DOCTORS HATE HIM", "He is a potato" },
	{ "⚠️ WARNING", "Your base has 0 dragons" },
	{ "🦆 HOT DEAL", "Rent a duck. It bites" },
	{ "📱 NEW PHONE", "It is a brick with stickers" },
	{ "🧀 FREE CHEESE", "Do not ask where it is from" },
	{ "💤 TOP 10 NAPS", "Number 7 lasted all day" },
	{ "🤡 IS THIS YOU?", "Yes. Yes it is" },
}
local COLORS = { Color3.fromRGB(255, 225, 60), Color3.fromRGB(110, 230, 255), Color3.fromRGB(255, 140, 210), Color3.fromRGB(150, 245, 130) }
local windows: Frame? = nil
local closers: { () -> () } = {}


local function closeAll()
	table.clear(closers)
	if windows then
		windows:Destroy()
		windows = nil
	end
end

local function ad(parent: Frame, i: number, text: { string }, onClose: () -> ())
	-- spread over the screen, away from its edges
	local x = 0.5 + ((i - 1) % 2 - 0.5) * 0.3 + (math.random() - 0.5) * 0.08
	local y = 0.42 + (math.floor((i - 1) / 2) - 0.5) * 0.3 + (math.random() - 0.5) * 0.06
	local color = COLORS[(i - 1) % #COLORS + 1]
	local box = Theme.new("Frame", {
		Name = "Ad" .. i,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(x, y),
		Size = UDim2.fromOffset(270, 130),
		Rotation = math.random(-5, 5),
		BackgroundColor3 = color,
		Active = true,
		ZIndex = 90 + i * 3,
		Parent = parent,
	})
	Theme.AutoScale(box, 760, 480)
	Theme.Corner(box, 12)
	Theme.Stroke(box, Theme.Colors.Dark, 4)
	Theme.Label({ Text = text[1], TextSize = 22, Font = Theme.FontTitle, Position = UDim2.fromOffset(12, 10), Size = UDim2.new(1, -70, 0, 34), TextXAlignment = Enum.TextXAlignment.Left, TextStrokeTransparency = 0, ZIndex = 91 + i * 3, Parent = box })
	Theme.Label({ Text = text[2], TextSize = 18, Font = Theme.FontBold, TextColor3 = Theme.Colors.Dark, TextStrokeTransparency = 1, TextWrapped = true, Position = UDim2.fromOffset(12, 54), Size = UDim2.new(1, -24, 0, 64), ZIndex = 91 + i * 3, Parent = box })
	local function close()
		if box.Parent then
			box:Destroy()
			onClose()
		end
	end
	table.insert(closers, close)
	Theme.Button({
		Name = "Close",
		Text = "X",
		Color = Theme.Colors.Red,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -6, 0, 6),
		Size = UDim2.fromOffset(60, 60),
		TextSize = 24,
		ZIndex = 92 + i * 3,
		Parent = box,
		Callback = close,
	})
end

local function openAds(count: number, seconds: number)
	closeAll()
	local holder = Theme.new("Frame", { Name = "ClickbaitAds", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 90, Parent = ctx.Gui })
	windows = holder
	Theme.Label({ Text = "CLOSE THE ADS TO GET OUT!", TextSize = 30, Font = Theme.FontTitle, TextColor3 = Theme.Colors.Yellow, TextStrokeTransparency = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.76), Size = UDim2.new(0.9, 0, 0, 44), ZIndex = 90, Parent = holder })
	local first = math.random(#ADS)
	local left, sent = count, 0
	for i = 1, count do
		ad(holder, i, ADS[(first + i * 3) % #ADS + 1], function()
			left -= 1
			Sounds.PlayAt("Click", workspace.CurrentCamera.CFrame.Position, { Pitch = 1 + (count - left) * 0.12 })
			-- the server takes one per AdInterval: quick fingers wait in line
			local now = os.clock()
			sent = math.max(now, sent + T.AdInterval + 0.1)
			task.delay(sent - now, function()
				ctx.Fire("WeaponAction", "clickbait_trap", "CloseAd")
			end)
			if left <= 0 then
				closeAll()
			end
		end)
	end
	task.delay(seconds + 0.5, function()
		if windows == holder then
			closeAll()
		end
	end)
end

-- the jaws (groups jawL / jawR) swing up around the hinges until they meet
local function snap(model: Model)
	local ok, meta = pcall(function()
		return require(Shared.Models.WeaponModels).build({ id = "clickbait_trap_placed" }).meta
	end)
	local root = model.PrimaryPart
	if not ok or not meta or not root then
		return
	end
	local jaws: { { Part: BasePart, Hinge: CFrame, Offset: CFrame, Sign: number } } = {}
	for _, d in model:GetDescendants() do
		local group = d:GetAttribute("Group")
		if d:IsA("BasePart") and (group == "jawL" or group == "jawR") then
			local h = if group == "jawL" then meta.hingeL else meta.hingeR
			local hinge = root.CFrame * CFrame.new(h[1], h[2], h[3])
			table.insert(jaws, { Part = d, Hinge = hinge, Offset = hinge:ToObjectSpace(d.CFrame), Sign = if group == "jawL" then -1 else 1 })
		end
	end
	local close = math.rad(meta.closeDeg or 90)
	local started = os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local a = math.min(1, (os.clock() - started) / 0.12)
		if a >= 1 or not model.Parent then
			conn:Disconnect()
		end
		for _, j in jaws do
			j.Part.CFrame = j.Hinge * CFrame.Angles(0, 0, j.Sign * close * a) * j.Offset
		end
	end)
end

function ClickbaitTrap.Init(c: any, k: any)
	ctx, kit = c, k
	-- no cursor on a gamepad: A closes the ad on top
	UserInputService.InputBegan:Connect(function(input)
		local close = if input.KeyCode == Enum.KeyCode.ButtonA then table.remove(closers) else nil
		if close then
			close()
		end
	end)
end

function ClickbaitTrap.Begin(button: string, aim: any)
	local char = me.Character
	if button ~= "Primary" or not char or SpecialArea(char) or os.clock() < readyAt then
		return
	end
	local cooldown = kit.Def().Cooldown
	readyAt = os.clock() + cooldown
	kit.SetCooldown("Primary", cooldown)
	Feel.Play(char, "Place")
	Sounds.PlayAt("TrapPlace", (char:FindFirstChild("HumanoidRootPart") :: BasePart).Position)
	kit.Send("Place", aim.Position)
end

function ClickbaitTrap.OnFx(kind: string, attacker: Player?, data: any)
	if kind == "Refuse" then
		readyAt = 0
		kit.SetCooldown("Primary", 0)
	elseif kind == "Ads" then
		openAds(data.Count, data.Seconds)
	elseif kind == "Free" then
		closeAll()
	elseif not data or Feel.Far(data.Pos) then
		return
	elseif kind == "Placed" then
		if attacker ~= me then
			Feel.Play(attacker and attacker.Character, "Place")
		end
		local ring = Feel.Part(Enum.PartType.Cylinder, Vector3.new(0.2, 2, 2), CFrame.new(data.Pos + UP * 0.2) * CFrame.Angles(0, 0, math.rad(90)), T.Color, 0.3)
		Feel.Tween(ring, 0.35, { Size = Vector3.new(0.1, 10, 10), Transparency = 1 })
		Debris:AddItem(ring, 0.4)
		if attacker == me then
			task.delay(T.ArmSeconds, function()
				Feel.Word(data.Pos + UP * 2, "ARMED!", T.Color, 1.6)
				Sounds.PlayAt("Tick", data.Pos, { Pitch = 1.5 })
			end)
		end
	elseif kind == "Snap" then
		Sounds.PlayAt("TrapSnap", data.Pos)
		Feel.Impact(data.Pos + UP, 0.7, T.Color)
		Feel.Word(data.Pos + UP * 7, "FREE $$$?", Color3.fromRGB(255, 225, 60), 2.6)
		if typeof(data.Model) == "Instance" and data.Model.Parent then -- nil when it is not streamed in
			snap(data.Model)
		end
	end
end

return ClickbaitTrap
