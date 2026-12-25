-- Guard Goose numbers, shared by server and client.
return {
	Folder = "GuardGeese",
	Speed = 27, -- people walk 20
	ChaseSeconds = 9,
	GuardSeconds = 45,
	GuardRadius = 20,
	Leash = 45, -- a guarding goose doesn't run further than this from its post
	Look = 70, -- it loses sight of people further away
	BiteReach = 4.5,
	BiteEvery = 1.2,
	Bites = 4,
	Hop = 40, -- how high a bite makes you jump
	Shove = 16,
	Hits = 2, -- to get rid of it
	Tick = 0.05,
	Color = Color3.fromRGB(255, 150, 40),
}
