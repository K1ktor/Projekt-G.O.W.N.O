-- Notifications: toast stack, announcement banner, steal alert, confirm dialog.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")

local Theme = require(script.Parent.Theme)
local player = game:GetService("Players").LocalPlayer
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

local announceQueue: { { text: string, color: Color3? } } = {}
local announcing = false

----------------------------------------------------------------------
-- Toasts
----------------------------------------------------------------------
local toastCounter = 0
local function nextToastOrder(): number
	toastCounter += 1
	return toastCounter
end

function Notifications.Toast(text: string, color: Color3?, duration: number?)
	local accent = color or Theme.Colors.Purple
	local toast: Frame = Theme.new("Frame", {
		Name = "Toast",
		BackgroundColor3 = Theme.Colors.Bg,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 0.05,
		LayoutOrder = nextToastOrder(),
		Parent = toastHolder,
	})
	Theme.Corner(toast, 14)
	local stroke = Theme.Stroke(toast, accent, 2.5)
	local bar = Theme.new("Frame", {
		BackgroundColor3 = accent,
		Size = UDim2.new(0, 5, 1, 0),
		BorderSizePixel = 0,
		Parent = toast,
	})
	Theme.Corner(bar, 3)
	local lbl = Theme.Label({
		Text = text,
		TextSize = 19,
		Font = Theme.Font,
		TextStrokeTransparency = 0.25,
		TextXAlignment = Enum.TextXAlignment.Left,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.new(1, -20, 0, 0),
		Position = UDim2.fromOffset(14, 0),
		Parent = toast,
	})
	Theme.new("UIPadding", { PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6), Parent = toast })
	local sc = Theme.new("UIScale", { Scale = 0.5, Parent = toast })
	Theme.Tween(sc, 0.22, { Scale = 1 }, Enum.EasingStyle.Back)

	-- cap number of toasts
	local toasts = {}
	for _, c in toastHolder:GetChildren() do
		if c:IsA("Frame") then
			table.insert(toasts, c)
		end
	end
	if #toasts > (if Theme.IsCompact() then 3 else 4) then
		table.sort(toasts, function(a, b)
			return a.LayoutOrder < b.LayoutOrder
		end)
		toasts[1]:Destroy()
	end

	task.delay(duration or 4, function()
		if not toast.Parent then
			return
		end
		Theme.Tween(lbl, 0.3, { TextTransparency = 1, TextStrokeTransparency = 1 })
		Theme.Tween(toast, 0.3, { BackgroundTransparency = 1 })
		Theme.Tween(bar, 0.3, { BackgroundTransparency = 1 })
		Theme.Tween(stroke, 0.3, { Transparency = 1 })
		task.wait(0.32)
		toast:Destroy()
	end)
end

----------------------------------------------------------------------
-- Announcement banner (server-wide)
----------------------------------------------------------------------
local function showNextAnnouncement()
	if announcing then
		return
	end
	local item = table.remove(announceQueue, 1)
	if not item then
		return
	end
	announcing = true
	local color = item.color or Theme.Colors.Yellow

	local banner: Frame = Theme.new("Frame", {
		Name = "Banner",
		BackgroundColor3 = color,
		BackgroundTransparency = 0.12,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, -220),
		Size = UDim2.fromOffset(500, 40),
		Parent = bannerHolder,
	})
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
	Theme.new("UITextSizeConstraint", { MinTextSize = 11, MaxTextSize = 18, Parent = bannerLbl })
	Theme.PlaySound("Ping", 0.6, 0.8)
	Theme.Tween(banner, 0.4, { Position = UDim2.new(0.5, 0, 0, 0) }, Enum.EasingStyle.Back)

	task.spawn(function()
		local t0 = os.clock()
		while os.clock() - t0 < 5 do
			grad.Offset = Vector2.new(math.sin((os.clock() - t0) * 3) * 0.4, 0)
			task.wait()
		end
		local t = Theme.Tween(banner, 0.35, { Position = UDim2.new(0.5, 0, 0, -220) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		t.Completed:Wait()
		banner:Destroy()
		announcing = false
		showNextAnnouncement()
	end)
end

function Notifications.Announce(text: string, color: Color3?)
	if #announceQueue > 6 then
		table.remove(announceQueue, 1)
	end
	table.insert(announceQueue, { text = text, color = color })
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
	stealFrame.Visible = true
	vignette.Visible = true
	markThief(thiefName, 30)
	local thief = if type(thiefUserId) == "number" then Players:GetPlayerByUserId(thiefUserId) else nil
	if not thief then
		local p = Players:FindFirstChild(thiefName or "")
		thief = if p and p:IsA("Player") then p else nil
	end
	trackThief(thief, 30)
	Theme.PlaySound("Alarm", 0.8, 0.6)
	task.spawn(function()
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
function Notifications.Init(c: any)
	ctx = c
	local gui = ctx.Gui

	toastHolder = Theme.new("Frame", {
		Name = "Toasts",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -92),
		Size = UDim2.fromOffset(320, 220),
		ZIndex = 60,
		Parent = gui,
	})
	local layout = Theme.List(toastHolder, 6)
	layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	-- Anchored bottom-center above the hotbar without creeping into screen center.
	Theme.CustomScale(toastHolder, function(sc, vp)
		sc.Scale = math.min(Theme.HudBaseScale(), vp.X * 0.92 / 380)
		local aura = Theme.PillHeight() -- its pill sits right above the buttons
		local fishing = math.ceil((tonumber(player:GetAttribute("FishHud")) or 0) * Theme.HudBaseScale()) -- UI/CloudFishing stands there
		local concert = if player:GetAttribute("ConcertHud") then math.ceil(64 * sc.Scale) else 0 -- rose and tomato buttons (UI/Concert)
		local roast = math.ceil((tonumber(player:GetAttribute("RoastHud")) or 0) * sc.Scale) -- lines to pick (UI/Roast)
		toastHolder.Position = UDim2.new(0.5, 0, 1, -(Theme.ActionTop() + 10 + aura + fishing + concert + roast))
		toastHolder.Size = UDim2.fromOffset(380, if vp.Y < 600 then 160 else 240)
	end)

	player:GetAttributeChangedSignal("AuraFarming"):Connect(Theme.RefreshScales)
	player:GetAttributeChangedSignal("DisguiseHud"):Connect(Theme.RefreshScales)
	player:GetAttributeChangedSignal("FishHud"):Connect(Theme.RefreshScales)
	player:GetAttributeChangedSignal("ConcertHud"):Connect(Theme.RefreshScales)
	player:GetAttributeChangedSignal("RoastHud"):Connect(Theme.RefreshScales)

	bannerHolder = Theme.new("Frame", {
		Name = "Announcements",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 128),
		Size = UDim2.fromOffset(500, 44),
		ZIndex = 70,
		Parent = gui,
	})
	Theme.HudScale(bannerHolder, 500, nil)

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
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 176),
		Size = UDim2.fromOffset(440, 54),
		Visible = false,
		ZIndex = 75,
		Parent = gui,
	})
	Theme.Corner(stealFrame, 12)
	Theme.Stroke(stealFrame, Color3.new(1, 1, 1), 2.5)
	Theme.HudScale(stealFrame, 440, nil)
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

	local function updateTopBannerPositions()
		-- stack right under the slim HUD top bar (HUD.TOP_Y 6 + HUD.TOP_H 78, HUD-scaled)
		local baseTop = 6 + math.ceil(78 * Theme.HudBaseScale()) + 8
		bannerHolder.Position = UDim2.new(0.5, 0, 0, baseTop)
		stealFrame.Position = UDim2.new(0.5, 0, 0, baseTop + 48)
	end
	updateTopBannerPositions()
	pcall(function()
		GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(updateTopBannerPositions)
	end)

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
end

return Notifications
