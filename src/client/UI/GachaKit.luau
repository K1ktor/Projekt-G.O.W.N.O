--!nonstrict
-- Building blocks of the gacha scene, shared by UI/GachaScene and the per-crate animations in UI/GachaThemes.
-- Everything is placed from the time alone: the same t always gives the same picture, so a scene can be filmed and
-- tested outside Roblox. "Stage coordinates": (0, 0, 0) is where the crate stands, the camera starts at -Z, +Z is behind.
local Kit = {}

-- CHARGE the crate shakes, LAUNCH it bursts open, APEX the rarity is spelled, RAYS the way back down starts,
-- IMPACT white flash and landing, CLOSE close-ups of the silhouette, REVEAL the influencer
Kit.Times = { CHARGE = 1.6, PURPLE = 2.2, GOLD = 2.8, LAUNCH = 3.4, APEX = 6.5, RAYS = 7.9, IMPACT = 9.8, CLOSE = 10.6, REVEAL = 12.2 }
Kit.Origin = CFrame.new(9000, 1500, -9000) -- of the stage being updated (GachaScene sets it)
Kit.GOLD = Color3.fromRGB(255, 200, 60)
Kit.WHITE = Color3.new(1, 1, 1)
Kit.BLACK = Color3.new(0, 0, 0)
local WHITE = Kit.WHITE

----------------------------------------------------------------------
-- Math
----------------------------------------------------------------------
-- 0..1 progress of t between a and b
local function span(t: number, a: number, b: number): number
	return math.clamp((t - a) / (b - a), 0, 1)
end
local function smooth(u: number): number
	return u * u * (3 - 2 * u)
end
local function outCubic(u: number): number
	return 1 - (1 - u) ^ 3
end
local function outBack(u: number): number
	return 1 + 2.7 * (u - 1) ^ 3 + 1.7 * (u - 1) ^ 2
end
local function lerp(a: number, b: number, u: number): number
	return a + (b - a) * u
end
-- repeatable "random" number 0..1, so every frame agrees on where things are
local function hash(i: number, salt: number): number
	local x = math.sin(i * 127.1 + salt * 311.7) * 43758.5453
	return x - math.floor(x)
end
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- cylinders point along X


----------------------------------------------------------------------
-- Parts and soft light
----------------------------------------------------------------------
local function newPart(parent: Instance, name: string, shape: string, color: Color3, material: Enum.Material?): any
	local p = Instance.new("Part")
	p.Name = name
	if shape == "Ball" then
		p.Shape = Enum.PartType.Ball
	elseif shape == "Cylinder" then
		p.Shape = Enum.PartType.Cylinder
	elseif shape == "Ellipsoid" then
		local m = Instance.new("SpecialMesh")
		m.MeshType = Enum.MeshType.Sphere
		m.Parent = p
	end
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Material = material or Enum.Material.Neon
	p.Color = color
	p.Parent = parent
	return p
end

-- Soft light: an invisible sheet with a gradient on its front side, because plain parts only have hard edges.
--   "shaft" = bright line fading to both sides, "ray" = the same, also fading towards the top end,
--   "glow" = round light, "sky" = piece of the sky with a fixed vertical gradient (colors top to bottom)
local function newCard(parent: Instance, kind: string, brightness: number, colors: { Color3 }?): any
	local p = newPart(parent, "Soft", "Block", WHITE, Enum.Material.SmoothPlastic)
	p.Transparency = 1
	p:SetAttribute("Soft", kind)
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.LightInfluence = 0
	sg.MaxDistance = 0 -- no limit: the default stops drawing at 1000 studs, and the sky stands farther away
	sg.Brightness = brightness
	sg.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	sg.CanvasSize = Vector2.new(128, 128)
	sg.Parent = p
	local frames = {}
	local function sheet(parentFrame: Instance, size: number): any
		local f = Instance.new("Frame")
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = UDim2.fromScale(0.5, 0.5)
		f.Size = UDim2.fromScale(size, size)
		f.BorderSizePixel = 0
		f.BackgroundColor3 = WHITE
		f.Parent = parentFrame
		table.insert(frames, f)
		return f
	end
	local function fade(f: any, rotation: number, keys: { { number } })
		local g = Instance.new("UIGradient")
		g.Rotation = rotation
		local points = {}
		for _, k in keys do
			table.insert(points, NumberSequenceKeypoint.new(k[1], k[2]))
		end
		g.Transparency = NumberSequence.new(points)
		g.Parent = f
	end
	if kind == "glow" then
		for i = 1, 12 do -- stacked discs add up to a round falloff
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(0.5, 0)
			corner.Parent = sheet(sg, i / 12)
		end
	elseif kind == "sky" then
		local g = Instance.new("UIGradient")
		g.Rotation = 90
		local points = {}
		for i, c in colors :: { Color3 } do
			table.insert(points, ColorSequenceKeypoint.new((i - 1) / (#(colors :: { Color3 }) - 1), c))
		end
		g.Color = ColorSequence.new(points)
		g.Parent = sheet(sg, 1)
	elseif kind == "ray" then
		-- thin slices from bottom to top, each one fainter and fading to the sides
		for i = 1, 12 do
			local f = sheet(sg, 1)
			f.Size = UDim2.fromScale(1, 1 / 12 + 0.002)
			f.Position = UDim2.fromScale(0.5, 1 - (i - 0.5) / 12)
			fade(f, 0, { { 0, 1 }, { 0.3, 0.75 }, { 0.5, 0.1 }, { 0.7, 0.75 }, { 1, 1 } })
		end
	else
		fade(sheet(sg, 1), 0, { { 0, 1 }, { 0.25, 0.86 }, { 0.42, 0.4 }, { 0.5, 0.05 }, { 0.58, 0.4 }, { 0.75, 0.86 }, { 1, 1 } })
	end
	return { Part = p, Gui = sg, Frames = frames, Kind = kind }
end

local function placeCard(c: any, cf: CFrame, w: number, h: number, color: Color3, alpha: number)
	if alpha <= 0.01 or w <= 0.1 or h <= 0.1 then
		c.Gui.Enabled = false
		return
	end
	c.Gui.Enabled = true
	c.Part.Size = Vector3.new(math.min(w, 2048), math.min(h, 2048), 0.05)
	c.Part.CFrame = cf
	-- touching a frame makes Roblox redraw the whole sheet, so only do it for a visible change
	alpha = math.floor(alpha * 40 + 0.5) / 40
	if c.Color == color and c.Alpha == alpha then
		return
	end
	c.Color, c.Alpha = color, alpha
	local n = #c.Frames
	for i, f in c.Frames do
		f.BackgroundColor3 = color
		if c.Kind == "glow" then
			f.BackgroundTransparency = 1 - 0.16 * alpha
		elseif c.Kind == "ray" then
			f.BackgroundTransparency = 1 - alpha * (1 - (i - 0.5) / n)
		else
			f.BackgroundTransparency = 1 - alpha
		end
	end
end

-- upright shaft of soft light at stage point (x, z), turned around its axis towards the camera
local function placeShaft(c: any, camCF: CFrame, x: number, z: number, y0: number, y1: number, width: number, color: Color3, alpha: number)
	local mid = (Kit.Origin * CFrame.new(x, (y0 + y1) / 2, z)).Position
	local to = camCF.Position
	placeCard(c, CFrame.lookAt(mid, Vector3.new(to.X, mid.Y, to.Z + 0.01)), width, y1 - y0, color, alpha)
end

local HIDDEN = CFrame.new(0, -400, 0)
local function hide(p: any)
	if p.Transparency < 1 then
		p.Transparency = 1
		p.CFrame = Kit.Origin * HIDDEN
	end
end

-- Magic circle in its own XZ plane: three rings, a star and small runes. Unit radius, scaled in placeCircle.
local function newCircle(parent: Instance): any
	local bars = {}
	local function bar(x: number, z: number, yaw: number, len: number, w: number, layer: number)
		table.insert(bars, { Part = newPart(parent, "Circle", "Block", WHITE), X = x, Z = z, Yaw = yaw, Len = len, W = w, Layer = layer })
	end
	for layer, ring in { { 1, 40, 0.022 }, { 0.86, 32, 0.012 }, { 0.42, 20, 0.02 } } do
		local r, n = ring[1], ring[2]
		for i = 1, n do
			local a = i / n * math.pi * 2
			bar(math.cos(a) * r, math.sin(a) * r, -a, 2 * r * math.tan(math.pi / n) * 1.03, ring[3], layer)
		end
	end
	for i = 0, 6 do -- seven-pointed star between the rings
		local a, b = i / 7 * math.pi * 2, (i + 3) / 7 * math.pi * 2
		local x1, z1, x2, z2 = math.cos(a) * 0.84, math.sin(a) * 0.84, math.cos(b) * 0.84, math.sin(b) * 0.84
		bar((x1 + x2) / 2, (z1 + z2) / 2, math.atan2(x2 - x1, z2 - z1), math.sqrt((x2 - x1) ^ 2 + (z2 - z1) ^ 2), 0.011, 2)
	end
	for i = 1, 14 do -- runes between the outer rings
		local a = i / 14 * math.pi * 2
		bar(math.cos(a) * 0.93, math.sin(a) * 0.93, -a + math.rad(if i % 2 == 0 then 45 else 90), if i % 2 == 0 then 0.06 else 0.09, 0.016, 1)
	end
	return { Bars = bars, Shown = false }
end

local function placeCircle(c: any, cf: CFrame, radius: number, spin: number, color: Color3, alpha: number)
	if alpha <= 0.01 or radius <= 0.05 then
		if c.Shown then
			c.Shown, c.Alpha = false, nil
			for _, b in c.Bars do
				hide(b.Part)
			end
		end
		return
	end
	c.Shown = true
	local layers = { cf * CFrame.Angles(0, spin, 0), cf * CFrame.Angles(0, -spin * 0.7, 0), cf * CFrame.Angles(0, spin * 1.8, 0) }
	local thick = math.max(0.06, radius * 0.006)
	local resize, paint = c.Radius ~= radius, c.Color ~= color or c.Alpha ~= alpha
	c.Radius, c.Color, c.Alpha = radius, color, alpha
	for _, b in c.Bars do
		local p = b.Part
		if resize then
			p.Size = Vector3.new(b.W * radius, thick, b.Len * radius)
		end
		p.CFrame = layers[b.Layer] * CFrame.new(b.X * radius, 0, b.Z * radius) * CFrame.Angles(0, b.Yaw, 0)
		if paint then
			p.Color = color
			p.Transparency = 1 - alpha
		end
	end
end

-- upright beam between two heights at stage point (x, z)
local function placeBeam(p: any, x: number, z: number, y0: number, y1: number, width: number, color: Color3, alpha: number)
	if alpha <= 0.01 or width <= 0.05 or y1 - y0 <= 0.05 then
		hide(p)
		return
	end
	p.Size = Vector3.new(y1 - y0, width, width)
	p.CFrame = Kit.Origin * CFrame.new(x, (y0 + y1) / 2, z) * UPRIGHT
	p.Color = color
	p.Transparency = 1 - alpha
end

----------------------------------------------------------------------
-- For the themes: everything below takes stage coordinates
----------------------------------------------------------------------
-- place a part; alpha (default 1) <= 0.01 hides it, size and color are kept when left out
local function put(p: any, cf: CFrame, size: Vector3?, color: Color3?, alpha: number?)
	local a = alpha or 1
	if a <= 0.01 then
		hide(p)
		return
	end
	if size and p.Size ~= size then
		p.Size = size
	end
	if color and p.Color ~= color then
		p.Color = color
	end
	p.CFrame = Kit.Origin * cf
	p.Transparency = 1 - a
end

-- a part that never moves: place it once in Build
local function solid(parent: Instance, name: string, shape: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?): any
	local p = newPart(parent, name, shape, color, material or Enum.Material.SmoothPlastic)
	p.Size = size
	p.CFrame = Kit.Origin * cf
	return p
end

-- round light at a point, always turned to the camera
local function glow(c: any, camCF: CFrame, pos: Vector3, w: number, h: number, color: Color3, alpha: number)
	local at = (Kit.Origin * CFrame.new(pos)).Position
	placeCard(c, CFrame.lookAt(at, camCF.Position), w, h, color, alpha)
end

-- cylinder from a to b (thickness = width)
local function line(p: any, a: Vector3, b: Vector3, width: number, color: Color3, alpha: number)
	local d = b - a
	if alpha <= 0.01 or width <= 0.03 or d.Magnitude <= 0.05 then
		hide(p)
		return
	end
	local dir = d.Unit
	local side = if math.abs(dir.Y) > 0.99 then Vector3.new(1, 0, 0) else dir:Cross(Vector3.new(0, 1, 0)).Unit
	p.Size = Vector3.new(d.Magnitude, width, width)
	p.CFrame = Kit.Origin * CFrame.fromMatrix((a + b) / 2, dir, side:Cross(dir), side)
	p.Color = color
	p.Transparency = 1 - alpha
end

-- soft beam from a to b made of a "shaft" or "ray" card (a ray is bright at a, gone at b), turned to the camera
local function softLine(c: any, camCF: CFrame, a: Vector3, b: Vector3, width: number, color: Color3, alpha: number)
	local wa, wb = (Kit.Origin * CFrame.new(a)).Position, (Kit.Origin * CFrame.new(b)).Position
	local d = wb - wa
	if d.Magnitude < 0.1 then
		placeCard(c, Kit.Origin, 0, 0, color, 0)
		return
	end
	local up, mid = d.Unit, (wa + wb) / 2
	local right = up:Cross(camCF.Position - mid)
	if right.Magnitude < 0.001 then
		right = up:Cross(Vector3.new(0.3, 0.2, 1))
	end
	right = right.Unit
	-- front side (-Z) towards the camera
	placeCard(c, CFrame.fromMatrix(mid, right * -1, up, (right * -1):Cross(up)), width, d.Magnitude, color, alpha)
end

-- flat text in the world (one line, scaled to the sheet). Reads correctly from its front side (-Z).
local function newText(parent: Instance, text: string, color: Color3, outline: Color3?): any
	local p = newPart(parent, "Text", "Block", WHITE, Enum.Material.SmoothPlastic)
	p.Transparency = 1
	p:SetAttribute("Soft", "text")
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.LightInfluence = 0
	sg.MaxDistance = 0 -- no limit: the default stops drawing at 1000 studs, and the sky stands farther away
	sg.Brightness = 1.5
	sg.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	sg.CanvasSize = Vector2.new(math.clamp(#text * 60, 100, 800), 100)
	sg.Parent = p
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = UDim2.fromScale(1, 1)
	l.Font = Enum.Font.LuckiestGuy
	l.Text = text
	l.TextScaled = true
	l.TextColor3 = color
	l.Parent = sg
	local s = Instance.new("UIStroke")
	s.Color = outline or Color3.fromRGB(20, 12, 36)
	s.Thickness = 5
	s.Parent = l
	return { Part = p, Gui = sg, Label = l, Stroke = s }
end

local function placeText(c: any, cf: CFrame, w: number, h: number, alpha: number)
	if alpha <= 0.01 or w <= 0.1 or h <= 0.1 then
		c.Gui.Enabled = false
		return
	end
	c.Gui.Enabled = true
	c.Part.Size = Vector3.new(w, h, 0.05)
	c.Part.CFrame = Kit.Origin * cf
	alpha = math.floor(alpha * 20 + 0.5) / 20
	if c.Alpha ~= alpha then
		c.Alpha = alpha
		c.Label.TextTransparency = 1 - alpha
		c.Stroke.Transparency = 1 - alpha
	end
end

Kit.span, Kit.smooth, Kit.outCubic, Kit.outBack, Kit.lerp, Kit.hash, Kit.UPRIGHT = span, smooth, outCubic, outBack, lerp, hash, UPRIGHT
Kit.newPart, Kit.newCard, Kit.placeCard, Kit.placeShaft, Kit.placeBeam = newPart, newCard, placeCard, placeShaft, placeBeam
Kit.newCircle, Kit.placeCircle, Kit.hide = newCircle, placeCircle, hide
Kit.put, Kit.solid, Kit.glow, Kit.line, Kit.softLine, Kit.newText, Kit.placeText = put, solid, glow, line, softLine, newText, placeText

return Kit
