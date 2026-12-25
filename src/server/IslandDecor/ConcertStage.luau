-- ConcertStage: the stage of the influencer concerts on the north edge of the hub (placed by HubDecor, used by
-- ConcertService). Front = local -Z, ground = y 0, sizes and places of the band: Shared/ConcertPlan.
-- Parts with a job: ConcertSign (text by the server), ConcertDesk (prompt), EqBar_1..9 (moved by UI/ConcertShow).
local Kit = require(script.Parent.DecorKit)
local Plan = require(game:GetService("ReplicatedStorage").Shared.ConcertPlan)

local PINK, CYAN, PURPLE, YELLOW, MINT, ORANGE = "#FF5AA8", "#37D6FF", "#A964FF", "#FFD23F", "#4FE3A1", "#FF9A3C"
local WHITE, DARK, STEEL, RED, BLACK = "#F6F6FB", "#23263A", "#8D95A8", "#F2495C", "#15172A"
local BARS = { PINK, ORANGE, YELLOW, MINT, CYAN, MINT, YELLOW, ORANGE, PINK }

return function(cf: CFrame): any
	local b = Kit.new("ConcertStage", cf, true)
	local top = Plan.Top
	-- clients move the bars, so they arrive together or not at all
	b.Model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	b:B(0, top / 2, 0, 30, top, 18, DARK)
	b:B(0, top - 0.1, -9.1, 30, 0.4, 0.3, PINK, "Neon")
	for _, sx in { -1, 1 } do -- steps
		b:B(sx * 11, 0.5, -10, 5, 1, 2, STEEL)
	end

	-- back wall with the equaliser and the sign above it
	b:B(0, 11, 8.2, 30, 19, 0.8, "#2C2F4C")
	for i, color in BARS do
		b:B(-13.2 + i * 2.64, top + 3, 7.5, 1.8, 6, 0.4, color, "Neon").Name = "EqBar_" .. i
	end
	b:B(0, 23.2, 7.4, 29, 5.4, 0.8, "#3A1C78").Name = "ConcertSign"
	b:B(0, 20.3, 7.4, 29.6, 0.4, 1, YELLOW, "Neon")
	b:B(0, 26.1, 7.4, 29.6, 0.4, 1, YELLOW, "Neon")

	-- light rig over the front edge
	for _, sx in { -1, 1 } do
		b:B(sx * 14.4, 9.5, -7.6, 0.9, 15.4, 0.9, STEEL, "Metal")
		b:B(sx * 14.4, 17, 0, 0.7, 0.7, 15.6, STEEL, "Metal")
	end
	b:B(0, 17, -7.6, 29.7, 0.9, 0.9, STEEL, "Metal")
	for i, color in { PINK, CYAN, YELLOW, PURPLE } do
		local x = -12.5 + i * 5
		b:C(x, 16, -7.6, 1.6, 1.3, BLACK, nil, { 25, 0, 0 })
		b:S(x, 15.3, -7.2, 1, color, "Neon")
	end

	-- speakers
	for _, sx in { -1, 1 } do
		b:B(sx * 13, top + 3.8, 3.6, 3.4, 7.6, 3.4, BLACK)
		for _, y in { 2.2, 5.4 } do
			b:D(sx * 13, top + y, 1.85, 0.2, 2.6, STEEL)
			b:D(sx * 13, top + y, 1.75, 0.2, 1.1, DARK)
		end
	end

	-- singer: microphone
	b:C(0, top + 0.1, -6.8, 0.2, 1.8, BLACK)
	b:C(0, top + 1.7, -6.8, 3.2, 0.2, STEEL, "Metal")
	b:S(0, top + 3.4, -6.7, 0.7, STEEL, "Metal")

	-- drums on a riser
	b:C(0, top + Plan.Riser / 2, 3.6, Plan.Riser, 8, PURPLE)
	local r = top + Plan.Riser
	b:D(0, r + 1.3, 1.6, 1.8, 2.6, RED)
	b:D(0, r + 1.3, 0.68, 0.1, 2.2, WHITE)
	for _, sx in { -1, 1 } do
		b:C(sx * 0.9, r + 2.9, 1.6, 0.8, 1.3, RED)
		b:C(sx * 2.4, r + 1.4, 2.4, 0.9, 1.7, RED)
		b:C(sx * 2.7, r + 1.9, 1, 3.8, 0.12, STEEL, "Metal")
		b:C(sx * 2.7, r + 3.8, 1, 0.1, 1.9, YELLOW, "Metal", { 10, 0, sx * 10 })
	end

	-- keyboard on a stand
	local key = Plan.Roles[4].At
	b:B(key.X, top + 2.1, key.Z - 2.3, 4.6, 0.4, 1.3, BLACK)
	b:B(key.X, top + 2.36, key.Z - 2.05, 4.3, 0.12, 0.7, WHITE)
	for _, tilt in { -35, 35 } do
		b:B(key.X, top + 1, key.Z - 2.3, 0.2, 2.5, 0.2, STEEL, "Metal", { 0, 0, tilt })
	end

	-- booking desk in front of the stage, off to the side
	b:B(-14, 1.6, -13, 4, 3.2, 2, RED).Name = "ConcertDesk"
	b:B(-14, 3.3, -13, 4.6, 0.3, 2.6, WHITE)
	b:T(-14, 5.6, -12.6, 6, 2.2, "BOOK A SHOW", YELLOW, "#3A1C78")
	b:B(-14, 3.9, -12.4, 0.4, 1.4, 0.4, STEEL, "Metal")
	return b
end
