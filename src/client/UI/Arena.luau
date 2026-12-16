-- Arena: client UI for PvP influencer battles (ArenaService).
-- Lobby panel (team picker + find match / fight bot) opens when you step on the arena floor;
-- battle HUD at the bottom of the screen with HP bars, moves and a battle log.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local ArenaStats = require(Shared:WaitForChild("ArenaStats"))
local Theme = require(script.Parent.Theme)
local Sounds = require(Shared:WaitForChild("Sounds"))

local Arena = {}

local TIER_INFO: { [string]: { Emoji: string, Color: Color3 } } = {
	Bronze = { Emoji = "🥉", Color = Color3.fromRGB(205, 127, 50) },
	Silver = { Emoji = "🥈", Color = Color3.fromRGB(190, 205, 220) },
	Gold = { Emoji = "🥇", Color = Color3.fromRGB(255, 214, 40) },
	Diamond = { Emoji = "💎", Color = Color3.fromRGB(70, 220, 255) },
	["Viral Legend"] = { Emoji = "👑", Color = Color3.fromRGB(255, 70, 200) },
}

local function tierForRating(rating: number): string
	if rating >= 1650 then
		return "Viral Legend"
	elseif rating >= 1400 then
		return "Diamond"
	elseif rating >= 1200 then
		return "Gold"
	elseif rating >= 1050 then
		return "Silver"
	end
	return "Bronze"
end

local function tierInfo(tier: string?): { Emoji: string, Color: Color3 }
	return (tier and TIER_INFO[tier]) or TIER_INFO.Bronze
end

local ctx: any
local panel: any
local state: any = { Phase = "Out", Team = {} }
local lastPhase = "Out"
local activeTab = "Team"
local openBtn: TextButton
local list: ScrollingFrame
local leaderboardWrap: Frame
local leaderboardList: ScrollingFrame
local leaderboardSummary: TextLabel
local leaderboardEmpty: TextLabel
local teamTabBtn: TextButton
local topTabBtn: TextButton
local myRankLabel: TextLabel
local myRecordLabel: TextLabel
local rankStroke: UIStroke
local teamLabels: { TextLabel } = {}
local statusLabel: TextLabel
local queueBtn: TextButton
local botBtn: TextButton
local hud: Frame
local foeCard: any
local youCard: any
local logLabel: TextLabel
local timerLabel: TextLabel
local moveBtns: { [string]: TextButton } = {}
local benchRow: Frame
local resultLabel: TextLabel
local turnDeadline = 0

local function send(action: string, arg: any?)
	ctx.Fire("ArenaAction", action, arg)
end

local function typeTag(t: string): string
	local d = ArenaStats.Types[t]
	return d and (d.Emoji .. " " .. d.Name) or t
end

local function ownedList(): { any }
	local s = ctx.Snapshot
	local out = {}
	for uid, rec in (s and s.Influencers) or {} do
		if type(rec) == "table" and type(rec.Id) == "string" then
			local st = ArenaStats.Get(rec.Id, rec.Mutation)
			table.insert(out, { Uid = rec.Uid or uid, Id = rec.Id, Mutation = rec.Mutation, Stats = st })
		end
	end
	table.sort(out, function(a, b)
		return a.Stats.Power > b.Stats.Power
	end)
	return out
end

local function currentTeam(): { string }
	if state.Team and #state.Team > 0 then
		return state.Team
	end
	local s = ctx.Snapshot
	return ArenaStats.AutoTeam(s and s.Influencers)
end

----------------------------------------------------------------------
-- lobby
----------------------------------------------------------------------
local function myArenaStats(): (number, number, number, string)
	local snapStats = ctx and ctx.Snapshot and ctx.Snapshot.Stats
	local rating = tonumber(state.MyRating)
		or (type(snapStats) == "table" and tonumber(snapStats.ArenaRating))
		or 1000
	rating = math.max(100, math.floor(rating))
	local wins = tonumber(state.MyWins)
		or (type(snapStats) == "table" and tonumber(snapStats.ArenaWins))
		or 0
	local losses = tonumber(state.MyLosses)
		or (type(snapStats) == "table" and tonumber(snapStats.ArenaLosses))
		or 0
	local tier = if type(state.MyTier) == "string" and TIER_INFO[state.MyTier] then state.MyTier else tierForRating(rating)
	return rating, math.max(0, math.floor(wins)), math.max(0, math.floor(losses)), tier
end

local function refreshRankCard()
	if not myRankLabel then
		return
	end
	local rating, wins, losses, tier = myArenaStats()
	local ti = tierInfo(tier)
	myRankLabel.Text = ("%s %s  •  %d ELO"):format(ti.Emoji, tier, rating)
	myRankLabel.TextColor3 = ti.Color
	myRecordLabel.Text = ("Record: %dW - %dL"):format(wins, losses)
	if rankStroke then
		rankStroke.Color = ti.Color
	end
	if leaderboardSummary then
		leaderboardSummary.Text = ("You: %s %s • %d ELO • %dW-%dL"):format(ti.Emoji, tier, rating, wins, losses)
	end
end

local function refreshLeaderboard()
	if not leaderboardList then
		return
	end
	for _, ch in leaderboardList:GetChildren() do
		if ch:IsA("Frame") then
			ch:Destroy()
		end
	end
	local rows = if type(state.Leaderboard) == "table" then state.Leaderboard else {}
	leaderboardEmpty.Visible = #rows == 0
	local localUserId = Players.LocalPlayer and Players.LocalPlayer.UserId or 0

	for i, entry in rows do
		if type(entry) ~= "table" then
			continue
		end
		local isMe = entry.UserId == localUserId
		local rankColor = if i == 1
			then Theme.Colors.Yellow
			elseif i == 2 then Color3.fromRGB(215, 225, 240)
			elseif i == 3 then Color3.fromRGB(225, 145, 75)
			else Theme.Colors.SubText
		local row = Theme.new("Frame", {
			Name = "Rank_" .. tostring(i),
			BackgroundColor3 = if isMe then Theme.Colors.CardLight else Theme.Colors.BgLight,
			Size = UDim2.new(1, 0, 0, 46),
			LayoutOrder = i,
			Parent = leaderboardList,
		})
		Theme.Corner(row, 12)
		Theme.Stroke(row, if isMe then Theme.Colors.Yellow else Theme.Colors.Dark, if isMe then 3 else 2)

		Theme.Label({
			Text = "#" .. tostring(i),
			TextSize = 18,
			TextColor3 = rankColor,
			Position = UDim2.fromOffset(6, 0),
			Size = UDim2.fromOffset(38, 46),
			Parent = row,
		})

		local nameLabel = Theme.Label({
			Text = tostring(entry.Name or "Player") .. (if isMe then " (You)" else ""),
			TextSize = 16,
			Font = Theme.FontBold,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = if isMe then Theme.Colors.Yellow else Theme.Colors.White,
			TextWrapped = false,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Position = UDim2.fromOffset(46, 0),
			Size = UDim2.new(1, -214, 1, 0),
			Parent = row,
		})
		nameLabel.TextYAlignment = Enum.TextYAlignment.Center

		local rating = math.floor(tonumber(entry.Rating) or 1000)
		local tier = if type(entry.Tier) == "string" and TIER_INFO[entry.Tier] then entry.Tier else tierForRating(rating)
		local ti = tierInfo(tier)
		local badge = Theme.new("Frame", {
			BackgroundColor3 = Theme.Darken(ti.Color, 0.55),
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -72, 0.5, 0),
			Size = UDim2.fromOffset(92, 28),
			Parent = row,
		})
		Theme.Corner(badge, 8)
		Theme.Stroke(badge, ti.Color, 2)
		local badgeLbl = Theme.Label({
			Text = ti.Emoji .. " " .. tier,
			TextSize = 13,
			Font = Theme.FontBold,
			TextColor3 = ti.Color,
			TextWrapped = false,
			TextScaled = true,
			Size = UDim2.new(1, -6, 1, -2),
			Position = UDim2.fromOffset(3, 1),
			Parent = badge,
		})
		Theme.new("UITextSizeConstraint", { MinTextSize = 10, MaxTextSize = 13, Parent = badgeLbl })

		Theme.Label({
			Text = tostring(rating),
			TextSize = 17,
			Font = Theme.FontBold,
			TextXAlignment = Enum.TextXAlignment.Right,
			TextColor3 = Theme.Colors.Yellow,
			TextWrapped = false,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -8, 0.5, 0),
			Size = UDim2.fromOffset(58, 30),
			Parent = row,
		})
	end
end

local function setTab(tab: string)
	activeTab = tab
	if not list or not leaderboardWrap then
		return
	end
	local isTeam = tab == "Team"
	list.Visible = isTeam
	leaderboardWrap.Visible = not isTeam
	if teamTabBtn then
		Theme.SetButtonColor(teamTabBtn, if isTeam then Theme.Colors.Pink else Theme.Colors.Card)
	end
	if topTabBtn then
		Theme.SetButtonColor(topTabBtn, if not isTeam then Theme.Colors.Orange else Theme.Colors.Card)
	end
	if not isTeam then
		refreshLeaderboard()
	end
end

local function refreshLobby()
	if not panel then
		return
	end
	refreshRankCard()
	local team = currentTeam()
	local inTeam = {}
	for _, uid in team do
		inTeam[uid] = true
	end
	for _, ch in list:GetChildren() do
		if ch:IsA("Frame") then
			ch:Destroy()
		end
	end
	for i, e in ownedList() do
		local inf = Config.Influencers[e.Id]
		local row = Theme.new("Frame", {
			Name = e.Uid,
			BackgroundColor3 = if inTeam[e.Uid] then Theme.Colors.CardLight else Theme.Colors.Card,
			Size = UDim2.new(1, 0, 0, 74),
			LayoutOrder = i,
			Parent = list,
		})
		Theme.Corner(row, 14)
		Theme.Stroke(row, if inTeam[e.Uid] then Theme.Colors.Yellow else Theme.Colors.Dark, 3)
		pcall(Theme.Avatar, row, e.Id, UDim2.fromOffset(54, 64), e.Mutation)
		local av = row:FindFirstChild("Avatar")
		if av then
			(av :: Frame).Position = UDim2.fromOffset(8, 5)
		end
		local t = ArenaStats.Types[e.Stats.Type]
		Theme.Label({
			Text = (inf and inf.Name or e.Id) .. (if e.Mutation and e.Mutation ~= "Normal" then " (" .. e.Mutation .. ")" else ""),
			TextSize = 20,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = Theme.RarityColor(inf and inf.Rarity),
			Position = UDim2.fromOffset(70, 6),
			Size = UDim2.new(1, -200, 0, 26),
			Parent = row,
		})
		Theme.Label({
			Text = ("%s  •  ❤️ %d  ⚔️ %d  ⚡ %d"):format(typeTag(e.Stats.Type), e.Stats.HP, e.Stats.Atk, e.Stats.Spd),
			TextSize = 15,
			Font = Theme.FontBold,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = t and t.Color or Theme.Colors.SubText,
			Position = UDim2.fromOffset(70, 38),
			Size = UDim2.new(1, -200, 0, 22),
			Parent = row,
		})
		Theme.Button({
			Text = if inTeam[e.Uid] then "✓ IN TEAM" else "PICK",
			Color = if inTeam[e.Uid] then Theme.Colors.GreenDark else Theme.Colors.Blue,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -10, 0.5, 0),
			Size = UDim2.fromOffset(110, 44),
			TextSize = 18,
			Parent = row,
			Callback = function()
				local newTeam = table.clone(currentTeam())
				local idx = table.find(newTeam, e.Uid)
				if idx then
					table.remove(newTeam, idx)
				elseif #newTeam < ArenaStats.TEAM_SIZE then
					table.insert(newTeam, e.Uid)
				else
					ctx.Toast("Team is full (max " .. ArenaStats.TEAM_SIZE .. "). Remove someone first!", Theme.Colors.Orange)
					return
				end
				state.Team = newTeam
				send("SetTeam", newTeam)
				refreshLobby()
			end,
		})
	end
	local owned = {}
	for _, e in ownedList() do
		owned[e.Uid] = e
	end
	for i = 1, ArenaStats.TEAM_SIZE do
		local e = owned[team[i] or ""]
		local inf = e and Config.Influencers[e.Id]
		teamLabels[i].Text = if inf then ("%d. %s  %s"):format(i, inf.Name, ArenaStats.Types[e.Stats.Type].Emoji) else ("%d. (empty)"):format(i)
	end
	if state.Phase == "Queue" then
		statusLabel.Text = ("🔎 Searching for an opponent... %ds"):format(math.floor(state.QueueTime or 0))
		queueBtn.Text = "CANCEL"
		Theme.SetButtonColor(queueBtn, Theme.Colors.Red)
	else
		statusLabel.Text = "Hype 🔥 beats Drama 🍿 beats Chill 🧊 beats Hype"
		queueBtn.Text = "FIND MATCH"
		Theme.SetButtonColor(queueBtn, Theme.Colors.Green)
	end
	if activeTab == "Top10" then
		refreshLeaderboard()
	end
end

local function buildLobby()
	panel = Theme.Panel(ctx.Gui, { Title = "⚔️ INFLUENCER ARENA", Color = Theme.Colors.Pink, Width = 860, Height = 560 })
	ctx.RegisterPanel("Arena", panel)
	local content = panel.Content
	local left = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(0.6, -8, 1, 0), Parent = content })

	local tabs = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 40), Parent = left })
	teamTabBtn = Theme.Button({
		Text = "⚔️ TEAM",
		Color = Theme.Colors.Pink,
		Position = UDim2.fromScale(0, 0),
		Size = UDim2.new(0.5, -4, 1, 0),
		TextSize = 18,
		Parent = tabs,
		Callback = function()
			setTab("Team")
		end,
	})
	topTabBtn = Theme.Button({
		Text = "🏆 TOP 10",
		Color = Theme.Colors.Card,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0.5, -4, 1, 0),
		TextSize = 18,
		Parent = tabs,
		Callback = function()
			setTab("Top10")
		end,
	})

	local leftBody = Theme.new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 46), Size = UDim2.new(1, 0, 1, -46), Parent = left })
	list = Theme.Scroller(leftBody)
	Theme.List(list, 8)

	leaderboardWrap = Theme.new("Frame", {
		BackgroundColor3 = Theme.Colors.Card,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		Parent = leftBody,
	})
	Theme.Corner(leaderboardWrap, 16)
	Theme.Stroke(leaderboardWrap, Theme.Colors.Dark, 3)

	leaderboardSummary = Theme.Label({
		Text = "You: 🥉 Bronze • 1000 ELO • 0W-0L",
		TextSize = 14,
		Font = Theme.FontBold,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Theme.Colors.Yellow,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(12, 6),
		Size = UDim2.new(1, -24, 0, 26),
		Parent = leaderboardWrap,
	})
	leaderboardList = Theme.Scroller(leaderboardWrap, {
		Position = UDim2.fromOffset(0, 34),
		Size = UDim2.new(1, 0, 1, -36),
	})
	Theme.List(leaderboardList, 6)
	leaderboardEmpty = Theme.Label({
		Text = "No ranked players yet — play a match to climb to #1!",
		TextSize = 17,
		Font = Theme.FontBody,
		TextColor3 = Theme.Colors.SubText,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.55),
		Size = UDim2.new(1, -40, 0, 60),
		Visible = false,
		Parent = leaderboardWrap,
	})

	local right = Theme.new("Frame", {
		BackgroundColor3 = Theme.Colors.Card,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0.4, -8, 1, 0),
		Parent = content,
	})
	Theme.Corner(right, 16)
	Theme.Stroke(right, Theme.Colors.Dark, 3)

	local rankCard = Theme.new("Frame", {
		BackgroundColor3 = Theme.Colors.BgLight,
		Position = UDim2.fromOffset(10, 10),
		Size = UDim2.new(1, -20, 0, 56),
		Parent = right,
	})
	Theme.Corner(rankCard, 12)
	rankStroke = Theme.Stroke(rankCard, TIER_INFO.Bronze.Color, 2)
	myRankLabel = Theme.Label({
		Text = "🥉 Bronze  •  1000 ELO",
		TextSize = 17,
		TextColor3 = TIER_INFO.Bronze.Color,
		TextWrapped = false,
		TextScaled = true,
		Position = UDim2.fromOffset(8, 4),
		Size = UDim2.new(1, -16, 0, 26),
		Parent = rankCard,
	})
	Theme.new("UITextSizeConstraint", { MinTextSize = 11, MaxTextSize = 18, Parent = myRankLabel })
	myRecordLabel = Theme.Label({
		Text = "Record: 0W - 0L",
		TextSize = 14,
		Font = Theme.FontBody,
		TextColor3 = Theme.Colors.SubText,
		TextWrapped = false,
		Position = UDim2.fromOffset(8, 30),
		Size = UDim2.new(1, -16, 0, 20),
		Parent = rankCard,
	})

	Theme.Label({ Text = "YOUR TEAM", TextSize = 21, Position = UDim2.fromOffset(0, 72), Size = UDim2.new(1, 0, 0, 24), Parent = right })
	for i = 1, ArenaStats.TEAM_SIZE do
		teamLabels[i] = Theme.Label({
			Text = "",
			TextSize = 15,
			Font = Theme.FontBold,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextWrapped = false,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Position = UDim2.fromOffset(14, 98 + (i - 1) * 24),
			Size = UDim2.new(1, -28, 0, 22),
			Parent = right,
		})
	end
	Theme.Label({
		Text = "Empty = 3 strongest fight. Beat players for ELO!",
		TextSize = 12,
		Font = Theme.FontBody,
		TextColor3 = Theme.Colors.SubText,
		Position = UDim2.fromOffset(12, 174),
		Size = UDim2.new(1, -24, 0, 34),
		Parent = right,
	})
	statusLabel = Theme.Label({
		Text = "",
		TextSize = 14,
		Font = Theme.FontBold,
		TextColor3 = Theme.Colors.Yellow,
		Position = UDim2.fromOffset(12, 210),
		Size = UDim2.new(1, -24, 0, 38),
		Parent = right,
	})
	queueBtn = Theme.Button({
		Text = "FIND MATCH",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -72),
		Size = UDim2.new(1, -24, 0, 52),
		TextSize = 22,
		Parent = right,
		Callback = function()
			send(if state.Phase == "Queue" then "Cancel" else "Queue")
		end,
	})
	botBtn = Theme.Button({
		Text = "🤖 FIGHT BOT",
		Color = Theme.Colors.Purple,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -12),
		Size = UDim2.new(1, -24, 0, 52),
		TextSize = 21,
		Parent = right,
		Callback = function()
			send("Bot")
		end,
	})
	table.insert(panel.OnOpen, refreshLobby)
end

----------------------------------------------------------------------
-- battle HUD
----------------------------------------------------------------------
local function makeCard(parent: Instance, pos: UDim2, anchor: Vector2): any
	local f = Theme.new("Frame", {
		BackgroundColor3 = Theme.Colors.Bg,
		AnchorPoint = anchor,
		Position = pos,
		Size = UDim2.fromOffset(360, 84),
		Parent = parent,
	})
	Theme.Corner(f, 14)
	Theme.Stroke(f, Theme.Colors.Dark, 3)
	local name = Theme.Label({ Text = "", TextSize = 20, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(12, 4), Size = UDim2.new(1, -24, 0, 26), Parent = f })
	local sub = Theme.Label({ Text = "", TextSize = 14, Font = Theme.FontBold, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Theme.Colors.SubText, Position = UDim2.fromOffset(12, 30), Size = UDim2.new(1, -24, 0, 18), Parent = f })
	local back = Theme.new("Frame", { BackgroundColor3 = Theme.Colors.Dark, Position = UDim2.fromOffset(12, 54), Size = UDim2.new(1, -24, 0, 20), Parent = f })
	Theme.Corner(back, 8)
	local fill = Theme.new("Frame", { BackgroundColor3 = Theme.Colors.Green, Size = UDim2.fromScale(1, 1), Parent = back })
	Theme.Corner(fill, 8)
	local hp = Theme.Label({ Text = "", TextSize = 14, Size = UDim2.fromScale(1, 1), ZIndex = 2, Parent = back })
	return { Frame = f, Name = name, Sub = sub, Fill = fill, HP = hp }
end

local function setCard(c: any, side: any)
	local f = side and side.Team and side.Team[side.Active]
	if not f then
		return
	end
	local alive = 0
	for _, g in side.Team do
		if g.HP > 0 then
			alive += 1
		end
	end
	c.Name.Text = f.Name .. (if f.Mutation ~= "Normal" then " (" .. f.Mutation .. ")" else "")
	c.Sub.Text = ("%s  •  %s  •  %d/%d left"):format(side.Name, typeTag(f.Type), alive, #side.Team)
	local r = math.clamp(f.HP / f.MaxHP, 0, 1)
	Theme.Tween(c.Fill, 0.3, {
		Size = UDim2.fromScale(r, 1),
		BackgroundColor3 = if r > 0.5 then Theme.Colors.Green elseif r > 0.2 then Theme.Colors.Yellow else Theme.Colors.Red,
	})
	c.HP.Text = ("%d / %d"):format(f.HP, f.MaxHP)
end

local function buildHud()
	hud = Theme.new("Frame", {
		Name = "ArenaHUD",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -12),
		Size = UDim2.fromOffset(760, 330),
		Visible = false,
		ZIndex = 15,
		Parent = ctx.Gui,
	})
	Theme.AutoScale(hud, 760, 330)
	foeCard = makeCard(hud, UDim2.fromScale(1, 0), Vector2.new(1, 0))
	youCard = makeCard(hud, UDim2.fromOffset(0, 92), Vector2.new(0, 0))
	timerLabel = Theme.Label({ Text = "", TextSize = 28, TextColor3 = Theme.Colors.Yellow, Position = UDim2.fromOffset(0, 0), Size = UDim2.fromOffset(380, 40), TextXAlignment = Enum.TextXAlignment.Left, Parent = hud })
	logLabel = Theme.Label({
		Text = "",
		TextSize = 15,
		Font = Theme.FontBold,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Bottom,
		BackgroundTransparency = 0.35,
		BackgroundColor3 = Theme.Colors.Dark,
		Position = UDim2.fromOffset(372, 92),
		Size = UDim2.fromOffset(388, 84),
		Parent = hud,
	})
	Theme.Corner(logLabel, 12)
	Theme.Padding(logLabel, 8)

	local row = Theme.new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 186), Size = UDim2.new(1, 0, 0, 64), Parent = hud })
	Theme.List(row, 10, true, Enum.HorizontalAlignment.Center)
	local defs = {
		{ "Attack", "💬 HOT TAKE", Theme.Colors.Orange },
		{ "Special", "✨ SPECIAL", Theme.Colors.Pink },
		{ "Guard", "🛡️ GUARD", Theme.Colors.Blue },
		{ "Swap", "🔄 SWAP", Theme.Colors.Purple },
	}
	for i, d in defs do
		moveBtns[d[1]] = Theme.Button({
			Text = d[2],
			Color = d[3],
			Size = UDim2.fromOffset(176, 60),
			TextSize = 19,
			LayoutOrder = i,
			Parent = row,
			Callback = function()
				if d[1] == "Swap" then
					benchRow.Visible = not benchRow.Visible
				else
					benchRow.Visible = false
					send("Move", d[1])
				end
			end,
		})
	end
	benchRow = Theme.new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 258), Size = UDim2.new(1, 0, 0, 56), Visible = false, Parent = hud })
	Theme.List(benchRow, 10, true, Enum.HorizontalAlignment.Center)

	Theme.Button({
		Text = "🏳️",
		Color = Theme.Colors.Grey,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -366, 0, 0),
		Size = UDim2.fromOffset(44, 40),
		TextSize = 20,
		Parent = hud,
		Callback = function()
			ctx.Confirm("Forfeit?", "You will lose this battle.", "FORFEIT", Theme.Colors.Red, function()
				send("Forfeit")
			end)
		end,
	})

	resultLabel = Theme.Label({
		Text = "",
		TextSize = 64,
		TextStrokeTransparency = 0,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 0, -20),
		Size = UDim2.fromOffset(760, 140),
		Visible = false,
		Parent = hud,
	})
end

local function refreshBench(b: any)
	for _, ch in benchRow:GetChildren() do
		if ch:IsA("TextButton") then
			ch:Destroy()
		end
	end
	for i, f in b.You.Team do
		if i ~= b.You.Active and f.HP > 0 then
			Theme.Button({
				Text = ("%s %s (%d)"):format(ArenaStats.Types[f.Type].Emoji, f.Name, f.HP),
				Color = Theme.Colors.CardLight,
				Size = UDim2.fromOffset(240, 50),
				TextSize = 16,
				LayoutOrder = i,
				Parent = benchRow,
				Callback = function()
					benchRow.Visible = false
					send("Swap", i)
				end,
			})
		end
	end
end

local function refreshBattle()
	local b = state.Battle
	if not b then
		return
	end
	setCard(foeCard, b.Foe)
	setCard(youCard, b.You)
	logLabel.Text = table.concat(b.Log or {}, "\n")
	turnDeadline = os.clock() + (b.TimeLeft or 0)
	local me = b.You.Team[b.You.Active]
	local waiting = b.Waiting == true
	local sp = me and ArenaStats.Specials[me.Type]
	moveBtns.Special.Text = if me and me.SpecialCd > 0 then ("✨ %s (%d)"):format(sp.Name, me.SpecialCd) else "✨ " .. (sp and sp.Name or "SPECIAL")
	Theme.SetButtonEnabled(moveBtns.Attack, not waiting)
	Theme.SetButtonEnabled(moveBtns.Special, not waiting and me ~= nil and me.SpecialCd <= 0)
	Theme.SetButtonEnabled(moveBtns.Guard, not waiting and me ~= nil and not me.LastGuard)
	local benchAlive = 0
	for i, f in b.You.Team do
		if i ~= b.You.Active and f.HP > 0 then
			benchAlive += 1
		end
	end
	Theme.SetButtonEnabled(moveBtns.Swap, not waiting and benchAlive > 0)
	if waiting then
		benchRow.Visible = false
	end
	refreshBench(b)

	if state.Phase == "Result" and state.Result then
		local r = state.Result
		resultLabel.Visible = true
		local eloTxt = ""
		if type(r.RatingDelta) == "number" and r.RatingDelta ~= 0 then
			eloTxt = if r.RatingDelta > 0 then ("  (+%d ELO)"):format(r.RatingDelta) else ("  (%d ELO)"):format(r.RatingDelta)
		end
		if r.Won then
			resultLabel.Text = (if (r.Reward or 0) > 0 then "🏆 VICTORY! +" .. Theme.Money(r.Reward) else "🏆 VICTORY!") .. eloTxt
			resultLabel.TextColor3 = Theme.Colors.Yellow
			if lastPhase ~= "Result" then
				pcall(ctx.Effects.Confetti, 80)
				pcall(Sounds.Play, "BattleWin")
			end
		else
			resultLabel.Text = (if (r.Reward or 0) > 0 then "💀 DEFEAT  +" .. Theme.Money(r.Reward) else "💀 DEFEAT") .. eloTxt
			resultLabel.TextColor3 = Theme.Colors.Red
			if lastPhase ~= "Result" then
				pcall(Sounds.Play, "BattleLose")
			end
		end
		for _, btn in moveBtns do
			Theme.SetButtonEnabled(btn, false)
		end
	else
		resultLabel.Visible = false
	end
end

----------------------------------------------------------------------
-- state
----------------------------------------------------------------------
local function applyState(s: any)
	if type(s) ~= "table" then
		return
	end
	state = s
	state.Team = state.Team or {}
	local phase = s.Phase
	local inBattle = phase == "Battle" or phase == "Result"
	hud.Visible = inBattle
	openBtn.Visible = phase == "Lobby" or phase == "Queue"
	if inBattle then
		if panel.IsOpen then
			panel:Close()
		end
		refreshBattle()
	elseif phase == "Lobby" or phase == "Queue" then
		if lastPhase == "Out" then
			ctx.OpenPanel("Arena")
		end
		if panel.IsOpen then
			refreshLobby()
		end
	else
		if panel.IsOpen then
			panel:Close()
		end
	end
	lastPhase = phase
end

function Arena.Init(c: any)
	ctx = c
	buildLobby()
	buildHud()
	openBtn = Theme.Button({
		Text = "⚔️ ARENA",
		Color = Theme.Colors.Pink,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 158),
		Size = UDim2.fromOffset(170, 48),
		TextSize = 22,
		Parent = ctx.Gui,
		Callback = function()
			ctx.TogglePanel("Arena")
		end,
	})
	openBtn.Visible = false
	Theme.HudScale(openBtn, nil, nil)

	local function updateOpenBtnPos()
		local inset = GuiService:GetGuiInset()
		local topY = math.max(4, math.ceil(inset.Y) + 2)
		local topBarH = math.ceil(92 * Theme.HudBaseScale())
		openBtn.Position = UDim2.new(0.5, 0, 0, topY + topBarH + 6)
	end
	updateOpenBtnPos()
	pcall(function()
		GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(updateOpenBtnPos)
	end)
	local function hookViewportPos()
		local cam = workspace.CurrentCamera
		if cam then
			cam:GetPropertyChangedSignal("ViewportSize"):Connect(updateOpenBtnPos)
		end
		updateOpenBtnPos()
	end
	workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(hookViewportPos)
	hookViewportPos()
	ctx.SnapshotChanged:Connect(function()
		if panel.IsOpen then
			refreshLobby()
		end
	end)
	task.spawn(function()
		Remotes.Event("ArenaState").OnClientEvent:Connect(function(s)
			local ok, err = pcall(applyState, s)
			if not ok then
				warn("[Arena] state error", err)
			end
		end)
		send("Refresh")
	end)
	-- turn timer + queue counter
	task.spawn(function()
		while true do
			task.wait(0.25)
			if hud.Visible and state.Phase == "Battle" then
				local left = math.max(0, math.ceil(turnDeadline - os.clock()))
				local b = state.Battle
				timerLabel.Text = if b and b.Waiting then "⏳ Waiting..." else ("⏱️ %ds  •  Turn %d"):format(left, b and b.Turn or 1)
			elseif hud.Visible then
				timerLabel.Text = ""
			end
			if state.Phase == "Queue" and panel.IsOpen then
				state.QueueTime = (state.QueueTime or 0) + 0.25
				statusLabel.Text = ("🔎 Searching for an opponent... %ds"):format(math.floor(state.QueueTime))
			end
		end
	end)
end

return Arena
