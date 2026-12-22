-- SwellPlan: pure rules of the Swelling Crate, shared by SwellCrateService, UI/SwellCrate and the test.
-- Numbers live in Config.SwellCrate.
local Config = require(script.Parent.Config)

local S = Config.SwellCrate

local SwellPlan = {}

-- crate ids per stage on this island, nil = no swelling crate there
function SwellPlan.Ladder(zoneId: string): { string }?
	return S.Ladders[zoneId]
end

-- how long this stage lasts, nil = the last stage (MAX), it doesn't grow anymore
function SwellPlan.StageSeconds(stage: number, count: number): number?
	if stage >= count then
		return nil
	end
	return S.StageSeconds[math.min(stage, #S.StageSeconds)]
end

-- 0 (just spawned) .. 1 (MAX); frac = progress inside the current stage
function SwellPlan.Progress(stage: number, count: number, frac: number?): number
	if count <= 1 then
		return 1
	end
	return math.clamp((stage - 1 + math.clamp(frac or 0, 0, 1)) / (count - 1), 0, 1)
end

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

function SwellPlan.Size(progress: number): number
	return lerp(S.SizeMin, S.SizeMax, progress)
end

function SwellPlan.CarrySpeed(progress: number): number
	return lerp(S.CarrySpeedMax, S.CarrySpeedMin, progress)
end

function SwellPlan.HoldSeconds(progress: number): number
	return lerp(S.HoldMin, S.HoldMax, progress)
end

return SwellPlan
