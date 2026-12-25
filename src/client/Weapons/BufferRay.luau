-- Buffering Ray (client): the beam starts on the press; Rewind plays the path the server sends back on my character.
-- The lag itself is drawn by UI/WeaponStatus.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SpecialArea = require(Shared:WaitForChild("SpecialArea"))
local T = require(Shared:WaitForChild("Weapons"):WaitForChild("BufferRay"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local Feel = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("WeaponFeel"))

local BufferRay = {}
local kit: any
local me = Players.LocalPlayer
local zapReady, rewindReady = 0, 0
local WHITE = Color3.new(1, 1, 1)

function BufferRay.Init(_ctx: any, k: any)
	kit = k
end

-- a beam made of loading dots that run towards the target
local function zap(char: Model?, to: Vector3)
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not char or not root or Feel.Far(root.Position) then
		return
	end
	local from = kit.Muzzle(char:FindFirstChildOfClass("Tool")) or root.Position
	local len = (to - from).Magnitude
	if len < 0.5 then
		return
	end
	Feel.Play(char, "Recoil")
	Sounds.PlayAt("FreezeZap", from)
	Feel.Impact(from, 0.25, T.Color)
	local look = CFrame.lookAt(from, to)
	local beam = Feel.Part(Enum.PartType.Block, Vector3.new(0.4, 0.4, len), look * CFrame.new(0, 0, -len / 2), T.Color, 0.2)
	Feel.Tween(beam, 0.35, { Size = Vector3.new(0.05, 0.05, len), Transparency = 1 })
	Debris:AddItem(beam, 0.4)
	local dots = math.clamp(math.floor(len / 5), 3, 12)
	for i = 1, dots do
		local a = i / dots * math.pi * 4
		local at = look * CFrame.new(math.cos(a) * 0.9, math.sin(a) * 0.9, -len * i / dots)
		local dot = Feel.Part(Enum.PartType.Ball, Vector3.one * 0.7, at, WHITE, 0.1)
		Feel.Tween(dot, 0.2 + i * 0.03, { CFrame = at * CFrame.new(0, 0, -4), Size = Vector3.one * 0.1, Transparency = 1 })
		Debris:AddItem(dot, 0.7)
	end
	Feel.Impact(to, 0.4, T.Color)
end

local function ghosts(path: { Vector3 }, look: CFrame)
	for i, pos in path do
		local ghost = Feel.Part(Enum.PartType.Block, Vector3.new(2, 5, 1), CFrame.new(pos) * look, T.Color, 0.55)
		Feel.Tween(ghost, 0.25 + i * 0.05, { Transparency = 1, Size = Vector3.new(0.3, 5, 0.3) })
		Debris:AddItem(ghost, 0.3 + i * 0.05)
	end
end

local function play(path: { Vector3 })
	local char = me.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not char or not root or not hum then
		return
	end
	Feel.Punch(14, T.RewindTime)
	local look = root.CFrame.Rotation
	local started = os.clock()
	local conn
	conn = RunService.Stepped:Connect(function()
		local a = math.min(1, (os.clock() - started) / T.RewindTime)
		if not root.Parent or root.Anchored or hum.Health <= 0 or hum.SeatPart or char:GetAttribute("Knocked") or char:GetAttribute("StatusBusy") then
			conn:Disconnect()
			return
		end
		local at = 1 + a * (#path - 1)
		local i = math.min(math.floor(at), #path - 1)
		root.CFrame = CFrame.new(path[i]:Lerp(path[i + 1], at - i)) * look
		root.AssemblyLinearVelocity = Vector3.zero
		if a >= 1 then
			conn:Disconnect()
		end
	end)
end

function BufferRay.Begin(button: string, aim: any)
	local char = me.Character
	local now = os.clock()
	if not char then
		return
	end
	if button == "Alt" then
		if now < rewindReady or SpecialArea(char) then
			return
		end
		rewindReady = now + T.RewindCooldown
		kit.SetCooldown("Alt", T.RewindCooldown)
		Feel.Play(char, "Place")
		Sounds.PlayAt("Whoosh", aim.Origin, { Pitch = 0.6 })
		kit.Send("Rewind")
		return
	end
	if now < zapReady or SpecialArea(char) then
		return
	end
	local def = kit.Def()
	zapReady = now + def.Cooldown
	kit.SetCooldown("Primary", def.Cooldown)
	kit.Send("Zap", aim.Position)
	local reach = math.min((aim.Position - aim.Origin).Magnitude, def.Range)
	zap(char, aim.Origin + aim.Direction * reach)
	Feel.Kick(0.3)
end

function BufferRay.OnFx(kind: string, attacker: Player?, data: any)
	if kind == "NoRewind" then
		rewindReady = 0
		kit.SetCooldown("Alt", 0)
	elseif kind == "Zap" then
		zap(attacker and attacker.Character, data.To)
	elseif kind == "Rewind" then
		local path = data.Path
		local char = attacker and attacker.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not Feel.Far(path[1]) then
			ghosts(path, if root then root.CFrame.Rotation else CFrame.new())
			Sounds.PlayAt("StealHold", path[1], { Pitch = 1.6, Volume = 0.8 })
			Feel.Word(path[1] + Vector3.new(0, 3, 0), "<< REWIND", T.Color)
		end
		if attacker == me then
			play(path)
		end
	end
end

return BufferRay
