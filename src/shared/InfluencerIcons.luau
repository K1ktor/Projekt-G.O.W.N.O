-- InfluencerIcons: portraits of the 3D influencer models for the UI.
-- The pictures are sprite sheets (assets/influencer-icons, 30 portraits each) drawn from the same specs as the
-- models, see tools/influencer-icons. Until a sheet has a Roblox id the client draws the model live instead
-- (UI/Portrait), so Frame() is shared: both use the same camera.
local Sheets = require(script.Parent.InfluencerIconSheets)
local Cells = require(script.Parent.InfluencerIconCells)

local InfluencerIcons = {}

InfluencerIcons.Columns = 6
InfluencerIcons.Rows = 5
InfluencerIcons.CellWidth = 170
InfluencerIcons.CellHeight = 198
InfluencerIcons.Aspect = 6 / 7 -- width / height of a portrait
InfluencerIcons.Yaw = -24 -- degrees, seen from the side where the raised phone does not cover the face
InfluencerIcons.Pitch = 5

local index: { [string]: number } = {}
for i, id in Cells do
	index[id] = i - 1
end

-- image id, offset and size of the portrait on its sheet; nil = no picture yet
function InfluencerIcons.Get(id: string): (string?, Vector2?, Vector2?)
	local i = index[id]
	if not i then
		return nil
	end
	local perSheet = InfluencerIcons.Columns * InfluencerIcons.Rows
	local asset = (Sheets :: any)["Sheet" .. (i // perSheet + 1)]
	if not asset or asset == 0 then
		return nil
	end
	local cell = i % perSheet
	local x, y = cell % InfluencerIcons.Columns, cell // InfluencerIcons.Columns
	local w, h = InfluencerIcons.CellWidth, InfluencerIcons.CellHeight
	-- one pixel less on each side: the neighbours must not bleed in
	return "rbxassetid://" .. string.format("%d", asset), Vector2.new(x * w + 1, y * h + 1), Vector2.new(w - 2, h - 2)
end

-- What the portrait shows: { center = {x, y, z}, height = studs }. Head and chest for people; animals, objects and
-- wide duos are shown whole, because the body is what you recognise them by.
function InfluencerIcons.Frame(spec: any, whole: boolean?): { center: { number }, height: number }
	local yaw = math.rad(InfluencerIcons.Yaw)
	local cos, sin = math.cos(yaw), math.sin(yaw)
	local function bounds(group: string?)
		local x0, x1, y0, y1 = math.huge, -math.huge, math.huge, -math.huge
		for _, p in spec.parts do
			if p.g ~= "set" and (group == nil or p.g == group) and (p.t or 0) < 0.9 then
				-- half extents of the rotated part
				local cf = CFrame.Angles(math.rad(p.r and p.r[1] or 0), math.rad(p.r and p.r[2] or 0), math.rad(p.r and p.r[3] or 0))
				local a, b, c = cf.XVector * (p.size[1] / 2), cf.YVector * (p.size[2] / 2), cf.ZVector * (p.size[3] / 2)
				local function side(v: Vector3): number
					return math.abs(v.X * cos + v.Z * sin)
				end
				local ex, ey
				if p.s == "Ball" or p.s == "Ellipsoid" then
					ex = math.sqrt(side(a) ^ 2 + side(b) ^ 2 + side(c) ^ 2)
					ey = math.sqrt(a.Y ^ 2 + b.Y ^ 2 + c.Y ^ 2)
				else
					ex = side(a) + side(b) + side(c)
					ey = math.abs(a.Y) + math.abs(b.Y) + math.abs(c.Y)
				end
				local x = p.p[1] * cos + p.p[3] * sin
				x0, x1 = math.min(x0, x - ex), math.max(x1, x + ex)
				y0, y1 = math.min(y0, p.p[2] - ey), math.max(y1, p.p[2] + ey)
			end
		end
		return x0, x1, y0, y1
	end
	local fx0, fx1, fy0, fy1 = bounds()
	local hx0, hx1, hy0, hy1 = bounds("head")
	local full = math.max(fy1 - fy0, (fx1 - fx0) / InfluencerIcons.Aspect) * 1.1
	local height, cx, cy
	if whole then
		height, cx, cy = full, (fx0 + fx1) / 2, (fy0 + fy1) / 2
	else
		height = math.min(full, math.max((hy1 - hy0) * 1.75, (fy1 - fy0) * 0.55, (hx1 - hx0) * 1.22 / InfluencerIcons.Aspect))
		cx = (hx0 + hx1) / 2
		cy = math.max(fy1, hy1) + height * 0.06 - height / 2 -- a little air above the hair
		cy = math.max(cy, (fy0 + fy1) / 2) -- never lower than the middle of the figure
	end
	return { center = { cx * cos, cy, cx * sin }, height = height }
end

return InfluencerIcons
