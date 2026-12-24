--!strict
-- FighterStats: base battle stats and types of influencers, used by the Fame Tower (server + client preview).
-- Stats are derived from rarity, mutation and a stable hash of the influencer Id,
-- so no new data is stored.
local Config = require(script.Parent.Config)

local FighterStats = {}

-- Type triangle: Hype beats Drama, Drama beats Chill, Chill beats Hype.
FighterStats.TypeOrder = { "Hype", "Drama", "Chill" }
FighterStats.Types = {
	Hype = { Name = "Hype", Emoji = "🔥", Color = Color3.fromRGB(255, 120, 40), Beats = "Drama" },
	Drama = { Name = "Drama", Emoji = "🍿", Color = Color3.fromRGB(200, 70, 255), Beats = "Chill" },
	Chill = { Name = "Chill", Emoji = "🧊", Color = Color3.fromRGB(60, 200, 255), Beats = "Hype" },
}

FighterStats.TYPE_STRONG = 1.5
FighterStats.TYPE_WEAK = 0.67

local function hash(s: string): number
	local h = 5381
	for i = 1, #s do
		h = (h * 33 + string.byte(s, i)) % 2147483647
	end
	return h
end

local function mutationMult(name: string?): number
	for _, m in Config.Mutations do
		if m.Name == name then
			return m.Mult
		end
	end
	return 1
end

function FighterStats.TypeOf(id: string): string
	return FighterStats.TypeOrder[(hash(id) % 3) + 1]
end

export type Stats = { HP: number, Atk: number, Spd: number, Type: string, Power: number }

function FighterStats.Get(id: string, mutation: string?): Stats
	local inf: any = Config.Influencers[id]
	local rarity = inf and Config.Rarities[inf.Rarity]
	local o = (rarity and rarity.Order) or 1
	local m = mutationMult(mutation)
	local h = hash(id)
	local hp = math.floor(70 + 22 * o + 6 * m + (h % 11))
	local atk = math.floor(10 + 4 * o + 1.5 * m + (math.floor(h / 11) % 5))
	local spd = 8 + o + (math.floor(h / 55) % 12)
	return { HP = hp, Atk = atk, Spd = spd, Type = FighterStats.TypeOf(id), Power = hp + atk * 4 + spd }
end

function FighterStats.TypeMult(attackerType: string, defenderType: string): number
	local a = FighterStats.Types[attackerType]
	local d = FighterStats.Types[defenderType]
	if not a or not d then
		return 1
	end
	if a.Beats == defenderType then
		return FighterStats.TYPE_STRONG
	elseif d.Beats == attackerType then
		return FighterStats.TYPE_WEAK
	end
	return 1
end

return FighterStats
