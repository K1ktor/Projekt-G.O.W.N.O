-- What the trade-up wheel shows for somebody the player already has (someone new gets the big cutscene instead).
-- No window: the 3D influencer jumps out of the winning field to the middle of the screen, the name plate slides in
-- like in the gacha, then the new copy goes into the star bar. A full bar = a new star slams in and the income counts up.
-- Everything is placed by one function of the time since opening. Follows Settings "Effects" (attribute FxQuality).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local Icons = require(script.Parent.Icons)
local Theme = require(script.Parent.Theme)

local Result = {}

local W, H = 1000, 700
local CENTER = Vector2.new(0.5, 0.5)
local WHITE = Color3.new(1, 1, 1)
local INK = Color3.fromRGB(22, 12, 44)
local GOLD = Color3.fromRGB(255, 205, 60)
local GREEN = Color3.fromRGB(110, 255, 130)
local EMPTY = Color3.fromRGB(70, 62, 104)
local FIGURE_Y = 232 -- middle of the influencer
local FILL_AT = 1.25 -- s: the new copy goes into the bar
local STAR_AT = 1.65 -- s: the new star lands
local TAP_AT = 1 -- s: from now on a tap closes it

local function span(t: number, a: number, b: number): number
	return math.clamp((t - a) / (b - a), 0, 1)
end
local function out(u: number): number
	return 1 - (1 - u) ^ 3
end
-- overshoots a little
local function back(u: number): number
	local x = u - 1
	return 1 + 2.7 * x ^ 3 + 1.7 * x ^ 2
end
local function lerp(a: number, b: number, u: number): number
	return a + (b - a) * u
end

-- fat outlined text that shrinks to fit its box
local function fat(props: { [string]: any }, size: number, outline: number): TextLabel
	props.AnchorPoint = CENTER
	props.Font = Theme.FontTitle
	props.TextScaled = true
	props.TextWrapped = false
	props.TextStrokeTransparency = 1
	local label = Theme.Label(props)
	Theme.new("UITextSizeConstraint", { MaxTextSize = size, MinTextSize = 10, Parent = label })
	Theme.Outline(label, outline).Color = INK
	return label
end

-- the 3D influencer without its podium; returns a function that turns it (nil = no model, the flat avatar is there)
local function figure(parent: Instance, id: string, mutation: string?): ((number) -> ())?
	local ok, turn = pcall(function()
		local model = require(Shared.Models.ModelLibrary).Influencer(id, {})
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") and d:GetAttribute("Group") == "set" then
				d:Destroy()
			end
		end
		local view = Theme.new("ViewportFrame", {
			Name = "Figure",
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			Ambient = Color3.fromRGB(185, 180, 195),
			LightColor = WHITE,
			LightDirection = Vector3.new(-0.6, -1, 1),
			Parent = parent,
		})
		model.Parent = view
		local cf, size = model:GetBoundingBox()
		local cam = Instance.new("Camera")
		cam.FieldOfView = 30
		cam.Parent = view
		view.CurrentCamera = cam
		local dist = math.max(size.X, size.Y) * 2.15
		return function(a: number)
			cam.CFrame = CFrame.lookAt(cf.Position + Vector3.new(math.sin(a), 0.1, -math.cos(a)) * dist, cf.Position)
		end
	end)
	if ok then
		return turn
	end
	warn("[TradeUpResult] no model for", id, turn)
	local av = Theme.Avatar(parent, id, UDim2.fromScale(0.5, 0.7), mutation)
	av.AnchorPoint = CENTER
	av.Position = UDim2.fromScale(0.5, 0.5)
	return nil
end

-- result = answer of TradeUpService. `behind(t)` keeps the wheel and its confetti moving, `onClose` runs once.
function Result.Show(parent: Instance, result: any, behind: (number) -> (), onClose: () -> ())
	local inf = Config.Influencers[result.Id]
	local fx = Players.LocalPlayer:GetAttribute("FxQuality")
	local color = Theme.RarityColor(result.Rarity)
	local cash = tonumber(result.Cash) or 0
	local copies = Config.SanitizeCopies(result.Copies)
	-- a copy joined the ones the player has. Not so for someone new, a MAX one (pays cash) or one that was sold or stolen before
	local joined = copies > 1 and cash == 0 and not result.IsNew
	local before = if joined then copies - 1 else copies
	local stars = Config.StarsFromCopies(copies)
	local starUp = Config.StarsFromCopies(before) < stars
	local function income(n: number): number
		return Theme.RecordIncome({ Id = result.Id, Mutation = result.Mutation, Copies = n })
	end

	local shade = Theme.new("TextButton", {
		Name = "Result",
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Theme.Darken(color, 0.88),
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 10,
		Parent = parent,
	})
	local stage = Theme.new("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = CENTER,
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(W, H),
		Parent = shade,
	})
	Theme.AutoScale(stage, W, H)

	-- sun rays and the round medal behind the influencer
	local rays = {}
	for i = 1, if fx == "Low" then 5 else 9 do
		rays[i] = Theme.new("Frame", {
			Name = "Ray",
			AnchorPoint = CENTER,
			BackgroundColor3 = Theme.Lighten(color, if i % 2 == 0 then 0.1 else 0.45),
			BorderSizePixel = 0,
			Position = UDim2.fromOffset(W / 2, FIGURE_Y),
			Parent = stage,
		})
		Theme.new("UIGradient", {
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.38, 0.45),
				NumberSequenceKeypoint.new(0.62, 0.45),
				NumberSequenceKeypoint.new(1, 1),
			}),
			Parent = rays[i],
		})
	end
	local medal = Theme.new("Frame", {
		Name = "Medal",
		AnchorPoint = CENTER,
		Position = UDim2.fromOffset(W / 2, FIGURE_Y),
		Size = UDim2.fromOffset(340, 340),
		ZIndex = 2,
		Parent = stage,
	})
	Theme.Corner(medal, 170)
	Theme.Gradient(medal, Theme.Darken(color, 0.15), Theme.Darken(color, 0.7), 90)
	Theme.Stroke(medal, GOLD, 9)
	local medalScale = Theme.new("UIScale", { Scale = 0, Parent = medal })

	local body = Theme.new("Frame", {
		Name = "Body",
		BackgroundTransparency = 1,
		AnchorPoint = CENTER,
		Size = UDim2.fromOffset(500, 500),
		ZIndex = 3,
		Parent = stage,
	})
	local bodyScale = Theme.new("UIScale", { Scale = 0.1, Parent = body })
	local turn = figure(body, result.Id, result.Mutation)

	-- name plate, the same look as in the gacha cutscene
	local edge = Theme.new("Frame", { BackgroundColor3 = WHITE, BorderSizePixel = 0, AnchorPoint = CENTER, Size = UDim2.fromOffset(3200, 104), Rotation = -3, ZIndex = 4, Parent = stage })
	local plate = Theme.new("Frame", { BackgroundColor3 = Theme.Darken(color, 0.45), BorderSizePixel = 0, AnchorPoint = CENTER, Size = UDim2.fromOffset(3200, 92), Rotation = -3, ZIndex = 5, Parent = stage })
	local name = fat({ Text = string.upper(inf.Name), Rotation = -3, Position = UDim2.fromOffset(W / 2, 450), Size = UDim2.fromOffset(760, 84), ZIndex = 6, Parent = stage }, 74, 5)
	local nameScale = Theme.new("UIScale", { Parent = name })
	local rarity = fat({ Text = string.upper(result.Rarity), TextColor3 = Theme.Lighten(color, 0.25), Rotation = -3, Size = UDim2.fromOffset(290, 54), ZIndex = 6, Parent = stage }, 48, 4)
	local earns = fat({ Text = "", TextColor3 = GREEN, Rotation = -3, Size = UDim2.fromOffset(290, 54), ZIndex = 6, Parent = stage }, 48, 4)
	local earnsScale = Theme.new("UIScale", { Parent = earns })

	-- stickers beside the influencer: what happened, mutation
	local stickers = {}
	local function sticker(text: string, tint: Color3, at: number, right: boolean)
		local label = fat({
			Text = text,
			TextColor3 = tint,
			Rotation = if right then 9 else -9,
			Position = UDim2.fromOffset(if right then W - 165 else 165, if right then 130 else 170),
			Size = UDim2.fromOffset(310, 74),
			Visible = false,
			ZIndex = 7,
			Parent = stage,
		}, 58, 5)
		table.insert(stickers, { Label = label, At = at, Scale = Theme.new("UIScale", { Parent = label }) })
	end
	if result.IsNew then
		sticker("NEW!", GOLD, 0.75, true)
	elseif cash > 0 then
		sticker("+" .. Theme.Money(cash), GREEN, STAR_AT, true)
	elseif starUp then
		sticker("STAR UP!", GOLD, STAR_AT + 0.05, true)
	elseif not joined then
		sticker("GOT IT!", GOLD, 0.75, true)
	else
		sticker("+1 COPY", GOLD, FILL_AT, true)
	end
	local mutation = Theme.Mutation(result.Mutation)
	if mutation and mutation.Name ~= "Normal" then
		sticker(string.upper(mutation.Name) .. "!", mutation.Color or GOLD, 0.85, false)
	end

	-- stars
	local slots = {}
	local starImage, emptyImage = Icons.Image("Star"), Icons.Image("StarEmpty")
	for i = 1, Config.Stars.Max do
		local props: any = {
			Name = "Star" .. i,
			BackgroundTransparency = 1,
			AnchorPoint = CENTER,
			Position = UDim2.fromOffset(W / 2 + (i - (Config.Stars.Max + 1) / 2) * 68, 546),
			Size = UDim2.fromOffset(66, 66),
			ZIndex = 6,
			Parent = stage,
		}
		local star
		if starImage then
			props.Image = starImage
			props.ScaleType = Enum.ScaleType.Fit
			star = Theme.new("ImageLabel", props)
		else
			star = fat(props, 64, 4)
			star.Text = "★"
		end
		slots[i] = { Label = star, Scale = Theme.new("UIScale", { Parent = star }) }
	end
	local function paintStar(i: number, lit: boolean)
		local star = slots[i].Label
		if starImage then
			star.Image = if lit then starImage else emptyImage or starImage
			star.ImageColor3 = if lit then WHITE elseif emptyImage then Color3.fromRGB(120, 108, 160) else EMPTY
			star.ImageTransparency = if lit then 0 else 0.25
		else
			star.TextColor3 = if lit then GOLD else EMPTY
		end
	end
	local ring = Theme.new("Frame", { BackgroundTransparency = 1, AnchorPoint = CENTER, Position = slots[stars].Label.Position, ZIndex = 5, Visible = false, Parent = stage })
	Theme.Corner(ring, 400)
	local ringStroke = Theme.Stroke(ring, GOLD, 8)

	-- one box per copy that is needed for the next star
	local fromStars, have, need = Config.StarProgress(before)
	local boxes = {}
	if joined and need > 0 then
		local w = math.min(76, 300 / need)
		for i = 1, need do
			local box = Theme.new("Frame", {
				Name = "Copy" .. i,
				BackgroundColor3 = INK,
				AnchorPoint = CENTER,
				Position = UDim2.fromOffset(W / 2 + (i - (need + 1) / 2) * w, 600),
				Size = UDim2.fromOffset(w - 8, 20),
				ZIndex = 6,
				Parent = stage,
			})
			Theme.Corner(box, 10)
			Theme.Stroke(box, WHITE, 3)
			local fill = Theme.new("Frame", { BackgroundColor3 = GOLD, Size = UDim2.fromScale(if i <= have then 1 else 0, 1), Parent = box })
			Theme.Corner(fill, 10)
			boxes[i] = { Box = box, Fill = fill }
		end
	end

	local closed = false
	local loop: RBXScriptConnection? = nil
	local function close()
		if not closed then
			closed = true
			if loop then
				loop:Disconnect()
			end
			onClose()
		end
	end
	local button = Theme.Button({
		Text = "NICE!",
		Color = Theme.Colors.Green,
		AnchorPoint = CENTER,
		Position = UDim2.fromOffset(W / 2, 656),
		Size = UDim2.fromOffset(250, 72),
		TextSize = 44,
		Parent = stage,
		Callback = close,
	})
	button.ZIndex = 8
	button.Visible = false

	local cues: { { any } } = {
		{ 0, "Whoosh", 0.8, 0.9 },
		{ 0.35, "Boom", 0.6, 1.1 },
		{ 0.4, Sounds.DropKey(Theme.RarityOrder(result.Rarity)) or "WinRare" },
		{ 0.5, "Whoosh", 0.5, 1.2 },
	}
	if cash > 0 then
		table.insert(cues, { STAR_AT, "Cash" })
	elseif joined then
		table.insert(cues, { FILL_AT, "Coins", 0.6, 1.2 })
	end
	if starUp then
		table.insert(cues, { STAR_AT, "HeavyHit", 0.7, 1.1 })
		table.insert(cues, { STAR_AT, "Unlock", 0.9, 1.2 })
	end

	local still = fx == "Off"
	local function draw(t: number)
		local fly = span(t, 0, 0.42)
		shade.BackgroundTransparency = lerp(1, 0.05, out(span(t, 0, 0.3)))
		for i, ray in rays do
			ray.Size = UDim2.fromOffset(1500 * out(span(t, 0.25, 0.7)), 66)
			ray.Rotation = (if still then 0 else t * 14) + (i - 1) * 180 / #rays
		end
		medalScale.Scale = math.max(0, back(span(t, 0.2, 0.55)))
		-- out of the winning field at the top, a hop, down into the middle; then it breathes and looks around
		local hop = if still or t < 0.42 then 0 else math.abs(math.sin((t - 0.42) * 2.2)) * 5
		body.Position = UDim2.fromOffset(W / 2, lerp(120, FIGURE_Y, back(fly)) - hop)
		bodyScale.Scale = lerp(0.12, 1, back(fly)) * (1 + 0.07 * math.sin(math.pi * span(t, STAR_AT, STAR_AT + 0.3)))
		if turn then
			turn(if still then 0.2 else (1 - out(span(t, 0, 0.7))) * math.pi * 2 + math.sin(t * 0.9) * 0.45)
		end

		local slide = out(span(t, 0.35, 0.6))
		edge.Position = UDim2.fromOffset(lerp(-1700, W / 2, slide), 446)
		plate.Position = UDim2.fromOffset(lerp(2700, W / 2, slide), 446)
		local pop = span(t, 0.5, 0.7)
		name.Visible = pop > 0
		nameScale.Scale = lerp(2.2, 1, out(pop))
		local sub = out(span(t, 0.65, 0.85))
		rarity.Visible, earns.Visible = sub > 0, sub > 0
		rarity.Position = UDim2.fromOffset(lerp(0, 170, sub), 546)
		earns.Position = UDim2.fromOffset(lerp(W, W - 170, sub), 511)
		local count = out(span(t, STAR_AT, STAR_AT + 0.6))
		earns.Text = "+" .. Theme.Money(math.floor(lerp(income(before), income(copies), count))) .. "/s"
		earnsScale.Scale = if starUp then 1 + 0.35 * math.sin(math.pi * span(t, STAR_AT, STAR_AT + 0.6)) else 1

		for _, s in stickers do
			local u = span(t, s.At, s.At + 0.22)
			s.Label.Visible = u > 0
			s.Scale.Scale = lerp(2.4, 1, back(u)) * (if still then 1 else 1 + 0.03 * math.sin(t * 5))
		end
		for i, s in slots do
			local u = span(t, 0.7 + i * 0.07, 0.9 + i * 0.07)
			local lit = i <= fromStars or i <= stars and t >= STAR_AT
			local size = math.max(0, back(u))
			if starUp and i == stars and t >= STAR_AT then
				size = lerp(3, 1, back(span(t, STAR_AT, STAR_AT + 0.25)))
			end
			s.Scale.Scale = size
			paintStar(i, lit)
		end
		local boom = span(t, STAR_AT + 0.1, STAR_AT + 0.6)
		ring.Visible = starUp and boom > 0 and boom < 1
		ring.Size = UDim2.fromOffset(40 + 260 * out(boom), 40 + 260 * out(boom))
		ringStroke.Transparency = boom
		local gone = if starUp then out(span(t, STAR_AT, STAR_AT + 0.25)) else 0 -- a full bar turns into the star
		for i, b in boxes do
			local u = back(span(t, 0.9 + i * 0.04, 1.1 + i * 0.04)) * (1 - gone)
			b.Box.Visible = u > 0.02
			b.Box.Size = UDim2.fromOffset((math.min(76, 300 / #boxes) - 8) * math.max(u, 0), 20)
			if i == have + 1 then
				b.Fill.Size = UDim2.fromScale(out(span(t, FILL_AT, FILL_AT + 0.3)), 1)
			end
		end
		button.Visible = t >= TAP_AT + 0.1
	end

	local t, cue = 0, 1
	table.sort(cues, function(a, b)
		return a[1] < b[1]
	end)
	draw(0)
	loop = RunService.RenderStepped:Connect(function(dt: number)
		if not shade.Parent then
			close()
			return
		end
		t += math.min(dt, 0.1)
		while cues[cue] and cues[cue][1] <= t do
			Theme.PlaySound(cues[cue][2], cues[cue][3], cues[cue][4])
			cue += 1
		end
		draw(t)
		behind(t)
	end)
	shade.Activated:Connect(function()
		if t >= TAP_AT then
			close()
		end
	end)
end

return Result
