-- Speedometer shown while driving one of the game's cars.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local player = Players.LocalPlayer

local gui = Instance.new("ScreenGui")
gui.Name = "Speedometer"
gui.ResetOnSpawn = false
gui.Enabled = false
gui.Parent = player:WaitForChild("PlayerGui")

local Theme = require(script.Parent:WaitForChild("UI"):WaitForChild("Theme"))
gui.IgnoreGuiInset = true

-- styled like the rest of the HUD (pill with gradient + dark outline), scales on mobile
local frame = Theme.new("Frame", {
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -110), -- above the tool hotbar
	Size = UDim2.fromOffset(220, 70),
	BackgroundColor3 = Theme.Colors.Cyan,
	Parent = gui,
})
Theme.Corner(frame, 18)
Theme.Stroke(frame, Theme.Colors.Dark, 4)
Theme.Gradient(frame, Theme.Lighten(Theme.Colors.Cyan, 0.2), Theme.Darken(Theme.Colors.Cyan, 0.35), 90)
Theme.AutoScale(frame, 220, nil)

Theme.Label({ Text = "🏎️", TextSize = 34, TextStrokeTransparency = 1, Position = UDim2.fromOffset(10, 0), Size = UDim2.new(0, 46, 1, 0), Parent = frame })
local label = Theme.Label({
	Text = "0",
	TextSize = 40,
	TextStrokeTransparency = 0,
	TextXAlignment = Enum.TextXAlignment.Right,
	Position = UDim2.fromOffset(56, 0),
	Size = UDim2.new(1, -124, 1, 0),
	Parent = frame,
})
Theme.Label({ Text = "km/h", TextSize = 20, TextStrokeTransparency = 0.2, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.new(1, -62, 0, 4), Size = UDim2.new(0, 56, 1, 0), Parent = frame })

RunService.RenderStepped:Connect(function()
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local seat = hum and hum.SeatPart
	local model = seat and seat:FindFirstAncestorOfClass("Model")
	if seat and seat:IsA("VehicleSeat") and model and model:GetAttribute("VehicleId") then
		gui.Enabled = true
		local root = model.PrimaryPart or seat
		local v = root.AssemblyLinearVelocity
		local studsPerSec = Vector3.new(v.X, 0, v.Z).Magnitude
		-- ~0.28 m per stud -> km/h, rounded
		label.Text = string.format("%d", math.floor(studsPerSec * 0.28 * 3.6 + 0.5))
	else
		gui.Enabled = false
	end
end)
