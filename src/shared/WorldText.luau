-- Texts in the 3D world: one set of rules, so the map does not turn into a wall of words.
--   Boards (SurfaceGui): the text is drawn only from where it can be read, from farther away the board is just coloured.
--   Labels over things (BillboardGui): WorldText.Label registers them, client/WorldLabels.client then keeps them from
--   covering each other (the higher Priority stays) and shows the lines marked with WorldText.Detail only up close.
-- A new sign or label in the world goes through this module.
local WorldText = {}

WorldText.Tag = "WorldLabel"

-- who stays when two labels would cover each other
WorldText.Priority = {
	Marker = 100, -- "go here" marker of the local player
	Alert = 90, -- thief, boss, mini-game signs: always drawn
	Event = 60, -- something that is here only for a while
	Place = 50, -- buy circles, drop-off, shops
	Crate = 40,
	Influencer = 30,
	Player = 20,
	Ambient = 10, -- names of passers-by, pets, drones
}

WorldText.NewbieLevel = 5 -- below this level the "how to" lines are shown too

local READ = 30 -- a line of text this many times its own height away is still easy to read on a phone
local MIN_READ, MAX_READ = 40, 260
local LETTER = 0.6 -- width of a letter compared with its height

-- how far away a text that fills a w x h board can be read
function WorldText.ReadDistance(w: number, h: number, text: string): number
	local lines = string.split(text, "\n")
	local longest = 1
	for _, line in lines do
		longest = math.max(longest, utf8.len(line) or #line)
	end
	local height = math.min(h / #lines, w / (longest * LETTER))
	return math.clamp(height * READ, MIN_READ, MAX_READ)
end

-- Limits a board to its reading distance. `reach` > 1 for the few signs people look for from a car (gates, arches).
function WorldText.Sign(gui: SurfaceGui, text: string, reach: number?)
	local part = gui.Parent :: BasePart
	local size, face = part.Size, gui.Face
	local w, h = size.X, size.Y
	if face == Enum.NormalId.Left or face == Enum.NormalId.Right then
		w = size.Z
	elseif face == Enum.NormalId.Top or face == Enum.NormalId.Bottom then
		h = size.Z
	end
	gui.MaxDistance = math.min(WorldText.ReadDistance(w, h, text) * (reach or 1), MAX_READ)
end

-- `always` = never hidden, the others give way. `compact` = height in pixels while the details are hidden (labels whose
-- lines stand on the bottom edge).
function WorldText.Label(gui: BillboardGui, priority: number, always: boolean?, compact: number?)
	gui:SetAttribute("Priority", priority)
	if always then
		gui:SetAttribute("Always", true)
	end
	if compact then
		gui:SetAttribute("Compact", compact)
	end
	gui:AddTag(WorldText.Tag)
end

-- a line that is only shown when the player is within `studs`; `newbie` = only for beginners
function WorldText.Detail(line: GuiObject, studs: number, newbie: boolean?)
	line.Visible = false
	line:SetAttribute("ShowWithin", studs)
	if newbie then
		line:SetAttribute("NewbieOnly", true)
	end
end

----------------------------------------------------------------------
-- Geometry for the client
----------------------------------------------------------------------
export type Rect = { X0: number, Y0: number, X1: number, Y1: number }

-- the point a label hangs on, without StudsOffset
function WorldText.Anchor(gui: BillboardGui): Vector3?
	local at: Instance? = gui.Adornee or gui.Parent
	if not at then
		return nil
	elseif at:IsA("BasePart") then
		return at.Position
	elseif at:IsA("Attachment") then
		return at.WorldPosition
	elseif at:IsA("Model") then
		return at:GetPivot().Position
	end
	return nil
end

-- pixels per stud at a distance from the camera
function WorldText.Scale(camera: Camera, depth: number): number
	return camera.ViewportSize.Y / (2 * math.max(depth, 0.1) * math.tan(math.rad(camera.FieldOfView) / 2))
end

-- size on the screen in pixels
function WorldText.PixelSize(gui: BillboardGui, scale: number): (number, number)
	local s = gui.Size
	return s.X.Scale * scale + s.X.Offset, s.Y.Scale * scale + s.Y.Offset
end

-- where a label is drawn on the screen, nil = behind the camera or outside the picture
function WorldText.ScreenRect(gui: BillboardGui, camera: Camera, detailed: boolean): Rect?
	local anchor = WorldText.Anchor(gui)
	if not anchor then
		return nil
	end
	local cf, view = camera.CFrame, gui.StudsOffset
	local at = anchor + gui.StudsOffsetWorldSpace + cf.RightVector * view.X + cf.UpVector * view.Y - cf.LookVector * view.Z
	local p = camera:WorldToViewportPoint(at)
	if p.Z <= 0 then
		return nil
	end
	local upper = gui.DistanceUpperLimit or -1 -- from there on it doesn't get smaller
	local w, h = WorldText.PixelSize(gui, WorldText.Scale(camera, if upper > 0 then math.min(p.Z, upper) else p.Z))
	local x, y = p.X + gui.SizeOffset.X * w, p.Y - gui.SizeOffset.Y * h
	local bottom, top = y + h / 2, y - h / 2
	local compact = gui:GetAttribute("Compact")
	if compact and not detailed then
		top = bottom - compact
	end
	local screen = camera.ViewportSize
	if x + w / 2 < 0 or x - w / 2 > screen.X or bottom < 0 or top > screen.Y then
		return nil
	end
	return { X0 = x - w / 2, Y0 = top, X1 = x + w / 2, Y1 = bottom }
end

local function cover(a: Rect, b: Rect): boolean
	return a.X0 < b.X1 and b.X0 < a.X1 and a.Y0 < b.Y1 and b.Y0 < a.Y1
end

local function shrink(r: Rect, k: number): Rect
	local dx, dy = (r.X1 - r.X0) * (1 - k) / 2, (r.Y1 - r.Y0) * (1 - k) / 2
	return { X0 = r.X0 + dx, Y0 = r.Y0 + dy, X1 = r.X1 - dx, Y1 = r.Y1 - dy }
end

export type Item = { Rect: Rect, Priority: number, Always: boolean, Distance: number, Shown: boolean }

-- Picks the labels to draw: the important and near ones first, nothing over something already picked.
-- A label that is on the screen already keeps its place a bit longer, so nothing flickers at the border.
function WorldText.Pick<T>(items: { T & Item }, limit: number): { [T & Item]: boolean }
	table.sort(items, function(a, b)
		if a.Always ~= b.Always then
			return a.Always
		elseif a.Priority ~= b.Priority then
			return a.Priority > b.Priority
		end
		return a.Distance * (if a.Shown then 0.85 else 1) < b.Distance * (if b.Shown then 0.85 else 1)
	end)
	local taken: { Rect }, out, n = {}, {}, 0
	for _, item in items do
		local free = item.Always or n < limit
		if free and not item.Always then
			local r = shrink(item.Rect, if item.Shown then 0.8 else 0.95)
			for _, other in taken do
				if cover(r, other) then
					free = false
					break
				end
			end
		end
		if free then
			out[item] = true
			n += 1
			table.insert(taken, item.Rect)
		end
	end
	return out
end

return WorldText
