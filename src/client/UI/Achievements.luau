-- Achievements panel, two tabs: TROPHIES = list of Config.Achievements with progress bars, HIDDEN = UI/HiddenTrophies.
-- Unlocked = snapshot.Achievements[id] (os.time of unlock, AchievementService). Progress is read from the
-- snapshot with the same Stat path / Count rules the server uses.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local HiddenTrophies = require(script.Parent.HiddenTrophies)
local Theme = require(script.Parent.Theme)

local Achievements = {}

local GOLD = Color3.fromRGB(255, 214, 70)

local ctx: any
local panel: any
local summary: TextLabel
local summaryFill: Frame
local rows: { [string]: any } = {}

local function readStat(data: any, path: string, count: boolean?): number
	local v = data
	for key in string.gmatch(path, "[^%.]+") do
		if type(v) ~= "table" then
			return 0
		end
		v = v[key]
	end
	if count then
		if type(v) ~= "table" then
			return 0
		end
		local n = 0
		for _ in v do
			n += 1
		end
		return n
	end
	return if type(v) == "number" and v == v then v else 0
end

local function buildRow(parent: Instance, def: any, order: number)
	local row = Theme.new("Frame", {
		BackgroundColor3 = Theme.Colors.Card,
		Size = UDim2.new(1, 0, 0, 84),
		LayoutOrder = order,
		Parent = parent,
	})
	Theme.Corner(row, 14)
	local stroke = Theme.Stroke(row, Theme.Colors.Dark, 3)

	local badge = Theme.Label({
		Text = "🔒",
		TextSize = 36,
		Position = UDim2.fromOffset(10, 12),
		Size = UDim2.fromOffset(60, 60),
		Parent = row,
	})
	local name = Theme.Label({
		Text = def.Name,
		TextSize = 24,
		TextStrokeTransparency = 0,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(80, 8),
		Size = UDim2.new(1, -250, 0, 30),
		Parent = row,
	})
	Theme.Label({
		Text = def.Desc,
		TextSize = 17,
		Font = Theme.FontBody,
		TextColor3 = Theme.Colors.SubText,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(80, 40),
		Size = UDim2.new(1, -250, 0, 22),
		Parent = row,
	})

	local track = Theme.new("Frame", {
		BackgroundColor3 = Theme.Colors.Dark,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -14, 0, 46),
		Size = UDim2.fromOffset(150, 16),
		Parent = row,
	})
	Theme.Corner(track, 8)
	local fill = Theme.new("Frame", {
		BackgroundColor3 = Theme.Colors.Cyan,
		Size = UDim2.fromScale(0, 1),
		Parent = track,
	})
	Theme.Corner(fill, 8)
	local progress = Theme.Label({
		Text = "",
		TextSize = 18,
		Font = Theme.FontBody,
		TextXAlignment = Enum.TextXAlignment.Right,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -14, 0, 14),
		Size = UDim2.fromOffset(150, 26),
		Parent = row,
	})

	rows[def.Id] = { Row = row, Stroke = stroke, Badge = badge, Name = name, Fill = fill, Progress = progress, Def = def }
end

local function refresh()
	local s = ctx and ctx.Snapshot
	if type(s) ~= "table" or not summary then
		return
	end
	local got = if type(s.Achievements) == "table" then s.Achievements else {}
	local total, done = 0, 0
	for _, def in Config.Achievements.List do
		total += 1
		local r = rows[def.Id]
		local unlockedAt = got[def.Id]
		if r then
			if unlockedAt then
				done += 1
				r.Badge.Text = "🏆"
				r.Row.BackgroundColor3 = Theme.Colors.Card:Lerp(GOLD, 0.18)
				r.Stroke.Color = GOLD
				r.Name.TextColor3 = GOLD
				r.Fill.Size = UDim2.fromScale(1, 1)
				r.Fill.BackgroundColor3 = GOLD
				r.Progress.Text = if type(unlockedAt) == "number" then os.date("✓ %d.%m.%Y", unlockedAt) :: string else "✓ Unlocked"
				r.Progress.TextColor3 = GOLD
			else
				local v = readStat(s, def.Stat, def.Count)
				local pct = math.clamp(v / math.max(def.Min, 1), 0, 1)
				r.Badge.Text = "🔒"
				r.Row.BackgroundColor3 = Theme.Colors.Card
				r.Stroke.Color = Theme.Colors.Dark
				r.Name.TextColor3 = Theme.Colors.White
				r.Fill.Size = UDim2.fromScale(pct, 1)
				r.Fill.BackgroundColor3 = Theme.Colors.Cyan
				r.Progress.Text = Config.FormatNumber(math.min(v, def.Min)) .. " / " .. Config.FormatNumber(def.Min)
				r.Progress.TextColor3 = Theme.Colors.SubText
			end
		end
	end
	summary.Text = string.format("🏆 %d / %d unlocked", done, total)
	summaryFill.Size = UDim2.fromScale(if total > 0 then done / total else 0, 1)
end

function Achievements.Init(c: any)
	ctx = c
	if not Config.Achievements then
		return
	end
	panel = Theme.Panel(ctx.Gui, { Title = "🏆 ACHIEVEMENTS", Color = GOLD, Width = 760, Height = 600 })
	ctx.RegisterPanel("Achievements", panel)

	-- tabs
	local TAB_H = 46
	local tabs: { [string]: { Button: TextButton, Page: ScrollingFrame } } = {}
	local function show(id: string)
		for name, tab in tabs do
			tab.Page.Visible = name == id
			Theme.SetButtonColor(tab.Button, if name ~= id then Theme.Colors.CardLight elseif id == "Hidden" then Theme.Colors.Purple else Theme.Colors.Orange)
		end
	end
	local function addTab(id: string, text: string, x: number, page: ScrollingFrame)
		tabs[id] = {
			Page = page,
			Button = Theme.Button({
				Name = "Tab" .. id,
				Text = text,
				TextSize = 20,
				Position = UDim2.new(x, 6, 0, 2),
				Size = UDim2.new(0.5, -12, 0, TAB_H - 6),
				Parent = panel.Content,
				Callback = function()
					show(id)
				end,
			}),
		}
	end
	local pageProps = { Position = UDim2.fromOffset(0, TAB_H), Size = UDim2.new(1, 0, 1, -TAB_H) }
	local scroller = Theme.Scroller(panel.Content, pageProps)
	addTab("Trophies", "TROPHIES", 0, scroller)
	addTab("Hidden", "HIDDEN", 0.5, HiddenTrophies.Build(panel.Content, pageProps))
	show("Trophies")
	HiddenTrophies.Open = function()
		show("Hidden")
		ctx.OpenPanel("Achievements")
	end

	Theme.List(scroller, 10)

	local head = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 56), LayoutOrder = 0, Parent = scroller })
	summary = Theme.Label({
		Text = "",
		TextSize = 26,
		TextStrokeTransparency = 0,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.new(1, 0, 0, 30),
		Parent = head,
	})
	local track = Theme.new("Frame", {
		BackgroundColor3 = Theme.Colors.Dark,
		Position = UDim2.fromOffset(0, 36),
		Size = UDim2.new(1, 0, 0, 14),
		Parent = head,
	})
	Theme.Corner(track, 7)
	summaryFill = Theme.new("Frame", { BackgroundColor3 = GOLD, Size = UDim2.fromScale(0, 1), Parent = track })
	Theme.Corner(summaryFill, 7)

	for i, def in Config.Achievements.List do
		buildRow(scroller, def, i)
	end

	table.insert(panel.OnOpen, function()
		refresh()
		HiddenTrophies.Refresh()
	end)
	ctx.SnapshotChanged:Connect(function()
		if panel.IsOpen then
			refresh()
			HiddenTrophies.Refresh()
		end
	end)
	refresh()
end

return Achievements
