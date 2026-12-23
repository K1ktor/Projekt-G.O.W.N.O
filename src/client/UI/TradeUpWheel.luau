-- Trade-up wheel of fortune: full-screen popup opened by UI/TradeUp after TRADE UP.
--  * Every field = one influencer of the next rarity from that crate. Known ones show their picture,
--    the rest are a dark silhouette with "?". Small pools repeat so the wheel always has 8+ fields;
--    everyone gets the same number of fields, so the chances on the wheel are the real ones.
--  * SPIN (green, in the middle) sends the trade. The SERVER rolls the result, the wheel only lands on it.
--  * The wheel spins at full speed until the answer arrives, then slows down without a jump. The end is a
--    little show (Wheel.Plan): most spins crawl up to the edge of a field and hang there on a peg. The
--    result is already known, the show only decides how the wheel gets to it.
--  * Someone new for the Index: the 2D wheel turns into the 3D one of UI/GachaThemes/wheel and the influencer
--    drops out of it. Everybody else gets the small result card.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Sounds = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Sounds"))
local GachaScene = require(script.Parent.GachaScene)
local Theme = require(script.Parent.Theme)

local Wheel = {}

export type OpenOpts = {
	Rarity: string, -- rarity of the fields
	Pool: { string }, -- influencer ids
	Known: { [string]: boolean },
	Test: boolean?, -- made-up inventory of the showroom: the cutscene says it was only a test
	OnSpin: () -> (),
	OnClose: () -> (),
}

local R = 275 -- wheel radius
local HUB = 104 -- radius of the still middle
local TOP = 18 - R -- the wheel sits a bit low, the pointer needs room above it
local MIN_FIELDS = 8
local BARS = 96 -- the coloured fields are built from thin bars (no image assets)
local SPEED = 800 -- degrees per second at full speed
local MIN_TIME = 0.6 -- full speed at least this long
local TIMEOUT = 8 -- no answer from the server
local GOLD = Color3.fromRGB(255, 205, 60)
local WHITE = Color3.new(1, 1, 1)
local PEG = 4.5 -- degrees before the top where a peg starts to bend the pointer
local ORIGIN = CFrame.new(9000, 1500, -9000) -- the cutscene plays far away from the map
local WORDS = {
	{ Text = "ROUND", Color = Color3.fromRGB(80, 200, 255) },
	{ Text = "AND ROUND", Color = Color3.fromRGB(255, 90, 200) },
	{ Text = "WHO IS IT?!", Color = GOLD },
}

local ctx: any
local root: any = nil
local rotor: Frame
local spinBtn: TextButton
local backBtn: TextButton
local bulbs: { Frame } = {}
local zoomer: Frame -- holds the wheel, grows towards the pointer while the wheel slows down
local zoomScale: UIScale
local pivot: Frame -- the pointer hangs on it and bends when a peg pushes it
local shine: Frame -- white flash
local bars: { { any } } = {} -- [field] = its bars
local shadeOf: { Color3 } = {} -- [field] = its colour
local hot: number? = nil -- highlighted field
local host: any = nil -- cutscene waiting to be played
local inScene = false
local fields: { string } = {}
local opts: any = nil
local connection: any = nil
local pending: any = nil -- { Result = table? } once the server answered
local spinning = false

local function stopLoop()
	if connection then
		connection:Disconnect()
		connection = nil
	end
end

-- throws away a prepared cutscene that never played
local function dropHost()
	local h = host
	host = nil
	if h and h.Stage then
		h.Stage.Folder:Destroy()
	end
	if h and h.Gui then
		h.Gui:Destroy()
	end
end

function Wheel.IsOpen(): boolean
	return root ~= nil
end

function Wheel.Close()
	stopLoop()
	spinning = false
	inScene = false
	dropHost()
	if root then
		root:Destroy()
		root = nil
		local o = opts
		opts = nil
		if o then
			o.OnClose()
		end
	end
end

-- same number of fields for everyone
function Wheel.Fields(pool: { string }): { string }
	local out = {}
	for _ = 1, math.max(1, math.ceil(MIN_FIELDS / math.max(1, #pool))) do
		for _, id in pool do
			table.insert(out, id)
		end
	end
	return out
end

-- How the wheel ends. It eases out from `from` to Hold, hangs there for HoldTime, then settles on To in EndTime.
-- Field i has its centre at (i-1)*step, clockwise from the top; the wheel turns clockwise, so the pointer enters a
-- field at its far edge and field i+1 comes right before field i. `rnd` = random numbers 0..1.
--   "tip"    crawls to the last bit of the field before, hangs on the peg, then tips over into field i
--   "stay"   crawls almost out of field i, hangs on the peg, then the peg pushes it back
--   "plain"  just stops somewhere inside
function Wheel.Plan(from: number, i: number, count: number, kind: string, rnd: number): any
	local step = 360 / count
	local near = math.min(1.6, step * 0.06)
	local off = if kind == "tip" then 0.5 + near / step elseif kind == "stay" then -0.5 + near / step else (rnd - 0.5) * 0.6
	local want = -((i - 1) + off) * step
	local hold = from + 1440 + (want - from) % 360
	local to = hold
	if kind == "tip" then
		to = hold + near + step * (0.18 + 0.2 * rnd)
	elseif kind == "stay" then
		to = hold - step * (0.12 + 0.12 * rnd)
	end
	return {
		Kind = kind,
		From = from,
		Hold = hold,
		To = to,
		SlowTime = 3 * (hold - from) / SPEED, -- the cubic ease-out starts exactly at SPEED
		HoldTime = if kind == "plain" then 0 else 0.7,
		EndTime = if kind == "plain" then 0 else 0.8,
	}
end

-- rotation at `time` seconds into the plan, speed, and "slow" / "hold" / "end" / "done"
function Wheel.At(plan: any, time: number): (number, number, string)
	if time < plan.SlowTime then
		local left = 1 - time / plan.SlowTime
		return plan.Hold - (plan.Hold - plan.From) * left ^ 3, SPEED * left ^ 2, "slow"
	end
	time -= plan.SlowTime
	if time < plan.HoldTime then
		-- strains against the peg
		return plan.Hold + math.sin(time * 55) * 0.22 * math.sin(math.pi * time / plan.HoldTime), 0, "hold"
	end
	time -= plan.HoldTime
	if time < plan.EndTime then
		local u = time / plan.EndTime
		local k = if plan.Kind == "tip" then 1 - (1 - u) ^ 3 else 1 - math.exp(-5 * u) * math.cos(u * 9) * (1 - u)
		return plan.Hold + (plan.To - plan.Hold) * k, 0, "end"
	end
	return plan.To, 0, "done"
end

-- field under the pointer
function Wheel.FieldAt(rot: number, count: number): number
	return math.floor((-rot % 360) / (360 / count) + 0.5) % count + 1
end

local function polar(angle: number, radius: number): UDim2
	local a = math.rad(angle)
	return UDim2.new(0.5, math.sin(a) * radius, 0.5, -math.cos(a) * radius)
end

----------------------------------------------------------------------
-- Building
----------------------------------------------------------------------
local function silhouette(av: Frame)
	for _, d in av:GetDescendants() do
		if d:IsA("TextLabel") then
			d.Visible = false
		elseif d:IsA("Frame") then
			d.BackgroundColor3 = Color3.fromRGB(12, 9, 22)
		elseif d:IsA("UIStroke") then
			d.Color = Color3.fromRGB(12, 9, 22)
		end
	end
end

local function buildField(i: number, id: string, step: number, known: boolean)
	local angle = (i - 1) * step
	local chip = Theme.new("Frame", {
		Name = "Field" .. i,
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = polar(angle, 196),
		Size = UDim2.fromOffset(104, 128),
		Rotation = angle,
		ZIndex = 4,
		Parent = rotor,
	})
	-- as big as the field allows (8 fields are wide, 20 are narrow)
	local w = math.clamp(2 * math.pi * 196 * step / 360 * 0.72, 40, 88)
	local h = w * 7 / 6
	local av = Theme.Avatar(chip, id, UDim2.fromOffset(w, h))
	av.AnchorPoint = Vector2.new(0.5, 0)
	av.Position = UDim2.new(0.5, 0, 0, if known then 0 else 10)
	if not known then
		silhouette(av)
		Theme.Label({
			Text = "?",
			TextSize = w * 0.75,
			TextStrokeTransparency = 0,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, 0, 0, 10 + h * 0.52),
			Size = UDim2.fromOffset(w, h),
			ZIndex = 5,
			Parent = chip,
		})
		return
	end
	Theme.Label({
		Text = Config.Influencers[id].Name,
		TextSize = if w > 60 then 14 else 11,
		TextWrapped = true,
		TextStrokeTransparency = 0,
		TextYAlignment = Enum.TextYAlignment.Top,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, h + 3),
		Size = UDim2.fromOffset(math.max(w + 14, 60), 32),
		Parent = chip,
	})
end

local function buildWheel(stage: Frame)
	-- hangs by its top edge, so scaling it keeps the pointer in place
	zoomer = Theme.new("Frame", {
		Name = "Zoomer",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.5, TOP),
		Size = UDim2.fromOffset(R * 2, R * 2),
		Parent = stage,
	})
	zoomScale = Theme.new("UIScale", { Scale = 1, Parent = zoomer })
	local base = Theme.new("Frame", {
		Name = "Wheel",
		BackgroundColor3 = Theme.Colors.Dark,
		Size = UDim2.fromScale(1, 1),
		Parent = zoomer,
	})
	Theme.Corner(base, R)
	rotor = Theme.new("Frame", { Name = "Rotor", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = base })

	local count = #fields
	local step = 360 / count
	local col = Theme.RarityBg(opts.Rarity)
	local shades = { Theme.Darken(col, 0.2), Theme.Darken(col, 0.5), Theme.Darken(col, 0.35) }
	local perField = math.ceil(BARS / count)
	local width = 2 * math.pi * R / (perField * count) + 1.5
	bars, shadeOf, hot = {}, {}, nil
	for i = 1, count do
		bars[i] = {}
		local shade = if i == count and count % 2 == 1 then shades[3] else shades[(i - 1) % 2 + 1]
		shadeOf[i] = shade
		for b = 1, perField do
			local a = (i - 1) * step - step / 2 + (b - 0.5) * step / perField
			bars[i][b] = Theme.new("Frame", {
				BackgroundColor3 = shade,
				BorderSizePixel = 0,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = polar(a, (R + HUB) / 2),
				Size = UDim2.fromOffset(width, R - HUB + 8), -- a bit under the rim and the middle
				Rotation = a,
				Parent = rotor,
			})
		end
	end
	for i, id in fields do
		local a = (i - 1) * step - step / 2
		Theme.new("Frame", {
			Name = "Divider",
			BackgroundColor3 = GOLD,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = polar(a, (R + HUB) / 2),
			Size = UDim2.fromOffset(5, R - HUB),
			Rotation = a,
			ZIndex = 3,
			Parent = rotor,
		})
		local peg = Theme.new("Frame", {
			Name = "Peg",
			BackgroundColor3 = Color3.fromRGB(255, 240, 190),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = polar(a, R - 9),
			Size = UDim2.fromOffset(15, 15),
			ZIndex = 5,
			Parent = rotor,
		})
		Theme.Corner(peg, 8)
		buildField(i, id, step, opts.Known[id] == true)
	end

	-- still parts: rim, bulbs, pointer, middle
	local rim = Theme.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 6, Parent = base })
	Theme.Corner(rim, R)
	Theme.Stroke(rim, GOLD, 14)
	bulbs = {}
	for i = 1, 24 do
		local bulb = Theme.new("Frame", {
			BackgroundColor3 = Theme.Colors.White,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = polar(i * 15, R + 7),
			Size = UDim2.fromOffset(9, 9),
			ZIndex = 7,
			Parent = base,
		})
		Theme.Corner(bulb, 5)
		table.insert(bulbs, bulb)
	end
	-- the pointer: a red drop on a pin above the rim, its tip reaches down to the pegs
	pivot = Theme.new("Frame", {
		Name = "Pointer",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, -24),
		Size = UDim2.fromOffset(2, 2),
		ZIndex = 9,
		Parent = base,
	})
	for pass = 1, 2 do -- white outline first, red on top
		local grow = if pass == 1 then 5 else 0
		local color = if pass == 1 then WHITE else Theme.Colors.Red
		local tip = Theme.new("Frame", {
			BackgroundColor3 = color,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, 0, 0.5, 14),
			Size = UDim2.fromOffset(30 + grow * 1.6, 30 + grow * 1.6),
			Rotation = 45,
			ZIndex = pass,
			Parent = pivot,
		})
		Theme.Corner(tip, 4)
		local head = Theme.new("Frame", {
			BackgroundColor3 = color,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(46 + grow * 2, 46 + grow * 2),
			ZIndex = pass,
			Parent = pivot,
		})
		Theme.Corner(head, 30)
	end
	local pin = Theme.new("Frame", {
		BackgroundColor3 = GOLD,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(18, 18),
		ZIndex = 3,
		Parent = pivot,
	})
	Theme.Corner(pin, 9)

	local hub = Theme.new("Frame", {
		BackgroundColor3 = Theme.Colors.Bg,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(HUB * 2, HUB * 2),
		ZIndex = 8,
		Parent = base,
	})
	Theme.Corner(hub, HUB)
	Theme.Stroke(hub, GOLD, 7)
	spinBtn = Theme.Button({
		Name = "Spin",
		Text = "SPIN",
		Color = Theme.Colors.Green,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(176, 176),
		TextSize = 54,
		Radius = 88,
		StrokeThickness = 6,
		Parent = hub,
		Callback = function()
			Wheel.Spin()
		end,
	})
end

----------------------------------------------------------------------
-- Result
----------------------------------------------------------------------
local function showResult(result: any)
	local inf = Config.Influencers[result.Id]
	if not root or not inf then
		Wheel.Close()
		return
	end
	local shade = Theme.new("TextButton", {
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.45,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 10,
		Parent = root,
	})
	local holder = Theme.new("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(440, 420),
		Parent = shade,
	})
	Theme.AutoScale(holder, 440, 420)
	local color = Theme.RarityColor(result.Rarity)
	local box = Theme.new("Frame", {
		Name = "Result",
		BackgroundColor3 = Theme.Colors.CardLight,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		Parent = holder,
	})
	Theme.Corner(box, 20)
	Theme.Stroke(box, color, 5)
	local pop = Theme.new("UIScale", { Scale = 0.4, Parent = box })
	Theme.Tween(pop, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
	local cash = tonumber(result.Cash) or 0
	Theme.Label({
		Text = if result.IsNew then "NEW IN INDEX!"
			elseif cash > 0 then "ALREADY MAX: +" .. Theme.Money(cash)
			elseif result.StarUp then string.format("UPGRADED TO %d★!", result.Stars)
			else "DUPLICATE!",
		TextSize = 30,
		TextColor3 = if result.IsNew then Theme.Colors.Cyan else Config.Stars.Color,
		TextStrokeTransparency = 0,
		Position = UDim2.fromOffset(0, 16),
		Size = UDim2.new(1, 0, 0, 40),
		Parent = box,
	})
	local av = Theme.Avatar(box, result.Id, UDim2.fromOffset(150, 175), result.Mutation)
	av.AnchorPoint = Vector2.new(0.5, 0)
	av.Position = UDim2.new(0.5, 0, 0, 64)
	Theme.Label({
		Text = (if result.Mutation ~= "Normal" then result.Mutation .. " " else "") .. inf.Name,
		TextSize = 32,
		TextWrapped = true,
		TextStrokeTransparency = 0,
		Position = UDim2.fromOffset(10, 246),
		Size = UDim2.new(1, -20, 0, 46),
		Parent = box,
	})
	Theme.Label({
		Text = string.upper(result.Rarity) .. "   " .. Config.StarText(result.Stars),
		TextSize = 22,
		TextColor3 = color,
		TextStrokeTransparency = 0,
		Position = UDim2.fromOffset(0, 294),
		Size = UDim2.new(1, 0, 0, 30),
		Parent = box,
	})
	Theme.Button({
		Text = "NICE!",
		Color = Theme.Colors.Green,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -20),
		Size = UDim2.fromOffset(220, 58),
		TextSize = 26,
		Parent = box,
		Callback = Wheel.Close,
	})
	local order = Theme.RarityOrder(result.Rarity)
	Theme.PlaySound(Sounds.DropKey(order) or "WinRare")
end

----------------------------------------------------------------------
-- Someone new: the cutscene
----------------------------------------------------------------------
-- Builds the cutscene while the wheel is still a blur, so the small hitch is not seen.
local function prepareScene(result: any, spot: number, angle: number)
	local theme = GachaScene.ThemeFor("wheel")
	if not theme or not theme.HostCam then
		return
	end
	local mut = Theme.Mutation(result.Mutation)
	local mutated = mut ~= nil and mut.Name ~= "Normal"
	local stickers = { { Text = "NEW IN INDEX!", Color = GOLD } }
	if mutated then
		table.insert(stickers, { Text = string.format("%s %dx", string.upper(mut.Name), mut.Mult or 1), Color = mut.Color or GOLD })
	end
	local known = {}
	for i, id in fields do
		known[i] = opts.Known[id] == true
	end
	local white: any = nil
	host = {
		Origin = ORIGIN,
		Crate = "wheel",
		Parent = workspace,
		Cam = ORIGIN * theme.HostCam,
		Fov = theme.HostFov,
		Words = WORDS,
		Odds = if #opts.Pool > 1 then string.format("1 IN %d ON THE WHEEL", #opts.Pool) else nil,
		Wheel = { Count = #fields, Index = spot, Angle = angle, Known = known },
		Info = if opts.Test then nil else {
			Stars = result.Stars,
			MaxStars = Config.Stars.Max,
			Stickers = stickers,
			Income = "+" .. Theme.Money(Theme.RecordIncome({ Id = result.Id, Mutation = result.Mutation, Copies = 1 })) .. "/s",
			Mutation = if mutated then mut else nil,
		},
		-- the white flash that hides the change from 2D to 3D fades out here
		OnFrame = function(t: number)
			local fade = math.clamp((t - GachaScene.Times.CHARGE) / 0.45, 0, 1)
			white.BackgroundTransparency = fade
			white.Visible = fade < 1
		end,
	}
	local ok, err = pcall(GachaScene.Prepare, result.Id, host)
	if not ok then
		warn("[TradeUpWheel] cutscene not ready:", err)
		dropHost()
		return
	end
	white = Theme.new("Frame", { Name = "White", BackgroundColor3 = WHITE, Size = UDim2.fromScale(1, 1), ZIndex = 21, Parent = host.Gui })
end

-- false = it can't play right now, the caller shows the card instead
local function playScene(): boolean
	local h = host
	if not h then
		return false
	end
	inScene = true -- GachaScene gives the camera back only if nobody else says "busy"
	local ok, played = pcall(GachaScene.Play, pending.Result.Id, h)
	if not ok or not played then
		inScene = false
		dropHost()
		return false
	end
	host = nil -- it cleans up after itself from now on
	local myRoot, result = root, pending.Result
	root.Visible = false -- so the white wheel does not blink when the scene ends
	task.spawn(function()
		while GachaScene.IsPlaying() do
			RunService.RenderStepped:Wait()
		end
		inScene = false
		if root ~= myRoot then
			return
		end
		if h.Failed then
			root.Visible = true
			shine.BackgroundTransparency = 1
			showResult(result) -- it broke before the end: still tell the player who it is
		else
			Wheel.Close()
		end
	end)
	return true
end

----------------------------------------------------------------------
-- Spin
----------------------------------------------------------------------
-- server answer (nil = refused, the server already told the player why)
function Wheel.Answer(result: any)
	if spinning and not pending then
		pending = { Result = if type(result) == "table" then result else nil }
	end
end

local function paint(i: number?, color: Color3?)
	if i then
		for _, bar in bars[i] do
			bar.BackgroundColor3 = color or shadeOf[i]
		end
	end
end

-- the field under the pointer lights up
local function setHot(i: number?)
	if i ~= hot then
		paint(hot)
		hot = i
		if i then
			paint(i, Theme.RarityColor(opts.Rarity):Lerp(WHITE, 0.25))
		end
	end
end

-- How far (degrees) the pointer is bent by the next peg. Pegs sit on the field edges and move to the right.
local function pegBend(rot: number, step: number): number
	local reach = math.min(PEG, step * 0.3)
	local toTop = (rot + step / 2) % step -- 0 = an edge is exactly at the top, step - x = x degrees before it
	local pushed = toTop - (step - reach)
	return if pushed > 0 then pushed / reach * 30 else 0
end

-- confetti out of the pointer: 36 bits that fly up and fall down, placed by time only
local function confetti(): (number) -> ()
	local bits = {}
	local colors = { GOLD, WHITE, Theme.Colors.Red, Theme.Colors.Cyan, Theme.RarityColor(opts.Rarity) }
	for i = 1, 36 do
		local a = math.rad(math.random(-75, 75))
		local v = math.random(280, 760)
		bits[i] = {
			X = math.sin(a) * v,
			Y = -math.cos(a) * v,
			Turn = math.random(-700, 700),
			Frame = Theme.new("Frame", {
				Name = "Confetti",
				BackgroundColor3 = colors[i % #colors + 1],
				BorderSizePixel = 0,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Size = UDim2.fromOffset(math.random(9, 16), math.random(12, 22)),
				ZIndex = 8,
				Parent = zoomer.Parent,
			}),
		}
	end
	return function(t: number)
		for _, b in bits do
			b.Frame.Position = UDim2.new(0.5, b.X * t, 0.5, TOP + 90 + b.Y * t + 700 * t * t)
			b.Frame.Rotation = b.Turn * t
		end
	end
end

local function zoom(k: number)
	zoomScale.Scale = 1 + 0.75 * k
	zoomer.Position = UDim2.new(0.5, 0, 0.5, TOP + 70 * k)
end

-- before the spin: the wheel drifts slowly and the button breathes
local function idle()
	local myRoot = root
	local time = 0
	stopLoop()
	connection = RunService.RenderStepped:Connect(function(dt: number)
		if root ~= myRoot then
			return
		end
		time += dt
		rotor.Rotation = (rotor.Rotation + 9 * dt) % 360
		spinBtn.Size = UDim2.fromOffset(170 + 8 * math.sin(time * 5), 170 + 8 * math.sin(time * 5))
		for i, bulb in bulbs do
			bulb.BackgroundColor3 = if (i + math.floor(time * 3)) % 2 == 0 then WHITE else Theme.Colors.Orange
		end
	end)
end

function Wheel.Spin()
	if not root or spinning then
		return
	end
	spinning = true
	pending = nil
	spinBtn.Text = "?!"
	Theme.SetButtonColor(spinBtn, Theme.Colors.Orange)
	backBtn.Visible = false
	opts.OnSpin()
	Theme.PlaySound("Whoosh")
	local myRoot = root
	local count = #fields
	local step = 360 / count
	local rot, elapsed, sinceTick = rotor.Rotation, 0, 1
	local lastEdge = math.floor(rot / step + 0.5)
	local plan: any, planTime, spot = nil, 0, 1
	local beat, sinceBeat = 0, 0
	local kick, kickAge = 0, 1 -- the pointer springs back after a peg
	local phase = "fast"
	local won: number? = nil -- seconds since the wheel stopped
	local party: any = nil

	stopLoop()
	connection = RunService.RenderStepped:Connect(function(dt: number)
		if root ~= myRoot then
			return
		end
		dt = math.min(dt, 0.05) -- a hitch must not make the wheel jump
		elapsed += dt
		sinceTick += dt
		kickAge += dt
		local speed = SPEED
		if not plan then
			-- quick start, then full speed until the server answers
			speed = SPEED * math.min(1, elapsed / 0.3)
			rot += speed * dt
			if pending and not pending.Result or not pending and elapsed > TIMEOUT then
				if not pending then
					ctx.Toast("No answer from the server. Try again!", Theme.Colors.Orange)
				end
				Wheel.Close()
				return
			end
			if pending and elapsed >= MIN_TIME then
				local spots = {}
				for i, id in fields do
					if id == pending.Result.Id then
						table.insert(spots, i)
					end
				end
				if #spots == 0 then -- should not happen: result outside of the shown pool
					stopLoop()
					showResult(pending.Result)
					return
				end
				spot = spots[math.random(1, #spots)]
				local dice = math.random()
				local kind = if #opts.Pool < 2 or dice > 0.85 then "plain" elseif dice < 0.5 then "tip" else "stay"
				plan = Wheel.Plan(rot, spot, count, kind, math.random())
				if pending.Result.IsNew then
					prepareScene(pending.Result, spot, plan.To % 360)
				end
			end
		else
			planTime += dt
			local was = phase
			rot, speed, phase = Wheel.At(plan, planTime)
			if phase ~= was then
				if phase == "hold" then
					Theme.PlaySound("StealHold", 0.5, 0.7)
				elseif was == "hold" then
					Theme.PlaySound(if plan.Kind == "tip" then "HeavyHit" else "Notify", 0.6, 0.8)
					kick, kickAge = 30, 0
				end
			end
		end
		rotor.Rotation = rot % 360

		-- edges passing the pointer
		local edge = math.floor(rot / step + 0.5)
		if edge ~= lastEdge then
			lastEdge = edge
			if sinceTick >= 0.045 then
				sinceTick = 0
				Theme.PlaySound("WheelTick", if speed < 200 then 1 else nil, 0.75 + 0.6 * speed / SPEED)
			end
			if phase ~= "end" then
				kick, kickAge = 30, 0
			end
		end
		-- pointer: flutters at full speed, later every single peg bends it and lets it snap back
		local bend = pegBend(rot, step)
		if speed > 260 then
			bend = 20 + 7 * math.sin(elapsed * 90)
		elseif bend == 0 then
			bend = -kick * 0.6 * math.exp(-kickAge * 11) * math.cos(kickAge * 38)
		end
		pivot.Rotation = -bend

		-- the closer to the end, the closer the camera, the darker the rest and the faster the heart
		local tense = if plan then math.clamp((planTime / plan.SlowTime - 0.4) / 0.45, 0, 1) else 0
		tense = tense * tense * (3 - 2 * tense)
		root.BackgroundTransparency = 0.12 * (1 - tense)
		setHot(if tense > 0.05 then Wheel.FieldAt(rot, count) else nil)
		sinceBeat += dt
		beat = math.max(0, beat - dt * 4)
		if tense > 0.3 and not won and sinceBeat > 0.75 - 0.35 * tense then
			sinceBeat, beat = 0, 1
			Theme.PlaySound("Boom", 0.25 + 0.3 * tense, 0.7)
		end
		zoom(tense + beat * 0.03)
		local lap = math.floor(if tense > 0.5 then elapsed * 4 else rot / 15)
		for i, bulb in bulbs do
			bulb.BackgroundColor3 = if won
				then (if (i + math.floor(elapsed * 5)) % 2 == 0 then WHITE else GOLD)
				elseif tense > 0.5 then Theme.Colors.Red:Lerp(WHITE, beat)
				elseif (i - lap) % 3 == 0 then WHITE
				else Theme.Colors.Orange
		end

		if phase == "done" then
			if not won then
				won = 0
				party = confetti()
				Theme.PlaySound("Unlock", 0.8, 1.2)
				if host then
					Theme.PlaySound("BeamCharge", 0.7, 1.1)
				end
			end
			won = (won :: number) + dt
			local w = won :: number
			party(w)
			-- the winning field flashes
			paint(spot, if math.floor(w * 5) % 2 == 0 then WHITE else Theme.RarityColor(opts.Rarity))
			if not host then
				if w > 0.7 then
					stopLoop()
					showResult(pending.Result)
				end
				return
			end
			-- someone new: the wheel shakes itself to pieces in white light
			local k = math.min(1, w / 1.1)
			rotor.Rotation = rot % 360 + math.sin(w * 70) * 1.5 * k
			zoom(1 + 0.35 * k * k)
			shine.BackgroundTransparency = 1 - math.clamp((w - 0.8) / 0.3, 0, 1)
			if k >= 1 then
				stopLoop()
				if not playScene() then
					shine.BackgroundTransparency = 1
					showResult(pending.Result)
				end
			end
		end
	end)
end

----------------------------------------------------------------------
-- Open
----------------------------------------------------------------------
function Wheel.Open(o: OpenOpts)
	if root then
		return
	end
	opts = o
	pending = nil
	spinning = false
	fields = Wheel.Fields(o.Pool)
	-- swallows every click outside of the wheel
	root = Theme.new("TextButton", {
		Name = "TradeUpWheel",
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Color3.fromRGB(8, 5, 18),
		BackgroundTransparency = 0.12,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 45,
		Parent = ctx.Gui,
	})
	local stage = Theme.new("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(1120, 620),
		Parent = root,
	})
	Theme.AutoScale(stage, 1120, 620)
	buildWheel(stage)

	backBtn = Theme.Button({
		Text = "BACK",
		Color = Theme.Colors.Grey,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 20),
		Size = UDim2.fromOffset(150, 54),
		TextSize = 22,
		Parent = stage,
		Callback = Wheel.Close,
	})
	shine = Theme.new("Frame", {
		Name = "Shine",
		BackgroundColor3 = WHITE,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 9,
		Parent = root,
	})
	Theme.PlaySound("Whoosh", nil, 1.3)
	idle()
end

function Wheel.Init(c: any)
	ctx = c
	-- milestone popups, panels and hotkeys wait for the wheel like they wait for a crate scene
	local crateBusy = ctx.IsOpeningCrate
	ctx.IsOpeningCrate = function(): boolean
		return root ~= nil and not inScene or (crateBusy ~= nil and crateBusy() == true)
	end
end

return Wheel
