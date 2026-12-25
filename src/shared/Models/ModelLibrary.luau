--!nonstrict
-- ModelLibrary: one entry point for Staszek's final models (concept art = production model).
-- Every model is built from plain Parts (no asset IDs) from a pure-Luau generator in this folder,
-- the same generator that rendered the concept gallery. Use from server or client:
--   local ModelLibrary = require(ReplicatedStorage.Shared.Models.ModelLibrary)
--   local model, groups = ModelLibrary.Influencer("mrfeast", { origin = cf, parent = folder })
--   local crate = ModelLibrary.Crate("gold", { origin = cf })
--   local bodySpec = ModelLibrary.HatchbackSpec("tuner", "#E63C3C", "#FFFFFF")
-- groups[name] = { BasePart } for animation (influencer: head/armR/body/set; crate: lid/inner/float/body;
-- car: wheel/body). Model space: feet/bottom at y=0, front = -Z.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local ModelSpec = require(script.Parent.ModelSpec)

local InfluencerStudio = require(script.Parent.InfluencerStudio)
local InfluencerLooks = require(script.Parent.InfluencerLooks)
local InfluencerStyles = script.Parent.InfluencerStyles
local BrainrotMemes = require(script.Parent.BrainrotMemes)
local Accessories = require(script.Parent.Accessories)
local CrateLootChest = require(script.Parent.CrateLootChest)
local CrateMysteryPod = require(script.Parent.CrateMysteryPod)
local CratePRPackage = require(script.Parent.CratePRPackage)
local HatchbackTuner = require(script.Parent.HatchbackTuner)
local HatchbackVlog = require(script.Parent.HatchbackVlog)
local SkyIslandKit = require(script.Parent.SkyIslandKit)
local RocketCyber = require(script.Parent.RocketCyber)
local GetawayCyber = require(script.Parent.GetawayCyber)
local StudioCyber = require(script.Parent.StudioCyber)

local ModelLibrary = {}

-- Crate look per tier. "mix" = cheap tiers PR package, mid tiers loot chest, top tiers mystery pod.
-- Other values: "loot", "pod", "package" (one style for all 12 crates).
ModelLibrary.CrateStyle = "mix"

local function hex(c: any): string
	if type(c) == "string" then
		return c
	end
	return "#" .. c:ToHex()
end

-- (self-call tolerant: ModelLibrary:Influencer(...) also works; nil-hole safe)
local function args(...: any): ...any
	if (...) == ModelLibrary then
		return select(2, ...)
	end
	return ...
end

local FIGURE_Z = 0.35 -- where the figure stands on its podium

-- appends the person from an InfluencerLooks row to spec.parts
local function addFigure(spec, inf, look, scale, x)
	local style = InfluencerLooks.Styles[look[1]]
	local gen = if look.meme then BrainrotMemes else require(InfluencerStyles[style.module])
	local params = table.clone(look)
	params.id, params.name, params.lite = inf.Id, inf.Name, true
	params.skin, params.hair = look[2], look[3]
	params.color = look.color or hex(inf.Color)
	params.accent = look.accent or if inf.Rarity == "Secret" then "#E0E0FF" else hex(Config.Rarities[inf.Rarity].Color)
	params.pants, params.shoe = look.pants or "#2B2D38", look.shoe or "#F4F4F4"
	params.hatColor = look.hatColor or if look.hat == "Horns" then "#241C22" else "#FFB81C"
	local k = style.scale * scale
	local figure = gen.build(params)
	for _, ps in ipairs(figure.parts) do
		local c = table.clone(ps)
		c.size = { ps.size[1] * k, ps.size[2] * k, ps.size[3] * k }
		c.p = { ps.p[1] * k + x, ps.p[2] * k + spec.floor, ps.p[3] * k + FIGURE_Z }
		table.insert(spec.parts, c)
	end
	if x >= 0 then -- the arm swing (InfluencerService) turns around this point; a duo only waves with the first person
		local s = figure.shoulder or gen.shoulder
		spec.shoulder = s and { s[1] * k + x, s[2] * k + spec.floor, s[3] * k + FIGURE_Z } -- some memes have no arms
		spec.flat = look[1] == "sticker" or figure.flat
	else
		for i = #spec.parts, 1, -1 do
			local ps = spec.parts[i]
			if ps.p[1] < 0 and ps.g == "armR" then
				ps.g = "body"
			end
		end
	end
end

local function halfHeight(ps)
	local r = ps.r or { 0, 0, 0 }
	local cf = CFrame.Angles(math.rad(r[1]), math.rad(r[2]), math.rad(r[3]))
	local x, y, z = cf.XVector.Y * ps.size[1] / 2, cf.YVector.Y * ps.size[2] / 2, cf.ZVector.Y * ps.size[3] / 2
	if ps.s == "Ball" or ps.s == "Ellipsoid" then
		return math.sqrt(x * x + y * y + z * z)
	end
	return math.abs(x) + math.abs(y) + math.abs(z)
end

-- bottom, top and middle of a head: its part called Head (or its pixels) or else its biggest part, so hats, hair and
-- fins don't count
local function skull(spec)
	local best, volume = nil, 0
	local lo, hi, z, n = math.huge, -math.huge, 0, 0
	local function add(ps)
		local h = halfHeight(ps)
		lo, hi = math.min(lo, ps.p[2] - h), math.max(hi, ps.p[2] + h)
		z, n = z + ps.p[3], n + 1
	end
	for _, ps in ipairs(spec.parts) do
		if ps.g == "head" then
			local v = ps.size[1] * ps.size[2] * ps.size[3]
			if ps.n == "Head" or string.sub(ps.n or "", 1, 3) == "Px_" then
				add(ps)
			elseif v > volume and (ps.t or 0) < 0.5 then
				best, volume = ps, v
			end
		end
	end
	if n == 0 then
		add(best)
	end
	return lo, hi, z / n
end

-- the highest point of a group near the middle of the figure
local function topOf(spec, group)
	local top = -math.huge
	for _, ps in ipairs(spec.parts) do
		if ps.g == group and math.abs(ps.p[1]) < 0.7 and (ps.t or 0) < 0.5 then
			top = math.max(top, ps.p[2] + halfHeight(ps))
		end
	end
	return top
end

-- A hybrid (Config.Fusion): the head of one parent on the body of the other, on the hybrid's own podium.
local LOW_NECK = 2.4 -- somebody whose head starts lower is nearly all head: without it only arms and legs would be left
local function fusionSpec(inf)
	local from, to = ModelLibrary.InfluencerSpec(inf.Fusion.A), ModelLibrary.InfluencerSpec(inf.Fusion.B)
	local fromDuo, toDuo = InfluencerLooks.List[inf.Fusion.A].duo ~= nil, InfluencerLooks.List[inf.Fusion.B].duo ~= nil
	local function allHead(spec)
		return skull(spec) - spec.floor < LOW_NECK
	end
	-- two heads on one body, never one head on two bodies; otherwise the one with a proper body gives it
	if toDuo and not fromDuo or fromDuo == toDuo and allHead(to) and not allHead(from) then
		from, to = to, from
		fromDuo, toDuo = toDuo, fromDuo
	end
	local whole = not toDuo and allHead(to) -- nobody has a proper body: the small head rides on top of the other one
	local base = InfluencerStudio.build({
		id = inf.Id, name = inf.Name, rarity = inf.Rarity, color = hex(inf.Color), quote = inf.Quote, tags = {},
	})
	local spec = { id = inf.Id, title = inf.Name, parts = {}, floor = base.floor, flat = to.flat, duo = fromDuo and not whole }
	for _, ps in ipairs(base.parts) do
		if ps.g == "set" then
			table.insert(spec.parts, ps)
		end
	end
	local lo, hi, z = skull(from)
	local neck, _, neckZ = skull(to)
	local k = math.clamp(2.1 / (hi - lo), 0.7, 1.35) -- giant faces shrink, tiny heads grow
	if whole then
		neck, k = topOf(to, "head") - 0.15, math.min(1.5 / (hi - lo), 1)
	elseif not toDuo then
		neck = math.min(neck, topOf(to, "body")) -- no gap under the head
	end
	local lift = base.floor - to.floor
	for _, ps in ipairs(to.parts) do
		if ps.g ~= "set" and (whole or ps.g ~= "head") then
			local c = table.clone(ps)
			c.p = { ps.p[1], ps.p[2] + lift, ps.p[3] }
			table.insert(spec.parts, c)
		end
	end
	for _, ps in ipairs(from.parts) do
		if ps.g == "head" then
			local c = table.clone(ps)
			local x = if fromDuo and not toDuo then ps.p[1] - 0.6 * math.sign(ps.p[1]) else ps.p[1]
			c.size = { ps.size[1] * k, ps.size[2] * k, ps.size[3] * k }
			c.p = { x * k, (ps.p[2] - lo) * k + neck + lift, (ps.p[3] - z) * k + neckZ }
			table.insert(spec.parts, c)
		end
	end
	if to.shoulder then
		spec.shoulder = { to.shoulder[1], to.shoulder[2] + lift, to.shoulder[3] }
	end
	return spec
end

-- spec.floor = height of the podium top (0 for the person's feet), spec.shoulder = pivot of the armR group,
-- spec.duo = two people (left one at x < 0). wear = outfit from the closet (Closet.WearOf), nil = none
local influencerSpec
function ModelLibrary.InfluencerSpec(...)
	local id, wear = args(...)
	return Accessories.Dress(influencerSpec(id), wear)
end

function influencerSpec(id)
	local inf = Config.Influencers[id] or Config.InfluencerList[1]
	if inf.Fusion then
		return fusionSpec(inf)
	end
	local look = InfluencerLooks.List[inf.Id] or { "block" }
	local base = InfluencerStudio.build({
		id = inf.Id,
		name = inf.Name,
		rarity = inf.Rarity,
		color = look.color or hex(inf.Color),
		skin = look[2],
		hair = look[3],
		hat = if look[1] == "block" then look.hat or inf.Hat else nil,
		quote = inf.Quote,
		tags = inf.Tags or {},
	})
	if look[1] == "block" then
		return base
	end
	-- another style: keep the podium and studio props of the blocky model, swap the person on it
	local spec = { id = inf.Id, title = inf.Name, parts = {}, floor = base.floor }
	for _, ps in ipairs(base.parts) do
		if ps.g == "set" then
			table.insert(spec.parts, ps)
		end
	end
	if look.duo then
		spec.duo = true
		addFigure(spec, inf, look, 0.74, 1.4)
		addFigure(spec, inf, look.duo, 0.74, -1.4)
	else
		addFigure(spec, inf, look, look.small or 1, 0)
	end
	return spec
end

function ModelLibrary.Influencer(...)
	local id, opts = args(...)
	local spec = ModelLibrary.InfluencerSpec(id, opts and opts.wear)
	local model, groups = ModelSpec.Build(spec, opts)
	model:SetAttribute("FloorY", spec.floor)
	if spec.shoulder then
		local s = spec.shoulder
		local pivot = CFrame.new(s[1], s[2], s[3])
		if spec.flat then -- a sticker waves within its own plane, a propeller turns
			pivot *= CFrame.Angles(0, math.rad(90), 0)
		end
		model:SetAttribute("Shoulder", pivot)
	end
	return model, groups
end

local function crateGen(order: number)
	local style = ModelLibrary.CrateStyle
	if style == "loot" then
		return CrateLootChest
	elseif style == "pod" then
		return CrateMysteryPod
	elseif style == "package" then
		return CratePRPackage
	end
	if order <= 3 then
		return CratePRPackage
	elseif order <= 8 then
		return CrateLootChest
	end
	return CrateMysteryPod
end

function ModelLibrary.CrateSpec(...)
	local crateId = args(...)
	local c = Config.Crates[crateId] or Config.CrateList[1]
	return crateGen(c.Order or 1).build({
		id = c.Id,
		name = c.Name,
		order = c.Order or 1,
		color = hex(c.Color),
		tags = c.Tags or {},
	})
end

-- Returns (Model, groups). groups.lidHinge = world CFrame of the lid hinge (centre of the lid's
-- back-bottom edge, axis = model X); also stored on the model as attribute "LidHinge" (model-local CFrame).
-- Open the lid by rotating "lid" parts about this CFrame's X axis.
function ModelLibrary.Crate(...)
	local crateId, opts = args(...)
	local spec = ModelLibrary.CrateSpec(crateId)
	local model, groups = ModelSpec.Build(spec, opts)
	local minY, maxZ = math.huge, -math.huge
	for _, ps in ipairs(spec.parts) do
		if ps.g == "lid" then
			minY = math.min(minY, ps.p[2] - ps.size[2] / 2)
			maxZ = math.max(maxZ, ps.p[3] + ps.size[3] / 2)
		end
	end
	if minY == math.huge then
		minY, maxZ = 0, 0
	end
	local localHinge = CFrame.new(0, minY, maxZ)
	local origin: CFrame = (opts and opts.origin) or CFrame.new()
	groups.lidHinge = origin * localHinge
	model:SetAttribute("LidHinge", localHinge)
	return model, groups
end

-- Vlog Hatchback body. style = "tuner" | "vlog". Spec is in concept space (ground y=0, wheel centres
-- at x=±3, y=1.4, z=±3.4). For VehicleService: skip parts with g=="wheel" (physics wheels are built
-- there) and offset by CFrame.new(0, -1.4, 0) to get chassis-local space.
function ModelLibrary.HatchbackSpec(...)
	local style, color, accent = args(...)
	local gen = style == "vlog" and HatchbackVlog or HatchbackTuner
	return gen.build({ id = "hatch_" .. tostring(style), color = hex(color or "#E63C3C"), accent = accent and hex(accent) or nil })
end

-- Sky-island map kit (style "Hover Platformy Sci-Fi"). params:
--   { kind = "island", biome = "meadow"|"forest"|"desert"|"snow"|"neon", radius = studs, seed = n }
--   { kind = "bridge", length = studs, seed = n }   (deck ~24 wide along Z)
--   { kind = "gate", level = n, seed = n }          (level-lock portal, front -Z; ForceField barrier parts)
-- Walkable top / bridge deck at y=0, underside hangs below. Concept scale: scale radius/length up as needed.
-- Parts collide by default (opts.collide = true) except see-through ones; pass collide=false to turn it off.
function ModelLibrary.SkyIsland(...)
	local params, opts = args(...)
	params = table.clone(params)
	params.id = params.id or (tostring(params.kind) .. "_" .. tostring(params.biome or params.level or ""))
	params.lift = nil
	opts = table.clone(opts or {})
	if opts.collide == nil then opts.collide = true end
	return ModelSpec.Build(SkyIslandKit.build(params), opts)
end

-- Viral Rocket Car (style "Neon Cyberpunk Hypercar"). Ground y=0, front -Z, wheels g="wheel" at y=1.4, x=±3.0, z=±3.4.
-- spec.meta = { wheelR=1.4, nozzleX, nozzleY, nozzleZ, deckTopY, deckZ, seatY, seatZ, crateMounts, ... }
function ModelLibrary.RocketSpec(...)
	local color, accent = args(...)
	return RocketCyber.build({
		id = "rocket_cyber",
		color = if color ~= nil then hex(color) else nil,
		accent = if accent ~= nil then hex(accent) else nil,
	})
end

-- Getaway Truck semi tractor cab (style "Tactical Neon Heist Rig"). Ground y=0, chassis centered z=0, front -Z, wheels g="wheel" at y=1.6.
-- spec.meta = { wheelR=1.6, seatY, seatZ, hitchZ, cabLength, wheelBase, wheelAxlesZ, ... }
function ModelLibrary.GetawayCabSpec(...)
	local color, accent = args(...)
	return GetawayCyber.buildCab({
		id = "getaway_cab_cyber",
		color = if color ~= nil then hex(color) else nil,
		accent = if accent ~= nil then hex(accent) else nil,
	})
end

-- Getaway Truck heist-cage trailer (no static crates; dynamic cargo/crates mount inside). Centered z=0, ground y=0, front -Z.
-- spec.meta = { deckTopY, deckW, trailerLen, wheelR=1.6, wheelZ, cageTopY, ... }
function ModelLibrary.GetawayTrailerSpec(...)
	local color, accent, trailerLen = args(...)
	return GetawayCyber.buildTrailer({
		id = "getaway_trailer_cyber",
		color = if color ~= nil then hex(color) else nil,
		accent = if accent ~= nil then hex(accent) else nil,
		trailerLen = trailerLen,
	})
end

-- Tycoon Streamer Studio (style "Cyber RGB Gaming Pod"). params:
--   { tier=1..6, accent?, accent2?, dark?, chrome?, includeSteps?, includeRoofHolo?, includeDoor?, includeInterior?, supportToY? }
-- spec.meta = { floorTopY, interiorWidth, width, height, depth, slotZ, ... }
function ModelLibrary.StudioSpec(...)
	local params = args(...)
	local p = if type(params) == "table" then table.clone(params) else {}
	if p.accent ~= nil then p.accent = hex(p.accent) end
	if p.accent2 ~= nil then p.accent2 = hex(p.accent2) end
	if p.cyan ~= nil then p.cyan = hex(p.cyan) end
	if p.pink ~= nil then p.pink = hex(p.pink) end
	if p.dark ~= nil then p.dark = hex(p.dark) end
	if p.chrome ~= nil then p.chrome = hex(p.chrome) end
	return StudioCyber.build(p)
end

-- Builds StudioCyber directly via ModelSpec.Build (structural parts use col=true; glass/neon/holo use col=false).
function ModelLibrary.Studio(...)
	local params, opts = args(...)
	return ModelSpec.Build(ModelLibrary.StudioSpec(params), opts)
end

-- Drivable garage cars (showroom-quality CarKit models in Models/Cars/Drive*.luau).
-- Spec space: ground y=0, front -Z, wheel centres at y=meta.wheelR, x=±meta.wheelX, z=±wheelbase/2 (= VehicleService SPECS).
-- spec.meta = { wheelR, wheelX, seatX?, seatY, seatZ, crateMounts={{x,y,z}}, cargoSlots={{x,y,z}}, nozzles?, puffs?, hover?, hitchY?, hitchZ? }
-- Parts with g="wheel" are welded to the physical wheels (they spin and steer); "Tyre*" parts are skipped.
ModelLibrary.DriveModules = {
	hatchback = "DriveHatchback",
	tuner = "DriveTuner",
	van = "DriveVan",
	getaway = "DriveGetaway",
	sports = "DriveSupercar",
	monster = "DriveMonster",
	rocket = "DriveRocket",
	cart = "DriveCart",
	throne = "DriveThrone",
	lowrider = "DriveLowrider",
	duck = "DriveDuck",
	saucer = "DriveSaucer",
	jet = "DriveJet",
}
local function driveGen(vehicleId)
	local name = ModelLibrary.DriveModules[vehicleId]
	local folder = script.Parent:FindFirstChild("Cars")
	local mod = name and folder and folder:FindFirstChild(name)
	if not mod then
		return nil
	end
	return require(mod)
end
-- returns spec (or nil when this vehicle has no drive model). Colours never change the list of parts: VehicleService
-- repaints a car on the road by comparing two specs part by part.
function ModelLibrary.DriveSpec(...)
	local vehicleId, color, accent, rim = args(...)
	local gen = driveGen(vehicleId)
	if not gen then
		return nil
	end
	return gen.build({ id = "drive_" .. tostring(vehicleId), color = if color ~= nil then hex(color) else nil, accent = if accent ~= nil then hex(accent) else nil, rim = if rim ~= nil then hex(rim) else nil })
end
-- trailer spec for vehicles with a trailer (getaway); same contract as GetawayTrailerSpec
function ModelLibrary.DriveTrailerSpec(...)
	local vehicleId, color, accent, trailerLen, rim = args(...)
	local gen = driveGen(vehicleId)
	if not gen or type(gen.buildTrailer) ~= "function" then
		return nil
	end
	return gen.buildTrailer({ id = "drive_" .. tostring(vehicleId) .. "_trailer", color = if color ~= nil then hex(color) else nil, accent = if accent ~= nil then hex(accent) else nil, trailerLen = trailerLen, rim = if rim ~= nil then hex(rim) else nil })
end

-- Held weapons and their projectiles/trap (contract: docs/weapons.md). Hand space: origin = grip, front -Z, +Y up.
-- spec.meta = { muzzle={x,y,z}?, grip={x,y,z,rx,ry,rz}?, length, hingeL?, hingeR?, closeDeg? }
-- returns nil when there is no model for this id (callers fall back to a simple handle / emoji)
function ModelLibrary.WeaponSpec(...)
	local weaponId = args(...)
	local mod = script.Parent:FindFirstChild("WeaponModels")
	if not mod or type(weaponId) ~= "string" then
		return nil
	end
	local ok, spec = pcall(function()
		local main = require(mod)
		local spec = main.build({ id = weaponId })
		if spec then
			return spec
		end
		-- Models/Weapons/<Module>.luau: function(newBuilder) -> { [modelId] = function() -> spec }
		local folder = script.Parent:FindFirstChild("Weapons")
		for _, file in if folder then folder:GetChildren() else {} do
			local build = require(file)(main.newBuilder)[weaponId]
			if build then
				return build()
			end
		end
		return nil
	end)
	if not ok then
		warn("[ModelLibrary] WeaponSpec failed for " .. weaponId .. ": " .. tostring(spec))
		return nil
	end
	return spec
end

function ModelLibrary.Weapon(...)
	local weaponId, opts = args(...)
	local spec = ModelLibrary.WeaponSpec(weaponId)
	if not spec then
		return nil
	end
	return ModelSpec.Build(spec, opts)
end

function ModelLibrary.Build(...)
	local spec, opts = args(...)
	return ModelSpec.Build(spec, opts)
end

return ModelLibrary
