--!nonstrict
-- Dev button: teleports you to the car showroom platform and back (server: Showroom.server.luau).
-- While you are there, a second button switches between the cars and the influencer styles.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local remote = ReplicatedStorage:WaitForChild("ShowroomTeleport", 30)
if not remote then
	return -- showroom disabled on the server
end
local player = Players.LocalPlayer

local gui = Instance.new("ScreenGui")
gui.Name = "ShowroomButton"
gui.ResetOnSpawn = false
gui.DisplayOrder = 50
gui.Parent = player:WaitForChild("PlayerGui")

local btn = Instance.new("TextButton")
btn.Name = "Showroom"
-- top-right under the Roblox top bar: bottom corners belong to the touch thumbstick / jump button
btn.AnchorPoint = Vector2.new(1, 0)
btn.Position = UDim2.new(1, -12, 0, 8)
btn.Size = UDim2.fromOffset(150, 38)
btn.BackgroundColor3 = Color3.fromRGB(255, 200, 40)
btn.TextColor3 = Color3.fromRGB(25, 25, 30)
btn.Font = Enum.Font.GothamBlack
btn.TextSize = 15
btn.Text = "🚗 SHOWROOM"
btn.AutoButtonColor = true
btn.Parent = gui
local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 10)
corner.Parent = btn
local stroke = Instance.new("UIStroke")
stroke.Thickness = 2
stroke.Color = Color3.fromRGB(25, 25, 30)
stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
stroke.Parent = btn

local switch = btn:Clone()
switch.Name = "ShowroomSwitch"
switch.Position = UDim2.new(1, -12, 0, 52)
switch.Visible = false
switch.Parent = gui

local inShowroom, atStyles = false, false
local function refresh()
	btn.Text = if inShowroom then "↩ BACK" else "🚗 SHOWROOM"
	switch.Visible = inShowroom
	switch.Text = if atStyles then "🚗 CARS" else "🕺 STYLES"
end
btn.Activated:Connect(function()
	inShowroom = not inShowroom
	atStyles = false
	remote:FireServer(if inShowroom then "showroom" else "back")
	refresh()
end)
switch.Activated:Connect(function()
	atStyles = not atStyles
	remote:FireServer(if atStyles then "styles" else "showroom")
	refresh()
end)
