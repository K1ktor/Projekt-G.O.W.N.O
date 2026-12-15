-- Garage: vehicles list, buy / spawn, locked state with requirement text.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Theme = require(script.Parent.Theme)

local Garage = {}

local ctx: any
local panel: any
local cards: { [string]: { btn: TextButton, status: TextLabel, v: any } } = {}

local SIZE_EMOJI = { Small = "🛴", Medium = "🚗", Large = "🚚" }

local function cardEmoji(v: any): string
	if v.GamePass or v.Id == "rocket" then
		return "🚀"
	elseif v.Id == "tuner" or v.Id == "sports" then
		return "🏎️"
	end
	return SIZE_EMOJI[v.Size] or "🚗"
end

local function cardBadge(v: any): string?
	if v.Id == "rocket" then
		return "🔥 NITRO"
	elseif v.BodyStyle == "vlog" then
		return "🎥 VLOG"
	elseif v.BodyStyle == "tuner" then
		return "🏁 TUNER"
	elseif v.Trailer then
		return "🚛 TOW"
	end
	return nil
end

local function cardPerks(v: any): (string, Color3)
	local driftHint = if Theme.IsTouch() then "💨 Drift" else "💨 Drift (Ctrl)"
	if v.Id == "rocket" then
		local nitroHint = if Theme.IsTouch() then "🔥 Nitro Boost" else "🔥 Nitro (Shift)"
		return nitroHint .. " • " .. driftHint, Theme.Colors.Yellow
	elseif v.BodyStyle == "vlog" then
		return "🎥 Vlog Studio Hatch • " .. driftHint, Theme.Colors.Cyan
	elseif v.BodyStyle == "tuner" then
		return "🏁 Custom Street Tuner • " .. driftHint, Theme.Colors.Cyan
	elseif v.Id == "scooter" then
		return "🛴 2-Wheel E-Scooter • Leans Into Turns", Theme.Colors.SubText
	elseif (v.CargoSlots or 0) > 0 then
		local tow = if v.Trailer then " + Trailer" else ""
		return string.format("📦 %d Cargo%s • %s", v.CargoSlots, tow, driftHint), Theme.Colors.Cyan
	end
	return "⚡ High Speed • " .. driftHint, Theme.Colors.Cyan
end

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

local function makeCard(parent: Instance, v: any, order: number, maxSpeed: number, maxTorque: number, maxCrates: number)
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
		ClipsDescendants = true,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 10),
		Size = UDim2.new(1, -24, 0, 80),
		Parent = card,
	})
	Theme.Corner(icon, 14)
	Theme.Stroke(icon, Theme.Colors.Dark, 3)
	Theme.Gradient(icon, Theme.Lighten(v.Color, 0.3), Theme.Darken(v.Color, 0.35), 90)
	if v.AccentColor then
		Theme.new("Frame", {
			BackgroundColor3 = v.AccentColor,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = UDim2.new(1, 0, 0, 7),
			Parent = icon,
		})
	end
	Theme.Label({
		Text = cardEmoji(v),
		TextSize = 48,
		TextStrokeTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = icon,
	})
	local badgeText = cardBadge(v)
	if badgeText then
		local badge = Theme.new("Frame", {
			BackgroundColor3 = Theme.Colors.Dark,
			BackgroundTransparency = 0.25,
			Position = UDim2.fromOffset(6, 5),
			Size = UDim2.fromOffset(78, 22),
			Parent = icon,
		})
		Theme.Corner(badge, 8)
		Theme.Label({
			Text = badgeText,
			TextSize = 12,
			Font = Theme.FontBold,
			TextColor3 = if v.Id == "rocket" then Theme.Colors.Yellow else Theme.Colors.White,
			Size = UDim2.fromScale(1, 1),
			Parent = badge,
		})
	end

	Theme.Label({
		Text = v.Name,
		TextSize = 20,
		TextStrokeTransparency = 0,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(8, 94),
		Size = UDim2.new(1, -16, 0, 26),
		Parent = card,
	})
	statBar(card, 124, "SPEED", v.MaxSpeed / maxSpeed, Theme.Colors.Cyan)
	statBar(card, 144, "POWER", v.Torque / maxTorque, Theme.Colors.Orange)

	local crateSlots = v.CrateSlots or 1
	local trunkRow = Theme.new("Frame", {
		Name = "TrunkRow",
		BackgroundColor3 = Theme.Colors.Dark,
		Position = UDim2.fromOffset(12, 166),
		Size = UDim2.new(1, -24, 0, 24),
		ClipsDescendants = true,
		Parent = card,
	})
	Theme.Corner(trunkRow, 8)
	Theme.Stroke(trunkRow, Theme.Darken(Theme.Colors.Yellow, 0.35), 1.5)
	local trunkFill = Theme.new("Frame", {
		Name = "Fill",
		BackgroundColor3 = Theme.Colors.Yellow,
		BackgroundTransparency = 0.72,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(math.clamp(crateSlots / maxCrates, 0.1, 1), 1),
		Parent = trunkRow,
	})
	Theme.Corner(trunkFill, 8)
	Theme.Label({
		Name = "TrunkLabel",
		Text = string.format("📦 TRUNK: %d %s", crateSlots, if crateSlots == 1 then "CRATE" else "CRATES"),
		TextSize = 13,
		Font = Theme.FontBold,
		TextColor3 = Theme.Colors.Yellow,
		TextStrokeTransparency = 0.15,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Size = UDim2.fromScale(1, 1),
		Parent = trunkRow,
	})

	if (v.CargoSlots or 0) > 0 then
		-- ile kradzionych influencerów wiezie paka
		Theme.Label({
			Text = ("📦 x%d"):format(v.CargoSlots),
			TextSize = 18,
			TextStrokeTransparency = 0,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -6, 0, 4),
			Size = UDim2.fromOffset(66, 24),
			Parent = icon,
		})
	end

	local perksText, perksColor = cardPerks(v)
	Theme.Label({
		Name = "Perks",
		Text = perksText,
		TextSize = 13,
		Font = Theme.FontBody,
		TextColor3 = perksColor,
		Position = UDim2.fromOffset(8, 194),
		Size = UDim2.new(1, -16, 0, 30),
		Parent = card,
	})

	local status = Theme.Label({
		Text = "",
		TextSize = 14,
		Font = Theme.FontBody,
		TextColor3 = Theme.Colors.SubText,
		Position = UDim2.fromOffset(8, 226),
		Size = UDim2.new(1, -16, 0, 30),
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
			e.status.Text = if ctx.LastVehicle == v.Id then "✅ Owned • last used" .. Theme.KeyHint("F") else "✅ Owned"
			e.status.TextColor3 = Theme.Colors.Green
		elseif v.GamePass then
			local pass = Config.GamePasses[v.GamePass]
			local live = s and type(s.LivePrices) == "table" and type(s.LivePrices.Passes) == "table" and s.LivePrices.Passes[v.GamePass] or nil
			local price = if type(live) == "number" and live > 0 then live else (pass and pass.Price or "?")
			e.btn.Text = "R$ " .. tostring(price)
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
		CellSize = UDim2.fromOffset(260, 326),
		CellPadding = UDim2.fromOffset(14, 14),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Parent = scroller,
	})
	local maxSpeed, maxTorque, maxCrates = 1, 1, 1
	for _, v in Config.VehicleList do
		maxSpeed = math.max(maxSpeed, v.MaxSpeed or 1)
		maxTorque = math.max(maxTorque, v.Torque or 1)
		maxCrates = math.max(maxCrates, v.CrateSlots or 1)
	end
	for i, v in Config.VehicleList do
		makeCard(scroller, v, i, maxSpeed, maxTorque, maxCrates)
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
