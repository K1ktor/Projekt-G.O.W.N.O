--!strict
-- CrateModels: modele 3D skrzynek z części (bez assetów), wspólne dla serwera (skrzynki na mapie)
-- i klienta (animacja otwierania w świecie).
--
-- CrateModels.Build(crateId, size?) -> Model
--   Pivot = środek podstawy (stoi na ziemi), przód skrzynki patrzy w -Z (LookVector pivota).
--   Wszystkie części: Anchored, CanCollide/CanTouch/CanQuery = false.
--   Model finalny od Staszka (Shared.Models.ModelLibrary), PrimaryPart "Root" na spodzie,
--   Model "Lid" (pivot = zawias), opcjonalnie Model "Orbit" (części "float"), części "inner" ukryte.
-- CrateModels.Style(crateId) -> styl (kolory, tier), używany też przez animację.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local ModelLibrary = require(Shared:WaitForChild("Models"):WaitForChild("ModelLibrary"))

local CrateModels = {}

export type Style = {
	Body: Enum.Material,
	BodyColor: Color3?,
	Trim: Color3,
	TrimMat: Enum.Material,
	Neon: Color3?, -- świecące krawędzie wieka/podstawy
	Emblem: string,
	EmblemColor: Color3?,
	Glass: boolean?,
	Tape: boolean?, -- taśma na kartonie
	Planks: boolean?,
	Rivets: boolean?,
	Gem: Color3?, -- klejnot w środku szklanej skrzynki
	Topper: string?, -- "Gem" | "Crown"
	Rings: number?,
	Particles: Color3?,
	Tier: number, -- 1..4: siła animacji
}

local function C(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local function cardboardMaterial(): Enum.Material
	local ok, m = pcall(function()
		return (Enum.Material :: any).Cardboard
	end)
	return if ok and m then m else Enum.Material.Fabric
end

local STYLES: { [string]: Style } = {
	cardboard = { Body = cardboardMaterial(), Trim = C(150, 110, 70), TrimMat = Enum.Material.SmoothPlastic, Emblem = "📦", Tape = true, Tier = 1 },
	basic = { Body = Enum.Material.WoodPlanks, BodyColor = C(176, 132, 84), Trim = C(95, 70, 45), TrimMat = Enum.Material.Wood, Emblem = "?", Planks = true, Tier = 1 },
	silver = { Body = Enum.Material.DiamondPlate, Trim = C(120, 130, 145), TrimMat = Enum.Material.Metal, Emblem = "?", Rivets = true, Tier = 2 },
	gold = { Body = Enum.Material.Foil, Trim = C(200, 150, 20), TrimMat = Enum.Material.Metal, Emblem = "★", EmblemColor = C(255, 60, 60), Rivets = true, Tier = 2 },
	neon = { Body = Enum.Material.SmoothPlastic, BodyColor = C(20, 22, 30), Trim = C(35, 40, 50), TrimMat = Enum.Material.Metal, Neon = C(0, 255, 180), Emblem = "?", EmblemColor = C(0, 255, 180), Tier = 2 },
	brainrot = { Body = Enum.Material.SmoothPlastic, Trim = C(120, 0, 100), TrimMat = Enum.Material.SmoothPlastic, Neon = C(255, 90, 230), Emblem = "🧠", Particles = C(255, 120, 240), Tier = 3 },
	bedrock = { Body = Enum.Material.Basalt, BodyColor = C(55, 55, 60), Trim = C(30, 30, 34), TrimMat = Enum.Material.Slate, Neon = C(150, 90, 255), Emblem = "⛏", Tier = 3 },
	diamond = { Body = Enum.Material.Glass, BodyColor = C(170, 235, 255), Trim = C(235, 245, 255), TrimMat = Enum.Material.Metal, Neon = C(120, 230, 255), Emblem = "💎", Glass = true, Gem = C(120, 230, 255), Topper = "Gem", Particles = C(170, 240, 255), Tier = 3 },
	galaxy = { Body = Enum.Material.Foil, BodyColor = C(45, 20, 110), Trim = C(25, 10, 60), TrimMat = Enum.Material.Metal, Neon = C(170, 110, 255), Emblem = "🌌", Rings = 1, Topper = "Gem", Particles = C(200, 160, 255), Tier = 3 },
	influencer = { Body = Enum.Material.SmoothPlastic, Trim = C(255, 215, 0), TrimMat = Enum.Material.Metal, Neon = C(255, 255, 255), Emblem = "📱", EmblemColor = C(255, 255, 255), Topper = "Gem", Particles = C(255, 80, 80), Tier = 3 },
	void = { Body = Enum.Material.Glass, BodyColor = C(12, 0, 25), Trim = C(5, 0, 10), TrimMat = Enum.Material.Metal, Neon = C(160, 60, 255), Emblem = "◉", EmblemColor = C(200, 120, 255), Rings = 2, Topper = "Gem", Particles = C(120, 40, 220), Tier = 4 },
	celebrity = { Body = Enum.Material.Foil, BodyColor = C(255, 205, 40), Trim = C(255, 255, 255), TrimMat = Enum.Material.Metal, Neon = C(255, 240, 150), Emblem = "⭐", Topper = "Crown", Rings = 1, Particles = C(255, 230, 120), Tier = 4 },
	algorithm = { Body = Enum.Material.SmoothPlastic, BodyColor = C(10, 30, 35), Trim = C(0, 120, 110), TrimMat = Enum.Material.Metal, Neon = C(0, 255, 200), Emblem = "⚙", EmblemColor = C(0, 255, 200), Rings = 2, Topper = "Gem", Particles = C(0, 255, 200), Tier = 4 },
	golden_button = { Body = Enum.Material.Foil, BodyColor = C(255, 215, 60), Trim = C(255, 245, 200), TrimMat = Enum.Material.Metal, Neon = C(255, 250, 200), Emblem = "🏆", EmblemColor = C(255, 255, 255), Topper = "Crown", Rings = 2, Particles = C(255, 240, 140), Tier = 4 },
	viral = { Body = Enum.Material.SmoothPlastic, Trim = C(255, 120, 0), TrimMat = Enum.Material.Metal, Neon = C(255, 200, 0), Emblem = "🔥", Topper = "Gem", Rings = 1, Particles = C(255, 200, 0), Tier = 4 },
	turbo = { Body = Enum.Material.Foil, BodyColor = C(255, 90, 20), Trim = C(40, 40, 50), TrimMat = Enum.Material.Metal, Neon = C(255, 170, 40), Emblem = "🚀", Topper = "Gem", Rings = 2, Particles = C(255, 140, 40), Tier = 4 },
	turbo_op = { Body = Enum.Material.Foil, BodyColor = C(255, 20, 80), Trim = C(255, 225, 90), TrimMat = Enum.Material.Metal, Neon = C(255, 80, 130), Emblem = "⚡", EmblemColor = C(255, 240, 120), Topper = "Crown", Rings = 2, Particles = C(255, 60, 120), Tier = 4 },
	vip = { Body = Enum.Material.Marble, BodyColor = C(250, 245, 235), Trim = C(255, 200, 60), TrimMat = Enum.Material.Foil, Neon = C(64, 224, 208), Emblem = "🛥️", Topper = "Crown", Rings = 1, Particles = C(255, 225, 130), Tier = 4 },
	squad = { Body = Enum.Material.Glass, BodyColor = C(30, 120, 200), Trim = C(230, 250, 255), TrimMat = Enum.Material.Metal, Neon = C(60, 220, 255), Emblem = "🤝", Glass = true, Gem = C(60, 220, 255), Topper = "Gem", Rings = 2, Particles = C(120, 230, 255), Tier = 4 },
	ultra_squad = { Body = Enum.Material.Foil, BodyColor = C(200, 30, 190), Trim = C(255, 230, 120), TrimMat = Enum.Material.Metal, Neon = C(255, 90, 240), Emblem = "👑", EmblemColor = C(255, 240, 150), Topper = "Crown", Rings = 2, Particles = C(255, 120, 240), Tier = 4 },
}

local function brightness(c: Color3): number
	return 0.299 * c.R + 0.587 * c.G + 0.114 * c.B
end

function CrateModels.Style(crateId: string): Style
	local s = STYLES[crateId]
	if s then
		return s
	end
	local crate = Config.Crates[crateId]
	local order = crate and crate.Order or 1
	local tier = if order >= 11 then 4 elseif order >= 6 then 3 elseif order >= 3 then 2 else 1
	return {
		Body = Enum.Material.SmoothPlastic,
		Trim = crate and crate.Color:Lerp(Color3.new(0, 0, 0), 0.4) or C(80, 80, 80),
		TrimMat = Enum.Material.Metal,
		Neon = if tier >= 2 then (crate and crate.Color:Lerp(Color3.new(1, 1, 1), 0.4)) else nil,
		Emblem = "?",
		Tier = tier,
	}
end

-- kolor akcentu (do świateł / filarów)
function CrateModels.AccentColor(crateId: string): Color3
	local s = CrateModels.Style(crateId)
	if s.Neon then
		return s.Neon
	end
	local crate = Config.Crates[crateId]
	local c = crate and crate.Color or C(255, 255, 255)
	if brightness(c) < 0.15 then
		return C(170, 90, 255)
	end
	return c:Lerp(Color3.new(1, 1, 1), 0.3)
end

local function invisiblePart(parent: Instance, name: string, cf: CFrame): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = Vector3.new(0.2, 0.2, 0.2)
	p.CFrame = cf
	p.Transparency = 1
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Parent = parent
	return p
end

-- Finalny model skrzynki od Staszka (ModelLibrary.Crate: PR package / loot chest / mystery pod),
-- przeskalowany tak, żeby szerokość = size, z grupami przepakowanymi na potrzeby animacji:
--   Model "Lid" (PrimaryPart = niewidzialny "Hinge" na zawiasie, obrót wokół jego osi X otwiera wieko)
--   Model "Orbit" (części "float", PrimaryPart = środek, obrót wokół Y)
--   części "inner" są ukryte (atrybut Inner = true), CrateModels.ShowInner(model) je pokazuje.
function CrateModels.Build(crateId: string, size: number?): Model
	local S = size or 4
	local crate = Config.Crates[crateId] or Config.CrateList[1]
	local st = CrateModels.Style(crate.Id)

	local model, rawGroups = ModelLibrary.Crate(crate.Id, { origin = CFrame.new() })
	local groups: { [string]: any } = if type(rawGroups) == "table" then rawGroups else {}
	model.Name = "Crate_" .. crate.Id
	model:SetAttribute("CrateId", crate.Id)

	local root = model.PrimaryPart :: BasePart?
	if not root then
		local existingRoot = model:FindFirstChild("Root")
		if existingRoot and existingRoot:IsA("BasePart") then
			root = existingRoot
		else
			local fallbackRoot = Instance.new("Part")
			fallbackRoot.Name = "Root"
			fallbackRoot.Size = Vector3.new(1, 1, 1)
			fallbackRoot.CFrame = CFrame.new()
			fallbackRoot.Anchored = true
			fallbackRoot.Parent = model
			root = fallbackRoot
		end
		model.PrimaryPart = root
	end
	local rootPart = root :: BasePart
	rootPart.Transparency = 1
	rootPart.CanCollide = false
	rootPart.CanTouch = false
	rootPart.CanQuery = false
	rootPart.CastShadow = false

	local rawHinge = model:GetAttribute("LidHinge")
	local hingeLocal: CFrame = if typeof(rawHinge) == "CFrame"
		then rawHinge
		elseif typeof(groups.lidHinge) == "CFrame" then groups.lidHinge
		else CFrame.new()
	local _, ext = model:GetBoundingBox()
	local factor = S / math.max(ext.X, ext.Z, 0.1)
	if math.abs(factor - 1) > 0.01 then
		pcall(function()
			model:ScaleTo(factor)
		end)
		hingeLocal = CFrame.new(hingeLocal.Position * factor) * hingeLocal.Rotation
	end

	-- wieko
	local lidParts: { BasePart } = {}
	if type(groups.lid) == "table" then
		for _, p in groups.lid do
			if typeof(p) == "Instance" and p:IsA("BasePart") and p.Parent then
				table.insert(lidParts, p)
			end
		end
	end
	if #lidParts > 0 then
		local lid = Instance.new("Model")
		lid.Name = "Lid"
		lid.Parent = model
		local hinge = invisiblePart(lid, "Hinge", hingeLocal)
		for _, p in lidParts do
			p.Parent = lid
		end
		lid.PrimaryPart = hinge
	end
	-- elementy unoszące się / obracające
	local floatParts: { BasePart } = {}
	if type(groups.float) == "table" then
		for _, p in groups.float do
			if typeof(p) == "Instance" and p:IsA("BasePart") and p.Parent then
				table.insert(floatParts, p)
			end
		end
	end
	if #floatParts > 0 then
		local orbit = Instance.new("Model")
		orbit.Name = "Orbit"
		orbit.Parent = model
		local sum = Vector3.zero
		for _, p in floatParts do
			sum += p.Position
		end
		local center = invisiblePart(orbit, "Center", CFrame.new(sum / #floatParts))
		for _, p in floatParts do
			p.Parent = orbit
		end
		orbit.PrimaryPart = center
	end
	-- wnętrze widać dopiero po otwarciu
	if type(groups.inner) == "table" then
		for _, p in groups.inner do
			if typeof(p) == "Instance" and p:IsA("BasePart") and p.Parent then
				p:SetAttribute("Inner", true)
				p:SetAttribute("InnerT", p.Transparency)
				p.Transparency = 1
			end
		end
	end

	-- Guarantee every built part is non-collidable, non-touchable, and non-queryable
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
		end
	end

	local light = Instance.new("PointLight")
	light.Name = "Glow"
	light.Color = CrateModels.AccentColor(crate.Id)
	light.Range = S * 3
	light.Brightness = if st.Tier >= 3 then 1.5 else 0.6
	light.Shadows = false
	light.Parent = rootPart
	if st.Particles then
		local pe = Instance.new("ParticleEmitter")
		pe.Name = "Aura"
		pe.Color = ColorSequence.new(st.Particles, Color3.new(1, 1, 1))
		pe.LightEmission = 1
		pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, S * 0.08), NumberSequenceKeypoint.new(1, 0) })
		pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
		pe.Lifetime = NumberRange.new(0.8, 1.6)
		pe.Rate = 6 + st.Tier * 3
		pe.Speed = NumberRange.new(0.5, 1.5)
		pe.SpreadAngle = Vector2.new(180, 180)
		pe.Acceleration = Vector3.new(0, 1, 0)
		local att = Instance.new("Attachment")
		att.Position = Vector3.new(0, S * 0.5, 0)
		att.Parent = rootPart
		pe.Parent = att
	end
	return model
end

function CrateModels.ShowInner(model: Model)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d:GetAttribute("Inner") then
			d.Transparency = d:GetAttribute("InnerT") or 0
		end
	end
end

-- Zamienia zakotwiczony model na "doczepiony" do part (np. do obracającej się skrzynki na mapie).
function CrateModels.WeldTo(model: Model, anchor: BasePart)
	local parts: { BasePart } = {}
	local seen: { [BasePart]: boolean } = {}
	local function addPart(inst: Instance?)
		if inst and inst:IsA("BasePart") and inst ~= anchor and not seen[inst] then
			seen[inst] = true
			table.insert(parts, inst)
		end
	end

	addPart(model.PrimaryPart)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			addPart(d)
		elseif d:IsA("Model") then
			addPart(d.PrimaryPart)
		end
	end

	for _, d in parts do
		d.Massless = true
		d.CanCollide = false
		d.CanTouch = false
		d.CanQuery = false
		local w = Instance.new("WeldConstraint")
		w.Part0 = anchor
		w.Part1 = d
		w.Parent = d
		d.Anchored = false
	end
end

return CrateModels
