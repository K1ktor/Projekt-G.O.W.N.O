-- Chaos minutes on the screen: the real Chaos.client on a small fake Roblox. Stand-ins come and go, the real bodies are
-- never touched and everything is back afterwards.
-- Run from the repo root: `lune run tests/chaos_client_test`
local World = require("./lib/weapon_world")
local V3, check = World.Vector3, World.Check
local E = World.Env.Enum

World.Start("client", "selfie_stick")
World.Unequip()
local me = World.Me
local ws = World.Workspace
ws.BulkMoveTo = function(_, parts, frames)
	for i, p in parts do p.CFrame = frames[i] end
end
local other, star = World.Player("B", V3.new(20, 3, 0)), World.Player("C", V3.new(-20, 3, 0))
local function dress(p: any, color: any)
	local char = p.Character
	char.Humanoid.RigType = E.HumanoidRigType.R15
	char.Head.Color = color
	local hat = World.Instance("Part", "Handle", World.Instance("Accessory", "Hat", char))
	hat.Size = V3.new(1, 1, 1)
	hat.CFrame = char.Head.CFrame * World.CFrame.new(0, 1, 0)
	local weld = World.Instance("Weld", "AccessoryWeld", hat)
	weld.Part0, weld.Part1 = hat, char.Head
	local tag = World.Instance("BillboardGui", "LevelTag", char.Head)
	tag.StudsOffsetWorldSpace = V3.new(0, 0, 0)
	return hat, tag
end
local RED, BLUE = World.Env.Color3.new(1, 0, 0), World.Env.Color3.new(0, 0, 1)
local hat, tag = dress(other, RED)
dress(star, BLUE)
dress(me, RED)
World.Require(World.Client["Chaos.client"])
local fx = ws.ChaosFX
local head = other.Character.Head
local function count(): number return #fx:GetChildren() end
local function near(p: any): any -- the stand-in at a player
	for _, m in fx:GetChildren() do
		local t = m:FindFirstChild("UpperTorso")
		if t and (t.Position - World.Root(p).Position).Magnitude < 5 then return m end
	end
	return nil
end
local function show(id: any)
	me:SetAttribute("ChaosShow", id)
	World.Step(0.1)
end

for _, p in { me, other, star } do p:SetAttribute("ChaosLook", true) end
World.Step(0.2)
check(count() == 0, "nothing without a rule")
show("heads")
check(count() == 3, `three stand-ins ({count()})`)
local s = near(other)
check(math.abs(s.Head.Size.Y - 1.2 * 2.4) < 0.01 and math.abs(head.Size.Y - 1.2) < 1e-5, "a big head, the real one keeps its size")
check(s.Handle.Position.Y > s.Head.Position.Y + 2.3, "the hat sits on top of it")
check(s.Head.Anchored and not s.Head.CanCollide and not s.Head.CanQuery and not s.Head.CanTouch, "nobody can touch it")
check(head.LocalTransparencyModifier == 1 and hat.LocalTransparencyModifier == 1 and s.Head.LocalTransparencyModifier == 0, "the real body is hidden")
check(tag.StudsOffsetWorldSpace.Y > 1.5, "the name tag moves up")
World.Root(other).CFrame = World.CFrame.new(20, 3, -8)
World.Step(0.05)
check((near(other).UpperTorso.Position - World.Root(other).Position).Magnitude < 0.1, "follows")

for _, id in { "tiny", "paper", "noodle", "hands", "upside", "moonwalk" } do
	show(id)
	check(count() == 3 and head.LocalTransparencyModifier == 1, id)
end
show("clones")
ws:SetAttribute("ChaosWho", star.UserId)
World.Step(0.1)
check(count() == 2 and near(other).Head.Color == BLUE and near(star) == nil, "everybody looks like the star, except the star")
World.Leave(star)
show("tiny")
check(count() == 2, "the star left")

-- somebody pulls a weapon, puts on a disguise, dies, leaves
local tool = World.Instance("Tool", "Tool", other.Character)
World.Step(0.05)
check(near(other) == nil and head.LocalTransparencyModifier == 0 and tag.StudsOffsetWorldSpace.Y == 0, "normal at once with a weapon")
tool.Parent = nil
World.Step(0.05)
check(near(other) ~= nil, "and tiny again")
local extra = World.Instance("Part", "Handle", World.Instance("Accessory", "Late", other.Character))
extra.CFrame = head.CFrame
World.Step(1)
check(#near(other):GetChildren() == 6 and extra.LocalTransparencyModifier == 1, `something new to wear ({#near(other):GetChildren()})`)
World.Respawn(other, V3.new(30, 3, 0))
World.Step(0.1)
check(count() == 2 and near(other) ~= nil, "a new body after a respawn")
World.Leave(other)
World.Step(0.1)
check(count() == 1, "a player left")

-- me: not from the inside
ws.CurrentCamera.CFrame = World.CFrame.new(me.Character.Head.Position)
World.Step(0.1)
check(count() == 0, "first person")
ws.CurrentCamera.CFrame = World.CFrame.new(0, 8, 14)
World.Step(0.1)
check(count() == 1 and me.Character:GetAttribute("ChaosStandIn") == true, "third person")
show(nil)
check(count() == 0 and me.Character.Head.LocalTransparencyModifier == 0 and me.Character:GetAttribute("ChaosStandIn") == nil, "everything is back")

-- bouncy shoes
local root = World.Root(me)
local function jumps(): number
	World.Step(0.5)
	root.AssemblyLinearVelocity = V3.new(0, 50, 0)
	local n, was, top = 0, 50, 0
	for _ = 1, 300 do
		World.Step(1 / 60)
		local v = root.AssemblyLinearVelocity.Y
		if v > 5 and was <= 0 then n += 1 end
		top = math.max(top, root.Position.Y)
		was = v
	end
	check(top < 10 and math.abs(root.Position.Y - 3) < 0.05, `not higher than the jump ({top})`)
	return n
end
check(jumps() == 0, "normal shoes")
show("bounce")
local n = jumps()
check(n >= 2 and n <= 5, `{n} bounces`)
me:SetAttribute("ChaosLook", nil)
check(jumps() == 0, "not when left out")
me:SetAttribute("ChaosLook", true)
show("squeak")
for i = 1, 60 do
	root.CFrame = World.CFrame.new(0, 3, -i * 0.3)
	World.Step(1 / 60)
end
show(nil)
World.Finish("chaos_client")
