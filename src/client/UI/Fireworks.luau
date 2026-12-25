-- Fireworks: the shop (Menu -> Fireworks) and shooting. List and rules: Shared/Fireworks, server: FireworkService.
-- * SHOOT in the shop closes it, so the sky is free. Key X shoots the same one again (nothing left = opens the shop).
-- * After a shot a round AGAIN button stays over DANCE for a while: the way to repeat it on a tablet.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Plan = require(Shared:WaitForChild("Fireworks"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local FireworkSky = require(script.Parent.FireworkSky)
local Keys = require(script.Parent.Keys)
local Theme = require(script.Parent.Theme)

local Fireworks = {}

local AGAIN_SECONDS = 25
local GOLD = Color3.fromRGB(255, 176, 40)
local SKY = Color3.fromRGB(22, 20, 58)

local ctx: any
local panel: any
local again: TextButton
local againCount: TextLabel
local last: string? = nil
local lastShot = -math.huge
local readyAt = 0
local tiles: { [string]: { Buy: TextButton, Shoot: TextButton, Count: TextLabel } } = {}

local function count(id: string): number
	return Plan.Count(ctx.Snapshot, id)
end

local function refresh()
	local s = ctx.Snapshot
	if not s then
		return
	end
	local cash = tonumber(s.Cash) or 0
	if panel.IsOpen then
		for id, tile in tiles do
			local n = count(id)
			tile.Count.Text = "x" .. n
			tile.Count.TextColor3 = if n > 0 then Color3.new(1, 1, 1) else Theme.Colors.SubText
			Theme.SetButtonColor(tile.Shoot, if n > 0 then Theme.Colors.Orange else Theme.Colors.Grey)
			Theme.SetButtonColor(tile.Buy, if cash >= Plan.ById[id].Price and n < Plan.MaxStock then Theme.Colors.Green else Theme.Colors.Grey)
		end
	end
	local left = if last then count(last) else 0
	again.Visible = left > 0 and os.clock() - lastShot < AGAIN_SECONDS
	againCount.Text = "x" .. left
end

local function shoot(id: string)
	if count(id) < 1 then
		ctx.Toast("🎆 Buy one first!", Theme.Colors.Orange)
		return
	end
	panel:Close()
	last = id
	if os.clock() < readyAt then
		ctx.Toast("🎆 One at a time! Enjoy the view.", Theme.Colors.Orange) -- the server says no too
		return
	end
	lastShot = os.clock()
	ctx.Fire("FireworkAction", "Launch", id)
	refresh()
end

local function shootAgain()
	if last and count(last) > 0 then
		shoot(last)
	elseif not panel.IsOpen then
		ctx.OpenPanel("Fireworks")
	end
end

-- somebody's firework, mine too
local function onLaunch(info: any)
	local def = type(info) == "table" and Plan.ById[info.Id]
	if not def then
		return
	end
	if info.UserId == game:GetService("Players").LocalPlayer.UserId then
		readyAt = os.clock() + Plan.Seconds(def) + Plan.Rest
	end
	for _, shot in def.Shots do
		FireworkSky.Add({
			At = info.At + Plan.Rise + shot.T, From = info.Feet + info.Look * 3, To = Plan.BurstAt(info.Feet, info.Look, shot),
			Shape = shot.Shape, Color = shot.Color, R = shot.R or 18, Text = shot.Text, Extra = shot.Extra,
		})
	end
end

----------------------------------------------------------------------
-- Build
----------------------------------------------------------------------
-- the firework as it looks in the sky, drawn from the same dots
local function drawing(parent: Frame, def: any)
	local lo, hi = Vector2.new(math.huge, math.huge), Vector2.new(-math.huge, -math.huge)
	local dots: { { At: Vector2, Color: Color3, Size: number } } = {}
	local function dot(at: Vector2, color: Color3, size: number)
		lo, hi = Vector2.new(math.min(lo.X, at.X), math.min(lo.Y, at.Y)), Vector2.new(math.max(hi.X, at.X), math.max(hi.Y, at.Y))
		table.insert(dots, { At = at, Color = color, Size = size })
	end
	for _, shot in def.Shots do
		local r, middle = shot.R or 18, Vector2.new(shot.X or 0, shot.Y or 0)
		if shot.Extra then
			continue
		elseif shot.Shape == "Ball" or shot.Shape == "Willow" then
			for ring = 1, 3 do
				for k = 0, 11 do
					local a = (k + ring % 2 / 2) / 12 * math.pi * 2
					local out = Vector2.new(math.cos(a), math.sin(a)) * r * ring / 3
					local drop = if shot.Shape == "Willow" then r * 0.45 * (ring / 3) ^ 2 else 0
					dot(middle + out - Vector2.new(0, drop), shot.Color, 1.2 + ring * 0.4)
				end
			end
		else
			for _, at in Plan.Dots(shot.Shape, shot.Text, 0.75) do
				dot(middle + at * r, shot.Color, 2.2)
			end
		end
	end
	local size = hi - lo
	-- the box is about twice as wide as it is high
	local unit = math.max(size.X / 2, size.Y) * 1.15
	for _, d in dots do
		local at = (d.At - (lo + hi) / 2) / unit
		local f = Theme.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5 + at.X / 2, 0.5 - at.Y),
			Size = UDim2.fromOffset(d.Size * 2.2, d.Size * 2.2),
			BackgroundColor3 = d.Color,
			BorderSizePixel = 0,
			Parent = parent,
		})
		Theme.Corner(f, 4)
	end
end

local function buildTiles(scroller: ScrollingFrame)
	for i, def in Plan.List do
		local card = Theme.new("Frame", { Name = "Item_" .. def.Id, BackgroundColor3 = Theme.Colors.Card, LayoutOrder = i, Parent = scroller })
		Theme.Corner(card, 16)
		Theme.Stroke(card, Theme.Colors.Dark, 3)
		local sky = Theme.new("Frame", { Name = "Sky", BackgroundColor3 = SKY, ClipsDescendants = true, Position = UDim2.fromOffset(8, 8), Size = UDim2.new(1, -16, 0, 104), Parent = card })
		Theme.Corner(sky, 12)
		drawing(sky, def)
		local n = Theme.Label({
			Name = "Count", Text = "x0", TextSize = 20, TextWrapped = false, TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 4,
			AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 4), Size = UDim2.fromOffset(60, 24), Parent = sky,
		})
		Theme.Label({ Text = def.Name, TextSize = 20, TextWrapped = false, Position = UDim2.fromOffset(6, 114), Size = UDim2.new(1, -12, 0, 26), Parent = card })
		Theme.Label({
			Text = def.Joke, Font = Theme.FontBody, TextSize = 13, TextColor3 = Theme.Colors.SubText,
			Position = UDim2.fromOffset(6, 139), Size = UDim2.new(1, -12, 0, 32), Parent = card,
		})
		local function button(name: string, text: string, x: number, cb: () -> ()): TextButton
			return Theme.Button({
				Name = name, Text = text, TextSize = 18, Radius = 12, Position = UDim2.new(x, if x == 0 then 8 else 4, 1, -50), Size = UDim2.new(0.5, -12, 0, 42),
				Color = Theme.Colors.Grey, Parent = card, Callback = cb,
			} :: any)
		end
		tiles[def.Id] = {
			Count = n,
			Buy = button("Buy", Theme.Money(def.Price), 0, function()
				ctx.Fire("FireworkAction", "Buy", def.Id)
			end),
			Shoot = button("Shoot", "SHOOT", 0.5, function()
				shoot(def.Id)
			end),
		}
	end
end

local function buildAgain()
	again = Theme.new("TextButton", {
		Name = "FireworkAgain", Text = "", AutoButtonColor = false, BackgroundColor3 = Color3.new(1, 1, 1),
		AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0, -6), Size = UDim2.fromOffset(68, 68), Visible = false, ZIndex = 3,
		Parent = ctx.Gui:WaitForChild("SideActions"):WaitForChild("Inner"), -- the HUD hides it in cars and cutscenes
	})
	Theme.Corner(again, 68)
	Theme.Stroke(again, Color3.new(1, 1, 1), 3, 0)
	Theme.Gradient(again, Theme.Lighten(GOLD, 0.2), Theme.Darken(GOLD, 0.25), 90)
	local function text(value: string, size: number, y: number, h: number): TextLabel
		local l = Theme.Label({
			Text = value, Font = Theme.FontTitle, TextSize = size, TextWrapped = false, AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 4,
			Position = UDim2.fromScale(0.5, y), Size = UDim2.fromScale(0.94, h), Parent = again,
		})
		Theme.Outline(l, 2)
		return l
	end
	text("🎆", 26, 0.3, 0.45)
	againCount = text("", 15, 0.6, 0.24)
	text(if Theme.IsTouch() then "AGAIN" else "AGAIN [" .. Keys.Label("Firework") .. "]", 12, 0.82, 0.24)
	again.Activated:Connect(function()
		Theme.PlaySound("Click", 0.4)
		shootAgain()
	end)
end

function Fireworks.Init(c: any)
	ctx = c
	panel = Theme.Panel(ctx.Gui, { Title = "🎆 FIREWORKS", Color = GOLD, Width = 920, Height = 600, ShowCash = true })
	ctx.RegisterPanel("Fireworks", panel)
	local scroller = Theme.Scroller(panel.Content)
	-- three in a row, also on a narrow phone
	local grid = Theme.new("UIGridLayout", {
		CellSize = UDim2.new(1 / 3, -10, 0, 228), CellPadding = UDim2.fromOffset(10, 10), SortOrder = Enum.SortOrder.LayoutOrder, Parent = scroller,
	})
	grid.HorizontalAlignment = Enum.HorizontalAlignment.Center
	buildAgain()
	local built = false
	table.insert(panel.OnOpen, function()
		if not built then
			built = true
			buildTiles(scroller)
		end
		refresh()
	end)
	Keys.OnPress("Firework", shootAgain)
	ctx.SnapshotChanged:Connect(refresh)
	task.spawn(function()
		Remotes.Event("FireworkLaunch").OnClientEvent:Connect(onLaunch)
	end)
	task.spawn(function()
		while true do
			task.wait(1)
			if again.Visible then
				refresh()
			end
		end
	end)
end

return Fireworks
