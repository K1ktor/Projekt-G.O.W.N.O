-- Crate opening: CS:GO-style horizontal reel, lands on index 25, rarity flash, result card.
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Theme = require(script.Parent.Theme)

local CrateOpening = {}

local WIN_INDEX = 25
local ITEM_W = 140
local ITEM_H = 170
local GAP = 8
local STEP = ITEM_W + GAP
local WINDOW_W = 900
local SPIN_TIME = 5.6

local ctx: any
local overlay: Frame
local stage: Frame
local titleLabel: TextLabel
local reelWindow: Frame
local strip: Frame
local skipBtn: TextButton
local resultHolder: Frame

local queue: { { crateId: string, result: any, reelIds: { string }? } } = {}
local busy = false
local skipRequested = false

function CrateOpening.IsBusy(): boolean
	return busy
end

----------------------------------------------------------------------
-- Fallback reel generation (if server did not send reelIds)
----------------------------------------------------------------------
local function randomIdForCrate(crate: any): string
	local total = 0
	for _, w in crate.Odds do
		total += w
	end
	local r = math.random() * total
	local rarity = "Common"
	for _, name in Config.RarityList do
		local w = crate.Odds[name]
		if w then
			r -= w
			if r <= 0 then
				rarity = name
				break
			end
		end
	end
	local pool = {}
	for _, inf in Config.InfluencerList do
		if inf.Rarity == rarity then
			table.insert(pool, inf.Id)
		end
	end
	if #pool == 0 then
		return Config.InfluencerList[1].Id
	end
	return pool[math.random(1, #pool)]
end

----------------------------------------------------------------------
-- Reel item
----------------------------------------------------------------------
local function makeItem(parent: Instance, id: string, index: number): Frame
	local inf = Config.Influencers[id]
	local rarity = inf and inf.Rarity or "Common"
	local rc = Theme.RarityBg(rarity)
	local item = Theme.new("Frame", {
		Name = "Item" .. index,
		BackgroundColor3 = Theme.Colors.Card,
		Position = UDim2.fromOffset((index - 1) * STEP, 0),
		Size = UDim2.fromOffset(ITEM_W, ITEM_H),
		Parent = parent,
	})
	Theme.Corner(item, 12)
	Theme.Stroke(item, rc, 3)
	Theme.new("UIGradient", {
		Color = ColorSequence.new(Theme.Colors.Card, Theme.Darken(rc, 0.35)),
		Rotation = 90,
		Parent = item,
	})
	Theme.Avatar(item, id, UDim2.fromOffset(72, 84)).Position = UDim2.new(0.5, -36, 0, 12)
	Theme.Label({
		Text = inf and inf.Name or id,
		TextSize = 16,
		TextStrokeTransparency = 0,
		Position = UDim2.fromOffset(4, 98),
		Size = UDim2.new(1, -8, 0, 38),
		Parent = item,
	})
	local bar = Theme.new("Frame", {
		BackgroundColor3 = rc,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 24),
		Parent = item,
	})
	Theme.Corner(bar, 10)
	Theme.Label({
		Text = string.upper(rarity),
		TextSize = 14,
		Font = Theme.FontBold,
		TextColor3 = if rarity == "Secret" then Color3.new(1, 1, 1) else Theme.Colors.White,
		TextStrokeTransparency = 0.2,
		Size = UDim2.fromScale(1, 1),
		Parent = bar,
	})
	return item
end

----------------------------------------------------------------------
-- Result card
----------------------------------------------------------------------
local function showResult(crate: any, result: any, onDone: () -> ())
	for _, ch in resultHolder:GetChildren() do
		if ch:IsA("GuiObject") then
			ch:Destroy()
		end
	end
	local inf = Config.Influencers[result.Id]
	local rarity = inf and inf.Rarity or "Common"
	local rc = Theme.RarityBg(rarity)
	local mut = Theme.Mutation(result.Mutation)

	resultHolder.Visible = true
	local card = Theme.new("Frame", {
		BackgroundColor3 = Theme.Colors.Bg,
		Size = UDim2.fromScale(1, 1),
		Parent = resultHolder,
	})
	Theme.Corner(card, 24)
	Theme.Stroke(card, rc, 6)
	Theme.Gradient(card, Theme.Darken(rc, 0.3), Theme.Colors.Bg, 90)
	local pop = Theme.new("UIScale", { Scale = 0.3, Parent = card })
	Theme.Tween(pop, 0.45, { Scale = 1 }, Enum.EasingStyle.Back)

	-- rotating rays behind avatar
	local rays = Theme.new("Frame", {
		BackgroundColor3 = rc,
		BackgroundTransparency = 0.6,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, 120),
		Size = UDim2.fromOffset(170, 170),
		Parent = card,
	})
	Theme.Corner(rays, 30)
	local rays2 = rays:Clone()
	rays2.Rotation = 45
	rays2.Parent = card
	task.spawn(function()
		while rays.Parent do
			rays.Rotation += 1
			rays2.Rotation += 1
			RunService.RenderStepped:Wait()
		end
	end)

	local av = Theme.Avatar(card, result.Id, UDim2.fromOffset(120, 140), result.Mutation)
	av.AnchorPoint = Vector2.new(0.5, 0.5)
	av.Position = UDim2.new(0.5, 0, 0, 120)
	av.ZIndex = 3

	Theme.Label({
		Text = inf and inf.Name or result.Id,
		TextSize = 40,
		TextColor3 = Theme.RarityColor(rarity),
		TextStrokeTransparency = 0,
		Position = UDim2.fromOffset(10, 212),
		Size = UDim2.new(1, -20, 0, 46),
		Parent = card,
	})
	local tagRow = Theme.new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 262),
		Size = UDim2.new(1, 0, 0, 34),
		Parent = card,
	})
	Theme.List(tagRow, 10, true, Enum.HorizontalAlignment.Center)
	local function tag(text: string, color: Color3)
		local t = Theme.new("Frame", {
			BackgroundColor3 = color,
			Size = UDim2.fromOffset(150, 34),
			Parent = tagRow,
		})
		Theme.Corner(t, 10)
		Theme.Stroke(t, Theme.Colors.Dark, 3)
		Theme.Label({ Text = text, TextSize = 18, Font = Theme.FontBold, TextStrokeTransparency = 0.2, Size = UDim2.fromScale(1, 1), Parent = t })
	end
	tag(string.upper(rarity), rc)
	if mut and mut.Name ~= "Normal" then
		tag("✨ " .. string.upper(mut.Name) .. " x" .. tostring(mut.Mult), mut.Color or Theme.Colors.Yellow)
	end

	Theme.Label({
		Text = "+" .. Theme.Money(Theme.RecordIncome(result)) .. "/s",
		TextSize = 34,
		TextColor3 = Theme.Colors.Cash,
		TextStrokeTransparency = 0,
		Position = UDim2.fromOffset(0, 302),
		Size = UDim2.new(1, 0, 0, 40),
		Parent = card,
	})
	Theme.Label({
		Text = inf and ('"' .. inf.Quote .. '"') or "",
		TextSize = 18,
		Font = Theme.FontBody,
		TextColor3 = Theme.Colors.SubText,
		Position = UDim2.fromOffset(20, 342),
		Size = UDim2.new(1, -40, 0, 26),
		Parent = card,
	})

	local finished = false
	local function finish()
		if finished then
			return
		end
		finished = true
		Theme.Tween(pop, 0.15, { Scale = 0.6 })
		task.wait(0.15)
		card:Destroy()
		resultHolder.Visible = false
		onDone()
	end

	Theme.Button({
		Text = "AWESOME!",
		Color = Theme.Colors.Green,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(0.5, -8, 1, -18),
		Size = UDim2.fromOffset(200, 58),
		TextSize = 26,
		Parent = card,
		Callback = function()
			task.spawn(finish)
		end,
	})
	local againText = if crate.RobuxProduct
		then "AGAIN R$ " .. tostring((Config.Products[crate.RobuxProduct] or {}).Price or "?")
		else "AGAIN " .. Theme.Money(crate.Price)
	Theme.Button({
		Text = againText,
		Color = if crate.RobuxProduct then Theme.Colors.Robux else Theme.Colors.Orange,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0.5, 8, 1, -18),
		Size = UDim2.fromOffset(200, 58),
		TextSize = 22,
		Parent = card,
		Callback = function()
			if crate.RobuxProduct then
				ctx.Fire("PromptPurchase", "Product", crate.RobuxProduct)
			else
				local s = ctx.Snapshot
				if s and (s.Cash or 0) < crate.Price then
					ctx.Toast("Not enough cash for another " .. crate.Name .. "!", Theme.Colors.Red)
					return
				end
				ctx.Fire("BuyCrate", crate.Id)
			end
			task.spawn(finish)
		end,
	})

	-- auto advance
	task.delay(if #queue > 0 then 2.5 else 12, function()
		task.spawn(finish)
	end)
end

----------------------------------------------------------------------
-- Spin
----------------------------------------------------------------------
local function play(entry: { crateId: string, result: any, reelIds: { string }? })
	busy = true
	skipRequested = false
	local crate = Config.Crates[entry.crateId] or Config.CrateList[1]
	local result = entry.result or {}
	local ids: { string } = {}
	if entry.reelIds then
		for i, id in entry.reelIds do
			ids[i] = id
		end
	end
	for i = 1, math.max(30, WIN_INDEX + 4) do
		if not ids[i] or not Config.Influencers[ids[i]] then
			ids[i] = randomIdForCrate(crate)
		end
	end
	if result.Id and Config.Influencers[result.Id] then
		ids[WIN_INDEX] = result.Id
	else
		result.Id = ids[WIN_INDEX]
	end

	ctx.CloseAll()
	overlay.Visible = true
	overlay.BackgroundTransparency = 1
	Theme.Tween(overlay, 0.25, { BackgroundTransparency = 0.35 })
	stage.Visible = true
	titleLabel.Text = "Opening " .. crate.Name .. "..."
	titleLabel.TextColor3 = Theme.Lighten(crate.Color, 0.4)
	skipBtn.Visible = true

	strip:ClearAllChildren()
	for i, id in ids do
		makeItem(strip, id, i)
	end

	local center = WINDOW_W / 2
	local function xFor(index: number, offset: number): number
		return center - ((index - 1) * STEP + ITEM_W / 2 + offset)
	end
	local startX = xFor(3, 0)
	local endX = xFor(WIN_INDEX, (math.random() - 0.5) * (ITEM_W - 24))
	strip.Position = UDim2.fromOffset(startX, 0)

	local t0 = os.clock()
	local lastIdx = -1
	while true do
		local t = math.clamp((os.clock() - t0) / SPIN_TIME, 0, 1)
		if skipRequested then
			t = 1
		end
		local e = 1 - (1 - t) ^ 4.2
		local x = startX + (endX - startX) * e
		strip.Position = UDim2.fromOffset(x, 0)
		local idx = math.floor((center - x) / STEP)
		if idx ~= lastIdx then
			lastIdx = idx
			if not skipRequested then
				Theme.PlaySound("Tick", 0.25, 1 + (1 - t) * 0.4)
			end
		end
		if t >= 1 then
			break
		end
		RunService.RenderStepped:Wait()
	end
	skipBtn.Visible = false

	-- settle exactly at chosen offset and highlight winner
	local winItem = strip:FindFirstChild("Item" .. WIN_INDEX) :: Frame?
	local inf = Config.Influencers[result.Id]
	local rarity = inf and inf.Rarity or "Common"
	local rc = Theme.RarityBg(rarity)
	local order = Theme.RarityOrder(rarity)
	if winItem then
		winItem.ZIndex = 5
		local sc = Theme.new("UIScale", { Parent = winItem })
		Theme.Tween(sc, 0.3, { Scale = 1.15 }, Enum.EasingStyle.Back)
	end
	ctx.Effects.Flash(rc, if order >= 5 then 0.85 else 0.55, 0.7)
	if order >= 4 then
		Theme.PlaySound("Win", 0.6)
	else
		Theme.PlaySound("Ping", 0.6, 1.2)
	end
	if order >= 5 then
		ctx.Effects.Confetti(order * 12, { rc, Theme.Colors.Yellow, Theme.Colors.White })
	end
	if order >= 6 then
		ctx.Effects.Shake(0.8, 1.5)
	end
	task.wait(0.7)
	stage.Visible = false

	showResult(crate, result, function()
		if #queue > 0 then
			play(table.remove(queue, 1) :: any)
		else
			Theme.Tween(overlay, 0.2, { BackgroundTransparency = 1 })
			task.wait(0.2)
			overlay.Visible = false
			busy = false
		end
	end)
end

function CrateOpening.Play(crateId: string, result: any, reelIds: { string }?)
	local entry = { crateId = crateId, result = result, reelIds = reelIds }
	if busy then
		table.insert(queue, entry)
		return
	end
	task.spawn(play, entry)
end

----------------------------------------------------------------------
function CrateOpening.Init(c: any)
	ctx = c
	overlay = Theme.new("Frame", {
		Name = "CrateOpening",
		BackgroundColor3 = Color3.fromRGB(5, 0, 15),
		BackgroundTransparency = 0.35,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		Active = true,
		ZIndex = 40,
		Parent = ctx.Gui,
	})

	stage = Theme.new("Frame", {
		Name = "Stage",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(WINDOW_W, 360),
		Visible = false,
		Parent = overlay,
	})
	Theme.AutoScale(stage, WINDOW_W + 20, 370)

	titleLabel = Theme.Label({
		Text = "Opening...",
		TextSize = 44,
		TextStrokeTransparency = 0,
		Size = UDim2.new(1, 0, 0, 56),
		Parent = stage,
	})

	reelWindow = Theme.new("Frame", {
		Name = "Reel",
		BackgroundColor3 = Theme.Colors.Dark,
		ClipsDescendants = true,
		Position = UDim2.fromOffset(0, 70),
		Size = UDim2.fromOffset(WINDOW_W, ITEM_H + 30),
		Parent = stage,
	})
	Theme.Corner(reelWindow, 18)
	Theme.Stroke(reelWindow, Theme.Colors.Yellow, 5)
	strip = Theme.new("Frame", {
		Name = "Strip",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(STEP * 32, ITEM_H),
		Parent = Theme.new("Frame", {
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(0, 15),
			Size = UDim2.new(1, 0, 0, ITEM_H),
			Parent = reelWindow,
		}),
	})
	-- edge fades
	for i, x in { 0, 1 } do
		local fade = Theme.new("Frame", {
			BackgroundColor3 = Theme.Colors.Dark,
			AnchorPoint = Vector2.new(x, 0),
			Position = UDim2.fromScale(x, 0),
			Size = UDim2.new(0, 140, 1, 0),
			BorderSizePixel = 0,
			ZIndex = 6,
			Parent = reelWindow,
		})
		Theme.new("UIGradient", {
			Transparency = NumberSequence.new(if i == 1 then 0 else 1, if i == 1 then 1 else 0),
			Parent = fade,
		})
	end
	-- center marker
	local marker = Theme.new("Frame", {
		BackgroundColor3 = Theme.Colors.Yellow,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 70 - 6),
		Size = UDim2.fromOffset(6, ITEM_H + 42),
		BorderSizePixel = 0,
		ZIndex = 8,
		Parent = stage,
	})
	Theme.Corner(marker, 3)
	Theme.Label({
		Text = "▼",
		TextSize = 34,
		TextColor3 = Theme.Colors.Yellow,
		TextStrokeTransparency = 0,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 0, 74),
		Size = UDim2.fromOffset(40, 34),
		ZIndex = 9,
		Parent = stage,
	})
	Theme.Label({
		Text = "▲",
		TextSize = 34,
		TextColor3 = Theme.Colors.Yellow,
		TextStrokeTransparency = 0,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 70 + ITEM_H + 26),
		Size = UDim2.fromOffset(40, 34),
		ZIndex = 9,
		Parent = stage,
	})

	skipBtn = Theme.Button({
		Text = "SKIP ⏩",
		Color = Theme.Colors.Grey,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 70 + ITEM_H + 62),
		Size = UDim2.fromOffset(160, 50),
		TextSize = 22,
		Parent = stage,
		Callback = function()
			skipRequested = true
		end,
	})

	resultHolder = Theme.new("Frame", {
		Name = "Result",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(500, 460),
		Visible = false,
		Parent = overlay,
	})
	Theme.AutoScale(resultHolder, 500, 470)

	ctx.IsOpeningCrate = CrateOpening.IsBusy
end

return CrateOpening
