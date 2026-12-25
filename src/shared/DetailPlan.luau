--!strict
-- Rules of client/DetailCuller: from how far away a small part is still worth drawing.
-- Test: lune run tests/detail_culler_test
local Plan = {}

Plan.CELL = 64 -- studs, parts are switched in square cells
Plan.HALF = Plan.CELL * math.sqrt(2) / 2 -- farthest a part can be from the middle of its cell
Plan.LARGE = 8 -- parts with a side this long are never touched: they make up the shape of the world
Plan.NEAR = 120 -- closer than this everything is always drawn
Plan.LEAVE = 1.08 -- parts come back a bit earlier than they go, so nothing flickers on the edge
Plan.LIGHT = 260 -- point lights are switched off further than this
-- studs of distance per stud of size: a part goes when it is about this small on a 800 px high screen
Plan.K = { High = 220, Normal = 140, Low = 85 } -- 2.6 / 4 / 6.7 px
Plan.MAX = 1000 -- a tablet has nothing further than this anyway (streaming)

-- upper edges of the size classes; a part belongs to the first one it fits in
Plan.CLASSES = { 0.6, 1, 1.5, 2.2, 3.2, 4.5, 6, Plan.LARGE }

-- How big a part looks: the two longest sides count, so a flat lane dash or a thin rod is small. nil = never hidden.
function Plan.ClassOf(size: Vector3): number?
	local x, y, z = size.X, size.Y, size.Z
	local long = math.max(x, y, z)
	if long >= Plan.LARGE then
		return nil
	end
	local mid = x + y + z - long - math.min(x, y, z)
	local looks = math.sqrt(long * mid)
	for i, edge in Plan.CLASSES do
		if looks <= edge then
			return i
		end
	end
	return nil
end

-- distance after which a class is hidden
function Plan.Distance(class: number, k: number): number
	return math.max(Plan.NEAR, Plan.CLASSES[class] * k)
end

-- `d` = distance to the middle of the cell. Hidden only when even its nearest corner is too far.
function Plan.Hide(hidden: boolean, d: number, limit: number): boolean
	local nearest = d - Plan.HALF
	return if hidden then nearest > limit else nearest > limit * Plan.LEAVE
end

return Plan
