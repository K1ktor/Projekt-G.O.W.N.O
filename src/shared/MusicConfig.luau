--!strict
-- Muzyka w grze (owner: Beethoven / wątek muzyki). Tylko soundtrack – efekty dźwiękowe są osobno.
--
-- WSZYSTKIE utwory pochodzą z licencjonowanej biblioteki Roblox Creator Store
-- (przesłane przez @DistrokidOfficial lub @APMOfficial = licencja Roblox, wolno ich używać
-- w każdej grze). NIE wrzucamy tu cudzych uploadów z memami/coverami – ryzyko DMCA.
-- Jak utwór zniknie albo nie załaduje się, system go po prostu pominie.
--
-- Konteksty (od najwyższego priorytetu): Chase > Drive > Concert > Base > City.
--   Chase – niesiesz ukradzionego influencera albo ktoś właśnie okrada twoją bazę
--   Drive – siedzisz w aucie z gry: gra stacja radia wybrana w aucie (MusicConfig.Radio, teksty w Shared/Radio)
--   Concert – stoisz pod sceną w czasie koncertu; utwór wybiera serwer, wszyscy słyszą to samo miejsce
--   Base  – jesteś na swojej działce
--   City  – cała reszta (plac, miasto, lobby)

export type Track = { Id: number, Title: string, Artist: string?, Volume: number? }

local MusicConfig = {}

MusicConfig.MasterVolume = 0.5 -- domyślna głośność muzyki (0..1), gracz zmienia w ⚙
MusicConfig.CrossfadeTime = 1.6 -- s, przejście między utworami/kontekstami
MusicConfig.LoadTimeout = 8 -- s, po tylu sekundach nie-załadowany utwór jest pomijany
MusicConfig.CrateDuck = 0.35 -- mnożnik głośności w trakcie ruletki skrzynki
MusicConfig.CrateDuckTime = 7 -- s
MusicConfig.ChaseAlertTime = 20 -- s muzyki pościgowej po alercie kradzieży
MusicConfig.ContextHold = 2.5 -- s, ile kontekst musi trwać zanim zmienimy muzykę (bez migania)

MusicConfig.Priority = { "Chase", "Drive", "Concert", "Base", "City" }

local function t(id: number, title: string, artist: string?, volume: number?): Track
	return { Id = id, Title = title, Artist = artist, Volume = volume }
end

MusicConfig.Playlists = {
	-- miasto / plac / lobby: brazylijski funk, rytmiczny, tiktokowy
	City = {
		t(129098116998483, "TOMA FUNK PHONK", "Symphonk"),
		t(131866006114988, "ACELERA (Brazilian Phonk)"),
		t(135862064486942, "BRAZILIAN PHONK"),
		t(140664302903953, "VAI TOMANDO FUNK", "KOXXVE"),
		t(127741614429245, "TIKI TIKI FUNK", "PHONK G1RL"),
		t(118659968747915, "MONTAGEM MIAU"),
	},
	-- własna baza: bardziej bujające, mniej agresywne (gracz tu długo siedzi)
	Base = {
		t(140158652733698, "Bouncy Trap House"),
		t(126132092368935, "MONTAGEM AURA"),
		t(139959590610806, "FUNK FESTA", "Killing Spree Beatz"),
		t(134349905333118, "Hyper Drift (Electronic Funk Bassline)", "Vibe Stream Rhythm"),
		t(137054360044519, "GOLDEN FUNK", "FNYX"),
		t(9038367768, "Funky Disco Beats", "Invasion From Mars (APM)"),
	},
	-- jazda autem bez radia (VehicleSeat spoza garażu): drift phonk, bass
	Drive = {
		t(85735197482652, "DRIFT NIGHT PHONK"),
		t(102520218856474, "Electronic Drift Phonk (Aggressive)"),
		t(140215257631273, "Eclipse Drift"),
		t(118959016267248, "BASS BOOSTED DRIVE"),
		t(76283967091256, "Electronic Drift Phonk (Mix)"),
		t(139904111224548, "Urban Mirage (Night Drive)"),
	},
	-- koncerty influencerów (ConcertService losuje numer z listy): wesołe i taneczne, te same utwory co wyżej
	Concert = {
		t(139959590610806, "FUNK FESTA", "Killing Spree Beatz"),
		t(9038367768, "Funky Disco Beats", "Invasion From Mars (APM)"),
		t(127741614429245, "TIKI TIKI FUNK", "PHONK G1RL"),
		t(118659968747915, "MONTAGEM MIAU"),
		t(140158652733698, "Bouncy Trap House"),
	},
	-- kradzież / pościg: najcięższy phonk
	Chase = {
		t(77701977147898, "SHADOW PHONK BRAZIL"),
		t(101382134303698, "SIGMA ENERGY PHONK"),
		t(134434412138800, "MEGAPHONK"),
	},
} :: { [string]: { Track } }

-- Car radio: tracks per station id of Shared/Radio. The same licensed tracks as above; Speed = playback speed of the
-- whole station (slowed down / sped up), that is what makes them sound like different stations.
MusicConfig.RadioTalkDuck = 0.4 -- music volume while a DJ talks
MusicConfig.Radio = {
	tire = { Speed = 1, Tracks = MusicConfig.Playlists.Drive },
	granny = { Speed = 0.94, Tracks = {
		t(9038367768, "Funky Disco Beats", "Invasion From Mars (APM)"),
		t(140158652733698, "Bouncy Trap House"),
		t(137054360044519, "GOLDEN FUNK", "FNYX"),
		t(139959590610806, "FUNK FESTA", "Killing Spree Beatz"),
	} },
	hamster = { Speed = 1.25, Tracks = {
		t(127741614429245, "TIKI TIKI FUNK", "PHONK G1RL"),
		t(118659968747915, "MONTAGEM MIAU"),
		t(135862064486942, "BRAZILIAN PHONK"),
		t(140664302903953, "VAI TOMANDO FUNK", "KOXXVE"),
	} },
	snail = { Speed = 0.78, Tracks = {
		t(134349905333118, "Hyper Drift (Electronic Funk Bassline)", "Vibe Stream Rhythm"),
		t(126132092368935, "MONTAGEM AURA"),
		t(140215257631273, "Eclipse Drift"),
	} },
	tinfoil = { Speed = 0.9, Tracks = {
		t(139904111224548, "Urban Mirage (Night Drive)"),
		t(129098116998483, "TOMA FUNK PHONK", "Symphonk"),
		t(85735197482652, "DRIFT NIGHT PHONK"),
		t(131866006114988, "ACELERA (Brazilian Phonk)"),
	} },
	ads = { Speed = 1.08, Tracks = {
		t(139959590610806, "FUNK FESTA", "Killing Spree Beatz"),
		t(127741614429245, "TIKI TIKI FUNK", "PHONK G1RL"),
		t(9038367768, "Funky Disco Beats", "Invasion From Mars (APM)"),
		t(140158652733698, "Bouncy Trap House"),
	} },
} :: { [string]: { Speed: number, Tracks: { Track } } }

return MusicConfig
