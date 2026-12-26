--!strict
-- Wszystkie RemoteEventy/RemoteFunctiony w jednym miejscu.
-- Serwer tworzy je w ReplicatedStorage.Remotes, klient na nie czeka.
-- Użycie: local Remotes = require(ReplicatedStorage.Shared.Remotes)
--         Remotes.Event("BuyCrate"):FireServer("gold")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Remotes = {}

-- NAZWA = kierunek: argumenty
Remotes.EventNames = {
	-- serwer -> klient
	"DataUpdate", -- (snapshot: PlayerSnapshot) pełny stan gracza za pierwszym razem, potem (patch, gone: {string}) tylko zmienione pola; na kliencie używaj client/PlayerData
	"Notify", -- (text: string, color: Color3?, duration: number?, worldNews: boolean?) worldNews = do wszystkich o wydarzeniu na mapie, nowy gracz tego nie widzi
	"Announce", -- (text: string, color: Color3?) wielki baner dla wszystkich
	"CrateOpened", -- (crateId: string, result: {Uid, Id, Mutation, IsNew?}, reelIds: {string}, padPos: Vector3?) reelIds = 30 id, padPos = pozycja pada w bazie
	"StealAlert", -- (thiefName: string, influencerName: string, thiefUserId: number) do okradanego
	"Knocked", -- (seconds: number, launch: Vector3?, spin: Vector3?) do przewróconego gracza; jego klient sam wykonuje odrzut (UI/WeaponFeel)
	"OfflineEarnings", -- (amount: number, seconds: number, cap: number) zarobek offline po wejściu; seconds = czas nieobecności, cap = pułap kasy za jedną nieobecność
	"AuraFarmTick", -- (fame: number, mult: number, tired: boolean) serwer -> klient: wypłata Fame za aura farming (AuraFarmService)
	"HitConfirm", -- (targetPos: Vector3, isKill: boolean, isThief: boolean, damage: number, power: number 0..1, victim: Model?) weapon hit confirmation for attacker crosshair hit marker (CombatService)
	"ViralRunState", -- (state: { Kind: "Gate"|"GateClose"|"Start"|"Stage"|"Safe"|"Loot"|"Caught"|"Secured"|"Cancel"|"Boost", ... }) wydarzenia Viral Run dla biegnącego gracza (ViralRunService)
	"CloudClimbLeave", -- klient -> serwer: () przerwij Cloud Climb i wróć na wyspę (CloudClimbService)
	"ViralRunAction", -- klient -> serwer: (action: "Enter") zapłać za wejście i zacznij Viral Run (ViralRunService)
	"ServerMoment", -- (moment: { Kind: "Secret"|"MegaLuck", Seconds, UserId?, Name?, Id?, Mutation?, CrateId?, Mult?, LuckSeconds? }) chwila dla całego serwera (CrateEventService -> UI/ServerMoments)
	"BossAttack", -- (attack: { Kind: "Phones"|"Flash"|"Flop"|"Low", At: number (server time), Spots?, Dir?, Ends? }) boss serwera zaczyna atak, wzory w Shared/BossPlan (BossService -> UI/Boss)
	"VolcanoThrow", -- (throw: { Kind: "Crate"|"Bomb", From: Vector3, To: Vector3, At: number, Land: number (server time), CrateId? }) coś wyleciało z wulkanu (VolcanoService -> UI/Volcano)
	"DinoNestCaught", -- (at: Vector3) T-Rex kogoś przyłapał (DinoNestService -> UI/DinoNest)
	"BombBoom", -- (at: Vector3, kind: "Vault"|"Burst"|"Oops") wybuch bomby: w skarbiec / skarbiec pęka / w rękach (BombRunService -> UI/BombRun)
	"HotelFx", -- (kind: "Hit"|"Left"|"Bank", gold: number, crates: number?, crown: boolean?) złota winda: wpadka (gold = strata), za drzwiami, zjazd z łupem (VipHotelService -> UI/VipHotel)
	"RaceQuit", -- klient -> serwer: () przerwij wyścig (RaceService)
	"RaceResult", -- serwer -> klient: ({ Track, Class, Time, Old?, Medal?, Cash, Fame, Place, Of, Win, Record }) koniec wyścigu (UI/Race)
	"HiddenRoom", -- (kind: "Go"|"Stay"|"In"|"Out", roomId: string, cash: number?) ukryte pokoje: ściemnienie ekranu i karta (HiddenRoomService -> UI/HiddenRooms)
	"GoldenPhoneFound", -- (phoneId: string, cash: number) gracz znalazł ukryty złoty telefon (GoldenPhoneService -> UI/GoldenPhones)
	"TitleAction", -- klient -> serwer: ("Wear", titleId?) | ("Look") śmieszny tytuł nad głową (TitleService, Shared/Titles)
	"MountAction", -- klient -> serwer: ("Buy", mountId) | ("Ride", mountId) | ("Off") wierzchowce (MountService, Shared/Mounts)
	"PrankFx", -- serwer -> wszyscy: (kind: "Throw"|"Fart"|"Kick"|"Pie"|"Pop"|"Paper", at: Vector3, victimUserId: number, fromUserId: number) psikus zadziałał (PrankService -> UI/Pranks)
	"PrankAction", -- klient -> serwer: ("Use", prankId) | ("Busy", on) trwa scena albo samouczek | ("Opt", off) wyłącz psikusy (PrankService, Shared/Pranks)
	"HiddenTrophyFound", -- (id: string, cash: number, count: number) ukryte trofeum z Shared/HiddenTrophies (HiddenTrophyService -> UI/HiddenTrophies)
	"FishState", -- serwer -> klient: (state: { Phase: "Wait"|"Bite"|"Reel"|"Caught"|"Lost"|"Idle", ... }) łowienie w chmurach (CloudFishingService -> UI/CloudFishing)
	"FishAction", -- klient -> serwer: (action: "Cast"|"Tap"|"Stop"|"BuyRod", arg: number?) Tap(czas serwera), BuyRod(poziom) (CloudFishingService)
	"AquariumAction", -- klient -> serwer: ("Toggle"|"Rename", catchId) | ("Tap"|"Feed", ownerUserId, x) akwarium w bazie (AquariumService, Shared/Aquarium)
	"FeedState", -- (state: { Kind: "All", Posts, Liked, Said } | { Kind: "Post", Post } | { Kind: "Update", Id, Likes, LikedBy?, Comment? }) apka HONKLE w telefonie, tylko do graczy z otwartym telefonem (FeedService -> UI/Feed)
	"DramaState", -- (state: { Phase: "Start", Drama, A, B, Until } | { Phase: "Result", Drama, Choice, Good, Reward: "Buzz"|"Tip"|"Cloud", Tip? } | { Phase: "Over" }) drama influencerów w bazie (DramaService -> UI/Drama)
	"SponsorCall", -- (call: { Phase: "Ring"|"Talk"|"Deal"|"HungUp"|"End", InfluencerId, Mutation, Brand, Step, Offer, Next?, Risk?, Until }) telefon od sponsora (SponsorService -> UI/SponsorPhone)
	"WorldNumber", -- (influencerId: string, number: number) która to sztuka na świecie (WorldCountService -> UI/WorldNumber)
	"CommunityPrompt", -- (groupId: number) pokaż okno dołączania do społeczności (CommunityService -> UI/Community)
	-- klient -> serwer
	"FeedAction", -- (action: "Open"|"Close"|"Like"|"Comment", postId: number?) telefon z HONKLE; komentarz to gotowy tekst losowany na serwerze (UI/Feed -> FeedService)
	"DramaAction", -- (action: "Ready"|"Pick"|"Skip", choice: number?) drama influencerów; losowanie jest na serwerze (UI/Drama -> DramaService)
	"SponsorAction", -- (action: "Ready"|"Answer"|"Decline"|"Take"|"More", step: number?) rozmowa ze sponsorem; oferty i losowanie są na serwerze (SponsorService)
	"CommunityClaim", -- () gracz zamknął okno dołączania; serwer sam sprawdza członkostwo (CommunityService)
	"BuyCrate", -- (crateId: string)
	"BossJoin", -- () teleport na arenę bossa serwera, tylko przed walką i w jej trakcie (UI/Boss -> BossService)
	"BooHit", -- (beat: number, window: number) klepnięty duch na Boo Hollow (UI/BooBash -> BooBashService)
	"IceClick", -- (block: Model) kliknięcie w bryłę lodu (UI/IceBlocks -> IceBlockService)
	"CollectCash", -- ()
	"SellInfluencer", -- (uid: string)
	"ToggleLock", -- ()
	"GoHome", -- (where: "Crew"?) przycisk BASE: teleport do własnej bazy ("Crew" = do wspólnej bazy ekipy); serwer odsyła klientowi ("Guide", basePos: Vector3), gdy gracz ma łup albo prowadzi i ma dostać ścieżkę zamiast teleportu (HomeService)
	"BuyVehicle", -- (vehicleId: string)
	"SpawnVehicle", -- (vehicleId: string)
	"PaintVehicle", -- (vehicleId: string, paint: { Body: string?, Accent: string?, Rims: string?, Glow: string? }) color ids from Shared/VehiclePaint; nil = stock (VehicleService)
	"BuyWeapon", -- (weaponId: string)
	"WeaponAction", -- (weaponId: string, action: string, payload: any?) bronie z polem Module (src/server/Weapons)
	"WeaponFx", -- serwer -> klient: (weaponId: string | "Core", kind: string, attackerUserId: number (0 = nikt), data: any?) efekty broni (UI/Weapons, src/client/Weapons)
	"PromptPurchase", -- (kind: "Pass"|"Product", key: string)
	"Rebirth", -- () zacznij rebirth (RebirthService)
	"RebirthFx", -- serwer -> wszyscy: (userId: number, phase: "Charge"|"Boom"|"Cancel", info: { Pos: Vector3, BoomAt: number (server time), Count: number, Color: Color3 }?) unoszenie i wybuch (UI/RebirthFx)
	"SetFavorite", -- (uid: string, on: boolean) ulubiony = nie do ukradzenia, limit snapshot.FavoriteLimit
	"ClaimDaily", -- () odbiera dzienną nagrodę (RewardService)
	"ClaimPlaytime", -- (index: number) odbiera nagrodę za czas gry
	"TutorialSkip", -- () pomija samouczek
	"RewardsUIReady", -- () klient ma UI nagród; serwer nie odbiera ich automatycznie
	"Emote", -- (id: string?) zacznij emotkę z Shared/Emotes, nil = koniec (EmoteService)
	"PetCat", -- (ownerUserId: number) gracz pogłaskał kota z czyjejś bazy (BaseCats.client -> HiddenTrophyService)
	"TrophyPoke", -- () 10 kliknięć w zablokowane ukryte trofeum (UI/HiddenTrophies -> HiddenTrophyService)
	"Horn", -- () klakson auta, którym gracz kieruje (AudioService)
	"SetHorn", -- (hornId: string) wybór klaksonu z Shared/Horns, zapis w data.Horn (AudioService)
	"RadioTune", -- (stationId: string | "off") stacja radia we własnym aucie, w którym gracz siedzi, zapis w data.Radio (RadioService, Shared/Radio)
	"SaveSettings", -- (settings: { MusicMuted: boolean?, SfxMuted: boolean?, MusicVolume: number?, SfxVolume: number? }) persist audio settings (DataService)
	"MenuSeen", -- (memory: { [MenuList id]: 1 seen | 2 opened }) which Menu tiles are not new any more (DataService, Settings.Menu)
	"VehicleAction", -- (action: "Ability"|"Handbrake", active: boolean) the car's ability (Config.VehicleAbilities) and drift handbrake (VehicleService)
	"OpenBaseCrate", -- (padIndex: number) open a ready crate on player's base unboxing pad (CrateService)
	"DevCommand", -- (cmd: string, arg1: any?, arg2: any?) temporary Studio/Creator dev console (DevService)
	"CrateCutsceneDone", -- (uid: string?) client finished/skipped FIFA crate cutscene; clears server opening lock early (CrateService)
	"TradeAction", -- (action: "Request"|"Respond"|"SetOffer"|"Accept"|"Cancel", arg: any, arg2: any?) wymiana influencerów (TradeService)
	"CoopAction", -- klient -> serwer: (action: "Invite"|"Respond"|"Leave"|"Kick"|"ChipIn"|"Lock", arg: any?, arg2: any?) wspólna baza: Invite(userId), Respond(hostUserId, accept), Kick(userId), ChipIn(on) (CoopService)
	"CoopInvite", -- serwer -> klient: (hostUserId: number, hostName: string, expiresIn: number) zaproszenie do ekipy
	"TradeRequest", -- serwer -> klient: (fromUserId: number, fromName: string, expiresIn: number) zaproszenie do wymiany
	"InviteAction", -- (action: "PromptSent"|"Claim", arg: number|string) zaproszenia znajomych: zgłoszenie wysłania zaproszenia / otwarcie skrzynki z nagród (InviteService)
	"ClaimMission", -- (kind: "Daily"|"DailyBonus"|"Story"|"Pending"|"All", index: number?) odbiera nagrodę za misję; "All" = wszystko naraz, skrzynki bez scenek (MissionService)
	"BattlePassAction", -- klient -> serwer: (action: "Claim"|"ClaimAll"|"ClaimBonus"|"ClaimOld"|"Equip", arg: any?, arg2: any?) Claim("Free"|"Paid", level), Equip(slot, cosmeticId?) (BattlePassService)
	"BattlePassEvent", -- serwer -> klient: (info: { Points: number, Reason: string, Level: number, Before: number }) zdobyty Clout / nowy poziom passa
	"BlackMarketState", -- serwer -> klient: (state: { Active, EndsAt, NextAt, Position?, Mood, Offers = {{ Slot, Id, Price, Stock, MaxStock, Bought }} }, openShop: boolean?) czarny rynek (BlackMarketService)
	"BlackMarketBuy", -- klient -> serwer: (slot: number) kup ofertę dealera
	"DomainAction", -- klient -> serwer: (action: "Toggle"|"Challenge"|"Respond"|"Tap", arg: any?, arg2: any?) Domain Clash (DomainClashService): Toggle = otwórz/zamknij domenę, Challenge(targetUserId), Respond(fromUserId, accept), Tap = jedno tapnięcie w clashu
	"DomainChallenge", -- serwer -> klient: (fromUserId: number, fromName: string, expiresIn: number) wyzwanie na Domain Clash
	"DomainClashState", -- serwer -> wszyscy: (state: { Id, Phase: "Intro"|"Fight"|"End", A, B = { UserId, Name, Level }, Bar: number (-1..1, >0 = A wygrywa), StartsAt, EndsAt (server time), Winner: number? (UserId, 0 = remis), Rewards: { [userIdString]: { Fame, Cash } }? })
	"TowerAction", -- klient -> serwer: (action: "Open"|"Start"|"Resume"|"Continue"|"Leave"|"Speed"|"Upgrade", arg: any?, arg2: any?) Wieża Fame (TowerService): Start(uid, fromFloorOne: boolean?), Speed(1|2), Upgrade(key)
	"TowerState", -- serwer -> klient: (state: { Phase: "Menu"|"Fight"|"Lost", Open: boolean?, Meta, Fight?, Cleared?, Lost?, Summary? }) opis pól w TowerService
	"TradeUp", -- klient -> serwer: (crateId: string, rarity: string, picks: { [uid]: number }) TradeUp.Cost influencerów -> 1 rzadszy z tej samej skrzynki; serwer -> klient: (result: { Id, Mutation, Rarity, IsNew, Stars, StarUp, Cash }?) nil = odmowa (TradeUpService)
	"FusionAction", -- klient -> serwer: ("Put", side: "A"|"B", uid) influencer z listy do maszyny; serwer -> klient: ("Pick", side, uid z drugiej tuby?) pokaż listę (FusionService)
	"FusionShow", -- serwer -> wszyscy: ({ UserId, Machine: Model, At: number (server time), A, B = { Id, Mutation }, Result = { Id, Mutation, Rarity, Copies, IsNew, Cash } }) scena fuzji (UI/Fusion)
	"PoliceResult", -- serwer -> klient: ({ Kind: "Caught"|"Escaped"|"Off", Level, Seconds, Cash, Fame? }) koniec pościgu (PoliceService, UI/Police)
	"RedButtonFx", -- serwer -> wszyscy: (gagId: string, seed: number, moved: { userId }, presserId: number) ktoś nacisnął DO NOT PRESS na hubie (RedButtonService -> RedButton.client)
	"ShameFx", -- serwer -> wszyscy: (kind: id gagu z ShamePlan.Gags | "excuse" | "doodle", slot: number, userId: number, text: string) Ściana Wstydu (ShameService -> WallOfShame.client)
	"FoodAction", -- klient -> serwer: (dishId) zamówienie w food trucku na hubie (FoodService, Shared/WeirdFood)
	"DisguiseAction", -- klient -> serwer: ("Buy", id) | ("Wear", id | nil) przebranie za przedmiot (DisguiseService, Shared/Disguises)
	"FireworkAction", -- klient -> serwer: ("Buy"|"Launch", id) fajerwerki (FireworkService, Shared/Fireworks)
	"FireworkLaunch", -- serwer -> wszyscy: ({ Id, Feet: Vector3, Look: Vector3, At: number (server time), UserId }) ktoś odpalił fajerwerk (UI/Fireworks)
	"Vacation", -- klient -> serwer: ("Send", uid, destId) | ("Unpack", uid) | ("Recall", uid); serwer -> klient: ("Unpacked", { Id, Mutation, Dest, Souvenir, New, Cash, Crate? }) wakacje influencerów (VacationService, Shared/Vacations)
	"ClosetAction", -- klient -> serwer: ("Buy", itemId, uid?) | ("Wear", uid, slot: "Hat"|"Face"|"Buddy", itemId | nil) stroje influencerów (ClosetService, Shared/Closet)
	"Concert", -- klient -> serwer: ("Book", uids: { string }, seed: number) | ("Join") | ("Throw", kind: "Rose"|"Tomato"); serwer -> klient: ("Open") pokaż okno | ("Throw", userId, kind, target: number) lot do członka zespołu (ConcertService)
	"Roast", -- klient -> serwer: ("Open"|"Npc"|"Answer", uid) wejście do bitwy na roasty | ("Pick", 1..3) | ("Cheer", "A"|"B") | ("Leave"); serwer -> klient: ("Open") pokaż okno (RoastService)
	"TradeState", -- serwer -> klient: (state: { Id, Partner = {UserId, Name}, Mine = {record}, Theirs = {record}, MyAccept, TheirAccept, Countdown? }?) nil = wymiana zamknięta
}

Remotes.FunctionNames = {
	"GetSnapshot", -- () -> PlayerSnapshot
	"RedeemCode", -- (code: string) -> (ok: boolean, message: string) kody z Config.Codes (CodeService)
}

local function folder(): Folder
	if RunService:IsServer() then
		local f = ReplicatedStorage:FindFirstChild("Remotes") :: Folder?
		if not f then
			local nf = Instance.new("Folder")
			nf.Name = "Remotes"
			nf.Parent = ReplicatedStorage
			f = nf
		end
		return f :: Folder
	end
	return ReplicatedStorage:WaitForChild("Remotes") :: Folder
end

function Remotes.Init()
	assert(RunService:IsServer(), "Remotes.Init only on server")
	local f = folder()
	for _, name in Remotes.EventNames do
		if not f:FindFirstChild(name) then
			local e = Instance.new("RemoteEvent")
			e.Name = name
			e.Parent = f
		end
	end
	for _, name in Remotes.FunctionNames do
		if not f:FindFirstChild(name) then
			local e = Instance.new("RemoteFunction")
			e.Name = name
			e.Parent = f
		end
	end
end

function Remotes.Event(name: string): RemoteEvent
	return folder():WaitForChild(name) :: RemoteEvent
end

function Remotes.Function(name: string): RemoteFunction
	return folder():WaitForChild(name) :: RemoteFunction
end

return Remotes
