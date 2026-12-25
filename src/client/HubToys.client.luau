-- HubToys: the part of the hub toys that moves my own character (it is simulated here, so a bounce has no lag):
-- trampolines and the throw out of the silly seats. Numbers: Shared/HubToysPlan, server side: HubToyService.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Plan = require(Shared:WaitForChild("HubToysPlan"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local SpecialArea = require(Shared:WaitForChild("SpecialArea"))

local me = Players.LocalPlayer
local NEAR = 90 -- camera distance at which the trampolines are worked out at all

type Mat = { Center: Vector3, Radius: number, Power: number, Parts: { { Part: BasePart, Home: CFrame } }, Y: number, V: number, HitAt: number }
local mats: { [Instance]: Mat } = {}

local chain, chainAt, bouncedAt, lastVY = 0, 0, 0, 0

local function carryingLoot(): boolean
	return me:GetAttribute("CarryingInfluencer") ~= nil or me:GetAttribute("CarryingSwellCrate") ~= nil
end

----------------------------------------------------------------------
-- Trampolines
----------------------------------------------------------------------
-- streamed in and out with the map, so the parts are looked up when the model is used
local function matOf(model: Instance): Mat?
	local known = mats[model]
	if known then
		return known
	end
	local mat, ring = model:FindFirstChild("Mat"), model:FindFirstChild("Ring")
	local radius, power = model:GetAttribute("Radius"), model:GetAttribute("Power")
	if not (mat and mat:IsA("BasePart") and ring and ring:IsA("BasePart") and radius and power) then
		return nil
	end
	local m: Mat = {
		Center = Vector3.new(mat.Position.X, mat.Position.Y + mat.Size.X / 2, mat.Position.Z), -- the cylinder lies on its X axis
		Radius = radius,
		Power = power,
		Parts = { { Part = mat, Home = mat.CFrame }, { Part = ring, Home = ring.CFrame } },
		Y = 0,
		V = 0,
		HitAt = 0,
	}
	mats[model] = m
	return m
end

local function boing(m: Mat, power: number)
	m.V -= power * 0.12
	m.HitAt = os.clock()
	Sounds.PlayAt("ToyBoing", m.Center, { Pitch = 0.7 + power / 200 })
end

local function onMat(m: Mat, pos: Vector3): boolean
	return Vector3.new(pos.X - m.Center.X, 0, pos.Z - m.Center.Z).Magnitude < m.Radius
end

local function setVelocity(root: BasePart, velocity: Vector3)
	root.AssemblyLinearVelocity = velocity
end

local function tryBounce(m: Mat, hum: Humanoid, root: BasePart, dt: number)
	local now = os.clock()
	if now - bouncedAt < 0.2 or not onMat(m, root.Position) then
		return
	end
	local stand = if hum.RigType == Enum.HumanoidRigType.R6 then 3 else hum.HipHeight + root.Size.Y / 2
	local gap = root.Position.Y - stand - m.Center.Y -- feet above the mat
	local v = root.AssemblyLinearVelocity
	local fall = math.min(v.Y, lastVY)
	local falling = fall < -6 and gap < 0.4 - fall * dt
	local standing = gap < 0.5 and math.abs(v.Y) < 6
	if gap < -1.5 or not (falling or standing) then
		return
	end
	local active = hum.MoveDirection.Magnitude > 0.1 or hum.Jump
	chain = if falling and now - chainAt < 2.2 then chain + 1 else 0
	local up = Plan.Bounce(m.Power, chain, if falling then -fall else 0, active, carryingLoot())
	if up <= 0 then
		return
	end
	chainAt, bouncedAt = now, now
	boing(m, up)
	local out = Vector3.new(v.X, up, v.Z)
	if falling then
		setVelocity(root, out)
	else
		task.spawn(function()
			hum:ChangeState(Enum.HumanoidStateType.Jumping) -- this state writes its own velocity first
			task.wait()
			setVelocity(root, out)
		end)
	end
end

local function myBody(): (Humanoid?, BasePart?)
	local char = me.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not char or not hum or not root or not root:IsA("BasePart") or root.Anchored then
		return nil, nil
	end
	if hum.Health <= 0 or hum.SeatPart or hum.PlatformStand or char:GetAttribute("Knocked") or SpecialArea(char) then
		return nil, nil
	end
	return hum, root
end

RunService.Heartbeat:Connect(function(dt)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	dt = math.min(dt, 1 / 30)
	local hum, root = myBody()
	for _, model in CollectionService:GetTagged(Plan.TrampolineTag) do
		local m = matOf(model)
		if not m or (camera.CFrame.Position - m.Center).Magnitude > NEAR then
			continue
		end
		if hum and root then
			tryBounce(m, hum, root, dt)
		end
		if os.clock() - m.HitAt > 0.4 then -- other people make it move too
			for _, p in Players:GetPlayers() do
				local other = p ~= me and p.Character and p.Character:FindFirstChild("HumanoidRootPart")
				if other and other:IsA("BasePart") and other.AssemblyLinearVelocity.Y > 40 and onMat(m, other.Position) and other.Position.Y - m.Center.Y < 9 then
					boing(m, 80)
					break
				end
			end
		end
		if m.Y ~= 0 or m.V ~= 0 then
			m.V += (-m.Y * 300 - m.V * 9) * dt
			m.Y = math.clamp(m.Y + m.V * dt, -0.6, 0.35)
			if math.abs(m.Y) < 0.004 and math.abs(m.V) < 0.05 then
				m.Y, m.V = 0, 0
			end
			for _, p in m.Parts do
				p.Part.CFrame = p.Home + Vector3.new(0, m.Y, 0)
			end
		end
	end
	lastVY = if root then root.AssemblyLinearVelocity.Y else 0
end)

----------------------------------------------------------------------
-- Seats that throw
----------------------------------------------------------------------
local function leave(seat: Seat)
	local char = me.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local velocity = seat:GetAttribute("Throw")
	if not hum or hum.SeatPart ~= seat or not root or not root:IsA("BasePart") or typeof(velocity) ~= "Vector3" then
		return
	end
	if carryingLoot() then
		velocity = Vector3.new(velocity.X, math.min(velocity.Y, Plan.LowBounce), velocity.Z)
	end
	hum.Sit = false
	hum:ChangeState(Enum.HumanoidStateType.Jumping)
	local giveUp = os.clock() + 0.6
	repeat
		task.wait()
	until hum.SeatPart == nil or os.clock() > giveUp
	if hum.SeatPart == nil and hum.Health > 0 and root.Parent then
		root.AssemblyAngularVelocity = Vector3.zero
		setVelocity(root, velocity)
	end
end

local function onSeat(seat: Instance)
	if seat:IsA("Seat") then
		seat:GetAttributeChangedSignal("Launch"):Connect(function()
			leave(seat)
		end)
	end
end
CollectionService:GetInstanceAddedSignal(Plan.SeatTag):Connect(onSeat)
for _, seat in CollectionService:GetTagged(Plan.SeatTag) do
	onSeat(seat)
end
CollectionService:GetInstanceRemovedSignal(Plan.TrampolineTag):Connect(function(model)
	mats[model] = nil
end)
