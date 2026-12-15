--!strict
-- ArenaStats: shared battle math for the PvP influencer arena (server + client preview).
-- Stats are derived from rarity, mutation and a stable hash of the influencer Id,
-- so no new data is stored. An influencer can override its type with `ArenaType` in Config.
local Config = require(script.Parent.Config)

local ArenaStats = {}

ArenaStats.TEAM_SIZE = 3

-- Type triangle: Hype beats Drama, Drama beats Chill, Chill beats Hype.
ArenaStats.TypeOrder = { "Hype", "Drama", "Chill" }
ArenaStats.Types = {
	Hype = { Name = "Hype", Emoji = "🔥", Color = Color3.fromRGB(255, 120, 40), Beats = "Drama" },
	Drama = { Name = "Drama", Emoji = "🍿", Color = Color3.fromRGB(200, 70, 255), Beats = "Chill" },
	Chill = { Name = "Chill", Emoji = "🧊", Color = Color3.fromRGB(60, 200, 255), Beats = "Hype" },
}

ArenaStats.Moves = {
	Attack = { Key = "Attack", Name = "Hot Take", Power = 1.0, Accuracy = 1.0, Cooldown = 0 },
	Special = { Key = "Special", Name = "Special", Power = 1.6, Accuracy = 0.85, Cooldown = 2 },
	Guard = { Key = "Guard", Name = "Collab Guard", Power = 0, Accuracy = 1.0, Cooldown = 0 },
}
-- Special per type (Chill's special hits softer but heals)
ArenaStats.Specials = {
	Hype = { Name = "Viral Clip", Power = 1.6, Accuracy = 0.85, Heal = 0 },
	Drama = { Name = "Callout Video", Power = 1.75, Accuracy = 0.75, Heal = 0 },
	Chill = { Name = "Lofi Stream", Power = 1.2, Accuracy = 0.95, Heal = 0.2 },
}
ArenaStats.GUARD_HEAL = 0.08
ArenaStats.GUARD_REDUCTION = 0.5
ArenaStats.CRIT_CHANCE = 0.1
ArenaStats.CRIT_MULT = 1.5
ArenaStats.TYPE_STRONG = 1.5
ArenaStats.TYPE_WEAK = 0.67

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

function ArenaStats.TypeOf(id: string): string
	local inf: any = Config.Influencers[id]
	if inf and type(inf.ArenaType) == "string" and ArenaStats.Types[inf.ArenaType] then
		return inf.ArenaType
	end
	return ArenaStats.TypeOrder[(hash(id) % 3) + 1]
end

export type Stats = { HP: number, Atk: number, Spd: number, Type: string, Power: number }

function ArenaStats.Get(id: string, mutation: string?): Stats
	local inf: any = Config.Influencers[id]
	local rarity = inf and Config.Rarities[inf.Rarity]
	local o = (rarity and rarity.Order) or 1
	local m = mutationMult(mutation)
	local h = hash(id)
	local hp = math.floor(70 + 22 * o + 6 * m + (h % 11))
	local atk = math.floor(10 + 4 * o + 1.5 * m + (math.floor(h / 11) % 5))
	local spd = 8 + o + (math.floor(h / 55) % 12)
	return { HP = hp, Atk = atk, Spd = spd, Type = ArenaStats.TypeOf(id), Power = hp + atk * 4 + spd }
end

function ArenaStats.TypeMult(attackerType: string, defenderType: string): number
	local a = ArenaStats.Types[attackerType]
	local d = ArenaStats.Types[defenderType]
	if not a or not d then
		return 1
	end
	if a.Beats == defenderType then
		return ArenaStats.TYPE_STRONG
	elseif d.Beats == attackerType then
		return ArenaStats.TYPE_WEAK
	end
	return 1
end

-- Best team from a data.Influencers-like table { [uid] = {Uid, Id, Mutation} }
function ArenaStats.AutoTeam(influencers: { [string]: any }?): { string }
	local list = {}
	for uid, rec in influencers or {} do
		if type(rec) == "table" and type(rec.Id) == "string" then
			table.insert(list, { Uid = rec.Uid or uid, Power = ArenaStats.Get(rec.Id, rec.Mutation).Power })
		end
	end
	table.sort(list, function(a, b)
		return a.Power > b.Power
	end)
	local team = {}
	for i = 1, math.min(ArenaStats.TEAM_SIZE, #list) do
		table.insert(team, list[i].Uid)
	end
	return team
end

return ArenaStats
