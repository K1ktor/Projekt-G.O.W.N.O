--!nonstrict
-- Spins the Crown Clash crown while it floats over its stand (server: CrownService). Local, so it is smooth.
local RunService = game:GetService("RunService")

local map = workspace:WaitForChild("Map")
RunService.Heartbeat:Connect(function()
	if (workspace:GetAttribute("CrownEndsAt") or 0) == 0 then
		return
	end
	local folder = map:FindFirstChild("CrownClash")
	local arena = folder and folder:FindFirstChild("CrownArena")
	local spot = arena and arena:FindFirstChild("CrownSpot")
	local crown = spot and spot:FindFirstChild("Crown")
	if crown and crown.PrimaryPart then
		local t = os.clock()
		crown:PivotTo(spot.CFrame * CFrame.new(0, math.sin(t * 2) * 0.5, 0) * CFrame.Angles(0, t * 1.5, 0))
	end
end)
