-- Disguises on the screen: the real Disguises.client and UI/Disguise on a small fake Roblox. The body and what would
-- give it away is hidden, the prop stands on the ground or runs on its legs, and everything comes back afterwards.
-- Run from the repo root: `lune run tests/disguise_client_test`
local World = require("./lib/weapon_world")
local V3, check = World.Vector3, World.Check

World.Start("client", "selfie_stick")
World.Unequip()
local me = World.Me
local other = World.Player("B", V3.new(20, 3, 0))
local head = other.Character.Head
local tag = World.Instance("BillboardGui", "LevelTag", head)
tag.Enabled = true
local off = World.Instance("PointLight", "Off", head)
off.Enabled = false
World.Require(World.Client["Disguises.client"])

local fx = World.Workspace.DisguiseFX
local function prop(): any
	return fx:FindFirstChild("Disguise")
end
local function eyesOpen(): boolean
	for _, d in prop():GetDescendants() do
		if d:IsA("BasePart") and d:GetAttribute("Group") == "eyes" then
			return d.Transparency == 0
		end
	end
	return false
end
local function legs(): boolean
	return fx.Foot.Transparency == 0
end
local function count(): number
	return #fx:GetChildren()
end

World.Step(0.5)
check(count() == 0, "nothing to draw")
other.Character:SetAttribute("Disguise", "trash")
World.Step(0.5)
check(prop() ~= nil, "a trash can")
check(head.LocalTransparencyModifier == 1 and not tag.Enabled, "no body, no name tag")
check(math.abs(prop().PrimaryPart.Position.Y) < 0.05, "stands on the ground")
check((prop().PrimaryPart.Position - V3.new(20, 0, 0)).Magnitude < 0.1, "stands where the player is")
check(not legs(), "a still prop has no legs")
local peeks = 0
for _ = 1, 200 do
	World.Step(0.1)
	peeks += if eyesOpen() then 1 else 0
end
check(peeks > 5 and peeks < 40, `peeks now and then ({peeks} of 200)`)

local root = World.Root(other)
local high = 0
for i = 1, 60 do
	root.CFrame = World.CFrame.new(20, 3, -i * 0.25)
	root.AssemblyLinearVelocity = V3.new(0, 0, -16)
	World.Step(1 / 60)
	high = math.max(high, prop().PrimaryPart.Position.Y)
end
check(legs() and eyesOpen() and high > 0.6 and high < 1.6, `runs on two legs ({high})`)
root.AssemblyLinearVelocity = V3.new(0, 0, 0)
root.CFrame = World.CFrame.new(20, 3, -15)
World.Step(0.5)
check(not legs() and math.abs(prop().PrimaryPart.Position.Y) < 0.05, "and sits down again")

other.Character:SetAttribute("Disguise", "gnome")
World.Step(0.2)
check(count() == 3, "changes into another prop, nothing left of the old one")
other.Character:SetAttribute("Disguise", nil)
World.Step(0.2)
check(count() == 0 and head.LocalTransparencyModifier == 0 and tag.Enabled and not off.Enabled, "everything is back")

other.Character:SetAttribute("Disguise", "box")
World.Step(0.2)
World.Respawn(other, V3.new(20, 3, 0))
World.Step(0.2)
check(count() == 0, "a respawn clears it")
other.Character:SetAttribute("Disguise", "nope")
World.Step(0.2)
check(count() == 0, "unknown prop")
other.Character:SetAttribute("Disguise", "box")
World.Step(0.2)
World.Leave(other)
World.Step(0.2)
check(count() == 0, "a player left")

-- me: first person hides the prop, and the camera doesn't see my body either
me.Character:SetAttribute("Disguise", "toilet")
World.Step(0.2)
check(prop() ~= nil, "I see my own prop")
World.Workspace.CurrentCamera.CFrame = World.CFrame.new(World.Root(me).Position + V3.new(0, 1.5, 0))
World.Step(0.2)
check(prop() == nil, "not from the inside")
World.Workspace.CurrentCamera.CFrame = World.CFrame.new(0, 8, 14)
World.Step(0.2)
check(prop() ~= nil, "back outside")
me.Character:SetAttribute("Disguise", nil)
World.Step(0.2)
check(count() == 0, "out of the toilet")
World.Finish("disguise_client")
