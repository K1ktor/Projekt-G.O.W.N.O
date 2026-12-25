-- "Welcome back" screen for offline earnings. Server: OfflineEarnings(amount, secondsAway, cap).
-- cap = the most cash one absence can make; the Power Generator in the base raises it.
-- The money is already in Pending; COLLECT fires CollectCash with a cash-rain effect.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BasePlan = require(Shared:WaitForChild("BasePlan"))
local Config = require(Shared:WaitForChild("Config"))
local Theme = require(script.Parent.Theme)

local OfflineEarnings = {}

local ctx: any
local overlay: Frame

local function duration(sec: number): string
	local m = math.floor(sec / 60)
	local h = m // 60
	if h >= 48 then
		return string.format("%d days", h // 24)
	end
	if h > 0 then
		return string.format("%dh %dm", h, m % 60)
	end
	return string.format("%dm", m)
end

local function cashRain(n: number)
	for _ = 1, n do
		local lbl = Theme.Label({
			Text = if math.random() < 0.5 then "💵" else "💰",
			TextSize = math.random(26, 44),
			TextStrokeTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(math.random(), 0, 0, -40),
			Size = UDim2.fromOffset(50, 50),
			Rotation = math.random(-30, 30),
			ZIndex = 96,
			Parent = ctx.Gui,
		})
		local t = math.random(10, 22) / 10
		task.delay(math.random() * 0.6, function()
			Theme.Tween(lbl, t, { Position = UDim2.new(lbl.Position.X.Scale, math.random(-60, 60), 1, 60), Rotation = math.random(-180, 180) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			task.delay(t + 0.05, function()
				lbl:Destroy()
			end)
		end)
	end
end

function OfflineEarnings.Show(amount: number, seconds: number, cap: number)
	if overlay then
		overlay:Destroy()
	end
	overlay = Theme.new("Frame", {
		Name = "WelcomeBack",
		BackgroundColor3 = Color3.fromRGB(5, 0, 15),
		BackgroundTransparency = 0.3,
		Size = UDim2.fromScale(1, 1),
		Active = true,
		ZIndex = 88,
		Parent = ctx.Gui,
	})
	local holder = Theme.new("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(560, 400),
		ZIndex = 89,
		Parent = overlay,
	})
	Theme.AutoScale(holder, 560, 410, if Theme.IsCompact() then 1.15 else 1)
	local card = Theme.new("Frame", { BackgroundColor3 = Theme.Colors.Bg, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), Parent = holder })
	Theme.Corner(card, 24)
	Theme.Stroke(card, Theme.Colors.Yellow, 6)
	Theme.Gradient(card, Theme.Colors.BgLight, Theme.Colors.Bg, 90)
	local pop = Theme.new("UIScale", { Scale = 0.4, Parent = card })
	Theme.Tween(pop, 0.45, { Scale = 1 }, Enum.EasingStyle.Back)

	Theme.Label({ Text = "WELCOME BACK!", Font = Theme.FontTitle, TextSize = 46, TextColor3 = Theme.Colors.Yellow, TextStrokeTransparency = 0, Position = UDim2.fromOffset(0, 16), Size = UDim2.new(1, 0, 0, 48), Parent = card })
	Theme.Label({
		Text = string.format("Your influencers worked for %s and made you", duration(seconds)),
		TextSize = 21,
		Font = Theme.FontBody,
		TextColor3 = Theme.Colors.SubText,
		TextWrapped = true,
		Position = UDim2.fromOffset(20, 70),
		Size = UDim2.new(1, -40, 0, 46),
		Parent = card,
	})
	local amountLbl = Theme.Label({ Text = "$0", Font = Theme.FontTitle, TextSize = 78, TextColor3 = Theme.Colors.Cash, TextStrokeTransparency = 0, Position = UDim2.fromOffset(0, 118), Size = UDim2.new(1, 0, 0, 70), Parent = card })
	task.spawn(function()
		local t0 = os.clock()
		while amountLbl.Parent do
			local t = math.min((os.clock() - t0) / 1.2, 1)
			amountLbl.Text = Theme.Money(math.floor(amount * (1 - (1 - t) ^ 3)))
			if t >= 1 then
				break
			end
			task.wait()
		end
	end)

	-- how full the offline cash cap got
	local track = Theme.new("Frame", { BackgroundColor3 = Theme.Colors.Dark, Position = UDim2.fromOffset(40, 204), Size = UDim2.new(1, -80, 0, 22), Parent = card })
	Theme.Corner(track, 11)
	local fill = Theme.new("Frame", { BackgroundColor3 = Theme.Colors.Green, Size = UDim2.fromScale(0, 1), Parent = track })
	Theme.Corner(fill, 11)
	local capped = cap > 0 and amount >= cap
	-- the next generator level helps only if it holds more than the current cap (rich players get OfflineMinSeconds of income)
	local best = cap >= Config.Game.OfflineCashCap + BasePlan.StatAt(BasePlan.ById.generator, "Offline", BasePlan.ById.generator.Max)
	Theme.Tween(fill, 0.8, { Size = UDim2.fromScale(if cap > 0 then math.clamp(amount / cap, 0, 1) else 1, 1) })
	Theme.Label({
		Text = if capped
			then string.format(if best then "FULL! %s is the most you can earn while away." else "FULL! They stop at %s. Upgrade the Power Generator in your base to earn more!", Theme.Money(cap))
			else string.format("They earn up to %s while you are away", Theme.Money(cap)),
		TextSize = 18,
		Font = Theme.FontBody,
		TextColor3 = if capped then Theme.Colors.Yellow else Theme.Colors.SubText,
		TextWrapped = true,
		Position = UDim2.fromOffset(30, 232),
		Size = UDim2.new(1, -60, 0, 44),
		Parent = card,
	})

	Theme.Button({
		Text = "💰 COLLECT",
		Color = Theme.Colors.Yellow,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -24),
		Size = UDim2.fromOffset(280, 72),
		TextSize = 32,
		Parent = card,
		Callback = function()
			ctx.Fire("CollectCash")
			cashRain(40)
			ctx.Effects.Confetti(30, { Theme.Colors.Cash, Theme.Colors.Yellow, Theme.Colors.Green })
			Theme.PlaySound("Win", 0.5)
			local o = overlay
			Theme.Tween(pop, 0.2, { Scale = 0.6 })
			Theme.Tween(o, 0.25, { BackgroundTransparency = 1 })
			task.delay(0.25, function()
				o:Destroy()
			end)
		end,
	})
	Theme.Outline(amountLbl, 3)
	Theme.PlaySound("Win", 0.4, 1.2)
end

function OfflineEarnings.Init(c: any)
	ctx = c
end

return OfflineEarnings
