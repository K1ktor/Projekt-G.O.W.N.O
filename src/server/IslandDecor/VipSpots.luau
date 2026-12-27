--!nonstrict
-- Attractions of Billionaire Bay around the hotel. Each builder gets the CFrame of its middle (ground = y 0, front = -Z)
-- and returns a Kit builder. Placed by IslandDecor/VipIsland.
-- * Parts tagged "ResortToy" (attribute Toy) get a button from VipResortService
-- * Models tagged "ResortSpin" are turned around their hub cylinder by VipResort.client (attribute Speed, radians/s)
-- * Model tagged "ResortTiles" = dance floor, parts tagged "ResortFlash" = camera flashes
local CollectionService = game:GetService("CollectionService")
local Kit = require(script.Parent.LavaCloudKit)
local WorldText = require(game:GetService("ReplicatedStorage").Shared.WorldText)

local S = {}

local rgb = Color3.fromRGB
local v3 = Vector3.new
local cfn = CFrame.new
local function rot(x: number, y: number, z: number): CFrame
	return CFrame.Angles(math.rad(x), math.rad(y), math.rad(z))
end

local WHITE, CREAM, DARK, STEEL = rgb(250, 248, 242), rgb(240, 228, 206), rgb(36, 36, 48), rgb(150, 155, 175)
local GOLD, GOLD_L, RED, TEAL = rgb(255, 196, 55), rgb(255, 226, 130), rgb(190, 25, 50), rgb(64, 224, 208)
local PINK, PURPLE, GREEN, WATER = rgb(255, 110, 180), rgb(150, 120, 255), rgb(60, 180, 90), rgb(70, 200, 235)
local CASH, ORANGE, SALMON = rgb(105, 190, 110), rgb(255, 150, 50), rgb(255, 140, 110)

local M = Enum.Material
local MARBLE = { mat = M.Marble, solid = true, shadow = true }
local FLAT = { mat = M.Marble, solid = true }
local GOLD_SOLID = { mat = M.Foil, solid = true, shadow = true }
local GOLD_SOFT = { mat = M.Foil }
local GLOW = { mat = M.Neon }
local SOLID = { solid = true, shadow = true }
local WOOD = { mat = M.Wood, solid = true, shadow = true }

local function label(part: BasePart, face: Enum.NormalId, text: string, color: Color3)
	local sg = Instance.new("SurfaceGui")
	sg.Face = face
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 24
	sg.LightInfluence = 0
	sg.Parent = part
	WorldText.Sign(sg, text)
	local tl = Instance.new("TextLabel")
	tl.Size = UDim2.fromScale(1, 1)
	tl.BackgroundTransparency = 1
	tl.Text = text
	tl.TextScaled = true
	tl.Font = Enum.Font.FredokaOne
	tl.TextColor3 = color
	tl.Parent = sg
end

-- sign on two posts, front = -Z
local function sign(b: any, x: number, z: number, w: number, y: number, text: string, color: Color3)
	for _, s in { -1, 1 } do
		b:cyl(y + 3, 0.7, cfn(x + s * (w / 2 - 0.6), (y + 3) / 2, z + 0.5), GOLD, GOLD_SOFT)
	end
	label(b:box(v3(w, 3.4, 0.6), cfn(x, y + 1.7, z), color, { shadow = true }), Enum.NormalId.Front, text, WHITE)
	b:box(v3(w + 0.8, 0.4, 0.8), cfn(x, y + 3.5, z), GOLD_L, GLOW)
end

local function toy(part: BasePart, kind: string): BasePart
	part.Name = "Toy" .. kind
	part:SetAttribute("Toy", kind)
	CollectionService:AddTag(part, "ResortToy")
	return part
end

-- model inside `b` that turns around a standing hub cylinder at `at`; pieces are built relative to `at`
local function spinner(b: any, name: string, at: CFrame, speed: number, hub: Vector3, color: Color3, o: any): any
	local s = Kit.model(name, b.CF * cfn(at.Position * b.S) * at.Rotation, b.S)
	s.Model.PrimaryPart = s:cyl(hub.Y, hub.X, cfn(0, 0, 0), color, o)
	s.Model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	s.Model:SetAttribute("Speed", speed)
	CollectionService:AddTag(s.Model, "ResortSpin")
	s.Model.Parent = b.Model
	return s
end

----------------------------------------------------------------------
-- Helicopter with a pilot who can't fly
----------------------------------------------------------------------
function S.Helipad(cf: CFrame): any
	local b = Kit.model("Helipad", cf)
	b:cyl(1.6, 44, cfn(0, 0.8, 0), CREAM, FLAT)
	b:cyl(1.7, 40, cfn(0, 0.85, 0), rgb(60, 62, 78), { mat = M.Concrete, solid = true })
	b:cyl(1.8, 32, cfn(0, 0.86, 0), GOLD_L, GLOW)
	b:cyl(1.9, 30, cfn(0, 0.87, 0), rgb(60, 62, 78), { mat = M.Concrete, solid = true })
	for k = 0, 9 do
		local a = k * math.pi / 5
		b:ball(1.2, v3(math.cos(a) * 21, 1.9, math.sin(a) * 21), if k % 2 == 0 then TEAL else PINK, GLOW)
	end
	-- helicopter, nose = -Z
	b:egg(v3(9, 8.6, 14), cfn(0, 7.4, -1), WHITE, SOLID)
	b:egg(v3(8.2, 6.4, 8), cfn(0, 7.8, -5), rgb(120, 210, 240), { mat = M.Glass, alpha = 0.25 })
	b:box(v3(9.3, 1, 11), cfn(0, 5.4, 0), GOLD, GOLD_SOFT)
	b:bar(v3(0, 8.4, 5), v3(0, 9.6, 18), 1.8, WHITE, SOLID)
	b:box(v3(0.7, 5, 3), cfn(0, 11.6, 18) * rot(-20, 0, 0), RED)
	b:box(v3(6, 0.5, 1.8), cfn(0, 9.8, 16), GOLD, GOLD_SOFT)
	for _, s in { -1, 1 } do
		b:bar(v3(s * 4, 2.2, -7), v3(s * 4, 2.2, 6), 0.7, GOLD, GOLD_SOFT)
		b:bar(v3(s * 4, 2.2, -4), v3(s * 2.4, 4.6, -3), 0.5, STEEL)
		b:bar(v3(s * 4, 2.2, 3), v3(s * 2.4, 4.6, 2), 0.5, STEEL)
		b:star(1.6, cfn(s * 4.5, 7.6, 2) * rot(0, s * 90, 0), GOLD, GLOW)
	end
	-- pilot: ginger cat with a headset
	b:ball(3, v3(0, 8.2, -5), ORANGE)
	for _, s in { -1, 1 } do
		b:box(v3(0.9, 0.9, 0.5), cfn(s * 0.9, 9.7, -5) * rot(0, 0, 45), ORANGE)
		b:ball(0.4, v3(s * 0.6, 8.5, -6.4), DARK)
		b:ball(0.9, v3(s * 1.5, 8.2, -5), DARK)
	end
	b:cyl(2, 1.2, cfn(0, 12.2, -1), STEEL)
	local r = spinner(b, "Rotor", cfn(0, 13.4, -1), 1.2, v3(2, 0.9, 0), GOLD, GOLD_SOFT)
	r:box(v3(26, 0.25, 1.4), cfn(0, 0, 0), DARK)
	r:box(v3(1.4, 0.25, 26), cfn(0, 0, 0), DARK)
	for _, s in { -1, 1 } do
		r:box(v3(2, 0.27, 1.45), cfn(s * 12, 0, 0), GOLD_L, GLOW)
		r:box(v3(1.45, 0.27, 2), cfn(0, 0, s * 12), GOLD_L, GLOW)
	end
	toy(b:box(v3(3, 3, 1.4), cfn(-9, 3, -6), DARK, SOLID), "Heli")
	b:ball(1, v3(-9, 5, -6), RED, GLOW)
	-- wind sock
	b:cyl(12, 0.6, cfn(17, 7, 10), WHITE)
	for k = 0, 2 do
		b:cyl(2, 2.4 - k * 0.5, cfn(18.2 + k * 2, 12.6 - k * 0.3, 10) * rot(0, 0, 84), if k % 2 == 0 then RED else WHITE)
	end
	return b
end

----------------------------------------------------------------------
-- Mini golf: one hole, a cat windmill in the way
----------------------------------------------------------------------
function S.MiniGolf(cf: CFrame): any
	local b = Kit.model("MiniGolf", cf)
	local green = rgb(80, 205, 105)
	b:box(v3(14, 0.8, 44), cfn(0, 0.4, 0), green, { mat = M.Grass, solid = true })
	b:cyl(0.8, 20, cfn(0, 0.41, 17), green, { mat = M.Grass, solid = true })
	for _, s in { -1, 1 } do
		b:box(v3(1, 1.6, 34), cfn(s * 7.4, 0.8, -5), WHITE, MARBLE)
		b:box(v3(1.2, 0.3, 34), cfn(s * 7.4, 1.7, -5), GOLD, GOLD_SOFT)
	end
	b:box(v3(15.8, 1.6, 1), cfn(0, 0.8, -22), WHITE, MARBLE)
	-- windmill with a cat face; the ball rolls through its mouth
	for _, s in { -1, 1 } do
		b:box(v3(3.6, 5, 5), cfn(s * 4.4, 2.9, 0), PINK, SOLID)
		b:box(v3(4, 4, 2), cfn(s * 3.6, 19.4, 0) * rot(0, 0, 45), PINK)
		b:egg(v3(2.2, 2.8, 1), cfn(s * 2.8, 10, -4.2), WHITE)
		b:ball(1.1, v3(s * 2.7, 9.8, -4.6), DARK)
	end
	b:box(v3(12.4, 11, 8), cfn(0, 10.8, 0), PINK, SOLID)
	b:box(v3(10, 4, 7), cfn(0, 17.4, 0), rgb(235, 80, 150), { shadow = true })
	b:egg(v3(1.6, 1.1, 0.9), cfn(0, 7.8, -4.3), DARK)
	local w = spinner(b, "Blades", cfn(0, 14.4, -5.4) * rot(90, 0, 0), 0.8, v3(2, 2, 0), GOLD, GOLD_SOFT)
	for k = 0, 3 do
		w:box(v3(1.8, 0.3, 8), cfn(0, 0.4, 0) * rot(0, k * 90, 0) * cfn(0, 0, 5), if k % 2 == 0 then WHITE else TEAL)
	end
	-- hole with a flag
	b:cyl(0.3, 2.4, cfn(0, 0.75, 17), DARK)
	b:cyl(11, 0.35, cfn(0, 6, 17), WHITE)
	b:box(v3(4.4, 2.6, 0.3), cfn(2.3, 10, 17), RED)
	-- tee
	b:cyl(0.2, 3, cfn(0, 0.8, -18), WHITE)
	local ball = b:ball(1.5, v3(0, 1.6, -18), WHITE, { name = "GolfBall" })
	ball:SetAttribute("Hole", (b.CF * cfn(0, 1.6, 17)).Position - ball.Position)
	toy(b:box(v3(2.6, 4, 1.2), cfn(-10.4, 2, -18), PURPLE, SOLID), "Putt")
	b:bar(v3(-10, 4.4, -18.9), v3(-8.4, 0.4, -18.9), 0.35, STEEL)
	b:box(v3(1.8, 0.7, 0.7), cfn(-8, 0.5, -18.9), GOLD, GOLD_SOFT)
	sign(b, 12, -20, 12, 4, "⛳ HOLE IN ONE?", GREEN)
	-- sand trap and flowers
	b:cyl(0.3, 9, cfn(13, 0.15, 6), rgb(255, 236, 180), { mat = M.Sand })
	b:cyl(0.32, 6, cfn(17, 0.16, 9), rgb(255, 236, 180), { mat = M.Sand })
	for k = 0, 5 do
		b:ball(1.8, v3(-11 - k % 2 * 2, 1, -8 + k * 5), ({ PINK, GOLD_L, WHITE })[k % 3 + 1])
	end
	return b
end

----------------------------------------------------------------------
-- Dance club
----------------------------------------------------------------------
function S.Club(cf: CFrame): any
	local b = Kit.model("DanceClub", cf)
	b:box(v3(38, 1, 34), cfn(0, 0.5, 0), DARK, { solid = true, shadow = true })
	b:box(v3(39, 0.5, 35), cfn(0, 0.4, 0), PINK, GLOW)
	local tiles = Kit.model("DanceFloor", b.CF)
	for x = 0, 5 do
		for z = 0, 5 do
			tiles:box(v3(3.9, 0.3, 3.9), cfn(-10 + x * 4, 1.05, -12 + z * 4), if (x + z) % 2 == 0 then PINK else TEAL, { mat = M.Neon, solid = true, name = "Tile" })
		end
	end
	tiles.Model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	CollectionService:AddTag(tiles.Model, "ResortTiles")
	tiles.Model.Parent = b.Model
	-- DJ stage
	b:box(v3(24, 2.4, 7), cfn(0, 1.8, 13.4), rgb(70, 60, 120), SOLID)
	b:box(v3(12, 3.4, 2.4), cfn(0, 4.6, 11.4), DARK, SOLID)
	label(b:box(v3(11.4, 2.6, 0.3), cfn(0, 4.6, 10.1), rgb(20, 18, 34)), Enum.NormalId.Front, "🎧 DJ PURRFECT", PINK)
	for _, s in { -1, 1 } do
		local deck = spinner(b, "Vinyl", cfn(s * 3.4, 6.5, 11.4), 3, v3(3, 0.3, 0), DARK, {})
		deck:cyl(0.34, 1.1, cfn(0, 0, 0), if s > 0 then PINK else TEAL, GLOW)
		deck:box(v3(1.2, 0.36, 0.15), cfn(0.9, 0, 0), WHITE)
		-- speakers
		for k = 0, 1 do
			b:box(v3(5, 6, 4), cfn(s * 15.5, 4 + k * 6, 13.5), DARK, SOLID)
			b:cyl(0.4, 3.8, cfn(s * 15.5, 4 + k * 6, 11.4) * rot(90, 0, 0), STEEL)
			b:cyl(0.5, 1.8, cfn(s * 15.5, 4 + k * 6, 11.3) * rot(90, 0, 0), if s > 0 then PINK else TEAL, GLOW)
		end
		-- frame that carries the disco ball
		b:box(v3(1.2, 21, 1.2), cfn(s * 18, 11, -14), PURPLE, SOLID)
		b:box(v3(1.2, 21, 1.2), cfn(s * 18, 11, 16), PURPLE, SOLID)
		b:box(v3(0.8, 0.8, 30), cfn(s * 18, 21.4, 1), GOLD, GOLD_SOFT)
		b:bar(v3(s * 18, 21.4, 16), v3(0, 23.4, -1), 0.6, GOLD, GOLD_SOFT)
		b:bar(v3(s * 18, 21.4, -14), v3(0, 23.4, -1), 0.6, GOLD, GOLD_SOFT)
	end
	-- DJ: purple cat with sunglasses
	b:egg(v3(3.4, 4, 3), cfn(0, 6, 14), PURPLE)
	b:ball(3.4, v3(0, 9, 14), PURPLE)
	b:box(v3(3, 0.9, 0.4), cfn(0, 9.4, 12.3), DARK)
	b:bar(v3(-1.9, 9.2, 14), v3(-1.6, 10.8, 14), 0.6, GOLD, GOLD_SOFT)
	b:bar(v3(1.9, 9.2, 14), v3(1.6, 10.8, 14), 0.6, GOLD, GOLD_SOFT)
	b:bar(v3(-1.6, 10.8, 14), v3(1.6, 10.8, 14), 0.6, GOLD, GOLD_SOFT)
	for _, s in { -1, 1 } do
		b:box(v3(1.1, 1.1, 0.6), cfn(s * 1, 11, 14) * rot(0, 0, 45), PURPLE)
	end
	local ball = spinner(b, "DiscoBall", cfn(0, 19, -1), 0.9, v3(0.4, 8, 0), GOLD, GOLD_SOFT)
	b:light(ball:ball(6, v3(0, 0, 0), rgb(220, 235, 255), { mat = M.Foil }), PINK, 36, 1.4)
	for k = 0, 11 do
		local a, y = k * 2.4, math.sin(k * 1.9) * 2
		local r = math.sqrt(9 - y * y)
		ball:box(v3(1, 1, 0.3), CFrame.lookAt(v3(math.cos(a) * r, y, math.sin(a) * r), v3(0, 0, 0)), ({ PINK, TEAL, GOLD_L, WHITE })[k % 4 + 1], GLOW)
	end
	toy(b:box(v3(2.4, 2.4, 2.4), cfn(9.4, 4.2, 11), RED, GLOW), "Beat")
	return b
end

----------------------------------------------------------------------
-- Supercar show
----------------------------------------------------------------------
local function supercar(b: any, color: Color3, look: number)
	b:box(v3(6.4, 1.5, 13.4), cfn(0, 1.7, 0), color)
	b:wedge(v3(6, 1.1, 5), cfn(0, 2.9, -4) , color)
	b:box(v3(5.2, 1.7, 5), cfn(0, 3.2, 1), rgb(40, 60, 90), { mat = M.Glass })
	b:box(v3(5.3, 0.35, 4), cfn(0, 4.1, 1.2), color)
	b:box(v3(6.3, 0.9, 3.6), cfn(0, 2.8, 5), color)
	b:box(v3(6.7, 0.4, 13.8), cfn(0, 1, 0), DARK)
	b:box(v3(5.6, 0.45, 0.3), cfn(0, 2.1, -6.75), WHITE, GLOW)
	b:box(v3(5.8, 0.45, 0.3), cfn(0, 2.2, 6.75), RED, GLOW)
	for _, s in { -1, 1 } do
		for _, z in { -4.2, 4.2 } do
			b:cyl(1, 2.7, cfn(s * 3, 1.35, z) * rot(0, 0, 90), DARK)
			b:cyl(1.1, 1.5, cfn(s * 3, 1.35, z) * rot(0, 0, 90), GOLD, GOLD_SOFT)
		end
		if look == 1 then -- wing
			b:box(v3(0.4, 1.6, 0.8), cfn(s * 2.2, 3.9, 5.8), DARK)
		elseif look == 2 then -- cat ears
			b:box(v3(1.4, 1.4, 0.5), cfn(s * 1.7, 4.5, 0.4) * rot(0, 0, 45), PINK)
		else -- doors that open to the sky
			b:box(v3(0.3, 4.4, 2.8), cfn(s * 4, 5.2, 0.6) * rot(0, 0, s * -28), color)
		end
	end
	if look == 1 then
		b:box(v3(7, 0.35, 1.6), cfn(0, 4.8, 5.9), DARK)
	end
end

function S.CarShow(cf: CFrame): any
	local b = Kit.model("SupercarShow", cf)
	for i, c in { { -14, -4, GOLD }, { 13, -6, PINK }, { 0, 12, TEAL } } do
		b:cyl(1.2, 18, cfn(c[1], 0.6, c[2]), WHITE, MARBLE)
		b:cyl(1.3, 16.6, cfn(c[1], 0.62, c[2]), GOLD_L, GLOW)
		b:cyl(1.4, 15.8, cfn(c[1], 0.64, c[2]), DARK, { solid = true })
		-- the car turns, so it does not collide; this does
		b:cyl(4.6, 11, cfn(c[1], 3.4, c[2]), WHITE, { solid = true, alpha = 1 })
		local t = spinner(b, "Turntable", cfn(c[1], 1.4, c[2]), 0.35, v3(15, 0.1, 0), DARK, {})
		supercar(t, c[3], i)
		toy(b:box(v3(2, 3, 1), cfn(c[1] - 7, 1.7, c[2] - 8.6), GOLD, GOLD_SOLID), "Honk"):SetAttribute("Car", i)
		b:ball(1.4, v3(c[1] - 7, 3.7, c[2] - 8.6), RED, GLOW)
	end
	sign(b, 0, -18, 16, 4, "🏎️ PLEASE HONK", RED)
	return b
end

----------------------------------------------------------------------
-- Hot tub, sushi, aquarium
----------------------------------------------------------------------
function S.HotTub(cf: CFrame): any
	local b = Kit.model("GoldenHotTub", cf)
	b:cyl(3, 22, cfn(0, 1.5, 0), GOLD, GOLD_SOLID)
	b:cyl(3.1, 19, cfn(0, 1.55, 0), WATER, { mat = M.Glass, solid = true })
	b:cyl(1.2, 27, cfn(0, 0.6, 0), WHITE, MARBLE)
	b:cyl(2.1, 24, cfn(0, 1, 0), CREAM, MARBLE)
	local steam = b:cyl(0.2, 12, cfn(0, 3.2, 0), rgb(150, 230, 250), { mat = M.Glass, alpha = 0.4 })
	b:particles(steam, WHITE, rgb(190, 240, 255), 10, 5, 2, 2)
	for k = 0, 8 do -- bubbles
		b:ball(1 + k % 3 * 0.5, v3(math.cos(k * 2.2) * (3 + k % 3 * 2.2), 3.2, math.sin(k * 2.2) * (3 + k % 3 * 2.2)), WHITE, { mat = M.Glass, alpha = 0.3 })
	end
	-- capybara with a towel and an orange on its head
	b:egg(v3(5, 4.4, 7), cfn(4.6, 3.6, 3), rgb(165, 115, 75), SOLID)
	b:egg(v3(3.4, 3.4, 4.4), cfn(3.6, 6.2, -0.4), rgb(175, 125, 85), SOLID)
	b:box(v3(2.2, 1.6, 1.4), cfn(3.4, 5.9, -2.2), rgb(120, 80, 55))
	for _, s in { -1, 1 } do
		b:box(v3(0.2, 0.25, 0.8), cfn(3.6 + s * 1.62, 6.7, -0.9), DARK)
		b:ball(0.9, v3(3.6 + s * 1.1, 7.8, 0.8), rgb(120, 80, 55))
	end
	b:box(v3(3, 0.6, 2), cfn(3.6, 7.9, -0.3), WHITE)
	b:ball(1.4, v3(3.6, 8.8, -0.3), ORANGE)
	for k = 0, 3 do -- rubber ducks
		local a = 2 + k * 0.7
		b:egg(v3(1.6, 1.2, 1.9), cfn(math.cos(a) * 7, 3.5, math.sin(a) * 7), GOLD_L)
		b:ball(1, v3(math.cos(a) * 7, 4.4, math.sin(a) * 7 - 0.6), GOLD_L)
	end
	return b
end

function S.Sushi(cf: CFrame): any
	local b = Kit.model("SushiBar", cf)
	b:cyl(0.8, 38, cfn(0, 0.4, 0), rgb(190, 140, 90), WOOD)
	-- round counter with a belt that turns
	b:cyl(3.4, 20, cfn(0, 2.4, 0), rgb(120, 70, 45), WOOD)
	b:cyl(0.5, 22, cfn(0, 4.2, 0), GOLD, GOLD_SOLID)
	b:cyl(0.52, 12, cfn(0, 4.25, 0), RED, { solid = true })
	local belt = spinner(b, "SushiBelt", cfn(0, 4.55, 0), 0.4, v3(20.6, 0.2, 0), DARK, {})
	for k = 0, 7 do
		local at = cfn(0, 0, 0) * rot(0, k * 45, 0) * cfn(0, 0, 8.2)
		belt:cyl(0.3, 3.4, at * cfn(0, 0.2, 0), if k % 2 == 0 then WHITE else TEAL)
		if k % 4 == 0 then -- salmon nigiri
			belt:box(v3(2, 0.9, 1.2), at * cfn(0, 0.8, 0), WHITE)
			belt:box(v3(2.3, 0.5, 1.3), at * cfn(0, 1.4, 0), SALMON)
		elseif k % 4 == 1 then -- maki
			belt:cyl(1.2, 1.9, at * cfn(0, 1, 0), DARK)
			belt:cyl(1.25, 1.4, at * cfn(0, 1, 0), WHITE)
			belt:cyl(1.3, 0.6, at * cfn(0, 1, 0), SALMON)
		elseif k % 4 == 2 then -- a whole surprised fish
			belt:egg(v3(2.6, 1.2, 1.2), at * cfn(0, 1, 0), rgb(110, 170, 255))
			belt:box(v3(0.9, 0.9, 0.3), at * cfn(1.5, 1, 0) * rot(0, 0, 45), rgb(110, 170, 255))
			belt:ball(0.5, (at * cfn(-0.8, 1.3, -0.4)).Position, WHITE)
		else -- gold bar roll
			belt:box(v3(2.2, 0.9, 1.3), at * cfn(0, 0.8, 0), GOLD_L, GOLD_SOFT)
			belt:box(v3(0.6, 1, 1.4), at * cfn(0, 0.8, 0), DARK)
		end
	end
	-- chef: octopus, eight hands are faster
	b:egg(v3(6, 6.6, 6), cfn(0, 9, 0), rgb(235, 90, 110), { shadow = true })
	for k = 0, 7 do
		local a = k * math.pi / 4
		b:bar(v3(math.cos(a) * 2, 7, math.sin(a) * 2), v3(math.cos(a) * 5, 5.2, math.sin(a) * 5), 0.9, rgb(235, 90, 110))
	end
	b:cyl(2.6, 3.4, cfn(0, 13, 0), WHITE)
	b:ball(4.2, v3(0, 14.6, 0), WHITE)
	for _, s in { -1, 1 } do
		b:egg(v3(1.5, 1.9, 0.8), cfn(s * 1.2, 10, -2.7), WHITE)
		b:ball(0.8, v3(s * 1.2, 9.9, -3), DARK)
	end
	for k = 0, 5 do -- stools
		local a = math.rad(k * 60 + 30)
		local at = v3(math.cos(a) * 14, 0, math.sin(a) * 14)
		b:cyl(2.6, 1, cfn(at + v3(0, 1.6, 0)), GOLD, GOLD_SOFT)
		b:cyl(0.7, 3, cfn(at + v3(0, 3, 0)), RED, SOLID)
	end
	toy(b:box(v3(3, 1, 3), cfn(0, 5, -9.4), GOLD_L, GOLD_SOFT), "Sushi")
	-- roof on four posts with lanterns
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			b:cyl(18, 1, cfn(x * 12.4, 9, z * 12.4), RED, SOLID)
			b:light(b:ball(2.2, v3(x * 10, 15, z * 10), ORANGE, GLOW), ORANGE, 18, 0.9)
		end
	end
	b:box(v3(32, 1, 32), cfn(0, 18.4, 0), RED, { shadow = true })
	b:box(v3(24, 1.4, 24), cfn(0, 19.4, 0), rgb(220, 50, 70))
	b:box(v3(15, 1.4, 15), cfn(0, 20.6, 0), GOLD, GOLD_SOFT)
	label(b:box(v3(16, 3, 0.6), cfn(0, 16.4, -16.2), DARK), Enum.NormalId.Front, "🍣 SUSHI FOR CATS", GOLD_L)
	return b
end

function S.Aquarium(cf: CFrame): any
	local b = Kit.model("Aquarium", cf)
	b:cyl(3, 25, cfn(0, 1.5, 0), WHITE, MARBLE)
	b:cyl(3.2, 23, cfn(0, 1.55, 0), GOLD, GOLD_SOLID)
	b:cyl(16, 21, cfn(0, 11, 0), rgb(90, 200, 250), { mat = M.Glass, solid = true, alpha = 0.62 })
	b:cyl(0.6, 20, cfn(0, 3.4, 0), rgb(255, 236, 180), { mat = M.Sand })
	b:cyl(1.6, 23, cfn(0, 19.6, 0), GOLD, GOLD_SOLID)
	b:light(b:cyl(0.4, 18, cfn(0, 18.6, 0), rgb(190, 245, 255), GLOW), rgb(130, 220, 255), 34, 1.4)
	for k = 0, 5 do -- corals and a tiny castle
		local a = k * 1.05
		b:cyl(2 + k % 3 * 1.4, 1.2, cfn(math.cos(a) * 6.5, 5, math.sin(a) * 6.5), ({ PINK, ORANGE, PURPLE })[k % 3 + 1])
		b:ball(2, v3(math.cos(a) * 6.5, 6 + k % 3 * 0.9, math.sin(a) * 6.5), ({ PINK, ORANGE, PURPLE })[k % 3 + 1])
	end
	b:box(v3(3.4, 3.4, 3.4), cfn(0, 5.2, 0), CREAM)
	for _, x in { -1, 1 } do
		b:cyl(5, 1.5, cfn(x * 2, 6, 0), CREAM)
		b:ball(1.7, v3(x * 2, 8.8, 0), RED)
	end
	local school = spinner(b, "FishSchool", cfn(0, 11, 0), -0.5, v3(0.2, 0.2, 0), CREAM, { alpha = 1 })
	for k = 0, 6 do
		local at = cfn(0, -3 + k % 4 * 2.2, 0) * rot(0, k * 51, 0) * cfn(0, 0, 7)
		local col = ({ ORANGE, GOLD_L, PINK, rgb(110, 170, 255) })[k % 4 + 1]
		local big = if k == 0 then 1.7 else 1
		school:egg(v3(2.6, 1.7, 0.9) * big, at, col)
		school:box(v3(1.1, 1.1, 0.3) * big, at * cfn(1.6 * big, 0, 0) * rot(0, 0, 45), col)
		school:ball(0.5 * big, (at * cfn(-0.8 * big, 0.3, 0.35 * big)).Position, WHITE)
	end
	-- a shark in a top hat swims on the other level
	local shark = spinner(b, "Shark", cfn(0, 14.8, 0), 0.7, v3(0.2, 0.2, 0), CREAM, { alpha = 1 })
	local at = cfn(0, 0, 6)
	shark:egg(v3(7, 2.6, 2.2), at, rgb(110, 125, 150))
	shark:box(v3(1.6, 1.6, 0.4), at * cfn(-0.3, 1.2, 0) * rot(0, 0, 45), rgb(110, 125, 150))
	shark:box(v3(1.8, 1.8, 0.4), at * cfn(-3.7, 0.3, 0) * rot(0, 0, 45), rgb(110, 125, 150))
	shark:cyl(0.2, 1.8, at * cfn(1.9, 1.1, 0), DARK)
	shark:cyl(1.2, 1.1, at * cfn(1.9, 1.7, 0), DARK)
	return b
end

----------------------------------------------------------------------
-- Small silly things
----------------------------------------------------------------------
function S.Gong(cf: CFrame): any
	local b = Kit.model("GoldenGong", cf)
	b:box(v3(14, 1, 6), cfn(0, 0.5, 0), WHITE, MARBLE)
	for _, s in { -1, 1 } do
		b:box(v3(1.2, 14, 1.2), cfn(s * 5.8, 7.5, 0), RED, SOLID)
		b:ball(1.8, v3(s * 5.8, 15.2, 0), GOLD, GOLD_SOFT)
	end
	b:box(v3(14, 1.2, 1.4), cfn(0, 14, 0), RED, SOLID)
	local g = Kit.model("GongDisc", b.CF)
	g.Model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	g.Model.PrimaryPart = g:cyl(0.7, 9.4, cfn(0, 8, 0) * rot(90, 0, 0), GOLD, GOLD_SOLID)
	g:cyl(0.9, 6, cfn(0, 8, 0) * rot(90, 0, 0), GOLD_L, GOLD_SOFT)
	g:cyl(1.3, 2, cfn(0, 8, 0) * rot(90, 0, 0), GOLD, GOLD_SOFT)
	g.Model.Parent = b.Model
	toy(b:cyl(5, 0.6, cfn(4.4, 3.4, -2.6) * rot(0, 0, 14), rgb(150, 100, 60), { mat = M.Wood }), "Gong")
	b:ball(2, v3(3.7, 6, -2.6), RED, { mat = M.Fabric })
	return b
end

function S.CashShower(cf: CFrame): any
	local b = Kit.model("CashShower", cf)
	b:cyl(1, 16, cfn(0, 0.5, 0), WHITE, MARBLE)
	b:cyl(1.1, 13, cfn(0, 0.55, 0), CASH, { solid = true })
	for k = 0, 2 do
		local a = math.rad(30 + k * 60)
		b:box(v3(7.6, 13, 0.4), cfn(math.cos(a) * 6.4, 7.4, math.sin(a) * 6.4) * CFrame.Angles(0, math.pi / 2 - a, 0), rgb(190, 240, 250), { mat = M.Glass, solid = true, alpha = 0.55 })
	end
	b:cyl(14, 1.2, cfn(0, 7.5, 7.2), GOLD, GOLD_SOLID)
	b:bar(v3(0, 14.4, 7.2), v3(0, 14.4, 0), 1, GOLD, GOLD_SOFT)
	b:cyl(1.2, 6, cfn(0, 13.8, 0), GOLD, GOLD_SOFT)
	b:cyl(0.3, 5, cfn(0, 13.1, 0), GOLD_L, GLOW)
	toy(b:cyl(0.6, 2.4, cfn(3.2, 5, 5.2) * rot(90, 0, 0), RED, SOLID), "Cash")
	sign(b, -9, -5, 9, 3, "💵 CASH SHOWER", GREEN)
	return b
end

function S.Toaster(cf: CFrame): any
	local b = Kit.model("TanToaster", cf)
	b:box(v3(18, 6, 11), cfn(0, 3.6, 0), rgb(235, 235, 245), { mat = M.Metal, solid = true, shadow = true })
	b:box(v3(18.8, 1, 11.8), cfn(0, 0.8, 0), DARK, SOLID)
	b:box(v3(18.4, 0.6, 11.4), cfn(0, 6.3, 0), GOLD, GOLD_SOLID)
	for _, z in { -2.4, 2.4 } do
		b:box(v3(14, 0.3, 2.6), cfn(0, 6.55, z), ORANGE, GLOW)
	end
	b:box(v3(11, 7, 1.5), cfn(0, 8.4, 2.4), rgb(235, 180, 100), SOLID) -- a slice of toast with a face
	b:box(v3(9.4, 5.6, 1.6), cfn(0, 8.6, 2.36), rgb(255, 215, 145))
	for _, s in { -1, 1 } do
		b:ball(1.1, v3(s * 2, 9.6, 1.5), DARK)
		b:box(v3(4, 3, 1.4), cfn(s * 11, 1.5, 0), CREAM, SOLID) -- steps on both sides
		b:box(v3(3, 1.4, 5), cfn(s * 13, 0.7, 0), CREAM, SOLID)
		b:box(v3(3, 4.6, 5), cfn(s * 10.2, 2.3, 0), CREAM, SOLID)
	end
	b:box(v3(2.6, 0.7, 0.4), cfn(0, 8, 1.4), RED)
	toy(b:box(v3(1.6, 1.4, 1.4), cfn(6, 4.4, -6), RED, SOLID), "Tan")
	label(b:box(v3(9.6, 2.8, 0.3), cfn(-2, 3.6, -5.6), DARK), Enum.NormalId.Front, "🍞 GOLDEN TAN", GOLD_L)
	return b
end

-- photo spot: sit down and look rich
function S.Throne(cf: CFrame): any
	local b = Kit.model("PhotoThrone", cf)
	b:cyl(1.2, 16, cfn(0, 0.6, 0), RED, { mat = M.Fabric, solid = true })
	b:cyl(1.1, 17.4, cfn(0, 0.55, 0), GOLD, GOLD_SOLID)
	b:box(v3(7, 2.4, 6), cfn(0, 2.4, 1), GOLD, GOLD_SOLID)
	local seat = Instance.new("Seat")
	seat.Anchored = true
	seat.Size = v3(4.6, 0.6, 4.4)
	seat.CFrame = b.CF * cfn(0, 3.9, 0.6)
	seat.Color = RED
	seat.Material = M.Fabric
	seat.TopSurface = Enum.SurfaceType.Smooth
	seat.BottomSurface = Enum.SurfaceType.Smooth
	seat.CastShadow = false
	seat.Name = "PhotoSeat"
	seat.Parent = b.Model
	b:box(v3(7, 11, 1.4), cfn(0, 8, 3.8), GOLD, GOLD_SOLID)
	b:box(v3(5, 8.4, 0.4), cfn(0, 8, 3), RED, { mat = M.Fabric })
	for _, s in { -1, 1 } do
		b:box(v3(1.4, 2.6, 5), cfn(s * 3.2, 4.8, 0.8), GOLD, GOLD_SOLID)
		b:ball(1.8, v3(s * 3.2, 6.2, -1.6), GOLD_L, GOLD_SOFT)
		b:box(v3(2.6, 2.6, 1), cfn(s * 2.4, 14.2, 3.8) * rot(0, 0, 45), GOLD, GOLD_SOFT)
	end
	b:star(1.8, cfn(0, 11, 2.7), GOLD_L, GLOW)
	return b
end

function S.Trampoline(cf: CFrame, radius: number, power: number): any
	local b = Kit.model("RichTrampoline", cf)
	b:cyl(0.5, radius * 2 + 3.4, cfn(0, 0.2, 0), GOLD, GOLD_SOFT)
	b:cyl(0.8, radius * 2 + 1.2, cfn(0, 0.4, 0), WHITE, FLAT)
	b:cyl(0.5, radius * 2, cfn(0, 0.65, 0), PURPLE, { mat = M.Fabric, solid = true, name = "Mat" })
	b:cyl(0.5, radius * 0.9, cfn(0, 0.68, 0), GOLD_L, { mat = M.Neon, solid = true, name = "Ring" })
	b.Model:SetAttribute("Radius", radius)
	b.Model:SetAttribute("Power", power)
	CollectionService:AddTag(b.Model, "HubTrampoline") -- client/HubToys.client makes it bounce
	return b
end

-- hedge cut into the shape of a cat
function S.CatHedge(cf: CFrame, s: number): any
	local b = Kit.model("CatHedge", cf, s)
	local leaf = { mat = M.Grass, shadow = true }
	b:box(v3(5, 1.6, 5), cfn(0, 0.8, 0), WHITE, { mat = M.Marble, solid = true })
	b:box(v3(5.4, 0.3, 5.4), cfn(0, 1.6, 0), GOLD, GOLD_SOFT)
	b:egg(v3(4.4, 5, 4), cfn(0, 3.8, 0), GREEN, leaf)
	b:ball(3.8, v3(0, 7.2, -0.4), rgb(80, 200, 110), leaf)
	for _, x in { -1, 1 } do
		b:box(v3(1.3, 1.3, 0.8), cfn(x * 1.2, 9, -0.4) * rot(0, 0, 45), GREEN, { mat = M.Grass })
		b:ball(0.6, v3(x * 0.8, 7.5, -2.2), GOLD_L, GLOW)
	end
	b:bar(v3(1.6, 2.4, 1), v3(3.2, 5.6, 1.4), 0.9, GREEN, { mat = M.Grass })
	return b
end

function S.Paparazzi(cf: CFrame): any
	local b = Kit.model("PaparazziCamera", cf)
	for k = 0, 2 do
		local a = k * math.pi * 2 / 3
		b:bar(v3(math.cos(a) * 1.8, 0, math.sin(a) * 1.8), v3(0, 4.6, 0), 0.35, DARK)
	end
	b:box(v3(2.6, 2, 2), cfn(0, 5.4, 0), DARK)
	b:cyl(1.8, 1.5, cfn(0, 5.4, -1.8) * rot(90, 0, 0), rgb(70, 70, 85))
	b:cyl(0.2, 1.2, cfn(0, 5.4, -2.75) * rot(90, 0, 0), TEAL, GLOW)
	CollectionService:AddTag(b:box(v3(1.4, 1, 0.8), cfn(0, 6.9, 0), rgb(150, 150, 160), { mat = M.SmoothPlastic, name = "Flash" }), "ResortFlash")
	return b
end

return S
