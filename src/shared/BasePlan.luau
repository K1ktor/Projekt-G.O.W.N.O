--!strict
-- BasePlan (v2, 2026-12-19): the player's base is built with classic tycoon BUY CIRCLES on the floor.
--
--   * 60 upgrades (Wiktor's list) + Fame Tower + Fusion Machine + Airship + Base Expansion, most with several levels = 263 purchases.
--   * Everything is neon / futuristic from the start (no material tiers anymore).
--   * Each level is its own circle. Circles stand on fixed STATIONS; the model they build always
--     appears next to / behind the circle (never on it, never under the player).
--   * Progression = one global ordered list of steps (BasePlan.Steps). Price comes from the step's
--     position in that list (bent geometric curve 100 -> 250M). A step is offered when it is among the
--     first WINDOW unbought steps, its Needs are met and it is the first unbought step of its station.
--     So the player always sees a handful of circles, roughly from cheap to expensive.
--
--   data.Base = { [upgradeId] = level }  (nil / 0 = not built). data.Buildings mirrors built
--   upgrades ({ [id] = true }) so older code ("do I own a Garage / Armory / Lock") keeps working.
-- Pure data + pure functions (no Roblox services): safe to require from Config, client and server.

local BasePlan = {}

BasePlan.Version = 2
BasePlan.WINDOW = 6 -- how many of the next unbought steps may show a circle at once
BasePlan.FirstPrice = 100
BasePlan.LastPrice = 250_000_000
BasePlan.CurveBend = 0.85
BasePlan.MaxSpeedBonus = 16
BasePlan.MaxJumpBonus = 25
-- World scale of the whole base: every plot-local number in this file and in BaseBuilder is a
-- "design unit"; the world position/size is that number * Scale (Wiktor 2026-12-19: base 1.5x bigger).
BasePlan.Scale = 1.5

----------------------------------------------------------------------
-- Stations (circle spots), plot-local design units (world studs = value * Scale): X right, Z towards the boulevard (gate at Z = 30).
-- The plot is 96 x 84 (X -48..48, Z -42..42). Expansions add: West wing X -84..-48, East wing
-- X 48..84 (both Z -42..30), Back deck X -48..48 Z -70..-42, corner decks.
----------------------------------------------------------------------
BasePlan.Stations = {
	-- in front of the HQ tower (tower X -16..16, Z -40..-20)
	TA = { X = -12.5, Z = -13 },
	TB = { X = -7.5, Z = -13 },
	TC = { X = -2.5, Z = -13 },
	TD = { X = 2.5, Z = -13 },
	TE = { X = 7.5, Z = -13 },
	TF = { X = 12.5, Z = -13 },
	-- studio pods along both sides of the plot (pods X -44..-32 / 32..44)
	SL1 = { X = -26, Z = -34 },
	SL2 = { X = -26, Z = -21 },
	SL3 = { X = -26, Z = -8 },
	SR1 = { X = 26, Z = -34 },
	SR2 = { X = 26, Z = -21 },
	SR3 = { X = 26, Z = -8 },
	-- front yard: garages right, defense left
	G1 = { X = 25, Z = 9 },
	G2 = { X = 25, Z = 22.5 },
	D1 = { X = -26, Z = 18 },
	D2 = { X = -26, Z = 25 },
	-- West wing (models X -82..-64)
	W1 = { X = -57, Z = -34 },
	W2 = { X = -57, Z = -20 },
	W3 = { X = -57, Z = -6 },
	W4 = { X = -57, Z = 8 },
	W5 = { X = -57, Z = 22 },
	-- East wing (models X 64..82)
	E1 = { X = 57, Z = -34 },
	E2 = { X = 57, Z = -20 },
	E3 = { X = 57, Z = -6 },
	E4 = { X = 57, Z = 8 },
	E5 = { X = 57, Z = 22 },
	-- Back deck (models Z -68..-56)
	K1 = { X = -36, Z = -49 },
	K2 = { X = -18, Z = -49 },
	K3 = { X = 0, Z = -49 },
	K4 = { X = 18, Z = -49 },
	K5 = { X = 36, Z = -49 },
	-- corner decks
	CW = { X = -66, Z = -49 },
	CE = { X = 66, Z = -49 },
	-- left front yard: player power-ups (models X -46..-29, Z 12..24)
	PS = { X = -20, Z = 22 },
	PJ = { X = -20, Z = 15.5 },
	-- crate drone hub (east corner deck, model X 76..84, Z -66..-58)
	DR = { X = 80, Z = -50 },
	-- Lucky Clover shrine (right of the HQ fountain, model X 11..17, Z -8..-2)
	LK = { X = 14, Z = 2 },
	-- Fame Tower (left of the main path, model centre (-16, 4.5), radius 7; the door faces the gate)
	FT = { X = -15, Z = -6 },
	-- Fusion Machine (right of the main path, model X 15..22.5, Z 5..20; the front faces the path)
	FU = { X = 12.5, Z = 9 },
}

----------------------------------------------------------------------
-- Upgrades
----------------------------------------------------------------------
-- Stats: a number = added per level; an array = cumulative value at that level.
--   Slots      influencer slots           Income   +income multiplier (0.02 = +2%)
--   Lock       gate lock seconds          Offline  extra offline cash cap ($)
--   Speed/Jump WalkSpeed / JumpPower      UnboxPads extra unboxing pads (base 4, max 6)
--   Stash      extra crate stash space    UnboxSpeed open-time reduction (0.05 = -5%)
--   TurretRange / TurretDamage / TurretRate (turret needs Watchtowers)
--   Luck       crate luck bonus (0.25 = +0.25x on top of the base x1, see Config.Luck / LuckService)
-- Needs: { [level] = { [otherId] = level } } (level 0 = every level) - structural order.
export type Upgrade = {
	Id: string,
	Name: string,
	Cat: string,
	Emoji: string,
	Max: number,
	Station: string,
	Kind: string,
	Rank: number, -- order of level 1 in the progression
	Gap: number, -- rank distance between levels
	Ranks: { number }?, -- explicit ranks per level (overrides Rank/Gap)
	Needs: { [number]: { [string]: number } }?,
	LevelNames: { string }?,
	Desc: string,
	Slots: any?,
	Income: any?,
	Lock: any?,
	Offline: any?,
	Speed: any?,
	Jump: any?,
	UnboxPads: any?,
	Stash: any?,
	UnboxSpeed: any?,
	TurretRange: any?,
	TurretDamage: any?,
	TurretRate: any?,
	Luck: any?,
}

BasePlan.Categories = {
	{ Id = "HQ", Name = "🏢 HQ Building", Color = Color3.fromRGB(0, 220, 255) },
	{ Id = "Studios", Name = "🎥 Influencer Studios", Color = Color3.fromRGB(255, 60, 200) },
	{ Id = "Crates", Name = "📦 Crate Center", Color = Color3.fromRGB(255, 200, 40) },
	{ Id = "Garage", Name = "🚗 Garage & Transport", Color = Color3.fromRGB(80, 255, 140) },
	{ Id = "Walls", Name = "🧱 Walls & Defense", Color = Color3.fromRGB(255, 70, 90) },
	{ Id = "Security", Name = "🛡️ Armory & Security", Color = Color3.fromRGB(255, 120, 40) },
	{ Id = "VIP", Name = "👑 VIP & Fun", Color = Color3.fromRGB(190, 90, 255) },
	{ Id = "Tech", Name = "⚡ Special Tech", Color = Color3.fromRGB(120, 255, 230) },
	{ Id = "Extras", Name = "✨ Extras", Color = Color3.fromRGB(255, 255, 255) },
	{ Id = "Expansion", Name = "🗺️ Base Expansion", Color = Color3.fromRGB(255, 230, 120) },
	{ Id = "Power", Name = "👟 Player Power-ups", Color = Color3.fromRGB(80, 200, 255) },
}
BasePlan.CategoryById = {} :: { [string]: any }
for _, c in BasePlan.Categories do
	BasePlan.CategoryById[c.Id] = c
end

local STUDIO_SLOTS = { 1, 1, 2, 2, 3 }

BasePlan.Upgrades = {
	-- 1. HQ building
	{ Id = "main", Name = "HQ Building", Cat = "HQ", Emoji = "🏢", Max = 5, Station = "TA", Kind = "Structure", Rank = 1, Gap = 2.5,
		Desc = "Your neon headquarters, ground floor.", Income = 0.02 },
	{ Id = "floor2", Name = "2nd Floor", Cat = "HQ", Emoji = "🏙️", Max = 3, Station = "TB", Kind = "Structure", Rank = 15, Gap = 4,
		Needs = { [1] = { main = 5 } }, Desc = "Second storey of the HQ.", Income = 0.02 },
	{ Id = "floor3", Name = "3rd Floor", Cat = "HQ", Emoji = "🏙️", Max = 3, Station = "TC", Kind = "Structure", Rank = 46, Gap = 4,
		Needs = { [1] = { floor2 = 3 } }, Desc = "Third storey of the HQ.", Income = 0.02 },
	{ Id = "floor4", Name = "4th Floor", Cat = "HQ", Emoji = "🏙️", Max = 3, Station = "TD", Kind = "Structure", Rank = 74, Gap = 5,
		Needs = { [1] = { floor3 = 3 } }, Desc = "Fourth storey, the sky lounge.", Income = 0.02 },
	{ Id = "roofvip", Name = "VIP Rooftop", Cat = "HQ", Emoji = "👑", Max = 3, Station = "TD", Kind = "Income", Rank = 98, Gap = 8,
		Needs = { [1] = { floor4 = 3 } }, Desc = "Rooftop VIP deck.", Income = 0.03 },
	{ Id = "sign", Name = "Neon Sign", Cat = "HQ", Emoji = "🪧", Max = 4, Station = "TE", Kind = "Income", Rank = 9, Gap = 35,
		Needs = { [1] = { main = 4 } }, Desc = "Your name in giant neon letters.", Income = 0.025 },
	{ Id = "elevator", Name = "Glass Elevator", Cat = "HQ", Emoji = "🛗", Max = 3, Station = "TF", Kind = "Jump", Rank = 50, Gap = 20,
		Needs = { [1] = { floor2 = 1 }, [2] = { floor3 = 1 }, [3] = { floor4 = 1 } }, Desc = "Glass lift up the HQ.", Jump = 3 },
	{ Id = "bridges", Name = "Neon Skybridges", Cat = "HQ", Emoji = "🌉", Max = 3, Station = "TF", Kind = "Speed", Rank = 92, Gap = 18,
		Needs = { [1] = { floor2 = 1, studio_basic = 2 }, [2] = { studio_pro = 2 }, [3] = { floor3 = 1, studio_viral = 2, studio_shorts = 2 } },
		Desc = "Glowing bridges from the HQ to your studios.", Speed = 2 },

	-- 2. Influencer studios (each level 1/3/5 adds a recording slot)
	{ Id = "studio_basic", Name = "Starter Studio", Cat = "Studios", Emoji = "🎥", Max = 5, Station = "SL1", Kind = "Slot", Rank = 2, Gap = 5,
		Desc = "Ring light and a phone. Everyone starts here.", Slots = STUDIO_SLOTS },
	{ Id = "studio_pro", Name = "Pro Studio", Cat = "Studios", Emoji = "🎬", Max = 5, Station = "SR1", Kind = "Slot", Rank = 13, Gap = 6,
		Desc = "Real cameras and softboxes.", Slots = STUDIO_SLOTS },
	{ Id = "studio_viral", Name = "Viral Studio", Cat = "Studios", Emoji = "🔥", Max = 5, Station = "SL2", Kind = "Slot", Rank = 27, Gap = 6,
		Desc = "Hearts, likes, pure virality.", Slots = STUDIO_SLOTS },
	{ Id = "studio_shorts", Name = "Shorts Studio", Cat = "Studios", Emoji = "📱", Max = 5, Station = "SR2", Kind = "Slot", Rank = 36, Gap = 7,
		Desc = "Vertical video factory.", Slots = STUDIO_SLOTS },
	{ Id = "studio_live", Name = "Live Stream Studio", Cat = "Studios", Emoji = "🔴", Max = 5, Station = "SL3", Kind = "Slot", Rank = 45, Gap = 8,
		Desc = "ON AIR 24/7.", Slots = STUDIO_SLOTS },
	{ Id = "studio_podcast", Name = "Podcast Studio", Cat = "Studios", Emoji = "🎙️", Max = 5, Station = "SR3", Kind = "Slot", Rank = 68, Gap = 9,
		Desc = "Two mics, three hours, zero topics.", Slots = STUDIO_SLOTS },
	{ Id = "studio_gaming", Name = "Gaming Studio", Cat = "Studios", Emoji = "🎮", Max = 5, Station = "W1", Kind = "Slot", Rank = 60, Gap = 9,
		Needs = { [0] = { expand = 1 } }, Desc = "RGB everything.", Slots = STUDIO_SLOTS },
	{ Id = "studio_music", Name = "Music Studio", Cat = "Studios", Emoji = "🎵", Max = 5, Station = "W2", Kind = "Slot", Rank = 86, Gap = 10,
		Needs = { [0] = { expand = 1 } }, Desc = "Bass you can see.", Slots = STUDIO_SLOTS },
	{ Id = "studio_holo", Name = "Hologram Studio", Cat = "Studios", Emoji = "🌀", Max = 5, Station = "E1", Kind = "Slot", Rank = 108, Gap = 11,
		Needs = { [0] = { expand = 2 } }, Desc = "Stream as a hologram.", Slots = STUDIO_SLOTS },
	{ Id = "studio_star", Name = "Star Studio", Cat = "Studios", Emoji = "⭐", Max = 5, Station = "E2", Kind = "Slot", Rank = 135, Gap = 14,
		Needs = { [0] = { expand = 2 } }, Desc = "Only for the biggest stars.", Slots = STUDIO_SLOTS },

	-- 3. Crate center
	{ Id = "storage", Name = "Crate Storage", Cat = "Crates", Emoji = "📦", Max = 5, Station = "E3", Kind = "Stash", Rank = 50, Gap = 12,
		Needs = { [0] = { expand = 2 } }, Desc = "More space in your crate stash.", Stash = 2 },
	{ Id = "conveyor", Name = "Crate Conveyor", Cat = "Crates", Emoji = "🛤️", Max = 4, Station = "E3", Kind = "Income", Rank = 82, Gap = 14,
		Needs = { [1] = { storage = 1 } }, Desc = "Crates rolling in nonstop.", Income = 0.02 },
	{ Id = "machine", Name = "Unboxing Machine", Cat = "Crates", Emoji = "🎰", Max = 5, Station = "E4", Kind = "Unbox", Rank = 52, Gap = 12,
		Needs = { [0] = { expand = 2 } }, Desc = "Extra unboxing pads; Lv.4 opens crates by itself.", UnboxPads = { 1, 1, 2, 2, 2 }, Income = 0.01 },
	{ Id = "timer", Name = "Timer Booster", Cat = "Crates", Emoji = "⏱️", Max = 5, Station = "E4", Kind = "UnboxSpeed", Rank = 70, Gap = 12,
		Needs = { [1] = { machine = 2 } }, Desc = "Crates open faster.", UnboxSpeed = 0.05 },
	{ Id = "vault", Name = "Premium Vault", Cat = "Crates", Emoji = "🏦", Max = 5, Station = "E5", Kind = "Stash", Rank = 100, Gap = 13,
		Needs = { [0] = { expand = 2 } }, Desc = "Armored stash for rare crates.", Stash = 2 },
	{ Id = "cratelab", Name = "Crate Lab", Cat = "Crates", Emoji = "🧪", Max = 5, Station = "E5", Kind = "Income", Rank = 130, Gap = 14,
		Needs = { [1] = { vault = 2 } }, Desc = "Science makes crates spicier.", Income = 0.02 },
	-- endgame: drones fly around the map, pick up crates and bring them to your stash (CrateDroneService)
	{ Id = "cratedrones", Name = "Crate Drones", Cat = "Crates", Emoji = "🚁", Max = 5, Station = "DR", Kind = "Drones", Rank = 190, Gap = 10,
		Needs = { [0] = { expand = 4 } }, Desc = "Drones collect crates for you, better islands each level." },

	-- crate luck (Wiktor 2026-12-20): better influencers from every crate
	{ Id = "luck", Name = "Lucky Clover", Cat = "Crates", Emoji = "🍀", Max = 5, Station = "LK", Kind = "Luck", Rank = 18, Gap = 30,
		Desc = "Raises your crate luck: rarer influencers.", Luck = { 0.1, 0.25, 0.4, 0.55, 0.75 } },

	-- player power-ups (Wiktor 2026-12-19): faster running, higher jumps
	{ Id = "sprint", Name = "Sprint Track", Cat = "Power", Emoji = "👟", Max = 5, Station = "PS", Kind = "Speed", Rank = 26, Gap = 30,
		Desc = "Run faster everywhere.", Speed = 2 },
	{ Id = "jumppad", Name = "Gravity Pad", Cat = "Power", Emoji = "🦘", Max = 5, Station = "PJ", Kind = "Jump", Rank = 36, Gap = 30,
		Desc = "Jump higher (normal jump inside other bases).", Jump = 3 },

	-- 4. Garage & transport
	{ Id = "garage", Name = "Garage", Cat = "Garage", Emoji = "🚗", Max = 3, Station = "G1", Kind = "Garage", Rank = 14, Gap = 12,
		Desc = "Unlocks buying cars.", Income = 0.01 },
	{ Id = "garage_under", Name = "Underground Garage", Cat = "Garage", Emoji = "🅿️", Max = 3, Station = "G1", Kind = "Income", Rank = 84, Gap = 16,
		Needs = { [1] = { garage = 1 } }, Desc = "A neon ramp down to secret parking.", Income = 0.01 },
	{ Id = "garage_lux", Name = "Luxury Garage", Cat = "Garage", Emoji = "🏎️", Max = 5, Station = "G2", Kind = "Income", Rank = 56, Gap = 12,
		Desc = "Glass showroom for your best rides.", Income = 0.01 },
	{ Id = "helipad", Name = "Helipad", Cat = "Garage", Emoji = "🚁", Max = 3, Station = "G2", Kind = "Income", Rank = 120, Gap = 14,
		Needs = { [1] = { garage_lux = 2 } }, Desc = "On the luxury garage roof.", Income = 0.02 },
	{ Id = "garage_future", Name = "Future Garage", Cat = "Garage", Emoji = "🛸", Max = 5, Station = "CE", Kind = "Income", Rank = 168, Gap = 15,
		Needs = { [0] = { expand = 4 } }, Desc = "Hover-car hangar from 3025.", Income = 0.02 },

	-- 5. Walls & defense
	{ Id = "wall", Name = "Outer Wall", Cat = "Walls", Emoji = "🧱", Max = 5, Station = "D1", Kind = "Fence", Rank = 10, Gap = 25,
		Desc = "Neon wall around your base: thieves must use the gate.", Income = 0.005 },
	{ Id = "reinforce", Name = "Wall Armor", Cat = "Walls", Emoji = "🛡️", Max = 5, Station = "D1", Kind = "Defense", Rank = 42, Gap = 20,
		Needs = { [1] = { wall = 1 } }, Desc = "Armor plates: longer lock.", Lock = 3 },
	{ Id = "wallheight", Name = "Wall Height", Cat = "Walls", Emoji = "📏", Max = 5, Station = "D1", Kind = "Defense", Rank = 66, Gap = 18,
		Needs = { [1] = { wall = 1 } }, Desc = "Taller walls: longer lock.", Lock = 3 },
	{ Id = "gate", Name = "Main Gate", Cat = "Walls", Emoji = "🚪", Max = 5, Station = "D2", Kind = "Lock", Rank = 4, Gap = 30,
		Desc = "Lets you lock your base against thieves.", Lock = { 30, 40, 50, 60, 75 } },
	{ Id = "towers", Name = "Watchtowers", Cat = "Walls", Emoji = "🗼", Max = 5, Station = "D2", Kind = "Turret", Rank = 33, Gap = 22,
		Needs = { [1] = { wall = 1 } }, Desc = "Towers with an anti-thief turret.", TurretRange = { 40, 46, 52, 58, 66 } },
	{ Id = "lasers", Name = "Laser System", Cat = "Walls", Emoji = "🔺", Max = 5, Station = "D2", Kind = "Turret", Rank = 78, Gap = 18,
		Needs = { [1] = { towers = 1 } }, Desc = "Turret hits harder and faster.", TurretDamage = 6, TurretRate = 0.25 },

	-- 6. Armory & security (West wing)
	{ Id = "armory", Name = "Armory", Cat = "Security", Emoji = "🔫", Max = 5, Station = "W3", Kind = "Armory", Rank = 24, Gap = 10,
		Needs = { [0] = { expand = 1 } }, Desc = "Unlocks buying weapons.", Income = 0.01 },
	{ Id = "security", Name = "Security Center", Cat = "Security", Emoji = "🚨", Max = 5, Station = "W4", Kind = "Defense", Rank = 58, Gap = 11,
		Needs = { [0] = { expand = 1 } }, Desc = "Guards keep the lock up longer.", Lock = 2 },
	{ Id = "drones", Name = "Drone Room", Cat = "Security", Emoji = "🛸", Max = 5, Station = "W4", Kind = "Turret", Rank = 96, Gap = 13,
		Needs = { [1] = { security = 2 } }, Desc = "Drones help the turret.", TurretDamage = 3 },
	{ Id = "monitoring", Name = "Monitoring Center", Cat = "Security", Emoji = "📡", Max = 5, Station = "W5", Kind = "Turret", Rank = 112, Gap = 12,
		Needs = { [0] = { expand = 1 } }, Desc = "Cameras give the turret more range.", TurretRange = 4 },

	-- 7. VIP & fun (inside the HQ)
	{ Id = "salon", Name = "VIP Lounge", Cat = "VIP", Emoji = "🛋️", Max = 5, Station = "TB", Kind = "Income", Rank = 30, Gap = 9,
		Needs = { [1] = { floor2 = 3 } }, Desc = "2nd floor, left.", Income = 0.015 },
	{ Id = "party", Name = "Party Hall", Cat = "VIP", Emoji = "🪩", Max = 5, Station = "TB", Kind = "Income", Rank = 55, Gap = 9,
		Needs = { [1] = { floor2 = 3 } }, Desc = "2nd floor, right.", Income = 0.015 },
	{ Id = "gaming", Name = "Gaming Hall", Cat = "VIP", Emoji = "🕹️", Max = 5, Station = "TC", Kind = "Income", Rank = 72, Gap = 9,
		Needs = { [1] = { floor3 = 3 } }, Desc = "3rd floor, left.", Income = 0.015 },
	{ Id = "restaurant", Name = "Influencer Restaurant", Cat = "VIP", Emoji = "🍔", Max = 5, Station = "TC", Kind = "Income", Rank = 88, Gap = 9,
		Needs = { [1] = { floor3 = 3 } }, Desc = "3rd floor, right.", Income = 0.015 },
	{ Id = "pool", Name = "Rooftop Pool", Cat = "VIP", Emoji = "🏊", Max = 3, Station = "TD", Kind = "Income", Rank = 118, Gap = 12,
		Needs = { [1] = { roofvip = 1 } }, Desc = "Glowing pool on the roof.", Income = 0.02 },
	{ Id = "terrace", Name = "Panorama Terrace", Cat = "VIP", Emoji = "🌇", Max = 3, Station = "TD", Kind = "Income", Rank = 145, Gap = 14,
		Needs = { [1] = { roofvip = 1 } }, Desc = "Glass terrace sticking out of the 4th floor.", Income = 0.02 },

	-- 8. Special tech (Back deck)
	{ Id = "generator", Name = "Power Generator", Cat = "Tech", Emoji = "🔋", Max = 5, Station = "K1", Kind = "Offline", Rank = 115, Gap = 14,
		Needs = { [0] = { expand = 3 } }, Desc = "Store more cash while offline.",
		Offline = { 15e6, 50e6, 140e6, 390e6, 990e6 } },
	{ Id = "fame", Name = "Fame Center", Cat = "Tech", Emoji = "🌟", Max = 5, Station = "K2", Kind = "Income", Rank = 138, Gap = 15,
		Needs = { [0] = { expand = 3 } }, Desc = "Turns fame into money.", Income = 0.04 },
	{ Id = "techlab", Name = "Tech Lab", Cat = "Tech", Emoji = "🔬", Max = 5, Station = "K3", Kind = "Income", Rank = 158, Gap = 16,
		Needs = { [0] = { expand = 3 } }, Desc = "Better gear, better content.", Income = 0.025 },
	{ Id = "automation", Name = "Automation Center", Cat = "Tech", Emoji = "🤖", Max = 5, Station = "K4", Kind = "Income", Rank = 175, Gap = 14,
		Needs = { [0] = { expand = 3 } }, Desc = "Robots edit the videos.", Income = 0.025 },
	{ Id = "viraltower", Name = "Viral Tower", Cat = "Tech", Emoji = "📶", Max = 5, Station = "K5", Kind = "Income", Rank = 185, Gap = 12,
		Needs = { [0] = { expand = 3 } }, Desc = "Beams your content to the whole server.", Income = 0.04 },

	-- Extras (one purchase each)
	{ Id = "neonfloor", Name = "Neon Floors", Cat = "Extras", Emoji = "🟪", Max = 1, Station = "TA", Kind = "Income", Rank = 125, Gap = 1,
		Desc = "Your whole floor lights up.", Income = 0.015 },
	{ Id = "stairs", Name = "Glowing Stairs", Cat = "Extras", Emoji = "🪜", Max = 1, Station = "TF", Kind = "Income", Rank = 75, Gap = 1,
		Needs = { [1] = { floor2 = 1 } }, Desc = "Light-up stairs to the 2nd floor.", Income = 0.015 },
	{ Id = "autodoors", Name = "Auto Doors", Cat = "Extras", Emoji = "🚪", Max = 1, Station = "TE", Kind = "Income", Rank = 40, Gap = 1,
		Needs = { [1] = { main = 3 } }, Desc = "Sci-fi sliding doors on the HQ.", Income = 0.015 },
	{ Id = "glassceil", Name = "Glass Ceilings", Cat = "Extras", Emoji = "🔷", Max = 1, Station = "TA", Kind = "Income", Rank = 150, Gap = 1,
		Needs = { [1] = { roofvip = 1 } }, Desc = "Glass dome over the rooftop.", Income = 0.015 },
	{ Id = "streetlamps", Name = "Neon Street Lamps", Cat = "Extras", Emoji = "💡", Max = 1, Station = "D1", Kind = "Income", Rank = 155, Gap = 1,
		Desc = "Lamps along your base.", Income = 0.015 },
	{ Id = "fountain", Name = "Holo Fountain", Cat = "Extras", Emoji = "⛲", Max = 1, Station = "TE", Kind = "Income", Rank = 62, Gap = 1,
		Desc = "Hologram fountain in your yard.", Income = 0.015 },
	{ Id = "extelev", Name = "Outside Elevators", Cat = "Extras", Emoji = "🛗", Max = 1, Station = "TF", Kind = "Speed", Rank = 180, Gap = 1,
		Needs = { [1] = { floor4 = 3, expand = 3 } }, Desc = "Capsule lifts on the back of the HQ.", Speed = 2, Income = 0.015 },
	{ Id = "hover", Name = "Floating Platforms", Cat = "Extras", Emoji = "🛸", Max = 1, Station = "CW", Kind = "Jump", Rank = 172, Gap = 1,
		Needs = { [0] = { expand = 4 } }, Desc = "Platforms hovering over your base.", Jump = 8 },
	{ Id = "screen", Name = "Fame Screen", Cat = "Extras", Emoji = "📺", Max = 1, Station = "TE", Kind = "Income", Rank = 165, Gap = 1,
		Needs = { [1] = { roofvip = 1 } }, Desc = "Giant screen with your popularity.", Income = 0.015 },
	{ Id = "secret", Name = "Secret Bunker", Cat = "Extras", Emoji = "🕳️", Max = 1, Station = "CW", Kind = "Income", Rank = 200, Gap = 1,
		Needs = { [0] = { expand = 4 } }, Desc = "Hidden room under your base.", Income = 0.02 },

	-- FAME TOWER (TowerService: auto-battler; stands in the front yard, grows with the owner's record)
	{ Id = "fametower", Name = "Fame Tower", Cat = "VIP", Emoji = "🗼", Max = 1, Station = "FT", Kind = "Tower", Rank = 28.5, Gap = 1,
		Desc = "Your own tower: send an influencer up, floor by floor.", Income = 0.02 },

	-- FUSION MACHINE (Wiktor 2026-12-24, FusionService): two influencers in, one hybrid out (rules: Config.Fusion)
	{ Id = "fusion", Name = "Fusion Machine", Cat = "Tech", Emoji = "🧬", Max = 1, Station = "FU", Kind = "Fusion", Rank = 32.5, Gap = 1,
		Desc = "Put in two influencers, pull the lever, get a hybrid." },

	-- AIRSHIP (Wiktor 2026-12-22): hovers over the base with the owner's name and level title for the whole
	-- server; clear of the Fame Tower, which can grow to any height (see L.airship in BaseBuilder)
	{ Id = "airship", Name = "Airship", Cat = "Extras", Emoji = "🎈", Max = 1, Station = "TE", Kind = "Income", Rank = 90, Gap = 1,
		Desc = "A blimp over your base with your name and title.", Income = 0.05 },

	-- Base expansion: each level adds floor in another direction
	{ Id = "expand", Name = "Base Expansion", Cat = "Expansion", Emoji = "🗺️", Max = 4, Station = "TA", Kind = "Expansion", Rank = 20, Gap = 1,
		Ranks = { 20, 48, 105, 160 }, LevelNames = { "West Wing", "East Wing", "Back Deck", "Corner Decks" },
		Desc = "More land for more buildings." },
} :: { Upgrade }

-- The expansion circle stands where the new land will be (just inside the current edge), so it gets
-- its own station per level instead of TA.
BasePlan.ExpandStations = { "XW", "XE", "XK", "XC" }
BasePlan.Stations.XW = { X = -25, Z = 1 }
BasePlan.Stations.XE = { X = 25, Z = 1 }
BasePlan.Stations.XK = { X = -24, Z = -39.5 }
BasePlan.Stations.XC = { X = -57, Z = -40 }

BasePlan.ById = {} :: { [string]: Upgrade }
for _, u in BasePlan.Upgrades do
	BasePlan.ById[u.Id] = u
end

----------------------------------------------------------------------
-- Progression: every (upgrade, level) sorted by rank, priced by position.
----------------------------------------------------------------------
export type Step = { Id: string, Level: number, Index: number, Price: number, Rank: number, Station: string }

local function niceRound(v: number): number
	if v < 1000 then
		return math.floor(v / 5 + 0.5) * 5
	end
	local mag = 10 ^ (math.floor(math.log10(v)) - 1)
	return math.floor(v / mag + 0.5) * mag
end

BasePlan.Steps = {} :: { Step }
BasePlan.StepOf = {} :: { [string]: { Step } }
do
	local list = {}
	for order, u in BasePlan.Upgrades do
		for lvl = 1, u.Max do
			local rank = if u.Ranks then u.Ranks[lvl] else u.Rank + (lvl - 1) * u.Gap
			table.insert(list, { Id = u.Id, Level = lvl, Rank = rank, Order = order })
		end
	end
	table.sort(list, function(a, b)
		if a.Rank ~= b.Rank then
			return a.Rank < b.Rank
		end
		if a.Order ~= b.Order then
			return a.Order < b.Order
		end
		return a.Level < b.Level
	end)
	local n = #list
	local span = math.log(BasePlan.LastPrice / BasePlan.FirstPrice)
	for i, s in list do
		local u = BasePlan.ById[s.Id]
		local station = u.Station
		if u.Id == "expand" then
			station = BasePlan.ExpandStations[s.Level]
		end
		local step: Step = {
			Id = s.Id,
			Level = s.Level,
			Index = i,
			-- slightly bent geometric curve: early steps climb a bit faster, late steps a bit slower
			Price = niceRound(BasePlan.FirstPrice * math.exp(span * ((i - 1) / math.max(1, n - 1)) ^ BasePlan.CurveBend)),
			Rank = s.Rank,
			Station = station,
		}
		BasePlan.Steps[i] = step
		BasePlan.StepOf[s.Id] = BasePlan.StepOf[s.Id] or {}
		BasePlan.StepOf[s.Id][s.Level] = step
	end
end
BasePlan.StepCount = #BasePlan.Steps

----------------------------------------------------------------------
-- Queries
----------------------------------------------------------------------
local function baseOf(data: any): { [string]: number }
	if type(data) == "table" and type(data.Base) == "table" then
		return data.Base
	end
	return {}
end

function BasePlan.Level(data: any, id: string): number
	local v = baseOf(data)[id]
	return if type(v) == "number" then v else 0
end

function BasePlan.Price(id: string, level: number): number?
	local s = BasePlan.StepOf[id]
	local step = s and s[level]
	return step and step.Price
end

function BasePlan.StationOf(id: string, level: number): string?
	local s = BasePlan.StepOf[id]
	local step = s and s[level]
	return step and step.Station
end

-- needs of a step are met?
function BasePlan.NeedsMet(data: any, id: string, level: number): boolean
	local u = BasePlan.ById[id]
	if not u or not u.Needs then
		return true
	end
	for _, key in { 0, level } do
		local req = u.Needs[key]
		if req then
			for other, l in req do
				if BasePlan.Level(data, other) < l then
					return false
				end
			end
		end
	end
	return true
end

-- Steps that show a circle right now.
function BasePlan.Offered(data: any): { Step }
	local out = {}
	local seen = 0
	local usedStation: { [string]: boolean } = {}
	for _, step in BasePlan.Steps do
		local lvl = BasePlan.Level(data, step.Id)
		if step.Level > lvl then
			seen += 1
			if seen > BasePlan.WINDOW then
				break
			end
			-- only the next level of an upgrade, first unbought step of a station, needs met
			if step.Level == lvl + 1 and not usedStation[step.Station] and BasePlan.NeedsMet(data, step.Id, step.Level) then
				table.insert(out, step)
			end
			usedStation[step.Station] = true
		end
	end
	return out
end

function BasePlan.IsOffered(data: any, id: string): (boolean, Step?)
	for _, step in BasePlan.Offered(data) do
		if step.Id == id then
			return true, step
		end
	end
	return false, nil
end

-- cheapest offered step: (id, level, price)
function BasePlan.Cheapest(data: any): (string?, number, number)
	local best: Step? = nil
	for _, step in BasePlan.Offered(data) do
		if not best or step.Price < best.Price then
			best = step
		end
	end
	if best then
		return best.Id, best.Level, best.Price
	end
	return nil, 0, 0
end

function BasePlan.Progress(data: any): (number, number)
	local done = 0
	for _, u in BasePlan.Upgrades do
		done += math.min(BasePlan.Level(data, u.Id), u.Max)
	end
	return done, BasePlan.StepCount
end

-- stat value of an upgrade at a level (number = per level, array = cumulative)
function BasePlan.StatAt(u: Upgrade, stat: string, level: number): number
	local v = (u :: any)[stat]
	if level <= 0 or v == nil then
		return 0
	end
	if type(v) == "number" then
		return v * level
	end
	return tonumber(v[math.min(level, #v)]) or 0
end

local STATS = { "Slots", "Income", "Lock", "Offline", "Speed", "Jump", "UnboxPads", "Stash", "UnboxSpeed", "TurretRange", "TurretDamage", "TurretRate", "Luck" }

export type Totals = {
	Slots: number,
	Income: number,
	Lock: number,
	Offline: number,
	Speed: number,
	Jump: number,
	UnboxPads: number,
	Stash: number,
	UnboxSpeed: number,
	TurretRange: number,
	TurretDamage: number,
	TurretRate: number,
	Luck: number,
	Turret: boolean,
	Expansion: number,
}

function BasePlan.Totals(data: any): Totals
	local t: any = {}
	for _, s in STATS do
		t[s] = 0
	end
	for _, u in BasePlan.Upgrades do
		local lvl = BasePlan.Level(data, u.Id)
		if lvl > 0 then
			for _, s in STATS do
				t[s] += BasePlan.StatAt(u, s, lvl)
			end
		end
	end
	t.Turret = BasePlan.Level(data, "towers") > 0
	if BasePlan.Level(data, "gate") <= 0 then
		t.Lock = 0 -- armor / height / guards only lengthen the lock of a built gate
	end
	t.Expansion = BasePlan.Level(data, "expand")
	t.UnboxSpeed = math.min(t.UnboxSpeed, 0.5)
	-- movement caps (combat / stealing balance): WalkSpeed max +16, JumpPower max +25
	t.Speed = math.min(t.Speed, BasePlan.MaxSpeedBonus)
	t.Jump = math.min(t.Jump, BasePlan.MaxJumpBonus)
	return t :: Totals
end

-- Crate Drones per level: how many drones fly and which islands (MapService zone ids) they reach.
-- Upgraded drones go for the most valuable crate (highest Crate Order) they can reach.
BasePlan.DroneLevels = {
	{ Count = 1, Zones = { "hub" }, Speed = 70, Label = "Creator Island" },
	{ Count = 2, Zones = { "hub", "desert", "boo" }, Speed = 85, Label = "Neon Desert + Boo Hollow" },
	{ Count = 3, Zones = { "hub", "desert", "boo", "jungle", "frost" }, Speed = 100, Label = "Jungle + Frost Peaks" },
	{ Count = 4, Zones = { "hub", "desert", "boo", "jungle", "frost", "swamp", "candy", "lava" }, Speed = 115, Label = "Swamp + Candy + Lava Rift" },
	{ Count = 5, Zones = { "hub", "desert", "boo", "jungle", "frost", "swamp", "candy", "lava", "underburn", "cloud", "moon" }, Speed = 135, Label = "Underburn + Cloud + Moon" },
}

function BasePlan.DroneInfo(data: any): any?
	local lvl = BasePlan.Level(data, "cratedrones")
	if lvl <= 0 then
		return nil
	end
	return BasePlan.DroneLevels[math.min(lvl, #BasePlan.DroneLevels)]
end

-- the Unboxing Machine from this level on opens finished pad crates automatically (midgame, ~step 110);
-- the owner can switch it off at the machine (data.AutoOpenOff)
BasePlan.AutoOpenLevel = 4
function BasePlan.HasAutoOpen(data: any): boolean
	return BasePlan.Level(data, "machine") >= BasePlan.AutoOpenLevel
end

-- luck bonus from the Lucky Clover (0 .. 0.75), added to the base x1
function BasePlan.LuckBonus(data: any): number
	local u = BasePlan.ById.luck
	return if u then BasePlan.StatAt(u, "Luck", BasePlan.Level(data, "luck")) else 0
end

-- short perk text of buying `level` (what this level adds)
function BasePlan.Describe(id: string, level: number): string
	local u = BasePlan.ById[id]
	if not u then
		return ""
	end
	if u.Id == "expand" and u.LevelNames then
		return "+" .. (u.LevelNames[level] or "land")
	end
	if u.Kind == "Drones" then
		local d = BasePlan.DroneLevels[level]
		if not d then
			return ""
		end
		if level == 1 then
			return "1 crate drone: " .. d.Label
		end
		return "+1 drone, reaches " .. d.Label
	end
	if u.Kind == "Fusion" then
		return "Fuses 2 influencers into 1"
	end
	local function delta(stat: string): number
		return BasePlan.StatAt(u, stat, level) - BasePlan.StatAt(u, stat, level - 1)
	end
	local parts = {}
	local d = delta("Slots")
	if d > 0 then
		table.insert(parts, string.format("+%d slot%s", d, if d > 1 then "s" else ""))
	end
	d = delta("Income")
	if d > 0 then
		table.insert(parts, string.format("+%g%% income", math.floor(d * 1000 + 0.5) / 10))
	end
	d = delta("Lock")
	if d > 0 then
		table.insert(parts, if level == 1 and u.Id == "gate" then string.format("Lock %ds", d) else string.format("+%ds lock", d))
	end
	d = delta("Offline")
	if d > 0 then
		table.insert(parts, string.format("+$%gM offline cash", d / 1e6))
	end
	d = delta("Speed")
	if d > 0 then
		table.insert(parts, string.format("+%g speed", d))
	end
	d = delta("Jump")
	if d > 0 then
		table.insert(parts, string.format("+%g jump", d))
	end
	d = delta("UnboxPads")
	if d > 0 then
		table.insert(parts, string.format("+%d unbox pad", d))
	end
	d = delta("Stash")
	if d > 0 then
		table.insert(parts, string.format("+%d stash", d))
	end
	d = delta("UnboxSpeed")
	if d > 0 then
		table.insert(parts, string.format("-%d%% open time", math.floor(d * 100 + 0.5)))
	end
	d = delta("TurretRange")
	if d > 0 then
		table.insert(parts, if level == 1 and u.Id == "towers" then "Turret" else string.format("+%d turret range", d))
	end
	d = delta("TurretDamage")
	if d > 0 then
		table.insert(parts, string.format("+%d turret dmg", d))
	end
	d = delta("Luck")
	if d > 0 then
		table.insert(parts, string.format("+%gx luck", math.floor(d * 100 + 0.5) / 100))
	end
	if level == 1 then
		if u.Kind == "Garage" then
			table.insert(parts, 1, "Unlocks cars")
		elseif u.Kind == "Armory" then
			table.insert(parts, 1, "Unlocks weapons")
		elseif u.Kind == "Tower" then
			table.insert(parts, 1, "Auto-battles for crates")
		elseif u.Kind == "Fence" then
			table.insert(parts, 1, "Blocks thieves")
		end
	end
	if u.Kind == "Unbox" and level == BasePlan.AutoOpenLevel then
		table.insert(parts, 1, "Auto-opens crates")
	end
	if #parts == 0 then
		return "Looks awesome"
	end
	return table.concat(parts, ", ")
end

-- display name of a step ("Pro Studio Lv.3", "Base Expansion: West Wing")
function BasePlan.StepName(id: string, level: number): string
	local u = BasePlan.ById[id]
	if not u then
		return tostring(id)
	end
	if u.LevelNames and u.LevelNames[level] then
		return u.LevelNames[level]
	end
	if u.Max <= 1 then
		return u.Name
	end
	return string.format("%s Lv.%d", u.Name, level)
end

-- clean a saved base table: known ids, integer levels 1..Max
function BasePlan.Sanitize(base: any): { [string]: number }
	local out = {}
	if type(base) ~= "table" then
		return out
	end
	for id, lvl in base do
		local u = type(id) == "string" and BasePlan.ById[id] or nil
		local n = tonumber(lvl)
		if u and n and n == n then
			n = math.clamp(math.floor(n), 0, u.Max)
			if n > 0 then
				out[id] = n
			end
		end
	end
	return out
end

-- total money spent on a base (for refunds)
function BasePlan.Spent(base: any): number
	local total = 0
	for id, lvl in BasePlan.Sanitize(base) do
		for l = 1, lvl do
			total += BasePlan.Price(id, l) or 0
		end
	end
	return total
end

return BasePlan
