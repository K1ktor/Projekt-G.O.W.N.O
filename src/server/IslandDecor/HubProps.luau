-- HubProps: original decoration models for Creator Island (the hub). Theme: a cheerful creator city.
-- Every function returns a finished (unparented) DecorKit builder. Prop front = local -Z, ground = y 0.
local Kit = require(script.Parent.DecorKit)

local H = {}

local PINK, CYAN, PURPLE, YELLOW, MINT = "#FF5AA8", "#37D6FF", "#A964FF", "#FFD23F", "#4FE3A1"
local WHITE, DARK, STEEL, WOOD, LEAF, LEAF2 = "#F6F6FB", "#23263A", "#8D95A8", "#A8703F", "#4FB555", "#6CCB5F"
local ORANGE, RED, BLUE = "#FF9A3C", "#F2495C", "#4C7DFF"
local CANDY = { PINK, CYAN, YELLOW, PURPLE, MINT, ORANGE }
H.Candy = CANDY

----------------------------------------------------------------------
-- Small details (2-7 parts, walk/drive through)
----------------------------------------------------------------------
function H.Bush(cf: CFrame, v: number)
	local b = Kit.new("Bush", cf)
	local s = 0.85 + (v % 4) * 0.15
	b:S(0, 1.3 * s, 0, 4.2 * s, LEAF, "Grass")
	b:S(1.9 * s, 0.9 * s, 0.6, 3 * s, LEAF2, "Grass")
	if v % 2 == 0 then
		b:S(-1.7 * s, 0.8 * s, -0.5, 2.8 * s, LEAF2, "Grass")
	end
	return b
end

function H.Flowers(cf: CFrame, v: number)
	local b = Kit.new("Flowers", cf)
	b:C(0, 0.12, 0, 0.3, 5, "#6B4A32", "Ground")
	for i = 0, 2 do
		local a = math.rad(i * 120 + v * 23)
		local x, z = math.cos(a) * 1.5, math.sin(a) * 1.5
		b:S(x, 0.9, z, 1.7, CANDY[(v + i) % #CANDY + 1])
	end
	return b
end

function H.Rock(cf: CFrame, v: number)
	local b = Kit.new("Rock", cf, true)
	b:B(0, 0.8, 0, 3.4, 2.4, 2.8, "#9AA0AE", "Slate", { 12, v * 31, 9 })
	b:B(1.9, 0.4, 0.9, 1.8, 1.4, 1.8, "#858B9B", "Slate", { 0, v * 17, 14 })
	return b
end

function H.Mushroom(cf: CFrame, v: number)
	local b = Kit.new("Mushroom", cf)
	local c = CANDY[v % #CANDY + 1]
	b:C(0, 1.4, 0, 2.8, 1.3, WHITE)
	b:C(0, 2.9, 0, 0.9, 4.4, c)
	b:C(0, 3.6, 0, 0.7, 2.9, WHITE)
	return b
end

function H.Planter(cf: CFrame, v: number)
	local b = Kit.new("Planter", cf, true)
	b:B(0, 0.8, 0, 6, 1.6, 2.6, WHITE)
	b:B(0, 0.5, 0, 6.2, 0.3, 2.8, CANDY[v % #CANDY + 1], "Neon")
	for i = -1, 1 do
		b:S(i * 1.8, 2.1, 0, 2.3, if i == 0 then LEAF2 else LEAF, "Grass")
	end
	b:S(-0.9, 3, -0.4, 0.8, CANDY[(v + 1) % #CANDY + 1])
	return b
end

function H.Topiary(cf: CFrame, v: number)
	local b = Kit.new("Topiary", cf, true)
	b:B(0, 0.9, 0, 2.6, 1.8, 2.6, CANDY[v % #CANDY + 1])
	b:C(0, 3, 0, 3, 0.5, WOOD, "Wood")
	b:S(0, 4.6, 0, 3.4, LEAF, "Grass")
	b:S(0, 7, 0, 2.4, LEAF2, "Grass")
	b:S(0, 8.7, 0, 1.5, LEAF, "Grass")
	return b
end

function H.Lantern(cf: CFrame, v: number)
	local b = Kit.new("GardenLantern", cf)
	b:C(0, 1.8, 0, 3.6, 0.4, DARK, "Metal")
	b:S(0, 4.1, 0, 1.7, CANDY[v % #CANDY + 1], "Neon")
	return b
end

function H.ParasolTable(cf: CFrame, v: number)
	local c = CANDY[v % #CANDY + 1]
	local b = Kit.new("ParasolTable", cf, true)
	b:C(0, 2.1, 0, 0.3, 4, WHITE)
	b:C(0, 3.6, 0, 7.2, 0.3, STEEL, "Metal")
	b:C(0, 7, 0, 0.5, 8, c)
	b:C(0, 7.5, 0, 0.6, 4, WHITE)
	for _, sx in { -1, 1 } do
		b:C(sx * 3.4, 0.8, 0, 1.6, 1.6, c)
	end
	return b
end

function H.Bin(cf: CFrame, v: number)
	local b = Kit.new("RecycleBin", cf, true)
	b:C(0, 1.4, 0, 2.8, 2, CANDY[v % #CANDY + 1])
	b:C(0, 2.9, 0, 0.3, 2.3, DARK)
	return b
end

function H.Vending(cf: CFrame, v: number)
	local c = CANDY[v % #CANDY + 1]
	local b = Kit.new("SnackMachine", cf, true)
	b:B(0, 3.6, 0, 4.4, 7.2, 3, c)
	b:B(-0.5, 4.2, -1.5, 2.8, 4.8, 0.2, "#D8F6FF", "Neon")
	for i = 0, 2 do
		b:B(-0.5, 2.7 + i * 1.5, -1.65, 2.4, 0.6, 0.2, CANDY[(v + i + 1) % #CANDY + 1])
	end
	b:B(1.5, 3.8, -1.55, 0.7, 1.6, 0.2, DARK)
	return b
end

function H.Balloons(cf: CFrame, v: number)
	local b = Kit.new("BalloonBunch", cf)
	b:B(0, 0.5, 0, 1.2, 1, 1.2, DARK)
	b:C(0, 4, 0, 6.5, 0.12, WHITE)
	for i, o in { { 0, 9.6, 0 }, { 1.5, 8, 0.6 }, { -1.5, 8.2, 0.3 } } do
		b:S(o[1], o[2], o[3], 2.4, CANDY[(v + i) % #CANDY + 1])
	end
	return b
end

function H.Tree(cf: CFrame, v: number) -- candy-coloured blossom tree
	local b = Kit.new("BlossomTree", cf, true)
	local s = 0.9 + (v % 3) * 0.2
	local c = ({ "#FF9CCB", "#FFC1DC", "#B9A2FF", "#7ED97A", "#5FC46A" })[v % 5 + 1]
	b:C(0, 3.6 * s, 0, 7.2 * s, 1.6 * s, WOOD, "Wood")
	b:S(0, 9.4 * s, 0, 7.6 * s, c, "Grass")
	b:S(2.9 * s, 8 * s, 0.8 * s, 5 * s, c, "Grass")
	b:S(-2.7 * s, 8.4 * s, -0.9 * s, 5.4 * s, c, "Grass")
	return b
end

function H.PicnicSet(cf: CFrame, v: number)
	local c = CANDY[v % #CANDY + 1]
	local b = Kit.new("Picnic", cf)
	b:B(0, 0.12, 0, 9, 0.16, 7, WHITE, "Fabric")
	b:B(0, 0.22, 0, 9, 0.06, 2, c, "Fabric")
	b:B(0, 0.24, 0, 2, 0.06, 7, c, "Fabric")
	b:B(2.6, 0.9, 1.6, 2.4, 1.5, 1.6, WOOD, "WoodPlanks")
	b:S(-2.4, 0.8, -1.4, 1.3, RED)
	b:C(-2.6, 0.7, 1.4, 1, 0.8, CYAN)
	return b
end

----------------------------------------------------------------------
-- Medium props
----------------------------------------------------------------------
function H.FoodTruck(cf: CFrame, name: string, c1: string, c2: string)
	local b = Kit.new("FoodTruck", cf, true)
	b:B(0, 5, 0, 17, 7.4, 8, c1)
	b:B(0, 2, 0, 17.2, 0.8, 8.2, WHITE)
	b:B(10.4, 3.7, 0, 4, 4.8, 7.6, c1)
	b:B(10.9, 5, 0, 3.4, 2, 7.8, "#9FE3FF", "Glass")
	b:B(-1.5, 5.6, -4.05, 10, 3.4, 0.2, "#FFF1C4", "Neon")
	b:B(-1.5, 3.7, -4.7, 10.6, 0.4, 1.6, WHITE).Name = "FoodCounter" -- FoodService sells weird food here (Shared/WeirdFood)
	-- the chef in the window
	b:B(-3.6, 4.7, -4.45, 1.7, 1.7, 0.7, WHITE)
	b:S(-3.6, 6.1, -4.5, 1.4, "#F2C49B")
	b:C(-3.6, 7, -4.5, 0.7, 1.3, WHITE)
	for _, x in { -3.85, -3.35 } do
		b:S(x, 6.25, -5.12, 0.26, DARK)
	end
	b:B(-3.6, 5.85, -5.15, 0.8, 0.16, 0.2, "#5B3A29") -- moustache
	b:T(6.6, 2.4, -5.4, 4.4, 3.2, "WEIRD FOOD INSIDE!", "#FFD23F", DARK) -- chalkboard on the ground next to the counter
	b:B(6.6, 0.4, -5.2, 4.8, 0.8, 0.5, "#A9713F")
	for i = 0, 4 do -- striped awning
		b:B(-5.7 + i * 2.1, 7.7, -5.4, 2.1, 0.3, 3.2, if i % 2 == 0 then c2 else WHITE, nil, { -18, 0, 0 })
	end
	for _, x in { -5.5, 9.5 } do
		b:C(x, 1.3, 0, 8.4, 2.6, DARK, nil, { 90, 0, 0 })
	end
	b:T(-1.5, 10.6, -1, 12, 3, name, WHITE, c2)
	return b
end

function H.BobaBar(cf: CFrame)
	local b = Kit.new("BobaBar", cf, true)
	b:C(0, 0.4, 0, 0.8, 26, "#F3D9C0")
	b:C(0, 9, 0, 16.5, 15, "#F7E3CF")
	b:C(0, 15.5, 0, 8, 16, "#E8A9C6")
	b:C(0, 20.2, 0, 1.6, 17.4, WHITE)
	b:C(2.5, 25, 0, 14, 1.9, PINK, nil, { 0, 0, -14 })
	for i = 0, 6 do -- tapioca pearls
		local a = math.rad(i * 51)
		b:S(math.cos(a) * 7, 3 + (i % 3) * 2.2, math.sin(a) * 7, 2.4, "#4A2C2A")
	end
	b:B(0, 5, -7.4, 8, 5, 1.2, "#FFF1C4", "Neon")
	b:B(0, 2.6, -8.3, 9.4, 0.7, 2.4, WHITE)
	b:B(0, 8.6, -8.6, 10, 0.5, 4, PINK, nil, { -14, 0, 0 })
	b:T(0, 12.4, -7.9, 11, 3.2, "BOBA BOOST", "#7A3B5A", WHITE)
	return b
end

function H.ArcadeCabinet(cf: CFrame) -- 34 studs tall
	local b = Kit.new("GiantArcade", cf, true)
	b:B(0, 1, 0, 20, 2, 20, DARK, "Metal")
	b:B(0, 9, 1, 16, 14, 14, PURPLE)
	b:B(0, 23, 4, 16, 16, 8, PURPLE)
	b:B(0, 32.4, 1.5, 16, 5, 13, DARK)
	for _, sx in { -1, 1 } do
		b:B(sx * 8.4, 18, 1.5, 0.8, 33, 14, "#6A35C9")
		b:B(sx * 8.5, 18, -5.6, 0.9, 33, 0.5, CYAN, "Neon")
	end
	b:B(0, 23.6, -0.2, 13.4, 12, 0.6, "#101426", nil, { -8, 0, 0 })
	for i, p in { { -4, 27, YELLOW }, { 0, 27, PINK }, { 4, 27, CYAN }, { -2, 24.4, MINT }, { 2, 24.4, ORANGE } } do
		b:B(p[1] :: number, p[2] :: number, -0.4 + (if i > 3 then -0.2 else 0.2) - 0.4, 1.8, 1.4, 0.4, p[3] :: string, "Neon")
	end
	b:B(1, 19.6, -1.6, 2.6, 1, 0.4, WHITE, "Neon")
	b:B(0, 16.4, -4, 15.6, 1.2, 7, "#2F2350", nil, { 12, 0, 0 })
	b:C(-4, 18.6, -4.6, 3.4, 0.7, STEEL, "Metal")
	b:S(-4, 20.6, -4.6, 2, RED)
	for i = 0, 2 do
		b:C(1.4 + i * 2.2, 17.4, -4.6, 0.8, 1.5, CANDY[i + 1], "Neon")
	end
	b:T(0, 32.4, -5.3, 14.6, 4, "PIXEL ARCADE", YELLOW, "#3A1C78")
	return b
end

function H.Cinema(cf: CFrame)
	local b = Kit.new("OpenAirCinema", cf, true)
	for _, sx in { -1, 1 } do
		b:B(sx * 15, 9, 0, 1.6, 18, 1.6, DARK, "Metal")
	end
	b:B(0, 13, 0, 33, 17, 1, DARK, "Metal")
	b:B(0, 13, -0.6, 31, 15, 0.3, "#FFB36B", "Neon") -- sunset film still
	b:B(0, 8.5, -0.85, 31, 6, 0.2, "#6C4BD8")
	b:D(5, 12.4, -0.72, 0.2, 6, "#FFF0B0", "Neon")
	b:B(-8, 9.6, -1, 5, 8, 0.2, "#3B2A86")
	b:B(-3.5, 8.6, -1, 3.4, 6, 0.2, "#4A349C")
	b:B(8.5, 8.8, -1, 6, 6.4, 0.2, "#3B2A86")
	b:T(0, 23, 0, 18, 3, "REEL CINEMA", YELLOW, DARK)
	for row = 0, 1 do -- beanbags
		for i = -2, 2 do
			local c = CANDY[(i + row * 3 + 8) % #CANDY + 1]
			b:S(i * 5.4 + row * 2, 0.9, -13 - row * 6, 3.4, c, "Fabric")
			b:S(i * 5.4 + row * 2, 2, -14.2 - row * 6, 2.4, c, "Fabric")
		end
	end
	return b
end

function H.PopcornBox(cf: CFrame)
	local b = Kit.new("GiantPopcorn", cf, true)
	b:B(0, 5, 0, 8, 10, 8, WHITE)
	for _, x in { -2.7, 0, 2.7 } do
		b:B(x, 5, 0, 1.3, 10.1, 8.2, RED)
		b:B(0, 5, x, 8.2, 10.1, 1.3, RED)
	end
	for i, o in { { 0, 11, 0, 5 }, { 2.4, 10.4, 1.8, 4 }, { -2.4, 10.4, 1.6, 4 }, { 2, 10.4, -2.2, 4 }, { -2.2, 10.6, -2, 4 }, { 0.6, 13, 0.4, 3.4 } } do
		b:S(o[1], o[2], o[3], o[4], if i % 2 == 0 then "#FFF0B8" else "#FFE38A")
	end
	return b
end

function H.DuckPond(cf: CFrame)
	local b = Kit.new("DuckPond", cf, true)
	b:C(0, 0.35, 0, 0.7, 40, "#D9CDB8", "Cobblestone")
	b:C(0, 0.5, 0, 0.7, 36, "#43BDEE")
	-- the giant rubber duck
	b:S(0, 4.2, 1.2, 11, YELLOW)
	b:S(0, 10.6, -2.4, 7.2, YELLOW)
	b:B(0, 10, -6.2, 3.2, 1.2, 2.6, ORANGE)
	b:B(0, 5.6, 7, 3.4, 1.4, 4, YELLOW, nil, { -32, 0, 0 })
	for _, sx in { -1, 1 } do
		b:S(sx * 1.7, 11.8, -5, 1.2, DARK)
		b:S(sx * 1.55, 12.1, -5.4, 0.5, WHITE)
		b:S(sx * 4, 4.8, 2.4, 5, "#FFC21A")
	end
	for i = 0, 9 do -- lily pads + bank stones
		local a = math.rad(i * 36)
		if i % 2 == 0 then
			b:C(math.cos(a) * 13.5, 0.85, math.sin(a) * 13.5, 0.15, 3.2, LEAF)
			b:S(math.cos(a) * 13.5, 1.1, math.sin(a) * 13.5, 1, PINK)
		else
			b:B(math.cos(a) * 19, 0.9, math.sin(a) * 19, 3.2, 1.8, 2.6, "#A3A8B5", "Slate", { 8, i * 40, 6 })
		end
	end
	return b
end

function H.Fountain(cf: CFrame, c: string)
	local b = Kit.new("Fountain", cf, true)
	b:C(0, 0.9, 0, 1.8, 18, WHITE, "Marble")
	b:C(0, 1.4, 0, 1, 16, "#49C4F2", "Neon")
	b:C(0, 3.4, 0, 5, 3, WHITE, "Marble")
	b:C(0, 6, 0, 0.9, 9, WHITE, "Marble")
	b:C(0, 6.3, 0, 0.6, 8, "#7FDBFF", "Neon")
	b:C(0, 8, 0, 3.6, 1.6, WHITE, "Marble")
	b:S(0, 11, 0, 3.4, c, "Neon")
	for i = 0, 5 do
		local a = i * 60
		local ra = math.rad(a)
		b:B(math.cos(ra) * 5.4, 4, math.sin(ra) * 5.4, 0.35, 4.6, 0.35, "#BFEFFF", "Neon", { math.sin(ra) * 22, 0, -math.cos(ra) * -22 })
	end
	return b
end

function H.SelfieBooth(cf: CFrame, c: string)
	local b = Kit.new("SelfieSpot", cf, true)
	b:C(0, 0.25, 0, 0.5, 12, WHITE)
	b:C(0, 0.35, 0, 0.5, 11, c, "Neon")
	b:C(0, 0.45, 0, 0.5, 10.2, "#FFE9F3")
	for _, sx in { -1, 1 } do -- angel wings
		for i = 0, 3 do
			b:B(sx * (2.2 + i * 1.1), 6.4 - i * 0.7, 3.2, 1.2, 6.4 - i * 1.2, 0.4, if i % 2 == 0 then WHITE else c, nil, { 0, 0, sx * (-18 - i * 9) })
		end
	end
	b:B(0, 5, 3.6, 13, 10, 0.4, "#2B2F4A")
	b:T(0, 11, 3.6, 10, 2, "SELFIE SPOT", WHITE, c)
	return b
end

function H.Glamping(cf: CFrame, c: string)
	local b = Kit.new("CampTent", cf, true)
	b:W(0, 3.6, -2.6, 9, 7.2, 5.2, c, "Fabric")
	b:W(0, 3.6, 2.6, 9, 7.2, 5.2, c, "Fabric", { 0, 180, 0 })
	b:B(4.6, 1.9, 0, 0.2, 3.8, 3, "#FFE7A8", "Neon")
	b:C(9, 0.25, 0, 0.5, 4.4, "#8A8F9C", "Slate")
	b:C(9, 0.8, 0, 3, 0.7, WOOD, "Wood", { 0, 0, 74 })
	b:C(9, 0.8, 0, 3, 0.7, WOOD, "Wood", { 74, 0, 0 })
	b:S(9, 1.6, 0, 1.7, ORANGE, "Neon")
	b:S(9, 2.6, 0, 1, YELLOW, "Neon")
	b:C(9, 0.8, 4.4, 5, 1.6, WOOD, "Wood", { 0, 0, 90 })
	b:C(9, 0.8, -4.4, 5, 1.6, WOOD, "Wood", { 0, 0, 90 })
	return b
end

function H.PodcastStage(cf: CFrame)
	local b = Kit.new("PodcastStage", cf, true)
	b:B(0, 0.9, 0, 30, 1.8, 18, DARK)
	b:B(0, 1.7, -9.1, 30, 0.4, 0.3, PINK, "Neon")
	b:B(0, 9, 8, 30, 15, 1, "#2C2F4C")
	for i = 0, 8 do -- equaliser wall
		local h = ({ 4, 8, 6, 11, 9, 12, 7, 9, 5 })[i + 1]
		b:B(-12 + i * 3, 2.6 + h / 2, 7.3, 1.7, h, 0.4, CANDY[i % #CANDY + 1], "Neon")
	end
	for _, sx in { -1, 1 } do
		b:B(sx * 13.4, 5.6, 2, 3.4, 7.6, 3.4, "#15172A")
		b:D(sx * 13.4, 7.4, 0.25, 0.3, 2.4, STEEL)
		b:D(sx * 13.4, 4.4, 0.25, 0.3, 2.8, STEEL)
		b:B(sx * 5, 3.2, 1.5, 4, 2, 4, if sx < 0 then PINK else CYAN, "Fabric")
		b:B(sx * 5, 5.2, 3.2, 4, 3.4, 1, if sx < 0 then PINK else CYAN, "Fabric")
		b:C(sx * 2, 4.8, -1.4, 2.4, 0.25, STEEL, "Metal")
		b:S(sx * 2, 6.2, -1.4, 0.9, DARK)
	end
	b:C(0, 3.4, -1, 0.4, 6, WOOD, "Wood")
	b:C(0, 2.5, -1, 1.6, 1.2, DARK)
	b:T(0, 18, 8, 20, 3.4, "COLLAB STAGE", YELLOW, "#3A1C78")
	return b
end

function H.SkatePark(cf: CFrame)
	local b = Kit.new("SkatePark", cf, true)
	b:B(0, 0.15, 0, 64, 0.3, 34, "#B9BFCC", "Concrete")
	for _, sx in { -1, 1 } do
		b:W(sx * 25, 3.3, 0, 30, 6, 11, if sx < 0 then PINK else CYAN, nil, { 0, sx * 90, 0 })
		b:B(sx * 31.2, 3.3, 0, 1.5, 6, 30, DARK)
		b:B(sx * 31.2, 6.5, 0, 0.6, 0.5, 30, YELLOW, "Neon")
	end
	b:B(0, 1.3, 4, 12, 2, 7, PURPLE)
	b:W(-8.4, 1.3, 4, 7, 2, 4.8, "#8E4FE0", nil, { 0, 90, 0 })
	b:W(8.4, 1.3, 4, 7, 2, 4.8, "#8E4FE0", nil, { 0, -90, 0 })
	b:B(0, 2.2, -8, 18, 0.35, 0.35, YELLOW, "Metal")
	for _, x in { -8, 0, 8 } do
		b:B(x, 1.2, -8, 0.35, 2, 0.35, STEEL, "Metal")
	end
	-- somebody forgot a skateboard
	b:B(-14, 0.95, -11, 4.6, 0.25, 1.3, ORANGE, nil, { 0, 24, 0 })
	b:C(-15.4, 0.55, -11.6, 1.4, 0.6, WHITE, nil, { 90, 24, 0 })
	b:C(-12.6, 0.55, -10.4, 1.4, 0.6, WHITE, nil, { 90, 24, 0 })
	return b
end

function H.Helipad(cf: CFrame)
	local b = Kit.new("CreatorHelipad", cf, true)
	b:C(0, 0.4, 0, 0.8, 38, "#4A4F63", "Concrete")
	b:C(0, 0.5, 0, 0.8, 35, YELLOW, "Neon")
	b:C(0, 0.6, 0, 0.8, 33.6, "#4A4F63", "Concrete")
	b:S(0, 6, -1, 9, PINK)
	b:B(0, 5.6, 2, 7, 6.4, 8, PINK)
	b:S(0, 6.4, -2.4, 7.8, "#9FE3FF", "Glass")
	b:B(0, 6.8, 11, 2, 2, 12, PINK)
	b:B(0, 9.4, 16.4, 0.6, 5, 2.6, WHITE)
	b:B(0.7, 9.6, 16.4, 0.2, 5.4, 0.6, DARK, nil, { 30, 0, 0 })
	b:C(0, 10.2, 1, 2, 1, STEEL, "Metal")
	b:B(0, 11.3, 1, 30, 0.25, 1.3, DARK, nil, { 0, 28, 0 })
	b:B(0, 11.3, 1, 30, 0.25, 1.3, DARK, nil, { 0, 118, 0 })
	for _, sx in { -1, 1 } do
		b:B(sx * 3.6, 1.4, 1, 0.6, 0.6, 13, WHITE)
		b:B(sx * 3.1, 2.4, -1.4, 0.4, 2.4, 0.4, WHITE)
		b:B(sx * 3.1, 2.4, 3.8, 0.4, 2.4, 0.4, WHITE)
	end
	return b
end

function H.Carousel(cf: CFrame)
	local b = Kit.new("Carousel", cf, true)
	b:C(0, 0.6, 0, 1.2, 30, WHITE)
	b:C(0, 0.8, 0, 0.5, 30.6, PINK, "Neon")
	b:C(0, 1.2, 0, 0.4, 28, "#FFD9EA")
	b:C(0, 7, 0, 12, 5, "#FFE9F3")
	b:C(0, 13.6, 0, 1.6, 31, PINK)
	b:C(0, 15.2, 0, 1.8, 24, WHITE)
	b:C(0, 17, 0, 1.8, 16, PINK)
	b:C(0, 18.8, 0, 1.8, 8, WHITE)
	b:S(0, 21, 0, 3, YELLOW, "Neon")
	for i = 0, 7 do
		local a = i * 45
		local ra = math.rad(a)
		local x, z = math.cos(ra) * 11, math.sin(ra) * 11
		local up = if i % 2 == 0 then 0 else 1.4
		b:C(x, 7, z, 12, 0.35, YELLOW, "Metal")
		-- little rocket seats instead of horses
		b:C(x, 4 + up, z, 5, 2, CANDY[i % #CANDY + 1], nil, { 90, 0, a })
		b:S(x + math.sin(ra) * 2.6, 4 + up, z - math.cos(ra) * 2.6, 2, WHITE)
		b:S(math.cos(ra + 0.39) * 15.4, 13.6, math.sin(ra + 0.39) * 15.4, 1.1, YELLOW, "Neon")
	end
	return b
end

function H.MiniGolf(cf: CFrame)
	local b = Kit.new("MiniGolf", cf)
	b:B(0, 0.15, 0, 34, 0.3, 11, "#3FAE5A", "Grass")
	for _, sz in { -1, 1 } do
		b:B(0, 0.5, sz * 5.6, 35, 0.9, 0.7, RED)
	end
	b:B(-17.2, 0.5, 0, 0.7, 0.9, 11, RED)
	b:B(17.2, 0.5, 0, 0.7, 0.9, 11, RED)
	-- windmill obstacle
	b:B(0, 5, 0, 5, 9, 5, WHITE)
	b:B(0, 1.2, -2.6, 2.2, 2, 0.4, DARK)
	b:B(0, 1.2, 2.6, 2.2, 2, 0.4, DARK)
	b:B(0, 10.2, 0, 6.4, 1.6, 6.4, RED)
	b:B(0, 11.6, 0, 4, 1.4, 4, RED)
	b:B(0, 8, -3.2, 12, 1.4, 0.3, YELLOW, nil, { 0, 0, 35 })
	b:B(0, 8, -3.3, 12, 1.4, 0.3, YELLOW, nil, { 0, 0, 125 })
	b:C(13, 0.33, 0, 0.06, 1.4, DARK)
	b:C(13, 3, 0, 5.4, 0.2, WHITE)
	b:B(14.1, 5, 0, 2.2, 1.3, 0.15, PINK)
	b:S(-12, 0.7, 1.4, 0.9, WHITE)
	return b
end

function H.CoffeeHouse(cf: CFrame)
	local b = Kit.new("CollabCoffee", cf, true)
	b:B(0, 0.4, -3, 30, 0.8, 26, "#D9B48A", "WoodPlanks")
	b:B(0, 6.8, 3, 26, 12, 13, "#FFF3E2")
	b:B(0, 13.4, 3, 28, 1.4, 15, "#7A4B2E")
	b:B(0, 1.6, -3.6, 26, 1.6, 0.4, "#7A4B2E")
	for _, x in { -8.5, 8.5 } do
		b:B(x, 6.2, -3.6, 7.6, 6, 0.3, "#FFE3A0", "Neon")
		b:B(x, 6.2, -3.8, 0.4, 6, 0.3, "#7A4B2E")
		b:B(x, 6.2, -3.8, 7.6, 0.4, 0.3, "#7A4B2E")
	end
	b:B(0, 4.4, -3.6, 4.4, 7.2, 0.4, MINT)
	for i = 0, 6 do
		b:B(-11.1 + i * 3.7, 10.3, -5.4, 3.7, 0.3, 4.2, if i % 2 == 0 then ORANGE else WHITE, nil, { -16, 0, 0 })
	end
	b:T(0, 12.6, -4.8, 18, 2.8, "COLLAB COFFEE", WHITE, "#7A4B2E")
	-- giant mug on the roof
	b:C(0, 18.2, 3, 8, 9, WHITE)
	b:C(0, 22.1, 3, 0.4, 8, "#5B3420")
	b:B(6.2, 18.2, 3, 3.4, 1.2, 1.2, WHITE)
	b:B(7.6, 18.2, 3, 1.2, 5, 1.2, WHITE)
	b:B(6.2, 20.2, 3, 3.4, 1.2, 1.2, WHITE)
	b:D(0, 18.2, -1.5, 0.3, 4, ORANGE)
	for i, o in { { -1, 25, 3, 2.2 }, { 0.8, 27.4, 3.2, 2.8 }, { -0.6, 30.4, 3, 3.4 } } do
		local s = b:S(o[1], o[2], o[3], o[4], WHITE)
		s.Transparency = 0.25 + i * 0.12
		s.CastShadow = false
	end
	return b
end

----------------------------------------------------------------------
-- Landmarks (big, visible from far away)
----------------------------------------------------------------------
function H.FerrisWheel(cf: CFrame)
	local b = Kit.new("FerrisWheel", cf, true)
	local R, cy = 30, 37
	b:B(0, 0.6, 0, 40, 1.2, 20, "#4A4F63", "Concrete")
	b:B(0, 1.25, -9.6, 40, 0.3, 0.5, PINK, "Neon")
	for _, sz in { -5, 5 } do
		for _, sx in { -1, 1 } do
			b:B(sx * 8, cy / 2, sz, 1.8, cy + 3, 1.8, WHITE, "Metal", { 0, 0, sx * 24 })
		end
		b:Ring(0, cy, sz * 0.62, R, 20, 1.2, 0.9, { PINK, CYAN, YELLOW }, "Neon")
	end
	b:C(0, cy, 0, 13, 4, YELLOW, "Metal", { 90, 0, 0 })
	for i = 0, 3 do
		b:B(0, cy, 0, R * 2, 0.7, 0.7, WHITE, "Metal", { 0, 0, i * 45 })
	end
	for i = 0, 7 do -- gondolas hang below the rim
		local a = math.rad(i * 45 + 22.5)
		local x, y = math.cos(a) * R, cy + math.sin(a) * R
		local c = CANDY[i % #CANDY + 1]
		b:B(x, y - 3.6, 0, 5, 2.6, 4.4, c)
		b:B(x, y + 0.6, 0, 5.4, 0.7, 4.8, WHITE)
		b:B(x, y - 1.6, 0, 0.5, 4, 0.5, STEEL)
	end
	b:B(-15, 4, -6, 5, 6, 5, CYAN)
	b:B(-15, 7.5, -6, 6.4, 1, 6.4, WHITE)
	b:T(-15, 5, -8.8, 4.4, 2.2, "TICKETS", DARK, YELLOW)
	return b
end

function H.MicMonument(cf: CFrame)
	local b = Kit.new("GiantMicrophone", cf, true)
	b:C(0, 1, 0, 2, 26, DARK, "Marble")
	b:C(0, 2.2, 0, 0.5, 23, CYAN, "Neon")
	b:C(0, 3.4, 0, 2.6, 18, WHITE, "Marble")
	b:C(0, 17, 0, 26, 5, "#2D3150", "Metal")
	b:C(0, 10, 0, 1, 5.5, PINK, "Neon")
	b:C(0, 24, 0, 1, 5.5, PINK, "Neon")
	b:C(0, 31.4, 0, 3.4, 9, STEEL, "Metal")
	b:S(0, 39.6, 0, 16, "#C9CFDD", "DiamondPlate")
	b:C(0, 39.6, 0, 1.6, 16.5, YELLOW, "Metal")
	b:B(0, 18, -2.7, 1.6, 4, 0.5, RED, "Neon")
	-- sound waves
	for _, sx in { -1, 1 } do
		for i = 1, 3 do
			b:B(sx * (10 + i * 3.4), 39.6, 0, 1, 7 + i * 4, 1, CANDY[i], "Neon")
		end
	end
	b:T(0, 3.4, -9.4, 12, 2, "SPEAK UP!", YELLOW, DARK)
	return b
end

function H.RingLight(cf: CFrame)
	local b = Kit.new("GiantRingLight", cf, true)
	local cy = 34
	b:Ring(0, cy, 0, 14, 16, 4, 2, { "#FFF6DC" }, "Neon")
	b:Ring(0, cy, 1.4, 14, 16, 5, 1, { DARK }, nil)
	b:C(0, 11, 2, 20, 1.8, DARK, "Metal")
	b:B(0, 20.5, 2, 3, 3, 3, STEEL, "Metal")
	for i = 0, 2 do
		local a = i * 120 + 90
		local ra = math.rad(a)
		b:B(math.cos(ra) * 5, 4.4, 2 + math.sin(ra) * 5, 1.4, 14, 1.4, DARK, "Metal", { math.sin(ra) * -48, 0, math.cos(ra) * 48 })
	end
	-- phone in the middle
	b:B(0, cy - 0.5, 0, 9, 17, 1, "#15172A")
	b:B(0, cy - 0.5, -0.6, 8, 15, 0.3, "#8B6BFF", "Neon")
	b:S(0, cy + 2.4, -0.6, 4, "#FFD9B8")
	b:B(0, cy - 4, -0.8, 5.6, 5, 0.4, PINK)
	b:B(0, cy + 4.2, -0.9, 4.4, 1.4, 2.4, "#4A2C2A")
	b:B(0, 19, 1, 1, 10, 1, STEEL, "Metal")
	return b
end

function H.GamingChair(cf: CFrame)
	local b = Kit.new("GiantGamingChair", cf, true)
	for i = 0, 4 do
		b:B(0, 1.8, 0, 2, 1.4, 20, DARK, "Metal", { 0, i * 36, 0 })
	end
	b:C(0, 6, 0, 8, 2.4, STEEL, "Metal")
	b:B(0, 11, 0, 17, 3.4, 16, "#1D2036")
	b:B(0, 11.4, -6.4, 17.2, 3.4, 4, PURPLE)
	b:B(0, 24, 7.4, 14, 24, 3, "#1D2036", nil, { 8, 0, 0 })
	b:B(0, 23.5, 5.7, 5, 22, 0.8, PURPLE, nil, { 8, 0, 0 })
	b:B(0, 33.4, 6.6, 8, 4, 2, CYAN, nil, { 8, 0, 0 })
	b:B(0, 15.4, 4.6, 9, 4, 2, CYAN, nil, { 8, 0, 0 })
	for _, sx in { -1, 1 } do
		b:B(sx * 8, 26, 7, 3, 15, 4, PURPLE, nil, { 8, 0, sx * 6 })
		b:B(sx * 8.4, 13.4, 0, 3, 3.4, 14, PURPLE)
		b:B(sx * 9.6, 15.5, 1, 1.4, 6, 1.4, STEEL, "Metal")
		b:B(sx * 9.6, 18.8, -1, 3, 1, 9, DARK)
	end
	return b
end

function H.Headphones(cf: CFrame)
	local b = Kit.new("GiantHeadphones", cf, true)
	b:C(0, 1, 0, 2, 30, WHITE, "Marble")
	b:C(0, 1.5, 0, 0.6, 30.5, PURPLE, "Neon")
	b:C(0, 2.2, 0, 0.6, 24, "#3A3F66", "Marble")
	for i = 0, 10 do -- head band
		local a = i * 18
		local ra = math.rad(a)
		b:B(math.cos(ra) * 12, 16 + math.sin(ra) * 13, 0, 2.2, 4.4, 4, if i % 2 == 0 then "#2D3150" else "#3A3F66", nil, { 0, 0, a })
	end
	for _, sx in { -1, 1 } do
		b:C(sx * 12, 11, 0, 4, 13, PINK, nil, { 0, 0, 90 })
		b:C(sx * 9.2, 11, 0, 2.4, 11, DARK, "Fabric", { 0, 0, 90 })
		b:C(sx * 14.2, 11, 0, 0.6, 8, CYAN, "Neon", { 0, 0, 90 })
	end
	return b
end

function H.Donut(cf: CFrame)
	local b = Kit.new("GiantDonut", cf, true)
	b:C(0, 0.6, 0, 1.2, 16, WHITE, "Marble")
	b:Ring(0, 12.6, 0, 8, 12, 6.4, 6, { "#E0A45E" }, nil)
	b:Ring(0, 12.6, -0.8, 8, 12, 5.4, 6, { PINK }, nil)
	for i = 0, 7 do
		local a = math.rad(i * 45 + 9)
		local r = 6.8 + (i % 3) * 1.3
		b:B(math.cos(a) * r, 12.6 + math.sin(a) * r, -3.9, 1.5, 0.45, 0.3, CANDY[(i % 5) + 2], nil, { 0, 0, i * 53 })
	end
	return b
end

function H.IceCream(cf: CFrame)
	local b = Kit.new("GiantIceCream", cf, true)
	b:C(0, 0.6, 0, 1.2, 13, WHITE, "Marble")
	for i = 0, 5 do
		b:C(0, 2 + i * 2.2, 0, 2.3, 2.4 + i * 1.5, if i % 2 == 0 then "#E0A45E" else "#D3924A")
	end
	b:S(0, 17.4, 0, 11, PINK)
	b:S(0, 23.4, 0, 9, "#FFF3D6")
	b:S(0, 28.2, 0, 7, MINT)
	b:S(0, 32.4, 0, 2.8, RED)
	b:B(3.4, 30, 1, 1.2, 9, 1.2, "#8A5A34", nil, { 0, 0, -24 })
	return b
end

function H.HotAirBalloon(cf: CFrame, c1: string, c2: string)
	local b = Kit.new("HotAirBalloon", cf)
	b:S(0, 26, 0, 26, c1)
	b:C(0, 26, 0, 5, 26.2, c2)
	b:C(0, 32.6, 0, 2.6, 23.2, WHITE)
	b:C(0, 19.4, 0, 2.6, 23.2, WHITE)
	b:C(0, 13, 0, 4, 9, c1)
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			b:B(sx * 2.6, 7.4, sz * 2.6, 0.25, 9, 0.25, DARK)
		end
	end
	b:B(0, 1.8, 0, 6, 3.6, 6, WOOD, "WoodPlanks")
	b:B(0, 3.7, 0, 6.6, 0.6, 6.6, c2)
	b:S(0, 8, 0, 2, ORANGE, "Neon")
	return b
end

return H
