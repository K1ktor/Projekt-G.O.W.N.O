-- Duet Swap numbers, shared by server (rules) and client (prediction).
local T = {
	FrameSpeed = 75, -- studs/s: slow enough to sidestep
	HitRadius = 3, -- frame centre to the middle of the body
	VoidDepth = 150, -- no floor this far below you = no swap
	DizzySeconds = 8, -- after a swap nobody can swap that victim again
	AirHeight = 10, -- "AIR DUET!" when the shooter's feet are this high
	LongRange = 70, -- "LONG DUET!"
	TrickRefund = 5, -- seconds of cooldown back for these two
	SeeDistance = 450, -- effects further from the camera are skipped
	HoloSeconds = 5,
	HoloCooldown = 12,
	HoloReach = 250, -- how far away the way back still works
	ClapHinge = Vector3.new(-1.08, 3.45, -1.4), -- of the held model, for the snap animation
	ClapAngle = 24,
	Teal = Color3.fromRGB(60, 230, 200),
	Pink = Color3.fromRGB(255, 70, 160),
	Blue = Color3.fromRGB(90, 200, 255),
}

-- distance to the ground below, nil over the void
function T.Floor(position: Vector3, char: Model): number?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char }
	params.RespectCanCollide = true
	local hit = workspace:Raycast(position, Vector3.new(0, -T.VoidDepth, 0), params)
	return hit and hit.Distance
end

return T
