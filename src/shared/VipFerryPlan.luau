--!strict
-- VipFerryPlan: timetable, flight path and deck of the flying yacht to the VIP island (Billionaire Bay).
-- Pure functions of the server time, shared by VipFerryService (who is on board, when it leaves) and
-- UI/VipFerry (draws the yacht). Nobody simulates the yacht: everyone computes the same position.
-- Numbers: Config.VipFerry.
local Plan = {}

export type Phase = "HubDock" | "Out" | "IslandDock" | "Back"

Plan.PierDepth = 34 -- studs the pier sticks out of the island edge
Plan.PierHalfWidth = 30
Plan.BoatGap = 11 -- pier end -> centre line of the yacht
local CURVE = 480 -- how far the flight path swings out to the side
local ORDER: { Phase } = { "HubDock", "Out", "IslandDock", "Back" }

-- standing places on the front deck, yacht space (-Z = bow, y = 0 = deck)
Plan.Spots = {} :: { Vector3 }
for _, z in { -14, -8, -2, -20 } do
	for _, x in { 0, -4.5, 4.5 } do
		table.insert(Plan.Spots, Vector3.new(x, 0, z))
	end
end

local function seconds(phase: Phase, times: any): number
	return if phase == "HubDock" then times.HubDock elseif phase == "IslandDock" then times.IslandDock else times.Fly
end

function Plan.CycleSeconds(times: any): number
	return times.HubDock + times.IslandDock + 2 * times.Fly
end

-- phase, 0..1 inside it, seconds left in it
function Plan.At(elapsed: number, times: any): (Phase, number, number)
	local t = elapsed % Plan.CycleSeconds(times)
	for _, phase in ORDER do
		local len = seconds(phase, times)
		if t < len then
			return phase, t / len, len - t
		end
		t -= len
	end
	return "HubDock", 0, times.HubDock
end

-- seconds until `phase` starts next (0 = it is that phase now)
function Plan.Until(phase: Phase, elapsed: number, times: any): number
	local now, _, left = Plan.At(elapsed, times)
	if now == phase then
		return 0
	end
	local i = table.find(ORDER, now) :: number
	local total = left
	while true do
		i = i % #ORDER + 1
		if ORDER[i] == phase then
			return total
		end
		total += seconds(ORDER[i], times)
	end
end

-- moored yacht: pier on its port side. `edge` = middle of the island edge, `out` = unit vector away from the island
function Plan.Dock(edge: Vector3, out: Vector3): CFrame
	local pos = edge + out * (Plan.PierDepth + Plan.BoatGap)
	return CFrame.lookAt(pos, pos + out:Cross(Vector3.new(0, 1, 0)) * -1)
end

-- cubic curve that leaves `a` and reaches `b` along the direction the yacht points there
local function fly(a: CFrame, b: CFrame, alpha: number): CFrame
	local t = alpha * alpha * (3 - 2 * alpha)
	local p0, p3 = a.Position, b.Position
	local p1, p2 = p0 + a.LookVector * CURVE, p3 - b.LookVector * CURVE
	local u = 1 - t
	local pos = p0 * (u * u * u) + p1 * (3 * u * u * t) + p2 * (3 * u * t * t) + p3 * (t * t * t)
	local dir = (p1 - p0) * (u * u) + (p2 - p1) * (2 * u * t) + (p3 - p2) * (t * t)
	-- level deck (only a gentle climb) and a small lean into the turn
	local flat = Vector3.new(dir.X, dir.Y * 0.35, dir.Z)
	return CFrame.lookAt(pos, pos + flat) * CFrame.Angles(0, 0, -math.rad(7) * math.sin(alpha * math.pi))
end

function Plan.BoatCFrame(hub: CFrame, island: CFrame, elapsed: number, times: any): CFrame
	local phase, alpha = Plan.At(elapsed, times)
	local cf = if phase == "HubDock" then hub elseif phase == "IslandDock" then island elseif phase == "Out" then fly(hub, island, alpha) else fly(island, hub, alpha)
	return cf + Vector3.new(0, math.sin(elapsed * 1.6) * 0.25, 0)
end

-- `height` = HumanoidRootPart centre above the feet
function Plan.RiderCFrame(boat: CFrame, spot: number, height: number): CFrame
	return boat * CFrame.new(Plan.Spots[spot] + Vector3.new(0, height, 0))
end

-- index of the VIP class for a Fame level + rebirths (last one whose requirements are met)
function Plan.TierFor(tiers: { any }, unlocked: (number) -> boolean, rebirths: number): number
	local best = 1
	for i, tier in tiers do
		if unlocked(tier.Level) and rebirths >= (tier.Rebirths or 0) then
			best = i
		end
	end
	return best
end

-- two significant digits, so the price tag is easy to read
function Plan.Fare(tier: any, income: number, incomeSeconds: number): number
	local fare = math.clamp(incomeSeconds * math.max(0, income), tier.Fare, tier.Fare * Config.VipFerry.FareMaxMult)
	local step = 10 ^ math.max(0, math.floor(math.log10(fare)) - 1)
	return math.floor(fare / step + 0.5) * step
end

return Plan
