-- Cancel Cannon numbers, shared by server and client.
local T = {
	MinCharge = 0.5, -- let go earlier = nothing happens
	FullCharge = 1.8,
	MaxHold = 4, -- fires by itself
	Lock = 0.35, -- the line shows where it will hit, then it hits
	MinRadius = 2.5,
	MaxRadius = 6,
	Out = 95,
	Up = 42,
	Color = Color3.fromRGB(190, 40, 255),
}

-- 0..1, how full after this many seconds
function T.Level(seconds: number): number
	return math.clamp((seconds - T.MinCharge) / (T.FullCharge - T.MinCharge), 0, 1)
end
function T.Radius(level: number): number
	return T.MinRadius + (T.MaxRadius - T.MinRadius) * level
end

return T
