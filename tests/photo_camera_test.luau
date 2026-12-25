-- Limits of the photo mode camera (src/client/UI/PhotoCamera). Run from the repo root: lune run tests/photo_camera_test
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local env: any = { Vector3 = roblox.Vector3, CFrame = roblox.CFrame }
local Cam = luau.load(fs.readFile("src/client/UI/PhotoCamera.luau"), { debugName = "PhotoCamera", environment = env, injectGlobals = true })()
local V = roblox.Vector3.new
local failed = 0
local function check(ok: any, what: string)
	if not ok then
		failed += 1
		print("FAIL " .. what)
	end
end
local function near(a: any, b: any): boolean
	return (a - b).Magnitude < 0.01
end
local function free(_, to)
	return to
end
local function anywhere()
	return true
end

local head = V(100, 5, -40)

-- opens with the view the player had
local look = V(0.6, -0.3, -0.7).Unit
local s = Cam.New(look, 12)
local cf = Cam.Solve(s, head, free, anywhere)
check(near(cf.LookVector, look), "same direction as before")
check(near(cf.Position, head - look * 12), "same distance as before")

-- whatever the player does, the camera stays close
local rng = 5
local function rand(): number
	rng = (rng * 1103515245 + 12345) % 2147483648
	return rng / 2147483648 * 2 - 1
end
local far, farFocus = 0, 0
for _ = 1, 5000 do
	Cam.Orbit(s, rand() * 2, rand() * 2)
	Cam.Zoom(s, 1 + rand() * 0.9)
	Cam.Move(s, rand() * 30, rand() * 30)
	local at, focus = Cam.Solve(s, head, free, anywhere)
	far, farFocus = math.max(far, (at.Position - head).Magnitude), math.max(farFocus, (focus - head).Magnitude)
end
check(far <= Cam.REACH + 0.01, "camera went " .. far .. " studs away")
check(farFocus <= Cam.MAX_PAN + 0.01, "focus went " .. farFocus .. " studs away")

-- a wall at X = 105, a foreign base at Z < -45
local function wall(from, to)
	if to.X <= 105 then
		return to
	end
	return from + (to - from) * ((105 - from.X) / (to.X - from.X))
end
local function outside(p)
	return p.Z >= -45
end
for _ = 1, 5000 do
	Cam.Orbit(s, rand() * 2, rand() * 2)
	Cam.Move(s, rand() * 30, rand() * 30)
	local at = Cam.Solve(s, head, wall, outside)
	if at.Position.X > 105.01 or not outside(at.Position) then
		check(false, "camera got through at " .. tostring(at.Position))
		break
	end
end

-- "face me" stands in front of the character and looks back
Cam.Face(s, V(0, 0, 1))
cf = Cam.Solve(s, head, free, anywhere)
check(cf.Position.Z > head.Z + 3 and cf.LookVector.Z < -0.9, "in front of the face")

print(if failed == 0 then "photo_camera_test: OK" else failed .. " checks failed")
process.exit(if failed == 0 then 0 else 1)
