-- TopMonument: golden pedestal on the Crate Market roof for the statue of the richest player.
-- Built by MapService.buildMarket; Services/MonumentService puts the statue and the texts on it.
-- Stands right behind the rooftop marquee and rises above it, so the statue is visible from the spawn.
-- Model TopMonument: StatueSpot (invisible part, statue's feet, front = -Z), Plate (SurfaceGui with Nick / Value).
local Kit = require(script.Parent.DecorKit)

local TopMonument = {}

local GOLD, DEEP, DARK, CYAN, PINK = "#FFC83D", "#E09A1A", "#161A26", "#37D6FF", "#FF5AA8"

-- cf = point on the roof, local -Z = towards the boulevard; height = pedestal height
function TopMonument.Build(parent: Instance, cf: CFrame, height: number): Model
	local b = Kit.new("TopMonument", cf, true)
	local H = height
	b:B(0, 0.75, 0, 27, 1.5, 13, DEEP, "Metal")
	b:B(0, H / 2, 0, 22, H, 11, DARK, "Metal")
	for _, sx in { -1, 1 } do
		b:B(sx * 11.2, H / 2, -5.2, 1, H, 1, GOLD, "Metal")
		b:B(sx * 11.2, H / 2, 5.2, 1, H, 1, GOLD, "Metal")
		b:B(sx * 11.1, H / 2, 0, 0.3, H - 3, 0.8, if sx < 0 then CYAN else PINK, "Neon")
	end
	b:B(0, H + 0.5, 0, 26, 1, 13, GOLD, "Metal")
	b:B(0, H + 1.15, 0, 24, 0.3, 12, PINK, "Neon")
	b:C(0, H + 1.8, 0, 1.2, 11, DEEP, "Metal")

	for _, side in { 1, -1 } do
		local plate = b:T(0, H - 3.3, -5.7, 21, 6, "", GOLD, DARK)
		plate.Name = "Plate"
		if side < 0 then
			plate.CFrame = cf * CFrame.new(0, H - 3.3, 5.7) * CFrame.Angles(0, math.pi, 0)
		end
		local sg = plate:FindFirstChildOfClass("SurfaceGui") :: SurfaceGui
		sg.MaxDistance = 500
		local bg = sg:FindFirstChildOfClass("TextLabel") :: TextLabel
		bg.Name = "Nick"
		bg.Size = UDim2.fromScale(1, 0.58)
		bg.Text = "???"
		local value = bg:Clone()
		value.Name = "Value"
		value.Position = UDim2.fromScale(0, 0.58)
		value.Size = UDim2.fromScale(1, 0.42)
		value.TextColor3 = Color3.fromRGB(90, 255, 140)
		value.Text = ""
		value.Parent = sg
	end

	local spot = Instance.new("Part")
	spot.Name = "StatueSpot"
	spot.Size = Vector3.new(1, 0.2, 1)
	spot.CFrame = cf * CFrame.new(0, H + 2.4, 0)
	spot.Anchored = true
	spot.CanCollide = false
	spot.CanQuery = false
	spot.CanTouch = false
	spot.Transparency = 1
	spot.Parent = b.Model
	local light = Instance.new("PointLight")
	light.Range = 40
	light.Brightness = 1.5
	light.Color = Color3.fromHex(GOLD)
	light.Parent = spot
	return b:Done(parent)
end

return TopMonument
