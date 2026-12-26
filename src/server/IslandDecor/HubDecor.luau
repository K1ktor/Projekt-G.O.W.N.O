-- HubDecor: fills Creator Island (hub) with decorations. Called once by MapService.buildWorld after
-- every island builder, so roads / blockers of the other features are already known.
-- Kept free on purpose: plots + driveways, roads, the spawn, the Crate Market with its leaderboards,
-- the dealer spots, the Viral Run portal and bridge, and the Crown Clash arena
-- with the tower leaderboard next to it.
local Kit = require(script.Parent.DecorKit)
local H = require(script.Parent.HubProps)
local RacePlan = require(game:GetService("ReplicatedStorage").Shared.RacePlan)
local CrownArena = require(script.Parent.CrownArena)
local HubToys = require(script.Parent.HubToys)
local FishingHut = require(script.Parent.FishingHut)
local NewsBoards = require(script.Parent.NewsBoards)
local RedButton = require(script.Parent.RedButton)
local RedButtonPlan = require(game:GetService("ReplicatedStorage").Shared.RedButtonPlan)
local WallOfShame = require(script.Parent.WallOfShame)
local ShamePlan = require(game:GetService("ReplicatedStorage").Shared.ShamePlan)
local ConcertStage = require(script.Parent.ConcertStage)
local RoastStage = require(script.Parent.RoastStage)
local RoastPlan = require(game:GetService("ReplicatedStorage").Shared.RoastPlan)
local ConcertPlan = require(game:GetService("ReplicatedStorage").Shared.ConcertPlan)

local HubDecor = {}

local HX, HZ, CORNER = 900, 340, 90 -- island half size and corner radius (MapService HUB_HALF_X/Z, CORNER_R)
local PLOT_XS = { -580, -218, 218, 580 }
local AVE_X = 390

local PINK, CYAN, PURPLE, YELLOW, MINT, ORANGE, RED = "#FF5AA8", "#37D6FF", "#A964FF", "#FFD23F", "#4FE3A1", "#FF9A3C", "#F2495C"

local GREEN: { Kit.Item } = {
	{ Make = H.Tree, R = 6, W = 26, Break = true },
	{ Make = H.Bush, R = 4, W = 24 },
	{ Make = H.Flowers, R = 3.5, W = 20 },
	{ Make = H.Rock, R = 3.5, W = 8 },
	{ Make = H.Mushroom, R = 3.5, W = 8 },
	{ Make = H.PicnicSet, R = 6, W = 5 },
	{ Make = H.Balloons, R = 3.5, W = 5 },
	{ Make = H.Lantern, R = 2.5, W = 8 },
	{ Make = H.ParasolTable, R = 5, W = 5, Break = true },
}

local function v(make: (CFrame, number) -> any, n: number): (CFrame) -> any
	return function(cf)
		return make(cf, n)
	end
end

local function truck(name: string, c1: string, c2: string): (CFrame) -> any
	return function(cf)
		return H.FoodTruck(cf, name, c1, c2)
	end
end

local function tinted(make: (CFrame, string) -> any, c: string): (CFrame) -> any
	return function(cf)
		return make(cf, c)
	end
end

function HubDecor.Build(ctx: Kit.Ctx, insidePlot: (Vector3, number) -> boolean)
	local pl = Kit.Placer(ctx, 20261221, function(p, m)
		if insidePlot(p, math.min(m, 4)) then
			return false
		end
		local ax, az = math.abs(p.X), math.abs(p.Z)
		if ax > HX - 6 - m or az > HZ - 6 - m then
			return false
		end
		local cx, cz = ax - (HX - CORNER), az - (HZ - CORNER)
		return cx <= 0 or cz <= 0 or math.sqrt(cx * cx + cz * cz) < CORNER - 6 - m
	end)

	-- pale promenade along the outer side of the loop (flat, cars and players go straight over it)
	local walk = Kit.new("Promenade", CFrame.new())
	local function slab(x: number, z: number, sx: number, sz: number, c: string)
		walk:B(x, 0.04, z, sx, 0.2, sz, c, "Pavement").CastShadow = false
	end
	for _, sz in { -1, 1 } do
		-- gaps only in the north, where the bridge roads cross it
		for _, seg in if sz > 0 then { { -660, -418 }, { -362, 362 }, { 418, 660 } } else { { -660, 660 } } do
			slab((seg[1] + seg[2]) / 2, sz * 280.5, seg[2] - seg[1], 9, "#F3E3CC")
			slab((seg[1] + seg[2]) / 2, sz * 285.5, seg[2] - seg[1], 1, PINK)
		end
	end
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			slab(sx * 806, sz * 83, 9, 108, "#F3E3CC")
			slab(sx * 811, sz * 83, 1, 108, CYAN)
		end
	end
	walk:Done(ctx.Parent)

	-- other features
	for _, sx in { -1, 1 } do
		pl:Reserve(sx * 42, 50, 16) -- Viral Run portal and its mirror spot
		for z = 262, 340, 26 do
			pl:Reserve(sx * AVE_X, z, 28) -- bridge roads on the north edge
		end
		for _, z in { 125, 160 } do
			pl:Reserve(sx * 68, z, 8) -- Mysterious Dealer
		end
	end
	for _, sx in { -1, 1 } do -- signs next to the bridge heads
		for _, sz in { -1, 1 } do
			pl:Reserve(sx * 877, sz * 40, 10)
		end
		pl:Reserve(sx * AVE_X - 36, 319, 10)
		pl:Reserve(sx * AVE_X + 36, 319, 10)
	end
	for _, t in RacePlan.Tracks do -- record boards of the car races
		local at = RacePlan.Board(t)
		pl:Reserve(at.X, at.Y, 18)
	end
	pl:Reserve(0, -40, 18)
	pl:Reserve(0, 44, 22) -- spawn

	------------------------------------------------------------------
	-- North edge (behind the loop, fronts face the road = yaw 0)
	------------------------------------------------------------------
	local N, S = 305, -305
	pl:Put(tinted(H.Glamping, ORANGE), -704, 300, 20, 11)
	pl:Put(tinted(H.Glamping, CYAN), -678, 314, -25, 11)
	pl:Put(tinted(H.Glamping, PINK), -650, 298, 10, 11)
	pl:Put(ConcertStage, ConcertPlan.Stage.X, ConcertPlan.Stage.Z, 0, 18)
	pl:Put(H.CoffeeHouse, -508, N, 0, 17)
	pl:Put(v(H.ParasolTable, 2), -482, 292, 0, 5, { Break = true })
	pl:Put(v(H.ParasolTable, 5), -484, 308, 0, 5, { Break = true })
	pl:Put(H.MiniGolf, -455, N, 0, 18)

	pl:Put(H.Carousel, -324, N, 0, 17, { Pad = { 44, "#FFDCEA" } })
	pl:Put(truck("CHURRO CHAT", YELLOW, PINK), -290, 300, 0, 11)
	pl:Put(H.Cinema, -246, 322, 0, 11)
	pl:Reserve(-246, 304, 14)
	pl:Put(H.PopcornBox, -218, 312, 0, 7)
	pl:Put(H.SkatePark, -146, N, 0, 19)
	pl:Reserve(-168, N, 18)
	pl:Reserve(-124, N, 18)
	ctx.Block(Vector3.new(-168, 0, N), 22) -- the park is longer than its circle: no crates on the ramps
	ctx.Block(Vector3.new(-124, 0, N), 22)
	pl:Put(H.FerrisWheel, 0, 307, 0, 21, { Pad = { 56, "#FFE9B8" } })
	pl:Put(truck("TACO TREND", ORANGE, RED), 46, 300, 0, 12)
	pl:Put(H.ArcadeCabinet, 128, N, 0, 14, { Pad = { 42, "#DCCBFF" } })
	for i = 0, 3 do
		pl:Put(v(H.Vending, i), 148 + i * 6, 312, 0, 2.9)
	end
	pl:Put(H.Helipad, 216, N, 0, 20)
	pl:Put(tinted(H.SelfieBooth, PURPLE), 256, 312, 0, 8)
	pl:Put(H.BobaBar, 300, N, 0, 14, { Pad = { 44, "#F9D9E6" } })
	pl:Put(v(H.ParasolTable, 1), 322, 294, 0, 5, { Break = true })
	pl:Put(v(H.ParasolTable, 4), 326, 310, 0, 5, { Break = true })
	pl:Put(tinted(H.Fountain, CYAN), 446, N, 0, 11)
	pl:Put(H.GamingChair, 500, N, 0, 14, { Pad = { 42, "#CFE9FF" } })
	pl:Put(truck("SMOOTHIE LIVE", MINT, PURPLE), 612, 302, 0, 12)
	pl:Put(H.Donut, 664, N, 0, 11, { Pad = { 34, "#FFDCEA" } })

	------------------------------------------------------------------
	-- South edge (yaw 180)
	------------------------------------------------------------------
	pl:Put(tinted(H.Glamping, PURPLE), -690, -302, 160, 11)
	pl:Put(tinted(H.Glamping, YELLOW), -662, -314, 200, 11)
	pl:Put(H.IceCream, -612, S, 180, 9, { Pad = { 36, "#D6F7E6" } })
	pl:Put(tinted(H.SelfieBooth, PINK), -506, -312, 180, 8)
	pl:Put(H.MicMonument, -450, S, 180, 15, { Pad = { 44, "#CFE9FF" } })
	pl:Put(tinted(H.Fountain, PINK), -390, S, 180, 11)
	-- food court
	pl:Put(truck("NOODLE NEWS", RED, YELLOW), -330, -312, 180, 11)
	pl:Put(truck("WAFFLE WAVE", PURPLE, ORANGE), -300, -312, 180, 11)
	pl:Put(truck("SLUSHIE STORM", CYAN, PINK), -270, -312, 180, 11)
	for i = 0, 5 do
		pl:Put(v(H.ParasolTable, i), -337 + i * 15, -290, 0, 5, { Break = true })
	end
	pl:Put(FishingHut, -236, S, 180, 14) -- x = Shared/CloudFishing HutX; the edge behind it stays free for casting
	pl:Put(H.RingLight, -200, S, 180, 12, { Pad = { 40, "#FFE9B8" } })
	pl:Put(H.PopcornBox, -150, -308, 180, 7)
	pl:Put(RoastStage, RoastPlan.Stage.X, RoastPlan.Stage.Z, 180, RoastPlan.Radius)
	pl:Reserve(RoastPlan.Stage.X, RoastPlan.Stage.Z + 12, 12) -- desk, managers and the crowd
	pl:Put(tinted(H.Fountain, YELLOW), 0, S, 180, 11)
	for _, sx in { -1, 1 } do -- formal garden around the fountain
		for i = 0, 2 do
			pl:Put(v(H.Topiary, i), sx * (18 + i * 9), -290, 0, 2.5, { Break = true })
			pl:Put(v(H.Flowers, i + 2), sx * (18 + i * 9), -304, 0, 3)
			pl:Put(v(H.Topiary, i + 3), sx * (18 + i * 9), -318, 0, 2.5, { Break = true })
		end
	end
	pl:Put(H.CoffeeHouse, 170, S, 180, 17)
	pl:Put(H.IceCream, 222, S, 180, 9, { Pad = { 30, "#FFDCEA" } })
	pl:Put(H.MiniGolf, 270, S, 180, 18)
	pl:Put(truck("PIZZA PREMIERE", RED, MINT), 322, -304, 180, 11)
	pl:Put(H.Headphones, 390, S, 180, 16, { Pad = { 44, "#CFE9FF" } })
	pl:Put(tinted(H.SelfieBooth, CYAN), 446, -312, 180, 8)
	pl:Put(H.Donut, 490, S, 180, 11, { Pad = { 34, "#FFE9B8" } })
	pl:Put(H.Carousel, 640, S, 180, 17, { Pad = { 46, "#DCCBFF" } })
	HubToys.Place(pl) -- toy corner between the garden and the coffee house

	------------------------------------------------------------------
	-- Corners + the two ends next to the desert / frost bridges
	------------------------------------------------------------------
	pl:Put(H.MicMonument, 806, 256, 35, 15, { Pad = { 54, "#FFE9B8" } })
	pl:Put(H.Headphones, -806, 256, -35, 16, { Pad = { 56, "#DCCBFF" } })
	pl:Put(H.RingLight, 806, -256, 145, 13, { Pad = { 50, "#CFE9FF" } })
	pl:Put(H.ArcadeCabinet, -806, -256, -145, 14, { Pad = { 50, "#D6F7E6" } })
	pl:Put(H.GamingChair, -852, 108, -90, 14, { Pad = { 44, "#DCCBFF" } })
	pl:Put(truck("BOBA BUS", PINK, CYAN), -850, 160, -90, 11)
	pl:Put(H.Donut, -852, -108, -90, 11, { Pad = { 38, "#FFDCEA" } })
	pl:Put(tinted(H.SelfieBooth, MINT), -850, -156, -90, 8)
	pl:Put(H.IceCream, 852, 108, 90, 9, { Pad = { 38, "#FFE9B8" } })
	pl:Put(truck("BURGER BUZZ", RED, YELLOW), 850, 156, 90, 11)
	pl:Put(H.PopcornBox, 852, -92, 90, 7)
	pl:Put(tinted(H.Fountain, MINT), 850, -140, 90, 11)
	-- pocket parks between the outer plots and the loop
	for i, c in { PINK, CYAN, YELLOW, PURPLE } do
		local x, z = if i % 2 == 0 then 738 else -738, if i <= 2 then 112 else -112
		pl:Put(tinted(H.Fountain, c), x, z, 0, 11)
		pl:Put(v(H.Topiary, i), x, z + 22, 0, 2.5, { Break = true })
		pl:Put(v(H.Topiary, i + 2), x, z - 22, 0, 2.5, { Break = true })
	end

	------------------------------------------------------------------
	-- Centre: Crown Clash arena, pond behind it, edges of the market square
	------------------------------------------------------------------
	-- Crown Clash arena (CrownArena) with the tower leaderboard (left) and the rules board (right)
	pl:Reserve(CrownArena.CENTER.X, CrownArena.CENTER.Z, CrownArena.OUTER)
	pl:Reserve(-66, -40, 11)
	pl:Reserve(66, -40, 11)
	-- VIRALO NEWS: running strip on the Crate Market roof edge, TVs in the air over the arena corners, turned to the spawn
	NewsBoards.Strip(CFrame.new(0, 30.4, 95.8), 112):Done(ctx.Parent)
	for _, sx in { -1, 1 } do
		NewsBoards.TV(CFrame.new(sx * 64, 27, -48) * CFrame.Angles(0, math.rad(180 - sx * 25), 0)):Done(ctx.Parent)
	end
	-- DO NOT PRESS machine on the plaza, turned to the spawn
	pl:Put(RedButton, RedButtonPlan.X, RedButtonPlan.Z, RedButtonPlan.Yaw, RedButtonPlan.Radius, { Force = true, Y = RedButtonPlan.Y })
	-- Wall of Shame in the corner behind the Viral Run portal, turned to the boulevard and the spawn
	pl:Put(WallOfShame, ShamePlan.X, ShamePlan.Z, ShamePlan.Yaw, ShamePlan.Radius, { Force = true, Y = ShamePlan.Y })
	pl:Put(H.DuckPond, 0, -199, 180, 20.5, { Force = true })
	for _, sx in { -1, 1 } do
		pl:Put(truck(if sx < 0 then "PRETZEL POST" else "LEMONADE LIVE", if sx < 0 then ORANGE else YELLOW, PURPLE), sx * 52, -206, 180, 11, { Force = true })
		pl:Put(v(H.Tree, 1), sx * 74, -60, 0, 5, { Force = true, Break = true })
		pl:Put(v(H.Tree, 2), sx * 76, -150, 0, 5, { Force = true, Break = true })
		for i = 0, 8 do
			pl:Put(v(H.Planter, i), sx * 81, 72 + i * 18, 90, 3, { Force = true, Y = 0.5 })
		end
		pl:Put(v(H.Balloons, 2 + sx), sx * 64, 226, 0, 3.5, { Force = true, Y = 0.5 })
		pl:Put(v(H.Topiary, 3 + sx), sx * 44, 226, 0, 2.5, { Force = true, Y = 0.5, Break = true })
	end

	------------------------------------------------------------------
	-- Verges: low, walk-through greenery in front of the plots and along the cross streets
	------------------------------------------------------------------
	local verge = { H.Flowers, H.Bush, H.Lantern, H.Flowers, H.Mushroom, H.Bush }
	for k, cx in PLOT_XS do
		for _, sz in { -1, 1 } do
			for i = 3, 4 do -- closer to the driveway lies the Flex Lawn
				for _, sx in { -1, 1 } do
					local x = cx + sx * (30 + i * 20)
					if math.abs(x) > 104 then -- not on the market apron / park
						local n = i + k * 3 + sx + sz
						pl:Put(v(verge[n % #verge + 1], n + 12), x, sz * 36, n * 40, 3, { Force = true })
					end
				end
			end
		end
	end
	for _, ax in { -AVE_X, AVE_X } do
		for _, sz in { -1, 1 } do
			for i = 0, 7 do
				for _, sx in { -1, 1 } do
					local n = i * 2 + sx + sz
					pl:Put(v(verge[(n + 6) % #verge + 1], n + 9), ax + sx * 31.5, sz * (58 + i * 20), n * 35, 3, { Force = true })
				end
			end
		end
	end

	------------------------------------------------------------------
	-- Fill what is left
	------------------------------------------------------------------
	for _, sz in { -1, 1 } do
		pl:Scatter(GREEN, -790, 790, if sz > 0 then 288 else -336, if sz > 0 then 336 else -288, 84)
	end
	for _, sx in { -1, 1 } do
		pl:Scatter(GREEN, if sx > 0 then 814 else -894, if sx > 0 then 894 else -814, -310, -30, 24)
		pl:Scatter(GREEN, if sx > 0 then 814 else -894, if sx > 0 then 894 else -814, 30, 310, 24)
		pl:Scatter(GREEN, if sx > 0 then 716 else -760, if sx > 0 then 760 else -716, -200, 200, 16)
	end

	-- hot-air balloons high above the edges
	for _, e in {
		{ -640, 88, 300, PINK, YELLOW },
		{ -90, 112, 318, CYAN, PURPLE },
		{ 560, 92, 306, ORANGE, RED },
		{ -560, 104, -312, PURPLE, MINT },
		{ 110, 86, -312, YELLOW, PINK },
		{ 730, 100, -290, MINT, CYAN },
	} do
		pl:Put(function(cf)
			return H.HotAirBalloon(cf, e[4], e[5])
		end, e[1], e[3], 30, 0, { Air = true, Y = e[2] })
	end
	return pl
end

return HubDecor
