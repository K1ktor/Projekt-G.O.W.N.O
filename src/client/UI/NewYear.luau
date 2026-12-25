-- NewYear: the countdown and the big show over the hub (dates, places, shots: Shared/NewYear, server: NewYearService).
-- * a pill from 10 minutes before a midnight, a card in the last minute, big numbers for the last ten seconds
-- * evening falls just before it, morning comes after it. Only on this client and only near the hub; every other effect
--   that owns the light (cutscene, server moment) goes first, this one waits and always puts the day back
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Plan = require(Shared:WaitForChild("NewYear"))
local FireworkSky = require(script.Parent.FireworkSky)
local MiniGameHud = require(script.Parent.MiniGameHud)
local SceneLight = require(script.Parent.SceneLight)
local Theme = require(script.Parent.Theme)

local NewYear = {}

local GOLD = Color3.fromRGB(255, 214, 60)
local DUSK, DAWN = 9, 7 -- s
local NIGHT = { Brightness = 0.6, Ambient = Color3.fromRGB(84, 84, 122), OutdoorAmbient = Color3.fromRGB(96, 98, 146) }
local MOMENT_BACK = 5 -- s a server moment needs to put the light back

local ctx: any
local chip: any
local card: any
local number: TextLabel
local pop: UIScale
local moment: { At: number, Year: number, Place: string }? = nil
local shown = 0
local cheered = false
local day: any = nil -- the map's own light while it is night
local momentAt = -math.huge

local function nearHub(): boolean
	local camera = workspace.CurrentCamera
	return camera ~= nil and (camera.CFrame.Position - Plan.Center).Magnitude < Plan.Seen
end

----------------------------------------------------------------------
-- Night
----------------------------------------------------------------------
-- 0 = day, 1 = night; second value: the clock of the sky (goes on into the next morning)
local function darkness(m: any, now: number): (number, number)
	local start = math.max(m.At - DUSK, m.Seen)
	local before = math.max(1, m.At - start)
	if now < m.At then
		local k = math.clamp((now - start) / before, 0, 1)
		return k, 14.5 + 9.5 * k
	end
	local k = math.clamp((now - m.At - Plan.Seconds + DAWN) / DAWN, 0, 1)
	return 1 - k, 24 + 14.5 * k
end

-- every frame from the first evening light until the day is back
local function light()
	local now = Theme.Now()
	if Lighting:FindFirstChild("ServerMomentCC") then
		momentAt = os.clock()
	end
	if SceneLight.IsActive() or os.clock() - momentAt < MOMENT_BACK then
		return
	end
	local k, clock = 0, 14.5
	if moment and nearHub() then
		k, clock = darkness(moment, now)
	end
	FireworkSky.Night = k
	if k <= 0 then
		if day then
			for name, value in day do
				(Lighting :: any)[name] = value
			end
			day = nil
		end
		if not moment then
			RunService:UnbindFromRenderStep("NewYearLight")
		end
		return
	end
	if not day then
		day = { ClockTime = Lighting.ClockTime, Brightness = Lighting.Brightness, Ambient = Lighting.Ambient, OutdoorAmbient = Lighting.OutdoorAmbient }
	end
	Lighting.ClockTime = clock % 24
	Lighting.Brightness = day.Brightness + (NIGHT.Brightness - day.Brightness) * k
	Lighting.Ambient = day.Ambient:Lerp(NIGHT.Ambient, k)
	Lighting.OutdoorAmbient = day.OutdoorAmbient:Lerp(NIGHT.OutdoorAmbient, k)
end

----------------------------------------------------------------------
-- Countdown
----------------------------------------------------------------------
local function schedule(m: any)
	for _, shot in Plan.Show(m.Year) do
		local at = m.At + shot.T
		if at > Theme.Now() - 0.2 then
			-- from the ground of the hub, a bit closer to the middle
			local from = Vector3.new(shot.At.X * 0.8, 2, shot.At.Z)
			FireworkSky.Add({ At = at, From = from, To = shot.At, Shape = shot.Shape, Color = shot.Color, R = shot.R, Text = shot.Text, Extra = shot.Extra, Show = true })
		end
	end
end

local function clock(seconds: number): string
	return ("%d:%02d"):format(seconds // 60, seconds % 60)
end

local function refresh()
	local m = moment
	local left = if m then m.At - Theme.Now() else -math.huge
	local up = math.ceil(left)
	local calm = m ~= nil and not ctx.IsNewcomer()
	chip.Set(if calm and up > Plan.Call then ("🎆 New Year in %s: %s"):format((m :: any).Place, clock(up)) else nil)
	if m and calm and up > 10 and up <= Plan.Call then
		card.Show({ Title = "🎆 MIDNIGHT IN " .. clock(up), Text = ("New Year in %s. Look up over the hub!"):format(m.Place), Color = GOLD, Left = left / Plan.Call })
	else
		card.Hide()
	end
	local scene = ctx.IsOpeningCrate ~= nil and ctx.IsOpeningCrate()
	local digit = if m and up >= 1 and up <= 10 and not scene then up else 0
	number.Visible = digit > 0
	if digit ~= shown then
		shown = digit
		if digit > 0 then
			number.Text = tostring(digit)
			pop.Scale = 1.5
			Theme.Tween(pop, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
			Theme.PlaySound("Tick", 0.8, 1 + (10 - digit) * 0.05)
		end
	end
	if m and left <= 0 and not cheered then
		cheered = true
		if left > -5 then
			ctx.Juice.Banner(("🎆 HAPPY NEW YEAR %d! 🎆"):format(m.Year), "Greetings from " .. m.Place, GOLD, true, "TitleUnlock")
		end
	end
end

local function onChange()
	FireworkSky.Drop()
	local at = workspace:GetAttribute("NewYearAt")
	if type(at) ~= "number" then
		moment = nil
		refresh()
		return
	end
	local m: any = { At = at, Year = workspace:GetAttribute("NewYearYear") or 0, Place = workspace:GetAttribute("NewYearPlace") or "", Seen = Theme.Now() }
	moment, cheered = m, false
	RunService:UnbindFromRenderStep("NewYearLight")
	RunService:BindToRenderStep("NewYearLight", Enum.RenderPriority.Last.Value - 1, light)
	task.spawn(function()
		-- the show is put into the sky late, so it goes by where the camera is then
		task.wait(math.max(0, m.At - 2 - Theme.Now()))
		if moment == m then
			schedule(m)
		end
	end)
	task.spawn(function()
		while moment == m do
			refresh()
			task.wait(0.1)
		end
	end)
end

function NewYear.Init(c: any)
	ctx = c
	chip = MiniGameHud.Chip(ctx, "NewYearChip", GOLD, 4, function()
		ctx.Toast("🎆 The show is in the sky over the hub. Bring your own fireworks!", GOLD)
	end)
	card = MiniGameHud.Card(ctx, "NewYearCard")
	-- a holder for the screen size, the label's own scale is the pop; under the goals bar on a phone
	local holder = Theme.new("Frame", { Name = "NewYearCount", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.43), Size = UDim2.fromOffset(300, 140), ZIndex = 6, Parent = ctx.Gui })
	Theme.CustomScale(holder, function(sc, vp)
		sc.Scale = math.clamp(vp.Y / 520, 0.75, 2.2)
	end)
	number = Theme.Label({
		Name = "NewYearNumber", Text = "", Font = Theme.FontTitle, TextSize = 100, TextColor3 = GOLD, TextWrapped = false,
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), Visible = false, ZIndex = 6,
		Parent = holder,
	})
	Theme.Outline(number, 5)
	pop = Theme.new("UIScale", { Name = "Pop", Parent = number })
	workspace:GetAttributeChangedSignal("NewYearAt"):Connect(onChange)
	if workspace:GetAttribute("NewYearAt") then
		onChange()
	end
end

return NewYear
