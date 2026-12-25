-- RaceStart: the start gate of one car race track (Shared/RacePlan): arch over the road, chequered line, parking
-- box with "PARK HERE" on the asphalt and the record board beside the road. Built by RaceService.
-- Build(track, groundY, parent) -> { SetBoard = (columns: { [classId] = text }) -> () }
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Plan = require(ReplicatedStorage.Shared.RacePlan)

local RaceStart = {}

local DARK = Color3.fromRGB(22, 26, 38)
local METAL = Color3.fromRGB(60, 66, 84)
local WHITE = Color3.fromRGB(245, 245, 250)
local BLACK = Color3.fromRGB(18, 18, 24)
local ROAD_TOP = 0.36 -- just above every road layer
local ARCH_H = 19
local BOARD = Vector3.new(30, 13, 0.8)

local function part(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, solid: boolean?, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.CanCollide = solid == true
	p.CanQuery = solid == true
	p.CanTouch = false
	p.CastShadow = solid == true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function gui(p: BasePart, face: Enum.NormalId, pps: number, distance: number): SurfaceGui
	local g = Instance.new("SurfaceGui")
	g.Face = face
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	g.PixelsPerStud = pps
	g.LightInfluence = 0
	g.MaxDistance = distance
	g.Parent = p
	return g
end

local function label(parent: Instance, text: string, color: Color3, pos: UDim2, size: UDim2): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.FredokaOne
	l.TextScaled = true
	l.TextColor3 = color
	l.TextStrokeTransparency = 0.5
	l.Text = text
	l.Position = pos
	l.Size = size
	l.Parent = parent
	return l
end

function RaceStart.Build(track: Plan.Track, groundY: number, parent: Instance)
	local m = Instance.new("Model")
	m.Name = "Race_" .. track.Id
	local pos = Vector3.new(track.Line.X, groundY, track.Line.Y)
	local cf = CFrame.lookAt(pos, pos + Vector3.new(track.Dir.X, 0, track.Dir.Y)) -- -Z = driving direction, +X = right
	local w, col = track.Width, track.Color

	-- arch
	for _, sx in { -1, 1 } do
		local x = sx * (w / 2 + 4)
		part(m, "ArchFoot", Vector3.new(4, 2, 4), cf * CFrame.new(x, 1, 0), DARK, true)
		part(m, "ArchPillar", Vector3.new(2.6, ARCH_H, 2.6), cf * CFrame.new(x, ARCH_H / 2 + 1, 0), METAL, true)
		part(m, "ArchNeon", Vector3.new(0.4, ARCH_H - 2, 0.4), cf * CFrame.new(x - sx * 1.4, ARCH_H / 2 + 1, 1.4), col, false, Enum.Material.Neon)
	end
	local beam = part(m, "ArchBeam", Vector3.new(w + 12, 5, 2), cf * CFrame.new(0, ARCH_H + 3, 0), DARK)
	part(m, "ArchBeamNeon", Vector3.new(w + 12, 0.5, 2.2), cf * CFrame.new(0, ARCH_H + 0.3, 0), col, false, Enum.Material.Neon)
	for _, face in { Enum.NormalId.Back, Enum.NormalId.Front } do
		label(gui(beam, face, 14, 500), ("%s %s %s"):format(track.Emoji, string.upper(track.Name), track.Emoji), col, UDim2.fromScale(0.02, 0.06), UDim2.fromScale(0.96, 0.88))
	end

	-- chequered line: a white strip with black tiles on it
	local tiles = math.floor(w / 4)
	part(m, "StartLine", Vector3.new(w, 0.1, 4), cf * CFrame.new(0, ROAD_TOP, 0), WHITE)
	for i = 0, tiles - 1 do
		local z = if i % 2 == 0 then -1 else 1
		part(m, "StartTile", Vector3.new(w / tiles, 0.12, 2), cf * CFrame.new((i + 0.5) * w / tiles - w / 2, ROAD_TOP + 0.01, z), BLACK)
	end

	-- parking box
	local L, gap = Plan.BoxLength, Plan.BoxGap
	local mid = gap + L / 2
	for _, sx in { -1, 1 } do
		part(m, "BoxEdge", Vector3.new(0.8, 0.12, L), cf * CFrame.new(sx * (w / 2 - 0.6), ROAD_TOP, mid), col, false, Enum.Material.Neon)
	end
	part(m, "BoxEdge", Vector3.new(w - 0.4, 0.12, 0.8), cf * CFrame.new(0, ROAD_TOP, gap + L), col, false, Enum.Material.Neon)
	local floor = part(m, "BoxText", Vector3.new(w - 6, 0.1, 22), cf * CFrame.new(0, ROAD_TOP - 0.02, mid), DARK)
	floor.Transparency = 0.45
	-- the top of a SurfaceGui points to -Z of the part, so drivers read it the right way up
	label(gui(floor, Enum.NormalId.Top, 12, 260), "STOP HERE\nTO RACE", col, UDim2.fromScale(0.04, 0.04), UDim2.fromScale(0.92, 0.92))

	-- record board, turned towards the box
	local at = Plan.Board(track)
	local bcf = (cf - cf.Position + Vector3.new(at.X, groundY, at.Y)) * CFrame.Angles(0, math.rad(track.BoardSide * 28), 0)
	for _, sx in { -1, 1 } do
		part(m, "BoardLeg", Vector3.new(1.2, 5, 1.2), bcf * CFrame.new(sx * 11, 2.5, 0), METAL, true)
	end
	local board = part(m, "RaceBoard", BOARD, bcf * CFrame.new(0, 4 + BOARD.Y / 2, 0), DARK, true)
	part(m, "BoardNeon", Vector3.new(BOARD.X + 0.6, 0.5, 1), bcf * CFrame.new(0, 4.2 + BOARD.Y, 0), col, false, Enum.Material.Neon)
	local g = gui(board, Enum.NormalId.Back, 22, 260)
	label(g, "SERVER RECORDS", col, UDim2.fromScale(0.03, 0.03), UDim2.fromScale(0.94, 0.17))
	local columns: { [string]: TextLabel } = {}
	local classes = Config.Races.Classes
	for i, class in classes do
		local x = (i - 1) / #classes
		label(g, string.upper(class.Name), class.Color, UDim2.fromScale(x + 0.015, 0.22), UDim2.fromScale(1 / #classes - 0.03, 0.12))
		columns[class.Id] = label(g, "", WHITE, UDim2.fromScale(x + 0.015, 0.37), UDim2.fromScale(1 / #classes - 0.03, 0.58))
	end

	m.Parent = parent
	return {
		SetBoard = function(texts: { [string]: string })
			for id, l in columns do
				if l.Text ~= texts[id] then
					l.Text = texts[id] or ""
				end
			end
		end,
	}
end

return RaceStart
