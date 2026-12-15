-- Garage: vehicles list, buy / spawn, locked state with requirement text.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Theme = require(script.Parent.Theme)

local Garage = {}

local ctx: any
local panel: any
local cards: { [string]: { btn: TextButton, status: TextLabel, v: any } } = {}

local SIZE_EMOJI = { Small = "🛴", Medium = "🚗", Large = "🚚" }

local function owns(s: any, v: any): boolean
	if not s then
		return false
	end
	if s.Vehicles and s.Vehicles[v.Id] then
		return true
	end
	if v.GamePass and s.Passes and s.Passes[v.GamePass] then
		return true
	end
	return false
end
Garage.Owns = owns

function Garage.Spawn(id: string)
	ctx.LastVehicle = id
	ctx.Fire("SpawnVehicle", id)
	panel:Close()
end

local function onAction(v: any)
	local s = ctx.Snapshot
	if owns(s, v) then
		Garage.Spawn(v.Id)
		return
	end
	if v.GamePass then
		ctx.Fire("PromptPurchase", "Pass", v.GamePass)
		return
	end
	if v.RequiresGarage and not ctx.HasBuildingKind("Garage") then
		ctx.Toast("🔒 Build a Garage on your plot to buy this car!", Theme.Colors.Orange)
		return
	end
	if s and (s.Cash or 0) < v.Price then
		ctx.Toast("Not enough cash! Need " .. Theme.Money(v.Price - (s.Cash or 0)) .. " more.", Theme.Colors.Red)
		return
	end
	ctx.Fire("BuyVehicle", v.Id)
end

local function statBar(parent: Instance, y: number, label: string, frac: number, color: Color3)
	Theme.Label({
		Text = label,
		TextSize = 14,
		Font = Theme.FontBold,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(12, y),
		Size = UDim2.fromOffset(70, 16),
		Parent = parent,
	})
	local bg = Theme.new("Frame", {
		BackgroundColor3 = Theme.Colors.Dark,
		Position = UDim2.fromOffset(80, y + 2),
		Size = UDim2.new(1, -94, 0, 12),
		Parent = parent,
	})
	Theme.Corner(bg, 6)
	local fill = Theme.new("Frame", {
		BackgroundColor3 = color,
		Size = UDim2.fromScale(math.clamp(frac, 0.05, 1), 1),
		Parent = bg,
	})
	Theme.Corner(fill, 6)
end

local function makeCard(parent: Instance, v: any, order: number, maxSpeed: number, maxTorque: number)
	local card = Theme.new("Frame", {
		Name = v.Id,
		BackgroundColor3 = Theme.Colors.Card,
		LayoutOrder = order,
		Parent = parent,
	})
	Theme.Corner(card, 18)
	Theme.Stroke(card, if v.GamePass then Theme.Colors.Yellow else Theme.Colors.Dark, 4)
	Theme.Gradient(card, Theme.Colors.CardLight, Theme.Colors.Bg, 90)

	local icon = Theme.new("Frame", {
		BackgroundColor3 = v.Color,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 12),
		Size = UDim2.new(1, -24, 0, 90),
		Parent = card,
	})
	Theme.Corner(icon, 14)
	Theme.Stroke(icon, Theme.Colors.Dark, 3)
	Theme.Gradient(icon, Theme.Lighten(v.Color, 0.3), Theme.Darken(v.Color, 0.35), 90)
	Theme.Label({
		Text = if v.GamePass then "🚀" else (SIZE_EMOJI[v.Size] or "🚗"),
		TextSize = 54,
		TextStrokeTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = icon,
	})

	Theme.Label({
		Text = v.Name,
		TextSize = 22,
		TextStrokeTransparency = 0,
		Position = UDim2.fromOffset(8, 108),
		Size = UDim2.new(1, -16, 0, 28),
		Parent = card,
	})
	statBar(card, 142, "SPEED", v.MaxSpeed / maxSpeed, Theme.Colors.Cyan)
	statBar(card, 162, "POWER", v.Torque / maxTorque, Theme.Colors.Orange)
	if (v.CargoSlots or 0) > 0 then
		-- ile kradzionych influencerów wiezie paka
		Theme.Label({
			Text = ("📦 x%d"):format(v.CargoSlots),
			TextSize = 20,
			TextStrokeTransparency = 0,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -6, 0, 4),
			Size = UDim2.fromOffset(70, 26),
			Parent = icon,
		})
	end

	local status = Theme.Label({
		Text = "",
		TextSize = 15,
		Font = Theme.FontBody,
		TextColor3 = Theme.Colors.SubText,
		Position = UDim2.fromOffset(8, 184),
		Size = UDim2.new(1, -16, 0, 36),
		Parent = card,
	})

	local btn = Theme.Button({
		Text = "",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -10),
		Size = UDim2.new(1, -20, 0, 50),
		TextSize = 21,
		Parent = card,
		Callback = function()
			onAction(v)
		end,
	})
	cards[v.Id] = { btn = btn, status = status, v = v }
end

local function refresh()
	local s = ctx.Snapshot
	local hasGarage = ctx.HasBuildingKind("Garage")
	for _, e in cards do
		local v = e.v
		if owns(s, v) then
			e.btn.Text = "SPAWN"
			Theme.SetButtonColor(e.btn, Theme.Colors.Blue)
			e.status.Text = if ctx.LastVehicle == v.Id then "✅ Owned • last used (F)" else "✅ Owned"
			e.status.TextColor3 = Theme.Colors.Green
		elseif v.GamePass then
			local pass = Config.GamePasses[v.GamePass]
			e.btn.Text = "R$ " .. tostring(pass and pass.Price or "?")
			Theme.SetButtonColor(e.btn, Theme.Colors.Robux)
			e.status.Text = "⭐ Game Pass vehicle"
			e.status.TextColor3 = Theme.Colors.Yellow
		elseif v.RequiresGarage and not hasGarage then
			e.btn.Text = "🔒 " .. Theme.Money(v.Price)
			Theme.SetButtonColor(e.btn, Theme.Colors.Grey)
			e.status.Text = "🔒 Needs Garage building on your plot"
			e.status.TextColor3 = Theme.Colors.Orange
		else
			local afford = s and (s.Cash or 0) >= v.Price
			e.btn.Text = "BUY " .. Theme.Money(v.Price)
			Theme.SetButtonColor(e.btn, if afford then Theme.Colors.Green else Theme.Colors.Grey)
			e.status.Text = if afford then "Ready to buy!" else "Need " .. Theme.Money(v.Price - (s and s.Cash or 0)) .. " more"
			e.status.TextColor3 = Theme.Colors.SubText
		end
	end
end

-- Spawn last used vehicle, or best owned one
function Garage.SpawnLast()
	local s = ctx.Snapshot
	local id = ctx.LastVehicle
	if id then
		local v = Config.Vehicles[id]
		if not v or not owns(s, v) then
			id = nil
		end
	end
	if not id then
		local best, bestSpeed = nil, -1
		for _, v in Config.VehicleList do
			if owns(s, v) and v.MaxSpeed > bestSpeed then
				best, bestSpeed = v.Id, v.MaxSpeed
			end
		end
		id = best
	end
	if not id then
		ctx.Toast("You don't own a vehicle yet. Open the Garage (G)!", Theme.Colors.Orange)
		return
	end
	ctx.LastVehicle = id
	ctx.Fire("SpawnVehicle", id)
end

function Garage.Init(c: any)
	ctx = c
	panel = Theme.Panel(ctx.Gui, { Title = "🚗 GARAGE", Color = Theme.Colors.Cyan, Width = 900, Height = 600 })
	ctx.RegisterPanel("Garage", panel)

	local scroller = Theme.Scroller(panel.Content)
	Theme.new("UIGridLayout", {
		CellSize = UDim2.fromOffset(260, 290),
		CellPadding = UDim2.fromOffset(14, 14),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Parent = scroller,
	})
	local maxSpeed, maxTorque = 1, 1
	for _, v in Config.VehicleList do
		maxSpeed = math.max(maxSpeed, v.MaxSpeed or 1)
		maxTorque = math.max(maxTorque, v.Torque or 1)
	end
	for i, v in Config.VehicleList do
		makeCard(scroller, v, i, maxSpeed, maxTorque)
	end

	ctx.SpawnLastVehicle = Garage.SpawnLast
	table.insert(panel.OnOpen, refresh)
	ctx.SnapshotChanged:Connect(function()
		if panel.IsOpen then
			refresh()
		end
	end)
	refresh()
end

return Garage
