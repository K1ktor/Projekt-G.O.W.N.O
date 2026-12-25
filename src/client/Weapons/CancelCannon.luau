-- Cancel Cannon (client): hold = the ball at the muzzle grows, let go = the line locks, then the beam. My own charge and
-- line start at once, the beam itself comes from the server for everybody.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SpecialArea = require(Shared:WaitForChild("SpecialArea"))
local T = require(Shared:WaitForChild("Weapons"):WaitForChild("CancelCannon"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local Feel = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("WeaponFeel"))

local CancelCannon = {}
local kit: any
local me = Players.LocalPlayer
local readyAt = 0
local RED, WHITE = Color3.fromRGB(255, 42, 85), Color3.new(1, 1, 1)

type Charge = { Char: Model, At: number, Ball: Part, Beep: number }
local charges: { [Player]: Charge } = {}
local conn: RBXScriptConnection? = nil

local function endCharge(owner: Player)
	local c = charges[owner]
	if c then
		charges[owner] = nil
		c.Ball:Destroy()
		Feel.Hold(c.Char, nil)
	end
	if owner == me then
		kit.SetCharge(nil)
	end
end

local release: () -> ()

local function step()
	for owner, c in charges do
		local held = os.clock() - c.At
		if not c.Char.Parent or held > T.MaxHold + 2 then
			endCharge(owner)
			continue
		end
		local level = T.Level(held)
		local at = kit.Muzzle(c.Char:FindFirstChildOfClass("Tool"))
		if at then
			local size = 0.4 + math.min(1, held / T.FullCharge) * 3 + math.sin(held * 40) * 0.25 * level
			c.Ball.Size = Vector3.one * size
			c.Ball.CFrame = CFrame.new(at)
			c.Ball.Color = T.Color:Lerp(RED, level)
			if held > c.Beep then
				c.Beep = held + 0.28 - 0.16 * level
				Sounds.PlayAt("Tick", at, { Pitch = 0.8 + level, Volume = 0.6 })
			end
		end
		if owner == me then
			kit.SetCharge(held / T.FullCharge, if held < T.MinCharge then WHITE elseif level < 1 then T.Color else RED)
			Feel.Kick(0.02 + level * 0.03)
			if held > T.MaxHold then
				release()
			end
		end
	end
	if next(charges) == nil and conn then
		conn:Disconnect()
		conn = nil
	end
end

local function startCharge(owner: Player)
	local char = owner.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not char or not root or Feel.Far(root.Position) then
		return
	end
	endCharge(owner)
	Feel.Hold(char, "Brace", 1)
	Sounds.PlayAt("BeamCharge", root.Position)
	charges[owner] = { Char = char, At = os.clock(), Ball = Feel.Part(Enum.PartType.Ball, Vector3.one * 0.4, root.CFrame, T.Color, 0.15), Beep = 0 }
	conn = conn or RunService.RenderStepped:Connect(step)
end

-- the exact line that is about to be hit, blinking
local function lock(char: Model?, dir: Vector3, length: number, radius: number)
	local head = char and char:FindFirstChild("Head") :: BasePart?
	if not head or Feel.Far(head.Position) then
		return
	end
	local at = CFrame.lookAt(head.Position, head.Position + dir) * CFrame.new(0, 0, -length / 2)
	local zone = Feel.Part(Enum.PartType.Block, Vector3.new(radius * 2, radius * 2, length), at, RED, 0.85)
	local core = Feel.Part(Enum.PartType.Block, Vector3.new(0.2, 0.2, length), at, WHITE, 0.1)
	Feel.Tween(zone, T.Lock, { Size = Vector3.new(radius, radius, length), Transparency = 0.6 })
	Feel.Tween(core, T.Lock, { Size = Vector3.new(0.7, 0.7, length) })
	Debris:AddItem(zone, T.Lock)
	Debris:AddItem(core, T.Lock)
	Sounds.PlayAt("Lock", head.Position, { Pitch = 1.8, Volume = 0.7, Duration = T.Lock })
end

local function beam(char: Model?, from: Vector3, to: Vector3, radius: number)
	local cam = workspace.CurrentCamera.CFrame.Position
	local len = (to - from).Magnitude
	if Feel.Far(from) or len < 0.5 then
		return
	end
	local start = kit.Muzzle(char and char:FindFirstChildOfClass("Tool")) or from
	local at = CFrame.lookAt(start, to)
	len = (to - start).Magnitude
	local mid = at * CFrame.new(0, 0, -len / 2)
	for i, layer in { { T.Color, radius * 2, 0.35 }, { RED, radius * 1.3, 0.2 }, { WHITE, radius * 0.7, 0 } } do
		local size = layer[2] :: number
		local part = Feel.Part(Enum.PartType.Cylinder, Vector3.new(len, size, size), mid * CFrame.Angles(0, math.rad(90), 0), layer[1] :: Color3, layer[3] :: number)
		Feel.Tween(part, 0.6 - i * 0.1, { Size = Vector3.new(len, 0.05, 0.05), Transparency = 1 })
		Debris:AddItem(part, 0.65)
	end
	for i = 0, 3 do -- rings that run along it
		local z = -len * (0.1 + i * 0.25)
		local ring = Feel.Part(Enum.PartType.Cylinder, Vector3.new(0.5, radius * 2.4, radius * 2.4), at * CFrame.new(0, 0, z) * CFrame.Angles(0, math.rad(90), 0), T.Color, 0.4)
		Feel.Tween(ring, 0.4, { Size = Vector3.new(0.1, radius * 4, radius * 4), Transparency = 1 })
		Debris:AddItem(ring, 0.45)
	end
	Feel.Play(char, "RecoilHeavy", 0.8)
	Sounds.PlayAt("BeamFire", start, { Volume = 1 })
	Sounds.PlayAt("Boom", to, { Pitch = 1.2 })
	Feel.Impact(to, 1, T.Color)
	-- shake by the distance to the line, not to the shooter
	local near = start + (to - start).Unit * math.clamp((cam - start):Dot((to - start).Unit), 0, len)
	Feel.Kick(1 - math.clamp((cam - near).Magnitude / 60, 0, 1))
end

function CancelCannon.Init(_ctx: any, k: any)
	kit = k
end

function CancelCannon.Begin(button: string, _aim: any)
	local char = me.Character
	if button ~= "Primary" or not char or os.clock() < readyAt or SpecialArea(char) then
		return
	end
	kit.Send("Charge")
	startCharge(me)
end

release = function()
	local c = charges[me]
	if not c then
		return
	end
	local held = os.clock() - c.At
	endCharge(me)
	if held < T.MinCharge then
		kit.Send("Stop")
		Sounds.PlayAt("Denied", (c.Char:FindFirstChild("HumanoidRootPart") :: BasePart).Position, { Pitch = 1.5, Volume = 0.4 })
		return
	end
	local def = kit.Def()
	local aim = kit.Aim(def.Range)
	readyAt = os.clock() + def.Cooldown
	kit.SetCooldown("Primary", def.Cooldown)
	kit.Send("Fire", aim.Position)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { c.Char :: any, workspace.CurrentCamera }
	local wall = workspace:Raycast(aim.Origin, aim.Direction * def.Range, params)
	local solid = wall and not wall.Instance:FindFirstAncestorOfClass("Model")
	lock(c.Char, aim.Direction, if wall and solid then wall.Distance else def.Range, T.Radius(T.Level(held)))
end

function CancelCannon.End(button: string)
	if button == "Primary" then
		release()
	end
end

function CancelCannon.Cancel(button: string)
	if button == "Primary" and charges[me] then
		endCharge(me)
		kit.Send("Stop")
	end
end

function CancelCannon.Unequip()
	endCharge(me)
end

function CancelCannon.OnFx(kind: string, attacker: Player?, data: any)
	if not attacker then
		return
	end
	if kind == "Charge" then
		startCharge(attacker)
	elseif kind == "Stop" then
		if attacker == me and charges[me] == nil then
			return
		end
		endCharge(attacker)
	elseif kind == "Lock" then
		endCharge(attacker)
		lock(attacker.Character, data.Dir, data.Length, data.Radius)
	elseif kind == "Beam" then
		beam(attacker.Character, data.From, data.To, data.Radius)
	end
end

return CancelCannon
