--!strict
-- Influencer Crates: Steal & Stream
-- Cała zawartość gry w jednym miejscu: influencerzy, skrzynki, budynki, auta, bronie, monetyzacja.
-- Zmieniaj liczby tutaj, kod reszty gry czyta wszystko z tego pliku.

local Config = {}

----------------------------------------------------------------------
-- Ogólne ustawienia gry
----------------------------------------------------------------------
Config.Game = {
	StartCash = 150,
	MaxPlots = 8,
	BaseSlots = 3, -- sloty na start (bez budynków)
	-- Offline: 100% dochodu bez limitu czasu, ale tylko do pułapu kasy (Wiktor 2026-12-24).
	-- Pułap podnosi Power Generator w bazie (BasePlan "generator", stat Offline).
	OfflineCashCap = 10_000_000,
	OfflineMinSeconds = 15 * 60, -- pułap to co najmniej tyle sekund dochodu (przy 200M/s goły pułap to kilka sekund)
	OfflineIncomeRate = 1,
	IncomeTick = 1, -- co ile sekund nalicza się dochód
	MapCrateMax = 26, -- ile skrzynek naraz leży na mapie
	MapCrateRespawn = 5, -- co ile sekund nowa skrzynka
	-- Dodatkowe skrzynki tylko na głównej wyspie (hub), ponad limit MapCrateMax. Pula: Config.HubExtraCrates.
	HubCrateMax = 18, -- do ilu skrzynek naraz dopełniamy główną wyspę (bez dodatkowych było średnio ok. 4)
	HubCrateRespawn = 5, -- co ile sekund dodatkowa skrzynka
	HubCrateStart = 10, -- ile dodatkowych skrzynek leży od razu po starcie serwera
	StealHoldTime = 2,
	StealCarrySpeed = 11,
	NormalWalkSpeed = 20,
	LockDuration = 60,
	LockCooldown = 45,
	NewPlayerShieldSeconds = 10 * 60,
	KnockdownSeconds = 1.5, -- domyślnie; broń może mieć własne KnockSeconds
	SellSeconds = 60, -- sprzedaż influencera = tyle sekund jego dochodu...
	-- ...a z najtańszych skrzynek mniej: skrzynka zwraca się tam w kilka sekund, więc kupowanie i sprzedawanie
	-- w kółko dawało kasę bez końca (Config.SellValue, pilnuje tests/economy_test.luau)
	SellSecondsByCrate = { cardboard = 3, basic = 3, silver = 5, gold = 15, neon = 40 } :: { [string]: number },
	SellMin = 10,
	AnnounceRarityOrder = 5, -- Legendary i wyżej ogłaszane na serwerze
	RebirthBaseCost = 25_000_000, -- więcej niż OfflineCashCap: jedna noc offline nie kupuje pierwszego rebirtha
	RebirthCostGrowth = 5, -- koszt rebirtha = Base * Growth^Rebirths (25M, 125M, 625M, 3.1B, 15.6B...)
	RebirthMultiplierStep = 0.5, -- +50% dochodu za rebirth (kolekcja zostaje, resetuje się kasa, budynki i Fame; reszta: Config.Rebirth)
	FavoriteBase = 1, -- ilu ulubionych (nie do ukradzenia) na start
	FavoritePerRebirths = 2, -- +1 ulubiony co tyle rebirthów
	FavoriteMax = 3,
	StealVictimShield = 60, -- sekundy tarczy dla okradzionego po udanej kradzieży
	StealCompensationSeconds = 120, -- okradziony dostaje tyle sekund dochodu ukradzionego influencera ("ubezpieczenie")
	StealCompensationCooldown = 600, -- max 1 rekompensata na 10 min (żeby kumple nie farmili kradzieży)
	FriendBonusPerFriend = 0.1, -- +10% dochodu za każdego znajomego na tym samym serwerze
	FriendBonusMax = 0.3, -- maks. +30%
	BaseUnboxPads = 4, -- startowe pady do otwierania skrzynek w bazie
	MaxUnboxPads = 6, -- maks. padów (5 i 6 odblokowuje Unboxing Machine lv1/lv3 w BasePlan)
	MaxCrateStash = 20, -- kolejka skrzynek w magazynie bazy, gdy pady są zajęte
	CrateStashHardCap = 100, -- tyle skrzynek trzyma zapis: ponad limit magazynu nic nie wpada, ale to, co gracz już miał, nie ginie (rebirth, wyjście z gry)
	VipUnboxSpeedMult = 0.75, -- VIP otwiera skrzynki czasowe o 25% szybciej
}

----------------------------------------------------------------------
-- Rzadkości
----------------------------------------------------------------------
export type Rarity = {
	Name: string,
	Order: number,
	Color: Color3,
}

Config.Rarities = {
	Common = { Name = "Common", Order = 1, Color = Color3.fromRGB(190, 190, 190) },
	Uncommon = { Name = "Uncommon", Order = 2, Color = Color3.fromRGB(90, 220, 90) },
	Rare = { Name = "Rare", Order = 3, Color = Color3.fromRGB(70, 150, 255) },
	Epic = { Name = "Epic", Order = 4, Color = Color3.fromRGB(180, 80, 255) },
	Legendary = { Name = "Legendary", Order = 5, Color = Color3.fromRGB(255, 180, 30) },
	Mythic = { Name = "Mythic", Order = 6, Color = Color3.fromRGB(255, 60, 90) },
	Godly = { Name = "Godly", Order = 7, Color = Color3.fromRGB(255, 255, 120) },
	Secret = { Name = "Secret", Order = 8, Color = Color3.fromRGB(20, 20, 20) },
} :: { [string]: Rarity }

Config.RarityList = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic", "Godly", "Secret" }

----------------------------------------------------------------------
-- Mutacje (mnożą dochód)
----------------------------------------------------------------------
Config.Mutations = {
	{ Name = "Normal", Mult = 1, Weight = 1000, Color = nil },
	{ Name = "Gold", Mult = 2, Weight = 60, Color = Color3.fromRGB(255, 200, 40) },
	{ Name = "Diamond", Mult = 3, Weight = 25, Color = Color3.fromRGB(120, 230, 255) },
	{ Name = "Galaxy", Mult = 5, Weight = 8, Color = Color3.fromRGB(120, 60, 220) },
	{ Name = "Rainbow", Mult = 10, Weight = 2, Color = Color3.fromRGB(255, 80, 200) },
}

----------------------------------------------------------------------
-- Gwiazdki z duplikatów (jak w gachach)
-- Ten sam influencer z tą samą mutacją (Id + Mutation) nie jest nowym rekordem:
-- duplikat dolicza się do Copies istniejącego rekordu i podbija gwiazdki.
-- Inna mutacja = osobny rekord (to inny wariant w Indeksie).
-- Kopie ponad MaxCopies (5★) zamieniają się na kasę (wartość sprzedaży jednej kopii).
----------------------------------------------------------------------
Config.Stars = {
	Max = 5,
	CopiesFor = { 1, 2, 4, 7, 12 }, -- łączna liczba kopii potrzebna na N★
	Mult = { 1, 1.5, 2.25, 3.25, 5 }, -- mnożnik dochodu na N★
	Color = Color3.fromRGB(255, 215, 60),
}
Config.Stars.MaxCopies = Config.Stars.CopiesFor[Config.Stars.Max]

-- Poprawna liczba kopii z dowolnej wartości (stare zapisy nie mają pola Copies -> 1).
function Config.SanitizeCopies(copies: any): number
	local n = tonumber(copies)
	if not n or n ~= n or n == math.huge then
		return 1
	end
	return math.clamp(math.floor(n), 1, Config.Stars.MaxCopies)
end

function Config.StarsFromCopies(copies: any): number
	local c = Config.SanitizeCopies(copies)
	local stars = 1
	for i, need in Config.Stars.CopiesFor do
		if c >= need then
			stars = i
		end
	end
	return stars
end

function Config.StarMult(copies: any): number
	return Config.Stars.Mult[Config.StarsFromCopies(copies)] or 1
end

-- Postęp do następnej gwiazdki: (gwiazdki, kopie ponad próg bieżącej, kopie potrzebne do następnej; 0 = max).
function Config.StarProgress(copies: any): (number, number, number)
	local c = Config.SanitizeCopies(copies)
	local stars = Config.StarsFromCopies(c)
	local cur = Config.Stars.CopiesFor[stars]
	local nextNeed = Config.Stars.CopiesFor[stars + 1]
	if not nextNeed then
		return stars, 0, 0
	end
	return stars, c - cur, nextNeed - cur
end

-- "★★★☆☆"
function Config.StarText(stars: number): string
	local s = math.clamp(math.floor(tonumber(stars) or 1), 0, Config.Stars.Max)
	return string.rep("★", s) .. string.rep("☆", Config.Stars.Max - s)
end

----------------------------------------------------------------------
-- Influencerzy
-- Crate: domowa skrzynka. Każda postać ma dokładnie jedną, a każda skrzynka musi mieć kogoś w każdej
--        rzadkości ze swoich Odds (pilnuje tego tests/influencer_pools_test.luau).
-- Wygląd (styl, skóra, włosy, strój): Models/InfluencerLooks; bez wpisu postać dostaje klockowaty model.
-- Tags: "brainrot", "block", "space", "parody" - tylko ozdoby modelu.
-- Postacie "parody" to fikcyjne parodie, NIE prawdziwe osoby. Jeśli moderacja
-- Robloxa się przyczepi, wystarczy zmienić Name tutaj.
----------------------------------------------------------------------
export type Influencer = {
	Id: string,
	Name: string,
	Rarity: string,
	Income: number, -- $ na sekundę
	Color: Color3, -- kolor koszulki
	Hat: string?, -- "Cap" | "Crown" | "Headset" | "Halo" | "Horns" | "Beanie" | "TopHat" | nil
	Quote: string,
	Tags: { string },
	Limited: boolean?, -- nagroda z Battle Passa: poza Indeksem i skrzynkami, nie da się go ukraść ani sprzedać (można wymienić)
	Crate: string, -- domowa skrzynka (Config.Crates[...].Id): tylko z niej wypada postać (poza skrzynkami Robux/za nagrody)
}

local function C(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local DEFAULT_COLOR = C(90, 130, 190)

local function N(crate: string, id: string, name: string, rarity: string, income: number, quote: string): Influencer
	return { Id = id, Name = name, Crate = crate, Rarity = rarity, Income = income, Color = DEFAULT_COLOR, Quote = quote, Tags = {} }
end

local list: { Influencer } = {
	-- COMMON
	{ Id = "noob_vlogger", Name = "Noob Vlogger", Crate = "cardboard", Rarity = "Common", Income = 1, Color = C(255, 230, 0), Hat = nil, Quote = "Smash that like button!", Tags = {} },
	{ Id = "mukbang_marty", Name = "Mukbang Marty", Crate = "basic", Rarity = "Common", Income = 2, Color = C(255, 140, 60), Hat = "Cap", Quote = "*mlask mlask*", Tags = {} },
	{ Id = "sad_streamer", Name = "Sad Streamer", Crate = "cardboard", Rarity = "Common", Income = 2, Color = C(90, 90, 140), Hat = "Beanie", Quote = "0 viewers again...", Tags = {} },
	{ Id = "unboxing_ula", Name = "Unboxing Ula", Crate = "cardboard", Rarity = "Common", Income = 3, Color = C(255, 150, 200), Hat = nil, Quote = "What's in the box?!", Tags = {} },
	{ Id = "reaction_ricky", Name = "Reaction Ricky", Crate = "cardboard", Rarity = "Common", Income = 3, Color = C(200, 60, 60), Hat = "Headset", Quote = "NO WAY BRO", Tags = {} },
	{ Id = "lag_lord_leo", Name = "Lag Lord Leo", Crate = "cardboard", Rarity = "Common", Income = 4, Color = C(60, 60, 60), Hat = "Headset", Quote = "It was lag I swear", Tags = {} },
	{ Id = "default_dan", Name = "Default Dance Dan", Crate = "cardboard", Rarity = "Common", Income = 4, Color = C(80, 160, 255), Hat = nil, Quote = "*does the default*", Tags = {} },
	{ Id = "blocky_mateusz", Name = "Blocky Mateusz", Crate = "cardboard", Rarity = "Common", Income = 5, Color = C(90, 170, 60), Hat = nil, Quote = "Day 1 of punching trees", Tags = { "block" } },
	{ Id = "trippi_troppi", Name = "Trippi Troppi", Crate = "brainrot", Rarity = "Common", Income = 5, Color = C(242, 140, 106), Quote = "Trippi troppi!", Tags = { "brainrot" } },

	-- UNCOMMON
	{ Id = "gym_bro_brody", Name = "Gym Bro Brody", Crate = "gold", Rarity = "Uncommon", Income = 7, Color = C(30, 30, 30), Hat = "Cap", Quote = "Do you even lift?", Tags = {} },
	{ Id = "prank_pete", Name = "Prank Patrol Pete", Crate = "basic", Rarity = "Uncommon", Income = 8, Color = C(255, 90, 0), Hat = "Cap", Quote = "IT'S JUST A PRANK", Tags = {} },
	{ Id = "makeup_maja", Name = "Makeup Maja", Crate = "basic", Rarity = "Uncommon", Income = 9, Color = C(255, 100, 170), Hat = nil, Quote = "Get ready with me", Tags = {} },
	{ Id = "speedrun_szymon", Name = "Speedrun Szymon", Crate = "silver", Rarity = "Uncommon", Income = 10, Color = C(0, 200, 120), Hat = "Headset", Quote = "Any% world record", Tags = {} },
	{ Id = "lofi_leon", Name = "Lofi Leon", Crate = "neon", Rarity = "Uncommon", Income = 11, Color = C(140, 110, 200), Hat = "Headset", Quote = "beats to study to", Tags = {} },
	{ Id = "dad_joke_darek", Name = "Dad Joke Darek", Crate = "cardboard", Rarity = "Uncommon", Income = 12, Color = C(110, 140, 90), Hat = "Cap", Quote = "Hi hungry, I'm dad", Tags = {} },
	{ Id = "creeper_kid", Name = "Creeper Kid", Crate = "bedrock", Rarity = "Uncommon", Income = 13, Color = C(60, 200, 60), Hat = nil, Quote = "Sssss... boom", Tags = { "block" } },
	{ Id = "fortnut_frankie", Name = "Fortnut Frankie", Crate = "silver", Rarity = "Uncommon", Income = 14, Color = C(60, 120, 255), Hat = "Beanie", Quote = "Where we dropping?", Tags = {} },

	-- RARE
	{ Id = "lirili_larila", Name = "Lirilì Larilà", Crate = "brainrot", Rarity = "Rare", Income = 18, Color = C(78, 154, 72), Quote = "Lirilì larilà!", Tags = { "brainrot" } },
	{ Id = "skibidi_dancer", Name = "Skibidi Dancer", Crate = "brainrot", Rarity = "Rare", Income = 20, Color = C(240, 240, 240), Hat = nil, Quote = "Dop dop yes yes", Tags = { "brainrot" } },
	{ Id = "brr_brr_patapim", Name = "Brr Brr Patapim", Crate = "brainrot", Rarity = "Rare", Income = 22, Color = C(62, 138, 58), Quote = "Brr brr patapim!", Tags = { "brainrot" } },
	{ Id = "boneca_ambalabu", Name = "Boneca Ambalabu", Crate = "brainrot", Rarity = "Rare", Income = 24, Color = C(35, 36, 39), Quote = "Ambalabu!", Tags = { "brainrot" } },
	{ Id = "frigo_camelo", Name = "Frigo Camelo", Crate = "brainrot", Rarity = "Rare", Income = 26, Color = C(221, 227, 232), Quote = "Frigo camelo, brrr!", Tags = { "brainrot" } },
	{ Id = "bedrock_builder", Name = "Bedrock Builder", Crate = "bedrock", Rarity = "Rare", Income = 28, Color = C(70, 70, 70), Hat = nil, Quote = "Unbreakable build", Tags = { "block" } },
	{ Id = "astro_ola", Name = "Astro Ola", Crate = "neon", Rarity = "Rare", Income = 30, Color = C(220, 220, 255), Hat = "Halo", Quote = "Streaming from orbit", Tags = { "space" } },
	{ Id = "tech_tomek", Name = "Tech Tomek", Crate = "basic", Rarity = "Rare", Income = 32, Color = C(40, 40, 40), Hat = nil, Quote = "Unboxing the new phone", Tags = {} },
	{ Id = "fryz", Name = "Fryz", Crate = "gold", Rarity = "Rare", Income = 35, Color = C(255, 210, 0), Hat = "Cap", Quote = "Ekipa assemble!", Tags = { "parody" } },

	-- EPIC
	{ Id = "crypto_chad", Name = "Crypto Chad", Crate = "diamond", Rarity = "Epic", Income = 55, Color = C(255, 170, 0), Hat = "TopHat", Quote = "To the moon!", Tags = {} },
	{ Id = "asmr_whisperer", Name = "ASMR Whisperer", Crate = "diamond", Rarity = "Epic", Income = 60, Color = C(200, 180, 255), Hat = "Headset", Quote = "*tap tap tap*", Tags = {} },
	{ Id = "chimpanzini_bananini", Name = "Chimpanzini Bananini", Crate = "brainrot", Rarity = "Epic", Income = 65, Color = C(245, 207, 46), Quote = "Wa wa wa!", Tags = { "brainrot" } },
	{ Id = "adin_toss", Name = "Adin Toss", Crate = "silver", Rarity = "Epic", Income = 70, Color = C(30, 30, 30), Hat = "Cap", Quote = "Chat is this real?", Tags = { "parody" } },
	{ Id = "jinxy", Name = "Jinxy", Crate = "silver", Rarity = "Epic", Income = 75, Color = C(250, 250, 250), Hat = "Headset", Quote = "*screams in tactical*", Tags = { "parody" } },
	{ Id = "case_uh", Name = "CaseUh", Crate = "silver", Rarity = "Epic", Income = 80, Color = C(120, 80, 50), Hat = "Headset", Quote = "Where's the snacks?", Tags = { "parody" } },
	{ Id = "duke_menace", Name = "Duke Menace", Crate = "silver", Rarity = "Epic", Income = 85, Color = C(40, 40, 60), Hat = "Beanie", Quote = "Dog, that's crazy", Tags = { "parody" } },
	{ Id = "pokimain", Name = "Pokimain", Crate = "diamond", Rarity = "Epic", Income = 90, Color = C(255, 170, 200), Hat = "Headset", Quote = "Hi chat!", Tags = { "parody" } },
	{ Id = "blovek", Name = "Blovek", Crate = "bedrock", Rarity = "Epic", Income = 95, Color = C(255, 80, 80), Hat = "Beanie", Quote = "Siemanko!", Tags = { "parody", "block" } },
	{ Id = "rezzi", Name = "Rezzi", Crate = "neon", Rarity = "Epic", Income = 100, Color = C(80, 200, 255), Hat = "Headset", Quote = "No to gramy!", Tags = { "parody" } },
	{ Id = "comet_kasia", Name = "Comet Kasia", Crate = "galaxy", Rarity = "Epic", Income = 110, Color = C(60, 40, 140), Hat = "Halo", Quote = "Live from Saturn", Tags = { "space" } },

	-- LEGENDARY
	{ Id = "ballerina_cappuccina", Name = "Ballerina Cappuccina", Crate = "brainrot", Rarity = "Legendary", Income = 180, Color = C(245, 154, 192), Quote = "Mi mi mi mi!", Tags = { "brainrot" } },
	{ Id = "drip_duchess", Name = "Drip Duchess", Crate = "diamond", Rarity = "Legendary", Income = 200, Color = C(120, 220, 255), Hat = "Crown", Quote = "Drip too hard", Tags = {} },
	{ Id = "kai_cenot", Name = "Kai Cenot", Crate = "influencer", Rarity = "Legendary", Income = 230, Color = C(220, 30, 30), Hat = "Beanie", Quote = "W CHAT!", Tags = { "parody" } },
	{ Id = "ishowspeedo", Name = "iShow Slowness", Crate = "influencer", Rarity = "Legendary", Income = 260, Color = C(255, 255, 255), Hat = nil, Quote = "SEWEYYY!", Tags = { "parody" } },
	{ Id = "ninjo", Name = "Ninjo", Crate = "silver", Rarity = "Legendary", Income = 290, Color = C(255, 230, 0), Hat = "Headset", Quote = "Let's get it!", Tags = { "parody" } },
	{ Id = "markiplyer", Name = "Markiplyer", Crate = "influencer", Rarity = "Legendary", Income = 320, Color = C(200, 0, 0), Hat = nil, Quote = "Hello everybody!", Tags = { "parody" } },
	{ Id = "ksy", Name = "KSY", Crate = "influencer", Rarity = "Legendary", Income = 350, Color = C(40, 40, 40), Hat = "Cap", Quote = "Thick of it!", Tags = { "parody" } },
	{ Id = "logan_pawl", Name = "Logan Pawl", Crate = "influencer", Rarity = "Legendary", Income = 380, Color = C(0, 160, 255), Hat = nil, Quote = "Maverick!", Tags = { "parody" } },
	{ Id = "nebula_nate", Name = "Nebula Nate", Crate = "galaxy", Rarity = "Legendary", Income = 400, Color = C(90, 0, 160), Hat = "Halo", Quote = "Aura from another galaxy", Tags = { "space" } },
	{ Id = "redstone_wizard", Name = "Redstone Wizard", Crate = "bedrock", Rarity = "Legendary", Income = 420, Color = C(200, 20, 20), Hat = "TopHat", Quote = "It's a 1-tick pulse", Tags = { "block" } },

	-- MYTHIC
	{ Id = "xqz_jucer", Name = "xQz Jucer", Crate = "influencer", Rarity = "Mythic", Income = 1400, Color = C(255, 255, 255), Hat = "Headset", Quote = "JUICE! NEXT!", Tags = { "parody" } },
	{ Id = "pewdiepew", Name = "PewDiePew", Crate = "influencer", Rarity = "Mythic", Income = 1600, Color = C(0, 0, 0), Hat = "Headset", Quote = "Brofist!", Tags = { "parody" } },
	{ Id = "dreem", Name = "Dreem", Crate = "bedrock", Rarity = "Mythic", Income = 1800, Color = C(100, 255, 100), Hat = nil, Quote = "Manhunt time", Tags = { "parody", "block" } },
	{ Id = "tung_tung_tung_sahur", Name = "Tung Tung Tung Sahur", Crate = "brainrot", Rarity = "Mythic", Income = 1000, Color = C(107, 66, 32), Quote = "Tung tung tung...", Tags = { "brainrot" } },
	{ Id = "bombardiro_crocodilo", Name = "Bombardiro Crocodilo", Crate = "brainrot", Rarity = "Mythic", Income = 1150, Color = C(108, 116, 88), Quote = "Bombardiro!", Tags = { "brainrot" } },
	{ Id = "black_hole_bartek", Name = "Black Hole Bartek", Crate = "galaxy", Rarity = "Mythic", Income = 1300, Color = C(10, 10, 30), Hat = "Halo", Quote = "I absorb views", Tags = { "space" } },

	-- GODLY
	{ Id = "mrfeast", Name = "MrFeast", Crate = "algorithm", Rarity = "Godly", Income = 4500, Color = C(80, 170, 255), Hat = nil, Quote = "Last to leave wins $1,000,000", Tags = { "parody" } },
	{ Id = "prime_twins", Name = "Prime Hydra Twins", Crate = "influencer", Rarity = "Godly", Income = 5000, Color = C(255, 60, 160), Hat = "Cap", Quote = "Stay hydrated!", Tags = { "parody" } },
	{ Id = "the_algorithm", Name = "The Algorithm", Crate = "algorithm", Rarity = "Godly", Income = 3800, Color = C(0, 255, 200), Hat = "Halo", Quote = "I decide what goes viral", Tags = { "space" } },
	{ Id = "herobrine_jr", Name = "Herobrain Jr.", Crate = "bedrock", Rarity = "Godly", Income = 4200, Color = C(60, 120, 200), Hat = nil, Quote = "...", Tags = { "block" } },
	{ Id = "ludwick", Name = "Ludwick", Crate = "influencer", Rarity = "Godly", Income = 5500, Color = C(230, 230, 230), Hat = "Cap", Quote = "Mogul moves only", Tags = { "parody" } },
	{ Id = "flamingoo", Name = "Flamingoo", Crate = "bedrock", Rarity = "Godly", Income = 6000, Color = C(255, 120, 170), Hat = "Beanie", Quote = "Bruh. Moment.", Tags = { "parody", "block" } },
	{ Id = "kreekkraft", Name = "Kreekkraft", Crate = "algorithm", Rarity = "Godly", Income = 6500, Color = C(0, 170, 255), Hat = "Headset", Quote = "Roblox news just dropped!", Tags = { "parody" } },

	-- SECRET
	{ Id = "la_vaca_saturno_saturnita", Name = "La Vaca Saturno Saturnita", Crate = "brainrot", Rarity = "Secret", Income = 9000, Color = C(224, 176, 112), Quote = "Saturno saturnita!", Tags = { "brainrot" } },
	{ Id = "bedrock_god", Name = "Bedrock God", Crate = "bedrock", Rarity = "Secret", Income = 11000, Color = C(30, 30, 30), Hat = "Crown", Quote = "You cannot break me", Tags = { "block" } },
	{ Id = "galaxy_creator", Name = "Galaxy Creator", Crate = "galaxy", Rarity = "Secret", Income = 13000, Color = C(20, 0, 60), Hat = "Halo", Quote = "Let there be content", Tags = { "space" } },
	{ Id = "admin_abuser", Name = "Admin Abuser", Crate = "void", Rarity = "Secret", Income = 20000, Color = C(255, 0, 0), Hat = "Horns", Quote = ";kick all", Tags = {} },
	{ Id = "shroudy", Name = "Shroudy", Crate = "influencer", Rarity = "Secret", Income = 16000, Color = C(30, 30, 30), Hat = "Headset", Quote = "One tap.", Tags = { "parody" } },
	{ Id = "sykuna", Name = "Sykuna", Crate = "influencer", Rarity = "Secret", Income = 18000, Color = C(150, 120, 255), Hat = nil, Quote = "Oh no... chat...", Tags = { "parody" } },
	{ Id = "ksiondzulo", Name = "Ksiondzulo", Crate = "golden_button", Rarity = "Secret", Income = 25000, Color = C(255, 200, 120), Hat = "Crown", Quote = "Smacznego!", Tags = { "parody" } },

	-- Skrót N: kolor, styl i cechy modelu są w Models/InfluencerLooks.
	-- cardboard
	N("cardboard", "brittany_broskee", "Brittany Broskee", "Common", 4, "Wait, I kinda like it"),
	N("cardboard", "danny_gonzoo", "Danny Gonzoo", "Common", 5, "Truly the greatest"),
	N("cardboard", "cody_koh", "Cody Koh", "Uncommon", 7, "That's cringe"),
	N("cardboard", "liza_koshee", "Liza Koshee", "Uncommon", 8, "Little brown jacket!"),
	N("cardboard", "troom_troomz", "Troom Troomz", "Uncommon", 9, "Sneak candy into class"),
	N("cardboard", "5_minute_krafts", "5 Minute Krafts", "Uncommon", 10, "Glue gun fixes everything"),
	N("cardboard", "howtobasik", "HowToBasik", "Rare", 20, "*egg noises*"),
	N("cardboard", "life_of_boriss", "Life of Boriss", "Rare", 22, "Stay cheeky!"),
	N("cardboard", "ryan_trayhan", "Ryan Trayhan", "Rare", 25, "One penny challenge"),
	-- basic
	N("basic", "haul_hannah", "Haul Hannah", "Common", 2, "Everything was on sale"),
	N("basic", "kurtis_connerr", "Kurtis Connerr", "Common", 3, "Welcome to my town"),
	N("basic", "drew_goodin", "Drew Goodin", "Common", 4, "Road work ahead?"),
	N("basic", "topper_gild", "Topper Gild", "Uncommon", 12, "I built a secret room"),
	N("basic", "zach_kling", "Zach Kling", "Uncommon", 13, "It's not editing"),
	N("basic", "airrackk", "Airrackk", "Uncommon", 14, "One million by Friday"),
	N("basic", "casey_neistet", "Casey Neistet", "Rare", 26, "Do more!"),
	N("basic", "emma_chamberlin", "Emma Chamberlin", "Rare", 29, "Coffee first"),
	N("basic", "dude_perfekt", "Dude Perfekt", "Epic", 62, "Trick shot!"),
	N("basic", "khaby_lime", "Khaby Lime", "Epic", 70, "*shrugs silently*"),
	-- silver
	N("silver", "afk_andy", "AFK Andy", "Common", 2, "brb 5 min"),
	N("silver", "northernlyon", "Northernlyon", "Common", 3, "One more run"),
	N("silver", "jerma586", "Jerma586", "Common", 4, "I'm not a dollhouse"),
	N("silver", "vinny_sauce", "Vinny Sauce", "Common", 5, "Speedrun of what?"),
	N("silver", "skarrah", "Skarrah", "Uncommon", 9, "Chess is easy"),
	N("silver", "moist_critikool", "Moist Critikool", "Uncommon", 12, "That's about it"),
	N("silver", "summit2g", "Summit2G", "Rare", 27, "Checking the corner"),
	N("silver", "lirikk", "Lirikk", "Rare", 24, "Another indie game"),
	N("silver", "timthetatmin", "TimTheTatmin", "Rare", 30, "We finally won one!"),
	N("silver", "tfuu", "Tfuu", "Legendary", 240, "Quick and easy"),
	-- gold
	N("gold", "salad_sara", "Salad Sara", "Common", 3, "Extra kale please"),
	N("gold", "binging_with_babbage", "Binging With Babbage", "Common", 4, "Tiny whisk time"),
	N("gold", "jeff_nippert", "Jeff Nippert", "Common", 5, "Science says lift"),
	N("gold", "mark_weens", "Mark Weens", "Uncommon", 11, "Oh wow. Wow!"),
	N("gold", "sonny_side_upp", "Sonny Side Upp", "Uncommon", 12, "One more bite!"),
	N("gold", "tony_hawkk", "Tony Hawkk", "Uncommon", 13, "People ask if I'm me"),
	N("gold", "nick_digiovannee", "Nick DiGiovannee", "Rare", 24, "World's largest nugget"),
	N("gold", "joshua_weissmen", "Joshua Weissmen", "Rare", 26, "But better"),
	N("gold", "guga_fuuds", "Guga Fuuds", "Rare", 28, "Watch until the end"),
	N("gold", "c_bumm", "C-Bumm", "Rare", 30, "Classic physique"),
	N("gold", "bayashy", "Bayashy", "Epic", 65, "*crunch*"),
	N("gold", "sam_sulekk", "Sam Sulekk", "Epic", 78, "Big day today"),
	N("gold", "gordon_ramzey", "Gordon Ramzey", "Epic", 90, "IT'S RAW!"),
	N("gold", "larry_wheelz", "Larry Wheelz", "Legendary", 230, "New personal record"),
	N("gold", "eddie_hal", "Eddie Hal", "Legendary", 260, "Pick up the fridge"),
	N("gold", "magnus_midbow", "Magnus Midbow", "Mythic", 1200, "I climbed your house"),
	-- neon
	N("neon", "dj_drop_dana", "DJ Drop Dana", "Uncommon", 10, "Wait for the drop"),
	N("neon", "davie405", "Davie405", "Uncommon", 12, "Slap like now"),
	N("neon", "threeset_violin", "ThreeSet Violin", "Uncommon", 13, "Go practice!"),
	N("neon", "addison_rayy", "Addison Rayy", "Rare", 28, "5, 6, 7, 8!"),
	N("neon", "charli_damelioh", "Charli D'Amelioh", "Rare", 33, "One more take"),
	N("neon", "marshmelloh", "Marshmelloh", "Rare", 35, "..."),
	N("neon", "boyinabandana", "Boyinabandana", "Epic", 72, "Bars per second"),
	N("neon", "thefat_ratt", "TheFat Ratt", "Epic", 85, "Royalty free drop"),
	N("neon", "bella_porch", "Bella Porch", "Epic", 95, "*head bob*"),
	N("neon", "alan_walkerr", "Alan Walkerr", "Legendary", 300, "I'm slightly faded"),
	N("neon", "lil_nas_z", "Lil Nas Z", "Legendary", 340, "Yeehaw!"),
	N("neon", "skrilleks", "Skrilleks", "Mythic", 1400, "*dubstep noises*"),
	-- brainrot
	{ Id = "udin_din_din_dun", Name = "Udin Din Din Dun", Crate = "brainrot", Rarity = "Common", Income = 4, Color = C(35, 38, 46), Quote = "U din din din din dun!", Tags = { "brainrot" } },
	N("brainrot", "brain_rot_brian", "Brain Rot Brian", "Uncommon", 9, "What was I saying?"),
	N("brainrot", "six_seven_steve", "Six Seven Steve", "Uncommon", 11, "Six... SEVEN!"),
	N("brainrot", "just_a_chill_guy", "Just A Chill Guy", "Epic", 72, "I'm just chill like that"),
	{ Id = "cappuccino_assassino", Name = "Cappuccino Assassino", Crate = "brainrot", Rarity = "Epic", Income = 88, Color = C(30, 31, 38), Quote = "Assassino cappuccino!", Tags = { "brainrot" } },
	{ Id = "bombombini_gusini", Name = "Bombombini Gusini", Crate = "brainrot", Rarity = "Legendary", Income = 300, Color = C(142, 153, 165), Quote = "Bombombini!", Tags = { "brainrot" } },
	{ Id = "tralalero_tralala", Name = "Tralalero Tralala", Crate = "brainrot", Rarity = "Godly", Income = 4000, Color = C(31, 91, 214), Quote = "Tralalero tralala!", Tags = { "brainrot" } },
	-- bedrock
	N("bedrock", "badboyhalow", "BadBoyHalow", "Uncommon", 9, "Language!"),
	N("bedrock", "stampy_kat", "Stampy Kat", "Rare", 26, "Hello everybody, cake time"),
	N("bedrock", "captain_sparkels", "Captain Sparkels", "Rare", 30, "Revenge!"),
	N("bedrock", "dantdn", "DanTDN", "Rare", 34, "The lab is open"),
	N("bedrock", "george_not_here", "George Not Here", "Epic", 85, "I overslept"),
	N("bedrock", "sapnapped", "Sapnapped", "Epic", 90, "I'm coming for you"),
	N("bedrock", "tommyoutit", "TommyOutIt", "Legendary", 360, "Protect the discs!"),
	N("bedrock", "greean", "Greean", "Mythic", 1500, "Prank on the server"),
	-- diamond
	N("diamond", "nikkie_tutorialz", "Nikkie Tutorialz", "Rare", 26, "The power of blending"),
	N("diamond", "mikayla_nogera", "Mikayla Nogera", "Rare", 29, "You guys!"),
	N("diamond", "huda_beautee", "Huda Beautee", "Epic", 95, "Lashes on!"),
	N("diamond", "chiara_ferragnee", "Chiara Ferragnee", "Epic", 105, "Front row again"),
	N("diamond", "wisdom_kayy", "Wisdom Kayy", "Legendary", 280, "Fit check"),
	N("diamond", "supercar_blondee", "Supercar Blondee", "Legendary", 310, "Check out these doors"),
	N("diamond", "kylie_jenna", "Kylie Jenna", "Legendary", 390, "Rise and shiiine"),
	N("diamond", "mo_vlogz", "Mo Vlogz", "Mythic", 1250, "My lion needs a car"),
	N("diamond", "kim_kardashiam", "Kim Kardashiam", "Mythic", 1600, "It's iconic"),
	N("diamond", "paris_hiltonn", "Paris Hiltonn", "Godly", 4300, "That's hot"),
	-- galaxy
	N("galaxy", "smartereverynite", "SmarterEveryNite", "Epic", 85, "Let's slow that down"),
	N("galaxy", "vsawce", "Vsawce", "Epic", 95, "Or is it?"),
	N("galaxy", "mark_rowber", "Mark Rowber", "Epic", 100, "Glitter bomb armed"),
	N("galaxy", "linus_drop_tips", "Linus Drop Tips", "Legendary", 330, "*drops it*"),
	N("galaxy", "veritasyum", "Veritasyum", "Legendary", 360, "Most people get it wrong"),
	N("galaxy", "kurzgesaggt", "Kurzgesaggt", "Legendary", 380, "Everything ends. Cute birds!"),
	N("galaxy", "neil_degrasse_bison", "Neil deGrasse Bison", "Mythic", 1450, "Actually..."),
	N("galaxy", "mkbhdd", "MKBHDD", "Mythic", 1600, "What's up guys"),
	N("galaxy", "nilerad", "NileRad", "Godly", 4200, "I made it from gloves"),
	N("galaxy", "michael_reevz", "Michael Reevz", "Godly", 4800, "It shocks you!"),
	-- influencer
	N("influencer", "valkyray", "Valkyray", "Mythic", 1350, "Trust me, I'm crew"),
	N("influencer", "disguised_toasty", "Disguised Toasty", "Mythic", 1450, "200 IQ play"),
	N("influencer", "jacksepticeyy", "Jacksepticeyy", "Mythic", 1500, "Top of the morning!"),
	N("influencer", "auronplayy", "AuronPlayy", "Godly", 5200, "Very good evening"),
	N("influencer", "ibai_llanoss", "Ibai Llanoss", "Godly", 5800, "What a night, chat!"),
	-- void
	N("void", "nexpow", "Nexpow", "Mythic", 1250, "Top 5 scary videos"),
	N("void", "mr_nightmarez", "Mr Nightmarez", "Mythic", 1350, "Lock your door"),
	N("void", "dawkoh", "Dawkoh", "Mythic", 1450, "It's in the vents"),
	N("void", "corpse_housemate", "Corpse Housemate", "Mythic", 1500, "*very deep voice*"),
	N("void", "matpatt", "MatPatt", "Mythic", 1700, "But that's just a theory!"),
	N("void", "some_ordinary_gomer", "Some Ordinary Gomer", "Godly", 4600, "Don't click that link"),
	N("void", "jaiden_animatez", "Jaiden Animatez", "Godly", 4800, "*bird screams*"),
	N("void", "theodd3sout", "TheOdd3sOut", "Godly", 5000, "Sooubway stories"),
	N("void", "coryxkenshint", "CoryxKenshin't", "Godly", 5200, "Samurai, let's go"),
	N("void", "backrooms_bob", "Backrooms Bob", "Secret", 15000, "Wrong door again"),
	N("void", "unknown_caller", "Unknown Caller", "Secret", 17000, "Pick up."),
	-- celebrity
	N("celebrity", "dj_khaledd", "DJ Khaledd", "Godly", 4900, "Another one!"),
	N("celebrity", "kevin_hartt", "Kevin Hartt", "Godly", 5100, "I'm not short!"),
	N("celebrity", "jake_pawl", "Jake Pawl", "Godly", 5200, "Ring the bell"),
	N("celebrity", "tyson_furree", "Tyson Furree", "Godly", 5500, "*sings after the fight*"),
	N("celebrity", "snoop_doge", "Snoop Doge", "Godly", 5800, "Much chill, nephew"),
	N("celebrity", "the_rokk", "The Rokk", "Godly", 6000, "Can you smell it?"),
	N("celebrity", "zendayya", "Zendayya", "Godly", 6200, "Red carpet ready"),
	N("celebrity", "ryan_raynolds", "Ryan Raynolds", "Secret", 19000, "Fourth wall? What wall?"),
	N("celebrity", "taylor_swiftie", "Taylor Swiftie", "Secret", 22000, "It's a new era"),
	N("celebrity", "leo_messy", "Leo Messy", "Secret", 23000, "What are you looking at?"),
	N("celebrity", "cristiano_ronaldoh", "Cristiano Ronaldoh", "Secret", 24000, "SIUUU!"),
	-- algorithm
	N("algorithm", "preston_playzz", "Preston Playzz", "Godly", 5600, "Fire everywhere!"),
	N("algorithm", "unspeakabull", "Unspeakabull", "Godly", 5900, "Filled it with slime"),
	N("algorithm", "shadowban_shadow", "Shadowban Shadow", "Secret", 15000, "You never saw me"),
	N("algorithm", "trending_titan", "Trending Titan", "Secret", 19000, "#1 on everything"),
	N("algorithm", "brent_riviera", "Brent Riviera", "Secret", 20000, "Hide and seek, giant edition"),
	N("algorithm", "dhar_mannn", "Dhar Mannn", "Secret", 21000, "So you see..."),
	N("algorithm", "stokes_quadruplets", "Stokes Quadruplets", "Secret", 22000, "Which one am I?"),
	-- golden_button
	N("golden_button", "smoshh", "Smoshh", "Secret", 18000, "Shut up!"),
	N("golden_button", "lilly_sing", "Lilly Sing", "Secret", 19000, "One love!"),
	N("golden_button", "ryan_higah", "Ryan Higah", "Secret", 20000, "Teehee!"),
	N("golden_button", "rhett_lynk", "Rhett & Lynk", "Secret", 22000, "Let's talk about that"),
	N("golden_button", "whindersson_nunezz", "Whindersson Nunezz", "Secret", 23000, "Hey, people!"),
	N("golden_button", "hola_soy_germain", "Hola Soy Germain", "Secret", 24000, "Hello, I am Germain"),
	N("golden_button", "tee_series", "Tee Series", "Secret", 26000, "Subscribe war veteran"),
}

Config.InfluencerList = list
-- Stare Id -> nowe Id (ta sama rzadkość i dochód). DataService podmienia je przy wczytaniu zapisu.
Config.ReplacedInfluencers = {
	npc_norbert = "trippi_troppi",
	doomscroll_dave = "udin_din_din_dun",
	rizz_lord = "lirili_larila",
	mewing_master = "brr_brr_patapim",
	ohio_kid = "boneca_ambalabu",
	aura_farmer = "frigo_camelo",
	fanum_taxman = "chimpanzini_bananini",
	low_taper_larry = "cappuccino_assassino",
	sigma_guru = "ballerina_cappuccina",
	looksmax_lukas = "bombombini_gusini",
	ohio_overlord = "tung_tung_tung_sahur",
	aura_emperor = "bombardiro_crocodilo",
	skibidi_supreme = "tralalero_tralala",
	brainrot_prime = "la_vaca_saturno_saturnita",
} :: { [string]: string }
Config.Influencers = {} :: { [string]: Influencer }
for _, inf in list do
	Config.Influencers[inf.Id] = inf
end

-- Limitowani influencerzy z Battle Passa (Shared/BattlePass, jeden na sezon). Celowo NIE są w InfluencerList:
-- dzięki temu nie liczą się do Indeksu i nie wypadają ze skrzynek, czarnego rynku, wieży ani Viral Run.
Config.LimitedInfluencers = {
	{ Id = "captain_clout", Name = "Captain Clout", Crate = "", Rarity = "Secret", Income = 60_000, Color = C(245, 245, 250), Quote = "Front page or nothing!", Tags = {}, Limited = true },
} :: { Influencer }
for _, inf in Config.LimitedInfluencers do
	Config.Influencers[inf.Id] = inf
end

function Config.IsLimited(id: any): boolean
	local inf = type(id) == "string" and Config.Influencers[id]
	return inf ~= nil and inf ~= false and (inf :: Influencer).Limited == true
end

----------------------------------------------------------------------
-- Fuzja (FusionService, maszyna "fusion" w bazie): dwóch influencerów -> jedna hybryda.
-- Hybryda nie ma wpisu na liście, wszystko siedzi w jej Id:
--   fuse:<id>.<mutacja><gwiazdki>+<id>.<mutacja><gwiazdki>   np. "fuse:leo_messy.21+mrfeast.13"
-- (mutacja = numer w Config.Mutations, więc tej listy nie wolno przestawiać). Config.Influencers[Id] sam składa z tego
-- postać, dlatego kradzież, wymiana, zapis, ikony i orszak działają bez zmian. Pierwszy jest ten, kto bazowo więcej
-- zarabia. Dochód = (oboje razem z mutacjami i gwiazdkami) * Bonus. Hybryda jest poza Indeksem i nie łączy się dalej.
----------------------------------------------------------------------
Config.Fusion = {
	Upgrade = "fusion", -- id w BasePlan
	Bonus = 1.25,
	CostSeconds = 600, -- cena = tyle sekund bazowego dochodu hybrydy
	ReturnSeconds = 120, -- nieużyty influencer wraca z maszyny na stojak (w maszynie nie zarabia i nikt go nie ukradnie)
}

-- Tego nie wolno złożyć z kawałków nazw (szukane bez spacji i wielkości liter).
local BAD_WORDS = { "nig", "fag", "rape", "cum", "sex", "tit", "tits", "ass", "cock", "dick", "slut", "cunt", "nazi", "kkk", "fuck", "shit", "porn", "anal", "piss", "gay", "homo", "retard", "pedo", "whore", "bitch", "coon", "spic", "penis", "arse" }

local function cleanName(name: string, a: string, b: string): boolean
	local function flat(s: string): string
		return (string.lower(s):gsub("[^%a]", ""))
	end
	local text, fa, fb = flat(name), flat(a), flat(b)
	if text == fa or text == fb then
		return false -- to by było imię jednego z nich
	end
	for _, bad in BAD_WORDS do
		-- słowo, które było już w prawdziwej nazwie, nie jest winą sklejania
		if string.find(text, bad, 1, true) and not string.find(fa, bad, 1, true) and not string.find(fb, bad, 1, true) then
			return false
		end
	end
	return true
end

local TITLES = { The = true, DJ = true, Mr = true, Dr = true, Just = true, A = true, Brain = true, Low = true }

-- "Skibidi Dancer" + "Taylor Swiftie" = "Skibidi Swiftie"; dwa pojedyncze słowa sklejają się w jedno
local function fusedName(a: string, b: string): string
	local wa, wb = string.split(a, " "), string.split(b, " ")
	local tries = {}
	local function front(w: { string }): string
		return if #w > 2 and TITLES[w[1]] then w[1] .. " " .. w[2] elseif #w == 2 and TITLES[w[1]] then w[2] else w[1]
	end
	local function half(s: string, first: boolean): string
		local n = math.ceil(#s / 2)
		return if first then string.sub(s, 1, math.max(n, 3)) else string.lower(string.sub(s, n + 1))
	end
	if #wa == 1 and #wb == 1 then
		table.insert(tries, half(a, true) .. half(b, false))
		table.insert(tries, half(b, true) .. half(a, false))
	end
	table.insert(tries, front(wa) .. " " .. wb[#wb])
	table.insert(tries, front(wb) .. " " .. wa[#wa])
	for _, name in tries do
		if cleanName(name, a, b) and string.split(name, " ")[1] ~= string.split(name, " ")[2] then
			return name
		end
	end
	return a .. " x " .. b
end

local normalInfluencers = table.clone(Config.Influencers)

function Config.IsFusion(id: any): boolean
	return type(id) == "string" and string.sub(id, 1, 5) == "fuse:"
end

local function fusionPart(text: string?): any
	local id, mutation, stars = string.match(text or "", "^([%w_]+)%.(%d)(%d)$")
	if not id then
		return nil
	end
	local inf = normalInfluencers[Config.ReplacedInfluencers[id] or id]
	local m = Config.Mutations[tonumber(mutation) :: number]
	local n = tonumber(stars) :: number
	if not inf or (inf :: any).Limited or not m or n < 1 or n > Config.Stars.Max then
		return nil
	end
	return { Id = inf.Id, Inf = inf, Mutation = m, Stars = n, Income = inf.Income * m.Mult * Config.Stars.Mult[n] }
end

local function readFusion(id: string): any
	local halves = string.split(string.sub(id, 6), "+")
	local a, b = fusionPart(halves[1]), fusionPart(halves[2])
	if #halves ~= 2 or not a or not b or a.Id == b.Id then
		return nil
	end
	local top = if Config.Rarities[b.Inf.Rarity].Order > Config.Rarities[a.Inf.Rarity].Order then b else a
	return {
		Id = id,
		Name = fusedName(a.Inf.Name, b.Inf.Name),
		Crate = "",
		Rarity = top.Inf.Rarity,
		Income = math.ceil((a.Income + b.Income) * Config.Fusion.Bonus),
		Color = b.Inf.Color,
		Quote = a.Inf.Quote,
		Tags = {},
		Fusion = { A = a.Id, B = b.Id },
		Glow = if a.Mutation.Mult >= b.Mutation.Mult then a.Mutation.Name else b.Mutation.Name, -- tylko wygląd
	}
end

local fusions: { [string]: any } = {}
setmetatable(Config.Influencers :: any, {
	__index = function(_, id)
		if not Config.IsFusion(id) then
			return nil
		end
		if fusions[id] == nil then
			fusions[id] = readFusion(id) or false
		end
		return fusions[id] or nil
	end,
})

-- Czy ten rekord może wejść do maszyny: (true) albo (false, powód)
function Config.CanFuse(record: any): (boolean, string?)
	local inf: any = type(record) == "table" and Config.Influencers[record.Id] or nil
	if not inf then
		return false, "That influencer is no longer available."
	elseif Config.IsFusion(record.Id) then
		return false, "Hybrids can't be fused again."
	elseif inf.Limited then
		return false, "Limited influencers can't be fused."
	elseif record.Favorite then
		return false, "Favorites can't be fused. Unstar them first."
	end
	return true, nil
end

-- Id hybrydy z dwóch rekordów (całych, z mutacją i gwiazdkami) albo (nil, powód). Kolejność nie gra roli.
function Config.FusionId(one: any, two: any): (string?, string?)
	for _, record in { one, two } do
		local ok, why = Config.CanFuse(record)
		if not ok then
			return nil, why
		end
	end
	if one.Id == two.Id then
		return nil, "Pick two different influencers."
	end
	local a, b = Config.Influencers[one.Id], Config.Influencers[two.Id]
	if b.Income > a.Income or (b.Income == a.Income and b.Id < a.Id) then
		one, two = two, one
	end
	local function part(record: any): string
		local index = 1
		for i, m in Config.Mutations do
			if m.Name == record.Mutation then
				index = i
			end
		end
		return string.format("%s.%d%d", record.Id, index, Config.StarsFromCopies(record.Copies))
	end
	return "fuse:" .. part(one) .. "+" .. part(two), nil
end

-- Cena sprzedaży jednej kopii (bez gwiazdek). Tę samą liczbę liczy serwer (InfluencerService) i plecak (UI/Inventory).
function Config.SellValue(id: string, mutation: string?): number
	local g = Config.Game
	local inf = Config.Influencers[id]
	if not inf then
		return g.SellMin
	end
	local mult = 1
	for _, m in Config.Mutations do
		if m.Name == mutation then
			mult = m.Mult
		end
	end
	return math.max(g.SellMin, math.floor(inf.Income * mult * (g.SellSecondsByCrate[inf.Crate] or g.SellSeconds)))
end

function Config.FusionCost(id: string): number
	local inf = Config.Influencers[id]
	return if inf then math.ceil(inf.Income * Config.Fusion.CostSeconds) else 0
end

----------------------------------------------------------------------
-- Skrzynki
-- Odds: wagi rzadkości (nie muszą sumować się do 100).
-- Pula: influencerzy z Crate == Id skrzynki (Config.CratePool). Skrzynki bez własnych postaci (Robux,
--       nagrody) losują z całej listy, więc Indeks da się domknąć bez płacenia.
-- Theme: podpis motywu w sklepie i Indeksie. Tags: tylko wygląd modelu skrzynki.
-- MutationBoost: mnoży wagi mutacji innych niż Normal.
-- MapSpawnWeight: >0 = może pojawić się na mapie za darmo.
-- RobuxProduct: klucz z Config.Products - skrzynka tylko za Robux.
-- RequiresRebirths: skrzynki endgame, kupno dopiero od N rebirthów.
-- NoNormalMutation: drop zawsze z mutacją (Gold albo lepszą).
----------------------------------------------------------------------
export type Crate = {
	Id: string,
	Name: string,
	Price: number,
	Color: Color3,
	Odds: { [string]: number },
	Theme: string?,
	Tags: { string }?,
	MutationBoost: number?,
	MapSpawnWeight: number?,
	RobuxProduct: string?,
	RequiresRebirths: number?, -- skrzynka do kupienia dopiero od N rebirthów
	NoNormalMutation: boolean?, -- każdy drop ma mutację (min. Gold)
	PriceLabel: string?, -- napis zamiast ceny w sklepie (skrzynki RewardOnly spoza zaproszeń)
	RewardOnly: boolean?, -- nie do kupienia / nie na mapie: tylko z nagród (np. za zaproszenia, Config.Invites)
	OpenTime: number, -- czas otwierania na padzie w bazie (sekundy; 0 = natychmiastowa)
	Order: number,
}

-- OpenTime rośnie z ceną: 20 s (Silver) .. 2 h (Golden Trophy). Czas leci też, gdy gracza nie ma w grze.
Config.CrateList = {
	{ Id = "cardboard", Name = "Cardboard Crate", Theme = "Bedroom Beginners", Order = 1, OpenTime = 0, Price = 50, Color = C(170, 130, 80), MapSpawnWeight = 60,
		Odds = { Common = 85, Uncommon = 14, Rare = 1 } },
	{ Id = "basic", Name = "Basic Crate", Theme = "Vlogs & Pranks", Order = 2, OpenTime = 0, Price = 250, Color = C(200, 200, 200), MapSpawnWeight = 25,
		Odds = { Common = 65, Uncommon = 27, Rare = 7, Epic = 1 } },
	{ Id = "silver", Name = "Silver Crate", Theme = "Streamers", Order = 3, OpenTime = 20, Price = 2_000, Color = C(170, 190, 210), MapSpawnWeight = 10,
		Odds = { Common = 35, Uncommon = 38, Rare = 20, Epic = 6, Legendary = 1 } },
	{ Id = "gold", Name = "Gold Crate", Theme = "Gym & Food", Order = 4, OpenTime = 90, Price = 15_000, Color = C(255, 200, 40), MapSpawnWeight = 4,
		Odds = { Common = 10, Uncommon = 25, Rare = 37, Epic = 21, Legendary = 6, Mythic = 1 } },
	{ Id = "neon", Name = "Neon Crate", Theme = "Music & Dance", Order = 5, OpenTime = 240, Price = 60_000, Color = C(0, 255, 180), MapSpawnWeight = 1,
		Odds = { Uncommon = 15, Rare = 40, Epic = 32, Legendary = 11, Mythic = 2 }, MutationBoost = 2 },
	{ Id = "brainrot", Name = "Brainrot Crate", Theme = "Pure Brainrot", Order = 6, OpenTime = 420, Price = 150_000, Color = C(255, 0, 200), Tags = { "brainrot" },
		Odds = { Common = 2, Uncommon = 4, Rare = 44, Epic = 25, Legendary = 18, Mythic = 5.5, Godly = 1, Secret = 0.5 } },
	{ Id = "bedrock", Name = "Bedrock Crate", Theme = "Block Builders", Order = 7, OpenTime = 600, Price = 400_000, Color = C(50, 50, 50), Tags = { "block" },
		Odds = { Uncommon = 10, Rare = 30, Epic = 30, Legendary = 20, Mythic = 7, Godly = 2.5, Secret = 0.5 } },
	{ Id = "diamond", Name = "Diamond Crate", Theme = "Luxury & Beauty", Order = 8, OpenTime = 900, Price = 1_000_000, Color = C(120, 230, 255), MutationBoost = 3,
		Odds = { Rare = 8, Epic = 32, Legendary = 35, Mythic = 18, Godly = 7 } },
	{ Id = "galaxy", Name = "Galaxy Crate", Theme = "Space & Science", Order = 9, OpenTime = 1500, Price = 3_500_000, Color = C(90, 40, 200), Tags = { "space" }, MutationBoost = 4,
		Odds = { Epic = 30, Legendary = 38, Mythic = 22, Godly = 8, Secret = 2 } },
	{ Id = "influencer", Name = "Influencer Crate", Theme = "Famous Faces", Order = 10, OpenTime = 2400, Price = 10_000_000, Color = C(255, 50, 50), Tags = { "parody" }, MutationBoost = 3,
		Odds = { Legendary = 30, Mythic = 42, Godly = 23, Secret = 5 } },
	{ Id = "void", Name = "Void Crate", Theme = "Horror & Mystery", Order = 11, OpenTime = 2700, Price = 50_000_000, Color = C(10, 0, 20), MutationBoost = 6,
		Odds = { Mythic = 30, Godly = 50, Secret = 20 } },
	{ Id = "celebrity", Name = "Celebrity Crate", Theme = "Superstars", Order = 12, OpenTime = 3600, Price = 250_000_000, Color = C(255, 215, 0), Tags = { "parody" }, MutationBoost = 8, RequiresRebirths = 1,
		Odds = { Godly = 55, Secret = 45 } },
	{ Id = "algorithm", Name = "Algorithm Crate", Theme = "Viral Machines", Order = 13, OpenTime = 5400, Price = 2_000_000_000, Color = C(0, 255, 200), MutationBoost = 10, RequiresRebirths = 3,
		Odds = { Godly = 30, Secret = 70 } },
	{ Id = "golden_button", Name = "Golden Trophy Crate", Theme = "Legends", Order = 14, OpenTime = 7200, Price = 15_000_000_000, Color = C(255, 240, 140), MutationBoost = 20, RequiresRebirths = 5, NoNormalMutation = true,
		Odds = { Secret = 100 } },
	{ Id = "viral", Name = "Viral Crate", Order = 15, OpenTime = 0, Price = 0, Color = C(255, 230, 0), RobuxProduct = "ViralCrate", MutationBoost = 6, NoNormalMutation = true,
		Odds = { Legendary = 35, Mythic = 40, Godly = 20, Secret = 5 } },
	-- Droższe skrzynki za Robux. Zawsze z mutacją.
	{ Id = "turbo", Name = "Turbo Crate", Order = 18, OpenTime = 0, Price = 0, Color = C(255, 90, 20), RobuxProduct = "TurboCrate", NoNormalMutation = true,
		Odds = { Godly = 60, Secret = 40 } },
	{ Id = "turbo_op", Name = "TURBO OP Crate", Order = 19, OpenTime = 0, Price = 0, Color = C(255, 20, 80), RobuxProduct = "TurboOpCrate", NoNormalMutation = true,
		Odds = { Secret = 100 } },
	-- Tylko za zaproszenia znajomych (InviteService). Zawsze z mutacją.
	{ Id = "squad", Name = "Squad Crate", Order = 16, OpenTime = 0, Price = 0, Color = C(60, 200, 255), RewardOnly = true, MutationBoost = 12, NoNormalMutation = true,
		Odds = { Mythic = 35, Godly = 45, Secret = 20 } },
	{ Id = "ultra_squad", Name = "ULTRA Squad Crate", Order = 17, OpenTime = 0, Price = 0, Color = C(255, 60, 220), RewardOnly = true, MutationBoost = 25, NoNormalMutation = true,
		Odds = { Godly = 40, Secret = 60 } },
	-- Tylko z wyspy VIP (VipFerryService). Średnio tyle warta co Void, ale zawsze z mutacją.
	{ Id = "vip", Name = "VIP Crate", Order = 20, OpenTime = 2700, Price = 0, Color = C(255, 205, 90), RewardOnly = true, PriceLabel = "🛥️ ONLY ON VIP ISLAND", NoNormalMutation = true,
		Odds = { Legendary = 10, Mythic = 45, Godly = 37, Secret = 8 } },
} :: { Crate }

Config.Crates = {} :: { [string]: Crate }
for _, crate in Config.CrateList do
	Config.Crates[crate.Id] = crate
end

-- Pule dropów: [crateId][rarity] = lista influencerów, "" = wszyscy (dla skrzynek bez własnych postaci)
local pools: { [string]: { [string]: { Influencer } } } = { [""] = {} }
for _, inf in list do
	pools[inf.Crate] = pools[inf.Crate] or {}
	for _, pool in { pools[inf.Crate], pools[""] } do
		pool[inf.Rarity] = pool[inf.Rarity] or {}
		table.insert(pool[inf.Rarity], inf)
	end
end

-- Kto może wypaść ze skrzynki w danej rzadkości. Nie modyfikuj zwróconej tabeli.
function Config.CratePool(crateId: string, rarity: string): { Influencer }
	return (pools[crateId] or pools[""])[rarity] or {}
end

-- Czy skrzynka ma własne postacie (= własną stronę w Indeksie)
function Config.IsHomeCrate(crateId: string): boolean
	return crateId ~= "" and pools[crateId] ~= nil
end

-- Hammer crate opening (UI/CrateOpening + CrateService): the player hits the crate Hits times.
-- On every hit the SERVER may upgrade the crate to Next[crateId] (rolled up front, the client only
-- animates it): flat ChancePerHit, plus a hidden per-player pity (saved, never sent to the client):
-- after Threshold upgradable hits in a row without an upgrade (Threshold re-rolled in PityMin..PityMax
-- after every upgrade) the next upgradable hit always upgrades. No upgrades into Robux or rebirth-gated
-- crates; hits that can't upgrade (top crate / MaxUpgrades reached) don't count for the pity.
Config.CrateUpgrade = {
	Hits = 4,
	ChancePerHit = 0.05,
	PityMin = 10,
	PityMax = 30,
	MaxUpgrades = 2,
	Next = {
		cardboard = "basic",
		basic = "silver",
		silver = "gold",
		gold = "neon",
		neon = "brainrot",
		brainrot = "bedrock",
		bedrock = "diamond",
		diamond = "galaxy",
		galaxy = "influencer",
		influencer = "void",
	},
	-- Rarity order from which the reveal becomes a long suspense cutscene (5 = Legendary)
	CutsceneFromOrder = 5,
	-- the two cheapest crates have nothing that rare, so there the best rarity they hold counts as the jackpot
	JackpotFromOrder = 3,
}

-- Does this drop get the crate's own gacha cutscene (client UI/GachaThemes)?
function Config.IsGachaDrop(crateId: string, order: number): boolean
	local cu = Config.CrateUpgrade
	if order >= cu.CutsceneFromOrder then
		return true
	end
	local top = 0
	for name, odds in Config.Crates[crateId].Odds do
		if odds > 0 then
			top = math.max(top, Config.Rarities[name].Order)
		end
	end
	return order == top and order >= cu.JackpotFromOrder
end

-- Pule skrzynek pojawiających się na wyspach w zależności od biomu (MapService zone.Id)
Config.BiomeCrates = {
	hub = { cardboard = 52, basic = 30, silver = 14, gold = 4 },
	desert = { gold = 30, neon = 35, brainrot = 20, diamond = 15 },
	jungle = { gold = 10, neon = 35, brainrot = 25, bedrock = 15, diamond = 15 },
	boo = { gold = 18, neon = 35, brainrot = 27, bedrock = 8, diamond = 12 },
	frost = { neon = 20, bedrock = 30, diamond = 35, galaxy = 15 },
	candy = { bedrock = 25, diamond = 42, galaxy = 28, influencer = 5 },
	swamp = { neon = 8, bedrock = 30, diamond = 42, galaxy = 20 },
	lava = { diamond = 25, galaxy = 35, influencer = 25, void = 15 },
	underburn = { diamond = 10, galaxy = 34, influencer = 34, void = 22 },
	cloud = { galaxy = 25, influencer = 40, void = 35 },
	moon = { galaxy = 10, influencer = 40, void = 50 },
} :: { [string]: { [string]: number } }

-- Pula dodatkowych skrzynek na głównej wyspie: bez golda i z mniejszą szansą na silver niż BiomeCrates.hub,
-- żeby wyspa była pełna, a darmowe skrzynki nie zastąpiły kupowania na starcie.
Config.HubExtraCrates = { cardboard = 60, basic = 34, silver = 6 } :: { [string]: number }

----------------------------------------------------------------------
-- Indeks kolekcji
-- Odkrycie influencera (dowolna mutacja) zostaje na zawsze: przetrwa sprzedaż,
-- kradzież i rebirth. Skompletowany zestaw = stały bonus do dochodu.
-- Strona = skrzynka: Kind "Crate" to komplet postaci z jednej skrzynki, "All" cała lista.
-- Bonus 0.05 = +5% dochodu.
-- MutationBonus: za każdą mutację (poza Normal) zdobytą na dowolnym influencerze
-- licząc unikalne pary influencer+mutacja.
----------------------------------------------------------------------
export type IndexSet = { Key: string, Name: string, Kind: string, Value: string?, Bonus: number }

local PAGE_BONUS = {
	cardboard = 0.03, basic = 0.04, silver = 0.05, gold = 0.07, neon = 0.08, brainrot = 0.1, bedrock = 0.1,
	diamond = 0.12, galaxy = 0.15, influencer = 0.15, void = 0.2, celebrity = 0.2, algorithm = 0.25, golden_button = 0.3,
}

Config.IndexSets = {} :: { IndexSet }
for _, crate in Config.CrateList do
	if Config.IsHomeCrate(crate.Id) then
		table.insert(Config.IndexSets, { Key = "crate_" .. crate.Id, Name = crate.Name, Kind = "Crate", Value = crate.Id, Bonus = PAGE_BONUS[crate.Id] or 0.05 })
	end
end
table.insert(Config.IndexSets, { Key = "All", Name = "Complete Index", Kind = "All", Bonus = 1 })

Config.IndexMutationBonus = 0.002 -- +0.2% dochodu za każdą unikalną parę influencer+mutacja (poza Normal)

----------------------------------------------------------------------
-- Baza gracza (v2, 2026-12-19): kółeczka na podłodze (tycoon). 60 upgrade'ów + Fame Tower + sterowiec + rozbudowa
-- działki, 262 poziomy, każdy poziom = osobne kółko. Cała definicja (kolejność, ceny, statystyki, pozycje
-- kółek) jest w src/shared/BasePlan.luau. Tutaj tylko lustro dla starego kodu, który pyta o
-- Config.Buildings (Kind "Garage"/"Armory"/"Lock", XP za budowę w LevelService, cel w Objective).
-- Kind:
--   "Slot" = studio (sloty), "Income" = bonus dochodu, "Lock" = główna brama z zamkiem,
--   "Garage"/"Armory" = odblokowują auta/bronie, "Turret", "Offline", "Speed", "Jump", "Fence",
--   "Unbox", "UnboxSpeed", "Stash", "Defense", "Structure", "Expansion", "Tower" (Wieża Fame).
-- Price = cena poziomu 1. Pozostałe poziomy: Config.BasePlan.Price(id, level).
----------------------------------------------------------------------
local BasePlan = require(script.Parent.BasePlan)
Config.BasePlan = BasePlan

export type Building = {
	Id: string,
	Name: string,
	Price: number,
	Kind: string,
	Requires: string?,
	Slots: number?,
	IncomeBonus: number?,
	LockDuration: number?,
	OfflineBonus: number?,
	SpeedBonus: number?,
	JumpBonus: number?,
	Side: string?,
	Color: Color3,
	Offset: Vector3,
	Size: Vector3,
}

Config.BuildingList = {} :: { Building }
local function nz(v: number): number?
	return if v ~= 0 then v else nil
end
for _, u in BasePlan.Upgrades do
	local cat = BasePlan.CategoryById[u.Cat]
	table.insert(Config.BuildingList, {
		Id = u.Id,
		Name = u.Name,
		Price = BasePlan.Price(u.Id, 1) or 0,
		Kind = u.Kind,
		Requires = nil,
		Slots = nz(BasePlan.StatAt(u, "Slots", 1)),
		IncomeBonus = nz(BasePlan.StatAt(u, "Income", 1)),
		LockDuration = nz(BasePlan.StatAt(u, "Lock", 1)),
		OfflineBonus = nz(BasePlan.StatAt(u, "Offline", 1)),
		SpeedBonus = nz(BasePlan.StatAt(u, "Speed", 1)),
		JumpBonus = nz(BasePlan.StatAt(u, "Jump", 1)),
		Color = if cat then cat.Color else Color3.new(1, 1, 1),
		Offset = Vector3.zero,
		Size = Vector3.one,
	})
end

Config.Buildings = {} :: { [string]: Building }
for _, b in Config.BuildingList do
	Config.Buildings[b.Id] = b
end

----------------------------------------------------------------------
-- Auta
-- RequiresGarage: trzeba mieć budynek Kind="Garage".
-- Accel: przyspieszenie w studs/s^2 (jak "zrywne" jest auto). Torque = tylko pasek POWER w garażu.
-- BodyStyle: model karoserii od Staszka ("vlog" / "tuner"), brak = stara karoseria z klocków.
-- CargoSlots: ilu kradzionych influencerów mieści paka (0/brak = nic). Trailer = ciągnie naczepę.
-- CrateSlots: ile znalezionych na mapie skrzynek mieści bagażnik / paka w drodze do bazy.
-- MaxSpeed: serwer i tak tnie do 120 (powyżej fizyka się sypie).
----------------------------------------------------------------------
Config.VehicleList = {
	{ Id = "scooter", Name = "Kukirin", Price = 0, MaxSpeed = 45, Torque = 2_000, Accel = 26, Color = C(240, 240, 240), Size = "Small", RequiresGarage = false, CrateSlots = 1 },
	{ Id = "cart", Name = "Runaway Cart", Price = 3_500, MaxSpeed = 56, Torque = 2_600, Accel = 30, Color = C(230, 60, 60), Size = "Small", Style = "cart", RequiresGarage = true, CrateSlots = 2, Ability = "Blast", Tag = "🛒 STOLEN", Perk = "Brakes not included" },
	{ Id = "hatchback", Name = "Vlog Hatchback", Price = 8_000, MaxSpeed = 65, Torque = 4_000, Accel = 32, Color = C(230, 60, 60), Size = "Medium", RequiresGarage = true, BodyStyle = "vlog", CrateSlots = 2 },
	{ Id = "tuner", Name = "Street Tuner", Price = 25_000, MaxSpeed = 88, Torque = 5_000, Accel = 44, Color = C(40, 120, 255), AccentColor = C(255, 210, 0), Size = "Medium", RequiresGarage = true, BodyStyle = "tuner", CrateSlots = 2 },
	{ Id = "van", Name = "Content House Van", Price = 50_000, MaxSpeed = 70, Torque = 6_000, Accel = 28, Color = C(255, 255, 255), Size = "Large", RequiresGarage = true, CargoSlots = 3, CrateSlots = 4 },
	{ Id = "throne", Name = "Golden Throne", Price = 75_000, MaxSpeed = 80, Torque = 5_000, Accel = 40, Color = C(255, 196, 40), AccentColor = C(150, 60, 220), Size = "Small", Style = "throne", RequiresGarage = true, CrateSlots = 3, Ability = "Flush", Tag = "🚽 ROYAL", Perk = "Chasers slip on your puddle" },
	{ Id = "getaway", Name = "Getaway Truck", Price = 120_000, MaxSpeed = 72, Torque = 9_000, Accel = 30, Color = C(70, 70, 80), Size = "Large", RequiresGarage = true, CargoSlots = 6, Trailer = true, CrateSlots = 8 },
	{ Id = "lowrider", Name = "Bouncy Lowrider", Price = 250_000, MaxSpeed = 92, Torque = 6_500, Accel = 42, Color = C(255, 90, 170), AccentColor = C(90, 230, 240), Size = "Medium", Style = "lowrider", RequiresGarage = true, CrateSlots = 4, Ability = "Hop", Tag = "🎶 HYDRAULICS", Perk = "Jumps over players and cars" },
	{ Id = "sports", Name = "Sponsor Supercar", Price = 400_000, MaxSpeed = 105, Torque = 7_000, Accel = 50, Color = C(255, 200, 0), Size = "Medium", RequiresGarage = true, CrateSlots = 3 },
	{ Id = "monster", Name = "Monster Truck", Price = 2_000_000, MaxSpeed = 85, Torque = 14_000, Accel = 40, Color = C(40, 160, 40), Size = "Large", RequiresGarage = true, CargoSlots = 2, CrateSlots = 5 },
	{ Id = "duck", Name = "Quackmobile", Price = 5_000_000, MaxSpeed = 90, Torque = 10_000, Accel = 42, Color = C(255, 214, 40), AccentColor = C(255, 130, 30), Size = "Large", Style = "duck", RequiresGarage = true, CargoSlots = 2, CrateSlots = 6, Ability = "Quack", Tag = "🦆 ANGRY", Perk = "One QUACK knocks over everyone nearby" },
	{ Id = "saucer", Name = "Totally Not A UFO", Price = 25_000_000, MaxSpeed = 108, Torque = 8_000, Accel = 52, Color = C(175, 185, 205), AccentColor = C(90, 255, 140), Size = "Large", Style = "saucer", RequiresGarage = true, CargoSlots = 3, CrateSlots = 7, Ability = "Beam", Tag = "👽 HOVERS", Perk = "Sucks up crates around you" },
	{ Id = "jet", Name = "Grounded Jet", Price = 150_000_000, MaxSpeed = 115, Torque = 12_000, Accel = 56, Color = C(245, 245, 250), AccentColor = C(220, 40, 60), Size = "Large", Style = "jet", RequiresGarage = true, CargoSlots = 4, CrateSlots = 10, Ability = "Takeoff", Tag = "✈️ NO LICENSE", Perk = "Really flies! TAKEOFF again in the air to stay up" },
	{ Id = "rocket", Name = "Viral Rocket Car", Price = 0, MaxSpeed = 120, Torque = 10_000, Accel = 68, Color = C(255, 0, 180), Size = "Medium", RequiresGarage = false, GamePass = "RocketCar", CrateSlots = 4, Ability = "Nitro" },
}
-- One button per car (Shift / touch). Boost: MaxSpeed and Thrust while Duration runs (VehicleDrive). Jump = launch speed,
-- Climb = the car then flies like a plane, this many studs above the take-off (server rules: src/server/JetFlight.luau).
-- Race = other times in a race, where only the Boost works. The other kinds are in src/server/VehicleAbilities.luau. Sound = Sounds.Library key.
Config.VehicleAbilities = {
	Nitro = { Emoji = "🔥", Text = "NITRO", Active = "NITRO ON!", Sound = "NitroBoost", Duration = 3, Cooldown = 7, Boost = { MaxSpeed = 155, Thrust = 62 } },
	Blast = { Emoji = "🧯", Text = "BLAST", Active = "WHOOSH!", Sound = "NitroBoost", Duration = 1.4, Cooldown = 6, Boost = { MaxSpeed = 85, Thrust = 45 } },
	Flush = { Emoji = "🚽", Text = "FLUSH", Active = "SPLASH!", Sound = "ToyFlush", Duration = 1, Cooldown = 10, Kind = "Flush", Radius = 8, Seconds = 8, Damage = 15, SpinSeconds = 0.9 },
	Hop = { Emoji = "🦘", Text = "HOP", Active = "BOING!", Sound = "ToyBoing", Duration = 0.5, Cooldown = 4, Jump = 72 },
	Quack = { Emoji = "🦆", Text = "QUACK", Active = "QUACK!", Sound = "HornDuck", Duration = 0.8, Cooldown = 12, Kind = "Quack", Radius = 26, Damage = 25 },
	Beam = { Emoji = "🛸", Text = "BEAM", Active = "PULLING", Sound = "HornLaser", Duration = 4, Cooldown = 14, Kind = "Beam", Radius = 60 },
	Takeoff = { Emoji = "🛫", Text = "TAKEOFF", Active = "FLYING!", Sound = "NitroBoost", Duration = 1.7, Cooldown = 2, Jump = 62, Climb = 78, Boost = { MaxSpeed = 135, Thrust = 50 }, Race = { Duration = 2.6, Cooldown = 11 } },
}
-- Nitro bought at the gas station on Neon Desert (NitroService). It belongs to the player and works in every car, next to
-- the car's own ability. A boost costs IncomeSeconds of income, between PriceMin and PriceMax. The Rocket keeps its own,
-- stronger Boost: MaxSpeed here has to stay below it, the Robux car is the fastest.
Config.NitroFuel = {
	Tank = 10, -- the pump fills up to this many boosts; the Robux barrel goes on top
	IncomeSeconds = 5, PriceMin = 200, PriceMax = 500_000,
	Duration = 3, Cooldown = 4, -- s, both from the start of a boost
	SpeedMult = 1.4, MaxSpeed = 140,
	ThrustMin = 30, ThrustMax = 45, -- studs/s^2, the car's Accel in between
	Reach = 18, -- studs from a pump
}
Config.Vehicles = {}
for _, v in Config.VehicleList do
	Config.Vehicles[v.Id] = v
end

-- Prowadzenie per auto (czyta src/shared/VehicleDrive.luau; brakujące pola = DefaultHandling tam).
-- Weight: mnożnik masy | AccelCurve/TopEnd: krzywa momentu (TopEnd = ułamek momentu przy MaxSpeed)
-- SteerMax/SteerMin: kąt kół (°) wolno/szybko | LatGrip: maks. przeciążenie boczne (studs/s^2),
--   im mniej tym szerzej skręca przy prędkości | SteerIn/SteerOut: szybkość kierownicy (pełny skręt/s)
-- YawAccel/MaxYaw: bezwładność obrotu | SuspHz/SuspDamping/SuspTravel: zawieszenie
-- RollPerG/PitchPerG: przechył/nurkowanie nadwozia | TwoWheel + LeanMax: jednoślad z pochylaniem
Config.VehicleHandling = {
	-- Kukirin: spokojniejszy skręt (YawAccel działa tu jako limit narastania yaw w VehicleDrive)
	scooter = { TwoWheel = true, LeanMax = 15, Weight = 0.7, AccelCurve = 1.2, TopEnd = 0.25, SteerMax = 28, SteerMin = 6, LatGrip = 120, SteerIn = 2.8, SteerOut = 7, YawAccel = 7, MaxYaw = 2.0, SuspHz = 3.2, SuspTravel = 0.35, PitchPerG = 2 },
	hatchback = { Weight = 1.0, AccelCurve = 1.6, TopEnd = 0.3, SteerMax = 34, SteerMin = 9, LatGrip = 190, SteerIn = 3.6, SteerOut = 6, YawAccel = 15, MaxYaw = 2.7, SuspHz = 2.8, RollPerG = 4, PitchPerG = 3 },
	tuner = { Weight = 0.95, AccelCurve = 2.2, TopEnd = 0.4, SteerMax = 33, SteerMin = 9, LatGrip = 220, SteerIn = 4, SteerOut = 6.5, YawAccel = 17, MaxYaw = 2.9, SuspHz = 3.4, RollPerG = 2.5, PitchPerG = 2 },
	van = { Weight = 1.5, AccelCurve = 1.2, TopEnd = 0.2, SteerMax = 32, SteerMin = 8, LatGrip = 160, SteerIn = 3.2, SteerOut = 5.5, YawAccel = 12, MaxYaw = 2.4, SuspHz = 2.3, RollPerG = 6, PitchPerG = 4 },
	getaway = { Weight = 1.7, AccelCurve = 1.1, TopEnd = 0.2, SteerMax = 31, SteerMin = 8, LatGrip = 150, SteerIn = 3, SteerOut = 5, YawAccel = 11, MaxYaw = 2.3, SuspHz = 2.2, RollPerG = 6, PitchPerG = 4 },
	sports = { Weight = 1.0, AccelCurve = 2.6, TopEnd = 0.45, SteerMax = 33, SteerMin = 9, LatGrip = 240, SteerIn = 4.2, SteerOut = 7, YawAccel = 18, MaxYaw = 3.0, SuspHz = 3.8, RollPerG = 2, PitchPerG = 1.5 },
	monster = { Weight = 1.8, AccelCurve = 1.4, TopEnd = 0.3, SteerMax = 35, SteerMin = 9, LatGrip = 170, SteerIn = 3.2, SteerOut = 5.5, YawAccel = 12, MaxYaw = 2.5, SuspHz = 1.8, SuspTravel = 1.1, RollPerG = 7, PitchPerG = 5 },
	cart = { Weight = 0.8, AccelCurve = 1.4, TopEnd = 0.3, SteerMax = 36, SteerMin = 10, LatGrip = 150, SteerIn = 4.4, SteerOut = 5, YawAccel = 18, MaxYaw = 3.2, SuspHz = 3.4, SuspTravel = 0.35, RollPerG = 5, PitchPerG = 4 },
	throne = { Weight = 1.0, AccelCurve = 1.8, TopEnd = 0.35, SteerMax = 36, SteerMin = 9, LatGrip = 210, SteerIn = 4.2, SteerOut = 6.5, YawAccel = 18, MaxYaw = 3.1, SuspHz = 3, SuspTravel = 0.5, RollPerG = 5, PitchPerG = 5 },
	lowrider = { Weight = 1.2, AccelCurve = 1.8, TopEnd = 0.35, SteerMax = 34, SteerMin = 9, LatGrip = 180, SteerIn = 3.4, SteerOut = 5.5, YawAccel = 13, MaxYaw = 2.6, SuspHz = 1.7, SuspDamping = 0.35, SuspTravel = 0.7, RollPerG = 7, PitchPerG = 7 },
	duck = { Weight = 1.5, AccelCurve = 1.6, TopEnd = 0.35, SteerMax = 34, SteerMin = 9, LatGrip = 175, SteerIn = 3.4, SteerOut = 5.5, YawAccel = 13, MaxYaw = 2.6, SuspHz = 2, SuspDamping = 0.4, SuspTravel = 0.8, RollPerG = 8, PitchPerG = 6 },
	saucer = { Weight = 1.1, AccelCurve = 2.4, TopEnd = 0.45, SteerMax = 38, SteerMin = 11, LatGrip = 200, SteerIn = 3.6, SteerOut = 4, YawAccel = 20, MaxYaw = 3.4, SuspHz = 1.5, SuspDamping = 0.7, SuspTravel = 0.8, RollPerG = -7, PitchPerG = -5 },
	jet = { Weight = 1.6, AccelCurve = 2.8, TopEnd = 0.5, SteerMax = 30, SteerMin = 8, LatGrip = 190, SteerIn = 3, SteerOut = 5, YawAccel = 12, MaxYaw = 2.3, SuspHz = 2.6, RollPerG = 3, PitchPerG = 3 },
	rocket = { Weight = 1.1, AccelCurve = 3.0, TopEnd = 0.5, SteerMax = 32, SteerMin = 8, LatGrip = 240, SteerIn = 4.2, SteerOut = 7, YawAccel = 18, MaxYaw = 3.0, SuspHz = 3.8, RollPerG = 2, PitchPerG = 1.5 },
}

----------------------------------------------------------------------
-- Bronie: zwykłych graczy przewracają; złodzieja z łupem ranią (Damage HP) i mogą zabić
----------------------------------------------------------------------
-- Kontrakt: docs/weapons.md. RequiresRebirths = ile rebirthów trzeba mieć | Range/Cooldown/Damage = główny strzał, reszta liczb w Shared/Weapons
--   Module = kod broni: src/server/Weapons, src/client/Weapons, src/shared/Weapons (liczby); Alt = opis prawego przycisku
Config.WeaponList = {
	{ Id = "selfie_stick", Name = "Selfie Hook", Price = 0, Type = "Hook", Module = "SelfieHook", Range = 60, Cooldown = 0.6, Damage = 10, RequiresArmory = false, Color = C(90, 200, 255), Emoji = "🤳", Description = "Shoots a grapple. Swing around or yank people to you.", Alt = "Hold to swing" },
	{ Id = "clapback_glove", Name = "Clapback Glove", Price = 1_500, Type = "Melee", Module = "ClapbackGlove", Range = 8, Cooldown = 0.45, Damage = 30, RequiresArmory = false, Color = C(255, 90, 160), Emoji = "🧤", Description = "Hold to charge a HOME RUN slap.", Alt = "Parry" },
	{ Id = "banana_rang", Name = "Banana-rang", Price = 5_000, Type = "Throw", Module = "BananaRang", Range = 48, Cooldown = 3.5, Damage = 20, RequiresArmory = false, Color = C(255, 220, 60), Emoji = "🍌", Description = "Comes back! Click as it returns to catch it and throw again, faster." },
	{ Id = "clickbait_trap", Name = "Clickbait Trap", Price = 12_000, Type = "Trap", Module = "ClickbaitTrap", Range = 14, Cooldown = 5, Damage = 20, RequiresArmory = true, Color = C(255, 60, 60), Emoji = "🪤", Description = "Fake FREE CASH button. Whoever steps on it is stuck and has to close all the ads." },
	{ Id = "bass_drop", Name = "Bass Drop", Price = 40_000, Type = "Gadget", Module = "BassDrop", Range = 14, Cooldown = 3, Damage = 35, RequiresArmory = true, Color = C(150, 80, 255), Emoji = "🔊", Description = "A subwoofer you can bounce on. Then drop the bass.", Alt = "Drop the bass" },
	{ Id = "guard_goose", Name = "Guard Goose", Price = 90_000, Type = "Pet", Module = "GuardGoose", Range = 45, Cooldown = 12, Damage = 8, RequiresArmory = true, Color = C(255, 150, 40), Emoji = "🦢", Description = "Let the goose loose. It chases people and bites their butt.", Alt = "Stand guard" },
	{ Id = "confetti_cannon", Name = "Confetti Cannon", Price = 200_000, Type = "Shotgun", Module = "ConfettiCannon", Range = 32, Cooldown = 1.5, Damage = 12, RequiresArmory = true, Color = C(255, 200, 40), Emoji = "🎉", Description = "Party shotgun. Blows people away, and you too when you jump.", Alt = "Party jump" },
	{ Id = "bubble_blaster", Name = "Bubblegum Blaster", Price = 350_000, Type = "Trick", Module = "BubbleBlaster", Range = 85, Cooldown = 5, Damage = 10, RequiresArmory = true, Color = C(255, 120, 200), Emoji = "🍬", Description = "Traps people in a floating bubble. One hit pops it.", Alt = "Bubble ride" },
	{ Id = "buffer_ray", Name = "Buffering Ray", Price = 600_000, Type = "Freeze", Module = "BufferRay", Range = 80, Cooldown = 5, Damage = 15, RequiresArmory = true, Color = C(120, 230, 255), Emoji = "⏳", Description = "Gives people terrible lag. They keep jumping back.", Alt = "Rewind yourself 3s" },
	{ Id = "dance_challenge", Name = "Dance Challenge", Price = 900_000, Type = "Throw", Module = "DanceChallenge", Range = 70, Cooldown = 20, Damage = 10, RequiresArmory = true, Color = C(255, 80, 220), Emoji = "🪩", Description = "Disco ball grenade. Everybody has to dance, thieves drop their loot." },
	{ Id = "chicken_filter", Name = "Chicken Filter", Price = 1_500_000, Type = "Trick", Module = "ChickenFilter", Range = 60, Cooldown = 9, Damage = 10, RequiresArmory = true, Color = C(255, 240, 120), Emoji = "🐔", Description = "Say cheese! The photo turns people into chickens.", Alt = "Be a traffic cone" },
	{ Id = "clout_vacuum", Name = "Clout Vacuum", Price = 2_500_000, Type = "Physics", Module = "CloutVacuum", Range = 26, Cooldown = 1, Damage = 45, RequiresArmory = true, Color = C(255, 150, 40), Emoji = "🌪️", Description = "Sucks in barrels, junk and rockets. Let go to shoot them back.", Alt = "Drop it" },
	{ Id = "duet_swap", Name = "Duet Swap", Price = 6_000_000, Type = "Trick", Module = "DuetSwap", Range = 110, Cooldown = 12, Damage = 10, RequiresArmory = true, Color = C(60, 230, 200), Emoji = "🔄", Description = "Hit somebody and you swap places.", Alt = "Hologram" },
	{ Id = "drama_rocket", Name = "Drama Launcher", Price = 12_000_000, Type = "Rocket", Module = "DramaLauncher", Range = 260, Cooldown = 5, Damage = 90, RequiresArmory = true, Color = C(200, 40, 60), Emoji = "🚀", Description = "A rocket that flies where you look. Ride the blast yourself.", Alt = "Blow it up now" },
	{ Id = "piano_drop", Name = "Piano Delivery", Price = 30_000_000, Type = "Strike", Module = "PianoDrop", Range = 120, Cooldown = 14, Damage = 70, RequiresArmory = true, Color = C(255, 90, 60), Emoji = "🎹", Description = "Order a piano from the sky. Flattens everyone who is not under a roof." },
	{ Id = "cancel_cannon", Name = "Cancel Cannon", Price = 200_000_000, Type = "Beam", Module = "CancelCannon", Range = 200, Cooldown = 8, Damage = 100, RequiresArmory = true, RequiresRebirths = 1, Color = C(190, 40, 255), Emoji = "🚫", Description = "Hold to charge, let go to CANCEL everyone in a line. They become deleted users." },
	{ Id = "ban_hammer", Name = "Ban Hammer", Price = 0, Type = "Melee", Module = "BanHammer", Range = 10, Cooldown = 0.6, Damage = 50, Radius = 8, RequiresArmory = false, GamePass = "BanHammer", Color = C(200, 25, 25), Emoji = "🔨", Description = "Smash everyone around you.", Alt = "Leap slam" },
}
-- Bronie wywalone 2026-12-24: kto je kupił, dostaje zwrot (DataService.reconcile)
Config.RetiredWeapons = { ring_blaster = 4_000, viral_bomb = 30_000, comment_spammer = 75_000, paparazzi_lens = 1_500_000, beef_megaphone = 4_000_000, bot_swarm = 40_000_000 }
-- Hejterzy-manekiny do bicia (DummyService)
Config.Dummies = {
	PerZone = { hub = 6 }, -- reszta wysp: Default
	Default = 3,
	Health = 100,
	RespawnSeconds = 7,
	LaunchSpeed = 45, -- mocniejsze trafienie od razu wyrzuca manekina
	RewardSeconds = 1, -- nagroda = tyle sekund dochodu gracza
	RewardMin = 20,
	RewardCooldown = 4, -- najwyżej jedna nagroda na tyle sekund na gracza
}
Config.Weapons = {}
for _, w in Config.WeaponList do
	Config.Weapons[w.Id] = w
end

----------------------------------------------------------------------
-- Monetyzacja
-- Wpisz prawdziwe ID po utworzeniu gamepassów / produktów na create.roblox.com.
-- Gdy Id = 0 i gra działa w Studio, zakup jest symulowany (do testów).
----------------------------------------------------------------------
-- PaidRandom = losowanie za Robux: skrzynki, szczęście albo kasa, za którą losuje się skrzynki.
-- Gracze, którym Roblox tego zabrania, nie mogą tego kupić ani tego nie widzą (PaidPolicyService).
Config.GamePasses = {
	VIP = { Id = 0, PaidRandom = true, Name = "VIP", Price = 299, Description = "x1.5 income, 25% faster crate opening at your base, +2 loot slots in the Viral Run" },
	DoubleCash = { Id = 0, PaidRandom = true, Name = "x2 Cash", Price = 399, Description = "Double all income forever" },
	ExtraSlots = { Id = 0, Name = "+5 Slots", Price = 199, Description = "5 more influencer slots" },
	AutoCollect = { Id = 0, Name = "Auto Collect", Price = 149, Description = "Cash goes straight to your wallet" },
	Luck = { Id = 0, PaidRandom = true, Name = "x2 Luck", Price = 499, Description = "Doubles your luck forever: rarer influencers in every crate" },
	RocketCar = { Id = 0, Name = "Viral Rocket Car", Price = 349, Description = "Fastest car in the game" },
	BanHammer = { Id = 0, Name = "Ban Hammer", Price = 249, Description = "Area knockback weapon" },
	TowerSpeed = { Id = 0, Name = "Tower Turbo", Price = 149, Description = "5x and 10x speed in the Fame Tower, forever" },
}

Config.Products = {
	ViralCrate = { Id = 0, PaidRandom = true, Name = "Viral Crate", Price = 99, Kind = "Crate", Crate = "viral" },
	TurboCrate = { Id = 0, PaidRandom = true, Name = "Turbo Crate", Price = 399, Kind = "Crate", Crate = "turbo", Description = "Opens instantly! Only Godly or Secret, always with a mutation." },
	TurboOpCrate = { Id = 0, PaidRandom = true, Name = "TURBO OP Crate", Price = 999, Kind = "Crate", Crate = "turbo_op", Description = "Opens instantly! 100% Secret, always with a mutation." },
	CashSmall = { Id = 0, PaidRandom = true, Name = "Cash Pack S", Price = 49, Kind = "CashScaled", Seconds = 600, Min = 5_000 }, -- = 10 min dochodu (min 5000)
	CashLarge = { Id = 0, PaidRandom = true, Name = "Cash Pack L", Price = 249, Kind = "CashScaled", Seconds = 3600, Min = 50_000 }, -- = 1h dochodu (min 50000)
	Shield = { Id = 0, Name = "Base Shield 15 min", Price = 29, Kind = "Shield", Seconds = 900 },
	SkipLock = { Id = 0, Name = "Skip Lock Cooldown", Price = 19, Kind = "SkipLock" },
	ViralHour = { Id = 0, PaidRandom = true, Name = "Server Viral Hour (x2 for everyone)", Price = 199, Kind = "ServerBoost", Seconds = 600 },
	LuckPotion = { Id = 0, PaidRandom = true, Name = "x2 Luck Potion (15 min)", Price = 49, Kind = "LuckPotion", Seconds = 900 },
	ServerLuck = { Id = 0, PaidRandom = true, Name = "Server Lucky Hour (x2 luck for everyone)", Price = 149, Kind = "ServerLuck", Seconds = 600 },
	ServerBar = { Id = 0, PaidRandom = true, Name = "Fill the Server Luck Bar", Price = 199, Kind = "ServerBar", Description = "MEGA LUCK x5 for EVERYONE for 5 minutes, right now! The whole server sees your name." },
	-- Wieża Fame (TowerService). HideInStore = kupowane tylko w UI wieży, nie w sklepie.
	TowerContinue = { Id = 0, Name = "Fame Tower: Continue", Price = 29, Kind = "TowerContinue", HideInStore = true },
	-- Viral Run (ViralRunService): boost na kilka biegów, kupowany przy bramce / w okienku z ofertą
	ViralSpeed = { Id = 0, Name = "Viral Run: +12% Speed (3 runs)", Price = 39, Kind = "ViralBoost", Boost = "Speed", Runs = 3, HideInStore = true },
	-- Nitro for any car (NitroService), sold at the gas station on Neon Desert
	NitroBarrel = { Id = 0, Name = "Nitro Barrel (50 boosts)", Price = 49, Kind = "NitroFuel", Boosts = 50, HideInStore = true },
	-- Battle Pass (BattlePassService): premium na bieżący sezon (dlatego produkt, nie gamepass) i przeskakiwanie poziomów
	BattlePass = { Id = 0, PaidRandom = true, Name = "Battle Pass Premium", Price = 499, Kind = "BattlePass", HideInStore = true },
	BattlePassLevel = { Id = 0, PaidRandom = true, Name = "Battle Pass: +1 Level", Price = 49, Kind = "BattlePassLevels", Levels = 1, HideInStore = true },
	BattlePassLevels = { Id = 0, PaidRandom = true, Name = "Battle Pass: +10 Levels", Price = 399, Kind = "BattlePassLevels", Levels = 10, HideInStore = true },
	TowerBoost = { Id = 0, Name = "Fame Tower: Power Boost (3 runs)", Price = 49, Kind = "TowerBoost", Runs = 3, HideInStore = true },
}

Config.PassIncomeMult = { VIP = 1.5, DoubleCash = 2 }

----------------------------------------------------------------------
-- Szczęście (LuckService). Gracz zaczyna z x1. Źródła mnożą się:
--   (1 + ulepszenie bazy "Lucky Clover") * gamepass Luck * mikstura (produkt) * event serwera (Lucky Hour / produkt)
-- Suma ograniczona do Max. Luck mnoży wagi rzadkości od FromOrder (Epic) w górę -> te same liczby
-- liczy serwer (losowanie) i klient (szanse w sklepie, "1 in N" w otwieraniu).
----------------------------------------------------------------------
Config.Luck = {
	Max = 10,
	FromOrder = 4, -- Epic i rzadsze
	PassMult = 2,
	PotionMult = 2,
	EventMult = 2,
	EventSeconds = 180, -- darmowy event "Lucky Hour" w rotacji EventService
}

-- Pasek serwera (CrateEventService): każda otwarta skrzynka dokłada 1 / (CratesPerPlayer * liczba graczy).
-- Pełny = mega szczęście dla wszystkich; produkt ServerBar ładuje go od razu. W trakcie mega szczęścia pasek stoi.
Config.ServerBar = {
	CratesPerPlayer = 60,
	LuckMult = 5, -- mnoży się z resztą szczęścia, suma i tak ograniczona do Config.Luck.Max
	Seconds = 300,
	Burst = 10, -- limit na gracza: tyle skrzynek naraz liczy się do paska...
	RefillSeconds = 3, -- ...potem jedna na tyle sekund (spam tanimi skrzynkami nie nabije paska)
}
-- Zatrzymanie serwera po dropie Secret z skrzynki (CrateEventService + UI/ServerMoments), w sekundach
Config.SecretMoment = { Seconds = 7, MegaSeconds = 4.5, Gap = 2, MaxQueue = 4 }
Config.LuckPassMult = Config.Luck.PassMult -- stara nazwa (zgodność)

-- mnożnik wagi rzadkości o danym Order przy danym szczęściu
function Config.LuckWeightMult(order: number, luck: number?): number
	local l = tonumber(luck) or 1
	if l ~= l or l <= 1 then
		return 1
	end
	if order >= Config.Luck.FromOrder then
		return math.min(l, Config.Luck.Max)
	end
	return 1
end

-- "x1.75" / "x2" / "x10"
function Config.FormatLuck(luck: number?): string
	local l = tonumber(luck) or 1
	local txt = string.format("%.2f", l):gsub("0+$", ""):gsub("%.$", "")
	return "x" .. txt
end

----------------------------------------------------------------------
-- Nagrody: daily (streak), za czas gry, samouczek (RewardService)
-- Cash: Seconds = ile sekund dochodu gracza, Min = minimalna kwota.
-- Daily: dzień liczony w UTC. Opuszczony dzień cofa streak o 1 (nie zeruje).
-- Playtime: liczony per dzień (UTC), postęp nie przepada przy wyjściu z gry.
----------------------------------------------------------------------
Config.Rewards = {
	-- 7-dniowy cykl; każdy kolejny cykl mnoży nagrody gotówkowe przez (1 + CycleCashBonus * cykl)
	Daily = {
		{ Kind = "Cash", Seconds = 300, Min = 500 },
		{ Kind = "Cash", Seconds = 600, Min = 1_500 },
		{ Kind = "Crate", CrateId = "silver" },
		{ Kind = "Cash", Seconds = 1200, Min = 5_000 },
		{ Kind = "Crate", CrateId = "gold" },
		{ Kind = "Cash", Seconds = 1800, Min = 15_000 },
		{ Kind = "Crate", CrateId = "neon" },
	},
	CycleCashBonus = 0.25,
	Playtime = {
		{ Minutes = 5, Kind = "Cash", Seconds = 180, Min = 300 },
		{ Minutes = 10, Kind = "Crate", CrateId = "basic" },
		{ Minutes = 20, Kind = "Cash", Seconds = 600, Min = 2_000 },
		{ Minutes = 30, Kind = "Crate", CrateId = "silver" },
		{ Minutes = 45, Kind = "Cash", Seconds = 1200, Min = 8_000 },
		{ Minutes = 60, Kind = "Crate", CrateId = "gold" },
	},
	-- Gdy klient nie zgłosi UI nagród (RewardsUIReady) w tym czasie, serwer odbiera nagrody sam i pokazuje toast.
	AutoClaimGraceSeconds = 15,
	-- Samouczek: kroki po kolei, Reward = nagroda za krok. Gracze z TotalEarned >= VeteranEarned pomijają samouczek.
	-- Budynek w kroku musi być w ofercie na starcie (BasePlan.Offered), inaczej nie ma do czego wejść (tests/tutorial_test).
	-- Kończy się po pierwszej budowli (Wiktor, 2026-12-27): potem gracz gra sam.
	-- Zmiana kolejności lub liczby kroków: RewardService.OLD_STEPS (zapis trzyma numer kroku).
	Tutorial = {
		{ Id = "pickup_crate", Text = "Walk into a free crate to pick it up!", Reward = { Kind = "Cash", Amount = 50 } },
		{ Id = "deliver_crate", Text = "Carry it to the drop-off at your base!", Reward = { Kind = "Cash", Amount = 50 } },
		{ Id = "open_base_crate", Text = "Press [E] on your glowing pad to open the crate!", Reward = { Kind = "Cash", Amount = 75 } },
		{ Id = "collect_cash", Text = "Collect your first cash on the green pad!", Reward = { Kind = "Cash", Amount = 100 } },
		{ Id = "claim_rewards", Text = "Open Missions and claim your rewards!", Reward = { Kind = "Cash", Amount = 300 } },
		{ Id = "buy_studio", Text = "Step into the Studio circle!", Reward = { Kind = "Crate", CrateId = "silver" } },
	},
	VeteranEarned = 20_000,
}

----------------------------------------------------------------------
-- Levele, XP i tytuły (LevelService)
-- XP do następnego levelu: floor(Base + Mult * level^Exp). Lv10 ~1h gry, Lv30 ~kilkanaście h.
-- Gracz ma atrybut "Level" (i "Title") - mapa może po nim blokować wyspy/biomy.
----------------------------------------------------------------------
Config.Levels = {
	MaxLevel = 100,
	Curve = { Base = 35, Mult = 15, Exp = 1.5 },
	XP = { -- player-facing name: FAME (save field data.XP kept for compatibility)
		OnlinePer10s = 1, -- za samo granie
		NewInfluencerByRarity = { Common = 5, Uncommon = 10, Rare = 20, Epic = 40, Legendary = 80, Mythic = 160, Godly = 320, Secret = 640 },
		BuildingPerLog = 10, -- budynek: 10 * log10(cena)^2 (Room 1 = 47, ulepszenia bazy dostają XP z ceny ulepszenia)
		Steal = 50,
		Kill = 25, -- za przewrócenie/wyeliminowanie innego gracza (max 1 na ofiarę na minutę)
		DailyClaim = 100,
		PlaytimeClaim = 25,
		TutorialStep = 20,
	},
	-- Nagroda za level: kasa = max(Min, dochód/s * Seconds); co CrateEvery leveli darmowa skrzynka wg poziomu.
	LevelUpCash = { Seconds = 60, Min = 200 },
	CrateEvery = 5,
	CrateByLevel = { { 1, "basic" }, { 10, "silver" }, { 20, "gold" }, { 35, "neon" }, { 50, "diamond" }, { 75, "galaxy" } },
	-- Tytuły: od jakiego levelu (rosnąco). AnnounceFrom = od tego levelu ogłoszenie na cały serwer.
	Titles = {
		{ Level = 1, Name = "Nobody", Color = C(180, 180, 180) },
		{ Level = 3, Name = "Lurker", Color = C(200, 200, 200) },
		{ Level = 5, Name = "Newbie Streamer", Color = C(120, 220, 120) },
		{ Level = 10, Name = "Micro Influencer", Color = C(90, 220, 90) },
		{ Level = 15, Name = "Rising Creator", Color = C(70, 170, 255) },
		{ Level = 20, Name = "Trending", Color = C(70, 150, 255) },
		{ Level = 30, Name = "Viral", Color = C(180, 80, 255) },
		{ Level = 40, Name = "Verified", Color = C(80, 200, 255) },
		{ Level = 50, Name = "Celebrity", Color = C(255, 180, 30) },
		{ Level = 65, Name = "Megastar", Color = C(255, 120, 30) },
		{ Level = 80, Name = "Living Legend", Color = C(255, 60, 90) },
		{ Level = 100, Name = "The Algorithm", Color = C(255, 255, 120) },
	},
	AnnounceFrom = 20,
}

----------------------------------------------------------------------
-- Aura farming (AuraFarmService + AuraFarm.client): stań w miejscu -> cząsteczki wokół gracza
-- i pasywny Fame (postęp levelu, LevelService.AddXP). Im wyższy level, tym więcej Fame na tick.
-- Fame na tick = (Base + PerLevel * level) * mnożnik; mnożnik rośnie z 1 do RampMax przez RampSeconds
-- stania. Po TiredAfter s ciągłego farmienia mnożnik spada do TiredMult (anty-AFK na całą noc),
-- wystarczy się ruszyć i stanąć znowu.
----------------------------------------------------------------------
Config.AuraFarm = {
	StillSeconds = 3, -- tyle trzeba stać, żeby zacząć farmić
	Tolerance = 0.6, -- studs: ruch mniejszy niż tyle (na próbkę 0.25 s) = stoisz
	Tick = 2, -- s między wypłatami Fame
	Base = 1,
	PerLevel = 0.08, -- Lv 1 ~1, Lv 25 ~3, Lv 50 ~5, Lv 99 ~9 Fame/tick (przed mnożnikiem)
	RampSeconds = 45,
	RampMax = 2,
	TiredAfter = 15 * 60,
	TiredMult = 0.5,
}

----------------------------------------------------------------------
-- Rebirth (RebirthService): gracz się unosi, ładuje i wybucha na cały serwer. Fame leci do zera,
-- ale od pierwszego rebirtha wszystko, co otwiera Fame (wyspy, etapy Viral Run), zostaje otwarte na zawsze.
-- Stałe bonusy za każdy rebirth rosną do BonusCap rebirthów (dochód: Config.Game.RebirthMultiplierStep, bez limitu).
----------------------------------------------------------------------
Config.Rebirth = {
	ChargeSeconds = 4, -- unoszenie i ładowanie; płaci się i resetuje dopiero w chwili wybuchu
	FallSeconds = 1, -- opadanie po wybuchu
	RiseHeight = 16,
	BonusCap = 10,
	RunSpeed = 2, -- + do prędkości na Viral Run (tyle daje 5 leveli Fame); 10 rebirthów = Lv 1 biegnie jak Lv 50
	AuraFarm = 0.25, -- +25% Fame z aura farmingu
	AuraSize = 0.1, -- +10% do szczytowej (Lv 100) wielkości aury; na Lv 1 każdy zaczyna od małej
}

-- { RunSpeed = +studs/s, AuraFarm = mnożnik, AuraSize = mnożnik }
function Config.RebirthBonus(rebirths: number?): { RunSpeed: number, AuraFarm: number, AuraSize: number }
	local R = Config.Rebirth
	local n = math.clamp(math.floor(tonumber(rebirths) or 0), 0, R.BonusCap)
	return { RunSpeed = R.RunSpeed * n, AuraFarm = 1 + R.AuraFarm * n, AuraSize = 1 + R.AuraSize * n }
end

-- Czy gracz przejdzie przez bramkę Fame. Wszystkie blokady na level mają pytać tutaj.
function Config.FameUnlocked(level: number, rebirths: number?, need: number): boolean
	return (tonumber(rebirths) or 0) >= 1 or level >= need
end

-- To samo z atrybutów gracza (Level, Rebirths z LevelService). Brak "Level" = system jeszcze nie działa = otwarte.
function Config.PlayerFameUnlocked(player: Player, need: number): boolean
	local level = player:GetAttribute("Level")
	return type(level) ~= "number" or Config.FameUnlocked(level, player:GetAttribute("Rebirths") :: any, need)
end

----------------------------------------------------------------------
-- Orszak (Shared/Retinue + Retinue.client): najlepsi influencerzy gracza biegają za nim po mapie, żeby
-- wszyscy widzieli, co ma. Tylko wygląd: oryginały stoją w bazie i zarabiają. Modele powstają wyłącznie
-- u klienta (serwer wysyła jeden atrybut na gracza).
-- WYŁĄCZNIK: Enabled = false i orszaku nie ma wcale.
----------------------------------------------------------------------
Config.Retinue = {
	Enabled = true,
	Count = 3, -- ilu najlepszych (formacja w Shared/Retinue ma 3 miejsca)
	Scale = 0.62, -- wielkość względem influencera na scenie w bazie
	-- limity na jednym ekranie wg Settings "Effects" (Off = brak orszaków). Figures = ile postaci naraz
	-- (swoje zawsze pierwsze, potem najbliżsi gracze), Distance = studs od kamery
	Full = { Figures = 18, Distance = 130 },
	Low = { Figures = 6, Distance = 60 },
}

----------------------------------------------------------------------
-- Przycisk BASE (HomeService): teleport do własnej bazy, gdy gracz się zgubi.
-- CastSeconds = tyle co respawn, żeby przycisk nie był szybszy niż reset postaci (gonienie złodzieja).
----------------------------------------------------------------------
Config.HomeTeleport = {
	CastSeconds = 5, -- tyle trzeba stać bez ruchu
	MoveTolerance = 4, -- studs: większy ruch przerywa
	Cooldown = 15,
}

----------------------------------------------------------------------
-- Viral Run (ViralRunService + ViralRunPlan + ViralRun.client): osobna wyspa z trasą 10 etapów.
-- Przy bramce płacisz za wejście -> po HeadStart sekundach rusza fala hejterów. Fala zatrzymuje się na
-- strefie SAFE na końcu etapu. Tam wybierasz: portal EXIT (cały łup leci prosto do bazy) albo następny
-- etap (lepszy łup, ale jak hejterzy cię złapią, tracisz łup z tego biegu i wracasz na start).
-- Prędkość na trasie = SpeedBase + SpeedPerLevel * level + SpeedFromBase * bonus prędkości z bazy
-- (nigdy mniej niż zwykły chód gracza). Level etapu = Fame level potrzebny, żeby wejść dalej.
-- WaveSpeed (studs/s) = prędkość fali; fala biegnie min. KeepUp * prędkość gracza, żeby wysoki level
-- pomagał, ale nie robił z końca spaceru. Trudność rośnie po kolei: etap 1 wybacza masę błędów, etap 10
-- najwyżej jeden:
-- tests/viral_run_test.luau liczy ten zapas, odpal go po zmianie liczb.
-- Crates = wagi skrzynek na etapie, Rarities = wagi rzadkości influencera na etapie.
-- Układ przeszkód jest w src/shared/ViralRunPlan.luau.
----------------------------------------------------------------------
Config.ViralRun = {
	SpeedBase = 22,
	SpeedPerLevel = 0.4, -- Lv 1 ~22, Lv 25 ~32, Lv 50 ~42, Lv 100 ~62
	SpeedFromBase = 0.5,
	SpeedMax = 72,
	MudMult = 0.55, -- kałuże "cringe"
	BoostMult = 1.45, -- żółte pola boost
	BoostSeconds = 1.1,
	RagdollSeconds = 2.6,
	LootRespawn = 30, -- s: łup na etapie wraca (wspólny dla serwera)
	LootRespawnLast = 60, -- s: na ostatnim etapie
	StunSeconds = 0.8, -- po trafieniu przeszkodą: odrzut i chwila zwolnienia
	HitSafeSeconds = 1.7, -- tyle po trafieniu nic nie trafi drugi raz
	Slots = 4, -- ile rzeczy naraz można zabrać na jeden bieg
	-- Opłata za wejście = max(FeePerLevel * Fame level, FeeIncomeSeconds * dochód/s), zaokrąglona, najwyżej FeeMax
	FeePerLevel = 1_000, -- Lv 1 = $1k, Lv 10 = $10k, Lv 50 = $50k
	FeeIncomeSeconds = 45,
	FeeMax = 2_000_000, -- ok. 10% wartości pełnego łupu z ostatniego etapu; bez tego bogaci płaciliby miliardy
	-- Boost za Robux (Config.Products, Kind = "ViralBoost"), zużywany po jednym na bieg
	BoostSpeed = 0.12, -- +12% prędkości
	VipSlots = 2, -- gamepass VIP: +2 miejsca na łup w każdym biegu, na stałe (liczba jest też w opisie VIP-a i w Offers)
	-- Okienko z ofertą: przy bramce albo po udanym biegu, nigdy w trakcie biegu ani zaraz po złapaniu
	Offer = { EveryRuns = 3, MinSeconds = 240, Products = { "ViralSpeed", "ViralCrate" } },
	FamePerStage = 12, -- Fame za przejście etapu N = FamePerStage * N
	FirstClearFame = 40, -- jednorazowo za pierwszy raz: + FirstClearFame * N
	FinishFame = 400, -- za dobiegnięcie do końca etapu 10
	HubPortal = Vector3.new(-42, 0.5, 50), -- obok spawnu, przy Crate Market
	Stages = {
		{ Name = "Comment Section", Tip = "Dodge the hate comments rolling at you!", Level = 1, WaveSpeed = 11, KeepUp = 0.42, HeadStart = 4, Color = C(90, 200, 255),
			Crates = { basic = 65, silver = 35 }, Rarities = { Common = 45, Uncommon = 55 } },
		{ Name = "Cringe Canal", Tip = "Jump the glitch pool on the platforms!", Level = 3, WaveSpeed = 13, KeepUp = 0.48, HeadStart = 3.7, Color = C(120, 230, 110),
			Crates = { basic = 40, silver = 60 }, Rarities = { Uncommon = 80, Rare = 20 } },
		{ Name = "Clickbait Alley", Tip = "Shaking doors are CLICKBAIT. Take a calm one!", Level = 6, WaveSpeed = 15, KeepUp = 0.53, HeadStart = 3.4, Color = C(255, 215, 60),
			Crates = { silver = 85, gold = 15 }, Rarities = { Uncommon = 45, Rare = 55 } },
		{ Name = "Drama Street", Tip = "The floor pushes you around. Find the good lane!", Level = 10, WaveSpeed = 17, KeepUp = 0.58, HeadStart = 3.1, Color = C(255, 140, 60),
			Crates = { silver = 65, gold = 35 }, Rarities = { Uncommon = 30, Rare = 70 } },
		{ Name = "Ratio Road", Tip = "JUMP over the spinning bars!", Level = 15, WaveSpeed = 19.5, KeepUp = 0.62, HeadStart = 2.9, Color = C(255, 90, 120),
			Crates = { gold = 75, neon = 25 }, Rarities = { Rare = 85, Epic = 15 } },
		{ Name = "Cancel Canyon", Tip = "When a DISLIKE shakes, it is about to slam!", Level = 20, WaveSpeed = 22, KeepUp = 0.66, HeadStart = 2.7, Color = C(255, 60, 60),
			Crates = { gold = 35, neon = 50, brainrot = 15 }, Rarities = { Rare = 45, Epic = 55 } },
		{ Name = "Shadowban Tunnel", Tip = "Wait for the COPYRIGHT lasers to switch off!", Level = 27, WaveSpeed = 25.5, KeepUp = 0.7, HeadStart = 2.5, Color = C(150, 90, 255),
			Crates = { neon = 30, brainrot = 50, bedrock = 20 }, Rarities = { Epic = 92, Legendary = 8 } },
		{ Name = "Clout Highway", Tip = "Hammers, balls and belts. Keep moving!", Level = 35, WaveSpeed = 29.5, KeepUp = 0.73, HeadStart = 2.3, Color = C(60, 140, 255),
			Crates = { brainrot = 35, bedrock = 45, diamond = 20 }, Rarities = { Epic = 55, Legendary = 45 } },
		{ Name = "Main Character Mile", Tip = "Everything at once, main character!", Level = 43, WaveSpeed = 33, KeepUp = 0.76, HeadStart = 2.1, Color = C(255, 90, 220),
			Crates = { bedrock = 40, diamond = 45, galaxy = 15 }, Rarities = { Legendary = 92, Mythic = 8 } },
		{ Name = "The Algorithm", Tip = "Beat the algorithm. No mercy!", Level = 50, WaveSpeed = 36.5, KeepUp = 0.79, HeadStart = 2, Color = C(0, 255, 200),
			Crates = { diamond = 40, galaxy = 40, influencer = 17, void = 3 }, Rarities = { Legendary = 50, Mythic = 46, Godly = 4 } },
	},
}

----------------------------------------------------------------------
-- Wyspa VIP "Billionaire Bay" i latający jacht S.S. Clout (VipFerryService, Shared/VipFerryPlan).
-- Na wyspę nie ma mostu: bilet kupuje się za kasę z gry na przystani na północy huba, powrót gratis.
-- Bilet = lot + jeden przejazd złotą windą w hotelu Meow Palace (Config.VipHotel). Co jest w skrzynkach
-- za złoto, losuje klasa VIP gracza (Tiers), więc każdy dostaje łup o stopień lepszy niż na najlepszej
-- wyspie, na którą i tak może wejść za darmo.
-- Bilet = max(Fare klasy, FareIncomeSeconds * dochód/s), najwyżej FareMaxMult * Fare. Fare to ok. 10% ceny sklepowej 3 skrzynek.
-- Po zmianie puli albo cen odpal `lune run tests/vip_ferry_test` i `lune run tests/vip_hotel_test`.
----------------------------------------------------------------------
Config.VipFerry = {
	Times = { HubDock = 40, Fly = 18, IslandDock = 50 }, -- s: postój w hubie, lot w jedną stronę, postój na wyspie
	FareIncomeSeconds = 120,
	FareMaxMult = 5, -- 5 x Fare to nadal mniej niż warte są skrzynki z dobrego przejazdu
	-- Level = Fame, Rebirths = minimum rebirthów, Jackpot = co daje korona Lorda Meowswortha (ostatnie piętro)
	Tiers = {
		{ Name = "Bronze VIP", Level = 0, Fare = 6_000, Jackpot = "neon", Crates = { silver = 35, gold = 45, neon = 20 } },
		{ Name = "Silver VIP", Level = 10, Fare = 100_000, Jackpot = "diamond", Crates = { neon = 25, brainrot = 35, bedrock = 25, diamond = 15 } },
		{ Name = "Gold VIP", Level = 20, Fare = 550_000, Jackpot = "galaxy", Crates = { bedrock = 20, diamond = 45, galaxy = 35 } },
		{ Name = "Diamond VIP", Level = 35, Fare = 5_000_000, Jackpot = "void", Crates = { galaxy = 35, influencer = 40, void = 25 } },
		{ Name = "Billionaire", Level = 50, Fare = 12_000_000, Jackpot = "vip", Crates = { influencer = 25, void = 50, vip = 25 } },
		{ Name = "Reborn Billionaire", Level = 50, Rebirths = 1, Fare = 25_000_000, Jackpot = "celebrity", Crates = { void = 45, vip = 40, celebrity = 15 } },
	},
}

----------------------------------------------------------------------
-- Złota winda w hotelu Meow Palace na wyspie VIP (VipHotelService, Shared/HotelPlan, UI/VipHotel).
-- Winda jedzie w górę. Na każdym piętrze drzwi otwierają się na Open sekund: wbiegasz, zbierasz złoto, omijasz
-- pułapki i MUSISZ wrócić, zanim się zamkną. Między piętrami tył windy otwiera się na zjeżdżalnię: zjeżdżasz =
-- złoto zamienia się na skrzynki i leci do bazy. Kto zostanie za drzwiami, traci połowę złota.
-- Piętra, ich kolejność i niespodzianki (Mods) są losowe w każdym przejeździe.
-- Po zmianie liczb odpal `lune run tests/vip_hotel_test` (sprawdza, czy każde piętro da się przejść).
----------------------------------------------------------------------
Config.VipHotel = {
	Danger = { 1, 1, 2, 2, 3, 0 }, -- trudność kolejnych pięter (0 = penthouse kota)
	Multiplier = { 1, 1, 2, 2, 3, 3 }, -- ile razy więcej złota na danym piętrze
	Gold = { Coin = 1, Bar = 2, Gem = 5 },
	Prizes = { 10, 40, 80, 140 }, -- tyle złota = 1, 2, 3, 4 skrzynki (z Config.VipFerry.Tiers); korona = Jackpot
	ModChance = 0.35,
	SpeedPerFloor = 0.06, -- pułapki szybsze o tyle na każdym piętrze
	Boarding = 9, -- s od wejścia pierwszej osoby do odjazdu
	BoardingAll = 3, -- s, gdy w windzie są już wszyscy z biletem
	Ride = 6.5, -- s jazdy między piętrami
	HatchFrom = 1.2, HatchTo = 5, -- s jazdy, w których zjeżdżalnia jest otwarta
	Open = 12, -- s otwartych drzwi
	WalkSpeed = 24, JumpPower = 50, -- w windzie każdy ma tyle samo
	HitGold = 2, -- strata złota za wpadkę (razy mnożnik piętra)
	HitSafe = 1.6, -- s bez kolejnej wpadki
	HitSlow = 0.9, -- s spowolnienia po wpadce
	LeftKeep = 0.5, -- tyle złota zostaje komuś, kto nie zdążył wrócić
	SlideSeconds = 6,
	FamePerFloor = 25,
}

----------------------------------------------------------------------
-- Domain Clash (DomainClashService + DomainClash.client): Q / przycisk DOMAIN rozwija kopułę aury
-- (kolor tytułu, promień rośnie z levelem). Dwie otwarte domeny, które się stykają = automatyczny
-- clash; można też wyzwać gracza w swojej domenie (musi zaakceptować). Clash = przeciąganie liny
-- na tapanie; siła tapnięcia rośnie lekko z levelem. Przegrany nic nie traci (dzieci).
----------------------------------------------------------------------
Config.DomainClash = {
	RadiusBase = 12, -- promień domeny (studs) = RadiusBase + RadiusPerLevel * level
	RadiusPerLevel = 0.23, -- Lv 1 ~12, Lv 50 ~24, Lv 100 ~35
	OpenSeconds = 25, -- jak długo domena jest otwarta bez clasha
	Cooldown = 15, -- po zamknięciu domeny bez clasha
	ClashCooldown = 30, -- po clashu (dla obu)
	ClashSeconds = 10, -- długość clasha
	IntroSeconds = 1.5, -- odliczanie przed tapaniem
	TapsPerSecondCap = 12, -- więcej tapnięć serwer nie liczy (autoclicker)
	PushPerTap = 0.035, -- przesunięcie paska (-1..1) za jedno tapnięcie przy sile 1
	PowerPerLevel = 0.006, -- siła = 1 + PowerPerLevel * level (Lv 100 = 1.6x)
	ChallengeRangeBonus = 6, -- wyzwać można gracza w promieniu domeny + tyle
	ChallengeExpire = 12, -- s na akceptację
	ChallengeCooldown = 20, -- s zanim znów wyzwiesz tego samego gracza
	PairRewardCooldown = 300, -- ta sama para dostaje nagrody max raz na tyle s (anty-farm na altach)
	Reward = {
		WinFameBase = 30,
		WinFamePerOppLevel = 1, -- + level przeciwnika
		WinFameMax = 150,
		WinCashSeconds = 45, -- kasa = max(WinCashMin, dochód/s * WinCashSeconds)
		WinCashMin = 300,
		LoseFame = 10, -- pocieszenie, przegrany nic nie traci
		DrawFame = 15,
	},
}

function Config.DomainRadius(level: number): number
	local d = Config.DomainClash
	return d.RadiusBase + d.RadiusPerLevel * math.clamp(level, 1, Config.Levels.MaxLevel)
end

function Config.XPToNext(level: number): number
	local c = Config.Levels.Curve
	return math.floor(c.Base + c.Mult * level ^ c.Exp)
end

function Config.TitleFor(level: number): (string, Color3)
	local name, color = Config.Levels.Titles[1].Name, Config.Levels.Titles[1].Color
	for _, t in Config.Levels.Titles do
		if level >= t.Level then
			name, color = t.Name, t.Color
		end
	end
	return name, color
end

----------------------------------------------------------------------
-- Globalne rankingi (LeaderboardService): tablice Top N na placu spawnu, OrderedDataStore.
-- Stat = skąd brać wartość z danych gracza ("TotalEarned", "Rebirths", "Stats.Steals" ...).
-- Log = wartość zapisywana logarytmicznie (kasa może przekroczyć zakres int64).
-- Pos = środek tablicy (podstawa, Y = 0), Face = punkt, w który patrzy przód tablicy.
----------------------------------------------------------------------
-- Crown Clash (CrownService): crown event in the arena opposite the Crate Market. All times in seconds.
-- FirstDelay is half an EventService slot, so it never starts together with the 5-minute server events.
Config.CrownClash = {
	Interval = 600, -- from one start to the next
	FirstDelay = 150,
	Duration = 180,
	Warning = 30,
	Mult = 5, -- income of the wearer
	RunSpeed = 26, -- everybody in the arena during the event
	HolderSpeed = 24,
	TouchRadius = 5, -- between root parts
	StandRadius = 7, -- to grab it from the stand
	StealImmunity = 1.5, -- a fresh wearer can't be touched
	ReturnDelay = 2, -- back on the stand -> can be taken again
}

Config.Leaderboards = {
	TopN = 10,
	WriteEvery = 90, -- s: zapis statystyk graczy online do OrderedDataStore
	RefreshEvery = 120, -- s: odczyt Top N z OrderedDataStore
	LiveEvery = 10, -- s: odświeżenie tablic wartościami graczy online (bez DataStore)
	StorePrefix = "LB_v1_",
	Boards = {
		-- ring around the Crate Market in the hub centre (MapService MARKET_CENTER = 0,0,140; neon ellipse 80 x 88.6).
		-- Boards stand on the ring's diagonals and face outward (both sides show the table).
		{ Id = "Earned", Title = "💰 TOP EARNERS", Stat = "TotalEarned", Log = true, Prefix = "$", Color = Color3.fromRGB(90, 255, 140), Pos = Vector3.new(-56.6, 0.5, 77.4), Face = Vector3.new(-113.2, 0.5, 14.8) },
		{ Id = "Rebirths", Title = "♻️ MOST REBIRTHS", Stat = "Rebirths", Color = Color3.fromRGB(255, 200, 60), Pos = Vector3.new(56.6, 0.5, 77.4), Face = Vector3.new(113.2, 0.5, 14.8) },
		{ Id = "Steals", Title = "🦹 TOP THIEVES", Stat = "Stats.Steals", Color = Color3.fromRGB(255, 80, 110), Pos = Vector3.new(-56.6, 0.5, 202.6), Face = Vector3.new(-113.2, 0.5, 265.2) },
		{ Id = "Crates", Title = "📦 CRATES OPENED", Stat = "Stats.CratesOpened", Color = Color3.fromRGB(120, 200, 255), Pos = Vector3.new(56.6, 0.5, 202.6), Face = Vector3.new(113.2, 0.5, 265.2) },
		-- park south of the boulevard (the towers themselves stand in the players' bases)
		{ Id = "Tower", Title = "🗼 TOWER CLIMBERS", Stat = "Stats.TowerBest", Color = Color3.fromRGB(255, 120, 220), Pos = Vector3.new(-66, 0.5, -40), Face = Vector3.new(-66, 0.5, 0) },
	},
}

----------------------------------------------------------------------
-- Zaproszenia znajomych (InviteService + UI/Invite).
-- Nagroda tylko za ZWERYFIKOWANE zaproszenie: nowy gracz wchodzi z zaproszenia / linku
-- (GetJoinData().ReferredByPlayerId, LaunchData "ref=<id>" albo dołączenie do znajomego)
-- i gra PlayMinutes minut. Nie nagradzamy samego udostępniania na Insta/X/FB (Roblox nie pozwala
-- tego zweryfikować); link z zaproszenia można wrzucić gdziekolwiek, liczy się wejście nowego gracza.
-- Anty-alt: konto min. MinAccountAgeDays dni, gracz nowy w grze (FirstJoin <= NewPlayerWindow),
-- każdy znajomy raz na zawsze, max DailyCap nagradzanych zaproszeń na dobę, PerFriend do MaxPerFriendRewards.
-- Rewards: { Kind = "Crate", CrateId, Count? } | { Kind = "Cash", Amount }.
----------------------------------------------------------------------
Config.Invites = {
	PlayMinutes = 10, -- ile minut musi zagrać zaproszony, żeby zaliczyć
	ExpireDays = 7, -- zaproszony musi wbić te minuty w ciągu N dni od pierwszego wejścia
	MinAccountAgeDays = 3, -- świeże konta (alty) się nie liczą
	NewPlayerWindow = 15 * 60, -- zaproszony musi być nowy w grze (pierwsze wejście max N s temu)
	DailyCap = 5, -- max nagradzanych znajomych na 24 h
	MaxPerFriendRewards = 100, -- limit nagród za pojedynczych znajomych (kamienie milowe dalej działają)
	PerFriend = { { Kind = "Crate", CrateId = "squad" } },
	FirstInvite = { { Kind = "Crate", CrateId = "gold" } }, -- jednorazowo za pierwsze wysłane zaproszenie
	Welcome = { { Kind = "Crate", CrateId = "neon" } }, -- dla zaproszonego, jednorazowo
	Milestones = {
		{ Friends = 1, Rewards = { { Kind = "Crate", CrateId = "void" } } },
		{ Friends = 3, Rewards = { { Kind = "Crate", CrateId = "ultra_squad" } } },
		{ Friends = 5, Rewards = { { Kind = "Crate", CrateId = "ultra_squad", Count = 2 } } },
		{ Friends = 10, Rewards = { { Kind = "Crate", CrateId = "ultra_squad", Count = 3 } } },
		{ Friends = 25, Rewards = { { Kind = "Crate", CrateId = "ultra_squad", Count = 5 } } },
	},
}

----------------------------------------------------------------------
-- Kody do wpisania (CodeService). Klucz = kod WIELKIMI literami. Każdy kod raz na konto.
-- Rewards: { Kind = "Cash", Amount } | { Kind = "Crate", CrateId }. Expires = os.time() (UTC) albo nil.
-- Active = false wyłącza kod bez usuwania (gracze dostaną "expired").
----------------------------------------------------------------------
Config.Codes = {
	RELEASE = { Rewards = { { Kind = "Cash", Amount = 1_000 } } },
	FREECRATE = { Rewards = { { Kind = "Crate", CrateId = "silver" } } },
	STEALSTREAM = { Rewards = { { Kind = "Cash", Amount = 500 }, { Kind = "Crate", CrateId = "basic" } } },
}

----------------------------------------------------------------------
-- Licznik światowy (WorldCountService): ile sztuk danego influencera wypadło na wszystkich serwerach.
-- Liczą się tylko NOWE losowania (skrzynki, trade-up, dealer, nagrody), nie kradzieże i wymiany.
-- Przed premierą zmień Store na nową nazwę, wtedy licznik rusza od zera.
----------------------------------------------------------------------
Config.WorldCount = {
	Store = "WorldPulls_v1",
	MinOrder = 5, -- od Legendary w górę (Config.Rarities Order)
	FlushEvery = 3, -- s między zapisami (jeden influencer na zapis)
	RefreshEvery = 90, -- s między odczytami liczników z całego świata
	TellBelow = 100, -- numer do tej liczby gracz zobaczy zawsze, wyższy tylko przy pierwszej sztuce w Indeksie
}

----------------------------------------------------------------------
-- Eventy na żywo na WSZYSTKICH serwerach naraz (LiveEventService). Start: konsola dev, sekcja LIVE EVENTS,
-- albo wpis w Schedule: { Id = "crate_storm", StartAt = os.time w UTC }.
-- Steps: At = sekunda eventu, Do = akcja z LiveEventService.ACTIONS, Seconds = czas trwania boosta,
-- Every = powtarzaj co tyle sekund do końca eventu.
----------------------------------------------------------------------
Config.LiveEvents = {
	Lead = 0, -- s odliczania po kliknięciu w konsoli (0 = od razu; odliczanie dla graczy robi Schedule)
	ScheduleLead = 15 * 60, -- s odliczania przed eventem z Schedule
	Schedule = {} :: { { Id: string, StartAt: number } },
	-- Codzienny event (Shared/DailyShow): każdy dzień tygodnia ma swój, co Every sekund od północy UTC, na wszystkich
	-- serwerach naraz. Jutrzejszy widać w oknie Rewards tylko jako zagadkę (Hint). Najmocniejsze (luck x5) są w weekend.
	Daily = {
		Enabled = true,
		Every = 3 * 3600, -- musi dzielić dobę bez reszty
		Lead = 5 * 60, -- s odliczania na ekranie przed startem
		Week = { "double_cash", "crate_storm", "island_chaos", "crown_rush", "boss_night", "luck_party", "grand_finale" }, -- pn .. nd
	},
	List = {
		{ Id = "luck_party", Name = "Luck Party", Emoji = "🍀", Color = C(80, 230, 120), Seconds = 600, Desc = "x5 luck on every crate!", Hint = "Tomorrow the crates will be in a VERY good mood...",
			Steps = { { At = 0, Do = "Luck", Seconds = 600 } } },
		{ Id = "crate_storm", Name = "Crate Storm", Emoji = "📦", Color = C(80, 200, 255), Seconds = 300, Desc = "Great crates fall from the sky every 30 seconds!", Hint = "Better bring an umbrella tomorrow. A strong one.",
			Steps = { { At = 0, Do = "Crates", Every = 30 } } },
		{ Id = "double_cash", Name = "Double Cash", Emoji = "💸", Color = C(110, 220, 60), Seconds = 900, Desc = "x2 income for everyone!", Hint = "Tomorrow everything counts twice. Twice.",
			Steps = { { At = 0, Do = "Cash", Seconds = 900 } } },
		{ Id = "island_chaos", Name = "Island Chaos", Emoji = "🌋", Color = C(240, 90, 30), Seconds = 360, Desc = "Volcano, sandstorm, fresh ice and a Swelling Crate at once!", Hint = "The islands feel strange. Something wakes up tomorrow...",
			Steps = { { At = 0, Do = "Volcano" }, { At = 0, Do = "Sandstorm" }, { At = 0, Do = "IceBlocks" }, { At = 30, Do = "SwellCrate" }, { At = 210, Do = "Sandstorm" }, { At = 240, Do = "IceBlocks" } } },
		{ Id = "crown_rush", Name = "Crown Rush", Emoji = "👑", Color = C(255, 200, 40), Seconds = 480, Desc = "Fight for the crown while the dealer sells rare stars!", Hint = "Somebody will wear something shiny tomorrow. You?",
			Steps = { { At = 0, Do = "Crown" }, { At = 10, Do = "Dealer" }, { At = 240, Do = "Crates" } } },
		{ Id = "boss_night", Name = "Boss Night", Emoji = "🦀", Color = C(235, 80, 60), Seconds = 300, Desc = "KING CRABARAZZI lands on the hub! Beat him together!", Hint = "Something big with claws is packing its bags for tomorrow...",
			Steps = { { At = 0, Do = "Boss" }, { At = 240, Do = "Crates" } } },
		{ Id = "grand_finale", Name = "Grand Finale", Emoji = "🎆", Color = C(255, 70, 170), Seconds = 600, Desc = "x5 luck, x2 income, crates from the sky and a volcano!", Hint = "Tomorrow: everything. At once.",
			Steps = { { At = 0, Do = "Luck", Seconds = 600 }, { At = 5, Do = "Cash", Seconds = 595 }, { At = 60, Do = "Crates", Every = 60 }, { At = 90, Do = "Volcano" }, { At = 200, Do = "Sandstorm" }, { At = 300, Do = "Crown" } } },
	},
}

----------------------------------------------------------------------
-- Bestie Chest (BestieChestService): skrzynia na głównej wyspie, za ciężka dla jednej osoby. Dwóch graczy staje naraz na
-- dwóch płytach obok niej i stoi Hold sekund; każdy z nich dostaje swoją skrzynkę.
----------------------------------------------------------------------
Config.BestieChest = {
	Enabled = true,
	FirstAfter = 150, -- s od startu serwera
	Interval = 480, -- s od otwarcia do następnej
	Hold = 3,
	Reach = 3.6, -- promień płyty
	Fame = 40,
	OwnerSeconds = 60, -- tyle skrzynka czeka tylko na swojego gracza
	Crates = { silver = 65, gold = 30, neon = 5 } :: { [string]: number },
}

----------------------------------------------------------------------
-- Nagroda za dołączenie do społeczności Roblox (CommunityService): skrzynka na placu obok spawnu, raz na konto.
-- GroupId = liczba z adresu społeczności (roblox.com/communities/<GroupId>/...). 0 = skrzynki nie ma na mapie.
-- Nagroda ma być mała: członek może w każdej chwili odejść.
----------------------------------------------------------------------
Config.Community = {
	GroupId = 0,
	Rewards = {
		{ Kind = "Cash", Amount = 5_000 },
		{ Kind = "Crate", CrateId = "gold" },
	},
}

----------------------------------------------------------------------
-- Osiągnięcia / odznaki (AchievementService). Stat = ścieżka w danych gracza, Count = liczy klucze tabeli.
-- BadgeId = Id odznaki Roblox (utwórz na create.roblox.com -> Badges); 0 = tylko osiągnięcie w grze.
----------------------------------------------------------------------
Config.Achievements = {
	CheckEvery = 5, -- s
	List = {
		{ Id = "welcome", Name = "Welcome, Creator!", Desc = "Join the game", Stat = "FirstJoin", Min = 1, BadgeId = 0 },
		{ Id = "first_crate", Name = "First Unboxing", Desc = "Open your first crate", Stat = "Stats.CratesOpened", Min = 1, BadgeId = 0 },
		{ Id = "crates_100", Name = "Crate Addict", Desc = "Open 100 crates", Stat = "Stats.CratesOpened", Min = 100, BadgeId = 0 },
		{ Id = "crates_1000", Name = "Unboxing Legend", Desc = "Open 1,000 crates", Stat = "Stats.CratesOpened", Min = 1_000, BadgeId = 0 },
		{ Id = "index_10", Name = "Collector", Desc = "Discover 10 influencers", Stat = "Discovered", Count = true, Min = 10, BadgeId = 0 },
		{ Id = "index_25", Name = "Talent Scout", Desc = "Discover 25 influencers", Stat = "Discovered", Count = true, Min = 25, BadgeId = 0 },
		{ Id = "first_steal", Name = "Sneaky!", Desc = "Steal your first influencer", Stat = "Stats.Steals", Min = 1, BadgeId = 0 },
		{ Id = "steals_50", Name = "Master Thief", Desc = "Steal 50 influencers", Stat = "Stats.Steals", Min = 50, BadgeId = 0 },
		{ Id = "earned_1m", Name = "Millionaire", Desc = "Earn $1M in total", Stat = "TotalEarned", Min = 1_000_000, BadgeId = 0 },
		{ Id = "earned_1b", Name = "Billionaire", Desc = "Earn $1B in total", Stat = "TotalEarned", Min = 1_000_000_000, BadgeId = 0 },
		{ Id = "first_rebirth", Name = "Reborn", Desc = "Rebirth for the first time", Stat = "Rebirths", Min = 1, BadgeId = 0 },
		{ Id = "rebirth_10", Name = "Eternal Streamer", Desc = "Rebirth 10 times", Stat = "Rebirths", Min = 10, BadgeId = 0 },
		{ Id = "level_10", Name = "Rising Star", Desc = "Reach level 10", Stat = "Level", Min = 10, BadgeId = 0 },
		{ Id = "level_50", Name = "Superstar", Desc = "Reach level 50", Stat = "Level", Min = 50, BadgeId = 0 },
		{ Id = "phones_10", Name = "Who Lost This?", Desc = "Find 10 golden phones", Stat = "GoldenPhones", Count = true, Min = 10, BadgeId = 0 },
		{ Id = "phones_all", Name = "Lost & Found", Desc = "Find all 30 golden phones", Stat = "GoldenPhones", Count = true, Min = 30, BadgeId = 0 },
		{ Id = "rooms_all", Name = "I Know A Place", Desc = "Visit all 7 hidden rooms", Stat = "HiddenRooms", Count = true, Min = 7, BadgeId = 0 },
		{ Id = "fish_1", Name = "Gone Cloud Fishing", Desc = "Pull something out of the clouds", Stat = "Stats.CloudCatches", Min = 1, BadgeId = 0 },
		{ Id = "fish_100", Name = "Cloud Whisperer", Desc = "Pull 100 things out of the clouds", Stat = "Stats.CloudCatches", Min = 100, BadgeId = 0 },
		{ Id = "tower_10", Name = "Tower Climber", Desc = "Clear floor 10 of the Fame Tower", Stat = "Stats.TowerBest", Min = 10, BadgeId = 0 },
		{ Id = "tower_50", Name = "Top of the Feed", Desc = "Clear floor 50 of the Fame Tower", Stat = "Stats.TowerBest", Min = 50, BadgeId = 0 },
	},
}

----------------------------------------------------------------------
-- Misje (MissionService + UI/Missions): dzienne (3 losowe na dzień UTC + bonus za komplet)
-- oraz "Story" (łańcuch po kolei, jedna aktywna naraz, potem pętla trudniejszych).
-- Postęp liczy się od momentu przydzielenia misji (przyrost statystyki), nie z całego życia
-- jak achievementy. Ukończonej misji nic nie zabiera: niezebrane dzienne nagrody serwer
-- wypłaca sam przy zmianie dnia (żadnych ukrytych resetów / sztucznych timerów).
-- Stat: CratesOpened, CratesDelivered, Steals, TowerWins, Earned, BaseUpgrades, Discovered,
--       PlayMinutes, DriveMeters.
-- Target: liczba albo { Seconds, Min } = max(Min, dochód/s * Seconds) (dla Earned).
-- Reward: { Kind = "Cash", Seconds, Min } (skaluje się z dochodem) albo
--         { Kind = "Crate", CrateId } albo { Kind = "Crate", Seconds, Floor } = najlepsza zwykła
--         skrzynka, której cena <= dochód/s * Seconds (minimum Floor).
-- MinLevel: misja dzienna losuje się dopiero od tego levelu.
----------------------------------------------------------------------
Config.Missions = {
	Tick = 1, -- s
	DailyCount = 3,
	DailyPool = {
		{ Id = "d_open5", Stat = "CratesOpened", Text = "Open %s crates", Target = 5, Reward = { Kind = "Cash", Seconds = 300, Min = 500 } },
		{ Id = "d_open15", Stat = "CratesOpened", Text = "Open %s crates", Target = 15, Reward = { Kind = "Crate", Seconds = 600, Floor = "basic" } },
		{ Id = "d_deliver3", Stat = "CratesDelivered", Text = "Deliver %s crates to your base", Target = 3, Reward = { Kind = "Cash", Seconds = 400, Min = 800 } },
		{ Id = "d_deliver8", Stat = "CratesDelivered", Text = "Deliver %s crates to your base", Target = 8, Reward = { Kind = "Crate", Seconds = 900, Floor = "silver" } },
		{ Id = "d_earn", Stat = "Earned", Text = "Earn $%s", Target = { Seconds = 900, Min = 3_000 }, Reward = { Kind = "Cash", Seconds = 300, Min = 600 } },
		{ Id = "d_earn_big", Stat = "Earned", Text = "Earn $%s", Target = { Seconds = 2_400, Min = 15_000 }, Reward = { Kind = "Crate", Seconds = 900, Floor = "silver" } },
		{ Id = "d_steal1", Stat = "Steals", Text = "Steal %s influencer", Target = 1, Reward = { Kind = "Cash", Seconds = 500, Min = 1_000 } },
		{ Id = "d_steal3", Stat = "Steals", Text = "Steal %s influencers", Target = 3, Reward = { Kind = "Crate", Seconds = 1_200, Floor = "silver" }, MinLevel = 5 },
		{ Id = "d_upgrade3", Stat = "BaseUpgrades", Text = "Buy %s base upgrades", Target = 3, Reward = { Kind = "Cash", Seconds = 400, Min = 800 } },
		{ Id = "d_drive", Stat = "DriveMeters", Text = "Drive %s m in any vehicle", Target = 800, Reward = { Kind = "Cash", Seconds = 300, Min = 500 } },
		{ Id = "d_drive_far", Stat = "DriveMeters", Text = "Drive %s m in any vehicle", Target = 2_500, Reward = { Kind = "Crate", Seconds = 600, Floor = "basic" } },
		{ Id = "d_play15", Stat = "PlayMinutes", Text = "Play for %s minutes", Target = 15, Reward = { Kind = "Cash", Seconds = 300, Min = 500 } },
		{ Id = "d_new2", Stat = "Discovered", Text = "Discover %s new influencers", Target = 2, Reward = { Kind = "Crate", Seconds = 600, Floor = "basic" } },
		{ Id = "d_tower", Stat = "TowerWins", Text = "Clear %s Fame Tower floors", Target = 5, Reward = { Kind = "Crate", Seconds = 900, Floor = "silver" }, MinLevel = 5 },
	},
	-- Karta z pieczątkami: każda ukończona misja dzienna = 1 pieczątka. Nowa karta ma już Free gratis (nikt nie startuje od
	-- zera), nigdy nie wygasa i opuszczony dzień nic nie zabiera. Skrzynka może z dnia na dzień tylko urosnąć.
	StampCard = { Target = 14, Free = 2, Reward = { Kind = "Crate", Seconds = 10_800, Floor = "neon" } },
	-- za ukończenie wszystkich dziennych misji
	DailyBonus = { Kind = "Crate", Seconds = 3_600, Floor = "gold" },
	Story = {
		{ Stat = "CratesOpened", Text = "Open %s crates", Target = 3, Reward = { Kind = "Cash", Min = 300, Seconds = 60 } },
		{ Stat = "CratesDelivered", Text = "Deliver %s crates to your base", Target = 2, Reward = { Kind = "Crate", CrateId = "basic" } },
		{ Stat = "BaseUpgrades", Text = "Buy %s base upgrades", Target = 3, Reward = { Kind = "Cash", Min = 1_000, Seconds = 120 } },
		{ Stat = "Earned", Text = "Earn $%s", Target = 5_000, Reward = { Kind = "Crate", CrateId = "silver" } },
		{ Stat = "DriveMeters", Text = "Drive %s m in any vehicle", Target = 500, Reward = { Kind = "Cash", Min = 2_000, Seconds = 180 } },
		{ Stat = "Discovered", Text = "Discover %s new influencers", Target = 5, Reward = { Kind = "Crate", CrateId = "silver" } },
		{ Stat = "Steals", Text = "Steal %s influencer from another base", Target = 1, Reward = { Kind = "Cash", Min = 5_000, Seconds = 300 } },
		{ Stat = "CratesOpened", Text = "Open %s crates", Target = 20, Reward = { Kind = "Crate", CrateId = "gold" } },
		{ Stat = "BaseUpgrades", Text = "Buy %s base upgrades", Target = 10, Reward = { Kind = "Cash", Min = 15_000, Seconds = 600 } },
		{ Stat = "Earned", Text = "Earn $%s", Target = 100_000, Reward = { Kind = "Crate", Seconds = 1_200, Floor = "gold" } },
		{ Stat = "CratesDelivered", Text = "Deliver %s crates to your base", Target = 15, Reward = { Kind = "Cash", Min = 30_000, Seconds = 900 } },
		{ Stat = "Discovered", Text = "Discover %s new influencers", Target = 10, Reward = { Kind = "Crate", Seconds = 1_800, Floor = "neon" } },
		{ Stat = "Steals", Text = "Steal %s influencers", Target = 5, Reward = { Kind = "Cash", Min = 60_000, Seconds = 1_200 } },
		{ Stat = "Earned", Text = "Earn $%s", Target = { Seconds = 900, Min = 1_000_000 }, Reward = { Kind = "Crate", Seconds = 2_400, Floor = "neon" } },
		{ Stat = "CratesOpened", Text = "Open %s crates", Target = 75, Reward = { Kind = "Crate", Seconds = 3_600, Floor = "brainrot" } },
		{ Stat = "BaseUpgrades", Text = "Buy %s base upgrades", Target = 25, Reward = { Kind = "Cash", Min = 250_000, Seconds = 1_800 } },
		{ Stat = "Earned", Text = "Earn $%s", Target = { Seconds = 1_800, Min = 25_000_000 }, Reward = { Kind = "Crate", Seconds = 4_800, Floor = "diamond" } },
	},
	-- po ostatniej misji Story wraca do misji nr RepeatFrom; liczbowe cele rosną o LoopGrowth * pętla
	RepeatFrom = 11,
	LoopGrowth = 0.5,
	MetersPerStud = 0.28,
	MaxStudsPerTick = 250, -- teleport / respawn auta nie liczy się jako jazda
	ClaimXP = 30, -- XP za odebranie misji (LevelService)
}

----------------------------------------------------------------------
-- Ekipa: jedna baza prowadzona z kumplami (CoopService, UI/Coop).
-- Gospodarz zaprasza graczy z serwera. Każdy trzyma swój zapis, swoją bazę i swoich influencerów.
----------------------------------------------------------------------
Config.Coop = {
	MaxPartners = 3, -- kumple w jednej ekipie (bez gospodarza)
	GuestSlots = 2, -- dodatkowe sloty kumpla na Crew Stage w bazie gospodarza (rekordy zostają u kumpla)
	PartnerCut = 0.2, -- kumpel dostaje dodatkowo tyle dochodu bazy (gospodarz nic nie traci)
	CutMin = 25, -- $/s: limit działki dla kogoś, kto sam prawie nic nie zarabia...
	CutMaxOwn = 1, -- ...a potem działka to max x1 własnego dochodu (nowy gracz nie przeskoczy całej gry)
	HostBonus = 0.1, -- +10% dochodu gospodarza za każdego kumpla na serwerze
	InviteTimeout = 30, -- s
	InviteCooldown = 5, -- s między zaproszeniami tej samej osoby
	LeaveProtection = 600, -- s po rozstaniu nie można się nawzajem okradać
	BuyDwell = 0.8, -- s stania w kółku, zanim kumpel zapłaci (żeby nie kupić niechcący)
}

----------------------------------------------------------------------
-- Wymiana influencerów między graczami (TradeService).
----------------------------------------------------------------------
Config.Trade = {
	Enabled = true,
	MaxItems = 6, -- max influencerów na stronę
	RequestTimeout = 20, -- s: zaproszenie wygasa
	RequestCooldown = 3, -- s między zaproszeniami od jednego gracza
	ConfirmSeconds = 3, -- s odliczania po akceptacji obu stron (zmiana oferty przerywa)
	IdleTimeout = 180, -- s bez żadnej akcji -> wymiana anulowana
}

----------------------------------------------------------------------
-- Puchnąca skrzynka (SwellCrateService, UI/SwellCrate, wzory w Shared/SwellPlan)
-- Jedna na serwer: pojawia się na losowej wyspie i rośnie, dopóki ktoś jej nie zabierze.
-- Każdy etap = lepsza skrzynka z drabinki wyspy. Zabrana przestaje rosnąć, trzeba ją donieść
-- do bazy na głowie (im większa, tym wolniej). Powalenie, śmierć i teleport wypuszczają ją z rąk.
----------------------------------------------------------------------
Config.SwellCrate = {
	Enabled = true,
	FirstAfter = 90, -- s od startu serwera
	RespawnMin = 120, -- s od otwarcia poprzedniej do następnej (losowo Min..Max)
	RespawnMax = 240,
	-- co z niej wypada na kolejnych etapach (klucz = zone.Id z MapService)
	Ladders = {
		hub = { "basic", "silver", "gold", "neon", "brainrot", "bedrock" },
		desert = { "gold", "neon", "brainrot", "bedrock", "diamond", "galaxy" },
		jungle = { "gold", "brainrot", "bedrock", "diamond", "galaxy" },
		frost = { "neon", "brainrot", "bedrock", "diamond", "galaxy", "influencer" },
		candy = { "neon", "bedrock", "diamond", "galaxy", "influencer" },
		swamp = { "neon", "bedrock", "diamond", "galaxy", "influencer" },
		underburn = { "bedrock", "diamond", "galaxy", "influencer", "void" },
		lava = { "brainrot", "bedrock", "diamond", "galaxy", "influencer", "void" },
		cloud = { "bedrock", "diamond", "galaxy", "influencer", "void" },
		boo = { "gold", "neon", "brainrot", "bedrock", "diamond", "galaxy" },
		moon = { "diamond", "galaxy", "influencer", "void" },
	} :: { [string]: { string } },
	StageSeconds = { 45, 60, 75, 90, 105 }, -- ile trwa etap 1, 2, ... (ostatni etap = MAX, już nie rośnie)
	SizeMin = 4, -- szerokość w studach na starcie i na MAX
	SizeMax = 24,
	CarrySizeMult = 0.4, -- na głowie jest mniejsza, żeby nie zasłaniała kamery
	CarrySpeedMax = 17, -- WalkSpeed niosącego: najmniejsza / największa skrzynka (normalnie 20)
	CarrySpeedMin = 12,
	HoldMin = 1.5, -- s trzymania E przy najmniejszej / największej
	HoldMax = 4,
	DroppedHold = 0.6, -- podniesienie upuszczonej
	DropLock = 1, -- s po upuszczeniu, zanim ktoś może podnieść
	DroppedReturn = 45, -- s bez chętnych i upuszczona wraca na swoją wyspę, dalej rośnie
	CarryTimeout = 480, -- s na doniesienie
}

----------------------------------------------------------------------
-- Bryły lodu na Frost Peaks (IceBlockService): w środku zamarznięta skrzynka, lód rozbija się
-- klikaniem w bryłę (na telefonie tapaniem). Health = liczba kliknięć. Broń nie działa na lód.
-- Skrzynkę dostaje ten, kto kliknął najwięcej razy (ma OwnerSeconds pierwszeństwa, potem może wziąć każdy).
----------------------------------------------------------------------
Config.IceBlocks = {
	Enabled = true,
	ZoneId = "frost",
	ClicksPerSecond = 8, -- szybsze klikanie (autoclicker) nic nie daje
	ClickRange = 16, -- studów od ściany bryły
	OwnerSeconds = 10,
	RefreezeAfter = 25, -- s bez kliknięcia: lód zarasta, a wkład graczy się zeruje
	Kinds = {
		-- Count = ile naraz na wyspie, Radius/Height w studach, Respawn = s od rozbicia do nowej, Crates = wagi losowania
		{ Id = "small", Name = "Ice Block", Count = 4, Radius = 4.5, Height = 9, Health = 12, Respawn = 90, Crates = { bedrock = 40, diamond = 60 } },
		{ Id = "big", Name = "Big Ice Block", Count = 3, Radius = 6.5, Height = 13, Health = 35, Respawn = 150, Crates = { diamond = 50, galaxy = 50 } },
		{ Id = "giant", Name = "GIANT Ice Block", Count = 1, Radius = 10, Height = 20, Health = 120, Respawn = 420, Crates = { galaxy = 60, influencer = 40 }, Announce = true },
	} :: { any },
}

----------------------------------------------------------------------
-- Gniazdo T-Rexa na Dino Jungle (DinoNestService, UI/DinoNest, miejsca w Shared/DinoNestPlan)
-- T-Rex śpi przy gnieździe z jajami, w każdym jaju siedzi skrzynka. Gdy śpi, można się skradać; gdy otworzy
-- oczy, kto się ruszy, wylatuje z legowiska i traci jajo. Wyniesione jajo pęka przed bramą w skrzynkę.
----------------------------------------------------------------------
Config.DinoNest = {
	Enabled = true,
	ZoneId = "jungle",
	SleepMin = 3, -- s drzemki (losowo Min..Max), można biec
	SleepMax = 7,
	StirSeconds = 1.3, -- mruczy i się wierci: ostatnia chwila, żeby stanąć
	LookMin = 1.6, -- s z otwartymi oczami
	LookMax = 3,
	Grace = 0.4, -- s po otwarciu oczu, zanim ruch się liczy (lag, wyhamowanie)
	MoveTolerance = 1.5, -- studów
	KnockDamage = 20, -- dla złodzieja z łupem (reszta jest tylko przewracana)
	HoldSeconds = 1.1, -- trzymanie E przy jaju
	OwnerSeconds = 20, -- tyle skrzynka z jaja czeka tylko na tego, kto ją wyniósł
	-- Spot = miejsce w DinoNestPlan.EggSpots, Respawn = s od zabrania do nowego jaja
	Eggs = {
		{ Name = "Dino Egg", Spots = { 1, 2, 3 }, Respawn = 80, Fame = 15, Crates = { brainrot = 35, bedrock = 40, diamond = 25 } },
		{ Name = "GOLDEN Dino Egg", Spots = { 4 }, Respawn = 300, Fame = 60, Crates = { diamond = 45, galaxy = 55 }, Golden = true },
	} :: { any },
}

----------------------------------------------------------------------
-- Color Crunch na Candy Land (ColorCrunchService, UI/ColorCrunch, wzory w Shared/ColorCrunchPlan)
-- Podłoga z cukierkowych kafelków: gra pokazuje kolor, kto nie stoi na nim, gdy czas minie, ten spada.
-- Im więcej rund przetrwanych, tym lepsza nagroda; każdy gra o swoją, nie trzeba wygrać z innymi.
----------------------------------------------------------------------
Config.ColorCrunch = {
	Enabled = true,
	ZoneId = "candy",
	FirstAfter = 60, -- s od startu serwera
	StartSeconds = 10, -- ktoś wszedł na podłogę: tyle do startu
	Cooldown = 90, -- s przerwy po rozegranej grze (żeby nagród nie dało się farmić bez końca)
	PauseMin = 120, -- s do gry z zaproszeniem dla całej mapy, gdy nikt sam nie wejdzie na podłogę
	PauseMax = 180,
	WarnSeconds = 30, -- przy zaproszeniu: tyle czasu na wejście na scenę
	InviteEvery = 600, -- s między zaproszeniami dla graczy spoza wyspy
	MixSeconds = 1.6, -- widać nowe kolory, ale jeszcze nie wiadomo, który jest bezpieczny
	FallSeconds = 2.2, -- tyle nie ma złych kafelków
	CheckAfter = 0.5, -- s po spadku kafelków serwer sprawdza, kto został
	Slack = 1.5, -- studów za krawędzią kafelka, które jeszcze się liczą
	React = 0.7, -- s na reakcję; plansza jest tak losowana, żeby każdy zdążył dojść
	OwnerSeconds = 45,
	FamePerRound = 8,
	-- Show = s na dojście, Colors = ile kolorów na planszy
	Rounds = {
		{ Show = 6, Colors = 4 },
		{ Show = 5, Colors = 4 },
		{ Show = 4.5, Colors = 5 },
		{ Show = 4, Colors = 5 },
		{ Show = 3.6, Colors = 6 },
		{ Show = 3.2, Colors = 6 },
		{ Show = 2.9, Colors = 7 },
		{ Show = 2.6, Colors = 7 },
	},
	Palette = {
		{ Name = "PINK", Color = C(255, 105, 180) },
		{ Name = "BLUE", Color = C(50, 130, 255) },
		{ Name = "YELLOW", Color = C(255, 220, 40) },
		{ Name = "GREEN", Color = C(60, 200, 80) },
		{ Name = "PURPLE", Color = C(140, 60, 220) },
		{ Name = "ORANGE", Color = C(255, 130, 20) },
		{ Name = "WHITE", Color = C(250, 250, 250) },
	},
	-- od tylu przetrwanych rund; liczy się tylko najlepsza osiągnięta
	Prizes = {
		{ Rounds = 2, CashSeconds = 60, CashMin = 5_000 },
		{ Rounds = 4, Crate = "diamond" },
		{ Rounds = 6, Crate = "galaxy" },
		{ Rounds = 8, Crate = "influencer", CashSeconds = 60, CashMin = 10_000 },
	} :: { any },
}

----------------------------------------------------------------------
-- Zupa Mudricka na Grumble Swamp (SwampSoupService, UI/SwampSoup, wzory w Shared/SwampSoupPlan)
-- Mudrick, zrzędliwy sum, krzyczy, czego chce do zupy. Gracze zbierają składniki po bagnie i wrzucają do kotła.
-- Pełny kocioł = skrzynki dla wszystkich, którzy coś przynieśli, a potem drzemka.
----------------------------------------------------------------------
Config.SwampSoup = {
	Enabled = true,
	ZoneId = "swamp",
	Kinds = 3, -- ile różnych składników chce naraz
	Base = 6, -- składników dla jednego gracza
	PerPlayer = 3, -- + tyle za każdego następnego na wyspie
	Max = 15,
	CarryMax = 3,
	Respawn = 10, -- s, aż składnik odrośnie
	CookSeconds = 5,
	NapSeconds = 75, -- przerwa, żeby nagród nie dało się farmić bez końca
	OwnerSeconds = 45,
	FamePerItem = 8,
	-- od tylu wrzuconych składników; liczy się tylko najlepsza nagroda
	Prizes = {
		{ Count = 1, CashSeconds = 45, CashMin = 5_000 },
		{ Count = 3, Crate = "diamond" },
		{ Count = 6, Crate = "galaxy" },
	} :: { any },
}

----------------------------------------------------------------------
-- Bieg z bombą na The Underburn (BombRunService, UI/BombRun, wzory w Shared/BombRunPlan)
-- Bierzesz bombę z kuźni, biegniesz między płomieniami i wysadzasz skarbiec, zanim lont się skończy.
----------------------------------------------------------------------
Config.BombRun = {
	Enabled = true,
	ZoneId = "underburn",
	Fuse = 22, -- s do wybuchu w rękach
	Beat = 1.8, -- s: co tyle płomienie zmieniają miejsce
	Warn = 0.5, -- s przed płomieniem widać dym w tym miejscu
	Slack = 0.3, -- s po zmianie, kiedy ogień jeszcze nie łapie (lag)
	KnockDamage = 15,
	Base = 4, -- bomb na skarbiec przy jednym graczu
	PerPlayer = 2,
	Max = 12,
	RestSeconds = 90, -- skarbiec stoi otwarty, zanim znowu się zamknie
	OwnerSeconds = 45,
	FamePerBomb = 15,
	Prizes = {
		{ Count = 1, CashSeconds = 60, CashMin = 15_000 },
		{ Count = 2, Crate = "influencer" },
		{ Count = 4, Crate = "void" },
	} :: { any },
}

----------------------------------------------------------------------
-- Ukryte złote telefony (GoldenPhoneService, UI/GoldenPhones, miejsca w Shared/GoldenPhonePlan). Każdy raz na gracza.
----------------------------------------------------------------------
-- Ukryte trofea (HiddenTrophyService, lista w Shared/HiddenTrophies, UI: Trophies -> HIDDEN)
Config.HiddenTrophies = {
	Fame = 20,
	CashSeconds = 60, -- tyle sekund dochodu za trofeum, ale nie mniej niż CashMin
	CashMin = 1_000,
	-- raz za liczbę znalezionych (bez Count = komplet); czeka w zakładce Missions
	Milestones = {
		{ Count = 5, Reward = { Kind = "Crate", Seconds = 600, Floor = "silver" } },
		{ Count = 13, Reward = { Kind = "Crate", Seconds = 1_800, Floor = "gold" } },
		{ Reward = { Kind = "Crate", CrateId = "void" } },
	} :: { any },
}

-- Ukryte pokoje na wyspach (HiddenRoomService, UI/HiddenRooms, miejsca i triki w Shared/HiddenRoomPlan). Każdy raz na gracza.
Config.HiddenRooms = {
	Enabled = true,
	Fame = 40,
	CashSeconds = 120, -- tyle sekund dochodu za pokój, ale nie mniej niż CashMin wyspy
	CashMin = {
		hub = 1_000, desert = 6_000, boo = 7_000, jungle = 8_000, candy = 16_000, lava = 20_000, cloud = 40_000,
	} :: { [string]: number },
	SetRewards = { -- raz za komplet; czeka w zakładce Missions
		{ Kind = "Crate", CrateId = "void" },
	} :: { any },
}

Config.GoldenPhones = {
	Enabled = true,
	Reach = 6, -- kratek od telefonu w poziomie
	ReachY = 7,
	Fame = 15,
	CashSeconds = 60, -- tyle sekund dochodu za telefon, ale nie mniej niż CashMin wyspy
	CashMin = {
		hub = 500, desert = 3_000, jungle = 4_000, frost = 5_000, swamp = 6_000,
		candy = 8_000, lava = 10_000, underburn = 15_000, cloud = 20_000,
	} :: { [string]: number },
	-- raz za komplet; czeka w zakładce Missions
	SetRewards = {
		{ Kind = "Cash", Seconds = 900, Min = 250_000 },
		{ Kind = "Crate", CrateId = "void" },
	} :: { any },
}

----------------------------------------------------------------------
-- Klepanie duchów na Boo Hollow (BooBashService, UI/BooBash, wzory w Shared/BooBashPlan)
-- Duchy wyskakują z okien nawiedzonego dworu, trzeba je kliknąć, zanim się schowają. Dyni nie ruszać.
-- Każdy ma własny wynik i każdy może klepnąć każdego ducha, więc gracze sobie nie przeszkadzają.
----------------------------------------------------------------------
Config.BooBash = {
	Enabled = true,
	ZoneId = "boo",
	WarnSeconds = 7, -- od wejścia na plac do startu
	RestSeconds = 60,
	Beats = 28, -- ile razy okna się zmieniają w jednej grze
	BeatFirst = 1.8, -- s: na początku i na końcu gry
	BeatLast = 1.05,
	HideSeconds = 0.25, -- na tyle duch chowa się przed następną zmianą
	Slack = 0.35, -- s spóźnienia, które wybaczamy (lag)
	TapsPerSecond = 8, -- szybsze klikanie nic nie daje
	GoldPoints = 3,
	PumpkinPoints = -2,
	OwnerSeconds = 45,
	FamePerPoint = 1,
	Prizes = {
		{ Count = 1, CashSeconds = 45, CashMin = 2_000 },
		{ Count = 14, Crate = "bedrock" },
		{ Count = 40, Crate = "diamond" },
	} :: { any },
}

----------------------------------------------------------------------
-- Boss serwera KING CRABARAZZI (BossService, UI/Boss, wzory w Shared/BossPlan)
-- Życie rośnie z liczbą walczących, a trafienie jest warte tyle, ile gracz na nie czekał, więc każda broń się liczy.
Config.Boss = {
	Enabled = true,
	Name = "KING CRABARAZZI",
	FirstAfter = 420, -- s od startu serwera
	Interval = 900, -- s od końca walki do następnej
	WarnSeconds = 45,
	DropSeconds = 1.3, -- lot z nieba na arenę
	FightSeconds = 180, -- potem ucieka
	EmptySeconds = 40, -- nikogo na arenie tak długo = ucieka wcześniej
	EndSeconds = 7, -- scena końcowa

	HitsPerSecond = 10, -- punkty za sekundę ciągłego bicia zwykłą bronią
	HealthPerPlayer = 900, -- około 90 s bicia, uników i wstawania dla jednego gracza
	ActiveSeconds = 15, -- kto tyle nie trafił, nie liczy się do życia bossa
	RageBelow = 0.5, -- poniżej tej części życia atakuje szybciej i podwójnie

	AttackGap = 1.6, -- s między atakami
	RageGap = 0.9,
	Phones = { Warn = 1.8, Radius = 9, PerPlayer = 0.8, Min = 3, Max = 10, Again = 1 },
	Flash = { Warn = 2.4, Range = 50, HalfAngle = 45, Again = 1.8 },
	Flop = { Warn = 1.6, Speed = 36, Height = 1.7, Again = 1.1 }, -- Height = tyle nad podłogą trzeba podskoczyć
	LowSeconds = 7, -- rozładowana bateria: trafienia x LowMult
	LowMult = 2,

	OwnerSeconds = 90, -- skrzynka tylko dla właściciela przez tyle sekund
	Fame = 40, -- za każdy próg nagrody
	MvpFame = 60,
	-- Share = własne punkty / HealthPerPlayer (1 = tyle, ile wypada na gracza). Bez zwycięstwa: próg niżej.
	Prizes = {
		{ Share = 0.05, CashSeconds = 60, CashMin = 2_500 },
		{ Share = 0.3, Crate = "Small", BonusSeconds = 60, BonusMin = 2_500 },
		{ Share = 0.7, Crate = "Big", BonusSeconds = 120, BonusMin = 5_000 },
	} :: { any },
	-- skrzynki według poziomu Fame gracza (ostatni pasujący wiersz)
	Crates = {
		{ MinLevel = 0, Small = "silver", Big = "gold" },
		{ MinLevel = 10, Small = "gold", Big = "neon" },
		{ MinLevel = 20, Small = "neon", Big = "diamond" },
		{ MinLevel = 35, Small = "diamond", Big = "galaxy" },
		{ MinLevel = 50, Small = "galaxy", Big = "influencer" },
	} :: { any },
}

----------------------------------------------------------------------
-- Gwiezdne skoki na Cheese Moon (StarHopService, UI/StarHop, wzory w Shared/StarHopPlan)
-- Na całej wyspie jest słaba grawitacja. Z trampoliny na trampolinę, po drodze zbierasz gwiazdy w powietrzu.
-- Każdy ma własne gwiazdy, własny czas i własną przerwę.
----------------------------------------------------------------------
Config.StarHop = {
	Enabled = true,
	ZoneId = "moon",
	Gravity = 0.3, -- część normalnej grawitacji, tylko na piechotę
	PadSpeed = 80, -- studów/s w górę z trampoliny
	Seconds = 45,
	RestSeconds = 100, -- przerwa gracza po jego grze
	Reach = 10, -- studów od gwiazdy
	OwnerSeconds = 45,
	FamePerStar = 6,
	Prizes = {
		{ Count = 1, CashSeconds = 60, CashMin = 25_000 },
		{ Count = 8, Crate = "influencer" },
		{ Count = 15, Crate = "void" },
		{ Count = 24, Crate = "void", BonusSeconds = 90, BonusMin = 250_000 },
	} :: { any },
}

----------------------------------------------------------------------
-- Wyścigi aut (RaceService, UI/Race, trasy i czasy medali w Shared/RacePlan)
-- Stajesz autem w polu przed bramą, odliczanie, checkpointy na czas. Auta są podzielone na klasy po MaxSpeed:
-- rekordy, medale i miejsca liczą się tylko w swojej klasie. Supermoce aut w wyścigu nie działają.
----------------------------------------------------------------------
Config.Races = {
	Enabled = true,
	LobbySeconds = 6, -- od pierwszego auta w polu do ustawienia na linii
	FriendSeconds = 6, -- tyle co najmniej zostaje po dołączeniu kolejnej osoby
	LobbyMax = 20, -- ale lobby nigdy nie trwa dłużej
	CountSeconds = 3, -- 3, 2, 1, GO
	MaxRacers = 8,
	RestSeconds = 180, -- tyle po nagrodzie ta sama trasa nie płaci (rekordy liczą się zawsze)
	OutOfCarSeconds = 1.5, -- tyle można nie siedzieć w aucie
	NitroTax = 0.85, -- taką część czasu zyskanego na nitro odejmujemy od czasów na medale
	FinishSeconds = 5.5, -- najdłuższa scenka na mecie (UI/RaceFinish), potem serwer oddaje auto
	TimeOut = 3, -- wyścig kończy się po tylu czasach na brąz
	WinBonus = 0.5, -- +50% kasy za 1. miejsce w klasie, gdy jechał ktoś jeszcze z tej klasy
	Classes = { -- do MaxSpeed włącznie
		{ Id = "rookie", Name = "Rookie", MaxSpeed = 60, Color = C(120, 230, 120) },
		{ Id = "street", Name = "Street", MaxSpeed = 75, Color = C(90, 190, 255) },
		{ Id = "sport", Name = "Sport", MaxSpeed = 95, Color = C(255, 190, 60) },
		{ Id = "hyper", Name = "Hyper", MaxSpeed = math.huge, Color = C(255, 100, 200) },
	},
	-- Time = mnożnik czasu czystego przejazdu najwolniejszym autem klasy; Pay = dochód gracza za taką część czasu
	-- na złoto (z WinBonus i lobby zostaje poniżej 75% spędzonego czasu); Share = część MinCash trasy (dla biednych)
	Medals = {
		{ Id = "Gold", Emoji = "🥇", Time = 1.06, Pay = 0.6, Share = 1, Fame = 15, Color = C(255, 210, 70) },
		{ Id = "Silver", Emoji = "🥈", Time = 1.22, Pay = 0.42, Share = 0.7, Fame = 10, Color = C(215, 225, 240) },
		{ Id = "Bronze", Emoji = "🥉", Time = 1.5, Pay = 0.3, Share = 0.5, Fame = 7, Color = C(235, 150, 90) },
	},
	Finish = { Pay = 0.15, Share = 0.25, Fame = 4 }, -- dojechał bez medalu
}

----------------------------------------------------------------------
-- Łowienie w chmurach (CloudFishingService, UI/CloudFishing, UI/FishingBook, połowy i wzory w Shared/CloudFishing)
-- Przy krawędzi każdej dużej wyspy gracz zarzuca wędkę w chmury. Branie: trzeba szybko tapnąć, potem kilka razy
-- trafić znacznikiem w zielone pole. Bez gracza przy ekranie nic nie wpada.
----------------------------------------------------------------------
Config.CloudFishing = {
	Enabled = true,
	EdgeReach = 13, -- studów od krawędzi, z których da się zarzucić
	MoveLimit = 5, -- kto odejdzie dalej, zwija wędkę
	WaitMin = 4, -- s do brania (losowo Min..Max), wędka to skraca
	WaitMax = 9,
	BiteSeconds = 1.8, -- tyle czasu na pierwsze tapnięcie
	ReelSeconds = 14, -- potem żyłka pęka
	Misses = 3, -- przy trzecim pudle ryba ucieka
	Slack = 0.4, -- s opóźnienia, które wybaczamy (lag)
	SpotCatches = 12, -- po tylu połowach w jednym miejscu chmury robią się puste...
	SpotRadius = 45, -- ...dopóki gracz nie odejdzie o tyle studów
	SpotSlow = 4, -- tyle razy dłużej czeka się wtedy na branie
	NewFame = 10, -- dodatkowe Fame za pierwszy taki połów
	OwnerSeconds = 120, -- tyle wyłowiona skrzynka czeka tylko na wędkarza
	-- Weight = szansa (przed wędką), Seconds = nagroda w sekundach dochodu, Rounds = ile trafień trzeba,
	-- Width = szerokość zielonego pola, Period = s na przejazd znacznika tam i z powrotem,
	-- Luck = jaka część szczęścia wędki działa na tę grupę
	Tiers = {
		Junk = { Weight = 27, Seconds = 1, Fame = 1, Rounds = 1, Width = 0.32, Period = 2.4, Luck = 0 },
		Common = { Weight = 48, Seconds = 3, Fame = 3, Rounds = 2, Width = 0.3, Period = 2.3, Luck = 0 },
		Rare = { Weight = 11, Seconds = 8, Fame = 6, Rounds = 3, Width = 0.26, Period = 2.1, Luck = 0.5 },
		Treasure = { Weight = 5, Seconds = 15, Fame = 4, Rounds = 2, Width = 0.26, Period = 2.1, Luck = 0.5 },
		Crate = { Weight = 2.5, Seconds = 30, Fame = 10, Rounds = 3, Width = 0.24, Period = 2, Luck = 0.5 },
		Epic = { Weight = 5.3, Seconds = 20, Fame = 15, Rounds = 3, Width = 0.22, Period = 1.9, Luck = 1 },
		Legendary = { Weight = 1.2, Seconds = 120, Fame = 60, Rounds = 4, Width = 0.19, Period = 1.8, Luck = 1 },
	} :: { [string]: any },
	-- najmniej za sekundę dochodu, żeby połowy coś znaczyły na początku gry
	MinPerSecond = {
		hub = 8, vip = 8, desert = 40, boo = 45, jungle = 55, frost = 80, swamp = 100, candy = 130,
		lava = 170, underburn = 250, cloud = 330, moon = 420,
	} :: { [string]: number },
	-- skrzynki z chmur: jak na wyspie (Config.BiomeCrates); tu tylko wyspy, których tam nie ma
	Crates = { vip = { gold = 60, neon = 40 } } :: { [string]: { [string]: number } },
	-- raz za komplet stworzeń z wyspy; czeka w zakładce Missions
	PageCrates = {
		hub = "gold", vip = "diamond", desert = "neon", boo = "brainrot", jungle = "bedrock", frost = "diamond", swamp = "diamond",
		candy = "galaxy", lava = "galaxy", underburn = "influencer", cloud = "void", moon = "void",
	} :: { [string]: string },
	-- wędki za kasę z gry, zostają po rebirthie. Wait = mnożnik czekania, Luck = szczęście, Width = szersze zielone pole
	Rods = {
		{ Name = "Stick & String", Price = 0, Wait = 1, Luck = 1, Width = 0, Desc = "It is a stick. It has a string.", Pole = C(150, 100, 58), Grip = C(110, 70, 40), Line = C(240, 240, 240) },
		{ Name = "Selfie Rod", Price = 10_000, Wait = 0.92, Luck = 1.25, Width = 0.02, Desc = "Takes a photo of every fish. Fish hate it.", Pole = C(60, 62, 78), Grip = C(255, 90, 168), Line = C(255, 190, 225) },
		{ Name = "Neon Caster", Price = 500_000, Wait = 0.84, Luck = 1.5, Width = 0.035, Desc = "Glows in the dark. Also in the day.", Pole = C(40, 230, 255), Grip = C(35, 38, 58), Line = C(120, 245, 255), Neon = true },
		{ Name = "Cloud Whisperer", Price = 15_000_000, Wait = 0.76, Luck = 1.85, Width = 0.05, Desc = "Says nice things to the clouds.", Pole = C(170, 100, 255), Grip = C(245, 245, 255), Line = C(215, 180, 255), Neon = true },
		{ Name = "Golden Legend", Price = 400_000_000, Wait = 0.68, Luck = 2.3, Width = 0.065, Desc = "Too heavy, too shiny, just right.", Pole = C(255, 200, 50), Grip = C(150, 30, 60), Line = C(255, 235, 140), Neon = true },
	} :: { any },
}

----------------------------------------------------------------------
-- Cloud Climb (CloudClimbService, UI/CloudClimb, trasa w Shared/CloudClimbPlan)
-- Minigierka Cloud Kingdom: spirala znikających chmur nad przepaścią, na szczycie skrzynia.
-- Każdy gracz ma własne chmury (rysuje je i chowa jego klient), więc nikt nikomu nie psuje skoków.
-- Na trasie wszyscy mają tę samą prędkość i skok, ulepszenia bazy tu nie działają.
----------------------------------------------------------------------
Config.CloudClimb = {
	Enabled = true,
	WalkSpeed = 20,
	JumpPower = 50,
	Reward = "void", -- otwiera się od razu na szczycie
	Cooldown = 600, -- s między skrzyniami (na gracza, zapisywane)
	Fame = 150,
	PerfectFame = 150, -- dodatkowo za wejście bez ani jednego upadku
	PerfectSeconds = 180, -- + tyle sekund dochodu w kasie
	BackSeconds = 2.5, -- s po zniknięciu chmura wraca
	-- Count = chmury na etapie, R = promień, Gap = przerwa między krawędziami, Up = o ile wyżej jest następna,
	-- Side = zygzak na boki, Life = ile s stoi po wejściu na nią. On/Off/Wave = migające (co trzecia jest złota i stała).
	Stages = {
		{ Name = "Fluffy Start", Count = 8, R = 5, Gap = 4.5, Up = 1.4, Side = 0, Life = 2.4, Color = C(255, 170, 210) },
		{ Name = "Thin Air", Count = 9, R = 4.2, Gap = 5.5, Up = 1.8, Side = 4, Life = 1.6, Color = C(150, 210, 255) },
		{ Name = "Blinking Stars", Count = 9, R = 4.2, Gap = 5.8, Up = 1.8, Side = 3, On = 2.6, Off = 1.2, Wave = 0.8, Color = C(200, 170, 255) },
		{ Name = "Last Breath", Count = 9, R = 3.3, Gap = 6.5, Up = 2, Side = 3, Life = 0.9, Color = C(255, 120, 120) },
	},
}

----------------------------------------------------------------------
-- Wybuch wulkanu na Lava Rift (VolcanoService, UI/Volcano, wzory w Shared/VolcanoPlan)
-- Co kilkanaście minut: ostrzeżenie dla całego serwera, potem wulkan wypluwa skrzynki na całą wyspę
-- i bomby z lawy, które przewracają. Zwykłe skrzynki na wyspie zostają bez zmian.
----------------------------------------------------------------------
Config.Volcano = {
	Enabled = true,
	FirstAfter = 240, -- s od startu serwera do pierwszego ostrzeżenia
	IntervalMin = 480, -- s od końca wybuchu do następnego ostrzeżenia (losowo Min..Max)
	IntervalMax = 720,
	WarningSeconds = 60, -- tyle czasu na dojazd z huba
	EruptSeconds = 40,
	CratesBase = 6, -- z jackpotem
	CratesPerPlayer = 2, -- za każdego gracza na wyspie w chwili wybuchu
	CratesMax = 20,
	-- trochę słabsze niż zwykłe skrzynki lawy (BiomeCrates.lava), bo jest ich dużo naraz
	Crates = {
		{ Id = "bedrock", Weight = 25 },
		{ Id = "diamond", Weight = 35 },
		{ Id = "galaxy", Weight = 30 },
		{ Id = "influencer", Weight = 10 },
	},
	Jackpot = "void", -- ostatnia skrzynka, jedna na wybuch
	CrateFlight = 3.2, -- s lotu z krateru
	BombFlight = 2.6, -- tyle też widać czerwone kółko na ziemi
	BombsFrom = 3, -- s po wybuchu
	BombEvery = 1.2,
	BombRadius = 9,
	BombDamage = 20, -- dla złodzieja z łupem (reszta jest tylko przewracana)
	BlastRadius = 26, -- kto stoi w kraterze przy wybuchu, ten leci
	VolcanoClear = 75, -- skrzynki lądują dalej niż tyle od środka wulkanu
	CrateGap = 26, -- i dalej niż tyle od innych skrzynek
}

----------------------------------------------------------------------
-- Czarny rynek (BlackMarketService): co jakiś czas pojawia się tajemniczy dealer,
-- który sprzedaje kilku konkretnych influencerów za cash. Cena zależy od STATUSU
-- (dochodu $/s influencera), nie od etykiety rzadkości:
--   cena = Income * PriceSeconds * losowy humor dealera (MoodMin..MoodMax), zaokrąglona.
-- Oferty losowane z pasm dochodu (Bands), każda ma ograniczony zapas na serwer
-- i limit 1 sztuki na gracza na wizytę. Odliczanie zawsze prawdziwe (bez fake timerów).
----------------------------------------------------------------------
Config.BlackMarket = {
	Enabled = true,
	FirstVisitAfter = 4 * 60, -- s od startu serwera do pierwszej wizyty
	IntervalMin = 12 * 60, -- s między końcem wizyty a następną (losowo Min..Max)
	IntervalMax = 18 * 60,
	WarningBefore = 30, -- s ostrzeżenia "dealer nadchodzi"
	Duration = 3 * 60, -- s ile dealer stoi na mapie
	PriceSeconds = 3600, -- cena = 1 godzina dochodu influencera (premia ponad skrzynki)
	MoodMin = 0.85, -- humor dealera: mnożnik ceny tej wizyty (jeden na wizytę)
	MoodMax = 1.35,
	PerPlayerLimit = 1, -- ile sztuk jednej oferty może kupić jeden gracz na wizytę
	PromptDistance = 14,
	-- Gdzie dealer może stanąć (losowo jeden punkt na wizytę). Pusta lista = losowy punkt drogi
	-- na otwartych wyspach (MapService.GetRandomRoadPoint).
	-- Teraz: boczne alejki Crate Market (MapService MARKET_CENTER = 0,0,140, ściany sklepu x = ±56,
	-- ring Hall of Fame x = ±80). Daleko od wejścia (z ~60-100) i od tablic (±56.6, 77.4 / 202.6).
	SpawnPoints = {
		Vector3.new(-68, 0.5, 125),
		Vector3.new(-68, 0.5, 160),
		Vector3.new(68, 0.5, 125),
		Vector3.new(68, 0.5, 160),
	} :: { Vector3 },
	-- Sloty oferty: każdy slot losuje influencera z pasma dochodu [MinIncome, MaxIncome].
	-- Chance < 1 = slot pojawia się tylko czasem. Stock = ile sztuk na cały serwer.
	Bands = {
		{ MinIncome = 7, MaxIncome = 110, Stock = 6, Chance = 1 },
		{ MinIncome = 180, MaxIncome = 420, Stock = 4, Chance = 1 },
		{ MinIncome = 1000, MaxIncome = 6500, Stock = 2, Chance = 1 },
		{ MinIncome = 9000, MaxIncome = math.huge, Stock = 1, Chance = 0.35 },
	},
}

-- Cena influencera na czarnym rynku przy danym humorze dealera (zaokrąglona do 2 cyfr znaczących).
function Config.BlackMarketPrice(influencerId: string, mood: number?): number
	local inf = Config.Influencers[influencerId]
	if not inf then
		return 0
	end
	local raw = inf.Income * Config.BlackMarket.PriceSeconds * (mood or 1)
	if raw < 100 then
		return math.max(1, math.floor(raw))
	end
	local mag = 10 ^ (math.floor(math.log10(raw)) - 1)
	return math.floor(raw / mag + 0.5) * mag
end

----------------------------------------------------------------------
-- Wieża Fame (TowerService + Shared/TowerStats + UI/Tower + UI/TowerScene): auto-battler.
-- Każdy gracz ma WŁASNĄ wieżę: ulepszenie bazy "fametower" (BasePlan), grywalne tylko we własnej bazie.
-- Jej wysokość = rekord właściciela, widzą ją wszyscy na serwerze.
-- Gracz wystawia JEDNEGO influencera, ten sam bije losowych rywali, piętro po piętrze, a wieża rośnie.
-- HP przechodzi z piętra na piętro (po wygranej wraca HealAfterWin). Statystyki bazowe = FighterStats
-- (rzadkość + mutacja), mnożone przez gwiazdki, Fame (level gracza), trening za kasę i boost.
-- Przegrana nic nie zabiera: nagrody za piętra są już wypłacone, darmowy restart od checkpointu.
----------------------------------------------------------------------
Config.Tower = {
	CheckpointEvery = 5, -- co tyle pięter checkpoint (darmowy start stamtąd)
	BossEvery = 5, -- co tyle pięter boss
	-- mnożniki siły gracza (HP i Atk)
	FamePerLevel = 0.02, -- +2% HP i Atk za każdy level (Fame)
	PerStar = 0.15, -- +15% za każdą gwiazdkę powyżej 1
	TypeStrong = 1.25, -- trójkąt typów łagodniejszy niż na arenie (nie ma jak zmienić postaci)
	TypeWeak = 0.8,
	-- rywale
	Foe = { HP = 68, Atk = 11, Growth = 1.042, Spread = 0.1, BossHP = 1.45, BossAtk = 1.15 },
	HealAfterWin = 0.35, -- ułamek max HP odzyskiwany po wygranym piętrze
	SpecialEvery = 4, -- co który atak to cios specjalny
	SpecialMult = 1.8,
	CritChance = 0.08,
	CritMult = 1.6,
	MaxFightSeconds = 24,
	-- prędkości do wyboru; powyżej FreeSpeed tylko z gamepassem SpeedPass (odblokowuje wszystkie)
	Speeds = { 1, 2, 5, 10 },
	FreeSpeed = 2,
	SpeedPass = "TowerSpeed",
	-- tempo (s) przy 1x; prędkość dzieli całe piętro: wjazd, walkę i KO
	IntroSeconds = 2.4,
	OutroSeconds = 1.3,
	-- trening za kasę, na stałe: koszt = Cost * CostGrowth^level
	Upgrades = {
		{ Key = "HP", Name = "Max HP", Emoji = "❤️", Per = 0.04, Max = 25, Cost = 500, CostGrowth = 2.1 },
		{ Key = "Atk", Name = "Damage", Emoji = "⚔️", Per = 0.04, Max = 25, Cost = 500, CostGrowth = 2.1 },
		{ Key = "Crit", Name = "Crit chance", Emoji = "💥", Per = 0.01, Max = 20, Cost = 800, CostGrowth = 2.3 },
		{ Key = "Heal", Name = "Heal per floor", Emoji = "💚", Per = 0.01, Max = 20, Cost = 800, CostGrowth = 2.3 },
	},
	-- Robux
	MaxContinues = 3, -- limit na jedno podejście, żeby nikt nie palił Robuxów bez końca
	ContinuePower = 0.25, -- każdy Continue: pełne HP + tyle siły do końca podejścia; piętro porażki na pewno wygrane
	BoostPower = 0.3, -- TowerBoost: +30% HP i Atk przez cały run
	-- nagrody za piętro: First = pierwsze przejście w życiu, Repeat = kolejne
	-- Repeat powyżej FreeSpeed jest mnożone przez FreeSpeed / prędkość: szybciej idzie wspinaczka, a nie
	-- farmienie starych pięter (nowe piętra zawsze płacą w całości)
	-- kasa = max(Min * piętro, dochód/s * Seconds); Fame = Fame + FamePerFloor * piętro
	Reward = {
		First = { Seconds = 30, Min = 100, Fame = 15, FamePerFloor = 2 },
		Repeat = { Seconds = 2, Min = 5, Fame = 3, FamePerFloor = 0 },
	},
	-- skrzynki za pierwsze przejście piętra (trafiają do bazy)
	Crates = {
		[5] = "basic", [10] = "silver", [20] = "gold", [30] = "neon", [40] = "brainrot", [50] = "diamond",
		[60] = "diamond", [70] = "galaxy", [80] = "galaxy", [90] = "influencer", [100] = "void",
	} :: { [number]: string },
	AnnounceEvery = 25, -- co tyle pięter (pierwsze przejście) ogłoszenie na serwer
}

function Config.TowerUpgradeCost(key: string, level: number): number?
	for _, u in Config.Tower.Upgrades do
		if u.Key == key then
			return if level >= u.Max then nil else math.floor(u.Cost * u.CostGrowth ^ level)
		end
	end
	return nil
end

-- piętro darmowego startu przy danym rekordzie (checkpoint = zawsze zaraz po przejściu bossa)
function Config.TowerCheckpoint(best: number): number
	local every = Config.Tower.CheckpointEvery
	return math.floor(math.max(0, best) / every) * every + 1
end

----------------------------------------------------------------------
-- Pomocnicze
----------------------------------------------------------------------
function Config.FormatNumber(n: number): string
	local suffixes = { "", "K", "M", "B", "T", "Qa", "Qi" }
	local i = 1
	local v = n
	while math.abs(v) >= 1000 and i < #suffixes do
		v /= 1000
		i += 1
	end
	if i == 1 then
		return tostring(math.floor(v))
	end
	return (string.format("%.1f%s", v, suffixes[i]):gsub("%.0([A-Za-z])", "%1"))
end

return Config
