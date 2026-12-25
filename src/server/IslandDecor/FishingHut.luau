-- FishingHut: Captain Nimbus' hut on the south edge of the hub (Shared/CloudFishing HutX). The prompt opens the
-- fishing book with the rod shop (client: UI/FishingBook). Same rules as HubProps: front = local -Z, ground = y 0.
-- The back stays open, so you can fish from the edge right behind it.
local Kit = require(script.Parent.DecorKit)

local WOOD, PLANK, DARK, ROOF, WHITE, NAVY, GOLD = "#C98C4F", "#E3B27A", "#7A4A2B", "#37D6FF", "#F6F6FB", "#26335C", "#FFC83C"

-- the captain is a small cloud with a cap, a moustache and a pipe that blows more clouds
local function captain(b: any, x: number, y: number, z: number)
	for _, p in { { 0, 0, 0, 3.4 }, { -1.5, -0.4, 0.2, 2.4 }, { 1.5, -0.4, 0.2, 2.4 }, { -0.7, -1.2, 0, 2.4 }, { 0.8, -1.2, 0, 2.4 } } do
		b:S(x + p[1], y + p[2], z + p[3], p[4], WHITE)
	end
	for _, s in { -1, 1 } do
		b:S(x + s * 0.6, y + 0.35, z - 1.45, 0.75, "#FFFFFF")
		b:S(x + s * 0.56, y + 0.35, z - 1.75, 0.42, "#1C1A2A")
		b:B(x + s * 0.6, y - 0.35, z - 1.75, 1.2, 0.4, 0.4, "#B9C3DC", nil, { 0, 0, s * -14 })
	end
	b:S(x, y - 0.02, z - 1.75, 0.5, "#FF9DB8")
	b:C(x, y + 1.6, z, 0.9, 2.9, NAVY)
	b:C(x, y + 2.2, z, 0.6, 3.5, WHITE)
	b:B(x, y + 1.25, z - 1.6, 2.2, 0.22, 1.1, NAVY)
	b:S(x, y + 1.7, z - 1.5, 0.6, GOLD)
	b:B(x + 1.1, y - 0.75, z - 1.9, 0.9, 0.22, 0.22, DARK)
	b:C(x + 1.6, y - 0.55, z - 1.9, 0.7, 0.55, DARK)
	b:S(x + 1.7, y + 0.3, z - 1.9, 0.5, WHITE)
	b:S(x + 2, y + 1, z - 1.9, 0.75, WHITE)
end

return function(cf: CFrame): any
	local b = Kit.new("FishingHut", cf, true)
	b:B(0, 0.2, 0, 22, 0.4, 16, PLANK).CastShadow = false
	for _, s in { -1, 1 } do
		b:B(s * 7.4, 5, 3.6, 1, 9.6, 1, DARK)
		b:B(s * 7.4, 4.6, -3.6, 1, 8.8, 1, DARK)
		b:B(s * 7.4, 3, 0, 0.7, 5.6, 6.4, WOOD)
	end
	b:B(0, 5, 4, 14, 9.6, 0.6, WOOD) -- back wall
	b:B(0, 2, -3.6, 14.6, 3.6, 1.6, WOOD) -- counter
	b:B(0, 4, -3.8, 16, 0.5, 2.6, WHITE)
	for i = 0, 7 do -- striped roof
		b:B(-7.7 + i * 2.2, 10.2, 0, 2.2, 0.5, 12, if i % 2 == 0 then ROOF else WHITE, nil, { -10, 0, 0 })
	end
	b:T(0, 13, -4.6, 15, 3, "CLOUD FISHING", WHITE, NAVY)
	b:T(0, 2.1, -4.5, 9, 1.8, "RODS & BRAGGING", NAVY, WHITE)
	captain(b, 0, 6.2, -0.8)

	-- rods in the colours of the shop, leaning on the wall outside
	for i, c in { "#96643A", "#FF5AA8", "#28E6FF", "#AA64FF", "#FFC832" } do
		b:C(8.6 + i * 0.5, 4.2, -4.4 + i * 1.5, 8.4, 0.26, c, nil, { 0, 0, 12 })
		b:C(8.1 + i * 0.5, 1.2, -4.4 + i * 1.5, 1.8, 0.45, DARK, nil, { 0, 0, 12 })
	end
	-- a barrel with a catch that looks back at you
	b:C(-10, 1.7, -3.6, 3.4, 3.4, DARK)
	b:C(-10, 2.5, -3.6, 0.4, 3.6, GOLD)
	b:S(-10, 3.7, -3.6, 2.2, "#38B6FF")
	for _, s in { -1, 1 } do
		b:S(-10 + s * 0.45, 4.1, -4.5, 0.7, WHITE)
		b:S(-10 + s * 0.5, 4.1, -4.8, 0.36, "#1C1A2A")
	end
	-- a life ring on the back wall, for people who lean too far
	b:Ring(0, 5.6, 4.5, 1.7, 12, 0.9, 0.5, { "#F2495C", WHITE })

	-- the prompt: UI/FishingBook listens for its name
	local spot = Instance.new("Attachment")
	spot.Name = "Counter"
	local counter = b:B(0, 4.4, -4.4, 6, 0.2, 1, NAVY)
	spot.Parent = counter
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "FishingHutPrompt"
	prompt.ObjectText = "Captain Nimbus"
	prompt.ActionText = "Rods & fishing book"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 13
	prompt.RequiresLineOfSight = false
	prompt.Parent = spot
	return b
end
