--!nonstrict
-- Dev button: teleports you to the car showroom platform and back (server: Showroom.server.luau).
-- While you are there, more buttons lead to the other parts: cars, influencer styles, test drops, gachas.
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

local PLACES = {
	{ Id = "showroom", Text = "🚗 CARS" },
	{ Id = "styles", Text = "🕺 STYLES" },
	{ Id = "tests", Text = "🎁 TEST DROPS" },
	{ Id = "gacha", Text = "🎬 CRATE GACHAS" },
}
local current: string? = nil -- where in the showroom, nil = on the map
local buttons: { [string]: TextButton } = {}
local function go(place: string?)
	current = place
	remote:FireServer(place or "back")
	btn.Text = if place then "↩ BACK" else "🚗 SHOWROOM"
	local row = 0
	for _, p in PLACES do
		local b = buttons[p.Id]
		b.Visible = place ~= nil and p.Id ~= place
		if b.Visible then
			row += 1
			b.Position = UDim2.new(1, -12, 0, 8 + row * 44)
		end
	end
end
for _, p in PLACES do
	local b = btn:Clone()
	b.Name = "Showroom_" .. p.Id
	b.Text = p.Text
	b.Visible = false
	b.Parent = gui
	b.Activated:Connect(function()
		go(p.Id)
	end)
	buttons[p.Id] = b
end
btn.Activated:Connect(function()
	go(if current then nil else "showroom")
end)
