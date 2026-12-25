-- Drama: two influencers in my base shout at each other (speech bubbles), then a small card asks me to settle it.
-- Server: DramaService, numbers and texts: Shared/Dramas.
--   * The card sits at the edge of the screen like a ringing sponsor, never blocks the game and leaves by itself.
--   * A bad ending is a rain cloud over both heads, drawn only here.
--   * Settings "Effects": Off = no bubbles and no cloud, only the card.
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Dramas = require(Shared:WaitForChild("Dramas"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local PromoCard = require(script.Parent.PromoCard)
local SpeechBubble = require(script.Parent.SpeechBubble)
local Theme = require(script.Parent.Theme)

local Drama = {}

local me = Players.LocalPlayer
local PINK = Color3.fromRGB(255, 90, 150)
local W, H = 330, 306
local LEAVE = 130 -- studs from the middle of the base: the player walked off, the drama ends
local PEACE = 60 -- s without dramas after a theft or a knock-out
local RESULT_TIME = 6 -- s the result stays on the card

local ctx: any
local current: any = nil -- { Info, Drama, Chosen }
local card: Frame? = nil
local bubbles: { SpeechBubble.Bubble } = {}
local talk = 0 -- a new number stops the older conversation

----------------------------------------------------------------------
-- The two in the base
----------------------------------------------------------------------
local function myPlot(): Instance?
	local plots = Workspace:FindFirstChild("Plots")
	for _, plot in if plots then plots:GetChildren() else {} do
		if plot:GetAttribute("OwnerUserId") == me.UserId then
			return plot
		end
	end
	return nil
end

local function modelOf(who: any): Model?
	local plot = myPlot()
	local folder = plot and plot:FindFirstChild("Influencers")
	for _, m in if folder then folder:GetChildren() else {} do
		if m:GetAttribute("Uid") == who.Uid and m:IsA("Model") then
			return m
		end
	end
	return nil
end

local function myPosition(): Vector3?
	local root = me.Character and me.Character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root.Position else nil
end

-- near my own base; the server checks the exact place
local function atHome(): boolean
	local plot, pos = myPlot(), myPosition()
	local base = plot and plot:FindFirstChild("Base")
	return pos ~= nil and base ~= nil and base:IsA("BasePart") and (base.Position - pos).Magnitude < LEAVE
end

local function nameOf(who: any): string
	local inf = Config.Influencers[who.Id]
	return if inf then inf.Name else "Somebody"
end

local function hush()
	talk += 1
	for _, b in bubbles do
		SpeechBubble.Hide(b)
	end
end

-- says the lines in turns (A, B, A...), then calls `after`
local function speak(info: any, lines: { string }, after: (() -> ())?)
	hush()
	local mine = talk
	task.spawn(function()
		for i, line in if me:GetAttribute("FxQuality") == "Off" then {} else lines do
			local side = (i - 1) % 2 + 1
			local model = modelOf(if side == 1 then info.A else info.B)
			SpeechBubble.Hide(bubbles[side])
			if model and SpeechBubble.ShowOver(bubbles[side], line, model) then
				task.wait(1.4 + #line * 0.045)
			end
			if talk ~= mine then
				return
			end
		end
		task.wait(1)
		if talk == mine then
			hush()
			if after then
				after()
			end
		end
	end)
end

----------------------------------------------------------------------
-- Rain cloud
----------------------------------------------------------------------
local function rain(model: Model?)
	local plate = model and model:FindFirstChild("InfluencerBillboard")
	local head = if plate and plate:IsA("BillboardGui") then plate.Adornee else nil
	if not model or not head or not head:IsA("BasePart") then
		return
	end
	local cloud = Instance.new("Model")
	cloud.Name = "DramaCloud"
	local top = head.Position + Vector3.new(0, head.Size.Y / 2 + 2, 0)
	for i, p in { { 0, 0, 0, 2 }, { -1.1, -0.2, 0.1, 1.5 }, { 1.1, -0.2, -0.1, 1.6 }, { 0.2, -0.1, 0.8, 1.4 } } do
		local puff = Instance.new("Part")
		puff.Name = "Puff"
		puff.Shape = Enum.PartType.Ball
		puff.Size = Vector3.one * p[4]
		puff.Position = top + Vector3.new(p[1], p[2], p[3])
		puff.Color = Color3.fromRGB(105, 110, 130)
		puff.Material = Enum.Material.SmoothPlastic
		puff.Anchored, puff.CanCollide, puff.CanTouch, puff.CanQuery, puff.CastShadow = true, false, false, false, false
		puff.Parent = cloud
		if i == 1 then
			local drops = Instance.new("ParticleEmitter")
			drops.Color = ColorSequence.new(Color3.fromRGB(120, 190, 255))
			drops.Size = NumberSequence.new(0.14)
			drops.Lifetime = NumberRange.new(0.6, 0.8)
			drops.Rate = if me:GetAttribute("FxQuality") == "Low" then 8 else 22
			drops.Speed = NumberRange.new(5, 7)
			drops.Acceleration = Vector3.new(0, -12, 0)
			drops.EmissionDirection = Enum.NormalId.Bottom
			drops.Parent = puff
		end
	end
	cloud.Parent = Workspace
	Debris:AddItem(cloud, Dramas.CloudSeconds)
	-- the influencer was sold, stolen or moved to another stand
	model.Destroying:Once(function()
		cloud:Destroy()
	end)
end

----------------------------------------------------------------------
-- The card
----------------------------------------------------------------------
local function closeCard()
	if card then
		card:Destroy()
		card = nil
	end
end

local function finish()
	current = nil
	me:SetAttribute("DramaOn", nil)
	closeCard()
end

local function skip()
	if current and current.Over then -- only reading how it ended
		closeCard()
	elseif current and not current.Chosen then
		current.Chosen = true
		closeCard()
		ctx.Fire("DramaAction", "Skip")
	end
end

local function build(d: any)
	closeCard()
	local info, drama = d.Info, d.Drama
	local frame: Frame = Theme.new("Frame", {
		Name = "DramaCard",
		BackgroundColor3 = Theme.Colors.Bg,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, W + 20, 0.42, 0),
		Size = UDim2.fromOffset(W, H),
		ZIndex = 12,
		Parent = ctx.Gui,
	})
	card = frame
	Theme.Corner(frame, 20)
	Theme.Stroke(frame, PINK, 4)
	Theme.HudScale(frame, W, H)
	local title = Theme.Label({
		Name = "Title",
		Text = drama.Title,
		Font = Theme.FontTitle,
		TextSize = 22,
		TextScaled = true,
		TextColor3 = Theme.Lighten(PINK, 0.25),
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(14, 12),
		Size = UDim2.new(1, -84, 0, 28),
		Parent = frame,
	})
	Theme.Button({
		Name = "Skip",
		Text = "✕",
		Color = Theme.Colors.Red,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 8),
		Size = UDim2.fromOffset(52, 44),
		TextSize = 20,
		Parent = frame,
		Callback = skip,
	})
	for i, who in { info.A, info.B } do
		local x = if i == 1 then 0 else 1
		local av = Theme.Avatar(frame, who.Id, UDim2.fromOffset(54, 63), who.Mutation)
		av.AnchorPoint = Vector2.new(x, 0)
		av.Position = UDim2.new(x, if i == 1 then 14 else -14, 0, 56)
		Theme.Label({
			Name = "Name" .. i,
			Text = nameOf(who),
			TextSize = 16,
			Font = Theme.FontBody,
			TextTruncate = Enum.TextTruncate.AtEnd,
			TextWrapped = false,
			TextXAlignment = if i == 1 then Enum.TextXAlignment.Left else Enum.TextXAlignment.Right,
			AnchorPoint = Vector2.new(x, 0),
			Position = UDim2.new(x, if i == 1 then 14 else -14, 0, 121),
			Size = UDim2.new(0.5, -20, 0, 20),
			Parent = frame,
		})
	end
	local text = Theme.Label({
		Name = "Text",
		Text = drama.Ask,
		TextSize = 17,
		Position = UDim2.fromOffset(74, 52),
		Size = UDim2.new(1, -148, 0, 66),
		TextScaled = true,
		Parent = frame,
	})
	Theme.new("UITextSizeConstraint", { MaxTextSize = 17, Parent = text })
	local body = Theme.new("Frame", { Name = "Body", BackgroundTransparency = 1, Position = UDim2.fromOffset(12, 146), Size = UDim2.new(1, -24, 0, 138), Parent = frame })
	for i, choice in drama.Choices do
		Theme.Button({
			Name = "Choice" .. i,
			Text = choice.Text,
			Color = ({ Theme.Colors.Blue, Theme.Colors.Purple, Theme.Colors.Orange })[i],
			Position = UDim2.fromOffset(0, (i - 1) * 46),
			Size = UDim2.new(1, 0, 0, 42),
			TextSize = 18,
			Parent = body,
			Callback = function()
				if not d.Chosen then
					d.Chosen = true
					ctx.Fire("DramaAction", "Pick", i)
				end
			end,
		})
	end
	-- time left
	local bar = Theme.new("Frame", { Name = "Time", BackgroundColor3 = PINK, BorderSizePixel = 0, Position = UDim2.new(0, 16, 1, -14), Size = UDim2.new(1, -32, 0, 5), Parent = frame })
	Theme.Corner(bar, 3)
	d.View = { Title = title, Text = text, Body = body, Bar = bar }
	-- left of the Store / Rebirth buttons, like a sponsor call
	Theme.Tween(frame, 0.35, { Position = UDim2.new(1, -96, 0.42, 0) }, Enum.EasingStyle.Back)
	Theme.PlaySound("Ping", 0.4, 0.8)
end

local function watch(d: any)
	local total = d.Info.Until - Theme.Now()
	while current == d and not d.Over do
		local left = d.Info.Until - Theme.Now()
		if left <= 0 then
			closeCard() -- the server ends it a moment later
			break
		end
		if not card and not d.Chosen and total - left >= Dramas.CardAfter then
			build(d)
		end
		if card then
			local menu = ctx.Gui:FindFirstChild("Menu")
			card.Visible = menu == nil or menu.Visible -- hidden during crate scenes, like the HUD
			d.View.Bar.Size = UDim2.new(math.clamp(left / total, 0, 1), -32, 0, 5)
		end
		if myPosition() and not atHome() then
			skip()
		end
		task.wait(0.25)
	end
end

----------------------------------------------------------------------
-- Server messages
----------------------------------------------------------------------
local function begin(info: any)
	local drama = Dramas.List[info.Drama]
	if not drama then
		return
	end
	finish()
	local d = { Info = info, Drama = drama }
	current = d
	me:SetAttribute("DramaOn", true) -- InfluencerChatter.client keeps the others quiet
	Theme.PlaySound("Swoosh", 0.4)
	speak(info, drama.Fight)
	task.spawn(watch, d)
end

local function result(d: any, r: any)
	d.Over, d.Chosen = true, true
	local choice = d.Drama.Choices[r.Choice]
	local quiet = me:GetAttribute("FxQuality") == "Off"
	if not choice then
		finish()
		return
	end
	if not card then
		build(d)
	end
	local view = d.View
	view.Title.Text = Dramas.Titles[r.Reward]
	view.Title.TextColor3 = if r.Good then Theme.Colors.Green else Theme.Colors.SubText
	view.Bar.Visible = false
	view.Text.Text = if r.Good then "Case closed!" else "Oh no."
	for _, b in view.Body:GetChildren() do
		b:Destroy()
	end
	Theme.Label({ Name = "Ending", Text = if r.Good then choice.Good else choice.Bad, TextSize = 19, Size = UDim2.new(1, 0, 0, 84), Parent = view.Body })
	Theme.Label({
		Name = "Reward",
		Text = if r.Reward == "Buzz"
			then string.format("📈 +%d%% income for %s", math.floor((Dramas.BuzzMult - 1) * 100 + 0.5), Theme.Time(Dramas.BuzzSeconds))
			elseif r.Reward == "Tip" then "💵 +" .. Theme.Money(r.Tip or 0)
			else "🌧 They sulk for a bit. Nothing is lost.",
		TextSize = 19,
		TextScaled = true,
		TextColor3 = if r.Good then Theme.Colors.Cash else Theme.Colors.SubText,
		Position = UDim2.fromOffset(0, 92),
		Size = UDim2.new(1, 0, 0, 30),
		Parent = view.Body,
	})
	if r.Good then
		Theme.PlaySound(if r.Reward == "Tip" then "Cash" else "Coins", 0.5)
		if not quiet then
			ctx.Effects.Confetti(18, { PINK, Theme.Colors.Yellow, Theme.Colors.Cyan })
		end
	else
		Theme.PlaySound("Robbed", 0.35)
		if not quiet then
			rain(modelOf(d.Info.A))
			rain(modelOf(d.Info.B))
		end
	end
	local pool = if r.Good then Dramas.Happy else Dramas.Sulk
	speak(d.Info, pool[math.random(1, #pool)])
	task.delay(RESULT_TIME, function()
		if current == d then
			finish()
		end
	end)
end

local function onState(state: any)
	if type(state) ~= "table" then
		return
	end
	local d = current
	if state.Phase == "Start" then
		begin(state)
	elseif d and state.Phase == "Result" then
		result(d, state)
	elseif d and state.Phase == "Over" and not d.Over then
		d.Over = true
		closeCard()
		speak(d.Info, Dramas.Forgot[math.random(1, #Dramas.Forgot)], function()
			if current == d then
				finish()
			end
		end)
	end
end

function Drama.Init(c: any)
	ctx = c
	local holder = Instance.new("Folder")
	holder.Name = "DramaFX"
	holder.Parent = Workspace
	for i = 1, 2 do
		bubbles[i] = SpeechBubble.new(holder)
	end
	Remotes.Event("DramaState").OnClientEvent:Connect(onState)
	local troubleAt = -math.huge
	for _, name in { "StealAlert", "Knocked" } do
		Remotes.Event(name).OnClientEvent:Connect(function()
			troubleAt = os.clock()
		end)
	end
	task.spawn(function()
		while true do
			task.wait(3)
			local at = me:GetAttribute("DramaNextAt")
			if type(at) ~= "number" or Theme.Now() < at or current or PromoCard.IsOpen() or os.clock() - troubleAt < PEACE then
				continue
			end
			if atHome() and ctx.IsCalm and ctx.IsCalm() and not ctx.IsNewcomer() then
				ctx.Fire("DramaAction", "Ready")
			end
		end
	end)
end

return Drama
