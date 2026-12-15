-- Arena: client UI for PvP influencer battles (ArenaService).
-- Lobby panel (team picker + find match / fight bot) opens when you step on the arena floor;
-- battle HUD at the bottom of the screen with HP bars, moves and a battle log.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local ArenaStats = require(Shared:WaitForChild("ArenaStats"))
local Theme = require(script.Parent.Theme)
local Sounds = require(Shared:WaitForChild("Sounds"))

local Arena = {}

local ctx: any
local panel: any
local state: any = { Phase = "Out", Team = {} }
local lastPhase = "Out"
local openBtn: TextButton
local list: ScrollingFrame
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
local function refreshLobby()
	if not panel then
		return
	end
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
end

local function buildLobby()
	panel = Theme.Panel(ctx.Gui, { Title = "⚔️ INFLUENCER ARENA", Color = Theme.Colors.Pink, Width = 860, Height = 560 })
	ctx.RegisterPanel("Arena", panel)
	local content = panel.Content
	local left = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(0.6, -8, 1, 0), Parent = content })
	list = Theme.Scroller(left)
	Theme.List(list, 8)

	local right = Theme.new("Frame", {
		BackgroundColor3 = Theme.Colors.Card,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0.4, -8, 1, 0),
		Parent = content,
	})
	Theme.Corner(right, 16)
	Theme.Stroke(right, Theme.Colors.Dark, 3)
	Theme.Label({ Text = "YOUR TEAM", TextSize = 26, Position = UDim2.fromOffset(0, 10), Size = UDim2.new(1, 0, 0, 30), Parent = right })
	for i = 1, ArenaStats.TEAM_SIZE do
		teamLabels[i] = Theme.Label({
			Text = "",
			TextSize = 18,
			Font = Theme.FontBold,
			TextXAlignment = Enum.TextXAlignment.Left,
			Position = UDim2.fromOffset(16, 46 + (i - 1) * 32),
			Size = UDim2.new(1, -32, 0, 28),
			Parent = right,
		})
	end
	Theme.Label({
		Text = "No team picked = your 3 strongest fight. Summon them, pick moves, knock out all 3 enemies to win cash!",
		TextSize = 14,
		Font = Theme.FontBody,
		TextColor3 = Theme.Colors.SubText,
		Position = UDim2.fromOffset(12, 150),
		Size = UDim2.new(1, -24, 0, 54),
		Parent = right,
	})
	statusLabel = Theme.Label({
		Text = "",
		TextSize = 15,
		Font = Theme.FontBold,
		TextColor3 = Theme.Colors.Yellow,
		Position = UDim2.fromOffset(12, 212),
		Size = UDim2.new(1, -24, 0, 44),
		Parent = right,
	})
	queueBtn = Theme.Button({
		Text = "FIND MATCH",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -82),
		Size = UDim2.new(1, -24, 0, 58),
		TextSize = 26,
		Parent = right,
		Callback = function()
			send(if state.Phase == "Queue" then "Cancel" else "Queue")
		end,
	})
	botBtn = Theme.Button({
		Text = "🤖 FIGHT BOT",
		Color = Theme.Colors.Purple,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -14),
		Size = UDim2.new(1, -24, 0, 58),
		TextSize = 24,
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
		if r.Won then
			resultLabel.Text = if (r.Reward or 0) > 0 then "🏆 VICTORY! +" .. Theme.Money(r.Reward) else "🏆 VICTORY!"
			resultLabel.TextColor3 = Theme.Colors.Yellow
			if lastPhase ~= "Result" then
				pcall(ctx.Effects.Confetti, 80)
				pcall(Sounds.Play, "BattleWin")
			end
		else
			resultLabel.Text = if (r.Reward or 0) > 0 then "💀 DEFEAT  +" .. Theme.Money(r.Reward) else "💀 DEFEAT"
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
		Position = UDim2.new(0.5, 0, 0, 70),
		Size = UDim2.fromOffset(170, 52),
		TextSize = 24,
		Parent = ctx.Gui,
		Callback = function()
			ctx.TogglePanel("Arena")
		end,
	})
	openBtn.Visible = false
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
