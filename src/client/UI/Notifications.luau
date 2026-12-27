-- Notifications: toasts, announcement banner, steal alert, confirm dialog.
-- They stay away from the middle of the screen: toasts in the bottom right corner on a computer; under the goals bar on
-- touch screens, where the corners belong to the thumbs. Banner and steal alert always hang under the goals bar.
-- While a scene has the screen (crate, gacha, fusion, trade-up wheel, photo mode, Secret drop) nothing shows; it comes
-- after the scene. Rules of the toast queue: UI/ToastQueue. Roblox's weapon hotbar hides whenever our HUD does.
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")

local Keys = require(script.Parent.Keys)
local Theme = require(script.Parent.Theme)
local ToastQueue = require(script.Parent.ToastQueue)
local player = Players.LocalPlayer
local Waypoint = require(script.Parent.Waypoint)

local Notifications = {}

local ctx: any
local toastHolder: Frame
local bannerHolder: Frame
local stealFrame: Frame
local stealLabel: TextLabel
local vignette: Frame
local confirmHolder: Frame
local confirmShade: Frame

local stack: Frame -- steal alert, banner and (touch) toasts, under the goals bar
local stackScale: UIScale
local toastScale: UIScale

type Announcement = { text: string, color: Color3?, at: number }
local announceQueue: { Announcement } = {}
local announcing = false
local ANNOUNCE_LIFE = 45 -- s; older ones are not news any more

-- a scene has the screen
local held = false
local AFTER_SCENE = 0.6 -- s between the end of a scene and the first notification
local sceneEnded = -math.huge

local function inScene(): boolean
	return not ctx.Gui.Enabled or (ctx.IsOpeningCrate ~= nil and ctx.IsOpeningCrate() == true) or Lighting:FindFirstChild("ServerMomentCC") ~= nil
end

----------------------------------------------------------------------
-- Toasts
----------------------------------------------------------------------
local toasts = ToastQueue.New()
type Card = { Frame: Frame, Label: TextLabel, Bar: Frame, Stroke: UIStroke, Count: number }
local cards: { [ToastQueue.Toast]: Card } = {}
local toastOrder = 0

local function newCard(t: ToastQueue.Toast): Card
	local accent = t.Color or Theme.Colors.Purple
	toastOrder += 1
	local frame: Frame = Theme.new("Frame", {
		Name = "Toast",
		BackgroundColor3 = Theme.Colors.Bg,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 0.15,
		LayoutOrder = toastOrder,
		Parent = toastHolder,
	})
	Theme.Corner(frame, 10)
	local stroke = Theme.Stroke(frame, accent, 1.5)
	local bar = Theme.new("Frame", {
		BackgroundColor3 = accent,
		Size = UDim2.new(0, 4, 1, 0),
		BorderSizePixel = 0,
		Parent = frame,
	})
	Theme.Corner(bar, 3)
	local label = Theme.Label({
		Text = t.Text,
		TextSize = if Theme.IsTouch() then 17 else 15,
		Font = Theme.Font,
		TextStrokeTransparency = 0.4,
		TextXAlignment = Enum.TextXAlignment.Left,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.new(1, -20, 0, 0),
		Position = UDim2.fromOffset(12, 0),
		Parent = frame,
	})
	Theme.new("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4), Parent = frame })
	local pop = Theme.new("UIScale", { Scale = 0.7, Parent = frame })
	Theme.Tween(pop, 0.2, { Scale = 1 }, Enum.EasingStyle.Back)
	return { Frame = frame, Label = label, Bar = bar, Stroke = stroke, Count = 1 }
end

local function dropCard(card: Card)
	if held then
		card.Frame:Destroy()
		return
	end
	Theme.Tween(card.Label, 0.2, { TextTransparency = 1, TextStrokeTransparency = 1 })
	Theme.Tween(card.Frame, 0.2, { BackgroundTransparency = 1 })
	Theme.Tween(card.Bar, 0.2, { BackgroundTransparency = 1 })
	Theme.Tween(card.Stroke, 0.2, { Transparency = 1 })
	task.delay(0.22, function()
		card.Frame:Destroy()
	end)
end

local function toastPlaces(): number
	if not Theme.IsTouch() then
		return 3
	end
	if Theme.IsCompact() and player:GetAttribute("RoastPicking") then
		return 0
	end
	local places = if Theme.IsCompact() then 1 else 2
	return if announcing or stealFrame.Visible then places - 1 else places
end

local function stepToasts()
	ToastQueue.Step(toasts, os.clock(), held, toastPlaces())
	local shown = {}
	for _, t in toasts.Shown do
		shown[t] = true
		local card = cards[t]
		if not card then
			card = newCard(t)
			cards[t] = card
		end
		if card.Count ~= t.Count then
			card.Count = t.Count
			card.Label.Text = `{t.Text} x{t.Count}`
		end
	end
	for t, card in cards do
		if not shown[t] then
			cards[t] = nil
			dropCard(card)
		end
	end
end

-- For answers to something the player just did; they go before what waits. Server messages: Notifications.Notify.
function Notifications.Toast(text: string, color: Color3?, duration: number?)
	ToastQueue.Push(toasts, os.clock(), text, color, duration, false, not held)
	stepToasts()
end

function Notifications.Notify(text: string, color: Color3?, duration: number?, news: boolean?)
	ToastQueue.Push(toasts, os.clock(), text, color, duration, news)
	stepToasts()
end

----------------------------------------------------------------------
-- Announcement banner (server-wide)
----------------------------------------------------------------------
local function showNextAnnouncement()
	if announcing or held then
		return
	end
	local item: Announcement?
	repeat
		item = table.remove(announceQueue, 1)
	until not item or os.clock() - item.at < ANNOUNCE_LIFE
	if not item then
		return
	end
	announcing = true
	bannerHolder.Visible = true
	local color = item.color or Theme.Colors.Yellow

	local banner: Frame = Theme.new("Frame", {
		Name = "Banner",
		BackgroundColor3 = color,
		BackgroundTransparency = 0.12,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		Parent = bannerHolder,
	})
	local pop = Theme.new("UIScale", { Scale = 0.3, Parent = banner })
	Theme.Corner(banner, 12)
	Theme.Stroke(banner, Theme.Colors.Dark, 2.5)
	local grad = Theme.new("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Theme.Darken(color, 0.25)),
			ColorSequenceKeypoint.new(0.5, Theme.Lighten(color, 0.35)),
			ColorSequenceKeypoint.new(1, Theme.Darken(color, 0.25)),
		}),
		Parent = banner,
	})
	local bannerLbl = Theme.Label({
		Text = "📢 " .. item.text,
		TextSize = 18,
		TextStrokeTransparency = 0.2,
		TextWrapped = false,
		TextScaled = true,
		Size = UDim2.new(1, -24, 1, 0),
		Position = UDim2.fromOffset(12, 0),
		Parent = banner,
	})
	Theme.new("UITextSizeConstraint", { MinTextSize = 11, MaxTextSize = 16, Parent = bannerLbl })
	Theme.PlaySound("Ping", 0.6, 0.8)
	Theme.Tween(pop, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)

	task.spawn(function()
		local t0 = os.clock()
		while os.clock() - t0 < 5 and not held do
			grad.Offset = Vector2.new(math.sin((os.clock() - t0) * 3) * 0.4, 0)
			task.wait()
		end
		if held then
			if os.clock() - t0 < ToastQueue.SEEN then -- a scene cut it off: again after the scene
				table.insert(announceQueue, 1, item)
			end
		else
			Theme.Tween(pop, 0.2, { Scale = 0 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In).Completed:Wait()
		end
		banner:Destroy()
		bannerHolder.Visible = false
		announcing = false
		showNextAnnouncement()
	end)
end

function Notifications.Announce(text: string, color: Color3?)
	if #announceQueue > 6 then
		table.remove(announceQueue, 1)
	end
	table.insert(announceQueue, { text = text, color = color, at = os.clock() })
	showNextAnnouncement()
end

----------------------------------------------------------------------
-- Steal alert (red flashing)
----------------------------------------------------------------------
local stealToken = 0
local function markThief(thiefName: string, seconds: number)
	local thief = Players:FindFirstChild(thiefName)
	if not thief or not thief:IsA("Player") then
		return
	end
	local char = thief.Character
	local head = char and char:FindFirstChild("Head")
	if not head then
		return
	end
	local old = head:FindFirstChild("ThiefMarker")
	if old then
		old:Destroy()
	end
	local bb = Theme.new("BillboardGui", {
		Name = "ThiefMarker",
		Size = UDim2.fromOffset(160, 70),
		StudsOffset = Vector3.new(0, 4.5, 0),
		AlwaysOnTop = true,
		MaxDistance = 1000,
		Parent = head,
	})
	local lbl = Theme.Label({
		Text = "🔻 THIEF 🔻",
		TextSize = 30,
		TextColor3 = Theme.Colors.Red,
		TextStrokeTransparency = 0,
		Size = UDim2.fromScale(1, 1),
		Parent = bb,
	})
	task.spawn(function()
		local t0 = os.clock()
		while bb.Parent and os.clock() - t0 < seconds do
			lbl.TextTransparency = (math.sin(os.clock() * 10) + 1) * 0.25
			task.wait()
		end
		bb:Destroy()
	end)
end

-- Revenge: a red beam to the thief while they carry your influencer (knock them to get it back).
local revengeWaypoint: any = nil
local function trackThief(thief: Player?, seconds: number)
	if not thief then
		return
	end
	if not revengeWaypoint then
		revengeWaypoint = Waypoint.new(Theme.Colors.Red)
	end
	revengeWaypoint:SetTarget(thief, "🎯 GET IT BACK")
	local token = stealToken
	task.spawn(function()
		local t0 = os.clock()
		while os.clock() - t0 < seconds and token == stealToken and thief.Parent do
			-- thief dropped/delivered it: their carry Highlight is gone
			local char = thief.Character
			if os.clock() - t0 > 2 and (not char or not char:FindFirstChild("ThiefHighlight")) then
				break
			end
			task.wait(0.5)
		end
		if token == stealToken then
			revengeWaypoint:SetTarget(nil)
		end
	end)
end

function Notifications.StealAlert(thiefName: string, influencerName: string, thiefUserId: number?)
	stealToken += 1
	local token = stealToken
	stealLabel.Text = string.format("🚨 %s IS STEALING YOUR %s! 🚨\nFollow the red beam and knock them to get it back!", string.upper(thiefName or "?"), string.upper(influencerName or "influencer"))
	markThief(thiefName, 30)
	local thief = if type(thiefUserId) == "number" then Players:GetPlayerByUserId(thiefUserId) else nil
	if not thief then
		local p = Players:FindFirstChild(thiefName or "")
		thief = if p and p:IsA("Player") then p else nil
	end
	trackThief(thief, 30)
	Theme.PlaySound("Alarm", 0.8, 0.6)
	task.spawn(function()
		-- a scene keeps the sign waiting; the beam above already points at the thief
		local since = os.clock()
		while held and token == stealToken do
			task.wait(0.1)
		end
		if token ~= stealToken or os.clock() - since > 30 then
			return
		end
		stealFrame.Visible = true
		vignette.Visible = true
		local t0 = os.clock()
		local lastBeep = 0
		while os.clock() - t0 < 6 and token == stealToken do
			local t = os.clock() - t0
			local a = (math.sin(t * 12) + 1) / 2
			stealFrame.BackgroundColor3 = Color3.fromRGB(200, 0, 30):Lerp(Color3.fromRGB(255, 70, 70), a)
			vignette.BackgroundTransparency = 0.72 + a * 0.22
			if t - lastBeep > 0.6 then
				lastBeep = t
				Theme.PlaySound("Alarm", 0.5, 0.6)
			end
			task.wait()
		end
		if token == stealToken then
			stealFrame.Visible = false
			vignette.Visible = false
		end
	end)
end

----------------------------------------------------------------------
-- Confirm dialog
----------------------------------------------------------------------
function Notifications.Confirm(title: string, text: string, yesText: string?, yesColor: Color3?, onYes: () -> ())
	local oldBox = confirmHolder:FindFirstChild("Box")
	if oldBox then
		oldBox:Destroy()
	end
	confirmHolder.Visible = true
	confirmShade.Visible = true
	local box = Theme.new("Frame", {
		Name = "Box",
		BackgroundColor3 = Theme.Colors.Bg,
		Size = UDim2.fromScale(1, 1),
		Parent = confirmHolder,
	})
	Theme.Corner(box, 22)
	Theme.Stroke(box, Color3.new(1, 1, 1), 4)
	Theme.Gradient(box, Theme.Colors.BgLight, Theme.Colors.Bg, 90)
	local pop = Theme.new("UIScale", { Scale = 0.6, Parent = box })
	Theme.Tween(pop, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
	Theme.Label({
		Text = title,
		Font = Theme.FontTitle,
		TextSize = 34,
		TextColor3 = Theme.Colors.Yellow,
		TextStrokeTransparency = 0,
		Position = UDim2.fromOffset(0, 18),
		Size = UDim2.new(1, 0, 0, 40),
		Parent = box,
	})
	Theme.Label({
		Text = text,
		TextSize = 22,
		Font = Theme.FontBody,
		Position = UDim2.fromOffset(20, 70),
		Size = UDim2.new(1, -40, 0, 130),
		TextYAlignment = Enum.TextYAlignment.Center,
		Parent = box,
	})
	local function close()
		confirmHolder.Visible = false
		confirmShade.Visible = false
		box:Destroy()
	end
	Theme.Button({
		Text = "CANCEL",
		Color = Theme.Colors.Grey,
		Size = UDim2.fromOffset(200, 60),
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(0.5, -10, 1, -20),
		TextSize = 26,
		Parent = box,
		Callback = close,
	})
	Theme.Button({
		Text = yesText or "YES",
		Color = yesColor or Theme.Colors.Green,
		Size = UDim2.fromOffset(200, 60),
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0.5, 10, 1, -20),
		TextSize = 26,
		Parent = box,
		Callback = function()
			close()
			onYes()
		end,
	})
end

----------------------------------------------------------------------
-- Places on the screen, scenes
----------------------------------------------------------------------
local function panelOpen(): boolean
	for _, p in ctx.Panels do
		if p.IsOpen then
			return true
		end
	end
	return false
end

local function set(obj: Instance, props: { [string]: any })
	for k, v in props do
		if (obj :: any)[k] ~= v then
			(obj :: any)[k] = v
		end
	end
end

local function place(hudHidden: boolean)
	local cam = workspace.CurrentCamera
	local vp = if cam then cam.ViewportSize else Vector2.new(1280, 720)
	local hud = Theme.HudBaseScale()
	local covered = panelOpen()
	local row = ctx.HudTop and ctx.HudTop:FindFirstChild("StatusRow")
	if row and not hudHidden and not covered then
		set(stackScale, { Scale = 1 }) -- the top bar is scaled already
		set(stack, { Parent = row })
	else
		-- over a panel, or under the health bars of the Fame Tower
		set(stackScale, { Scale = math.min(hud, vp.X * 0.96 / 500) })
		set(stack, { Parent = ctx.Gui, Position = UDim2.new(0.5, 0, 0, if covered then 14 + math.ceil(78 * hud) else 200) })
	end
	set(stack, { Visible = stealFrame.Visible or bannerHolder.Visible or next(cards) ~= nil and toastHolder.Parent == stack })

	if not Theme.IsTouch() then
		-- a full weapon hotbar reaches the corner in a narrow window
		local narrow = vp.X / 2 < 330 + 280 * hud + 24
		set(toastScale, { Scale = hud })
		set(toastHolder, {
			Parent = ctx.Gui,
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(1, -12, 1, -(if narrow then Theme.HOTBAR + 6 else 12)),
		})
	elseif covered then -- panels fill the screen: under their content, above the hotbar
		set(toastScale, { Scale = hud })
		set(toastHolder, { Parent = ctx.Gui, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -(Theme.HOTBAR + 6)) })
	else
		set(toastScale, { Scale = 1 })
		set(toastHolder, { Parent = stack })
	end
end

local hotbarHidden = false
local function hideHotbar(hide: boolean)
	pcall(function() -- SetCoreGuiEnabled can fail while Roblox is still loading: the next tick tries again
		if hide then
			if StarterGui:GetCoreGuiEnabled(Enum.CoreGuiType.Backpack) then
				StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
				hotbarHidden = true
			end
		elseif hotbarHidden then
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, true)
			hotbarHidden = false
		end
	end)
end

local function tick()
	local scene = inScene()
	if scene then
		sceneEnded = os.clock()
	end
	held = scene or os.clock() - sceneEnded < AFTER_SCENE
	local hudHidden = Keys.HudHidden() or scene
	player:SetAttribute("HudHidden", if hudHidden then true else nil) -- AuraFarm.client hides its pill
	local photo = ctx.Panels.Photo
	if not (photo and photo.IsOpen) then -- photo mode hides Roblox's own buttons itself
		hideHotbar(Keys.HudHidden() or (ctx.IsOpeningCrate ~= nil and ctx.IsOpeningCrate() == true))
	end
	if held then
		stealFrame.Visible = false
		vignette.Visible = false
	else
		showNextAnnouncement()
	end
	place(hudHidden)
	stepToasts()
end

function Notifications.Init(c: any)
	ctx = c
	local gui = ctx.Gui

	stack = Theme.new("Frame", {
		Name = "Notices",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Size = UDim2.fromOffset(500, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 3000, -- the last row of the StatusRow, under the goals bar and the mini-game card
		ZIndex = 75,
		Parent = gui,
	})
	-- the pill above the action buttons moves what stands there (Theme.PillHeight)
	player:GetAttributeChangedSignal("AuraFarming"):Connect(Theme.RefreshScales)
	player:GetAttributeChangedSignal("DisguiseHud"):Connect(Theme.RefreshScales)
	stackScale = Theme.new("UIScale", { Parent = stack })
	Theme.List(stack, 5, false, Enum.HorizontalAlignment.Center)

	toastHolder = Theme.new("Frame", {
		Name = "Toasts",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(if Theme.IsTouch() then 380 else 280, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 3,
		ZIndex = 75,
		Parent = gui,
	})
	toastScale = Theme.new("UIScale", { Parent = toastHolder })
	Theme.List(toastHolder, 4)

	bannerHolder = Theme.new("Frame", {
		Name = "Announcements",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(430, 32),
		LayoutOrder = 2,
		Visible = false,
		Parent = stack,
	})

	vignette = Theme.new("Frame", {
		Name = "StealVignette",
		BackgroundColor3 = Color3.fromRGB(255, 0, 30),
		BackgroundTransparency = 0.85,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		ZIndex = 50,
		Parent = gui,
	})
	-- hollow center look: gradient transparency
	Theme.new("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.25, 0.9),
			NumberSequenceKeypoint.new(0.75, 0.9),
			NumberSequenceKeypoint.new(1, 0),
		}),
		Parent = vignette,
	})

	stealFrame = Theme.new("Frame", {
		Name = "StealAlert",
		BackgroundColor3 = Theme.Colors.Red,
		BackgroundTransparency = 0.14,
		Size = UDim2.fromOffset(430, 50),
		LayoutOrder = 1,
		Visible = false,
		Parent = stack,
	})
	Theme.Corner(stealFrame, 12)
	Theme.Stroke(stealFrame, Color3.new(1, 1, 1), 2.5)
	stealLabel = Theme.Label({
		Text = "",
		TextSize = 16,
		TextStrokeTransparency = 0.2,
		TextScaled = true,
		Size = UDim2.new(1, -20, 1, -6),
		Position = UDim2.fromOffset(10, 3),
		ZIndex = 76,
		Parent = stealFrame,
	})
	Theme.new("UITextSizeConstraint", { MinTextSize = 11, MaxTextSize = 16, Parent = stealLabel })

	-- dims the game and swallows taps while a question is open
	confirmShade = Theme.new("Frame", {
		Name = "ConfirmShade",
		BackgroundColor3 = Color3.fromRGB(12, 10, 40),
		BackgroundTransparency = 0.35,
		Size = UDim2.fromScale(1, 1),
		Active = true,
		Visible = false,
		ZIndex = 84,
		Parent = gui,
	})
	confirmHolder = Theme.new("Frame", {
		Name = "Confirm",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(520, 300),
		Visible = false,
		ZIndex = 85,
		Parent = gui,
	})
	Theme.AutoScale(confirmHolder, 520, 300)

	ctx.Toast = Notifications.Toast
	ctx.Announce = Notifications.Announce
	ctx.Confirm = Notifications.Confirm

	task.spawn(function()
		while true do
			local ok, err = pcall(tick)
			if not ok then
				warn("[Notifications]", err)
			end
			task.wait(0.1)
		end
	end)
end

return Notifications
