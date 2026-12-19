-- BUILD panel: the tiered base (Shared/BasePlan). 25 pieces x 4 tiers (Wood -> Stone -> Steel -> Neon).
-- Each row shows the piece's current tier, what the next tier gives and its price; the button fires
-- BaseUpgrade(pieceId). The server (PlotService) re-checks every rule. Opened from the HUD "Build"
-- tile, the [B] key, or the BuildTerminal in the player's base (remote OpenBaseBuild).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Theme = require(script.Parent.Theme)

local BaseBuild = {}

local BasePlan = Config.BasePlan
local ACCENT = Color3.fromRGB(255, 176, 60)
local LOCKED = Color3.fromRGB(96, 90, 120)

local ctx: any
local panel: any
local headTitle: TextLabel
local headHint: TextLabel
local tierChips: { { Fill: Frame, Label: TextLabel, Stroke: UIStroke } } = {}
local rows: { [string]: any } = {}

local function money(n: number): string
	return "$" .. Config.FormatNumber(n)
end

local function buildHeader(parent: Instance)
	local head = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 132), LayoutOrder = 0, Parent = parent })
	headTitle = Theme.Label({
		Text = "",
		TextSize = 28,
		TextStrokeTransparency = 0,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.new(1, 0, 0, 34),
		Parent = head,
	})
	local chipRow = Theme.new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 40), Size = UDim2.new(1, 0, 0, 46), Parent = head })
	Theme.new("UIGridLayout", {
		CellSize = UDim2.new(0.25, -8, 1, 0),
		CellPadding = UDim2.fromOffset(8, 0),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = chipRow,
	})
	for t, def in BasePlan.Tiers do
		local chip = Theme.new("Frame", { BackgroundColor3 = Theme.Colors.Dark, LayoutOrder = t, Parent = chipRow })
		Theme.Corner(chip, 10)
		local stroke = Theme.Stroke(chip, def.Color, 2, 0.4)
		local fill = Theme.new("Frame", { BackgroundColor3 = def.Color, BackgroundTransparency = 0.45, Size = UDim2.fromScale(0, 1), Parent = chip })
		Theme.Corner(fill, 10)
		local lbl = Theme.Label({
			Text = "",
			TextSize = 17,
			TextStrokeTransparency = 0.2,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 2,
			Parent = chip,
		})
		tierChips[t] = { Fill = fill, Label = lbl, Stroke = stroke }
	end
	headHint = Theme.Label({
		Text = "",
		TextSize = 15,
		Font = Theme.FontBody,
		TextColor3 = Theme.Colors.SubText,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
		Position = UDim2.fromOffset(0, 92),
		Size = UDim2.new(1, 0, 0, 38),
		Parent = head,
	})
end

local function buildRow(parent: Instance, piece: any, order: number)
	local row = Theme.new("Frame", {
		BackgroundColor3 = Theme.Colors.Card,
		Size = UDim2.new(1, 0, 0, 74),
		LayoutOrder = order,
		Parent = parent,
	})
	Theme.Corner(row, 12)
	local stroke = Theme.Stroke(row, Theme.Colors.Dark, 2)
	Theme.Label({
		Text = piece.Emoji,
		TextSize = 32,
		Position = UDim2.fromOffset(8, 10),
		Size = UDim2.fromOffset(52, 52),
		Parent = row,
	})
	local name = Theme.Label({
		Text = piece.Name,
		TextSize = 21,
		TextStrokeTransparency = 0,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(66, 6),
		Size = UDim2.new(1, -330, 0, 26),
		Parent = row,
	})
	local info = Theme.Label({
		Text = piece.Desc,
		TextSize = 15,
		Font = Theme.FontBody,
		TextColor3 = Theme.Colors.SubText,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(66, 34),
		Size = UDim2.new(1, -330, 0, 20),
		Parent = row,
	})
	-- tier pips
	local pips = {}
	local pipRow = Theme.new("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -186, 0.5, 0),
		Size = UDim2.fromOffset(4 * 22, 18),
		Parent = row,
	})
	Theme.List(pipRow, 4, true)
	for t = 1, BasePlan.MaxTier do
		local pip = Theme.new("Frame", { BackgroundColor3 = Theme.Colors.Dark, Size = UDim2.fromOffset(18, 18), LayoutOrder = t, Parent = pipRow })
		Theme.Corner(pip, 5)
		Theme.Stroke(pip, BasePlan.Tiers[t].Color, 1.5, 0.3)
		pips[t] = pip
	end
	local btn = Theme.Button({
		Text = "",
		TextSize = 17,
		Color = Theme.Colors.Green,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -10, 0.5, 0),
		Size = UDim2.fromOffset(164, 56),
		Parent = row,
		Callback = function()
			ctx.Fire("BaseUpgrade", piece.Id)
		end,
	})
	rows[piece.Id] = { Row = row, Stroke = stroke, Name = name, Info = info, Pips = pips, Button = btn, Piece = piece }
end

local function refresh()
	local s = ctx and ctx.Snapshot
	if type(s) ~= "table" or not headTitle then
		return
	end
	local cash = tonumber(s.Cash) or 0
	local bTier = BasePlan.BuildingTier(s)
	local shownTier = math.max(bTier, 1)
	local tdef = BasePlan.Tiers[shownTier]
	if bTier == 0 then
		headTitle.Text = "🏗️ Empty plot: build the Foundation to start!"
	else
		headTitle.Text = string.format("%s %s  ·  Tier %d/%d", tdef.Emoji, tdef.Title, bTier, BasePlan.MaxTier)
	end
	headTitle.TextColor3 = tdef.Color

	for t, chip in tierChips do
		local done, total = BasePlan.TierProgress(s, t)
		chip.Fill.Size = UDim2.fromScale(done / total, 1)
		chip.Label.Text = string.format("%s %s  %d/%d", BasePlan.Tiers[t].Emoji, BasePlan.Tiers[t].Name, done, total)
		chip.Stroke.Transparency = if t == shownTier then 0 else 0.6
	end

	if bTier >= BasePlan.MaxTier then
		local done, total = BasePlan.TierProgress(s, BasePlan.MaxTier)
		headHint.Text = if done == total then "💠 Your Neon HQ is complete. Legend!" else "💠 Neon unlocked: upgrade everything to Neon!"
	elseif bTier >= 1 then
		local nextName = BasePlan.Tiers[bTier + 1].Name
		local done, total = BasePlan.TierProgress(s, bTier)
		local gate = BasePlan.Price(BasePlan.GatePiece, bTier + 1) or 0
		if done < total then
			headHint.Text = string.format(
				"💡 %d/%d pieces done in %s. The %s Foundation (%s) costs more than the whole %s tier, so finish this tier first!",
				done,
				total,
				tdef.Name,
				nextName,
				money(gate),
				tdef.Name
			)
		else
			headHint.Text = string.format("✅ %s tier complete! Upgrade the Foundation to %s (%s) to unlock the next tier.", tdef.Name, nextName, money(gate))
		end
	else
		headHint.Text = "💡 Foundation → Walls → Recording Room 1. Every room = more influencer slots."
	end

	for id, r in rows do
		local piece = r.Piece
		local cur = BasePlan.Tier(s, id)
		for t, pip in r.Pips do
			pip.BackgroundColor3 = if t <= cur then BasePlan.Tiers[t].Color else Theme.Colors.Dark
		end
		local ok, reason, nextTier, price = BasePlan.CanUpgrade(s, id)
		local btn = r.Button
		if cur >= BasePlan.MaxTier then
			r.Info.Text = "MAX · " .. BasePlan.Describe(piece, cur)
			btn.Text = "✅ MAX"
			Theme.SetButtonColor(btn, BasePlan.Tiers[cur].Color)
			Theme.SetButtonEnabled(btn, false)
			r.Stroke.Color = BasePlan.Tiers[cur].Color
		else
			local ntDef = BasePlan.Tiers[nextTier]
			r.Info.Text = string.format("%s %s: %s", ntDef.Emoji, ntDef.Name, BasePlan.Describe(piece, nextTier))
			local verb = if nextTier == 1 then "BUILD" else "→ " .. string.upper(ntDef.Name)
			if ok then
				local afford = cash >= price
				btn.Text = string.format("%s\n%s", verb, money(price))
				Theme.SetButtonColor(btn, if afford then Theme.Colors.Green else Theme.Colors.Red)
				Theme.SetButtonEnabled(btn, true)
				r.Stroke.Color = if afford then Theme.Colors.Green else Theme.Colors.Dark
			else
				btn.Text = string.format("🔒 %s\n%s", tostring(reason), money(price))
				Theme.SetButtonColor(btn, LOCKED)
				Theme.SetButtonEnabled(btn, false)
				r.Stroke.Color = Theme.Colors.Dark
			end
		end
		r.Row.BackgroundColor3 = if cur > 0 then Theme.Colors.Card:Lerp(BasePlan.Tiers[cur].Color, 0.12) else Theme.Colors.Card
	end
end

function BaseBuild.Init(c: any)
	ctx = c
	if not BasePlan then
		return
	end
	panel = Theme.Panel(ctx.Gui, { Title = "🔨 BUILD YOUR BASE", Color = ACCENT, Width = 900, Height = 620 })
	ctx.RegisterPanel("Build", panel)

	local scroller = Theme.Scroller(panel.Content)
	Theme.List(scroller, 8)
	buildHeader(scroller)

	local order = 1
	for _, cat in BasePlan.Categories do
		order += 1
		Theme.Label({
			Text = cat.Name,
			TextSize = 22,
			TextStrokeTransparency = 0,
			TextColor3 = ACCENT,
			TextXAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, 0, 0, 30),
			LayoutOrder = order,
			Parent = scroller,
		})
		for _, piece in BasePlan.Pieces do
			if piece.Category == cat.Id then
				order += 1
				buildRow(scroller, piece, order)
			end
		end
	end

	table.insert(panel.OnOpen, refresh)
	ctx.SnapshotChanged:Connect(function()
		if panel.IsOpen then
			refresh()
		end
	end)
	refresh()
end

return BaseBuild
