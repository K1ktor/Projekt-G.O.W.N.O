-- Trade-up panel (TradeUpService): 10 influencers of one rarity from one crate -> 1 of the next rarity.
--  * Left: crates (with how many trade-ups are ready). Top: rarities of that crate.
--  * Grid: your influencers that fit. Tap a card = add one copy (tap again for more, after the last copy
--    it goes back to 0). AUTO FILL takes spare duplicates first and never mutated ones.
--  * TRADE UP asks for confirmation and says who you lose for good, then shows the result.
-- Rules live in Shared/TradeUp, the server checks everything again.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Rules = require(Shared:WaitForChild("TradeUp"))
local Theme = require(script.Parent.Theme)

local TradeUp = {}

local ACCENT = Color3.fromRGB(150, 80, 255)
local SIDE = 216 -- width of the crate list

local ctx: any
local panel: any
local crateList: ScrollingFrame
local rarityRow: ScrollingFrame
local infoLabel: TextLabel
local grid: ScrollingFrame
local emptyLabel: TextLabel
local autoBtn: TextButton
local goBtn: TextButton
local reveal: Frame

local crateId: string? = nil
local rarity: string? = nil
local picks: { [string]: number } = {}
local waiting = false
local lastKey = ""

local render: () -> ()

local function clear(container: Instance)
	for _, ch in container:GetChildren() do
		if ch:IsA("GuiObject") then
			ch:Destroy()
		end
	end
end

local function owned(): { [string]: any }
	local s = ctx.Snapshot
	return if s and type(s.Influencers) == "table" then s.Influencers else {}
end

local function discovered(): { [string]: boolean }
	local s = ctx.Snapshot
	return if s and type(s.Discovered) == "table" then s.Discovered else {}
end

local function pickedCount(): number
	local n = 0
	for _, c in picks do
		n += c
	end
	return n
end

local function readyCount(id: string): number
	local n = 0
	for _, r in Rules.Rarities(id) do
		if Rules.NextRarity(id, r) and Rules.Count(owned(), id, r) >= Rules.Cost then
			n += 1
		end
	end
	return n
end

-- best rarity to open a crate on: the first one that is ready, else the one closest to ready
local function bestRarity(id: string): string?
	local best, bestCount = nil, -1
	for _, r in Rules.Rarities(id) do
		if Rules.NextRarity(id, r) then
			local n = math.min(Rules.Count(owned(), id, r), Rules.Cost)
			if n > bestCount then
				best, bestCount = r, n
			end
		end
	end
	return best
end

local function selectCrate(id: string)
	crateId = id
	rarity = bestRarity(id)
	picks = {}
	grid.CanvasPosition = Vector2.zero
	render()
end

-- drop picks that no longer exist (sold, stolen, starred)
local function cleanPicks()
	local inv = owned()
	for uid, n in table.clone(picks) do
		local rec = inv[uid]
		if not crateId or not rarity or not Rules.Matches(rec, crateId, rarity) or rec.Favorite then
			picks[uid] = nil
		else
			picks[uid] = math.min(n, Config.SanitizeCopies(rec.Copies))
		end
	end
end

----------------------------------------------------------------------
-- Rendering
----------------------------------------------------------------------
local function renderCrates()
	clear(crateList)
	for i, crate in Rules.Crates() do
		local ready = readyCount(crate.Id)
		local b = Theme.Button({
			Name = crate.Id,
			Text = crate.Name .. (if ready > 0 then string.format("\n%d READY", ready) else ""),
			Color = if crate.Id == crateId then ACCENT else Theme.Colors.Card,
			TextColor = if ready > 0 then Theme.Colors.Cash else Theme.Colors.White,
			Size = UDim2.new(1, 0, 0, 52),
			TextSize = 17,
			LayoutOrder = i,
			Parent = crateList,
			Callback = function()
				selectCrate(crate.Id)
			end,
		})
		local stroke = b:FindFirstChild("Stroke") :: UIStroke?
		if stroke then
			stroke.Color = crate.Color
		end
	end
end

local function renderRarities()
	clear(rarityRow)
	if not crateId then
		return
	end
	for i, r in Rules.Rarities(crateId) do
		local nextRarity = Rules.NextRarity(crateId, r)
		if nextRarity then
			local n = Rules.Count(owned(), crateId, r)
			local b = Theme.Button({
				Name = r,
				Text = string.format("%s\n%d/%d", string.upper(r), n, Rules.Cost),
				Color = if r == rarity then Theme.Darken(Theme.RarityBg(r), 0.7) else Theme.Colors.Card,
				TextColor = Theme.RarityColor(r),
				Size = UDim2.fromOffset(124, 48),
				TextSize = 16,
				LayoutOrder = i,
				Parent = rarityRow,
				Callback = function()
					rarity = r
					picks = {}
					grid.CanvasPosition = Vector2.zero
					render()
				end,
			})
			if r == rarity then
				b.TextColor3 = Theme.Colors.White
			end
			local stroke = b:FindFirstChild("Stroke") :: UIStroke?
			if stroke then
				stroke.Color = if n >= Rules.Cost then Theme.Colors.Green else Theme.RarityColor(r)
			end
		end
	end
end

local function renderInfo()
	if not crateId or not rarity then
		infoLabel.Text = "No trade-ups in this crate."
		return
	end
	local nextRarity = Rules.NextRarity(crateId, rarity) :: string
	local pool = Rules.Pool(crateId, nextRarity)
	local missing = 0
	for _, id in pool do
		if not discovered()[id] then
			missing += 1
		end
	end
	local tail = if missing > 0
		then string.format("Guaranteed NEW for your Index! (%d of %d missing, equal chance)", missing, #pool)
		else "You found them all, so you get a duplicate for stars."
	local same: string? = nil
	for uid in picks do
		local rec = owned()[uid]
		local m = rec and rec.Mutation or "Normal"
		same = if same == nil or same == m then m else "Normal"
	end
	if same and same ~= "Normal" then
		tail ..= if pickedCount() == Rules.Cost
			then string.format("  All %s: the result is %s too!", same, same)
			else string.format("  Pick %d %s ones to keep the mutation.", Rules.Cost, same)
	end
	infoLabel.Text = string.format("%d %s  >  1 %s\n%s", Rules.Cost, string.upper(rarity), string.upper(nextRarity), tail)
end

local function makeCard(rec: any, order: number)
	local inf = Config.Influencers[rec.Id]
	local copies = Config.SanitizeCopies(rec.Copies)
	local n = picks[rec.Uid] or 0
	local mut = Theme.Mutation(rec.Mutation)
	local f = Theme.new("TextButton", {
		Name = rec.Uid,
		Text = "",
		AutoButtonColor = true,
		BackgroundColor3 = if n > 0 then Theme.Colors.GreenDark else Theme.Colors.Card,
		LayoutOrder = order,
		Parent = grid,
	})
	Theme.Corner(f, 12)
	Theme.Stroke(f, if n > 0 then Theme.Colors.Green else Theme.RarityColor(inf.Rarity), 3)
	local av = Theme.Avatar(f, rec.Id, UDim2.fromOffset(48, 56), rec.Mutation)
	av.AnchorPoint = Vector2.new(0.5, 0)
	av.Position = UDim2.new(0.5, 0, 0, 8)
	Theme.Label({
		Text = inf.Name,
		TextSize = 13,
		TextWrapped = true,
		TextStrokeTransparency = 0,
		Position = UDim2.fromOffset(4, 66),
		Size = UDim2.new(1, -8, 0, 30),
		Parent = f,
	})
	Theme.Label({
		Text = (if mut.Name ~= "Normal" then mut.Name .. " " else "") .. Config.StarsFromCopies(copies) .. "★",
		TextSize = 12,
		Font = Theme.FontBold,
		TextColor3 = mut.Color or Config.Stars.Color,
		Position = UDim2.fromOffset(4, 96),
		Size = UDim2.new(1, -8, 0, 16),
		Parent = f,
	})
	Theme.Label({
		Text = if rec.Favorite then "⭐ PROTECTED" else string.format("%d / %d", n, copies),
		TextSize = if rec.Favorite then 12 else 18,
		TextColor3 = if n > 0 then Theme.Colors.White else Theme.Colors.SubText,
		TextStrokeTransparency = 0,
		Position = UDim2.fromOffset(2, 112),
		Size = UDim2.new(1, -4, 0, 24),
		Parent = f,
	})
	f.Activated:Connect(function()
		if waiting then
			return
		end
		if rec.Favorite then
			Theme.PlaySound("Error", 0.3)
			ctx.Toast("Favorites are protected. Unstar it in the Inventory first.", Theme.Colors.Orange)
			return
		end
		local cur = picks[rec.Uid] or 0
		if cur >= copies then
			picks[rec.Uid] = nil
		elseif pickedCount() >= Rules.Cost then
			if cur == 0 then
				Theme.PlaySound("Error", 0.3)
				ctx.Toast(string.format("You already picked %d!", Rules.Cost), Theme.Colors.Orange)
				return
			end
			picks[rec.Uid] = nil
		else
			picks[rec.Uid] = cur + 1
		end
		Theme.PlaySound("Click", 0.4)
		render()
	end)
end

local function renderGrid()
	clear(grid)
	local list = {}
	if crateId and rarity then
		for uid, rec in owned() do
			if Rules.Matches(rec, crateId, rarity) then
				table.insert(list, { Uid = uid, Id = rec.Id, Mutation = rec.Mutation or "Normal", Copies = rec.Copies, Favorite = rec.Favorite == true })
			end
		end
	end
	table.sort(list, function(a, b)
		local ca, cb = Config.SanitizeCopies(a.Copies), Config.SanitizeCopies(b.Copies)
		if ca ~= cb then
			return ca > cb
		end
		return a.Uid < b.Uid
	end)
	for i, rec in list do
		makeCard(rec, i)
	end
	emptyLabel.Visible = #list == 0
	local crate = crateId and Config.Crates[crateId]
	emptyLabel.Text = if crate and rarity then string.format("You have no %s influencers from the %s.", rarity, crate.Name) else ""
end

function render()
	cleanPicks()
	renderCrates()
	renderRarities()
	renderInfo()
	renderGrid()
	local n = pickedCount()
	goBtn.Text = if waiting then "TRADING..." else string.format("TRADE UP  %d/%d", n, Rules.Cost)
	Theme.SetButtonEnabled(goBtn, n == Rules.Cost and not waiting)
	Theme.SetButtonEnabled(autoBtn, not waiting and rarity ~= nil)
end

----------------------------------------------------------------------
-- Actions
----------------------------------------------------------------------
local function autoFill()
	if not crateId or not rarity then
		return
	end
	picks = Rules.AutoPick(owned(), crateId, rarity)
	local n = pickedCount()
	if n < Rules.Cost then
		ctx.Toast(
			if Rules.Count(owned(), crateId, rarity) >= Rules.Cost
				then "Auto fill skips mutated influencers. Tap them to add them yourself."
				else string.format("You need %d more.", Rules.Cost - n),
			Theme.Colors.Orange
		)
	end
	render()
end

local function confirm()
	local id, r = crateId, rarity
	if waiting or not id or not r or pickedCount() ~= Rules.Cost then
		return
	end
	-- who disappears completely and who loses a star
	local gone, starsLost, mutated = {}, 0, 0
	for uid, n in picks do
		local rec = owned()[uid]
		local copies = Config.SanitizeCopies(rec.Copies)
		if (rec.Mutation or "Normal") ~= "Normal" then
			mutated += n
		end
		if n >= copies then
			table.insert(gone, Config.Influencers[rec.Id].Name)
		elseif Config.StarsFromCopies(copies - n) < Config.StarsFromCopies(copies) then
			starsLost += 1
		end
	end
	table.sort(gone)
	local lines = { string.format("%d %s for 1 %s.", Rules.Cost, r, Rules.NextRarity(id, r) :: string) }
	if #gone > 0 then
		table.insert(lines, "You lose: " .. table.concat(gone, ", ", 1, math.min(3, #gone)) .. (if #gone > 3 then string.format(" +%d more", #gone - 3) else ""))
	end
	if starsLost > 0 then
		table.insert(lines, string.format("%d drop%s in stars.", starsLost, if starsLost == 1 then "s" else ""))
	end
	if mutated > 0 then
		table.insert(lines, string.format("%d of them mutated!", mutated))
	end
	table.insert(lines, "Your Index stays.")
	local send = table.clone(picks)
	ctx.Confirm("TRADE UP?", table.concat(lines, "\n"), "TRADE UP", Theme.Colors.Green, function()
		if waiting then
			return
		end
		waiting = true
		render()
		ctx.Fire("TradeUp", id, r, send)
		task.delay(6, function() -- no answer: unlock the button
			if waiting then
				waiting = false
				render()
			end
		end)
	end)
end

local function showResult(result: any)
	local inf = Config.Influencers[result.Id]
	if not inf then
		return
	end
	clear(reveal)
	reveal.Visible = true
	local color = Theme.RarityColor(result.Rarity)
	local box = Theme.new("Frame", {
		BackgroundColor3 = Theme.Colors.Bg,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(400, 360),
		ZIndex = 31,
		Parent = reveal,
	})
	Theme.Corner(box, 20)
	Theme.Stroke(box, color, 5)
	Theme.Gradient(box, Theme.Darken(Theme.RarityBg(result.Rarity), 0.6), Theme.Colors.Bg, 90)
	local pop = Theme.new("UIScale", { Scale = 0.4, Parent = box })
	Theme.Tween(pop, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
	local mut = if result.Mutation ~= "Normal" then result.Mutation .. " " else ""
	Theme.Label({
		Text = if result.IsNew then "NEW IN INDEX!" elseif result.StarUp then string.format("UPGRADED TO %d★!", result.Stars) else "DUPLICATE!",
		TextSize = 28,
		TextColor3 = if result.IsNew then Theme.Colors.Cyan else Config.Stars.Color,
		TextStrokeTransparency = 0,
		Position = UDim2.fromOffset(0, 14),
		Size = UDim2.new(1, 0, 0, 36),
		Parent = box,
	})
	local av = Theme.Avatar(box, result.Id, UDim2.fromOffset(120, 140), result.Mutation)
	av.AnchorPoint = Vector2.new(0.5, 0)
	av.Position = UDim2.new(0.5, 0, 0, 58)
	Theme.Label({
		Text = mut .. inf.Name,
		TextSize = 30,
		TextWrapped = true,
		TextStrokeTransparency = 0,
		Position = UDim2.fromOffset(10, 202),
		Size = UDim2.new(1, -20, 0, 44),
		Parent = box,
	})
	Theme.Label({
		Text = string.upper(result.Rarity) .. "   " .. Config.StarText(result.Stars),
		TextSize = 20,
		TextColor3 = color,
		TextStrokeTransparency = 0,
		Position = UDim2.fromOffset(0, 248),
		Size = UDim2.new(1, 0, 0, 28),
		Parent = box,
	})
	Theme.Button({
		Text = "NICE!",
		Color = Theme.Colors.Green,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -16),
		Size = UDim2.fromOffset(200, 52),
		TextSize = 24,
		Parent = box,
		Callback = function()
			reveal.Visible = false
		end,
	})
	local order = Theme.RarityOrder(result.Rarity)
	Theme.PlaySound(if order >= 5 then "WinLegendary" elseif order >= 4 then "WinEpic" else "WinRare")
end

----------------------------------------------------------------------
-- Init
----------------------------------------------------------------------
function TradeUp.Init(c: any)
	ctx = c
	panel = Theme.Panel(ctx.Gui, { Title = "TRADE UP", Color = ACCENT, Width = 920, Height = 640 })
	ctx.RegisterPanel("TradeUp", panel)
	local content = panel.Content

	crateList = Theme.Scroller(content, { Size = UDim2.new(0, SIDE, 1, 0) })
	Theme.List(crateList, 8)

	local right = Theme.new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(SIDE + 10, 0),
		Size = UDim2.new(1, -SIDE - 10, 1, 0),
		Parent = content,
	})
	rarityRow = Theme.new("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 66),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.X,
		ScrollingDirection = Enum.ScrollingDirection.X,
		ScrollBarThickness = 5,
		Parent = right,
	})
	Theme.Padding(rarityRow, 5)
	Theme.List(rarityRow, 8, true)

	infoLabel = Theme.Label({
		Text = "",
		TextSize = 18,
		TextWrapped = true,
		TextStrokeTransparency = 0.2,
		Position = UDim2.fromOffset(0, 68),
		Size = UDim2.new(1, 0, 0, 46),
		Parent = right,
	})
	grid = Theme.Scroller(right, {
		BackgroundColor3 = Theme.Colors.BgLight,
		BackgroundTransparency = 0,
		Position = UDim2.fromOffset(0, 118),
		Size = UDim2.new(1, 0, 1, -184),
	})
	Theme.Corner(grid, 12)
	Theme.new("UIGridLayout", {
		CellSize = UDim2.fromOffset(104, 140),
		CellPadding = UDim2.fromOffset(8, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = grid,
	})
	emptyLabel = Theme.Label({
		Text = "",
		TextSize = 20,
		TextWrapped = true,
		TextColor3 = Theme.Colors.SubText,
		Position = UDim2.fromOffset(10, 128),
		Size = UDim2.new(1, -20, 0, 80),
		Visible = false,
		Parent = right,
	})
	autoBtn = Theme.Button({
		Text = "AUTO FILL",
		Color = Theme.Colors.Blue,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 2, 1, -2),
		Size = UDim2.fromOffset(160, 54),
		TextSize = 20,
		Parent = right,
		Callback = autoFill,
	})
	Theme.Button({
		Text = "CLEAR",
		Color = Theme.Colors.Grey,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 172, 1, -2),
		Size = UDim2.fromOffset(110, 54),
		TextSize = 20,
		Parent = right,
		Callback = function()
			picks = {}
			render()
		end,
	})
	goBtn = Theme.Button({
		Text = "TRADE UP",
		Color = Theme.Colors.Green,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -2, 1, -2),
		Size = UDim2.new(1, -296, 0, 54),
		TextSize = 24,
		Parent = right,
		Callback = confirm,
	})

	-- covers the whole window and swallows clicks while the result is shown
	reveal = Theme.new("TextButton", {
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.35,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		ZIndex = 30,
		Parent = panel.Frame,
	})
	Theme.Corner(reveal, 22)

	table.insert(panel.OnOpen, function()
		reveal.Visible = false
		-- open on the crate with the most ready trade-ups
		local best, bestReady = nil, -1
		for _, crate in Rules.Crates() do
			local n = readyCount(crate.Id)
			if n > bestReady then
				best, bestReady = crate.Id, n
			end
		end
		if best and (not crateId or bestReady > 0 and readyCount(crateId) == 0) then
			selectCrate(best)
		else
			render()
		end
	end)

	-- the snapshot can arrive every second: redraw only when influencers changed
	ctx.SnapshotChanged:Connect(function()
		local keys = {}
		for uid, r in owned() do
			if type(r) == "table" then
				table.insert(keys, uid .. "x" .. tostring(r.Copies or 1) .. (if r.Favorite then "*" else ""))
			end
		end
		table.sort(keys)
		local key = table.concat(keys, ",")
		if key ~= lastKey then
			lastKey = key
			if panel.IsOpen then
				render()
			end
		end
	end)

	task.spawn(function()
		Remotes.Event("TradeUp").OnClientEvent:Connect(function(result: any)
			waiting = false
			if type(result) == "table" then
				picks = {}
			end
			if panel.IsOpen then
				render()
				if type(result) == "table" then
					showResult(result)
				end
			end
		end)
	end)
end

return TradeUp
