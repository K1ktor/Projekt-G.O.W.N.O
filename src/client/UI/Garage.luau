-- Garage: Cyber 3D Showroom Carousel with live ViewportFrame turntable, stats card, and mobile-friendly controls.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local VehiclePaint = require(Shared:WaitForChild("VehiclePaint"))
local HornPicker = require(script.Parent.HornPicker)
local Theme = require(script.Parent.Theme)

local ModelsFolder = Shared:FindFirstChild("Models")
local okSpec, ModelSpec = pcall(function()
	return require(ModelsFolder and ModelsFolder:WaitForChild("ModelSpec"))
end)
if not okSpec then
	ModelSpec = nil
end

local okLib, ModelLibrary = pcall(function()
	return require(ModelsFolder and ModelsFolder:WaitForChild("ModelLibrary"))
end)
if not okLib then
	ModelLibrary = nil
end

local Garage = {}

local ctx: any
local panel: any
local vehicles = Config.VehicleList

local currentIdx = 1
local spinAngle = 0.55

type PreviewEntry = {
	model: Model,
	ext: Vector3,
	accent: Color3,
	paint: any, -- the paint it was built with
}

local previewCache: { [string]: PreviewEntry } = {}
local currentPreview: PreviewEntry? = nil

-- UI references
local viewport: ViewportFrame
local worldModel: WorldModel
local camera: Camera
local pedestalBase: Part
local pedestalOuter: Part
local pedestalInner: Part

local counterPillLabel: TextLabel
local stageBadge: Frame
local stageBadgeLabel: TextLabel

local nameLabel: TextLabel
local chipsRow: Frame
local speedFill: Frame
local speedValue: TextLabel
local powerFill: Frame
local powerValue: TextLabel
local trunkFill: Frame
local trunkLabel: TextLabel
local cargoRow: Frame
local cargoLabel: TextLabel
local perkLabel: TextLabel
local priceLabel: TextLabel
local priceTagLabel: TextLabel
local statusLabel: TextLabel
local ctaBtn: TextButton
local ctaStroke: UIStroke
local paintBtn: TextButton

-- Paint shop: replaces the stats card while the player picks colours for an owned car. `draft` is only on the preview until SAVE.
local paintCard: Frame
local statsCard: Frame
local carouselParts: { GuiObject } = {} -- hidden while painting
local draft: any = nil -- nil = the paint shop is closed
local paintSlot = "Body"
local slotButtons: { [string]: TextButton } = {}
local swatches: { { btn: TextButton, stroke: UIStroke, id: string? } } = {}
local paintNote: TextLabel
-- Horn picker (UI/HornPicker): also replaces the stats card
local hornCard: Frame
local hornBtn: TextButton
local refreshHorns: () -> ()
local hornOpen = false
local saveBtn: TextButton

local dotButtons: { { btn: TextButton, stroke: UIStroke, v: any } } = {}
local navCounterLabel: TextLabel

local function toHex(c: Color3): string
	return "#" .. c:ToHex()
end

local function darkenHex(c: Color3, k: number): string
	return "#" .. Color3.new(c.R * k, c.G * k, c.B * k):ToHex()
end

local function owns(s: any, v: any): boolean
	if not s then
		return false
	end
	if s.Vehicles and s.Vehicles[v.Id] then
		return true
	end
	if v.GamePass and s.Passes and s.Passes[v.GamePass] then
		return true
	end
	if not v.GamePass and (v.Price or 0) <= 0 then
		return true
	end
	return false
end
Garage.Owns = owns

function Garage.Spawn(id: string)
	ctx.LastVehicle = id
	ctx.Fire("SpawnVehicle", id)
	panel:Close()
end

local function onAction(v: any)
	local s = ctx.Snapshot
	if owns(s, v) then
		Garage.Spawn(v.Id)
		return
	end
	if v.GamePass then
		ctx.Fire("PromptPurchase", "Pass", v.GamePass)
		return
	end
	if v.RequiresGarage and not ctx.HasBuildingKind("Garage") then
		ctx.Toast("🔒 Build a Garage on your plot to buy this car!", Theme.Colors.Orange)
		return
	end
	if s and (s.Cash or 0) < v.Price then
		ctx.Toast("Not enough cash! Need " .. Theme.Money(v.Price - (s.Cash or 0)) .. " more.", Theme.Colors.Red)
		return
	end
	ctx.Fire("BuyVehicle", v.Id)
end

----------------------------------------------------------------------
-- Client-side 3D preview builders (all 8 vehicles via ModelSpec.Build)
----------------------------------------------------------------------
local function buildCustomPreviewSpec(v: any)
	local rimHex = if v.RimColor then toHex(v.RimColor) else nil
	local colHex = toHex(v.Color or Color3.fromRGB(220, 220, 230))
	local darkBody = darkenHex(v.Color or Color3.fromRGB(220, 220, 230), 0.72)
	local accHex = if v.AccentColor then toHex(v.AccentColor) else "#00f0ff"
	local dark = "#141824"
	local steel = "#2a3142"
	local chrome = "#b8c4d8"
	local glass = "#152b42"
	local cyan = "#00f0ff"
	local pink = "#ff2a9d"
	local red = "#ff223a"
	local headlight = "#e8fbff"

	local parts = {}
	local function P(n: string, s: string, size: { number }, p: { number }, c: string, m: string?, r: { number }?, t: number?, g: string?)
		local q: any = {
			n = n,
			s = s,
			size = size,
			p = p,
			c = c,
			m = m or "SmoothPlastic",
			g = g or "body",
		}
		if r then
			q.r = r
		end
		if t then
			q.t = t
		end
		table.insert(parts, q)
	end

	local function addWheel(tag: string, x: number, y: number, z: number, width: number, radius: number, rimCol: string, neonCol: string?)
		local d = radius * 2
		local sx = if x < 0 then -1 else 1
		local side = if x == 0 then 1 else sx
		P("Tyre" .. tag, "Cylinder", { width, d, d }, { x, y, z }, "#13151b", "Rubber", nil, nil, "wheel")
		if neonCol then
			P("RimGlow" .. tag, "Cylinder", { width + 0.04, d * 0.72, d * 0.72 }, { x, y, z }, neonCol, "Neon", nil, nil, "wheel")
		end
		P("Rim" .. tag, "Cylinder", { width + 0.08, d * 0.54, d * 0.54 }, { x, y, z }, rimCol, "Metal", nil, nil, "wheel")
		P("Hub" .. tag, "Cylinder", { width + 0.14, d * 0.22, d * 0.22 }, { x + side * 0.02, y, z }, chrome, "Metal", nil, nil, "wheel")
	end

	if v.Id == "scooter" then
		addWheel("F", 0, 0.9, -2.1, 0.65, 0.9, rimHex or steel, accHex)
		addWheel("R", 0, 0.9, 2.1, 0.65, 0.9, rimHex or steel, accHex)
		P("Deck", "Block", { 2.2, 0.28, 5.0 }, { 0, 1.05, 0 }, colHex, "SmoothPlastic")
		P("DeckGrip", "Block", { 1.7, 0.08, 3.4 }, { 0, 1.22, 0.35 }, dark, "Fabric")
		for _, sx in { -1, 1 } do
			P("UnderNeon" .. sx, "Block", { 0.14, 0.10, 4.2 }, { sx * 1.05, 0.92, 0 }, accHex, "Neon")
		end
		P("Stem", "Block", { 0.38, 3.6, 0.38 }, { 0, 2.75, -1.75 }, steel, "Metal", { -12, 0, 0 })
		P("FrontShield", "Block", { 1.25, 1.25, 0.26 }, { 0, 1.8, -2.05 }, colHex, "SmoothPlastic", { -12, 0, 0 })
		P("Headlight", "Block", { 0.75, 0.42, 0.18 }, { 0, 3.35, -2.02 }, accHex, "Neon", { -12, 0, 0 })
		P("Handlebar", "Block", { 3.1, 0.28, 0.28 }, { 0, 4.45, -1.42 }, chrome, "Metal")
		for _, sx in { -1, 1 } do
			P("Grip" .. sx, "Block", { 0.62, 0.36, 0.36 }, { sx * 1.45, 4.45, -1.42 }, dark, "Rubber")
		end
		P("RearFender", "Block", { 1.8, 0.20, 1.2 }, { 0, 1.68, 2.0 }, colHex, "SmoothPlastic")
		P("CrateRack", "Block", { 1.9, 0.14, 1.4 }, { 0, 1.85, 1.95 }, steel, "Metal")
		P("Taillight", "Block", { 1.1, 0.24, 0.16 }, { 0, 1.50, 2.58 }, red, "Neon")
	elseif v.Id == "van" then
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				addWheel("W" .. sx .. sz, sx * 2.85, 1.6, sz * 4.1, 1.25, 1.6, steel, cyan)
			end
		end
		P("Chassis", "Block", { 5.2, 1.25, 12.2 }, { 0, 1.72, 0 }, colHex, "SmoothPlastic")
		P("Underglow", "Block", { 4.6, 0.08, 10.8 }, { 0, 1.05, 0 }, cyan, "Neon")
		P("CargoBox", "Block", { 5.3, 4.35, 8.6 }, { 0, 4.50, 1.8 }, colHex, "SmoothPlastic")
		P("Hood", "Block", { 5.2, 1.25, 2.0 }, { 0, 2.85, -5.0 }, darkBody, "SmoothPlastic")
		P("Windshield", "Wedge", { 5.0, 2.65, 2.1 }, { 0, 4.75, -3.55 }, glass, "Glass", nil, 0.35)
		P("CabRoof", "Block", { 5.2, 0.35, 1.2 }, { 0, 6.25, -2.5 }, colHex, "SmoothPlastic")
		P("BumperF", "Block", { 5.4, 0.55, 0.45 }, { 0, 1.35, -6.22 }, dark, "Metal")
		P("BumperR", "Block", { 5.4, 0.55, 0.45 }, { 0, 1.35, 6.22 }, dark, "Metal")
		P("Grille", "Block", { 2.8, 0.72, 0.14 }, { 0, 2.25, -6.12 }, dark, "SmoothPlastic")
		for _, sx in { -1, 1 } do
			P("StripePink" .. sx, "Block", { 0.08, 0.52, 8.2 }, { sx * 2.68, 3.65, 1.8 }, pink, "Neon")
			P("StripeCyan" .. sx, "Block", { 0.08, 0.24, 8.2 }, { sx * 2.68, 4.30, 1.8 }, cyan, "Neon")
			P("Headlight" .. sx, "Block", { 0.95, 0.52, 0.16 }, { sx * 1.95, 2.55, -6.14 }, headlight, "Neon")
			P("Taillight" .. sx, "Block", { 0.55, 1.15, 0.16 }, { sx * 2.1, 2.95, 6.14 }, red, "Neon")
			P("RackRail" .. sx, "Block", { 0.18, 0.28, 7.6 }, { sx * 2.15, 6.85, 1.8 }, dark, "Metal")
		end
		P("RoofRack", "Block", { 4.5, 0.18, 7.6 }, { 0, 6.72, 1.8 }, steel, "Metal")
		P("StudioCam", "Block", { 0.9, 0.65, 1.1 }, { 0, 7.15, -1.6 }, dark, "Metal")
		P("StudioLens", "Cylinder", { 0.4, 0.45, 0.45 }, { 0, 7.15, -2.25 }, cyan, "Neon", { 0, 90, 0 })
		P("RecDot", "Ball", { 0.24, 0.24, 0.24 }, { 0.35, 7.55, -1.8 }, red, "Neon")
	elseif v.Id == "sports" then
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				addWheel("W" .. sx .. sz, sx * 2.85, 1.35, sz * 3.5, 1.25, 1.35, dark, accHex)
			end
		end
		P("Body", "Block", { 5.2, 1.05, 10.6 }, { 0, 1.35, 0 }, colHex, "Metal")
		P("Splitter", "Block", { 5.5, 0.16, 1.0 }, { 0, 0.72, -5.25 }, dark, "SmoothPlastic")
		P("SplitterLip", "Block", { 5.55, 0.08, 0.10 }, { 0, 0.72, -5.75 }, cyan, "Neon")
		P("Hood", "Wedge", { 4.8, 0.68, 3.8 }, { 0, 2.20, -3.2 }, colHex, "Metal")
		P("Windshield", "Wedge", { 4.2, 1.35, 2.0 }, { 0, 2.75, -0.7 }, glass, "Glass", nil, 0.32)
		P("Roof", "Block", { 4.2, 0.32, 2.2 }, { 0, 3.28, 1.35 }, darkBody, "Metal")
		P("RearSlope", "Wedge", { 4.2, 1.25, 2.4 }, { 0, 2.80, 3.55 }, darkBody, "Metal", { 0, 180, 0 })
		P("SideGlassL", "Block", { 0.12, 0.95, 2.1 }, { 2.08, 2.75, 1.3 }, glass, "Glass", nil, 0.32)
		P("SideGlassR", "Block", { 0.12, 0.95, 2.1 }, { -2.08, 2.75, 1.3 }, glass, "Glass", nil, 0.32)
		for _, sx in { -1, 1 } do
			P("SideStripe" .. sx, "Block", { 0.08, 0.22, 8.8 }, { sx * 2.63, 1.35, 0 }, "#ffffff", "Neon")
			P("Underglow" .. sx, "Block", { 0.12, 0.08, 8.2 }, { sx * 2.50, 0.76, 0 }, cyan, "Neon")
			P("WingPost" .. sx, "Block", { 0.22, 1.15, 0.34 }, { sx * 1.65, 2.85, 4.65 }, dark, "Metal")
			P("Headlight" .. sx, "Block", { 1.2, 0.28, 0.16 }, { sx * 1.75, 1.62, -5.32 }, headlight, "Neon")
			P("Taillight" .. sx, "Block", { 1.4, 0.28, 0.16 }, { sx * 1.65, 1.65, 5.32 }, red, "Neon")
			P("Exhaust" .. sx, "Cylinder", { 0.45, 0.42, 0.42 }, { sx * 0.95, 1.05, 5.35 }, chrome, "Metal", { 0, 90, 0 })
		end
		P("Wing", "Block", { 5.4, 0.18, 1.15 }, { 0, 3.45, 4.65 }, dark, "SmoothPlastic", { -8, 0, 0 })
	else -- monster
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				addWheel("W" .. sx .. sz, sx * 3.55, 2.6, sz * 3.9, 2.0, 2.6, steel, "#ff8c00")
			end
		end
		P("SubFrame", "Block", { 3.6, 1.15, 9.8 }, { 0, 3.15, 0 }, dark, "Metal")
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				P("Strut" .. sx .. sz, "Block", { 0.35, 2.1, 0.35 }, { sx * 2.1, 2.7, sz * 3.4 }, "#ff8c00", "Metal", { 0, 0, -sx * 24 })
			end
		end
		P("Body", "Block", { 5.6, 1.5, 11.4 }, { 0, 4.55, 0 }, colHex, "SmoothPlastic")
		P("Cab", "Block", { 5.0, 0.42, 4.0 }, { 0, 7.25, -0.75 }, colHex, "SmoothPlastic")
		P("CabGlass", "Block", { 4.8, 1.95, 3.7 }, { 0, 6.20, -0.75 }, glass, "Glass", nil, 0.35)
		P("Windshield", "Wedge", { 4.8, 1.95, 1.15 }, { 0, 6.20, -3.15 }, glass, "Glass", nil, 0.35)
		P("BedRailL", "Block", { 0.45, 0.65, 4.2 }, { 2.58, 5.62, 3.55 }, darkBody, "SmoothPlastic")
		P("BedRailR", "Block", { 0.45, 0.65, 4.2 }, { -2.58, 5.62, 3.55 }, darkBody, "SmoothPlastic")
		P("BedRailBack", "Block", { 5.6, 0.65, 0.45 }, { 0, 5.62, 5.45 }, darkBody, "SmoothPlastic")
		P("Bumper", "Block", { 5.6, 0.75, 0.65 }, { 0, 3.95, -5.95 }, chrome, "Metal")
		P("LightBar", "Block", { 4.2, 0.35, 0.38 }, { 0, 7.62, -2.15 }, dark, "Metal")
		for i = -2, 2 do
			P("RoofPod" .. i, "Block", { 0.48, 0.28, 0.14 }, { i * 0.84, 7.62, -2.38 }, headlight, "Neon")
		end
		for _, sx in { -1, 1 } do
			P("FlameStripe" .. sx, "Block", { 0.08, 0.58, 9.6 }, { sx * 2.83, 4.55, 0 }, "#ff8c00", "Neon")
			P("Headlight" .. sx, "Block", { 0.95, 0.48, 0.16 }, { sx * 1.9, 4.75, -5.76 }, headlight, "Neon")
			P("Taillight" .. sx, "Block", { 0.85, 0.48, 0.16 }, { sx * 2.0, 4.75, 5.76 }, red, "Neon")
		end
	end

	return { id = v.Id, title = v.Name, parts = parts }
end

local function savedPaint(v: any): any
	local s = ctx.Snapshot
	return s and s.VehiclePaint and s.VehiclePaint[v.Id] or {}
end

local function buildPreviewEntry(v: any, paint: any): PreviewEntry?
	if not ModelSpec then
		return nil
	end
	local colors = VehiclePaint.Colors(v, paint)
	local glows: { any } = {}
	local function addGlow(dims: any, z: number)
		if colors.Glow then
			for _, ps in VehiclePaint.GlowParts(dims, colors.Glow) do
				ps.p[3] += z
				table.insert(glows, ps)
			end
		end
	end
	local spec: any = nil
	-- Te same modele co jeżdżące auta (Models/Cars/Drive*.luau przez ModelLibrary.DriveSpec, jak VehicleService).
	if ModelLibrary and ModelLibrary.DriveSpec then
		local ok, res = pcall(ModelLibrary.DriveSpec, v.Id, colors.Body, colors.Accent, colors.Rims)
		if ok and type(res) == "table" and type(res.parts) == "table" then
			spec = res
			addGlow(res.dims, 0)
			if v.Trailer and ModelLibrary.DriveTrailerSpec then
				local okTr, trSpec = pcall(ModelLibrary.DriveTrailerSpec, v.Id, colors.Body, colors.Accent, 11.5, colors.Rims)
				if okTr and type(trSpec) == "table" and type(trSpec.parts) == "table" then
					local zOff = ((res.meta and res.meta.hitchZ) or 4.80) - ((trSpec.meta and trSpec.meta.kingpinZ) or -5.20)
					local combined = { id = tostring(v.Id) .. "_preview", title = v.Name, parts = table.clone(res.parts) }
					for _, ps in trSpec.parts do
						local copy = table.clone(ps)
						copy.p = { ps.p[1], ps.p[2], ps.p[3] + zOff }
						table.insert(combined.parts, copy)
					end
					spec = combined
					addGlow(trSpec.dims, zOff)
				end
			end
		elseif not ok then
			warn("[Garage] DriveSpec failed for " .. tostring(v.Id) .. ": " .. tostring(res))
		end
	end
	if not spec then
		spec = buildCustomPreviewSpec({ Id = v.Id, Name = v.Name, Color = colors.Body, AccentColor = colors.Accent, RimColor = colors.Rims })
		addGlow(VehiclePaint.ScooterDims, 0)
	end

	local okBuild, model = pcall(ModelSpec.Build, spec, {
		origin = CFrame.new(),
		anchored = true,
		name = "Preview_" .. tostring(v.Id),
	})
	if not okBuild or typeof(model) ~= "Instance" or not model:IsA("Model") then
		return nil
	end

	local cf, ext = model:GetBoundingBox()
	local bottomY = cf.Position.Y - ext.Y / 2
	local pivot = Instance.new("Part")
	pivot.Name = "ShowroomPivot"
	pivot.Size = Vector3.new(0.2, 0.2, 0.2)
	pivot.Transparency = 1
	pivot.CanCollide = false
	pivot.CanQuery = false
	pivot.CanTouch = false
	pivot.Anchored = true
	pivot.CFrame = CFrame.new(cf.Position.X, bottomY, cf.Position.Z)
	pivot.Parent = model
	model.PrimaryPart = pivot
	model.WorldPivot = pivot.CFrame
	if #glows > 0 then -- after the bounding box: the neon must not move the camera
		local okGlow, glow = pcall(ModelSpec.Build, { id = "glow", parts = glows }, { origin = CFrame.new(), anchored = true, name = "PaintGlow" })
		if okGlow then
			glow.Parent = model
		end
	end

	local accent = colors.Glow or colors.Accent or (if v.Id == "rocket" or v.Id == "getaway" then Theme.Colors.Cyan else colors.Body) or Theme.Colors.Cyan
	return {
		model = model,
		ext = ext,
		accent = accent,
		paint = table.clone(paint),
	}
end

----------------------------------------------------------------------
-- Feature chips & formatting helpers
----------------------------------------------------------------------
local function getChips(v: any): { { text: string, color: Color3 } }
	local chips = {}
	if v.Tag then -- newer cars describe themselves in Config.VehicleList
		local ab = Config.VehicleAbilities[v.Ability]
		table.insert(chips, { text = v.Tag, color = Theme.Colors.Cyan })
		table.insert(chips, { text = ab.Emoji .. " " .. ab.Text, color = Theme.Colors.Pink })
		if v.CargoSlots then
			table.insert(chips, { text = ("🎭 %d CARGO"):format(v.CargoSlots), color = Theme.Colors.Orange })
		end
	elseif v.Id == "rocket" then
		table.insert(chips, { text = "🔥 NITRO", color = Theme.Colors.Pink })
		table.insert(chips, { text = "💨 DRIFT", color = Theme.Colors.Orange })
		table.insert(chips, { text = "⭐ GAME PASS", color = Theme.Colors.Yellow })
	elseif v.Trailer then
		table.insert(chips, { text = "🚛 TRAILER", color = Theme.Colors.Cyan })
		table.insert(chips, { text = ("🎭 %d CARGO"):format(v.CargoSlots or 6), color = Theme.Colors.Pink })
		table.insert(chips, { text = "💨 DRIFT", color = Theme.Colors.Orange })
	elseif v.BodyStyle == "vlog" then
		table.insert(chips, { text = "🎥 VLOG", color = Theme.Colors.Pink })
		table.insert(chips, { text = "💨 DRIFT", color = Theme.Colors.Orange })
	elseif v.BodyStyle == "tuner" then
		table.insert(chips, { text = "🏁 TUNER", color = Theme.Colors.Cyan })
		table.insert(chips, { text = "💨 DRIFT", color = Theme.Colors.Orange })
	elseif v.Id == "scooter" then
		table.insert(chips, { text = "🆓 STARTER", color = Theme.Colors.Green })
		table.insert(chips, { text = "⚡ AGILE", color = Theme.Colors.Cyan })
	elseif v.Id == "van" then
		table.insert(chips, { text = "🎥 CONTENT VAN", color = Theme.Colors.Pink })
		table.insert(chips, { text = ("🎭 %d CARGO"):format(v.CargoSlots or 3), color = Theme.Colors.Cyan })
		table.insert(chips, { text = "💨 DRIFT", color = Theme.Colors.Orange })
	elseif v.Id == "sports" then
		table.insert(chips, { text = "⚡ HYPER", color = Theme.Colors.Yellow })
		table.insert(chips, { text = "💨 DRIFT", color = Theme.Colors.Orange })
	elseif v.Id == "monster" then
		table.insert(chips, { text = "🦖 MONSTER", color = Theme.Colors.Green })
		table.insert(chips, { text = ("🎭 %d CARGO"):format(v.CargoSlots or 2), color = Theme.Colors.Cyan })
		table.insert(chips, { text = "💨 DRIFT", color = Theme.Colors.Orange })
	end
	return chips
end

local function perkSummary(v: any): string
	local driftHint = if Theme.IsTouch() then "Drift" else "Drift (Ctrl)"
	if v.Perk then
		local ab = Config.VehicleAbilities[v.Ability]
		return ("%s %s%s • %s"):format(ab.Emoji, ab.Text, if Theme.IsTouch() then "" else " (Shift)", v.Perk)
	elseif v.Id == "rocket" then
		local nitroHint = if Theme.IsTouch() then "Nitro Boost" else "Nitro (Shift)"
		return "🚀 Fastest ride • " .. nitroHint .. " • " .. driftHint
	elseif v.BodyStyle == "vlog" then
		return "🎥 Custom Vlog Hatch • Smooth handling • " .. driftHint
	elseif v.BodyStyle == "tuner" then
		return "🏁 Street Tuner bodykit • Quick boost • " .. driftHint
	elseif v.Id == "scooter" then
		return "🛴 Unlocked for free • Tight turn radius"
	elseif v.Trailer then
		return "🚛 Articulated cyber heist cage • Massive haul • " .. driftHint
	elseif (v.CargoSlots or 0) > 0 then
		return "📦 Roof/bed stolen loot mounts • " .. driftHint
	end
	return "🏎️ High top speed & tight cornering • " .. driftHint
end

local maxSpeed, maxTorque, maxCrates = 1, 1, 1
for _, v in vehicles do
	maxSpeed = math.max(maxSpeed, v.MaxSpeed or 1)
	maxTorque = math.max(maxTorque, v.Torque or 1)
	maxCrates = math.max(maxCrates, v.CrateSlots or 1)
end

----------------------------------------------------------------------
-- Showroom camera & turntable synchronization
----------------------------------------------------------------------
local function updateCamera()
	if not currentPreview or not viewport or not camera then
		return
	end
	local ext = currentPreview.ext
	local abs = viewport.AbsoluteSize
	local aspect = if abs.X > 1 and abs.Y > 1 then abs.X / abs.Y else 1.1
	local fovRad = math.rad(camera.FieldOfView)
	local tanHalfV = math.tan(fovRad / 2)
	local maxHoriz = math.max(ext.X, ext.Z)
	local distH = (maxHoriz * 0.58) / math.max(0.28, aspect * tanHalfV)
	local distV = (ext.Y * 0.68) / tanHalfV
	local dist = math.max(distH, distV, ext.Magnitude * 0.7) * 1.14
	local focus = Vector3.new(0, ext.Y * 0.42, 0)
	local dir = Vector3.new(0.76, 0.34, -0.82).Unit
	camera.CFrame = CFrame.lookAt(focus + dir * dist, focus)
end

local function updatePedestal(ext: Vector3, accent: Color3)
	if not pedestalBase then
		return
	end
	local diameter = math.clamp(math.max(ext.X, ext.Z) * 1.18 + 2.2, 8.5, 33)
	pedestalBase.Size = Vector3.new(0.45, diameter, diameter)
	pedestalBase.CFrame = CFrame.new(0, -0.25, 0) * CFrame.Angles(0, 0, math.rad(90))

	pedestalOuter.Size = Vector3.new(0.14, diameter + 0.5, diameter + 0.5)
	pedestalOuter.CFrame = CFrame.new(0, -0.22, 0) * CFrame.Angles(0, 0, math.rad(90))
	pedestalOuter.Color = accent

	pedestalInner.Size = Vector3.new(0.08, diameter * 0.72, diameter * 0.72)
	pedestalInner.CFrame = CFrame.new(0, -0.02, 0) * CFrame.Angles(0, 0, math.rad(90))
end

local function refresh()
	if #vehicles == 0 then
		return
	end
	local v = vehicles[currentIdx]
	local s = ctx.Snapshot
	local hasGarage = ctx.HasBuildingKind("Garage")
	local isOwned = owns(s, v)

	counterPillLabel.Text = string.format("%d / %d", currentIdx, #vehicles)
	navCounterLabel.Text = string.format("%d / %d", currentIdx, #vehicles)

	if isOwned then
		stageBadge.BackgroundColor3 = Theme.Colors.GreenDark
		stageBadgeLabel.Text = "✅ OWNED"
		stageBadgeLabel.TextColor3 = Theme.Colors.White
	elseif v.GamePass then
		stageBadge.BackgroundColor3 = Theme.Colors.Purple
		stageBadgeLabel.Text = "⭐ GAME PASS"
		stageBadgeLabel.TextColor3 = Theme.Colors.Yellow
	elseif v.RequiresGarage and not hasGarage then
		stageBadge.BackgroundColor3 = Theme.Colors.Orange
		stageBadgeLabel.Text = "🔒 LOCKED"
		stageBadgeLabel.TextColor3 = Theme.Colors.White
	else
		stageBadge.BackgroundColor3 = Color3.fromRGB(22, 46, 78)
		stageBadgeLabel.Text = "🚗 SHOWROOM"
		stageBadgeLabel.TextColor3 = Theme.Colors.Cyan
	end

	nameLabel.Text = v.Name

	-- Rebuild feature chips
	for _, child in chipsRow:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	for i, chip in getChips(v) do
		local cFrame = Theme.new("Frame", {
			BackgroundColor3 = Theme.Darken(chip.color, 0.55),
			Size = UDim2.fromOffset(0, 22),
			AutomaticSize = Enum.AutomaticSize.X,
			LayoutOrder = i,
			Parent = chipsRow,
		})
		Theme.Corner(cFrame, 7)
		Theme.Stroke(cFrame, chip.color, 1.5)
		Theme.new("UIPadding", { PaddingLeft = UDim.new(0, 7), PaddingRight = UDim.new(0, 7), Parent = cFrame })
		Theme.Label({
			Text = chip.text,
			TextSize = 11,
			Font = Theme.FontBold,
			TextColor3 = Theme.Lighten(chip.color, 0.35),
			TextStrokeTransparency = 0.3,
			TextWrapped = false,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 22),
			Parent = cFrame,
		})
	end

	-- Bars
	Theme.Tween(speedFill, 0.22, { Size = UDim2.fromScale(math.clamp((v.MaxSpeed or 0) / maxSpeed, 0.06, 1), 1) })
	speedValue.Text = string.format("%d SPD", v.MaxSpeed or 0)

	Theme.Tween(powerFill, 0.22, { Size = UDim2.fromScale(math.clamp((v.Torque or 0) / maxTorque, 0.06, 1), 1) })
	powerValue.Text = Config.FormatNumber(v.Torque or 0)

	local crateSlots = v.CrateSlots or 1
	Theme.Tween(trunkFill, 0.22, { Size = UDim2.fromScale(math.clamp(crateSlots / maxCrates, 0.1, 1), 1) })
	trunkLabel.Text = string.format("📦 TRUNK: %d %s", crateSlots, if crateSlots == 1 then "CRATE" else "CRATES")

	local cargoSlots = v.CargoSlots or 0
	if cargoSlots > 0 then
		cargoRow.BackgroundColor3 = Color3.fromRGB(26, 44, 72)
		cargoLabel.Text = string.format("🎭 STOLEN CARGO: %d %s", cargoSlots, if cargoSlots == 1 then "SLOT" else "SLOTS")
		cargoLabel.TextColor3 = Theme.Colors.Cyan
	else
		cargoRow.BackgroundColor3 = Theme.Colors.Dark
		cargoLabel.Text = "🎭 STOLEN CARGO: NONE (CRATES ONLY)"
		cargoLabel.TextColor3 = Theme.Colors.SubText
	end

	perkLabel.Text = perkSummary(v)

	-- Price + Primary CTA
	paintBtn.Visible = isOwned
	ctaBtn.Size = UDim2.new(if isOwned then 0.6 else 1, if isOwned then -4 else 0, 0, 52)
	if isOwned then
		priceTagLabel.Text = "STATUS"
		priceLabel.Text = if ctx.LastVehicle == v.Id then "LAST DRIVEN" else "IN GARAGE"
		priceLabel.TextColor3 = Theme.Colors.Green
		ctaBtn.Text = "SPAWN" .. (if Theme.IsTouch() then "" else " [F]")
		Theme.SetButtonColor(ctaBtn, Theme.Colors.Blue)
		ctaStroke.Color = Theme.Colors.Cyan
		statusLabel.Text = if ctx.LastVehicle == v.Id then "✅ Ready to deploy (F)" else "✅ Owned • Click to spawn!"
		statusLabel.TextColor3 = Theme.Colors.Green
	elseif v.GamePass then
		local pass = Config.GamePasses[v.GamePass]
		local live = s and type(s.LivePrices) == "table" and type(s.LivePrices.Passes) == "table" and s.LivePrices.Passes[v.GamePass] or nil
		local price = if type(live) == "number" and live > 0 then live else (pass and pass.Price or "?")
		priceTagLabel.Text = "GAME PASS"
		priceLabel.Text = "R$ " .. tostring(price)
		priceLabel.TextColor3 = Theme.Colors.Yellow
		ctaBtn.Text = "BUY PASS • R$ " .. tostring(price)
		Theme.SetButtonColor(ctaBtn, Theme.Colors.Robux)
		ctaStroke.Color = Theme.Colors.Yellow
		statusLabel.Text = "⭐ Unlocks permanently across all servers!"
		statusLabel.TextColor3 = Theme.Colors.Yellow
	elseif v.RequiresGarage and not hasGarage then
		priceTagLabel.Text = "PRICE"
		priceLabel.Text = Theme.Money(v.Price)
		priceLabel.TextColor3 = Theme.Colors.Orange
		ctaBtn.Text = "🔒 NEED GARAGE"
		Theme.SetButtonColor(ctaBtn, Theme.Colors.Grey)
		ctaStroke.Color = Theme.Colors.Orange
		statusLabel.Text = "🔒 Build a Garage on your plot to unlock!"
		statusLabel.TextColor3 = Theme.Colors.Orange
	else
		local afford = s and (s.Cash or 0) >= v.Price
		priceTagLabel.Text = "PRICE"
		priceLabel.Text = if (v.Price or 0) <= 0 then "FREE" else Theme.Money(v.Price)
		priceLabel.TextColor3 = if afford then Theme.Colors.Cash else Theme.Colors.White
		ctaBtn.Text = "BUY • " .. Theme.Money(v.Price)
		Theme.SetButtonColor(ctaBtn, if afford then Theme.Colors.Green else Theme.Colors.Grey)
		ctaStroke.Color = if afford then Theme.Colors.Cash else Theme.Colors.Dark
		statusLabel.Text = if afford
			then "💸 Ready to buy now!"
			else "Need " .. Theme.Money(v.Price - (s and s.Cash or 0)) .. " more cash"
		statusLabel.TextColor3 = if afford then Theme.Colors.Green else Theme.Colors.SubText
	end

	-- Indicator dots
	for i, dot in dotButtons do
		local active = i == currentIdx
		local dotOwned = owns(s, dot.v)
		local targetW = if active then 32 else 14
		Theme.Tween(dot.btn, 0.14, { Size = UDim2.fromOffset(targetW, 12) })
		if active then
			dot.btn.BackgroundColor3 = Theme.Colors.Cyan
			dot.stroke.Color = Theme.Colors.White
			dot.stroke.Thickness = 2
		elseif dotOwned then
			dot.btn.BackgroundColor3 = Theme.Colors.Green
			dot.stroke.Color = Theme.Colors.Dark
			dot.stroke.Thickness = 1.5
		elseif dot.v.GamePass then
			dot.btn.BackgroundColor3 = Theme.Colors.Yellow
			dot.stroke.Color = Theme.Colors.Dark
			dot.stroke.Thickness = 1.5
		else
			dot.btn.BackgroundColor3 = dot.v.Color or Theme.Colors.Grey
			dot.stroke.Color = Theme.Colors.Dark
			dot.stroke.Thickness = 1.5
		end
	end
end

-- Shows the current car with the paint being tried on, or the saved one. Rebuilds only when the colours changed.
local function syncPreview()
	local v = vehicles[currentIdx]
	local paint = draft or savedPaint(v)
	local entry: PreviewEntry? = previewCache[v.Id]
	if entry and not VehiclePaint.Same(entry.paint, paint) then
		entry.model:Destroy()
		previewCache[v.Id] = nil
		entry = nil
	end
	if not entry then
		entry = buildPreviewEntry(v, paint)
		if entry then
			previewCache[v.Id] = entry
		end
	end
	if entry == currentPreview then
		return
	end
	if currentPreview then
		currentPreview.model.Parent = nil
	end
	currentPreview = entry
	if entry then
		entry.model.Parent = worldModel
		entry.model:PivotTo(CFrame.Angles(0, spinAngle, 0))
		updatePedestal(entry.ext, entry.accent)
		updateCamera()
	end
end

local function selectIndex(idx: number)
	if #vehicles == 0 then
		return
	end
	currentIdx = ((idx - 1) % #vehicles) + 1
	syncPreview()
	refresh()
end

----------------------------------------------------------------------
-- Paint shop
----------------------------------------------------------------------
local function refreshPaint()
	statsCard.Visible = draft == nil and not hornOpen
	hornCard.Visible = hornOpen
	hornBtn.Visible = draft == nil and not hornOpen
	if hornOpen then
		refreshHorns()
	end
	paintCard.Visible = draft ~= nil
	for _, part in carouselParts do
		part.Visible = draft == nil
	end
	if not draft then
		return
	end
	local v = vehicles[currentIdx]
	local saved = savedPaint(v)
	for id, btn in slotButtons do
		Theme.SetButtonColor(btn, if id == paintSlot then Theme.Colors.Cyan else Theme.Colors.Grey)
	end
	for _, sw in swatches do
		sw.btn.Visible = sw.id == nil or VehiclePaint.Allowed(paintSlot, sw.id)
		local on = draft[paintSlot] == sw.id
		sw.stroke.Color = if on then Theme.Colors.White else Theme.Colors.Dark
		sw.stroke.Thickness = if on then 5 else 2
		if sw.id == nil then
			sw.btn.Text = if paintSlot == "Glow" then "OFF" else "STOCK"
		end
	end
	local price = if draft.Glow and not saved.GlowOwned then VehiclePaint.GlowPrice(v) else 0
	local changed = not VehiclePaint.Same(draft, saved)
	if price > 0 then
		paintNote.Text = "Neon: pay once, then every color is free"
	elseif paintSlot == "Glow" and not saved.GlowOwned then
		paintNote.Text = "Neon for this car: " .. Theme.Money(VehiclePaint.GlowPrice(v)) .. " once"
	else
		paintNote.Text = if changed then "Looks good? Save it!" else "Tap a color to try it"
	end
	saveBtn.Text = if not changed then "SAVED" elseif price > 0 then "SAVE • " .. Theme.Money(price) else "SAVE"
	Theme.SetButtonEnabled(saveBtn, changed)
end

local function setDraft(paint: any)
	draft = paint
	syncPreview()
	refreshPaint()
end

local function savePaint()
	local v = vehicles[currentIdx]
	local s = ctx.Snapshot
	local price = if draft.Glow and not savedPaint(v).GlowOwned then VehiclePaint.GlowPrice(v) else 0
	if price > (s and s.Cash or 0) then
		ctx.Toast("Not enough cash for the neon! Need " .. Theme.Money(price - (s and s.Cash or 0)) .. " more.", Theme.Colors.Red)
		return
	end
	ctx.Fire("PaintVehicle", v.Id, draft)
end

local function randomPaint()
	local new = { Glow = draft.Glow } -- never adds the paid neon on its own
	for _, slot in VehiclePaint.Slots do
		if slot.Id ~= "Glow" or new.Glow then
			repeat
				new[slot.Id] = VehiclePaint.ColorList[math.random(#VehiclePaint.ColorList)].Id
			until VehiclePaint.Allowed(slot.Id, new[slot.Id])
		end
	end
	setDraft(new)
end

local function buildPaintCard(parent: Instance)
	paintCard = Theme.new("Frame", {
		Name = "PaintCard",
		BackgroundColor3 = Theme.Colors.Card,
		Position = UDim2.new(0.58, 6, 0, 0),
		Size = UDim2.new(0.42, -6, 1, 0),
		Visible = false,
		Parent = parent,
	})
	Theme.Corner(paintCard, 18)
	Theme.Stroke(paintCard, Theme.Colors.Dark, 3.5)
	Theme.Gradient(paintCard, Theme.Colors.CardLight, Theme.Colors.Bg, 90)
	Theme.Padding(paintCard, 12)

	local tabs = Theme.new("Frame", { Name = "Slots", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 42), Parent = paintCard })
	for i, slot in VehiclePaint.Slots do
		slotButtons[slot.Id] = Theme.Button({
			Name = slot.Id,
			Text = slot.Text,
			TextSize = 15,
			Position = UDim2.new((i - 1) / 4, 2, 0, 0),
			Size = UDim2.new(0.25, -4, 1, 0),
			Parent = tabs,
			Callback = function()
				paintSlot = slot.Id
				refreshPaint()
			end,
		})
	end

	local grid = Theme.new("Frame", {
		Name = "Colors",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(4, 54),
		Size = UDim2.new(1, -8, 1, -196),
		Parent = paintCard,
	})
	Theme.new("UIGridLayout", {
		CellSize = UDim2.new(0.2, -8, 0.25, -8),
		CellPadding = UDim2.fromOffset(10, 10),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = grid,
	})
	local function swatch(order: number, id: string?, color: Color3)
		local btn: TextButton = Theme.new("TextButton", {
			Name = id or "Stock",
			AutoButtonColor = false,
			BackgroundColor3 = color,
			Text = "",
			Font = Theme.FontTitle,
			TextSize = 14,
			TextColor3 = Theme.Colors.White,
			LayoutOrder = order,
			Parent = grid,
		})
		Theme.Corner(btn, 12)
		table.insert(swatches, { btn = btn, stroke = Theme.Stroke(btn, Theme.Colors.Dark, 2), id = id })
		btn.Activated:Connect(function()
			Theme.PlaySound("Click", 0.4)
			local new = table.clone(draft)
			new[paintSlot] = id
			setDraft(new)
		end)
	end
	swatch(0, nil, Theme.Colors.Grey)
	for i, c in VehiclePaint.ColorList do
		swatch(i, c.Id, Color3.fromHex(c.Hex))
	end

	paintNote = Theme.Label({
		Name = "PaintNote",
		TextSize = 14,
		TextWrapped = false,
		TextColor3 = Theme.Colors.SubText,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 0, 1, -112),
		Size = UDim2.new(1, 0, 0, 22),
		Parent = paintCard,
	})
	Theme.Button({
		Name = "Random",
		Text = "🎲 RANDOM",
		Color = Theme.Colors.Purple,
		TextSize = 18,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, 0, 1, -60),
		Size = UDim2.new(0.5, -4, 0, 46),
		Parent = paintCard,
		Callback = randomPaint,
	})
	Theme.Button({
		Name = "Back",
		Text = "BACK",
		Color = Theme.Colors.Grey,
		TextSize = 18,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 0, 1, -60),
		Size = UDim2.new(0.5, -4, 0, 46),
		Parent = paintCard,
		Callback = function()
			setDraft(nil)
			refresh()
		end,
	})
	saveBtn = Theme.Button({
		Name = "Save",
		Text = "SAVE",
		TextSize = 21,
		Radius = 14,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 52),
		Parent = paintCard,
		Callback = savePaint,
	})
end

local function stepIndex(delta: number)
	if draft then -- another car would throw the picked colours away
		return
	end
	Theme.PlaySound("Tick", 0.3, 1.1)
	selectIndex(currentIdx + delta)
end

-- Spawn last used vehicle, or best owned one
function Garage.SpawnLast()
	local s = ctx.Snapshot
	local id = ctx.LastVehicle
	if id then
		local v = Config.Vehicles[id]
		if not v or not owns(s, v) then
			id = nil
		end
	end
	if not id then
		local best, bestSpeed = nil, -1
		for _, v in Config.VehicleList do
			if owns(s, v) and v.MaxSpeed > bestSpeed then
				best, bestSpeed = v.Id, v.MaxSpeed
			end
		end
		id = best
	end
	if not id then
		ctx.Toast("You don't own a vehicle yet. Open the Garage (G)!", Theme.Colors.Orange)
		return
	end
	ctx.LastVehicle = id
	ctx.Fire("SpawnVehicle", id)
end

function Garage.Init(c: any)
	ctx = c
	panel = Theme.Panel(ctx.Gui, { Title = "🚗 GARAGE", Color = Theme.Colors.Cyan, Width = 920, Height = 590, ShowCash = true })
	ctx.RegisterPanel("Garage", panel)

	local content = panel.Content

	-- Main split row: left 3D showroom + right stats card
	local mainRow = Theme.new("Frame", {
		Name = "ShowroomMain",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 1, -44),
		Parent = content,
	})

	-- Left 3D Showroom Stage
	local showroom = Theme.new("Frame", {
		Name = "ShowroomStage",
		BackgroundColor3 = Color3.fromRGB(11, 14, 28),
		Size = UDim2.new(0.58, -6, 1, 0),
		ClipsDescendants = true,
		Parent = mainRow,
	})
	Theme.Corner(showroom, 18)
	Theme.Stroke(showroom, Color3.fromRGB(0, 210, 255), 2.5, 0.2)
	Theme.Gradient(showroom, Color3.fromRGB(22, 28, 56), Color3.fromRGB(8, 10, 20), 90)

	-- Ambient floor spotlight glow behind the 3D viewport
	local glowBackdrop = Theme.new("Frame", {
		Name = "StageGlow",
		BackgroundColor3 = Color3.fromRGB(0, 210, 255),
		BackgroundTransparency = 0.86,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.62),
		Size = UDim2.fromScale(0.76, 0.42),
		ZIndex = 1,
		Parent = showroom,
	})
	Theme.Corner(glowBackdrop, 999)

	-- ViewportFrame + WorldModel + Camera + Turntable Pedestal
	viewport = Theme.new("ViewportFrame", {
		Name = "ShowroomViewport",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Ambient = Color3.fromRGB(170, 180, 215),
		LightColor = Color3.fromRGB(255, 252, 246),
		LightDirection = Vector3.new(-0.8, -1.3, -0.9),
		ZIndex = 3,
		Parent = showroom,
	})
	worldModel = Instance.new("WorldModel")
	worldModel.Name = "ShowroomWorld"
	worldModel.Parent = viewport

	camera = Instance.new("Camera")
	camera.Name = "ShowroomCamera"
	camera.FieldOfView = 34
	camera.Parent = viewport
	viewport.CurrentCamera = camera

	local pedModel = Instance.new("Model")
	pedModel.Name = "TurntablePedestal"
	pedModel.Parent = worldModel

	pedestalBase = Instance.new("Part")
	pedestalBase.Name = "PedestalBase"
	pedestalBase.Shape = Enum.PartType.Cylinder
	pedestalBase.Color = Color3.fromRGB(18, 22, 38)
	pedestalBase.Material = Enum.Material.Metal
	pedestalBase.TopSurface = Enum.SurfaceType.Smooth
	pedestalBase.BottomSurface = Enum.SurfaceType.Smooth
	pedestalBase.Anchored = true
	pedestalBase.Parent = pedModel

	pedestalOuter = Instance.new("Part")
	pedestalOuter.Name = "PedestalOuterNeon"
	pedestalOuter.Shape = Enum.PartType.Cylinder
	pedestalOuter.Color = Theme.Colors.Cyan
	pedestalOuter.Material = Enum.Material.Neon
	pedestalOuter.Anchored = true
	pedestalOuter.Parent = pedModel

	pedestalInner = Instance.new("Part")
	pedestalInner.Name = "PedestalInnerNeon"
	pedestalInner.Shape = Enum.PartType.Cylinder
	pedestalInner.Color = Color3.fromRGB(255, 40, 200)
	pedestalInner.Material = Enum.Material.Neon
	pedestalInner.Anchored = true
	pedestalInner.Parent = pedModel

	viewport:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateCamera)

	-- Top stage overlays: counter pill + status badge
	local counterPill = Theme.new("Frame", {
		BackgroundColor3 = Theme.Colors.Dark,
		BackgroundTransparency = 0.2,
		Position = UDim2.fromOffset(12, 12),
		Size = UDim2.fromOffset(72, 28),
		ZIndex = 6,
		Parent = showroom,
	})
	Theme.Corner(counterPill, 10)
	Theme.Stroke(counterPill, Theme.Colors.Cyan, 1.5, 0.3)
	counterPillLabel = Theme.Label({
		Text = "1 / 8",
		TextSize = 14,
		Font = Theme.FontBold,
		TextColor3 = Theme.Colors.Cyan,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 7,
		Parent = counterPill,
	})

	stageBadge = Theme.new("Frame", {
		BackgroundColor3 = Theme.Colors.Dark,
		BackgroundTransparency = 0.15,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 12),
		Size = UDim2.fromOffset(118, 28),
		ZIndex = 6,
		Parent = showroom,
	})
	Theme.Corner(stageBadge, 10)
	Theme.Stroke(stageBadge, Theme.Colors.Dark, 2)
	stageBadgeLabel = Theme.Label({
		Text = "",
		TextSize = 12,
		Font = Theme.FontBold,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 7,
		Parent = stageBadge,
	})

	-- Left / Right Carousel Arrows flanking the showroom
	local prevBtn = Theme.Button({
		Name = "PrevButton",
		Text = "◀",
		Color = Color3.fromRGB(26, 36, 68),
		TextColor = Theme.Colors.Cyan,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 10, 0.5, 0),
		Size = UDim2.fromOffset(44, 62),
		TextSize = 24,
		Radius = 14,
		StrokeThickness = 2.5,
		ZIndex = 7,
		Parent = showroom,
		Callback = function()
			stepIndex(-1)
		end,
	})
	local prevStroke = prevBtn:FindFirstChild("Stroke") :: UIStroke?
	if prevStroke then
		prevStroke.Color = Theme.Colors.Cyan
	end

	local nextBtn = Theme.Button({
		Name = "NextButton",
		Text = "▶",
		Color = Color3.fromRGB(26, 36, 68),
		TextColor = Theme.Colors.Cyan,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -10, 0.5, 0),
		Size = UDim2.fromOffset(44, 62),
		TextSize = 24,
		Radius = 14,
		StrokeThickness = 2.5,
		ZIndex = 7,
		Parent = showroom,
		Callback = function()
			stepIndex(1)
		end,
	})
	local nextStroke = nextBtn:FindFirstChild("Stroke") :: UIStroke?
	if nextStroke then
		nextStroke.Color = Theme.Colors.Cyan
	end

	if not Theme.IsTouch() then
		carouselParts[1] = Theme.Label({
			Text = "◀ / ▶ or A / D to browse",
			TextSize = 12,
			Font = Theme.FontBody,
			TextColor3 = Theme.Colors.SubText,
			TextTransparency = 0.25,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -8),
			Size = UDim2.new(1, -24, 0, 18),
			ZIndex = 6,
			Parent = showroom,
		})
	end

	-- Right Stats & Action Card
	buildPaintCard(mainRow)
	local function openHorns(open: boolean)
		hornOpen = open
		refreshPaint()
	end
	hornCard, refreshHorns = HornPicker.Build(ctx, mainRow, function()
		openHorns(false)
	end)
	hornBtn = Theme.Button({
		Name = "HornButton",
		Text = "📢 HORN",
		Color = Theme.Colors.Orange,
		TextSize = 17,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 12, 1, -12),
		Size = UDim2.fromOffset(116, 46),
		ZIndex = 7,
		Parent = showroom,
		Callback = function()
			openHorns(true)
		end,
	})
	statsCard = Theme.new("Frame", {
		Name = "StatsCard",
		BackgroundColor3 = Theme.Colors.Card,
		Position = UDim2.new(0.58, 6, 0, 0),
		Size = UDim2.new(0.42, -6, 1, 0),
		Parent = mainRow,
	})
	Theme.Corner(statsCard, 18)
	Theme.Stroke(statsCard, Theme.Colors.Dark, 3.5)
	Theme.Gradient(statsCard, Theme.Colors.CardLight, Theme.Colors.Bg, 90)
	Theme.Padding(statsCard, 12)

	local infoBox = Theme.new("Frame", {
		Name = "InfoBox",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 1, -104),
		Parent = statsCard,
	})
	Theme.List(infoBox, 6)

	nameLabel = Theme.Label({
		Name = "VehicleName",
		Text = "",
		TextSize = 26,
		TextScaled = true,
		TextWrapped = false,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.new(1, 0, 0, 30),
		LayoutOrder = 1,
		Parent = infoBox,
	})
	Theme.new("UITextSizeConstraint", { MinTextSize = 16, MaxTextSize = 26, Parent = nameLabel })

	chipsRow = Theme.new("Frame", {
		Name = "FeatureChips",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 24),
		LayoutOrder = 2,
		Parent = infoBox,
	})
	Theme.List(chipsRow, 6, true)

	local divider = Theme.new("Frame", {
		BackgroundColor3 = Theme.Colors.Cyan,
		BackgroundTransparency = 0.65,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 2),
		LayoutOrder = 3,
		Parent = infoBox,
	})
	Theme.Corner(divider, 1)

	local function makeStatRow(order: number, titleText: string, barColor: Color3): (Frame, TextLabel)
		local row = Theme.new("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 28),
			LayoutOrder = order,
			Parent = infoBox,
		})
		Theme.Label({
			Text = titleText,
			TextSize = 12,
			Font = Theme.FontBold,
			TextColor3 = Theme.Colors.SubText,
			TextXAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.fromOffset(70, 14),
			Parent = row,
		})
		local valLbl = Theme.Label({
			Text = "",
			TextSize = 12,
			Font = Theme.FontBold,
			TextColor3 = barColor,
			TextXAlignment = Enum.TextXAlignment.Right,
			Size = UDim2.new(1, 0, 0, 14),
			Parent = row,
		})
		local bg = Theme.new("Frame", {
			BackgroundColor3 = Theme.Colors.Dark,
			Position = UDim2.fromOffset(0, 16),
			Size = UDim2.new(1, 0, 0, 10),
			ClipsDescendants = true,
			Parent = row,
		})
		Theme.Corner(bg, 5)
		Theme.Stroke(bg, Theme.Darken(barColor, 0.55), 1.5)
		local fill = Theme.new("Frame", {
			BackgroundColor3 = barColor,
			Size = UDim2.fromScale(0.2, 1),
			Parent = bg,
		})
		Theme.Corner(fill, 5)
		return fill, valLbl
	end

	speedFill, speedValue = makeStatRow(4, "SPEED", Theme.Colors.Cyan)
	powerFill, powerValue = makeStatRow(5, "POWER", Theme.Colors.Orange)

	-- Trunk crates bar
	local trunkRow = Theme.new("Frame", {
		Name = "TrunkRow",
		BackgroundColor3 = Theme.Colors.Dark,
		Size = UDim2.new(1, 0, 0, 26),
		ClipsDescendants = true,
		LayoutOrder = 6,
		Parent = infoBox,
	})
	Theme.Corner(trunkRow, 8)
	Theme.Stroke(trunkRow, Theme.Darken(Theme.Colors.Yellow, 0.3), 1.5)
	trunkFill = Theme.new("Frame", {
		BackgroundColor3 = Theme.Colors.Yellow,
		BackgroundTransparency = 0.72,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(0.2, 1),
		Parent = trunkRow,
	})
	Theme.Corner(trunkFill, 8)
	trunkLabel = Theme.Label({
		Text = "📦 TRUNK: 1 CRATE",
		TextSize = 13,
		Font = Theme.FontBold,
		TextColor3 = Theme.Colors.Yellow,
		TextStrokeTransparency = 0.2,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Size = UDim2.fromScale(1, 1),
		Parent = trunkRow,
	})

	-- Stolen cargo slots row
	cargoRow = Theme.new("Frame", {
		Name = "CargoRow",
		BackgroundColor3 = Theme.Colors.Dark,
		Size = UDim2.new(1, 0, 0, 24),
		LayoutOrder = 7,
		Parent = infoBox,
	})
	Theme.Corner(cargoRow, 8)
	Theme.Stroke(cargoRow, Color3.fromRGB(48, 62, 102), 1.5)
	cargoLabel = Theme.Label({
		Text = "",
		TextSize = 12,
		Font = Theme.FontBold,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Size = UDim2.fromScale(1, 1),
		Parent = cargoRow,
	})

	perkLabel = Theme.Label({
		Name = "Perks",
		Text = "",
		TextSize = 12,
		Font = Theme.FontBody,
		TextColor3 = Theme.Colors.SubText,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextScaled = true,
		TextWrapped = false,
		Size = UDim2.new(1, 0, 0, 20),
		LayoutOrder = 8,
		Parent = infoBox,
	})
	Theme.new("UITextSizeConstraint", { MinTextSize = 10, MaxTextSize = 13, Parent = perkLabel })

	-- Bottom CTA area inside statsCard
	local ctaBox = Theme.new("Frame", {
		Name = "CTABox",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 98),
		Parent = statsCard,
	})

	priceTagLabel = Theme.Label({
		Text = "PRICE",
		TextSize = 12,
		Font = Theme.FontBold,
		TextColor3 = Theme.Colors.SubText,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(0, 0),
		Size = UDim2.new(0.4, 0, 0, 20),
		Parent = ctaBox,
	})
	priceLabel = Theme.Label({
		Text = "",
		TextSize = 18,
		Font = Theme.FontBold,
		TextXAlignment = Enum.TextXAlignment.Right,
		Position = UDim2.fromOffset(0, -1),
		Size = UDim2.new(1, 0, 0, 22),
		Parent = ctaBox,
	})

	statusLabel = Theme.Label({
		Text = "",
		TextSize = 13,
		Font = Theme.FontBody,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(0, 21),
		Size = UDim2.new(1, 0, 0, 20),
		Parent = ctaBox,
	})

	ctaBtn = Theme.Button({
		Name = "ActionButton",
		Text = "",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 52),
		TextSize = 21,
		Radius = 14,
		StrokeThickness = 3.5,
		Parent = ctaBox,
		Callback = function()
			if vehicles[currentIdx] then
				onAction(vehicles[currentIdx])
			end
		end,
	})
	ctaStroke = ctaBtn:FindFirstChild("Stroke") :: UIStroke
	paintBtn = Theme.Button({
		Name = "PaintButton",
		Text = "🎨 PAINT",
		Color = Theme.Colors.Pink,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.fromScale(1, 1),
		Size = UDim2.new(0.4, -4, 0, 52),
		TextSize = 19,
		Radius = 14,
		StrokeThickness = 3.5,
		Parent = ctaBox,
		Callback = function()
			paintSlot = "Body"
			setDraft(VehiclePaint.Clean(savedPaint(vehicles[currentIdx])))
		end,
	})

	-- Bottom Indicator Dots + Counter Bar
	local navBar = Theme.new("Frame", {
		Name = "CarouselDots",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 36),
		Parent = content,
	})
	local navList = Theme.List(navBar, 8, true, Enum.HorizontalAlignment.Center)
	navList.VerticalAlignment = Enum.VerticalAlignment.Center

	navCounterLabel = Theme.Label({
		Text = "1 / 8",
		TextSize = 13,
		Font = Theme.FontBold,
		TextColor3 = Theme.Colors.SubText,
		TextWrapped = false,
		Size = UDim2.fromOffset(48, 22),
		LayoutOrder = 0,
		Parent = navBar,
	})

	for i, v in vehicles do
		local dot: TextButton = Theme.new("TextButton", {
			Name = "Dot_" .. v.Id,
			AutoButtonColor = false,
			BackgroundColor3 = v.Color or Theme.Colors.Grey,
			Size = UDim2.fromOffset(14, 12),
			Text = "",
			LayoutOrder = i,
			Parent = navBar,
		})
		Theme.Corner(dot, 6)
		local st = Theme.Stroke(dot, Theme.Colors.Dark, 1.5)
		dot.Activated:Connect(function()
			if currentIdx ~= i then
				Theme.PlaySound("Tick", 0.3, 1.1)
				selectIndex(i)
			end
		end)
		table.insert(dotButtons, { btn = dot, stroke = st, v = v })
	end

	for _, part in { prevBtn, nextBtn, navBar } do
		table.insert(carouselParts, part)
	end

	-- Spin turntable only when Garage panel is open
	RunService.RenderStepped:Connect(function(dt)
		if not panel.IsOpen or not currentPreview then
			return
		end
		spinAngle = (spinAngle + dt * 0.65) % (math.pi * 2)
		currentPreview.model:PivotTo(CFrame.Angles(0, spinAngle, 0))
	end)

	-- Keyboard Left / Right / A / D carousel navigation while Garage is open
	UserInputService.InputBegan:Connect(function(input, processed)
		if not panel.IsOpen or processed or UserInputService:GetFocusedTextBox() then
			return
		end
		if input.KeyCode == Enum.KeyCode.Left or input.KeyCode == Enum.KeyCode.A then
			stepIndex(-1)
		elseif input.KeyCode == Enum.KeyCode.Right or input.KeyCode == Enum.KeyCode.D then
			stepIndex(1)
		end
	end)

	local lastSyncedVehicle: string? = nil
	ctx.SpawnLastVehicle = Garage.SpawnLast
	table.insert(panel.OnOpen, function()
		if ctx.LastVehicle and ctx.LastVehicle ~= lastSyncedVehicle then
			lastSyncedVehicle = ctx.LastVehicle
			for i, v in vehicles do
				if v.Id == ctx.LastVehicle then
					currentIdx = i
					break
				end
			end
		end
		draft, hornOpen = nil, false
		refreshPaint()
		selectIndex(currentIdx)
		task.defer(updateCamera)
	end)
	ctx.SnapshotChanged:Connect(function()
		if panel.IsOpen then
			syncPreview()
			refresh()
			refreshPaint()
		end
	end)

	selectIndex(1)
end

return Garage
