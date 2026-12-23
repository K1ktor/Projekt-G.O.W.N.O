-- Crate shop: Robux crates on top, then a gap and the cash crates below, each with odds per rarity.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Theme = require(script.Parent.Theme)

local CrateShop = {}

local ctx: any
local panel: any
local robuxParts: { GuiObject } = {} -- header, grid and gap of the Robux crates
local cards: { [string]: { buy: TextButton, odds: Frame, crate: any } } = {}

-- Returns ordered { {rarity, percent} } for a crate with the player's luck multiplier applied (1 = none).
function CrateShop.ComputeOdds(crate: any, luck: number?): { { rarity: string, percent: number } }
	local total = 0
	local weights = {}
	for _, rarity in Config.RarityList do
		local w = crate.Odds[rarity]
		if w and w > 0 then
			w *= Config.LuckWeightMult(Config.Rarities[rarity].Order, luck)
			weights[rarity] = w
			total += w
		end
	end
	local out = {}
	for _, rarity in Config.RarityList do
		local w = weights[rarity]
		if w then
			table.insert(out, { rarity = rarity, percent = w / total * 100 })
		end
	end
	return out
end

local function formatPercent(p: number): string
	if p >= 10 then
		return string.format("%.0f%%", p)
	elseif p >= 1 then
		return (string.format("%.1f%%", p):gsub("%.0%%", "%%"))
	end
	return (string.format("%.2f%%", p):gsub("0+%%$", "%%"))
end

CrateShop.FormatPercent = formatPercent

function CrateShop.FillOdds(oddsFrame: Frame, crate: any, luck: number)
	for _, c in oddsFrame:GetChildren() do
		if c:IsA("Frame") then
			c:Destroy()
		end
	end
	for i, entry in CrateShop.ComputeOdds(crate, luck) do
		local row = Theme.new("Frame", {
			BackgroundColor3 = Theme.Colors.Dark,
			BackgroundTransparency = 0.45,
			Size = UDim2.new(1, 0, 0, 20),
			LayoutOrder = i,
			Parent = oddsFrame,
		})
		Theme.Corner(row, 6)
		local dot = Theme.new("Frame", {
			BackgroundColor3 = Theme.RarityBg(entry.rarity),
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 5, 0.5, 0),
			Size = UDim2.fromOffset(10, 10),
			Parent = row,
		})
		Theme.Corner(dot, 5)
		if entry.rarity == "Secret" then
			Theme.Stroke(dot, Color3.new(1, 1, 1), 1)
		end
		Theme.Label({
			Text = entry.rarity,
			TextSize = 14,
			Font = Theme.FontBody,
			TextColor3 = Theme.RarityColor(entry.rarity),
			TextXAlignment = Enum.TextXAlignment.Left,
			Position = UDim2.fromOffset(20, 0),
			Size = UDim2.new(0.6, -20, 1, 0),
			Parent = row,
		})
		Theme.Label({
			Text = formatPercent(entry.percent),
			TextSize = 14,
			Font = Theme.FontBody,
			TextXAlignment = Enum.TextXAlignment.Right,
			Position = UDim2.new(0.6, 0, 0, 0),
			Size = UDim2.new(0.4, -6, 1, 0),
			Parent = row,
		})
	end
end

-- Roblox rules: this player may not buy random items for Robux (PaidPolicyService)
function CrateShop.RobuxOff(): boolean
	return Players.LocalPlayer:GetAttribute("PaidRandomOff") == true
end

function CrateShop.PriceText(crate: any): string
	if crate.PriceLabel then
		return crate.PriceLabel
	end
	if crate.RewardOnly then
		return "👥 INVITE FRIENDS"
	end
	if crate.RobuxProduct then
		if CrateShop.RobuxOff() then
			return "NOT AVAILABLE"
		end
		local s = ctx and ctx.Snapshot
		local live = s and type(s.LivePrices) == "table" and type(s.LivePrices.Products) == "table" and s.LivePrices.Products[crate.RobuxProduct] or nil
		if type(live) == "number" and live > 0 then
			return "R$ " .. tostring(live)
		end
		local prod = Config.Products[crate.RobuxProduct]
		return "R$ " .. tostring(prod and prod.Price or "?")
	end
	return "BUY " .. Theme.Money(crate.Price)
end

function CrateShop.Buy(crate: any)
	if crate.PriceLabel then
		ctx.Toast("🛥️ Take the flying yacht to Billionaire Bay! It leaves from the pier in the north of Creator Island.", Theme.Colors.Yellow)
		return
	end
	if crate.RewardOnly then
		if ctx.Panels.Invite then
			ctx.OpenPanel("Invite")
		end
		return
	end
	if crate.RobuxProduct then
		ctx.Fire("PromptPurchase", "Product", crate.RobuxProduct)
		return
	end
	local s = ctx.Snapshot
	local need = tonumber(crate.RequiresRebirths) or 0
	if need > 0 and (s and s.Rebirths or 0) < need then
		ctx.Toast(string.format("♻️ %s unlocks at Rebirth %d!", crate.Name, need), Theme.Colors.Pink)
		return
	end
	if s and (s.Cash or 0) < crate.Price then
		ctx.Toast("Not enough cash! You need " .. Theme.Money(crate.Price - (s.Cash or 0)) .. " more.", Theme.Colors.Red)
		return
	end
	ctx.Fire("BuyCrate", crate.Id)
	panel:Close()
end

local function makeCard(parent: Instance, crate: any)
	local card = Theme.new("Frame", {
		Name = crate.Id,
		BackgroundColor3 = Theme.Colors.Card,
		LayoutOrder = crate.Order or 0,
		Parent = parent,
	})
	Theme.Corner(card, 18)
	local stroke = Theme.Stroke(card, Theme.Lighten(crate.Color, 0.1), 4)
	Theme.Gradient(card, Theme.Colors.CardLight, Theme.Colors.Bg, 90)
	if crate.RobuxProduct then
		stroke.Color = Theme.Colors.Yellow
	elseif crate.RewardOnly then
		stroke.Color = Color3.fromRGB(60, 220, 255)
	end

	-- crate "box" icon
	local box = Theme.new("Frame", {
		BackgroundColor3 = crate.Color,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 12),
		Size = UDim2.fromOffset(78, 78),
		Rotation = -6,
		Parent = card,
	})
	Theme.Corner(box, 14)
	Theme.Stroke(box, Theme.Colors.Dark, 3)
	Theme.Gradient(box, Theme.Lighten(crate.Color, 0.35), Theme.Darken(crate.Color, 0.3), 45)
	Theme.new("Frame", {
		BackgroundColor3 = Theme.Lighten(crate.Color, 0.6),
		BackgroundTransparency = 0.2,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, 0, 0, 12),
		BorderSizePixel = 0,
		Parent = box,
	})
	Theme.Label({
		Text = if crate.RobuxProduct then "⭐" else "?",
		TextSize = 40,
		TextColor3 = Color3.new(1, 1, 1),
		TextStrokeTransparency = 0,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 2,
		Parent = box,
	})
	-- model 3D skrzynki w ViewportFrame (fallback: płaska ikonka powyżej)
	pcall(function()
		local CrateModels = require(ReplicatedStorage.Shared.CrateModels)
		local vp = Instance.new("ViewportFrame")
		vp.Name = "Crate3D"
		vp.BackgroundTransparency = 1
		vp.AnchorPoint = Vector2.new(0.5, 0.5)
		vp.Position = UDim2.fromScale(0.5, 0.5)
		vp.Size = UDim2.fromScale(1.35, 1.35)
		vp.Ambient = Color3.fromRGB(170, 170, 180)
		vp.LightColor = Color3.new(1, 1, 1)
		vp.LightDirection = Vector3.new(-1, -1.5, -1)
		vp.ZIndex = 3
		local model = CrateModels.Build(crate.Id, 4)
		model.Parent = vp
		local cf, ext = model:GetBoundingBox()
		local cam = Instance.new("Camera")
		cam.FieldOfView = 30
		local dist = math.max(ext.X, ext.Y, ext.Z) * 2.4
		cam.CFrame = CFrame.lookAt(cf.Position + Vector3.new(-0.55, 0.45, -1).Unit * dist, cf.Position)
		cam.Parent = vp
		vp.CurrentCamera = cam
		vp.Parent = box.Parent
		vp.Position = box.Position + UDim2.fromOffset(0, 39)
		vp.AnchorPoint = Vector2.new(0.5, 0.5)
		vp.Size = UDim2.fromOffset(100, 100)
		box.Visible = false
	end)

	Theme.Label({
		Text = crate.Name,
		TextSize = 21,
		TextStrokeTransparency = 0,
		TextColor3 = Theme.Lighten(crate.Color, 0.4),
		Position = UDim2.fromOffset(6, 96),
		Size = UDim2.new(1, -12, 0, 26),
		Parent = card,
	})
	local tags = {}
	if crate.Theme then
		table.insert(tags, string.upper(crate.Theme))
	end
	if crate.NoNormalMutation then
		table.insert(tags, "ALWAYS MUTATED")
	elseif crate.MutationBoost then
		table.insert(tags, "MUTATION x" .. tostring(crate.MutationBoost))
	end
	if crate.MapSpawnWeight and crate.MapSpawnWeight > 0 then
		table.insert(tags, "FREE ON MAP")
	end
	local tagLabel = Theme.Label({
		Text = if #tags > 0 then table.concat(tags, " • ") else " ",
		TextSize = 14,
		TextScaled = true,
		Font = Theme.FontBody,
		TextColor3 = Theme.Colors.Yellow,
		Position = UDim2.fromOffset(6, 122),
		Size = UDim2.new(1, -12, 0, 16),
		Parent = card,
	})
	Theme.new("UITextSizeConstraint", { MinTextSize = 9, MaxTextSize = 14, Parent = tagLabel })

	local odds = Theme.new("Frame", {
		Name = "Odds",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(10, 142),
		Size = UDim2.new(1, -20, 0, 160),
		Parent = card,
	})
	Theme.List(odds, 3)

	local timerBadge = Theme.new("Frame", {
		Name = "TimerBadge",
		BackgroundColor3 = Theme.Colors.GreenDark,
		BackgroundTransparency = 0.1,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 8),
		Size = UDim2.fromOffset(92, 24),
		ZIndex = 4,
		Parent = card,
	})
	Theme.Corner(timerBadge, 8)
	Theme.Stroke(timerBadge, Theme.Colors.Green, 2)
	local timerLbl = Theme.Label({
		Text = "⚡ INSTANT",
		TextSize = 13,
		Font = Theme.FontBold,
		TextColor3 = Theme.Colors.Cash,
		TextScaled = true,
		Position = UDim2.fromOffset(4, 0),
		Size = UDim2.new(1, -8, 1, 0),
		ZIndex = 5,
		Parent = timerBadge,
	})
	Theme.new("UITextSizeConstraint", { MaxTextSize = 13, MinTextSize = 9, Parent = timerLbl })

	local buy = Theme.Button({
		Text = CrateShop.PriceText(crate),
		Color = if crate.RobuxProduct then Theme.Colors.Robux else Theme.Colors.Green,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -10),
		Size = UDim2.new(1, -20, 0, 50),
		TextSize = 22,
		Parent = card,
		Callback = function()
			CrateShop.Buy(crate)
		end,
	})
	cards[crate.Id] = { buy = buy, odds = odds, crate = crate }
end

local function sectionHeader(parent: Instance, text: string, color: Color3, order: number): Frame
	local f = Theme.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 40),
		LayoutOrder = order,
		Parent = parent,
	})
	Theme.Label({
		Text = text,
		TextSize = 28,
		TextColor3 = color,
		TextStrokeTransparency = 0,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.fromScale(1, 1),
		Parent = f,
	})
	return f
end

local function crateGrid(parent: Instance, name: string, cardWidth: number, cardHeight: number, order: number): Frame
	local g = Theme.new("Frame", {
		Name = name,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order,
		Parent = parent,
	})
	Theme.new("UIGridLayout", {
		CellSize = UDim2.fromOffset(cardWidth, cardHeight),
		CellPadding = UDim2.fromOffset(14, 14),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Parent = g,
	})
	return g
end

local function refresh()
	local s = ctx.Snapshot
	local lp = Players.LocalPlayer
	for _, part in robuxParts do
		part.Visible = not CrateShop.RobuxOff()
	end
	local luck = tonumber(lp and lp:GetAttribute("Luck")) or 1
	for _, entry in cards do
		CrateShop.FillOdds(entry.odds, entry.crate, luck)
		local need = tonumber(entry.crate.RequiresRebirths) or 0
		if need > 0 and (s and s.Rebirths or 0) < need then
			entry.buy.Text = string.format("♻️ REBIRTH %d", need)
			Theme.SetButtonColor(entry.buy, Theme.Colors.Grey)
		elseif entry.crate.RewardOnly then
			entry.buy.Text = CrateShop.PriceText(entry.crate)
			Theme.SetButtonColor(entry.buy, Theme.Colors.Blue)
		elseif entry.crate.RobuxProduct then
			entry.buy.Text = CrateShop.PriceText(entry.crate)
			Theme.SetButtonColor(entry.buy, Theme.Colors.Robux)
		else
			entry.buy.Text = CrateShop.PriceText(entry.crate)
			local afford = s and (s.Cash or 0) >= entry.crate.Price
			-- can't afford it yet: show how far along you are instead of a dead grey button
			if s and not afford then
				entry.buy.Text = string.format("%s  (%d%%)", Theme.Money(entry.crate.Price), math.floor((s.Cash or 0) / entry.crate.Price * 100))
			end
			Theme.SetButtonColor(entry.buy, if afford then Theme.Colors.Green else Theme.Colors.Grey)
		end
	end
	if luck > 1 then
		panel.Title.Text = "📦 CRATE SHOP  (🍀 " .. Config.FormatLuck(luck) .. " LUCK)"
	else
		panel.Title.Text = "📦 CRATE SHOP"
	end
end

function CrateShop.Init(c: any)
	ctx = c
	panel = Theme.Panel(ctx.Gui, { Title = "📦 CRATE SHOP", Color = Theme.Colors.Orange, Width = 1000, Height = 640, ShowCash = true })
	ctx.RegisterPanel("Crates", panel)

	local subBanner = Theme.new("Frame", {
		Name = "SubtitleBanner",
		BackgroundColor3 = Theme.Colors.Dark,
		BackgroundTransparency = 0.35,
		Position = UDim2.fromOffset(0, 0),
		Size = UDim2.new(1, -236, 0, 40),
		Parent = panel.Content,
	})
	Theme.Corner(subBanner, 10)
	local subLabel = Theme.Label({
		Name = "Subtitle",
		Text = "Shop crates open INSTANTLY! Free crates found on islands unlock on Base Pads.",
		TextSize = 15,
		Font = Theme.FontBody,
		TextColor3 = Theme.Colors.Yellow,
		TextScaled = true,
		Position = UDim2.fromOffset(8, 0),
		Size = UDim2.new(1, -16, 1, 0),
		Parent = subBanner,
	})
	Theme.new("UITextSizeConstraint", { MaxTextSize = 16, MinTextSize = 10, Parent = subLabel })

	local scroller = Theme.Scroller(panel.Content, {
		Position = UDim2.fromOffset(0, 46),
		Size = UDim2.new(1, 0, 1, -46),
	})
	-- one tap to the crates you buy with cash (the Robux ones stay on top)
	Theme.Button({
		Name = "ToCashCrates",
		Text = "💵 CASH CRATES",
		Color = Theme.Colors.Green,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(224, 40),
		TextSize = 20,
		Parent = panel.Content,
		Callback = function()
			local grid = scroller:FindFirstChild("CashCrates") :: Frame?
			if grid then
				local y = scroller.CanvasPosition.Y + grid.AbsolutePosition.Y - scroller.AbsolutePosition.Y
				Theme.Tween(scroller, 0.35, { CanvasPosition = Vector2.new(0, math.max(0, y - 60)) })
			end
		end,
	})
	Theme.List(scroller, 10)
	local robuxHeader = sectionHeader(scroller, "💎 PREMIUM CRATES", Theme.Colors.Yellow, 1)
	local robuxGrid = crateGrid(scroller, "RobuxCrates", 240, 306, 2) -- at most 4 rarities, so shorter cards: the cash crates peek in below
	local gap = Theme.new("Frame", { Name = "Spacer", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 24), LayoutOrder = 3, Parent = scroller })
	robuxParts = { robuxHeader, robuxGrid, gap }
	sectionHeader(scroller, "💵 CASH CRATES", Theme.Colors.Cash, 4)
	local cashGrid = crateGrid(scroller, "CashCrates", 220, 380, 5)
	local list = table.clone(Config.CrateList)
	table.sort(list, function(a, b)
		return (a.Order or 0) < (b.Order or 0)
	end)
	for _, crate in list do
		makeCard(if crate.RobuxProduct then robuxGrid else cashGrid, crate)
	end

	table.insert(panel.OnOpen, refresh)
	ctx.SnapshotChanged:Connect(function()
		if panel.IsOpen then
			refresh()
		end
	end)
	Players.LocalPlayer:GetAttributeChangedSignal("PaidRandomOff"):Connect(refresh)
	-- odds follow the live luck multiplier (base upgrade, potion, Lucky Hour)
	Players.LocalPlayer:GetAttributeChangedSignal("Luck"):Connect(function()
		if panel.IsOpen then
			refresh()
		end
	end)
	refresh()
end

return CrateShop
