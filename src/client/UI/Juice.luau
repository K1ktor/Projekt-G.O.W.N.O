-- Juice: the "number go up" dopamine layer (incremental / clicker game feel).
-- Every player action gets visible + audible feedback:
--   * passive income: "+$X" pops over every influencer in my base each income tick
--   * collect: coins fly from the collector into the cash counter, rising-pitch coin ticks, big "+$X"
--   * any gain / spend: punchy "+$X" / "-$X" next to the cash counter, counter flashes
--   * HYPE combo: chained actions build "🔥 x12 HYPE" with rising pitch and tier shouts
--   * milestones: cash crossing 100 / 250 / 500 / 1K ... -> banner + confetti
--   * income up: "📈 +$X/s" when income per second grows
--   * base upgrades, level up, rebirth, heists, unlocks, deliveries, index -> banners
--   * combat: world damage numbers + "KO!" on kills, crate pickups "+1 📦"
-- Quality: Full / Low / Off (Settings panel, saved in data.Settings.Effects). Low FPS halves the caps
-- automatically. Banners wait while a crate cutscene plays and never stack more than 3 deep.
-- Purely cosmetic and client-side: reads the snapshot and remotes, never fires anything to the server.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local SoundsLib = require(Shared:WaitForChild("Sounds"))
local BasePlan = require(Shared:WaitForChild("BasePlan"))

local Theme = require(script.Parent.Theme)

local Juice = {}

local player = Players.LocalPlayer
local ctx: any
local layer: Frame

----------------------------------------------------------------------
-- Quality + budget
----------------------------------------------------------------------
Juice.QualityNames = { [0] = "Off", [1] = "Low", [2] = "Full" }
local quality = 2
local fpsLow = false
local liveGui = 0
local liveWorld = 0

function Juice.SetQuality(q: any)
	if type(q) == "string" then
		q = if q == "Off" then 0 elseif q == "Low" then 1 else 2
	end
	quality = math.clamp(tonumber(q) or 2, 0, 2)
	player:SetAttribute("FxQuality", Juice.QualityNames[quality])
end

function Juice.GetQuality(): number
	return quality
end

local function guiBudget(): number
	local n = if quality >= 2 then 90 elseif quality == 1 then 30 else 0
	return if fpsLow then math.floor(n / 2) else n
end

local function worldBudget(): number
	local n = if quality >= 2 then 28 elseif quality == 1 then 10 else 0
	return if fpsLow then math.floor(n / 2) else n
end

local function canGui(n: number?): boolean
	return quality > 0 and liveGui + (n or 1) <= guiBudget()
end

local function track(inst: Instance, life: number, world: boolean?)
	if world then
		liveWorld += 1
	else
		liveGui += 1
	end
	task.delay(life, function()
		if world then
			liveWorld -= 1
		else
			liveGui -= 1
		end
		if inst.Parent then
			inst:Destroy()
		end
	end)
end

local function viewScale(): number
	local cam = workspace.CurrentCamera
	if not cam then
		return 1
	end
	local vp = cam.ViewportSize
	return math.clamp(math.min(vp.X / 1280, vp.Y / 720), 0.6, 1.25)
end

local function tween(inst: Instance, t: number, props: { [string]: any }, style: Enum.EasingStyle?, dir: Enum.EasingDirection?, delay: number?)
	local tw = TweenService:Create(inst, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out, 0, false, delay or 0), props)
	tw:Play()
	return tw
end

local lastSound: { [string]: number } = {}
local function sfx(key: string, volume: number?, pitch: number?, minGap: number?)
	local now = os.clock()
	local gap = minGap or 0.03
	if lastSound[key] and now - lastSound[key] < gap then
		return
	end
	lastSound[key] = now
	SoundsLib.Play(key, { Volume = volume, Pitch = pitch, NoJitter = pitch ~= nil })
end

local function fmt(n: number): string
	return Theme.Money(math.floor(n + 0.5))
end

----------------------------------------------------------------------
-- HUD anchors
----------------------------------------------------------------------
local cashPillRef: GuiObject? = nil
local function cashPill(): GuiObject?
	if cashPillRef and cashPillRef.Parent then
		return cashPillRef
	end
	local f = ctx.Gui:FindFirstChild("CashSegment", true)
	cashPillRef = if f and f:IsA("GuiObject") then f else nil
	return cashPillRef
end

local function cashPoint(): Vector2
	local p = cashPill()
	if p and p.AbsoluteSize.X > 0 then
		return p.AbsolutePosition + Vector2.new(p.AbsoluteSize.X * 0.35, p.AbsoluteSize.Y * 0.5)
	end
	local cam = workspace.CurrentCamera
	local vp = if cam then cam.ViewportSize else Vector2.new(1280, 720)
	return Vector2.new(vp.X * 0.5, 40)
end

local function punchCash(strength: number, color: Color3?)
	local p = cashPill()
	if not p then
		return
	end
	local sc = p:FindFirstChild("Bump") :: UIScale?
	if not sc then
		sc = Theme.new("UIScale", { Name = "Bump", Parent = p })
	end
	if sc then
		sc.Scale = 1 + 0.08 * strength
		tween(sc, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
	end
	local lbl = p:FindFirstChild("Cash") :: TextLabel?
	if lbl and lbl:IsA("TextLabel") then
		lbl.TextColor3 = color or Theme.Colors.Cash
		tween(lbl, 0.45, { TextColor3 = Color3.new(1, 1, 1) })
	end
end

local function wiggleCash()
	local p = cashPill()
	if not p then
		return
	end
	task.spawn(function()
		for i = 1, 6 do
			if not p.Parent then
				return
			end
			p.Rotation = (if i % 2 == 0 then 1 else -1) * (7 - i) * 0.8
			task.wait(0.03)
		end
		p.Rotation = 0
	end)
end

----------------------------------------------------------------------
-- 2D pops
----------------------------------------------------------------------
type PopOpts = {
	Size: number?,
	Pos: Vector2?, -- absolute pixel position
	Rise: number?,
	Life: number?,
	Rot: number?,
	Stroke: Color3?,
	Font: Enum.Font?,
	Force: boolean?, -- ignores the budget (rare, important pops)
}

-- Text that pops in with overshoot, drifts up and fades.
function Juice.Pop(text: string, color: Color3?, o: PopOpts?): TextLabel?
	local opts: PopOpts = o or {}
	if quality == 0 or (not opts.Force and not canGui()) then
		return nil
	end
	local vs = viewScale()
	local size = math.floor((opts.Size or 30) * vs)
	local pos = opts.Pos or cashPoint()
	local life = opts.Life or 1.1
	local lbl = Theme.Label({
		Text = text,
		Font = opts.Font or Theme.Font,
		TextSize = size,
		TextColor3 = color or Theme.Colors.Cash,
		TextStrokeTransparency = 1,
		TextWrapped = false,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(pos.X, pos.Y),
		Size = UDim2.fromOffset(size * #text * 0.7 + 40, size + 12),
		Rotation = opts.Rot or math.random(-8, 8),
		ZIndex = 120,
		Parent = layer,
	})
	local st = Instance.new("UIStroke")
	st.Color = opts.Stroke or Color3.fromRGB(20, 12, 40)
	st.Thickness = math.max(2, size / 11)
	st.Parent = lbl
	local sc = Instance.new("UIScale")
	sc.Scale = 0.2
	sc.Parent = lbl
	tween(sc, 0.28, { Scale = 1 }, Enum.EasingStyle.Back)
	local rise = (opts.Rise or 70) * vs
	tween(lbl, life, { Position = UDim2.fromOffset(pos.X + math.random(-20, 20), pos.Y - rise), Rotation = 0 }, Enum.EasingStyle.Quart)
	tween(lbl, life * 0.35, { TextTransparency = 1 }, Enum.EasingStyle.Linear, Enum.EasingDirection.In, life * 0.65)
	tween(st, life * 0.35, { Transparency = 1 }, Enum.EasingStyle.Linear, Enum.EasingDirection.In, life * 0.65)
	track(lbl, life + 0.05)
	return lbl
end

-- Coin: a little gold disc with a "$"
local function makeCoin(at: Vector2, size: number): Frame
	local c = Theme.new("Frame", {
		BackgroundColor3 = Color3.fromRGB(255, 205, 40),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(at.X, at.Y),
		Size = UDim2.fromOffset(size, size),
		BorderSizePixel = 0,
		ZIndex = 118,
		Parent = layer,
	})
	Theme.Corner(c, size)
	local st = Instance.new("UIStroke")
	st.Color = Color3.fromRGB(190, 120, 10)
	st.Thickness = math.max(1.5, size / 9)
	st.Parent = c
	Theme.Label({
		Text = "$",
		Font = Theme.FontBold,
		TextSize = math.floor(size * 0.7),
		TextColor3 = Color3.fromRGB(150, 90, 0),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		ZIndex = 119,
		Parent = c,
	})
	return c
end

-- Coins burst out of `from` and then get sucked into the cash counter.
function Juice.FlyCoins(from: Vector2, count: number, onArrive: ((i: number, n: number) -> ())?)
	if quality == 0 then
		return
	end
	local n = math.min(count, guiBudget() - liveGui)
	if n <= 0 then
		return
	end
	local vs = viewScale()
	for i = 1, n do
		local size = math.floor(math.random(20, 30) * vs)
		local c = makeCoin(from, size)
		local ang = math.random() * math.pi * 2
		local dist = math.random(40, 140) * vs
		local burst = from + Vector2.new(math.cos(ang) * dist, math.sin(ang) * dist * 0.8)
		local t1 = 0.22 + math.random() * 0.12
		local delayFly = t1 + (i - 1) * 0.035
		local t2 = 0.38 + math.random() * 0.12
		tween(c, t1, { Position = UDim2.fromOffset(burst.X, burst.Y), Rotation = math.random(-90, 90) }, Enum.EasingStyle.Quad)
		task.delay(delayFly, function()
			if not c.Parent then
				return
			end
			local target = cashPoint()
			tween(c, t2, { Position = UDim2.fromOffset(target.X, target.Y), Size = UDim2.fromOffset(size * 0.6, size * 0.6) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			task.delay(t2, function()
				if c.Parent then
					c:Destroy()
				end
				if onArrive then
					onArrive(i, n)
				end
			end)
		end)
		track(c, delayFly + t2 + 0.2)
	end
end

-- Coin rain from the top of the screen (huge gains, milestones, rebirth)
function Juice.CoinRain(count: number)
	if quality == 0 then
		return
	end
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local vp = cam.ViewportSize
	local n = math.min(count, guiBudget() - liveGui)
	local vs = viewScale()
	for i = 1, n do
		local size = math.floor(math.random(18, 34) * vs)
		local x = math.random() * vp.X
		local c = makeCoin(Vector2.new(x, -40), size)
		local t = 0.9 + math.random() * 0.7
		local d = (i / n) * 0.6
		tween(c, t, { Position = UDim2.fromOffset(x + math.random(-80, 80), vp.Y + 60), Rotation = math.random(-540, 540) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In, d)
		track(c, t + d + 0.05)
	end
end

----------------------------------------------------------------------
-- Banners (big centre shouts, queued, never during crate cutscenes)
----------------------------------------------------------------------
type Banner = { Title: string, Sub: string?, Color: Color3, Big: boolean?, Sound: string? }
local bannerQueue: { Banner } = {}
local bannerBusy = false

local function showBanner(b: Banner)
	local vs = viewScale()
	local holder = Theme.new("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.27),
		Size = UDim2.fromOffset(900 * vs, 150 * vs),
		ZIndex = 125,
		Parent = layer,
	})
	local sc = Instance.new("UIScale")
	sc.Scale = 0.1
	sc.Parent = holder
	-- glow streak behind the text
	local streak = Theme.new("Frame", {
		BackgroundColor3 = b.Color,
		BackgroundTransparency = 0.35,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.42),
		Size = UDim2.new(0, 0, 0, 70 * vs),
		BorderSizePixel = 0,
		ZIndex = 125,
		Parent = holder,
	})
	local grad = Instance.new("UIGradient")
	grad.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.5, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	grad.Parent = streak
	local title = Theme.Label({
		Text = b.Title,
		Font = Theme.Font,
		TextSize = math.floor((if b.Big then 70 else 54) * vs),
		TextColor3 = Color3.new(1, 1, 1),
		TextWrapped = false,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.42),
		Size = UDim2.fromScale(1, 0.6),
		ZIndex = 127,
		Parent = holder,
	})
	local tst = Instance.new("UIStroke")
	tst.Color = Color3.fromRGB(20, 12, 40)
	tst.Thickness = math.floor(5 * vs)
	tst.Parent = title
	local tg = Instance.new("UIGradient")
	tg.Color = ColorSequence.new(Color3.new(1, 1, 1), b.Color)
	tg.Rotation = 90
	tg.Parent = title
	local sub: TextLabel? = nil
	if b.Sub and b.Sub ~= "" then
		sub = Theme.Label({
			Text = b.Sub,
			Font = Theme.FontBold,
			TextSize = math.floor(24 * vs),
			TextColor3 = b.Color,
			TextWrapped = false,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0.74),
			Size = UDim2.fromScale(1, 0.24),
			ZIndex = 127,
			Parent = holder,
		})
		local sst = Instance.new("UIStroke")
		sst.Color = Color3.fromRGB(20, 12, 40)
		sst.Thickness = math.floor(3 * vs)
		sst.Parent = sub
	end
	if b.Sound then
		sfx(b.Sound, nil, nil, 0.2)
	end
	tween(sc, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
	tween(streak, 0.4, { Size = UDim2.new(1, 0, 0, 70 * vs) }, Enum.EasingStyle.Quart)
	-- shimmer
	task.spawn(function()
		local t0 = os.clock()
		while holder.Parent and os.clock() - t0 < 1.6 do
			tg.Offset = Vector2.new(0, math.sin((os.clock() - t0) * 8) * 0.25)
			title.Rotation = math.sin((os.clock() - t0) * 5) * 2
			task.wait()
		end
	end)
	local hold = if b.Big then 1.6 else 1.15
	task.delay(hold, function()
		tween(sc, 0.25, { Scale = 1.25 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		tween(title, 0.25, { TextTransparency = 1 })
		tween(tst, 0.25, { Transparency = 1 })
		tween(streak, 0.25, { BackgroundTransparency = 1 })
		if sub then
			tween(sub, 0.2, { TextTransparency = 1 })
			local s2 = sub:FindFirstChildOfClass("UIStroke")
			if s2 then
				tween(s2, 0.2, { Transparency = 1 })
			end
		end
	end)
	track(holder, hold + 0.3)
	return hold + 0.15
end

local function pumpBanners()
	if bannerBusy then
		return
	end
	bannerBusy = true
	task.spawn(function()
		while #bannerQueue > 0 do
			-- wait for the crate cutscene (max 20 s)
			local t0 = os.clock()
			while ctx.IsOpeningCrate and ctx.IsOpeningCrate() and os.clock() - t0 < 20 do
				task.wait(0.25)
			end
			local b = table.remove(bannerQueue, 1)
			if b then
				local ok, dur = pcall(showBanner, b)
				task.wait(if ok and type(dur) == "number" then dur else 0.5)
			end
		end
		bannerBusy = false
	end)
end

function Juice.Banner(title: string, sub: string?, color: Color3?, big: boolean?, sound: string?)
	if quality == 0 then
		if sound then
			sfx(sound, nil, nil, 0.2)
		end
		return
	end
	if #bannerQueue >= 3 then
		table.remove(bannerQueue, 1) -- keep the freshest news
	end
	table.insert(bannerQueue, { Title = title, Sub = sub, Color = color or Theme.Colors.Yellow, Big = big, Sound = sound })
	pumpBanners()
end

local function flash(color: Color3, strength: number)
	if quality == 0 then
		return
	end
	ctx.Effects.Flash(color, strength * (if quality == 1 then 0.5 else 1), 0.45)
end

local function confetti(n: number, colors: { Color3 }?)
	if quality == 0 then
		return
	end
	local count = if quality == 1 then math.floor(n / 3) else n
	if fpsLow then
		count = math.floor(count / 2)
	end
	if count > 0 then
		ctx.Effects.Confetti(count, colors)
	end
end

local function shake(t: number, i: number)
	if quality >= 2 then
		ctx.Effects.Shake(t, i)
	end
end

----------------------------------------------------------------------
-- HYPE combo: chained actions within 4 s
----------------------------------------------------------------------
local HYPE_WINDOW = 4
local HYPE_TIERS = {
	{ At = 5, Text = "NICE!", Color = Color3.fromRGB(110, 255, 120) },
	{ At = 10, Text = "ON FIRE!", Color = Color3.fromRGB(255, 160, 40) },
	{ At = 20, Text = "UNSTOPPABLE!", Color = Color3.fromRGB(255, 70, 200) },
	{ At = 35, Text = "GODLIKE!", Color = Color3.fromRGB(150, 80, 255) },
	{ At = 50, Text = "VIRAL!!!", Color = Color3.fromRGB(40, 230, 255) },
}
local hype = 0
local hypeUntil = 0
local hypeLabel: TextLabel
local hypeScale: UIScale
local hypeBar: Frame

local function hypeColor(n: number): Color3
	local c = Color3.fromRGB(255, 214, 40)
	for _, t in HYPE_TIERS do
		if n >= t.At then
			c = t.Color
		end
	end
	return c
end

function Juice.Hype(amount: number?)
	local now = os.clock()
	if now > hypeUntil then
		hype = 0
	end
	local before = hype
	hype += amount or 1
	hypeUntil = now + HYPE_WINDOW
	if hype >= 3 then
		sfx("Tick", 0.35, 1 + math.min(hype, 30) * 0.045, 0.05)
		if quality > 0 then
			hypeLabel.Visible = true
			hypeLabel.TextSize = math.floor(28 * viewScale())
			hypeLabel.Text = "🔥 x" .. hype .. " HYPE"
			hypeLabel.TextColor3 = hypeColor(hype)
			hypeScale.Scale = 1.35 + math.min(hype, 40) * 0.01
			tween(hypeScale, 0.3, { Scale = 1 + math.min(hype, 40) * 0.006 }, Enum.EasingStyle.Back)
		end
	end
	for _, t in HYPE_TIERS do
		if before < t.At and hype >= t.At then
			local p = cashPoint()
			Juice.Pop(t.Text, t.Color, { Size = 40, Pos = Vector2.new(p.X, p.Y + 120 * viewScale()), Rise = 50, Life = 1.3, Force = true })
			sfx("WinRare", 0.55, 0.9 + (t.At / 50) * 0.5, 0.2)
			if t.At >= 20 then
				confetti(25, { t.Color, Theme.Colors.Yellow, Theme.Colors.White })
			end
		end
	end
end

----------------------------------------------------------------------
-- World pops (billboards)
----------------------------------------------------------------------
local fxFolder: Folder

local function worldText(pos: Vector3, text: string, color: Color3, size: number, life: number?, rise: number?)
	if quality == 0 or liveWorld >= worldBudget() then
		return
	end
	local cam = workspace.CurrentCamera
	if not cam or (cam.CFrame.Position - pos).Magnitude > 160 then
		return
	end
	local p = Instance.new("Part")
	p.Name = "JuicePop"
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.Transparency = 1
	p.Size = Vector3.new(0.2, 0.2, 0.2)
	p.CFrame = CFrame.new(pos)
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(size * 10, size + 10)
	bb.AlwaysOnTop = true
	bb.LightInfluence = 0
	bb.MaxDistance = 160
	bb.StudsOffset = Vector3.new(0, 0, 0)
	bb.Parent = p
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = UDim2.fromScale(1, 1)
	l.Font = Theme.Font
	l.Text = text
	l.TextSize = size
	l.TextColor3 = color
	l.Rotation = math.random(-10, 10)
	l.Parent = bb
	local st = Instance.new("UIStroke")
	st.Thickness = math.max(2, size / 10)
	st.Color = Color3.fromRGB(20, 12, 40)
	st.Parent = l
	local sc = Instance.new("UIScale")
	sc.Scale = 0.2
	sc.Parent = l
	p.Parent = fxFolder
	local lt = life or 1
	tween(sc, 0.22, { Scale = 1 }, Enum.EasingStyle.Back)
	tween(bb, lt, { StudsOffset = Vector3.new(math.random(-10, 10) / 10, rise or 3, 0) }, Enum.EasingStyle.Quart)
	tween(l, lt * 0.4, { TextTransparency = 1, Rotation = 0 }, Enum.EasingStyle.Linear, Enum.EasingDirection.In, lt * 0.6)
	tween(st, lt * 0.4, { Transparency = 1 }, Enum.EasingStyle.Linear, Enum.EasingDirection.In, lt * 0.6)
	track(p, lt + 0.05, true)
end

local function worldBurst(pos: Vector3, colors: ColorSequence, count: number, speed: number?)
	if quality == 0 or liveWorld >= worldBudget() then
		return
	end
	local p = Instance.new("Part")
	p.Name = "JuiceBurst"
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.Transparency = 1
	p.Size = Vector3.new(1, 1, 1)
	p.CFrame = CFrame.new(pos)
	p.Parent = fxFolder
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	pe.Color = colors
	pe.LightEmission = 0.8
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.4), NumberSequenceKeypoint.new(1, 0) })
	pe.Lifetime = NumberRange.new(0.7, 1.4)
	pe.Speed = NumberRange.new((speed or 25) * 0.6, speed or 25)
	pe.SpreadAngle = Vector2.new(70, 70)
	pe.EmissionDirection = Enum.NormalId.Top
	pe.Acceleration = Vector3.new(0, -20, 0)
	pe.Drag = 1.5
	pe.Rate = 0
	pe.Parent = p
	local light = Instance.new("PointLight")
	light.Color = colors.Keypoints[1].Value
	light.Range = 18
	light.Brightness = 4
	light.Parent = p
	pe:Emit(if quality == 1 or fpsLow then math.floor(count / 3) else count)
	tween(light, 0.8, { Brightness = 0 })
	track(p, 1.6, true)
end

local myPlot: Model? = nil
local function getMyPlot(): Model?
	if myPlot and myPlot.Parent and myPlot:GetAttribute("OwnerUserId") == player.UserId then
		return myPlot
	end
	myPlot = nil
	local plots = workspace:FindFirstChild("Plots")
	if plots then
		for _, p in plots:GetChildren() do
			if p:IsA("Model") and p:GetAttribute("OwnerUserId") == player.UserId then
				myPlot = p
				break
			end
		end
	end
	return myPlot
end

local function plotCenter(): Vector3?
	local plot = getMyPlot()
	if not plot then
		return nil
	end
	local base = plot.PrimaryPart or plot:FindFirstChild("Base")
	if base and base:IsA("BasePart") then
		return base.Position
	end
	return plot:GetPivot().Position
end

local function myRoot(): BasePart?
	local ch = player.Character
	local r = ch and ch:FindFirstChild("HumanoidRootPart")
	return if r and r:IsA("BasePart") then r else nil
end

----------------------------------------------------------------------
-- Passive income ticks over my influencers
----------------------------------------------------------------------
local MUT: { [string]: any } = {}
for _, m in Config.Mutations do
	MUT[m.Name] = m
end

local function influencerTick()
	local s = ctx.Snapshot
	if quality == 0 or type(s) ~= "table" then
		return
	end
	local ips = tonumber(s.IncomePerSecond) or 0
	if ips <= 0 then
		return
	end
	local plot = getMyPlot()
	local folder = plot and plot:FindFirstChild("Influencers")
	local cam = workspace.CurrentCamera
	if not folder or not cam then
		return
	end
	local camPos = cam.CFrame.Position
	local items = {}
	local baseSum = 0
	for _, m in folder:GetChildren() do
		if m:IsA("Model") then
			local inf = Config.Influencers[m:GetAttribute("InfluencerId") or ""]
			if inf then
				local mut = MUT[m:GetAttribute("Mutation") or "Normal"] or MUT.Normal
				local inc = (tonumber(inf.Income) or 0) * (if mut then mut.Mult else 1) * Config.StarMult(m:GetAttribute("Copies"))
				local pos = m:GetPivot().Position
				local dist = (pos - camPos).Magnitude
				baseSum += inc
				if dist < 130 then
					table.insert(items, { Pos = pos, Inc = inc, Dist = dist, Mut = mut })
				end
			end
		end
	end
	if baseSum <= 0 or #items == 0 then
		return
	end
	table.sort(items, function(a, b)
		return a.Dist < b.Dist
	end)
	local maxN = if quality >= 2 and not fpsLow then 10 else 4
	local tickLen = tonumber(Config.Game.IncomeTick) or 1
	for i = 1, math.min(#items, maxN) do
		local it = items[i]
		local earned = ips * tickLen * (it.Inc / baseSum)
		local col = if it.Mut and typeof(it.Mut.Color) == "Color3" then it.Mut.Color else Theme.Colors.Cash
		task.delay((i - 1) * 0.06, worldText, it.Pos + Vector3.new(0, 6.5, 0), "+" .. fmt(earned), col, 26, 1.05, 3.5)
	end
end

----------------------------------------------------------------------
-- Snapshot diffing -> feedback
----------------------------------------------------------------------
local MILESTONES: { number } = {}
for e = 2, 15 do
	for _, k in { 1, 2.5, 5 } do
		table.insert(MILESTONES, k * 10 ^ e)
	end
end
local nextMilestone = 1

local function syncMilestone(cash: number)
	nextMilestone = 1
	while MILESTONES[nextMilestone] and cash >= MILESTONES[nextMilestone] do
		nextMilestone += 1
	end
end

local prev: any = nil

local function count(t: any): number
	local n = 0
	if type(t) == "table" then
		for _, v in t do
			if v then
				n += 1
			end
		end
	end
	return n
end

local function stat(s: any, key: string): number
	return (type(s.Stats) == "table" and tonumber(s.Stats[key])) or 0
end

local function newKey(now: any, before: any): string?
	if type(now) ~= "table" then
		return nil
	end
	for k, v in now do
		if v and not (type(before) == "table" and before[k]) then
			return k
		end
	end
	return nil
end

local function collectorScreenPoint(): Vector2
	local cam = workspace.CurrentCamera
	local plot = getMyPlot()
	local col = plot and plot:FindFirstChild("Collector", true)
	if cam and col and col:IsA("BasePart") then
		local v, onScreen = cam:WorldToViewportPoint(col.Position)
		if onScreen then
			return Vector2.new(v.X, v.Y)
		end
	end
	local vp = if cam then cam.ViewportSize else Vector2.new(1280, 720)
	return Vector2.new(vp.X * 0.5, vp.Y * 0.62)
end

local function onCollect(amount: number, ips: number)
	local secs = if ips > 0 then amount / ips else 0
	local big = secs >= 60
	local huge = secs >= 300
	local n = math.clamp(math.floor(4 + math.log10(math.max(amount, 1)) * 3), 5, if huge then 26 else 18)
	Juice.FlyCoins(collectorScreenPoint(), n, function(i, total)
		sfx("Tick", 0.4, 1 + (i / total) * 0.9, 0.025)
		punchCash(0.6 + i / total)
		if i == total then
			sfx("Cash", 0.7, 1.05, 0.1)
			local p = cashPoint()
			Juice.Pop("+" .. fmt(amount), Theme.Colors.Cash, {
				Size = if huge then 56 elseif big then 46 else 38,
				Pos = p + Vector2.new(0, 46 * viewScale()),
				Rise = 60,
				Life = 1.4,
				Force = true,
			})
		end
	end)
	sfx("Coins", 0.6, 1.1, 0.1)
	Juice.Hype(2)
	if huge then
		Juice.Banner("💰 MEGA COLLECT! 💰", "+" .. fmt(amount), Theme.Colors.Yellow, true, "WinEpic")
		Juice.CoinRain(40)
		shake(0.35, 1.2)
		flash(Theme.Colors.Yellow, 0.35)
	elseif big then
		Juice.CoinRain(16)
		flash(Theme.Colors.Cash, 0.2)
	end
end

local function checkMilestones(cash: number)
	local hit: number? = nil
	while MILESTONES[nextMilestone] and cash >= MILESTONES[nextMilestone] do
		hit = MILESTONES[nextMilestone]
		nextMilestone += 1
	end
	if not hit then
		return
	end
	local exp = math.log10(hit)
	local major = math.abs(exp - math.floor(exp + 0.5)) < 1e-6 and hit >= 1000
	if major then
		Juice.Banner("💰 " .. fmt(hit) .. " CASH! 💰", "New milestone reached!", Theme.Colors.Yellow, true, "TitleUnlock")
		confetti(50, { Theme.Colors.Yellow, Theme.Colors.Cash, Theme.Colors.White })
		Juice.CoinRain(30)
		flash(Theme.Colors.Yellow, 0.3)
	else
		local p = cashPoint()
		Juice.Pop("🏆 " .. fmt(hit) .. "!", Theme.Colors.Yellow, { Size = 40, Pos = p + Vector2.new(0, 90 * viewScale()), Rise = 40, Life = 1.5, Force = true })
		sfx("WinRare", 0.6, 1.1, 0.2)
	end
end

local function onSnapshot(s: any)
	if type(s) ~= "table" then
		return
	end
	local p = prev
	prev = s
	local cash = tonumber(s.Cash) or 0
	if not p then
		syncMilestone(cash)
		local st = s.Settings
		if type(st) == "table" and (st.Effects == "Full" or st.Effects == "Low" or st.Effects == "Off") then
			Juice.SetQuality(st.Effects)
		end
		return
	end
	-- rebirth: one giant moment, skip everything else
	if (tonumber(s.Rebirths) or 0) > (tonumber(p.Rebirths) or 0) then
		Juice.Banner("♻️ REBIRTH! ♻️", string.format("Rebirth %d · permanent boosts · grow your aura again!", tonumber(s.Rebirths) or 0), Theme.Colors.Purple, true)
		confetti(90, { Theme.Colors.Purple, Theme.Colors.Pink, Theme.Colors.Cyan, Theme.Colors.Yellow })
		Juice.CoinRain(50)
		flash(Theme.Colors.Purple, 0.6)
		shake(0.6, 2)
		syncMilestone(cash)
		return
	end

	local pcash = tonumber(p.Cash) or 0
	local pend, ppend = tonumber(s.Pending) or 0, tonumber(p.Pending) or 0
	local ips = tonumber(s.IncomePerSecond) or 0
	local delta = cash - pcash
	local autoCollect = type(s.Passes) == "table" and s.Passes.AutoCollect == true
	local tickLen = tonumber(Config.Game.IncomeTick) or 1

	-- money in
	if delta >= 1 then
		local collected = ppend - pend
		if collected >= 1 and delta >= collected * 0.8 then
			onCollect(delta, ips)
		elseif autoCollect and delta <= ips * tickLen * 2.5 + 1 then
			-- passive income straight into cash (AutoCollect pass): small tick
			local pt = cashPoint()
			Juice.Pop("+" .. fmt(delta), Theme.Colors.Cash, { Size = 22, Pos = pt + Vector2.new(30, 30 * viewScale()), Rise = 40, Life = 0.9 })
			punchCash(0.4)
		else
			local pt = cashPoint()
			local secs = if ips > 0 then delta / ips else 999
			Juice.Pop("+" .. fmt(delta), Theme.Colors.Cash, { Size = if secs > 60 then 44 else 34, Pos = pt + Vector2.new(0, 46 * viewScale()), Rise = 60, Life = 1.2 })
			Juice.FlyCoins(Vector2.new(pt.X, pt.Y + 160 * viewScale()), math.clamp(math.floor(math.log10(delta + 1) * 2), 3, 10), function(i, n)
				sfx("Tick", 0.35, 1 + (i / n) * 0.7, 0.03)
				punchCash(0.5)
			end)
			sfx("Coins", 0.55, 1.15, 0.1)
			Juice.Hype(1)
		end
	elseif delta <= -1 then
		local pt = cashPoint()
		Juice.Pop("-" .. fmt(-delta), Theme.Colors.Red, { Size = 30, Pos = pt + Vector2.new(0, 46 * viewScale()), Rise = -50, Life = 1 })
		wiggleCash()
		punchCash(0.3, Theme.Colors.Red)
		Juice.Hype(1)
	end
	checkMilestones(cash)

	-- income per second went up
	local pips = tonumber(p.IncomePerSecond) or 0
	if ips > pips * 1.001 and ips - pips >= 0.5 then
		local pt = cashPoint()
		Juice.Pop("📈 +" .. fmt(ips - pips) .. "/s", Color3.fromRGB(102, 255, 165), {
			Size = 30,
			Pos = pt + Vector2.new(60 * viewScale(), 70 * viewScale()),
			Rise = 50,
			Life = 1.6,
			Force = true,
		})
		sfx("XP", 0.5, 1.4, 0.15)
	end

	-- base upgrades (buy circles): banner + sparks over the model that just rose
	if type(s.Base) == "table" then
		local pb = if type(p.Base) == "table" then p.Base else {}
		for id, l in s.Base do
			local level = tonumber(l) or 0
			local before = tonumber(pb[id]) or 0
			if level > before then
				local u = BasePlan.ById[id]
				local cat = u and BasePlan.CategoryById[u.Cat]
				local col = if cat then cat.Color else Theme.Colors.Orange
				local name = BasePlan.StepName(id, level)
				local emoji = if u then u.Emoji else "🔨"
				if id == "expand" then
					Juice.Banner("🗺️ BASE EXPANDED!", name .. " unlocked - more room to build!", col, true, "TitleUnlock")
					confetti(60, { col, Theme.Colors.White, Theme.Colors.Yellow })
					flash(col, 0.35)
					shake(0.35, 1.3)
				elseif u and u.Max > 1 and level >= u.Max then
					Juice.Banner("⭐ MAXED OUT!", emoji .. " " .. u.Name, col, true, "TitleUnlock")
					confetti(40, { col, Theme.Colors.Yellow })
				else
					Juice.Banner(emoji .. " BUILT!", name .. "  ·  " .. BasePlan.Describe(id, level), col, false)
				end
				sfx("BuildDone", 0.7, 1, 0.1)
				task.delay(0.15, function()
					local plot = getMyPlot()
					local m = plot and plot:FindFirstChild(string.format("Base_%s_%d", id, level), true)
					local pos: Vector3? = nil
					if m and m:IsA("Model") then
						local ok, cf, size = pcall(function()
							return m:GetBoundingBox()
						end)
						if ok then
							pos = cf.Position + Vector3.new(0, size.Y / 2 + 2, 0)
						end
					end
					if not pos then
						local c = plotCenter()
						pos = if c then c + Vector3.new(0, 14, 0) else nil
					end
					if pos then
						worldBurst(pos, ColorSequence.new(col, Color3.new(1, 1, 1)), 60, 35)
					end
				end)
				Juice.Hype(2)
				break
			end
		end
	end

	-- level up
	local lvl, plvl = tonumber(s.Level) or 0, tonumber(p.Level) or 0
	if lvl > plvl and plvl > 0 then
		Juice.Banner("⭐ LEVEL " .. lvl .. "! ⭐", tostring(s.Title or ""), if typeof(s.TitleColor) == "Color3" then s.TitleColor else Theme.Colors.Yellow, true)
		confetti(45, { Theme.Colors.Yellow, Theme.Colors.Cyan, Theme.Colors.Purple })
		flash(Theme.Colors.Yellow, 0.3)
		local r = myRoot()
		if r then
			worldBurst(r.Position, ColorSequence.new(Theme.Colors.Yellow, Theme.Colors.Cyan), 50, 30)
		end
	elseif (tonumber(s.XP) or 0) > (tonumber(p.XP) or 0) and lvl == plvl then
		local r = myRoot()
		if r then
			worldText(r.Position + Vector3.new(0, 4, 0), "+" .. Config.FormatNumber((tonumber(s.XP) or 0) - (tonumber(p.XP) or 0)) .. " FAME 🔥", Theme.Colors.Orange, 22, 0.9, 3)
		end
	end

	-- heists, deliveries, unlocks, index
	if stat(s, "Steals") > stat(p, "Steals") then
		Juice.Banner("🦹 HEIST COMPLETE!", "Influencer stolen!", Theme.Colors.Pink, true)
		confetti(50, { Theme.Colors.Pink, Theme.Colors.Purple, Theme.Colors.Yellow })
		Juice.Hype(3)
	end
	if stat(s, "CratesDelivered") > stat(p, "CratesDelivered") then
		local r = myRoot()
		local n = stat(s, "CratesDelivered") - stat(p, "CratesDelivered")
		if r then
			worldText(r.Position + Vector3.new(0, 5, 0), "📦 +" .. n .. " DELIVERED!", Theme.Colors.Orange, 32, 1.3, 4)
		end
		Juice.Hype(n)
	end
	local nv = newKey(s.Vehicles, p.Vehicles)
	if nv then
		local v = Config.Vehicles and Config.Vehicles[nv]
		Juice.Banner("🚗 NEW RIDE!", if v and v.Name then v.Name else nv, Theme.Colors.Cyan, false)
		confetti(30)
	end
	local nw = newKey(s.Weapons, p.Weapons)
	if nw then
		local w = Config.Weapons and Config.Weapons[nw]
		Juice.Banner("⚔️ NEW WEAPON!", if w and w.Name then w.Name else nw, Theme.Colors.Red, false)
		confetti(30)
	end
	if count(s.Discovered) > count(p.Discovered) then
		local pt = cashPoint()
		Juice.Pop("📖 NEW IN INDEX!", Theme.Colors.Purple, { Size = 30, Pos = pt + Vector2.new(0, 130 * viewScale()), Rise = 40, Life = 1.8, Force = true })
	end
end

----------------------------------------------------------------------
-- Init
----------------------------------------------------------------------
function Juice.Init(c: any)
	ctx = c
	ctx.Juice = Juice

	layer = Theme.new("Frame", {
		Name = "JuiceLayer",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Active = false,
		ZIndex = 110,
		Parent = ctx.Gui,
	})

	fxFolder = Instance.new("Folder")
	fxFolder.Name = "JuiceFX"
	fxFolder.Parent = workspace

	hypeLabel = Theme.Label({
		Name = "Hype",
		Text = "",
		Font = Theme.Font,
		TextSize = 28,
		TextColor3 = Theme.Colors.Yellow,
		TextWrapped = false,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, 112),
		Size = UDim2.fromOffset(260, 36),
		Visible = false,
		ZIndex = 121,
		Parent = layer,
	})
	local hst = Instance.new("UIStroke")
	hst.Color = Color3.fromRGB(20, 12, 40)
	hst.Thickness = 3
	hst.Parent = hypeLabel
	hypeScale = Instance.new("UIScale")
	hypeScale.Parent = hypeLabel
	hypeBar = Theme.new("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1),
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 1, 0),
		Size = UDim2.new(0.6, 0, 0, 4),
		BorderSizePixel = 0,
		ZIndex = 121,
		Parent = hypeLabel,
	})
	Theme.Corner(hypeBar, 2)

	Juice.SetQuality(quality)

	-- hype decay bar + FPS watchdog
	local fpsAcc, fpsFrames = 0, 0
	RunService.RenderStepped:Connect(function(dt)
		fpsAcc += dt
		fpsFrames += 1
		if fpsAcc >= 3 then
			local fps = fpsFrames / fpsAcc
			fpsLow = if fpsLow then fps < 45 else fps < 30
			fpsAcc, fpsFrames = 0, 0
		end
		if hypeLabel.Visible then
			local left = hypeUntil - os.clock()
			if left <= 0 or quality == 0 then
				hypeLabel.Visible = false
				hype = 0
			else
				hypeBar.Size = UDim2.new(0.6 * left / HYPE_WINDOW, 0, 0, 4)
				hypeBar.BackgroundColor3 = hypeLabel.TextColor3
				local cap = ctx.Gui:FindFirstChild("Capsule", true)
				local y = if cap and cap:IsA("GuiObject") then cap.AbsolutePosition.Y + cap.AbsoluteSize.Y + 66 * viewScale() else 112
				hypeLabel.Position = UDim2.new(0.5, 0, 0, y + math.sin(os.clock() * 10) * math.min(hype, 30) * 0.12)
			end
		end
	end)

	-- passive income pops over influencers
	task.spawn(function()
		local t = tonumber(Config.Game.IncomeTick) or 1
		while true do
			task.wait(if quality == 1 or fpsLow then t * 2 else t)
			pcall(influencerTick)
		end
	end)

	ctx.SnapshotChanged:Connect(function(s)
		local ok, err = pcall(onSnapshot, s)
		if not ok then
			warn("[Juice] snapshot fx error", err)
		end
	end)
	if ctx.Snapshot then
		onSnapshot(ctx.Snapshot)
	end

	-- combat: damage numbers + KO
	task.spawn(function()
		Remotes.Event("HitConfirm").OnClientEvent:Connect(function(targetPos: any, isKill: any, isThief: any, damage: any)
			if typeof(targetPos) ~= "Vector3" then
				return
			end
			local dmg = tonumber(damage) or 0
			if isKill == true then
				worldText(targetPos + Vector3.new(0, 4, 0), "💥 KO!", Theme.Colors.Red, 48, 1.3, 5)
				shake(0.25, 1.2)
				sfx("HeavyHit", 0.6, 1.2, 0.1)
				Juice.Hype(3)
			else
				local txt = if dmg > 0 then "-" .. math.floor(dmg + 0.5) else (if isThief == true then "ZAP!" else "BONK!")
				worldText(targetPos + Vector3.new(math.random(-10, 10) / 10, 3, 0), txt, if isThief == true then Theme.Colors.Orange else Theme.Colors.Yellow, 34, 0.9, 3.5)
				Juice.Hype(1)
			end
		end)
	end)

	-- picking up crates
	local lastCarry = tonumber(player:GetAttribute("CrateCarryCount")) or 0
	player:GetAttributeChangedSignal("CrateCarryCount"):Connect(function()
		local n = tonumber(player:GetAttribute("CrateCarryCount")) or 0
		if n > lastCarry then
			local r = myRoot()
			if r then
				worldText(r.Position + Vector3.new(0, 4, 0), "+1 📦", Theme.Colors.Yellow, 34, 1, 4)
			end
			Juice.Hype(1)
		end
		lastCarry = n
	end)
end

return Juice
