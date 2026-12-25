-- MiniGameHud: the two HUD pieces an island mini-game needs (used by UI/DinoNest and UI/ColorCrunch).
-- * Chip(ctx, name, color, order, onTap) -> chip: small pill in the StatusRow, chip.Set(text | nil = hidden)
-- * Card(ctx, name) -> card: big sign in the last row of the StatusRow while you play: card.Show({ Title, Text, Color, Left?, Swatch? }), card.Hide()
--   Left = 0..1 of the time bar (nil = no bar), Swatch = colour square on the left (nil = none)
local Theme = require(script.Parent.Theme)

local MiniGameHud = {}

local playing = 0 -- cards on screen now

local GLASS_BG = Color3.fromRGB(11, 14, 24)

export type CardInfo = { Title: string, Text: string, Color: Color3, Left: number?, Swatch: Color3? }

function MiniGameHud.Chip(ctx: any, name: string, color: Color3, order: number, onTap: () -> ())
	local b: TextButton = Theme.new("TextButton", {
		Name = name,
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = GLASS_BG,
		BackgroundTransparency = 0.22,
		Size = UDim2.fromOffset(0, 22),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = order,
		Visible = false,
		Parent = ctx.HudTop:WaitForChild("StatusRow"),
	})
	Theme.new("UIPadding", { PaddingLeft = UDim.new(0, 9), PaddingRight = UDim.new(0, 9), Parent = b })
	Theme.Corner(b, 11)
	Theme.Stroke(b, color, 1, 0.2)
	local label = Theme.Label({
		Text = "",
		Font = Theme.FontBody,
		TextSize = 11,
		TextStrokeTransparency = 0.85,
		TextWrapped = false,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 22),
		Parent = b,
	})
	b.Activated:Connect(function()
		Theme.PlaySound("Click", 0.4)
		onTap()
	end)
	local chip = {}
	function chip.Set(text: string?)
		b.Visible = text ~= nil
		if text and label.Text ~= text then
			label.Text = text
		end
	end
	return chip
end

-- Join(ctx, name, color, order, onTap) -> join.Set(text | nil): big button in a row of its own, for events that just began
function MiniGameHud.Join(ctx: any, name: string, color: Color3, order: number, onTap: () -> ())
	local holder = Theme.new("Frame", {
		Name = name,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 50),
		LayoutOrder = order,
		Visible = false,
		Parent = ctx.HudTop:WaitForChild("StatusRow"),
	})
	local button = Theme.Button({
		Name = "Join",
		Text = "",
		Color = color,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 4),
		Size = UDim2.fromOffset(270, 42),
		TextSize = 20,
		Parent = holder,
		Callback = onTap,
	} :: any)
	local join = {}
	function join.Set(text: string?)
		holder.Visible = text ~= nil
		if text and button.Text ~= text then
			button.Text = text
		end
	end
	return join
end

function MiniGameHud.Card(ctx: any, name: string)
	-- as wide as the StatusRow, so it always wraps into a row of its own under the pills and the objective
	local holder = Theme.new("Frame", {
		Name = name,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 70),
		LayoutOrder = 2000,
		Visible = false,
		Parent = ctx.HudTop:WaitForChild("StatusRow"),
	})
	local frame = Theme.new("Frame", {
		Name = "Card",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 4),
		Size = UDim2.fromOffset(280, 62),
		BackgroundColor3 = GLASS_BG,
		BackgroundTransparency = 0.15,
		Parent = holder,
	})
	Theme.Corner(frame, 16)
	local stroke = Theme.Stroke(frame, Color3.new(1, 1, 1), 3, 0)
	local swatch = Theme.new("Frame", {
		Name = "Swatch",
		Position = UDim2.fromOffset(9, 9),
		Size = UDim2.fromOffset(44, 44),
		BorderSizePixel = 0,
		Parent = frame,
	})
	Theme.Corner(swatch, 10)
	Theme.Stroke(swatch, Color3.new(1, 1, 1), 2, 0)
	local title = Theme.Label({ Name = "Title", Text = "", TextSize = 25, TextWrapped = false, Parent = frame })
	local text = Theme.Label({ Name = "Text", Text = "", Font = Theme.FontBody, TextSize = 13, TextWrapped = false, Parent = frame })
	local track = Theme.new("Frame", {
		Name = "Track",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -4),
		Size = UDim2.new(1, -28, 0, 4),
		BackgroundColor3 = Color3.fromRGB(60, 64, 80),
		BorderSizePixel = 0,
		Parent = frame,
	})
	Theme.Corner(track, 2)
	local fill = Theme.new("Frame", { Name = "Fill", Size = UDim2.fromScale(1, 1), BorderSizePixel = 0, Parent = track })
	Theme.Corner(fill, 2)

	local card = {}
	local showing = false
	-- while you play, the goals bar steps aside: one big sign under the pills is enough
	local function setShowing(on: boolean)
		if on ~= showing then
			showing = on
			playing += if on then 1 else -1
			ctx.ObjectiveSlot.Visible = playing == 0
		end
		holder.Visible = on
	end
	function card.Show(info: CardInfo)
		local x = if info.Swatch then 60 else 10
		title.Position, title.Size = UDim2.fromOffset(x, 5), UDim2.new(1, -x - 10, 0, 30)
		text.Position, text.Size = UDim2.fromOffset(x, 33), UDim2.new(1, -x - 10, 0, 18)
		title.Text, title.TextColor3 = info.Title, info.Color
		text.Text = info.Text
		stroke.Color = info.Color
		swatch.Visible = info.Swatch ~= nil
		if info.Swatch then
			swatch.BackgroundColor3 = info.Swatch
		end
		track.Visible = info.Left ~= nil
		if info.Left then
			fill.Size = UDim2.fromScale(math.clamp(info.Left, 0, 1), 1)
			fill.BackgroundColor3 = info.Color
		end
		setShowing(true)
	end
	function card.Hide()
		setShowing(false)
	end
	return card
end

return MiniGameHud
