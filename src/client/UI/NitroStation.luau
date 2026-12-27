-- NitroStation: the window of the gas station on Neon Desert. Opens with the prompt on a pump, also from the driver's seat.
-- NitroService checks and sells; the NITRO button in the car is in Speedometer.client.
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local NitroFuel = require(Shared:WaitForChild("NitroFuel"))
local Keys = require(script.Parent.Keys)
local Store = require(script.Parent.Store)
local Theme = require(script.Parent.Theme)

local NitroStation = {}

function NitroStation.Init(ctx: any)
	local me = Players.LocalPlayer
	local tank = Config.NitroFuel.Tank
	local barrel = Config.Products.NitroBarrel
	local forSale = barrel.Id > 0 or RunService:IsStudio() -- no dead button before the product exists on Roblox
	local panel = Theme.Panel(ctx.Gui, { Title = "⛽ NITRO FUEL", Color = Theme.Colors.Orange, Width = 560, Height = if forSale then 440 else 350, ShowCash = true })
	ctx.RegisterPanel("NitroStation", panel)

	local count = Theme.Label({ Name = "Count", TextSize = 34, Font = Theme.FontTitle, Size = UDim2.new(1, 0, 0, 40), Parent = panel.Content })
	local gauge = Theme.new("Frame", { Name = "Gauge", BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 46), Size = UDim2.new(1, 0, 0, 40), Parent = panel.Content })
	Theme.List(gauge, 6, true, Enum.HorizontalAlignment.Center)
	local cells: { Frame } = {}
	for i = 1, tank do
		cells[i] = Theme.new("Frame", { Name = "Cell" .. i, LayoutOrder = i, Size = UDim2.new(1 / tank, -6, 1, 0), Parent = gauge })
		Theme.Corner(cells[i], 8)
		Theme.Stroke(cells[i], Theme.Colors.Dark, 2)
	end
	Theme.Label({
		Name = "Hint",
		Text = "Works in every car you own. While driving, " .. (if Theme.IsTouch() then "tap NITRO!" else "press " .. Keys.Label("Nitro") .. "!"),
		TextSize = 19,
		TextColor3 = Theme.Colors.SubText,
		Position = UDim2.fromOffset(0, 94),
		Size = UDim2.new(1, 0, 0, 50),
		Parent = panel.Content,
	})

	local function state(): (number, number, number, number)
		local s = ctx.Snapshot
		local have = tonumber(me:GetAttribute("NitroFuel")) or 0
		local income = s and tonumber(s.BaseIncome) or 0
		local n, price = NitroFuel.Fill(have, s and tonumber(s.Cash) or 0, income)
		return have, n, price, NitroFuel.Price(income)
	end
	local fill = Theme.Button({
		Name = "Fill",
		Text = "",
		Color = Theme.Colors.Green,
		TextSize = 25,
		Position = UDim2.fromOffset(0, 152),
		Size = UDim2.new(1, 0, 0, 74),
		Parent = panel.Content,
		Callback = function()
			local have, n = state()
			if have >= tank then
				ctx.Toast("The tank is full!", Theme.Colors.Orange)
			elseif n < 1 then
				ctx.Toast("Not enough cash yet!", Theme.Colors.Orange)
			else
				ctx.Fire("NitroAction")
			end
		end,
	})
	local robux = if forSale
		then Theme.Button({
			Name = "Barrel",
			Text = "",
			Color = Theme.Colors.Robux,
			TextSize = 23,
			Position = UDim2.fromOffset(0, 238),
			Size = UDim2.new(1, 0, 0, 74),
			Parent = panel.Content,
			Callback = function()
				ctx.Fire("PromptPurchase", "Product", "NitroBarrel")
			end,
		})
		else nil

	local function refresh()
		if not panel.IsOpen then
			return
		end
		local have, n, price, one = state()
		count.Text = if have > tank then `{have} NITRO BOOSTS` else `{have} / {tank} NITRO BOOSTS`
		for i, cell in cells do
			cell.BackgroundColor3 = if i <= have then Theme.Colors.Orange else Theme.Colors.Dark
		end
		if have >= tank then
			fill.Text = "TANK FULL"
		elseif n < 1 then
			fill.Text = `+1 NITRO  {Theme.Money(one)}`
		else
			fill.Text = `{if have + n >= tank then "FILL UP" else "BUY"}  +{n}  {Theme.Money(price)}`
		end
		Theme.SetButtonColor(fill, if n >= 1 then Theme.Colors.Green else Theme.Colors.Grey)
		if robux then
			robux.Text = `NITRO BARREL  +{barrel.Boosts}  {Store.Price("Product", "NitroBarrel", barrel)}`
		end
	end
	table.insert(panel.OnOpen, refresh)
	ctx.SnapshotChanged:Connect(refresh)
	me:GetAttributeChangedSignal("NitroFuel"):Connect(refresh)

	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, player: Player)
		if prompt.Name == NitroFuel.PromptName and player == me and not panel.IsOpen then
			ctx.OpenPanel("NitroStation")
		end
	end)
end

return NitroStation
