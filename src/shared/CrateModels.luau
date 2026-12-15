--!strict
-- CrateModels: modele 3D skrzynek z części (bez assetów), wspólne dla serwera (skrzynki na mapie)
-- i klienta (animacja otwierania w świecie).
--
-- CrateModels.Build(crateId, size?) -> Model
--   Pivot = środek podstawy (stoi na ziemi), przód skrzynki patrzy w -Z (LookVector pivota).
--   Wszystkie części: Anchored, CanCollide/CanTouch/CanQuery = false.
--   Dzieci: "Body" (PrimaryPart), Model "Lid" (wieko + ozdoby na wieku, do zdmuchnięcia w animacji),
--   opcjonalnie Model "Orbit" (pierścienie premium, do obracania).
-- CrateModels.Style(crateId) -> styl (kolory, tier), używany też przez animację.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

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
	Topper: string?, -- "Gem" | "Crown" | "Button"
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
	influencer = { Body = Enum.Material.SmoothPlastic, Trim = C(255, 215, 0), TrimMat = Enum.Material.Metal, Neon = C(255, 255, 255), Emblem = "▶", EmblemColor = C(255, 255, 255), Topper = "Button", Particles = C(255, 80, 80), Tier = 3 },
	void = { Body = Enum.Material.Glass, BodyColor = C(12, 0, 25), Trim = C(5, 0, 10), TrimMat = Enum.Material.Metal, Neon = C(160, 60, 255), Emblem = "◉", EmblemColor = C(200, 120, 255), Rings = 2, Topper = "Gem", Particles = C(120, 40, 220), Tier = 4 },
	celebrity = { Body = Enum.Material.Foil, BodyColor = C(255, 205, 40), Trim = C(255, 255, 255), TrimMat = Enum.Material.Metal, Neon = C(255, 240, 150), Emblem = "⭐", Topper = "Crown", Rings = 1, Particles = C(255, 230, 120), Tier = 4 },
	algorithm = { Body = Enum.Material.SmoothPlastic, BodyColor = C(10, 30, 35), Trim = C(0, 120, 110), TrimMat = Enum.Material.Metal, Neon = C(0, 255, 200), Emblem = "⚙", EmblemColor = C(0, 255, 200), Rings = 2, Topper = "Gem", Particles = C(0, 255, 200), Tier = 4 },
	golden_button = { Body = Enum.Material.Foil, BodyColor = C(255, 215, 60), Trim = C(255, 245, 200), TrimMat = Enum.Material.Metal, Neon = C(255, 250, 200), Emblem = "▶", EmblemColor = C(255, 255, 255), Topper = "Button", Rings = 2, Particles = C(255, 240, 140), Tier = 4 },
	viral = { Body = Enum.Material.SmoothPlastic, Trim = C(255, 120, 0), TrimMat = Enum.Material.Metal, Neon = C(255, 200, 0), Emblem = "🔥", Topper = "Gem", Rings = 1, Particles = C(255, 200, 0), Tier = 4 },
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

local function part(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	if shape then
		p.Shape = shape
	end
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function emblem(target: BasePart, face: Enum.NormalId, text: string, color: Color3)
	local sg = Instance.new("SurfaceGui")
	sg.Name = "Emblem"
	sg.Face = face
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 60
	sg.LightInfluence = 0
	sg.Parent = target
	local lbl = Instance.new("TextLabel")
	lbl.BackgroundTransparency = 1
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.Text = text
	lbl.Font = Enum.Font.FredokaOne
	lbl.TextScaled = true
	lbl.TextColor3 = color
	lbl.TextStrokeTransparency = 0.2
	lbl.Parent = sg
end

-- 12 krawędzi prostopadłościanu o środku cf i rozmiarze size
local function boxEdges(parent: Instance, cf: CFrame, size: Vector3, t: number, color: Color3, mat: Enum.Material, name: string)
	local hx, hy, hz = size.X / 2, size.Y / 2, size.Z / 2
	for _, a in { -1, 1 } do
		for _, b in { -1, 1 } do
			part(parent, name, Vector3.new(size.X + t, t, t), cf * CFrame.new(0, a * hy, b * hz), color, mat)
			part(parent, name, Vector3.new(t, size.Y + t, t), cf * CFrame.new(a * hx, 0, b * hz), color, mat)
			part(parent, name, Vector3.new(t, t, size.Z + t), cf * CFrame.new(a * hx, b * hy, 0), color, mat)
		end
	end
end

function CrateModels.Build(crateId: string, size: number?): Model
	local S = size or 4
	local crate = Config.Crates[crateId] or Config.CrateList[1]
	local st = CrateModels.Style(crate.Id)
	local bodyColor = st.BodyColor or crate.Color
	local neon = st.Neon
	local edgeColor = neon or st.Trim
	local edgeMat = if neon then Enum.Material.Neon else st.TrimMat

	local model = Instance.new("Model")
	model.Name = "Crate_" .. crate.Id
	model:SetAttribute("CrateId", crate.Id)

	local bodyH = S * 0.74
	local bodyCF = CFrame.new(0, bodyH / 2, 0)
	local body = part(model, "Body", Vector3.new(S, bodyH, S), bodyCF, bodyColor, st.Body)
	if st.Glass then
		body.Transparency = 0.35
		body.Reflectance = 0.1
	elseif st.Body == Enum.Material.Foil then
		body.Reflectance = 0.12
	end
	model.PrimaryPart = body
	body.PivotOffset = CFrame.new(0, -bodyH / 2, 0)

	local t = S * 0.09
	-- rama podstawy (karton jej nie ma)
	if not st.Tape then
		boxEdges(model, bodyCF, Vector3.new(S, bodyH, S), t, st.Trim, st.TrimMat, "Frame")
		-- stopki
		for _, x in { -1, 1 } do
			for _, z in { -1, 1 } do
				part(model, "Foot", Vector3.new(t * 1.6, t, t * 1.6), CFrame.new(x * S / 2, t / 2, z * S / 2), st.Trim, st.TrimMat)
			end
		end
	end
	-- świecący pas pod wiekiem
	if neon then
		part(model, "GlowSeam", Vector3.new(S + t * 0.6, t * 0.45, S + t * 0.6), CFrame.new(0, bodyH - t * 0.2, 0), neon, Enum.Material.Neon)
	end
	-- deski
	if st.Planks then
		for i = -1, 1 do
			for _, face in { -1, 1 } do
				part(model, "Plank", Vector3.new(S * 0.98, t * 0.35, t * 0.25), CFrame.new(0, bodyH / 2 + i * bodyH * 0.28, face * (S / 2 + t * 0.1)), st.Trim, Enum.Material.Wood)
			end
		end
		-- krzyżak z przodu
		local diag = math.sqrt(S * S + bodyH * bodyH) * 0.9
		local ang = math.atan2(bodyH, S)
		part(model, "Brace", Vector3.new(diag, t * 0.5, t * 0.25), CFrame.new(0, bodyH / 2, -(S / 2 + t * 0.15)) * CFrame.Angles(0, 0, ang), st.Trim, Enum.Material.Wood)
	end
	-- nity
	if st.Rivets then
		for _, x in { -1, 1 } do
			for _, y in { 0.2, 0.8 } do
				for _, z in { -1, 1 } do
					part(model, "Rivet", Vector3.new(t * 0.5, t * 0.5, t * 0.5), CFrame.new(x * (S / 2 + t * 0.35), bodyH * y, z * (S / 2 - t * 1.2)), st.Trim:Lerp(Color3.new(1, 1, 1), 0.4), Enum.Material.Metal, Enum.PartType.Ball)
				end
			end
		end
	end
	-- klejnot w szklanej skrzynce
	if st.Gem then
		part(model, "InnerGem", Vector3.new(S * 0.38, S * 0.38, S * 0.38), CFrame.new(0, bodyH * 0.5, 0) * CFrame.Angles(math.rad(45), math.rad(35), math.rad(45)), st.Gem, Enum.Material.Neon)
	end

	-- tabliczka z emblematem i zamek z przodu
	local plate = part(model, "Plate", Vector3.new(S * 0.5, S * 0.42, t * 0.4), CFrame.new(0, bodyH * 0.5, -(S / 2 + t * 0.25)), st.Trim, st.TrimMat)
	emblem(plate, Enum.NormalId.Front, st.Emblem, st.EmblemColor or Color3.new(1, 1, 1))
	part(model, "Lock", Vector3.new(S * 0.16, S * 0.2, t * 0.7), CFrame.new(0, bodyH - S * 0.06, -(S / 2 + t * 0.35)), neon or st.Trim:Lerp(Color3.new(1, 1, 1), 0.3), if neon then Enum.Material.Neon else Enum.Material.Metal)
	-- emblemat także z tyłu i po bokach (widać z każdej strony)
	emblem(body, Enum.NormalId.Back, st.Emblem, st.EmblemColor or Color3.new(1, 1, 1))
	emblem(body, Enum.NormalId.Left, st.Emblem, st.EmblemColor or Color3.new(1, 1, 1))
	emblem(body, Enum.NormalId.Right, st.Emblem, st.EmblemColor or Color3.new(1, 1, 1))

	-- WIEKO
	local lidModel = Instance.new("Model")
	lidModel.Name = "Lid"
	lidModel.Parent = model
	local lidH = S * 0.22
	local lidY = bodyH + lidH / 2
	local lid = part(lidModel, "LidTop", Vector3.new(S * 1.06, lidH, S * 1.06), CFrame.new(0, lidY, 0), bodyColor, st.Body)
	if st.Glass then
		lid.Transparency = 0.3
	end
	lidModel.PrimaryPart = lid
	if st.Tape then
		part(lidModel, "Tape", Vector3.new(S * 0.3, lidH + 0.04, S * 1.08), CFrame.new(0, lidY, 0), C(215, 200, 160), Enum.Material.SmoothPlastic)
		part(lidModel, "TapeFront", Vector3.new(S * 0.3, bodyH * 0.3, 0.05), CFrame.new(0, bodyH - bodyH * 0.1, -(S / 2 + 0.03)), C(215, 200, 160), Enum.Material.SmoothPlastic)
	else
		boxEdges(lidModel, CFrame.new(0, lidY, 0), Vector3.new(S * 1.06, lidH, S * 1.06), t * 0.8, edgeColor, edgeMat, "LidTrim")
	end
	-- ozdoba na wieku
	local topY = bodyH + lidH
	if st.Topper == "Gem" then
		local g = part(lidModel, "TopGem", Vector3.new(S * 0.32, S * 0.32, S * 0.32), CFrame.new(0, topY + S * 0.32, 0) * CFrame.Angles(math.rad(45), 0, math.rad(45)), neon or crate.Color, Enum.Material.Neon)
		g:SetAttribute("Float", true)
	elseif st.Topper == "Crown" then
		local gold = C(255, 210, 40)
		part(lidModel, "CrownBase", Vector3.new(S * 0.12, S * 0.5, S * 0.5), CFrame.new(0, topY + S * 0.06, 0) * CFrame.Angles(0, 0, math.rad(90)), gold, Enum.Material.Foil, Enum.PartType.Cylinder)
		for i = 0, 4 do
			local a = i / 5 * math.pi * 2
			part(lidModel, "CrownSpike", Vector3.new(S * 0.08, S * 0.22, S * 0.08), CFrame.new(math.cos(a) * S * 0.2, topY + S * 0.22, math.sin(a) * S * 0.2), gold, Enum.Material.Foil)
			part(lidModel, "CrownJewel", Vector3.new(S * 0.08, S * 0.08, S * 0.08), CFrame.new(math.cos(a) * S * 0.2, topY + S * 0.36, math.sin(a) * S * 0.2), C(255, 60, 90), Enum.Material.Neon, Enum.PartType.Ball)
		end
	elseif st.Topper == "Button" then
		local btn = part(lidModel, "PlayButton", Vector3.new(S * 0.6, S * 0.42, S * 0.08), CFrame.new(0, topY + S * 0.28, 0), crate.Id == "golden_button" and C(255, 215, 60) or C(255, 40, 40), if crate.Id == "golden_button" then Enum.Material.Foil else Enum.Material.SmoothPlastic)
		emblem(btn, Enum.NormalId.Front, "▶", Color3.new(1, 1, 1))
		emblem(btn, Enum.NormalId.Back, "▶", Color3.new(1, 1, 1))
	end

	-- pierścienie orbitalne (premium)
	local rings = st.Rings or 0
	if rings > 0 and neon then
		local orbit = Instance.new("Model")
		orbit.Name = "Orbit"
		orbit.Parent = model
		for i = 1, rings do
			local r = S * (0.95 + i * 0.2)
			local tilt = if i == 1 then math.rad(15) else math.rad(-25)
			local ring = part(orbit, "Ring", Vector3.new(0.12, r * 2, r * 2), CFrame.new(0, bodyH * 0.6, 0) * CFrame.Angles(tilt, 0, math.rad(90)), neon, Enum.Material.Neon, Enum.PartType.Cylinder)
			ring.Transparency = 0.55
			-- "księżyc" na pierścieniu
			part(orbit, "Moon", Vector3.new(S * 0.14, S * 0.14, S * 0.14), ring.CFrame * CFrame.new(0, r, 0), neon, Enum.Material.Neon, Enum.PartType.Ball)
		end
		orbit.PrimaryPart = orbit:FindFirstChild("Ring") :: BasePart?
	end

	-- światło i cząsteczki
	local light = Instance.new("PointLight")
	light.Name = "Glow"
	light.Color = CrateModels.AccentColor(crate.Id)
	light.Range = S * 3
	light.Brightness = if st.Tier >= 3 then 1.5 else 0.6
	light.Shadows = false
	light.Parent = body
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
		pe.Shape = Enum.ParticleEmitterShape.Box
		pe.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
		pe.Parent = body
	end
	return model
end

-- Zamienia zakotwiczony model na "doczepiony" do part (np. do obracającej się skrzynki na mapie).
function CrateModels.WeldTo(model: Model, anchor: BasePart)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = false
			d.Massless = true
			local w = Instance.new("WeldConstraint")
			w.Part0 = anchor
			w.Part1 = d
			w.Parent = d
		end
	end
end

return CrateModels
