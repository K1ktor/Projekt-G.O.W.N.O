-- Store: game passes & developer products -> PromptPurchase remote.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Theme = require(script.Parent.Theme)

local Store = {}

local ctx: any
local panel: any
local passButtons: { [string]: TextButton } = {}
local productButtons: { [string]: TextButton } = {}
local cards: { [string]: GuiObject } = {}

local PASS_ORDER = { "VIP", "DoubleCash", "Luck", "ExtraSlots", "AutoCollect", "RocketCar", "BanHammer", "TowerSpeed" }
local PRODUCT_ORDER = { "TurboOpCrate", "TurboCrate", "ViralCrate", "LuckPotion", "CashSmall", "CashLarge", "Shield", "SkipLock", "ViralHour", "ServerBar", "ServerLuck" }

local EMOJI = {
	VIP = "👑",
	DoubleCash = "💸",
	ExtraSlots = "🎬",
	AutoCollect = "🤖",
	Luck = "🍀",
	RocketCar = "🚀",
	BanHammer = "🔨",
	TowerSpeed = "⏩",
	ViralCrate = "⭐",
	TurboCrate = "🚀",
	TurboOpCrate = "⚡",
	CashSmall = "💵",
	CashLarge = "💰",
	Shield = "🛡️",
	SkipLock = "⏩",
	ViralHour = "🔥",
	LuckPotion = "🧪",
	ServerLuck = "🍀",
	ServerBar = "🍀",
}
local COLORS = {
	Theme.Colors.Yellow,
	Theme.Colors.Green,
	Theme.Colors.Pink,
	Theme.Colors.Cyan,
	Theme.Colors.Purple,
	Theme.Colors.Orange,
	Theme.Colors.Red,
	Theme.Colors.Blue,
}

-- keys in preferred order, then any extra keys (sorted) so additions to Config still show up
local function orderedKeys(map: { [string]: any }, preferred: { string }): { string }
	local out, seen = {}, {}
	for _, k in preferred do
		if map[k] then
			table.insert(out, k)
			seen[k] = true
		end
	end
	local extra = {}
	for k in map do
		if not seen[k] then
			table.insert(extra, k)
		end
	end
	table.sort(extra)
	for _, k in extra do
		table.insert(out, k)
	end
	return out
end

local function productDescription(key: string, p: any): string
	if p.Description then
		return p.Description
	end
	if p.Kind == "Crate" then
		local crate = Config.Crates[p.Crate or ""]
		return "Open a " .. (crate and crate.Name or "special crate") .. " instantly! Huge Mythic/Godly/Secret odds."
	elseif p.Kind == "CashScaled" then
		local mins = math.floor((p.Seconds or 0) / 60)
		if mins >= 60 then
			return string.format("Instantly get %d hour(s) of your income!", mins // 60)
		end
		return string.format("Instantly get %d minutes of your income!", mins)
	elseif p.Kind == "Shield" then
		return string.format("Nobody can steal from you for %d minutes.", math.floor((p.Seconds or 0) / 60))
	elseif p.Kind == "SkipLock" then
		return "Reset your base lock cooldown right now."
	elseif p.Kind == "ServerBoost" then
		return string.format("x2 cash for EVERYONE in the server for %d minutes!", math.floor((p.Seconds or 0) / 60))
	elseif p.Kind == "LuckPotion" then
		return string.format("x%d luck for %d minutes: rarer influencers from every crate! Stacks with everything.", (Config.Luck and Config.Luck.PotionMult) or 2, math.floor((p.Seconds or 0) / 60))
	elseif p.Kind == "ServerLuck" then
		return string.format("x%d luck for EVERYONE in the server for %d minutes!", (Config.Luck and Config.Luck.EventMult) or 2, math.floor((p.Seconds or 0) / 60))
	end
	return key
end

local function formatPrice(kind: string, key: string, def: any): string
	local s = ctx.Snapshot
	local lp = s and s.LivePrices
	local bucket = if type(lp) == "table" then (if kind == "Pass" then lp.Passes else lp.Products) else nil
	local live = if type(bucket) == "table" then bucket[key] else nil
	if type(live) == "number" and live > 0 then
		return "R$ " .. tostring(live)
	elseif type(live) == "string" and live ~= "" then
		return if live:sub(1, 2) == "R$" then live else ("R$ " .. live)
	end
	return "R$ " .. tostring(def and def.Price or "?")
end

Store.Price = formatPrice

local function makeCard(parent: Instance, kind: string, key: string, def: any, order: number)
	local color = COLORS[(order - 1) % #COLORS + 1]
	local card = Theme.new("Frame", {
		Name = key,
		BackgroundColor3 = Theme.Colors.Card,
		LayoutOrder = order,
		Parent = parent,
	})
	Theme.Corner(card, 18)
	Theme.Stroke(card, color, 4)
	Theme.Gradient(card, Theme.Darken(color, 0.45), Theme.Colors.Bg, 90)

	local icon = Theme.new("Frame", {
		BackgroundColor3 = color,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 12),
		Size = UDim2.fromOffset(80, 80),
		Rotation = -5,
		Parent = card,
	})
	Theme.Corner(icon, 20)
	Theme.Stroke(icon, Theme.Colors.Dark, 3)
	Theme.Gradient(icon, Theme.Lighten(color, 0.3), Theme.Darken(color, 0.2), 90)
	Theme.Label({ Text = EMOJI[key] or "🎁", TextSize = 46, TextStrokeTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = icon })

	Theme.Label({
		Text = def.Name or key,
		TextSize = 21,
		TextStrokeTransparency = 0,
		Position = UDim2.fromOffset(8, 98),
		Size = UDim2.new(1, -16, 0, 26),
		Parent = card,
	})
	Theme.Label({
		Text = productDescription(key, def),
		TextSize = 14,
		Font = Theme.FontBody,
		TextColor3 = Theme.Colors.SubText,
		Position = UDim2.fromOffset(10, 126),
		Size = UDim2.new(1, -20, 0, 54),
		TextYAlignment = Enum.TextYAlignment.Top,
		Parent = card,
	})
	local btn = Theme.Button({
		Text = formatPrice(kind, key, def),
		Color = Theme.Colors.Robux,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -10),
		Size = UDim2.new(1, -20, 0, 48),
		TextSize = 22,
		Parent = card,
		Callback = function()
			if kind == "Pass" then
				local s = ctx.Snapshot
				if s and s.Passes and s.Passes[key] then
					ctx.Toast("You already own " .. (def.Name or key) .. "!", Theme.Colors.Green)
					return
				end
			end
			ctx.Fire("PromptPurchase", kind, key)
		end,
	})
	cards[key] = card
	if kind == "Pass" then
		passButtons[key] = btn
	else
		productButtons[key] = btn
	end
end

local function section(parent: Instance, text: string, order: number)
	local f = Theme.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 40),
		LayoutOrder = order,
		Parent = parent,
	})
	Theme.Label({
		Text = text,
		TextSize = 28,
		TextColor3 = Theme.Colors.Yellow,
		TextStrokeTransparency = 0,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.fromScale(1, 1),
		Parent = f,
	})
end

local function grid(parent: Instance, order: number): Frame
	local g = Theme.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order,
		Parent = parent,
	})
	Theme.new("UIGridLayout", {
		CellSize = UDim2.fromOffset(200, 250),
		CellPadding = UDim2.fromOffset(12, 12),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Parent = g,
	})
	return g
end

local function refresh()
	local s = ctx.Snapshot
	-- not for sale to this player (Roblox rules, PaidPolicyService): the card is hidden, unless they own the pass
	local randomOff = Players.LocalPlayer:GetAttribute("PaidRandomOff") == true
	for key, card in cards do
		local def = Config.GamePasses[key] or Config.Products[key]
		card.Visible = not (randomOff and def.PaidRandom) or (s and s.Passes and s.Passes[key]) == true
	end
	for key, btn in passButtons do
		local def = Config.GamePasses[key]
		if s and s.Passes and s.Passes[key] then
			btn.Text = "OWNED ✓"
			Theme.SetButtonColor(btn, Theme.Colors.GreenDark)
		else
			btn.Text = formatPrice("Pass", key, def)
			Theme.SetButtonColor(btn, Theme.Colors.Robux)
		end
	end
	for key, btn in productButtons do
		local def = Config.Products[key]
		btn.Text = formatPrice("Product", key, def)
	end
end

function Store.Init(c: any)
	ctx = c
	panel = Theme.Panel(ctx.Gui, { Title = "💎 STORE", Color = Theme.Colors.Robux, Width = 920, Height = 620 })
	ctx.RegisterPanel("Store", panel)

	local scroller = Theme.Scroller(panel.Content)
	Theme.List(scroller, 10)

	section(scroller, "⭐ GAME PASSES (forever)", 1)
	local passGrid = grid(scroller, 2)
	for i, key in orderedKeys(Config.GamePasses, PASS_ORDER) do
		makeCard(passGrid, "Pass", key, Config.GamePasses[key], i)
	end
	section(scroller, "⚡ BOOSTS & ITEMS", 3)
	local prodGrid = grid(scroller, 4)
	for i, key in orderedKeys(Config.Products, PRODUCT_ORDER) do
		if not Config.Products[key].HideInStore then
			makeCard(prodGrid, "Product", key, Config.Products[key], i)
		end
	end

	table.insert(panel.OnOpen, refresh)
	Players.LocalPlayer:GetAttributeChangedSignal("PaidRandomOff"):Connect(refresh)
	ctx.SnapshotChanged:Connect(function()
		if panel.IsOpen then
			refresh()
		end
	end)
	refresh()
end

return Store
