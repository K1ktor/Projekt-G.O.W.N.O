-- RedButton: model of the DO NOT PRESS machine on the hub. Front = local -Z, ground = y 0. Numbers: Shared/RedButtonPlan.
-- Used by name: Button (goes down), Screen + Counter (TextLabel in a SurfaceGui, RedButtonService), Beacon (RedButton.client).
local Kit = require(script.Parent.DecorKit)
local Plan = require(game:GetService("ReplicatedStorage").Shared.RedButtonPlan)

local RED, YELLOW, DARK, STEEL, WHITE, BODY, GREEN = "#F0243C", "#FFD23F", "#1B1D2A", "#8D95A8", "#F6F6FB", "#3C4463", "#4FE36B"

-- black and yellow warning tape, x0..x1
local function tape(b: any, x0: number, x1: number, y: number, z: number, h: number, d: number, n: number)
	local w = (x1 - x0) / n
	for i = 0, n - 1 do
		b:B(x0 + (i + 0.5) * w, y, z, w, h, d, if i % 2 == 0 then YELLOW else DARK).CastShadow = false
	end
end

return function(cf: CFrame): any
	local b = Kit.new("RedButtonMachine", cf, true)
	local bx, bz = Plan.Button.X, Plan.Button.Z

	-- warning circle on the ground, low enough to walk over
	b:C(0, 0.04, -5, 0.2, 21, YELLOW).CastShadow = false
	b:C(0, 0.08, -5, 0.2, 19.6, DARK).CastShadow = false
	b:C(0, 0.12, -5, 0.2, 18.6, "#C9CEDC").CastShadow = false

	-- the machine
	b:B(0, 4.9, 2, 12, 9.8, 5, BODY, "Metal")
	b:B(0, 0.6, 2, 13, 1.2, 6, DARK, "Metal")
	b:B(0, 10, 2, 12.8, 0.6, 5.8, DARK, "Metal")
	tape(b, -6, 6, 1.7, -0.55, 1, 0.2, 10)
	tape(b, -6, 6, 9.2, -0.55, 0.9, 0.2, 10)
	b:D(0, Plan.Hatch.Y, -0.55, 0.4, 5.2, STEEL, "Metal")
	b:D(0, Plan.Hatch.Y, -0.7, 0.3, 4.4, DARK)
	for i, c in { GREEN, YELLOW, RED } do -- lamps nobody understands
		b:S(-4.6, 7.8 - i * 1.3, -0.6, 0.9, c, "Neon")
	end
	b:D(4.5, 6.9, -0.6, 0.3, 2, WHITE) -- gauge, always in the red
	b:B(4.85, 7.2, -0.8, 0.2, 1, 0.1, RED, "Neon", { 0, 0, -50 })
	b:B(4.5, 4.6, -0.6, 2, 1.2, 0.3, DARK)
	b:B(4.5, 4.6, -0.8, 1.6, 0.25, 0.1, GREEN, "Neon")
	b:C(-7, 4, 2.4, 6.4, 2, STEEL, "Metal") -- tank and its pipe
	b:S(-7, 7.2, 2.4, 2, STEEL, "Metal")
	b:B(-6.4, 2.6, 2.4, 1.6, 0.6, 0.6, YELLOW)
	b:C(6.9, 6.5, 3, 11, 1.2, STEEL, "Metal")
	b:C(6.9, 12.1, 3, 0.5, 1.8, DARK, "Metal")

	-- the button
	b:C(bx, 0.9, bz, 1.8, 5.4, DARK, "Metal")
	b:C(bx, 1.9, bz, 0.5, 5.8, YELLOW).CastShadow = false
	b:C(bx, 2.25, bz, 0.4, 4.7, STEEL, "Metal").CastShadow = false
	local button = b:S(bx, Plan.Button.Y, bz, 4, RED)
	button.Name = "Button"
	button.CanCollide = false
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromHex(RED)
	glow.Range = 14
	glow.Brightness = 1.6
	glow.Parent = button

	-- the sign
	for _, sx in { -1, 1 } do
		b:B(sx * 5.4, 12, 2, 0.8, 4, 0.8, STEEL, "Metal")
		for i = 0, 3 do
			b:S(sx * 9.3, 13.4 + i * 1.9, 1.7, 0.9, if i % 2 == 0 then YELLOW else WHITE, "Neon")
		end
	end
	b:B(0, 16.2, 2.1, 19.6, 7.8, 0.6, DARK, "Metal")
	local screen = b:T(0, 16.2, 1.7, 17.4, 6.6, Plan.First, WHITE, "#C8142B")
	screen.Name = "Screen"
	local counter = b:T(0, 11.3, 1.7, 9, 1.5, "TIMES PRESSED: 0", GREEN, DARK)
	counter.Name = "Counter"
	for _, p in { screen, counter } do
		local sg = p:FindFirstChildOfClass("SurfaceGui")
		sg.PixelsPerStud = 24
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft, pad.PaddingRight = UDim.new(0.04, 0), UDim.new(0.04, 0)
		pad.PaddingTop, pad.PaddingBottom = UDim.new(0.08, 0), UDim.new(0.08, 0)
		pad.Parent = sg:FindFirstChildOfClass("TextLabel")
	end
	local back = Kit.new("Back", cf * CFrame.Angles(0, math.pi, 0), true)
	back.Model = b.Model
	back:T(0, 16.2, -2.5, 17.4, 6.6, "NOT FROM THIS SIDE EITHER", WHITE, "#C8142B")
	b:C(0, 20.6, 2, 1, 2.2, DARK, "Metal")
	local beacon = b:S(0, 21.5, 2, 1.9, "#FF7A2E", "Neon")
	beacon.Name = "Beacon"

	-- the guard's office
	local g = Plan.Bin
	b:C(g.X, 1.5, g.Z, 3, 3.6, "#3E7F56", "Metal")
	b:C(g.X, 3, g.Z, 0.4, 4, "#2C5C3E", "Metal").CastShadow = false
	b:T(g.X, 1.7, g.Z - 1.85, 2.8, 0.9, "SECURITY", WHITE, DARK)

	b.Model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	return b
end
