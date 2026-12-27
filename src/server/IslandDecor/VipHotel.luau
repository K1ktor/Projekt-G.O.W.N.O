--!nonstrict
-- The Meow Palace: hotel tower of Billionaire Bay with the golden elevator (VipHotelService), and the slide down to
-- the pool. Built by IslandDecor/VipIsland at Y = 0 (x / z = offsets from the island centre, front = -Z).
-- Geometry that rules depend on (elevator, room, hatch, slide) comes from Shared/HotelPlan.
-- Parts found by name: SuiteDoorL/R, LobbyDoorL/R, SlideHatch (moved by UI/VipHotel), HotelBoard (text by
-- VipHotelService), HotelDesk (prompt by VipFerryService).
local Kit = require(script.Parent.LavaCloudKit)
local Plan = require(game:GetService("ReplicatedStorage").Shared.HotelPlan)
local WorldText = require(game:GetService("ReplicatedStorage").Shared.WorldText)

local Hotel = {}

local rgb = Color3.fromRGB
local v3 = Vector3.new
local cfn = CFrame.new
local function rot(x: number, y: number, z: number): CFrame
	return CFrame.Angles(math.rad(x), math.rad(y), math.rad(z))
end

local WHITE, CREAM, DARK = rgb(250, 248, 242), rgb(240, 228, 206), rgb(36, 36, 48)
local GOLD, GOLD_L, RED = rgb(255, 196, 55), rgb(255, 226, 130), rgb(190, 25, 50)
local TEAL, PINK, NIGHT = rgb(64, 224, 208), rgb(255, 110, 180), rgb(70, 60, 120)
local SKY = rgb(120, 205, 240)

local M = Enum.Material
local MARBLE = { mat = M.Marble, solid = true, shadow = true }
local WALL = { mat = M.Marble, solid = true }
local GOLD_SOLID = { mat = M.Foil, solid = true, shadow = true }
local GOLD_SOFT = { mat = M.Foil }
local GLOW = { mat = M.Neon }
local WINDOW = { mat = M.Glass, alpha = 0.1 }

local TOP = Plan.SuiteY
local DOOR_Z = Plan.Origin.Z -- the elevator doors
local BACK_Z = DOOR_Z - Plan.CabDepth -- front of the tower: lobby entrance below, slide hatch above
local ROOM_X, ROOM_H = Plan.RoomHalfX, Plan.RoomHeight
local ROOM_END = DOOR_Z + Plan.RoomDepth
local CAB_X, CAB_H, DOOR_X, DOOR_H = Plan.CabHalfX, Plan.CabHeight, Plan.DoorHalfX, 13

local function label(part: BasePart, face: Enum.NormalId, text: string, color: Color3)
	local sg = Instance.new("SurfaceGui")
	sg.Face = face
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 16
	sg.LightInfluence = 0
	sg.Parent = part
	WorldText.Sign(sg, text)
	local tl = Instance.new("TextLabel")
	tl.Size = UDim2.fromScale(1, 1)
	tl.BackgroundTransparency = 1
	tl.Text = text
	tl.TextScaled = true
	tl.Font = Enum.Font.FredokaOne
	tl.TextColor3 = color
	tl.Parent = sg
end

-- sitting cat, front = -Z, feet on y = 0, about 20 studs tall at scale 1
function Hotel.Cat(cf: CFrame, s: number, color: Color3, o: any)
	local b = Kit.model("GoldenCat", cf, s)
	local solid = { mat = o.mat, solid = true, shadow = true }
	b:egg(v3(11, 13, 10), cfn(0, 6, 1), color, solid)
	b:egg(v3(11, 9, 9), cfn(0, 14.5, -1), color, solid)
	b:egg(v3(6, 7, 3), cfn(0, 6, -3.4), GOLD_L, GOLD_SOFT)
	for _, x in { -1, 1 } do
		b:box(v3(3.2, 3.2, 1.4), cfn(x * 3.4, 18, -0.6) * rot(0, 0, 45 + x * 12), color, solid)
		b:box(v3(1.9, 1.9, 1.5), cfn(x * 3.3, 17.8, -0.75) * rot(0, 0, 45 + x * 12), PINK)
		b:egg(v3(2.3, 1.9, 1), cfn(x * 2.4, 15.2, -5), rgb(180, 240, 90), GLOW)
		b:box(v3(0.5, 1.6, 0.5), cfn(x * 2.4, 15.2, -5.4), DARK)
		b:egg(v3(3.6, 2.4, 5), cfn(x * 3, 1.2, -3.6), color, solid)
		for k = -1, 1, 2 do
			b:box(v3(4.4, 0.18, 0.18), cfn(x * 4.6, 13 + k * 0.5, -5) * rot(0, 0, x * k * 9), WHITE)
		end
	end
	b:egg(v3(1.4, 1, 0.9), cfn(0, 13.7, -5.4), PINK)
	b:box(v3(8.4, 1.1, 8), cfn(0, 10.6, -0.4), RED, { mat = M.Fabric })
	b:cyl(0.7, 2.8, cfn(0, 9.4, -4.6) * rot(90, 0, 0), GOLD_L, GLOW)
	b:bar(v3(4.6, 1.4, 4), v3(9, 1.4, 1), 1.6, color, o)
	b:bar(v3(9, 1.4, 1), v3(9.6, 4.6, -1), 1.5, color, o)
	-- crown
	b:cyl(1.2, 5.2, cfn(0, 19.2, -0.6), GOLD_L, GOLD_SOFT)
	for k = 0, 4 do
		local a = k * math.pi * 2 / 5
		b:box(v3(0.9, 2, 0.6), cfn(math.cos(a) * 2.2, 20.4, math.sin(a) * 2.2 - 0.6) * CFrame.Angles(0, math.pi / 2 - a, 0), GOLD_L, GOLD_SOFT)
		b:ball(0.8, v3(math.cos(a) * 2.2, 21.6, math.sin(a) * 2.2 - 0.6), if k % 2 == 0 then RED else TEAL, GLOW)
	end
	return b
end

-- inside of the elevator; `y` = floor height. The one in the lobby and the one in the suite look the same.
local function cab(b: any, y: number)
	local midZ = DOOR_Z - Plan.CabDepth / 2
	b:box(v3(CAB_X * 2, 0.2, Plan.CabDepth), cfn(0, y + 0.02, midZ), RED, { mat = M.Fabric })
	b:cyl(0.24, 12, cfn(0, y + 0.03, midZ), GOLD, GOLD_SOFT)
	b:cyl(0.28, 10.6, cfn(0, y + 0.03, midZ), RED, { mat = M.Fabric })
	b:light(b:box(v3(16, 0.4, 10), cfn(0, y + CAB_H - 0.3, midZ), GOLD_L, GLOW), GOLD_L, 34, 1.4)
	for _, s in { -1, 1 } do
		b:box(v3(0.3, CAB_H, Plan.CabDepth), cfn(s * (CAB_X - 0.1), y + CAB_H / 2, midZ), GOLD, GOLD_SOFT)
		for k = -1, 1 do -- mirrors
			b:box(v3(0.3, 8, 5.6), cfn(s * (CAB_X - 0.3), y + 7.4, midZ + k * 7), rgb(205, 235, 250), { mat = M.Glass })
		end
		b:bar(v3(s * (CAB_X - 1.2), y + 3.4, BACK_Z + 1.5), v3(s * (CAB_X - 1.2), y + 3.4, DOOR_Z - 1.5), 0.5, GOLD_L, GOLD_SOFT)
		b:box(v3(CAB_X - DOOR_X, CAB_H, 0.6), cfn(s * (CAB_X + DOOR_X) / 2, y + CAB_H / 2, DOOR_Z - 1.2), GOLD, GOLD_SOFT)
	end
	for k = 0, 7 do -- buttons nobody may press
		b:ball(0.7, v3(CAB_X - 0.5, y + 4.4 + (k // 2) * 1.1, DOOR_Z - 2.6 - (k % 2) * 1.1), if k == 7 then RED else GOLD_L, GLOW)
	end
end

local function towerModel(ctx: any)
	local b = Kit.model("MeowPalace", cfn(ctx.Zone.Center))
	local midZ, depth = (BACK_Z + ROOM_END + 4) / 2, ROOM_END + 4 - BACK_Z
	-- ground floor: two wings with the open elevator lobby between them
	for _, s in { -1, 1 } do
		b:box(v3(37, 22, depth), cfn(s * (CAB_X + 18.5), 11, midZ), WHITE, MARBLE)
		b:box(v3(CAB_X - DOOR_X, 22, 2), cfn(s * (CAB_X + DOOR_X) / 2, 11, BACK_Z), GOLD, GOLD_SOLID)
		for k = 0, 2 do -- arched windows
			local x = s * (CAB_X + 7 + k * 11)
			b:box(v3(6.4, 10, 0.6), cfn(x, 7.6, BACK_Z - 0.2), SKY, WINDOW)
			b:cyl(0.6, 6.4, cfn(x, 12.6, BACK_Z - 0.2) * rot(90, 0, 0), SKY, WINDOW)
			b:box(v3(7.6, 0.7, 1), cfn(x, 2.2, BACK_Z - 0.4), GOLD, GOLD_SOFT)
		end
		for k = 0, 3 do
			b:box(v3(0.6, 10, 9), cfn(s * (CAB_X + 37.1), 9, BACK_Z + 14 + k * 24), SKY, WINDOW)
		end
	end
	b:box(v3(CAB_X * 2, 22, ROOM_END + 4 - DOOR_Z), cfn(0, 11, (DOOR_Z + ROOM_END + 4) / 2), CREAM, MARBLE)
	b:box(v3(CAB_X * 2, 22 - CAB_H, Plan.CabDepth), cfn(0, (22 + CAB_H) / 2, DOOR_Z - Plan.CabDepth / 2), CREAM, MARBLE)
	b:box(v3(110, 1.4, depth + 4), cfn(0, 22.6, midZ), GOLD, GOLD_SOLID)
	cab(b, 0)
	-- the elevator doors as seen from the lobby
	for _, s in { -1, 1 } do
		b:box(v3(DOOR_X - 0.2, DOOR_H, 0.5), cfn(s * DOOR_X / 2, DOOR_H / 2, DOOR_Z - 0.3), GOLD_L, GOLD_SOFT)
		b:star(2.6, cfn(s * DOOR_X / 2, 8, DOOR_Z - 0.7), GOLD, GLOW)
	end

	-- the tower: slab with window bands, a little narrower than the wings
	b:box(v3(88, TOP - 25, depth - 8), cfn(0, (TOP + 21) / 2, midZ + 3), WHITE, MARBLE)
	for i = 0, 6 do
		local y = 28 + i * 8
		b:box(v3(80, 4.6, 0.6), cfn(0, y, BACK_Z + 6.8), SKY, WINDOW)
		b:box(v3(80, 4.6, 0.6), cfn(0, y, ROOM_END + 3.2), SKY, WINDOW)
		b:box(v3(89.4, 0.7, depth - 6.6), cfn(0, y + 3.6, midZ + 3), GOLD, GOLD_SOFT)
		for _, s in { -1, 1 } do
			b:box(v3(0.6, 4.6, depth - 16), cfn(s * 44.1, y, midZ + 3), SKY, WINDOW)
		end
		for k = 0, 6 do -- lit rooms and balconies
			if (k * 5 + i * 3) % 4 == 0 then
				b:box(v3(7, 3.8, 0.3), cfn(-33 + k * 11, y, BACK_Z + 6.4), GOLD_L, GLOW)
			elseif (k + i) % 3 == 0 and math.abs(k - 3) > 0 then
				b:box(v3(8, 1.8, 2.6), cfn(-33 + k * 11, y - 2.2, BACK_Z + 5.6), CREAM, { mat = M.Marble })
			end
		end
	end
	for _, s in { -1, 1 } do
		for k = 0, 1 do
			b:box(v3(1.4, TOP - 25, 1.4), cfn(s * (14 + k * 29), (TOP + 21) / 2, BACK_Z + 6.4), GOLD, GOLD_SOFT)
		end
		-- terrace gardens on the roof of the wings
		b:box(v3(5, 2, 24), cfn(s * 49, 24, midZ + 10), CREAM, { mat = M.Marble })
		for k = 0, 3 do
			b:ball(5, v3(s * 49, 26, midZ + k * 6), rgb(60, 180, 90))
		end
	end

	-- canopy over the entrance
	b:box(v3(40, 1.4, 20), cfn(0, 15.4, BACK_Z - 10), RED, { mat = M.Fabric, shadow = true })
	b:box(v3(41, 0.8, 21), cfn(0, 14.4, BACK_Z - 10), GOLD, GOLD_SOFT)
	for _, s in { -1, 1 } do
		b:cyl(14.4, 2, cfn(s * 18, 7.2, BACK_Z - 18), GOLD, GOLD_SOLID)
		b:light(b:ball(2, v3(s * 9, 13.4, BACK_Z - 10), GOLD_L, GLOW), GOLD_L, 22, 1)
	end
	b:done(ctx.Parent)
end

-- everything the players of the ride see; arrives as one piece
local function suite(ctx: any)
	local b = Kit.model("HotelSuite", cfn(ctx.Zone.Center))
	b.Model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	local roomMid = (DOOR_Z + ROOM_END) / 2
	local y = TOP
	-- room
	b:box(v3(ROOM_X * 2 + 4, 3, Plan.RoomDepth + 4), cfn(0, y - 1.5, roomMid), CREAM, WALL)
	b:box(v3(ROOM_X * 2 + 6, 2, Plan.RoomDepth + 6), cfn(0, y + ROOM_H + 1, roomMid), GOLD, GOLD_SOLID)
	b:box(v3(ROOM_X * 2 + 4, ROOM_H, 2), cfn(0, y + ROOM_H / 2, ROOM_END + 1), WHITE, MARBLE)
	for _, s in { -1, 1 } do
		b:box(v3(2, ROOM_H, Plan.RoomDepth + 4), cfn(s * (ROOM_X + 1), y + ROOM_H / 2, roomMid), WHITE, MARBLE)
		for k = 0, 3 do -- big fake windows outside
			b:box(v3(0.6, 20, 13), cfn(s * (ROOM_X + 2.1), y + 15, DOOR_Z + 10 + k * 17), SKY, WINDOW)
		end
		b:box(v3(ROOM_X - DOOR_X + 2, ROOM_H, 2), cfn(s * (ROOM_X + DOOR_X + 2) / 2, y + ROOM_H / 2, DOOR_Z - 1), WHITE, MARBLE)
		b:light(b:box(v3(18, 0.5, 18), cfn(s * 20, y + ROOM_H - 0.4, roomMid), WHITE, GLOW), WHITE, 58, 0.9)
	end
	b:box(v3(DOOR_X * 2, ROOM_H - DOOR_H, 2), cfn(0, y + (ROOM_H + DOOR_H) / 2, DOOR_Z - 1), WHITE, MARBLE)
	for k = 1, 2 do
		b:box(v3(90, 0.8, 0.8), cfn(0, y + 2 + k * 13, DOOR_Z - 2.2), GOLD, GOLD_SOFT)
	end
	-- elevator cab
	local cabMid = DOOR_Z - Plan.CabDepth / 2
	b:box(v3(CAB_X * 2 + 4, 3, Plan.CabDepth + 2), cfn(0, y - 1.5, cabMid), CREAM, WALL)
	b:box(v3(CAB_X * 2 + 5, 2, Plan.CabDepth + 3), cfn(0, y + CAB_H + 1, cabMid), GOLD, GOLD_SOLID)
	for _, s in { -1, 1 } do
		b:box(v3(2, CAB_H, Plan.CabDepth), cfn(s * (CAB_X + 1), y + CAB_H / 2, cabMid), WHITE, MARBLE)
		b:box(v3(CAB_X - Plan.HatchHalfX + 2, CAB_H, 2), cfn(s * (CAB_X + Plan.HatchHalfX + 2) / 2, y + CAB_H / 2, BACK_Z), WHITE, MARBLE)
	end
	b:box(v3(Plan.HatchHalfX * 2, CAB_H - 9.4, 2), cfn(0, y + (CAB_H + 9.4) / 2, BACK_Z), WHITE, MARBLE)
	cab(b, y)
	-- signs inside the cab
	label(b:box(v3(11, 2.6, 0.4), cfn(0, y + 11.6, BACK_Z + 1.2), rgb(20, 90, 45), GLOW), Enum.NormalId.Back, "💰 CASH OUT", WHITE)
	label(b:box(v3(22, 1.7, 0.4), cfn(0, y + 14, DOOR_Z - 2.3), DARK), Enum.NormalId.Front, "BE BACK BEFORE THE DOORS SHUT!", GOLD_L)
	-- moving parts
	local door = { mat = M.Foil, solid = true }
	b:box(v3(DOOR_X, DOOR_H, 1), cfn(-DOOR_X / 2, y + DOOR_H / 2, DOOR_Z - 1), GOLD_L, { mat = door.mat, solid = true, name = "SuiteDoorL" })
	b:box(v3(DOOR_X, DOOR_H, 1), cfn(DOOR_X / 2, y + DOOR_H / 2, DOOR_Z - 1), GOLD_L, { mat = door.mat, solid = true, name = "SuiteDoorR" })
	b:box(v3(DOOR_X, DOOR_H, 1), cfn(-DOOR_X / 2, DOOR_H / 2, BACK_Z), GOLD, { mat = door.mat, solid = true, name = "LobbyDoorL" })
	b:box(v3(DOOR_X, DOOR_H, 1), cfn(DOOR_X / 2, DOOR_H / 2, BACK_Z), GOLD, { mat = door.mat, solid = true, name = "LobbyDoorR" })
	b:box(v3(Plan.HatchHalfX * 2, 9.4, 1), cfn(0, y + 4.7, BACK_Z), rgb(70, 210, 110), { mat = M.Neon, solid = true, name = "SlideHatch" })
	-- ledge and arch at the top of the slide
	b:box(v3(16, 1.6, 9), cfn(0, y - 1, BACK_Z - 5.4), GOLD, GOLD_SOLID)
	for _, s in { -1, 1 } do
		b:box(v3(0.8, 4, 9), cfn(s * 7.6, y + 1.8, BACK_Z - 5.4), rgb(200, 240, 250), { mat = M.Glass, solid = true, alpha = 0.4 })
	end
	b:done(ctx.Parent)
end

local function signs(ctx: any)
	local b = Kit.model("MeowPalaceSigns", cfn(ctx.Zone.Center))
	-- on the roof of the cab, so nothing hides it from the pier
	local name = b:box(v3(70, 10, 1.6), cfn(0, TOP + 25, BACK_Z + 2), RED, { shadow = true })
	label(name, Enum.NormalId.Front, "THE MEOW PALACE", WHITE)
	b:box(v3(72, 0.9, 2), cfn(0, TOP + 30.4, BACK_Z + 2), GOLD_L, GLOW)
	b:box(v3(72, 0.9, 2), cfn(0, TOP + 19.6, BACK_Z + 2), GOLD_L, GLOW)
	for _, s in { -1, 1 } do
		b:bar(v3(s * 14, TOP + 17, BACK_Z + 6), v3(s * 14, TOP + 27, BACK_Z + 3), 1, GOLD, GOLD_SOFT)
		b:bar(v3(s * 32, TOP + 25, BACK_Z + 3), v3(s * 32, TOP + 25, DOOR_Z - 2), 1, GOLD, GOLD_SOFT)
	end
	b:box(v3(44, 8, 1.2), cfn(0, 27.6, BACK_Z + 1), DARK, { shadow = true, name = "HotelBoard" })
	b:box(v3(45.4, 0.7, 1.6), cfn(0, 32, BACK_Z + 1), GOLD, GLOW)
	-- the owner watches everything from the roof
	b:cyl(3, 42, cfn(0, TOP + ROOM_H + 3.4, DOOR_Z + 34), GOLD, GOLD_SOFT)
	b:done(ctx.Parent)
	Hotel.Cat(cfn(ctx.Zone.Center + v3(0, TOP + ROOM_H + 4.8, DOOR_Z + 34)), 2.2, GOLD, GOLD_SOFT):done(ctx.Parent)

	-- front desk with the butler
	local d = Kit.model("FrontDesk", cfn(ctx.Zone.Center + v3(29, 0, 27)))
	d:box(v3(14, 4, 4), cfn(0, 2, 0), NIGHT, { mat = M.Wood, solid = true, shadow = true, name = "HotelDesk" })
	d:box(v3(15, 0.5, 5), cfn(0, 4.2, 0), GOLD, GOLD_SOLID)
	d:cyl(0.5, 1.6, cfn(-4, 4.7, -0.6), GOLD_L, GOLD_SOFT)
	d:ball(1, v3(-4, 5.2, -0.6), GOLD_L, GOLD_SOFT)
	label(d:box(v3(13, 2.6, 0.3), cfn(0, 2.1, -2.2), DARK), Enum.NormalId.Front, "🛗 MORE RIDES HERE", GOLD_L)
	d:done(ctx.Parent)
	local butler = Hotel.Cat(cfn(ctx.Zone.Center + v3(29, 0, 32)), 0.55, rgb(70, 72, 90), {})
	butler:box(v3(2.4, 1.6, 0.6), cfn(-1.6, 9.6, -5), DARK) -- bow tie
	butler:box(v3(2.4, 1.6, 0.6), cfn(1.6, 9.6, -5), DARK)
	butler:done(ctx.Parent)
end

-- half pipe along HotelPlan.Slide, on a column with a star on top. Riders are carried, so nothing collides.
local function slide(ctx: any)
	local c = ctx.Zone.Center
	local b = Kit.model("HotelSlide", cfn(c))
	local colors = { PINK, GOLD_L, TEAL, rgb(150, 120, 255) }
	local n = 74
	local from = 0.012
	local last = Plan.Slide(from)
	for i = 1, n do
		local at = Plan.Slide(from + (1 - from) * i / n)
		local d = at - last
		local cf = CFrame.lookAt((at + last) / 2, at)
		local col = colors[(i // 3) % #colors + 1]
		b:box(v3(7, 0.6, d.Magnitude + 0.9), cf * cfn(0, -0.4, 0), col)
		for _, s in { -1, 1 } do
			b:box(v3(0.6, 2.6, d.Magnitude + 0.9), cf * cfn(s * 3.7, 0.7, 0) * rot(0, 0, s * -18), WHITE)
		end
		last = at
	end
	local axis = Plan.Spiral + v3(0, 0, -4)
	b:cyl(TOP + 2, 5, cfn(axis + v3(0, (TOP + 2) / 2, 0)), GOLD, GOLD_SOLID)
	for k = 0, 7 do -- arms that hold the spiral
		local a = k * math.pi / 2
		local y = TOP - 13 - k * 8.4
		b:bar(axis + v3(0, y, 0), axis + v3(math.cos(a) * 27, y, -math.sin(a) * 27), 1, GOLD_L, GOLD_SOFT)
	end
	b:star(6, cfn(axis + v3(0, TOP + 8, 0)), GOLD_L, GLOW)
	b:done(ctx.Parent)
	ctx.Block(c + axis, 31) -- no palms under the turns
end

function Hotel.Build(ctx: any)
	towerModel(ctx)
	suite(ctx)
	signs(ctx)
	slide(ctx)
end

return Hotel
