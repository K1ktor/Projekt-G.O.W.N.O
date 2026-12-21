--!strict
-- Trade-up: Cost influencerów jednej rzadkości z jednej skrzynki -> 1 influencer następnej rzadkości
-- z tej samej skrzynki. Czysta logika wspólna dla serwera (TradeUpService) i klienta (UI/TradeUp).
--   * Każda KOPIA liczy się jako jeden influencer (rekord z Copies = 7 to 7 sztuk).
--   * Domowa skrzynka influencera = pole Crate w Config.InfluencerList.
--   * Gdy skrzynka nie ma następnej rzadkości, bierzemy najbliższą wyższą, którą ma. Najwyższa = koniec.
--   * Mutacja: 10 sztuk z tą samą mutacją -> wynik też ją ma. Inaczej wynik jest Normal.
--   * Ulubieni (Favorite) nigdy nie wchodzą do wymiany.
local Config = require(script.Parent.Config)

local TradeUp = {}

TradeUp.Cost = 10

export type Picks = { [string]: number } -- uid -> ile kopii

-- pule: crateId -> rzadkość -> lista id
local pools: { [string]: { [string]: { string } } } = {}
for _, inf in Config.InfluencerList :: { any } do
	local crate = inf.Crate
	if type(crate) == "string" and Config.Crates[crate] then
		pools[crate] = pools[crate] or {}
		pools[crate][inf.Rarity] = pools[crate][inf.Rarity] or {}
		table.insert(pools[crate][inf.Rarity], inf.Id)
	end
end

function TradeUp.Pool(crateId: string, rarity: string): { string }
	return pools[crateId] and pools[crateId][rarity] or {}
end

-- Rzadkości, które ma skrzynka, od najniższej.
function TradeUp.Rarities(crateId: string): { string }
	local out = {}
	for _, r in Config.RarityList do
		if #TradeUp.Pool(crateId, r) > 0 then
			table.insert(out, r)
		end
	end
	return out
end

-- Następna wyższa rzadkość, którą ma ta skrzynka (nil = to już najwyższa).
function TradeUp.NextRarity(crateId: string, rarity: string): string?
	local from = Config.Rarities[rarity]
	if not from then
		return nil
	end
	for _, r in TradeUp.Rarities(crateId) do
		if Config.Rarities[r].Order > from.Order then
			return r
		end
	end
	return nil
end

-- Skrzynki, w których da się cokolwiek wymienić, w kolejności Order.
function TradeUp.Crates(): { any }
	local out = {}
	for _, crate in Config.CrateList do
		if #TradeUp.Rarities(crate.Id) >= 2 then
			table.insert(out, crate)
		end
	end
	table.sort(out, function(a, b)
		return a.Order < b.Order
	end)
	return out
end

-- Czy rekord pasuje do wymiany (skrzynka + rzadkość). Ulubieni też pasują, ale są zablokowani.
function TradeUp.Matches(rec: any, crateId: string, rarity: string): boolean
	local inf: any = type(rec) == "table" and Config.Influencers[rec.Id] or nil
	return inf ~= nil and inf.Crate == crateId and inf.Rarity == rarity
end

-- Ile sztuk (kopii) można wymienić.
function TradeUp.Count(influencers: any, crateId: string, rarity: string): number
	local n = 0
	for _, rec in influencers or {} do
		if TradeUp.Matches(rec, crateId, rarity) and not rec.Favorite then
			n += Config.SanitizeCopies(rec.Copies)
		end
	end
	return n
end

-- Podpowiedź 10 sztuk, które bolą najmniej: najpierw kopie, które nie zabierają gwiazdki, potem kopie
-- za gwiazdki, na końcu ostatnie sztuki; w każdej grupie od najmniejszego dochodu.
-- Mutacji nie rusza nigdy - gracz może je dodać tylko ręcznie.
function TradeUp.AutoPick(influencers: any, crateId: string, rarity: string): Picks
	local units = {}
	for uid, rec in influencers or {} do
		if TradeUp.Matches(rec, crateId, rarity) and not rec.Favorite and (rec.Mutation or "Normal") == "Normal" then
			local copies = Config.SanitizeCopies(rec.Copies)
			local keepsStar = Config.Stars.CopiesFor[Config.StarsFromCopies(copies)]
			for c = copies, 1, -1 do
				table.insert(units, {
					Uid = uid,
					Tier = if c > keepsStar then 1 elseif c > 1 then 2 else 3,
					Income = Config.Influencers[rec.Id].Income,
					Copy = c,
				})
			end
		end
	end
	table.sort(units, function(a, b)
		if a.Tier ~= b.Tier then
			return a.Tier < b.Tier
		elseif a.Income ~= b.Income then
			return a.Income < b.Income
		elseif a.Uid ~= b.Uid then
			return a.Uid < b.Uid
		end
		return a.Copy > b.Copy
	end)
	local picks: Picks = {}
	for i = 1, math.min(TradeUp.Cost, #units) do
		local uid = units[i].Uid
		picks[uid] = (picks[uid] or 0) + 1
	end
	return picks
end

-- Sprawdza wybór gracza. Zwraca (rzadkość wyniku, mutacja wyniku) albo (nil, powód).
function TradeUp.Check(influencers: any, crateId: any, rarity: any, picks: any): (string?, string)
	if type(crateId) ~= "string" or type(rarity) ~= "string" or type(picks) ~= "table" or type(influencers) ~= "table" then
		return nil, "Something went wrong, try again."
	end
	local nextRarity = TradeUp.NextRarity(crateId, rarity)
	if not nextRarity or #TradeUp.Pool(crateId, rarity) == 0 then
		return nil, "This is the top rarity of this crate."
	end
	local total = 0
	local mutation: string? = nil
	local mixed = false
	for uid, n in picks do
		if type(uid) ~= "string" or type(n) ~= "number" or n ~= n or n < 1 or n > TradeUp.Cost or n % 1 ~= 0 then
			return nil, "Something went wrong, try again."
		end
		local rec = influencers[uid]
		if not TradeUp.Matches(rec, crateId, rarity) or n > Config.SanitizeCopies(rec.Copies) then
			return nil, "An influencer is no longer available."
		end
		if rec.Favorite then
			return nil, "Favorites can't be traded up. Unstar them first."
		end
		local m = rec.Mutation or "Normal"
		if mutation and mutation ~= m then
			mixed = true
		end
		mutation = mutation or m
		total += n
	end
	if total ~= TradeUp.Cost then
		return nil, string.format("Pick exactly %d influencers.", TradeUp.Cost)
	end
	return nextRarity, if mixed then "Normal" else mutation or "Normal"
end

-- Kto może wypaść: najpierw tylko ci, których gracz nie ma w Indeksie. Gdy ma wszystkich, losuje z tych,
-- którzy nie są jeszcze MAX★ (z tą mutacją), a dopiero gdy wszyscy są MAX - z całej puli.
function TradeUp.Results(data: any, crateId: string, rarity: string, mutation: string): { string }
	local pool = TradeUp.Pool(crateId, rarity)
	local discovered = type(data.Discovered) == "table" and data.Discovered or {}
	local missing = {}
	for _, id in pool do
		if not discovered[id] then
			table.insert(missing, id)
		end
	end
	if #missing > 0 then
		return missing
	end
	local maxed = {}
	for _, rec in data.Influencers or {} do
		if type(rec) == "table" and (rec.Mutation or "Normal") == mutation and Config.SanitizeCopies(rec.Copies) >= Config.Stars.MaxCopies then
			maxed[rec.Id] = true
		end
	end
	local open = {}
	for _, id in pool do
		if not maxed[id] then
			table.insert(open, id)
		end
	end
	return if #open > 0 then open else pool
end

return TradeUp
