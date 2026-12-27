-- RaceFinish: the short scene when you cross the finish line of a car race (called by UI/Race).
-- * low camera next to the road, the car shoots past -> the camera circles the car while place, time, medal, record and
--   cash fly in one by one -> back behind the car. Any tap, Space or (A) skips it.
-- * The car brakes by itself meanwhile (server attribute CoastUntil, Shared/VehicleDrive) and nobody can touch it.
--   The remote RaceFinishDone gives the car back; the server does it alone after Config.Races.FinishSeconds.
-- Everything on the screen is a function of the time (Finish.Draw), so tools/ui-preview can show any moment.
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Plan = require(Shared:WaitForChild("RacePlan"))
local Theme = require(script.Parent.Theme)
local Juice = require(script.Parent.Juice)

local Finish = {}

local WHITE = Color3.new(1, 1, 1)
local DARK = Color3.fromRGB(12, 14, 26)
local GREEN = Color3.fromRGB(90, 230, 110)
local FLAME = Color3.fromRGB(255, 140, 60)
local STEP, SINK = "RaceFinishStep", "RaceFinish_InputSink"
local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"

-- seconds
local T = {
	SLAM = 0.12, -- the place hits the screen
	CUT = 1.2, -- to the circling camera
	ROW = 1.45, -- first line of the result
	GAP = 0.42, -- between lines
	BACK = 4.6, -- the driver has the car again, the camera flies back
	DONE = 5.1,
	NO_SKIP = 0.35, -- a tap meant for driving doesn't skip
}
Finish.Times = T

local PANEL_W = 400
local ROW_H = 50
local CONFETTI = { Color3.fromRGB(255, 90, 120), Color3.fromRGB(255, 214, 40), Color3.fromRGB(90, 230, 110), Color3.fromRGB(80, 180, 255), Color3.fromRGB(190, 110, 255) }

local ctx: any
local playing = false

type Row = { Label: string, Value: string, Color: Color3, Number: ((k: number) -> string)?, Sound: string, Pitch: number? }
type Info = { Title: string, Sub: string, Color: Color3, Medal: any?, Rows: { Row }, Party: boolean, Big: boolean }

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- 0 -> 1, a bit too far and back
local function pop(x: number): number
	x = math.clamp(x, 0, 1) - 1
	return 1 + 2.7 * x * x * x + 1.7 * x * x
end

----------------------------------------------------------------------
-- What to say
----------------------------------------------------------------------
-- r = RaceResult of RaceService, nextPrize = seconds until this track pays again
function Finish.Describe(r: any, nextPrize: number): Info
	local track = Plan.ById[r.Track]
	local class = Config.Races.Classes[1]
	for _, c in Config.Races.Classes do
		if c.Id == r.Class then
			class = c
		end
	end
	local medal = nil
	for _, m in Config.Races.Medals do
		if m.Id == r.Medal then
			medal = m
		end
	end
	local color = if medal then medal.Color else track.Color
	local better = not r.Old or r.Time < r.Old

	local title, sub, first = "FINISH!", track.Name, false
	if r.Total > 1 then
		first = r.Rank == 1
		title, sub = string.upper(Plan.Ordinal(r.Rank)), ("PLACE OF %d"):format(r.Total)
	elseif medal or r.BoardOf > 1 then
		first = r.Board == 1
		title = string.upper(Plan.Ordinal(r.Board))
		sub = if first then "FASTEST ON THIS SERVER" else "ON THE SERVER BOARD"
	end
	if first then
		color = Config.Races.Medals[1].Color
	end

	local rows: { Row } = {}
	local delta = if r.Old then ("  %s%.2f"):format(if better then "-" else "+", math.abs(r.Time - r.Old)) else ""
	table.insert(rows, {
		Label = "TIME", Value = Plan.Clock(r.Time) .. delta, Color = if better then GREEN else WHITE, Sound = "Announce", Pitch = 1.2,
		Number = function(k: number)
			return Plan.Clock(r.Time * k)
		end,
	})
	if medal then
		table.insert(rows, { Label = medal.Emoji .. " MEDAL", Value = string.upper(medal.Id) .. "!", Color = medal.Color, Sound = "HeavyHit" })
	else
		local need = Plan.Medals(r.Track, r.Class).Bronze - r.Cut
		table.insert(rows, { Label = "🥉 BRONZE", Value = "NEEDS " .. Plan.Clock(need), Color = WHITE, Sound = "Whoosh" })
	end
	if r.Record then
		table.insert(rows, { Label = "👑 " .. string.upper(class.Name), Value = "SERVER RECORD!", Color = Theme.Colors.Yellow, Sound = "WinEpic" })
	elseif better then
		table.insert(rows, { Label = "⭐ YOU", Value = "NEW BEST!", Color = GREEN, Sound = "WinRare" })
	end
	if r.Cash > 0 then
		table.insert(rows, {
			Label = if r.Win then "💵 WINNER +50%" else "💵 PRIZE", Value = ("+$%s"):format(Config.FormatNumber(r.Cash)), Color = Theme.Colors.Cash, Sound = "Cash",
			Number = function(k: number)
				return ("+$%s"):format(Config.FormatNumber(math.floor(r.Cash * k)))
			end,
		})
	else
		table.insert(rows, { Label = "💵 NEXT PRIZE", Value = "IN " .. Theme.Time(math.max(1, math.ceil(nextPrize))), Color = WHITE, Sound = "Whoosh" })
	end
	-- the next medal
	if medal and medal.Id ~= "Gold" then
		local above = Config.Races.Medals[(table.find(Config.Races.Medals, medal) :: number) - 1]
		table.insert(rows, { Label = above.Emoji .. " NEXT", Value = Plan.Clock(Plan.Medals(r.Track, r.Class)[above.Id] - r.Cut), Color = WHITE, Sound = "Whoosh" })
	end
	if r.Cut >= 0.3 then
		table.insert(rows, { Label = "🔥 NITRO", Value = ("MEDALS -%.1f S"):format(r.Cut), Color = FLAME, Sound = "Whoosh" })
	end
	return { Title = title, Sub = sub, Color = color, Medal = medal, Rows = rows, Party = medal ~= nil or first or r.Record, Big = first or r.Medal == "Gold" }
end

----------------------------------------------------------------------
-- Screen
----------------------------------------------------------------------
function Finish.Build(parent: Instance, info: Info): any
	local gui = Theme.new("ScreenGui", { Name = "RaceFinishGui", IgnoreGuiInset = true, ResetOnSpawn = false, DisplayOrder = 40, ZIndexBehavior = Enum.ZIndexBehavior.Sibling })
	local ui: any = { Gui = gui, Info = info, Rows = {}, Confetti = {}, Lines = {}, Rays = {} }
	-- a tap anywhere skips
	ui.Tap = Theme.new("TextButton", { Name = "Tap", Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 1, Parent = gui })
	ui.Top = Theme.new("Frame", { Name = "BarTop", BackgroundColor3 = Color3.new(), BorderSizePixel = 0, ZIndex = 12, Parent = gui })
	ui.Bottom = Theme.new("Frame", { Name = "BarBottom", BackgroundColor3 = Color3.new(), BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), ZIndex = 12, Parent = gui })
	ui.Hint = Theme.Label({ Name = "Hint", Text = if Theme.IsTouch() then "TAP TO SKIP" else "SPACE TO SKIP", TextSize = 16, TextTransparency = 0.3, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 28, 0.5, 0), Size = UDim2.new(0, 320, 0, 30), TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 13, Parent = ui.Bottom })

	-- speed lines from the edges to the middle, only in the first shot
	for i = 1, 14 do
		local a = i / 14 * math.pi * 2 + 0.2
		ui.Lines[i] = { Angle = a, Frame = Theme.new("Frame", {
			Name = "SpeedLine", BackgroundColor3 = WHITE, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5),
			Rotation = math.deg(a), ZIndex = 2, Parent = gui,
		}) }
	end

	-- the place: in the middle first, later the head of the result
	ui.Head = Theme.new("Frame", { Name = "Head", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(PANEL_W, 150), ZIndex = 8, Parent = gui })
	ui.HeadScale = Theme.new("UIScale", { Parent = ui.Head })
	for i = 1, 6 do
		ui.Rays[i] = Theme.new("Frame", {
			Name = "Ray", BackgroundColor3 = info.Color, BorderSizePixel = 0, BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.45), Size = UDim2.fromOffset(430, 16), ZIndex = 8, Parent = ui.Head,
		})
		Theme.new("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(1, 1) }), Parent = ui.Rays[i] })
	end
	ui.Title = Theme.Label({ Name = "Place", Text = info.Title, Font = Theme.FontTitle, TextSize = 112, TextWrapped = false, TextColor3 = info.Color, Position = UDim2.fromOffset(0, 0), Size = UDim2.new(1, 0, 0, 112), ZIndex = 10, Parent = ui.Head })
	Theme.Outline(ui.Title, 6)
	ui.Sub = Theme.Label({ Name = "Sub", Text = info.Sub, Font = Theme.FontTitle, TextSize = 26, TextWrapped = false, Position = UDim2.fromOffset(0, 112), Size = UDim2.new(1, 0, 0, 30), ZIndex = 10, Parent = ui.Head })
	Theme.Outline(ui.Sub, 3)

	-- the lines of the result
	ui.Height = 150 + #info.Rows * (ROW_H + 6)
	ui.Panel = Theme.new("Frame", { Name = "Result", BackgroundTransparency = 1, Size = UDim2.fromOffset(PANEL_W, ui.Height), ZIndex = 9, Parent = gui })
	ui.PanelScale = Theme.new("UIScale", { Parent = ui.Panel })
	for i, row in info.Rows do
		local f = Theme.new("Frame", { Name = "Row" .. i, BackgroundColor3 = DARK, BackgroundTransparency = 0.12, Size = UDim2.new(1, 0, 0, ROW_H), Visible = false, ZIndex = 6, Parent = ui.Panel })
		Theme.Corner(f, 12)
		local stroke = Theme.Stroke(f, row.Color, 3, 0)
		Theme.Label({ Name = "Label", Text = row.Label, TextSize = 19, TextWrapped = false, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(16, 0), Size = UDim2.new(0.45, 0, 1, 0), ZIndex = 7, Parent = f })
		local value = Theme.Label({ Name = "Value", Text = row.Value, Font = Theme.FontTitle, TextSize = 27, TextWrapped = false, TextColor3 = row.Color, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0, 2), Size = UDim2.new(0.62, 0, 1, 0), ZIndex = 7, Parent = f })
		Theme.Outline(value, 2)
		ui.Rows[i] = { Frame = f, Value = value, Stroke = stroke, Scale = Theme.new("UIScale", { Parent = f }) }
	end

	if info.Party then
		local quality = Juice.GetQuality()
		for i = 1, if quality >= 2 then 44 elseif quality == 1 then 16 else 0 do
			ui.Confetti[i] = Theme.new("Frame", { Name = "Confetti", BackgroundColor3 = CONFETTI[i % #CONFETTI + 1], BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(9 + i % 4 * 2, 14 + i % 3 * 3), Visible = false, ZIndex = 5, Parent = gui })
		end
	end
	ui.Flash = Theme.new("Frame", { Name = "Flash", BackgroundColor3 = WHITE, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 20, Parent = gui })
	gui.Parent = parent
	return ui
end

-- everything on the screen at time t
function Finish.Draw(ui: any, t: number, vp: Vector2)
	local info: Info = ui.Info
	local calm = Juice.GetQuality() == 0
	local out = smooth((t - T.BACK) / (T.DONE - T.BACK)) -- 1 = everything has left the screen
	local fit = math.min(vp.X / 1000, vp.Y / 640) -- 1 on a tablet

	ui.Flash.BackgroundTransparency = if calm then 1 else 1 - 0.55 * math.max(0, 1 - t / 0.35)
	local bar = 0.085 * smooth(t / 0.25) * (1 - out)
	ui.Top.Size, ui.Bottom.Size = UDim2.fromScale(1, bar), UDim2.fromScale(1, bar)
	ui.Hint.TextSize = math.clamp(vp.Y / 45, 16, 28)
	ui.Hint.Visible = t > T.NO_SKIP and t < T.BACK

	for i, l in ui.Lines do
		local on = t < T.CUT and not calm
		l.Frame.Visible = on
		if on then
			local k = (t * 2.6 + i * 0.37) % 1 -- 1 = at the edge
			local far = Vector2.new(math.cos(l.Angle) * vp.X, math.sin(l.Angle) * vp.Y) * (0.36 + 0.24 * k)
			l.Frame.Position = UDim2.new(0.5, far.X, 0.5, far.Y)
			l.Frame.Rotation = math.deg(math.atan2(far.Y, far.X))
			l.Frame.Size = UDim2.fromOffset(vp.X * (0.08 + 0.14 * k), 3)
			l.Frame.BackgroundTransparency = 0.45 + 0.5 * math.abs(k - 0.5)
		end
	end

	-- the panel stands on the right, the circling car on the left
	local scale = math.min(fit * 1.05, vp.X * 0.46 / PANEL_W, vp.Y * 0.8 / ui.Height)
	local panelX = vp.X * 0.96 - PANEL_W * scale / 2 + out * vp.X * 0.55
	local top = (vp.Y - ui.Height * scale) / 2
	ui.PanelScale.Scale = scale
	ui.Panel.Position = UDim2.fromOffset(panelX - PANEL_W * scale / 2, top)

	-- the place slams into the middle, then becomes the head of the panel
	local hit = math.clamp((t - T.SLAM) / 0.2, 0, 1)
	local move = smooth((t - T.CUT) / 0.25)
	ui.Head.Visible = t >= T.SLAM
	local big = fit * 1.9 * (1 + 2.2 * (1 - hit) ^ 2)
	ui.HeadScale.Scale = big + (scale - big) * move
	local shake = if calm then 0 else 14 * fit * math.max(0, 1 - (t - T.SLAM - 0.2) / 0.3) * (if hit >= 1 then 1 else 0)
	local mid = Vector2.new(vp.X / 2 + math.sin(t * 95) * shake, vp.Y * 0.45 + math.cos(t * 83) * shake)
	local at = mid:Lerp(Vector2.new(panelX, top + 72 * scale), move)
	ui.Head.Position = UDim2.fromOffset(at.X, at.Y)
	ui.Title.TextTransparency = 1 - hit
	ui.Sub.TextTransparency = 1 - math.clamp((t - 0.4) / 0.15, 0, 1)
	for i, ray in ui.Rays do
		ray.Rotation = i * 30 + t * 40
		ray.BackgroundTransparency = if info.Big then 1 - 0.45 * hit else 1
	end

	for i, r in ui.Rows do
		local k = (t - T.ROW - (i - 1) * T.GAP) / 0.24
		r.Frame.Visible = k > 0
		if k > 0 then
			r.Frame.Position = UDim2.fromOffset((1 - pop(k)) * 260, 150 + (i - 1) * (ROW_H + 6))
			r.Scale.Scale = 1 + 0.07 * math.max(0, 1 - math.abs(k - 1.4) / 0.6)
			r.Stroke.Thickness = 3 + 3 * math.max(0, 1 - math.max(0, k - 1) / 1.5)
			local row = info.Rows[i]
			local count = math.clamp((k - 0.3) / 2, 0, 1)
			r.Value.Text = if row.Number and count < 1 then row.Number(1 - (1 - count) ^ 2) else row.Value
		end
	end

	for i, c in ui.Confetti do
		local age = t - T.SLAM - 0.1 - i % 9 * 0.05
		c.Visible = age > 0 and out < 1
		if age > 0 then
			-- two cannons in the lower corners
			local side = if i % 2 == 0 then 1 else -1
			local vx, vy = 0.22 + (i * 37 % 50) / 100, 1.05 + (i * 53 % 60) / 100
			local x = 0.5 - side * 0.52 + side * vx * (1 - math.exp(-age * 1.6))
			local y = 1.02 - vy * (1 - math.exp(-age * 2.2)) + 0.13 * age * age
			c.Position = UDim2.new(x, math.sin(age * 5 + i) * 10, y, 0)
			c.Rotation = age * (120 + i * 17 % 200) * side
		end
	end
end

----------------------------------------------------------------------
-- Camera
----------------------------------------------------------------------
-- line = car position and heading at the finish, side = 1 / -1, long = length of the car
function Finish.Camera(t: number, line: CFrame, car: CFrame, side: number, long: number): (CFrame, number)
	if t < T.CUT then
		local eye = (line * CFrame.new(side * 9, 0.4, -40)).Position
		return CFrame.lookAt(eye, car.Position + Vector3.new(0, 1.5, 0)), 66 - 16 * smooth(t / T.CUT)
	end
	local k = (t - T.CUT) / (T.BACK - T.CUT)
	local a = math.rad(48 - 82 * k) * side
	local r = math.clamp(long * 1.1 + 9, 17, 38) - 2 * k
	local flat = CFrame.lookAt(car.Position, car.Position + Vector3.new(car.LookVector.X, 0, car.LookVector.Z))
	local eye = (flat * CFrame.new(math.sin(a) * r, 2.2 + 2.2 * k, -math.cos(a) * r)).Position
	local cf = CFrame.lookAt(eye, car.Position + Vector3.new(0, 1.6, 0))
	-- the car goes to the left half, the result stands on the right
	return cf * CFrame.Angles(0, -math.rad(15), 0), 56
end

function Finish.Chase(car: CFrame, long: number): CFrame
	local flat = CFrame.lookAt(car.Position, car.Position + Vector3.new(car.LookVector.X, 0, car.LookVector.Z))
	return CFrame.lookAt((flat * CFrame.new(0, 8, long * 0.5 + 16)).Position, car.Position + Vector3.new(0, 3, 0))
end

----------------------------------------------------------------------
-- The scene
----------------------------------------------------------------------
local function setControls(on: boolean)
	pcall(function()
		local module = Players.LocalPlayer.PlayerScripts:FindFirstChild("PlayerModule")
		local controls = module and (require(module) :: any):GetControls()
		if controls then
			if on then
				controls:Enable()
			else
				controls:Disable()
			end
		end
	end)
end

local function sparks(line: CFrame, color: Color3): Instance?
	local n = ({ [0] = 0, [1] = 14, [2] = 40 })[Juice.GetQuality()]
	if n == 0 then
		return nil
	end
	local folder = Instance.new("Folder")
	folder.Name = "RaceFinishFX"
	for _, sx in { -1, 1 } do
		local p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery, p.Transparency = true, false, false, false, 1
		p.Size = Vector3.one
		p.CFrame = line * CFrame.new(sx * 15, -1, -6)
		local e = Instance.new("ParticleEmitter")
		e.Texture = SPARKLE
		e.Color = ColorSequence.new(color, WHITE)
		e.LightEmission = 1
		e.Size = NumberSequence.new(1.6, 0)
		e.Speed = NumberRange.new(28, 48)
		e.SpreadAngle = Vector2.new(16, 16)
		e.Acceleration = Vector3.new(0, -45, 0)
		e.Lifetime = NumberRange.new(0.8, 1.5)
		e.Rate = 0
		e.Parent = p
		p.Parent = folder
		folder.Parent = Workspace
		e:Emit(n)
	end
	return folder
end

function Finish.IsPlaying(): boolean
	return playing
end

-- false = another scene has the camera: the caller shows the result in another way
function Finish.Play(result: any, model: Model, nextPrize: number): boolean
	local cam = Workspace.CurrentCamera
	local chassis = model:FindFirstChild("Chassis")
	if playing or not cam or not chassis or not chassis:IsA("BasePart") or (ctx.IsOpeningCrate and ctx.IsOpeningCrate()) or cam.CameraType == Enum.CameraType.Scriptable then
		return false
	end
	local player = Players.LocalPlayer
	local playerGui = player:FindFirstChildOfClass("PlayerGui") :: PlayerGui
	ctx.CloseAll()
	playing = true
	local undo: { () -> () } = {}
	local ended = false
	local function finish()
		if ended then
			return
		end
		ended = true
		for i = #undo, 1, -1 do
			local ok, err = pcall(undo[i])
			if not ok then
				warn("[RaceFinish] cleanup: " .. tostring(err))
			end
		end
		playing = false
	end

	local ok, err = pcall(function()
		local info = Finish.Describe(result, nextPrize)
		local hidden: { ScreenGui } = {}
		for _, g in playerGui:GetChildren() do
			if g:IsA("ScreenGui") and g.Enabled then
				table.insert(hidden, g)
			end
		end
		table.insert(undo, function()
			for _, g in hidden do
				g.Enabled = true
			end
		end)
		local ui = Finish.Build(playerGui, info)
		table.insert(undo, function()
			ui.Gui:Destroy()
		end)

		local oldType, oldFov = cam.CameraType, cam.FieldOfView
		table.insert(undo, function()
			local c = Workspace.CurrentCamera
			if c then
				c.CameraType, c.FieldOfView = oldType, oldFov
			end
		end)

		-- a thumbstick must not stay pressed under the scene; on a keyboard a held key simply goes on afterwards
		local touch = Theme.IsTouch()
		local free = false
		local function giveCarBack()
			if free then
				return
			end
			free = true
			if touch then
				setControls(true)
			end
			model:SetAttribute("CoastUntil", nil) -- at once here, the server follows
			ctx.Fire("RaceFinishDone")
		end
		if touch then
			setControls(false)
		end
		table.insert(undo, giveCarBack)

		local here = chassis.CFrame
		local look = Vector3.new(here.LookVector.X, 0, here.LookVector.Z)
		local line = CFrame.lookAt(here.Position, here.Position + (if look.Magnitude > 0.1 then look else Vector3.zAxis))
		local long = math.max(chassis.Size.Z, model:GetExtentsSize().Magnitude * 0.7)
		local fx = if info.Party then sparks(line, info.Color) else nil
		table.insert(undo, function()
			if fx then
				fx:Destroy()
			end
		end)

		-- the camera never sits in or behind something
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { model, player.Character :: any }
		local function clear(cf: CFrame, target: Vector3): CFrame
			local d = cf.Position - target
			local hit = Workspace:Raycast(target, d, params)
			return if hit then cf.Rotation + (target + d.Unit * math.max(4, hit.Distance - 1)) else cf
		end
		local side = 1
		local eye = Finish.Camera(0, line, line, 1, long)
		if Workspace:Raycast(line.Position + Vector3.new(0, 1.5, 0), eye.Position - line.Position, params) then
			side = -1
		end

		local cues: { { any } } = { { 0, "Whoosh", 1, 0.8 }, { T.SLAM, "Boom", 0.9, 1.3 }, { T.SLAM + 0.1, if info.Big then "WinLegendary" elseif info.Party then "WinEpic" else "Unlock", 0.8, 1 }, { T.CUT, "Whoosh", 0.9, 1.2 } }
		for i, row in info.Rows do
			local at = T.ROW + (i - 1) * T.GAP
			table.insert(cues, { at + 0.1, row.Sound, 0.7, row.Pitch or 1 })
		end
		table.insert(cues, { T.BACK, "Whoosh", 0.7, 0.9 })
		local cue = 1

		local t = 0
		local function skip()
			if t > T.NO_SKIP and t < T.BACK then
				t = T.BACK
				cue = #cues
			end
		end
		ui.Tap.Activated:Connect(skip)
		ContextActionService:BindActionAtPriority(SINK, function(_: string, state: Enum.UserInputState)
			if state == Enum.UserInputState.Begin then
				skip()
			end
			return if t < T.BACK then Enum.ContextActionResult.Sink else Enum.ContextActionResult.Pass
		end, false, Enum.ContextActionPriority.High.Value + 60, Enum.KeyCode.Space, Enum.KeyCode.Return, Enum.KeyCode.ButtonA)
		table.insert(undo, function()
			ContextActionService:UnbindAction(SINK)
		end)
		local died = player.CharacterRemoving:Connect(finish)
		table.insert(undo, function()
			died:Disconnect()
		end)

		local last: CFrame? = nil
		RunService:BindToRenderStep(STEP, Enum.RenderPriority.Camera.Value + 5, function(dt: number)
			local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			local c = Workspace.CurrentCamera
			if not c or not chassis.Parent or not hum or hum.SeatPart == nil then
				finish()
				return
			end
			t += math.min(dt, 0.1)
			if t >= T.DONE then
				finish()
				return
			end
			while cues[cue] and cues[cue][1] <= t do
				local s = cues[cue]
				cue += 1
				Theme.PlaySound(s[2], s[3], s[4])
			end
			for _, g in hidden do -- some of them switch themselves on again
				g.Enabled = false
			end
			local done, problem = pcall(function()
				local car = chassis.CFrame
				if t < T.BACK then
					local cf, fov = Finish.Camera(t, line, car, side, long)
					last = clear(cf, car.Position + Vector3.new(0, 2, 0))
					c.FieldOfView = fov
				else
					giveCarBack()
					local k = smooth((t - T.BACK) / (T.DONE - T.BACK))
					local chase = clear(Finish.Chase(car, long), car.Position + Vector3.new(0, 3, 0))
					c.FieldOfView = 56 + (oldFov - 56) * k
					c.CameraType = Enum.CameraType.Scriptable
					c.CFrame = (last or chase):Lerp(chase, k)
					Finish.Draw(ui, t, c.ViewportSize)
					return
				end
				c.CameraType = Enum.CameraType.Scriptable
				c.CFrame = last :: CFrame
				Finish.Draw(ui, t, c.ViewportSize)
			end)
			if not done then
				warn("[RaceFinish] " .. tostring(problem))
				finish()
			end
		end)
		table.insert(undo, function()
			RunService:UnbindFromRenderStep(STEP)
		end)
	end)
	if not ok then
		warn("[RaceFinish] could not start: " .. tostring(err))
		finish()
		return false
	end
	return true
end

function Finish.Init(c: any)
	ctx = c
	-- panels, pop-ups, messages and other scenes wait for this one like they wait for a crate scene
	local otherBusy = ctx.IsOpeningCrate
	ctx.IsOpeningCrate = function(): boolean
		return playing or (otherBusy ~= nil and otherBusy() == true)
	end
end

return Finish
