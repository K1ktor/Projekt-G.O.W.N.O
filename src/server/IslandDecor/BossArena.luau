-- BossArena: the sky platform of KING CRABARAZZI off the south edge of the hub and its red carpet bridge (rules: Services/BossService,
-- geometry: Shared/BossPlan). Build() is called by MapService before HubDecor. BossService writes on the part "BossSign".
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Kit = require(script.Parent.DecorKit)
local Plan = require(ReplicatedStorage.Shared.BossPlan)

local BossArena = {}

local NAVY, NAVY2, CORAL, GOLD, CYAN, PINK, WHITE, RED = "#1B1F33", "#2A3050", "#FF5C68", "#FFCD3C", "#46E1FF", "#FF5ABE", "#FFFFFF", "#D92B4B"

-- free ground on the hub in front of the bridge: { Vector3, radius }
BossArena.Entrance = { Vector3.new(Plan.Center.X, 0, Plan.HubEdgeZ + 18), 20 }

function BossArena.Build(parent: Instance): Model
	local R, F = Plan.Radius, Plan.Floor
	local b = Kit.new("BossArena", CFrame.new(Plan.Center), true)
	local function wall(size: Vector3, cf: CFrame) -- keeps people on the platform, shots fly through
		local p = Instance.new("Part")
		p.Name = "ArenaGuard"
		p.Size = size
		p.CFrame = CFrame.new(Plan.Center) * cf
		p.Anchored = true
		p.Transparency = 1
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Parent = b.Model
	end
	local function ring(radius: number, width: number, color: string)
		local n = math.max(24, math.floor(radius * 0.8))
		local len = 2 * math.pi * (radius + width / 2) / n + 0.05
		for i = 0, n - 1 do
			local a = i / n * 360
			b:B(math.sin(math.rad(a)) * radius, F + 0.02, math.cos(math.rad(a)) * radius, len, 0.08, width, color, "Neon", { 0, a, 0 })
		end
	end

	-- platform: dark stage with rings, a bowl of rock and an engine underneath
	b:C(0, F - 1.5, 0, 3, (R + 6) * 2, NAVY)
	b:C(0, F - 4.5, 0, 3, (R + 3) * 2, CORAL)
	b:C(0, F - 11, 0, 10, (R - 8) * 2, NAVY2, "Metal")
	b:C(0, F - 22, 0, 12, 84, NAVY, "Metal")
	b:C(0, F - 31, 0, 6, 44, NAVY2, "Metal")
	b:C(0, F - 34.5, 0, 1, 36, CYAN, "Neon")
	ring(R - 0.6, 1.2, CORAL)
	ring(50, 0.6, PINK)
	ring(Plan.Body + 6, 0.8, GOLD)
	-- viewfinder corners: the whole floor is a photo
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			b:B(sx * 33, F + 0.02, sz * 39, 12, 0.08, 1.4, WHITE, "Neon")
			b:B(sx * 39, F + 0.02, sz * 33, 1.4, 0.08, 13.4, WHITE, "Neon")
		end
	end

	-- rail with a gap for the bridge
	local n = 44
	local gap = math.deg(math.asin((Plan.BridgeWidth / 2 + 1) / (R + 4)))
	for i = 0, n - 1 do
		local a = (i + 0.5) / n * 360
		if math.abs((a + 180) % 360 - 180) > gap then
			local x, z = math.sin(math.rad(a)) * (R + 4), math.cos(math.rad(a)) * (R + 4)
			local len = 2 * math.pi * (R + 5) / n + 0.1
			b:B(x, F + 1.5, z, len, 3, 1.6, NAVY2, nil, { 0, a, 0 })
			b:B(x, F + 3.15, z, len, 0.3, 1.8, if i % 2 == 0 then CORAL else GOLD, "Neon", { 0, a, 0 })
			wall(Vector3.new(len, 44, 1.6), CFrame.new(x, F + 22, z) * CFrame.Angles(0, math.rad(a), 0))
		end
	end
	-- ring lights around it, turned to the middle
	for i = 0, 7 do
		local a = i * 45 + 22.5
		local lamp = Kit.new("BossRingLight", CFrame.new(Plan.Center) * CFrame.Angles(0, math.rad(a), 0) * CFrame.new(0, 0, R + 9))
		lamp:B(0, F - 3, -3, 3, 2, 10, NAVY2, "Metal")
		lamp:C(0, F + 8, 0, 20, 1.2, NAVY2, "Metal")
		lamp:Ring(0, F + 23, 0, 5.6, 16, 1.6, 1.2, if i % 2 == 0 then { WHITE, "#FFE9F4" } else { PINK, "#FFD0EA" }, "Neon")
		lamp:D(0, F + 23, 0.6, 0.6, 9, NAVY, "Metal")
		lamp:Done(b.Model)
	end

	-- bridge to the hub: a red carpet
	local z0, z1 = Plan.HubEdgeZ - Plan.Center.Z + 1, R + 2
	local mid, len, W = (z0 + z1) / 2, z0 - z1, Plan.BridgeWidth
	b:B(0, F - 1, mid, W, 2, len, NAVY)
	b:B(0, F - 3, mid, W - 6, 2, len, NAVY2, "Metal")
	b:B(0, F + 0.03, mid, 11, 0.1, len, RED, "Fabric")
	b:W(0, F / 2 - 0.02, z0 + 1.5, W, F, 3, NAVY, nil, { 0, 180, 0 }) -- ramp down to the grass
	for _, sx in { -1, 1 } do
		b:B(sx * 5.9, F + 0.05, mid, 0.5, 0.12, len, GOLD, "Neon")
		b:B(sx * (W / 2 - 0.6), F + 1.5, mid, 1.2, 3, len, NAVY2)
		b:B(sx * (W / 2 - 0.6), F + 3.15, mid, 1.4, 0.3, len, CORAL, "Neon")
		-- the fence of the island has a wide gap here
		b:B(sx * (W / 2 + 12), 1.6, z0 - 1.5, 25, 3.2, 1.4, NAVY2)
		b:B(sx * (W / 2 + 12), 3.3, z0 - 1.5, 25, 0.3, 1.6, CORAL, "Neon")
		-- gate
		b:B(sx * (W / 2 + 0.8), 10, z0, 2.6, 20, 2.6, NAVY2, "Metal")
		b:S(sx * (W / 2 + 0.8), 21.2, z0, 3.4, GOLD, "Metal")
		-- no cars
		b:C(sx * 3, F + 1.4, z0 - 6, 2.8, 1.6, GOLD, "Metal")
		b:C(sx * 8, F + 1.4, z0 - 6, 2.8, 1.6, GOLD, "Metal")
	end
	b:B(0, 25.4, z0, 34, 1, 2.2, GOLD, "Neon")
	b:B(0, 14.6, z0, 34, 1, 2.2, CORAL, "Neon")
	local sign = b:B(0, 20, z0, 34, 10, 1.4, NAVY, "Metal")
	sign.Name = "BossSign"
	-- two pincers hold the sign
	for _, sx in { -1, 1 } do
		b:B(sx * 18.4, 27, z0, 4, 7, 2.6, CORAL, nil, { 0, 0, sx * -24 })
		b:B(sx * 15.6, 28.2, z0, 2.4, 6, 2.2, "#C4305C", nil, { 0, 0, sx * 26 })
	end
	return b:Done(parent)
end

return BossArena
