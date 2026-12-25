-- Confetti Cannon (client): blast and recoil on the press, party hats on whoever got hit.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SpecialArea = require(Shared:WaitForChild("SpecialArea"))
local T = require(Shared:WaitForChild("Weapons"):WaitForChild("ConfettiCannon"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local ModelLibrary = require(Shared:WaitForChild("Models"):WaitForChild("ModelLibrary"))
local Feel = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("WeaponFeel"))

local ConfettiCannon = {}
local kit: any
local me = Players.LocalPlayer
local fireReady, jumpReady = 0, 0
local UP = Vector3.new(0, 1, 0)

type Hat = { Model: Model, Head: BasePart, Until: number, NextBit: number }
local hats: { [Instance]: Hat } = {}
local conn: RBXScriptConnection? = nil

function ConfettiCannon.Init(_ctx: any, k: any)
	kit = k
end

local function color(): Color3
	return Color3.fromHSV(math.random(), 0.75, 1)
end

-- paper that shoots out and then sinks
local function paper(pos: Vector3, velocity: Vector3)
	local at = CFrame.new(pos) * CFrame.Angles(math.random() * 6, math.random() * 6, 0)
	local bit = Feel.Part(Enum.PartType.Block, Vector3.new(0.7, 0.08, 0.45), at, color(), 0)
	bit.Material = Enum.Material.SmoothPlastic
	local time = 0.5 + math.random() * 0.4
	Feel.Tween(bit, time, { CFrame = at * CFrame.Angles(math.random(-6, 6), math.random(-6, 6), 3) + velocity * time - UP * 2 })
	task.delay(time * 0.8, function()
		Feel.Tween(bit, 0.5, { Transparency = 1 })
	end)
	Debris:AddItem(bit, time * 0.8 + 0.55)
end

local function blast(char: Model?, aim: Vector3)
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not char or not root or Feel.Far(root.Position) or (aim - root.Position).Magnitude < 0.5 then
		return
	end
	local from = kit.Muzzle(char:FindFirstChildOfClass("Tool")) or root.Position
	local dir = (aim - root.Position).Unit
	Feel.Play(char, "RecoilHeavy")
	Sounds.PlayAt("ConfettiShot", from)
	Sounds.PlayAt("Shot", from, { Pitch = 0.8, Volume = 0.4 })
	Feel.Impact(from, 0.5, T.Color)
	local look = CFrame.lookAt(Vector3.zero, dir)
	for _ = 1, 22 do
		local spread = (look * CFrame.Angles((math.random() - 0.5) * 0.45, (math.random() - 0.5) * 0.45, 0)).LookVector
		paper(from + spread * 1.5, spread * (22 + math.random() * 34))
	end
end

local function burstUp(pos: Vector3)
	Sounds.PlayAt("ConfettiShot", pos, { Pitch = 0.8 })
	Sounds.PlayAt("Firework", pos, { Volume = 0.5 })
	Feel.Impact(pos, 0.8, T.Color)
	local ring = Feel.Part(Enum.PartType.Cylinder, Vector3.new(0.4, 2, 2), CFrame.new(pos) * CFrame.Angles(0, 0, math.rad(90)), T.Color, 0.3)
	Feel.Tween(ring, 0.35, { Size = Vector3.new(0.1, T.JumpRadius * 2, T.JumpRadius * 2), Transparency = 1 })
	Debris:AddItem(ring, 0.4)
	for i = 1, 20 do
		local a = i * 0.314
		paper(pos, Vector3.new(math.cos(a) * 18, 4 + math.random() * 10, math.sin(a) * 18))
	end
end

local function free(): (Model?, BasePart?, Humanoid?)
	local char = me.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	return char, root, hum
end
local function carrying(): boolean
	return me:GetAttribute("CarryingInfluencer") ~= nil or me:GetAttribute("CarryingSwellCrate") ~= nil
end

function ConfettiCannon.Begin(button: string, aim: any)
	local char, root, hum = free()
	local now = os.clock()
	if not char or not root or not hum then
		return
	end
	local moves = not hum.SeatPart and not carrying() and not SpecialArea(char)
	if button == "Alt" then
		if now < jumpReady or not moves then
			return
		end
		jumpReady = now + T.JumpCooldown
		kit.SetCooldown("Alt", T.JumpCooldown)
		kit.Send("Jump")
		local flat = Vector3.new(aim.Direction.X, 0, aim.Direction.Z)
		flat = if flat.Magnitude > 0.05 then flat.Unit else root.CFrame.LookVector
		Feel.Play(char, "Slam")
		Feel.Kick(0.5)
		Feel.Punch(8, 0.4)
		burstUp(root.Position - UP * 2.5)
		hum:ChangeState(Enum.HumanoidStateType.Jumping)
		task.delay(0, Feel.Launch, flat * T.JumpForward + UP * T.JumpUp) -- the jump state writes its own velocity first
		return
	end
	if now < fireReady or SpecialArea(char) then
		return
	end
	local cooldown = kit.Def().Cooldown
	fireReady = now + cooldown
	kit.SetCooldown("Primary", cooldown)
	kit.Send("Fire", aim.Position)
	blast(char, aim.Position)
	Feel.Kick(0.6)
	if moves and hum.FloorMaterial == Enum.Material.Air then -- in the air nothing holds you against the recoil
		local v = root.AssemblyLinearVelocity
		local back = aim.Direction * -T.AirKick
		Feel.Launch(Vector3.new(v.X + back.X, math.clamp(v.Y + back.Y, -120, 70), v.Z + back.Z))
	end
end

local function removeHat(char: Instance)
	local hat = hats[char]
	if hat then
		hats[char] = nil
		hat.Model:Destroy()
	end
end

local function step()
	local now = os.clock()
	for char, hat in hats do
		if now > hat.Until or not char.Parent or not hat.Head.Parent then
			removeHat(char)
			continue
		end
		local hidden = hat.Head.LocalTransparencyModifier > 0.5 -- first person, or turned into something else
		hat.Model.PrimaryPart.CFrame = if hidden then CFrame.new(0, -5000, 0) else hat.Head.CFrame * CFrame.Angles(0.15, 0, -0.2)
		if now > hat.NextBit and not hidden then
			hat.NextBit = now + 0.18
			paper(hat.Head.Position, Vector3.new(math.random(-6, 6), math.random(2, 8), math.random(-6, 6)))
		end
	end
	if next(hats) == nil and conn then
		conn:Disconnect()
		conn = nil
	end
end

local function party(char: any)
	local head = typeof(char) == "Instance" and char:FindFirstChild("Head") :: BasePart?
	if not head or Feel.Far(head.Position) then
		return
	end
	for _ = 1, 12 do
		paper(head.Position, Vector3.new(math.random(-20, 20), math.random(4, 22), math.random(-20, 20)))
	end
	Feel.Word(head.Position + UP * 2, if math.random() < 0.5 then "PARTY!" else "SURPRISE!", color())
	if hats[char] then
		hats[char].Until = os.clock() + T.HatSeconds
		return
	end
	local model = ModelLibrary.Weapon("party_hat", { anchored = false, origin = head.CFrame })
	if not model or not model.PrimaryPart then
		return
	end
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			p.CanQuery = false
		end
	end
	model.PrimaryPart.Anchored = true
	model.Parent = workspace.CurrentCamera
	hats[char] = { Model = model, Head = head, Until = os.clock() + T.HatSeconds, NextBit = 0 }
	conn = conn or RunService.RenderStepped:Connect(step)
end

function ConfettiCannon.OnFx(kind: string, attacker: Player?, data: any)
	if kind == "Fire" then
		blast(attacker and attacker.Character, data.Aim)
	elseif kind == "Jump" and not Feel.Far(data.Pos) then
		Feel.Play(attacker and attacker.Character, "Slam")
		burstUp(data.Pos)
	elseif kind == "Party" then
		party(data.Char)
	end
end

return ConfettiCannon
