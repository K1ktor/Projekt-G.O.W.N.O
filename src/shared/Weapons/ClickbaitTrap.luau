-- Clickbait Trap numbers, shared by server and client.
return {
	MaxPlaced = 3,
	Lifetime = 120,
	ArmSeconds = 1,
	Reach = 2.8, -- how close to the middle counts as stepping on it
	Seconds = 5, -- stuck when no ad gets closed
	ThiefSeconds = 2.5,
	Ads = 4, -- close them all to get out
	ThiefAds = 3,
	AdInterval = 0.06, -- fastest closing that counts; the client sends them further apart
	Color = Color3.fromRGB(255, 60, 60),
}
