-- WallOfShame: model of the Wall of Shame on the hub. Front = local -Z, ground = y 0. Numbers: Shared/ShamePlan.
-- Used by name (ShameService, WallOfShame.client): models Slot1..n with the part Picture and its SurfaceGui
-- (Title, Photo, Photo.Face, Vacant, Doodles/<id>, Excuse, Stamp, Nick, Count, Joke), parts Lamp1..n and Box.
local Kit = require(script.Parent.DecorKit)
local Plan = require(game:GetService("ReplicatedStorage").Shared.ShamePlan)

local BRICK, BRICK2, MORTAR, WOOD, GOLD, DARK, RED, WHITE = "#B5624A", "#9C4F3B", "#6E3B2E", "#6B4226", "#E8B93A", "#1B1D2A", "#C8142B", "#FFF7E3"
local INK = Color3.fromRGB(35, 28, 40)

local function gui(parent: Instance, class: string, name: string, x: number, y: number, w: number, h: number): any
	local o = Instance.new(class) :: any
	o.Name = name
	o.AnchorPoint = Vector2.new(0.5, 0.5)
	o.Position = UDim2.fromScale(x, y)
	o.Size = UDim2.fromScale(w, h)
	o.BorderSizePixel = 0
	o.Parent = parent
	return o
end

local function round(o: Instance, r: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(r, 0)
	c.Parent = o
end

local function text(parent: Instance, name: string, x: number, y: number, w: number, h: number, value: string, color: Color3): TextLabel
	local t = gui(parent, "TextLabel", name, x, y, w, h)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.TextWrapped = true
	t.TextColor3 = color
	t.Text = value
	return t
end

-- felt pen on the photo (square, 0..1). { x, y, w, h, turn, roundness, colour?, outline only? }
local STROKES: { [string]: { { any } } } = {
	moustache = { { 0.42, 0.66, 0.2, 0.07, -14, 0.5 }, { 0.58, 0.66, 0.2, 0.07, 14, 0.5 }, { 0.31, 0.63, 0.05, 0.1, -25, 0.5 }, { 0.69, 0.63, 0.05, 0.1, 25, 0.5 } },
	glasses = { { 0.39, 0.5, 0.2, 0.2, 0, 0.5, nil, true }, { 0.61, 0.5, 0.2, 0.2, 0, 0.5, nil, true }, { 0.5, 0.48, 0.05, 0.025, 0, 0 }, { 0.25, 0.47, 0.1, 0.025, 12, 0 }, { 0.75, 0.47, 0.1, 0.025, -12, 0 } },
	nose = { { 0.5, 0.58, 0.14, 0.14, 0, 0.5, Color3.fromRGB(235, 35, 50) } },
	horns = { { 0.33, 0.2, 0.07, 0.2, -22, 0.5, Color3.fromRGB(215, 30, 45) }, { 0.67, 0.2, 0.07, 0.2, 22, 0.5, Color3.fromRGB(215, 30, 45) } },
	brows = { { 0.39, 0.39, 0.18, 0.045, 20, 0.3 }, { 0.61, 0.39, 0.18, 0.045, -20, 0.3 } },
	tongue = { { 0.52, 0.76, 0.11, 0.16, -6, 0.5, Color3.fromRGB(255, 110, 150) }, { 0.52, 0.74, 0.015, 0.1, -6, 0, Color3.fromRGB(200, 60, 100) } },
	beard = { { 0.42, 0.84, 0.03, 0.14, 8, 0 }, { 0.47, 0.86, 0.03, 0.16, 3, 0 }, { 0.52, 0.87, 0.03, 0.16, 0, 0 }, { 0.57, 0.86, 0.03, 0.16, -3, 0 }, { 0.62, 0.84, 0.03, 0.14, -8, 0 } },
	stars = { { 0.14, 0.2, 0.13, 0.03, 0, 0, Color3.fromRGB(60, 90, 230) }, { 0.14, 0.2, 0.13, 0.03, 60, 0, Color3.fromRGB(60, 90, 230) }, { 0.14, 0.2, 0.13, 0.03, 120, 0, Color3.fromRGB(60, 90, 230) },
		{ 0.87, 0.3, 0.1, 0.025, 0, 0, Color3.fromRGB(60, 90, 230) }, { 0.87, 0.3, 0.1, 0.025, 60, 0, Color3.fromRGB(60, 90, 230) }, { 0.87, 0.3, 0.1, 0.025, 120, 0, Color3.fromRGB(60, 90, 230) } },
}

local function drawPicture(part: BasePart)
	local sg = Instance.new("SurfaceGui")
	sg.Name = "Face"
	sg.Face = Enum.NormalId.Front
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 60
	sg.LightInfluence = 0
	sg.MaxDistance = 170
	sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	sg.Parent = part
	local page = gui(sg, "Frame", "Page", 0.5, 0.5, 1, 1)
	page.BackgroundColor3 = Color3.fromHex(WHITE)

	local head = gui(page, "Frame", "Head", 0.5, 0.065, 1, 0.13)
	head.BackgroundColor3 = Color3.fromHex(DARK)
	text(head, "Title", 0.5, 0.5, 0.92, 0.7, "", Color3.new(1, 1, 1))

	-- square: 0.84 of the width
	local side = 0.84
	local photo = gui(page, "Frame", "Photo", 0.5, 0.42, side, side * Plan.Picture.X / Plan.Picture.Y)
	photo.BackgroundColor3 = Color3.fromRGB(150, 150, 165)
	photo.ClipsDescendants = true
	for i = 1, 3 do -- height lines, like every good bad photo
		local l = gui(photo, "Frame", "Line", 0.5, i / 4, 1, 0.012)
		l.BackgroundColor3 = Color3.new(1, 1, 1)
		l.BackgroundTransparency = 0.6
		l.ZIndex = 0
	end
	gui(photo, "ImageLabel", "Face", 0.5, 0.5, 1, 1).BackgroundTransparency = 1
	text(photo, "Vacant", 0.5, 0.5, 0.7, 0.8, "?", Color3.new(1, 1, 1))
	local doodles = gui(photo, "Frame", "Doodles", 0.5, 0.5, 1, 1)
	doodles.BackgroundTransparency = 1
	doodles.ZIndex = 2
	for _, id in Plan.Doodles do
		local layer = gui(doodles, "Frame", id, 0.5, 0.5, 1, 1)
		layer.BackgroundTransparency = 1
		layer.Visible = false
		for _, s in STROKES[id] do
			local f = gui(layer, "Frame", "Ink", s[1], s[2], s[3], s[4])
			f.Rotation = s[5]
			f.BackgroundColor3 = s[7] or INK
			if s[6] > 0 then
				round(f, s[6])
			end
			if s[8] then
				f.BackgroundTransparency = 1
				local line = Instance.new("UIStroke")
				line.Thickness = 6
				line.Color = INK
				line.Parent = f
			end
		end
	end
	local excuse = text(photo, "Excuse", 0.5, 0.87, 1, 0.26, "", INK)
	excuse.BackgroundTransparency = 0
	excuse.BackgroundColor3 = Color3.new(1, 1, 1)
	excuse.ZIndex = 3
	excuse.Visible = false
	local stamp = text(photo, "Stamp", 0.5, 0.6, 0.9, 0.2, "", Color3.fromRGB(215, 20, 40))
	stamp.Rotation = -14
	stamp.ZIndex = 4
	stamp.Visible = false
	local edge = Instance.new("UIStroke")
	edge.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	edge.Thickness = 5
	edge.Color = Color3.fromRGB(215, 20, 40)
	edge.Parent = stamp

	text(page, "Nick", 0.5, 0.735, 0.92, 0.075, "", INK)
	text(page, "Count", 0.5, 0.815, 0.92, 0.085, "", Color3.fromHex(RED))
	text(page, "Joke", 0.5, 0.92, 0.92, 0.11, "", Color3.fromRGB(95, 80, 90))
end

return function(cf: CFrame): any
	local b = Kit.new("WallOfShame", cf, true)
	local w = Plan.Slots * Plan.Pitch + 0.8
	local half = w / 2

	-- red carpet: at least somebody rolled it out
	b:B(0, 0.05, -5.2, w - 2, 0.12, 7.4, RED, "Fabric").CastShadow = false
	for _, z in { -1.7, -8.7 } do
		b:B(0, 0.07, z, w - 2, 0.12, 0.35, GOLD).CastShadow = false
	end

	-- the wall
	b:B(0, 0.5, 0, w + 1.4, 1, 2.4, MORTAR, "Concrete")
	b:B(0, 5.6, 0, w, 9.4, 1.2, BRICK, "Brick")
	for i, spot in { { -9.6, 9.7 }, { -4.8, 1.4 }, { 0.6, 9.9 }, { 5.4, 1.3 }, { 10, 9.6 } } do -- bricks that stick out
		b:B(spot[1], spot[2], -0.65, 1.5, 0.6, 0.25, if i % 2 == 0 then BRICK2 else "#C97A60", "Brick")
	end
	b:B(0, 10.5, 0, w + 1.4, 0.6, 2.2, MORTAR, "Concrete")
	for _, sx in { -1, 1 } do -- golden plungers, the only trophies here
		local x = sx * (half + 0.1)
		b:B(x, 5.6, 0, 1.4, 9.4, 1.9, BRICK2, "Brick")
		b:C(x, 11.3, 0, 1, 1.9, GOLD, "Metal")
		b:C(x, 13, 0, 2.6, 0.4, WOOD, "Wood")
	end

	-- the sign
	b:B(0, 13.4, 0.1, 18.6, 4.6, 0.6, DARK)
	b:T(0, 13.9, -0.3, 17.6, 2.7, "WALL OF SHAME", "#FFD23F", RED)
	b:T(0, 11.8, -0.3, 17.6, 1.1, "WE ARE SO PROUD OF YOU ALL", WHITE, DARK)
	for i = 0, 8 do
		b:S(-8.8 + i * 2.2, 15.9, 0, 0.7, if i % 2 == 0 then "#FFD23F" else WHITE, "Neon")
	end

	for i = 1, Plan.Slots do
		local at = Plan.Slot(i)
		local p = Plan.Picture
		local slot = Kit.new("Slot" .. i, cf)
		slot:B(at.X, at.Y, at.Z + 0.12, p.X + 0.36, p.Y + 0.36, 0.3, GOLD, "Metal")
		local picture = slot:B(at.X, at.Y, at.Z, p.X, p.Y, p.Z, WHITE)
		picture.Name = "Picture"
		slot.Model.PrimaryPart = picture
		drawPicture(picture)
		slot.Model.Parent = b.Model
		-- picture lamp
		b:B(at.X, 9.7, -1.2, 0.2, 0.2, 1.4, DARK)
		local lamp = b:B(at.X, 9.6, -1.9, 2.4, 0.35, 0.6, "#FFE9A8", "Neon")
		lamp.Name = "Lamp" .. i
	end

	-- complaint box, right next to the wall. It has no bottom
	local c = Plan.Box
	b:B(c.X, 1.2, c.Z, 0.7, 2.4, 0.7, WOOD, "Wood")
	local box = b:B(c.X, c.Y, c.Z, 2.4, 2, 1.8, "#3E7FD0", "Metal")
	box.Name = "Box"
	b:B(c.X, c.Y + 1.05, c.Z, 2.7, 0.25, 2.1, DARK)
	b:B(c.X, c.Y + 0.55, c.Z - 0.92, 1.5, 0.18, 0.1, DARK)
	b:T(c.X, c.Y - 0.2, c.Z - 0.75, 2.1, 0.8, "COMPLAINTS", WHITE, DARK)
	b:T(c.X, c.Y + 2.2, c.Z - 0.2, 3.6, 1.4, "NOT FUNNY?\nHIDE YOURSELF HERE", DARK, "#FFD23F")

	b.Model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	return b
end
