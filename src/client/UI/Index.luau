-- Index: book of every influencer, one page per home crate (Config.IndexSets, Kind "Crate").
-- Discovered ones in color, the rest as dark silhouettes with their rarity and the crate they drop from.
-- A full page = permanent income bonus. Cards of the open page only are built (200 influencers in total).
-- Server (Ochne Pixel): snapshot.Discovered, DiscoveredMutations, IndexBonuses, IndexBonus.
-- Before that data exists, owned influencers count as discovered.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Theme = require(script.Parent.Theme)

local Index = {}

local ctx: any
local panel: any
local summary: TextLabel
local scroller: ScrollingFrame
local tabsRow: Frame
local pageBox: Frame
local pageTitle: TextLabel
local pageInfo: TextLabel
local gridFrame: Frame
local page: string? = nil -- crate id of the open page
local pages: { { Set: any, Crate: any, Members: { any } } } = {}
local tabs: { [string]: TextButton } = {}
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

local function percent(bonus: any): string
	return string.format("+%d%%", math.floor((tonumber(bonus) or 0) * 100 + 0.5))
end

local function makeCard(inf: any, order: number, known: boolean, crateName: string, dots: string, stars: number?, world: number?)
	local card = Theme.new("Frame", {
		Name = inf.Id,
		BackgroundColor3 = Theme.Colors.Card,
		BackgroundTransparency = if known then 0 else 0.5,
		LayoutOrder = order,
		Parent = gridFrame,
	})
	Theme.Corner(card, 14)
	Theme.Stroke(card, Theme.RarityBg(inf.Rarity), 3)
	local av = Theme.Avatar(card, inf.Id, UDim2.fromOffset(64, 76))
	av.AnchorPoint = Vector2.new(0.5, 0)
	av.Position = UDim2.new(0.5, 0, 0, 20) -- below the row of stars
	if not known then
		Theme.AvatarSilhouette(av)
	end
	Theme.Label({
		Text = if known then inf.Name else "???",
		TextSize = 15,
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
	-- mutation badges, or where to get a missing one
	Theme.Label({
		Text = if known then dots else crateName,
		TextSize = if known then 14 else 12,
		Font = if known then Theme.Font else Theme.FontBody,
		TextStrokeTransparency = 1,
		Position = UDim2.fromOffset(2, 148),
		Size = UDim2.new(1, -4, 0, 18),
		Parent = card,
	})
	if world then -- copies pulled on all servers (WorldCountService)
		Theme.Label({
			Text = if world == 0 then "Nobody has it yet!" elseif world < 1000 then string.format("🌍 Only %d exist!", world) else "🌍 " .. Config.FormatNumber(world) .. " exist",
			TextSize = 12,
			Font = Theme.FontBold,
			TextColor3 = if world < 1000 then Theme.Colors.Yellow else Theme.Colors.SubText,
			TextStrokeTransparency = 0.4,
			TextWrapped = false,
			Position = UDim2.fromOffset(0, 166),
			Size = UDim2.new(1, 0, 0, 16),
			Parent = card,
		})
	end
	-- best duplicate stars you own of this influencer (any mutation)
	if stars then
		Theme.Label({
			Text = Config.StarText(stars),
			TextSize = 14,
			TextColor3 = Config.Stars.Color,
			TextStrokeTransparency = 0,
			Position = UDim2.fromOffset(0, 0),
			Size = UDim2.new(1, 0, 0, 16),
			ZIndex = 5,
			Parent = card,
		})
	end
end

-- nil = not counted (below Legendary) or the totals are not known yet
local function worldCount(inf: any): number?
	local counts = ReplicatedStorage:FindFirstChild("WorldCounts")
	if not counts or not counts:GetAttribute("Ready") or Theme.RarityOrder(inf.Rarity) < Config.WorldCount.MinOrder then
		return nil
	end
	return counts:GetAttribute(inf.Id) or 0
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

local function countFound(members: { any }, found: { [string]: boolean }): number
	local n = 0
	for _, inf in members do
		if found[inf.Id] then
			n += 1
		end
	end
	return n
end

local function refresh()
	local s = ctx.Snapshot
	if not s then
		return
	end
	local found, foundMuts = discovered(s)
	local owned = bestStars(s)

	local allBonus = 0
	for _, set in Config.IndexSets do
		if set.Kind == "All" then
			allBonus = set.Bonus
		end
	end
	summary.Text = string.format(
		"📖 Discovered %d/%d   •   Index bonus: %s income   •   All pages full: %s",
		countFound(Config.InfluencerList, found), #Config.InfluencerList, percent(s.IndexBonus), percent(allBonus)
	)

	-- first opening: start on the first page that is not full yet
	if not page then
		page = pages[1].Crate.Id
		for _, p in pages do
			if countFound(p.Members, found) < #p.Members then
				page = p.Crate.Id
				break
			end
		end
	end

	gridFrame:ClearAllChildren()
	Theme.new("UIGridLayout", {
		CellSize = UDim2.fromOffset(118, 188),
		CellPadding = UDim2.fromOffset(8, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Parent = gridFrame,
	})
	for _, p in pages do
		local crate = p.Crate
		local need, got = #p.Members, countFound(p.Members, found)
		local complete = got >= need
		local open = crate.Id == page
		local tab = tabs[crate.Id]
		tab.Text = string.format("%s\n%s%d/%d", (crate.Name:gsub(" Crate$", "")), if complete then "✅ " else "", got, need)
		local stroke = tab:FindFirstChild("Stroke")
		if stroke and stroke:IsA("UIStroke") then
			stroke.Color = if open then Theme.Colors.White else Theme.Colors.Dark
		end
		if open then
			pageTitle.Text = string.format("%s  %d/%d", crate.Name, got, need)
			pageTitle.TextColor3 = Theme.Lighten(crate.Color, 0.4)
			local source = if (crate.RequiresRebirths or 0) > 0
				then string.format("%s, needs %d rebirths", Theme.Money(crate.Price), crate.RequiresRebirths)
				else Theme.Money(crate.Price)
			pageInfo.Text = string.format(
				"%s   •   Drops from %s (%s)   •   %s",
				crate.Theme or "", crate.Name, source,
				if complete then percent(p.Set.Bonus) .. " income forever: ACTIVE" else "Full page: " .. percent(p.Set.Bonus) .. " income forever"
			)
			pageInfo.TextColor3 = if complete then Theme.Colors.Green else Theme.Colors.Cash
			for i, inf in p.Members do
				local dots = ""
				for _, m in Config.Mutations do
					if m.Name ~= "Normal" and foundMuts[inf.Id] and foundMuts[inf.Id][m.Name] then
						dots ..= (MUT_DOT[m.Name] or "✨")
					end
				end
				makeCard(inf, i, found[inf.Id] == true, crate.Name, dots, owned[inf.Id], worldCount(inf))
			end
		end
	end
end

function Index.Init(c: any)
	ctx = c
	panel = Theme.Panel(ctx.Gui, { Title = "📖 INDEX", Color = Theme.Colors.Purple, Width = 960, Height = 640 })
	ctx.RegisterPanel("Index", panel)

	for _, set in Config.IndexSets do
		if set.Kind == "Crate" then
			local members = {}
			for _, inf in Config.InfluencerList do
				if inf.Crate == set.Value then
					table.insert(members, inf)
				end
			end
			table.sort(members, function(a, b)
				local ra, rb = Theme.RarityOrder(a.Rarity), Theme.RarityOrder(b.Rarity)
				if ra ~= rb then
					return ra < rb
				end
				return a.Income < b.Income
			end)
			table.insert(pages, { Set = set, Crate = Config.Crates[set.Value], Members = members })
		end
	end

	scroller = Theme.Scroller(panel.Content)
	Theme.List(scroller, 10)
	summary = Theme.Label({ Text = "", TextSize = 20, TextStrokeTransparency = 0, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = 1, Parent = scroller })
	tabsRow = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2, Parent = scroller })
	Theme.new("UIGridLayout", { CellSize = UDim2.fromOffset(120, 46), CellPadding = UDim2.fromOffset(7, 8), SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Center, Parent = tabsRow })
	for i, p in pages do
		tabs[p.Crate.Id] = Theme.Button({
			Name = p.Crate.Id,
			Text = p.Crate.Name,
			TextSize = 14,
			Color = Theme.Darken(p.Crate.Color, 0.35),
			LayoutOrder = i,
			Parent = tabsRow,
			Callback = function()
				page = p.Crate.Id
				refresh()
			end,
		})
	end
	pageBox = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 54), LayoutOrder = 3, Parent = scroller })
	pageTitle = Theme.Label({ Text = "", TextSize = 26, TextStrokeTransparency = 0, Size = UDim2.new(1, 0, 0, 30), Parent = pageBox })
	pageInfo = Theme.Label({ Text = "", TextSize = 15, Font = Theme.FontBody, Position = UDim2.fromOffset(0, 32), Size = UDim2.new(1, 0, 0, 20), Parent = pageBox })
	gridFrame = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 4, Parent = scroller })

	table.insert(panel.OnOpen, refresh)
	ctx.SnapshotChanged:Connect(function(s, changed)
		if changed and not (changed.Discovered or changed.DiscoveredMutations or changed.Influencers or changed.IndexBonus) then
			return
		end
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
