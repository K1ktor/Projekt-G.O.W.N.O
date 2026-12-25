-- HiddenRoomDoors: the entrances of the hidden rooms (places and tricks: Shared/HiddenRoomPlan, rules: HiddenRoomService).
-- Reserve blocks the ground before the islands are built, Build adds the models at Y = 0 before liftIslands.
-- Parts the service looks for: "Talk" (speech bubble), "Lever", "Knock", "CoffinSeat", "Bell1".."Bell3", "Crack1".."Crack3".
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Kit = require(script.Parent.BiomeKit)
local Plan = require(ReplicatedStorage.Shared.HiddenRoomPlan)

local HiddenRoomDoors = {}

local rgb = Color3.fromRGB
local M = Enum.Material
local FRONT = Enum.NormalId.Front
local SOLID = { solid = true }
local DARK, STEEL, WHITE, GOLD = rgb(30, 32, 44), rgb(150, 158, 175), rgb(245, 247, 252), rgb(255, 200, 60)

local builders: { [string]: (any) -> () } = {}

-- service hatch in the back of the giant arcade
function builders.Lever(b)
	b.add("Block", { 8, 9, 0.4 }, { 0, 7, -0.2 }, rgb(74, 48, 130), M.Metal)
	b.add("Block", { 7, 8, 0.3 }, { 0, 7, -0.45 }, rgb(58, 62, 78), M.DiamondPlate)
	for _, x in { -3, 3 } do
		for _, y in { 3.6, 10.4 } do
			b.add("Cyl", { 0.6, 0.3 }, { x, y, -0.7 }, STEEL, M.Metal, { r = { 90, 0, 0 } })
		end
	end
	Kit.sign(b.add("Block", { 5.4, 1.8, 0.2 }, { 0, 8.8, -0.72 }, rgb(255, 214, 60), nil, { r = { 0, 0, -5 } }), FRONT, "OUT OF ORDER", DARK)
	Kit.sign(b.add("Block", { 3.4, 1, 0.15 }, { 0.4, 5.6, -0.7 }, WHITE, nil, { r = { 0, 0, 3 } }), FRONT, "(it's not)", rgb(120, 120, 130))
	b.add("Block", { 1.6, 3.4, 0.6 }, { 5.6, 6, -0.3 }, DARK, M.Metal)
	b.bar({ 5.6, 5.6, -0.6 }, { 5.6, 7.4, -2 }, 0.4, STEEL, M.Metal)
	b.add("Ball", { 1.1 }, { 5.6, 7.6, -2.1 }, rgb(240, 60, 70), nil, { name = "Lever" })
end

-- cat flap in the back of the sphinx cat
function builders.Dance(b)
	local gold = rgb(255, 205, 60)
	b.add("Block", { 9, 10, 0.5 }, { 0, 5, -0.1 }, rgb(40, 110, 190))
	b.add("Block", { 7.4, 8.4, 0.4 }, { 0, 4.4, -0.35 }, rgb(120, 84, 50), M.Wood)
	b.add("Cyl", { 7.4, 0.4 }, { 0, 8.4, -0.34 }, rgb(120, 84, 50), M.Wood, { r = { 90, 0, 0 } })
	b.add("Block", { 9.6, 0.7, 0.8 }, { 0, 10.2, -0.3 }, gold, M.Metal)
	b.add("Ellipsoid", { 2.2, 1.8, 0.2 }, { 0, 4.6, -0.6 }, gold) -- paw
	for i = -1, 1 do
		b.add("Ball", { 0.8 }, { i * 1.1, 6 - math.abs(i) * 0.3, -0.5 }, gold)
	end
	Kit.sign(b.add("Block", { 5, 1.4, 0.2 }, { 0, 7.9, -0.62 }, rgb(120, 84, 50), M.Wood), FRONT, "CATS ONLY", gold)
	b.add("Block", { 6.6, 7, 1 }, { 9.4, 3.5, -3 }, rgb(214, 170, 110), M.Sandstone, SOLID)
	b.add("Cyl", { 6.6, 1 }, { 9.4, 7, -3 }, rgb(214, 170, 110), M.Sandstone, { r = { 90, 0, 0 } })
	Kit.sign(b.add("Block", { 6, 4.6, 0.2 }, { 9.4, 4.6, -3.56 }, rgb(226, 186, 128), M.Sandstone), FRONT, "SHE HAS BEEN\nBORED FOR\n3,000 YEARS", rgb(110, 66, 30))
	Kit.sign(b.add("Block", { 6, 1.6, 0.2 }, { 9.4, 1.4, -3.56 }, rgb(226, 186, 128), M.Sandstone), FRONT, "🕺 🐈 💃", rgb(110, 66, 30))
end

-- zipper in the side of the stegosaurus: follows the round belly (ellipsoid 15 wide, 17 high, middle at y = 13)
function builders.Knock(b)
	local function depth(y: number): number
		return 7.5 - 7.5 * math.sqrt(math.max(0, 1 - ((y - 13) / 8.5) ^ 2)) - 0.1
	end
	local last
	for i = 0, 8 do
		local y = 6.6 + i * 1.5
		local p = { 0, y, depth(y) }
		if last then
			b.bar(last, p, 0.7, rgb(60, 50, 46))
		end
		for _, s in { -1, 1 } do
			b.add("Block", { 0.7, 0.35, 0.4 }, { s * 0.42, y + s * 0.35, p[3] - 0.25 }, STEEL, M.Metal)
		end
		last = p
	end
	local z = depth(8.2)
	b.add("Block", { 1.3, 1.1, 0.6 }, { 0, 8.4, z - 0.4 }, STEEL, M.Metal, { name = "Knock" })
	b.add("Block", { 0.7, 2.2, 0.25 }, { 0, 7, z - 0.4 }, GOLD, M.Metal)
	local tag = b.add("Block", { 3.6, 2.6, 0.1 }, { 3.6, 8, depth(8) - 0.5 }, WHITE, nil, { r = { 0, 0, -4 } })
	Kit.sign(tag, FRONT, "100% DINOSAUR\nDRY CLEAN ONLY", rgb(70, 70, 80))
end

-- open coffin with a bed inside
function builders.Seat(b)
	local wood, pink = rgb(96, 58, 44), rgb(255, 170, 210)
	b.add("Block", { 5.4, 0.6, 10 }, { 0, 0.3, 0 }, wood, M.Wood, SOLID)
	for _, s in { -1, 1 } do
		b.add("Block", { 0.5, 2, 10 }, { s * 2.9, 1, 0 }, wood, M.Wood, SOLID)
		b.add("Block", { 0.7, 0.3, 10.2 }, { s * 2.9, 2.1, 0 }, GOLD, M.Metal)
	end
	b.add("Block", { 6.3, 2, 0.5 }, { 0, 1, 5 }, wood, M.Wood, SOLID)
	b.add("Block", { 6.3, 1.2, 0.5 }, { 0, 0.6, -5 }, wood, M.Wood, SOLID)
	b.add("Block", { 5.2, 0.5, 9.4 }, { 0, 0.8, 0 }, pink, M.Fabric)
	b.add("Ellipsoid", { 4.2, 1.2, 2.2 }, { 0, 1.5, 3.7 }, WHITE, M.Fabric)
	b.add("Ellipsoid", { 1.3, 1.5, 1 }, { 1.8, 2.2, 3.6 }, rgb(170, 120, 80), M.Fabric) -- teddy
	b.add("Ball", { 1 }, { 1.8, 3.2, 3.6 }, rgb(170, 120, 80), M.Fabric)
	-- the lid leans against the side
	b.add("Block", { 0.5, 6, 10 }, { 5, 2.6, 0 }, wood, M.Wood, { r = { 0, 0, 22 } })
	b.add("Block", { 0.2, 3.4, 0.6 }, { 5.4, 2.6, 0 }, GOLD, M.Metal, { r = { 0, 0, 22 } })
	b.add("Block", { 0.2, 0.6, 2.2 }, { 5.2, 3.2, 0 }, GOLD, M.Metal, { r = { 0, 0, 22 } })
	Kit.sign(b.add("Block", { 5, 1.1, 0.2 }, { 0, 0.7, -5.36 }, WHITE), FRONT, "TRY ME. VERY COMFY.", rgb(230, 70, 140))
	local seat = Instance.new("Seat")
	seat.Name = "CoffinSeat"
	seat.Size = Vector3.new(4, 0.4, 3)
	seat.CFrame = b.Origin * CFrame.new(0, 1.1, 2)
	seat.Transparency = 1
	seat.Anchored = true
	seat.CanCollide = false
	seat.CanQuery = false
	seat.Parent = b.Model
end

-- a cookie that really should not be jumped on
function builders.Jump(b)
	local dough, choc, crack = rgb(214, 158, 92), rgb(84, 48, 32), rgb(60, 34, 24)
	b.add("Cyl", { 14, 0.5 }, { 0, 0.25, 0 }, dough, M.Sand, SOLID)
	b.add("Cyl", { 12.6, 0.2 }, { 0, 0.5, 0 }, dough:Lerp(WHITE, 0.15), M.Sand)
	for i = 0, 8 do
		local a, r = i * 2.4, 1.5 + i * 0.5
		b.add("Ellipsoid", { 1.4, 0.7, 1.2 }, { math.cos(a) * r, 0.65, math.sin(a) * r }, choc)
	end
	for i, list in { { { -1, 0, 5, 20 }, { 2.4, 1.2, 4, -40 } }, { { -3.4, -1.6, 4.4, 70 }, { 1.2, -3, 5, -70 } }, { { 0, 3.6, 6, 100 }, { 3.6, -1, 4.4, 10 } } } do
		for _, c in list do
			b.add("Block", { c[3], 0.12, 0.35 }, { c[1], 0.6, c[2] }, crack, nil, { r = { 0, c[4], 0 }, t = 1, name = "Crack" .. i })
		end
	end
	for _, s in { -1, 1 } do
		b.bar({ s * 4, 0, 9 }, { s * 4, 7, 9 }, 0.8, WHITE, nil, SOLID)
		for k = 0, 2 do
			b.add("Cyl", { 0.86, 0.8 }, { s * 4, 1.2 + k * 2.4, 9 }, rgb(240, 70, 90))
		end
	end
	Kit.sign(b.add("Block", { 11, 4.4, 0.6 }, { 0, 7, 8.8 }, rgb(120, 72, 52), nil, SOLID), FRONT, "FRESH COOKIE\nPLEASE DO NOT JUMP ON IT", rgb(255, 236, 200))
end

-- a fridge in the lava, with three bells
function builders.Bells(b)
	local ice = rgb(214, 238, 250)
	b.add("Block", { 7, 13, 5 }, { 0, 6.5, 3 }, ice, nil, SOLID)
	b.add("Block", { 6.6, 8, 0.4 }, { 0, 4.4, 0.4 }, WHITE)
	b.add("Block", { 6.6, 4, 0.4 }, { 0, 10.8, 0.4 }, WHITE)
	b.add("Block", { 0.4, 3, 0.5 }, { -2.6, 6, 0 }, STEEL, M.Metal)
	b.add("Block", { 0.4, 1.6, 0.5 }, { -2.6, 10, 0 }, STEEL, M.Metal)
	Kit.sign(b.add("Block", { 3.6, 2, 0.1 }, { 0.6, 6.6, 0.14 }, rgb(255, 236, 130), nil, { r = { 0, 0, 4 } }), FRONT, "RING FROM COOL\nTO FREEZING", rgb(60, 70, 100))
	Kit.sign(b.add("Block", { 2.6, 1.5, 0.1 }, { 0.8, 3.8, 0.14 }, rgb(255, 170, 200), nil, { r = { 0, 0, -6 } }), FRONT, "NO CARROTS\nINSIDE!", rgb(60, 70, 100))
	b.add("Cyl", { 8, 0.12 }, { 0.6, 0.1, -2 }, rgb(120, 200, 245), nil, { t = 0.35 }) -- puddle
	b.add("Cyl", { 4, 0.12 }, { 3.4, 0.12, -4.6 }, rgb(120, 200, 245), nil, { t = 0.35 })
	b.bar({ 3.5, 0.3, 4 }, { 8, 0.3, 7 }, 0.4, DARK)
	b.add("Block", { 1.2, 0.6, 1 }, { 8.4, 0.4, 7.2 }, DARK) -- the plug is not in anything
	local frost = b.add("Block", { 6, 0.4, 0.4 }, { 0, 8.6, 0 }, ice, nil, { t = 1 })
	Kit.smoke(frost, WHITE, 3, 3)
	for i, flakes in Plan.Bells.Places do
		local x = 7.5 + (i - 1) * 4.2
		b.add("Block", { 2.2, 4, 2.2 }, { x, 2, 0 }, rgb(70, 74, 92), M.Slate, SOLID)
		b.add("Cyl", { 2.4, 0.4 }, { x, 4.2, 0 }, DARK, M.Metal)
		b.add("Ellipsoid", { 1.9, 2, 1.9 }, { x, 5, 0 }, GOLD, M.Metal, { name = "Bell" .. flakes })
		b.add("Ball", { 0.5 }, { x, 6.1, 0 }, GOLD, M.Metal)
		Kit.sign(b.add("Block", { 2, 1.4, 0.1 }, { x, 2.4, -1.16 }, rgb(30, 60, 110)), FRONT, string.rep("❄️", flakes), WHITE)
	end
end

-- a spot with one bar of Wi-Fi
function builders.Still(b)
	local blue = rgb(90, 170, 255)
	b.add("Cyl", { 13, 0.3 }, { 0, 0.15, 0 }, DARK, M.SmoothPlastic)
	b.add("Cyl", { 12, 0.32 }, { 0, 0.17, 0 }, rgb(44, 50, 74))
	for i = 0, 9 do
		local a = i / 10 * math.pi * 2
		b.add("Cyl", { 1.2, 0.3 }, { math.cos(a) * 4.8, 0.24, math.sin(a) * 4.8 }, blue:Lerp(DARK, i / 11), M.Neon)
	end
	b.bar({ 0, 0, 9 }, { 0, 6, 9 }, 0.9, STEEL, M.Metal, SOLID)
	Kit.sign(b.add("Block", { 10, 4.6, 0.7 }, { 0, 8, 9 }, DARK, nil, SOLID), FRONT, "LOADING...\nPLEASE STAND STILL", WHITE)
	for i = 1, 4 do -- one bar of four
		b.add("Block", { 1.1, i * 1.1, 0.5 }, { 4.6 - i * 1.6, 11 + i * 0.55, 9 }, if i == 1 then rgb(90, 255, 140) else rgb(90, 96, 118), if i == 1 then M.Neon else M.SmoothPlastic)
	end
end

local TALK_AT = { Lever = 13, Dance = 13, Knock = 12, Seat = 7, Jump = 5, Bells = 15, Still = 7 }

-- block(position, radius) = MapService blockers; centerOf(zoneId) = middle of the island at Y = 0
-- The hub is left out: its Placer would skip the arcade that the hatch belongs to. Build blocks the ground there afterwards.
function HiddenRoomDoors.Reserve(centerOf: (string) -> Vector3?, block: (Vector3, number) -> (), hub: boolean?)
	for _, room in Plan.List do
		local center = centerOf(room.Zone)
		if center and (room.Zone == "hub") == (hub == true) then
			block(Plan.DoorCFrame(room, center).Position, room.Clear)
			block(Plan.OutPoint(room, center), 6)
		end
	end
end

function HiddenRoomDoors.Build(centerOf: (string) -> Vector3?, block: (Vector3, number) -> (), parent: Instance)
	HiddenRoomDoors.Reserve(centerOf, block, true)
	for _, room in Plan.List do
		local center = centerOf(room.Zone)
		if center then
			local b = Kit.new("Door_" .. room.Id, Plan.DoorCFrame(room, center))
			builders[room.Trick](b)
			b.add("Block", { 1, 1, 1 }, { 0, TALK_AT[room.Trick], -1 }, WHITE, nil, { t = 1, name = "Talk" })
			b.Model.Parent = parent
		end
	end
end

return HiddenRoomDoors
