-- Speedometer shown while driving one of the game's cars.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local player = Players.LocalPlayer

local gui = Instance.new("ScreenGui")
gui.Name = "Speedometer"
gui.ResetOnSpawn = false
gui.Enabled = false
gui.Parent = player:WaitForChild("PlayerGui")

local frame = Instance.new("Frame")
frame.AnchorPoint = Vector2.new(0.5, 1)
frame.Position = UDim2.new(0.5, 0, 1, -110) -- above the tool hotbar
frame.Size = UDim2.fromOffset(200, 64)
frame.BackgroundColor3 = Color3.fromRGB(20, 20, 30)
frame.BackgroundTransparency = 0.2
frame.Parent = gui
Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 14)
local stroke = Instance.new("UIStroke", frame)
stroke.Color = Color3.fromRGB(0, 255, 180)
stroke.Thickness = 2

local label = Instance.new("TextLabel")
label.BackgroundTransparency = 1
label.Size = UDim2.fromScale(1, 1)
label.Font = Enum.Font.FredokaOne
label.TextScaled = true
label.TextColor3 = Color3.new(1, 1, 1)
label.Text = "0 km/h"
label.Parent = frame
local pad = Instance.new("UIPadding", label)
pad.PaddingTop = UDim.new(0, 8)
pad.PaddingBottom = UDim.new(0, 8)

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
		label.Text = string.format("%d km/h", math.floor(studsPerSec * 0.28 * 3.6 + 0.5))
	else
		gui.Enabled = false
	end
end)
