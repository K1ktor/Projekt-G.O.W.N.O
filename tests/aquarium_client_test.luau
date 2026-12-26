-- Aquariums on the screen: the real Aquariums.client on a small fake Roblox. A tank appears with its fish, they swim,
-- react to taps and food, change with the list, get visitors from the crew, and everything goes away again.
-- Run from the repo root: `lune run tests/aquarium_client_test`
local World = require("./lib/weapon_world")
local V3, CF, check = World.Vector3, World.CFrame, World.Check

World.Start("client", "selfie_stick")
World.Unequip()
local me = World.Me
local owner = World.Player("B", V3.new(20, 3, 0))
local plots = World.Workspace:FindFirstChild("Plots") or World.Instance("Folder", "Plots", World.Workspace)
local plot = World.Instance("Model", "Plot1", plots)
local base = World.Instance("Part", "Base", plot)
base.Size, base.CFrame = V3.new(144, 1, 126), CF.new(-34, -0.5, -40)
plot:SetAttribute("OwnerUserId", owner.UserId)
World.Require(World.Client["Aquariums.client"])
local holder = World.Workspace.Aquariums
local now = function(): number
	return World.Workspace:GetServerTimeNow()
end
local function tank(): any
	return holder:FindFirstChild("Aquarium")
end

World.Step(1)
check(tank() == nil, "no tank without a catch")
owner:SetAttribute("Aquarium", "goldengold:118:1|duck:0.4:2|boot:2.4:3")
World.Step(1)
check(tank() ~= nil and tank():FindFirstChild("goldengold") and tank():FindFirstChild("boot"), "tank with fish")
check(tank().Solid.CanCollide and not tank().Water.CanCollide, "one solid box")
local function sign(): string
	local out = ""
	for _, d in tank().Sign:GetDescendants() do
		if d:IsA("TextLabel") then out ..= d.Text .. "\n" end
	end
	return out
end
check(string.find(sign(), "'s Aquarium", 1, true) and string.find(sign(), "GIANT Golden Goldfish, 118 kg", 1, true), "the sign")
local gold = tank().goldengold.PrimaryPart
local from = gold.Position
World.Step(1)
check((gold.Position - from).Magnitude > 0.3, "it swims")

owner:SetAttribute("AquariumFed", ("%.3f;0.0;B"):format(now()))
World.Step(0.2)
local bubble = tank():FindFirstChild("ChatterBubble")
check(bubble and bubble.Enabled, "somebody says something")
World.Step(3)
check(gold.Position.Y > 6, "it comes up to eat")
World.Step(2)
check(not bubble.Enabled, "and stops talking")
owner:SetAttribute("AquariumTap", ("%.3f;0.0;B"):format(now()))
World.Step(0.2)
check(bubble.Enabled, "a tap")

me:SetAttribute("Aquarium", "fluffin:1:5|wifish:1:6")
for _, p in { me, owner } do p:SetAttribute("CrewId", owner.UserId) end
World.Step(1)
check(tank():FindFirstChild("fluffin") and not tank():FindFirstChild("wifish"), "one guest from the crew")
me:SetAttribute("CrewId", nil)
owner:SetAttribute("Aquarium", "")
World.Step(1)
check(tank() and not tank():FindFirstChild("fluffin") and not tank():FindFirstChild("boot") and string.find(sign(), "Nobody home", 1, true), "an empty tank")

World.Workspace.CurrentCamera.CFrame = CF.new(0, 8, 400)
World.Step(1)
check(tank() == nil, "far away: gone")
World.Workspace.CurrentCamera.CFrame = CF.new(0, 8, 14)
World.Step(1)
check(tank() ~= nil, "back")
plot:SetAttribute("OwnerUserId", nil)
World.Step(1)
check(tank() == nil, "the owner left")
World.Finish("aquarium_client")
