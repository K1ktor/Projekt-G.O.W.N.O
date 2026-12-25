-- Concert: what a player does with influencer concerts (server: ConcertService, the show in the world: ConcertShow).
-- * panel "Concert" (desk next to the stage, Menu -> Concert): pick 2-4 influencers, roll a band name, START
-- * at the stage: card with the hype and the buttons ROSE / TOMATO / DANCE
-- * everywhere else: a JOIN button for the first seconds, then a chip
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Emotes = require(Shared:WaitForChild("Emotes"))
local Plan = require(Shared:WaitForChild("ConcertPlan"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local ConcertShow = require(script.Parent.ConcertShow)
local Inventory = require(script.Parent.Inventory)
local Keys = require(script.Parent.Keys)
local MiniGameHud = require(script.Parent.MiniGameHud)
local Vacations = require(Shared:WaitForChild("Vacations"))
local Theme = require(script.Parent.Theme)
local Waypoint = require(script.Parent.Waypoint)

local Concert = {}

local C = Config.Concert
local player = Players.LocalPlayer
local PINK, GREEN, GOLD = Color3.fromRGB(255, 110, 200), Color3.fromRGB(90, 230, 110), Color3.fromRGB(255, 210, 63)
local BIG_BUTTON = 14 -- s the big JOIN button shows, then only the chip is left

local ctx: any
local state: Configuration
local lastPhase = "Idle"
local beam = false

local chip: any
local join: any
local card: any
local waypoint: any
local buttons: Frame
local bound = false
local nextThrow = 0

local panel: any
local band: { string } = {} -- uids in the order of the roles
local seed = math.random(0, Plan.Seeds - 1)
local slots: { { Button: TextButton, Picture: Frame, Name: TextLabel, Shown: string? } } = {}
local cards: { [string]: { Button: TextButton, Role: TextLabel } } = {}
local listKey = ""
local grid: Frame
local empty: TextLabel
local bandLabel: TextLabel
local songLabel: TextLabel
local startButton: TextButton

local function get(name: string, default: any): any
	local v = state and state:GetAttribute(name)
	return if v == nil then default else v
end

----------------------------------------------------------------------
-- Panel
----------------------------------------------------------------------
local function records(): { [string]: any }
	return Vacations.Home(ctx.Snapshot, Theme.Now())
end

-- why START is grey now (nil = go)
local function waiting(): string?
	local now = Theme.Now()
	if get("Phase", "Idle") ~= "Idle" then
		return "STAGE IS BUSY"
	elseif workspace:GetAttribute("BossActive") then
		return "BOSS FIGHT FIRST"
	end
	local stage = get("ReadyAt", 0) - now
	local own = (tonumber(player:GetAttribute("ShowReadyAt")) or 0) - now
	if math.max(stage, own) > 0 then
		return (if own > stage then "BAND NAPS " else "SOUNDCHECK ") .. Theme.Time(math.ceil(math.max(stage, own)))
	elseif #band < C.MinBand then
		return `PICK {C.MinBand - #band} MORE`
	end
	return nil
end

local refresh: () -> ()

local function toggle(uid: string)
	local i = table.find(band, uid)
	if i then
		table.remove(band, i)
		Theme.PlaySound("Swoosh", 0.35, 0.9)
	elseif #band < #Plan.Roles then
		table.insert(band, uid)
		Theme.PlaySound("Swoosh", 0.35, 1.3)
	else
		ctx.Toast("The band is full! Tap somebody to send them home.", Theme.Colors.Orange)
	end
	refresh()
end

local function buildCards(list: { any })
	for _, c in grid:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	table.clear(cards)
	for i, rec in list do
		local inf = Config.Influencers[rec.Id]
		local b = Theme.Button({
			Name = "Pick_" .. rec.Uid,
			Text = "",
			Color = Theme.Colors.Card,
			Radius = 14,
			LayoutOrder = i,
			Parent = grid,
			Callback = function()
				toggle(rec.Uid)
			end,
		})
		local av = Theme.Avatar(b, rec.Id, UDim2.fromOffset(66, 77), rec.Mutation)
		av.AnchorPoint = Vector2.new(0.5, 0)
		av.Position = UDim2.new(0.5, 0, 0, 7)
		Theme.Label({
			Text = inf.Name,
			TextSize = 14,
			TextWrapped = false,
			TextTruncate = Enum.TextTruncate.AtEnd,
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, 4, 1, -5),
			Size = UDim2.new(1, -8, 0, 20),
			Parent = b,
		})
		local role = Theme.Label({ Name = "Role", Text = "", TextSize = 24, Position = UDim2.new(1, -34, 0, 2), Size = UDim2.fromOffset(32, 32), ZIndex = 4, Parent = b })
		cards[rec.Uid] = { Button = b, Role = role }
	end
end

function refresh()
	if not panel.IsOpen or not ctx.Snapshot then
		return
	end
	local owned = records()
	for i = #band, 1, -1 do
		if not owned[band[i]] then -- sold or stolen meanwhile
			table.remove(band, i)
		end
	end
	local list, uids = {}, {}
	for _, e in Inventory.GetSorted(ctx.Snapshot) do
		if not e.away and Config.Influencers[e.record.Id] then
			table.insert(list, e.record)
			table.insert(uids, e.record.Uid)
		end
	end
	local key = table.concat(uids, ",")
	if key ~= listKey then
		listKey = key
		buildCards(list)
	end
	empty.Visible = #list < C.MinBand

	local ids = {}
	for i, role in Plan.Roles do
		local slot, rec = slots[i], owned[band[i]]
		ids[i] = rec and rec.Id
		slot.Name.Text = if rec then Config.Influencers[rec.Id].Name else role.Name
		slot.Name.TextColor3 = if rec then Theme.Colors.White else Theme.Colors.SubText
		local shown = if rec then `{rec.Id}|{rec.Mutation}` else nil
		if shown ~= slot.Shown then
			slot.Shown = shown
			slot.Picture:ClearAllChildren()
			if rec then
				Theme.Avatar(slot.Picture, rec.Id, UDim2.fromScale(1, 1), rec.Mutation)
			end
		end
	end
	for uid, c in cards do
		local i = table.find(band, uid)
		Theme.SetButtonColor(c.Button, if i then Theme.Colors.Pink else Theme.Colors.Card)
		c.Role.Text = if i then Plan.Roles[i].Emoji else ""
	end
	bandLabel.Text = if #band > 0 then Plan.BandName(ids, seed) else "Who is in the band?"
	songLabel.Text = `playing "{Plan.Song(seed)}"`
	local why = waiting()
	startButton.Text = why or "START THE SHOW"
	Theme.SetButtonColor(startButton, if why then Theme.Colors.Grey else Theme.Colors.Green)
end

local function buildPanel()
	panel = Theme.Panel(ctx.Gui, { Title = "🎸 CONCERT", Color = Theme.Colors.Pink, Width = 920, Height = 620 })
	ctx.RegisterPanel("Concert", panel)

	local left = Theme.new("Frame", { Name = "Band", BackgroundColor3 = Theme.Colors.Card, Size = UDim2.new(0.42, -8, 1, 0), Parent = panel.Content })
	Theme.Corner(left, 18)
	Theme.Stroke(left, Theme.Colors.Dark, 3)
	Theme.Gradient(left, Theme.Colors.CardLight, Theme.Colors.Bg, 90)
	bandLabel = Theme.Label({ Name = "BandName", Text = "", TextSize = 27, TextColor3 = GOLD, TextStrokeTransparency = 0, Position = UDim2.fromOffset(10, 8), Size = UDim2.new(1, -20, 0, 60), Parent = left })
	songLabel = Theme.Label({ Name = "Song", Text = "", TextSize = 16, TextColor3 = Theme.Colors.SubText, Position = UDim2.fromOffset(10, 68), Size = UDim2.new(1, -20, 0, 22), Parent = left })
	Theme.Button({
		Name = "Reroll",
		Text = "🎲 NEW NAME",
		Color = Theme.Colors.Purple,
		TextSize = 19,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 96),
		Size = UDim2.fromOffset(190, 42),
		Parent = left,
		Callback = function()
			seed = math.random(0, Plan.Seeds - 1)
			refresh()
		end,
	})
	local places = Theme.new("Frame", { Name = "Places", BackgroundTransparency = 1, Position = UDim2.fromOffset(10, 148), Size = UDim2.new(1, -20, 1, -290), Parent = left })
	for i, role in Plan.Roles do
		local b = Theme.Button({
			Name = "Slot_" .. role.Id,
			Text = "",
			Color = Theme.Colors.BgLight,
			Radius = 14,
			Position = UDim2.new((i - 1) % 2 * 0.5, 4, (i - 1) // 2 * 0.5, 4),
			Size = UDim2.new(0.5, -8, 0.5, -8),
			Parent = places,
			Callback = function()
				if band[i] then
					toggle(band[i])
				end
			end,
		})
		Theme.Label({ Name = "Emoji", Text = role.Emoji, TextSize = 18, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.42, -8, 1, -3), Size = UDim2.fromOffset(22, 22), ZIndex = 4, Parent = b })
		slots[i] = {
			Button = b,
			Picture = Theme.new("Frame", { Name = "Picture", BackgroundTransparency = 1, Position = UDim2.fromOffset(6, 4), Size = UDim2.new(0.42, -8, 1, -8), Parent = b }),
			Name = Theme.Label({ Name = "Who", Text = role.Name, TextSize = 16, Position = UDim2.new(0.42, 0, 0, 4), Size = UDim2.new(0.58, -4, 1, -8), Parent = b }),
			Shown = nil,
		}
	end
	Theme.Label({
		Name = "Info",
		Text = "They stay safe in your base. More hype = more cash and Fame. Dancing, roses and tomatoes all count!",
		TextSize = 15,
		TextColor3 = Theme.Colors.SubText,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 10, 1, -82),
		Size = UDim2.new(1, -20, 0, 54),
		Parent = left,
	})
	startButton = Theme.Button({
		Name = "Start",
		Text = "",
		Color = Theme.Colors.Green,
		TextSize = 25,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -12),
		Size = UDim2.new(1, -24, 0, 60),
		Parent = left,
		Callback = function()
			if waiting() then
				Theme.PlaySound("Error", 0.3)
				return
			end
			ctx.Fire("Concert", "Book", table.clone(band), seed)
			beam = true -- refused because of a car: the beam shows the way
			panel:Close()
		end,
	})

	local right = Theme.new("Frame", { Name = "People", BackgroundTransparency = 1, Position = UDim2.new(0.42, 4, 0, 0), Size = UDim2.new(0.58, -4, 1, 0), Parent = panel.Content })
	local scroller = Theme.Scroller(right)
	grid = Theme.new("Frame", { Name = "Grid", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Parent = scroller })
	Theme.new("UIGridLayout", { CellSize = UDim2.new(0.25, -9, 0, 114), CellPadding = UDim2.fromOffset(9, 9), SortOrder = Enum.SortOrder.LayoutOrder, Parent = grid })
	empty = Theme.Label({ Name = "Empty", Text = "You need at least 2 influencers.\nOpen some crates first!", TextSize = 24, Position = UDim2.fromScale(0.05, 0.4), Size = UDim2.fromScale(0.9, 0.25), Visible = false, Parent = right })

	table.insert(panel.OnOpen, refresh)
	ctx.SnapshotChanged:Connect(refresh)
end

----------------------------------------------------------------------
-- At the stage
----------------------------------------------------------------------
local function throw(kind: string)
	local now = os.clock()
	if now < nextThrow or not buttons.Visible then
		return
	end
	nextThrow = now + C.ThrowGap + 0.05
	ctx.Fire("Concert", "Throw", kind)
end

local function startDance()
	local own = {}
	for _, e in Emotes.List do
		if e.Pose then
			table.insert(own, e.Id)
		end
	end
	ctx.Fire("Emote", own[math.random(1, #own)])
end

local function buildButtons()
	buttons = Theme.new("Frame", { Name = "ConcertButtons", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1), Size = UDim2.fromOffset(420, 54), Visible = false, Parent = ctx.Gui })
	Theme.CustomScale(buttons, function(sc, vp)
		sc.Scale = math.min(Theme.HudBaseScale(), vp.X * 0.5 / 420)
		local aura = if player:GetAttribute("AuraFarming") then 42 else 0 -- its pill sits right above the action row
		buttons.Position = UDim2.new(0.5, 0, 1, -(Theme.ActionTop() + 6 + aura))
	end)
	player:GetAttributeChangedSignal("AuraFarming"):Connect(Theme.RefreshScales)
	for i, def in {
		{ Name = "Rose", Text = "🌹 ROSE" .. Theme.KeyHint(Keys.Label("ThrowRose")), Color = Theme.Colors.Pink, Run = function() throw("Rose") end },
		{ Name = "Dance", Text = "🕺 DANCE", Color = Theme.Colors.Purple, Run = startDance },
		{ Name = "Tomato", Text = "🍅 TOMATO" .. Theme.KeyHint(Keys.Label("ThrowTomato")), Color = Theme.Colors.Red, Run = function() throw("Tomato") end },
	} do
		Theme.Button({ Name = def.Name, Text = def.Text, Color = def.Color, TextSize = 19, Position = UDim2.new((i - 1) / 3, 3, 0, 0), Size = UDim2.new(1 / 3, -6, 1, 0), Parent = buttons, Callback = def.Run })
	end
end

local function showButtons(on: boolean)
	if buttons.Visible == on then
		return
	end
	buttons.Visible = on
	player:SetAttribute("ConcertHud", if on then true else nil) -- Notifications lifts the toasts
	if on and not bound then
		bound = true
		Keys.OnPress("ThrowRose", function() throw("Rose") end)
		Keys.OnPress("ThrowTomato", function() throw("Tomato") end)
	elseif not on and bound then
		bound = false
		Keys.Unbind("ThrowRose")
		Keys.Unbind("ThrowTomato")
	end
end

----------------------------------------------------------------------
-- HUD
----------------------------------------------------------------------
local function goThere()
	beam = true
	ctx.Fire("Concert", "Join")
end

local function hud()
	local now = Theme.Now()
	local phase = get("Phase", "Idle")
	local here = player:GetAttribute("AtConcert") == true
	local hype = get("Hype", 0)
	if phase ~= lastPhase then
		if phase == "End" and here and hype >= C.NewsHype and (ctx.Juice == nil or ctx.Juice.GetQuality() > 0) then
			ctx.Effects.Confetti(50)
		end
		if phase == "Idle" then
			beam = false
		end
		lastPhase = phase
	end
	local name = tostring(get("BandName", ""))
	local percent = math.floor(hype * 100)
	if here and phase == "Intro" then
		card.Show({ Title = name, Text = `presents: "{Plan.Song(get("Seed", 0))}"`, Color = PINK })
	elseif here and phase == "Show" then
		card.Show({ Title = `HYPE {percent}%`, Text = `{name}: dance and throw! {Theme.Time(math.ceil(get("EndsAt", 0) - now))}`, Color = if hype >= C.NewsHype then GOLD else PINK, Left = hype })
	elseif here and phase == "End" then
		local verdict = Plan.Verdict(hype, get("Roses", 0), get("Tomatoes", 0))
		local top = get("TopFan", nil)
		card.Show({ Title = verdict.Title, Text = if top and now - get("StartAt", 0) > 3 then "Biggest fan: " .. top else verdict.Text, Color = GREEN })
	else
		card.Hide()
	end
	showButtons(here and phase == "Show")

	local open = (phase == "Intro" or phase == "Show") and not here and not ctx.IsNewcomer()
	local big = open and now - get("EndsAt", 0) + (if phase == "Intro" then C.IntroSeconds else C.IntroSeconds + C.ShowSeconds) < BIG_BUTTON
	join.Set(if big then "🎸 CONCERT: JOIN!" else nil)
	chip.Set(if open and not big then `🎸 {name} on stage, tap to join` else nil)
	waypoint:SetTarget(if open and beam then Plan.JoinSpot(0.5, 0.5) + Vector3.new(0, 4, 0) else nil, "🎸 CONCERT")
	if panel.IsOpen then
		refresh() -- countdown on START
	end
end

function Concert.Init(c: any)
	ctx = c
	if not C.Enabled then
		return
	end
	buildPanel()
	buildButtons()
	ConcertShow.Init()
	waypoint = Waypoint.new(PINK)
	card = MiniGameHud.Card(ctx, "ConcertCard")
	chip = MiniGameHud.Chip(ctx, "ConcertChip", PINK, 4, goThere)
	join = MiniGameHud.Join(ctx, "ConcertJoin", PINK, 1991, goThere)
	task.spawn(function()
		state = ReplicatedStorage:WaitForChild("ConcertState") :: Configuration
		Remotes.Event("Concert").OnClientEvent:Connect(function(what: any, userId: any, kind: any, target: any)
			if what == "Open" then
				ctx.OpenPanel("Concert")
			elseif what == "Throw" then
				ConcertShow.Throw(userId, kind, target, Theme.Now())
			end
		end)
		RunService.RenderStepped:Connect(function()
			ConcertShow.Update(Theme.Now(), {
				Phase = get("Phase", "Idle"),
				StartAt = get("StartAt", 0),
				Band = get("Band", ""),
				Seed = get("Seed", 0),
				Hype = get("Hype", 0),
			})
		end)
		while true do
			hud()
			task.wait(0.2)
		end
	end)
end

return Concert
