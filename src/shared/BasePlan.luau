--!strict
-- BasePlan: the player's base as ONE big building, built from scratch and upgraded tier by tier.
--
--   25 pieces (structure, 8 recording rooms, utilities, security) x 4 tiers = 100 upgrades.
--   Tier 1 Wood -> Tier 2 Stone -> Tier 3 Steel -> Tier 4 Neon (the cyber look).
--
-- Rules (server = PlotService, client UI = UI/BaseBuild read the same functions):
--   * data.Base = { [pieceId] = tier }  (0 / nil = not built). data.Buildings mirrors built pieces
--     ({ [pieceId] = true }) so older code that asks "do I own a Garage/Armory/Lock" keeps working.
--   * A piece goes up one tier at a time. Price(id, t) = base price * TierPriceMult^(t-1).
--   * Gate: no piece can be above the Foundation's tier. The Foundation is the tier switch, and
--     its price for tier t is GateFactor x (sum of every OTHER piece at tier t-1). So with the
--     money for "Stone Foundation" you could buy the whole Wood tier 1.5 times over: it always
--     pays to finish a tier before moving on (Wiktor's rule).
--   * Requires: a piece needs its parent piece at the SAME tier or higher (a Stone room needs a
--     Stone floor under it). For tier 1 that means "parent is built".
-- Pure data + pure functions: no Roblox services, safe to require from Config (no cycles).

local BasePlan = {}

BasePlan.MaxTier = 4
BasePlan.TierPriceMult = 14
BasePlan.GateFactor = 1.5
BasePlan.GatePiece = "foundation"

export type TierDef = { Name: string, Title: string, Emoji: string, Color: Color3 }

BasePlan.Tiers = {
	{ Name = "Wood", Title = "Wooden Shack", Emoji = "🪵", Color = Color3.fromRGB(214, 150, 84) },
	{ Name = "Stone", Title = "Stone Studio", Emoji = "🪨", Color = Color3.fromRGB(176, 176, 190) },
	{ Name = "Steel", Title = "Steel Loft", Emoji = "🔩", Color = Color3.fromRGB(120, 190, 240) },
	{ Name = "Neon", Title = "Neon HQ", Emoji = "💠", Color = Color3.fromRGB(0, 230, 255) },
} :: { TierDef }

BasePlan.Categories = {
	{ Id = "Structure", Name = "🏗️ Building" },
	{ Id = "Studios", Name = "🎥 Recording Rooms" },
	{ Id = "Utilities", Name = "⚡ Utilities" },
	{ Id = "Security", Name = "🛡️ Security" },
}

-- Stat arrays are indexed by tier (1..4).
--   Slots     = influencer slots (recording rooms)
--   Income    = +income multiplier (0.1 = +10%)
--   Lock      = gate lock duration in seconds (Kind "Lock")
--   Offline   = extra offline-earnings cap in seconds
--   Speed/Jump= WalkSpeed / JumpPower bonus
--   UnboxPads = extra crate unboxing pads (base has Config.Game.BaseUnboxPads)
--   TurretRange / TurretCooldown / TurretDamage = anti-thief turret
export type Piece = {
	Id: string,
	Name: string,
	Category: string,
	Kind: string, -- legacy building kind for HasBuildingKind ("Slot", "Income", "Lock", "Garage", ...)
	Price: number, -- tier-1 price (all other tiers derive from it)
	Requires: string?,
	Desc: string,
	Emoji: string,
	Slots: { number }?,
	Income: { number }?,
	Lock: { number }?,
	Offline: { number }?,
	Speed: { number }?,
	Jump: { number }?,
	UnboxPads: { number }?,
	TurretRange: { number }?,
	TurretCooldown: { number }?,
	TurretDamage: { number }?,
}

local ROOM_SLOTS = { 2, 3, 4, 5 }
local BIG_ROOM_SLOTS = { 2, 4, 5, 6 }
local WING_INCOME = { 0, 0.03, 0.06, 0.1 }

-- Order = suggested build order (cheapest first). Prices are tier-1 (Wood) prices.
BasePlan.Pieces = {
	{ Id = "foundation", Name = "Foundation", Category = "Structure", Kind = "Structure", Price = 25, Emoji = "🧱",
		Desc = "The ground everything stands on. Upgrading it unlocks the next tier.", Income = { 0.05, 0.1, 0.2, 0.35 } },
	{ Id = "walls", Name = "Ground Floor Walls", Category = "Structure", Kind = "Structure", Price = 75, Requires = "foundation", Emoji = "🏠",
		Desc = "Back and side walls of the ground floor.", Income = { 0.02, 0.05, 0.08, 0.12 } },
	{ Id = "room1", Name = "Recording Room 1", Category = "Studios", Kind = "Slot", Price = 150, Requires = "walls", Emoji = "🎥",
		Desc = "Ground floor, left.", Slots = ROOM_SLOTS },
	{ Id = "entrance", Name = "Front Gate", Category = "Security", Kind = "Lock", Price = 300, Requires = "foundation", Emoji = "🚪",
		Desc = "Lets you lock your base against thieves.", Lock = { 30, 60, 90, 120 } },
	{ Id = "lights", Name = "Lighting", Category = "Utilities", Kind = "Income", Price = 500, Requires = "walls", Emoji = "💡",
		Desc = "Better light, better content.", Income = { 0.05, 0.1, 0.18, 0.3 } },
	{ Id = "room2", Name = "Recording Room 2", Category = "Studios", Kind = "Slot", Price = 800, Requires = "room1", Emoji = "🎥",
		Desc = "Ground floor, middle.", Slots = ROOM_SLOTS },
	{ Id = "fence", Name = "Perimeter Fence", Category = "Security", Kind = "Fence", Price = 1_000, Requires = "entrance", Emoji = "🚧",
		Desc = "Walls around your plot: thieves must use the gate." },
	{ Id = "gym", Name = "Gym", Category = "Utilities", Kind = "Speed", Price = 1_200, Requires = "foundation", Emoji = "🏋️",
		Desc = "Run faster and jump higher.", Speed = { 6, 12, 18, 24 }, Jump = { 6, 14, 22, 30 } },
	{ Id = "armory", Name = "Armory", Category = "Security", Kind = "Armory", Price = 1_500, Requires = "foundation", Emoji = "🔫",
		Desc = "Unlocks buying weapons.", Income = WING_INCOME },
	{ Id = "room3", Name = "Recording Room 3", Category = "Studios", Kind = "Slot", Price = 2_500, Requires = "room2", Emoji = "🎥",
		Desc = "Ground floor, right.", Slots = ROOM_SLOTS },
	{ Id = "garage", Name = "Garage", Category = "Utilities", Kind = "Garage", Price = 3_000, Requires = "foundation", Emoji = "🚗",
		Desc = "Unlocks buying cars.", Income = WING_INCOME },
	{ Id = "floor1", Name = "First Floor", Category = "Structure", Kind = "Structure", Price = 4_000, Requires = "walls", Emoji = "🏢",
		Desc = "Second storey with balcony and stairs.", Income = { 0.02, 0.05, 0.08, 0.12 } },
	{ Id = "room4", Name = "Recording Room 4", Category = "Studios", Kind = "Slot", Price = 5_000, Requires = "floor1", Emoji = "🎥",
		Desc = "First floor, left.", Slots = ROOM_SLOTS },
	{ Id = "servers", Name = "Server Room", Category = "Utilities", Kind = "Income", Price = 6_000, Requires = "foundation", Emoji = "🖥️",
		Desc = "Feeds the algorithm.", Income = { 0.1, 0.2, 0.35, 0.5 } },
	{ Id = "loading", Name = "Loading Bay", Category = "Utilities", Kind = "Unbox", Price = 7_500, Requires = "foundation", Emoji = "📦",
		Desc = "More crate unboxing pads.", UnboxPads = { 1, 1, 2, 2 } },
	{ Id = "room5", Name = "Recording Room 5", Category = "Studios", Kind = "Slot", Price = 9_000, Requires = "room4", Emoji = "🎥",
		Desc = "First floor, middle.", Slots = ROOM_SLOTS },
	{ Id = "generator", Name = "Generator", Category = "Utilities", Kind = "Offline", Price = 10_000, Requires = "foundation", Emoji = "🔋",
		Desc = "Keeps earning longer while you are offline.", Offline = { 3600, 2 * 3600, 4 * 3600, 6 * 3600 } },
	{ Id = "turret", Name = "Anti-Thief Turret", Category = "Security", Kind = "Turret", Price = 12_000, Requires = "fence", Emoji = "🎯",
		Desc = "Zaps thieves carrying your influencers.", TurretRange = { 40, 50, 60, 80 }, TurretCooldown = { 3, 2.2, 1.5, 1 }, TurretDamage = { 25, 35, 45, 60 } },
	{ Id = "room6", Name = "Recording Room 6", Category = "Studios", Kind = "Slot", Price = 13_000, Requires = "room5", Emoji = "🎥",
		Desc = "First floor, right.", Slots = ROOM_SLOTS },
	{ Id = "floor2", Name = "Second Floor", Category = "Structure", Kind = "Structure", Price = 15_000, Requires = "floor1", Emoji = "🏙️",
		Desc = "Top storey with the two big penthouse rooms.", Income = { 0.02, 0.05, 0.08, 0.12 } },
	{ Id = "room7", Name = "Penthouse Room A", Category = "Studios", Kind = "Slot", Price = 18_000, Requires = "floor2", Emoji = "🌟",
		Desc = "Big room, second floor left.", Slots = BIG_ROOM_SLOTS },
	{ Id = "room8", Name = "Penthouse Room B", Category = "Studios", Kind = "Slot", Price = 22_000, Requires = "room7", Emoji = "🌟",
		Desc = "Big room, second floor right.", Slots = BIG_ROOM_SLOTS },
	{ Id = "roof", Name = "Roof", Category = "Structure", Kind = "Income", Price = 26_000, Requires = "floor2", Emoji = "🏠",
		Desc = "Closes the building.", Income = { 0.05, 0.1, 0.15, 0.25 } },
	{ Id = "sign", Name = "Studio Sign", Category = "Utilities", Kind = "Income", Price = 28_000, Requires = "roof", Emoji = "🪧",
		Desc = "Shows off your best influencer.", Income = { 0.04, 0.08, 0.12, 0.2 } },
	{ Id = "antenna", Name = "Broadcast Antenna", Category = "Utilities", Kind = "Income", Price = 30_000, Requires = "roof", Emoji = "📡",
		Desc = "Streams to the whole world.", Income = { 0.1, 0.2, 0.35, 0.5 } },
} :: { Piece }

BasePlan.ById = {} :: { [string]: Piece }
BasePlan.OrderOf = {} :: { [string]: number }
for i, p in BasePlan.Pieces do
	BasePlan.ById[p.Id] = p
	BasePlan.OrderOf[p.Id] = i
end

----------------------------------------------------------------------
-- Prices
----------------------------------------------------------------------
local function nice(n: number): number
	-- round to 2 significant digits (12_345 -> 12_000), keeps numbers readable in the UI
	if n < 100 then
		return math.floor(n + 0.5)
	end
	local mag = 10 ^ (math.floor(math.log10(n)) - 1)
	return math.floor(n / mag + 0.5) * mag
end

local priceTable: { [string]: { number } } = {}
do
	for _, p in BasePlan.Pieces do
		local row = {}
		for t = 1, BasePlan.MaxTier do
			row[t] = nice(p.Price * BasePlan.TierPriceMult ^ (t - 1))
		end
		priceTable[p.Id] = row
	end
	-- Foundation = tier gate: GateFactor x everything else of the previous tier.
	local gate = priceTable[BasePlan.GatePiece]
	for t = 2, BasePlan.MaxTier do
		local sum = 0
		for _, p in BasePlan.Pieces do
			if p.Id ~= BasePlan.GatePiece then
				sum += priceTable[p.Id][t - 1]
			end
		end
		gate[t] = nice(sum * BasePlan.GateFactor)
	end
end

-- Price to raise `id` TO `tier` (1..4). nil if unknown.
function BasePlan.Price(id: string, tier: number): number?
	local row = priceTable[id]
	return row and row[tier] or nil
end

-- Sum of all 25 pieces at one tier (what the UI shows as "tier cost").
function BasePlan.TierTotal(tier: number): number
	local sum = 0
	for _, row in priceTable do
		sum += row[tier] or 0
	end
	return sum
end

----------------------------------------------------------------------
-- State helpers
----------------------------------------------------------------------
function BasePlan.Tier(data: any, id: string): number
	local base = type(data) == "table" and data.Base
	local t = type(base) == "table" and base[id]
	return if type(t) == "number" then math.clamp(math.floor(t), 0, BasePlan.MaxTier) else 0
end

-- Overall building tier = Foundation tier.
function BasePlan.BuildingTier(data: any): number
	return BasePlan.Tier(data, BasePlan.GatePiece)
end

function BasePlan.StatAt(piece: Piece, stat: string, tier: number): number
	local arr = (piece :: any)[stat]
	if tier <= 0 or type(arr) ~= "table" then
		return 0
	end
	return arr[math.min(tier, #arr)] or 0
end

-- (ok, reason?, nextTier, price)
function BasePlan.CanUpgrade(data: any, id: string): (boolean, string?, number, number)
	local piece = BasePlan.ById[id]
	if not piece then
		return false, "Unknown piece", 0, 0
	end
	local cur = BasePlan.Tier(data, id)
	if cur >= BasePlan.MaxTier then
		return false, "MAX", cur, 0
	end
	local nextTier = cur + 1
	local price = BasePlan.Price(id, nextTier) or 0
	local tierName = BasePlan.Tiers[nextTier].Name
	if id ~= BasePlan.GatePiece and BasePlan.BuildingTier(data) < nextTier then
		if nextTier == 1 then
			return false, "Build the Foundation first", nextTier, price
		end
		return false, tierName .. " Foundation first", nextTier, price
	end
	if piece.Requires and BasePlan.Tier(data, piece.Requires) < nextTier then
		local req = BasePlan.ById[piece.Requires]
		local reqName = req and req.Name or piece.Requires
		if nextTier == 1 then
			return false, "Build " .. reqName .. " first", nextTier, price
		end
		return false, tierName .. " " .. reqName .. " first", nextTier, price
	end
	return true, nil, nextTier, price
end

export type Totals = {
	Slots: number,
	Income: number,
	Lock: number,
	Offline: number,
	Speed: number,
	Jump: number,
	UnboxPads: number,
	TurretTier: number,
	FenceTier: number,
	Built: number,
	Upgrades: number,
}

-- Summed effects of every built piece (Slots here = slots from rooms only, without BaseSlots/VIP).
function BasePlan.Totals(data: any): Totals
	local t: Totals = { Slots = 0, Income = 0, Lock = 0, Offline = 0, Speed = 0, Jump = 0, UnboxPads = 0, TurretTier = 0, FenceTier = 0, Built = 0, Upgrades = 0 }
	for _, p in BasePlan.Pieces do
		local tier = BasePlan.Tier(data, p.Id)
		if tier > 0 then
			t.Built += 1
			t.Upgrades += tier
			t.Slots += BasePlan.StatAt(p, "Slots", tier)
			t.Income += BasePlan.StatAt(p, "Income", tier)
			t.Lock = math.max(t.Lock, BasePlan.StatAt(p, "Lock", tier))
			t.Offline += BasePlan.StatAt(p, "Offline", tier)
			t.Speed += BasePlan.StatAt(p, "Speed", tier)
			t.Jump += BasePlan.StatAt(p, "Jump", tier)
			t.UnboxPads += BasePlan.StatAt(p, "UnboxPads", tier)
			if p.Kind == "Turret" then
				t.TurretTier = tier
			elseif p.Kind == "Fence" then
				t.FenceTier = tier
			end
		end
	end
	return t
end

-- How many pieces are at `tier` or higher.
function BasePlan.TierProgress(data: any, tier: number): (number, number)
	local done = 0
	for _, p in BasePlan.Pieces do
		if BasePlan.Tier(data, p.Id) >= tier then
			done += 1
		end
	end
	return done, #BasePlan.Pieces
end

-- Cheapest upgrade the player can do right now: (id, nextTier, price) or nil.
function BasePlan.Cheapest(data: any): (string?, number, number)
	local bestId, bestTier, bestPrice = nil, 0, math.huge
	for _, p in BasePlan.Pieces do
		local ok, _, nextTier, price = BasePlan.CanUpgrade(data, p.Id)
		if ok and price < bestPrice then
			bestId, bestTier, bestPrice = p.Id, nextTier, price
		end
	end
	return bestId, bestTier, if bestId then bestPrice else 0
end

-- Short human text of what the next tier of a piece gives, e.g. "+1 slot", "+5% income".
function BasePlan.Describe(piece: Piece, tier: number): string
	local parts = {}
	local function delta(stat: string): number
		return BasePlan.StatAt(piece, stat, tier) - BasePlan.StatAt(piece, stat, tier - 1)
	end
	local s = delta("Slots")
	if s > 0 then
		table.insert(parts, string.format("+%d slot%s", s, s == 1 and "" or "s"))
	end
	local inc = delta("Income")
	if inc > 0 then
		table.insert(parts, string.format("+%d%% income", math.floor(inc * 100 + 0.5)))
	end
	if piece.Lock then
		table.insert(parts, string.format("lock %ds", BasePlan.StatAt(piece, "Lock", tier)))
	end
	local off = delta("Offline")
	if off > 0 then
		table.insert(parts, string.format("+%dh offline", math.floor(off / 3600 + 0.5)))
	end
	local sp = delta("Speed")
	if sp > 0 then
		table.insert(parts, string.format("+%d speed", sp))
	end
	local up = delta("UnboxPads")
	if up > 0 then
		table.insert(parts, string.format("+%d unbox pad", up))
	end
	if piece.TurretRange then
		table.insert(parts, string.format("zap every %.1fs", BasePlan.StatAt(piece, "TurretCooldown", tier)))
	end
	if piece.Kind == "Fence" then
		table.insert(parts, tier == 1 and "walls around plot" or "stronger look")
	end
	if piece.Kind == "Garage" and tier == 1 then
		table.insert(parts, 1, "unlocks cars")
	elseif piece.Kind == "Armory" and tier == 1 then
		table.insert(parts, 1, "unlocks weapons")
	end
	if piece.Id == BasePlan.GatePiece and tier >= 2 then
		table.insert(parts, 1, "unlocks " .. BasePlan.Tiers[tier].Name .. " tier")
	end
	if #parts == 0 then
		return "looks better"
	end
	return table.concat(parts, ", ")
end

-- Clean a saved Base table in place: known ids, integer tiers 1..4, children never above parents.
function BasePlan.Sanitize(base: any): { [string]: number }
	local clean: { [string]: number } = {}
	if type(base) == "table" then
		for id, t in base do
			if type(id) == "string" and BasePlan.ById[id] and type(t) == "number" and t == t then
				local tier = math.clamp(math.floor(t), 0, BasePlan.MaxTier)
				if tier > 0 then
					clean[id] = tier
				end
			end
		end
	end
	-- enforce gate + requires (pieces are listed parents-first)
	local gateTier = clean[BasePlan.GatePiece] or 0
	for _, p in BasePlan.Pieces do
		local t = clean[p.Id]
		if t and p.Id ~= BasePlan.GatePiece then
			local cap = gateTier
			if p.Requires then
				cap = math.min(cap, clean[p.Requires] or 0)
			end
			if t > cap then
				clean[p.Id] = if cap > 0 then cap else nil
			end
		end
	end
	return clean
end

return BasePlan
