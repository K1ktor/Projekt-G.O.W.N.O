-- Menu: the window behind the HUD's Menu button (key M). Everything in it comes from Shared/MenuList: add a line there.
-- * four coloured groups; what already has a button on the screen is only found by the search
-- * a new player gets a few tiles, the rest arrives with the first Fame levels
-- * a small NEW tag on up to 3 tiles never opened, and one on the HUD's Menu button until the window was looked at
-- Which tiles were seen and opened is kept in the save (Settings.Menu, remote MenuSeen).
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local MenuList = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("MenuList"))
local HUD = require(script.Parent.HUD)
local Keys = require(script.Parent.Keys)
local Theme = require(script.Parent.Theme)

local Menu = {}

local TILE_W, TILE_H, ICON = 94, 100, 62
local GAP = 12 -- between the groups
local HEAD = 40 -- a group's title
local MAX_CELL = 112
local MIN_CELL = 80 -- narrower than this (phones): two tiles in a row everywhere
local FOOTER = 28 -- the line under the groups, only when it says something
local SAVE_AFTER = 1.5 -- seconds: opening the menu and a tile is one message
local WHITE = Color3.new(1, 1, 1)

local ctx: any
local memory: { [string]: number } = {}

local function who(): MenuList.Who
	local s = ctx.Snapshot or {}
	return {
		Learning = ctx.Snapshot == nil or ctx.IsLearning(),
		Level = tonumber(s.Level) or 1,
		Rebirths = tonumber(s.Rebirths) or 0,
		Memory = memory,
	}
end

-- small green sticker, still and quiet (the red badge is for things to claim)
local function newTag(parent: Instance, pos: UDim2): Frame
	local tag: Frame = Theme.new("Frame", {
		Name = "NewTag",
		BackgroundColor3 = Color3.fromRGB(40, 180, 70),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = pos,
		Size = UDim2.fromOffset(42, 20),
		Rotation = -8,
		Visible = false,
		ZIndex = 7,
		Parent = parent,
	})
	Theme.Corner(tag, 8)
	Theme.Stroke(tag, WHITE, 2)
	Theme.Label({ Text = "NEW", Font = Theme.FontTitle, TextSize = 14, TextWrapped = false, Position = UDim2.fromOffset(0, 1), Size = UDim2.fromScale(1, 1), ZIndex = 8, Parent = tag })
	return tag
end

local savePending = false
local function remember(id: string, value: number): boolean
	if (memory[id] or 0) >= value then
		return false
	end
	memory[id] = value
	if not savePending then
		savePending = true
		task.delay(SAVE_AFTER, function()
			savePending = false
			ctx.Fire("MenuSeen", memory)
		end)
	end
	return true
end

function Menu.Init(c: any)
	ctx = c
	local panel = Theme.Panel(ctx.Gui, { Title = "MENU", Color = Theme.Colors.Blue, Width = 1080 })
	ctx.RegisterPanel("Menu", panel)
	local header = panel.Frame:FindFirstChild("Header") :: Frame
	panel.Title.Size = UDim2.new(0, 130, 1, 0)

	local function tile(parent: Instance, e: MenuList.Entry, order: number): TextButton
		-- a key opens the same thing only when it carries the panel's name
		local key = nil
		for _, k in Keys.List do
			if k.Id == e.Id and k.Key then
				key = Keys.Label(e.Id)
			end
		end
		return HUD.IconButton(parent, e.Icon, e.Label, key, order, function()
			ctx.OpenPanel(e.Id)
		end, TILE_W, TILE_H, ICON)
	end

	------------------------------------------------------------------ groups
	local scroller = Theme.Scroller(panel.Content, { Name = "Groups" })
	local row = Theme.new("Frame", {
		Name = "Row",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = scroller,
	})
	local rowList = Theme.List(row, GAP, true, Enum.HorizontalAlignment.Center)
	rowList.VerticalAlignment = Enum.VerticalAlignment.Top
	local tiles: { [string]: TextButton } = {}
	local groups: { [string]: { Card: Frame, Grid: any } } = {}
	for i, g in MenuList.Groups do
		local card = Theme.new("Frame", {
			Name = g.Id,
			BackgroundColor3 = Theme.Darken(g.Color, 0.45),
			LayoutOrder = i,
			Parent = row,
		})
		Theme.Corner(card, 16)
		Theme.Stroke(card, g.Color, 3)
		local name = Theme.Label({ Name = "Title", Text = g.Name, Font = Theme.FontTitle, TextSize = 24, TextWrapped = false, Position = UDim2.fromOffset(0, 5), Size = UDim2.new(1, 0, 0, HEAD - 6), Parent = card })
		Theme.Outline(name, 2)
		local grid = Theme.new("Frame", { Name = "Tiles", BackgroundTransparency = 1, Position = UDim2.fromOffset(0, HEAD), Size = UDim2.new(1, 0, 1, -HEAD), Parent = card })
		Theme.new("UIGridLayout", {
			Name = "Layout",
			CellPadding = UDim2.fromOffset(2, 4),
			SortOrder = Enum.SortOrder.LayoutOrder,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			Parent = grid,
		})
		groups[g.Id] = { Card = card, Grid = grid }
	end

	for i, e in MenuList.List do
		if e.Group and not e.Hud then
			local t = tile(groups[e.Group].Grid, e, i)
			newTag(t, UDim2.new(1, -20, 0, 62))
			HUD.PulseWithBadge(t)
			tiles[e.Id] = t
			ctx.MenuButtons[e.Id] = t
		end
	end

	local footer = Theme.Label({
		Name = "Footer",
		Text = "",
		TextSize = 18,
		TextColor3 = Theme.Colors.SubText,
		TextWrapped = false,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 26),
		Parent = panel.Content,
	})

	------------------------------------------------------------------ header: search + settings
	local settings = MenuList.ById.Settings
	local gear = Theme.Button({
		Text = "⚙️ " .. settings.Label:upper(),
		Color = Theme.Colors.CardLight,
		Size = UDim2.fromOffset(158, 48),
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -74, 0.5, 0),
		TextSize = 20,
		ZIndex = 3,
		Parent = header,
		Callback = function()
			ctx.OpenPanel(settings.Id)
		end,
	})
	gear.Name = settings.Id
	ctx.MenuButtons[settings.Id] = gear

	local search = Theme.new("TextBox", {
		Name = "Search",
		Text = "",
		PlaceholderText = "Search: hats, cars, codes...",
		PlaceholderColor3 = Color3.fromRGB(170, 178, 215),
		ClearTextOnFocus = false,
		BackgroundColor3 = Theme.Ink,
		BackgroundTransparency = 0.35,
		TextColor3 = WHITE,
		Font = Theme.Font,
		TextSize = 20,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 150, 0.5, 0),
		Size = UDim2.new(1, -400, 0, 46),
		ZIndex = 3,
		Parent = header,
	}) :: TextBox
	Theme.Corner(search, 14)
	Theme.new("UIPadding", { PaddingLeft = UDim.new(0, 16), PaddingRight = UDim.new(0, 12), Parent = search })

	local results = Theme.Scroller(panel.Content, { Name = "Results", Size = UDim2.new(1, 0, 1, -FOOTER), Visible = false })
	Theme.new("UIGridLayout", {
		CellSize = UDim2.fromOffset(TILE_W + 16, TILE_H),
		CellPadding = UDim2.fromOffset(6, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Parent = results,
	})
	local resultTiles: { [string]: TextButton }? = nil -- built by the first search

	------------------------------------------------------------------ what is visible right now
	local hudTag = newTag(HUD.MenuButton, UDim2.new(1, -14, 0, 8))

	-- Big groups get a third column, so everything fits without scrolling (up to 9 tiles in a group).
	-- Returns the height of what is inside.
	local function layout(counts: { [string]: number }): number
		local room = panel.Holder.Size.X.Offset - 32 - 22 - 6 -- the window's edges, the scroller's padding, the outlines
		local function fit(most: number): (number, { [string]: number })
			local cards, total, columns = 0, 0, {}
			for id, n in counts do
				columns[id] = if n > 4 then most else 2
				cards += 1
				total += columns[id]
			end
			return math.floor(math.min(MAX_CELL, (room - GAP * (cards - 1) - 8 * cards) / math.max(total, 1) - 2)), columns
		end
		local cell, columns = fit(3)
		if cell < MIN_CELL then
			cell, columns = fit(2)
		end
		local rows = 1
		for id, n in counts do
			rows = math.max(rows, math.ceil(n / columns[id]))
		end
		for id in counts do -- all as tall as the longest
			groups[id].Card.Size = UDim2.fromOffset(columns[id] * (cell + 2) + 8, HEAD + rows * (TILE_H + 4) + 6)
			groups[id].Grid.Layout.CellSize = UDim2.fromOffset(cell, TILE_H)
		end
		return HEAD + rows * (TILE_H + 4) + 6 + 18 -- + the scroller's padding
	end

	local function refresh()
		local me = who()
		if panel.IsOpen and not me.Learning then
			for id in tiles do
				if MenuList.Shows(MenuList.ById[id], me) then
					remember(id, MenuList.SEEN)
				end
			end
		end
		local fresh = MenuList.Fresh(me)
		local unseen, claims = false, 0
		for id, t in tiles do
			t.Visible = MenuList.Shows(MenuList.ById[id], me)
			t:FindFirstChild("NewTag").Visible = fresh[id] == true
			if t.Visible then
				unseen = unseen or not me.Learning and not memory[id]
				local badge = t:FindFirstChild("Badge")
				if badge.Visible then
					claims += tonumber(badge:FindFirstChild("Text").Text) or 1
				end
			end
		end
		local counts: { [string]: number } = {}
		for id, g in groups do
			local n = 0
			for _, t in g.Grid:GetChildren() do
				if t:IsA("TextButton") and t.Visible then
					n += 1
				end
			end
			g.Card.Visible = n > 0
			counts[id] = if n > 0 then n else nil
		end
		local height = layout(counts)
		-- red counter on the HUD's Menu button = the badges inside; without one a NEW tag for tiles never looked at
		local badge = HUD.MenuButton:FindFirstChild("Badge")
		badge.Visible = claims > 0 and not panel.IsOpen
		badge:FindFirstChild("Text").Text = if claims > 9 then "9+" else tostring(claims)
		hudTag.Visible = unseen and claims == 0

		search.Visible = not me.Learning
		local level = MenuList.NextLevel(me)
		footer.Text = if me.Learning
			then "More fun shows up here after your first steps!"
			elseif level then ("More fun shows up here at level %d!"):format(level)
			else ""
		local line = if footer.Text == "" then 0 else FOOTER
		scroller.Size = UDim2.new(1, 0, 1, -line)
		panel:SetHeight(90 + height + line) -- 90 = the header and the edges
	end

	local function doSearch()
		local found = MenuList.Search(search.Text)
		local on = search.Text:find("%S") ~= nil
		scroller.Visible, results.Visible, footer.Visible = not on, on, not on or #found == 0
		if not on then
			refresh()
			return
		end
		if #found == 0 then
			footer.Text = "Nothing like that here. Try one short word!"
		end
		if not resultTiles then
			local built = {}
			for i, e in MenuList.List do
				built[e.Id] = tile(results, e, i)
			end
			resultTiles = built
		end
		for _, t in resultTiles :: any do
			t.Visible = false
		end
		for i, e in found do
			local t = (resultTiles :: any)[e.Id]
			t.LayoutOrder, t.Visible = i, true
		end
	end
	search:GetPropertyChangedSignal("Text"):Connect(doSearch)
	search.FocusLost:Connect(function(enter: boolean)
		local first = MenuList.Search(search.Text)[1]
		if enter and first and panel.IsOpen then
			ctx.OpenPanel(first.Id)
		end
	end)

	------------------------------------------------------------------ opening
	table.insert(panel.OnOpen, function()
		search.Text = ""
		scroller.CanvasPosition = Vector2.zero
		refresh()
		if UserInputService:GetLastInputType().Name:find("Gamepad") then
			GuiService.SelectedObject = tiles.Invite
		end
	end)
	Keys.OnPress("Menu", function()
		ctx.TogglePanel("Menu")
	end)

	-- opened in any way (tile, key, a button in the world) = not new any more
	local openPanel = ctx.OpenPanel
	function ctx.OpenPanel(name: string)
		openPanel(name)
		local p = ctx.Panels[name]
		if tiles[name] and p and p.IsOpen and remember(name, MenuList.OPENED) then
			refresh()
		end
	end

	ctx.SnapshotChanged:Connect(function(s: any)
		for id, v in MenuList.Clean(type(s.Settings) == "table" and s.Settings.Menu) or {} do
			memory[id] = math.max(memory[id] or 0, v)
		end
		refresh()
	end)
	-- badges are switched by other modules
	task.spawn(function()
		while true do
			task.wait(0.5)
			if results.Visible == false then
				refresh()
			end
		end
	end)
end

return Menu
