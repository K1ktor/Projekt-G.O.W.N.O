-- Stats panel: lifetime numbers from the snapshot with a joke under each one (rows and texts: Shared/PlayerStats).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local PlayerStats = require(Shared:WaitForChild("PlayerStats"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Theme = require(script.Parent.Theme)

local Stats = {}

local ACCENT = Color3.fromRGB(255, 140, 90)
local GROUP_COLORS = { Color3.fromRGB(120, 220, 255), Color3.fromRGB(255, 170, 120) }
local VALUE_W = 170
local FETCH_EVERY = 5 -- s, at most one own snapshot request per this time

local ctx: any
local panel: any
local rows: { { Def: PlayerStats.Def, Value: TextLabel, Joke: TextLabel } } = {}
local lastFetch = -math.huge

local function buildRow(parent: Instance, def: any, color: Color3, order: number)
	local row = Theme.new("Frame", {
		Name = def.Id,
		BackgroundColor3 = Theme.Colors.Card,
		Size = UDim2.new(1, 0, 0, 78),
		LayoutOrder = order,
		Parent = parent,
	})
	Theme.Corner(row, 14)
	Theme.Stroke(row, Theme.Colors.Dark, 3)
	Theme.Label({
		Text = def.Emoji,
		TextSize = 36,
		Position = UDim2.fromOffset(10, 9),
		Size = UDim2.fromOffset(60, 60),
		Parent = row,
	})
	Theme.Label({
		Text = def.Name,
		TextSize = 23,
		TextStrokeTransparency = 0,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(80, 10),
		Size = UDim2.new(1, -(80 + VALUE_W + 24), 0, 28),
		Parent = row,
	})
	local joke = Theme.Label({
		Text = "",
		TextSize = 18,
		Font = Theme.FontBody,
		TextColor3 = Theme.Colors.SubText,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(80, 42),
		Size = UDim2.new(1, -(80 + VALUE_W + 24), 0, 24),
		Parent = row,
	})
	local value = Theme.Label({
		Text = "0",
		TextSize = 28,
		TextStrokeTransparency = 0,
		TextColor3 = color,
		TextWrapped = false,
		TextXAlignment = Enum.TextXAlignment.Right,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -14, 0.5, 0),
		Size = UDim2.fromOffset(VALUE_W, 40),
		Parent = row,
	})
	table.insert(rows, { Def = def, Value = value, Joke = joke })
end

local function refresh(snapshot: any)
	if type(snapshot) ~= "table" then
		return
	end
	for _, row in rows do
		local n = PlayerStats.Read(snapshot, row.Def)
		row.Value.Text = PlayerStats.Format(row.Def, n)
		row.Joke.Text = PlayerStats.Joke(row.Def, n)
	end
end

-- The silly counters don't push by themselves, so a player without income would see old numbers.
local function fetch()
	if os.clock() - lastFetch < FETCH_EVERY then
		return
	end
	lastFetch = os.clock()
	task.spawn(function()
		local ok, snapshot = pcall(function()
			return Remotes.Function("GetSnapshot"):InvokeServer()
		end)
		if ok then
			refresh(snapshot)
		end
	end)
end

function Stats.Init(c: any)
	ctx = c
	panel = Theme.Panel(ctx.Gui, { Title = "📊 YOUR STATS", Color = ACCENT, Width = 760, Height = 600 })
	ctx.RegisterPanel("Stats", panel)

	local scroller = Theme.Scroller(panel.Content)
	Theme.List(scroller, 10)
	Theme.Label({
		Text = "Nobody asked for these numbers. We counted anyway.",
		TextSize = 19,
		Font = Theme.FontBody,
		TextColor3 = Theme.Colors.SubText,
		Size = UDim2.new(1, 0, 0, 26),
		LayoutOrder = 0,
		Parent = scroller,
	})

	local order = 0
	for i, group in PlayerStats.Groups do
		local color = GROUP_COLORS[i] or Theme.Colors.White
		order += 1
		Theme.Label({
			Text = group.Title,
			TextSize = 26,
			TextStrokeTransparency = 0,
			TextColor3 = color,
			TextXAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, 0, 0, 34),
			LayoutOrder = order,
			Parent = scroller,
		})
		for _, def in group.Rows do
			order += 1
			buildRow(scroller, def, color, order)
		end
	end

	table.insert(panel.OnOpen, function()
		refresh(ctx.Snapshot)
		fetch()
	end)
	ctx.SnapshotChanged:Connect(function(snapshot)
		if panel.IsOpen then
			refresh(snapshot)
		end
	end)
end

return Stats
