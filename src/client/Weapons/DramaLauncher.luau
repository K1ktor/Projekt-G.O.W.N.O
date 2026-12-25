-- Drama Launcher (client). My own rocket flies on my screen from the press on, with the shared steering; everybody else's
-- (and rockets sent back by a vacuum or a parry) are drawn on the server's invisible parts in workspace.DramaRockets.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SpecialArea = require(Shared:WaitForChild("SpecialArea"))
local T = require(Shared:WaitForChild("Weapons"):WaitForChild("DramaLauncher"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local ModelLibrary = require(Shared:WaitForChild("Models"):WaitForChild("ModelLibrary"))
local Feel = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("WeaponFeel"))

local DramaLauncher = {}
local kit: any
local me = Players.LocalPlayer
local readyAt = 0
local UP = Vector3.new(0, 1, 0)
local ORANGE = Color3.fromRGB(255, 160, 70)
local WORDS = { "DRAMA!", "THE TEA!", "NO WAY!", "PLOT TWIST!", "*GASP*" }

type Shell = { Model: Model, At: CFrame, Part: BasePart?, NextPuff: number }
type Mine = { Shell: Shell, Pos: Vector3, Dir: Vector3, Aim: Vector3, Left: number, SentAt: number, Params: RaycastParams, Stopped: number? }
local shells: { [Instance]: Shell } = {}
local mine: Mine? = nil
local conn: RBXScriptConnection? = nil

local function shell(at: CFrame): Shell?
	local model = ModelLibrary.Weapon("drama_rocket_shell", { anchored = false, origin = at })
	if not model or not model.PrimaryPart then
		return nil
	end
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			p.CanQuery = false
		end
	end
	model.PrimaryPart.Anchored = true
	model.Parent = workspace.CurrentCamera
	Feel.Trail(model.PrimaryPart, 4, ORANGE, 1)
	return { Model = model, At = at, Part = nil, NextPuff = 0 }
end

local function draw(s: Shell, at: CFrame)
	s.At = at
	local now = os.clock()
	s.Model.PrimaryPart.CFrame = at * CFrame.Angles(0, 0, now * 6)
	if now > s.NextPuff then
		s.NextPuff = now + 0.05
		local puff = Feel.Part(Enum.PartType.Ball, Vector3.one * 1.1, at * CFrame.new(0, 0, 1.6), Color3.fromRGB(255, 225, 200), 0.3)
		puff.Material = Enum.Material.SmoothPlastic
		Feel.Tween(puff, 0.5, { Size = Vector3.one * 2.6, Transparency = 1 })
		Debris:AddItem(puff, 0.55)
	end
end

local function dropMine()
	if mine then
		mine.Shell.Model:Destroy()
		mine = nil
		local def = kit.Def()
		if def and def.Id == "drama_rocket" then
			kit.SetCharge(nil)
		end
	end
end

local function step(dt: number)
	for part, s in shells do
		if not part.Parent then
			shells[part] = nil
			s.Model:Destroy()
		else
			local goal = (part :: BasePart).CFrame
			draw(s, if (goal.Position - s.At.Position).Magnitude > 40 then goal else s.At:Lerp(goal, math.min(1, dt * 18)))
		end
	end
	local m = mine
	if m then
		local def = kit.Def()
		if m.Stopped then
			if os.clock() - m.Stopped > 0.8 then
				dropMine() -- the server had nothing to say about it
			end
		else
			if def and def.Id == "drama_rocket" then
				m.Aim = kit.Aim(def.Range).Position
				kit.SetCharge(m.Left / def.Range, T.Color)
				if os.clock() - m.SentAt >= T.SteerEvery then
					m.SentAt = os.clock()
					kit.Send("Steer", m.Aim)
				end
			end
			m.Dir = T.Steer(m.Pos, m.Dir, m.Aim, dt)
			local len = math.min(T.Speed * dt, m.Left)
			local hit = workspace:Raycast(m.Pos, m.Dir * len, m.Params)
			m.Pos = if hit then hit.Position else m.Pos + m.Dir * len
			m.Left -= len
			if hit or m.Left <= 0 then
				m.Stopped = os.clock()
			end
			draw(m.Shell, CFrame.lookAt(m.Pos, m.Pos + m.Dir))
		end
	end
	if not mine and next(shells) == nil and conn then
		conn:Disconnect()
		conn = nil
	end
end

local function run()
	conn = conn or RunService.RenderStepped:Connect(step)
end

local function add(part: Instance)
	if not part:IsA("BasePart") or shells[part] or Feel.Far(part.Position) then
		return
	end
	if part:GetAttribute("Owner") == me.UserId and part:GetAttribute("Steered") then
		return -- that is the one I already see
	end
	local s = shell(part.CFrame)
	if s then
		s.Part = part
		shells[part] = s
		Sounds.PlayAt("RocketLaunch", part.Position)
		run()
	end
end

function DramaLauncher.Init(_ctx: any, k: any)
	kit = k
	task.spawn(function()
		local folder = workspace:WaitForChild(T.Folder)
		folder.ChildAdded:Connect(add)
		for _, part in folder:GetChildren() do
			add(part)
		end
	end)
end

function DramaLauncher.Begin(button: string, aim: any)
	local char = me.Character
	local now = os.clock()
	if not char then
		return
	end
	if button == "Alt" then
		if mine then
			kit.Send("Boom")
			Sounds.PlayAt("Click", aim.Origin)
		end
		return
	end
	if now < readyAt or mine or SpecialArea(char) then
		return
	end
	local def = kit.Def()
	readyAt = now + def.Cooldown + 0.1 -- a refused shot would leave a rocket only I can see
	kit.SetCooldown("Primary", def.Cooldown)
	kit.Send("Fire", aim.Position)
	Feel.Play(char, "RecoilHeavy")
	Feel.Kick(0.7)
	Feel.Punch(6, 0.3)
	Sounds.PlayAt("RocketLaunch", aim.Origin)
	local muzzle = kit.Muzzle(kit.Tool()) or aim.Origin
	Feel.Impact(muzzle, 0.5, ORANGE)
	local s = shell(CFrame.lookAt(muzzle, muzzle + aim.Direction))
	if not s then
		return
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char :: any, workspace.CurrentCamera }
	mine = { Shell = s, Pos = aim.Origin, Dir = aim.Direction, Aim = aim.Position, Left = def.Range, SentAt = now, Params = params, Stopped = nil }
	run()
end

local function boom(pos: Vector3)
	if Feel.Far(pos) then
		return
	end
	Sounds.PlayAt("Boom", pos)
	Sounds.PlayAt("Explosion", pos, { Volume = 0.7 })
	Feel.Impact(pos, 1, T.Color)
	Feel.Word(pos + UP * 4, WORDS[math.random(#WORDS)], Color3.fromRGB(255, 225, 90), 3.4)
	Feel.Kick(1 - math.clamp((workspace.CurrentCamera.CFrame.Position - pos).Magnitude / 110, 0, 1))
	local flash = Feel.Part(Enum.PartType.Ball, Vector3.one * 3, CFrame.new(pos), Color3.fromRGB(255, 245, 200), 0)
	Feel.Tween(flash, 0.16, { Size = Vector3.one * T.Radius, Transparency = 1 })
	Debris:AddItem(flash, 0.2)
	for i, tint in { T.Color, ORANGE } do
		local ball = Feel.Part(Enum.PartType.Ball, Vector3.one * 2, CFrame.new(pos), tint, 0.25)
		Feel.Tween(ball, 0.3 + i * 0.12, { Size = Vector3.one * T.Radius * 2 / i, Transparency = 1 })
		Debris:AddItem(ball, 0.65)
	end
	-- everything goes up, like the people
	for i = 1, 14 do
		local a = i * 0.449
		local out = Vector3.new(math.cos(a), 0, math.sin(a))
		local at = CFrame.new(pos + out * 2)
		local bit = Feel.Part(Enum.PartType.Ball, Vector3.one * 2.4, at, if i % 2 == 0 then ORANGE else Color3.fromRGB(90, 70, 85), 0.1)
		bit.Material = Enum.Material.SmoothPlastic
		Feel.Tween(bit, 0.7, { CFrame = at + out * (6 + i % 3 * 4) + UP * (8 + i % 4 * 5), Size = Vector3.one * 0.3, Transparency = 0.6 })
		Debris:AddItem(bit, 0.75)
	end
end

function DramaLauncher.OnFx(kind: string, attacker: Player?, data: any)
	if kind == "Boom" then
		if attacker == me and data.Steered then
			dropMine()
		end
		boom(data.Pos)
	elseif kind == "Caught" then
		dropMine()
	elseif kind == "Fire" then
		Feel.Play(attacker and attacker.Character, "RecoilHeavy")
	end
end

function DramaLauncher.Unequip()
	kit.SetCharge(nil)
end

return DramaLauncher
