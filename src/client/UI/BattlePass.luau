-- BattlePass panel + HUD button (data and rules: Shared/BattlePass, server: BattlePassService).
--   * HUD: wide "PASS LV 12" button with a progress bar and a claim badge inside ctx.PassSlot (HUD.luau).
--   * Tabs: REWARDS (premium track on top, free track below, limited influencer on the left),
--     CHALLENGES (weekly, open until the season ends), MY STYLE (trail / title / aura from the pass).
--   * Click a reward: ready -> claim, anything else -> what is inside (crates show their real odds).
--   * No fake timers: the countdown is the real end of the season. Premium is offered here and once per visit by UI/PassPromo.
-- Remotes: BattlePassAction (client), BattlePassEvent (server).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Pass = require(Shared:WaitForChild("BattlePass"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Theme = require(script.Parent.Theme)
local Icons = require(script.Parent.Icons)

local BattlePass = {}

local GOLD = Color3.fromRGB(255, 205, 50)
local GREEN = Color3.fromRGB(70, 225, 95)
local WHITE = Color3.new(1, 1, 1)
local INK = Theme.Ink
local FREE_BG = Color3.fromRGB(72, 96, 200)
local PAID_BG = Color3.fromRGB(222, 138, 24)
local GREY_NODE = Color3.fromRGB(70, 60, 105)
local COL_W = 122
local COL_GAP = 8
local HEAD_H = 72
local TABS_H = 50

local ctx: any
local panel: any
local season: any -- the season shown (running, or the last one the player took part in)
local serverOffset = 0
local tab = "Rewards"
local built = false
local lastSig = ""
local reopen = false -- the player claimed a crate here: come back after the opening scene

local hudBtn: TextButton?
local hudText: TextLabel
local hudFill: Frame
local hudBadge: Frame
local hudBadgeText: TextLabel

local levelText: TextLabel
local barText: TextLabel
local barFill: Frame
local timeText: TextLabel
local premiumBtn: TextButton
local premiumNote: TextLabel
local premiumTag: Frame
local plusOne: TextButton
local plusTen: TextButton
local claimAllBtn: TextButton
local tabBtns: { [string]: TextButton } = {}
local pages: { [string]: Frame } = {}
local track: ScrollingFrame
local cards: { [string]: any } = {} -- "Free3" / "Paid3"
local nodes: { [number]: any } = {}
local bonusCards: { [string]: any } = {}
local challengeScroll: ScrollingFrame
local styleScroll: ScrollingFrame
local info: Frame
local pulses: { GuiObject } = {}

----------------------------------------------------------------------
-- Data
----------------------------------------------------------------------
local function snap(): any
	return ctx and ctx.Snapshot
end

local function now(): number
	return os.time() + serverOffset
end

local function passState(): any
	local s = snap()
	local st = s and s.BattlePass
	return if type(st) == "table" then st else nil
end

local function income(): number
	local s = snap()
	return tonumber(s and s.BaseIncome) or 0
end

local function price(key: string): string
	local s = snap()
	local live = s and type(s.LivePrices) == "table" and type(s.LivePrices.Products) == "table" and s.LivePrices.Products[key]
	if type(live) == "number" and live > 0 then
		return "R$ " .. tostring(live)
	end
	return "R$ " .. tostring(Config.Products[key].Price)
end

local function longTime(sec: number): string
	local m = math.max(0, math.floor(sec / 60))
	local d, h = m // 1440, (m % 1440) // 60
	if d > 0 then
		return string.format("%dd %dh", d, h)
	end
	return string.format("%dh %dm", h, m % 60)
end

-- Darker bottom over the instance's own colour (the colour can still change later, unlike with Theme.Gradient).
local function shade(inst: Instance, bottom: Color3)
	Theme.new("UIGradient", { Color = ColorSequence.new(WHITE, bottom), Rotation = 90, Parent = inst })
end

-- White text with a thick outline, scaled into its box.
local function fatLabel(props: { [string]: any }, max: number, thickness: number?): TextLabel
	props.TextScaled = true
	props.TextStrokeTransparency = 1
	props.Font = props.Font or Theme.FontTitle
	local lbl = Theme.Label(props)
	Theme.new("UITextSizeConstraint", { MaxTextSize = max, MinTextSize = 8, Parent = lbl })
	Theme.Outline(lbl, thickness)
	return lbl
end

----------------------------------------------------------------------
-- Reward pictures
----------------------------------------------------------------------
local function image(parent: Instance, name: string, emoji: string, size: number): GuiObject
	local props: { [string]: any } = {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(size, size),
		Parent = parent,
	}
	local id = Icons.Image(name)
	if id then
		props.Image = id
		props.ScaleType = Enum.ScaleType.Fit
		return Theme.new("ImageLabel", props)
	end
	props.Text = emoji
	props.TextScaled = true
	return Theme.Label(props)
end

-- Small crate in the crate's own colour (flat frames, so 50 of them cost nothing).
local function crateArt(parent: Instance, color: Color3)
	local function f(props: { [string]: any }): Frame
		props.BorderSizePixel = 0
		props.Parent = props.Parent or parent
		return Theme.new("Frame", props)
	end
	local body = f({ BackgroundColor3 = color, Position = UDim2.fromScale(0.12, 0.36), Size = UDim2.fromScale(0.76, 0.56) })
	Theme.Corner(body, 6)
	Theme.Stroke(body, INK, 2)
	shade(body, Color3.fromRGB(150, 150, 165))
	local lid = f({ BackgroundColor3 = Theme.Lighten(color, 0.25), Position = UDim2.fromScale(0.06, 0.12), Size = UDim2.fromScale(0.88, 0.28), ZIndex = 2 })
	Theme.Corner(lid, 6)
	Theme.Stroke(lid, INK, 2)
	for _, x in { 0.27, 0.65 } do
		f({ BackgroundColor3 = Theme.Darken(color, 0.45), Position = UDim2.fromScale(x, 0.14), Size = UDim2.fromScale(0.08, 0.76), ZIndex = 3 })
	end
	local lock = f({ BackgroundColor3 = GOLD, Position = UDim2.fromScale(0.42, 0.32), Size = UDim2.fromScale(0.16, 0.22), ZIndex = 4 })
	Theme.Corner(lock, 4)
	Theme.Stroke(lock, INK, 1.5)
end

local function cosmeticArt(parent: Instance, c: any)
	if c.Slot == "Trail" then
		for i = 1, 3 do
			local streak = Theme.new("Frame", {
				BackgroundColor3 = WHITE,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5 + (i - 2) * 0.05, 0.22 + i * 0.14),
				Size = UDim2.fromScale(if i == 2 then 0.94 else 0.66, 0.12),
				Rotation = -14,
				Parent = parent,
			})
			Theme.Corner(streak, 20)
			local g = Theme.new("UIGradient", { Color = Pass.Gradient(c), Transparency = NumberSequence.new(0, 0.55), Parent = streak })
			g.Rotation = 180
		end
		local shoe = image(parent, "Shoe", "👟", 0.42)
		shoe.Position = UDim2.fromScale(0.82, 0.3)
		shoe.ZIndex = 3
	elseif c.Slot == "Title" then
		local plate = Theme.new("Frame", {
			BackgroundColor3 = INK,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1.35, 0.62),
			Parent = parent,
		})
		Theme.Corner(plate, 8)
		Theme.Stroke(plate, c.Colors[#c.Colors], 2)
		local lbl = Theme.Label({
			Text = c.Name,
			Font = Theme.FontTitle,
			TextScaled = true,
			TextStrokeTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.52),
			Size = UDim2.fromScale(0.9, 0.84),
			Parent = plate,
		})
		Theme.new("UIGradient", { Color = Pass.Gradient(c), Rotation = 90, Parent = lbl })
	else
		for i, size in { 0.95, 0.66, 0.36 } do
			local ring = Theme.new("Frame", {
				BackgroundColor3 = c.Colors[1],
				BackgroundTransparency = 0.82,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.55),
				Size = UDim2.fromScale(size * 1.2, size * 0.72),
				Parent = parent,
			})
			Theme.new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = ring })
			Theme.Stroke(ring, c.Colors[(i - 1) % #c.Colors + 1], 3)
		end
	end
end

-- Square picture of a reward, `scale` = part of the parent's height.
local function rewardArt(parent: Instance, r: any, pos: UDim2, size: UDim2): Frame
	local holder = Theme.new("Frame", {
		Name = "Art",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = pos,
		Size = size,
		Parent = parent,
	})
	Theme.new("UIAspectRatioConstraint", { AspectRatio = 1, Parent = holder })
	if r.Kind == "Crate" then
		local c = Config.Crates[r.CrateId]
		crateArt(holder, c and c.Color or GOLD)
		if (r.Count or 1) > 1 then
			fatLabel({ Text = "x" .. r.Count, TextColor3 = GOLD, Position = UDim2.fromScale(0.66, 0.6), Size = UDim2.fromScale(0.6, 0.45), ZIndex = 6, Parent = holder }, 26)
		end
	elseif r.Kind == "Cash" then
		image(holder, "CashStack", "💵", 1)
	elseif r.Kind == "Luck" then
		image(holder, "Clover", "🍀", 0.95)
	elseif r.Kind == "Cosmetic" then
		cosmeticArt(holder, Pass.Cosmetics[r.Id])
	else
		local av = Theme.Avatar(holder, r.Id, UDim2.fromScale(1, 1))
		av.AnchorPoint = Vector2.new(0.5, 0.5)
		av.Position = UDim2.fromScale(0.5, 0.5)
	end
	return holder
end

----------------------------------------------------------------------
-- "What is inside" card
----------------------------------------------------------------------
local function describe(r: any): string
	if r.Kind == "Crate" then
		local c = Config.Crates[r.CrateId]
		local rows = {}
		local rarities = {}
		for rarity in c.Odds do
			table.insert(rarities, rarity)
		end
		table.sort(rarities, function(a, b)
			return Config.Rarities[a].Order > Config.Rarities[b].Order
		end)
		local total = 0
		for _, rarity in rarities do
			total += c.Odds[rarity]
		end
		for _, rarity in rarities do
			table.insert(rows, string.format("%s %s%%", rarity, tostring(math.floor(c.Odds[rarity] / total * 1000 + 0.5) / 10)))
		end
		return "Chances: " .. table.concat(rows, "  •  ")
	elseif r.Kind == "Cash" then
		return string.format("%d minutes of your income (at least $%s). Upgrade your base first to get more!", (r.Seconds or 0) // 60, Config.FormatNumber(r.Min or 0))
	elseif r.Kind == "Luck" then
		return "Rarer influencers from every crate while it runs."
	elseif r.Kind == "Cosmetic" then
		local c = Pass.Cosmetics[r.Id]
		return if c.Slot == "Trail" then "Follows you everywhere and everyone sees it. Yours forever!"
			elseif c.Slot == "Title" then "Shown above your name for the whole server. Yours forever!"
			else "New colors for the aura under your feet. Yours forever!"
	end
	local inf = Config.Influencers[r.Id]
	return string.format("Earns $%s per second! Only in this pass, never in crates. Nobody can steal it from you.", Config.FormatNumber(inf.Income))
end

local function showInfo(r: any, status: string)
	info:ClearAllChildren()
	local box = Theme.new("TextButton", { -- a button, so clicks on it do not close the card
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = Theme.Colors.Bg,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(560, 290),
		ZIndex = 2,
		Parent = info,
	})
	Theme.Corner(box, 20)
	Theme.Stroke(box, GOLD, 4)
	Theme.Gradient(box, Theme.Colors.CardLight, Theme.Colors.Card, 90)
	rewardArt(box, r, UDim2.new(0, 104, 0.4, 0), UDim2.fromOffset(130, 130))
	fatLabel({ Text = Pass.RewardText(r, income()), TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(204, 22), Size = UDim2.new(1, -228, 0, 44), Parent = box }, 34, 2.5)
	fatLabel({ Text = status, TextColor3 = GOLD, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(204, 68), Size = UDim2.new(1, -228, 0, 24), Parent = box }, 20)
	Theme.Label({
		Text = describe(r),
		TextSize = 21,
		Font = Theme.FontBody,
		TextStrokeTransparency = 1,
		TextColor3 = WHITE,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		Position = UDim2.fromOffset(204, 102),
		Size = UDim2.new(1, -228, 0, 116),
		Parent = box,
	})
	Theme.Button({
		Text = "OK",
		Color = Theme.Colors.Blue,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -14),
		Size = UDim2.fromOffset(170, 46),
		Parent = box,
		Callback = function()
			info.Visible = false
		end,
	})
	info.Visible = true
end

----------------------------------------------------------------------
-- Actions
----------------------------------------------------------------------
local function act(...: any)
	ctx.Fire("BattlePassAction", ...)
end

local function sparkle(at: GuiObject)
	Theme.PlaySound("Coin", 0.5, 1.2)
	if ctx.Juice then
		ctx.Juice.Pop("CLAIMED!", GREEN, { Size = 30, Pos = at.AbsolutePosition + at.AbsoluteSize / 2, Force = true })
	end
end

local function clickReward(trackName: string, level: number, card: any)
	local st = passState()
	local r = card.Reward
	if card.State == "ready" then
		if r.Kind == "Crate" then
			reopen = true
		else
			sparkle(card.Btn)
		end
		act("Claim", trackName, level)
		return
	end
	local status
	if card.State == "claimed" then
		status = "ALREADY CLAIMED"
	elseif trackName == "Paid" and not (st and st.Premium) then
		status = string.format("PREMIUM • LEVEL %d", level)
	else
		status = string.format("UNLOCKS AT LEVEL %d", level)
	end
	showInfo(r, status)
end

----------------------------------------------------------------------
-- Reward track
----------------------------------------------------------------------
-- The picture of a title already shows its name.
local function cardText(r: any): string
	local c = r.Kind == "Cosmetic" and Pass.Cosmetics[r.Id]
	return if c and c.Slot == "Title" then "New title" else Pass.RewardText(r, income())
end

local function makeCard(parent: Instance, r: any, paid: boolean, y: UDim, h: UDim, onClick: (any) -> ()): any
	local base = if paid then PAID_BG else FREE_BG
	local btn: TextButton = Theme.new("TextButton", {
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = base,
		Position = UDim2.new(UDim.new(0, 0), y),
		Size = UDim2.new(UDim.new(1, 0), h),
		ClipsDescendants = false,
		Parent = parent,
	})
	Theme.Corner(btn, 14)
	local stroke = Theme.Stroke(btn, Theme.Lighten(base, 0.25), 3)
	shade(btn, Color3.fromRGB(165, 155, 170))
	local art = rewardArt(btn, r, UDim2.fromScale(0.5, 0.34), UDim2.fromScale(0.62, 0.46))
	local text = fatLabel({
		Text = cardText(r),
		Position = UDim2.new(0, 5, 0.62, 0),
		Size = UDim2.new(1, -10, 0.35, 0),
		ZIndex = 3,
		Parent = btn,
	}, 19)
	local claim = Theme.new("Frame", {
		Name = "Claim",
		BackgroundColor3 = GREEN,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, 4),
		Size = UDim2.new(1, -8, 0.26, 0),
		Visible = false,
		ZIndex = 4,
		Parent = btn,
	})
	Theme.Corner(claim, 10)
	Theme.Stroke(claim, INK, 2)
	Theme.new("UIScale", { Name = "Pulse", Parent = claim })
	fatLabel({ Text = "CLAIM", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.9, 0.84), ZIndex = 5, Parent = claim }, 24)
	-- corner mark: lock or check
	local mark = Theme.new("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -3, 0, 3),
		Size = UDim2.fromOffset(26, 26),
		ZIndex = 6,
		Parent = btn,
	})
	local lock = image(mark, "Lock", "🔒", 0.9)
	local check = image(mark, "Check", "✅", 1.1)
	local dim = Theme.new("Frame", { BackgroundColor3 = INK, BackgroundTransparency = 0.45, Size = UDim2.fromScale(1, 1), ZIndex = 5, Visible = false, Parent = btn })
	Theme.Corner(dim, 14)
	local card: any = { Btn = btn, Stroke = stroke, Edge = Theme.Lighten(base, 0.25), Text = text, Claim = claim, Lock = lock, Check = check, Dim = dim, Reward = r, State = "locked", Art = art }
	btn.Activated:Connect(function()
		Theme.PlaySound("Click", 0.4)
		onClick(card)
	end)
	return card
end

local function setCard(card: any, state: string)
	card.State = state
	card.Claim.Visible = state == "ready"
	card.Lock.Visible = state == "locked"
	card.Check.Visible = state == "claimed"
	card.Dim.Visible = state == "claimed"
	card.Stroke.Color = if state == "ready" then GREEN else card.Edge
	card.Stroke.Thickness = if state == "ready" then 4 else 3
	card.Text.Text = cardText(card.Reward)
	-- the CLAIM strip takes the bottom of the card, the rest moves up
	local ready = state == "ready"
	card.Art.Position = UDim2.fromScale(0.5, if ready then 0.28 else 0.34)
	card.Text.Position = UDim2.new(0, 5, if ready then 0.52 else 0.62, 0)
	card.Text.Size = UDim2.new(1, -10, if ready then 0.24 else 0.35, 0)
end

local function sideTag(text: string, color: Color3, y: UDim, h: UDim, parent: Instance)
	local tag = Theme.new("Frame", { BackgroundColor3 = color, Position = UDim2.new(UDim.new(0, 0), y), Size = UDim2.new(UDim.new(0, 34), h), Parent = parent })
	Theme.Corner(tag, 12)
	shade(tag, Color3.fromRGB(170, 170, 180))
	fatLabel({ Text = text, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(110, 28), Rotation = -90, Parent = tag }, 22)
end

-- 3D influencer that slowly turns left and right while active() (also used by UI/PassPromo).
function BattlePass.InfluencerView(parent: Instance, inf: any, pos: UDim2, size: UDim2, active: () -> boolean)
	local shown = pcall(function()
		local ModelLibrary = require(Shared.Models.ModelLibrary)
		local view: ViewportFrame = Theme.new("ViewportFrame", {
			BackgroundTransparency = 1,
			Position = pos,
			Size = size,
			Ambient = Color3.fromRGB(180, 180, 190),
			LightColor = WHITE,
			LightDirection = Vector3.new(-0.6, -1, 1),
			Parent = parent,
		})
		local model = ModelLibrary.Influencer(inf.Id, {})
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") and d:GetAttribute("Group") == "set" then
				d:Destroy()
			end
		end
		model.Parent = view
		local cf, ext = model:GetBoundingBox()
		local cam = Instance.new("Camera")
		cam.FieldOfView = 30
		cam.Parent = view
		view.CurrentCamera = cam
		local dist = math.max(ext.X, ext.Y) * 2.15
		local t = 0
		local turn = RunService.RenderStepped:Connect(function(dt)
			if active() then
				t += dt
				local a = math.sin(t * 0.8) * 0.6
				cam.CFrame = CFrame.lookAt(cf.Position + Vector3.new(math.sin(a), 0.12, -math.cos(a)) * dist, cf.Position)
			end
		end)
		view.Destroying:Connect(function()
			turn:Disconnect()
		end)
	end)
	if not shown then
		local box = Theme.new("Frame", { BackgroundTransparency = 1, Position = pos, Size = size, Parent = parent })
		local av = Theme.Avatar(box, inf.Id, UDim2.fromScale(0.8, 0.8))
		av.AnchorPoint = Vector2.new(0.5, 0.5)
		av.Position = UDim2.fromScale(0.5, 0.5)
	end
end

local function buildShowcase(parent: Instance)
	local inf = Config.Influencers[season.Limited]
	local box: TextButton = Theme.new("TextButton", {
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = season.Color,
		Size = UDim2.new(0.21, 0, 1, 0),
		ClipsDescendants = true,
		Parent = parent,
	})
	Theme.Corner(box, 18)
	Theme.Stroke(box, GOLD, 4)
	shade(box, Color3.fromRGB(70, 50, 110))
	BattlePass.InfluencerView(box, inf, UDim2.fromScale(0, 0.1), UDim2.fromScale(1, 0.62), function()
		return panel.IsOpen and tab == "Rewards"
	end)
	local ribbon = Theme.new("Frame", { BackgroundColor3 = GOLD, Size = UDim2.new(1, 0, 0.1, 0), ZIndex = 3, Parent = box })
	Theme.Corner(ribbon, 14)
	fatLabel({ Text = "★ LIMITED ★", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.52), Size = UDim2.fromScale(0.92, 0.86), ZIndex = 4, Parent = ribbon }, 26)
	fatLabel({ Text = string.upper(inf.Name), Position = UDim2.new(0, 8, 0.71, 0), Size = UDim2.new(1, -16, 0.1, 0), ZIndex = 4, Parent = box }, 30, 2.5)
	fatLabel({ Text = "$" .. Config.FormatNumber(inf.Income) .. "/s", TextColor3 = Theme.Colors.Cash, Position = UDim2.new(0, 8, 0.81, 0), Size = UDim2.new(1, -16, 0.08, 0), ZIndex = 4, Parent = box }, 26)
	fatLabel({ Text = string.format("PREMIUM LEVEL %d", Pass.MaxLevel), TextColor3 = GOLD, Position = UDim2.new(0, 8, 0.895, 0), Size = UDim2.new(1, -16, 0.075, 0), ZIndex = 4, Parent = box }, 20)
	box.Activated:Connect(function()
		Theme.PlaySound("Click", 0.4)
		showInfo(season.Paid[Pass.MaxLevel], string.format("PREMIUM • LEVEL %d", Pass.MaxLevel))
	end)
end

local PAID_Y, PAID_H = UDim.new(0, 4), UDim.new(0.5, -26)
local FREE_Y, FREE_H = UDim.new(0.5, 26), UDim.new(0.5, -42)

local function buildTrack(page: Frame)
	buildShowcase(page)
	local right = Theme.new("Frame", { BackgroundTransparency = 1, Position = UDim2.new(0.21, 12, 0, 0), Size = UDim2.new(0.79, -12, 1, 0), Parent = page })
	sideTag("PREMIUM", GOLD, PAID_Y, PAID_H, right)
	sideTag("FREE", Theme.Colors.Blue, FREE_Y, FREE_H, right)
	track = Theme.new("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(40, 0),
		Size = UDim2.new(1, -40, 1, 0),
		ScrollingDirection = Enum.ScrollingDirection.X,
		ScrollBarThickness = 10,
		ScrollBarImageColor3 = GOLD,
		CanvasSize = UDim2.fromOffset((Pass.MaxLevel + 1) * (COL_W + COL_GAP) + 16, 0),
		Parent = right,
	})
	-- the road between the levels
	Theme.new("Frame", { BackgroundColor3 = INK, BorderSizePixel = 0, Position = UDim2.new(0, 0, 0.5, -5), Size = UDim2.new(1, 0, 0, 10), Parent = track })
	for level = 1, Pass.MaxLevel do
		local col = Theme.new("Frame", {
			Name = "Level" .. level,
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(6 + (level - 1) * (COL_W + COL_GAP), 0),
			Size = UDim2.new(0, COL_W, 1, 0),
			Parent = track,
		})
		local node = Theme.new("Frame", {
			BackgroundColor3 = GREY_NODE,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(if level % 10 == 0 then 64 else 48, 32),
			ZIndex = 3,
			Parent = col,
		})
		Theme.Corner(node, 16)
		local stroke = Theme.Stroke(node, INK, 3)
		fatLabel({ Text = tostring(level), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.9, 0.86), ZIndex = 4, Parent = node }, 24)
		nodes[level] = { Node = node, Stroke = stroke }
		for _, trackName in { "Paid", "Free" } do
			local r = season[trackName][level]
			if r then
				local paid = trackName == "Paid"
				cards[trackName .. level] = makeCard(col, r, paid, if paid then PAID_Y else FREE_Y, if paid then PAID_H else FREE_H, function(card)
					clickReward(trackName, level, card)
				end)
			end
		end
	end
	-- after the last level: an endless bonus crate
	local col = Theme.new("Frame", {
		Name = "Bonus",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(6 + Pass.MaxLevel * (COL_W + COL_GAP), 0),
		Size = UDim2.new(0, COL_W, 1, 0),
		Parent = track,
	})
	local node = Theme.new("Frame", { BackgroundColor3 = season.Color, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(110, 32), ZIndex = 3, Parent = col })
	Theme.Corner(node, 16)
	Theme.Stroke(node, INK, 3)
	fatLabel({ Text = "BONUS", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.9, 0.86), ZIndex = 4, Parent = node }, 22)
	for trackName, r in { Paid = Pass.BonusPaid, Free = Pass.BonusFree } :: { [string]: any } do
		local paid = trackName == "Paid"
		bonusCards[trackName] = makeCard(col, r, paid, if paid then PAID_Y else FREE_Y, if paid then PAID_H else FREE_H, function(card)
			if card.State == "ready" then
				reopen = true
				act("ClaimBonus")
			else
				showInfo(r, string.format("EVERY %d CLOUT AFTER LEVEL %d", Pass.BonusEvery, Pass.MaxLevel))
			end
		end)
	end
end

----------------------------------------------------------------------
-- Challenges
----------------------------------------------------------------------
local function clearRows(scroller: Instance)
	for _, c in scroller:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
end

local function header(parent: Instance, order: number, text: string, color: Color3)
	fatLabel({ Text = text, TextColor3 = color, TextXAlignment = Enum.TextXAlignment.Left, Size = UDim2.new(1, 0, 0, 32), LayoutOrder = order, Parent = parent }, 24)
end

local function progressRow(parent: Instance, order: number, text: string, prog: number, target: number, done: boolean, reward: string, unit: string?)
	local row = Theme.new("Frame", { BackgroundColor3 = if done then Color3.fromRGB(34, 96, 60) else Theme.Colors.Card, Size = UDim2.new(1, 0, 0, 62), LayoutOrder = order, Parent = parent })
	Theme.Corner(row, 14)
	Theme.Stroke(row, if done then GREEN else Theme.Colors.Dark, 3)
	fatLabel({ Text = text, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(16, 6), Size = UDim2.new(1, -190, 0, 26), Parent = row }, 21)
	local bar = Theme.new("Frame", { BackgroundColor3 = Theme.Colors.Dark, Position = UDim2.fromOffset(16, 37), Size = UDim2.new(1, -190, 0, 16), Parent = row })
	Theme.Corner(bar, 8)
	local fill = Theme.new("Frame", { BackgroundColor3 = if done then GREEN else Theme.Colors.Cyan, Size = UDim2.fromScale(math.clamp(prog / target, 0, 1), 1), Parent = bar })
	Theme.Corner(fill, 8)
	fatLabel({
		Text = Config.FormatNumber(math.floor(prog)) .. " / " .. Config.FormatNumber(target) .. (unit or ""),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, 0, 0, 18),
		ZIndex = 3,
		Parent = bar,
	}, 16)
	fatLabel({
		Text = if done then "DONE!" else reward,
		TextColor3 = if done then GREEN else GOLD,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, 0),
		Size = UDim2.fromOffset(150, 34),
		Parent = row,
	}, 23)
end

local function refreshChallenges(st: any)
	clearRows(challengeScroll)
	local running = Pass.Current(now()) == season
	local order = 1
	header(challengeScroll, order, "⚡ EVERY DAY", Theme.Colors.Cyan)
	order += 1
	local today = now() // 86400
	local plays = if st.Day == today then (tonumber(st.DayPlays) or 0) else 0
	progressRow(challengeScroll, order, string.format("Just play! First %d minutes: +%d, then +%d each", Pass.PlayMinutes, Pass.FirstPlayPoints, Pass.PlayPoints), plays * Pass.PlayMinutes, Pass.PlayPerDay * Pass.PlayMinutes, plays >= Pass.PlayPerDay, string.format("+%d CLOUT", if plays == 0 then Pass.FirstPlayPoints else Pass.PlayPoints), " MIN")
	order += 1
	local missions = Theme.Button({
		Text = string.format("🎯 MISSIONS: +%d EACH, +%d FOR ALL 3   ➜", Pass.MissionPoints.Daily, Pass.MissionPoints.DailyBonus),
		Color = Theme.Colors.Orange,
		Size = UDim2.new(1, 0, 0, 50),
		TextSize = 21,
		LayoutOrder = order,
		Parent = challengeScroll,
		Callback = function()
			ctx.OpenPanel("Missions")
		end,
	})
	missions.Name = "Missions"
	order += 1
	local open = Pass.OpenWeeks(season, now())
	for week = open, 1, -1 do
		header(challengeScroll, order, string.format("📅 WEEK %d%s", week, if running then " (open until the season ends)" else ""), GOLD)
		order += 1
		for _, def in season.Weeks[week] do
			local t = type(st.Tasks) == "table" and st.Tasks[def.Id] or nil
			local target = if type(t) == "table" then tonumber(t.T) or 1 elseif type(def.Target) == "table" then def.Target.Min else def.Target
			local prog = if type(t) == "table" then tonumber(t.P) or 0 else 0
			progressRow(challengeScroll, order, string.format(def.Text, Config.FormatNumber(target)), prog, target, type(t) == "table" and t.D == true, string.format("+%d CLOUT", Pass.ChallengePoints))
			order += 1
		end
	end
	if running and open < #season.Weeks then
		header(challengeScroll, order, string.format("🔒 WEEK %d OPENS IN %s", open + 1, string.upper(longTime(Pass.WeekOpensAt(season, open + 1) - now()))), Theme.Colors.SubText)
	end
end

----------------------------------------------------------------------
-- My style
----------------------------------------------------------------------
local function whereFrom(id: string): string
	for _, trackName in { "Free", "Paid" } do
		for level, r in season[trackName] do
			if r.Kind == "Cosmetic" and r.Id == id then
				return string.format("%s LV %d", if trackName == "Paid" then "PREMIUM" else "FREE", level)
			end
		end
	end
	return "OLD SEASON"
end

local function refreshStyle()
	clearRows(styleScroll)
	local s = snap()
	local cos = type(s) == "table" and type(s.Cosmetics) == "table" and s.Cosmetics or {}
	local owned = type(cos.Owned) == "table" and cos.Owned or {}
	for i, c in Pass.CosmeticList do
		local has = owned[c.Id] == true
		local on = has and cos[c.Slot] == c.Id
		local card = Theme.new("Frame", { BackgroundColor3 = if on then Color3.fromRGB(34, 96, 60) else Theme.Colors.Card, LayoutOrder = i, Parent = styleScroll })
		Theme.Corner(card, 16)
		Theme.Stroke(card, if on then GREEN else c.Colors[1], 3)
		rewardArt(card, { Kind = "Cosmetic", Id = c.Id }, UDim2.new(0.5, 0, 0, 52), UDim2.fromOffset(84, 84))
		fatLabel({ Text = c.Name, Position = UDim2.fromOffset(8, 100), Size = UDim2.new(1, -16, 0, 26), Parent = card }, 21)
		if has then
			Theme.Button({
				Text = if on then "TAKE OFF" else "PUT ON",
				Color = if on then Theme.Colors.Grey else Theme.Colors.Green,
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(0.5, 0, 1, -10),
				Size = UDim2.new(1, -24, 0, 40),
				TextSize = 20,
				Parent = card,
				Callback = function()
					act("Equip", c.Slot, if on then nil else c.Id)
				end,
			})
		else
			fatLabel({ Text = "🔒 " .. whereFrom(c.Id), TextColor3 = GOLD, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -14), Size = UDim2.new(1, -16, 0, 28), Parent = card }, 19)
		end
	end
end

----------------------------------------------------------------------
-- Panel
----------------------------------------------------------------------
local function setTab(name: string)
	tab = name
	for key, page in pages do
		page.Visible = key == name
	end
	for key, btn in tabBtns do
		Theme.SetButtonColor(btn, if key == name then season.Color else Theme.Colors.Card)
	end
	lastSig = ""
	BattlePass.Refresh()
end

local function scrollToLevel(level: number)
	-- CanvasPosition is in real pixels, the columns are in panel units
	local sc = panel.Holder:FindFirstChildOfClass("UIScale")
	local x = math.max(0, math.clamp(level - 1, 0, Pass.MaxLevel) * (COL_W + COL_GAP) - COL_W * 0.6)
	track.CanvasPosition = Vector2.new(x * (if sc then sc.Scale else 1), 0)
end

local function build()
	built = true
	local content = panel.Content

	-- head: level, Clout bar, Premium
	local badge = Theme.new("Frame", { BackgroundColor3 = season.Color, Size = UDim2.fromOffset(72, HEAD_H - 4), Parent = content })
	Theme.Corner(badge, 18)
	Theme.Stroke(badge, GOLD, 4)
	shade(badge, Color3.fromRGB(150, 150, 165))
	fatLabel({ Text = "LEVEL", Position = UDim2.fromOffset(4, 6), Size = UDim2.new(1, -8, 0, 16), Parent = badge }, 15)
	levelText = fatLabel({ Text = "0", Position = UDim2.fromOffset(4, 22), Size = UDim2.new(1, -8, 0, 40), Parent = badge }, 40, 3)

	local mid = Theme.new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(86, 0), Size = UDim2.new(1, -86 - 372, 0, HEAD_H), Parent = content })
	timeText = fatLabel({ Text = "", TextColor3 = Theme.Colors.SubText, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(4, 2), Size = UDim2.new(1, -4, 0, 22), Parent = mid }, 18)
	local bar = Theme.new("Frame", { BackgroundColor3 = Theme.Colors.Dark, Position = UDim2.fromOffset(0, 29), Size = UDim2.new(1, 0, 0, 36), Parent = mid })
	Theme.Corner(bar, 18)
	Theme.Stroke(bar, INK, 3)
	barFill = Theme.new("Frame", { BackgroundColor3 = season.Color, Size = UDim2.fromScale(0, 1), Parent = bar })
	Theme.Corner(barFill, 18)
	shade(barFill, Color3.fromRGB(190, 190, 200))
	barText = fatLabel({ Text = "", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, -16, 0, 26), ZIndex = 3, Parent = bar }, 23)

	local buy = Theme.new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromOffset(360, HEAD_H), Parent = content })
	premiumBtn = Theme.Button({
		Name = "GetPremium",
		Text = "",
		Color = GOLD,
		Size = UDim2.fromOffset(196, HEAD_H - 4),
		Radius = 16,
		Parent = buy,
		Callback = function()
			ctx.Fire("PromptPurchase", "Product", "BattlePass")
		end,
	})
	fatLabel({ Name = "Main", Text = "GET PREMIUM", Position = UDim2.fromOffset(8, 5), Size = UDim2.new(1, -16, 0, 26), ZIndex = 3, Parent = premiumBtn }, 24, 2.5)
	fatLabel({ Name = "Price", Text = "", Position = UDim2.fromOffset(8, 29), Size = UDim2.new(1, -16, 0, 20), ZIndex = 3, Parent = premiumBtn }, 19)
	premiumNote = fatLabel({ Name = "Note", Text = "", TextColor3 = Color3.fromRGB(205, 255, 205), Position = UDim2.fromOffset(8, 49), Size = UDim2.new(1, -16, 0, 15), ZIndex = 3, Parent = premiumBtn }, 15)
	-- already bought: a flat label, so nobody tries to press it
	premiumTag = Theme.new("Frame", { BackgroundColor3 = Theme.Colors.Card, Size = UDim2.fromOffset(196, HEAD_H - 4), Visible = false, Parent = buy })
	Theme.Corner(premiumTag, 16)
	Theme.Stroke(premiumTag, GOLD, 3)
	fatLabel({ Text = "👑 PREMIUM", TextColor3 = GOLD, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, -16, 0, 30), Parent = premiumTag }, 25, 2.5)

	local function levelButton(x: number, text: string, key: string): TextButton
		local btn = Theme.Button({
			Text = "",
			Color = Theme.Colors.Robux,
			Position = UDim2.fromOffset(x, 0),
			Size = UDim2.fromOffset(74, HEAD_H - 4),
			Radius = 16,
			Parent = buy,
			Callback = function()
				ctx.Fire("PromptPurchase", "Product", key)
			end,
		})
		fatLabel({ Text = text .. " LV", Position = UDim2.fromOffset(4, 8), Size = UDim2.new(1, -8, 0, 28), ZIndex = 3, Parent = btn }, 23)
		fatLabel({ Name = "Price", Text = "", Position = UDim2.fromOffset(4, 37), Size = UDim2.new(1, -8, 0, 22), ZIndex = 3, Parent = btn }, 19)
		return btn
	end
	plusOne = levelButton(204, "+1", "BattlePassLevel")
	plusTen = levelButton(286, "+10", "BattlePassLevels")

	-- tabs + claim all
	local y = HEAD_H + 6
	for i, t in { { "Rewards", "REWARDS" }, { "Challenges", "CHALLENGES" }, { "Style", "MY STYLE" } } do
		tabBtns[t[1]] = Theme.Button({
			Text = t[2],
			Color = Theme.Colors.Card,
			Position = UDim2.new(0.215 * (i - 1), 0, 0, y),
			Size = UDim2.new(0.205, 0, 0, TABS_H - 4),
			TextSize = 20,
			Parent = content,
			Callback = function()
				setTab(t[1])
			end,
		})
	end
	claimAllBtn = Theme.Button({
		Name = "ClaimAll",
		Text = "CLAIM ALL",
		Color = GREEN,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, y),
		Size = UDim2.new(0.33, 0, 0, TABS_H - 4),
		TextSize = 22,
		Parent = content,
		Callback = function()
			sparkle(claimAllBtn)
			act("ClaimAll")
		end,
	})

	local top = y + TABS_H + 6
	for _, name in { "Rewards", "Challenges", "Style" } do
		pages[name] = Theme.new("Frame", { Name = name, BackgroundTransparency = 1, Position = UDim2.fromOffset(0, top), Size = UDim2.new(1, 0, 1, -top), Visible = name == tab, Parent = content })
	end
	buildTrack(pages.Rewards)
	challengeScroll = Theme.Scroller(pages.Challenges)
	Theme.List(challengeScroll, 9)
	styleScroll = Theme.Scroller(pages.Style)
	Theme.new("UIGridLayout", { CellSize = UDim2.new(0.25, -12, 0, 184), CellPadding = UDim2.fromOffset(12, 12), SortOrder = Enum.SortOrder.LayoutOrder, Parent = styleScroll })

	info = Theme.new("TextButton", {
		Name = "Info",
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = INK,
		BackgroundTransparency = 0.35,
		Position = UDim2.fromOffset(-16, -12),
		Size = UDim2.new(1, 32, 1, 26),
		Visible = false,
		ZIndex = 30,
		Parent = content,
	})
	Theme.Corner(info, 18);
	(info :: any).Activated:Connect(function()
		info.Visible = false
	end)
	setTab(tab)
end

local function refreshHud()
	local st = passState()
	if not hudBtn or not st then
		return
	end
	local level, into, need = Pass.Progress(tonumber(st.Points) or 0)
	hudText.Text = "PASS LV " .. level
	hudFill.Size = UDim2.fromScale(math.clamp(into / need, 0, 1), 1)
	local n = Pass.ClaimCount(st)
	hudBadge.Visible = n > 0
	hudBadgeText.Text = if n > 99 then "99" else tostring(n)
end

local function refreshTime()
	if not timeText then
		return
	end
	if Pass.Current(now()) == season then
		timeText.Text = string.format("⏰ %s left", longTime(Pass.EndsAt(season) - now()))
		local st = passState()
		local level = Pass.Progress(st and tonumber(st.Points) or 0)
		for i = level + 1, Pass.MaxLevel do
			local r = season.Free[i] or (st and st.Premium and season.Paid[i])
			if r then
				timeText.Text = string.format("⏰ %s left   •   LEVEL %d: %s", longTime(Pass.EndsAt(season) - now()), i, Pass.RewardText(r, income()))
				break
			end
		end
		if level >= Pass.MaxLevel then
			timeText.Text = string.format("⏰ %s left   •   BONUS CRATE EVERY %d CLOUT", longTime(Pass.EndsAt(season) - now()), Pass.BonusEvery)
		end
	else
		timeText.Text = "Season over! Your rewards wait here. Next season soon."
	end
end

function BattlePass.Refresh()
	local st = passState()
	if not built or not st then
		return
	end
	local running = Pass.Current(now()) == season
	local level, into, need = Pass.Progress(tonumber(st.Points) or 0)
	levelText.Text = tostring(level)
	barText.Text = string.format("%d / %d CLOUT", into, need)
	barFill.Size = UDim2.fromScale(if into > 0 then math.clamp(into / need, 0.05, 1) else 0, 1)
	refreshTime()

	local count = Pass.ClaimCount(st)
	claimAllBtn.Text = if count > 0 then string.format("CLAIM ALL (%d)", count) else "NOTHING TO CLAIM"
	Theme.SetButtonColor(claimAllBtn, if count > 0 then GREEN else Theme.Colors.Grey)
	Theme.SetButtonEnabled(claimAllBtn, count > 0)

	-- Roblox rules: the pass gives random crates, so some players may not buy it (PaidPolicyService)
	local canBuy = running and Players.LocalPlayer:GetAttribute("PaidRandomOff") ~= true
	premiumBtn.Visible = canBuy and not st.Premium
	premiumTag.Visible = st.Premium == true
	plusOne.Visible = canBuy and level < Pass.MaxLevel
	plusTen.Visible = canBuy and level <= Pass.MaxLevel - (Config.Products.BattlePassLevels.Levels or 10);
	(premiumBtn:FindFirstChild("Price") :: TextLabel).Text = price("BattlePass");
	(plusOne:FindFirstChild("Price") :: TextLabel).Text = price("BattlePassLevel");
	(plusTen:FindFirstChild("Price") :: TextLabel).Text = price("BattlePassLevels")
	local ready = 0
	for i = 1, level do
		if season.Paid[i] then
			ready += 1
		end
	end
	premiumNote.Text = if ready > 0 then string.format("%d rewards right away!", ready) else string.format("%d extra rewards", Pass.MaxLevel)

	-- the rest is only rebuilt when something it shows has changed
	local s = snap()
	local sig = { tab, tostring(level), tostring(st.Premium), tostring(st.Bonus), tostring(Pass.BonusReady(st)), tostring(count), tostring(income()) }
	if tab == "Challenges" then
		table.insert(sig, tostring(st.DayPlays) .. "/" .. tostring(now() // 3600))
		for id, t in st.Tasks or {} do
			table.insert(sig, id .. tostring(t.P))
		end
		table.sort(sig)
	elseif tab == "Style" then
		local cos = type(s.Cosmetics) == "table" and s.Cosmetics or {}
		for _, c in Pass.CosmeticList do
			table.insert(sig, tostring(cos[c.Slot]) .. tostring(cos.Owned and cos.Owned[c.Id]))
		end
	end
	local key = table.concat(sig, "|")
	if key == lastSig then
		return
	end
	lastSig = key
	if tab == "Challenges" then
		refreshChallenges(st)
	elseif tab == "Style" then
		refreshStyle()
	else
		for i, n in nodes do
			n.Node.BackgroundColor3 = if i <= level then season.Color else GREY_NODE
			n.Stroke.Color = if i == level then GOLD else INK
		end
		for i = 1, Pass.MaxLevel do
			for _, trackName in { "Free", "Paid" } do
				local card = cards[trackName .. i]
				if card then
					local claimed = type(st[trackName]) == "table" and st[trackName][tostring(i)] == true
					local open = i <= level and (trackName == "Free" or st.Premium == true)
					setCard(card, if claimed then "claimed" elseif open then "ready" else "locked")
				end
			end
		end
		local bonus = Pass.BonusReady(st) > 0
		setCard(bonusCards.Paid, if bonus and st.Premium then "ready" else "locked")
		setCard(bonusCards.Free, if bonus and not st.Premium then "ready" else "locked")
	end
	table.clear(pulses)
	for _, card in cards do
		if card.State == "ready" then
			table.insert(pulses, card.Claim)
		end
	end
end

local function open()
	local st = passState()
	if not st then
		return
	end
	if not built then
		build()
	end
	info.Visible = false
	BattlePass.Refresh()
	-- start at the first unclaimed reward, or at the current level
	local first = Pass.Claimable(st)[1]
	local target = if first then first.Level else (Pass.Progress(tonumber(st.Points) or 0))
	task.defer(scrollToLevel, target)
end

----------------------------------------------------------------------
-- HUD button
----------------------------------------------------------------------
local function buildHud()
	local slot = ctx.PassSlot
	if not slot then
		return
	end
	local btn: TextButton = Theme.new("TextButton", {
		Name = "BattlePass",
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = season.Color,
		Size = UDim2.new(1, -6, 1, -4),
		Position = UDim2.fromOffset(2, 2),
		Parent = slot,
	})
	hudBtn = btn
	Theme.Corner(btn, 14)
	Theme.Stroke(btn, WHITE, 3)
	shade(btn, Color3.fromRGB(150, 130, 190))
	local star = image(btn, "Crown", "👑", 1)
	star.AnchorPoint = Vector2.new(0, 0.5)
	star.Position = UDim2.new(0, 4, 0.5, 0)
	star.Size = UDim2.fromOffset(42, 42)
	hudText = fatLabel({ Text = "PASS LV 0", Font = Theme.FontTitle, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(50, 4), Size = UDim2.new(1, -84, 0, 22), Parent = btn }, 22)
	local bar = Theme.new("Frame", { BackgroundColor3 = INK, Position = UDim2.new(0, 50, 1, -17), Size = UDim2.new(1, -62, 0, 11), Parent = btn })
	Theme.Corner(bar, 6)
	hudFill = Theme.new("Frame", { BackgroundColor3 = GOLD, Size = UDim2.fromScale(0, 1), Parent = bar })
	Theme.Corner(hudFill, 6)
	hudBadge = Theme.new("Frame", { Name = "Badge", BackgroundColor3 = Color3.fromRGB(240, 40, 50), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 6, 0, -8), Size = UDim2.fromOffset(32, 32), Visible = false, ZIndex = 5, Parent = btn })
	Theme.Corner(hudBadge, 16)
	Theme.Stroke(hudBadge, WHITE, 2.5)
	Theme.new("UIScale", { Name = "Pulse", Parent = hudBadge })
	hudBadgeText = fatLabel({ Text = "", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.86, 0.74), ZIndex = 6, Parent = hudBadge }, 22)
	btn.Activated:Connect(function()
		Theme.PlaySound("Click", 0.4)
		ctx.TogglePanel("BattlePass")
	end)
end

local function onEvent(e: any)
	if type(e) ~= "table" then
		return
	end
	local juice = ctx.Juice
	if not juice then
		return
	end
	local busy = ctx.IsOpeningCrate and ctx.IsOpeningCrate()
	if hudBtn and not busy then
		local at = hudBtn.AbsolutePosition + hudBtn.AbsoluteSize * Vector2.new(1.1, 0.5)
		juice.Pop(string.format("+%d CLOUT", tonumber(e.Points) or 0), Theme.Lighten(season.Color, 0.35), { Size = 28, Pos = at, Life = 1.6, Font = Theme.FontTitle })
	end
	local level = tonumber(e.Level) or 0
	if level > (tonumber(e.Before) or 0) then
		local st = passState()
		local r = (st and st.Premium and season.Paid[level]) or season.Free[level]
		juice.Banner(string.format("PASS LEVEL %d!", level), if r then Pass.RewardText(r, income()) .. " is ready to claim!" else "Keep going!", season.Color, level % 10 == 0, "LevelUp")
	end
end

BattlePass.Now = now
BattlePass.Price = price

function BattlePass.Init(c: any)
	ctx = c
	local function pickSeason(): any
		local st = passState()
		return Pass.Current(now()) or (st and Pass.ByKey(st.Season)) or Pass.Seasons[#Pass.Seasons]
	end
	season = pickSeason()
	panel = Theme.Panel(ctx.Gui, { Title = string.format("👑 SEASON %d: %s", season.Number, season.Name), Color = season.Color, Width = 1000, Height = 640 })
	ctx.RegisterPanel("BattlePass", panel)
	buildHud()
	table.insert(panel.OnOpen, open)
	Remotes.Event("BattlePassEvent").OnClientEvent:Connect(onEvent)

	ctx.SnapshotChanged:Connect(function()
		local s = snap()
		if type(s) == "table" and type(s.ServerTime) == "number" then
			serverOffset = s.ServerTime - os.time()
		end
		-- a new season started while the player was online: rebuild the panel for it
		local current = pickSeason()
		if current ~= season then
			season = current
			panel.Title.Text = string.format("👑 SEASON %d: %s", season.Number, season.Name)
			panel.Content:ClearAllChildren()
			table.clear(cards)
			table.clear(nodes)
			table.clear(pulses)
			built, lastSig = false, ""
			if panel.IsOpen then
				open()
			end
		end
		refreshHud()
		if panel.IsOpen then
			BattlePass.Refresh()
		end
	end)

	local clock, slow, wasOpening = 0, 0, false
	RunService.Heartbeat:Connect(function(dt)
		clock += dt
		slow += dt
		local s = 1 + math.sin(clock * 5) * 0.05
		if panel.IsOpen and tab == "Rewards" then
			for _, claim in pulses do
				(claim:FindFirstChild("Pulse") :: UIScale).Scale = s
			end
		end
		if hudBtn and hudBadge.Visible then
			(hudBadge:FindFirstChild("Pulse") :: UIScale).Scale = 1 + math.sin(clock * 5) * 0.1
		end
		if slow >= 0.5 then
			slow = 0
			if panel.IsOpen then
				refreshTime()
			end
			-- back to the pass after the crate the player claimed here
			local opening = ctx.IsOpeningCrate ~= nil and ctx.IsOpeningCrate() == true
			if wasOpening and not opening and reopen then
				reopen = false
				ctx.OpenPanel("BattlePass")
			end
			wasOpening = opening
		end
	end)
	refreshHud()
end

return BattlePass
