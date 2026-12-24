-- SceneLight: light for the cutscenes that play far away from the map (hammer room, gacha).
--
-- Roblox computes lamps, sun shadows and the sky's share of the light in a grid around the camera, and fills that grid
-- over many frames. After a jump of thousands of studs, or while the camera races through a scene, everything it has
-- not reached yet is dark. Only Lighting.Ambient is the same everywhere at once. So while a scene runs the ambient
-- light and an unshadowed sun carry the picture, never lamps (on low graphics they lag by a second): Ambient = OutdoorAmbient (indoors and outdoors look alike),
-- no shadows, no light from the sky picture. The map's colour grading (Lighting.MapColor) is swapped for GRADE too, so
-- tuning the look of the map does not change the scenes.
--
-- Begin(key) / Set(key, ambient, sun, time) / End(key). Scenes can overlap (the gacha runs inside the hammer room):
-- the one that began last decides, and the world gets its own light back after the last End.
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")

local SceneLight = {}

type Level = { Key: string, Ambient: Color3, Sun: number, From: { Ambient: Color3, Sun: number }, T0: number, Time: number }

local STEP = "SceneLightStep"
local PROPS = {
	"Ambient",
	"OutdoorAmbient",
	"Brightness",
	"ClockTime",
	"GeographicLatitude",
	"GlobalShadows",
	"EnvironmentDiffuseScale",
	"EnvironmentSpecularScale",
	"ExposureCompensation",
}

-- colour grading the scenes were tuned with
local GRADE = { Saturation = 0.15, Contrast = 0.04 }

-- Unlike lamps the sun is instant too (without shadows). FrontLight turns it into the key light of a stage: from above,
-- a little from the left, from behind the camera (scenes look along +Z).
local KEY = Vector3.new(0.3, 0.72, -0.62).Unit
local keySun: { Clock: number, Latitude: number }? = nil
local front = false

local function findKeySun(): { Clock: number, Latitude: number }
	local best, bestDot = { Clock = 14.5, Latitude = 41.733 }, -1
	for latitude = -75, 75, 15 do
		for clock = 8, 16 do
			Lighting.GeographicLatitude = latitude
			Lighting.ClockTime = clock
			local dot = Lighting:GetSunDirection():Dot(KEY)
			if dot > bestDot then
				best, bestDot = { Clock = clock, Latitude = latitude }, dot
			end
		end
	end
	return best
end

local stack: { Level } = {}
local mapGrade: { [string]: number }? = nil -- the map's own grading while a scene runs
local world: { [string]: any }? = nil -- the map's own light
local worldUntil = 0 -- until then `world` counts, whatever Lighting shows

local function readWorld()
	local w = {}
	for _, k in PROPS do
		w[k] = (Lighting :: any)[k]
	end
	world = w
end

local function setGrade(scene: boolean)
	local cc: any = Lighting:FindFirstChild("MapColor")
	if not cc then
		return
	end
	if scene then
		local own = {}
		for k, v in GRADE do
			own[k] = cc[k]
			cc[k] = v
		end
		mapGrade = own
	elseif mapGrade then
		for k, v in mapGrade do
			cc[k] = v
		end
		mapGrade = nil
	end
end

local function current(l: Level): (Color3, number)
	local u = if l.Time <= 0 then 1 else math.clamp((os.clock() - l.T0) / l.Time, 0, 1)
	return l.From.Ambient:Lerp(l.Ambient, u), l.From.Sun + (l.Sun - l.From.Sun) * u
end

-- every frame, because a tween of somebody else (server moment, sandstorm) may still be running
local function apply()
	local top = stack[#stack]
	if not top then
		return
	end
	local ambient, sun = current(top)
	Lighting.Ambient = ambient
	Lighting.OutdoorAmbient = ambient
	Lighting.Brightness = sun
	local key = front and keySun
	Lighting.ClockTime = if key then key.Clock else 14.5
	Lighting.GeographicLatitude = if key then key.Latitude else (world :: any).GeographicLatitude
	Lighting.GlobalShadows = false
	Lighting.EnvironmentDiffuseScale = 0
	Lighting.EnvironmentSpecularScale = 0
	Lighting.ExposureCompensation = 0
end

local function find(key: string): (Level?, number)
	for i, l in stack do
		if l.Key == key then
			return l, i
		end
	end
	return nil, 0
end

-- For effects that change the map's light themselves: call it right before the change with math.huge, and with the
-- length of the way back when they undo it. A scene that starts meanwhile then still knows the real light.
function SceneLight.KeepWorld(seconds: number)
	if #stack == 0 and os.clock() >= worldUntil then
		readWorld()
	end
	worldUntil = os.clock() + seconds
end

-- The map's light is on its way back from such an effect.
function SceneLight.WorldBusy(): boolean
	return os.clock() < worldUntil
end

function SceneLight.IsActive(): boolean
	return #stack > 0
end

-- Starts with the light that is on now; call Set right after it.
function SceneLight.Begin(key: string)
	if find(key) then
		return
	end
	if #stack == 0 then
		if os.clock() >= worldUntil then
			readWorld()
		end
		setGrade(true)
		RunService:BindToRenderStep(STEP, Enum.RenderPriority.Last.Value, apply)
	end
	local ambient, sun = Lighting.Ambient, Lighting.Brightness
	table.insert(stack, { Key = key, Ambient = ambient, Sun = sun, From = { Ambient = ambient, Sun = sun }, T0 = 0, Time = 0 })
end

function SceneLight.Set(key: string, ambient: Color3, sun: number, time: number?)
	local l = find(key)
	if not l then
		return
	end
	local a, s = current(l)
	l.From = { Ambient = a, Sun = s }
	l.Ambient, l.Sun, l.T0, l.Time = ambient, sun, os.clock(), time or 0
	apply()
end

-- on = the sun shines on the stage from behind the camera; off = where it stands on the map. Off again after the last End.
function SceneLight.FrontLight(on: boolean)
	if #stack == 0 or front == on then
		return
	end
	if on and not keySun then
		keySun = findKeySun()
	end
	front = on
	apply()
end

function SceneLight.End(key: string)
	local l, i = find(key)
	if not l then
		return
	end
	table.remove(stack, i)
	if #stack > 0 then
		apply()
		return
	end
	RunService:UnbindFromRenderStep(STEP)
	front = false
	setGrade(false)
	for k, v in world :: { [string]: any } do
		(Lighting :: any)[k] = v
	end
end

return SceneLight
