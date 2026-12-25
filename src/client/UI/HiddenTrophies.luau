-- HiddenTrophies: the HIDDEN tab of the Trophies panel (built by UI/Achievements) and the card that drops in when you
-- do one of the silly things of Shared/HiddenTrophies. Server: HiddenTrophyService, snapshot.HiddenTrophies.Found.
-- Cards wait while a crate scene, a photo or the tutorial is on; tap a card = open the list.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Plan = require(Shared:WaitForChild("HiddenTrophies"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Theme = require(script.Parent.Theme)

local HiddenTrophies = {}

local PURPLE = Color3.fromRGB(190, 120, 255)
local GOLD = Color3.fromRGB(255, 214, 70)
local CARD_W, CARD_H = 430, 132
local CARD_SECONDS = 5
local POKES = 10

type Row = { Frame: Frame, Stroke: UIStroke, Emoji: TextLabel, Name: TextLabel, Text: TextLabel, Mark: TextLabel, Pokes: number, Def: Plan.Def }

local ctx: any
local rows: { Row } = {}
local summary: TextLabel
local waiting: { { Def: Plan.Def, Cash: number, Count: number } } = {}
local showing = false

local function foundAt(id: string): any
	local s = ctx.Snapshot
	local save = s and s.HiddenTrophies
	return type(save) == "table" and type(save.Found) == "table" and save.Found[id] or nil
end

----------------------------------------------------------------------
-- The tab
----------------------------------------------------------------------
function HiddenTrophies.Refresh()
	if not summary then
		return
	end
	local count = Plan.Count(ctx.Snapshot and ctx.Snapshot.HiddenTrophies)
	local goal
	for _, m in Config.HiddenTrophies.Milestones do
		local need = m.Count or Plan.Total
		if count < need then
			goal = need
			break
		end
	end
	summary.Text = ("🕵️ %d / %d found"):format(count, Plan.Total) .. (if goal then ("   🎁 free crate at %d"):format(goal) else "   Nothing left to hide!")
	for _, r in rows do
		local at = foundAt(r.Def.Id)
		r.Emoji.Text = if at then r.Def.Emoji else "❓"
		r.Name.Text = if at then r.Def.Name else "? ? ?"
		r.Name.TextColor3 = if at then GOLD else Theme.Colors.White
		r.Text.Text = if at then r.Def.Desc else "“" .. r.Def.Hint .. "”"
		r.Mark.Text = if type(at) == "number" then os.date("✓ %d.%m.%Y", at) :: string else ""
		r.Frame.BackgroundColor3 = if at then Theme.Colors.Card:Lerp(GOLD, 0.18) else Theme.Colors.Card
		r.Stroke.Color = if at then GOLD else Theme.Colors.Dark
	end
end

local function poke(r: Row)
	if foundAt(r.Def.Id) then
		return
	end
	r.Pokes += 1
	Theme.PlaySound("Click", 0.4, 0.8 + r.Pokes * 0.08)
	r.Emoji.Rotation = if r.Pokes % 2 == 0 then 14 else -14
	Theme.Tween(r.Emoji, 0.25, { Rotation = 0 }, Enum.EasingStyle.Back)
	if r.Pokes == POKES then
		r.Pokes = 0
		if not foundAt("poke") then
			ctx.Fire("TrophyPoke")
		end
	end
end

local function buildRow(parent: Instance, def: Plan.Def, order: number)
	local row = Theme.new("TextButton", {
		Name = def.Id,
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = Theme.Colors.Card,
		Size = UDim2.new(1, 0, 0, 78),
		LayoutOrder = order,
		Parent = parent,
	})
	Theme.Corner(row, 14)
	local stroke = Theme.Stroke(row, Theme.Colors.Dark, 3)
	local function label(size: number, y: number, h: number, props: { [string]: any }): TextLabel
		local l = Theme.Label({
			Text = "",
			TextSize = size,
			TextXAlignment = Enum.TextXAlignment.Left,
			Position = UDim2.fromOffset(80, y),
			Size = UDim2.new(1, -94, 0, h),
			Parent = row,
		})
		for k, v in props do
			(l :: any)[k] = v
		end
		return l
	end
	local r: Row = {
		Frame = row,
		Stroke = stroke,
		Emoji = Theme.Label({ Text = "❓", TextSize = 36, Position = UDim2.fromOffset(10, 9), Size = UDim2.fromOffset(60, 60), Parent = row }),
		Name = label(23, 9, 28, { TextStrokeTransparency = 0, Size = UDim2.new(1, -240, 0, 28) }),
		Text = label(17, 41, 24, { Font = Theme.FontBody, TextColor3 = Theme.Colors.SubText }),
		Mark = label(17, 11, 24, {
			Font = Theme.FontBody,
			TextColor3 = GOLD,
			TextXAlignment = Enum.TextXAlignment.Right,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -14, 0, 11),
			Size = UDim2.fromOffset(140, 24),
		}),
		Pokes = 0,
		Def = def,
	}
	row.Activated:Connect(function()
		poke(r)
	end)
	table.insert(rows, r)
end

-- the content of the tab
function HiddenTrophies.Build(parent: Instance, props: { [string]: any }): ScrollingFrame
	local scroller = Theme.Scroller(parent, props)
	Theme.List(scroller, 10)
	summary = Theme.Label({
		Text = "",
		TextSize = 24,
		TextStrokeTransparency = 0,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.new(1, 0, 0, 30),
		LayoutOrder = 0,
		Parent = scroller,
	})
	Theme.Label({
		Text = "Nobody will tell you how. You only get a hint.",
		TextSize = 18,
		Font = Theme.FontBody,
		TextColor3 = Theme.Colors.SubText,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.new(1, 0, 0, 24),
		LayoutOrder = 1,
		Parent = scroller,
	})
	for i, def in Plan.List do
		buildRow(scroller, def, i + 1)
	end
	return scroller
end

----------------------------------------------------------------------
-- The card
----------------------------------------------------------------------
local function busy(): boolean
	local photo = ctx.Panels.Photo
	return ctx.IsNewcomer() or (ctx.IsOpeningCrate ~= nil and ctx.IsOpeningCrate() == true) or (photo ~= nil and photo.IsOpen == true) or not ctx.Gui.Enabled
end

local function showCard(def: Plan.Def, cash: number, count: number)
	local holder = Theme.new("Frame", {
		Name = "HiddenTrophyCard",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.42),
		Size = UDim2.fromOffset(CARD_W, CARD_H),
		BackgroundTransparency = 1,
		ZIndex = 110,
		Parent = ctx.Gui,
	})
	Theme.HudScale(holder, CARD_W + 40, CARD_H * 2.4)
	local card = Theme.new("TextButton", {
		Name = "Card",
		AutoButtonColor = false,
		Text = "",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(46, 26, 92),
		ZIndex = 110,
		Parent = holder,
	})
	Theme.Corner(card, 20)
	Theme.Stroke(card, GOLD, 4)
	local pop = Theme.new("UIScale", { Scale = 0.3, Parent = card })
	local emoji = Theme.Label({
		Text = def.Emoji,
		TextSize = 62,
		Rotation = -25,
		Position = UDim2.fromOffset(12, 20),
		Size = UDim2.fromOffset(92, 92),
		ZIndex = 111,
		Parent = card,
	})
	local function line(text: string, size: number, y: number, h: number, color: Color3, font: Enum.Font?)
		Theme.Label({
			Text = text,
			TextSize = size,
			Font = font or Theme.Font,
			TextColor3 = color,
			TextXAlignment = Enum.TextXAlignment.Left,
			Position = UDim2.fromOffset(112, y),
			Size = UDim2.new(1, -126, 0, h),
			ZIndex = 111,
			Parent = card,
		})
	end
	line(("HIDDEN TROPHY  %d/%d"):format(count, Plan.Total), 16, 10, 20, PURPLE)
	line(def.Name, 27, 30, 32, GOLD)
	line(def.Desc, 15, 63, 36, Theme.Colors.White, Theme.FontBody)
	line(("+$%s   +%d Fame"):format(Config.FormatNumber(cash), Config.HiddenTrophies.Fame), 18, 101, 22, Theme.Colors.Cash)

	Theme.PlaySound("WinRare", 0.6)
	Theme.PlaySound("Coins", 0.5)
	local fx = ctx.Snapshot and type(ctx.Snapshot.Settings) == "table" and ctx.Snapshot.Settings.Effects
	if fx ~= "Off" then
		ctx.Effects.Confetti(if fx == "Low" then 12 else 36, { GOLD, PURPLE, Theme.Colors.Pink, Theme.Colors.Cyan })
	end
	Theme.Tween(pop, 0.4, { Scale = 1 }, Enum.EasingStyle.Back)
	Theme.Tween(emoji, 0.7, { Rotation = 0 }, Enum.EasingStyle.Elastic)

	local open = true
	card.Activated:Connect(function()
		if open then
			open = false
			Theme.PlaySound("Click", 0.4)
			HiddenTrophies.Open()
		end
	end)
	local t0 = os.clock()
	while open and os.clock() - t0 < CARD_SECONDS do
		task.wait(0.1)
	end
	open = false
	Theme.Tween(pop, 0.2, { Scale = 0 }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
	task.wait(0.25)
	holder:Destroy()
end

local function onFound(id: any, cash: any, count: any)
	local def = Plan.ById[id]
	if not def then
		return
	end
	table.insert(waiting, { Def = def, Cash = tonumber(cash) or 0, Count = tonumber(count) or 0 })
	if showing then
		return
	end
	showing = true
	while #waiting > 0 do
		while busy() do
			task.wait(0.5)
		end
		local next = table.remove(waiting, 1) :: any
		local ok, err = pcall(showCard, next.Def, next.Cash, next.Count)
		if not ok then
			warn("[HiddenTrophies] " .. tostring(err))
		end
	end
	showing = false
end

-- set by UI/Achievements: opens the panel on this tab
HiddenTrophies.Open = function() end

function HiddenTrophies.Init(c: any)
	ctx = c
	Remotes.Event("HiddenTrophyFound").OnClientEvent:Connect(onFound)
end

return HiddenTrophies
