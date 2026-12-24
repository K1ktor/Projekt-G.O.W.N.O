-- Light of the cutscenes (src/client/UI/SceneLight). Run from the repo root: lune run tests/scene_light_test
-- Checks: full light at once without lamps, sun shadows or sky light; overlapping scenes; the map's own light comes back,
-- also after a server moment.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local failed = 0
local function check(ok: any, what: string)
	if not ok then
		failed += 1
		print("FAIL " .. what)
	end
end

local C = roblox.Color3.fromRGB
local MAP = {
	Ambient = C(130, 130, 142),
	OutdoorAmbient = C(175, 176, 190),
	Brightness = 2,
	ClockTime = 14.5,
	GeographicLatitude = 41.733,
	GlobalShadows = true,
	EnvironmentDiffuseScale = 0.35,
	EnvironmentSpecularScale = 0.25,
	ExposureCompensation = 0,
}
local Lighting: any = table.clone(MAP)
Lighting.GetSunDirection = function(self) -- roughly like the engine
	local a, l = math.rad((self.ClockTime - 12) * 15), math.rad(self.GeographicLatitude)
	return roblox.Vector3.new(-math.sin(a), math.cos(a) * math.cos(l), math.cos(a) * math.sin(l))
end
local grade = { Saturation = 0.02, Contrast = 0 }
function Lighting:FindFirstChild(name)
	return if name == "MapColor" then grade else nil
end
local step: (() -> ())? = nil
local clock = 100
local env: any = table.clone(roblox :: any)
env.os = { clock = function() return clock end }
env.game = {
	GetService = function(_, name)
		return if name == "Lighting"
			then Lighting
			else {
				BindToRenderStep = function(_, _, _, fn)
					step = fn
				end,
				UnbindFromRenderStep = function()
					step = nil
				end,
			}
	end,
}
local Light = luau.load(fs.readFile("src/client/UI/SceneLight.luau"), { debugName = "SceneLight", environment = env, injectGlobals = true })()
local function isMap(what: string)
	for k, v in MAP do
		check(Lighting[k] == v, what .. ": " .. k .. " is not back")
	end
	check(grade.Saturation == 0.02 and grade.Contrast == 0, what .. ": map colours are not back")
	check(step == nil, what .. ": still running")
end
local function frame(dt: number)
	clock += dt
	if step then
		step()
	end
end

-- hammer room with a gacha inside
local ROOM, GACHA = C(200, 196, 208), C(205, 150, 180)
Light.Begin("Room")
Light.Set("Room", ROOM, 0.9, 0)
check(Lighting.Ambient == ROOM and Lighting.OutdoorAmbient == ROOM, "room is not lit before the first frame")
Light.FrontLight(true)
check(Lighting:GetSunDirection().Z < -0.4 and Lighting:GetSunDirection().Y > 0.5, "no key light on the stage")
check(not Lighting.GlobalShadows and Lighting.EnvironmentDiffuseScale == 0, "room still waits for shadows or the sky")
Light.Begin("Gacha")
Light.Set("Gacha", GACHA, 1.1, 0.3)
check(Lighting.Ambient.R > 0.7, "dark start of the gacha")
check(grade.Saturation == 0.15 and grade.Contrast == 0.04, "the map's colours leak into a scene")
Light.Set("Room", C(10, 10, 10), 0, 0)
frame(0.15)
check(Lighting.Ambient.R > 0.7, "the room under it changes the gacha")
frame(0.2)
check(Lighting.Ambient == GACHA, "gacha light not reached")
Lighting.Ambient = C(0, 0, 0) -- someone else's tween
frame(0.01)
check(Lighting.Ambient == GACHA, "somebody else can darken a scene")
Light.End("Gacha")
check(Light.IsActive() and Lighting.Ambient == C(10, 10, 10), "room light not back")
Light.End("Room")
Light.End("Room")
isMap("after a crate")

-- a crate opened while a server moment is still fading out
Light.KeepWorld(math.huge)
Lighting.Ambient, Lighting.ClockTime, Lighting.Brightness = C(62, 54, 82), 23.9, 0
Light.KeepWorld(0.9)
frame(0.2)
Light.Begin("Room")
Light.Set("Room", ROOM, 0.9, 0)
frame(1)
Light.End("Room")
isMap("after a server moment")

-- lamps light up to a second late in the game: only the short spark of a hammer hit may be one
local source = fs.readFile("src/client/UI/CrateOpening.luau")
local _, lamps = source:gsub('Instance%.new%("%a+Light"%)', "")
check(lamps == 1, "a lamp in the crate room")
check(source:find("lamp:Destroy()", 1, true), "the crate brings its own lamp")

if failed > 0 then
	error(failed .. " failed")
end
print("ok")
