-- Index: book of every influencer. Discovered ones in color, the rest as "???" silhouettes with
-- their rarity. Counter "23/67", set bonuses (Config.IndexSets) and mutation badges.
-- Server (Ochne Pixel): snapshot.Discovered, DiscoveredMutations, IndexBonuses, IndexBonus.
-- Before that data exists, owned influencers count as discovered.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Theme = require(script.Parent.Theme)

local Index = {}

local ctx: any
local panel: any
local summary: TextLabel
local setsRow: Frame
local gridFrame: Frame
local cards: { [string]: any } = {}
local lastKey = ""

local function discovered(s: any): ({ [string]: boolean }, { [string]: { [string]: boolean } })
	if type(s.Discovered) == "table" then
		return s.Discovered, if type(s.DiscoveredMutations) == "table" then s.DiscoveredMutations else {}
	end
	local d, m = {}, {}
	for _, r in (s.Influencers or {}) do
		if type(r) == "table" and r.Id then
			d[r.Id] = true
			if r.Mutation and r.Mutation ~= "Normal" then
				m[r.Id] = m[r.Id] or {}
				m[r.Id][r.Mutation] = true
			end
		end
	end
	return d, m
end

local function makeCard(inf: any, order: number): any
	local card = Theme.new("Frame", {
		Name = inf.Id,
		BackgroundColor3 = Theme.Colors.Card,
		LayoutOrder = order,
		Parent = gridFrame,
	})
	Theme.Corner(card, 14)
	local stroke = Theme.Stroke(card, Theme.RarityBg(inf.Rarity), 3)
	local avHolder = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 96), Parent = card })
	local av = Theme.Avatar(avHolder, inf.Id, UDim2.fromOffset(64, 78))
	av.AnchorPoint = Vector2.new(0.5, 0)
	av.Position = UDim2.new(0.5, 0, 0, 10)
	local unknown = Theme.Label({ Text = "❓", TextSize = 54, TextStrokeTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = avHolder })
	local name = Theme.Label({
		Text = inf.Name,
		TextSize = 15,
		TextWrapped = true,
		TextStrokeTransparency = 0,
		Position = UDim2.fromOffset(4, 96),
		Size = UDim2.new(1, -8, 0, 34),
		Parent = card,
	})
	Theme.Label({
		Text = string.upper(inf.Rarity),
		TextSize = 13,
		Font = Theme.FontBold,
		TextColor3 = Theme.RarityColor(inf.Rarity),
		TextStrokeTransparency = 0.3,
		Position = UDim2.fromOffset(0, 130),
		Size = UDim2.new(1, 0, 0, 16),
		Parent = card,
	})
	local muts = Theme.Label({
		Text = "",
		TextSize = 14,
		TextStrokeTransparency = 1,
		Position = UDim2.fromOffset(0, 148),
		Size = UDim2.new(1, 0, 0, 18),
		Parent = card,
	})
	-- best duplicate stars you own of this influencer (any mutation)
	local stars = Theme.Label({
		Text = "",
		TextSize = 14,
		TextColor3 = Config.Stars.Color,
		TextStrokeTransparency = 0,
		Position = UDim2.fromOffset(0, 2),
		Size = UDim2.new(1, 0, 0, 16),
		ZIndex = 5,
		Parent = card,
	})
	return { card = card, av = av, unknown = unknown, name = name, stroke = stroke, muts = muts, stars = stars }
end

local function bestStars(s: any): { [string]: number }
	local out = {}
	for _, r in (s.Influencers or {}) do
		if type(r) == "table" and r.Id then
			out[r.Id] = math.max(out[r.Id] or 0, Config.StarsFromCopies(r.Copies))
		end
	end
	return out
end

local MUT_DOT = { Gold = "🟡", Diamond = "🔷", Galaxy = "🟣", Rainbow = "🌈" }

local function refresh()
	local s = ctx.Snapshot
	if not s then
		return
	end
	local found, foundMuts = discovered(s)
	local owned = bestStars(s)
	local total, have = #Config.InfluencerList, 0
	for _, inf in Config.InfluencerList do
		local c = cards[inf.Id]
		if c then
			local known = found[inf.Id] == true
			if known then
				have += 1
			end
			c.av.Visible = known
			c.unknown.Visible = not known
			c.name.Text = if known then inf.Name else "???"
			c.card.BackgroundTransparency = if known then 0 else 0.5
			local dots = ""
			for _, m in Config.Mutations do
				if m.Name ~= "Normal" and foundMuts[inf.Id] and foundMuts[inf.Id][m.Name] then
					dots ..= (MUT_DOT[m.Name] or "✨")
				end
			end
			c.muts.Text = dots
			c.stars.Text = if owned[inf.Id] then Config.StarText(owned[inf.Id]) else ""
		end
	end
	local bonus = tonumber(s.IndexBonus) or 0
	summary.Text = string.format("📖 Discovered %d/%d%s", have, total, if bonus > 0 then string.format("   •   Index bonus: +%d%% income", math.floor(bonus * 100 + 0.5)) else "")

	-- set progress chips
	for _, ch in setsRow:GetChildren() do
		if ch:IsA("Frame") then
			ch:Destroy()
		end
	end
	setsRow.Visible = type(Config.IndexSets) == "table"
	if type(Config.IndexSets) == "table" then
		local done = if type(s.IndexBonuses) == "table" then s.IndexBonuses else {}
		for i, set in Config.IndexSets do
			local need, got = 0, 0
			for _, inf in Config.InfluencerList do
				local member = if set.Kind == "All"
					then true
					elseif set.Kind == "Rarity" then inf.Rarity == set.Value
					else (inf.Tags and table.find(inf.Tags, set.Value) ~= nil)
				if member then
					need += 1
					if found[inf.Id] then
						got += 1
					end
				end
			end
			local complete = done[set.Key] == true or (need > 0 and got >= need)
			local chip = Theme.new("Frame", {
				BackgroundColor3 = if complete then Theme.Colors.Green else Theme.Colors.Card,
				Size = UDim2.fromOffset(200, 46),
				LayoutOrder = i,
				Parent = setsRow,
			})
			Theme.Corner(chip, 12)
			Theme.Stroke(chip, Theme.Colors.Dark, 2)
			Theme.Label({
				Text = string.format("%s%s %d/%d", if complete then "✅ " else "", tostring(set.Name or set.Key), got, need),
				TextSize = 15,
				TextStrokeTransparency = 0.2,
				Size = UDim2.new(1, -8, 0, 24),
				Position = UDim2.fromOffset(4, 2),
				Parent = chip,
			})
			Theme.Label({
				Text = string.format("+%d%% income", math.floor((tonumber(set.Bonus) or 0) * 100 + 0.5)),
				TextSize = 13,
				Font = Theme.FontBody,
				TextColor3 = if complete then Theme.Colors.White else Theme.Colors.Cash,
				Size = UDim2.new(1, 0, 0, 16),
				Position = UDim2.fromOffset(0, 26),
				Parent = chip,
			})
		end
	end
end

function Index.Init(c: any)
	ctx = c
	panel = Theme.Panel(ctx.Gui, { Title = "📖 INDEX", Color = Theme.Colors.Purple, Width = 960, Height = 640 })
	ctx.RegisterPanel("Index", panel)

	local scroller = Theme.Scroller(panel.Content)
	Theme.List(scroller, 10)
	summary = Theme.Label({ Text = "", TextSize = 24, TextStrokeTransparency = 0, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(1, 0, 0, 32), LayoutOrder = 1, Parent = scroller })
	setsRow = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2, Parent = scroller })
	Theme.new("UIGridLayout", { CellSize = UDim2.fromOffset(200, 46), CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = setsRow })
	gridFrame = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 3, Parent = scroller })
	Theme.new("UIGridLayout", {
		CellSize = UDim2.fromOffset(118, 170),
		CellPadding = UDim2.fromOffset(8, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Parent = gridFrame,
	})
	local list = table.clone(Config.InfluencerList)
	table.sort(list, function(a, b)
		local ra, rb = Theme.RarityOrder(a.Rarity), Theme.RarityOrder(b.Rarity)
		if ra ~= rb then
			return ra < rb
		end
		return a.Income < b.Income
	end)
	for i, inf in list do
		cards[inf.Id] = makeCard(inf, i)
	end

	table.insert(panel.OnOpen, refresh)
	ctx.SnapshotChanged:Connect(function(s)
		-- only redraw when the discovered set changes
		local d = discovered(s)
		local keys = {}
		for id in d do
			table.insert(keys, id)
		end
		table.sort(keys)
		local starKeys = {}
		for id, n in bestStars(s) do
			table.insert(starKeys, id .. n)
		end
		table.sort(starKeys)
		local key = table.concat(keys, ",") .. tostring(s.IndexBonus) .. table.concat(starKeys, ",")
		if key ~= lastKey then
			lastKey = key
			if panel.IsOpen then
				refresh()
			end
		end
	end)
end

return Index
