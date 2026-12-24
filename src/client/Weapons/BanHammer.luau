-- Ban Hammer (client): plays everything at once, then tells the server. Reference example for the module contract.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local T = require(Shared:WaitForChild("Weapons"):WaitForChild("BanHammer"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local Feel = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("WeaponFeel"))

local BanHammer = {}
local kit: any
local me = Players.LocalPlayer
local smashReady, leapReady = 0, 0
local leaping = 0

function BanHammer.Init(_ctx: any, k: any)
	kit = k
end

local function groundRing(pos: Vector3, radius: number)
	local down = CFrame.new(pos - Vector3.new(0, 2.8, 0)) * CFrame.Angles(0, 0, math.rad(90))
	for i, color in { T.Color, Color3.fromRGB(255, 230, 90) } do
		local ring = Feel.Part(Enum.PartType.Cylinder, Vector3.new(0.4, 2, 2), down, color, 0.25)
		Feel.Tween(ring, 0.3 + i * 0.12, { Size = Vector3.new(0.1, radius * 2 / i, radius * 2 / i), Transparency = 1 })
		Debris:AddItem(ring, 0.7)
	end
end

local function hammerHead(char: Model?): BasePart?
	local tool = char and char:FindFirstChildOfClass("Tool")
	return tool and tool:FindFirstChild("Head") :: BasePart?
end

local function smashFx(char: Model?)
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not char or not root then
		return
	end
	Feel.Play(char, "Overhead")
	Feel.Trail(hammerHead(char), 0.3, T.Color, 3)
	Sounds.PlayAt("Swing", root.Position)
	task.delay(T.SmashDelay, function()
		local at = root.Position + root.CFrame.LookVector * T.SmashReach
		groundRing(at, 8)
		Sounds.PlayAt("HeavyHit", at)
		if char == me.Character then
			Feel.Kick(0.35)
		end
	end)
end

local function slamFx(char: Model?, pos: Vector3)
	Feel.Play(char, "Slam")
	groundRing(pos, T.SlamRadius)
	Feel.Impact(pos - Vector3.new(0, 2, 0), 1, T.Color)
	Sounds.PlayAt("HeavyHit", pos)
	Sounds.PlayAt("Boom", pos)
	local cam = workspace.CurrentCamera
	local near = 1 - math.clamp((cam.CFrame.Position - pos).Magnitude / 80, 0, 1)
	Feel.Kick(near)
end

local function leap(aim: any)
	local char = me.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not char or not hum or not root or os.clock() < leapReady or hum.SeatPart or hum.FloorMaterial == Enum.Material.Air then
		return
	end
	for _, name in { "InViralRun", "InCloudClimb", "OnFerry", "Ascending" } do
		if char:GetAttribute(name) then
			return
		end
	end
	leapReady = os.clock() + T.LeapCooldown
	kit.SetCooldown("Alt", T.LeapCooldown)
	kit.Send("Leap")
	leaping += 1
	local token = leaping
	local flat = Vector3.new(aim.Direction.X, 0, aim.Direction.Z)
	local dir = if flat.Magnitude > 0.05 then flat.Unit else root.CFrame.LookVector
	hum:ChangeState(Enum.HumanoidStateType.Jumping)
	Feel.Hold(char, "OverheadHold", 1)
	Feel.Punch(8, 0.5)
	Sounds.PlayAt("JumpLaunch", root.Position)
	task.wait() -- the jump state writes its own velocity first
	Feel.Launch(dir * T.LeapForward + Vector3.new(0, T.LeapUp, 0))
	local started = os.clock()
	task.wait(0.25)
	while token == leaping and hum.Health > 0 and hum.FloorMaterial == Enum.Material.Air and os.clock() - started < T.LeapWindow - 0.5 do
		task.wait()
	end
	Feel.Hold(char, nil)
	if token == leaping and kit.CanUse() and hum.FloorMaterial ~= Enum.Material.Air then
		slamFx(char, root.Position)
		kit.Send("Slam")
	end
end

function BanHammer.Begin(button: string, aim: any)
	if button == "Alt" then
		task.spawn(leap, aim)
		return
	end
	local cooldown = kit.Def().Cooldown
	if os.clock() < smashReady then
		return
	end
	smashReady = os.clock() + cooldown
	kit.Send("Smash", aim.Position)
	smashFx(me.Character)
end

function BanHammer.Unequip()
	leaping += 1
	Feel.Hold(me.Character, nil)
end

-- what the other players do
function BanHammer.OnFx(kind: string, attacker: Player?, data: any)
	local char = attacker and attacker.Character
	if kind == "Smash" then
		smashFx(char)
	elseif kind == "Leap" then
		Feel.Hold(char, "OverheadHold", 1)
	elseif kind == "Slam" and typeof(data) == "Vector3" then
		slamFx(char, data)
	end
end

return BanHammer
