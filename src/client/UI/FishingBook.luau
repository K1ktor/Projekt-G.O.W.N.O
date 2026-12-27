-- FishingBook: panel "Fishing". One page per island with its five creatures, a page with junk that bites everywhere,
-- and the rod shop. Data: snapshot.Fishing (CloudFishingService); creatures and odds: Shared/CloudFishing.
-- Opens from Menu -> Fishing, from the card after a catch and at Captain Nimbus' hut (FishingHutPrompt).
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Plan = require(Shared:WaitForChild("CloudFishing"))
local Theme = require(script.Parent.Theme)
local CatchView = require(script.Parent.CatchView)

local FishingBook = {}

local C = Config.CloudFishing
local ACCENT = Color3.fromRGB(70, 170, 255)
local HUT_W = 200 -- px, the teleport button
local RODS, ANYWHERE = "rods", "anywhere" -- ids of the two extra tabs
local TIER_NAMES = { Junk = "JUNK", Common = "COMMON", Rare = "RARE", Epic = "EPIC", Legendary = "LEGENDARY", Treasure = "TREASURE", Crate = "CRATE" }

local ctx: any
local panel: any
local head: TextLabel
local note: TextLabel
local body: ScrollingFrame
local tabs: { [string]: TextButton } = {}
local current = "hub"
local drawn = "" -- what is on screen, so a snapshot doesn't rebuild the same page

local function save(): any
	local s = ctx.Snapshot
	return if s and type(s.Fishing) == "table" then s.Fishing else {}
end

local function logOf(): any
	local log = save().Log
	return if type(log) == "table" then log else {}
end

local function clear()
	for _, c in body:GetChildren() do
		if c:IsA("GuiObject") or c:IsA("UIGridLayout") or c:IsA("UIListLayout") then
			c:Destroy()
		end
	end
	body.CanvasPosition = Vector2.zero
end

local function line(parent: Instance, props: { [string]: any }): TextLabel
	local all: { [string]: any } = { TextSize = 16, Font = Theme.FontBody, TextStrokeTransparency = 1, Parent = parent }
	for k, v in props do
		all[k] = v
	end
	return Theme.Label(all)
end

-- "1 in 12"
local function chanceText(chance: number): string
	return "1 in " .. Config.FormatNumber(math.max(1, math.floor(1 / chance + 0.5)))
end

local function catchCard(catch: Plan.Catch, entry: any, chance: number, order: number)
	local look = Plan.TierLook[catch.Tier]
	local found = type(entry) == "table"
	local card = Theme.new("Frame", {
		Name = catch.Id,
		BackgroundColor3 = Theme.Colors.Card,
		LayoutOrder = order,
		Parent = body,
	})
	Theme.Corner(card, 14)
	Theme.Stroke(card, if found then look.Color else Theme.Colors.Dark, 3)
	local plate = Theme.new("Frame", {
		Name = "Plate",
		BackgroundColor3 = Color3.new(1, 1, 1),
		Position = UDim2.fromOffset(8, 8),
		Size = UDim2.new(1, -16, 0, 106),
		Parent = card,
	})
	Theme.Corner(plate, 10)
	Theme.Gradient(plate, Theme.Lighten(look.Color, 0.35), Theme.Darken(look.Color, 0.25), 90)
	CatchView.Create(plate, catch.Id, not found)
	line(card, {
		Name = "Tier", Text = TIER_NAMES[catch.Tier], TextSize = 14, TextColor3 = look.Color,
		Position = UDim2.fromOffset(6, 117), Size = UDim2.new(1, -12, 0, 17),
	})
	line(card, {
		Name = "Title", Text = if found then catch.Name else "???", TextSize = 20, Font = Theme.Font,
		Position = UDim2.fromOffset(6, 134), Size = UDim2.new(1, -12, 0, 42),
	})
	line(card, {
		Name = "Joke", Text = if found then catch.Joke else "Still hiding in the clouds.", TextSize = 14, TextColor3 = Theme.Colors.SubText,
		Position = UDim2.fromOffset(8, 178), Size = UDim2.new(1, -16, 0, 52),
	})
	line(card, {
		Name = "Best", Text = if found then ("x%s   best %s kg"):format(Config.FormatNumber(entry.N), tostring(entry.Kg)) else "", TextSize = 15, TextColor3 = Theme.Colors.Yellow,
		Position = UDim2.fromOffset(6, 232), Size = UDim2.new(1, -12, 0, 18),
	})
	line(card, {
		Name = "Chance", Text = chanceText(chance), TextSize = 14, TextColor3 = Theme.Colors.SubText,
		Position = UDim2.fromOffset(6, 251), Size = UDim2.new(1, -12, 0, 17),
	})
end

local function drawCatches(zone: string, catches: { Plan.Catch })
	local rod = Plan.Rod(save().Rod)
	local chances = {}
	for _, e in Plan.Odds(zone, rod.Luck) do
		chances[e.Catch.Id] = e.Chance
	end
	Theme.new("UIGridLayout", {
		CellSize = UDim2.fromOffset(158, 274),
		CellPadding = UDim2.fromOffset(10, 10),
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = body,
	})
	local log = logOf()
	for i, catch in catches do
		catchCard(catch, log[catch.Id], chances[catch.Id], i)
	end
end

local function drawRods()
	Theme.List(body, 10)
	local _, mine = Plan.Rod(save().Rod)
	local cash = if ctx.Snapshot then tonumber(ctx.Snapshot.Cash) or 0 else 0
	for i, rod in C.Rods do
		local row = Theme.new("Frame", {
			Name = "Rod" .. i,
			BackgroundColor3 = if i == mine then Theme.Colors.CardLight else Theme.Colors.Card,
			Size = UDim2.new(1, 0, 0, 92),
			LayoutOrder = i,
			Parent = body,
		})
		Theme.Corner(row, 14)
		Theme.Stroke(row, if i == mine then Theme.Colors.Yellow else Theme.Colors.Dark, 3)
		-- picture: the rod in its colours
		local plate = Theme.new("Frame", {
			BackgroundColor3 = Theme.Colors.Dark, BackgroundTransparency = 0.5, ClipsDescendants = true,
			Position = UDim2.fromOffset(10, 10), Size = UDim2.fromOffset(72, 72), Parent = row,
		})
		Theme.Corner(plate, 12)
		for _, piece in { { rod.Pole, 0.5, 0.5, 78, 6 }, { rod.Grip, 0.26, 0.74, 26, 11 } } do
			local bar = Theme.new("Frame", {
				BackgroundColor3 = piece[1], AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(piece[2], piece[3]),
				Size = UDim2.fromOffset(piece[4], piece[5]), Rotation = -45, BorderSizePixel = 0, Parent = plate,
			})
			Theme.Corner(bar, 4)
		end
		line(row, {
			Name = "Title", Text = rod.Name, TextSize = 24, Font = Theme.Font, TextXAlignment = Enum.TextXAlignment.Left,
			Position = UDim2.fromOffset(94, 8), Size = UDim2.new(1, -280, 0, 28),
		})
		line(row, {
			Name = "Desc", Text = rod.Desc, TextSize = 16, TextColor3 = Theme.Colors.SubText, TextXAlignment = Enum.TextXAlignment.Left,
			Position = UDim2.fromOffset(94, 37), Size = UDim2.new(1, -280, 0, 20),
		})
		line(row, {
			Name = "Gain",
			Text = if i == 1 then "Free. You get what you pay for."
				else ("+%d%% luck  +%d%% speed  wider green"):format((rod.Luck - 1) * 100 + 0.5, (1 / rod.Wait - 1) * 100 + 0.5),
			TextSize = 16, TextColor3 = Theme.Colors.Yellow, TextXAlignment = Enum.TextXAlignment.Left,
			Position = UDim2.fromOffset(94, 60), Size = UDim2.new(1, -280, 0, 20),
		})
		if i > mine then
			Theme.Button({
				Name = "Buy", Text = Theme.Money(rod.Price), TextSize = 24,
				Color = if cash >= rod.Price then Theme.Colors.Green else Theme.Colors.Grey,
				AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(156, 58),
				Parent = row,
				Callback = function()
					ctx.Fire("FishAction", "BuyRod", i)
				end,
			})
		else
			line(row, {
				Name = "Owned", Text = if i == mine then "YOUR ROD" else "OWNED", TextSize = 20, Font = Theme.Font,
				TextColor3 = if i == mine then Theme.Colors.Yellow else Theme.Colors.SubText,
				AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(156, 30),
			})
		end
	end
end

-- everything a page shows, as one text
local function stamp(): string
	local s = save()
	local out = { current, tostring(s.Rod) }
	if current == RODS then
		table.insert(out, tostring(ctx.Snapshot and ctx.Snapshot.Cash))
		return table.concat(out, ";")
	end
	local page = Plan.PageOf[current]
	local log = logOf()
	for _, c in if page then page.Catches else Plan.Shared do
		local e = log[c.Id]
		table.insert(out, if type(e) == "table" then e.N .. "/" .. e.Kg else "-")
	end
	return table.concat(out, ";")
end

local function refresh(force: boolean?)
	local log = logOf()
	local total = 0
	for _, page in Plan.Pages do
		local n = Plan.Found(log, page)
		total += n
		local tab = tabs[page.Zone]
		tab.Text = ("%s %d/%d"):format(page.Name, n, #page.Catches)
		Theme.SetButtonColor(tab, if page.Zone == current then ACCENT elseif n >= #page.Catches then Theme.Colors.GreenDark else Theme.Colors.CardLight)
	end
	for _, id in { RODS, ANYWHERE } do
		Theme.SetButtonColor(tabs[id], if id == current then ACCENT else Theme.Colors.CardLight)
	end
	panel.Title.Text = ("🎣 FISHING %d/%d"):format(total, Plan.Total)

	local page = Plan.PageOf[current]
	if current == RODS then
		head.Text = "Captain Nimbus' rods"
		note.Text = "Yours forever, also after a rebirth."
	elseif page then
		local zones = workspace:FindFirstChild("Map") and workspace.Map:FindFirstChild("Zones")
		local info = zones and zones:FindFirstChild(current)
		local level = info and tonumber(info:GetAttribute("MinLevel")) or 0
		local crate = Config.Crates[C.PageCrates[current]]
		local paid = type(save().Pages) == "table" and save().Pages[current]
		head.Text = page.Name .. (if level > 0 then "  (Level " .. level .. ")" else "")
		note.Text = if paid then "Page complete! Nothing left to hide here."
			else ("Catch all five: %s for free. Stand at the edge of the island and cast."):format(crate.Name)
	else
		head.Text = "Bites everywhere"
		note.Text = "People drop things. Clouds collect them. Chances shown for Creator Island."
	end

	local now = stamp()
	if not force and now == drawn then
		return
	end
	drawn = now
	clear()
	if current == RODS then
		drawRods()
	else
		drawCatches(if page then current else "hub", if page then page.Catches else Plan.Shared)
	end
end

local function show(id: string)
	current = id
	refresh(true)
end

-- opens on the page of the island you are on, or on the rods
function FishingBook.Open(rods: boolean?)
	local zone = Players.LocalPlayer:GetAttribute("Zone")
	current = if rods then RODS elseif Plan.PageOf[zone] then zone else current
	if panel.IsOpen then
		refresh(true)
	else
		ctx.OpenPanel("Fishing")
	end
end

function FishingBook.Init(c: any)
	ctx = c
	if not C.Enabled then
		return
	end
	panel = Theme.Panel(ctx.Gui, { Title = "🎣 FISHING", Color = ACCENT, Width = 920, Height = 620, ShowCash = true })
	ctx.RegisterPanel("Fishing", panel)

	-- tabs: one scrolling column on the left
	local column = Theme.Scroller(panel.Content, { Name = "Tabs", Size = UDim2.new(0, 214, 1, 0), ScrollBarThickness = 6 })
	Theme.List(column, 8)
	local function tab(id: string, text: string, order: number)
		tabs[id] = Theme.Button({
			Name = id, Text = text, Color = Theme.Colors.CardLight, Size = UDim2.new(1, 0, 0, 46), TextSize = 17, Font = Theme.Font,
			LayoutOrder = order, Parent = column,
			Callback = function()
				show(id)
			end,
		})
	end
	tab(RODS, "RODS", 1)
	for i, page in Plan.Pages do
		tab(page.Zone, page.Name, i + 1)
	end
	tab(ANYWHERE, "Junk & treasure", 100)

	head = line(panel.Content, {
		Name = "Head", Text = "", TextSize = 26, Font = Theme.Font, TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(230, 0), Size = UDim2.new(1, -250 - HUT_W, 0, 30),
	})
	note = line(panel.Content, {
		Name = "Note", Text = "", TextSize = 16, TextColor3 = Theme.Colors.SubText, TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(230, 30), Size = UDim2.new(1, -250 - HUT_W, 0, 38), TextYAlignment = Enum.TextYAlignment.Top,
	})
	-- on every page: nobody has to search the map for the hut
	Theme.Button({
		Name = "GoToHut", Text = "TELEPORT TO HUT", Color = Theme.Colors.Green, TextSize = 21,
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -6, 0, 4), Size = UDim2.fromOffset(HUT_W, 56),
		Parent = panel.Content,
		Callback = function()
			panel:Close() -- the FISH button and the countdown are behind it
			ctx.Fire("GoHome", "Fishing")
		end,
	})
	body = Theme.Scroller(panel.Content, { Name = "Body", Position = UDim2.fromOffset(224, 70), Size = UDim2.new(1, -224, 1, -70) })

	table.insert(panel.OnOpen, function()
		refresh(true)
	end)
	ctx.SnapshotChanged:Connect(function()
		if panel.IsOpen then
			refresh()
		end
	end)
	ProximityPromptService.PromptTriggered:Connect(function(prompt)
		if prompt.Name == "FishingHutPrompt" then
			FishingBook.Open(true)
		end
	end)
end

return FishingBook
