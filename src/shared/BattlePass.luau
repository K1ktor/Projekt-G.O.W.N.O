--!strict
-- BattlePass: wszystko o Battle Passie, co jest danymi albo czystą matematyką (sezony, nagrody, wyzwania, kosmetyki).
-- Serwer: BattlePassService. Klient: UI/BattlePass. Produkty Robux: Config.Products (BattlePass, BattlePassLevel(s)).
--
-- Jak to działa:
--   * Punkty passa nazywają się w grze CLOUT i są niezależne od Fame. PointsPerLevel Cloutu = 1 poziom.
--   * Clout wpada za misje dzienne i Story, wyzwania sezonu oraz za samo granie (z dziennym limitem, żeby
--     nikt nie musiał siedzieć całą noc).
--   * Wyzwania odblokowują się co tydzień i zostają otwarte do końca sezonu, więc kto zaczął później, wszystko nadrobi.
--   * Dwa tory: Free i Paid. Nagrody odbiera się ręcznie. Nieodebrane przechodzą na następny sezon (nic nie przepada).
--   * Po ostatnim poziomie co BonusEvery Cloutu jest dodatkowa skrzynka.
--   * Limitowany influencer (Config.LimitedInfluencers) jest tylko na torze Paid, na ostatnim poziomie.
--
-- NOWY SEZON: dopisz wpis do Seasons (nowy Key, StartsAt = koniec poprzedniego) z własnym Limited, Free i Paid.
-- Gdy żaden sezon nie trwa, pass pokazuje "next season soon" i nie sprzedaje niczego.
-- PRZED PREMIERĄ GRY ustaw StartsAt sezonu 1 na dzień premiery.
-- Po zmianie liczb odpal: lune run tests/battle_pass_test
local Config = require(script.Parent.Config)

local BattlePass = {}

local DAY = 86400

export type Reward = {
	Kind: string, -- "Cash" | "Crate" | "Luck" | "Cosmetic" | "Influencer"
	Seconds: number?, -- Cash: tyle sekund dochodu gracza (nie mniej niż Min); Luck: czas mikstury x2
	Min: number?,
	CrateId: string?,
	Count: number?,
	Id: string?, -- Cosmetic / Influencer
}
export type Challenge = { Id: string, Stat: string, Text: string, Target: any }
export type Season = {
	Key: string,
	Number: number,
	Name: string,
	StartsAt: number, -- unix, UTC
	Days: number,
	Color: Color3,
	Limited: string,
	Free: { [number]: Reward },
	Paid: { [number]: Reward },
	Weeks: { { Challenge } },
}
export type Cosmetic = { Id: string, Slot: string, Name: string, Colors: { Color3 }, Particles: boolean? }

----------------------------------------------------------------------
-- Liczby
----------------------------------------------------------------------
BattlePass.MaxLevel = 50
BattlePass.PointsPerLevel = 200
BattlePass.BonusEvery = 400 -- Clout na dodatkową skrzynkę po ostatnim poziomie
BattlePass.BonusFree = { Kind = "Crate", CrateId = "gold" } :: Reward
BattlePass.BonusPaid = { Kind = "Crate", CrateId = "galaxy" } :: Reward
-- Clout za odebranie misji (MissionService) i za ukończone wyzwanie sezonu
BattlePass.MissionPoints = { Daily = 60, DailyBonus = 60, Story = 40 } :: { [string]: number }
BattlePass.ChallengePoints = 150
-- Granie: co PlayMinutes minut wpada PlayPoints, pierwszy raz danego dnia (UTC) FirstPlayPoints, najwyżej PlayPerDay wypłat dziennie
BattlePass.PlayMinutes = 5
BattlePass.PlayPoints = 10
BattlePass.FirstPlayPoints = 50
BattlePass.PlayPerDay = 12
BattlePass.DuplicateLevels = 10 -- gdyby ktoś kupił premium drugi raz (np. na dwóch serwerach), dostaje tyle poziomów

----------------------------------------------------------------------
-- Kosmetyki (zostają na zawsze). Slot: Trail = smuga za graczem, Title = napis nad głową, Aura = kolor aury pod nogami
----------------------------------------------------------------------
local function C(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

BattlePass.Slots = { "Trail", "Title", "Aura" }
BattlePass.CosmeticList = {
	{ Id = "trail_pixel", Slot = "Trail", Name = "Pixel Trail", Colors = { C(80, 220, 255), C(60, 120, 255) } },
	{ Id = "trail_fire", Slot = "Trail", Name = "Fire Trail", Colors = { C(255, 230, 90), C(255, 120, 30), C(230, 30, 30) }, Particles = true },
	{ Id = "trail_rainbow", Slot = "Trail", Name = "Rainbow Trail", Colors = { C(255, 70, 70), C(255, 220, 60), C(80, 255, 130), C(70, 160, 255), C(225, 90, 255) }, Particles = true },
	{ Id = "title_rising", Slot = "Title", Name = "ON THE RISE", Colors = { C(150, 240, 255), C(70, 170, 255) } },
	{ Id = "title_main", Slot = "Title", Name = "MAIN CHARACTER", Colors = { C(255, 150, 225), C(255, 60, 170) } },
	{ Id = "title_meme", Slot = "Title", Name = "LIVING MEME", Colors = { C(170, 255, 90), C(40, 200, 90) } },
	{ Id = "title_clout", Slot = "Title", Name = "CLOUT CAPTAIN", Colors = { C(255, 245, 150), C(255, 170, 20) } },
	{ Id = "aura_toxic", Slot = "Aura", Name = "Toxic Aura", Colors = { C(140, 255, 60), C(30, 190, 80) } },
	{ Id = "aura_gold", Slot = "Aura", Name = "Golden Aura", Colors = { C(255, 225, 90), C(255, 160, 20) } },
} :: { Cosmetic }
BattlePass.Cosmetics = {} :: { [string]: Cosmetic }
for _, c in BattlePass.CosmeticList do
	BattlePass.Cosmetics[c.Id] = c
end

function BattlePass.Gradient(c: Cosmetic): ColorSequence
	local n = #c.Colors
	if n == 1 then
		return ColorSequence.new(c.Colors[1])
	end
	local keys = {}
	for i, color in c.Colors do
		keys[i] = ColorSequenceKeypoint.new((i - 1) / (n - 1), color)
	end
	return ColorSequence.new(keys)
end

----------------------------------------------------------------------
-- Sezony
----------------------------------------------------------------------
local function cash(minutes: number, min: number): Reward
	return { Kind = "Cash", Seconds = minutes * 60, Min = min }
end
local function crate(id: string, count: number?): Reward
	return { Kind = "Crate", CrateId = id, Count = count }
end
local function luck(minutes: number): Reward
	return { Kind = "Luck", Seconds = minutes * 60 }
end
local function cosmetic(id: string): Reward
	return { Kind = "Cosmetic", Id = id }
end

BattlePass.Seasons = {
	{
		Key = "s1",
		Number = 1,
		Name = "GOING VIRAL",
		StartsAt = 1797897600, -- 2026-12-22 00:00 UTC
		Days = 30,
		Color = C(255, 70, 150),
		Limited = "captain_clout",
		Free = {
			[1] = cash(5, 1_000),
			[2] = crate("silver"),
			[4] = cash(5, 3_000),
			[5] = crate("gold"),
			[7] = cash(10, 6_000),
			[8] = luck(5),
			[10] = cosmetic("trail_pixel"),
			[12] = crate("gold"),
			[14] = cash(10, 15_000),
			[15] = crate("neon"),
			[17] = cash(10, 25_000),
			[18] = luck(5),
			[20] = crate("brainrot"),
			[22] = cash(15, 50_000),
			[24] = crate("neon"),
			[25] = cosmetic("title_rising"),
			[27] = cash(15, 80_000),
			[28] = luck(10),
			[30] = crate("bedrock"),
			[32] = cash(15, 120_000),
			[34] = crate("brainrot"),
			[35] = crate("diamond"),
			[37] = cash(20, 180_000),
			[38] = luck(10),
			[40] = crate("diamond"),
			[42] = cash(20, 250_000),
			[44] = crate("bedrock"),
			[45] = crate("galaxy"),
			[47] = cash(30, 400_000),
			[48] = luck(15),
			[50] = crate("influencer", 2), -- darmowy tor: zwykłe skrzynki zamiast limitowanego influencera
		},
		Paid = {
			[1] = crate("viral"),
			[2] = cash(10, 5_000),
			[3] = crate("diamond"),
			[4] = luck(10),
			[5] = cosmetic("trail_fire"),
			[6] = crate("galaxy"),
			[7] = cash(15, 30_000),
			[8] = crate("diamond", 2),
			[9] = luck(10),
			[10] = crate("viral"),
			[11] = cash(20, 80_000),
			[12] = crate("galaxy"),
			[13] = luck(15),
			[14] = crate("diamond", 2),
			[15] = cosmetic("title_main"),
			[16] = cash(20, 150_000),
			[17] = crate("galaxy"),
			[18] = luck(15),
			[19] = crate("influencer"),
			[20] = cosmetic("aura_toxic"),
			[21] = cash(30, 300_000),
			[22] = crate("influencer"),
			[23] = luck(15),
			[24] = crate("galaxy", 2),
			[25] = crate("vip", 2),
			[26] = cash(30, 500_000),
			[27] = crate("influencer"),
			[28] = luck(20),
			[29] = crate("galaxy", 2),
			[30] = cosmetic("trail_rainbow"),
			[31] = cash(45, 1_000_000),
			[32] = crate("void"),
			[33] = luck(20),
			[34] = crate("influencer", 2),
			[35] = cosmetic("title_meme"),
			[36] = cash(45, 1_500_000),
			[37] = crate("void"),
			[38] = luck(20),
			[39] = crate("viral"),
			[40] = cosmetic("aura_gold"),
			[41] = cash(60, 3_000_000),
			[42] = crate("void"),
			[43] = luck(30),
			[44] = crate("vip", 2),
			[45] = crate("turbo"),
			[46] = cash(60, 5_000_000),
			[47] = crate("void", 2),
			[48] = luck(30),
			[49] = cosmetic("title_clout"),
			[50] = { Kind = "Influencer", Id = "captain_clout" } :: Reward,
		},
		-- Bez wyzwań "odkryj nowych" i "kup ulepszenia": kto ma pełny Indeks albo bazę, nie mógłby ich zrobić.
		Weeks = {
			{
				{ Id = "w1_open", Stat = "CratesOpened", Text = "Open %s crates", Target = 25 },
				{ Id = "w1_deliver", Stat = "CratesDelivered", Text = "Deliver %s crates to your base", Target = 10 },
				{ Id = "w1_drive", Stat = "DriveMeters", Text = "Drive %s m in any vehicle", Target = 3_000 },
				{ Id = "w1_earn", Stat = "Earned", Text = "Earn $%s", Target = { Seconds = 3_600, Min = 10_000 } },
				{ Id = "w1_play", Stat = "PlayMinutes", Text = "Play for %s minutes", Target = 60 },
			},
			{
				{ Id = "w2_open", Stat = "CratesOpened", Text = "Open %s crates", Target = 50 },
				{ Id = "w2_steal", Stat = "Steals", Text = "Steal %s influencers", Target = 3 },
				{ Id = "w2_tower", Stat = "TowerWins", Text = "Clear %s Fame Tower floors", Target = 15 },
				{ Id = "w2_deliver", Stat = "CratesDelivered", Text = "Deliver %s crates to your base", Target = 20 },
				{ Id = "w2_play", Stat = "PlayMinutes", Text = "Play for %s minutes", Target = 90 },
			},
			{
				{ Id = "w3_open", Stat = "CratesOpened", Text = "Open %s crates", Target = 80 },
				{ Id = "w3_drive", Stat = "DriveMeters", Text = "Drive %s m in any vehicle", Target = 8_000 },
				{ Id = "w3_steal", Stat = "Steals", Text = "Steal %s influencers", Target = 5 },
				{ Id = "w3_earn", Stat = "Earned", Text = "Earn $%s", Target = { Seconds = 10_800, Min = 100_000 } },
				{ Id = "w3_tower", Stat = "TowerWins", Text = "Clear %s Fame Tower floors", Target = 25 },
			},
			{
				{ Id = "w4_open", Stat = "CratesOpened", Text = "Open %s crates", Target = 120 },
				{ Id = "w4_deliver", Stat = "CratesDelivered", Text = "Deliver %s crates to your base", Target = 40 },
				{ Id = "w4_steal", Stat = "Steals", Text = "Steal %s influencers", Target = 8 },
				{ Id = "w4_tower", Stat = "TowerWins", Text = "Clear %s Fame Tower floors", Target = 40 },
				{ Id = "w4_play", Stat = "PlayMinutes", Text = "Play for %s minutes", Target = 150 },
			},
		},
	},
} :: { Season }

function BattlePass.EndsAt(season: Season): number
	return season.StartsAt + season.Days * DAY
end

-- Sezon, który trwa teraz (nil = przerwa).
function BattlePass.Current(now: number): Season?
	for _, s in BattlePass.Seasons do
		if now >= s.StartsAt and now < BattlePass.EndsAt(s) then
			return s
		end
	end
	return nil
end

function BattlePass.ByKey(key: any): Season?
	for _, s in BattlePass.Seasons do
		if s.Key == key then
			return s
		end
	end
	return nil
end

-- Ile tygodni wyzwań jest już otwartych.
function BattlePass.OpenWeeks(season: Season, now: number): number
	return math.clamp(math.floor((now - season.StartsAt) / (7 * DAY)) + 1, 0, #season.Weeks)
end

function BattlePass.WeekOpensAt(season: Season, week: number): number
	return season.StartsAt + (week - 1) * 7 * DAY
end

----------------------------------------------------------------------
-- Poziomy. Poziom 0 = start sezonu; nagroda z poziomu N jest do odebrania, gdy poziom >= N.
----------------------------------------------------------------------
-- (poziom, Clout w bieżącym poziomie, Clout potrzebny); na maksie liczy się do następnej dodatkowej skrzynki
function BattlePass.Progress(points: number): (number, number, number)
	local p = math.max(0, math.floor(points))
	local top = BattlePass.MaxLevel * BattlePass.PointsPerLevel
	if p >= top then
		return BattlePass.MaxLevel, (p - top) % BattlePass.BonusEvery, BattlePass.BonusEvery
	end
	return p // BattlePass.PointsPerLevel, p % BattlePass.PointsPerLevel, BattlePass.PointsPerLevel
end

-- Ile dodatkowych skrzynek gracz już wbił (razem z odebranymi).
function BattlePass.BonusEarned(points: number): number
	return math.max(0, math.floor((points - BattlePass.MaxLevel * BattlePass.PointsPerLevel) / BattlePass.BonusEvery))
end

export type Claim = { Track: string, Level: number, Reward: Reward }

-- Wszystko, co można teraz odebrać z obu torów. st = data.BattlePass
function BattlePass.Claimable(st: any): { Claim }
	local out: { Claim } = {}
	local season = type(st) == "table" and BattlePass.ByKey(st.Season) or nil
	if not season then
		return out
	end
	local level = BattlePass.Progress(tonumber(st.Points) or 0)
	for i = 1, level do
		for _, track in { "Free", "Paid" } do
			local reward = (season :: any)[track][i]
			local claimed = type(st[track]) == "table" and st[track][tostring(i)] == true
			if reward and not claimed and (track == "Free" or st.Premium == true) then
				table.insert(out, { Track = track, Level = i, Reward = reward })
			end
		end
	end
	return out
end

function BattlePass.BonusReady(st: any): number
	if type(st) ~= "table" or not BattlePass.ByKey(st.Season) then
		return 0
	end
	return math.max(0, BattlePass.BonusEarned(tonumber(st.Points) or 0) - (tonumber(st.Bonus) or 0))
end

-- Łączna liczba rzeczy do odebrania (czerwona kropka na HUD).
function BattlePass.ClaimCount(st: any): number
	if type(st) ~= "table" then
		return 0
	end
	return #BattlePass.Claimable(st) + BattlePass.BonusReady(st) + (if type(st.Old) == "table" then #st.Old else 0)
end

-- Krótki opis nagrody. income = dochód gracza na sekundę (dla kasy).
function BattlePass.CashAmount(r: Reward, income: number?): number
	return math.floor(math.max(r.Min or 0, (income or 0) * (r.Seconds or 0)))
end

function BattlePass.RewardText(r: Reward, income: number?): string
	if r.Kind == "Cash" then
		return "$" .. Config.FormatNumber(BattlePass.CashAmount(r, income))
	elseif r.Kind == "Crate" then
		local c = Config.Crates[r.CrateId or ""]
		return (if (r.Count or 1) > 1 then `{r.Count}x ` else "") .. (if c then c.Name else "Crate")
	elseif r.Kind == "Luck" then
		return `x{Config.Luck.PotionMult} Luck {(r.Seconds or 0) // 60} min`
	elseif r.Kind == "Cosmetic" then
		local c = BattlePass.Cosmetics[r.Id or ""]
		return if c then (if c.Slot == "Title" then `"{c.Name}" title` else c.Name) else "Cosmetic"
	elseif r.Kind == "Influencer" then
		local inf = Config.Influencers[r.Id or ""]
		return if inf then inf.Name else "Limited influencer"
	end
	return "?"
end

return BattlePass
