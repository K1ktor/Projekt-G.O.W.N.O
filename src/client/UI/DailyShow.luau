-- DailyShow: the "event of the day" cards in the Rewards window: today's event with a countdown and tomorrow's one as a
-- riddle, so there is something to wonder about. Rules: Shared/DailyShow, the event itself: LiveEventService.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Plan = require(Shared:WaitForChild("DailyShow"))
local Theme = require(script.Parent.Theme)

local DailyShow = {}

local DAY = 86400

local function card(parent: Instance, order: number, head: string): any
	local frame = Theme.new("Frame", { LayoutOrder = order, BackgroundColor3 = Theme.Colors.Card, Size = UDim2.new(0.5, -5, 1, 0), Parent = parent })
	Theme.Corner(frame, 16)
	local stroke = Theme.Stroke(frame, Theme.Ink, 3)
	local function line(y: number, h: number, size: number, props: { [string]: any }): TextLabel
		props.TextSize = size
		props.TextXAlignment = Enum.TextXAlignment.Left
		props.Position = UDim2.fromOffset(86, y)
		props.Size = UDim2.new(1, -100, 0, h)
		props.Parent = frame
		return Theme.Label(props)
	end
	line(8, 20, 16, { Text = head, TextColor3 = Theme.Colors.SubText })
	local emoji = Theme.Label({ Text = "", TextSize = 48, TextStrokeTransparency = 1, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 14, 0.5, 0), Size = UDim2.fromOffset(60, 60), Parent = frame })
	return {
		Frame = frame, Stroke = stroke, Emoji = emoji,
		Name = line(27, 28, 24, { Text = "", Font = Theme.FontTitle, TextWrapped = false }),
		Text = line(55, 40, 16, { Text = "", Font = Theme.FontBody, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top }),
		When = line(97, 22, 18, { Text = "", TextColor3 = Theme.Colors.Yellow, TextWrapped = false }),
	}
end

-- builds the cards, returns the function that brings them up to date
function DailyShow.Build(parent: Instance, order: number): () -> ()
	local row = Theme.new("Frame", { Name = "DailyShow", BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, 126), LayoutOrder = order, Parent = parent })
	Theme.List(row, 10, true)
	local today, tomorrow = card(row, 1, "TODAY, ON ALL SERVERS"), card(row, 2, "TOMORROW")
	tomorrow.Emoji.Text = "❓"
	tomorrow.Name.Text = "???"
	return function()
		local now = Theme.Now()
		local def = Plan.On(now)
		local start = Plan.Today(now)
		today.Emoji.Text, today.Name.Text, today.Text.Text = def.Emoji, def.Name, def.Desc
		today.Name.TextColor3 = Theme.Lighten(def.Color, 0.3)
		today.Stroke.Color = if start then def.Color else Theme.Ink
		today.When.Text = if not start then "Over for today!" elseif now >= start then "LIVE NOW!" else "Starts in " .. Theme.Time(start - now)
		tomorrow.Text.Text = Plan.On(now + DAY).Hint
		tomorrow.When.Text = "Find out in " .. Theme.Time(DAY - now % DAY)
	end
end

return DailyShow
