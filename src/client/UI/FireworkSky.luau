-- FireworkSky: draws fireworks on this client only (UI/Fireworks = bought ones, UI/NewYear = the big show).
-- FireworkSky.Add({ At, From, To, Shape, Color, R, Text?, Extra?, Show? })   At = server time of the burst
-- FireworkSky.Drop() = forget every show rocket that has not burst yet, FireworkSky.Night = 0..1 how dark the sky is
--
-- Cheap on tablets and calm for the eyes:
-- * Ball / Willow = one burst of particles. Pictures (Shared/Fireworks) = small neon balls, all moved with one
--   BulkMoveTo and burnt out one by one by moving them away: no property changes, no lamps.
-- * Follows Settings "Effects" (FxQuality): fewer dots, fewer bursts at once, `Extra` shots left out.
-- * Never a white screen, never a light that switches on and off.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Plan = require(Shared:WaitForChild("Fireworks"))
local Sounds = require(Shared:WaitForChild("Sounds"))

local FireworkSky = { Night = 0 }

export type Rocket = {
	At: number, From: Vector3, To: Vector3, Shape: string, Color: Color3, R: number, Text: string?, Extra: boolean?, Show: boolean?,
	Flying: Part?, Trail: Trail?, Host: Part?, Dots: { Part }?, Frames: { CFrame }?, Goals: { Vector3 }?, Ends: { number }?, Burst: boolean?,
}

local SEEN = 1700 -- studs from the camera
local HEARD = 650
local LIFE = 2.6 -- s of a picture
local FADE = 0.9 -- the last part of it: dots go out
local PARTICLES = 3.4 -- s until the last spark of a ball is gone
local AWAY = CFrame.new(0, 20000, 0) -- parts below the map would be deleted by Roblox
local LIMITS = { -- by effects quality
	[0] = { Bursts = 3, Dots = 90, Density = 0.55, Sparks = 18 },
	[1] = { Bursts = 5, Dots = 160, Density = 0.7, Sparks = 34 },
	[2] = { Bursts = 9, Dots = 320, Density = 1, Sparks = 70 },
}

local player = Players.LocalPlayer
local folder: Folder? = nil
local rockets: { Rocket } = {}
local spare: { Part } = {}
local made = 0
local connection: RBXScriptConnection? = nil
local lastBang = 0

local function limits(): any
	local q = player:GetAttribute("FxQuality")
	return LIMITS[if q == "Off" then 0 elseif q == "Low" then 1 else 2]
end

local function part(name: string, size: number, color: Color3): Part
	if not folder then
		local f = Instance.new("Folder")
		f.Name = "FireworkFx"
		f.Parent = workspace
		folder = f
	end
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = Enum.PartType.Ball
	p.Size = Vector3.one * size
	p.Color = color
	p.Material = Enum.Material.Neon
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	return p
end

-- 2D with its own falloff: Roblox's is silent long before a firework is far away
local function sound(key: string, at: Vector3, volume: number)
	local camera = workspace.CurrentCamera
	local near = 1 - (if camera then (camera.CFrame.Position - at).Magnitude else 0) / HEARD
	if near > 0 then
		Sounds.Play(key, { Volume = volume * near * near })
	end
end

----------------------------------------------------------------------
-- Bursts
----------------------------------------------------------------------
local function sparks(r: Rocket, count: number)
	local host = part("Sparks", 1, r.Color)
	host.Transparency = 1
	host.Position = r.To
	local willow = r.Shape == "Willow"
	local e = Instance.new("ParticleEmitter")
	local night = FireworkSky.Night
	e.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, r.Color:Lerp(Color3.new(1, 1, 1), if willow then 0.3 else 0.6)),
		ColorSequenceKeypoint.new(0.25, r.Color),
		ColorSequenceKeypoint.new(1, r.Color:Lerp(Color3.new(0, 0, 0), if willow then 0.35 else 0.1)),
	})
	-- glowing particles are washed out by a bright day sky
	e.LightEmission = 0.25 + 0.65 * night
	e.LightInfluence = 0
	e.Brightness = 1.5 + night
	e.Shape = Enum.ParticleEmitterShape.Sphere
	e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	e.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	e.Orientation = Enum.ParticleOrientation.VelocityParallel
	e.Squash = NumberSequence.new(1.2, 0)
	local size = 0.9 + r.R * 0.07
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size), NumberSequenceKeypoint.new(0.6, size * 0.75), NumberSequenceKeypoint.new(1, 0) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.7, 0.1), NumberSequenceKeypoint.new(1, 1) })
	-- drag = how often per second the speed is halved, so the way is speed / (drag * ln 2)
	e.Drag = if willow then 1.6 else 3
	local speed = r.R * e.Drag * math.log(2) * 1.1
	e.Speed = NumberRange.new(speed * (if willow then 0.55 else 0.85), speed)
	e.Lifetime = if willow then NumberRange.new(1.9, 2.7) else NumberRange.new(1.2, 1.8)
	e.Acceleration = Vector3.new(0, if willow then -13 else -5, 0)
	e.Rate = 0
	e.Parent = host
	host.Parent = folder
	e:Emit(math.floor(count * (if r.R > 40 then 1.6 else 1)))
	r.Host = host
end

local function picture(r: Rocket, limit: any)
	local points = Plan.Dots(r.Shape, r.Text, limit.Density)
	local count = math.min(#points, #spare + limit.Dots - made)
	if count < #points then
		return -- half a cat is worse than no cat
	end
	-- flat, turned to whoever is looking, so everybody can read it
	local camera = workspace.CurrentCamera
	local away = if camera then r.To - camera.CFrame.Position else Vector3.zAxis
	local face = CFrame.lookAt(r.To, r.To + (if away.Magnitude > 1 then away else Vector3.zAxis))
	local dots, goals, ends, frames = {}, {}, {}, table.create(count, AWAY)
	local size = Vector3.one * (0.7 + r.R * 0.055) * (if r.Shape == "Text" then 1.35 else 1)
	for i, at in points do
		local p = table.remove(spare)
		if not p then
			p = part("Dot", 1, r.Color)
			made += 1
			p.CFrame = AWAY
			p.Parent = folder
		end
		p.Size, p.Color = size, r.Color
		dots[i] = p
		goals[i] = face:VectorToWorldSpace(Vector3.new(at.X, at.Y, 0)) * r.R
		ends[i] = LIFE - math.random() * FADE
	end
	r.Dots, r.Goals, r.Ends, r.Frames = dots, goals, ends, frames
end

local function burst(r: Rocket, active: number)
	r.Burst = true
	local limit = limits()
	if active >= limit.Bursts then
		return
	end
	if r.Shape == "Ball" or r.Shape == "Willow" then
		sparks(r, limit.Sparks)
	else
		picture(r, limit)
	end
	local now = os.clock()
	if now - lastBang > 0.12 then
		lastBang = now
		sound("FireworkBurst", r.To, if r.Show then 0.75 else 0.9)
	end
end

local function drawPicture(r: Rocket, age: number)
	local frames, goals, ends = r.Frames :: { CFrame }, r.Goals :: { Vector3 }, r.Ends :: { number }
	local open = 1 - (1 - math.min(age / 0.6, 1)) ^ 3
	local center = r.To - Vector3.new(0, r.R * 0.07 * math.max(0, age - 0.8) ^ 2, 0)
	for i, goal in goals do
		frames[i] = if age > ends[i] then AWAY else CFrame.new(center + goal * open)
	end
	workspace:BulkMoveTo(r.Dots :: { Part }, frames, Enum.BulkMoveMode.FireCFrameChanged)
end

local function clean(r: Rocket)
	if r.Flying then
		r.Flying:Destroy()
		r.Flying = nil
	end
	if r.Host then
		r.Host:Destroy()
		r.Host = nil
	end
	if r.Dots then
		for i, p in r.Dots do
			(r.Frames :: { CFrame })[i] = AWAY
			table.insert(spare, p)
		end
		workspace:BulkMoveTo(r.Dots, r.Frames :: { CFrame }, Enum.BulkMoveMode.FireCFrameChanged)
		r.Dots = nil
	end
end

----------------------------------------------------------------------
-- Rockets
----------------------------------------------------------------------
local function fly(r: Rocket, u: number)
	local p = r.Flying
	if not p then
		p = part("Rocket", 0.8 + r.R * 0.02, Color3.fromRGB(255, 220, 150))
		p.Position = r.From
		local top, bottom = Instance.new("Attachment"), Instance.new("Attachment")
		top.Position, bottom.Position = Vector3.new(0.5, 0, 0), Vector3.new(-0.5, 0, 0)
		top.Parent, bottom.Parent = p, p
		local trail = Instance.new("Trail")
		trail.Attachment0, trail.Attachment1 = top, bottom
		trail.Color = ColorSequence.new(Color3.fromRGB(255, 225, 150), r.Color)
		trail.Transparency = NumberSequence.new(0.1, 1)
		trail.WidthScale = NumberSequence.new(1, 0)
		trail.LightEmission = 0.3 + 0.6 * FireworkSky.Night
		trail.Lifetime = 0.45
		trail.FaceCamera = true
		trail.Parent = p
		p.Parent = folder
		r.Flying = p
		sound("FireworkRise", r.From, 0.8)
	end
	local rise = 1 - (1 - u) ^ 2
	local flat = r.From:Lerp(r.To, u);
	(p :: Part).Position = Vector3.new(flat.X + math.sin(u * 16) * 0.6 * (1 - u), r.From.Y + (r.To.Y - r.From.Y) * rise, flat.Z)
end

local function step()
	local now = workspace:GetServerTimeNow()
	local active = 0
	for _, r in rockets do
		if r.Host or r.Dots then
			active += 1
		end
	end
	for i = #rockets, 1, -1 do
		local r = rockets[i]
		local age = now - r.At
		if age < -Plan.Rise then
			continue
		elseif age < 0 then
			fly(r, 1 + age / Plan.Rise)
			continue
		end
		if not r.Burst then
			if r.Flying then
				r.Flying:Destroy()
				r.Flying = nil
			end
			if age < 0.5 then
				burst(r, active)
				if r.Host or r.Dots then
					active += 1
				end
			end
			r.Burst = true
		end
		if r.Dots and age < LIFE then
			drawPicture(r, age)
		elseif not (r.Host and age < PARTICLES) then
			clean(r)
			table.remove(rockets, i)
		end
	end
	if #rockets == 0 then
		if connection then
			connection:Disconnect()
			connection = nil
		end
		if folder then
			folder:Destroy()
			folder = nil
		end
		table.clear(spare)
		made = 0
	end
end

-- Extra shots and everything too far away are left out here
function FireworkSky.Add(r: any)
	local camera = workspace.CurrentCamera
	if (r.Extra and limits() ~= LIMITS[2]) or (camera and (camera.CFrame.Position - r.To).Magnitude > SEEN) then
		return
	end
	table.insert(rockets, r)
	if not connection then
		connection = RunService.RenderStepped:Connect(step)
	end
end

function FireworkSky.Drop()
	for i = #rockets, 1, -1 do
		local r = rockets[i]
		if r.Show and not r.Burst then
			clean(r)
			table.remove(rockets, i)
		end
	end
end

FireworkSky._step = step -- for tests/fireworks_test

return FireworkSky
