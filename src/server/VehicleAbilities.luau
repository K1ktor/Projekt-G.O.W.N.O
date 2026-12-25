-- VehicleAbilities: the car abilities that act on the world around the car (Config.VehicleAbilities[...].Kind).
-- Boosts, jumps and gliding are physics and live in Shared/VehicleDrive. VehicleService checks the driver and the
-- cooldown, then calls Abilities[Kind](car). car = {
--   Player, Model, Chassis: BasePart, WheelR: number, Length: number, Ability: the config entry,
--   Call: (service, fn, ...) -> any, Notify: (player, text) -> (),
--   Alive: () -> boolean      -- the car still exists and this player still drives it
--   CarOf: (player) -> { Model, TwoWheel }?   -- the car another player is driving right now
-- }
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local Abilities = {}

local SLIP_AGAIN = 2.5 -- s before the same player can slip on the same puddle again
local PUDDLE_TICK = 0.15
local BEAM_TICK = 0.4
local HEIGHT = 25 -- studs: abilities do not reach other levels (bridges, islands above)

local function fxPart(shape: Enum.PartType, size: Vector3, cf: CFrame, color: Color3, transparency: number): Part
	local p = Instance.new("Part")
	p.Shape = shape
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = Enum.Material.Neon
	p.Transparency = transparency
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Parent = workspace
	return p
end

local FLAT = CFrame.Angles(0, 0, math.rad(90)) -- a cylinder lying like a coin

local function rootOf(player: Player): BasePart?
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return nil
	end
	return char:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function near(pos: Vector3, center: Vector3, radius: number, height: number): boolean
	local d = pos - center
	return math.abs(d.Y) < height and Vector3.new(d.X, 0, d.Z).Magnitude < radius
end

-- a puddle behind the car: people on foot fall over, cars spin
function Abilities.Flush(car: any)
	local ab = car.Ability
	local behind = (car.Chassis.CFrame * CFrame.new(0, 0, car.Length / 2 + 4)).Position
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = { car.Model }
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(ignore, p.Character)
		end
	end
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true
	local hit = workspace:Raycast(behind + Vector3.new(0, 3, 0), Vector3.new(0, -20, 0), params)
	if not hit then
		return -- over an edge
	end
	local center = hit.Position
	local puddle = fxPart(Enum.PartType.Cylinder, Vector3.new(0.12, 1, 1), CFrame.new(center + Vector3.new(0, 0.12, 0)) * FLAT, Color3.fromRGB(80, 190, 255), 0.35)
	puddle.Name = "FlushPuddle"
	puddle.Material = Enum.Material.Glass
	TweenService:Create(puddle, TweenInfo.new(0.3, Enum.EasingStyle.Back), { Size = Vector3.new(0.12, ab.Radius * 2, ab.Radius * 2) }):Play()
	Debris:AddItem(puddle, ab.Seconds + 1)
	task.spawn(function()
		local untilAt = os.clock() + ab.Seconds
		local slipped: { [Player]: number } = {}
		while os.clock() < untilAt and puddle.Parent do
			for _, p in Players:GetPlayers() do
				local root = rootOf(p)
				local now = os.clock()
				if p == car.Player or not root or now < (slipped[p] or 0) or not near(root.Position, center, ab.Radius, 8) then
					continue
				end
				local other = car.CarOf(p)
				if other and not other.TwoWheel then
					if car.Call("CoopService", "AreCrew", car.Player, p) ~= true and car.Call("PlotService", "IsHome", p, root.Position) ~= true then
						slipped[p] = now + SLIP_AGAIN
						other.Model:SetAttribute("SlipUntil", workspace:GetServerTimeNow() + ab.SpinSeconds)
						car.Notify(p, "🚽 You slipped on toilet water!")
					end
				else
					slipped[p] = now + SLIP_AGAIN
					car.Call("CombatService", "Knock", p, car.Player, ab.Damage)
				end
			end
			task.wait(PUDDLE_TICK)
		end
		TweenService:Create(puddle, TweenInfo.new(0.5), { Transparency = 1 }):Play()
	end)
end

-- a shock wave: everyone on foot around the car is knocked over
function Abilities.Quack(car: any)
	local ab = car.Ability
	local center = car.Chassis.Position
	for i = 0, 2 do
		local ring = fxPart(Enum.PartType.Cylinder, Vector3.new(0.4, 2, 2), CFrame.new(center + Vector3.new(0, i * 1.6 - car.WheelR + 0.6, 0)) * FLAT, Color3.fromRGB(255, 225, 70), 0.45 + i * 0.12)
		local d = ab.Radius * 2 * (1 - i * 0.15)
		TweenService:Create(ring, TweenInfo.new(0.45 + i * 0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = Vector3.new(0.4, d, d), Transparency = 1 }):Play()
		Debris:AddItem(ring, 0.8)
	end
	for _, p in Players:GetPlayers() do
		local root = rootOf(p)
		if p ~= car.Player and root and not car.CarOf(p) and near(root.Position, center, ab.Radius, HEIGHT) then
			car.Call("CombatService", "Knock", p, car.Player, ab.Damage)
		end
	end
end

-- pulls free map crates around the car into its trunk, the nearest first
function Abilities.Beam(car: any)
	local ab = car.Ability
	task.spawn(function()
		local untilAt = os.clock() + ab.Duration
		while os.clock() < untilAt and car.Alive() do
			local free = car.Call("VehicleService", "GetCrateCapacity", car.Player) - #car.Call("VehicleService", "GetCrateTrunk", car.Player)
			if free <= 0 then
				car.Notify(car.Player, "📦 Trunk FULL! Deliver crates to your Base Drop-Off!")
				return
			end
			local from = car.Chassis.Position
			local best, bestDist = nil, math.huge
			for _, c in car.Call("CrateService", "ListMapCrates") or {} do
				local dist = (c.Position - from).Magnitude
				if dist < bestDist and near(c.Position, from, ab.Radius, HEIGHT) then
					best, bestDist = c, dist
				end
			end
			if best and car.Call("CrateService", "PullMapCrate", car.Player, best.Model) == true then
				local ray = fxPart(Enum.PartType.Cylinder, Vector3.new(bestDist, 1.6, 1.6), CFrame.lookAt((from + best.Position) / 2, best.Position + Vector3.new(0, 0.01, 0)) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(90, 255, 140), 0.35)
				TweenService:Create(ray, TweenInfo.new(0.35), { Size = Vector3.new(bestDist, 0.1, 0.1), Transparency = 1 }):Play()
				Debris:AddItem(ray, 0.5)
			end
			task.wait(BEAM_TICK)
		end
	end)
end

return Abilities
