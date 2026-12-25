-- Trade-up panel (TradeUpService): a few influencers of one rarity from one crate -> 1 of the next rarity.
--    How many = Rules.Cost(crate, rarity), half of the influencers of that rarity in that crate.
--  * Left: crates (with how many trade-ups are ready). Top: rarities of that crate.
--  * Grid: your influencers that fit. Tap a card = add one copy (tap again for more, after the last copy
--    it goes back to 0). AUTO FILL takes spare duplicates first and never mutated ones.
--  * A small line above the buttons says who you lose for good.
--  * TRADE UP closes this window and opens the wheel of fortune (UI/TradeUpWheel). Its SPIN button sends the trade.
-- Rules live in Shared/TradeUp, the server checks everything again.
--  * TradeUp.OpenTest() (test stand in the showroom): same window and wheel on a made-up inventory. It never
--    talks to the server, so nothing real is taken or given.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Rules = require(Shared:WaitForChild("TradeUp"))
local Vacations = require(Shared:WaitForChild("Vacations"))
local Theme = require(script.Parent.Theme)
local Wheel = require(script.Parent.TradeUpWheel)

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
local lossLabel: TextLabel
local autoBtn: TextButton
local goBtn: TextButton

local crateId: string? = nil
local rarity: string? = nil
local picks: { [string]: number } = {}
local lastKey = ""
-- test mode: { Influencers, Discovered }, nil = the player's real inventory
local sandbox: any = nil
local toWheel = false -- the window closes only to show the wheel, so test mode goes on

local render: () -> ()

local function clear(container: Instance)
	for _, ch in container:GetChildren() do
		if ch:IsA("GuiObject") then
			ch:Destroy()
		end
	end
end

local function owned(): { [string]: any }
	return Vacations.Home(sandbox or ctx.Snapshot, Theme.Now())
end

local function discovered(): { [string]: boolean }
	local s = sandbox or ctx.Snapshot
	return if s and type(s.Discovered) == "table" then s.Discovered else {}
end

local function pickedCount(): number
	local n = 0
	for _, c in picks do
		n += c
	end
	return n
end

-- price of the selected trade-up
local function cost(): number
	return if crateId and rarity then Rules.Cost(crateId, rarity) else Rules.MinCost
end

local function readyCount(id: string): number
	local n = 0
	for _, r in Rules.Rarities(id) do
		if Rules.NextRarity(id, r) and Rules.Count(owned(), id, r) >= Rules.Cost(id, r) then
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
			local n = math.min(Rules.Count(owned(), id, r) / Rules.Cost(id, r), 1)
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
				Text = string.format("%s\n%d/%d", string.upper(r), n, Rules.Cost(crateId, r)),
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
				stroke.Color = if n >= Rules.Cost(crateId, r) then Theme.Colors.Green else Theme.RarityColor(r)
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
		then string.format("Spin the wheel: %d of %d are NEW for your Index!", missing, #pool)
		else "Spin the wheel: you found them all, so you get a duplicate for stars."
	local same: string? = nil
	for uid in picks do
		local rec = owned()[uid]
		local m = rec and rec.Mutation or "Normal"
		same = if same == nil or same == m then m else "Normal"
	end
	if same and same ~= "Normal" then
		tail ..= if pickedCount() == cost()
			then string.format("  All %s: the result is %s too!", same, same)
			else string.format("  Pick %d %s ones to keep the mutation.", cost(), same)
	end
	infoLabel.Text = string.format("%d %s  >  1 %s\n%s", cost(), string.upper(rarity), string.upper(nextRarity), tail)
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
		if rec.Favorite then
			Theme.PlaySound("Error", 0.3)
			ctx.Toast("Favorites are protected. Unstar it in the Inventory first.", Theme.Colors.Orange)
			return
		end
		local cur = picks[rec.Uid] or 0
		if cur >= copies then
			picks[rec.Uid] = nil
		elseif pickedCount() >= cost() then
			if cur == 0 then
				Theme.PlaySound("Error", 0.3)
				ctx.Toast(string.format("You already picked %d!", cost()), Theme.Colors.Orange)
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

-- who disappears completely and who loses a star
local function lossText(): string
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
	local parts = {}
	if #gone > 0 then
		table.insert(parts, "You lose " .. table.concat(gone, ", ", 1, math.min(3, #gone)) .. (if #gone > 3 then string.format(" +%d more", #gone - 3) else ""))
	end
	if starsLost > 0 then
		table.insert(parts, string.format("%d lose%s a star", starsLost, if starsLost == 1 then "s" else ""))
	end
	if mutated > 0 then
		table.insert(parts, string.format("%d mutated!", mutated))
	end
	return table.concat(parts, "  •  ")
end

function render()
	cleanPicks()
	renderCrates()
	renderRarities()
	renderInfo()
	renderGrid()
	local n = pickedCount()
	lossLabel.Text = lossText()
	goBtn.Text = string.format("TRADE UP  %d/%d", n, cost())
	Theme.SetButtonEnabled(goBtn, n == cost())
	Theme.SetButtonEnabled(autoBtn, rarity ~= nil)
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
	if n < cost() then
		ctx.Toast(
			if Rules.Count(owned(), crateId, rarity) >= cost()
				then "Auto fill skips mutated influencers. Tap them to add them yourself."
				else string.format("You need %d more.", cost() - n),
			Theme.Colors.Orange
		)
	end
	render()
end

-- Made-up inventory: 4 copies of everyone, plus one Gold stack per crate and rarity that is big enough
-- for a whole trade-up. Every second influencer counts as found, so the wheel shows both kinds of fields.
local function newSandbox(): any
	local inv, known = {}, {}
	local n = 0
	for _, crate in Rules.Crates() do
		for _, r in Rules.Rarities(crate.Id) do
			for i, id in Rules.Pool(crate.Id, r) do
				n += 1
				inv["test_" .. n] = { Id = id, Mutation = "Normal", Copies = 4 }
				known[id] = n % 2 == 0 or nil
				if i == 1 then
					inv["test_gold_" .. n] = { Id = id, Mutation = "Gold", Copies = Rules.Cost(crate.Id, r) }
				end
			end
		end
	end
	return { Influencers = inv, Discovered = known }
end

-- what TradeUpService does, but on the made-up inventory
local function sandboxTrade(box: any, id: string, r: string, send: { [string]: number }): any
	local inv = box.Influencers
	local nextRarity, mutation = Rules.Check(inv, id, r, send)
	if not nextRarity then
		ctx.Toast(mutation, Theme.Colors.Orange)
		return nil
	end
	for uid, n in send do
		local left = Config.SanitizeCopies(inv[uid].Copies) - n
		if left > 0 then
			inv[uid].Copies = left
		else
			inv[uid] = nil
		end
	end
	local pool = Rules.Pool(id, nextRarity)
	local won = pool[math.random(1, #pool)]
	local rec: any = nil
	for _, other in inv do
		if other.Id == won and other.Mutation == mutation then
			rec = other
			break
		end
	end
	local before = if rec then Config.StarsFromCopies(rec.Copies) else 0
	if rec then
		rec.Copies = Config.SanitizeCopies(rec.Copies + 1)
	else
		rec = { Id = won, Mutation = mutation, Copies = 1 }
		inv["test_won_" .. tostring(os.clock())] = rec
	end
	local isNew = not box.Discovered[won]
	box.Discovered[won] = true
	local stars = Config.StarsFromCopies(rec.Copies)
	return { Id = won, Mutation = mutation, Rarity = nextRarity, IsNew = isNew, Copies = rec.Copies, Stars = stars, StarUp = before > 0 and stars > before, Cash = 0 }
end

local function openWheel()
	local id, r = crateId, rarity
	if not id or not r or pickedCount() ~= cost() then
		return
	end
	local nextRarity = Rules.NextRarity(id, r) :: string
	local pool = Rules.Pool(id, nextRarity)
	local send = table.clone(picks)
	local box = sandbox
	toWheel = true
	panel:Close()
	toWheel = false
	Wheel.Open({
		Rarity = nextRarity,
		Pool = pool,
		Known = table.clone(discovered()),
		Test = box ~= nil,
		OnSpin = function()
			if box then
				task.delay(0.3, function()
					local result = sandboxTrade(box, id, r, send)
					if result then
						picks = {}
					end
					Wheel.Answer(result)
				end)
				return
			end
			ctx.Fire("TradeUp", id, r, send)
		end,
		OnClose = function()
			ctx.OpenPanel("TradeUp")
			if not panel.IsOpen then
				sandbox = nil -- something else took the screen: never leave the fake inventory behind
			end
		end,
	})
end

----------------------------------------------------------------------
-- Init
----------------------------------------------------------------------
function TradeUp.Init(c: any)
	ctx = c
	Wheel.Init(c)
	panel = Theme.Panel(ctx.Gui, { Title = "🔄 TRADE UP", Color = ACCENT, Width = 920, Height = 640 })
	ctx.RegisterPanel("TradeUp", panel)
	-- leaving the window ends test mode
	local close = panel.Close
	function panel.Close(self: any)
		close(self)
		if sandbox and not toWheel then
			sandbox = nil
			picks = {}
			panel.Title.Text = "TRADE UP"
		end
	end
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
		Size = UDim2.new(1, 0, 1, -206),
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
	lossLabel = Theme.Label({
		Text = "",
		TextSize = 14,
		Font = Theme.FontBold,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextColor3 = Theme.Colors.SubText,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 4, 1, -60),
		Size = UDim2.new(1, -8, 0, 22),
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
		Callback = openWheel,
	})

	table.insert(panel.OnOpen, function()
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
	ctx.SnapshotChanged:Connect(function(_, changed)
		if changed and not changed.Influencers and not changed.Vacation then
			return
		end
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
			if type(result) == "table" then
				picks = {}
			end
			Wheel.Answer(result)
		end)
	end)
end

-- Test stand: opens the window on a fresh made-up inventory.
function TradeUp.OpenTest()
	if panel.IsOpen or Wheel.IsOpen() or ctx.IsOpeningCrate and ctx.IsOpeningCrate() then
		return
	end
	sandbox = newSandbox()
	picks = {}
	crateId, rarity = nil, nil
	panel.Title.Text = "TRADE UP (TEST)"
	ctx.OpenPanel("TradeUp")
end

return TradeUp
