-- RoastStage: the ROAST PIT on the south edge of the hub (placed by HubDecor, used by RoastService).
-- Front = local -Z, ground = y 0, sizes and places of the figures: Shared/RoastPlan. The rivals, the judge and the
-- ducklings are drawn by UI/RoastShow. Parts with a job: RoastSign (text by the server), RoastDesk (prompt).
local Kit = require(script.Parent.DecorKit)
local Plan = require(game:GetService("ReplicatedStorage").Shared.RoastPlan)

local ORANGE, RED, YELLOW, BLUE = "#FF8A32", "#F2495C", "#FFD23F", "#37A6FF"
local WHITE, DARK, STEEL, WOOD, BLACK = "#F6F6FB", "#2A2238", "#8D95A8", "#9A6A40", "#15172A"

return function(cf: CFrame): any
	local b = Kit.new("RoastStage", cf, true)
	local top = Plan.Top
	-- a big frying pan of a stage: round floor, glowing rim, handle at the back
	b:C(0, top / 2, 0, top, 21, DARK, "Metal")
	b:C(0, top - 0.25, 0, 0.3, 21.6, ORANGE, "Neon")
	b:C(0, top + 0.02, 0, 0.06, 19.4, "#3A3150")

	-- one half per side
	for _, side in Plan.Sides do
		local s = if side == "A" then 1 else -1
		local color = if side == "A" then BLUE else RED
		b:C(5.5 * s, top + 0.06, -1, 0.1, 6, color, "Neon")
		-- microphones between the two
		b:C(2.2 * s, top + 0.1, -2.6, 0.2, 1.3, BLACK)
		b:C(2.2 * s, top + 1.6, -2.6, 3, 0.18, STEEL, "Metal")
		b:S(2.2 * s, top + 3.2, -2.6, 0.7, color)
		-- flames in bowls at the back
		b:C(9 * s, 2.4, 4.6, 3.4, 0.9, STEEL, "Metal")
		b:C(9 * s, 4.3, 4.6, 0.7, 2.4, BLACK)
		b:C(9 * s, 5.1, 4.6, 1.3, 1.5, ORANGE, "Neon")
		b:C(9 * s, 6, 4.6, 1, 0.8, YELLOW, "Neon")
		-- where the managers stand
		b:C(9.5 * s, 0.12, -11, 0.2, 3.4, color)
	end

	-- the judge's high chair and the sign behind it
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			b:B(sx, top + 2, 3.6 + sz, 0.35, 4.4, 0.35, WOOD, "Wood", { -sz * 4, 0, sx * 4 })
		end
		b:B(8.6 * sx, 7, 8.4, 0.8, 14, 0.8, STEEL, "Metal")
	end
	b:B(0, 5.3, 3.6, 2.8, 0.5, 2.8, WOOD, "Wood")
	b:B(0, 4, 2.2, 2.4, 1, 0.3, YELLOW)
	b:B(0, 11.4, 7.6, 19, 5.4, 0.8, "#3A1C2C").Name = "RoastSign"
	b:B(0, 14.3, 7.6, 19.6, 0.4, 1, ORANGE, "Neon")
	b:B(0, 8.5, 7.6, 19.6, 0.4, 1, ORANGE, "Neon")

	-- bench of the ducklings
	b:B(0, 0.95, -10.6, 12, 0.5, 1.5, WOOD, "Wood")
	for _, sx in { -1, 1 } do
		b:B(sx * 5, 0.4, -10.6, 0.5, 0.8, 1.3, WOOD, "Wood")
	end

	-- desk
	b:B(-14, 1.6, -7, 4, 3.2, 2, ORANGE).Name = "RoastDesk"
	b:B(-14, 3.3, -7, 4.6, 0.3, 2.6, WHITE)
	b:T(-14, 5.6, -6.6, 6, 2.2, "ROAST SOMEBODY", YELLOW, "#3A1C2C")
	b:B(-14, 3.9, -6.4, 0.4, 1.4, 0.4, STEEL, "Metal")
	return b
end
