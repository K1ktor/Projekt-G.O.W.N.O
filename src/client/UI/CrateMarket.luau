-- Crate Market (hub): buying crates straight from the pedestals. MapService puts a "MarketCratePrompt"
-- ProximityPrompt (attribute CrateId) on every display crate; walking up shows a card with the price and
-- the odds, triggering the prompt buys the crate exactly like the shop does and it opens at once.
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Theme = require(script.Parent.Theme)
local CrateShop = require(script.Parent.CrateShop)

local CrateMarket = {}

local PROMPT_NAME = "MarketCratePrompt"
local CARD_W = 230
local ODDS_Y = 62
local ROW_H = 23 -- CrateShop.FillOdds row (20) + list padding (3)

local ctx: any
local card: Frame
local nameLabel: TextLabel
local priceLabel: TextLabel
local odds: Frame
local current: ProximityPrompt? = nil

local function crateOf(prompt: ProximityPrompt): any
	local id = prompt:GetAttribute("CrateId")
	return if type(id) == "string" then Config.Crates[id] else nil
end

local function isOpening(): boolean
	return ctx.IsOpeningCrate ~= nil and ctx.IsOpeningCrate() == true
end

local function anyPanelOpen(): boolean
	for _, p in ctx.Panels do
		if p.IsOpen then
			return true
		end
	end
	return false
end

local function refresh()
	local crate = current and crateOf(current)
	if not crate then
		return
	end
	local s = ctx.Snapshot
	local need = tonumber(crate.RequiresRebirths) or 0
	nameLabel.Text = crate.Name
	nameLabel.TextColor3 = Theme.Lighten(crate.Color, 0.4)
	if need > 0 and (s and s.Rebirths or 0) < need then
		priceLabel.Text = string.format("♻️ REBIRTH %d", need)
		priceLabel.TextColor3 = Theme.Colors.Pink
	else
		priceLabel.Text = CrateShop.PriceText(crate)
		local afford = if crate.RobuxProduct then not CrateShop.RobuxOff() else s ~= nil and (s.Cash or 0) >= crate.Price
		priceLabel.TextColor3 = if afford then Theme.Colors.Cash else Theme.Colors.Red
	end
	local luck = tonumber(Players.LocalPlayer:GetAttribute("Luck")) or 1
	CrateShop.FillOdds(odds, crate, luck)
	local rows = #CrateShop.ComputeOdds(crate, luck)
	card.Size = UDim2.fromOffset(CARD_W, ODDS_Y + rows * ROW_H + 8)
end

local function show(prompt: ProximityPrompt)
	current = prompt
	refresh()
	-- the card gives way to the opening scene and to panels, and comes back while the player still stands there
	task.spawn(function()
		while current == prompt do
			card.Visible = prompt:IsDescendantOf(workspace) and not isOpening() and not anyPanelOpen()
			task.wait(0.1)
		end
	end)
end

function CrateMarket.Init(c: any)
	ctx = c
	card = Theme.new("Frame", {
		Name = "MarketCard",
		BackgroundColor3 = Theme.Colors.Bg,
		BackgroundTransparency = 0.1,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0.5, 150, 0.45, 0),
		Size = UDim2.fromOffset(CARD_W, ODDS_Y),
		Visible = false,
		ZIndex = 5,
		Parent = ctx.Gui,
	})
	Theme.Corner(card, 14)
	Theme.Stroke(card, Theme.Colors.Yellow, 3)
	Theme.AutoScale(card)
	nameLabel = Theme.Label({ TextSize = 21, TextStrokeTransparency = 0, Position = UDim2.fromOffset(8, 6), Size = UDim2.new(1, -16, 0, 26), Parent = card })
	priceLabel = Theme.Label({ TextSize = 18, Position = UDim2.fromOffset(8, 32), Size = UDim2.new(1, -16, 0, 24), Parent = card })
	odds = Theme.new("Frame", {
		Name = "Odds",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(10, ODDS_Y),
		Size = UDim2.new(1, -20, 1, -ODDS_Y - 8),
		Parent = card,
	})
	Theme.List(odds, 3)

	ProximityPromptService.PromptShown:Connect(function(prompt)
		if prompt.Name == PROMPT_NAME and crateOf(prompt) then
			show(prompt)
		end
	end)
	ProximityPromptService.PromptHidden:Connect(function(prompt)
		if prompt == current then
			current = nil
			card.Visible = false
		end
	end)
	ProximityPromptService.PromptTriggered:Connect(function(prompt, player)
		if prompt.Name ~= PROMPT_NAME or player ~= Players.LocalPlayer or isOpening() then
			return
		end
		local crate = crateOf(prompt)
		if crate then
			CrateShop.Buy(crate)
		end
	end)
	ctx.SnapshotChanged:Connect(refresh)
	Players.LocalPlayer:GetAttributeChangedSignal("PaidRandomOff"):Connect(refresh)
	Players.LocalPlayer:GetAttributeChangedSignal("Luck"):Connect(refresh)
end

return CrateMarket
