-- Weird food on the screen: the real WeirdFood.client on a small fake Roblox. Every dish is drawn, moves only the body
-- (never the root) and leaves nothing behind, however it ends.
-- Run from the repo root: `lune run tests/weird_food_client_test`
-- `lune run tests/weird_food_client_test dump FILE` writes every dish on a dummy as JSON for a picture.
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local World = require("./lib/weapon_world")
local V3, CF, check = World.Vector3, World.CFrame, World.Check

World.Start("client", "selfie_stick")
World.Unequip()
local F = World.Require(World.Shared.WeirdFood)
local other = World.Player("B", V3.new(12, 3, 0))
local char, root = other.Character, World.Root(other)
local REST = CF.new(0, -1, 0)
local function rig(c: any): any
	local torso = c:FindFirstChild("UpperTorso")
	torso.Size = V3.new(2, 1.8, 1)
	torso.Color = World.Env.Color3.fromRGB(242, 196, 155)
	c.Head.Color = torso.Color
	c.Head.Size = V3.new(1.2, 1.2, 1.2)
	local j = World.Instance("Motor6D", "Root", torso)
	j.Part0, j.C0 = c:FindFirstChild("HumanoidRootPart"), REST
	return j
end
local joint = rig(char)
World.Require(World.Client["WeirdFood.client"])
local fx = World.Workspace.WeirdFoodFX
local function now(): number
	return World.Workspace:GetServerTimeNow()
end
local function eat(id: string?)
	char:SetAttribute("FoodAt", if id then now() else nil)
	char:SetAttribute("FoodEffect", id)
end
local function parts(): number
	local n = 0
	for _, d in fx:GetDescendants() do
		n += if d:IsA("BasePart") then 1 else 0
	end
	return n
end

local dump = {}
for i, d in F.List do
	eat(d.Id)
	World.Step(0.1)
	check(fx:FindFirstChild(d.Id) ~= nil and parts() > 0 and parts() <= 20, `{d.Id}: drawn ({parts()} parts)`)
	local far, body = 0, 0
	for s = 1, 60 do
		root.AssemblyLinearVelocity = if s > 30 then V3.new(0, 0, -16) else V3.new(0, 0, 0)
		World.Step(0.1)
		body = math.max(body, (joint.C0.Position - REST.Position).Magnitude)
		far = math.max(far, math.abs(root.Position.Y - 3), (root.CFrame.LookVector - V3.new(0, 0, -1)).Magnitude)
		root.CFrame = CF.new(12, 3, 0) -- the fake physics walks with it
	end
	check(far < 0.01, d.Id .. ": the root is left alone")
	check(body < 5, d.Id .. ": the body stays near its root")
	if process.args[1] == "dump" then
		local list = {}
		local offset = joint.C0 * REST:Inverse()
		local function add(p: any, cf: any)
			table.insert(list, { s = tostring(p.Shape or "Block"):gsub(".*%.", ""), size = { p.Size.X, p.Size.Y, p.Size.Z }, cf = { cf:GetComponents() }, c = p.Color and p.Color:ToHex() or "f2c49b", t = p.Transparency })
		end
		local inv = root.CFrame:Inverse()
		-- welds are followed by hand: weld -> part it sits on -> root, then the body offset
		local function place(p: any): any
			local weld = p:FindFirstChildOfClass("Weld")
			return if weld then place(weld.Part0) * weld.C0 else inv * p.CFrame
		end
		for _, p in fx:FindFirstChild(d.Id):GetChildren() do
			if p.Transparency < 1 then
				add(p, offset * place(p))
			end
		end
		dump[i] = { id = d.Id, name = d.Name, body = { offset:GetComponents() }, parts = list }
	end
	eat(nil)
	World.Step(6)
	check(#fx:GetChildren() == 0, d.Id .. ": nothing left")
	check((joint.C0.Position - REST.Position).Magnitude < 1e-3 and joint.C0.UpVector.Y > 0.999, d.Id .. ": the body is back in place")
end
if process.args[1] == "dump" then
	fs.writeFile(process.args[2], serde.encode("json", dump))
end

eat("melon")
World.Step(0.2)
char:SetAttribute("Disguise", "box")
World.Step(0.2)
check(fx:FindFirstChild("melon") == nil, "a disguise hides it at once")
char:SetAttribute("Disguise", nil)
World.Step(0.2)
check(fx:FindFirstChild("melon") ~= nil, "and it comes back")
eat("cake")
World.Step(1)
check(fx:FindFirstChild("melon") == nil and joint.C0.UpVector.Y < -0.9, "another dish replaces it, upside down")
World.Workspace.CurrentCamera.CFrame = CF.new(0, 8, 800)
World.Step(0.2)
check(#fx:GetChildren() == 0 and joint.C0.UpVector.Y > 0.999, "nothing is drawn far away")
World.Workspace.CurrentCamera.CFrame = CF.new(0, 8, 14)
World.Step(1)
check(joint.C0.UpVector.Y < -0.9, "back in view")
joint.C0 = CF.new(0, -2, 0) -- the avatar got scaled in the middle
World.Step(1)
eat(nil)
World.Step(0.2)
check((joint.C0.Position - V3.new(0, -2, 0)).Magnitude < 1e-3, "a new body size is kept")
eat("nope")
World.Step(0.2)
check(#fx:GetChildren() == 0, "unknown dish")
eat("burger")
World.Step(0.2)
World.Respawn(other, V3.new(12, 3, 0))
World.Step(0.2)
check(fx:FindFirstChild("burger") == nil, "a respawn clears it")
char = other.Character
rig(char)
eat("egg")
World.Step(3)
World.Leave(other)
World.Step(6)
check(#fx:GetChildren() == 0, "a player left")

-- me: first person hides the melon
char = World.Me.Character
rig(char)
eat("melon")
World.Step(0.2)
local function hidden(): boolean
	return fx.melon.Melon.LocalTransparencyModifier == 1
end
check(not hidden(), "I see my own melon")
World.Workspace.CurrentCamera.CFrame = CF.new(char.Head.Position)
World.Step(0.2)
check(hidden(), "not from the inside")
World.Me:SetAttribute("FxQuality", "Off")
for _, d in F.List do
	eat(d.Id)
	World.Step(3)
	eat(nil)
	World.Step(0.3)
end
World.Finish("weird_food_client")
