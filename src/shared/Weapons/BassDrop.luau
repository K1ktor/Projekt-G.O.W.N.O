-- Bass Drop numbers + the maths used by both sides.
local T = {
	Folder = "BassSpeakers", -- workspace folder with one invisible Part per speaker; every client builds the model itself
	Size = Vector3.new(4.4, 2.8, 4.4), -- the part: 2 hits or a drop reach it, the top is where you bounce
	WindUp = 0.1, -- the arm goes back first
	Max = 2,
	Lifetime = 90,
	Health = 2, -- hits until it breaks
	HitDedupe = 0.25, -- pellets of one shot count once

	DropDelay = 0.45,
	DropCooldown = 8, -- also how long the speakers stay tired
	DropRadius = 14,
	LaunchUp = 100, -- next to the speaker ...
	LaunchUpEdge = 70, -- ... and at the edge
	LaunchOut = 24, -- mostly up: they come down where you can reach them
	Double = 1.25, -- caught between two speakers
	VictimPause = 2, -- one victim, all bass drops of the server
	Tumble = 0.7, -- seconds the victim somersaults (their client); they can be hit all the time
	RocketUp = 108,
	RocketOut = 30,

	TopRadius = 2.9, -- landing zone, a bit bigger than the cabinet
	SideRadius = 2.1,
	Bounce = 78,
	OwnerBounce = 92,
	JumpBonus = 10, -- jump held
	ChainBonus = 4, -- per bounce in a row
	ChainMax = 4,
	Hop = 46, -- walking into it: hops you onto it
	LowBounce = 58, -- carrying loot, or next to a foreign base / locked zone (attribute Low)
	LowRange = 25, -- how near counts as next to
	IdlePush = 18, -- slides people who do not move off a stranger's speaker

	Beat = 0.5, -- all speakers pulse together
	Color = Color3.fromRGB(150, 80, 255),
	Danger = Color3.fromRGB(255, 50, 80),
}

-- Where a throw lands: on flat ground at most `range` away, never behind a wall. cast(from, delta) -> RaycastResult?
function T.FindSpot(rootPos: Vector3, headPos: Vector3, target: Vector3, range: number, cast: (Vector3, Vector3) -> any): any?
	local flat = Vector3.new(target.X - rootPos.X, 0, target.Z - rootPos.Z)
	if flat.Magnitude > range then
		flat = flat.Unit * range
	end
	local spot = Vector3.new(rootPos.X + flat.X, math.clamp(target.Y, rootPos.Y - 8, rootPos.Y + 6), rootPos.Z + flat.Z)
	local wall = cast(headPos, spot - headPos)
	local above = spot
	if wall then
		above = wall.Position + wall.Normal * 0.1
		if wall.Normal.Y < 0.5 then -- room for the cabinet, but not through a wall behind you
			local back = cast(above, wall.Normal * T.Size.X / 2)
			above = if back then (above + back.Position) / 2 else above + wall.Normal * T.Size.X / 2
		end
	end
	local ground = cast(above + Vector3.new(0, 0.5, 0), Vector3.new(0, -14, 0))
	return if ground and ground.Normal.Y >= 0.8 and ground.Instance.Anchored then ground else nil
end

-- standing on the spot, the face towards the thrower
function T.Origin(root: CFrame, spot: Vector3): CFrame
	local look = Vector3.new(root.Position.X - spot.X, 0, root.Position.Z - spot.Z)
	if look.Magnitude < 0.5 then
		look = -Vector3.new(root.LookVector.X, 0, root.LookVector.Z)
	end
	return CFrame.lookAt(spot, spot + look)
end

function T.FlightTime(distance: number): number
	return T.WindUp + 0.24 + math.clamp(distance, 0, 20) * 0.012
end

-- velocity for somebody hit by the drop of a speaker at `center`
function T.LaunchVelocity(center: Vector3, pos: Vector3, speakers: number): Vector3
	local d = Vector3.new(pos.X - center.X, 0, pos.Z - center.Z)
	local near = 1 - math.clamp(d.Magnitude / T.DropRadius, 0, 1)
	local up = T.LaunchUpEdge + (T.LaunchUp - T.LaunchUpEdge) * near
	local out = if d.Magnitude > 0.3 then d.Unit * T.LaunchOut * math.min(1, d.Magnitude / 3) else Vector3.zero
	return out + Vector3.new(0, up * (if speakers > 1 then T.Double else 1), 0)
end

-- upward speed of a bounce. chain = bounces in a row before this one
function T.BounceSpeed(owner: boolean, jumpHeld: boolean, chain: number, low: boolean): number
	if low then
		return T.LowBounce
	end
	return (if owner then T.OwnerBounce else T.Bounce) + (if jumpHeld then T.JumpBonus else 0) + math.min(chain, T.ChainMax) * T.ChainBonus
end

function T.OwnerColor(userId: number): Color3
	return Color3.fromHSV((userId * 0.618034) % 1, 0.8, 1)
end

return T
