-- Guard Goose (client, runs for everybody): draws a goose on every part in workspace.GuardGeese, with the waddle,
-- the wings and a lot of honking.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SpecialArea = require(Shared:WaitForChild("SpecialArea"))
local T = require(Shared:WaitForChild("Weapons"):WaitForChild("GuardGoose"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local ModelLibrary = require(Shared:WaitForChild("Models"):WaitForChild("ModelLibrary"))
local Feel = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("WeaponFeel"))

local GuardGoose = {}
local kit: any
local me = Players.LocalPlayer
local readyAt = 0
local WHITE = Color3.new(1, 1, 1)

type Bird = { Part: BasePart, Model: Model, At: CFrame, Speed: number, Age: number, HonkAt: number, Hop: number, Head: { { Part: BasePart, Offset: CFrame } }, Rest: { { Part: BasePart, Offset: CFrame } }, Lunge: number }
local birds: { [Instance]: Bird } = {}
local conn: RBXScriptConnection? = nil

local function honk(pos: Vector3, pitch: number, volume: number?)
	Sounds.PlayAt("Horn", pos, { Pitch = pitch, Volume = volume or 0.6, Duration = 0.18, MaxDistance = 110 })
end

local function step(dt: number)
	for part, b in birds do
		if not part.Parent then
			birds[part] = nil
			b.Model:Destroy()
			continue
		end
		b.Age += dt
		local goal = b.Part.CFrame
		if Feel.Far(goal.Position) then
			continue
		end
		local gap = (goal.Position - b.At.Position).Magnitude
		b.Speed += (math.min(gap * 12, 40) - b.Speed) * math.min(1, dt * 8)
		b.At = if gap > 25 then goal else b.At:Lerp(goal, math.min(1, dt * 12))
		b.Lunge = math.max(0, b.Lunge - dt * 4)
		b.Hop = math.max(0, b.Hop - dt * 3)
		local run = math.clamp(b.Speed / 12, 0, 1)
		local waddle = math.sin(b.Age * 20) * run
		local at = b.At * CFrame.new(0, math.abs(waddle) * 0.35 + math.sin(b.Hop * math.pi) * 1.5, 0) * CFrame.Angles(0, 0, waddle * 0.2)
		for _, piece in b.Rest do
			piece.Part.CFrame = at * piece.Offset
		end
		-- the neck stretches forward while running and snaps out for a bite
		local neck = at * CFrame.new(0, 2, -0.9) * CFrame.Angles(-0.5 * run - b.Lunge * 0.9 + math.sin(b.Age * 3) * 0.06, math.sin(b.Age * 1.3) * 0.3 * (1 - run), 0) * CFrame.new(0, -2, 0.9)
		for _, piece in b.Head do
			piece.Part.CFrame = neck * piece.Offset
		end
		if b.Age > b.HonkAt then
			local chasing = run > 0.4
			b.HonkAt = b.Age + (if chasing then 0.5 + math.random() * 0.5 else 4 + math.random() * 5)
			honk(b.At.Position, 1.7 + math.random() * 0.35, if chasing then 0.6 else 0.3)
		end
	end
	if next(birds) == nil and conn then
		conn:Disconnect()
		conn = nil
	end
end

local function add(part: Instance)
	if not part:IsA("BasePart") or birds[part] then
		return
	end
	local model = ModelLibrary.Weapon("goose_walking", { origin = CFrame.new() })
	if not model then
		return
	end
	local b: Bird = { Part = part, Model = model, At = part.CFrame, Speed = 0, Age = 0, HonkAt = 0, Hop = 1, Head = {}, Rest = {}, Lunge = 0 }
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			p.CanQuery = false
			table.insert(if p:GetAttribute("Group") == "head" then b.Head else b.Rest, { Part = p, Offset = p.CFrame })
		end
	end
	if part:GetAttribute("Owner") == me.UserId then
		Feel.Word(part.Position + Vector3.new(0, 5, 0), if part:GetAttribute("Mode") == "Guard" then "ON DUTY!" else "GET THEM!", T.Color)
	end
	model.Parent = workspace.CurrentCamera
	birds[part] = b
	conn = conn or RunService.RenderStepped:Connect(step)
end

function GuardGoose.Init(_ctx: any, k: any)
	kit = k
	task.spawn(function()
		local folder = workspace:WaitForChild(T.Folder)
		folder.ChildAdded:Connect(add)
		for _, part in folder:GetChildren() do
			add(part)
		end
	end)
end

function GuardGoose.Begin(button: string, aim: any)
	local char = me.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not char or not hum or hum.SeatPart or SpecialArea(char) or os.clock() < readyAt then
		return
	end
	local cooldown = kit.Def().Cooldown
	readyAt = os.clock() + cooldown
	kit.SetCooldown("Primary", cooldown)
	Feel.Play(char, if button == "Primary" then "Throw" else "Place")
	honk((char:FindFirstChild("HumanoidRootPart") :: BasePart).Position, 1.5)
	kit.Send(if button == "Primary" then "Release" else "Guard", aim.Position)
end

local function feathers(pos: Vector3, count: number)
	for _ = 1, count do
		local at = CFrame.new(pos) * CFrame.Angles(math.random() * 6, math.random() * 6, 0)
		local f = Feel.Part(Enum.PartType.Block, Vector3.new(0.35, 0.08, 0.9), at, WHITE, 0)
		f.Material = Enum.Material.SmoothPlastic
		Feel.Tween(f, 0.9, { CFrame = at * CFrame.Angles(2, 3, 1) + Vector3.new(math.random(-5, 5), math.random(-1, 4), math.random(-5, 5)), Transparency = 1 })
		Debris:AddItem(f, 0.95)
	end
end

function GuardGoose.OnFx(kind: string, _attacker: Player?, data: any)
	local b = data and data.Goose and birds[data.Goose]
	if kind == "Refuse" then
		readyAt = 0
		kit.SetCooldown("Primary", 0)
	elseif data.Pos and Feel.Far(data.Pos) then
		return
	elseif kind == "Alarm" and b then
		b.Hop = 1
		honk(b.At.Position, 1.3, 0.9)
		Feel.Word(b.At.Position + Vector3.new(0, 5, 0), "HONK!?", T.Color)
	elseif kind == "Ouch" and b then
		b.Hop = 1
		honk(b.At.Position, 2.2)
		feathers(b.At.Position + Vector3.new(0, 2, 0), 5)
	elseif kind == "Bite" then
		if b then
			b.Lunge = 1
		end
		honk(data.Pos, 1.2, 0.9)
		Sounds.PlayAt("TrapSnap", data.Pos, { Pitch = 1.5, Volume = 0.5 })
		Feel.Word(data.Pos + Vector3.new(0, 2, 0), if math.random() < 0.5 then "HONK!" else "MY BUTT!", T.Color)
	elseif kind == "Gone" then
		local pos = data.Pos + Vector3.new(0, 2, 0)
		feathers(pos, 10)
		if data.How == "Kicked" then
			honk(pos, 2.4, 0.9)
			Feel.Word(pos, "HOOOONK!", Color3.fromRGB(255, 110, 100))
		elseif data.How == "Proud" then
			honk(pos, 1, 0.8)
			Feel.Word(pos, "GOOD GOOSE!", T.Color)
		end
	end
end

return GuardGoose
