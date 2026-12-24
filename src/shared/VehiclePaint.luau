--!nonstrict
-- VehiclePaint: rules of car customisation, shared by the server (VehicleService) and the garage preview (UI/Garage).
-- A paint is { Body = colorId?, Accent = colorId?, Rims = colorId?, Glow = colorId?, GlowOwned = true? }, saved per car in
-- data.VehiclePaint[vehicleId]. A missing slot = the stock look (Glow: no neon). Colours are free; the neon under the car
-- is bought once per car with game cash (GlowPrice) and then every neon colour is free.
local VehiclePaint = {}

VehiclePaint.Slots = {
	{ Id = "Body", Text = "BODY" },
	{ Id = "Accent", Text = "DETAILS" },
	{ Id = "Rims", Text = "RIMS" },
	{ Id = "Glow", Text = "NEON" },
}

-- NoGlow = too dark or dull for a light
VehiclePaint.ColorList = {
	{ Id = "red", Hex = "#e63c3c" },
	{ Id = "orange", Hex = "#ff7a1a" },
	{ Id = "gold", Hex = "#ffc800" },
	{ Id = "yellow", Hex = "#fff03c" },
	{ Id = "lime", Hex = "#8cf03c" },
	{ Id = "green", Hex = "#28a028" },
	{ Id = "mint", Hex = "#5af0b4" },
	{ Id = "cyan", Hex = "#00e8ff" },
	{ Id = "sky", Hex = "#5ab4ff" },
	{ Id = "blue", Hex = "#2864ff" },
	{ Id = "purple", Hex = "#8c3cf0" },
	{ Id = "magenta", Hex = "#ff00b4" },
	{ Id = "pink", Hex = "#ff8cc8" },
	{ Id = "white", Hex = "#f5f5f5" },
	{ Id = "navy", Hex = "#1e2d6e", NoGlow = true },
	{ Id = "brown", Hex = "#7a4a2a", NoGlow = true },
	{ Id = "silver", Hex = "#aab2be", NoGlow = true },
	{ Id = "grey", Hex = "#464650", NoGlow = true },
	{ Id = "black", Hex = "#17181c", NoGlow = true },
}
local byId = {}
for _, c in VehiclePaint.ColorList do
	byId[c.Id] = c
end

function VehiclePaint.Allowed(slot: string, colorId: any): boolean
	local c = type(colorId) == "string" and byId[colorId]
	return c ~= nil and c ~= false and not (slot == "Glow" and c.NoGlow)
end

-- Only known slots with known colours survive (client input and old saves). GlowOwned is not copied: it is never up to the client.
function VehiclePaint.Clean(paint: any): any
	local out = {}
	if type(paint) == "table" then
		for _, slot in VehiclePaint.Slots do
			local id = paint[slot.Id]
			if VehiclePaint.Allowed(slot.Id, id) then
				out[slot.Id] = id
			end
		end
	end
	return out
end

-- data.VehiclePaint of a loaded save
function VehiclePaint.CleanSave(all: any, vehicles: { [string]: any }): any
	local out = {}
	for id, paint in all do
		if vehicles[id] and type(paint) == "table" then
			local clean = VehiclePaint.Clean(paint)
			clean.GlowOwned = paint.GlowOwned == true or nil
			if next(clean) then
				out[id] = clean
			end
		end
	end
	return out
end

function VehiclePaint.Same(a: any, b: any): boolean
	for _, slot in VehiclePaint.Slots do
		if (a and a[slot.Id]) ~= (b and b[slot.Id]) then
			return false
		end
	end
	return true
end

-- Color3 per slot for ModelLibrary.DriveSpec / DriveTrailerSpec; nil = the model's own colour, Glow nil = no neon
function VehiclePaint.Colors(v: any, paint: any): any
	local function pick(slot: string): Color3?
		local c = paint and byId[paint[slot]]
		return if c then Color3.fromHex(c.Hex) else nil
	end
	return { Body = pick("Body") or v.Color, Accent = pick("Accent") or v.AccentColor, Rims = pick("Rims"), Glow = pick("Glow") }
end

function VehiclePaint.GlowPrice(v: any): number
	return math.max(if v.GamePass then 25_000 else 1_000, math.floor((v.Price or 0) * 0.1))
end

VehiclePaint.ScooterDims = { Length = 6.4, Width = 1.6 } -- Kukirin has no Drive* model

-- Neon under the car as PartSpecs (ground y=0, centred): flat glowing discs, fainter towards the edge, plus a light.
function VehiclePaint.GlowParts(dims: any, color: Color3): { any }
	local hex, parts = "#" .. color:ToHex(), {}
	for i, ring in { { 1.2, 0.45 }, { 2.6, 0.68 }, { 4, 0.82 } } do
		parts[i] = {
			n = "PaintGlow", s = "Ellipsoid", m = "Neon", c = hex, t = ring[2],
			size = { dims.Width + ring[1], 0.06, dims.Length + ring[1] }, p = { 0, 0.32 - i * 0.05, 0 },
			light = if i == 1 then { range = math.min(18, dims.Length), brightness = 2 } else nil,
		}
	end
	return parts
end

return VehiclePaint
