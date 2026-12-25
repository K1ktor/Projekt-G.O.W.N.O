-- Rules of the detail culler: big parts always stay, small ones go only when they are a few pixels big, no flicker.
-- Run from the repo root: lune run tests/detail_culler_test
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local Vector3 = require("@lune/roblox").Vector3

local failed = false
local function check(ok: any, msg: string)
	print((if ok then "ok   " else "FAIL ") .. msg)
	failed = failed or not ok
end
local Plan = luau.load(luau.compile(fs.readFile("src/shared/DetailPlan.luau")), { debugName = "DetailPlan" })()

check(Plan.ClassOf(Vector3.new(8, 0.2, 0.2)) == nil, "a long rail is never hidden")
check(Plan.ClassOf(Vector3.new(20, 20, 20)) == nil, "a wall is never hidden")
check(Plan.ClassOf(Vector3.new(0.8, 0.1, 6)) < Plan.ClassOf(Vector3.new(4, 4, 6)), "a flat lane dash goes before a box")

-- the height in pixels at the moment of hiding, Roblox camera (70 deg) on a 800 px high screen
local function pixels(size: number, dist: number): number
	return size / dist * 400 / math.tan(math.rad(35))
end
for name, most in { High = 3, Normal = 5, Low = 7 } do
	local worst = 0
	for size = 0.1, 7.9, 0.1 do
		local class = Plan.ClassOf(Vector3.new(size, size, size))
		if class then
			local limit = Plan.Distance(class, Plan.K[name])
			-- the nearest part of a cell that has just been hidden
			worst = math.max(worst, pixels(size, limit * Plan.LEAVE))
		end
	end
	print(string.format("%s: at most %.1f px", name, worst))
	check(worst <= most, name .. ": only tiny things disappear")
end

local limit = Plan.Distance(4, Plan.K.Normal)
local far = limit * Plan.LEAVE + Plan.HALF + 1
check(Plan.Hide(false, far, limit), "far cell is hidden")
check(Plan.Hide(true, far - 10, limit), "a step back and forth doesn't switch it")
check(not Plan.Hide(true, limit + Plan.HALF - 1, limit), "and it comes back when close")
check(not Plan.Hide(false, Plan.HALF + Plan.NEAR, Plan.Distance(1, Plan.K.Low)), "nothing within " .. Plan.NEAR .. " studs is ever hidden")
process.exit(if failed then 1 else 0)
