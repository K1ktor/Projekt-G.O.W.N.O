-- MapService (agent B)
-- Builds the whole content-creator city from code at Init:
-- ground, octagonal ring roads + radial avenues (lane markings, sidewalks, crosswalks),
-- central spawn plaza with the CRATE SHOP, 8 player plots in a ring, decorative buildings,
-- "VIRALO HQ" tower, trees, lamps, billboards, car ramps/jumps, stunt park, explosive barrels, lighting.
--
-- Public API (works with both "." and ":" calls):
--   MapService.GetPlotModels() -> {Model}          -- Plot1..Plot8 in index order
--   MapService.GetCrateSpawnPoints() -> {Vector3}  -- road-surface points (y = 0.3), never inside plots/plaza
--   MapService.GetRandomRoadPoint() -> Vector3     -- random point on a ring road / avenue (y = 0.3)
--   MapService.GetPlazaCFrame() -> CFrame          -- safe standing CFrame above the plaza SpawnLocation
--   MapService.GetPlotCFrame(index) -> CFrame?     -- extra: Base CFrame of plot <index>
--
-- Plot geometry (see also final report):
--   Plot i (1..8) center = (220*cos((i-1)*45deg), 0.5, 220*sin((i-1)*45deg)).
--   Base = 80x1x80, CFrame = CFrame.lookAt(center, center + outwardDir) -> local +Z points to the plaza.
--   Base top surface at world Y = 1.0.
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local MapService = {}

----------------------------------------------------------------------
-- Layout constants
----------------------------------------------------------------------
local PLOT_COUNT = 8
local PLOT_RADIUS = 220
local PLOT_SIZE = 80
local PLOT_HALF = PLOT_SIZE / 2
local BASE_Y = 0.5 -- Base center Y (Base spans 0..1)
local WALL_HEIGHT = 9

local PLAZA_RADIUS = 75
local INNER_A = 125 -- inner ring road apothem (octagon)
local OUTER_A = 330 -- outer ring road apothem
local RING_W = 26
local AVENUE_W = 24
local DRIVE_W = 24
local AVENUE_START = 70
local AVENUE_END = 470
local MAP_HALF = 500
local ROAD_TOP = 0.3
local SIDEWALK_TOP = 0.2
local SIDEWALK_EXTRA = 6

local TAN225 = math.tan(math.rad(22.5))
local COS225 = math.cos(math.rad(22.5))

local SHOP_CENTER = Vector3.new(0, 0.5, -45) -- on plaza (plaza top Y = 0.5)
local SPAWN_POS = Vector3.new(0, 1, 30)

----------------------------------------------------------------------
-- Palette
----------------------------------------------------------------------
local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local GRASS = rgb(110, 200, 95)
local ROAD = rgb(52, 54, 66)
local SIDEWALK = rgb(205, 205, 215)
local DASH = rgb(255, 215, 60)
local WHITE = rgb(245, 245, 250)
local GLASS = rgb(130, 210, 255)
local TRUNK = rgb(120, 80, 50)
local LAMP_POLE = rgb(60, 62, 75)
local LAMP_HEAD = rgb(255, 240, 190)
local RAMP = rgb(255, 150, 40)
local RAMP2 = rgb(255, 80, 140)
local BARREL = rgb(220, 40, 30)

local PLOT_COLORS = {
	rgb(255, 105, 140),
	rgb(255, 165, 60),
	rgb(255, 220, 70),
	rgb(90, 210, 110),
	rgb(70, 200, 230),
	rgb(90, 130, 255),
	rgb(170, 100, 255),
	rgb(240, 100, 220),
}

local BUILDING_COLORS = {
	rgb(255, 170, 190),
	rgb(255, 205, 140),
	rgb(255, 240, 160),
	rgb(170, 235, 180),
	rgb(160, 220, 255),
	rgb(190, 180, 255),
	rgb(240, 180, 255),
	rgb(250, 250, 250),
	rgb(120, 130, 160),
	rgb(255, 130, 110),
}

local TREE_COLORS = { rgb(70, 170, 70), rgb(90, 190, 80), rgb(60, 150, 90), rgb(120, 200, 70) }

local TRENDING = {
	"#1 TRENDING: CRATE SEASON",
	"GO VIRAL TODAY!",
	"1M SUBS CLUB",
	"LIKE & SUBSCRIBE",
	"STREAMFEST 2026",
	"NEW: VIRAL CRATE",
	"SMASH THAT BELL",
	"LIVE NOW",
	"#AURA +1000",
	"RING LIGHTS 50% OFF",
	"CLOUT COFFEE",
	"BREAKING: SKIBIDI DANCER SPOTTED",
	"TRENDING UP 420%",
	"STAY HYDRATED, CHAT",
	"VIEWS = MONEY",
	"STEAL THE SPOTLIGHT",
	"#RIZZ #MEWING #OHIO",
	"COLLAB HOUSE FOR RENT",
	"WHO STOLE MY STREAMER?",
	"DROP A FOLLOW",
}

----------------------------------------------------------------------
-- State
----------------------------------------------------------------------
local folders: { [string]: Instance } = {}
local plotsFolder: Folder? = nil
local plotModels: { Model } = {}
local plotCFrames: { CFrame } = {}
local crateSpawnPoints: { Vector3 } = {}
local roadSegments: { any } = {} -- {A, B, W, Kind, Dashes}
local randomRoadSegs: { any } = {}
local randomRoadTotal = 0
local rampSpots: { Vector3 } = {}
local barrelSpots: { Vector3 } = {}
local dashSkip: { any } = {}
local plazaCFrame = CFrame.new(0, 5, 30)
local built = false
local partCount = 0
local rng = Random.new(20261213)
local trendIndex = 0

----------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------
local function polar(r: number, deg: number, y: number?): Vector3
	local a = math.rad(deg)
	return Vector3.new(r * math.cos(a), y or 0, r * math.sin(a))
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function newPart(className: string, parent: Instance, size: Vector3, cf: CFrame, color: Color3, opts: { [string]: any }?): BasePart
	local p = Instance.new(className) :: any
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	if opts and opts.Shape then
		p.Shape = opts.Shape
	end
	p.Size = size
	p.CFrame = cf
	p.Color = color
	if opts then
		for k, v in opts do
			if k ~= "Shape" then
				p[k] = v
			end
		end
	end
	p.Parent = parent
	partCount += 1
	return p
end

local function P(parent: Instance, size: Vector3, cf: CFrame, color: Color3, opts: { [string]: any }?): BasePart
	return newPart("Part", parent, size, cf, color, opts)
end

local function Wedge(parent: Instance, size: Vector3, cf: CFrame, color: Color3, opts: { [string]: any }?): BasePart
	return newPart("WedgePart", parent, size, cf, color, opts)
end

-- upright cylinder; pos = center
local function Cyl(parent: Instance, pos: Vector3, height: number, diameter: number, color: Color3, opts: { [string]: any }?): BasePart
	local o = opts or {}
	o.Shape = Enum.PartType.Cylinder
	return P(parent, Vector3.new(height, diameter, diameter), CFrame.new(pos) * CFrame.Angles(0, 0, math.pi / 2), color, o)
end

local function decorOpts(extra: { [string]: any }?): { [string]: any }
	local o = { CanCollide = false, CanQuery = false, CanTouch = false }
	if extra then
		for k, v in extra do
			o[k] = v
		end
	end
	return o
end

local function surfaceText(part: Instance, face: Enum.NormalId, text: string, textColor: Color3, bg: Color3?, ppsOverride: number?): TextLabel
	local sg = Instance.new("SurfaceGui")
	sg.Face = face
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = ppsOverride or 20
	sg.LightInfluence = 0
	sg.MaxDistance = 600
	sg.Parent = part
	local tl = Instance.new("TextLabel")
	tl.Size = UDim2.fromScale(1, 1)
	tl.BackgroundColor3 = bg or Color3.new(0, 0, 0)
	tl.BackgroundTransparency = if bg then 0 else 1
	tl.BorderSizePixel = 0
	tl.Text = text
	tl.TextScaled = true
	tl.Font = Enum.Font.FredokaOne
	tl.TextColor3 = textColor
	tl.TextStrokeTransparency = 0.6
	tl.Parent = sg
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0.04, 0)
	pad.PaddingRight = UDim.new(0.04, 0)
	pad.PaddingTop = UDim.new(0.08, 0)
	pad.PaddingBottom = UDim.new(0.08, 0)
	pad.Parent = tl
	return tl
end

local function nextTrending(): string
	trendIndex = trendIndex % #TRENDING + 1
	return TRENDING[trendIndex]
end

local function folder(name: string, parent: Instance): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

local function isInsidePlot(p: Vector3, margin: number): boolean
	for _, cf in plotCFrames do
		local l = cf:PointToObjectSpace(Vector3.new(p.X, cf.Position.Y, p.Z))
		if math.abs(l.X) < PLOT_HALF + margin and math.abs(l.Z) < PLOT_HALF + margin then
			return true
		end
	end
	return false
end

local function nearAny(p: Vector3, list: { Vector3 }, r: number): boolean
	local fp = flat(p)
	for _, q in list do
		if (flat(q) - fp).Magnitude < r then
			return true
		end
	end
	return false
end

----------------------------------------------------------------------
-- Roads
----------------------------------------------------------------------
-- horizontal strip from a to b (XZ), top at topY
local function strip(parent: Instance, a: Vector3, b: Vector3, width: number, thick: number, topY: number, color: Color3, opts: { [string]: any }?): BasePart
	local y = topY - thick / 2
	local fa = Vector3.new(a.X, y, a.Z)
	local fb = Vector3.new(b.X, y, b.Z)
	local len = (fb - fa).Magnitude
	return P(parent, Vector3.new(width, thick, len), CFrame.lookAt((fa + fb) / 2, fb), color, opts)
end

local function road(a: Vector3, b: Vector3, width: number, kind: string, dashes: boolean)
	strip(folders.Sidewalks, a, b, width + SIDEWALK_EXTRA * 2, 0.4, SIDEWALK_TOP, SIDEWALK, { Name = "Sidewalk" })
	strip(folders.Roads, a, b, width, 0.5, ROAD_TOP, ROAD, { Name = "Road" })
	table.insert(roadSegments, { A = flat(a), B = flat(b), W = width, Kind = kind, Dashes = dashes })
end

local function isDashSkipped(p: Vector3): boolean
	if flat(p).Magnitude < PLAZA_RADIUS + 6 then
		return true
	end
	for _, s in dashSkip do
		if (flat(s.P) - flat(p)).Magnitude < s.R then
			return true
		end
	end
	return false
end

local function buildDashes()
	for _, seg in roadSegments do
		if seg.Dashes then
			local dir = seg.B - seg.A
			local len = dir.Magnitude
			local u = dir.Unit
			local d = 8
			while d < len - 4 do
				local p = seg.A + u * d
				if not isDashSkipped(p) then
					strip(folders.Markings, p - u * 3, p + u * 3, 0.8, 0.1, ROAD_TOP + 0.06, DASH, decorOpts({ Name = "LaneDash" }))
				end
				d += 16
			end
		end
	end
end

local function crosswalk(center: Vector3, dir: Vector3, width: number)
	local u = flat(dir).Unit
	local perp = Vector3.new(-u.Z, 0, u.X)
	local n = math.floor(width / 4.5)
	for i = 0, n - 1 do
		local off = (i - (n - 1) / 2) * 4.5
		local c = center + perp * off
		strip(folders.Markings, c - u * 3.5, c + u * 3.5, 2.2, 0.1, ROAD_TOP + 0.09, WHITE, decorOpts({ Name = "Crosswalk" }))
	end
end

local function ringRoad(apothem: number, withDriveSkip: boolean)
	for k = 0, 7 do
		local th = k * 45
		local c = polar(apothem, th)
		local a = math.rad(th)
		local t = Vector3.new(-math.sin(a), 0, math.cos(a))
		local hl = apothem * TAN225 + RING_W / 2 + 1
		road(c - t * hl, c + t * hl, RING_W, "Ring", true)
		table.insert(dashSkip, { P = polar(apothem / COS225, th + 22.5), R = RING_W })
		if withDriveSkip then
			table.insert(dashSkip, { P = c, R = DRIVE_W / 2 + 4 })
		end
	end
end

----------------------------------------------------------------------
-- Props
----------------------------------------------------------------------
local function tree(pos: Vector3, scale: number?)
	local s = scale or rng:NextNumber(0.9, 1.3)
	local base = Vector3.new(pos.X, pos.Y, pos.Z)
	Cyl(folders.Props, base + Vector3.new(0, 3 * s, 0), 6 * s, 1.6 * s, TRUNK, { Name = "TreeTrunk" })
	P(
		folders.Props,
		Vector3.new(9, 9, 9) * s,
		CFrame.new(base + Vector3.new(0, 6 * s + 3.5 * s, 0)),
		TREE_COLORS[rng:NextInteger(1, #TREE_COLORS)],
		{ Name = "TreeTop", Shape = Enum.PartType.Ball, CanCollide = false }
	)
end

-- arm points along `toward` (flat direction)
local function lamp(pos: Vector3, toward: Vector3, withLight: boolean?)
	local u = flat(toward).Unit
	local h = 14
	Cyl(folders.Props, pos + Vector3.new(0, h / 2, 0), h, 0.8, LAMP_POLE, { Name = "LampPole" })
	local armCenter = pos + Vector3.new(0, h - 0.3, 0) + u * 2
	P(folders.Props, Vector3.new(0.5, 0.5, 4.5), CFrame.lookAt(armCenter, armCenter + u), LAMP_POLE, decorOpts({ Name = "LampArm" }))
	local headPos = pos + Vector3.new(0, h - 0.8, 0) + u * 4
	local head = P(folders.Props, Vector3.new(1.8, 0.6, 2.4), CFrame.lookAt(headPos, headPos + u), LAMP_HEAD, decorOpts({ Name = "LampHead", Material = Enum.Material.Neon }))
	if withLight then
		local l = Instance.new("PointLight")
		l.Range = 18
		l.Brightness = 0.7
		l.Color = LAMP_HEAD
		l.Parent = head
	end
end

-- standalone billboard facing `faceTo`
local function billboard(pos: Vector3, faceTo: Vector3, w: number, h: number, poleH: number, color: Color3)
	local cf = CFrame.lookAt(Vector3.new(pos.X, 0, pos.Z), Vector3.new(faceTo.X, 0, faceTo.Z))
	for _, x in { -w / 2 + 2, w / 2 - 2 } do
		P(folders.Props, Vector3.new(1, poleH, 1), cf * CFrame.new(x, poleH / 2, 0), LAMP_POLE, { Name = "BillboardPole" })
	end
	local board = P(folders.Props, Vector3.new(w, h, 1), cf * CFrame.new(0, poleH + h / 2, 0), color, { Name = "Billboard" })
	surfaceText(board, Enum.NormalId.Front, nextTrending(), WHITE, color:Lerp(Color3.new(0, 0, 0), 0.25))
	surfaceText(board, Enum.NormalId.Back, nextTrending(), WHITE, color:Lerp(Color3.new(0, 0, 0), 0.4))
end

local function barrel(groundPos: Vector3)
	if isInsidePlot(groundPos, 2) then
		return
	end
	local b = Cyl(folders.Barrels, groundPos + Vector3.new(0, 2, 0), 4, 3, BARREL, { Name = "ExplosiveBarrel" })
	b:SetAttribute("HomeCFrame", b.CFrame)
	table.insert(barrelSpots, groundPos)
end

-- wedge ramp; groundPos at the road surface, travelDir = direction you drive to go UP
local function ramp(groundPos: Vector3, travelDir: Vector3, width: number, height: number, length: number, color: Color3, name: string?): BasePart
	local d = flat(travelDir).Unit
	local center = Vector3.new(groundPos.X, groundPos.Y + height / 2, groundPos.Z)
	-- WedgePart: high edge is at local +Z, so +Z must equal travel direction
	local w = Wedge(folders.Ramps, Vector3.new(width, height, length), CFrame.lookAt(center, center - d), color, { Name = name or "Ramp" })
	table.insert(rampSpots, groundPos)
	return w
end

----------------------------------------------------------------------
-- Buildings
----------------------------------------------------------------------
local function building(pos: Vector3, faceTo: Vector3, w: number, d: number, h: number, color: Color3)
	local model = Instance.new("Model")
	model.Name = "Building"
	local base = CFrame.lookAt(Vector3.new(pos.X, 0, pos.Z), Vector3.new(faceTo.X, 0, faceTo.Z))
	P(model, Vector3.new(w, h, d), base * CFrame.new(0, h / 2, 0), color, { Name = "Body" })
	local dark = color:Lerp(Color3.new(0, 0, 0), 0.35)
	P(model, Vector3.new(w + 1.5, 1.2, d + 1.5), base * CFrame.new(0, h + 0.6, 0), dark, decorOpts({ Name = "RoofTrim" }))
	-- glass strips (front + back)
	local strips = if w >= 24 then 3 else 2
	local stripH = h - 12
	for i = 1, strips do
		local x = (i - (strips + 1) / 2) * (w / strips)
		local sw = w / strips * 0.6
		for _, z in { -d / 2 - 0.2, d / 2 + 0.2 } do
			P(model, Vector3.new(sw, stripH, 0.5), base * CFrame.new(x, 9 + stripH / 2, z), GLASS, decorOpts({ Name = "Windows", Material = Enum.Material.Glass, Reflectance = 0.15, Transparency = 0.1 }))
		end
	end
	-- door + awning
	P(model, Vector3.new(6, 7, 0.5), base * CFrame.new(0, 3.5, -d / 2 - 0.2), dark, decorOpts({ Name = "Door" }))
	P(model, Vector3.new(10, 0.6, 3), base * CFrame.new(0, 7.6, -d / 2 - 1.5), PLOT_COLORS[rng:NextInteger(1, #PLOT_COLORS)], decorOpts({ Name = "Awning" }))
	-- rooftop extra
	local r = rng:NextInteger(1, 3)
	if r == 1 then
		P(model, Vector3.new(6, 3, 5), base * CFrame.new(rng:NextNumber(-w / 4, w / 4), h + 2.7, rng:NextNumber(-d / 4, d / 4)), rgb(170, 170, 180), decorOpts({ Name = "AC" }))
	elseif r == 2 then
		local top = base * CFrame.new(w / 4, h + 1.2, 0)
		Cyl(model, (top * CFrame.new(0, 6, 0)).Position, 12, 0.6, LAMP_POLE, decorOpts({ Name = "Antenna" }))
		P(model, Vector3.new(1.4, 1.4, 1.4), top * CFrame.new(0, 12.5, 0), rgb(255, 60, 60), decorOpts({ Name = "AntennaTip", Material = Enum.Material.Neon, Shape = Enum.PartType.Ball }))
	else
		local bw = math.min(w - 2, 22)
		local board = P(model, Vector3.new(bw, 7, 0.8), base * CFrame.new(0, h + 1.2 + 4.5, -d / 4), PLOT_COLORS[rng:NextInteger(1, #PLOT_COLORS)], decorOpts({ Name = "RoofBillboard" }))
		surfaceText(board, Enum.NormalId.Front, nextTrending(), WHITE, nil)
	end
	model.Parent = folders.Buildings
end

local function hqTower(pos: Vector3)
	local model = Instance.new("Model")
	model.Name = "ViraloHQ"
	local base = CFrame.lookAt(Vector3.new(pos.X, 0, pos.Z), Vector3.new(0, 0, 0))
	local tiers = {
		{ s = Vector3.new(64, 14, 64), c = rgb(245, 245, 255) },
		{ s = Vector3.new(46, 70, 46), c = rgb(40, 40, 65) },
		{ s = Vector3.new(36, 50, 36), c = rgb(55, 50, 90) },
		{ s = Vector3.new(26, 30, 26), c = rgb(70, 60, 120) },
	}
	local y = 0
	for i, t in tiers do
		P(model, t.s, base * CFrame.new(0, y + t.s.Y / 2, 0), t.c, { Name = "Tier" .. i })
		if i >= 2 then
			-- neon corner pillars
			for _, sx in { -1, 1 } do
				for _, sz in { -1, 1 } do
					P(model, Vector3.new(1.2, t.s.Y, 1.2), base * CFrame.new(sx * (t.s.X / 2 + 0.2), y + t.s.Y / 2, sz * (t.s.Z / 2 + 0.2)), if (sx * sz) > 0 then rgb(255, 0, 170) else rgb(0, 230, 255), decorOpts({ Name = "Neon", Material = Enum.Material.Neon }))
				end
			end
			-- neon cap ring
			P(model, Vector3.new(t.s.X + 1, 1, t.s.Z + 1), base * CFrame.new(0, y + t.s.Y, 0), rgb(255, 0, 170), decorOpts({ Name = "NeonCap", Material = Enum.Material.Neon }))
		end
		y += t.s.Y
	end
	Cyl(model, (base * CFrame.new(0, y + 20, 0)).Position, 40, 2.5, rgb(220, 220, 230), { Name = "Spire" })
	P(model, Vector3.new(4, 4, 4), base * CFrame.new(0, y + 42, 0), rgb(255, 40, 90), decorOpts({ Name = "SpireTip", Material = Enum.Material.Neon, Shape = Enum.PartType.Ball }))
	-- giant screens on the front (front = -Z faces plaza)
	local screen = P(model, Vector3.new(40, 26, 1), base * CFrame.new(0, 14 + 40, -23.8), rgb(15, 15, 25), decorOpts({ Name = "Screen" }))
	surfaceText(screen, Enum.NormalId.Front, "VIRALO HQ", rgb(255, 255, 255), rgb(255, 0, 140), 12)
	local screen2 = P(model, Vector3.new(30, 18, 1), base * CFrame.new(0, 14 + 70 + 25, -18.8), rgb(15, 15, 25), decorOpts({ Name = "Screen2" }))
	surfaceText(screen2, Enum.NormalId.Front, "TRENDING NOW: #CrateSeason", rgb(255, 240, 120), rgb(20, 20, 40), 12)
	local logo = P(model, Vector3.new(30, 10, 1), base * CFrame.new(0, 7, -32.6), rgb(255, 30, 80), decorOpts({ Name = "Logo" }))
	surfaceText(logo, Enum.NormalId.Front, "▶ VIRALO  - 10B views served", WHITE, rgb(255, 30, 80))
	model.Parent = folders.Buildings
end

----------------------------------------------------------------------
-- Plaza + shop
----------------------------------------------------------------------
local function buildPlaza()
	local f = folders.Plaza
	-- discs (cylinder axis is X -> rotate to vertical)
	local function disc(diameter: number, top: number, thick: number, color: Color3, name: string, opts: { [string]: any }?)
		local o = opts or {}
		o.Name = name
		Cyl(f, Vector3.new(0, top - thick / 2, 0), thick, diameter, color, o)
	end
	disc(PLAZA_RADIUS * 2 + 6, 0.45, 1, rgb(255, 120, 170), "PlazaTrim")
	disc(PLAZA_RADIUS * 2, 0.5, 1, rgb(250, 235, 215), "PlazaFloor")
	disc(64, 0.55, 1, rgb(190, 160, 255), "PlazaInner")
	disc(20, 0.6, 1, rgb(255, 210, 90), "PlazaCenter")

	-- monument: pedestal + giant play button screen
	Cyl(f, Vector3.new(0, 2.1, 0), 3, 14, rgb(255, 255, 255), { Name = "MonumentBase" })
	P(f, Vector3.new(2, 10, 2), CFrame.new(0, 8.6, 0), LAMP_POLE, { Name = "MonumentPole" })
	local screen = P(f, Vector3.new(24, 14, 2), CFrame.new(0, 20.6, 0), rgb(255, 30, 70), { Name = "MonumentScreen" })
	surfaceText(screen, Enum.NormalId.Front, "▶", WHITE, nil)
	surfaceText(screen, Enum.NormalId.Back, "▶", WHITE, nil)
	surfaceText(screen, Enum.NormalId.Left, "LIVE", WHITE, rgb(200, 0, 50))
	surfaceText(screen, Enum.NormalId.Right, "LIVE", WHITE, rgb(200, 0, 50))
	local bbg = Instance.new("BillboardGui")
	bbg.Size = UDim2.fromScale(40, 8)
	bbg.StudsOffset = Vector3.new(0, 13, 0)
	bbg.LightInfluence = 0
	bbg.MaxDistance = 400
	bbg.Parent = screen
	local title = Instance.new("TextLabel")
	title.Size = UDim2.fromScale(1, 1)
	title.BackgroundTransparency = 1
	title.Text = "INFLUENCER CITY"
	title.TextScaled = true
	title.Font = Enum.Font.FredokaOne
	title.TextColor3 = rgb(255, 230, 90)
	title.Parent = bbg
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 3
	stroke.Color = rgb(120, 0, 80)
	stroke.Parent = title

	-- spawn
	for _, child in Workspace:GetChildren() do
		if child:IsA("SpawnLocation") then
			child:Destroy()
		end
	end
	local spawn = newPart("SpawnLocation", f, Vector3.new(12, 1, 12), CFrame.new(SPAWN_POS), rgb(120, 230, 255), { Name = "PlazaSpawn" }) :: any
	spawn.Neutral = true
	spawn.Duration = 3
	spawn.AllowTeamChangeOnTouch = false
	plazaCFrame = CFrame.lookAt(SPAWN_POS + Vector3.new(0, 4, 0), Vector3.new(0, SPAWN_POS.Y + 4, 0))

	-- benches + plaza trees + plaza lamps
	for k = 0, 7 do
		local th = k * 45
		if th ~= 270 and th ~= 90 then
			tree(polar(58, th, 0.5), 1.2)
		end
		if k ~= 5 and k ~= 6 then -- not inside the shop area
			local bp = polar(48, th + 22.5, 0.5)
			local bcf = CFrame.lookAt(bp, Vector3.new(0, 0.5, 0))
			P(f, Vector3.new(7, 0.6, 2.4), bcf * CFrame.new(0, 1.6, 0), rgb(170, 110, 70), { Name = "BenchSeat" })
			P(f, Vector3.new(7, 2, 0.5), bcf * CFrame.new(0, 2.6, 1.2), rgb(170, 110, 70), decorOpts({ Name = "BenchBack" }))
		end
		for _, s in { -1, 1 } do
			local lp = polar(PLAZA_RADIUS - 3, th + 22.5 + s * 11, 0.5)
			lamp(lp, Vector3.new(0, 0, 0) - lp, k % 2 == 0)
		end
	end
end

local function buildShop()
	local f = folders.Shop
	local S = SHOP_CENTER
	P(f, Vector3.new(46, 0.3, 30), CFrame.new(S + Vector3.new(0, 0.15, -2)), rgb(150, 90, 255), { Name = "ShopFloor" })
	local wall = P(f, Vector3.new(46, 15, 2), CFrame.new(S + Vector3.new(0, 7.5, -16)), rgb(60, 30, 110), { Name = "ShopWall" })
	surfaceText(wall, Enum.NormalId.Back, "CRATE SHOP", rgb(255, 230, 80), nil, 14)
	-- striped awning
	for i = 0, 5 do
		local x = -23 + 46 / 12 + i * 46 / 6
		P(f, Vector3.new(46 / 6, 0.5, 10), CFrame.new(S + Vector3.new(x, 14, -11)) * CFrame.Angles(math.rad(-18), 0, 0), if i % 2 == 0 then rgb(255, 80, 150) else WHITE, decorOpts({ Name = "Awning" }))
	end
	-- counter
	P(f, Vector3.new(22, 3.4, 3), CFrame.new(S + Vector3.new(0, 2, -8)), rgb(255, 200, 60), { Name = "Counter" })
	P(f, Vector3.new(23, 0.4, 3.6), CFrame.new(S + Vector3.new(0, 3.9, -8)), WHITE, { Name = "CounterTop" })

	-- 12 display pedestals in two arcs
	local sorted = table.clone(Config.CrateList)
	table.sort(sorted, function(a, b)
		return a.Order < b.Order
	end)
	local angles = { 140, 156, 172, 188, 204, 220, 40, 24, 8, -8, -24, -40 }
	for i, crate in sorted do
		local ang = angles[i]
		if not ang then
			break
		end
		local rel = polar(30, ang)
		local gp = Vector3.new(S.X + rel.X, S.Y, S.Z + rel.Z)
		Cyl(f, gp + Vector3.new(0, 1.5, 0), 3, 6, rgb(245, 245, 255), { Name = "Pedestal" })
		Cyl(f, gp + Vector3.new(0, 3.1, 0), 0.2, 6.4, crate.Color, decorOpts({ Name = "PedestalRing", Material = Enum.Material.Neon }))
		local box = P(f, Vector3.new(3.6, 3.6, 3.6), CFrame.new(gp + Vector3.new(0, 5.2, 0)) * CFrame.Angles(0, math.rad(45), 0), crate.Color, { Name = "DisplayCrate", Material = Enum.Material.SmoothPlastic, Reflectance = if crate.Order >= 5 then 0.15 else 0 })
		box:SetAttribute("CrateId", crate.Id)
		local g = Instance.new("BillboardGui")
		g.Size = UDim2.fromScale(8, 2.6)
		g.StudsOffset = Vector3.new(0, 3.6, 0)
		g.LightInfluence = 0
		g.MaxDistance = 90
		g.Parent = box
		local t = Instance.new("TextLabel")
		t.Size = UDim2.fromScale(1, 1)
		t.BackgroundTransparency = 1
		t.TextScaled = true
		t.Font = Enum.Font.FredokaOne
		t.TextColor3 = WHITE
		t.TextStrokeTransparency = 0.2
		local price = if crate.RobuxProduct then "ROBUX" else ("$" .. Config.FormatNumber(crate.Price))
		t.Text = crate.Name .. "\n" .. price
		t.Parent = g
	end

	-- ShopZone: invisible walk-in area in front of the counter
	local zone = P(f, Vector3.new(40, 10, 20), CFrame.new(S + Vector3.new(0, 5, 2)), rgb(255, 230, 80), { Name = "ShopZone", Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = true })
	local g = Instance.new("BillboardGui")
	g.Name = "ShopBillboard"
	g.Size = UDim2.fromScale(30, 7)
	g.StudsOffset = Vector3.new(0, 15, -14)
	g.LightInfluence = 0
	g.MaxDistance = 350
	g.Parent = zone
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Text = "📦 CRATE SHOP"
	t.TextScaled = true
	t.Font = Enum.Font.FredokaOne
	t.TextColor3 = rgb(255, 230, 80)
	t.Parent = g
	local st = Instance.new("UIStroke")
	st.Thickness = 3
	st.Color = rgb(90, 0, 140)
	st.Parent = t
end

----------------------------------------------------------------------
-- Plots
----------------------------------------------------------------------
local function buildPlot(i: number)
	local theta = (i - 1) * 360 / PLOT_COUNT
	local a = math.rad(theta)
	local outward = Vector3.new(math.cos(a), 0, math.sin(a))
	local center = Vector3.new(PLOT_RADIUS * outward.X, BASE_Y, PLOT_RADIUS * outward.Z)
	local cf = CFrame.lookAt(center, center + outward) -- local +Z = towards plaza
	local accent = PLOT_COLORS[(i - 1) % #PLOT_COLORS + 1]

	local model = Instance.new("Model")
	model.Name = "Plot" .. i
	model:SetAttribute("Index", i)
	model:SetAttribute("PlotColor", accent)

	local base = P(model, Vector3.new(PLOT_SIZE, 1, PLOT_SIZE), cf, accent:Lerp(WHITE, 0.75), { Name = "Base" })
	model.PrimaryPart = base

	-- walls with gate opening at the front (local Z = 30)
	local walls = folder("Walls", model)
	local wy = 0.5 + WALL_HEIGHT / 2
	local wallOpts = function()
		return { Name = "Wall", Transparency = 0.35, Material = Enum.Material.SmoothPlastic }
	end
	local wallColor = accent:Lerp(WHITE, 0.2)
	P(walls, Vector3.new(PLOT_SIZE, WALL_HEIGHT, 1), cf * CFrame.new(0, wy, -PLOT_HALF + 0.5), wallColor, wallOpts())
	for _, sx in { -1, 1 } do
		-- side walls from Z=-39 to Z=30.5 (fit between back wall and the front walls' ends -> no coplanar faces)
		P(walls, Vector3.new(1, WALL_HEIGHT, 69.5), cf * CFrame.new(sx * (PLOT_HALF - 0.5), wy, -4.25), wallColor, wallOpts())
		-- front walls from |X|=15 to 39 at Z=30
		P(walls, Vector3.new(24, WALL_HEIGHT, 1), cf * CFrame.new(sx * 27, wy, 30), wallColor, wallOpts())
		-- neon rails (side rails slightly lower than back/front rails so overlapping corners never share a face)
		P(walls, Vector3.new(1.2, 0.6, 70), cf * CFrame.new(sx * (PLOT_HALF - 0.5), 0.5 + WALL_HEIGHT + 0.25, -5), accent, decorOpts({ Name = "Rail", Material = Enum.Material.Neon }))
		P(walls, Vector3.new(24, 0.6, 1.2), cf * CFrame.new(sx * 27, 0.5 + WALL_HEIGHT + 0.3, 30), accent, decorOpts({ Name = "Rail", Material = Enum.Material.Neon }))
		-- arch pillars (X = +-13.5, 3 wide) so the gate opening is X in [-12, 12]
		P(walls, Vector3.new(3, 22, 3), cf * CFrame.new(sx * 13.5, 0.5 + 11, 30), accent:Lerp(Color3.new(0, 0, 0), 0.2), { Name = "Pillar" })
	end
	P(walls, Vector3.new(PLOT_SIZE, 0.6, 1.2), cf * CFrame.new(0, 0.5 + WALL_HEIGHT + 0.3, -PLOT_HALF + 0.5), accent, decorOpts({ Name = "Rail", Material = Enum.Material.Neon }))

	-- sign on top of the arch, readable from the plaza side (+Z face = Back)
	local sign = P(model, Vector3.new(24, 5, 1), cf * CFrame.new(0, 20.5, 30), rgb(30, 30, 45), { Name = "Sign" })
	local sg = Instance.new("SurfaceGui")
	sg.Name = "SurfaceGui"
	sg.Face = Enum.NormalId.Back
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 25
	sg.LightInfluence = 0
	sg.MaxDistance = 500
	sg.Parent = sign
	local owner = Instance.new("TextLabel")
	owner.Name = "OwnerLabel"
	owner.Size = UDim2.fromScale(1, 1)
	owner.BackgroundColor3 = accent:Lerp(Color3.new(0, 0, 0), 0.3)
	owner.BorderSizePixel = 0
	owner.Text = "Empty Plot"
	owner.TextScaled = true
	owner.Font = Enum.Font.FredokaOne
	owner.TextColor3 = WHITE
	owner.TextStrokeTransparency = 0.4
	owner.Parent = sg
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0.05, 0)
	pad.PaddingRight = UDim.new(0.05, 0)
	pad.PaddingTop = UDim.new(0.1, 0)
	pad.PaddingBottom = UDim.new(0.1, 0)
	pad.Parent = owner

	-- owner spawn pad (between collector and gate)
	P(model, Vector3.new(6, 0.2, 4), cf * CFrame.new(0, 0.8, 26), WHITE, { Name = "Spawn", Transparency = 0.6, CanCollide = false, CanQuery = false, CanTouch = false })

	-- cash collector pad
	P(model, Vector3.new(6, 1, 6), cf * CFrame.new(0, 0.5, 20), rgb(40, 220, 90), { Name = "Collector", Material = Enum.Material.Neon })

	-- entrance zone at gate line
	P(model, Vector3.new(24, 12, 2), cf * CFrame.new(0, 6.5, 30), rgb(255, 255, 255), { Name = "Entrance", Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = true })

	model.Parent = plotsFolder
	plotModels[i] = model
	plotCFrames[i] = cf

	-- entrance ramp from driveway (road top 0.3) up to base top (1.0); outside the plot (local Z 40..44)
	local rampCF = cf * CFrame.new(0, (ROAD_TOP + 0.35) - BASE_Y, PLOT_HALF + 2) * CFrame.Angles(0, math.pi, 0)
	Wedge(folders.Roads, Vector3.new(DRIVE_W, 0.7, 4), rampCF, ROAD, { Name = "PlotRamp" })

	-- driveway from inner ring to the plot front
	road(polar(INNER_A + 4, theta), polar(PLOT_RADIUS - PLOT_HALF + 1, theta), DRIVE_W, "Drive", false)
end

----------------------------------------------------------------------
-- Stunt park
----------------------------------------------------------------------
local function buildStuntPark(theta: number)
	local center = polar(440, theta)
	local cf = CFrame.lookAt(center, Vector3.new(0, 0, 0)) -- LookVector -> plaza, local +Z = outward
	local f = folders.Ramps
	P(f, Vector3.new(120, 0.4, 130), cf * CFrame.new(0, 0.1, 0), rgb(180, 180, 190), { Name = "StuntFloor" })
	-- mega ramp + tower
	P(f, Vector3.new(22, 24, 20), cf * CFrame.new(0, 12, 50), rgb(90, 90, 110), { Name = "RampTower" })
	Wedge(f, Vector3.new(22, 24, 60), cf * CFrame.new(0, 12, 10), RAMP2, { Name = "MegaRamp" })
	local sign = P(f, Vector3.new(30, 8, 1), cf * CFrame.new(0, 32, 59), rgb(255, 0, 140), { Name = "StuntSign" })
	surfaceText(sign, Enum.NormalId.Front, "STUNT PARK", WHITE, rgb(255, 0, 140))
	table.insert(rampSpots, (cf * CFrame.new(0, 0, 25)).Position)
	-- kickers & a gap jump
	for _, sx in { -1, 1 } do
		local p1 = (cf * CFrame.new(sx * 42, 0, -50)).Position
		ramp(Vector3.new(p1.X, 0.3, p1.Z), -cf.LookVector, 16, 6, 18, RAMP, "Kicker")
		local p2 = (cf * CFrame.new(sx * 42, 0, -10)).Position
		ramp(Vector3.new(p2.X, 0.3, p2.Z), cf.LookVector, 16, 6, 18, RAMP, "Landing")
	end
	-- barrels
	for _, off in { Vector3.new(-18, 0, -50), Vector3.new(18, 0, -50), Vector3.new(-45, 0, 35), Vector3.new(45, 0, 35) } do
		local p = (cf * CFrame.new(off)).Position
		barrel(Vector3.new(p.X, 0.3, p.Z))
	end
end

----------------------------------------------------------------------
-- Lighting
----------------------------------------------------------------------
local function findOrCreate(className: string, parent: Instance): any
	local inst = parent:FindFirstChildOfClass(className)
	if not inst then
		inst = Instance.new(className)
		inst.Parent = parent
	end
	return inst
end

local function setupLighting()
	Lighting.ClockTime = 14.5
	Lighting.Brightness = 2
	Lighting.Ambient = rgb(95, 95, 110)
	Lighting.OutdoorAmbient = rgb(128, 126, 142)
	Lighting.GlobalShadows = true
	Lighting.EnvironmentDiffuseScale = 0.35
	Lighting.EnvironmentSpecularScale = 0.25
	Lighting.ExposureCompensation = -0.2
	pcall(function()
		Lighting.ShadowSoftness = 0.3
	end)

	local atm = findOrCreate("Atmosphere", Lighting)
	atm.Density = 0.27
	atm.Offset = 0.15
	atm.Color = rgb(210, 200, 255)
	atm.Decay = rgb(255, 170, 200)
	atm.Glare = 0
	atm.Haze = 0.8

	local cc = findOrCreate("ColorCorrectionEffect", Lighting)
	cc.Saturation = 0.15
	cc.Contrast = 0.04
	cc.Brightness = 0
	cc.TintColor = rgb(255, 250, 250)

	local bloom = findOrCreate("BloomEffect", Lighting)
	-- subtle bloom: only the brightest neon glows a little (no washed-out halos around lights)
	bloom.Intensity = 0.25
	bloom.Size = 14
	bloom.Threshold = 2

	local rays = findOrCreate("SunRaysEffect", Lighting)
	rays.Intensity = 0.02
	rays.Spread = 0.8
end

----------------------------------------------------------------------
-- Build
----------------------------------------------------------------------
local function buildWorld()
	local old = Workspace:FindFirstChild("Map")
	if old then
		old:Destroy()
	end
	local oldPlots = Workspace:FindFirstChild("Plots")
	if oldPlots then
		oldPlots:Destroy()
	end
	local bp = Workspace:FindFirstChild("Baseplate")
	if bp then
		bp:Destroy()
	end

	local map = Instance.new("Folder")
	map.Name = "Map"
	for _, n in { "Ground", "Roads", "Sidewalks", "Markings", "Plaza", "Shop", "Buildings", "Props", "Ramps", "Barrels" } do
		folders[n] = folder(n, map)
	end
	plotsFolder = Instance.new("Folder")
	;(plotsFolder :: Folder).Name = "Plots"

	-- ground + invisible borders
	P(folders.Ground, Vector3.new(MAP_HALF * 2, 2, MAP_HALF * 2), CFrame.new(0, -1, 0), GRASS, { Name = "Ground", Material = Enum.Material.Grass })
	for _, d in { Vector3.new(1, 0, 0), Vector3.new(-1, 0, 0), Vector3.new(0, 0, 1), Vector3.new(0, 0, -1) } do
		local size = if d.X ~= 0 then Vector3.new(4, 120, MAP_HALF * 2) else Vector3.new(MAP_HALF * 2, 120, 4)
		P(folders.Ground, size, CFrame.new(d * (MAP_HALF + 2) + Vector3.new(0, 60, 0)), WHITE, { Name = "Border", Transparency = 1, CanQuery = false })
	end
	-- low decorative fence on the border
	for _, d in { Vector3.new(1, 0, 0), Vector3.new(-1, 0, 0), Vector3.new(0, 0, 1), Vector3.new(0, 0, -1) } do
		local size = if d.X ~= 0 then Vector3.new(2, 3, MAP_HALF * 2) else Vector3.new(MAP_HALF * 2, 3, 2)
		P(folders.Ground, size, CFrame.new(d * (MAP_HALF - 1) + Vector3.new(0, 1.5, 0)), rgb(255, 120, 170), { Name = "BorderFence" })
	end

	-- plots first (other placement checks need plotCFrames)
	for i = 1, PLOT_COUNT do
		buildPlot(i)
	end

	-- ring roads
	ringRoad(INNER_A, true)
	ringRoad(OUTER_A, false)

	-- radial avenues between plots + jumps
	for j = 0, 7 do
		local phi = 22.5 + j * 45
		local a = polar(AVENUE_START, phi)
		local b = polar(AVENUE_END, phi)
		road(a, b, AVENUE_W, "Avenue", true)
		local u = flat(b - a).Unit
		crosswalk(polar(PLAZA_RADIUS + 7, phi, 0), u, AVENUE_W)
		-- gap jump (bidirectional) between plots
		ramp(polar(208, phi, ROAD_TOP), u, 14, 4.5, 18, RAMP, "JumpRamp")
		ramp(polar(252, phi, ROAD_TOP), -u, 14, 4.5, 18, RAMP, "JumpRamp")
		table.insert(dashSkip, { P = polar(230, phi), R = 34 })
	end
	-- single kickers on the outer ring
	for _, k in { 0, 2, 4, 6 } do
		local th = k * 45
		local ang = math.rad(th)
		local t = Vector3.new(-math.sin(ang), 0, math.cos(ang))
		local p = polar(OUTER_A, th, ROAD_TOP) + t * 40
		ramp(p, if k % 4 == 0 then t else -t, 14, 5, 20, RAMP2, "Kicker")
		table.insert(dashSkip, { P = p, R = 16 })
	end

	-- plaza + shop
	buildPlaza()
	buildShop()

	-- stunt park (sector 45 deg) and HQ (sector 225 deg)
	buildStuntPark(45)
	hqTower(polar(440, 225))

	-- lane markings
	buildDashes()

	-- trees: between plaza and inner ring, behind plots
	for k = 0, 7 do
		local th = k * 45
		for _, off in { -8, 8 } do
			tree(polar(94, th + off, 0))
		end
		for _, off in { -9, 0, 9 } do
			tree(polar(292, th + off, 0))
		end
	end

	-- lamps along avenues (sidewalk), barrels near avenues
	for j = 0, 7 do
		local phi = 22.5 + j * 45
		local pa = math.rad(phi)
		local u = Vector3.new(math.cos(pa), 0, math.sin(pa))
		local perp = Vector3.new(-u.Z, 0, u.X)
		local idx = 0
		for _, r in { 165, 205, 245, 290, 395, 435 } do
			idx += 1
			local side = if idx % 2 == 0 then 1 else -1
			local p = u * r + perp * side * (AVENUE_W / 2 + 3)
			lamp(Vector3.new(p.X, SIDEWALK_TOP, p.Z), -perp * side, false)
		end
		local side = if j % 2 == 0 then 1 else -1
		local bpos = u * 180 + perp * side * (AVENUE_W / 2 + 3.5)
		barrel(Vector3.new(bpos.X, SIDEWALK_TOP, bpos.Z))
	end
	-- barrels at a few outer ring corners (sidewalk)
	for _, j in { 1, 3, 5, 7 } do
		local phi = 22.5 + j * 45
		local p = polar(OUTER_A / COS225 + RING_W / 2 + 6, phi + 4, SIDEWALK_TOP)
		barrel(p)
	end

	-- outer city: buildings, trees, billboards
	for k = 0, 7 do
		local th = k * 45
		if th ~= 45 and th ~= 225 then
			for _, off in { -14, -5, 5, 14 } do
				local p = polar(395, th + off)
				building(p, Vector3.new(0, 0, 0), rng:NextInteger(20, 30), rng:NextInteger(18, 26), rng:NextInteger(26, 70), BUILDING_COLORS[rng:NextInteger(1, #BUILDING_COLORS)])
			end
			for _, off in { -12, 0, 12 } do
				local p = polar(455, th + off)
				building(p, Vector3.new(0, 0, 0), rng:NextInteger(22, 32), rng:NextInteger(18, 26), rng:NextInteger(40, 110), BUILDING_COLORS[rng:NextInteger(1, #BUILDING_COLORS)])
			end
			if k % 2 == 1 then
				-- diagonal sectors have room toward the map corners
				for _, off in { -9, 9 } do
					building(polar(540, th + off), Vector3.new(0, 0, 0), 30, 26, rng:NextInteger(60, 130), BUILDING_COLORS[rng:NextInteger(1, #BUILDING_COLORS)])
				end
				building(polar(615, th), Vector3.new(0, 0, 0), 34, 30, rng:NextInteger(90, 150), BUILDING_COLORS[rng:NextInteger(1, #BUILDING_COLORS)])
			end
			for _, off in { -18, -9.5, 0, 9.5, 18 } do
				tree(polar(425, th + off, 0))
			end
		elseif th == 225 then
			for _, off in { -15, 15 } do
				building(polar(392, th + off), Vector3.new(0, 0, 0), 24, 20, rng:NextInteger(30, 50), BUILDING_COLORS[rng:NextInteger(1, #BUILDING_COLORS)])
			end
		end
		-- roadside billboard near each avenue (between plots, behind ring of plots)
		local phi = 22.5 + k * 45
		billboard(polar(300, phi + (if k % 2 == 0 then 9 else -9)), Vector3.new(0, 0, 0), 22, 9, 10, PLOT_COLORS[k + 1])
	end

	-- crate spawn points along roads (road surface, y = ROAD_TOP)
	for _, seg in roadSegments do
		if seg.Kind ~= "Drive" then
			local dir = seg.B - seg.A
			local len = dir.Magnitude
			local u = dir.Unit
			local perp = Vector3.new(-u.Z, 0, u.X)
			local step = 26
			local d = step / 2
			while d < len do
				local p = seg.A + u * d + perp * rng:NextNumber(-seg.W / 2 + 4, seg.W / 2 - 4)
				p = Vector3.new(p.X, ROAD_TOP, p.Z)
				if
					flat(p).Magnitude > PLAZA_RADIUS + 6
					and math.abs(p.X) < MAP_HALF - 12
					and math.abs(p.Z) < MAP_HALF - 12
					and not isInsidePlot(p, 6)
					and not nearAny(p, rampSpots, 16)
					and not nearAny(p, barrelSpots, 8)
				then
					table.insert(crateSpawnPoints, p)
				end
				d += step
			end
		end
	end

	-- random road point pool (rings + avenues)
	for _, seg in roadSegments do
		if seg.Kind == "Ring" or seg.Kind == "Avenue" then
			local len = (seg.B - seg.A).Magnitude
			randomRoadTotal += len
			table.insert(randomRoadSegs, { Seg = seg, Cum = randomRoadTotal })
		end
	end

	setupLighting()

	map.Parent = Workspace
	;(plotsFolder :: Folder).Parent = Workspace
	built = true
	print(string.format("[MapService] built map: %d parts, %d plots, %d crate spawn points", partCount, #plotModels, #crateSpawnPoints))
end

----------------------------------------------------------------------
-- Service lifecycle + API
----------------------------------------------------------------------
function MapService:Init()
	if built then
		return
	end
	local ok, err = pcall(buildWorld)
	if not ok then
		warn("[MapService] map build failed: " .. tostring(err))
		built = true
	end
end

function MapService:Start() end

function MapService.GetPlotModels(...: any): { Model }
	return table.clone(plotModels)
end

function MapService.GetCrateSpawnPoints(...: any): { Vector3 }
	return table.clone(crateSpawnPoints)
end

function MapService.GetRandomRoadPoint(...: any): Vector3
	if randomRoadTotal <= 0 then
		return Vector3.new(0, ROAD_TOP, 100)
	end
	local fallback: Vector3? = nil
	for _ = 1, 25 do
		local x = math.random() * randomRoadTotal
		local chosen = randomRoadSegs[#randomRoadSegs].Seg
		for _, e in randomRoadSegs do
			if x <= e.Cum then
				chosen = e.Seg
				break
			end
		end
		local dir = chosen.B - chosen.A
		local u = dir.Unit
		local perp = Vector3.new(-u.Z, 0, u.X)
		local p = chosen.A + dir * math.random() + perp * ((math.random() - 0.5) * chosen.W * 0.5)
		p = Vector3.new(p.X, ROAD_TOP, p.Z)
		fallback = p
		if
			flat(p).Magnitude > PLAZA_RADIUS + 6
			and math.abs(p.X) < MAP_HALF - 12
			and math.abs(p.Z) < MAP_HALF - 12
			and not isInsidePlot(p, 6)
			and not nearAny(p, rampSpots, 16)
		then
			return p
		end
	end
	return fallback or Vector3.new(0, ROAD_TOP, 100)
end

function MapService.GetPlazaCFrame(...: any): CFrame
	return plazaCFrame
end

-- extra helper: Base CFrame of plot index (local +Z faces the plaza)
function MapService.GetPlotCFrame(a: any, b: any): CFrame?
	local idx = if a == MapService then b else a
	return plotCFrames[idx]
end

return MapService
