-- Trade panel (TradeService): influencer trading between players.
--  * No active trade: list of players on the server with a REQUEST button.
--  * Incoming request: popup at the bottom ("X wants to trade!" Accept / Decline).
--  * Active trade (TradeState): "YOU GIVE" / "YOU GET" rows, your influencers below (click to add / remove),
--    ACCEPT toggle + CANCEL. Any offer change clears both accepts on the server; when both accept,
--    the server counts down Config.Trade.ConfirmSeconds and swaps. Closing the panel cancels the trade.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local Vacations = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Vacations"))
local Theme = require(script.Parent.Theme)

local Trade = {}

local ACCENT = Color3.fromRGB(80, 200, 255)

local player = Players.LocalPlayer
local ctx: any
local panel: any
local listView: Frame
local tradeView: Frame
local playerList: ScrollingFrame
local titleLabel: TextLabel
local giveRow: Frame
local getRow: Frame
local giveStatus: TextLabel
local getStatus: TextLabel
local invGrid: ScrollingFrame
local acceptBtn: TextButton
local statusLabel: TextLabel
local popup: Frame
local popupLabel: TextLabel

local state: any = nil -- last TradeState (nil = no trade)
local popupFrom: number? = nil
local popupToken = 0
local countdownToken = 0

local function fire(action: string, a: any?, b: any?)
	ctx.Fire("TradeAction", action, a, b)
end

local function clear(container: Instance)
	for _, ch in container:GetChildren() do
		if ch:IsA("GuiObject") then
			ch:Destroy()
		end
	end
end

----------------------------------------------------------------------
-- Cards
----------------------------------------------------------------------
local function card(parent: Instance, rec: any, order: number, onClick: (() -> ())?): Frame
	local inf = Config.Influencers[rec.Id]
	local rarity = inf and inf.Rarity or "Common"
	local f = Theme.new(if onClick then "TextButton" else "Frame", {
		Name = "Card",
		BackgroundColor3 = Theme.RarityBg(rarity),
		Size = UDim2.fromOffset(104, 128),
		LayoutOrder = order,
		Parent = parent,
	})
	if onClick then
		(f :: any).Text = ""
		;(f :: any).AutoButtonColor = true
		;(f :: any).MouseButton1Click:Connect(function()
			Theme.PlaySound("Click")
			onClick()
		end)
	end
	Theme.Corner(f, 12)
	Theme.Stroke(f, Theme.RarityColor(rarity), 3)
	local av = Theme.Avatar(f, rec.Id, UDim2.fromOffset(54, 63), rec.Mutation)
	av.AnchorPoint = Vector2.new(0.5, 0)
	av.Position = UDim2.new(0.5, 0, 0, 6)
	Theme.Label({
		Text = inf and inf.Name or rec.Id,
		TextSize = 14,
		TextWrapped = true,
		TextStrokeTransparency = 0,
		Position = UDim2.fromOffset(4, 72),
		Size = UDim2.new(1, -8, 0, 32),
		Parent = f,
	})
	local mut = if rec.Mutation and rec.Mutation ~= "Normal" then rec.Mutation .. " • " else ""
	local stars = Config.StarsFromCopies(rec.Copies)
	Theme.Label({
		Text = mut .. rarity .. (if stars > 1 then " • " .. stars .. "★" else ""),
		TextSize = 12,
		Font = Theme.FontBody,
		TextColor3 = Theme.RarityColor(rarity),
		Position = UDim2.fromOffset(4, 104),
		Size = UDim2.new(1, -8, 0, 18),
		Parent = f,
	})
	return f
end

----------------------------------------------------------------------
-- Player list view
----------------------------------------------------------------------
local function refreshPlayers()
	if not playerList then
		return
	end
	clear(playerList)
	local n = 0
	for _, p in Players:GetPlayers() do
		if p ~= player then
			n += 1
			local row = Theme.new("Frame", {
				BackgroundColor3 = Theme.Colors.Card,
				Size = UDim2.new(1, 0, 0, 64),
				LayoutOrder = n,
				Parent = playerList,
			})
			Theme.Corner(row, 14)
			Theme.Stroke(row, Theme.Colors.Dark, 3)
			Theme.Label({
				Text = p.DisplayName .. "  (@" .. p.Name .. ")",
				TextSize = 22,
				TextStrokeTransparency = 0,
				TextXAlignment = Enum.TextXAlignment.Left,
				Position = UDim2.fromOffset(16, 0),
				Size = UDim2.new(1, -200, 1, 0),
				Parent = row,
			})
			local uid = p.UserId
			Theme.Button({
				Text = "REQUEST",
				Color = ACCENT,
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -10, 0.5, 0),
				Size = UDim2.fromOffset(160, 46),
				TextSize = 20,
				Parent = row,
				Callback = function()
					fire("Request", uid)
				end,
			})
		end
	end
	if n == 0 then
		Theme.Label({
			Text = "Nobody else is here yet. Bring a friend and trade!",
			TextSize = 26,
			Font = Theme.FontBody,
			TextColor3 = Theme.Colors.SubText,
			Size = UDim2.new(1, 0, 0, 60),
			LayoutOrder = 1,
			Parent = playerList,
		})
		local slot = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 90), LayoutOrder = 2, Parent = playerList })
		Theme.Button({
			Text = "👥 INVITE FRIENDS",
			Color = Theme.Colors.Green,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(320, 68),
			TextSize = 26,
			Parent = slot,
			Callback = function()
				ctx.OpenPanel("Invite")
			end,
		})
	end
end

----------------------------------------------------------------------
-- Trade view
----------------------------------------------------------------------
local function myOfferUids(): { string }
	local out = {}
	if state then
		for _, r in state.Mine do
			table.insert(out, r.Uid)
		end
	end
	return out
end

local function setOffer(uids: { string })
	fire("SetOffer", uids)
end

local function runCountdown(seconds: number)
	countdownToken += 1
	local token = countdownToken
	task.spawn(function()
		local endAt = os.clock() + seconds
		while token == countdownToken and state do
			local left = math.ceil(endAt - os.clock())
			if left <= 0 then
				statusLabel.Text = "Trading..."
				break
			end
			statusLabel.Text = string.format("Both accepted! Trading in %d...", left)
			task.wait(0.1)
		end
	end)
end

local function renderTrade()
	if not state then
		return
	end
	titleLabel.Text = "🤝 Trading with " .. tostring(state.Partner and state.Partner.Name or "?")
	clear(giveRow)
	clear(getRow)
	local offered = {}
	for i, rec in state.Mine do
		offered[rec.Uid] = true
		card(giveRow, rec, i, function()
			local uids = {}
			for _, u in myOfferUids() do
				if u ~= rec.Uid then
					table.insert(uids, u)
				end
			end
			setOffer(uids)
		end)
	end
	for i, rec in state.Theirs do
		card(getRow, rec, i)
	end
	giveStatus.Text = if state.MyAccept then "✅ ACCEPTED" else string.format("%d / %d", #state.Mine, state.MaxItems or 6)
	giveStatus.TextColor3 = if state.MyAccept then Theme.Colors.Green else Theme.Colors.SubText
	getStatus.Text = if state.TheirAccept then "✅ ACCEPTED" else "waiting..."
	getStatus.TextColor3 = if state.TheirAccept then Theme.Colors.Green else Theme.Colors.SubText

	-- inventory (not yet offered)
	clear(invGrid)
	local snap = ctx.Snapshot
	local list = {}
	if snap and type(snap.Influencers) == "table" then
		for uid, rec in Vacations.Home(snap, Theme.Now()) do
			if type(rec) == "table" and not offered[uid] and Config.Influencers[rec.Id] then
				table.insert(list, { Uid = uid, Id = rec.Id, Mutation = rec.Mutation or "Normal", Copies = rec.Copies })
			end
		end
	end
	table.sort(list, function(a, b)
		local ra = Theme.RarityOrder(Config.Influencers[a.Id].Rarity)
		local rb = Theme.RarityOrder(Config.Influencers[b.Id].Rarity)
		if ra ~= rb then
			return ra > rb
		end
		return a.Uid < b.Uid
	end)
	for i, rec in list do
		card(invGrid, rec, i, function()
			local uids = myOfferUids()
			if #uids >= (state.MaxItems or 6) then
				ctx.Toast("Max " .. tostring(state.MaxItems or 6) .. " influencers per trade!")
				return
			end
			table.insert(uids, rec.Uid)
			setOffer(uids)
		end)
	end

	acceptBtn.Text = if state.MyAccept then "UNACCEPT" else "ACCEPT"
	Theme.SetButtonColor(acceptBtn, if state.MyAccept then Theme.Colors.Orange else Theme.Colors.Green)
	if state.Countdown then
		runCountdown(state.Countdown)
	else
		countdownToken += 1
		statusLabel.Text = if #state.Mine == 0 and #state.Theirs == 0
			then "Click your influencers below to offer them."
			else "Changing an offer resets both accepts."
	end
end

local function showView()
	listView.Visible = state == nil
	tradeView.Visible = state ~= nil
	panel.Title.Text = if state then "🤝 TRADE" else "🤝 TRADE • PLAYERS"
	if state then
		renderTrade()
	else
		refreshPlayers()
	end
end

----------------------------------------------------------------------
-- Request popup
----------------------------------------------------------------------
local function hidePopup()
	popupToken += 1
	popupFrom = nil
	popup.Visible = false
end

local function showPopup(fromUserId: number, fromName: string, expiresIn: number)
	popupToken += 1
	local token = popupToken
	popupFrom = fromUserId
	popupLabel.Text = "🤝 " .. fromName .. " wants to trade!"
	popup.Visible = true
	Theme.PlaySound("Notify")
	task.delay(math.max(1, expiresIn), function()
		if popupToken == token then
			hidePopup()
		end
	end)
end

local function buildPopup()
	popup = Theme.new("Frame", {
		Name = "TradeRequest",
		BackgroundColor3 = Theme.Colors.Bg,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -130),
		Size = UDim2.fromOffset(420, 120),
		Visible = false,
		ZIndex = 20,
		Parent = ctx.Gui,
	})
	Theme.Corner(popup, 16)
	Theme.Stroke(popup, ACCENT, 3)
	Theme.HudScale(popup, nil, 140)
	popupLabel = Theme.Label({
		Text = "",
		TextSize = 22,
		TextStrokeTransparency = 0,
		Position = UDim2.fromOffset(12, 8),
		Size = UDim2.new(1, -24, 0, 40),
		ZIndex = 21,
		Parent = popup,
	})
	local accept = Theme.Button({
		Text = "ACCEPT",
		Color = Theme.Colors.Green,
		Position = UDim2.fromOffset(20, 60),
		Size = UDim2.fromOffset(180, 46),
		TextSize = 20,
		ZIndex = 21,
		Parent = popup,
		Callback = function()
			if popupFrom then
				fire("Respond", popupFrom, true)
			end
			hidePopup()
		end,
	})
	local decline = Theme.Button({
		Text = "DECLINE",
		Color = Theme.Colors.Red,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -20, 0, 60),
		Size = UDim2.fromOffset(180, 46),
		TextSize = 20,
		ZIndex = 21,
		Parent = popup,
		Callback = function()
			if popupFrom then
				fire("Respond", popupFrom, false)
			end
			hidePopup()
		end,
	})
	local _ = accept
	local _2 = decline
end

----------------------------------------------------------------------
-- Init
----------------------------------------------------------------------
local function section(parent: Instance, text: string, y: number): (Frame, TextLabel)
	Theme.Label({
		Text = text,
		TextSize = 20,
		TextStrokeTransparency = 0,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(0, y),
		Size = UDim2.new(0.5, 0, 0, 26),
		Parent = parent,
	})
	local status = Theme.Label({
		Text = "",
		TextSize = 18,
		Font = Theme.FontBody,
		TextXAlignment = Enum.TextXAlignment.Right,
		Position = UDim2.new(0.5, 0, 0, y),
		Size = UDim2.new(0.5, 0, 0, 26),
		Parent = parent,
	})
	local row = Theme.new("ScrollingFrame", {
		BackgroundColor3 = Theme.Colors.BgLight,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(0, y + 30),
		Size = UDim2.new(1, 0, 0, 142),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.X,
		ScrollingDirection = Enum.ScrollingDirection.X,
		ScrollBarThickness = 6,
		Parent = parent,
	})
	Theme.Corner(row, 12)
	Theme.Padding(row, 7)
	Theme.List(row, 8, true)
	return row, status
end

function Trade.Init(c: any)
	ctx = c
	if not Config.Trade or not Config.Trade.Enabled then
		return
	end
	panel = Theme.Panel(ctx.Gui, { Title = "🤝 TRADE", Color = ACCENT, Width = 900, Height = 680 })
	ctx.RegisterPanel("Trade", panel)

	-- closing the window during a trade cancels it
	local baseClose = panel.Close
	panel.Close = function(self: any)
		if state then
			fire("Cancel")
		end
		baseClose(self)
	end

	listView = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = panel.Content })
	Theme.Label({
		Text = "Pick a player to trade influencers with. Both sides must accept!",
		TextSize = 18,
		Font = Theme.FontBody,
		TextColor3 = Theme.Colors.SubText,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.new(1, 0, 0, 28),
		Parent = listView,
	})
	playerList = Theme.Scroller(listView, { Position = UDim2.fromOffset(0, 34), Size = UDim2.new(1, 0, 1, -34) })
	Theme.List(playerList, 8)

	tradeView = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false, Parent = panel.Content })
	titleLabel = Theme.Label({
		Text = "",
		TextSize = 24,
		TextStrokeTransparency = 0,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.new(1, 0, 0, 30),
		Parent = tradeView,
	})
	giveRow, giveStatus = section(tradeView, "YOU GIVE (click to remove)", 34)
	getRow, getStatus = section(tradeView, "YOU GET", 210)

	Theme.Label({
		Text = "YOUR INFLUENCERS (click to offer)",
		TextSize = 18,
		TextStrokeTransparency = 0,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(0, 386),
		Size = UDim2.new(1, 0, 0, 24),
		Parent = tradeView,
	})
	invGrid = Theme.Scroller(tradeView, {
		BackgroundColor3 = Theme.Colors.BgLight,
		BackgroundTransparency = 0,
		Position = UDim2.fromOffset(0, 412),
		Size = UDim2.new(1, -200, 1, -412),
	})
	Theme.Corner(invGrid, 12)
	Theme.new("UIGridLayout", {
		CellSize = UDim2.fromOffset(104, 128),
		CellPadding = UDim2.fromOffset(8, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = invGrid,
	})

	acceptBtn = Theme.Button({
		Text = "ACCEPT",
		Color = Theme.Colors.Green,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 412),
		Size = UDim2.fromOffset(186, 56),
		TextSize = 24,
		Parent = tradeView,
		Callback = function()
			if state then
				fire("Accept", not state.MyAccept)
			end
		end,
	})
	Theme.Button({
		Text = "CANCEL",
		Color = Theme.Colors.Red,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 476),
		Size = UDim2.fromOffset(186, 46),
		TextSize = 20,
		Parent = tradeView,
		Callback = function()
			fire("Cancel")
		end,
	})
	statusLabel = Theme.Label({
		Text = "",
		TextSize = 16,
		Font = Theme.FontBody,
		TextWrapped = true,
		TextColor3 = Theme.Colors.Yellow,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 528),
		Size = UDim2.fromOffset(186, 60),
		Parent = tradeView,
	})

	buildPopup()

	table.insert(panel.OnOpen, showView)
	Players.PlayerAdded:Connect(function()
		if panel.IsOpen and not state then
			refreshPlayers()
		end
	end)
	Players.PlayerRemoving:Connect(function()
		task.defer(function()
			if panel.IsOpen and not state then
				refreshPlayers()
			end
		end)
	end)
	ctx.SnapshotChanged:Connect(function()
		if state and panel.IsOpen then
			renderTrade()
		end
	end)

	task.spawn(function()
		Remotes.Event("TradeRequest").OnClientEvent:Connect(function(fromUserId: any, fromName: any, expiresIn: any)
			if type(fromUserId) == "number" then
				showPopup(fromUserId, tostring(fromName), tonumber(expiresIn) or 20)
			end
		end)
	end)
	task.spawn(function()
		Remotes.Event("TradeState").OnClientEvent:Connect(function(s: any)
			local was = state
			state = if type(s) == "table" then s else nil
			if state then
				hidePopup()
				if not panel.IsOpen then
					ctx.CloseAll("Trade")
					panel:Open()
				else
					showView()
				end
			elseif was then
				countdownToken += 1
				if panel.IsOpen then
					panel:Close()
				end
			end
		end)
	end)
end

return Trade
