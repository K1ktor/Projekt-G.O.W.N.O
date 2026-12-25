-- BlackMarket: client UI for the "Mysterious Dealer" event (server: BlackMarketService).
-- * status chip in the HUD StatusRow with the REAL time left (server time), tap = toggle the beam
-- * purple waypoint beam to the dealer while he is on the map
-- * shop panel (opened by the dealer's ProximityPrompt): offers with status-based prices,
--   server stock and per-player limit. All buying is validated by the server.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Theme = require(script.Parent.Theme)
local Waypoint = require(script.Parent.Waypoint)

local BlackMarket = {}

local PURPLE = Color3.fromRGB(150, 60, 230)
local GLASS_BG = Color3.fromRGB(11, 14, 24)

local ctx: any
local panel: any
local state: any = nil
local timerLabel: TextLabel
local moodLabel: TextLabel
local row: Frame
local emptyLabel: TextLabel
local chip: TextButton? = nil
local chipLabel: TextLabel? = nil
local waypoint: any = nil
local beamOn = true
local wasActive = false
local cards: { any } = {}

local function cash(): number
	local s = ctx.Snapshot
	return if s and type(s.Cash) == "number" then s.Cash else 0
end

local function timeLeft(): number
	if not state or not state.Active then
		return 0
	end
	return math.max(0, (tonumber(state.EndsAt) or 0) - Theme.Now())
end

----------------------------------------------------------------------
-- Waypoint + HUD chip
----------------------------------------------------------------------
local function updateBeam()
	if not waypoint then
		waypoint = Waypoint.new(PURPLE)
	end
	if state and state.Active and beamOn and typeof(state.Position) == "Vector3" then
		waypoint:SetTarget(state.Position + Vector3.new(0, 4, 0), "🕶️ DEALER")
	else
		waypoint:SetTarget(nil)
	end
end

local function buildChip()
	local top = ctx.HudTop
	local statusRow = top and top:FindFirstChild("StatusRow")
	if not statusRow then
		return
	end
	local b: TextButton = Theme.new("TextButton", {
		Name = "BlackMarketChip",
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = GLASS_BG,
		BackgroundTransparency = 0.22,
		Size = UDim2.fromOffset(0, 22),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 6,
		Visible = false,
		Parent = statusRow,
	})
	Theme.new("UIPadding", { PaddingLeft = UDim.new(0, 9), PaddingRight = UDim.new(0, 9), Parent = b })
	Theme.Corner(b, 11)
	Theme.Stroke(b, PURPLE, 1, 0.2)
	chipLabel = Theme.Label({
		Text = "",
		Font = Theme.FontBody,
		TextSize = 11,
		TextStrokeTransparency = 0.85,
		TextWrapped = false,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 22),
		Parent = b,
	})
	b.Activated:Connect(function()
		beamOn = not beamOn
		Theme.PlaySound("Click", 0.4)
		updateBeam()
	end)
	chip = b
end

----------------------------------------------------------------------
-- Shop panel
----------------------------------------------------------------------
local function makeCard(): any
	local card: Frame = Theme.new("Frame", {
		BackgroundColor3 = Theme.Colors.Card,
		Size = UDim2.fromOffset(186, 330),
		Parent = row,
	})
	Theme.Corner(card, 16)
	local stroke = Theme.Stroke(card, PURPLE, 3)
	local avHolder = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 120), Parent = card })
	local name = Theme.Label({
		Text = "",
		TextSize = 18,
		TextWrapped = true,
		TextStrokeTransparency = 0,
		Position = UDim2.fromOffset(6, 120),
		Size = UDim2.new(1, -12, 0, 44),
		Parent = card,
	})
	local rarity = Theme.Label({
		Text = "",
		TextSize = 13,
		Font = Theme.FontBold,
		TextStrokeTransparency = 0.3,
		Position = UDim2.fromOffset(0, 164),
		Size = UDim2.new(1, 0, 0, 16),
		Parent = card,
	})
	local income = Theme.Label({
		Text = "",
		TextSize = 20,
		TextColor3 = Theme.Colors.Cash,
		TextStrokeTransparency = 0,
		Position = UDim2.fromOffset(0, 184),
		Size = UDim2.new(1, 0, 0, 24),
		Parent = card,
	})
	local stock = Theme.Label({
		Text = "",
		TextSize = 14,
		Font = Theme.FontBody,
		TextColor3 = Theme.Colors.SubText,
		TextStrokeTransparency = 0.6,
		Position = UDim2.fromOffset(0, 212),
		Size = UDim2.new(1, 0, 0, 18),
		Parent = card,
	})
	local entry: any = { card = card, stroke = stroke, avHolder = avHolder, name = name, rarity = rarity, income = income, stock = stock }
	entry.button = Theme.Button({
		Text = "",
		Color = Theme.Colors.Green,
		Size = UDim2.new(1, -20, 0, 54),
		Position = UDim2.new(0, 10, 1, -66),
		TextSize = 20,
		Parent = card,
		Callback = function()
			local o = entry.offer
			if not o then
				return
			end
			local inf = ctx.Config.Influencers[o.Id]
			ctx.Confirm(
				"🕶️ Black Market",
				string.format("Buy %s for %s?", if inf then inf.Name else o.Id, Theme.Money(o.Price)),
				"BUY",
				Theme.Colors.Green,
				function()
					ctx.Fire("BlackMarketBuy", o.Slot)
				end
			)
		end,
	})
	return entry
end

local function refreshPanel()
	if not panel then
		return
	end
	local offers = if state and state.Active and type(state.Offers) == "table" then state.Offers else {}
	emptyLabel.Visible = #offers == 0
	local mood = tonumber(state and state.Mood) or 1
	moodLabel.Text = string.format("Prices = 1 hour of the influencer's income  •  dealer's mood today: x%.2f", mood)
	moodLabel.Visible = #offers > 0
	local limit = tonumber(state and state.PerPlayerLimit) or 1
	local money = cash()
	for i, o in offers do
		local c = cards[i]
		if not c then
			c = makeCard()
			cards[i] = c
		end
		c.card.Visible = true
		c.card.LayoutOrder = i
		local inf = ctx.Config.Influencers[o.Id]
		if c.offerId ~= o.Id then
			c.offerId = o.Id
			for _, ch in c.avHolder:GetChildren() do
				ch:Destroy()
			end
			local av = Theme.Avatar(c.avHolder, o.Id, UDim2.fromOffset(84, 100))
			av.AnchorPoint = Vector2.new(0.5, 0)
			av.Position = UDim2.new(0.5, 0, 0, 12)
		end
		c.offer = o
		c.name.Text = if inf then inf.Name else tostring(o.Id)
		c.rarity.Text = if inf then string.upper(inf.Rarity) else ""
		c.rarity.TextColor3 = Theme.RarityColor(inf and inf.Rarity)
		c.stroke.Color = Theme.RarityBg(inf and inf.Rarity)
		c.income.Text = if inf then Theme.Money(inf.Income) .. "/s" else ""
		c.stock.Text = string.format("Stock %d/%d", tonumber(o.Stock) or 0, tonumber(o.MaxStock) or 0)
		local soldOut = (tonumber(o.Stock) or 0) <= 0
		local mine = (tonumber(o.Bought) or 0) >= limit
		local afford = money >= (tonumber(o.Price) or 0)
		if mine then
			c.button.Text = "✅ BOUGHT"
			Theme.SetButtonColor(c.button, Theme.Colors.Grey)
		elseif soldOut then
			c.button.Text = "SOLD OUT"
			Theme.SetButtonColor(c.button, Theme.Colors.Red)
		else
			c.button.Text = "BUY " .. Theme.Money(o.Price)
			Theme.SetButtonColor(c.button, if afford then Theme.Colors.Green else Theme.Colors.Grey)
		end
		Theme.SetButtonEnabled(c.button, not mine and not soldOut and afford)
	end
	for i = #offers + 1, #cards do
		cards[i].card.Visible = false
		cards[i].offer = nil
	end
end

local function buildPanel()
	panel = Theme.Panel(ctx.Gui, { Title = "🕶️ BLACK MARKET", Color = PURPLE, Width = 860, Height = 540, ShowCash = true })
	ctx.RegisterPanel("BlackMarket", panel)
	local content = panel.Content
	timerLabel = Theme.Label({
		Text = "",
		TextSize = 24,
		TextColor3 = Theme.Colors.Yellow,
		TextStrokeTransparency = 0,
		Size = UDim2.new(1, 0, 0, 30),
		Parent = content,
	})
	moodLabel = Theme.Label({
		Text = "",
		TextSize = 15,
		Font = Theme.FontBody,
		TextColor3 = Theme.Colors.SubText,
		TextStrokeTransparency = 0.6,
		Position = UDim2.fromOffset(0, 32),
		Size = UDim2.new(1, 0, 0, 20),
		Parent = content,
	})
	row = Theme.new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 64),
		Size = UDim2.new(1, 0, 1, -64),
		Parent = content,
	})
	local list = Theme.List(row, 14, true, Enum.HorizontalAlignment.Center)
	list.VerticalAlignment = Enum.VerticalAlignment.Center
	emptyLabel = Theme.Label({
		Text = "💨 The dealer is gone. He'll be back...",
		TextSize = 26,
		TextStrokeTransparency = 0,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		Parent = content,
	})
	table.insert(panel.OnOpen, refreshPanel)
end

----------------------------------------------------------------------
-- State
----------------------------------------------------------------------
local function onState(s: any, openShop: boolean?)
	if type(s) ~= "table" then
		return
	end
	state = s
	if s.Active and not wasActive then
		beamOn = not ctx.IsNewcomer() -- one beam at a time in the tutorial; the big announcement banner comes from the server (Announce)
	end
	wasActive = s.Active == true
	updateBeam()
	refreshPanel()
	if openShop and s.Active then
		ctx.OpenPanel("BlackMarket")
	end
	if not s.Active and panel and panel.IsOpen then
		task.delay(2, function()
			if panel.IsOpen and not (state and state.Active) then
				panel:Close()
			end
		end)
	end
end

function BlackMarket.Init(c: any)
	ctx = c
	buildPanel()
	buildChip()

	ctx.SnapshotChanged:Connect(function()
		if panel.IsOpen then
			refreshPanel()
		end
	end)

	task.spawn(function()
		local Remotes = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Remotes"))
		Remotes.Event("BlackMarketState").OnClientEvent:Connect(function(s, openShop)
			local ok, err = pcall(onState, s, openShop)
			if not ok then
				warn("[BlackMarket] state error", err)
			end
		end)
	end)

	-- real countdown (server time), once per frame is cheap enough; text only changes per second
	local lastSec = -1
	RunService.Heartbeat:Connect(function()
		local active = state and state.Active
		local left = timeLeft()
		local sec = math.ceil(left)
		if chip then
			chip.Visible = active == true and left > 0
		end
		if sec == lastSec then
			return
		end
		lastSec = sec
		local t = Theme.Time(sec)
		if chipLabel then
			chipLabel.Text = "🕶️ Dealer " .. t .. (if beamOn then "" else "  (tap: beam)")
		end
		if timerLabel then
			timerLabel.Text = if active and left > 0 then "⏳ Dealer leaves in " .. t else ""
		end
	end)

	Players.LocalPlayer.CharacterAdded:Connect(function()
		task.defer(updateBeam)
	end)
end

return BlackMarket
