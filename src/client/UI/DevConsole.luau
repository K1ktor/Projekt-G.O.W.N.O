-- Studio / Creator-only Dev Console for fast testing (invisible & unbound for normal players).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local ChaosPlan = require(ReplicatedStorage.Shared:WaitForChild("Chaos"))
local Theme = require(script.Parent.Theme)
local Icons = require(script.Parent.Icons)

local DevConsole = {}

local function isAuthorized(): boolean
	local lp = Players.LocalPlayer
	return RunService:IsStudio() or (lp ~= nil and game.CreatorId > 0 and lp.UserId == game.CreatorId)
end

local function makeSection(parent: Instance, title: string, accent: Color3, order: number, height: number): Frame
	local card = Theme.new("Frame", {
		Name = title .. "Section",
		BackgroundColor3 = Color3.fromRGB(22, 26, 48),
		Size = UDim2.new(1, 0, 0, height),
		LayoutOrder = order,
		Parent = parent,
	})
	Theme.Corner(card, 10)
	Theme.Stroke(card, Color3.fromRGB(48, 60, 105), 1.5)
	Theme.new("UIPadding", {
		PaddingTop = UDim.new(0, 6),
		PaddingBottom = UDim.new(0, 6),
		PaddingLeft = UDim.new(0, 8),
		PaddingRight = UDim.new(0, 8),
		Parent = card,
	})
	Theme.Label({
		Text = title,
		TextSize = 11,
		Font = Theme.FontBold,
		TextColor3 = accent,
		TextStrokeTransparency = 0.5,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.new(1, 0, 0, 14),
		Parent = card,
	})
	return card
end

local function makeChip(parent: Instance, text: string, color: Color3, width: number, order: number, cb: () -> ()): TextButton
	local b = Theme.Button({
		Text = text,
		Color = color,
		Size = UDim2.fromOffset(width, 30),
		TextSize = 12,
		Font = Theme.FontBold,
		Radius = 8,
		StrokeThickness = 1.5,
		LayoutOrder = order,
		Parent = parent,
		Callback = cb,
	})
	b.TextWrapped = false
	Theme.new("UITextSizeConstraint", { MinTextSize = 9, MaxTextSize = 12, Parent = b })
	return b
end

function DevConsole.Init(ctx: any)
	-- STRICT Studio/Creator Guard: do nothing & bind nothing for normal players.
	if not isAuthorized() then
		return
	end

	local panel = Theme.Panel(ctx.Gui, {
		Title = "DEV CONSOLE",
		Color = Color3.fromRGB(22, 34, 68),
		Width = 520,
		Height = 430,
	})
	ctx.RegisterPanel("DevConsole", panel)

	-- Dark cyber theme styling on the modal
	panel.Frame.BackgroundColor3 = Color3.fromRGB(14, 16, 30)
	local frameStroke = panel.Frame:FindFirstChildOfClass("UIStroke")
	if frameStroke then
		frameStroke.Color = Theme.Colors.Cyan
		frameStroke.Thickness = 3
	end
	local frameGrad = panel.Frame:FindFirstChildOfClass("UIGradient")
	if frameGrad then
		frameGrad.Color = ColorSequence.new(Color3.fromRGB(22, 26, 48), Color3.fromRGB(10, 12, 24))
	end

	local header = panel.Frame:FindFirstChild("Header")
	if header then
		local devIcon = Icons.Create(header, "Dev", 30)
		devIcon.AnchorPoint = Vector2.new(0, 0.5)
		devIcon.Position = UDim2.new(0, 16, 0.5, 0)
		devIcon.ZIndex = 3
	end
	panel.Title.Position = UDim2.fromOffset(54, 0)
	panel.Title.Size = UDim2.new(1, -130, 1, 0)
	panel.Title.TextSize = 26
	panel.Title.TextColor3 = Theme.Colors.Cyan

	-- Tiny DEV pill tucked cleanly above RightButtons (matching Obsidian Glass right rail)
	local chipParent: Instance
	local rightButtons = ctx.Gui:FindFirstChild("RightButtons")
	if rightButtons then
		chipParent = rightButtons
	else
		local fallback = Theme.new("Frame", {
			Name = "DevChipFallback",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(1, -12, 1, -132),
			Size = UDim2.fromOffset(58, 24),
			Parent = ctx.Gui,
		})
		Theme.HudScale(fallback, nil, 175)
		chipParent = fallback
	end

	local devChip: TextButton = Theme.new("TextButton", {
		Name = "DevChip",
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = Color3.fromRGB(11, 14, 24),
		BackgroundTransparency = 0.2,
		Size = UDim2.fromOffset(58, 24),
		LayoutOrder = 0,
		ZIndex = 2,
		Parent = chipParent,
	})
	Theme.Corner(devChip, 8)
	local chipStroke = Theme.Stroke(devChip, Theme.Colors.Cyan, 1, 0.35)
	chipStroke.Name = "Stroke"
	local chipScale = Theme.new("UIScale", { Name = "PressScale", Parent = devChip })
	devChip.MouseEnter:Connect(function()
		if Theme.IsTouch() then
			return
		end
		Theme.Tween(chipScale, 0.12, { Scale = 1.05 }, Enum.EasingStyle.Back)
		Theme.Tween(chipStroke, 0.12, { Transparency = 0.05 })
	end)
	devChip.MouseLeave:Connect(function()
		Theme.Tween(chipScale, 0.12, { Scale = 1 })
		Theme.Tween(chipStroke, 0.12, { Transparency = 0.35 })
	end)
	devChip.MouseButton1Down:Connect(function()
		Theme.Tween(chipScale, 0.08, { Scale = 0.94 })
	end)
	devChip.MouseButton1Up:Connect(function()
		Theme.Tween(chipScale, 0.14, { Scale = 1 }, Enum.EasingStyle.Back)
	end)
	devChip.Activated:Connect(function()
		Theme.PlaySound("Click", 0.4)
		ctx.TogglePanel("DevConsole")
	end)

	local chipIcon = Icons.Create(devChip, "Dev", 13)
	chipIcon.AnchorPoint = Vector2.new(0, 0.5)
	chipIcon.Position = UDim2.new(0, 6, 0.5, 0)
	chipIcon.ZIndex = 3
	local chipLbl = Theme.Label({
		Text = "DEV",
		TextSize = 10,
		Font = Theme.FontBold,
		TextColor3 = Theme.Colors.Cyan,
		TextStrokeTransparency = 0.85,
		TextWrapped = false,
		TextScaled = false,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(23, 0),
		Size = UDim2.new(1, -26, 1, 0),
		ZIndex = 3,
		Parent = devChip,
	})
	local _ = chipLbl

	-- Panel content body
	local scroller = Theme.Scroller(panel.Content, {
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = Theme.Colors.Cyan,
	})
	local pad = scroller:FindFirstChildOfClass("UIPadding")
	if pad then
		pad.PaddingTop = UDim.new(0, 0)
		pad.PaddingBottom = UDim.new(0, 4)
		pad.PaddingLeft = UDim.new(0, 2)
		pad.PaddingRight = UDim.new(0, 8)
	end
	Theme.List(scroller, 6, false, Enum.HorizontalAlignment.Center)

	local statusLabel = Theme.Label({
		Name = "Status",
		Text = "STUDIO / CREATOR MODE  •  KEY [~]",
		TextSize = 12,
		Font = Theme.FontBold,
		TextColor3 = Theme.Colors.SubText,
		TextStrokeTransparency = 0.5,
		TextWrapped = false,
		Size = UDim2.new(1, 0, 0, 18),
		LayoutOrder = 1,
		Parent = scroller,
	})

	-- Events: every event and island mini-game, started right now. A new event = one line here.
	local events: { { Label: string, Color: Color3, Cmd: string, Arg: string? } } = {
		{ Label = "Server Boss", Color = Color3.fromRGB(230, 60, 80), Cmd = "Boss" },
		{ Label = "Hub: Concert", Color = Color3.fromRGB(215, 60, 150), Cmd = "Concert" },
		{ Label = "Hub: Roast Battle", Color = Color3.fromRGB(225, 100, 30), Cmd = "Roast" },
		{ Label = "New Year Fireworks", Color = Color3.fromRGB(190, 145, 30), Cmd = "NewYear" },
		{ Label = "Lava: Volcano", Color = Color3.fromRGB(230, 80, 20), Cmd = "Volcano" },
		{ Label = "Desert: Sandstorm", Color = Color3.fromRGB(195, 118, 32), Cmd = "Sandstorm" },
		{ Label = "Frost: Ice Blocks", Color = Color3.fromRGB(52, 145, 195), Cmd = "IceBlocks" },
		{ Label = "Hub: News Headline", Color = Color3.fromRGB(205, 45, 75), Cmd = "News" },
		{ Label = "Hub: DO NOT PRESS", Color = Color3.fromRGB(215, 40, 50), Cmd = "RedButton" },
		{ Label = "Hub: Wall of Shame", Color = Color3.fromRGB(150, 95, 60), Cmd = "Shame" },
		{ Label = "Phone: New Posts", Color = Color3.fromRGB(40, 150, 130), Cmd = "Feed" },
		{ Label = "Cloud: Climb", Color = Color3.fromRGB(185, 150, 38), Cmd = "CloudClimb" },
		{ Label = "Jungle: T-Rex Eggs", Color = Color3.fromRGB(70, 150, 50), Cmd = "DinoNest" },
		{ Label = "Candy: Color Crunch", Color = Color3.fromRGB(230, 80, 160), Cmd = "ColorCrunch" },
		{ Label = "Swamp: Mudrick's Soup", Color = Color3.fromRGB(110, 140, 40), Cmd = "SwampSoup" },
		{ Label = "Underburn: Bomb Run", Color = Color3.fromRGB(200, 40, 70), Cmd = "BombRun" },
		{ Label = "Next Golden Phone", Color = Color3.fromRGB(190, 145, 30), Cmd = "GoldenPhone" },
		{ Label = "Next Hidden Room", Color = Color3.fromRGB(90, 110, 200), Cmd = "HiddenRoom" },
		{ Label = "Next Hidden Trophy", Color = Color3.fromRGB(130, 70, 200), Cmd = "HiddenTrophy" },
		{ Label = "All Silly Titles", Color = Color3.fromRGB(200, 90, 60), Cmd = "Titles" },
		{ Label = "Fishing: Big Bite", Color = Color3.fromRGB(50, 130, 200), Cmd = "CloudFishing" },
		{ Label = "Aquarium: Giants", Color = Color3.fromRGB(35, 140, 190), Cmd = "Aquarium" },
		{ Label = "Wild Potato", Color = Color3.fromRGB(170, 120, 55), Cmd = "WildPotato" },
		{ Label = "Flex Lawn: All Free", Color = Color3.fromRGB(190, 145, 30), Cmd = "Flex" },
		{ Label = "Vacation: All Back", Color = Color3.fromRGB(40, 140, 200), Cmd = "Vacation" },
		{ Label = "Lost Hat Box", Color = Color3.fromRGB(215, 80, 160), Cmd = "HatBox" },
		{ Label = "Boo: Ghost Bash", Color = Color3.fromRGB(130, 80, 200), Cmd = "BooBash" },
		{ Label = "Moon: Star Hop", Color = Color3.fromRGB(180, 140, 30), Cmd = "StarHop" },
		{ Label = "Car Race (nearest)", Color = Color3.fromRGB(50, 150, 90), Cmd = "Race" },
		{ Label = "Police Chase", Color = Color3.fromRGB(66, 112, 210), Cmd = "Police" },
		{ Label = "VIP: Golden Elevator", Color = Color3.fromRGB(190, 145, 30), Cmd = "VipHotel" },
		{ Label = "Swelling Crate", Color = Theme.Colors.Orange, Cmd = "SwellCrate" },
		{ Label = "Crown Clash", Color = Theme.Colors.Yellow, Cmd = "CrownClash" },
		{ Label = "Black Market Dealer", Color = Theme.Colors.Purple, Cmd = "BlackMarket" },
		{ Label = "Supply Drop", Color = Theme.Colors.GreenDark, Cmd = "ServerEvent", Arg = "Supply Drop" },
		{ Label = "Crate Rain", Color = Theme.Colors.Blue, Cmd = "ServerEvent", Arg = "Crate Rain" },
		{ Label = "Viral Hour", Color = Theme.Colors.Pink, Cmd = "ServerEvent", Arg = "Viral Hour" },
		{ Label = "Lucky Hour", Color = Theme.Colors.Green, Cmd = "ServerEvent", Arg = "Lucky Hour" },
		{ Label = "Sponsor Call", Color = Theme.Colors.Cash, Cmd = "SponsorCall" },
		{ Label = "Base: Influencer Drama", Color = Theme.Colors.Pink, Cmd = "Drama" },
	}
	for _, rule in ChaosPlan.List do
		table.insert(events, { Label = "Chaos: " .. rule.Name, Color = Theme.Darken(rule.Color, 0.2), Cmd = "Chaos", Arg = rule.Id })
	end
	local eventRows = math.ceil(#events / 3)
	local eventsCard = makeSection(scroller, "EVENTS  (START NOW)", Theme.Colors.Orange, 2, 26 + eventRows * 34)
	local eventsGrid = Theme.new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 16),
		Size = UDim2.new(1, 0, 0, eventRows * 34 - 4),
		Parent = eventsCard,
	})
	Theme.new("UIGridLayout", {
		CellSize = UDim2.fromOffset(148, 30),
		CellPadding = UDim2.fromOffset(6, 4),
		FillDirectionMaxCells = 3,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = eventsGrid,
	})
	for i, e in events do
		makeChip(eventsGrid, e.Label, e.Color, 148, i, function()
			ctx.Fire("DevCommand", e.Cmd, e.Arg)
			panel:Close()
		end)
	end

	-- Live events: the same one on every server at once (LiveEventService). The list is in Config.LiveEvents.
	local live = Config.LiveEvents
	local liveRows = math.ceil((#live.List + 1) / 3)
	local liveCard = makeSection(scroller, "LIVE EVENTS ON ALL SERVERS  (START NOW)", Theme.Colors.Red, 2, 26 + liveRows * 34)
	local liveGrid = Theme.new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 16),
		Size = UDim2.new(1, 0, 0, liveRows * 34 - 4),
		Parent = liveCard,
	})
	Theme.new("UIGridLayout", {
		CellSize = UDim2.fromOffset(148, 30),
		CellPadding = UDim2.fromOffset(6, 4),
		FillDirectionMaxCells = 3,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = liveGrid,
	})
	for i, def in live.List do
		makeChip(liveGrid, def.Name, Theme.Darken(def.Color, 0.25), 148, i, function()
			panel:Close()
			ctx.Confirm(def.Name .. "?", "Starts for EVERY player on ALL servers. " .. def.Desc, "START", Theme.Colors.Green, function()
				ctx.Fire("DevCommand", "LiveEvent", def.Id)
			end)
		end)
	end
	makeChip(liveGrid, "STOP EVENT", Theme.Colors.Grey, 148, #live.List + 1, function()
		ctx.Fire("DevCommand", "LiveEvent", "")
	end)

	-- 1. Level Section
	local levelCard = makeSection(scroller, "LEVEL", Theme.Colors.Cyan, 3, 58)
	local levelRow = Theme.new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 16),
		Size = UDim2.new(1, 0, 0, 30),
		Parent = levelCard,
	})
	Theme.List(levelRow, 4, true, Enum.HorizontalAlignment.Left)
	for i, lv in { 1, 5, 10, 20, 35, 50, 100 } do
		makeChip(levelRow, "Lv " .. tostring(lv), Color3.fromRGB(36, 118, 185), 44, i, function()
			ctx.Fire("DevCommand", "SetLevel", lv)
		end)
	end
	local lvInput: TextBox = Theme.new("TextBox", {
		Name = "LevelInput",
		BackgroundColor3 = Color3.fromRGB(12, 15, 30),
		Size = UDim2.fromOffset(66, 30),
		Text = "",
		PlaceholderText = "1-100",
		PlaceholderColor3 = Theme.Colors.Grey,
		Font = Theme.FontBold,
		TextSize = 13,
		TextColor3 = Theme.Colors.White,
		ClearTextOnFocus = false,
		LayoutOrder = 8,
		Parent = levelRow,
	})
	Theme.Corner(lvInput, 8)
	Theme.Stroke(lvInput, Theme.Colors.Cyan, 1.5, 0.2)
	makeChip(levelRow, "SET", Theme.Colors.Cyan, 52, 9, function()
		local n = tonumber(lvInput.Text)
		if not n then
			ctx.Toast("Enter a numeric level (1-100)", Theme.Colors.Orange)
			return
		end
		local lv = math.clamp(math.floor(n), 1, 100)
		lvInput.Text = tostring(lv)
		ctx.Fire("DevCommand", "SetLevel", lv)
	end)

	-- 2. Cash Section
	local cashCard = makeSection(scroller, "CASH", Theme.Colors.Cash, 4, 58)
	local cashRow = Theme.new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 16),
		Size = UDim2.new(1, 0, 0, 30),
		Parent = cashCard,
	})
	Theme.List(cashRow, 6, true, Enum.HorizontalAlignment.Left)
	local cashGrants = {
		{ Label = "+$10K", Amount = 10_000 },
		{ Label = "+$1M", Amount = 1_000_000 },
		{ Label = "+$100M", Amount = 100_000_000 },
		{ Label = "+$10B", Amount = 10_000_000_000 },
	}
	for i, g in cashGrants do
		makeChip(cashRow, g.Label, Theme.Colors.GreenDark, 108, i, function()
			ctx.Fire("DevCommand", "AddCash", g.Amount)
		end)
	end

	-- 3. Teleport Island Section
	local tpCard = makeSection(scroller, "TELEPORT ISLAND", Color3.fromRGB(190, 125, 255), 5, 126)
	local tpRow = Theme.new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 16),
		Size = UDim2.new(1, 0, 0, 98),
		Parent = tpCard,
	})
	Theme.new("UIGridLayout", {
		CellSize = UDim2.fromOffset(71, 30),
		CellPadding = UDim2.fromOffset(4, 4),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = tpRow,
	})
	local zones = {
		{ Label = "Hub", Id = "hub", Color = Color3.fromRGB(48, 145, 78) },
		{ Label = "Desert", Id = "desert", Color = Color3.fromRGB(195, 118, 32) },
		{ Label = "Boo", Id = "boo", Color = Color3.fromRGB(130, 80, 200) },
		{ Label = "Jungle", Id = "jungle", Color = Color3.fromRGB(70, 150, 50) },
		{ Label = "Frost", Id = "frost", Color = Color3.fromRGB(52, 145, 195) },
		{ Label = "Swamp", Id = "swamp", Color = Color3.fromRGB(110, 140, 40) },
		{ Label = "Candy", Id = "candy", Color = Color3.fromRGB(230, 80, 160) },
		{ Label = "Lava", Id = "lava", Color = Color3.fromRGB(195, 65, 28) },
		{ Label = "Underburn", Id = "underburn", Color = Color3.fromRGB(200, 40, 70) },
		{ Label = "Cloud", Id = "cloud", Color = Color3.fromRGB(185, 150, 38) },
		{ Label = "Moon", Id = "moon", Color = Color3.fromRGB(180, 140, 30) },
		{ Label = "Viral", Id = "viral", Color = Color3.fromRGB(200, 60, 160) },
		{ Label = "VIP", Id = "vip", Color = Color3.fromRGB(190, 145, 30) },
	}
	for i, z in zones do
		makeChip(tpRow, z.Label, z.Color, 71, i, function()
			ctx.Fire("DevCommand", "TeleportZone", z.Id)
		end)
	end

	-- 4. Tools Section
	local toolsCard = makeSection(scroller, "TOOLS", Theme.Colors.Yellow, 6, 128)
	local toolsRow1 = Theme.new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 16),
		Size = UDim2.new(1, 0, 0, 30),
		Parent = toolsCard,
	})
	Theme.List(toolsRow1, 6, true, Enum.HorizontalAlignment.Left)
	makeChip(toolsRow1, "Finish Base Timers", Theme.Colors.Orange, 148, 1, function()
		ctx.Fire("DevCommand", "FinishTimers")
	end)
	makeChip(toolsRow1, "Unlock All Cars", Theme.Colors.Blue, 148, 2, function()
		ctx.Fire("DevCommand", "UnlockVehicles")
	end)
	makeChip(toolsRow1, "Unlock All Weapons", Theme.Colors.Red, 148, 3, function()
		ctx.Fire("DevCommand", "UnlockWeapons")
	end)

	local toolsRow2 = Theme.new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 50),
		Size = UDim2.new(1, 0, 0, 30),
		Parent = toolsCard,
	})
	Theme.List(toolsRow2, 6, true, Enum.HorizontalAlignment.Left)
	makeChip(toolsRow2, "+1 Rebirth", Theme.Colors.Pink, 110, 1, function()
		ctx.Fire("DevCommand", "AddRebirth")
	end)
	makeChip(toolsRow2, "💥 Rebirth", Theme.Colors.Purple, 109, 2, function()
		ctx.Fire("DevCommand", "Rebirth")
		panel:Close()
	end)
	makeChip(toolsRow2, "Open Diamond Crate", Color3.fromRGB(48, 155, 210), 225, 3, function()
		ctx.Fire("DevCommand", "GiveCrate", "diamond")
		panel:Close()
	end)

	local toolsRow3 = Theme.new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 84),
		Size = UDim2.new(1, 0, 0, 30),
		Parent = toolsCard,
	})
	Theme.List(toolsRow3, 6, true, Enum.HorizontalAlignment.Left)
	makeChip(toolsRow3, "MAX BASE", Theme.Colors.Green, 148, 1, function()
		ctx.Fire("DevCommand", "MaxBase")
	end)
	makeChip(toolsRow3, "Secret Stops Server", Color3.fromRGB(170, 30, 170), 148, 2, function()
		ctx.Fire("DevCommand", "ServerMoment", "Secret")
		panel:Close()
	end)
	makeChip(toolsRow3, "Server Luck Bar 95%", Theme.Colors.Green, 148, 3, function()
		ctx.Fire("DevCommand", "ServerMoment", "Bar")
	end)

	-- Battle Pass: CLOUT for free, simulated Premium, clean season
	local passCard = makeSection(scroller, "BATTLE PASS (CLOUT) + ROBUX OFFERS", Theme.Colors.Pink, 8, 58)
	local passRow = Theme.new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 16),
		Size = UDim2.new(1, 0, 0, 30),
		Parent = passCard,
	})
	Theme.List(passRow, 6, true, Enum.HorizontalAlignment.Left)
	for i, b in { { "+200", 200 }, { "+2000", 2000 }, { "Premium", "Premium" }, { "Reset", "Reset" } } do
		makeChip(passRow, b[1] :: string, Theme.Colors.Pink, 70, i, function()
			ctx.Fire("DevCommand", "BattlePass", b[2])
		end)
	end
	makeChip(passRow, "Pop-up", Theme.Colors.Pink, 60, 5, function()
		panel:Close()
		ctx.ShowPassPromo()
	end)
	makeChip(passRow, "Next offer", Theme.Colors.Robux, 80, 6, function() -- every press shows the next Robux offer
		panel:Close()
		ctx.ShowOffer()
	end)

	-- 5. Crate hammer upgrade chance (server-side override for testing, resets on server restart)
	local upCard = makeSection(scroller, "CRATE HAMMER UPGRADE  (% per hit, Config = 2%)", Theme.Colors.Orange, 7, 92)
	local upRow1 = Theme.new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 16),
		Size = UDim2.new(1, 0, 0, 30),
		Parent = upCard,
	})
	Theme.List(upRow1, 4, true, Enum.HorizontalAlignment.Left)
	for i, pct in { 2, 10, 25, 50, 100 } do
		makeChip(upRow1, tostring(pct) .. "%", Color3.fromRGB(185, 105, 30), 50, i, function()
			ctx.Fire("DevCommand", "CrateUpgradeChance", pct)
		end)
	end
	local upInput: TextBox = Theme.new("TextBox", {
		Name = "UpgradeChanceInput",
		BackgroundColor3 = Color3.fromRGB(12, 15, 30),
		Size = UDim2.fromOffset(66, 30),
		Text = "",
		PlaceholderText = "0-100 %",
		PlaceholderColor3 = Theme.Colors.Grey,
		Font = Theme.FontBold,
		TextSize = 13,
		TextColor3 = Theme.Colors.White,
		ClearTextOnFocus = false,
		LayoutOrder = 10,
		Parent = upRow1,
	})
	Theme.Corner(upInput, 8)
	Theme.Stroke(upInput, Theme.Colors.Orange, 1.5, 0.2)
	makeChip(upRow1, "SET", Theme.Colors.Orange, 52, 11, function()
		local n = tonumber((upInput.Text:gsub("%%", "")))
		if not n then
			ctx.Toast("Enter a percent (0-100)", Theme.Colors.Orange)
			return
		end
		n = math.clamp(n, 0, 100)
		upInput.Text = tostring(n)
		ctx.Fire("DevCommand", "CrateUpgradeChance", n)
	end)

	local upRow2 = Theme.new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 50),
		Size = UDim2.new(1, 0, 0, 30),
		Parent = upCard,
	})
	Theme.List(upRow2, 6, true, Enum.HorizontalAlignment.Left)
	makeChip(upRow2, "Reset to Config", Theme.Colors.Grey, 148, 1, function()
		ctx.Fire("DevCommand", "CrateUpgradeChance", "reset")
	end)
	local pityOn = true
	local pityBtn: TextButton
	pityBtn = makeChip(upRow2, "Pity: ON", Theme.Colors.Green, 148, 2, function()
		pityOn = not pityOn
		pityBtn.Text = if pityOn then "Pity: ON" else "Pity: OFF"
		Theme.SetButtonColor(pityBtn, if pityOn then Theme.Colors.Green else Theme.Colors.Red)
		ctx.Fire("DevCommand", "CrateUpgradePity", pityOn)
	end)
	makeChip(upRow2, "Open Gold Crate", Color3.fromRGB(200, 150, 20), 148, 3, function()
		ctx.Fire("DevCommand", "GiveCrate", "gold")
		panel:Close()
	end)

	local function refreshStatus()
		local s = ctx.Snapshot
		if type(s) == "table" then
			statusLabel.Text = string.format(
				"Lv %d  •  %s  •  Rebirth %d  •  Toggle [~]",
				tonumber(s.Level) or 1,
				Theme.Money(s.Cash or 0),
				tonumber(s.Rebirths) or 0
			)
		end
	end
	table.insert(panel.OnOpen, refreshStatus)
	ctx.SnapshotChanged:Connect(function()
		if panel.IsOpen then
			refreshStatus()
		end
	end)
end

return DevConsole
