-- Missions panel (MORE -> Missions): 3 daily missions + all-done bonus, and the current Story mission.
-- Data: snapshot.Missions (MissionService): Daily = { {Text, Target, Progress, RewardText, Reward, Done, Claimed} },
-- Bonus = {RewardText, Claimed}, Story = {Text, Target, Progress, RewardText, Done, Claimed, Step}, DailyDay.
-- Pending = { {Text, Reward, RewardText, Source} } rewards claimed by hand (tutorial steps, yesterday's missions).
-- Pending also holds level-up rewards (LevelService). CLAIM ALL button on top = ClaimMission("All").
-- Card = {Stamps, Target, Reward, RewardText}: the stamp card, one stamp per finished daily mission.
-- Claim: ClaimMission("Daily", i) / ("DailyBonus") / ("Story") / ("Pending", i) / ("Card") / ("All"). Badge on the Missions tile = claimable count.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Theme = require(script.Parent.Theme)

local Missions = {}

local ORANGE = Color3.fromRGB(255, 165, 55)
local GOLD = Color3.fromRGB(255, 214, 70)
local DAY = 86400

local ctx: any
local panel: any
local dailyHead: TextLabel
local dailyRows: { any } = {}
local bonusRow: any
local cardHead: TextLabel
local cardRow: any
local stamps: { any } = {}
local storyHead: TextLabel
local storyRow: any
local pendingHead: TextLabel
local pendingRows: { any } = {}
local scroller: ScrollingFrame
local claimAllHolder: Frame
local claimAllBtn: TextButton
local serverOffset = 0

local function count(s: any): number
	local m = s and s.Missions
	if type(m) ~= "table" then
		return 0
	end
	local n = if type(m.Pending) == "table" then #m.Pending else 0
	local allDone = type(m.Daily) == "table" and #m.Daily > 0
	if type(m.Daily) == "table" then
		for _, d in m.Daily do
			if d.Done and not d.Claimed then
				n += 1
			end
			if not d.Done then
				allDone = false
			end
		end
	end
	if allDone and type(m.Bonus) == "table" and not m.Bonus.Claimed then
		n += 1
	end
	if type(m.Card) == "table" and m.Card.Stamps >= m.Card.Target then
		n += 1
	end
	if type(m.Story) == "table" and m.Story.Done and not m.Story.Claimed then
		n += 1
	end
	return n
end

local function makeRow(parent: Instance, order: number, onClaim: () -> ()): any
	local row = Theme.new("Frame", {
		BackgroundColor3 = Theme.Colors.Card,
		Size = UDim2.new(1, 0, 0, 92),
		LayoutOrder = order,
		Parent = parent,
	})
	Theme.Corner(row, 14)
	local stroke = Theme.Stroke(row, Theme.Colors.Dark, 3)
	local tile = Theme.RewardTile(row, 64)
	tile.Position = UDim2.fromOffset(12, 14)
	local check = Theme.Label({ Text = "✅", TextSize = 34, TextStrokeTransparency = 1, Position = UDim2.fromOffset(24, 26), Size = UDim2.fromOffset(40, 40), Visible = false, ZIndex = 4, Parent = row })
	local title = Theme.Label({
		Text = "",
		TextSize = 22,
		TextStrokeTransparency = 0,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(90, 8),
		Size = UDim2.new(1, -264, 0, 28),
		Parent = row,
	})
	local reward = Theme.Label({
		Text = "",
		TextSize = 21,
		Font = Theme.FontTitle,
		TextColor3 = GOLD,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(90, 36),
		Size = UDim2.new(1, -264, 0, 22),
		Parent = row,
	})
	local track = Theme.new("Frame", {
		BackgroundColor3 = Theme.Colors.Dark,
		Position = UDim2.fromOffset(90, 64),
		Size = UDim2.new(1, -264, 0, 14),
		Parent = row,
	})
	Theme.Corner(track, 7)
	local fill = Theme.new("Frame", { BackgroundColor3 = Theme.Colors.Cyan, Size = UDim2.fromScale(0, 1), Parent = track })
	Theme.Corner(fill, 7)
	local progress = Theme.Label({
		Text = "",
		TextSize = 20,
		TextStrokeTransparency = 0,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -14, 0.5, 0),
		Size = UDim2.fromOffset(150, 40),
		Parent = row,
	})
	local btn = Theme.Button({
		Text = "CLAIM!",
		Color = Theme.Colors.Green,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -14, 0.5, 0),
		Size = UDim2.fromOffset(150, 48),
		TextSize = 22,
		Parent = row,
		Callback = onClaim,
	})
	btn.Visible = false
	return { Row = row, Stroke = stroke, Tile = tile, Check = check, Order = order, Title = title, Reward = reward, Fill = fill, Progress = progress, Btn = btn }
end

local function setRow(r: any, m: any)
	if type(m) ~= "table" then
		r.Row.Visible = false
		return
	end
	r.Row.Visible = true
	local target = math.max(tonumber(m.Target) or 1, 1)
	local prog = math.clamp(tonumber(m.Progress) or 0, 0, target)
	r.Title.Text = tostring(m.Text or "?")
	r.Reward.Text = tostring(m.RewardText or "?")
	Theme.SetRewardTile(r.Tile, { Kind = m.Reward and m.Reward.Kind, CrateId = m.Reward and m.Reward.CrateId, Text = m.RewardText }, m.Claimed == true)
	r.Check.Visible = m.Claimed == true
	r.Fill.Size = UDim2.fromScale(prog / target, 1)
	local ready = m.Done and not m.Claimed
	r.Btn.Visible = ready == true
	r.Progress.Visible = not ready
	if m.Claimed then
		r.Progress.Text = "DONE"
		r.Progress.TextColor3 = Theme.Colors.Green
		r.Fill.BackgroundColor3 = Theme.Colors.Green
		r.Stroke.Color = Theme.Colors.Green
		r.Row.BackgroundTransparency = 0.45
	else
		r.Progress.Text = Config.FormatNumber(math.floor(prog)) .. " / " .. Config.FormatNumber(target)
		r.Progress.TextColor3 = Theme.Colors.SubText
		r.Fill.BackgroundColor3 = if ready then GOLD else Theme.Colors.Cyan
		r.Stroke.Color = if ready then GOLD else Theme.Colors.Dark
		r.Row.BackgroundTransparency = 0
	end
end

local function refreshBadge(s: any)
	local btn = ctx.MenuButtons and ctx.MenuButtons.Missions
	if not btn then
		return
	end
	local n = count(s)
	local badge = btn:FindFirstChild("Badge") :: Frame?
	if badge then
		badge.Visible = n > 0
		local t = badge:FindFirstChild("Text") :: TextLabel?
		if t then
			t.Text = tostring(n)
		end
	end
	local cap = btn:FindFirstChild("Caption") :: TextLabel?
	if cap then
		cap.Text = if n > 0 then "CLAIM!" else "Missions"
		cap.TextColor3 = if n > 0 then Theme.Colors.Yellow else Theme.Colors.White
	end
end

local function refreshTimer()
	if not dailyHead then
		return
	end
	local now = os.time() + serverOffset
	local left = DAY - (now % DAY)
	dailyHead.Text = "📅 DAILY MISSIONS  -  new ones in " .. Theme.Time(left)
end

local function refresh()
	local s = ctx and ctx.Snapshot
	if type(s) ~= "table" then
		return
	end
	if type(s.ServerTime) == "number" then
		serverOffset = s.ServerTime - os.time()
	end
	refreshBadge(s)
	local m = s.Missions
	if type(m) ~= "table" or not dailyHead then
		return
	end
	refreshTimer()
	local claimable = count(s)
	claimAllHolder.Visible = claimable > 0
	claimAllBtn.Text = string.format("🎁 CLAIM ALL (%d)", claimable)
	-- rewards waiting to be claimed by hand (tutorial steps, yesterday's missions)
	local pending = if type(m.Pending) == "table" then m.Pending else {}
	pendingHead.Visible = #pending > 0
	for i = #pendingRows + 1, #pending do
		pendingRows[i] = makeRow(scroller, -10000 + i, function()
			ctx.Fire("ClaimMission", "Pending", i)
		end)
	end
	for i, r in pendingRows do
		local p = pending[i]
		if p then
			setRow(r, { Text = p.Text, Target = 1, Progress = 1, Reward = p.Reward, RewardText = p.RewardText, Done = true, Claimed = false })
		else
			r.Row.Visible = false
		end
	end
	local daily = if type(m.Daily) == "table" then m.Daily else {}
	local allDone = #daily > 0
	for i, r in dailyRows do
		setRow(r, daily[i])
		if daily[i] and not daily[i].Done then
			allDone = false
		end
	end
	if type(m.Bonus) == "table" then
		local done = 0
		for _, d in daily do
			if d.Done then
				done += 1
			end
		end
		setRow(bonusRow, {
			Text = string.format("Finish all %d", #daily),
			Target = math.max(#daily, 1),
			Progress = done,
			Reward = m.Bonus.Reward,
			RewardText = m.Bonus.RewardText,
			Done = allDone,
			Claimed = m.Bonus.Claimed,
		})
	else
		bonusRow.Row.Visible = false
	end
	local card = m.Card
	cardHead.Visible = type(card) == "table"
	setRow(cardRow, if type(card) == "table" then {
		Text = "Every daily mission = 1 stamp",
		Target = card.Target,
		Progress = card.Stamps,
		Reward = card.Reward,
		RewardText = card.RewardText,
		Done = card.Stamps >= card.Target,
		Claimed = false,
	} else nil)
	for i, stamp in stamps do
		local has = type(card) == "table" and i <= card.Stamps
		stamp.Dot.BackgroundColor3 = if has then GOLD else Theme.Colors.Dark
		stamp.Star.Visible = has
	end
	local st = m.Story
	storyHead.Text = if type(st) == "table" and st.Step then string.format("⭐ STORY MISSION #%d", st.Step) else "⭐ STORY MISSION"
	setRow(storyRow, st)
end

function Missions.Init(c: any)
	ctx = c
	if not Config.Missions then
		return
	end
	panel = Theme.Panel(ctx.Gui, { Title = "📋 MISSIONS", Color = ORANGE, Width = 780, Height = 620 })
	ctx.RegisterPanel("Missions", panel)

	scroller = Theme.Scroller(panel.Content)
	Theme.List(scroller, 10)

	local function header(order: number, text: string, color: Color3): TextLabel
		return Theme.Label({
			Text = text,
			TextSize = 24,
			TextColor3 = color,
			TextStrokeTransparency = 0,
			TextXAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, 0, 0, 34),
			LayoutOrder = order,
			Parent = scroller,
		})
	end

	-- CLAIM ALL: one tap takes every finished reward (crates open without cutscenes, one summary toast)
	claimAllHolder = Theme.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 60),
		LayoutOrder = -20000,
		Visible = false,
		Parent = scroller,
	})
	claimAllBtn = Theme.Button({
		Text = "🎁 CLAIM ALL",
		Color = Theme.Colors.Green,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -8, 0, 54),
		TextSize = 28,
		Parent = claimAllHolder,
		Callback = function()
			ctx.Fire("ClaimMission", "All")
			claimAllHolder.Visible = false -- server push brings it back if anything is left
		end,
	})
	pendingHead = header(-10001, "🎁 REWARDS TO CLAIM", Theme.Colors.Green)
	pendingHead.Visible = false
	dailyHead = header(0, "📅 DAILY MISSIONS", Theme.Colors.Cyan)
	for i = 1, Config.Missions.DailyCount do
		dailyRows[i] = makeRow(scroller, i, function()
			ctx.Fire("ClaimMission", "Daily", i)
		end)
	end
	bonusRow = makeRow(scroller, 50, function()
		ctx.Fire("ClaimMission", "DailyBonus")
	end)
	-- the stamp card: a row of round stamps instead of the bar
	cardHead = header(55, "🎟️ STAMP CARD  -  never expires", GOLD)
	cardRow = makeRow(scroller, 56, function()
		ctx.Fire("ClaimMission", "Card")
	end)
	local track = cardRow.Fill.Parent :: Frame
	track.BackgroundTransparency = 1
	cardRow.Fill:Destroy()
	cardRow.Fill = Theme.new("Frame", { Visible = false }) -- setRow colours it
	Theme.List(track, 6, true)
	for i = 1, Config.Missions.StampCard.Target do
		local dot = Theme.new("Frame", { Name = "Stamp" .. i, LayoutOrder = i, BackgroundColor3 = Theme.Colors.Dark, Size = UDim2.fromOffset(22, 22), Parent = track })
		Theme.Corner(dot, 11)
		local star = Theme.Label({ Text = "★", TextSize = 17, TextColor3 = Color3.fromRGB(150, 80, 0), TextStrokeTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false, Parent = dot })
		stamps[i] = { Dot = dot, Star = star }
	end
	storyHead = header(60, "⭐ STORY MISSION", GOLD)
	storyRow = makeRow(scroller, 61, function()
		ctx.Fire("ClaimMission", "Story")
	end)

	table.insert(panel.OnOpen, refresh)
	ctx.SnapshotChanged:Connect(function()
		local s = ctx.Snapshot
		if panel.IsOpen then
			refresh()
		elseif type(s) == "table" then
			refreshBadge(s)
		end
	end)
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc >= 1 then
			acc = 0
			if panel.IsOpen then
				refreshTimer()
			end
		end
	end)
	refresh()
end

return Missions
