-- Piano Delivery numbers, shared by server and client.
return {
	Fall = 1.5, -- seconds from the order to the impact
	Height = 130,
	Radius = 8, -- flattened
	Gust = 15, -- only blown away
	Roof = 45, -- something solid this far above the head saves you
	Items = { "piano", "fridge", "duck", "bathtub" },
	Prices = { "FREE SHIPPING!", "SPECIAL DELIVERY!", "5 STARS!", "SIGN HERE!" },
	Color = Color3.fromRGB(255, 90, 60),
}
