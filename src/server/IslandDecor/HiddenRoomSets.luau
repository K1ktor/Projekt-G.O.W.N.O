-- HiddenRoomSets: the insides of the hidden rooms (Shared/HiddenRoomPlan, HiddenRoomService).
-- Build(room, cf) -> Model. cf = middle of the floor, the way out is at local +Z, the back wall at local -Z.
-- Parts the service looks for: "ExitDoor", "Toy" (the button), "Talk" (speech bubble), "Visitors" (sign), lamps "Lamp".
-- Models tagged Plan.StarTag hop when the button is pressed, models tagged Plan.SpinTag turn (both drawn by UI/HiddenRooms).
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Kit = require(script.Parent.BiomeKit)
local Plan = require(ReplicatedStorage.Shared.HiddenRoomPlan)

local HiddenRoomSets = {}

local rgb = Color3.fromRGB
local M = Enum.Material
local BACK = Enum.NormalId.Back
local SOLID = { solid = true }
local DARK, STEEL, WHITE, GOLD = rgb(30, 32, 44), rgb(150, 158, 175), rgb(245, 247, 252), rgb(255, 200, 60)
local RED, PINK, WOOD, PAPER = rgb(235, 60, 70), rgb(255, 150, 200), rgb(150, 100, 62), rgb(255, 250, 235)
local W, H, D = Plan.Size.X, Plan.Size.Y, Plan.Size.Z

type Look = { Floor: Color3, FloorMat: Enum.Material, Wall: Color3, WallMat: Enum.Material?, Trim: Color3, Ceiling: Color3, Light: Color3 }

-- text on a board that faces the room; wall = "back" | "left" | "right", u = place along the wall seen from the room
local function board(b, wall: string, u: number, y: number, w: number, h: number, text: string, color: Color3, bg: Color3, tilt: number?): BasePart
	local pos, yaw
	if wall == "back" then
		pos, yaw = { u, y, -D / 2 + 0.2 }, 0
	elseif wall == "left" then
		pos, yaw = { -W / 2 + 0.2, y, -u }, 90
	else
		pos, yaw = { W / 2 - 0.2, y, u }, -90
	end
	local p = b.add("Block", { w, h, 0.3 }, pos, bg, nil, { r = { 0, yaw, tilt or 0 } })
	Kit.sign(p, BACK, text, color)
	return p
end

local function table4(b, x: number, z: number, w: number, d: number, h: number, color: Color3, mat: Enum.Material?)
	b.add("Block", { w, 0.5, d }, { x, h - 0.25, z }, color, mat, SOLID)
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			b.add("Block", { 0.5, h - 0.5, 0.5 }, { x + sx * (w / 2 - 0.5), (h - 0.5) / 2, z + sz * (d / 2 - 0.5) }, color:Lerp(DARK, 0.3), mat)
		end
	end
end

-- two eyes that look at the room (+Z)
local function eyes(b, x: number, y: number, z: number, gap: number, size: number)
	for _, s in { -1, 1 } do
		b.add("Ball", { size }, { x + s * gap, y, z }, DARK)
		b.add("Ball", { size * 0.36 }, { x + s * gap + size * 0.15, y + size * 0.2, z + size * 0.38 }, WHITE, M.Neon)
	end
end

local function shell(b, look: Look)
	b.add("Block", { W + 4, 2, D + 4 }, { 0, -1, 0 }, look.Floor, look.FloorMat, { solid = true, name = "Floor" })
	b.add("Block", { W + 4, 2, D + 4 }, { 0, H + 1, 0 }, look.Ceiling, nil, { solid = true, name = "Ceiling" })
	for _, s in { -1, 1 } do
		b.add("Block", { 2, H, D + 4 }, { s * (W / 2 + 1), H / 2, 0 }, look.Wall, look.WallMat, { solid = true, name = "Wall" })
		b.add("Block", { W, H, 2 }, { 0, H / 2, s * (D / 2 + 1) }, look.Wall, look.WallMat, { solid = true, name = "Wall" })
		b.add("Block", { 0.3, 1, D }, { s * (W / 2 - 0.15), 0.5, 0 }, look.Trim)
		b.add("Block", { 0.3, 0.6, D }, { s * (W / 2 - 0.15), H - 0.3, 0 }, look.Trim)
		b.add("Block", { W, 1, 0.3 }, { 0, 0.5, s * (D / 2 - 0.15) }, look.Trim)
		b.add("Block", { W, 0.6, 0.3 }, { 0, H - 0.3, s * (D / 2 - 0.15) }, look.Trim)
		b.add("Block", { 12, 0.3, 2.4 }, { s * 12, H - 0.15, -1 }, look.Light, M.Neon, { light = 44, name = "Lamp" })
	end
	-- the way out
	local z = D / 2 - 0.2
	b.add("Block", { 8, 11, 0.4 }, { 0, 5.5, z }, DARK, M.Metal)
	b.add("Block", { 6.8, 10, 0.5 }, { 0, 5, z - 0.1 }, rgb(70, 200, 120), nil, { name = "ExitDoor" })
	b.add("Ball", { 0.8 }, { -2.4, 5, z - 0.6 }, GOLD, M.Metal)
	Kit.sign(b.add("Block", { 7, 2, 0.4 }, { 0, 12.4, z }, rgb(20, 60, 40)), Enum.NormalId.Front, "EXIT", rgb(120, 255, 170))
	b.add("Block", { 9, 2.4, 0.3 }, { 11, 9, z }, PAPER, nil, { name = "Visitors" })
end

-- a model of its own at a place in the room; tag = Plan.StarTag / Plan.SpinTag
local function figure(b, name: string, at: { number }, yaw: number, scale: number?, tag: string?)
	local f = Kit.new(name, b.Origin * CFrame.new(at[1], at[2], at[3]) * CFrame.Angles(0, math.rad(yaw), 0), scale)
	if tag then
		CollectionService:AddTag(f.Model, tag)
		f.Model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	end
	f.Model.Parent = b.Model
	return f
end

local rooms: { [string]: { Look: Look, Toy: { number }, Talk: { number }, Build: (any) -> () } } = {}

----------------------------------------------------------------------
-- The Luck Department: a rubber duck decides what is in the crates
----------------------------------------------------------------------
rooms.luck = {
	Look = { Floor = rgb(92, 70, 140), FloorMat = M.Fabric, Wall = rgb(232, 218, 190), Trim = WOOD, Ceiling = rgb(240, 238, 230), Light = rgb(255, 240, 205) },
	Toy = { 0, 4, -6 }, Talk = { 0, 13.5, -12 },
	Build = function(b)
		-- the boss
		b.add("Block", { 18, 5, 0.6 }, { 0, 2.5, -7 }, WOOD, M.Wood, SOLID)
		b.add("Block", { 19, 0.6, 6 }, { 0, 5.2, -9.4 }, WOOD:Lerp(DARK, 0.25), M.Wood, SOLID)
		b.add("Block", { 11, 12, 1.4 }, { 0, 7, -16.4 }, rgb(150, 40, 60), M.Fabric)
		local duck = figure(b, "Duck", { 0, 5.4, -12 }, 0, 1, Plan.StarTag)
		local yellow = rgb(255, 214, 50)
		duck.Model.PrimaryPart = duck.add("Ellipsoid", { 6.4, 4.6, 6 }, { 0, 1.8, 0 }, yellow)
		duck.add("Ball", { 4.4 }, { 0, 5.2, 0.8 }, yellow)
		duck.add("Ellipsoid", { 2.8, 0.7, 2 }, { 0, 4.8, 3.4 }, rgb(255, 140, 40))
		for _, s in { -1, 1 } do
			duck.add("Ellipsoid", { 1.2, 2.6, 3.8 }, { s * 3.1, 2.2, -0.4 }, yellow:Lerp(GOLD, 0.5))
			duck.add("Cyl", { 1.7, 0.2 }, { s * 1.05, 5.9, 2.9 }, DARK, nil, { r = { 90, 0, 0 } }) -- glasses
			duck.add("Cyl", { 1.3, 0.24 }, { s * 1.05, 5.9, 2.95 }, WHITE, nil, { r = { 90, 0, 0 } })
			duck.add("Ball", { 0.6 }, { s * 1.05, 5.8, 3 }, DARK)
		end
		duck.add("Block", { 0.9, 0.7, 0.4 }, { 0, 3.3, 2.9 }, RED)
		duck.add("Block", { 1, 2, 0.3 }, { 0, 2, 3 }, RED, nil, { r = { 8, 0, 0 } })
		Kit.sign(b.add("Block", { 8, 1.6, 0.4 }, { 0, 6.3, -6.9 }, GOLD, M.Metal), BACK, "HEAD OF LUCK", DARK)
		b.add("Cyl", { 1.4, 1.6 }, { 7, 6.3, -8 }, WHITE) -- mug
		b.add("Block", { 1.4, 0.3, 2 }, { -6.6, 5.7, -8.4 }, RED) -- stamp pads
		b.add("Block", { 1.4, 0.3, 2 }, { -4.8, 5.7, -8.4 }, rgb(80, 200, 110))
		board(b, "back", 0, 15, 22, 3, "THE LUCK DEPARTMENT", GOLD, rgb(58, 40, 92))
		-- how it works
		board(b, "left", -9, 9.4, 13, 9, "HOW LUCK WORKS\n1. Duck looks at crate\n2. Duck goes 'quack'\n3. That's it", rgb(40, 60, 120), WHITE)
		board(b, "left", 6, 10, 9, 4, "DAYS SINCE THE\nLAST LEAK: 0", RED, PAPER, 3)
		board(b, "right", 9, 10.4, 12, 4, "EMPLOYEE OF THE MONTH:\nDUCK (he voted)", WOOD, PAPER, -2)
		-- filing cabinets: a lot of Common, one tiny Secret
		for i = 0, 4 do
			local x = -20.6 + i * 3.1
			b.add("Block", { 2.9, 8, 3 }, { x, 4, -18.2 }, rgb(140, 148, 160), M.Metal, SOLID)
			for k = 0, 2 do
				b.add("Block", { 1.2, 0.3, 0.3 }, { x, 1.6 + k * 2.6, -16.6 }, DARK, M.Metal)
			end
			Kit.sign(b.add("Block", { 2.2, 0.9, 0.1 }, { x, 7.2, -16.66 }, PAPER), BACK, "COMMON", rgb(110, 110, 120))
		end
		for i = 0, 6 do
			b.add("Block", { 1.6, 0.1, 2 }, { -19 + i * 1.7, 0.1, -13 + (i % 3) * 1.5 }, PAPER, nil, { r = { 0, i * 37, 0 } })
		end
		b.add("Block", { 1.3, 1.3, 1.3 }, { 14, 0.7, -17.6 }, rgb(255, 80, 200), M.Metal)
		Kit.sign(b.add("Block", { 1.2, 0.6, 0.1 }, { 14, 0.8, -16.9 }, PAPER), BACK, "SECRET", RED)
		-- conveyor belt with crates on their way to the duck
		b.add("Block", { 5, 2.4, 26 }, { 19, 1.2, -4 }, DARK, M.Metal, SOLID)
		b.add("Block", { 4.2, 0.2, 26 }, { 19, 2.5, -4 }, rgb(60, 64, 78), M.DiamondPlate)
		for i, c in { rgb(170, 130, 80), rgb(200, 200, 200), rgb(170, 130, 80), rgb(255, 200, 60), rgb(170, 130, 80) } do
			local z = -15 + i * 4.4
			b.add("Block", { 2.8, 2.8, 2.8 }, { 19, 4, z }, c, M.WoodPlanks, { r = { 0, i * 11, 0 } })
			b.add("Block", { 3, 0.5, 3 }, { 19, 4.4, z }, c:Lerp(DARK, 0.4), nil, { r = { 0, i * 11, 0 } })
			b.add("Block", { 0.9, 1.4, 0.2 }, { 17.4, 4, z }, WHITE, nil, { r = { 0, 90, 0 } })
		end
		-- intern desk and the suggestion box, which is a shredder
		table4(b, -17, 6, 7, 4, 3.4, WOOD, M.Wood)
		b.add("Block", { 3.4, 2.4, 0.4 }, { -17, 5, 5.2 }, DARK)
		Kit.sign(b.add("Block", { 3, 2, 0.1 }, { -17, 5, 5.46 }, rgb(40, 60, 90)), BACK, "how to\nquack", rgb(120, 220, 255))
		b.add("Cyl", { 2, 2.4 }, { -17, 1.2, 9.4 }, RED, M.Fabric)
		b.add("Block", { 3.4, 4, 2.4 }, { -12, 2, 16.6 }, rgb(90, 96, 110), M.Metal, SOLID)
		for i = 0, 4 do
			b.add("Block", { 0.4, 1.2, 0.1 }, { -13.2 + i * 0.6, 0.7, 15.3 }, PAPER, nil, { r = { 0, 0, i * 7 - 14 } })
		end
		Kit.sign(b.add("Block", { 3, 1.2, 0.1 }, { -12, 3.2, 15.35 }, PAPER), Enum.NormalId.Front, "IDEAS BOX", DARK)
	end,
}

----------------------------------------------------------------------
-- The Royal Litter Box
----------------------------------------------------------------------
rooms.litter = {
	Look = { Floor = rgb(196, 150, 92), FloorMat = M.Sandstone, Wall = rgb(224, 184, 122), WallMat = M.Sandstone, Trim = rgb(40, 110, 190), Ceiling = rgb(150, 108, 64), Light = rgb(255, 205, 120) },
	Toy = { 0, 3, -0.5 }, Talk = { 0, 11, -6 },
	Build = function(b)
		local sand, blue = rgb(244, 224, 176), rgb(40, 110, 190)
		-- the box
		for _, s in { -1, 1 } do
			b.add("Block", { 26, 2.6, 1.2 }, { 0, 1.3, -8 + s * 7 }, GOLD, M.Metal, SOLID)
			b.add("Block", { 1.2, 2.6, 15.2 }, { s * 13, 1.3, -8 }, GOLD, M.Metal, SOLID)
			for _, z in { -15, -1 } do
				b.add("Ball", { 2 }, { s * 13, 3.2, z }, blue, M.Glass)
			end
		end
		b.add("Block", { 25, 1.6, 13 }, { 0, 0.8, -8 }, sand, M.Sand, SOLID)
		for i, p in { { -9, -11, 4 }, { -4, -6, 3 }, { 3, -12, 5 }, { 8, -7, 4 }, { -8, -4, 2.4 } } do
			b.add("Ellipsoid", { p[3] * 1.3, p[3] * 0.6, p[3] }, { p[1], 1.7, p[2] }, sand:Lerp(rgb(200, 160, 100), i % 2 * 0.4), M.Sand)
		end
		b.add("Ellipsoid", { 1, 0.8, 2.4 }, { 3.4, 2.6, -11 }, rgb(110, 70, 40), nil, { r = { 0, 40, 20 } }) -- the evidence
		b.add("Ellipsoid", { 1, 0.8, 2 }, { -8.6, 2.1, -10 }, rgb(110, 70, 40), nil, { r = { 0, -20, 10 } })
		b.bar({ 9, 1.6, -9 }, { 13, 9, -11 }, 0.8, blue) -- shovel
		b.add("Block", { 3, 0.4, 3.4 }, { 8.6, 1.8, -8.2 }, blue, nil, { r = { 20, 20, 0 } })
		-- the royal cat on its throne of cushions
		b.add("Cyl", { 7, 1.4 }, { -18, 0.7, -14 }, RED, M.Fabric)
		b.add("Cyl", { 6, 1.2 }, { -18, 2, -14 }, rgb(130, 60, 170), M.Fabric)
		local fur = rgb(74, 66, 78)
		local cat = figure(b, "RoyalCat", { -18, 2.6, -14 }, 40, 1, Plan.StarTag)
		cat.Model.PrimaryPart = cat.add("Ellipsoid", { 3.4, 5, 3.6 }, { 0, 2.4, 0 }, fur)
		cat.add("Ball", { 3.2 }, { 0, 5.6, 0.5 }, fur)
		for _, s in { -1, 1 } do
			cat.add("Wedge", { 0.5, 1.6, 1.2 }, { s * 1, 7.4, 0.4 }, fur, nil, { r = { 0, s * 90, 0 } })
			cat.add("Ellipsoid", { 1, 1, 1.6 }, { s * 0.9, 0.6, 1.8 }, fur)
			cat.add("Ellipsoid", { 0.6, 0.35, 0.3 }, { s * 0.7, 5.8, 2 }, rgb(180, 255, 90), M.Neon) -- not amused
			cat.add("Block", { 0.9, 0.2, 0.3 }, { s * 0.7, 6.05, 2.02 }, fur)
		end
		cat.add("Ball", { 0.4 }, { 0, 5.2, 2.1 }, PINK)
		cat.add("Cyl", { 2.8, 0.7 }, { 0, 4, 0.2 }, GOLD, M.Metal)
		cat.add("Cyl", { 2, 0.7 }, { 0, 7.4, 0.3 }, GOLD, M.Metal)
		cat.bar({ 0, 0.6, -1.4 }, { 2.4, 0.5, -2.4 }, 0.8, fur)
		-- giant toys
		b.add("Ball", { 6 }, { 17, 3, -13 }, rgb(240, 90, 140), M.Fabric, SOLID)
		for i = 0, 2 do
			b.add("Cyl", { 6.1, 0.3 }, { 17, 3, -13 }, rgb(200, 60, 110), M.Fabric, { r = { i * 60, 0, 40 } })
		end
		b.bar({ 17, 0.2, -10 }, { 10, 0.2, 3 }, 0.3, rgb(240, 90, 140))
		b.add("Cyl", { 2.6, 13 }, { 19, 6.5, 0 }, rgb(200, 160, 100), M.Fabric, SOLID) -- scratching post
		b.add("Cyl", { 6, 0.8 }, { 19, 0.4, 0 }, blue, nil, SOLID)
		b.add("Cyl", { 6, 0.8 }, { 19, 13.2, 0 }, blue)
		for i = 0, 4 do
			b.add("Block", { 0.2, 2.4, 0.2 }, { 17.7, 5 + i % 2, -1 + i * 0.5 }, DARK, nil, { r = { 12, 0, 0 } })
		end
		-- breakfast
		b.add("Cyl", { 5, 1.4 }, { -17, 0.7, 4 }, blue, nil, SOLID)
		b.add("Cyl", { 4.2, 0.2 }, { -17, 1.4, 4 }, rgb(120, 210, 240), M.Glass)
		b.add("Ellipsoid", { 3, 1, 1.6 }, { -17.2, 1.8, 4 }, rgb(255, 140, 60)) -- a whole fish
		b.add("Block", { 1.3, 0.3, 1.3 }, { -15.4, 1.8, 4 }, rgb(255, 140, 60), nil, { r = { 0, 45, 0 } })
		b.add("Ball", { 0.4 }, { -18.2, 2.1, 4.4 }, DARK)
		-- walls
		board(b, "back", 0, 14.4, 24, 3.2, "THE ROYAL LITTER BOX", GOLD, blue)
		board(b, "back", 0, 10.6, 17, 2.6, "3,000 YEARS. NOBODY CLEANED IT.", rgb(110, 66, 30), rgb(236, 200, 140))
		board(b, "left", -9, 10.5, 9, 7, "🐈👑\nQUEEN MEOWFERTITI", rgb(110, 66, 30), rgb(236, 200, 140))
		board(b, "left", 6, 10.5, 9, 7, "🐈🐟💥\nTHE GREAT FISH WAR", rgb(110, 66, 30), rgb(236, 200, 140))
		board(b, "right", -9, 10.5, 9, 7, "🐁🐁🐁\nBUILT THE PYRAMIDS", rgb(110, 66, 30), rgb(236, 200, 140))
		board(b, "right", 9, 9.5, 8, 5, "TO DO:\n1. nap\n2. nap\n3. scream at 4 AM", DARK, PAPER, -3)
		for _, x in { -21, 21 } do -- torches
			b.bar({ x, 7, -19 }, { x, 9.6, -18 }, 0.7, WOOD, M.Wood)
			b.add("Ellipsoid", { 1.5, 2.4, 1.5 }, { x, 11, -17.7 }, rgb(255, 150, 50), M.Neon)
		end
	end,
}

----------------------------------------------------------------------
-- Dino Staff Room: the dinosaurs are people in suits (or are they?)
----------------------------------------------------------------------
rooms.staff = {
	Look = { Floor = rgb(196, 204, 200), FloorMat = M.Marble, Wall = rgb(150, 190, 150), Trim = rgb(70, 100, 80), Ceiling = rgb(230, 234, 230), Light = rgb(236, 255, 240) },
	Toy = { 9, 4, -16.6 }, Talk = { 0, 11.5, -5.5 },
	Build = function(b)
		local function hollowHead(f, y: number, skin: Color3)
			f.add("Ellipsoid", { 3.4, 3, 5 }, { 0, y, 0.6 }, skin)
			f.add("Ellipsoid", { 2.8, 1.4, 4 }, { 0, y - 1, 1 }, skin:Lerp(WHITE, 0.45))
			for _, s in { -1, 1 } do
				f.add("Ball", { 0.8 }, { s * 1.2, y + 0.9, 1.4 }, WHITE)
				f.add("Ball", { 0.4 }, { s * 1.3, y + 0.9, 1.75 }, DARK)
				for i = 0, 2 do
					f.add("Wedge", { 0.3, 0.5, 0.3 }, { s * 1, y - 0.6, 1.6 + i * 0.5 }, WHITE, nil, { r = { 180, 0, 0 } })
				end
			end
		end
		-- costumes on the rail
		b.bar({ -22.5, 12, -17 }, { -7, 12, -17 }, 0.4, STEEL, M.Metal)
		for _, x in { -22, -7.4 } do
			b.bar({ x, 0, -17 }, { x, 12, -17 }, 0.5, STEEL, M.Metal)
		end
		for i, suit in { { rgb(110, 160, 70), "REX" }, { rgb(196, 110, 90), "TRICERATOPS\n(3 persons)" }, { rgb(90, 140, 200), "NECK GUY" } } do
			local x = -24 + i * 4.8
			local skin = suit[1] :: Color3
			b.bar({ x, 12, -17 }, { x, 11, -17 }, 0.2, STEEL, M.Metal)
			b.add("Ellipsoid", { 3.8, 6.4, 2.4 }, { x, 7, -17 }, skin, M.Fabric)
			b.add("Ellipsoid", { 2.4, 4.6, 0.6 }, { x, 6.8, -15.9 }, skin:Lerp(WHITE, 0.45), M.Fabric)
			b.add("Block", { 0.3, 4.4, 0.2 }, { x, 7, -15.6 }, STEEL, M.Metal) -- zipper
			for _, s in { -1, 1 } do
				b.bar({ x + s * 1, 4.6, -17 }, { x + s * 1.1, 1.4, -17 }, 1.3, skin, M.Fabric)
				b.bar({ x + s * 1.7, 8.6, -16.8 }, { x + s * 2, 6.6, -16 }, 0.7, skin, M.Fabric)
			end
			Kit.sign(b.add("Block", { 3.2, 1.2, 0.1 }, { x, 13, -16.8 }, PAPER), BACK, suit[2] :: string, DARK)
		end
		-- lunch table with a tired actor; his head lies next to the sandwich
		table4(b, 0, -5, 13, 5, 3.4, rgb(230, 232, 236))
		local green = rgb(120, 180, 80)
		local actor = figure(b, "Actor", { 0, 0, -9 }, 0, 1, Plan.StarTag)
		actor.Model.PrimaryPart = actor.add("Ellipsoid", { 4, 5.4, 3.4 }, { 0, 3.6, 0 }, green, M.Fabric)
		actor.add("Ellipsoid", { 2.8, 4, 0.8 }, { 0, 3.5, 1.5 }, green:Lerp(WHITE, 0.45), M.Fabric)
		actor.add("Cyl", { 2.6, 0.7 }, { 0, 6.1, 0 }, green:Lerp(DARK, 0.3), M.Fabric)
		actor.add("Block", { 1.9, 2, 1.9 }, { 0, 7.4, 0 }, rgb(240, 200, 160)) -- a normal, very tired person
		actor.add("Block", { 2.1, 0.8, 2.1 }, { 0, 8.5, -0.1 }, rgb(90, 60, 40))
		for _, s in { -1, 1 } do
			actor.add("Block", { 0.5, 0.15, 0.1 }, { s * 0.45, 7.6, 1 }, DARK)
			actor.add("Block", { 0.5, 0.15, 0.1 }, { s * 0.45, 7.25, 1 }, rgb(190, 150, 170))
			actor.bar({ s * 1.8, 5, 0.4 }, { s * 1.6, 3.9, 2.4 }, 0.8, green, M.Fabric)
		end
		actor.add("Block", { 0.6, 0.12, 0.1 }, { 0, 6.8, 1 }, rgb(150, 80, 70))
		actor.bar({ 0, 2, -1.4 }, { 1, 0.8, -4 }, 1.4, green, M.Fabric)
		local head = figure(b, "RexHead", { -4.4, 2, -5 }, -25)
		hollowHead(head, 2.9, green)
		b.add("Block", { 2, 0.5, 2 }, { 1.4, 3.7, -4.4 }, rgb(240, 214, 160))
		b.add("Block", { 2.2, 0.2, 2.2 }, { 1.4, 4, -4.4 }, rgb(110, 200, 80))
		b.add("Block", { 2, 0.5, 2 }, { 1.4, 4.3, -4.4 }, rgb(240, 214, 160))
		b.add("Cyl", { 1, 1.3 }, { 4.4, 4, -5.4 }, WHITE)
		for _, x in { -4, 4 } do
			b.add("Block", { 3, 0.5, 3 }, { x, 2, -0.6 }, rgb(255, 150, 60), nil, SOLID)
			b.add("Cyl", { 0.6, 2 }, { x, 1, -0.6 }, STEEL, M.Metal)
		end
		-- time clock
		b.add("Block", { 4.4, 5, 1.4 }, { 9, 6, -19 }, rgb(70, 78, 96), M.Metal)
		b.add("Cyl", { 3, 0.3 }, { 9, 7, -18.2 }, WHITE, nil, { r = { 90, 0, 0 } })
		b.add("Block", { 0.2, 1.2, 0.2 }, { 9, 7.5, -18 }, DARK)
		b.add("Block", { 0.9, 0.2, 0.2 }, { 9.4, 7, -18 }, DARK)
		b.add("Block", { 2.6, 0.4, 0.4 }, { 9, 4.6, -18.2 }, GOLD, M.Metal)
		-- lockers
		for i, name in { "REX", "STEGGY", "TINA", "METEOR\n(keep shut)" } do
			local z = -14 + i * 4
			b.add("Block", { 3, 10, 3.8 }, { 22.4, 5, z }, if i == 4 then rgb(200, 80, 60) else rgb(90, 130, 170), M.Metal, SOLID)
			for k = 0, 2 do
				b.add("Block", { 0.1, 0.2, 2 }, { 20.86, 8.2 - k * 0.5, z }, DARK)
			end
			Kit.sign(b.add("Block", { 2.8, 1.2, 0.1 }, { 20.84, 6, z }, PAPER, nil, { r = { 0, -90, 0 } }), BACK, name, DARK)
		end
		-- coffee corner
		b.add("Block", { 4, 3.6, 8 }, { -21.6, 1.8, 2 }, rgb(210, 214, 220), nil, SOLID)
		b.add("Block", { 2.4, 3.4, 2.4 }, { -21.8, 5.3, 0 }, DARK, M.Metal)
		b.add("Cyl", { 1.3, 1.5 }, { -21.4, 4.4, 3 }, rgb(110, 70, 40), M.Glass)
		board(b, "left", -4, 9.6, 6, 2.6, "DECAF IS EXTINCT", RED, PAPER, 2)
		-- walls
		board(b, "back", 0, 15.2, 20, 2.8, "DINO STAFF ROOM", rgb(190, 255, 140), rgb(40, 70, 50))
		board(b, "back", 17, 8.6, 9, 8, "EMPLOYEE OF\nTHE MONTH\n🦖\nREX (66 million\nyears in a row)", rgb(60, 90, 60), PAPER)
		board(b, "left", 9, 9.4, 10, 8, "STAFF RULES\n1. Keep your head on\n2. No roaring at lunch\n3. Meteor? Not our job", rgb(60, 90, 60), PAPER)
		board(b, "right", 11, 9.4, 9, 6, "HAVE YOU SEEN\nTHE REAL ONE?\nCALL US. HURRY.", RED, PAPER, -3)
		b.add("Ellipsoid", { 5, 0.3, 7 }, { 8, 0.1, 9 }, rgb(150, 130, 100)) -- a very real footprint
		for i = -1, 1 do
			b.add("Ellipsoid", { 1.6, 0.3, 3 }, { 8 + i * 1.8, 0.1, 4.6 + math.abs(i) * 0.6 }, rgb(150, 130, 100), nil, { r = { 0, -i * 16, 0 } })
		end
	end,
}

----------------------------------------------------------------------
-- Ghost Pajama Party
----------------------------------------------------------------------
rooms.slumber = {
	Look = { Floor = rgb(255, 196, 224), FloorMat = M.Carpet, Wall = rgb(214, 190, 255), Trim = WHITE, Ceiling = rgb(70, 60, 120), Light = rgb(255, 214, 240) },
	Toy = { 0, 3, -2 }, Talk = { 0, 11, -8 },
	Build = function(b)
		local function ghost(x: number, z: number, yaw: number, scale: number, tint: Color3, extra: ((any) -> ())?)
			local g = figure(b, "PartyGhost", { x, 1, z }, yaw, scale, Plan.StarTag)
			g.Model.PrimaryPart = g.add("Ellipsoid", { 3.6, 5.4, 3.4 }, { 0, 3.2, 0 }, tint)
			g.add("Cyl", { 3.4, 2 }, { 0, 1.8, 0 }, tint)
			for i = 0, 4 do
				local a = i / 5 * math.pi * 2
				g.add("Ball", { 1.3 }, { math.cos(a) * 1.15, 0.9, math.sin(a) * 1.15 }, tint)
			end
			eyes(g, 0, 4.2, 1.35, 0.7, 0.8)
			for _, s in { -1, 1 } do
				g.add("Ellipsoid", { 0.7, 0.4, 0.2 }, { s * 1.15, 3.4, 1.45 }, PINK)
				g.add("Ellipsoid", { 1.5, 0.9, 0.9 }, { s * 1.9, 2.8, 0.7 }, tint)
			end
			g.add("Ellipsoid", { 0.6, 0.8, 0.3 }, { 0, 3.2, 1.6 }, rgb(120, 60, 90))
			if extra then
				extra(g)
			end
		end
		-- sleeping bags in a circle around the snacks, a ghost on each
		local bags = { rgb(255, 120, 170), rgb(120, 200, 255), rgb(255, 210, 100), rgb(150, 230, 160) }
		for i, p in { { -9, -6, 60 }, { -4.5, -12.5, 20 }, { 4.5, -12.5, -20 }, { 9, -6, -60 } } do
			local cf = { p[1], 0.5, p[2] }
			b.add("Block", { 4.6, 0.9, 8 }, cf, bags[i], M.Fabric, { r = { 0, p[3], 0 } })
			ghost(p[1], p[2], p[3], 0.85 + i % 2 * 0.15, if i == 3 then rgb(210, 255, 220) else WHITE, function(g)
				if i == 1 then -- hair rollers
					for k = -1, 1 do
						g.add("Cyl", { 0.8, 1.2 }, { k * 0.9, 5.9 - math.abs(k) * 0.3, 0 }, rgb(255, 110, 190), nil, { r = { 90, 0, 0 } })
					end
				elseif i == 2 then -- sleeping hat
					g.add("Ellipsoid", { 2.8, 1.4, 2.8 }, { 0, 5.6, 0 }, rgb(90, 130, 230), M.Fabric)
					g.bar({ 0, 6, 0 }, { 1.8, 6.6, 0 }, 0.9, rgb(90, 130, 230), M.Fabric)
					g.add("Ball", { 0.9 }, { 2.2, 6.4, 0 }, WHITE, M.Fabric)
				elseif i == 3 then -- cucumber mask
					for _, s in { -1, 1 } do
						g.add("Cyl", { 1.2, 0.2 }, { s * 0.7, 4.2, 1.8 }, rgb(130, 210, 100), nil, { r = { 90, 0, 0 } })
					end
				else -- teddy
					g.add("Ellipsoid", { 1.3, 1.5, 1.1 }, { 0, 2.2, 2 }, rgb(170, 120, 80), M.Fabric)
					g.add("Ball", { 1.1 }, { 0, 3.2, 2 }, rgb(170, 120, 80), M.Fabric)
				end
			end)
		end
		-- snacks
		b.add("Cyl", { 6, 0.3 }, { 0, 0.15, -5 }, rgb(170, 120, 230), M.Fabric)
		b.add("Cyl", { 2.6, 2 }, { 0, 1.2, -5 }, RED)
		for i = 0, 6 do
			b.add("Ball", { 0.9 }, { math.cos(i * 0.9) * 0.8, 2.4 + i % 2 * 0.3, -5 + math.sin(i * 0.9) * 0.8 }, rgb(255, 244, 200))
		end
		b.add("Block", { 2, 0.3, 2 }, { 2, 0.45, -3.6 }, rgb(250, 190, 90), nil, { r = { 0, 30, 0 } })
		-- TV
		b.add("Block", { 9, 2, 2.4 }, { 0, 1, -18.6 }, WOOD, M.Wood, SOLID)
		b.add("Block", { 10, 6.4, 0.8 }, { 0, 5.4, -19 }, DARK)
		Kit.sign(b.add("Block", { 9.2, 5.6, 0.1 }, { 0, 5.4, -18.56 }, rgb(20, 24, 60)), BACK, "NIGHT OF THE\nLIVING PEOPLE 3", rgb(255, 90, 90), rgb(20, 24, 60))
		-- night light, because the dark is scary
		b.add("Cyl", { 2, 0.8 }, { -14, 0.4, -16.6 }, WHITE)
		b.add("Ball", { 2.6 }, { -14, 2, -16.6 }, rgb(255, 230, 130), M.Neon, { light = 14 })
		Kit.sign(b.add("Block", { 5, 1.6, 0.2 }, { -14, 5, -19.7 }, PAPER), BACK, "DO NOT TURN OFF!!!", RED)
		-- pillow fort
		for i = 0, 5 do
			b.add("Ellipsoid", { 4.4, 2, 3 }, { 15 + i % 3 * 3, 1 + math.floor(i / 3) * 1.8, -14 + (i % 2) * 0.6 }, bags[i % 4 + 1], M.Fabric, { r = { 0, i * 24, 0 } })
		end
		b.add("Block", { 9.6, 0.3, 7 }, { 18, 6.2, -14 }, WHITE, M.Fabric, { r = { 0, 0, -7 } })
		Kit.sign(b.add("Block", { 4.4, 1.6, 0.2 }, { 18, 7.6, -10.4 }, PAPER), BACK, "NO HUMANS", PINK)
		for _, x in { 13.6, 22.4 } do
			b.bar({ x, 0, -11 }, { x, 6.4, -11 }, 0.3, WOOD, M.Wood)
		end
		-- fairy lights and stars
		for i = 0, 14 do
			local x = -21 + i * 3
			b.add("Ball", { 0.7 }, { x, 14.4 - math.sin(i / 14 * math.pi * 3) ^ 2 * 1.6, -19.2 }, bags[i % 4 + 1], M.Neon)
		end
		for i = 0, 11 do
			b.add("Cyl", { 1 + i % 3 * 0.5, 0.1 }, { -20 + (i * 17) % 41, H - 0.05, -17 + (i * 11) % 33 }, rgb(255, 240, 160), M.Neon)
		end
		board(b, "left", -8, 9.6, 13, 6.4, "THINGS THAT GO BUMP:\n1. Us\n2. The fridge\n3. Gary (stop it, Gary)", rgb(110, 70, 160), PAPER, 2)
		board(b, "left", 8, 10, 8, 6, "😱\nWANTED:\nTHE VACUUM CLEANER", RED, PAPER, -3)
		board(b, "right", -2, 9.6, 12, 6, "TONIGHT: TRUTH OR SCARE\nSCORE: SCARE 0", rgb(110, 70, 160), PAPER, -2)
		b.add("Block", { 6, 4, 9 }, { 21, 2, 6 }, WHITE, nil, SOLID) -- dresser with a mirror that shows nobody
		b.add("Ellipsoid", { 0.4, 6, 5 }, { 23.6, 8, 6 }, rgb(200, 230, 250), M.Glass)
		Kit.sign(b.add("Block", { 4, 1.2, 0.1 }, { 17.94, 2.6, 6 }, PAPER, nil, { r = { 0, -90, 0 } }), BACK, "I look great", PINK)
	end,
}

----------------------------------------------------------------------
-- Dr. Molar, the dentist of Candy Land
----------------------------------------------------------------------
rooms.dentist = {
	Look = { Floor = rgb(224, 246, 250), FloorMat = M.Marble, Wall = rgb(190, 236, 236), Trim = rgb(255, 130, 190), Ceiling = WHITE, Light = rgb(235, 250, 255) },
	Toy = { 0, 4, -3 }, Talk = { -6, 13, -9 },
	Build = function(b)
		local teal = rgb(60, 190, 200)
		-- the chair
		b.add("Cyl", { 5, 0.6 }, { 0, 0.3, -7 }, STEEL, M.Metal)
		b.add("Cyl", { 1.4, 2 }, { 0, 1.4, -7 }, STEEL, M.Metal)
		b.add("Block", { 4, 0.9, 5 }, { 0, 2.8, -6 }, teal, M.Fabric, SOLID)
		b.add("Block", { 4, 6, 0.9 }, { 0, 5.4, -9.4 }, teal, M.Fabric, { r = { -24, 0, 0 } })
		b.add("Block", { 2.4, 1.6, 0.9 }, { 0, 8.6, -10.8 }, teal, M.Fabric, { r = { -24, 0, 0 } })
		b.add("Block", { 3.6, 0.6, 3 }, { 0, 1.8, -2.6 }, teal, M.Fabric, { r = { 28, 0, 0 } })
		for _, s in { -1, 1 } do
			b.add("Block", { 0.6, 0.5, 4 }, { s * 2.4, 4.2, -6.6 }, DARK)
		end
		-- a gummy bear is still waiting for the doctor
		local gummy = rgb(255, 80, 110)
		local bear = figure(b, "GummyBear", { 0, 3.2, -7.4 }, 0, 0.8)
		bear.add("Ellipsoid", { 3, 3.4, 2.6 }, { 0, 1.7, 0 }, gummy, M.Glass, { t = 0.2 })
		bear.add("Ball", { 2.6 }, { 0, 4.2, 0.1 }, gummy, M.Glass, { t = 0.2 })
		for _, s in { -1, 1 } do
			bear.add("Ball", { 1 }, { s * 1, 5.4, 0 }, gummy, M.Glass, { t = 0.2 })
			bear.add("Ellipsoid", { 1.1, 1.1, 2 }, { s * 1, 0.6, 1.4 }, gummy, M.Glass, { t = 0.2 })
			bear.add("Ball", { 0.4 }, { s * 0.6, 4.5, 1.2 }, DARK)
		end
		bear.add("Ball", { 0.8 }, { 0, 3.7, 1.2 }, DARK) -- AAAH
		-- Dr. Molar is a tooth
		local doc = figure(b, "DrMolar", { -7, 0, -9 }, 24, 1.15, Plan.StarTag)
		doc.Model.PrimaryPart = doc.add("Ellipsoid", { 5.4, 5.4, 4 }, { 0, 5.4, 0 }, WHITE)
		for _, s in { -1, 1 } do
			doc.add("Ball", { 2.7 }, { s * 1.4, 7.6, 0 }, WHITE)
			doc.bar({ s * 1.3, 4, 0 }, { s * 1.6, 0.3, 0 }, 1.8, WHITE)
			doc.bar({ s * 2.4, 5, 0.4 }, { s * 3.8, 5.8, 2 }, 0.7, WHITE)
		end
		eyes(doc, 0, 6.2, 1.9, 0.9, 0.9)
		doc.add("Block", { 3, 1.5, 0.3 }, { 0, 4.8, 2 }, rgb(150, 220, 240)) -- mask
		doc.add("Cyl", { 2, 0.4 }, { 0, 8.2, 1.4 }, STEEL, M.Metal, { r = { 70, 0, 0 } })
		doc.add("Cyl", { 1.4, 0.44 }, { 0, 8.25, 1.5 }, rgb(255, 250, 200), M.Neon, { r = { 70, 0, 0 } })
		doc.bar({ 3.8, 5.8, 2 }, { 4.6, 7.6, 3 }, 0.3, STEEL, M.Metal) -- the drill
		doc.add("Ball", { 0.8 }, { 4.7, 7.8, 3.1 }, STEEL, M.Metal)
		doc.add("Block", { 2, 0.8, 0.1 }, { 1.2, 3.3, 1.8 }, PAPER)
		-- lamp, tray, sink
		b.bar({ 6, 0, -12 }, { 6, 13, -12 }, 0.7, STEEL, M.Metal)
		b.bar({ 6, 13, -12 }, { 1.4, 12, -7 }, 0.5, STEEL, M.Metal)
		b.add("Cyl", { 3.4, 0.8 }, { 1.2, 11.7, -6.8 }, WHITE, nil, { r = { 14, 0, 0 } })
		b.add("Cyl", { 2.6, 0.3 }, { 1.2, 11.2, -6.7 }, rgb(255, 250, 210), M.Neon, { r = { 14, 0, 0 } })
		b.add("Block", { 4, 0.3, 3 }, { 6.6, 4, -6 }, STEEL, M.Metal)
		b.bar({ 6.6, 0, -6 }, { 6.6, 4, -6 }, 0.5, STEEL, M.Metal)
		b.bar({ 5.4, 4.4, -6 }, { 7.6, 4.4, -6.6 }, 0.25, rgb(220, 224, 232), M.Metal)
		b.add("Block", { 2.6, 0.7, 0.6 }, { 6.8, 4.5, -5 }, rgb(150, 100, 60)) -- hammer, just in case
		b.add("Block", { 0.9, 1.2, 1.2 }, { 8, 4.7, -5 }, STEEL, M.Metal)
		-- candy cabinet right next to it
		b.add("Block", { 10, 10, 3 }, { 17, 5, -18.4 }, WHITE, nil, SOLID)
		for r = 0, 2 do
			b.add("Block", { 9, 0.3, 0.6 }, { 17, 1.8 + r * 3, -16.7 }, STEEL, M.Metal)
			for c = 0, 3 do
				b.add(if (r + c) % 2 == 0 then "Ball" else "Cyl", { 1.7, 1.7 }, { 13.8 + c * 2.1, 2.9 + r * 3, -16.6 }, Color3.fromHSV((r * 4 + c) / 12, 0.6, 1))
			end
		end
		Kit.sign(b.add("Block", { 8, 1.4, 0.2 }, { 17, 10.9, -16.8 }, PINK), BACK, "PRIZES (SUGAR 100%)", WHITE)
		-- jar of gold teeth
		b.add("Cyl", { 3, 3.6 }, { -20, 5.6, -14 }, rgb(210, 240, 250), M.Glass, { t = 0.5 })
		b.add("Block", { 5, 3.8, 5 }, { -20.4, 1.9, -14 }, teal, nil, SOLID)
		for i = 0, 5 do
			b.add("Ellipsoid", { 0.8, 1, 0.7 }, { -20 + math.cos(i) * 0.8, 4.6 + i * 0.35, -14 + math.sin(i) * 0.8 }, GOLD, M.Metal)
		end
		-- waiting room
		for i, c in { rgb(255, 210, 90), rgb(255, 130, 190), rgb(130, 220, 140) } do
			local z = 0 + i * 4
			b.add("Block", { 3, 0.5, 3 }, { -21.6, 2, z }, c, nil, SOLID)
			b.add("Block", { 0.5, 3.4, 3 }, { -23, 3.8, z }, c)
			b.add("Block", { 2.4, 1.8, 0.4 }, { -21.6, 0.9, z }, STEEL, M.Metal)
		end
		b.add("Ball", { 2 }, { -21.4, 3.3, 8 }, rgb(240, 235, 220)) -- skull, it waited too long
		eyes(b, -20.7, 3.4, 8.6, 0.35, 0.5)
		board(b, "left", 8 - 16, 10, 10, 5, "NOW SERVING: 4\nYOU ARE: 9,999,999", RED, DARK)
		board(b, "back", -2, 15, 22, 3, "DR. MOLAR, DENTIST", rgb(255, 90, 160), WHITE)
		board(b, "back", -14, 9, 9, 7, "FLOSS DAILY\n(the string,\nnot the dance)", rgb(40, 120, 150), PAPER, 2)
		board(b, "right", -4, 9.6, 12, 7, "SUGAR:\nOUR BEST CUSTOMER\n🍭 ❤️ 🦷", rgb(255, 90, 160), PAPER)
		-- x-ray of a gummy bear: nothing but smaller bears
		b.add("Block", { 0.3, 6, 8 }, { 23.7, 8.6, 9 }, DARK)
		for _, p in { { 9, 9, 2.6 }, { 9, 11, 1.8 }, { 7.9, 11.8, 0.8 }, { 10.1, 11.8, 0.8 }, { 7.6, 7.2, 1 }, { 10.4, 7.2, 1 } } do
			b.add("Ball", { p[3] }, { 23.3, p[2] - 0.8, p[1] }, rgb(150, 220, 255), M.Neon, { t = 0.3 })
		end
	end,
}

----------------------------------------------------------------------
-- Snowman Hiding Program
----------------------------------------------------------------------
rooms.snowman = {
	Look = { Floor = rgb(214, 238, 250), FloorMat = M.Snow, Wall = rgb(170, 214, 240), WallMat = M.Ice, Trim = WHITE, Ceiling = rgb(200, 226, 244), Light = rgb(215, 240, 255) },
	Toy = { 0, 4, -5 }, Talk = { 0, 14.5, -10 },
	Build = function(b)
		local snow = rgb(250, 252, 255)
		local steve = figure(b, "Steve", { 0, 0, -10 }, 0, 1, Plan.StarTag)
		steve.Model.PrimaryPart = steve.add("Ball", { 6 }, { 0, 2.6, 0 }, snow, M.Snow)
		steve.add("Ball", { 4.6 }, { 0, 6.6, 0 }, snow, M.Snow)
		steve.add("Ball", { 3.6 }, { 0, 9.8, 0 }, snow, M.Snow)
		steve.bar({ 0, 9.7, 1.6 }, { 0, 9.5, 3.8 }, 0.7, rgb(255, 140, 40))
		steve.add("Cyl", { 4.8, 0.4 }, { 0, 11.2, 0 }, rgb(90, 70, 50)) -- detective hat
		steve.add("Cyl", { 3, 1.6 }, { 0, 12, 0 }, rgb(90, 70, 50))
		steve.add("Cyl", { 3.1, 0.5 }, { 0, 11.6, 0 }, DARK)
		for _, s in { -1, 1 } do
			steve.add("Block", { 1.5, 0.9, 0.3 }, { s * 0.9, 10.3, 1.7 }, DARK) -- sunglasses
			steve.add("Ellipsoid", { 1.5, 0.7, 0.5 }, { s * 0.7, 8.9, 1.8 }, rgb(70, 46, 34), nil, { r = { 0, 0, s * 14 } }) -- moustache
			steve.bar({ s * 2, 7, 0.4 }, { s * 4.4, 8.4, 1.4 }, 0.4, WOOD, M.Wood)
		end
		steve.add("Block", { 1.4, 0.3, 0.3 }, { 0, 10.3, 1.75 }, DARK)
		steve.add("Block", { 0.7, 2.6, 0.3 }, { 0, 6.4, 2.3 }, RED) -- tie
		Kit.sign(steve.add("Block", { 2.6, 1.3, 0.2 }, { -1.3, 7.6, 2 }, WHITE, nil, { r = { -14, -16, 5 } }), BACK, "HI, I'M\nSTEVE", rgb(40, 90, 200))
		b.add("Cyl", { 9, 0.15 }, { 0, 0.08, -10 }, rgb(140, 205, 240), M.Glass, { t = 0.3 })
		-- fans keep him alive
		for _, s in { -1, 1 } do
			b.add("Cyl", { 3, 0.5 }, { s * 9, 0.25, -11 }, DARK, M.Metal)
			b.bar({ s * 9, 0, -11 }, { s * 9, 5, -11 }, 0.5, STEEL, M.Metal)
			b.add("Cyl", { 5, 0.3 }, { s * 9, 7, -11 }, rgb(220, 235, 245), M.Metal, { r = { 0, 0, 90 }, t = 0.6 })
			local fan = figure(b, "Fan", { s * 9, 7, -11 }, 0, 1, Plan.SpinTag)
			fan.Model.PrimaryPart = fan.add("Ball", { 1 }, { 0, 0, 0 }, rgb(80, 150, 230))
			for k = 0, 2 do
				local a = k / 3 * math.pi * 2
				fan.add("Block", { 0.2, 2, 1 }, { 0, math.cos(a) * 1.2, math.sin(a) * 1.2 }, rgb(80, 150, 230), nil, { r = { math.deg(a), 0, 0 } })
			end
		end
		-- ice furniture
		b.add("Block", { 9, 2, 5 }, { -17.6, 1, -14 }, rgb(150, 215, 250), M.Ice, SOLID)
		b.add("Block", { 9, 4, 1.4 }, { -17.6, 3, -17.4 }, rgb(150, 215, 250), M.Ice, SOLID)
		b.add("Ellipsoid", { 3, 1.2, 2 }, { -20, 2.6, -14 }, WHITE, M.Snow)
		table4(b, 16, -14, 8, 5, 3.4, rgb(150, 215, 250), M.Ice)
		b.add("Block", { 2, 2.6, 0.2 }, { 14.4, 4.8, -14 }, rgb(150, 40, 50), nil, { r = { -20, 0, 0 } }) -- passport
		Kit.sign(b.add("Block", { 1.8, 2.2, 0.1 }, { 14.4, 4.85, -13.86 }, PAPER, nil, { r = { -20, 0, 0 } }), BACK, "NAME: STEVE\nHUMAN: YES", DARK)
		for i = 0, 2 do
			b.bar({ 17 + i * 0.8, 3.6, -13 }, { 17.6 + i * 0.8, 3.6, -15 }, 0.5, rgb(255, 140, 40)) -- spare noses
		end
		Kit.sign(b.add("Block", { 3.4, 1, 0.1 }, { 17.6, 2.7, -11.4 }, PAPER), BACK, "SPARE NOSES", RED)
		-- old friends that did not make it out of the lava in time
		for i, x in { -15, -10.4 } do
			b.add("Cyl", { 3.6, 0.2 }, { x, 0.1, 8 + i }, rgb(140, 205, 240), M.Glass, { t = 0.2 })
			b.bar({ x, 0.4, 8 + i }, { x + 1.4, 0.4, 8.6 + i }, 0.5, rgb(255, 140, 40))
			b.add("Cyl", { 2, 0.2 }, { x - 0.6, 0.3, 7.4 + i }, DARK)
			b.add("Cyl", { 1.2, 1 }, { x - 0.6, 0.8, 7.4 + i }, DARK)
		end
		Kit.sign(b.add("Block", { 6, 1.6, 0.3 }, { -12.6, 1, 5.6 }, PAPER, nil, { r = { -20, 0, 0 } }), BACK, "THEY WENT OUTSIDE", RED)
		for i, p in { { -21, -4, 3 }, { -20, 0, 2 }, { 21, -3, 3 }, { 20, 3, 2.2 }, { 21.6, 8, 3.4 } } do
			b.add("Ball", { p[3] * 1.7 }, { p[1], p[3] * 0.4, p[2] }, snow, M.Snow, { solid = i % 2 == 1 })
		end
		for i = 0, 11 do -- icicles
			local len = 1.4 + (i * 7) % 5 * 0.5
			b.add("Ellipsoid", { 0.8, len * 2, 0.8 }, { -20 + (i * 13) % 41, H, -18 + (i * 5) % 14 }, rgb(200, 236, 255), M.Ice)
		end
		board(b, "back", 0, 15.8, 24, 2.6, "SNOWMAN HIDING PROGRAM", rgb(40, 90, 160), WHITE)
		board(b, "left", -8, 9.6, 12, 7.4, "PLACES TO AVOID\n1. Outside\n2. Outside, but warmer\n3. Kids with carrots", rgb(40, 90, 160), PAPER, 2)
		board(b, "left", 7, 9.6, 8, 6, "🌡️\nCOZY: -40°\nPANIC: -2°", RED, PAPER, -2)
		board(b, "right", -6, 9.8, 10, 7, "WITNESS NO. 7\n⛄ ➡ 🕵️\nNOBODY WILL EVER KNOW", DARK, PAPER, -2)
		board(b, "right", 8, 9.8, 9, 6, "DAYS WITHOUT\nMELTING: 12\n(new record!)", rgb(40, 90, 160), PAPER, 2)
	end,
}

----------------------------------------------------------------------
-- The Cloud (Literally): where all the files live
----------------------------------------------------------------------
rooms.cloud = {
	Look = { Floor = rgb(60, 70, 100), FloorMat = M.DiamondPlate, Wall = rgb(196, 220, 250), Trim = rgb(90, 170, 255), Ceiling = rgb(236, 244, 255), Light = rgb(210, 230, 255) },
	Toy = { 12, 3, -15 }, Talk = { 0, 14, -10 },
	Build = function(b)
		-- the engine: one hamster
		b.add("Block", { 12, 1, 6 }, { 0, 0.5, -12 }, DARK, M.Metal, SOLID)
		for _, s in { -1, 1 } do
			b.bar({ s * 3, 1, -14.6 }, { 0, 7, -14.6 }, 0.6, STEEL, M.Metal)
		end
		local wheel = figure(b, "HamsterWheel", { 0, 7, -12 }, 90, 1, Plan.SpinTag)
		wheel.Model.PrimaryPart = wheel.add("Cyl", { 0.8, 5.6 }, { 0, 0, 0 }, STEEL, M.Metal, { r = { 0, 0, 90 } })
		for i = 0, 11 do
			local a = i / 12 * math.pi * 2
			wheel.add("Block", { 4, 0.3, 2.8 }, { 0, math.cos(a) * 5, math.sin(a) * 5 }, if i % 2 == 0 then rgb(255, 170, 60) else rgb(255, 210, 110), nil, { r = { math.deg(a), 0, 0 } })
			if i % 4 == 0 then
				wheel.bar({ 2.2, 0, 0 }, { 2.2, math.cos(a) * 5, math.sin(a) * 5 }, 0.3, STEEL, M.Metal)
			end
		end
		local fur, cream = rgb(222, 150, 80), rgb(255, 236, 205)
		local ham = figure(b, "Hamster", { 0, 2.3, -12 }, 90, 0.8, Plan.StarTag)
		ham.Model.PrimaryPart = ham.add("Ellipsoid", { 3.2, 3, 4 }, { 0, 1.7, 0 }, fur)
		ham.add("Ball", { 2.6 }, { 0, 2.8, 1.6 }, fur)
		ham.add("Ellipsoid", { 2.4, 2, 3 }, { 0, 1.2, 0.3 }, cream)
		eyes(ham, 0, 3.2, 2.7, 0.6, 0.5)
		ham.add("Ball", { 0.4 }, { 0, 2.7, 2.95 }, PINK)
		for _, s in { -1, 1 } do
			ham.add("Ball", { 0.9 }, { s * 0.9, 4.1, 1.4 }, PINK)
			ham.add("Ball", { 1.1 }, { s * 0.9, 2.4, 2.3 }, cream) -- cheeks full of data
			ham.add("Ellipsoid", { 0.7, 0.6, 1.2 }, { s * 0.9, 0.3, 1 }, PINK)
		end
		ham.add("Cyl", { 2.7, 0.5 }, { 0, 3.7, 1.5 }, RED, M.Fabric, { r = { 14, 0, 0 } }) -- sweatband
		Kit.sign(b.add("Block", { 9, 1.4, 0.2 }, { 0, 0.9, -8.9 }, rgb(20, 24, 40)), BACK, "MAIN ENGINE. DO NOT PET (he stops)", rgb(120, 220, 255))
		-- server racks
		for i = 0, 3 do
			for _, s in { -1, 1 } do
				local x, z = s * 21.6, -15 + i * 6
				b.add("Block", { 4, 12, 4.6 }, { x, 6, z }, rgb(40, 46, 66), M.Metal, SOLID)
				for k = 0, 3 do
					b.add("Block", { 0.1, 0.4, 3.6 }, { x - s * 2.06, 2 + k * 2.1, z }, rgb(24, 28, 42))
					b.add("Block", { 0.14, 0.4, 0.4 + (i + k) % 3 * 0.7 }, { x - s * 2.1, 2.8 + k * 2.1, z - 0.8 }, ({ rgb(90, 255, 140), rgb(90, 190, 255), rgb(255, 190, 70) })[(i + k * 2) % 3 + 1], M.Neon)
				end
			end
		end
		for i, t in { "SELFIES", "MORE SELFIES", "CATS", "HOMEWORK\n(empty)" } do
			Kit.sign(b.add("Block", { 4, 1.6, 0.1 }, { -19.5, 11, -21 + i * 6 }, PAPER, nil, { r = { 0, 90, 0 } }), BACK, t, DARK)
		end
		for i, t in { "PASSWORDS\n(it's 1234)", "MEMES", "LAG (fresh)", "YOUR OLD POSTS" } do
			Kit.sign(b.add("Block", { 4, 1.6, 0.1 }, { 19.5, 11, -21 + i * 6 }, PAPER, nil, { r = { 0, -90, 0 } }), BACK, t, DARK)
		end
		-- one plug for the whole internet
		b.add("Block", { 3, 3, 0.4 }, { 12, 3, -19.7 }, WHITE)
		b.add("Block", { 1.6, 1.6, 1.2 }, { 12, 3, -19 }, DARK)
		local cable = { { 12, 3, -18.4 }, { 11, 0.3, -16 }, { 8, 0.3, -14 }, { 5.6, 0.6, -13 } }
		for i = 1, #cable - 1 do
			b.bar(cable[i], cable[i + 1], 0.45, DARK)
		end
		Kit.sign(b.add("Block", { 7, 2.4, 0.2 }, { 12, 6.4, -19.6 }, rgb(255, 230, 90), nil, { r = { 0, 0, -3 } }), BACK, "THE WHOLE CLOUD.\nPLEASE DON'T UNPLUG", DARK)
		-- memory leak
		for i = 0, 2 do
			b.add("Ellipsoid", { 0.5, 0.9, 0.5 }, { -11, 13 - i * 3.4, 2 }, rgb(90, 190, 255), M.Neon)
		end
		b.add("Cyl", { 3, 2.4 }, { -11, 1.2, 2 }, STEEL, M.Metal, SOLID)
		b.add("Cyl", { 2.7, 0.2 }, { -11, 2.4, 2 }, rgb(90, 190, 255), M.Neon)
		Kit.sign(b.add("Block", { 4.4, 1.4, 0.1 }, { -11, 1.2, 3.6 }, PAPER, nil, { r = { 0, 0, 2 } }), BACK, "MEMORY LEAK", rgb(40, 100, 200))
		-- deleted files
		b.add("Cyl", { 4, 5 }, { 11, 2.5, 3 }, rgb(120, 130, 150), M.Metal, SOLID)
		for i = 0, 7 do
			b.add("Block", { 1.8, 0.2, 1.4 }, { 11 + math.cos(i * 1.7) * (0.6 + i * 0.4), if i < 4 then 5.2 + i * 0.25 else 0.1, 3 + math.sin(i * 1.7) * (0.6 + i * 0.4) }, PAPER, nil, { r = { i * 5, i * 50, 10 } })
		end
		Kit.sign(b.add("Block", { 4, 1.8, 0.1 }, { 11, 3, 5.1 }, PAPER), BACK, "DELETED FILES\n(we kept them)", DARK)
		-- soft bits of cloud
		for i, p in { { -15, -18, 5 }, { -9, -18.6, 4 }, { 18, 12, 4.6 }, { -18, 12, 5 }, { -14, 14, 3.6 }, { 14, 14.6, 3.4 } } do
			b.add("Ellipsoid", { p[3] * 1.6, p[3], p[3] * 1.2 }, { p[1], p[3] * 0.3, p[2] }, WHITE, nil, { t = i % 2 * 0.1 })
		end
		board(b, "back", 0, 15.6, 22, 2.8, "THE CLOUD (LITERALLY)", rgb(40, 100, 200), WHITE)
		board(b, "back", -14, 8.6, 9, 7, "HAMSTER SHIFTS\nMON-SUN: BOB\nVACATION: NO", rgb(40, 100, 200), PAPER, 2)
	end,
}

----------------------------------------------------------------------
function HiddenRoomSets.Build(room: any, cf: CFrame): Model
	local def = rooms[room.Id]
	local b = Kit.new("Room_" .. room.Id, cf)
	shell(b, def.Look)
	def.Build(b)
	b.add("Block", { 1, 1, 1 }, def.Toy, WHITE, nil, { t = 1, name = "Toy" })
	b.add("Block", { 1, 1, 1 }, def.Talk, WHITE, nil, { t = 1, name = "Talk" })
	return b.Model
end

return HiddenRoomSets
