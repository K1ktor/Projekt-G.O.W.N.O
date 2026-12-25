-- Tower: UI of the Fame Tower (server: TowerService, 3D scene: UI/TowerScene).
-- * window "FAME TOWER" (prompt at the tower door): pick one influencer, training for cash, unfinished climb
-- * battle HUD: floor, both HP bars, reward line, speed, leave
-- * knocked-out screen: free restart / leave next to the paid Continue (real price, no countdowns)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local FighterStats = require(Shared:WaitForChild("FighterStats"))
local TowerStats = require(Shared:WaitForChild("TowerStats"))
local Vacations = require(Shared:WaitForChild("Vacations"))
local Theme = require(script.Parent.Theme)
local Scene = require(script.Parent.TowerScene)

local Tower = {}

local T = Config.Tower
local C = Theme.Colors
local HUD_FRAMES = { "TopBar", "Menu", "RightButtons", "ActionBar", "SideActions" }

local ctx: any
local shownSpeed = 1 -- speed in the selector (may be a locked one)
local meta: any = { Best = 0, Checkpoint = 1, Tokens = 0, BoostRuns = 0, Speed = 1, Upgrades = {} }
local selected: string? = nil
local fromOne = false

local panel: any
local listFrame: ScrollingFrame
local detail: any = {}
local trainings: { any } = {} -- upgrade rows on both screens
local hud: any = {}
local lost: any = {}
local hiddenHud: { [GuiObject]: boolean }? = nil

----------------------------------------------------------------------
-- helpers
----------------------------------------------------------------------
local function setControls(enabled: boolean)
	pcall(function()
		local scripts = Players.LocalPlayer:FindFirstChild("PlayerScripts")
		local module = scripts and scripts:FindFirstChild("PlayerModule")
		local controls = module and (require(module) :: any):GetControls()
		if controls then
			if enabled then
				controls:Enable()
			else
				controls:Disable()
			end
		end
	end)
end

local function openingCrate(): boolean
	return ctx.IsOpeningCrate ~= nil and ctx.IsOpeningCrate() == true
end

local function price(key: string, isPass: boolean?): string
	local s = ctx.Snapshot
	local prices = s and type(s.LivePrices) == "table" and s.LivePrices[if isPass then "Passes" else "Products"]
	local live = type(prices) == "table" and prices[key]
	local def = if isPass then Config.GamePasses[key] else Config.Products[key]
	return "R$ " .. tostring(if type(live) == "number" and live > 0 then live else def.Price)
end

-- products / passes without an id can only be "bought" in Studio (simulated)
local function sellable(key: string, isPass: boolean?): boolean
	return (if isPass then Config.GamePasses[key] else Config.Products[key]).Id > 0 or RunService:IsStudio()
end

local function level(): number
	local s = ctx.Snapshot
	return if s and type(s.Level) == "number" then s.Level else 1
end

local function fighterOf(rec: any): any
	return TowerStats.Fighter(rec.Id, rec.Mutation, {
		Level = level(),
		Copies = rec.Copies,
		Upgrades = meta.Upgrades,
		Power = if meta.BoostRuns > 0 then 1 + T.BoostPower else 1,
	})
end

local function typeText(kind: string): string
	local t = FighterStats.Types[kind]
	return t.Emoji .. " " .. t.Name
end

local function mutationPrefix(name: string?): string
	return if name and name ~= "Normal" then name .. " " else ""
end

----------------------------------------------------------------------
-- training rows (shared by the window and the knocked-out screen)
----------------------------------------------------------------------
local function buildTraining(parent: Instance, width: number, buttonWidth: number)
	for _, u in T.Upgrades do
		local row = Theme.new("Frame", {
			BackgroundColor3 = C.Card,
			Size = UDim2.fromOffset(width, 44),
			Parent = parent,
		})
		Theme.Corner(row, 10)
		local label = Theme.Label({
			Text = "",
			TextSize = 16,
			TextXAlignment = Enum.TextXAlignment.Left,
			Position = UDim2.fromOffset(10, 0),
			Size = UDim2.new(1, -buttonWidth - 20, 1, 0),
			Parent = row,
		})
		local button = Theme.Button({
			Text = "",
			Color = C.Green,
			Size = UDim2.fromOffset(buttonWidth, 34),
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -6, 0.5, 0),
			TextSize = 17,
			Radius = 9,
			StrokeThickness = 2,
			Parent = row,
			Callback = function()
				ctx.Fire("TowerAction", "Upgrade", u.Key)
			end,
		})
		table.insert(trainings, { Def = u, Label = label, Button = button })
	end
end

local function refreshTraining()
	local s = ctx.Snapshot
	local cash = if s and type(s.Cash) == "number" then s.Cash else 0
	for _, row in trainings do
		local u = row.Def
		local lv = meta.Upgrades[u.Key] or 0
		local cost = Config.TowerUpgradeCost(u.Key, lv)
		row.Label.Text = string.format("%s %s +%d%%", u.Emoji, u.Name, math.floor(u.Per * lv * 100 + 0.5))
		row.Button.Text = if cost then Theme.Money(cost) else "MAX"
		local ok = cost ~= nil and cash >= cost
		Theme.SetButtonColor(row.Button, if ok then C.Green else C.Grey)
		Theme.SetButtonEnabled(row.Button, ok)
	end
end

----------------------------------------------------------------------
-- window
----------------------------------------------------------------------
local function refreshDetail()
	local s = ctx.Snapshot
	local rec = selected and s and s.Influencers and s.Influencers[selected]
	for _, ch in detail.Avatar:GetChildren() do
		ch:Destroy()
	end
	if rec then
		local f = fighterOf(rec)
		Theme.Avatar(detail.Avatar, rec.Id, UDim2.fromScale(1, 1), rec.Mutation)
		detail.Name.Text = mutationPrefix(rec.Mutation) .. f.Name
		detail.Stats.Text = string.format("❤️ %s   ⚔️ %s\n%s   %s", Config.FormatNumber(f.MaxHP), Config.FormatNumber(f.Atk), typeText(f.Type), Config.StarText(Config.StarsFromCopies(rec.Copies)))
	else
		detail.Name.Text = "Pick your influencer"
		detail.Stats.Text = "Open crates to get one!"
	end
	detail.Fame.Text = string.format("🔥 Fame Lv %d: +%d%% HP & damage", level(), math.floor(T.FamePerLevel * (level() - 1) * 100 + 0.5))
	local floor = if fromOne then 1 else meta.Checkpoint
	detail.Start.Text = string.format("START FROM FLOOR %d", floor)
	Theme.SetButtonEnabled(detail.Start, rec ~= nil and rec ~= false)
	detail.From.Visible = meta.Checkpoint > 1
	detail.From.Text = if fromOne then string.format("Use checkpoint: floor %d", meta.Checkpoint) else "Start from floor 1 instead"
	detail.Best.Text = string.format("🏆 Best floor: %d", meta.Best)
	local run = meta.Run
	detail.Resume.Visible = run ~= nil
	if run then
		local inf = Config.Influencers[run.Id]
		detail.ResumeText.Text = string.format("Unfinished climb: %s on floor %d%s", if inf then inf.Name else run.Id, run.Floor, if run.Lost then " (knocked out)" else "")
	end
	detail.Boost.Visible = sellable("TowerBoost")
	detail.BoostText.Text = if meta.BoostRuns > 0
		then string.format("⚡ Power Boost ON: +%d%% for %d more runs", T.BoostPower * 100, meta.BoostRuns)
		else string.format("⚡ +%d%% HP & damage for your next %d runs", T.BoostPower * 100, Config.Products.TowerBoost.Runs)
	detail.BoostButton.Text = price("TowerBoost")
end

local rebuildList

local function makeCard(entry: any, order: number)
	local rec = entry.Rec
	local inf = Config.Influencers[rec.Id]
	local on = entry.Uid == selected
	local card: TextButton = Theme.new("TextButton", {
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = if on then C.CardLight else C.Card,
		LayoutOrder = order,
		Parent = listFrame,
	})
	Theme.Corner(card, 12)
	Theme.Stroke(card, if on then C.Yellow else Theme.RarityBg(inf.Rarity), if on then 4 else 2)
	local av = Theme.Avatar(card, rec.Id, UDim2.fromOffset(58, 68), rec.Mutation)
	av.AnchorPoint = Vector2.new(0.5, 0)
	av.Position = UDim2.new(0.5, 0, 0, 6)
	Theme.Label({ Text = inf.Name, TextSize = 13, Position = UDim2.fromOffset(3, 74), Size = UDim2.new(1, -6, 0, 30), Parent = card })
	Theme.Label({
		Text = FighterStats.Types[entry.F.Type].Emoji .. " " .. Config.FormatNumber(TowerStats.Power(entry.F)),
		TextSize = 17,
		TextColor3 = C.Yellow,
		TextStrokeTransparency = 0,
		Position = UDim2.fromOffset(0, 104),
		Size = UDim2.new(1, 0, 0, 20),
		Parent = card,
	})
	card.Activated:Connect(function()
		Theme.PlaySound("Click", 0.4)
		selected = entry.Uid
		rebuildList()
	end)
end

local function sortedRecords(): { any }
	local s = ctx.Snapshot
	local list = {}
	for uid, rec in Vacations.Home(s, Theme.Now()) do
		if type(rec) == "table" and Config.Influencers[rec.Id] then
			table.insert(list, { Uid = uid, Rec = rec, F = fighterOf(rec) })
		end
	end
	table.sort(list, function(a, b)
		local pa, pb = TowerStats.Power(a.F), TowerStats.Power(b.F)
		if pa ~= pb then
			return pa > pb
		end
		return a.Uid < b.Uid
	end)
	return list
end

function rebuildList()
	local list = sortedRecords()
	local found = false
	for _, e in list do
		found = found or e.Uid == selected
	end
	if not found then
		selected = if list[1] then list[1].Uid else nil
	end
	for _, ch in listFrame:GetChildren() do
		if ch:IsA("TextButton") then
			ch:Destroy()
		end
	end
	for i, e in list do
		makeCard(e, i)
	end
	refreshDetail()
	refreshTraining()
end

local function buildPanel()
	panel = Theme.Panel(ctx.Gui, { Title = "🗼 FAME TOWER", Color = C.Pink, Width = 940, Height = 610 })
	ctx.RegisterPanel("Tower", panel)
	local content = panel.Content

	-- left: influencers
	local left = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -392, 1, 0), Parent = content })
	Theme.Label({
		Text = "One influencer fights its way up. How high can yours go?",
		TextSize = 16,
		Font = Theme.FontBody,
		TextColor3 = C.SubText,
		Size = UDim2.new(1, 0, 0, 24),
		Parent = left,
	})
	local holder = Theme.new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 28), Size = UDim2.new(1, 0, 1, -28), Parent = left })
	listFrame = Theme.Scroller(holder)
	Theme.new("UIGridLayout", {
		CellSize = UDim2.fromOffset(112, 130),
		CellPadding = UDim2.fromOffset(10, 10),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = listFrame,
	})

	-- right: details (scrolls on short screens)
	local rightHolder = Theme.new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0, 384, 1, 0), Parent = content })
	local right = Theme.Scroller(rightHolder)
	Theme.List(right, 7)
	local W = 356

	detail.Resume = Theme.new("Frame", { BackgroundColor3 = Theme.Darken(C.Orange, 0.45), Size = UDim2.fromOffset(W, 88), LayoutOrder = 1, Visible = false, Parent = right })
	Theme.Corner(detail.Resume, 12)
	Theme.Stroke(detail.Resume, C.Orange, 2)
	detail.ResumeText = Theme.Label({ Text = "", TextSize = 15, Position = UDim2.fromOffset(8, 4), Size = UDim2.new(1, -16, 0, 36), Parent = detail.Resume })
	Theme.Button({
		Text = "KEEP CLIMBING",
		Color = C.Orange,
		Size = UDim2.fromOffset(210, 36),
		Position = UDim2.fromOffset(10, 44),
		TextSize = 18,
		Parent = detail.Resume,
		Callback = function()
			ctx.Fire("TowerAction", "Resume")
		end,
	})
	Theme.Button({
		Text = "END IT",
		Color = C.Grey,
		Size = UDim2.fromOffset(116, 36),
		Position = UDim2.fromOffset(230, 44),
		TextSize = 18,
		Parent = detail.Resume,
		Callback = function()
			ctx.Fire("TowerAction", "Leave")
		end,
	})

	local card = Theme.new("Frame", { BackgroundColor3 = C.Card, Size = UDim2.fromOffset(W, 122), LayoutOrder = 2, Parent = right })
	Theme.Corner(card, 14)
	detail.Avatar = Theme.new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(10, 12), Size = UDim2.fromOffset(84, 98), Parent = card })
	detail.Name = Theme.Label({ Text = "", TextSize = 21, TextStrokeTransparency = 0, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(106, 6), Size = UDim2.new(1, -112, 0, 26), TextTruncate = Enum.TextTruncate.AtEnd, TextWrapped = false, Parent = card })
	detail.Stats = Theme.Label({ Text = "", TextSize = 17, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(106, 34), Size = UDim2.new(1, -112, 0, 44), Parent = card })
	detail.Fame = Theme.Label({ Text = "", TextSize = 14, TextColor3 = C.Orange, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(106, 82), Size = UDim2.new(1, -112, 0, 34), Parent = card })

	detail.Best = Theme.Label({ Text = "", TextSize = 18, TextColor3 = C.Yellow, TextStrokeTransparency = 0, Size = UDim2.fromOffset(W, 22), LayoutOrder = 3, Parent = right })
	detail.Start = Theme.Button({
		Text = "START",
		Color = C.Green,
		Size = UDim2.fromOffset(W, 56),
		TextSize = 25,
		LayoutOrder = 4,
		Parent = right,
		Callback = function()
			if not selected then
				return
			end
			local uid, one = selected, fromOne
			if meta.Run then
				ctx.Confirm("New climb?", "Your unfinished climb will end. You keep everything it earned.", "START", C.Green, function()
					ctx.Fire("TowerAction", "Start", uid, one)
				end)
			else
				ctx.Fire("TowerAction", "Start", uid, one)
			end
		end,
	})
	detail.From = Theme.Button({
		Text = "",
		Color = C.CardLight,
		Size = UDim2.fromOffset(W, 32),
		TextSize = 15,
		LayoutOrder = 5,
		StrokeThickness = 2,
		Parent = right,
		Callback = function()
			fromOne = not fromOne
			refreshDetail()
		end,
	})
	Theme.Label({ Text = "💪 TRAINING (forever, all influencers)", TextSize = 15, TextColor3 = C.SubText, Size = UDim2.fromOffset(W, 20), LayoutOrder = 6, Parent = right })
	local rows = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(W, 194), LayoutOrder = 7, Parent = right })
	Theme.List(rows, 6)
	buildTraining(rows, W, 120)

	detail.Boost = Theme.new("Frame", { BackgroundColor3 = C.Card, Size = UDim2.fromOffset(W, 50), LayoutOrder = 8, Parent = right })
	Theme.Corner(detail.Boost, 10)
	detail.BoostText = Theme.Label({ Text = "", TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(10, 0), Size = UDim2.new(1, -120, 1, 0), Parent = detail.Boost })
	detail.BoostButton = Theme.Button({
		Text = "",
		Color = C.Robux,
		Size = UDim2.fromOffset(94, 36),
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -6, 0.5, 0),
		TextSize = 17,
		StrokeThickness = 2,
		Parent = detail.Boost,
		Callback = function()
			ctx.Fire("PromptPurchase", "Product", "TowerBoost")
		end,
	})
	table.insert(panel.OnOpen, rebuildList)
end

----------------------------------------------------------------------
-- battle HUD
----------------------------------------------------------------------
local function hpColor(r: number): Color3
	return if r > 0.5 then C.Green elseif r > 0.22 then C.Yellow else C.Red
end

local function buildBar(parent: Instance, onRight: boolean): any
	local align = if onRight then Enum.TextXAlignment.Right else Enum.TextXAlignment.Left
	local box = Theme.new("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(if onRight then 0 else 1, 0),
		Position = UDim2.new(0.5, if onRight then 80 else -80, 0, 8),
		Size = UDim2.fromOffset(330, 84),
		Parent = parent,
	})
	local name = Theme.Label({ Text = "", TextSize = 21, TextStrokeTransparency = 0, TextXAlignment = align, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd, Size = UDim2.new(1, 0, 0, 26), Parent = box })
	local back = Theme.new("Frame", { BackgroundColor3 = C.Dark, Position = UDim2.fromOffset(0, 28), Size = UDim2.new(1, 0, 0, 28), Parent = box })
	Theme.Corner(back, 9)
	Theme.Stroke(back, C.White, 2, 0.4)
	local fill = Theme.new("Frame", {
		BackgroundColor3 = C.Green,
		AnchorPoint = Vector2.new(if onRight then 1 else 0, 0),
		Position = UDim2.fromScale(if onRight then 1 else 0, 0),
		Size = UDim2.fromScale(1, 1),
		Parent = back,
	})
	Theme.Corner(fill, 9)
	local num = Theme.Label({ Text = "", TextSize = 17, TextStrokeTransparency = 0, Size = UDim2.fromScale(1, 1), ZIndex = 3, Parent = back })
	local kind = Theme.Label({ Text = "", TextSize = 16, TextStrokeTransparency = 0.2, TextXAlignment = align, Position = UDim2.fromOffset(0, 59), Size = UDim2.new(1, 0, 0, 20), Parent = box })
	return { Name = name, Fill = fill, Num = num, Kind = kind, Max = 1 }
end

local function setBar(bar: any, hp: number, instant: boolean?)
	local r = math.clamp(hp / bar.Max, 0, 1)
	local goal = { Size = UDim2.fromScale(r, 1), BackgroundColor3 = hpColor(r) }
	Theme.Tween(bar.Fill, if instant then 0.05 else 0.2, goal)
	bar.Num.Text = Config.FormatNumber(math.ceil(hp)) .. " / " .. Config.FormatNumber(bar.Max)
end

-- Speed selector: arrows step through Config.Tower.Speeds. A locked speed can be looked at (that shows
-- the offer), but the climb keeps its real speed (meta.Speed) until the pass is owned.
local function ownsSpeed(speed: number): boolean
	local s = ctx.Snapshot
	return speed <= T.FreeSpeed or (s ~= nil and type(s.Passes) == "table" and s.Passes[T.SpeedPass] == true)
end

local function speedText()
	local index = table.find(T.Speeds, shownSpeed) or 1
	local locked = not ownsSpeed(shownSpeed)
	hud.Speed.Text = string.format(if locked then "🔒 %dx" else "%dx", shownSpeed)
	hud.Speed.TextColor3 = if locked then C.SubText elseif shownSpeed > T.FreeSpeed then C.Yellow else C.White
	hud.Slower.Visible = index > 1
	hud.Faster.Visible = index < #T.Speeds
	hud.Offer.Visible = locked
	if locked then
		hud.OfferBuy.Text = if sellable(T.SpeedPass, true) then "UNLOCK  " .. price(T.SpeedPass, true) else "SOON"
	end
end

local function pickSpeed(speed: number)
	shownSpeed = speed
	if ownsSpeed(speed) and speed ~= meta.Speed then
		meta.Speed = speed
		ctx.Fire("TowerAction", "Speed", speed)
	end
	speedText()
end

local function stepSpeed(by: number)
	local index = (table.find(T.Speeds, shownSpeed) or 1) + by
	pickSpeed(T.Speeds[math.clamp(index, 1, #T.Speeds)])
end

local function buildHud()
	local gui: ScreenGui = Theme.new("ScreenGui", {
		Name = "FameTowerUI",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 4, -- under the main UI, so toasts and the confirm window stay on top
		Enabled = false,
		Parent = Players.LocalPlayer:WaitForChild("PlayerGui"),
	})
	hud.Gui = gui
	hud.Root = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = gui })
	-- below the Roblox top bar
	local top = Theme.new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 58), Size = UDim2.fromOffset(840, 130), Parent = hud.Root })
	Theme.AutoScale(top, 840, nil)
	hud.Me = buildBar(top, false)
	hud.Foe = buildBar(top, true)
	hud.Floor = Theme.Label({ Text = "", TextSize = 46, TextStrokeTransparency = 0, TextColor3 = C.Yellow, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 22), Size = UDim2.fromOffset(150, 46), Parent = top })
	hud.Sub = Theme.Label({ Text = "FLOOR", TextSize = 18, TextStrokeTransparency = 0, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 2), Size = UDim2.fromOffset(150, 20), Parent = top })
	hud.Reward = Theme.Label({ Text = "", TextSize = 24, TextStrokeTransparency = 0, TextColor3 = C.Cash, TextTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 96), Size = UDim2.fromOffset(700, 30), Parent = top })

	local bottom = Theme.new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -18), Size = UDim2.fromOffset(400, 54), Parent = hud.Root })
	Theme.AutoScale(bottom, 400, nil)
	for _, arrow in { { "Slower", "◀", 0, -1 }, { "Faster", "▶", 166, 1 } } do
		hud[arrow[1]] = Theme.Button({
			Text = arrow[2],
			Color = C.Blue,
			Size = UDim2.fromOffset(50, 50),
			Position = UDim2.fromOffset(arrow[3], 0),
			TextSize = 24,
			Parent = bottom,
			Callback = function()
				stepSpeed(arrow[4])
			end,
		})
	end
	local speedBox = Theme.new("Frame", { BackgroundColor3 = C.Card, Position = UDim2.fromOffset(56, 0), Size = UDim2.fromOffset(104, 50), Parent = bottom })
	Theme.Corner(speedBox, 12)
	Theme.Stroke(speedBox, C.Blue, 3)
	hud.Speed = Theme.Label({ Text = "", TextSize = 28, TextStrokeTransparency = 0, Size = UDim2.fromScale(1, 1), Parent = speedBox })
	-- shown only while a locked speed is selected
	hud.Offer = Theme.new("Frame", { BackgroundColor3 = C.Card, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0, -10), Size = UDim2.fromOffset(400, 104), Visible = false, Parent = bottom })
	Theme.Corner(hud.Offer, 14)
	Theme.Stroke(hud.Offer, C.Robux, 3)
	Theme.Label({ Text = "⏩ 5x + 10x SPEED, FOREVER", TextSize = 19, TextStrokeTransparency = 0, Position = UDim2.fromOffset(8, 4), Size = UDim2.new(1, -16, 0, 24), Parent = hud.Offer })
	Theme.Label({ Text = "New floors pay in full, old floors pay less at 5x and 10x", TextSize = 13, Font = Theme.FontBody, TextColor3 = C.SubText, Position = UDim2.fromOffset(8, 28), Size = UDim2.new(1, -16, 0, 18), Parent = hud.Offer })
	hud.OfferBuy = Theme.Button({
		Text = "",
		Color = C.Robux,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -8),
		Size = UDim2.fromOffset(250, 44),
		TextSize = 21,
		Parent = hud.Offer,
		Callback = function()
			if sellable(T.SpeedPass, true) then
				ctx.Fire("PromptPurchase", "Pass", T.SpeedPass)
			end
		end,
	})
	Theme.Button({
		Text = "🚪 LEAVE",
		Color = C.Red,
		Size = UDim2.fromOffset(170, 50),
		Position = UDim2.fromOffset(230, 0),
		TextSize = 22,
		Parent = bottom,
		Callback = function()
			ctx.Confirm("Leave the tower?", "This climb ends. You keep all rewards.", "LEAVE", C.Red, function()
				ctx.Fire("TowerAction", "Leave")
			end)
		end,
	})
	hud.Bottom = bottom
end

----------------------------------------------------------------------
-- knocked-out screen
----------------------------------------------------------------------
local function buildLost()
	local W, H = 620, 520
	local shade = Theme.new("Frame", { BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.45, Size = UDim2.fromScale(1, 1), Active = true, Visible = false, ZIndex = 5, Parent = hud.Root })
	lost.Shade = shade
	local box = Theme.new("Frame", { BackgroundColor3 = C.Bg, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(W, H), Parent = shade })
	Theme.CustomScale(box, function(sc, vp)
		sc.Scale = math.min(1.25, vp.X * 0.96 / W, vp.Y * 0.94 / H)
	end)
	Theme.Corner(box, 22)
	Theme.Stroke(box, C.Dark, 5)
	Theme.Gradient(box, C.BgLight, C.Bg, 90)
	lost.Title = Theme.Label({ Text = "", TextSize = 34, TextStrokeTransparency = 0, Position = UDim2.fromOffset(16, 14), Size = UDim2.new(1, -32, 0, 40), Parent = box })
	lost.Summary = Theme.Label({ Text = "", TextSize = 19, TextColor3 = C.Cash, Position = UDim2.fromOffset(16, 56), Size = UDim2.new(1, -32, 0, 26), Parent = box })

	-- free choices first, same size as the paid one
	lost.Retry = Theme.Button({
		Text = "",
		Color = C.Green,
		Size = UDim2.fromOffset(286, 74),
		Position = UDim2.fromOffset(16, 94),
		TextSize = 21,
		Parent = box,
		Callback = function()
			ctx.Fire("TowerAction", "Start", selected)
		end,
	})
	Theme.Button({
		Text = "🚪 LEAVE\nkeep all rewards",
		Color = C.Blue,
		Size = UDim2.fromOffset(286, 74),
		Position = UDim2.fromOffset(318, 94),
		TextSize = 21,
		Parent = box,
		Callback = function()
			ctx.Fire("TowerAction", "Leave")
		end,
	})

	local paid = Theme.new("Frame", { BackgroundColor3 = C.Card, Position = UDim2.fromOffset(16, 182), Size = UDim2.fromOffset(588, 92), Parent = box })
	Theme.Corner(paid, 14)
	Theme.Stroke(paid, C.Robux, 2)
	lost.PaidTitle = Theme.Label({ Text = "", TextSize = 20, TextStrokeTransparency = 0, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(14, 8), Size = UDim2.fromOffset(390, 26), Parent = paid })
	lost.PaidText = Theme.Label({ Text = "", TextSize = 15, Font = Theme.FontBody, TextColor3 = C.SubText, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(14, 36), Size = UDim2.fromOffset(390, 48), Parent = paid })
	lost.Continue = Theme.Button({
		Text = "",
		Color = C.Robux,
		Size = UDim2.fromOffset(160, 62),
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, 0),
		TextSize = 24,
		Parent = paid,
		Callback = function()
			if meta.Tokens > 0 then
				ctx.Fire("TowerAction", "Continue")
			else
				ctx.Fire("PromptPurchase", "Product", "TowerContinue")
			end
		end,
	})

	Theme.Label({ Text = "💪 GET STRONGER (cash, forever)", TextSize = 16, TextColor3 = C.SubText, Position = UDim2.fromOffset(16, 284), Size = UDim2.new(1, -32, 0, 22), Parent = box })
	local rows = Theme.new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(16, 312), Size = UDim2.fromOffset(588, 194), Parent = box })
	Theme.List(rows, 6)
	buildTraining(rows, 588, 150)
end

local function showLost(state: any)
	local info, sum = state.Lost, state.Summary
	selected = if meta.Run then meta.Run.Uid else selected -- TRY AGAIN sends the same influencer
	lost.Title.Text = string.format("💫 Knocked out on floor %d!", info.Floor)
	lost.Summary.Text = string.format("Floors: %d   +%s   +%s FAME", sum.Floors, Theme.Money(sum.Cash), Config.FormatNumber(sum.Fame))
	lost.Retry.Text = string.format("🔁 TRY AGAIN\nfree, from floor %d", info.Restart)
	lost.PaidTitle.Text = string.format("❤️ Continue from floor %d", info.Floor)
	local canUse = info.ContinuesLeft > 0
	local saved = meta.Tokens > 0
	if not canUse then
		lost.PaidText.Text = "No continues left in this climb. Try again for free!"
		lost.Continue.Text = "MAX"
	elseif not saved and not sellable("TowerContinue") then
		lost.PaidText.Text = "Coming soon!"
		lost.Continue.Text = "SOON"
	else
		lost.PaidText.Text = string.format("Full HP, +%d%% power for this climb and a sure win on this floor. %d left in this climb.", T.ContinuePower * 100, info.ContinuesLeft)
		lost.Continue.Text = if saved then string.format("USE (%d)", meta.Tokens) else price("TowerContinue")
	end
	local on = canUse and (saved or sellable("TowerContinue"))
	Theme.SetButtonColor(lost.Continue, if on then C.Robux else C.Grey)
	Theme.SetButtonEnabled(lost.Continue, on)
	refreshTraining()
	if not lost.Shade.Visible then
		Theme.PlaySound("BattleLose", 0.4)
	end
	hud.Gui.Enabled = true
	hud.Bottom.Visible = false
	lost.Shade.Visible = true
end

----------------------------------------------------------------------
-- battle view on / off
----------------------------------------------------------------------
local function enterBattle()
	if hiddenHud then
		return
	end
	hiddenHud = {}
	for _, name in HUD_FRAMES do
		local f = ctx.Gui:FindFirstChild(name)
		if f and f:IsA("GuiObject") then
			(hiddenHud :: any)[f] = f.Visible
			f.Visible = false
		end
	end
	ctx.CloseAll()
	setControls(false)
end

local function exitBattle()
	hud.Gui.Enabled = false
	lost.Shade.Visible = false
	Scene.Stop()
	local saved = hiddenHud
	if not saved then
		return
	end
	hiddenHud = nil
	task.spawn(function()
		while openingCrate() do -- the crate scene restores what it saw, so wait for it
			task.wait(0.1)
		end
		if hiddenHud then
			for f, visible in saved do -- already climbing again: keep it hidden, remember the real state
				(hiddenHud :: any)[f] = visible
			end
			return
		end
		for f, visible in saved do
			if f.Parent then
				f.Visible = visible
			end
		end
		setControls(true)
	end)
end

local function showReward(cleared: any)
	local crate = cleared.Crate and Config.Crates[cleared.Crate]
	hud.Reward.Text = string.format("FLOOR %d CLEARED!  +%s  +%d FAME%s", cleared.Floor, Theme.Money(cleared.Cash), cleared.Fame, if crate then "  +" .. crate.Name else "")
	hud.Reward.TextTransparency = 0
	hud.Reward.TextStrokeTransparency = 0
	local text = hud.Reward.Text
	task.delay(2.2, function()
		if hud.Reward.Text == text then
			Theme.Tween(hud.Reward, 0.4, { TextTransparency = 1, TextStrokeTransparency = 1 })
		end
	end)
	Theme.PlaySound(if crate or TowerStats.IsBoss(cleared.Floor) then "RankUp" else "Cash", 0.5)
end

local function showFight(state: any)
	local fight = state.Fight
	enterBattle()
	lost.Shade.Visible = false
	hud.Gui.Enabled = true
	hud.Bottom.Visible = true
	if ownsSpeed(shownSpeed) then
		shownSpeed = meta.Speed
	end
	speedText()
	for i, side in { { hud.Me, fight.Me, fight.HP }, { hud.Foe, fight.Foe, fight.FoeHP } } do
		local bar, f, hp = side[1], side[2], side[3]
		bar.Max = f.MaxHP
		bar.Name.Text = mutationPrefix(f.Mutation) .. f.Name
		bar.Name.TextColor3 = if i == 1 then C.White elseif f.Boss then C.Yellow else Color3.fromRGB(255, 150, 150)
		bar.Kind.Text = typeText(f.Type)
		bar.Kind.TextColor3 = FighterStats.Types[f.Type].Color
		setBar(bar, f.MaxHP * hp, i == 2)
	end
	-- the type triangle in plain words
	local mult = TowerStats.TypeMult(fight.Me.Type, fight.Foe.Type)
	if mult > 1 then
		hud.Me.Kind.Text ..= "  STRONG!"
	elseif mult < 1 then
		hud.Foe.Kind.Text = "STRONG!  " .. hud.Foe.Kind.Text
	end
	hud.Floor.Text = tostring(fight.Floor)
	hud.Sub.Text = if fight.Foe.Boss then "👑 BOSS" else "FLOOR"
	if state.Cleared then
		showReward(state.Cleared)
	else
		hud.Reward.TextTransparency = 1
		hud.Reward.TextStrokeTransparency = 1
		Theme.PlaySound("BattleStart", 0.5)
	end
	Scene.Play(state, function(hit)
		setBar(if hit.By == 1 then hud.Foe else hud.Me, hit.HP)
	end)
end

local function onState(state: any)
	if type(state) ~= "table" or type(state.Meta) ~= "table" then
		return
	end
	meta = state.Meta
	if state.Phase == "Fight" then
		showFight(state)
	elseif state.Phase == "Lost" then
		if panel.IsOpen then
			panel:Close()
		end
		enterBattle()
		showLost(state)
	else
		exitBattle()
		if state.Summary and state.Summary.Floors > 0 then
			ctx.Toast(string.format("🗼 Climb over: %d floors, +%s, +%s FAME", state.Summary.Floors, Theme.Money(state.Summary.Cash), Config.FormatNumber(state.Summary.Fame)), C.Pink, 5)
		end
		if state.Open and not panel.IsOpen then
			ctx.OpenPanel("Tower")
		elseif panel.IsOpen then
			rebuildList()
		end
	end
end

----------------------------------------------------------------------
-- init
----------------------------------------------------------------------
function Tower.Init(c: any)
	ctx = c
	buildPanel()
	buildHud()
	buildLost()
	Scene.Init(ctx)

	local lastKey = ""
	ctx.SnapshotChanged:Connect(function(s: any)
		if hud.Offer.Visible then
			pickSpeed(shownSpeed) -- just bought: the locked speed on the selector starts to count
		end
		if lost.Shade.Visible then
			refreshTraining()
		elseif panel.IsOpen then
			-- snapshots come every second: rebuild the cards only when the collection or the level changed
			local n, copies = 0, 0
			for _, rec in s.Influencers or {} do
				n += 1
				copies += tonumber(rec.Copies) or 1
			end
			local key = n .. "|" .. copies .. "|" .. tostring(s.Level)
			if key ~= lastKey then
				lastKey = key
				rebuildList()
			else
				refreshTraining()
			end
		end
	end)

	-- crate scenes (level-up rewards) cover the fight for a moment: hide the battle HUD meanwhile
	RunService.Heartbeat:Connect(function()
		if hud.Gui.Enabled then
			local busy = openingCrate()
			if hud.Root.Visible == busy then
				hud.Root.Visible = not busy
				if not busy and hiddenHud then
					setControls(false)
				end
			end
		end
	end)

	Remotes.Event("TowerState").OnClientEvent:Connect(function(state)
		local ok, err = pcall(onState, state)
		if not ok then
			warn("[Tower] state error", err)
		end
	end)
end

return Tower
