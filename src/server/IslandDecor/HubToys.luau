-- HubToys: models of the toy corner on the hub (south edge). Same rules as HubProps: front = local -Z, ground = y 0.
-- Numbers and positions: Shared/HubToysPlan. HubToyService and HubToys.client make them work.
local Kit = require(script.Parent.DecorKit)
local Plan = require(game:GetService("ReplicatedStorage").Shared.HubToysPlan)

local T = {}

local PINK, CYAN, PURPLE, YELLOW, MINT, ORANGE = "#FF5AA8", "#37D6FF", "#A964FF", "#FFD23F", "#4FE3A1", "#FF9A3C"
local WHITE, DARK, STEEL, GOLD, GREEN = "#F6F6FB", "#23263A", "#8D95A8", "#FFC83C", "#7BC950"

-- a real Seat under the visible cushion; sitting works by touching it
local function seat(b: any, name: string, x: number, y: number, z: number, size: Vector3, hex: string): Seat
	local s = Instance.new("Seat")
	s.Name = name
	s.Anchored = true
	s.TopSurface = Enum.SurfaceType.Smooth
	s.BottomSurface = Enum.SurfaceType.Smooth
	s.Size = size
	s.CFrame = b.CF * CFrame.new(x, y, z)
	s.Color = Color3.fromHex(hex)
	s.Material = Enum.Material.SmoothPlastic
	s.CastShadow = false
	s.Parent = b.Model
	Kit.PartCount += 1
	return s
end

function T.Trampoline(t: any): (CFrame) -> any
	return function(cf)
		local b = Kit.new("ToyTrampoline", cf, true)
		local r = t.Radius
		b:C(0, 0.2, 0, 0.5, r * 2 + 3.4, YELLOW).CastShadow = false -- step all around
		b:C(0, 0.4, 0, 0.8, r * 2 + 1.2, PINK).CastShadow = false
		local mat = b:C(0, Plan.MatTop - 0.25, 0, 0.5, r * 2, DARK, "Fabric")
		mat.Name = "Mat"
		mat.CastShadow = false
		local ring = b:C(0, Plan.MatTop - 0.22, 0, 0.5, r * 0.9, CYAN, "Neon")
		ring.Name = "Ring"
		for i = 0, 7 do -- springy studs on the rim
			local a = i * math.pi / 4
			b:S(math.cos(a) * (r + 1.1), 0.6, math.sin(a) * (r + 1.1), 1, if i % 2 == 0 then WHITE else CYAN)
		end
		b.Model:SetAttribute("Radius", r)
		b.Model:SetAttribute("Power", t.Power)
		return b
	end
end

function T.BallNest(cf: CFrame): any
	local b = Kit.new("ToyBallNest", cf, true)
	b:C(0, 0.05, 0, 0.3, 13, YELLOW).CastShadow = false
	b:C(0, 0.1, 0, 0.3, 10, WHITE).CastShadow = false
	b:B(8.5, 1.5, 1, 0.4, 3, 0.4, STEEL) -- next to the ball, not behind it
	b:T(8.5, 3.8, 1, 5, 2, "PUSH ME!", WHITE, PURPLE)
	return b
end

-- golden toilet with a crown: three, two, one, flush
function T.Throne(cf: CFrame): any
	local b = Kit.new("ToyThrone", cf, true)
	b:C(0, 0.15, 0, 0.4, 9, PURPLE).CastShadow = false
	b:C(0, 0.9, 0, 1.4, 2.4, GOLD)
	b:C(0, 1.9, 0, 0.9, 3.8, GOLD)
	seat(b, "Seat", 0, 2.45, 0, Vector3.new(3, 0.4, 3), WHITE)
	b:B(0, 3.4, 2.3, 3.8, 3.8, 1.4, GOLD)
	b:B(0, 5.45, 2.3, 4.2, 0.4, 1.8, WHITE)
	b:B(1.3, 4.4, 1.5, 0.9, 0.3, 0.3, STEEL, "Metal") -- the lever
	for i = -1, 1 do -- crown
		b:B(i * 1.3, 6.2, 2.3, 0.7, 1.2, 0.6, GOLD, "Neon", { 0, 0, 45 })
		b:S(i * 1.3, 7.1, 2.3, 0.6, if i == 0 then PINK else CYAN, "Neon")
	end
	b:T(0, 3.4, 3.2, 3.4, 1.6, "DO NOT SIT", WHITE, "#F2495C")
	b:T(0, 9.2, 2.3, 7, 2, "DO NOT SIT", WHITE, "#F2495C")
	b:B(0, 7.4, 2.7, 0.3, 2.6, 0.3, STEEL)
	return b
end

-- office chair on a motor: the top (everything welded to Seat) spins on the fixed foot
function T.Chair(cf: CFrame): any
	local b = Kit.new("ToyChair", cf, true)
	b:C(0, 0.15, 0, 0.4, 10, CYAN).CastShadow = false
	b:B(0, 0.6, 0, 5, 0.5, 0.8, DARK)
	b:B(0, 0.6, 0, 0.8, 0.5, 5, DARK)
	local foot = b:C(0, 1.3, 0, 1.4, 0.8, STEEL, "Metal")
	foot.Name = "Foot"
	local s = seat(b, "Seat", 0, 2.5, 0, Vector3.new(3, 0.6, 3), PINK)
	local top = {
		b:B(0, 4.6, 1.7, 3, 4, 0.6, PINK),
		b:B(0, 6.9, 1.7, 2, 1, 0.7, WHITE),
		b:B(-1.8, 3.6, 0.2, 0.5, 0.4, 2.4, DARK),
		b:B(1.8, 3.6, 0.2, 0.5, 0.4, 2.4, DARK),
		b:B(-1.8, 3, 0.8, 0.4, 1, 0.4, DARK),
		b:B(1.8, 3, 0.8, 0.4, 1, 0.4, DARK),
	}
	for _, p in top do
		p.CanCollide = false
		p.CanQuery = false
		p.Massless = true
		local w = Instance.new("WeldConstraint")
		w.Part0 = s
		w.Part1 = p
		w.Parent = p
		p.Anchored = false
	end
	s.Anchored = false
	local up = CFrame.Angles(0, 0, math.pi / 2) -- a hinge turns around the X axis of its attachments
	local a0 = Instance.new("Attachment")
	a0.Name = "Axle"
	a0.CFrame = foot.CFrame:ToObjectSpace(cf * CFrame.new(0, 2.5, 0) * up)
	a0.Parent = foot
	local a1 = Instance.new("Attachment")
	a1.Name = "Axle"
	a1.CFrame = up
	a1.Parent = s
	local h = Instance.new("HingeConstraint")
	h.Name = "Motor"
	h.Attachment0 = a0
	h.Attachment1 = a1
	h.ActuatorType = Enum.ActuatorType.Motor
	h.AngularVelocity = 0
	h.MotorMaxTorque = 1e6
	h.MotorMaxAcceleration = 12
	h.Parent = s
	-- the sign stands behind, out of the way of the spinning top
	b:B(0, 3.4, 5.4, 0.5, 6.8, 0.5, STEEL)
	b:T(0, 7.6, 5.4, 7, 2, "DIZZY CHAIR", WHITE, "#1E8FC4")
	b.Model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	return b
end

-- two whoopee cushions on one couch; whoever sits down second launches the first
function T.Couch(cf: CFrame): any
	local b = Kit.new("ToyCouch", cf, true)
	b:B(0, 0.9, 0.2, 8.4, 1.4, 3.6, GREEN)
	b:B(0, 2.9, 2.1, 9.6, 4.4, 1.4, GREEN)
	b:B(-4.5, 1.6, 0.2, 1.4, 2.8, 3.6, MINT)
	b:B(4.5, 1.6, 0.2, 1.4, 2.8, 3.6, MINT)
	seat(b, "SeatL", -1.9, 1.85, -0.2, Vector3.new(3, 0.5, 2.8), PINK)
	seat(b, "SeatR", 1.9, 1.85, -0.2, Vector3.new(3, 0.5, 2.8), ORANGE)
	b:T(0, 6.2, 2.1, 8, 2, "COMFY COUCH", WHITE, "#3E8F4C")
	return b
end

function T.Sign(cf: CFrame): any
	local b = Kit.new("ToySign", cf, true)
	b:B(-6, 4, 0, 0.8, 8, 0.8, STEEL)
	b:B(6, 4, 0, 0.8, 8, 0.8, STEEL)
	b:T(0, 9.4, 0, 15, 4, "TOY CORNER", DARK, YELLOW)
	b:B(0, 11.6, 0, 15.6, 0.4, 0.8, PINK, "Neon")
	b:B(0, 7.2, 0, 15.6, 0.4, 0.8, CYAN, "Neon")
	return b
end

-- the ball itself is not part of the map: HubToyService builds it unanchored. cf = middle of the ball
function T.Ball(cf: CFrame): Model
	local d = Plan.Ball.Diameter
	local m = Instance.new("Model")
	m.Name = "GiantBall"
	local function part(name: string, shape: Enum.PartType, size: Vector3, rel: CFrame, hex: string): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Shape = shape
		p.Size = size
		p.CFrame = cf * rel
		p.Color = Color3.fromHex(hex)
		p.Material = Enum.Material.SmoothPlastic
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.CanQuery = false -- wheel rays of the cars and spawn checks must not see it as ground
		p.CanTouch = false
		p.Parent = m
		return p
	end
	local ball = part("Ball", Enum.PartType.Ball, Vector3.new(d, d, d), CFrame.new(), WHITE)
	ball.CustomPhysicalProperties = PhysicalProperties.new(0.03, 0.6, 0.75, 1, 3) -- as light as a player, bouncy
	ball.Anchored = true
	m.PrimaryPart = ball
	local function stick(p: Part)
		p.CanCollide = false
		p.CastShadow = false
		p.Massless = true
		local w = Instance.new("WeldConstraint")
		w.Part0 = ball
		w.Part1 = p
		w.Parent = p
	end
	for i, hex in { PINK, CYAN, YELLOW } do -- beach ball bands: thin discs that stick out a little
		stick(part("Band", Enum.PartType.Cylinder, Vector3.new(1.4, d + 0.12, d + 0.12), CFrame.Angles(0, (i - 1) * math.pi / 3, 0), hex))
	end
	for _, sx in { -1, 1 } do -- a face, so you see it roll
		local eye = CFrame.Angles(math.rad(14), math.rad(sx * 17 + 30), 0) * CFrame.new(0, 0, -d / 2 + 0.6)
		stick(part("Eye", Enum.PartType.Ball, Vector3.new(1.9, 1.9, 1.9), eye, DARK))
	end
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	return m
end

-- called by HubDecor, before the small random props
function T.Place(pl: any)
	local function put(make: (CFrame) -> any, x: number, z: number, r: number)
		pl:Put(make, x, z, 180, r)
	end
	for _, t in Plan.Trampolines do
		put(T.Trampoline(t), t.X, t.Z, t.Radius + 2)
	end
	put(T.BallNest, Plan.Ball.Home.X, Plan.Ball.Home.Z, 7)
	put(T.Throne, Plan.Throne.X, Plan.Throne.Z, 5)
	put(T.Chair, Plan.Chair.X, Plan.Chair.Z, 6)
	put(T.Couch, Plan.Couch.X, Plan.Couch.Z, 5)
	put(T.Sign, Plan.Sign.X, Plan.Sign.Z, 4)
end

return T
