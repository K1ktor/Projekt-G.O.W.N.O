-- FoodMenu: the menu of the food trucks on the hub (Shared/WeirdFood). Opens with the prompt on a counter.
-- FoodService checks and sells, WeirdFood.client draws what happens to whoever ate it.
local ProximityPromptService = game:GetService("ProximityPromptService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WeirdFood = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("WeirdFood"))
local Theme = require(script.Parent.Theme)

local FoodMenu = {}

function FoodMenu.Init(ctx: any)
	local panel = Theme.Panel(ctx.Gui, { Title = "🍔 WEIRD FOOD", Color = Theme.Colors.Orange, Width = 900, Height = 580, ShowCash = true })
	ctx.RegisterPanel("FoodMenu", panel)
	local buttons: { [string]: TextButton } = {}

	local function cash(): number
		return ctx.Snapshot and tonumber(ctx.Snapshot.Cash) or 0
	end
	local function refresh()
		if panel.IsOpen then
			for id, b in buttons do
				Theme.SetButtonColor(b, if cash() >= WeirdFood.ById[id].Price then Theme.Colors.Green else Theme.Colors.Grey)
			end
		end
	end
	local function order(def: WeirdFood.Dish)
		if cash() < def.Price then
			ctx.Toast("Not enough cash yet!", Theme.Colors.Orange)
			return
		end
		ctx.Fire("FoodAction", def.Id)
		panel:Close() -- so you see what happens
	end

	Theme.Label({
		Name = "Hint",
		Text = `Something happens to you for {WeirdFood.Seconds} seconds. Just for laughs: it gives no speed, cash or power.`,
		TextSize = 17,
		TextColor3 = Theme.Colors.SubText,
		Size = UDim2.new(1, 0, 0, 26),
		Parent = panel.Content,
	})
	local area = Theme.new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 30), Size = UDim2.new(1, 0, 1, -30), Parent = panel.Content })
	local grid = Theme.new("Frame", {
		Name = "Dishes",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = Theme.Scroller(area),
	})
	Theme.new("UIGridLayout", {
		CellSize = UDim2.new(0.25, -10, 0, 206),
		CellPadding = UDim2.fromOffset(10, 10),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = grid,
	})
	local function card(def: WeirdFood.Dish, i: number)
		local c = Theme.new("Frame", { Name = def.Id, BackgroundColor3 = Color3.new(1, 1, 1), LayoutOrder = i, Parent = grid })
		Theme.Corner(c, 16)
		Theme.Stroke(c, Theme.Colors.Dark, 3)
		Theme.Gradient(c, Theme.Lighten(def.Color, 0.1), Theme.Darken(def.Color, 0.45), 90)
		local function line(name: string, text: string, size: number, y: number, h: number, font: any?): TextLabel
			return Theme.Label({ Name = name, Text = text, TextSize = size, Font = font or Theme.FontTitle, Position = UDim2.fromOffset(6, y), Size = UDim2.new(1, -12, 0, h), Parent = c })
		end
		line("Emoji", def.Emoji, 46, 6, 54)
		Theme.Outline(line("Title", def.Name, 19, 62, 26), 2)
		line("Text", def.Text, 16, 90, 54, Theme.FontBody)
		buttons[def.Id] = Theme.Button({
			Name = "Order",
			Text = Theme.Money(def.Price),
			Color = Theme.Colors.Green,
			TextSize = 21,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -7),
			Size = UDim2.new(1, -14, 0, 48),
			Parent = c,
			Callback = function()
				order(def)
			end,
		})
	end
	card(WeirdFood.Surprise, 0)
	for i, def in WeirdFood.List do
		card(def, i)
	end
	table.insert(panel.OnOpen, refresh)
	ctx.SnapshotChanged:Connect(refresh)

	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, player: Player)
		if prompt.Name == WeirdFood.PromptName and player == Players.LocalPlayer and not panel.IsOpen then
			ctx.OpenPanel("FoodMenu")
		end
	end)
end

return FoodMenu
