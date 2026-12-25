-- SponsorPhone: a brand calls, the player haggles. Server: SponsorService, numbers and texts: Shared/Sponsors.
--   * Ring: a small shaking phone at the edge of the screen. It never blocks the game and goes away by itself.
--   * Talk: the influencer, what the brand says, the offer, TAKE IT / MORE! with the real risk written on it.
-- The call comes only in a calm moment (ctx.IsCalm from UI/OfferPromo), so this module asks the server for it.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Sponsors = require(Shared:WaitForChild("Sponsors"))
local PromoCard = require(script.Parent.PromoCard)
local Theme = require(script.Parent.Theme)

local SponsorPhone = {}

local W, H = 660, 400
local RING_EVERY = 2 -- s between two rings

local ctx: any
local ringer: Frame? = nil
local window: Frame? = nil
local view: any = nil -- parts of the open window
local offerShown = 0

local function brandOf(info: any): any
	return Sponsors.Brands[info.Brand] or Sponsors.Brands[1]
end

local function nameOf(info: any): string
	local inf = Config.Influencers[info.InfluencerId]
	return if inf then inf.Name else "your star"
end

local function stopRinging()
	if ringer then
		ringer:Destroy()
		ringer = nil
	end
end

local function closeWindow()
	if window then
		window:Destroy()
		window, view = nil, nil
	end
end

local function action(name: string, arg: any?)
	ctx.Fire("SponsorAction", name, arg)
end

----------------------------------------------------------------------
-- Ringing
----------------------------------------------------------------------
local function ring(info: any)
	stopRinging()
	local brand = brandOf(info)
	local card: Frame = Theme.new("Frame", {
		Name = "SponsorRing",
		BackgroundColor3 = Theme.Colors.Bg,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 320, 0.4, 0),
		Size = UDim2.fromOffset(290, 118),
		ZIndex = 12,
		Parent = ctx.Gui,
	})
	ringer = card
	Theme.Corner(card, 20)
	Theme.Stroke(card, brand.Color, 4)
	Theme.HudScale(card, 290, 118)
	local phone = Theme.Label({
		Text = "📞",
		TextSize = 44,
		TextStrokeTransparency = 1,
		Position = UDim2.fromOffset(8, 4),
		Size = UDim2.fromOffset(62, 62),
		Parent = card,
	})
	Theme.Label({
		Text = brand.Name,
		Font = Theme.FontTitle,
		TextSize = 24,
		TextScaled = true,
		TextColor3 = Theme.Lighten(brand.Color, 0.25),
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(74, 9),
		Size = UDim2.new(1, -84, 0, 26),
		Parent = card,
	})
	Theme.Label({
		Text = "wants " .. nameOf(info) .. "!",
		TextSize = 16,
		Font = Theme.FontBody,
		TextColor3 = Theme.Colors.SubText,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextWrapped = false,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(74, 36),
		Size = UDim2.new(1, -84, 0, 22),
		Parent = card,
	})
	Theme.Button({
		Text = "ANSWER",
		Color = Theme.Colors.Green,
		Position = UDim2.fromOffset(12, 66),
		Size = UDim2.fromOffset(204, 42),
		Parent = card,
		Callback = function()
			action("Answer")
		end,
	})
	Theme.Button({
		Text = "✕",
		Color = Theme.Colors.Red,
		Position = UDim2.fromOffset(226, 66),
		Size = UDim2.fromOffset(52, 42),
		Parent = card,
		Callback = function()
			stopRinging()
			action("Decline")
		end,
	})
	-- left of the Store / Rebirth buttons
	Theme.Tween(card, 0.35, { Position = UDim2.new(1, -96, 0.4, 0) }, Enum.EasingStyle.Back)
	task.spawn(function()
		local t = 0
		while ringer == card and Theme.Now() < info.Until do
			local menu = ctx.Gui:FindFirstChild("Menu")
			card.Visible = menu == nil or menu.Visible -- hidden during crate scenes, like the HUD
			local inRing = t % RING_EVERY
			if inRing < 0.05 and card.Visible then
				Theme.PlaySound("PhoneRing", 0.5)
			end
			phone.Rotation = if inRing < 0.8 then math.sin(inRing * 40) * 14 else 0
			t += task.wait(0.04)
			if t % RING_EVERY < inRing then
				t -= t % RING_EVERY -- start the next ring exactly at its beginning
			end
		end
		if ringer == card then
			stopRinging()
		end
	end)
end

----------------------------------------------------------------------
-- The call
----------------------------------------------------------------------
local function countTo(label: TextLabel, to: number)
	local from = offerShown
	offerShown = to
	task.spawn(function()
		local t0 = os.clock()
		while label.Parent and offerShown == to do
			local t = math.min((os.clock() - t0) / 0.5, 1)
			label.Text = Theme.Money(math.floor(from + (to - from) * (1 - (1 - t) ^ 3)))
			if t >= 1 then
				break
			end
			task.wait()
		end
	end)
end

local function open(info: any)
	closeWindow()
	ctx.CloseAll()
	offerShown = 0
	local brand = brandOf(info)
	local shade: Frame = Theme.new("Frame", {
		Name = "SponsorCall",
		BackgroundColor3 = Color3.fromRGB(5, 0, 15),
		BackgroundTransparency = 0.4,
		Size = UDim2.fromScale(1, 1),
		Active = true,
		ZIndex = 60,
		Parent = ctx.Gui,
	})
	window = shade
	local holder = Theme.new("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(W, H),
		ZIndex = 61,
		Parent = shade,
	})
	Theme.AutoScale(holder, W, H, if Theme.IsCompact() then 1.2 else 1)
	local card = Theme.new("Frame", { BackgroundColor3 = Theme.Colors.Bg, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), Parent = holder })
	Theme.Corner(card, 26)
	Theme.Stroke(card, brand.Color, 6)
	Theme.Gradient(card, Theme.Colors.BgLight, Theme.Colors.Bg, 90)
	local pop = Theme.new("UIScale", { Scale = 0.5, Parent = card })
	Theme.Tween(pop, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)

	-- left: the brand and the influencer it wants
	local left = Theme.new("Frame", { BackgroundColor3 = Theme.Darken(brand.Color, 0.45), Position = UDim2.fromOffset(16, 16), Size = UDim2.new(0, 210, 1, -32), Parent = card })
	Theme.Corner(left, 20)
	Theme.Gradient(left, brand.Color, Theme.Darken(brand.Color, 0.5), 90)
	Theme.Label({ Text = brand.Emoji, TextSize = 46, TextStrokeTransparency = 1, Position = UDim2.fromOffset(0, 8), Size = UDim2.new(1, 0, 0, 54), Parent = left })
	local title = Theme.Label({ Text = brand.Name, Font = Theme.FontTitle, TextSize = 26, TextScaled = true, Position = UDim2.fromOffset(10, 64), Size = UDim2.new(1, -20, 0, 34), Parent = left })
	Theme.Outline(title, 2)
	local av = Theme.Avatar(left, info.InfluencerId, UDim2.fromOffset(150, 176), info.Mutation)
	av.AnchorPoint = Vector2.new(0.5, 0)
	av.Position = UDim2.new(0.5, 0, 0, 108)
	Theme.Label({ Text = nameOf(info), TextSize = 20, TextScaled = true, TextStrokeTransparency = 0, Position = UDim2.new(0, 8, 1, -76), Size = UDim2.new(1, -16, 0, 26), Parent = left })
	local timer = Theme.Label({ Text = "", TextSize = 16, Font = Theme.FontBody, Position = UDim2.new(0, 8, 1, -42), Size = UDim2.new(1, -16, 0, 26), Parent = left })

	-- right: speech bubble, offer, buttons
	local bubble = Theme.new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), Position = UDim2.fromOffset(246, 20), Size = UDim2.new(1, -266, 0, 84), Parent = card })
	Theme.Corner(bubble, 18)
	local says = Theme.Label({ Text = "", TextSize = 21, TextColor3 = Color3.fromRGB(30, 25, 50), TextStrokeTransparency = 1, TextWrapped = true, Position = UDim2.fromOffset(14, 6), Size = UDim2.new(1, -28, 1, -12), Parent = bubble })
	Theme.Label({ Text = "THEIR OFFER", TextSize = 17, Font = Theme.FontBody, TextColor3 = Theme.Colors.SubText, Position = UDim2.fromOffset(246, 114), Size = UDim2.new(1, -266, 0, 22), Parent = card })
	local offer = Theme.Label({ Text = "$0", Font = Theme.FontTitle, TextSize = 66, TextColor3 = Theme.Colors.Cash, Position = UDim2.fromOffset(246, 138), Size = UDim2.new(1, -266, 0, 66), Parent = card })
	Theme.Outline(offer, 3)
	local steps = Theme.new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(246, 212), Size = UDim2.new(1, -266, 0, 16), Parent = card })
	Theme.List(steps, 8, true, Enum.HorizontalAlignment.Center)
	local dots = {}
	for i in Sponsors.Steps do
		dots[i] = Theme.new("Frame", { BackgroundColor3 = Theme.Colors.Dark, Size = UDim2.fromOffset(52, 14), LayoutOrder = i, Parent = steps })
		Theme.Corner(dots[i], 7)
	end
	local buttons = Theme.new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(246, 246), Size = UDim2.new(1, -266, 0, 134), Parent = card })
	local take = Theme.Button({
		Text = "TAKE IT!",
		Color = Theme.Colors.Green,
		Size = UDim2.new(1, 0, 0, 64),
		TextSize = 30,
		Parent = buttons,
		Callback = function()
			action("Take")
		end,
	})
	local more = Theme.Button({
		Text = "MORE!",
		Color = Theme.Colors.Orange,
		Position = UDim2.fromOffset(0, 74),
		Size = UDim2.new(1, 0, 0, 60),
		TextSize = 22,
		Parent = buttons,
		Callback = function()
			if view then
				action("More", view.Step)
			end
		end,
	})
	view = { Step = 0, Says = says, Offer = offer, Dots = dots, Take = take, More = more, Pop = pop, Buttons = buttons }
	task.spawn(function()
		while window == shade and view do
			if view.Over then
				timer.Text = ""
				break
			end
			timer.Text = "⏳ " .. Theme.Time(info.Until - Theme.Now())
			task.wait(0.25)
		end
	end)
end

local function talk(info: any)
	stopRinging()
	if not window then
		open(info)
		view.Says.Text = string.format(brandOf(info).Hello, nameOf(info))
		Theme.PlaySound("Select", 0.5)
	elseif info.Step > view.Step then
		local lines = Sponsors.Raise[info.Step]
		view.Says.Text = lines[math.random(1, #lines)]
		Theme.PlaySound("Coins", 0.6, 0.9 + info.Step * 0.1)
		view.Pop.Scale = 1.06
		Theme.Tween(view.Pop, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
	end
	view.Step = info.Step
	countTo(view.Offer, info.Offer)
	for i, dot in view.Dots do
		dot.BackgroundColor3 = if i <= info.Step then Theme.Colors.Cash else Theme.Colors.Dark
	end
	if info.Next then
		view.More.Text = string.format("MORE!  %s  (%d%% they hang up)", Theme.Money(info.Next), math.floor(info.Risk * 100 + 0.5))
	else
		view.More.Text = "MAX OFFER!"
		Theme.SetButtonEnabled(view.More, false)
	end
end

local function over(text: string, seconds: number)
	view.Over = true
	view.Says.Text = text
	view.Buttons.Visible = false
	local mine = window
	task.delay(seconds, function()
		if window == mine then
			closeWindow()
		end
	end)
end

local function onCall(info: any)
	if type(info) ~= "table" then
		return
	end
	if info.Phase == "Ring" then
		closeWindow()
		ring(info)
	elseif info.Phase == "Talk" then
		talk(info)
	elseif info.Phase == "Deal" and view then
		over("DEAL! The money is yours!", 1.6)
		Theme.PlaySound("Cash", 0.7)
		ctx.Effects.Confetti(if info.Step >= 4 then 45 else 20, { Theme.Colors.Cash, Theme.Colors.Yellow, Theme.Colors.Green })
		ctx.Toast(string.format("🤝 %s paid you %s!", brandOf(info).Name, Theme.Money(info.Offer)), Theme.Colors.Cash)
	elseif info.Phase == "HungUp" and view then
		over(Sponsors.HangUp[math.random(1, #Sponsors.HangUp)], 2.2)
		offerShown = -1 -- stops a running count
		view.Offer.Text = "NO DEAL"
		view.Offer.TextColor3 = Theme.Colors.Red
		Theme.PlaySound("Robbed", 0.5)
	else
		stopRinging()
		closeWindow()
	end
end

function SponsorPhone.Init(c: any)
	ctx = c
	Remotes.Event("SponsorCall").OnClientEvent:Connect(onCall)
	task.spawn(function()
		while true do
			task.wait(3)
			local at = Players.LocalPlayer:GetAttribute("SponsorNextAt")
			if type(at) == "number" and Theme.Now() >= at and not ringer and not window and not PromoCard.IsOpen() and ctx.IsCalm and ctx.IsCalm() and not ctx.IsNewcomer() then
				action("Ready")
			end
		end
	end)
end

return SponsorPhone
