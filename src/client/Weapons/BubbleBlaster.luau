-- Bubblegum Blaster (client): every client flies its own copy of the bubble, the server says where it ended.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SpecialArea = require(Shared:WaitForChild("SpecialArea"))
local T = require(Shared:WaitForChild("Weapons"):WaitForChild("BubbleBlaster"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local Feel = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("WeaponFeel"))

local BubbleBlaster = {}
local ctx: any
local kit: any
local me = Players.LocalPlayer
local shotReady, rideReady = 0, 0

type Ball = { Part: Part, Pos: Vector3, Dir: Vector3, Left: number, Age: number, Offset: Vector3, Params: RaycastParams, Stopped: number? }
local balls: { [Player]: Ball } = {}
local conn: RBXScriptConnection? = nil

function BubbleBlaster.Init(c: any, k: any)
	ctx, kit = c, k
end

local function remove(owner: Player, burst: boolean)
	local b = balls[owner]
	if not b then
		return
	end
	balls[owner] = nil
	if burst then
		Feel.Impact(b.Pos, 0.35, T.Color)
		Sounds.PlayAt("Notify", b.Pos, { Pitch = 0.9 })
	end
	b.Part:Destroy()
end

local function step(dt: number)
	for owner, b in balls do
		b.Age += dt
		if b.Stopped then
			if b.Age > b.Stopped + 0.6 then
				remove(owner, true) -- the server never answered
				continue
			end
		else
			local len = math.min(T.Speed * dt, b.Left)
			local wall = workspace:Raycast(b.Pos, b.Dir * len, b.Params)
			b.Pos = if wall then wall.Position else b.Pos + b.Dir * len
			b.Left -= len
			if wall or b.Left <= 0 then
				b.Stopped = b.Age
			end
		end
		local size = 1.4 + 3 * math.min(1, b.Age / 0.5)
		local wobble = math.sin(b.Age * 22) * 0.3
		b.Part.Size = Vector3.one * (size + wobble)
		b.Part.CFrame = CFrame.new(b.Pos + b.Offset * math.max(0, 1 - b.Age / 0.25))
	end
	if next(balls) == nil and conn then
		conn:Disconnect()
		conn = nil
	end
end

local function launch(owner: Player, origin: Vector3, dir: Vector3, range: number)
	remove(owner, false)
	if Feel.Far(origin) then
		return
	end
	local char = owner.Character
	Feel.Play(char, "Recoil")
	Sounds.PlayAt("ToyBoing", origin, { Pitch = 1.1 })
	local part = Feel.Part(Enum.PartType.Ball, Vector3.one, CFrame.new(origin), T.Color, 0.35)
	part.Material = Enum.Material.Glass
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char :: any, workspace.CurrentCamera }
	params.RespectCanCollide = true
	local muzzle = kit.Muzzle(char and char:FindFirstChildOfClass("Tool"))
	balls[owner] = { Part = part, Pos = origin, Dir = dir, Left = range, Age = 0, Offset = if muzzle then muzzle - origin else Vector3.zero, Params = params, Stopped = nil }
	conn = conn or RunService.RenderStepped:Connect(step)
end

function BubbleBlaster.Begin(button: string, aim: any)
	local char = me.Character
	local now = os.clock()
	if not char or SpecialArea(char) then
		return
	end
	if button == "Alt" then
		local hum = char:FindFirstChildOfClass("Humanoid")
		if now < rideReady or not hum or hum.SeatPart then
			return
		end
		rideReady = now + T.RideCooldown
		kit.SetCooldown("Alt", T.RideCooldown)
		Feel.Play(char, "Place")
		kit.Send("Ride")
		return
	end
	if now < shotReady then
		return
	end
	local def = kit.Def()
	shotReady = now + def.Cooldown
	kit.SetCooldown("Primary", def.Cooldown)
	kit.Send("Shoot", aim.Position)
	launch(me, aim.Origin, aim.Direction, def.Range)
	Feel.Kick(0.15)
end

function BubbleBlaster.OnFx(kind: string, attacker: Player?, data: any)
	if kind == "NoRide" then
		rideReady = 0
		kit.SetCooldown("Alt", 0)
	elseif kind == "Shoot" and attacker then
		launch(attacker, data.Origin, data.Dir, ctx.Config.Weapons.bubble_blaster.Range)
	elseif kind == "End" and attacker then
		local b = balls[attacker]
		if b then
			b.Pos = data.Pos
		end
		remove(attacker, not data.Hit)
	end
end

return BubbleBlaster
