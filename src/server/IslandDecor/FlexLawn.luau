-- FlexLawn: models of the Flex Lawn (FlexService, numbers in Shared/FlexPlan). cf = Plan.LawnCFrame.
-- Everything here can stand 8 times on one server: keep the part counts low (tests/flex_test has the limits).
local Kit = require(script.Parent.DecorKit)
local Plan = require(game:GetService("ReplicatedStorage").Shared.FlexPlan)

local FlexLawn = {}

local GOLD, DEEP, DARK, WHITE, RED = "#FFC83D", "#D9931A", "#161A26", "#F4F6FF", "#D92B4B"
local CYAN, PINK, GREEN, VIOLET = "#37D6FF", "#FF5AA8", "#3BE07A", "#8A4DFF"

-- pedestal width, pedestal height, statue height, colours of base / trim
FlexLawn.Statues = {
	{ W = 9, H = 4, Tall = 13, Base = DARK, Trim = GOLD, Word = "GOLD LEGEND" },
	{ W = 13, H = 7, Tall = 20, Base = "#DDF3FF", Trim = CYAN, Word = "DIAMOND LEGEND" },
	{ W = 18, H = 10, Tall = 32, Base = "#1B1038", Trim = VIOLET, Word = "GALAXY LEGEND" },
}

function FlexLawn.Lawn(cf: CFrame, owner: string): any
	local b = Kit.new("FlexLawn", cf, true)
	local w, d, mid = Plan.Outer - Plan.Inner, Plan.HalfZ * 2, (Plan.Outer + Plan.Inner) / 2
	for _, sx in { -1, 1 } do
		local slab = b:B(sx * mid, Plan.Top / 2, 0, w, Plan.Top, d, "#2A2440", "Marble")
		slab.CanCollide, slab.CanQuery, slab.CastShadow = true, true, false
		b:B(sx * mid, Plan.Top + 0.03, -10.3, w - 1, 0.1, 5.4, RED, "Fabric").CastShadow = false
		b:B(sx * mid, Plan.Top, -d / 2, w, 0.4, 0.5, GOLD, "Neon")
		b:B(sx * Plan.Inner, Plan.Top, 0, 0.5, 0.4, d, GOLD, "Neon")
		b:B(sx * Plan.Outer, Plan.Top, 0, 0.5, 0.4, d, GOLD, "Neon")
		b:B(Plan.MoonX + sx * 9, 5, 12, 0.8, 8, 0.8, GOLD, "Metal")
	end
	b:T(Plan.MoonX, 11.4, 12, 22, 5, `{string.upper(owner)}'S\nFLEX LAWN`, GOLD, DARK)
	return b
end

-- price stand; its Panel (labels Title and Price) carries the prompt
function FlexLawn.Stand(cf: CFrame, x: number, z: number, color: string): any
	local b = Kit.new("FlexStand", cf * CFrame.new(x, Plan.Top, z), true)
	b:B(0, 1.6, 0, 1.6, 3.2, 1.6, DARK, "Metal")
	b:B(0, 0.2, 0, 3, 0.4, 3, color, "Neon")
	local panel = b:T(0, 4.6, 0, 7.4, 3.4, "", WHITE, DARK)
	panel.Name = "Panel"
	local sg = panel:FindFirstChildOfClass("SurfaceGui")
	sg.PixelsPerStud = 40
	sg.MaxDistance = 90
	local title = sg:FindFirstChildOfClass("TextLabel")
	title.Name = "Title"
	title.Size = UDim2.fromScale(1, 0.55)
	local price = title:Clone()
	price.Name = "Price"
	price.Position = UDim2.fromScale(0, 0.55)
	price.Size = UDim2.fromScale(1, 0.45)
	price.TextColor3 = Color3.fromHex(GREEN)
	price.Parent = sg
	b:B(0, 6.5, 0, 7.8, 0.4, 0.7, color, "Neon")
	return b
end

-- part StatueSpot = the statue's feet
function FlexLawn.Pedestal(cf: CFrame, level: number, owner: string): any
	local s = FlexLawn.Statues[level]
	local b = Kit.new("FlexStatue", cf * CFrame.new(Plan.StatueX, Plan.Top, 0), true)
	b:B(0, 0.5, 0, s.W + 3, 1, s.W + 3, s.Trim, "Metal")
	b:B(0, s.H / 2 + 0.5, 0, s.W, s.H, s.W, s.Base, if level == 2 then "Glass" else "Marble")
	b:B(0, s.H + 0.8, 0, s.W + 1.4, 0.8, s.W + 1.4, s.Trim, "Metal")
	b:B(0, s.H + 1.3, 0, s.W + 0.6, 0.2, s.W + 0.6, s.Trim, "Neon")
	b:T(0, s.H * 0.68 + 0.5, -s.W / 2 - 0.2, s.W - 1, s.H * 0.34, string.upper(owner), GOLD, DARK)
	b:T(0, s.H * 0.3 + 0.5, -s.W / 2 - 0.2, s.W - 1, s.H * 0.26, s.Word, WHITE, DARK)
	for i = 1, if level == 3 then 6 else 0 do -- stars around the colossus
		local a = i / 6 * math.pi * 2
		b:S(math.cos(a) * 11, 14 + (i % 3) * 8, math.sin(a) * 11, 1.6 + i % 2, if i % 2 == 0 then PINK else CYAN, "Neon")
	end
	local spot = b:B(0, s.H + 1.4, 0, 1, 0.2, 1, GOLD)
	spot.Name, spot.Transparency = "StatueSpot", 1
	return b
end

-- parts Jet (emitters) and Coin (turned by FlexLawn.client)
function FlexLawn.Fountain(cf: CFrame): any
	local b = Kit.new("FlexFountain", cf * CFrame.new(Plan.FountainX, Plan.Top, 0), true)
	b:C(0, 0.4, 0, 0.8, 22, DEEP, "Metal")
	b:C(0, 1.6, 0, 1.8, 20, GOLD, "Metal")
	b:C(0, 2.55, 0, 0.3, 17.6, GREEN, "Neon")
	b:C(0, 5, 0, 6, 4, GOLD, "Metal")
	b:C(0, 7.6, 0, 1.2, 10, GOLD, "Metal")
	b:C(0, 8.25, 0, 0.3, 8.6, GREEN, "Neon")
	b:C(0, 10, 0, 4, 2.2, GOLD, "Metal")
	b:C(0, 12.2, 0, 0.8, 5.5, GOLD, "Metal")
	for i = 0, 7 do -- loose bills on the green water
		local a = i * 0.785 + 0.3
		b:B(math.cos(a) * 6.3, 2.8, math.sin(a) * 6.3, 2.6, 0.15, 1.3, if i % 2 == 0 then "#8CF0A8" else "#D9FFE2", nil, { 0, i * 53, if i % 3 == 0 then 12 else -8 })
	end
	local coin = b:D(0, 16.4, 0, 0.9, 6.4, GOLD, "Metal")
	coin.Name = "Coin"
	local face = Instance.new("BillboardGui")
	face.Name = "Dollar"
	face.Size = UDim2.fromScale(4.4, 4.4)
	face.LightInfluence, face.MaxDistance = 0, 200
	face.StudsOffset = Vector3.new(0, 0, 1)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency, l.Size = 1, UDim2.fromScale(1, 1)
	l.Text, l.TextScaled, l.Font, l.TextColor3 = "$", true, Enum.Font.FredokaOne, Color3.fromRGB(120, 70, 0)
	l.Parent = face
	face.Parent = coin
	local jet = b:B(0, 12.7, 0, 1, 0.2, 1, GOLD)
	jet.Name, jet.Transparency = "Jet", 1
	return b
end

function FlexLawn.RocketPad(cf: CFrame): any
	local b = Kit.new("FlexRocketPad", cf * CFrame.new(Plan.RocketX, Plan.Top, 0), true)
	b:C(0, 0.5, 0, 1, 22, "#3A3F52", "Metal")
	b:C(0, 1.05, 0, 0.2, 19, GOLD, "Neon")
	b:C(0, 1.1, 0, 0.3, 17.6, "#262A38", "Metal")
	for _, sx in { -1, 1 } do -- gantry behind the rocket
		b:B(sx * 3, 16, 10, 1.2, 31, 1.2, RED, "Metal")
	end
	for i = 0, 3 do
		b:B(0, 4 + i * 8, 10, 6, 0.8, 0.8, WHITE, "Metal")
	end
	b:B(0, 25, 7, 2.4, 0.6, 5.4, WHITE, "Metal")
	return b
end

-- moved by clients: nothing collides. Parts Flame (emitters) and Window (camera of the pilot); HomeCF is set by FlexService
function FlexLawn.RocketHome(cf: CFrame): CFrame
	return cf * CFrame.new(Plan.RocketX, Plan.Top + 1.25, 0)
end

function FlexLawn.Rocket(cf: CFrame, owner: string): any
	local b = Kit.new("FlexRocket", FlexLawn.RocketHome(cf), false)
	b:C(0, 1.4, 0, 2.4, 4.6, "#3A3F52", "Metal")
	b:C(0, 3, 0, 1, 7, GOLD, "Metal")
	b:C(0, 12, 0, 17, 8, WHITE)
	b:C(0, 6.6, 0, 1.4, 8.3, RED)
	b:C(0, 20, 0, 1.4, 8.3, RED)
	b:C(0, 21.9, 0, 2.6, 7.2, GOLD, "Metal")
	b:C(0, 24.2, 0, 2.2, 5.6, GOLD, "Metal")
	b:C(0, 26.2, 0, 2, 3.8, GOLD, "Metal")
	b:C(0, 28, 0, 1.8, 2, GOLD, "Metal")
	b:S(0, 29.4, 0, 1.8, RED, "Neon")
	b:D(0, 16, -3.9, 0.8, 5, GOLD, "Metal")
	local window = b:D(0, 16, -4.2, 0.5, 3.8, CYAN, "Neon")
	window.Name = "Window"
	b:T(0, 10.4, -4.1, 6, 2.6, string.upper(owner), DARK, GOLD)
	for i = 0, 3 do -- fins: the tall side of the wedge touches the body
		local a = math.rad(45 + i * 90)
		local fin = b:W(math.sin(a) * 6, 5, math.cos(a) * 6, 0.9, 8, 5, RED, nil, { 0, 45 + i * 90 + 180, 0 })
		fin.Name = "Fin"
	end
	local flame = b:B(0, 0.1, 0, 2.5, 0.2, 2.5, GOLD)
	flame.Name, flame.Transparency = "Flame", 1
	return b
end

function FlexLawn.Telescope(cf: CFrame): any
	local b = Kit.new("FlexTelescope", cf * CFrame.new(Plan.MoonX - 7, Plan.Top, 4), true)
	b:C(0, 0.4, 0, 0.8, 7, DARK, "Metal")
	b:C(0, 3, 0, 5, 1.6, GOLD, "Metal")
	b:C(0, 6.6, -0.6, 8, 2.4, WHITE, nil, { -50, 0, 0 })
	b:C(0, 8.9, -3.4, 1.2, 3.2, GOLD, "Metal", { -50, 0, 0 })
	b:S(0, 9.4, -4, 2.2, CYAN, "Neon")
	return b
end

return FlexLawn
