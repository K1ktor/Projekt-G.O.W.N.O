-- Rewards panel: daily reward calendar (7 days, gentle streak) + event of the day (UI/DailyShow) + playtime gifts.
-- Server: RewardService (snapshot.Daily, snapshot.Playtime; remotes ClaimDaily, ClaimPlaytime,
-- RewardsUIReady). The menu button shows a badge when something can be claimed and a countdown
-- to the next playtime gift otherwise. Everything stays hidden until the server sends the data.
local Theme = require(script.Parent.Theme)
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Config"))
local DailyShow = require(script.Parent.DailyShow)

local Rewards = {}

local ctx: any
local panel: any
local dailyGrid: Frame
local dailyInfo: TextLabel
local playGrid: Frame
local playSection: Frame
local dailySection: Frame
local dailyCards: { [number]: any } = {}
local refreshShow: (() -> ())? = nil -- event of the day + riddle about tomorrow
local playCards: { [number]: any } = {}

local function now(): number
	return Theme.Now()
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
		TextSize = 28,
		Font = Theme.FontTitle,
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

-- columns fill the panel width, so all 7 days stay in one row on every screen
local function grid(parent: Instance, columns: number, height: number, order: number): Frame
	local g = Theme.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order,
		Parent = parent,
	})
	Theme.new("UIGridLayout", {
		CellSize = UDim2.new(1 / columns, -9, 0, height),
		CellPadding = UDim2.fromOffset(9, 9),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Parent = g,
	})
	return g
end

local CARD_COLORS = {
	ready = { Color3.fromRGB(255, 226, 90), Color3.fromRGB(240, 150, 20) },
	claimed = { Color3.fromRGB(60, 150, 96), Color3.fromRGB(36, 96, 70) },
	locked = { Theme.Colors.CardLight, Theme.Colors.Card },
	next = { Color3.fromRGB(150, 96, 240), Color3.fromRGB(92, 48, 176) },
}

-- one reward card: title on top, reward tile, reward text, and a status/claim button at the bottom
local function makeCard(parent: Instance, order: number, title: string, onClaim: () -> ()): any
	local card = Theme.new("Frame", { LayoutOrder = order, Parent = parent })
	Theme.Corner(card, 16)
	local stroke = Theme.Stroke(card, Theme.Ink, 3)
	local fill = Theme.Gradient(card, Theme.Colors.CardLight, Theme.Colors.Card, 90)
	local function text(props: { [string]: any }, max: number): TextLabel
		props.Font = Theme.FontTitle
		props.TextStrokeTransparency = 1
		props.TextScaled = true
		props.Parent = card
		local l = Theme.Label(props)
		Theme.Outline(l, 1.8)
		Theme.new("UITextSizeConstraint", { MinTextSize = 9, MaxTextSize = max, Parent = l })
		return l
	end
	local titleLbl = text({ Text = title, Position = UDim2.fromOffset(2, 6), Size = UDim2.new(1, -4, 0, 22) }, 21)
	local tile = Theme.RewardTile(card, 58)
	tile.AnchorPoint = Vector2.new(0.5, 0)
	tile.Position = UDim2.new(0.5, 0, 0, 32)
	local reward = text({ Text = "", Position = UDim2.fromOffset(3, 93), Size = UDim2.new(1, -6, 0, 34) }, 19)
	local status = text({
		Text = "",
		TextColor3 = Theme.Colors.SubText,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -8),
		Size = UDim2.new(1, -8, 0, 26),
	}, 17)
	local btn = Theme.Button({
		Text = "CLAIM!",
		Color = Theme.Colors.Green,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -8),
		Size = UDim2.new(1, -12, 0, 40),
		TextSize = 21,
		Radius = 12,
		Parent = card,
		Callback = function()
			ctx.Effects.Confetti(24, { Theme.Colors.Yellow, Theme.Colors.Green, Theme.Colors.White })
			Theme.PlaySound("Win", 0.4, 1.3)
			onClaim()
		end,
	})
	btn.Visible = false
	local check = Theme.Label({ Text = "✅", TextSize = 34, TextStrokeTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 40), Size = UDim2.fromOffset(42, 42), Visible = false, ZIndex = 3, Parent = card })
	return { card = card, fill = fill, stroke = stroke, title = titleLbl, tile = tile, reward = reward, status = status, btn = btn, check = check }
end

local function setCardState(c: any, r: any, state: string, statusText: string?)
	-- state: "claimed" | "ready" | "locked" | "next" (the one to come back for)
	c.btn.Visible = state == "ready"
	c.status.Visible = state ~= "ready"
	c.status.Text = statusText or ""
	c.status.TextColor3 = if state == "next" then Theme.Colors.Yellow else Theme.Colors.SubText
	c.check.Visible = state == "claimed"
	Theme.SetRewardTile(c.tile, r, state == "claimed")
	local colors = CARD_COLORS[state]
	c.fill.Color = ColorSequence.new(colors[1], colors[2])
	c.stroke.Color = if state == "ready" then Theme.Colors.White else Theme.Ink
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
				c.reward.Text = tostring(r.Text or "")
				if i < day or (i == day and not d.CanClaim) then
					setCardState(c, r, "claimed", "GOT IT")
				elseif i == day and d.CanClaim then
					setCardState(c, r, "ready")
				elseif i == day + 1 then
					setCardState(c, r, "next", "TOMORROW")
				else
					setCardState(c, r, "locked", if i == 7 then "BIG ONE!" else "")
				end
			end
		end
	end
	local streak = tonumber(d.Streak) or 0
	local days = string.format("🔥 %d day%s in a row", streak, if streak == 1 then "" else "s")
	if d.CanClaim then
		dailyInfo.Text = if streak > 0 then days .. ". Today's reward is ready!" else "Today's reward is ready!"
	else
		local left = (tonumber(d.NextClaimAt) or 0) - now()
		local nextReward = d.Rewards[day % 7 + 1]
		dailyInfo.Text = string.format("%s. Next: %s in %s. Missed a day? You only lose 1.", days, tostring(nextReward and nextReward.Text or "a new reward"), Theme.Time(left))
	end
end

local function refreshPlaytime(s: any)
	if refreshShow then
		refreshShow()
	end
	local p = s.Playtime
	if type(p) ~= "table" or type(p.Rewards) ~= "table" then
		playSection.Visible = false
		playGrid.Visible = false
		return
	end
	playSection.Visible = true
	playGrid.Visible = true
	local elapsed = playElapsed(p)
	local nextShown = false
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
		c.reward.Text = tostring(r.Text or "")
		local left = (tonumber(r.Minutes) or 0) * 60 - elapsed
		if isPlayClaimed(p, i) then
			setCardState(c, r, "claimed", "GOT IT")
		elseif left <= 0 then
			setCardState(c, r, "ready")
		else
			local first = not nextShown -- the gift you are waiting for right now
			nextShown = true
			setCardState(c, r, if first then "next" else "locked", Theme.Time(left))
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

-- Once per visit: a waiting daily reward opens this panel by itself (never during the tutorial, a crate,
-- the welcome-back screen or over another panel).
local autoOpenAt: number? = nil
local autoOpened = false
local function autoOpen(s: any)
	if autoOpened then
		return
	end
	local d = s.Daily
	if type(d) ~= "table" or not d.CanClaim or panel.IsOpen then
		autoOpened = panel.IsOpen or (type(d) == "table" and not d.CanClaim)
		return
	end
	if ctx.IsLearning() then
		autoOpenAt = os.clock() + 8 -- the end of the tutorial has its own confetti first
		return
	end
	autoOpenAt = autoOpenAt or os.clock() + 5
	if os.clock() < (autoOpenAt :: number) then
		return
	end
	if ctx.Gui:FindFirstChild("WelcomeBack") or (ctx.IsOpeningCrate and ctx.IsOpeningCrate()) then
		return
	end
	for _, p in ctx.Panels do
		if p.IsOpen then
			return
		end
	end
	autoOpened = true
	ctx.OpenPanel("Rewards")
end

local lastCount = 0
local function tick()
	local s = ctx.Snapshot
	if not s then
		return
	end
	refreshBadge(s)
	autoOpen(s)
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
	dailyGrid = grid(scroller, 7, 176, 2)
	for i = 1, 7 do
		dailyCards[i] = makeCard(dailyGrid, i, "DAY " .. i, function()
			ctx.Fire("ClaimDaily")
		end)
	end
	if Config.LiveEvents.Daily.Enabled then
		refreshShow = DailyShow.Build(scroller, 3)
	end
	local playInfo
	playSection, playInfo = sectionHeader(scroller, "⏱️ PLAYTIME GIFTS", 4)
	playInfo.Text = "Free gifts just for playing today. Leaving does not reset the clock."
	playGrid = grid(scroller, 6, 176, 5)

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
