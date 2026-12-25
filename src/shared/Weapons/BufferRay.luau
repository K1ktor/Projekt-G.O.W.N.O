-- Buffering Ray numbers, shared by server and client.
return {
	Aim = 1.6, -- studs next to the aim line that still count, near...
	AimGrow = 0.035, -- ...plus this much per stud of distance
	RewindSeconds = 3,
	RewindCooldown = 12,
	RewindTime = 0.45, -- how long the trip back takes
	Sample = 0.25,
	MaxStep = 25, -- further apart than this between two samples = a teleport, no way back past it
	Color = Color3.fromRGB(120, 230, 255),
}
