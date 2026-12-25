-- Inventory: owned influencers, placed (on air) vs stored, sorted by income, sell with confirm.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local TradeUpRules = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("TradeUp"))
local Vacations = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Vacations"))
local Theme = require(script.Parent.Theme)

local Inventory = {}

local ctx: any
local panel: any
local summary: TextLabel
local scroller: ScrollingFrame
local emptyLabel: TextLabel
local emptyBtn: TextButton
local filter = "All"
local tabButtons: { [string]: TextButton } = {}
local tradeUpBtn: TextButton
local dirty = true

local function sellValue(record: any): number
	-- same as server: value of one copy x copies (merged duplicates)
	return Config.SellValue(record.Id, record.Mutation) * Config.SanitizeCopies(record.Copies)
end

-- Sorted records + placed flag; away = on vacation (then they take no slot)
function Inventory.GetSorted(s: any): { { record: any, placed: boolean, away: boolean } }
	local list = {}
	for uid, rec in (s and s.Influencers or {}) do
		if type(rec) == "table" then
			local r = table.clone(rec)
			r.Uid = r.Uid or uid
			table.insert(list, r)
		end
	end
	table.sort(list, function(a, b)
		local ia, ib = Theme.RecordIncome(a), Theme.RecordIncome(b)
		if ia ~= ib then
			return ia > ib
		end
		return tostring(a.Uid) < tostring(b.Uid)
	end)
	local slots = (s and s.SlotCount) or Config.Game.BaseSlots
	local out = {}
	local home = 0
	for _, r in list do
		local away = Vacations.IsAway(s, r.Uid, Theme.Now())
		home += if away then 0 else 1
		table.insert(out, { record = r, placed = not away and home <= slots, away = away })
	end
	return out
end

local function makeRow(entry: { record: any, placed: boolean, away: boolean }, order: number)
	local rec = entry.record
	local inf = Config.Influencers[rec.Id]
	local rarity = inf and inf.Rarity or "Common"
	local rc = Theme.RarityBg(rarity)
	local mut = Theme.Mutation(rec.Mutation)

	local row = Theme.new("Frame", {
		Name = tostring(rec.Uid),
		BackgroundColor3 = Theme.Colors.Card,
		Size = UDim2.new(1, 0, 0, 88),
		LayoutOrder = order,
		Parent = scroller,
	})
	Theme.Corner(row, 16)
	Theme.Stroke(row, rc, 3)
	Theme.Gradient(row, Theme.Colors.CardLight, Theme.Darken(rc, 0.55), 0)

	local av = Theme.Avatar(row, rec.Id, UDim2.fromOffset(60, 70), rec.Mutation)
	av.Position = UDim2.fromOffset(12, 9)

	-- Favorite star (can't be stolen). Only shown once the server supports it (FavoriteLimit).
	local s = ctx.Snapshot
	local limited = Config.IsLimited(rec.Id) -- Battle Pass influencer: always protected, never sold
	if s and s.FavoriteLimit ~= nil and not limited then
		local fav = rec.Favorite == true
		local star = Theme.Button({
			Text = if fav then "⭐" else "☆",
			Color = if fav then Theme.Colors.Yellow else Theme.Colors.Grey,
			Position = UDim2.fromOffset(2, 52), -- on the shoulder, the face stays visible
			Size = UDim2.fromOffset(34, 34),
			TextSize = 20,
			Radius = 17,
			ZIndex = 4,
			Parent = row,
			Callback = function()
				if not fav then
					local count = 0
					for _, r in (s.Influencers or {}) do
						if r.Favorite then
							count += 1
						end
					end
					if count >= (tonumber(s.FavoriteLimit) or 1) then
						ctx.Toast(string.format("⭐ You can protect %d favorite%s. Unstar one first!", tonumber(s.FavoriteLimit) or 1, if (tonumber(s.FavoriteLimit) or 1) == 1 then "" else "s"), Theme.Colors.Orange)
						return
					end
				end
				ctx.Fire("SetFavorite", rec.Uid, not fav)
			end,
		})
		star.Name = "Favorite"
	end

	-- dress up (UI/Closet), on the other shoulder
	Theme.Button({
		Name = "Dress",
		Text = "🎩",
		Color = Theme.Colors.Pink,
		Position = UDim2.fromOffset(48, 52),
		Size = UDim2.fromOffset(34, 34),
		TextSize = 20,
		Radius = 17,
		ZIndex = 4,
		Parent = row,
		Callback = function()
			ctx.OpenCloset(rec.Uid)
		end,
	})

	Theme.Label({
		Text = inf and inf.Name or rec.Id,
		TextSize = 24,
		TextColor3 = Theme.RarityColor(rarity),
		TextStrokeTransparency = 0,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(86, 8),
		Size = UDim2.new(0.45, -86, 0, 30),
		Parent = row,
	})
	local sub = (if Config.IsFusion(rec.Id) then "🧬 HYBRID  •  " else "") .. string.upper(rarity)
	if limited then
		sub = "★ LIMITED • CAN'T BE STOLEN"
	elseif rec.Favorite then
		sub = "⭐ PROTECTED  •  " .. sub
	end
	if mut and mut.Name ~= "Normal" then
		sub ..= "  •  ✨ " .. string.upper(mut.Name) .. " x" .. tostring(mut.Mult)
	end
	Theme.Label({
		Text = sub,
		TextSize = 16,
		Font = Theme.FontBold,
		TextColor3 = if mut and mut.Color then mut.Color else Theme.Colors.SubText,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(86, 42),
		Size = UDim2.new(0.45, -86, 0, 20),
		Parent = row,
	})
	-- duplicate stars: "★★☆☆☆  1/2 dupes to 3★"
	local stars, have, need = Config.StarProgress(rec.Copies)
	local starLine = Config.StarText(stars)
	if need > 0 then
		starLine ..= string.format("   %d/%d dupes to %d★  (x%s)", have, need, stars + 1, tostring(Config.Stars.Mult[stars]))
	else
		starLine ..= "   MAX  (x" .. tostring(Config.Stars.Mult[stars]) .. ")"
	end
	Theme.Label({
		Text = starLine,
		TextSize = 14,
		Font = Theme.FontBold,
		TextColor3 = Config.Stars.Color,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(86, 62),
		Size = UDim2.new(0.45, -86, 0, 18),
		Parent = row,
	})

	Theme.Label({
		Text = "+" .. Theme.Money(Theme.RecordIncome(rec)) .. "/s",
		Font = Theme.FontTitle,
		TextSize = 28,
		TextColor3 = if entry.placed then Theme.Colors.Cash else Theme.Colors.SubText,
		TextStrokeTransparency = 0,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0.45, 0, 0.5, 0),
		Size = UDim2.new(0.55, -266, 0, 34),
		Parent = row,
	})

	local badge = Theme.new("Frame", {
		BackgroundColor3 = if entry.placed then Theme.Colors.Red elseif entry.away then Theme.Colors.Blue else Theme.Colors.Grey,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -146, 0.5, 0),
		Size = UDim2.fromOffset(112, 34),
		Parent = row,
	})
	Theme.Corner(badge, 10)
	Theme.Stroke(badge, Theme.Colors.Dark, 2)
	Theme.Label({
		Text = if entry.placed then "ON AIR" elseif entry.away then "ON HOLIDAY" else "STORED",
		TextSize = 17,
		Font = Theme.FontBold,
		TextStrokeTransparency = 0.3,
		Size = UDim2.fromScale(1, 1),
		Parent = badge,
	})

	if limited or entry.away then
		return
	end
	local value = sellValue(rec)
	Theme.Button({
		Text = "SELL\n" .. Theme.Money(value),
		Color = Theme.Colors.Grey, -- quiet on purpose: this panel is for showing off, not for selling by accident
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, 0),
		Size = UDim2.fromOffset(118, 58),
		TextSize = 18,
		Parent = row,
		Callback = function()
			ctx.Confirm(
				"SELL INFLUENCER?",
				string.format("Sell %s%s for %s?\nThis cannot be undone!", inf and inf.Name or rec.Id, if mut and mut.Name ~= "Normal" then " (" .. mut.Name .. ")" else "", Theme.Money(value)),
				"SELL",
				Theme.Colors.Orange,
				function()
					ctx.Fire("SellInfluencer", rec.Uid)
				end
			)
		end,
	})
end

local function rebuild()
	dirty = false
	for _, c in scroller:GetChildren() do
		if c:IsA("Frame") then
			c:Destroy()
		end
	end
	local s = ctx.Snapshot
	local sorted = Inventory.GetSorted(s)
	local placedCount, placedIncome = 0, 0
	for _, e in sorted do
		if e.placed then
			placedCount += 1
			placedIncome += Theme.RecordIncome(e.record)
		end
	end
	local slots = (s and s.SlotCount) or Config.Game.BaseSlots
	summary.Text = string.format(
		"🎬 Slots: %d/%d   •   Owned: %d   •   Base income: %s/s",
		placedCount,
		slots,
		#sorted,
		Theme.Money(placedIncome)
	)
	-- how many different trade-ups are ready right now
	local home = Vacations.Home(s, Theme.Now())
	local ready = 0
	for _, crate in TradeUpRules.Crates() do
		for _, rarity in TradeUpRules.Rarities(crate.Id) do
			if TradeUpRules.NextRarity(crate.Id, rarity) and TradeUpRules.Count(home, crate.Id, rarity) >= TradeUpRules.Cost(crate.Id, rarity) then
				ready += 1
			end
		end
	end
	tradeUpBtn.Text = if ready > 0 then string.format("TRADE UP (%d)", ready) else "TRADE UP"
	Theme.SetButtonColor(tradeUpBtn, if ready > 0 then Theme.Colors.Green else Theme.Colors.Purple)
	local shown = 0
	for i, e in sorted do
		if filter == "All" or (filter == "OnAir" and e.placed) or (filter == "Stored" and not e.placed and not e.away) then
			shown += 1
			makeRow(e, i)
		end
	end
	emptyLabel.Visible = shown == 0
	emptyBtn.Visible = #sorted == 0
	if #sorted == 0 then
		emptyLabel.Text = "No influencers yet!\nGrab a free crate on the road or buy your first one."
	elseif shown == 0 then
		emptyLabel.Text = "Nothing here."
	end
	for name, b in tabButtons do
		Theme.SetButtonColor(b, if name == filter then Theme.Colors.Blue else Theme.Colors.Grey)
	end
end

function Inventory.Init(c: any)
	ctx = c
	panel = Theme.Panel(ctx.Gui, { Title = "🎒 INVENTORY", Color = Theme.Colors.Blue, Width = 920, Height = 620, ShowCash = true })
	ctx.RegisterPanel("Inventory", panel)

	summary = Theme.Label({
		Text = "",
		TextSize = 18,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.new(1, -470, 0, 48),
		Parent = panel.Content,
	})
	local tabs = Theme.new("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(460, 48),
		Parent = panel.Content,
	})
	Theme.List(tabs, 8, true, Enum.HorizontalAlignment.Right)
	tradeUpBtn = Theme.Button({
		Text = "TRADE UP",
		Color = Theme.Colors.Purple,
		Size = UDim2.fromOffset(160, 44),
		TextSize = 19,
		LayoutOrder = 0,
		Parent = tabs,
		Callback = function()
			ctx.OpenPanel("TradeUp")
		end,
	})
	for i, def in { { "All", "ALL" }, { "OnAir", "ON AIR" }, { "Stored", "STORED" } } do
		tabButtons[def[1]] = Theme.Button({
			Text = def[2],
			Color = Theme.Colors.Grey,
			Size = UDim2.fromOffset(90, 44),
			TextSize = 17,
			LayoutOrder = i,
			Parent = tabs,
			Callback = function()
				filter = def[1]
				rebuild()
			end,
		})
	end

	local listHolder = Theme.new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 58),
		Size = UDim2.new(1, 0, 1, -58),
		Parent = panel.Content,
	})
	scroller = Theme.Scroller(listHolder)
	Theme.List(scroller, 8)
	emptyLabel = Theme.Label({
		Text = "",
		TextSize = 26,
		Size = UDim2.new(1, 0, 0, 120),
		Position = UDim2.fromOffset(0, 80),
		Visible = false,
		Parent = listHolder,
	})

	emptyBtn = Theme.Button({
		Text = "📦 GET A CRATE",
		Color = Theme.Colors.Green,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 220),
		Size = UDim2.fromOffset(320, 76),
		TextSize = 30,
		Parent = listHolder,
		Callback = function()
			ctx.OpenPanel("Crates")
		end,
	})
	emptyBtn.Visible = false

	table.insert(panel.OnOpen, rebuild)
	ctx.SnapshotChanged:Connect(function()
		dirty = true
	end)
	-- throttle rebuilds while open (snapshot can arrive every second)
	task.spawn(function()
		local lastKey = ""
		while true do
			task.wait(0.5)
			if panel.IsOpen and dirty then
				-- rebuild only if the set of influencers / slots changed
				local s = ctx.Snapshot
				local keys = {}
				for uid, r in (s and s.Influencers or {}) do
					table.insert(keys, tostring(uid) .. (if type(r) == "table" then "x" .. tostring(r.Copies or 1) .. (if r.Favorite then "*" else "") else ""))
				end
				table.sort(keys)
				local key = table.concat(keys, ",") .. "|" .. tostring(s and s.SlotCount)
				for uid in s and type(s.Vacation) == "table" and s.Vacation.Trips or {} do
					key ..= uid .. (if Vacations.IsAway(s, uid, Theme.Now()) then "away" else "home")
				end
				dirty = false
				if key ~= lastKey then
					lastKey = key
					rebuild()
				end
			end
		end
	end)
end

return Inventory
