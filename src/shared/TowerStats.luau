--!strict
-- TowerStats: rules of the Fame Tower auto-battle (server decides, client uses it for previews).
-- Everything is deterministic: the same (floor, seed) gives the same rival and the same fight, so a
-- climb saved before a disconnect continues exactly where it was. Tuning: Config.Tower.
local Config = require(script.Parent.Config)
local FighterStats = require(script.Parent.FighterStats)

local TowerStats = {}

local T = Config.Tower

export type Fighter = {
	Id: string,
	Mutation: string,
	Name: string,
	Type: string,
	MaxHP: number,
	Atk: number,
	Spd: number,
	Crit: number,
	Boss: boolean?,
}
-- T = seconds from the start of the fight, By = 1 (player's fighter) or 2 (rival), HP = target's HP after the hit
export type Hit = { T: number, By: number, Dmg: number, Crit: boolean, Special: boolean, HP: number }
export type Result = { Win: boolean, Duration: number, Hits: { Hit }, HP: number, FoeHP: number } -- HP / FoeHP = fractions left

local function upgradeBonus(upgrades: { [string]: number }?, key: string): number
	for _, u in T.Upgrades do
		if u.Key == key then
			local lv = tonumber(upgrades and upgrades[key]) or 0
			return u.Per * math.clamp(lv, 0, u.Max)
		end
	end
	return 0
end

function TowerStats.HealFraction(upgrades: { [string]: number }?): number
	return T.HealAfterWin + upgradeBonus(upgrades, "Heal")
end

-- opts: Level (player's Fame level), Copies (stars), Upgrades (training), Power (extra multiplier: boost, continues)
function TowerStats.Fighter(id: string, mutation: string?, opts: { Level: number?, Copies: number?, Upgrades: { [string]: number }?, Power: number? }): Fighter
	local inf = Config.Influencers[id]
	local st = FighterStats.Get(id, mutation)
	local mult = (1 + T.FamePerLevel * math.max(0, (opts.Level or 1) - 1))
		* (1 + T.PerStar * (Config.StarsFromCopies(opts.Copies) - 1))
		* (opts.Power or 1)
	return {
		Id = id,
		Mutation = mutation or "Normal",
		Name = if inf then inf.Name else id,
		Type = st.Type,
		MaxHP = math.floor(st.HP * mult * (1 + upgradeBonus(opts.Upgrades, "HP"))),
		Atk = st.Atk * mult * (1 + upgradeBonus(opts.Upgrades, "Atk")),
		Spd = st.Spd,
		Crit = T.CritChance + upgradeBonus(opts.Upgrades, "Crit"),
	}
end

-- One number for the UI: how strong the fighter is overall.
function TowerStats.Power(f: Fighter): number
	return math.floor(math.sqrt(f.MaxHP * f.Atk) + 0.5)
end

function TowerStats.IsBoss(floor: number): boolean
	return floor % T.BossEvery == 0
end

-- Random rival. Its strength comes from the floor only; rarity and mutation are for the show
-- (rarer rivals higher up), the type matters for the type triangle.
function TowerStats.Foe(floor: number, seed: number): Fighter
	local rng = Random.new(seed)
	local boss = TowerStats.IsBoss(floor)
	local top = #Config.RarityList
	local order = math.clamp(math.floor(1 + floor / 10 + rng:NextNumber(-1, 1.5)) + (if boss then 1 else 0), 1, top)
	local rarity = Config.RarityList[order]
	local pool = {}
	for _, inf in Config.InfluencerList do
		if inf.Rarity == rarity then
			table.insert(pool, inf)
		end
	end
	local inf = pool[rng:NextInteger(1, #pool)]
	local mutation = "Normal"
	if boss or rng:NextNumber() < math.min(0.5, floor / 100) then
		mutation = Config.Mutations[rng:NextInteger(2, math.clamp(2 + math.floor(floor / 20), 2, #Config.Mutations))].Name
	end
	local scale = T.Foe.Growth ^ (floor - 1)
	local function vary(): number
		return rng:NextNumber(1 - T.Foe.Spread, 1 + T.Foe.Spread)
	end
	return {
		Id = inf.Id,
		Mutation = mutation,
		Name = inf.Name,
		Type = FighterStats.TypeOf(inf.Id),
		MaxHP = math.floor(T.Foe.HP * scale * vary() * (if boss then T.Foe.BossHP else 1)),
		Atk = T.Foe.Atk * scale * vary() * (if boss then T.Foe.BossAtk else 1),
		Spd = rng:NextInteger(10, 20),
		Crit = T.CritChance,
		Boss = boss,
	}
end

function TowerStats.TypeMult(attackerType: string, defenderType: string): number
	local m = FighterStats.TypeMult(attackerType, defenderType)
	return if m > 1 then T.TypeStrong elseif m < 1 then T.TypeWeak else 1
end

local function attackInterval(spd: number): number
	return math.clamp(1.75 - spd * 0.028, 0.8, 1.75)
end

-- Plays the whole fight. hp / foeHP = fractions both sides start with.
function TowerStats.Simulate(me: Fighter, foe: Fighter, seed: number, hp: number, foeHP: number): Result
	local rng = Random.new(seed)
	local sides = { me, foe }
	local left = { math.max(1, me.MaxHP * hp), math.max(1, foe.MaxHP * foeHP) }
	local nextAt = { attackInterval(me.Spd) * 0.6, attackInterval(foe.Spd) * 0.6 }
	if nextAt[1] == nextAt[2] then
		nextAt[2] += 0.05
	end
	local count = { 0, 0 }
	local hits: { Hit } = {}
	local now = 0
	while true do
		local by = if nextAt[1] <= nextAt[2] then 1 else 2
		if nextAt[by] > T.MaxFightSeconds then
			break
		end
		now = nextAt[by]
		local a, d = sides[by], sides[3 - by]
		count[by] += 1
		local special = count[by] % T.SpecialEvery == 0
		local crit = rng:NextNumber() < a.Crit
		local dmg = a.Atk * rng:NextNumber(0.85, 1.15) * TowerStats.TypeMult(a.Type, d.Type)
		dmg *= (if special then T.SpecialMult else 1) * (if crit then T.CritMult else 1)
		dmg = math.max(1, math.floor(dmg + 0.5))
		left[3 - by] = math.max(0, left[3 - by] - dmg)
		table.insert(hits, { T = now, By = by, Dmg = dmg, Crit = crit, Special = special, HP = left[3 - by] })
		if left[3 - by] <= 0 then
			break
		end
		nextAt[by] += attackInterval(a.Spd)
	end
	local myFrac, foeFrac = left[1] / me.MaxHP, left[2] / foe.MaxHP
	local win = if foeFrac <= 0 then true elseif myFrac <= 0 then false else myFrac >= foeFrac -- time over: healthier side wins
	return { Win = win, Duration = now, Hits = hits, HP = myFrac, FoeHP = foeFrac }
end

return TowerStats
