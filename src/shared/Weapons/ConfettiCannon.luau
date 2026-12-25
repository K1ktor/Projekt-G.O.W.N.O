-- Confetti Cannon numbers, shared by server and client.
return {
	Pellets = 8,
	Spread = 9, -- degrees, half the cone
	KnockAt = 5, -- pellets that knock somebody over, fewer only push
	Push = 13, -- per pellet
	Fling = 80,
	AirKick = 42, -- the recoil pushes you back while you are in the air
	JumpUp = 78,
	JumpForward = 28,
	JumpCooldown = 5,
	JumpRadius = 9, -- people around your feet get blown away
	HatSeconds = 6,
	Color = Color3.fromRGB(255, 200, 40),
}
