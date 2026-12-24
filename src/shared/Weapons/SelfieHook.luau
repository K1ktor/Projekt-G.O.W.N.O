-- Selfie Hook numbers and shared maths (server = rules, client = prediction).
local Players = game:GetService("Players")

local T = {
	HookSpeed = 200, -- the flying phone
	BackSpeed = 280,
	MissCooldown = 2,
	TapTime = 0.22, -- a press shorter than this is a zip, longer is a swing
	AssistMouse = 2.2, -- the hook grabs people this close to its path
	AssistTouch = 4.5,

	ZipSpeed = 95,
	ZipStart = 45,
	ZipAccel = 420,
	ZipLift = 0.16, -- aims above the goal by this part of the distance left = the arc
	LedgeReach = 11, -- a hit this far under a ledge still puts you on top of it

	SwingSeconds = 4,
	SwingMinLength = 9,
	SwingReel = 9, -- studs/s the stick gets shorter
	SwingAccel = 60, -- steering with the movement keys
	SwingMax = 110,
	SwingPump = 45, -- free speed in the lower half of the arc...
	PumpBelow = 80, -- ...while slower than this
	AltMinSwing = 0.35,
	JumpUp = 38, -- jump out of a swing or a zip
	JumpGain = 1.12,
	MaxSpeed = 125,
	ChainSpeed = 8, -- added to both limits for every hook without landing
	ChainMax = 4,
	GlideSeconds = 4, -- after letting go momentum lasts until you land, at most this long

	YankSpeed = 95,
	YankGap = 4, -- where the victim lands in front of you
	ThiefDrag = 30, -- a thief is dragged at most this far
	YankRest = 4, -- the same person can't be moved again for this long
	Stagger = 0.35, -- on the floor after landing
	Damage = 10,
	LagCut = 0.1, -- the server's hit comes this much sooner, half of a usual ping

	LagSlack = 0.15, -- seconds of own movement the server forgives

	Color = Color3.fromRGB(90, 200, 255),
}

-- Solid scenery between two points. People, their loot and effects don't count.
function T.Cast(from: Vector3, to: Vector3): RaycastResult?
	local exclude: { Instance } = {}
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(exclude, p.Character)
		end
	end
	for _, name in { "CombatFX", "StolenLoot" } do
		local f = workspace:FindFirstChild(name)
		if f then
			table.insert(exclude, f)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	params.FilterDescendantsInstances = exclude
	return workspace:Raycast(from, to - from, params)
end

-- the hook holds on to the map, not to cars, barrels and other loose things
function T.IsAnchor(part: BasePart): boolean
	local vehicles = workspace:FindFirstChild("Vehicles")
	return part.Anchored and not (vehicles and part:IsDescendantOf(vehicles))
end

-- how far along the ray a point is, and how far beside it
function T.Beside(from: Vector3, dir: Vector3, point: Vector3): (number, number)
	local d = point - from
	local along = d:Dot(dir)
	return along, (d - dir * along).Magnitude
end

-- launch that carries a body from one point to another; also the flight time
function T.YankVelocity(from: Vector3, to: Vector3, gravity: number): (Vector3, number)
	local d = to - from
	local t = math.clamp(d.Magnitude / T.YankSpeed, 0.3, 0.65)
	return d / t + Vector3.new(0, gravity * t / 2, 0), t
end

return T
