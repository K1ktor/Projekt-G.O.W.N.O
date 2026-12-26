-- Roast: what a player does with roast battles (server: RoastService, the pit in the world: RoastShow).
-- * panel "Roast" (desk at the ROAST PIT, Menu -> Roast): pick one influencer, then wait for a rival, take a kitchen
--   appliance at once, or answer somebody who waits
-- * in a battle: card with the score and three lines to choose from
-- * next to the pit: two CHEER buttons. Everywhere else only a button while somebody waits for a rival.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Plan = require(Shared:WaitForChild("RoastPlan"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Retinue = require(Shared:WaitForChild("Retinue"))
local Inventory = require(script.Parent.Inventory)
local MiniGameHud = require(script.Parent.MiniGameHud)
local RoastShow = require(script.Parent.RoastShow)
local Theme = require(script.Parent.Theme)
local Waypoint = require(script.Parent.Waypoint)

local Roast = {}

local C = Config.Roast
local player = Players.LocalPlayer
local ORANGE, GREEN, GOLD, GREY = Color3.fromRGB(255, 140, 50), Color3.fromRGB(90, 230, 110), Color3.fromRGB(255, 210, 63), Color3.fromRGB(190, 195, 215)
local BLUE, RED = Color3.fromRGB(50, 140, 240), Color3.fromRGB(225, 65, 80)
local LINE_H, HINT_H, WIDTH = 46, 26, 470
local BEAM_SECONDS = 60

local ctx: any
local state: Configuration
local card: any
local join: any
local waypoint: any
local beamUntil = 0
local lastPhase = "Idle"

local lines: Frame
local hint: TextLabel
local lineButtons: { TextButton } = {}
local cheer: Frame
local cheerButtons: { [string]: TextButton } = {}

local panel: any
local chosen: string? = nil
local cards: { [string]: TextButton } = {}
local listKey = ""
local grid: Frame
local empty: TextLabel
local picture: Frame
local pictureOf: string? = nil
local nameLabel: TextLabel
local statusLabel: TextLabel
local rivalButton: TextButton
local npcButton: TextButton

local function get(name: string, default: any): any
	local v = state and state:GetAttribute(name)
	return if v == nil then default else v
end

local function mySide(): string?
	return if get("Phase", "Idle") == "Idle" then nil elseif get("AId", 0) == player.UserId then "A" elseif get("BId", 0) == player.UserId then "B" else nil
end

-- the name of the influencer (or appliance) of a side
local function fighterName(side: string): string
	local text = tostring(get(side, ""))
	local rival = Plan.RivalById[string.match(text, "^npc:(.+)$") or ""]
	local entry = if rival then nil else Retinue.Decode(text, 1)[1]
	return if rival then rival.Name elseif entry then Config.Influencers[entry.Id].Name else "?"
end

local function topicText(id: string): string
	local t = Plan.TopicById[id]
	return if t then `{t.Emoji} {t.Name}` else "?"
end

----------------------------------------------------------------------
-- Panel
----------------------------------------------------------------------
local refresh: () -> ()

local function ask(action: string)
	if not chosen then
		Theme.PlaySound("Error", 0.3)
		return
	end
	ctx.Fire("Roast", action, chosen)
	beamUntil = os.clock() + BEAM_SECONDS -- refused because of a car: the beam shows the way
	panel:Close()
end

local function buildCards(list: { any })
	for _, c in grid:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	table.clear(cards)
	for i, rec in list do
		local b = Theme.Button({
			Name = "Pick_" .. rec.Uid,
			Text = "",
			Color = Theme.Colors.Card,
			Radius = 14,
			LayoutOrder = i,
			Parent = grid,
			Callback = function()
				chosen = rec.Uid
				refresh()
			end,
		})
		local av = Theme.Avatar(b, rec.Id, UDim2.fromOffset(66, 77), rec.Mutation)
		av.AnchorPoint = Vector2.new(0.5, 0)
		av.Position = UDim2.new(0.5, 0, 0, 7)
		Theme.Label({
			Text = Config.Influencers[rec.Id].Name,
			TextSize = 14,
			TextWrapped = false,
			TextTruncate = Enum.TextTruncate.AtEnd,
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, 4, 1, -5),
			Size = UDim2.new(1, -8, 0, 20),
			Parent = b,
		})
		cards[rec.Uid] = b
	end
end

function refresh()
	if not panel.IsOpen or not ctx.Snapshot then
		return
	end
	local list, uids, byUid = {}, {}, {}
	for _, e in Inventory.GetSorted(ctx.Snapshot) do
		if not e.away and Config.Influencers[e.record.Id] then
			table.insert(list, e.record)
			table.insert(uids, e.record.Uid)
			byUid[e.record.Uid] = e.record
		end
	end
	local key = table.concat(uids, ",")
	if key ~= listKey then
		listKey = key
		buildCards(list)
	end
	if not chosen or not byUid[chosen] then -- nobody yet, or sold, stolen or on vacation meanwhile
		chosen = uids[1]
	end
	local rec = if chosen then byUid[chosen] else nil
	empty.Visible = rec == nil
	nameLabel.Text = if rec then Config.Influencers[rec.Id].Name else "Who will talk?"
	local shown = if rec then `{rec.Id}|{rec.Mutation}` else nil
	if shown ~= pictureOf then
		pictureOf = shown
		picture:ClearAllChildren()
		if rec then
			Theme.Avatar(picture, rec.Id, UDim2.fromScale(1, 1), rec.Mutation)
		end
	end
	for uid, b in cards do
		Theme.SetButtonColor(b, if uid == chosen then Theme.Colors.Orange else Theme.Colors.Card)
	end

	local phase = get("Phase", "Idle")
	local answer = phase == "Wait" and get("AId", 0) ~= player.UserId
	local free = phase == "Idle" and get("ReadyAt", 0) <= Theme.Now()
	rivalButton.Text = if answer then `ROAST {string.upper(tostring(get("AName", "")))}!` else "FIND A RIVAL"
	Theme.SetButtonColor(rivalButton, if rec and (answer or free) then Theme.Colors.Green else Theme.Colors.Grey)
	npcButton.Visible = not answer
	Theme.SetButtonColor(npcButton, if rec and free then Theme.Colors.Orange else Theme.Colors.Grey)
	statusLabel.Text = if answer
		then `They send {fighterName("A")}. {math.max(0, math.ceil(get("EndsAt", 0) - Theme.Now()))} s left to answer!`
		elseif phase == "Wait" then "You are waiting for a rival!"
		elseif phase ~= "Idle" then "A battle is on. Come and cheer!"
		elseif not free then "The ducks sweep the stage..."
		else `Nobody comes in {C.WaitSeconds} s? A toaster will!`
end

local function buildPanel()
	panel = Theme.Panel(ctx.Gui, { Title = "🔥 ROAST BATTLE", Color = Theme.Colors.Orange, Width = 900, Height = 600 })
	ctx.RegisterPanel("Roast", panel)

	local left = Theme.new("Frame", { Name = "Fighter", BackgroundColor3 = Theme.Colors.Card, Size = UDim2.new(0.42, -8, 1, 0), Parent = panel.Content })
	Theme.Corner(left, 18)
	Theme.Stroke(left, Theme.Colors.Dark, 3)
	Theme.Gradient(left, Theme.Colors.CardLight, Theme.Colors.Bg, 90)
	nameLabel = Theme.Label({ Name = "Who", Text = "", TextSize = 25, TextColor3 = GOLD, TextStrokeTransparency = 0, Position = UDim2.fromOffset(10, 8), Size = UDim2.new(1, -20, 0, 34), Parent = left })
	picture = Theme.new("Frame", { Name = "Picture", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 46), Size = UDim2.fromOffset(100, 117), Parent = left })
	Theme.Label({
		Name = "Rules",
		Text = "Pick the line that hurts the most: everybody has one sore topic, and the crowd wants to hear something too. The last round counts double!\nNothing to lose. They stay safe in your base.",
		TextSize = 16,
		TextColor3 = Theme.Colors.SubText,
		Position = UDim2.fromOffset(12, 168),
		Size = UDim2.new(1, -24, 1, -168 - 172),
		Parent = left,
	})
	statusLabel = Theme.Label({ Name = "Status", Text = "", TextSize = 16, TextColor3 = GOLD, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 10, 1, -132), Size = UDim2.new(1, -20, 0, 36), Parent = left })
	rivalButton = Theme.Button({
		Name = "Rival",
		Text = "",
		Color = Theme.Colors.Green,
		TextSize = 23,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -72),
		Size = UDim2.new(1, -24, 0, 54),
		Parent = left,
		Callback = function()
			local phase = get("Phase", "Idle")
			if phase == "Wait" and get("AId", 0) ~= player.UserId then
				ask("Answer")
			elseif phase == "Idle" then
				ask("Open")
			else
				Theme.PlaySound("Error", 0.3)
			end
		end,
	})
	npcButton = Theme.Button({
		Name = "Npc",
		Text = "ROAST A TOASTER NOW",
		Color = Theme.Colors.Orange,
		TextSize = 21,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -12),
		Size = UDim2.new(1, -24, 0, 52),
		Parent = left,
		Callback = function()
			if get("Phase", "Idle") == "Idle" then
				ask("Npc")
			else
				Theme.PlaySound("Error", 0.3)
			end
		end,
	})

	local right = Theme.new("Frame", { Name = "People", BackgroundTransparency = 1, Position = UDim2.new(0.42, 4, 0, 0), Size = UDim2.new(0.58, -4, 1, 0), Parent = panel.Content })
	local scroller = Theme.Scroller(right)
	grid = Theme.new("Frame", { Name = "Grid", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Parent = scroller })
	Theme.new("UIGridLayout", { CellSize = UDim2.new(0.25, -9, 0, 114), CellPadding = UDim2.fromOffset(9, 9), SortOrder = Enum.SortOrder.LayoutOrder, Parent = grid })
	empty = Theme.Label({ Name = "Empty", Text = "You need an influencer.\nOpen a crate first!", TextSize = 24, Position = UDim2.fromScale(0.05, 0.4), Size = UDim2.fromScale(0.9, 0.25), Visible = false, Parent = right })

	table.insert(panel.OnOpen, refresh)
	ctx.SnapshotChanged:Connect(refresh)
end

----------------------------------------------------------------------
-- At the bottom: lines of a fighter, cheering of the crowd
----------------------------------------------------------------------
local function bottomFrame(name: string, height: number): Frame
	local f = Theme.new("Frame", { Name = name, BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1), Size = UDim2.fromOffset(WIDTH, height), Visible = false, Parent = ctx.Gui })
	Theme.CustomScale(f, function(sc, vp)
		sc.Scale = math.min(Theme.HudBaseScale(), vp.X * 0.52 / WIDTH, vp.Y * 0.36 / height)
		f.Position = UDim2.new(0.5, 0, 1, -(Theme.ActionTop() + 6 + Theme.PillHeight()))
	end)
	return f
end

local function buildBottom()
	lines = bottomFrame("RoastLines", HINT_H + 4 + C.Choices * LINE_H)
	hint = Theme.Label({ Name = "Hint", Text = "", TextSize = 17, TextColor3 = GOLD, TextStrokeTransparency = 0, TextWrapped = false, Size = UDim2.new(1, 0, 0, HINT_H), Parent = lines })
	for i = 1, C.Choices do
		lineButtons[i] = Theme.Button({
			Name = "Line" .. i,
			Text = "",
			Color = Theme.Colors.Grey,
			TextSize = 18,
			Position = UDim2.fromOffset(0, HINT_H + 4 + (i - 1) * LINE_H),
			Size = UDim2.new(1, 0, 0, LINE_H - 5),
			Parent = lines,
			Callback = function()
				if player:GetAttribute("RoastPick") == nil then
					ctx.Fire("Roast", "Pick", i)
				end
			end,
		})
	end
	cheer = bottomFrame("RoastCheer", 50)
	for i, side in Plan.Sides do
		cheerButtons[side] = Theme.Button({
			Name = "Cheer" .. side,
			Text = "",
			Color = if side == "A" then BLUE else RED,
			TextSize = 18,
			Position = UDim2.new((i - 1) / 2, 3, 0, 0),
			Size = UDim2.new(0.5, -6, 1, 0),
			Parent = cheer,
			Callback = function()
				ctx.Fire("Roast", "Cheer", side)
				Theme.PlaySound("Notify", 0.5, 1.2)
			end,
		})
	end
	player:GetAttributeChangedSignal("AuraFarming"):Connect(Theme.RefreshScales)
end

-- topics my influencer has already used: the server keeps the list, I remember what I heard
local heard: { [string]: boolean } = {}
local heardSeed = -1

local function showLines(side: string?)
	local hand = string.split(tostring(player:GetAttribute("RoastHand") or ""), ",")
	local on = side ~= nil and get("Phase", "") == "Pick" and #hand == C.Choices
	if on and side then
		local seed = get("Seed", 0)
		if seed ~= heardSeed then
			heardSeed = seed
			table.clear(heard)
		end
		local rival = Plan.Other(side)
		local two = string.split(tostring(get(rival .. "Hint", "")), ",")
		hint.Text = `{fighterName(rival)} hates {topicText(two[1])} or {topicText(two[2] or "")}`
		local pick = player:GetAttribute("RoastPick")
		local wish = get("Wish", "")
		for i, b in lineButtons do
			local line = Plan.Lines[tonumber(hand[i]) or 0]
			local topic = line and Plan.TopicById[line.Topic]
			if line and topic then
				b.Text = `{topic.Emoji} {line.Text}{if topic.Id == wish then " ⭐" elseif heard[topic.Id] then " (again)" else ""}`
				Theme.SetButtonColor(b, if pick == nil then topic.Color elseif pick == i then Theme.Colors.Green else Theme.Colors.Grey)
			end
		end
	end
	if side and (get("Phase", "") == "SayA" or get("Phase", "") == "SayB") then
		local line = Plan.Lines[get(side .. "Line", 0)]
		if line and get("Seed", 0) == heardSeed then
			heard[line.Topic] = true
		end
	end
	lines.Visible = on
	return on
end

local function showCheer(side: string?): boolean
	local phase = get("Phase", "Idle")
	local on = side == nil
		and player:GetAttribute("AtRoast") == true
		and (phase == "Pick" or phase == "SayA" or phase == "SayB")
		and player:GetAttribute("RoastCheered") ~= `{get("Seed", 0)}:{get("Round", 0)}`
	if on then
		for s, b in cheerButtons do
			b.Text = `👏 {fighterName(s)}`
		end
	end
	cheer.Visible = on
	return on
end

----------------------------------------------------------------------
-- HUD
----------------------------------------------------------------------
local function showCard(side: string?, now: number)
	local phase = get("Phase", "Idle")
	local left = math.max(0, get("EndsAt", 0) - now)
	if phase == "Idle" or (not side and player:GetAttribute("AtRoast") ~= true) then
		card.Hide()
		return
	elseif phase == "Wait" then
		if side then
			card.Show({ Title = `RIVAL? {math.ceil(left)}`, Text = "Nobody comes? Then the kitchen will!", Color = ORANGE, Left = left / C.WaitSeconds })
		else
			card.Hide()
		end
		return
	end
	local score = `{get("AScore", 0)} : {get("BScore", 0)}`
	if phase == "Intro" then
		card.Show({ Title = "ROAST BATTLE", Text = `{fighterName("A")} vs {fighterName("B")}`, Color = ORANGE })
	elseif phase == "Pick" then
		local double = get("Round", 1) == C.Rounds
		local text = if side and player:GetAttribute("RoastPick") then "Good one! Waiting for the rival..." else `The crowd wants {topicText(get("Wish", ""))}`
		card.Show({ Title = if double then score .. "  DOUBLE!" else score, Text = text, Color = if double then GOLD else ORANGE, Left = left / C.PickSeconds })
	elseif phase == "Score" then
		local crowd = get("Crowd", nil)
		card.Show({ Title = score, Text = if crowd then `The crowd gives +{C.CrowdPoints} to {fighterName(crowd)}` else `Round {get("Round", 1)} of {C.Rounds}`, Color = GOLD })
	elseif phase == "End" then
		local winner = get("Winner", "Draw")
		local verdict = if winner == "Draw" then Plan.Verdicts.Draw elseif side == winner then Plan.Verdicts.Win elseif side then Plan.Verdicts.Lose else { Title = "WE HAVE A WINNER!", Text = `{get(winner .. "Name", "")} takes it {score}` }
		local text = verdict.Text
		local quit = get("Quit", nil)
		if quit then
			text = `{quit} left the stage`
		elseif side and now - get("StartAt", 0) > 3 then
			text = `{score}. Sore spot: {topicText(get(Plan.Other(side) .. "Sore", ""))}`
		end
		card.Show({ Title = verdict.Title, Text = text, Color = if side and winner ~= side and winner ~= "Draw" then GREY else GREEN })
	else
		local who = if phase == "SayA" then "A" else "B"
		card.Show({ Title = score, Text = `{fighterName(who)} talks!`, Color = if who == "A" then BLUE else RED })
	end
end

local function hud()
	local now = Theme.Now()
	local phase = get("Phase", "Idle")
	local side = mySide()
	if phase ~= lastPhase then
		if phase == "End" and side and get("Winner", nil) == side and (ctx.Juice == nil or ctx.Juice.GetQuality() > 0) then
			ctx.Effects.Confetti(50)
		end
		if phase == "Pick" and side then
			Theme.PlaySound("Notify", 0.4)
		end
		lastPhase = phase
	end
	showCard(side, now)
	local talking, cheering = showLines(side), showCheer(side)
	player:SetAttribute("RoastHud", if talking then lines.Size.Y.Offset + 8 elseif cheering then 58 else nil)

	join.Set(if phase == "Wait" and not side and not player:GetAttribute("InRoast") and not ctx.IsNewcomer() then `🔥 ROAST {get("AName", "")}!` else nil)
	if player:GetAttribute("AtRoast") then
		beamUntil = 0
	end
	waypoint:SetTarget(if os.clock() < beamUntil then Plan.ManagerSpot("A") + Vector3.new(0, 4, 0) else nil, "🔥 ROAST PIT")
	if panel.IsOpen then
		refresh()
	end
end

local function sideOf(side: string): any
	return { Picture = state:GetAttribute(side), Line = get(side .. "Line", 0), Gain = get(side .. "Gain", 0), Kind = get(side .. "Kind", "Ok") }
end

function Roast.Init(c: any)
	ctx = c
	if not C.Enabled then
		return
	end
	buildPanel()
	buildBottom()
	RoastShow.Init()
	waypoint = Waypoint.new(ORANGE)
	card = MiniGameHud.Card(ctx, "RoastCard")
	join = MiniGameHud.Join(ctx, "RoastJoin", ORANGE, 1992, function()
		ctx.OpenPanel("Roast")
	end)
	task.spawn(function()
		state = ReplicatedStorage:WaitForChild("RoastState") :: Configuration
		Remotes.Event("Roast").OnClientEvent:Connect(function(what: any)
			if what == "Open" then
				ctx.OpenPanel("Roast")
			end
		end)
		RunService.RenderStepped:Connect(function()
			RoastShow.Update(Theme.Now(), {
				Phase = get("Phase", "Idle"),
				StartAt = get("StartAt", 0),
				Seed = get("Seed", 0),
				Round = get("Round", 0),
				Winner = get("Winner", nil),
				A = sideOf("A"),
				B = sideOf("B"),
			})
		end)
		while true do
			hud()
			task.wait(0.15)
		end
	end)
end

return Roast
