-- Rewards panel: daily reward calendar (7 days, gentle streak) + playtime gifts.
-- Server: RewardService (snapshot.Daily, snapshot.Playtime; remotes ClaimDaily, ClaimPlaytime,
-- RewardsUIReady). The menu button shows a badge when something can be claimed and a countdown
-- to the next playtime gift otherwise. Everything stays hidden until the server sends the data.
local Theme = require(script.Parent.Theme)

local Rewards = {}

local ctx: any
local panel: any
local dailyGrid: Frame
local dailyInfo: TextLabel
local playGrid: Frame
local playSection: Frame
local dailySection: Frame
local dailyCards: { [number]: any } = {}
local playCards: { [number]: any } = {}

local function now(): number
	return Theme.Now()
end

local function rewardEmoji(r: any): string
	if type(r) ~= "table" then
		return "🎁"
	end
	if r.Kind == "Crate" then
		return "📦"
	elseif r.Kind == "Cash" then
		return "💵"
	end
	return "🎁"
end

local function sectionHeader(parent: Instance, text: string, order: number): (Frame, TextLabel)
	local f = Theme.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order,
		Parent = parent,
	})
	Theme.List(f, 8)
	Theme.Label({
		Text = text,
		TextSize = 26,
		TextStrokeTransparency = 0,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.new(1, 0, 0, 32),
		LayoutOrder = 1,
		Parent = f,
	})
	local info = Theme.Label({
		Text = "",
		TextSize = 17,
		Font = Theme.FontBody,
		TextColor3 = Theme.Colors.SubText,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
		Size = UDim2.new(1, 0, 0, 22),
		LayoutOrder = 2,
		Parent = f,
	})
	return f, info
end

local function grid(parent: Instance, cell: Vector2, order: number): Frame
	local g = Theme.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order,
		Parent = parent,
	})
	Theme.new("UIGridLayout", {
		CellSize = UDim2.fromOffset(cell.X, cell.Y),
		CellPadding = UDim2.fromOffset(10, 10),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Parent = g,
	})
	return g
end

-- one reward card: title on top, emoji, reward text, and a status/claim button at the bottom
local function makeCard(parent: Instance, order: number, title: string, onClaim: () -> ()): any
	local card = Theme.new("Frame", {
		BackgroundColor3 = Theme.Colors.Card,
		LayoutOrder = order,
		Parent = parent,
	})
	Theme.Corner(card, 16)
	local stroke = Theme.Stroke(card, Theme.Colors.Dark, 3)
	Theme.Gradient(card, Theme.Colors.CardLight, Theme.Colors.Bg, 90)
	local titleLbl = Theme.Label({ Text = title, TextSize = 18, TextStrokeTransparency = 0, Position = UDim2.fromOffset(0, 6), Size = UDim2.new(1, 0, 0, 22), Parent = card })
	local emoji = Theme.Label({ Text = "🎁", TextSize = 40, TextStrokeTransparency = 1, Position = UDim2.fromOffset(0, 30), Size = UDim2.new(1, 0, 0, 46), Parent = card })
	local reward = Theme.Label({
		Text = "",
		TextSize = 16,
		Font = Theme.FontBody,
		TextWrapped = true,
		TextStrokeTransparency = 0.3,
		Position = UDim2.fromOffset(4, 78),
		Size = UDim2.new(1, -8, 0, 36),
		Parent = card,
	})
	local status = Theme.Label({
		Text = "",
		TextSize = 16,
		TextStrokeTransparency = 0,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -8),
		Size = UDim2.new(1, -12, 0, 34),
		Parent = card,
	})
	local btn = Theme.Button({
		Text = "CLAIM!",
		Color = Theme.Colors.Green,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -8),
		Size = UDim2.new(1, -14, 0, 36),
		TextSize = 18,
		Radius = 10,
		Parent = card,
		Callback = onClaim,
	})
	btn.Visible = false
	local check = Theme.Label({ Text = "✅", TextSize = 28, TextStrokeTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 4, 0, -8), Size = UDim2.fromOffset(34, 34), Visible = false, ZIndex = 3, Parent = card })
	return { card = card, stroke = stroke, title = titleLbl, emoji = emoji, reward = reward, status = status, btn = btn, check = check }
end

local function setCardState(c: any, state: string, statusText: string?)
	-- state: "claimed" | "ready" | "locked"
	c.btn.Visible = state == "ready"
	c.status.Visible = state ~= "ready"
	c.status.Text = statusText or ""
	c.check.Visible = state == "claimed"
	c.card.BackgroundTransparency = if state == "claimed" then 0.45 else 0
	c.emoji.TextTransparency = if state == "claimed" then 0.5 else 0
	c.stroke.Color = if state == "ready" then Theme.Colors.Yellow elseif state == "claimed" then Theme.Colors.Green else Theme.Colors.Dark
	c.stroke.Thickness = if state == "ready" then 4 else 3
end

----------------------------------------------------------------------
-- State helpers (also used for the badge)
----------------------------------------------------------------------
local function playElapsed(p: any): number
	if type(p.JoinedAt) == "number" then
		return now() - p.JoinedAt
	end
	return tonumber(p.Seconds) or 0
end

local function isPlayClaimed(p: any, i: number): boolean
	local c = p.Claimed
	return type(c) == "table" and (c[i] == true or c[tostring(i)] == true)
end

-- (claimable count, seconds until next playtime gift or nil)
function Rewards.Status(s: any): (number, number?)
	local count = 0
	local nextIn: number? = nil
	if type(s.Daily) == "table" and s.Daily.CanClaim then
		count += 1
	end
	local p = s.Playtime
	if type(p) == "table" and type(p.Rewards) == "table" then
		local elapsed = playElapsed(p)
		for i, r in p.Rewards do
			if not isPlayClaimed(p, i) then
				local left = (tonumber(r.Minutes) or 0) * 60 - elapsed
				if left <= 0 then
					count += 1
				elseif not nextIn or left < nextIn then
					nextIn = left
				end
			end
		end
	end
	return count, nextIn
end

----------------------------------------------------------------------
-- Refresh
----------------------------------------------------------------------
local function refreshDaily(s: any)
	local d = s.Daily
	if type(d) ~= "table" or type(d.Rewards) ~= "table" then
		dailySection.Visible = false
		dailyGrid.Visible = false
		return
	end
	dailySection.Visible = true
	dailyGrid.Visible = true
	local day = tonumber(d.Day) or 1
	for i = 1, 7 do
		local r = d.Rewards[i]
		local c = dailyCards[i]
		if c then
			c.card.Visible = r ~= nil
			if r then
				c.emoji.Text = rewardEmoji(r)
				c.reward.Text = tostring(r.Text or "")
				if i < day or (i == day and not d.CanClaim) then
					setCardState(c, "claimed", "CLAIMED")
				elseif i == day and d.CanClaim then
					setCardState(c, "ready")
				else
					setCardState(c, "locked", "🔒 DAY " .. i)
				end
			end
		end
	end
	local streak = tonumber(d.Streak) or 0
	if d.CanClaim then
		dailyInfo.Text = string.format("🔥 Streak: %d day%s. Today's reward is ready!", streak, if streak == 1 then "" else "s")
	else
		local left = (tonumber(d.NextClaimAt) or 0) - now()
		dailyInfo.Text = string.format("🔥 Streak: %d day%s. Next reward in %s. Missed a day? You only lose 1 streak day.", streak, if streak == 1 then "" else "s", Theme.Time(left))
	end
end

local function refreshPlaytime(s: any)
	local p = s.Playtime
	if type(p) ~= "table" or type(p.Rewards) ~= "table" then
		playSection.Visible = false
		playGrid.Visible = false
		return
	end
	playSection.Visible = true
	playGrid.Visible = true
	local elapsed = playElapsed(p)
	for i, r in p.Rewards do
		local c = playCards[i]
		if not c then
			local index = i
			c = makeCard(playGrid, i, string.format("%d MIN", tonumber(r.Minutes) or 0), function()
				ctx.Fire("ClaimPlaytime", index)
			end)
			playCards[i] = c
		end
		c.title.Text = string.format("%d MIN", tonumber(r.Minutes) or 0)
		c.emoji.Text = rewardEmoji(r)
		c.reward.Text = tostring(r.Text or "")
		local left = (tonumber(r.Minutes) or 0) * 60 - elapsed
		if isPlayClaimed(p, i) then
			setCardState(c, "claimed", "CLAIMED")
		elseif left <= 0 then
			setCardState(c, "ready")
		else
			setCardState(c, "locked", "⏳ " .. Theme.Time(left))
		end
	end
end

local function refreshBadge(s: any)
	local btn = ctx.MenuButtons and ctx.MenuButtons.Rewards
	if not btn then
		return
	end
	local hasData = type(s.Daily) == "table" or type(s.Playtime) == "table"
	btn.Visible = hasData
	local count, nextIn = Rewards.Status(s)
	local badge = btn:FindFirstChild("Badge") :: Frame?
	if badge then
		badge.Visible = count > 0
		local t = badge:FindFirstChild("Text") :: TextLabel?
		if t then
			t.Text = tostring(count)
		end
	end
	local cap = btn:FindFirstChild("Caption") :: TextLabel?
	if cap then
		if count > 0 then
			cap.Text = "CLAIM!"
			cap.TextColor3 = Theme.Colors.Yellow
		elseif nextIn then
			cap.Text = Theme.Time(nextIn)
			cap.TextColor3 = Theme.Colors.White
		else
			cap.Text = "Rewards"
			cap.TextColor3 = Theme.Colors.White
		end
	end
end

local lastCount = 0
local function tick()
	local s = ctx.Snapshot
	if not s then
		return
	end
	refreshBadge(s)
	local count = Rewards.Status(s)
	if count > lastCount and lastCount >= 0 then
		local btn = ctx.MenuButtons and ctx.MenuButtons.Rewards
		if btn and btn.Visible then
			local sc = btn:FindFirstChild("PressScale") :: UIScale?
			if sc then
				sc.Scale = 1.25
				Theme.Tween(sc, 0.4, { Scale = 1 }, Enum.EasingStyle.Elastic)
			end
			Theme.PlaySound("Ping", 0.4, 1.2)
		end
	end
	lastCount = count
	if panel.IsOpen then
		refreshDaily(s)
		refreshPlaytime(s)
	end
end

function Rewards.Init(c: any)
	ctx = c
	panel = Theme.Panel(ctx.Gui, { Title = "🎁 REWARDS", Color = Theme.Colors.Green, Width = 920, Height = 620 })
	ctx.RegisterPanel("Rewards", panel)

	local scroller = Theme.Scroller(panel.Content)
	Theme.List(scroller, 10)

	dailySection, dailyInfo = sectionHeader(scroller, "📅 DAILY REWARD", 1)
	dailyGrid = grid(scroller, Vector2.new(112, 170), 2)
	for i = 1, 7 do
		dailyCards[i] = makeCard(dailyGrid, i, "DAY " .. i, function()
			ctx.Fire("ClaimDaily")
		end)
	end
	local playInfo
	playSection, playInfo = sectionHeader(scroller, "⏱️ PLAYTIME GIFTS", 3)
	playInfo.Text = "Free gifts for playing today. Your progress is kept if you leave and come back."
	playGrid = grid(scroller, Vector2.new(130, 170), 4)

	local s0 = ctx.Snapshot
	if ctx.MenuButtons and ctx.MenuButtons.Rewards then
		ctx.MenuButtons.Rewards.Visible = s0 ~= nil and (type(s0.Daily) == "table" or type(s0.Playtime) == "table")
	end

	table.insert(panel.OnOpen, function()
		local s = ctx.Snapshot
		if s then
			refreshDaily(s)
			refreshPlaytime(s)
		end
	end)
	ctx.SnapshotChanged:Connect(function()
		pcall(tick)
	end)
	task.spawn(function()
		while true do
			pcall(tick)
			task.wait(1)
		end
	end)
	-- tell the server our UI is here (otherwise it auto-claims after 15 s)
	ctx.Fire("RewardsUIReady")
end

return Rewards
