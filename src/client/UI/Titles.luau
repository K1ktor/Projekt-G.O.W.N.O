-- Titles: the window (Menu -> Titles) where a silly title for over the head is picked. List and looks: Shared/Titles,
-- server: TitleService. Top = the name tag as everybody else sees it, below = Battle Pass titles the player owns and all
-- silly ones: owned first (rarest on top), then the ones closest to being earned, with the progress.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BattlePass = require(Shared:WaitForChild("BattlePass"))
local Config = require(Shared:WaitForChild("Config"))
local Plan = require(Shared:WaitForChild("Titles"))
local PlayerStats = require(Shared:WaitForChild("PlayerStats"))
local Theme = require(script.Parent.Theme)

local Titles = {}

local ACCENT = Color3.fromRGB(235, 110, 70)
local ROW_H, SIDE_W = 74, 168
local me = Players.LocalPlayer

type Row = {
	Id: string, Def: Plan.Def?, Tier: number, Frame: Frame, Stroke: UIStroke, Name: TextLabel, New: TextLabel,
	Button: TextButton, Bar: Frame, Fill: Frame, Count: TextLabel,
}

local ctx: any
local panel: any
local rows: { Row } = {}
local preview: TextLabel
local level: TextLabel
local summary: TextLabel
local off: TextButton
local shown: string? = nil -- title on the preview
local shine: Tween? = nil
local seenUntil: number? = nil -- titles earned later than this are NEW

local function owns(id: string): boolean
	return Plan.Owns(ctx.Snapshot, id) or Plan.OwnsPass(ctx.Snapshot, id)
end

-- numbers of the save have different units (minutes, meters...): borrow the format of the Stats page
local FORMATS: { [string]: any } = {}
for _, group in PlayerStats.Groups do
	for _, def in group.Rows do
		FORMATS[def.Path] = def
	end
end
local function amount(def: Plan.Def, n: number): string
	local format = FORMATS[def.Path]
	return if format then PlayerStats.Format(format, n) else Config.FormatNumber(n)
end

local function wear(id: string?)
	ctx.Fire("TitleAction", "Wear", id)
end

local function showPreview(worn: string?)
	local s = ctx.Snapshot
	local rebirths = tonumber(s.Rebirths) or 0
	level.Text = (if rebirths > 0 then ("♻️%d · "):format(rebirths) else "") .. ("Lv %d · %s"):format(tonumber(s.Level) or 1, tostring(s.Title or ""))
	level.TextColor3 = if typeof(s.TitleColor) == "Color3" then s.TitleColor else Theme.Colors.White
	off.Visible = worn ~= nil
	if worn == shown and preview.Text ~= "" then
		return
	end
	shown = worn
	if shine then
		shine:Cancel()
		shine = nil
	end
	local look = if worn then Plan.Look(worn) else nil
	Plan.Dress(preview, look or { Name = "NO TITLE", Tier = 1, Colors = { Theme.Colors.SubText } })
	local colors = preview:FindFirstChild("TitleColors")
	if colors and look and look.Tier == 4 then
		local t = TweenService:Create(colors, TweenInfo.new(2.4, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1), { Rotation = 380 })
		t:Play()
		shine = t
	end
end

local function refresh()
	local s = ctx.Snapshot
	if not panel.IsOpen or type(s) ~= "table" then
		return
	end
	local worn = Plan.Worn(s)
	showPreview(worn)
	summary.Text = ("🏷️ %d / %d earned"):format(Plan.Count(s), Plan.Total)
	for _, r in rows do
		local has, on = owns(r.Id), worn == r.Id
		local color = Plan.Tiers[r.Tier].Colors[1]
		r.Frame.BackgroundColor3 = if on then Color3.fromRGB(34, 96, 60) else Theme.Colors.Card
		r.Stroke.Color = if on then Theme.Colors.Green elseif has then color else Theme.Colors.Dark
		r.Name.TextTransparency = if has then 0 else 0.45
		r.Button.Visible, r.Bar.Visible = has, not has
		r.Frame.Visible = has or r.Def ~= nil
		if has then
			r.Button.Text = if on then "TAKE OFF" else "WEAR"
			Theme.SetButtonColor(r.Button, if on then Theme.Colors.Grey else Theme.Colors.Green)
		elseif r.Def then
			local n = math.min(Plan.Progress(s, r.Def), r.Def.Min)
			r.Fill.Size = UDim2.fromScale(n / r.Def.Min, 1)
			r.Count.Text = amount(r.Def, n) .. " / " .. amount(r.Def, r.Def.Min)
		end
		local at = r.Def and has and s.Titles.Owned[r.Id]
		r.New.Visible = type(at) == "number" and seenUntil ~= nil and at > seenUntil
	end
end

-- only when the window opens: rows that jump under the finger are no fun
local function sort()
	local s = ctx.Snapshot
	local worn = Plan.Worn(s)
	for i, r in rows do
		local has = owns(r.Id)
		local order = if r.Id == worn then 0
			elseif has then 1_000 - r.Tier * 200
			else 10_000 - (if r.Def then math.floor(math.min(Plan.Progress(s, r.Def) / r.Def.Min, 1) * 1_000) else 0) * 5
		r.Frame.LayoutOrder = order + i -- the same place = the order of the list
	end
end

local function buildRow(parent: Instance, id: string, def: Plan.Def?, how: string)
	local look = Plan.Look(id) :: Plan.Look
	local frame = Theme.new("Frame", { Name = "Title_" .. id, BackgroundColor3 = Theme.Colors.Card, Size = UDim2.new(1, 0, 0, ROW_H), Parent = parent })
	Theme.Corner(frame, 14)
	local stroke = Theme.Stroke(frame, Theme.Colors.Dark, 3)
	local name = Theme.Label({
		Name = "Name", TextSize = 25, TextWrapped = false, TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(16, 9), Size = UDim2.new(1, -(SIDE_W + 44), 0, 30), Parent = frame,
	})
	Plan.Dress(name, look)
	Theme.Label({
		Name = "How", Text = how, TextSize = 18, Font = Theme.FontBody, TextColor3 = Theme.Colors.SubText, TextWrapped = false,
		TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(16, 41), Size = UDim2.new(1, -(SIDE_W + 44), 0, 24), Parent = frame,
	})
	local new = Theme.Label({
		Name = "New", Text = "NEW!", TextSize = 18, Font = Theme.FontTitle, TextColor3 = Theme.Colors.Yellow, Visible = false, Rotation = -8,
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -(SIDE_W + 18), 0, 2), Size = UDim2.fromOffset(58, 22), Parent = frame,
	})
	local button = Theme.Button({
		Text = "", TextSize = 21, Radius = 12, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 0.5, 0), Size = UDim2.fromOffset(SIDE_W, 48),
		Color = Theme.Colors.Green, Parent = frame, Callback = function()
			wear(if Plan.Worn(ctx.Snapshot) == id then nil else id)
		end,
	} :: any)
	local bar = Theme.new("Frame", {
		Name = "Progress", BackgroundColor3 = Theme.Colors.Dark, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 0.5, 0),
		Size = UDim2.fromOffset(SIDE_W, 30), Parent = frame,
	})
	Theme.Corner(bar, 10)
	local fill = Theme.new("Frame", { BackgroundColor3 = ACCENT, Size = UDim2.fromScale(0, 1), Parent = bar })
	Theme.Corner(fill, 10)
	local count = Theme.Label({ Text = "", TextSize = 18, TextWrapped = false, TextStrokeTransparency = 0, Size = UDim2.fromScale(1, 1), ZIndex = 2, Parent = bar })
	table.insert(rows, { Id = id, Def = def, Tier = look.Tier, Frame = frame, Stroke = stroke, Name = name, New = new, Button = button, Bar = bar, Fill = fill, Count = count })
end

local function build()
	-- the name tag, on a bit of sky
	local card = Theme.new("Frame", { Name = "Preview", BackgroundColor3 = Color3.new(1, 1, 1), Size = UDim2.new(1, 0, 0, 104), Parent = panel.Content })
	Theme.Corner(card, 16)
	Theme.Stroke(card, Theme.Colors.Dark, 3)
	Theme.Gradient(card, Color3.fromRGB(70, 130, 215), Color3.fromRGB(45, 70, 140), 90)
	local function line(y: number, h: number, size: number): TextLabel
		return Theme.Label({
			Text = "", TextSize = size, TextWrapped = false, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, y),
			Size = UDim2.new(1, -380, 0, h), TextStrokeTransparency = 0.3, Parent = card,
		})
	end
	preview = line(8, 36, 30)
	preview.Name = "Worn"
	level = line(45, 24, 19)
	line(70, 26, 20).Text = me.DisplayName
	summary = Theme.Label({
		Text = "", TextSize = 21, TextStrokeTransparency = 0, TextXAlignment = Enum.TextXAlignment.Left, AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 16, 0.5, 0), Size = UDim2.fromOffset(180, 60), Parent = card,
	})
	off = Theme.Button({
		Text = "TAKE OFF", TextSize = 20, Radius = 12, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 0.5, 0), Size = UDim2.fromOffset(150, 48),
		Color = Theme.Colors.Grey, Parent = card, Callback = function()
			wear(nil)
		end,
	} :: any)

	local scroller = Theme.Scroller(panel.Content, { Position = UDim2.fromOffset(0, 112), Size = UDim2.new(1, 0, 1, -112) })
	Theme.List(scroller, 8)
	for _, c in BattlePass.CosmeticList do
		if c.Slot == "Title" then
			buildRow(scroller, c.Id, nil, "From the Battle Pass")
		end
	end
	for _, def in Plan.List do
		buildRow(scroller, def.Id, def, def.How)
	end
end

function Titles.Init(c: any)
	ctx = c
	panel = Theme.Panel(ctx.Gui, { Title = "🏷️ SILLY TITLES", Color = ACCENT, Width = 820, Height = 620 })
	ctx.RegisterPanel("Titles", panel)
	local built = false
	table.insert(panel.OnOpen, function()
		if type(ctx.Snapshot) ~= "table" then
			return
		end
		if not built then
			built = true
			build()
		end
		sort()
		refresh()
		ctx.Fire("TitleAction", "Look")
	end)
	ctx.SnapshotChanged:Connect(function(s: any)
		seenUntil = seenUntil or tonumber(s.ServerTime) or math.floor(Theme.Now())
		if built then
			refresh()
		end
	end)
	panel.Holder:GetPropertyChangedSignal("Visible"):Connect(function()
		if not panel.Holder.Visible and built then
			seenUntil = math.floor(Theme.Now()) -- all of them were on the list
		end
	end)
end

return Titles
