-- Trade-up wheel of fortune: full-screen popup opened by UI/TradeUp after TRADE UP.
--  * Every field = one influencer of the next rarity from that crate. Known ones show their picture,
--    the rest are a dark silhouette with "?". Small pools repeat so the wheel always has 8+ fields;
--    everyone gets the same number of fields, so the chances on the wheel are the real ones.
--  * SPIN (green, in the middle) sends the trade. The SERVER rolls the result, the wheel only lands on it.
--  * The wheel spins at full speed until the answer arrives, then slows down without a jump.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Sounds = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Sounds"))
local Theme = require(script.Parent.Theme)

local Wheel = {}

export type OpenOpts = {
	Rarity: string, -- rarity of the fields
	Pool: { string }, -- influencer ids
	Known: { [string]: boolean },
	Title: string,
	Lines: { string }, -- what the player gives away
	OnSpin: () -> (),
	OnClose: () -> (),
}

local R = 275 -- wheel radius
local HUB = 104 -- radius of the still middle
local MIN_FIELDS = 8
local BARS = 96 -- the coloured fields are built from thin bars (no image assets)
local SPEED = 900 -- degrees per second at full speed
local MIN_TIME = 0.6 -- full speed at least this long
local TIMEOUT = 8 -- no answer from the server
local GOLD = Color3.fromRGB(255, 205, 60)

local ctx: any
local root: any = nil
local rotor: Frame
local spinBtn: TextButton
local backBtn: TextButton
local bulbs: { Frame } = {}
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

function Wheel.IsOpen(): boolean
	return root ~= nil
end

function Wheel.Close()
	stopLoop()
	spinning = false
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

-- Rotation (degrees) that puts field i (centre at (i-1)*step, clockwise from the top) under the pointer:
-- at least 3 full turns after `from`, `off` = shift inside the field (-0.5..0.5).
function Wheel.TargetRotation(from: number, i: number, count: number, off: number): number
	local step = 360 / count
	local want = -((i - 1) * step + off * step)
	return from + 1080 + (want - from) % 360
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
	local av = Theme.Avatar(chip, id, UDim2.fromOffset(72, 84))
	av.AnchorPoint = Vector2.new(0.5, 0)
	av.Position = UDim2.new(0.5, 0, 0, 0)
	if not known then
		silhouette(av)
		Theme.Label({
			Text = "?",
			TextSize = 48,
			TextStrokeTransparency = 0,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 16),
			Size = UDim2.fromOffset(72, 60),
			ZIndex = 5,
			Parent = chip,
		})
	end
	Theme.Label({
		Text = if known then Config.Influencers[id].Name else "???",
		TextSize = 14,
		TextWrapped = true,
		TextStrokeTransparency = 0,
		TextYAlignment = Enum.TextYAlignment.Top,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 88),
		Size = UDim2.fromOffset(92, 34),
		Parent = chip,
	})
end

local function buildWheel(stage: Frame)
	local base = Theme.new("Frame", {
		Name = "Wheel",
		BackgroundColor3 = Theme.Colors.Dark,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(R * 2, R * 2),
		Parent = stage,
	})
	Theme.Corner(base, R)
	rotor = Theme.new("Frame", { Name = "Rotor", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = base })

	local count = #fields
	local step = 360 / count
	local col = Theme.RarityBg(opts.Rarity)
	local shades = { Theme.Darken(col, 0.75), Theme.Darken(col, 0.5), Theme.Darken(col, 0.62) }
	local perField = math.ceil(BARS / count)
	local width = 2 * math.pi * R / (perField * count) + 1.5
	for i = 1, count do
		local shade = if i == count and count % 2 == 1 then shades[3] else shades[(i - 1) % 2 + 1]
		for b = 1, perField do
			local a = (i - 1) * step - step / 2 + (b - 0.5) * step / perField
			Theme.new("Frame", {
				BackgroundColor3 = shade,
				BorderSizePixel = 0,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = polar(a, (R + HUB) / 2),
				Size = UDim2.fromOffset(width, R - HUB),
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
	local pointer = Theme.new("Frame", {
		Name = "Pointer",
		BackgroundColor3 = Theme.Colors.Red,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, -4),
		Size = UDim2.fromOffset(36, 36),
		Rotation = 45,
		ZIndex = 8,
		Parent = base,
	})
	Theme.Corner(pointer, 6)
	Theme.Stroke(pointer, Theme.Colors.White, 4)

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
-- Spin
----------------------------------------------------------------------
-- server answer (nil = refused, the server already told the player why)
function Wheel.Answer(result: any)
	if spinning and not pending then
		pending = { Result = if type(result) == "table" then result else nil }
	end
end

function Wheel.Spin()
	if not root or spinning then
		return
	end
	spinning = true
	pending = nil
	Theme.SetButtonEnabled(spinBtn, false)
	backBtn.Visible = false
	opts.OnSpin()
	Theme.PlaySound("Whoosh")
	local myRoot = root
	local count = #fields
	local tickStep = 180 / count -- a click on every field edge and every field centre
	local rot, elapsed, sinceTick = 0, 0, 1
	local lastTick = 0
	local slow: any = nil -- { From, To, Time, T }

	stopLoop()
	connection = RunService.RenderStepped:Connect(function(dt: number)
		if root ~= myRoot then
			return
		end
		elapsed += dt
		sinceTick += dt
		local speed = SPEED
		if not slow then
			-- quick start, then full speed until the server answers
			rot += SPEED * math.min(1, elapsed / 0.3) * dt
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
				local to = Wheel.TargetRotation(rot, spots[math.random(1, #spots)], count, (math.random() - 0.5) * 0.7)
				-- quartic ease-out starts with speed 4 * distance / time, so this keeps the current speed
				slow = { From = rot, To = to, Time = 0, T = 4 * (to - rot) / SPEED }
			end
		else
			slow.Time += dt
			local left = 1 - math.min(1, slow.Time / slow.T)
			rot = slow.To - (slow.To - slow.From) * left ^ 4
			speed = SPEED * left ^ 3
		end
		rotor.Rotation = rot % 360

		local t = math.floor(rot / tickStep)
		if t ~= lastTick then
			lastTick = t
			if sinceTick >= 0.045 then
				sinceTick = 0
				Theme.PlaySound("WheelTick", nil, 0.85 + 0.5 * speed / SPEED)
			end
			for i, bulb in bulbs do
				bulb.BackgroundColor3 = if (i + t) % 2 == 0 then Theme.Colors.White else Theme.Colors.Orange
			end
		end

		if slow and slow.Time >= slow.T + 0.5 then -- a short breath on the winning field
			stopLoop()
			showResult(pending.Result)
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

	Theme.Label({
		Text = o.Title,
		TextSize = 28,
		TextWrapped = true,
		TextColor3 = Theme.RarityColor(o.Rarity),
		TextStrokeTransparency = 0,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(0, 60),
		Size = UDim2.fromOffset(240, 76),
		Parent = stage,
	})
	Theme.Label({
		Text = table.concat(o.Lines, "\n\n"),
		TextSize = 18,
		Font = Theme.FontBody,
		TextWrapped = true,
		TextColor3 = Theme.Colors.SubText,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		Position = UDim2.fromOffset(0, 146),
		Size = UDim2.fromOffset(225, 330),
		Parent = stage,
	})
	backBtn = Theme.Button({
		Text = "BACK",
		Color = Theme.Colors.Grey,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 60),
		Size = UDim2.fromOffset(150, 54),
		TextSize = 22,
		Parent = stage,
		Callback = Wheel.Close,
	})
	Theme.PlaySound("Whoosh", nil, 1.3)
end

function Wheel.Init(c: any)
	ctx = c
	-- milestone popups, panels and hotkeys wait for the wheel like they wait for a crate scene
	local crateBusy = ctx.IsOpeningCrate
	ctx.IsOpeningCrate = function(): boolean
		return root ~= nil or (crateBusy ~= nil and crateBusy() == true)
	end
end

return Wheel
