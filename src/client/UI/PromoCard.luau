-- PromoCard: the moving sales window shared by UI/OfferPromo and UI/PassPromo.
-- Everything that moves is driven by one function of the time since opening (animate), so closing the window
-- stops it all: sun rays, things floating up, the picture bobbing, rows flying in, a number counting up,
-- the buy button breathing with a light sweeping over it, a confetti burst on opening.
-- Follows Settings "Effects" (attribute FxQuality): Low = no floating things and confetti, Off = a still window.
-- No flashing: every loop is slow and smooth.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Icons = require(script.Parent.Icons)
local Theme = require(script.Parent.Theme)

local PromoCard = {}

local W, H = 780, 460
local LEFT = 278 -- width of the picture column
local TAP_GUARD = 0.6 -- s in which a tap next to the window does not close it (the player was tapping the game)
local WHITE = Color3.new(1, 1, 1)
local GOLD = Color3.fromRGB(255, 214, 40)
local CONFETTI = { GOLD, Theme.Colors.Pink, Theme.Colors.Cyan, Theme.Colors.Green, Theme.Colors.Orange, WHITE }
local CENTER = Vector2.new(0.5, 0.5)

export type Chip = { Top: string, Bottom: string, Color: Color3 }
export type Spec = {
	Name: string, -- of the window
	Gui: Instance,
	Color: Color3, -- main colour of the card
	Head: string, -- on the ribbon
	Title: string,
	Hero: string, -- the big shout; "%s" in it = Count
	Count: { From: number, To: number, Format: (number) -> string }?,
	Rows: { string },
	Chips: { Chip }?, -- crate odds
	Badge: string, -- sticker under the picture
	Image: string?, -- icon pack name, used when Picture is missing or fails
	Picture: ((parent: Frame, alive: () -> boolean) -> ())?, -- 3D picture
	Fx: { string }, -- icon pack names that float up
	Buy: { Text: string, Callback: () -> () },
	Other: { Text: string, Callback: (() -> ())? }, -- the second button
}

local current: TextButton? = nil

function PromoCard.Close()
	if current then
		current:Destroy()
		current = nil
	end
end

function PromoCard.IsOpen(): boolean
	return current ~= nil
end

-- 0..1 with a little overshoot
local function backOut(x: number): number
	x = math.clamp(x, 0, 1) - 1
	return 1 + 2.7 * x ^ 3 + 1.7 * x ^ 2
end

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return 1 - (1 - x) ^ 3
end

-- one line of fat text that shrinks to fit
local function fit(props: { [string]: any }, max: number, outline: number): TextLabel
	props.Font = Theme.FontTitle
	props.TextScaled = true
	props.TextStrokeTransparency = 1
	local lbl = Theme.Label(props)
	Theme.new("UITextSizeConstraint", { MaxTextSize = max, MinTextSize = 12, Parent = lbl })
	Theme.Outline(lbl, outline)
	return lbl
end

local function image(name: string?, props: { [string]: any }): GuiObject
	local id = Icons.Image(name)
	if id then
		props.BackgroundTransparency = 1
		props.ScaleType = Enum.ScaleType.Fit
		props.Image = id
		return Theme.new("ImageLabel", props)
	end
	props.Text = "🎁"
	props.TextScaled = true
	return Theme.Label(props)
end

-- long light beams through one point; they turn as one because each is a bar through the middle
local function sunRays(parent: Instance, at: UDim2, count: number, length: number, width: number, color: Color3, transparency: number): (number) -> ()
	local bars = {}
	for i = 1, count do
		local bar = Theme.new("Frame", {
			Name = "Ray",
			AnchorPoint = CENTER,
			BackgroundColor3 = color,
			BorderSizePixel = 0,
			Position = at,
			Size = UDim2.fromOffset(length, width),
			Parent = parent,
		})
		Theme.new("UIGradient", {
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.42, transparency),
				NumberSequenceKeypoint.new(0.58, transparency),
				NumberSequenceKeypoint.new(1, 1),
			}),
			Parent = bar,
		})
		bars[i] = bar
	end
	return function(angle: number)
		for i, bar in bars do
			bar.Rotation = angle + (i - 1) * 180 / count
		end
	end
end

function PromoCard.Open(spec: Spec)
	PromoCard.Close()
	local fx = Players.LocalPlayer:GetAttribute("FxQuality")
	local still, rich = fx == "Off", fx ~= "Off" and fx ~= "Low"
	local openedAt = os.clock()
	local dark = Theme.Darken(spec.Color, 0.62)
	local loops: { (t: number) -> () } = {}

	local shade: TextButton = Theme.new("TextButton", {
		Name = spec.Name,
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = Color3.fromRGB(12, 10, 40),
		BackgroundTransparency = 0.25,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 86,
	})
	current = shade
	shade.Activated:Connect(function()
		if os.clock() - openedAt > TAP_GUARD then
			PromoCard.Close()
		end
	end)
	local function alive(): boolean
		return current == shade
	end

	local holder = Theme.new("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = CENTER,
		Position = UDim2.new(0.5, 0, 0.5, 14),
		Size = UDim2.fromOffset(W, H),
		Parent = shade,
	})
	Theme.AutoScale(holder, W, H + 90, if Theme.IsCompact() then 1.2 else 1.12)
	local turnBack = sunRays(holder, UDim2.fromScale(0.5, 0.5), 9, 1500, 70, Theme.Lighten(spec.Color, 0.45), 0.72)

	local card = Theme.new("TextButton", { -- a button, so taps on it do not close the window
		Name = "Card",
		AutoButtonColor = false,
		Text = "",
		AnchorPoint = CENTER,
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		ZIndex = 2,
		Parent = holder,
	})
	Theme.Corner(card, 30)
	Theme.Gradient(card, spec.Color, dark, 90)
	local border = Theme.Stroke(card, WHITE, 7)
	local borderShine = Theme.new("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, GOLD),
			ColorSequenceKeypoint.new(0.4, Color3.fromRGB(255, 150, 20)),
			ColorSequenceKeypoint.new(0.5, WHITE),
			ColorSequenceKeypoint.new(0.6, Color3.fromRGB(255, 150, 20)),
			ColorSequenceKeypoint.new(1, GOLD),
		}),
		Parent = border,
	})
	local pop = Theme.new("UIScale", { Scale = 1, Parent = card })

	-- moving background. CanvasGroup: a normal frame does not clip rotated things
	local back = Theme.new("CanvasGroup", { Name = "Back", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = card })
	Theme.Corner(back, 30)
	local middle = UDim2.new(0, LEFT / 2 + 8, 0.5, 0)
	local turnRays = sunRays(back, middle, 8, 1700, 64, WHITE, 0.72)
	if rich then
		for i = 1, 16 do
			local size = 34 + (i * 17) % 30
			local x, speed, phase = ((i * 0.618) % 1), 0.13 + (i % 5) * 0.025, (i * 0.37) % 1
			local thing = image(spec.Fx[(i - 1) % #spec.Fx + 1], {
				Name = "Float",
				AnchorPoint = CENTER,
				ImageTransparency = 0.45,
				Size = UDim2.fromOffset(size, size),
				Parent = back,
			})
			table.insert(loops, function(t)
				local p = (phase + t * speed) % 1
				thing.Position = UDim2.new(x, math.sin(t * 1.3 + i) * 14, 1.12 - p * 1.24, 0)
				thing.Rotation = math.sin(t * 1.1 + i * 2) * 25
			end)
		end
	end

	-- the picture
	local pic = Theme.new("Frame", { Name = "Picture", BackgroundTransparency = 1, AnchorPoint = CENTER, Position = middle, Size = UDim2.fromOffset(LEFT - 6, H - 70), ZIndex = 2, Parent = card })
	local picScale = Theme.new("UIScale", { Parent = pic })
	local shown = spec.Picture ~= nil and pcall(spec.Picture :: any, pic, alive)
	local icon: GuiObject? = nil
	if not shown then
		pic:ClearAllChildren()
		picScale = Theme.new("UIScale", { Parent = pic })
		icon = image(spec.Image, { Name = "Icon", AnchorPoint = CENTER, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(272, 272), Parent = pic })
	end

	local badge = Theme.new("Frame", { Name = "Badge", AnchorPoint = CENTER, Position = UDim2.new(0, LEFT / 2 + 8, 1, -48), Size = UDim2.fromOffset(210, 54), ZIndex = 4, Parent = card })
	Theme.Corner(badge, 27)
	Theme.Stroke(badge, WHITE, 4)
	Theme.Gradient(badge, Color3.fromRGB(255, 90, 110), Color3.fromRGB(200, 20, 70), 90)
	local badgeScale = Theme.new("UIScale", { Parent = badge })
	fit({ Text = spec.Badge, AnchorPoint = CENTER, Position = UDim2.new(0.5, 0, 0.5, 3), Size = UDim2.new(1, -28, 1, -12), Parent = badge }, 34, 3)

	-- right side: title, shout, rows or chips, buttons; it fills the card from top to bottom
	local right = Theme.new("Frame", { Name = "Right", BackgroundTransparency = 1, Position = UDim2.fromOffset(LEFT + 14, 34), Size = UDim2.fromOffset(W - LEFT - 38, H - 54), ZIndex = 3, Parent = card })
	fit({ Name = "Title", Text = string.upper(spec.Title), Size = UDim2.new(1, 0, 0, 50), Parent = right }, 46, 3)
	local heroBox = Theme.new("Frame", {
		Name = "Hero",
		AnchorPoint = CENTER,
		BackgroundColor3 = Theme.Ink,
		BackgroundTransparency = 0.35,
		Position = UDim2.new(0.5, 0, 0, 98),
		Size = UDim2.new(1, 0, 0, 84),
		Parent = right,
	})
	Theme.Corner(heroBox, 20)
	Theme.Stroke(heroBox, GOLD, 3)
	local heroScale = Theme.new("UIScale", { Parent = heroBox })
	local hero = fit({ Text = spec.Hero, TextColor3 = GOLD, AnchorPoint = CENTER, Position = UDim2.new(0.5, 0, 0.5, 4), Size = UDim2.new(1, -24, 1, -10), Parent = heroBox }, 72, 4)

	local top, room, gap = 150, 152, 7
	if spec.Chips then
		local n = #spec.Chips
		for i, chip in spec.Chips do
			local tile = Theme.new("Frame", {
				Name = "Chip" .. i,
				AnchorPoint = CENTER,
				Position = UDim2.new((i - 0.5) / n, 0, 0, top + 36),
				Size = UDim2.new(1 / n, if n > 1 then -8 else 0, 0, 72),
				Parent = right,
			})
			Theme.Corner(tile, 16)
			Theme.Stroke(tile, Theme.Ink, 3)
			Theme.Gradient(tile, Theme.Lighten(chip.Color, 0.15), Theme.Darken(chip.Color, 0.35), 90)
			fit({ Text = chip.Top, Position = UDim2.fromOffset(4, 6), Size = UDim2.new(1, -8, 0, 38), Parent = tile }, 36, 2.5)
			fit({ Text = string.upper(chip.Bottom), Position = UDim2.fromOffset(4, 44), Size = UDim2.new(1, -8, 0, 22), Parent = tile }, 19, 2)
			local scale = Theme.new("UIScale", { Parent = tile })
			table.insert(loops, function(t)
				scale.Scale = math.max(0.01, backOut((t - 0.5 - i * 0.1) / 0.3)) * (1 + 0.03 * math.sin(t * 3 - i))
			end)
		end
		top, room = top + 80, room - 80
	end
	local n = #spec.Rows
	local rowH = (room - gap * (n - 1)) / n
	for i, text in spec.Rows do
		local y = top + (i - 1) * (rowH + gap)
		local row = Theme.new("Frame", { Name = "Row" .. i, BackgroundColor3 = WHITE, BackgroundTransparency = 0.78, Position = UDim2.fromOffset(0, y), Size = UDim2.new(1, 0, 0, rowH), Parent = right })
		Theme.Corner(row, math.min(16, rowH / 2.6))
		local tick = image("Check", { Name = "Tick", AnchorPoint = CENTER, Position = UDim2.new(0, 28, 0.5, 0), Size = UDim2.fromOffset(math.min(rowH - 4, 42), math.min(rowH - 4, 42)), Parent = row })
		fit({ Text = text, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(56, 3), Size = UDim2.new(1, -68, 1, -4), Parent = row }, math.min(32, rowH * 0.72), 2.5)
		table.insert(loops, function(t)
			local k = backOut((t - 0.6 - i * 0.13) / 0.35)
			row.Visible = k > 0
			row.Position = UDim2.fromOffset((1 - k) * 560, y)
			tick.Rotation = math.sin(t * 2.5 - i * 0.8) * 12
		end)
	end

	-- buttons: each in a frame of its own, because Theme.Button already owns the scale of the button
	local function button(name: string, x: number, width: number, text: string, color: Color3, size: number, callback: (() -> ())?): (Frame, UIScale, TextButton)
		local box = Theme.new("Frame", { Name = name .. "Box", BackgroundTransparency = 1, AnchorPoint = CENTER, Position = UDim2.new(0, x + width / 2, 1, -42), Size = UDim2.fromOffset(width, 84), ZIndex = 2, Parent = right })
		local scale = Theme.new("UIScale", { Parent = box })
		local btn = Theme.Button({ Name = name, Text = text, Color = color, Size = UDim2.fromScale(1, 1), TextSize = size, Radius = 22, StrokeThickness = 4, Parent = box, Callback = function()
			PromoCard.Close()
			if callback then
				callback()
			end
		end })
		return box, scale, btn
	end
	local width = W - LEFT - 38
	local _, otherScale = button("Other", 0, 142, spec.Other.Text, Theme.Darken(spec.Color, 0.35), 21, spec.Other.Callback)
	local buyBox, buyScale, buy = button("Buy", 154, width - 154, spec.Buy.Text, Theme.Colors.Green, 34, spec.Buy.Callback)
	local sweepBox = Theme.new("CanvasGroup", { Name = "Sweep", BackgroundTransparency = 1, Interactable = false, Size = UDim2.fromScale(1, 1), ZIndex = 2, Parent = buy })
	Theme.Corner(sweepBox, 22)
	local sweep = Theme.new("Frame", { AnchorPoint = CENTER, BackgroundColor3 = WHITE, BackgroundTransparency = 0.55, BorderSizePixel = 0, Rotation = 20, Position = UDim2.fromScale(-0.3, 0.5), Size = UDim2.fromOffset(34, 190), Parent = sweepBox })

	-- ribbon over the top edge
	local ribbon = Theme.new("Frame", { Name = "Ribbon", AnchorPoint = CENTER, Position = UDim2.new(0.5, 0, 0, -12), Size = UDim2.fromOffset(560, 60), ZIndex = 5, Parent = card })
	Theme.Corner(ribbon, 18)
	Theme.Stroke(ribbon, Theme.Ink, 4)
	Theme.Gradient(ribbon, Color3.fromRGB(255, 226, 70), Color3.fromRGB(255, 140, 20), 90)
	local ribbonScale = Theme.new("UIScale", { Parent = ribbon })
	fit({ Text = spec.Head, AnchorPoint = CENTER, Position = UDim2.new(0.5, 0, 0.5, 3), Size = UDim2.new(1, -36, 1, -12), Parent = ribbon }, 38, 3)

	Theme.Button({
		Name = "Close",
		Text = "X",
		Color = Theme.Colors.Red,
		AnchorPoint = CENTER,
		Position = UDim2.new(1, -10, 0, 10),
		Size = UDim2.fromOffset(60, 60),
		TextSize = 32,
		Radius = 18,
		ZIndex = 6,
		Parent = card,
		Callback = PromoCard.Close,
	})

	-- confetti thrown from behind the card when it lands
	if rich then
		for i = 1, 36 do
			local angle, power = i * 2.399, 420 + (i * 97) % 380
			local bit = Theme.new("Frame", { Name = "Confetti", AnchorPoint = CENTER, BackgroundColor3 = CONFETTI[i % #CONFETTI + 1], BorderSizePixel = 0, Size = UDim2.fromOffset(12 + i % 3 * 4, 20), ZIndex = 3, Visible = false, Parent = holder })
			Theme.Corner(bit, 4)
			table.insert(loops, function(t)
				local s = t - 0.12
				bit.Visible = s > 0 and s < 1.8
				if bit.Visible then
					bit.Position = UDim2.new(0.5, math.cos(angle) * power * smooth(s / 1.1) * 1.25, 0.5, math.sin(angle) * power * smooth(s / 1.1) * 0.75 + 330 * s * s)
					bit.Rotation = i * 40 + s * (200 + i * 9)
					bit.BackgroundTransparency = math.clamp((s - 1.1) / 0.7, 0, 1)
				end
			end)
		end
	end

	local function animate(t: number)
		turnBack(t * 9)
		turnRays(-t * 14)
		borderShine.Rotation = t * 70 % 360
		pop.Scale = 0.55 + 0.45 * backOut(t / 0.35)
		ribbonScale.Scale = math.max(0.01, backOut((t - 0.2) / 0.3))
		ribbon.Rotation = -1.5 + math.sin(t * 2.2) * 1.6
		picScale.Scale = math.max(0.01, backOut((t - 0.1) / 0.45)) * (1 + 0.035 * math.sin(t * 2.6))
		pic.Position = middle + UDim2.fromOffset(0, math.sin(t * 1.9) * 9 - 18)
		if icon then
			icon.Rotation = math.sin(t * 1.6) * 9
		end
		badgeScale.Scale = math.max(0.01, backOut((t - 0.75) / 0.3)) * (1 + 0.05 * math.sin(t * 3.4))
		badge.Rotation = -7 + math.sin(t * 1.7) * 3
		heroScale.Scale = math.max(0.01, backOut((t - 0.35) / 0.35)) * (1 + 0.022 * math.sin(t * 4))
		local count = spec.Count
		if count then
			local text = string.format(spec.Hero, count.Format(count.From + (count.To - count.From) * smooth((t - 0.5) / 1.1)))
			if hero.Text ~= text then
				hero.Text = text
			end
		end
		otherScale.Scale = math.max(0.01, backOut((t - 0.45) / 0.3))
		-- the buy button breathes, and every 3 s it wiggles while a light runs over it
		local beat = t % 3
		buyScale.Scale = math.max(0.01, backOut((t - 0.45) / 0.3)) * (1 + 0.025 * math.sin(t * 4.5))
		buyBox.Rotation = if t > 3 and beat < 0.5 then math.sin(beat * 25) * 2.4 * (1 - beat / 0.5) else 0
		sweep.Position = UDim2.fromScale(-0.3 + math.min(beat / 0.8, 1) * 1.6, 0.5)
		for _, fn in loops do
			fn(t)
		end
	end

	animate(if still then 60 else 0)
	shade.Parent = spec.Gui
	if not still then
		local t = 0
		local run = RunService.RenderStepped:Connect(function(dt)
			t += dt
			animate(t)
		end)
		shade.Destroying:Connect(function()
			run:Disconnect()
		end)
	end
	Theme.PlaySound("Whoosh", 0.45)
	local function later(delay: number, key: string, volume: number, pitch: number)
		task.delay(delay, function()
			if alive() then
				Theme.PlaySound(key, volume, pitch)
			end
		end)
	end
	later(0.35, "WinRare", 0.4, 1.1)
	for i = 1, n + (if spec.Chips then #spec.Chips else 0) do
		later(0.5 + i * 0.13, "Tick", 0.4, 1 + i * 0.12) -- rising with every row
	end
	if spec.Count then
		later(1.5, "Coins", 0.4, 1.1)
	end
end

return PromoCard
