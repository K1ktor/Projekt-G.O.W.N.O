--!nonstrict
-- HornPicker: card in the Garage with every car horn (Shared/Horns). A tap plays the horn and picks it; nothing to pay or save.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Horns = require(Shared:WaitForChild("Horns"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local Theme = require(script.Parent.Theme)

local HornPicker = {}

local PREVIEW_GAP = 0.25 -- fast tapping does not stack the sounds

-- Returns the (hidden) card and a function that marks the picked horn
function HornPicker.Build(ctx: any, parent: Instance, onBack: () -> ()): (Frame, () -> ())
	local picked: string? = nil -- the last tap, until the server sends it back
	local lastPlay = 0
	local tiles: { [string]: TextButton } = {}

	local card = Theme.new("Frame", {
		Name = "HornCard",
		BackgroundColor3 = Theme.Colors.Card,
		Position = UDim2.new(0.58, 6, 0, 0),
		Size = UDim2.new(0.42, -6, 1, 0),
		Visible = false,
		Parent = parent,
	})
	Theme.Corner(card, 18)
	Theme.Stroke(card, Theme.Colors.Dark, 3.5)
	Theme.Gradient(card, Theme.Colors.CardLight, Theme.Colors.Bg, 90)
	Theme.Padding(card, 12)

	local function refresh()
		local current = Horns.Get(picked or (ctx.Snapshot and ctx.Snapshot.Horn)).Id
		for id, tile in tiles do
			Theme.SetButtonColor(tile, if id == current then Theme.Colors.Green else Theme.Colors.Grey)
		end
	end

	Theme.Label({
		Name = "HornNote",
		Text = if Theme.IsTouch() then "Tap to pick. Honk while driving!" else "Click to pick. Honk with H while driving!",
		TextSize = 14,
		TextColor3 = Theme.Colors.SubText,
		TextWrapped = false,
		Size = UDim2.new(1, 0, 0, 22),
		Parent = card,
	})
	local grid = Theme.new("Frame", {
		Name = "Horns",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(4, 32),
		Size = UDim2.new(1, -8, 1, -92),
		Parent = card,
	})
	Theme.new("UIGridLayout", {
		CellSize = UDim2.new(0.5, -5, 1 / 6, -8),
		CellPadding = UDim2.fromOffset(10, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = grid,
	})
	for i, horn in Horns.List do
		tiles[horn.Id] = Theme.Button({
			Name = "Horn_" .. horn.Id,
			Text = horn.Emoji .. " " .. horn.Text,
			TextSize = 15,
			LayoutOrder = i,
			Parent = grid,
			Callback = function()
				if os.clock() - lastPlay >= PREVIEW_GAP then
					lastPlay = os.clock()
					Sounds.Play(horn.Sound)
				end
				picked = horn.Id
				ctx.Fire("SetHorn", horn.Id)
				refresh()
			end,
		})
	end
	Theme.Button({
		Name = "HornBack",
		Text = "BACK",
		Color = Theme.Colors.Blue,
		TextSize = 21,
		Radius = 14,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 52),
		Parent = card,
		Callback = onBack,
	})
	return card, refresh
end

return HornPicker
