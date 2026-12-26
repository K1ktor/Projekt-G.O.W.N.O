-- Aquarium: panel "Aquarium" (Menu -> Aquarium): who swims in the tank of your base. Top = the places with name and
-- habit, bottom = everything in the fishing book, a tap moves it in or out. Rules: Shared/Aquarium, server:
-- AquariumService, the tank itself: Aquariums.client. Data: snapshot.Aquarium + snapshot.Fishing.Log.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fishing = require(Shared:WaitForChild("CloudFishing"))
local Plan = require(Shared:WaitForChild("Aquarium"))
local CatchView = require(script.Parent.CatchView)
local Theme = require(script.Parent.Theme)

local Aquarium = {}

local ACCENT = Color3.fromRGB(30, 165, 205)
local PER_PAGE = 12 -- 3D pictures at a time

local ctx: any
local panel: any
local note: TextLabel
local places: Frame
local picks: Frame
local pageText: TextLabel
local arrows: { TextButton } = {}
local page = 1
local drawnPlaces, drawnPicks = "", "" -- what is on screen, so a snapshot doesn't rebuild the same

local function logOf(): any
	local s = ctx.Snapshot
	local f = s and s.Fishing
	return if type(f) == "table" and type(f.Log) == "table" then f.Log else {}
end

local function tankOf(): { any }
	local s = ctx.Snapshot
	return Plan.Clean(if s and type(s.Aquarium) == "table" then s.Aquarium.Fish else nil, logOf())
end

local function line(parent: Instance, props: { [string]: any }): TextLabel
	local all: { [string]: any } = { TextSize = 15, Font = Theme.FontBody, TextStrokeTransparency = 1, Parent = parent }
	for k, v in props do
		all[k] = v
	end
	return Theme.Label(all)
end

local function clear(frame: Frame)
	for _, c in frame:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
end

local function plate(parent: Instance, id: string, height: number)
	local color = Fishing.TierLook[Fishing.ById[id].Tier].Color
	local p = Theme.new("Frame", { Name = "Plate", BackgroundColor3 = Color3.new(1, 1, 1), Position = UDim2.fromOffset(6, 6), Size = UDim2.new(1, -12, 0, height), Parent = parent })
	Theme.Corner(p, 10)
	Theme.Gradient(p, Theme.Lighten(color, 0.35), Theme.Darken(color, 0.25), 90)
	CatchView.Create(p, id)
	return p
end

local function drawPlaces(list: { any }, log: any)
	clear(places)
	local slots, caught = Plan.Slots(log), Plan.Caught(log)
	for i, need in Plan.Needs do
		local fish = list[i]
		local card = Theme.new("Frame", { Name = "Place" .. i, BackgroundColor3 = if fish then Theme.Colors.Card else Theme.Colors.Dark, LayoutOrder = i, Parent = places })
		Theme.Corner(card, 14)
		if not fish then
			Theme.Stroke(card, Theme.Colors.CardLight, 2)
			line(card, {
				Name = "Free", TextColor3 = Theme.Colors.SubText, Position = UDim2.fromOffset(8, 0), Size = UDim2.new(1, -16, 1, 0), TextSize = 16,
				Text = if i <= slots then "Free place.\n\nPick somebody below!" elseif need == 1 then "🔒\n\nCatch anything"
					else ("🔒\n\nCatch %d different things\n(%d/%d)"):format(need, caught, need),
			})
			continue
		end
		local catch = Fishing.ById[fish.Id]
		local kg = tonumber(log[fish.Id].Kg) or 0
		Theme.Stroke(card, Fishing.TierLook[catch.Tier].Color, 3)
		local picture = plate(card, fish.Id, 76)
		if Plan.Giant(fish.Id, kg) then
			line(picture, { Name = "Giant", Text = "👑 GIANT", TextSize = 14, Font = Theme.Font, TextColor3 = Theme.Colors.Yellow, TextStrokeTransparency = 0, Position = UDim2.fromOffset(0, 1), Size = UDim2.new(1, 0, 0, 18), ZIndex = 3 })
		end
		line(card, { Name = "Nick", Text = Plan.Names[fish.Name], TextSize = 17, Font = Theme.Font, Position = UDim2.fromOffset(4, 84), Size = UDim2.new(1, -8, 0, 36) })
		line(card, { Name = "Kind", Text = ("%s, %s kg"):format(catch.Name, tostring(kg)), TextSize = 13, TextColor3 = Fishing.TierLook[catch.Tier].Color, Position = UDim2.fromOffset(4, 120), Size = UDim2.new(1, -8, 0, 30) })
		line(card, { Name = "Habit", Text = Plan.HabitOf(fish.Id).Text, TextSize = 13, TextColor3 = Theme.Colors.SubText, Position = UDim2.fromOffset(4, 151), Size = UDim2.new(1, -8, 0, 46) })
		for n, def in { { "Rename", "NAME", Theme.Colors.Blue }, { "Toggle", "OUT", Theme.Colors.Red } } do
			Theme.Button({
				Name = def[1], Text = def[2], TextSize = 16, Color = def[3], Radius = 10,
				Position = UDim2.new((n - 1) * 0.5, if n == 1 then 6 else 3, 1, -50), Size = UDim2.new(0.5, -9, 0, 44),
				Parent = card,
				Callback = function()
					ctx.Fire("AquariumAction", def[1], fish.Id)
				end,
			})
		end
	end
end

local function drawPicks(ids: { string }, inside: { [string]: boolean })
	clear(picks)
	for i = (page - 1) * PER_PAGE + 1, math.min(#ids, page * PER_PAGE) do
		local id = ids[i]
		local card = Theme.Button({
			Name = "Pick_" .. id, Text = "", Color = if inside[id] then Theme.Colors.Green else Theme.Colors.Card, Radius = 12, LayoutOrder = i, Parent = picks,
			Callback = function()
				ctx.Fire("AquariumAction", "Toggle", id)
			end,
		})
		plate(card, id, 70)
		line(card, { Name = "Title", Text = if inside[id] then "IN THE TANK" else Fishing.ById[id].Name, TextSize = 14, Font = Theme.Font, Position = UDim2.fromOffset(4, 78), Size = UDim2.new(1, -8, 0, 34) })
	end
end

local function refresh(force: boolean?)
	if not panel.IsOpen or not ctx.Snapshot then
		return
	end
	local log = logOf()
	local list, ids = tankOf(), Plan.Sorted(log)
	local pages = math.max(1, math.ceil(#ids / PER_PAGE))
	page = math.clamp(page, 1, pages)
	note.Text = if #ids == 0
		then "Your tank is empty. Stand at the edge of any island, press FISH and pull something out of the clouds!"
		else "The tank stands right inside your gate. Anybody can tap the glass or feed them there."
	pageText.Text = "YOUR CATCHES" .. (if pages > 1 then ("  %d/%d"):format(page, pages) else "")
	for _, b in arrows do
		b.Visible = pages > 1
	end

	local inside = {}
	local a, b = { tostring(Plan.Caught(log)) }, { tostring(page) }
	for _, f in list do
		inside[f.Id] = true
		table.insert(a, `{f.Id}:{f.Name}:{log[f.Id].Kg}`)
	end
	for i = (page - 1) * PER_PAGE + 1, math.min(#ids, page * PER_PAGE) do
		table.insert(b, ids[i] .. (if inside[ids[i]] then "+" else ""))
	end
	local nowPlaces, nowPicks = table.concat(a, "|"), table.concat(b, "|")
	if force or nowPlaces ~= drawnPlaces then
		drawnPlaces = nowPlaces
		drawPlaces(list, log)
	end
	if force or nowPicks ~= drawnPicks then
		drawnPicks = nowPicks
		drawPicks(ids, inside)
	end
end

function Aquarium.Init(c: any)
	ctx = c
	panel = Theme.Panel(ctx.Gui, { Title = "🐠 AQUARIUM", Color = ACCENT, Width = 920, Height = 640 })
	ctx.RegisterPanel("Aquarium", panel)
	local body = Theme.Scroller(panel.Content, { Name = "Body", Size = UDim2.fromScale(1, 1) })
	Theme.List(body, 8)

	local columns = if Theme.IsCompact() then 4 else 6 -- phones need bigger buttons
	local function grid(name: string, cell: number, count: number, order: number): Frame
		local rows = math.ceil(count / columns)
		local height = rows * cell + (rows - 1) * 8 + 6
		local f = Theme.new("Frame", { Name = name, BackgroundTransparency = 1, Size = UDim2.new(1, -12, 0, height), LayoutOrder = order, Parent = body })
		Theme.new("UIGridLayout", {
			CellSize = UDim2.new(1 / columns, -8, 0, cell), CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder,
			HorizontalAlignment = Enum.HorizontalAlignment.Center, Parent = f,
		})
		Theme.Padding(f, 3)
		return f
	end
	note = line(body, { Name = "Note", Text = "", TextSize = 16, TextColor3 = Theme.Colors.SubText, Size = UDim2.new(1, -12, 0, 24), LayoutOrder = 1 })
	places = grid("Places", 252, #Plan.Needs, 2)

	local head = Theme.new("Frame", { Name = "Head", BackgroundTransparency = 1, Size = UDim2.new(1, -12, 0, 40), LayoutOrder = 3, Parent = body })
	pageText = line(head, { Name = "Page", Text = "", TextSize = 22, Font = Theme.Font, Position = UDim2.fromOffset(80, 0), Size = UDim2.new(1, -160, 1, 0) })
	for _, def in { { "<", 0, -1 }, { ">", 1, 1 } } do
		table.insert(arrows, Theme.Button({
			Name = if def[3] < 0 then "Previous" else "Next", Text = def[1], TextSize = 24, Color = Theme.Colors.Blue,
			AnchorPoint = Vector2.new(def[2], 0), Position = UDim2.fromScale(def[2], 0), Size = UDim2.fromOffset(72, 40), Parent = head,
			Callback = function()
				page += def[3]
				refresh()
			end,
		}))
	end
	picks = grid("Picks", 118, PER_PAGE, 4)

	table.insert(panel.OnOpen, function()
		refresh(true)
	end)
	ctx.SnapshotChanged:Connect(function()
		refresh()
	end)
end

return Aquarium
