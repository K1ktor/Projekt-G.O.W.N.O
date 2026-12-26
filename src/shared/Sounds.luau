--!nonstrict
-- Sounds (owner: Bindziarz / sound thread). ONE place for every sound effect in the game.
-- Music is NOT here (see Music.client.luau / MusicConfig, owner Beethoven).
--
-- Why asset ids: the live Roblox client ships only ~11 files in rbxasset://sounds
-- (action_*.mp3, impact_explosion_03.mp3, impact_water.mp3, oof.ogg, ouch.ogg, volume_slider.ogg).
-- Old paths like clickfast.wav / electronicpingshort.wav / victory.wav / swordlunge.wav are GONE and play silence.
-- All ids below are public Creator Store audio uploaded by Roblox, Roblox Resources, Pro Sound Effects or APM
-- (licensed for use in Roblox experiences). Swap any id here and the whole game follows.
--
-- API (works on server and client; every function accepts . or : call style):
--   Sounds.Play(key, opts?)                 -- 2D (client only; on server it is ignored)
--   Sounds.PlayAt(key, where, opts?) -> Sound? -- 3D at Vector3 / BasePart / Attachment (server = everyone nearby hears it)
--   Sounds.Attach(key, part, opts?) -> Sound   -- looping/positional sound parented to part (caller controls :Play/:Stop)
--   Sounds.Fix(sound)                        -- remap dead legacy rbxasset ids + put into SFX group
--   Sounds.Group() -> SoundGroup             -- SoundService.SFX (settings panel mutes it locally)
-- opts = { Volume?, Pitch?, MaxDistance?, Duration? (stop after N s), NoJitter? }
local SoundService = game:GetService("SoundService")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")

local Sounds = {}

local function rbx(id: number): string
	return "rbxassetid://" .. tostring(id)
end

-- Id, Volume (default), Pitch (default), Jitter (random pitch +-), Dist (RollOffMaxDistance), Dur (auto stop), Loop
Sounds.Library = {
	-- UI (Roblox official UI pack)
	Click = { Id = rbx(15675059323), Volume = 0.5 }, -- Roblox_UI_Bright_Click
	Tick = { Id = rbx(15675032796), Volume = 0.35 }, -- Roblox_UI_Small_Click (crate reel)
	WheelTick = { Id = rbx(15675032796), Volume = 0.6 }, -- same click, louder: trade-up wheel ratchet
	Hover = { Id = rbx(10066931761), Volume = 0.25 }, -- RBLX UI Hover 01
	Select = { Id = rbx(10066968815), Volume = 0.5 }, -- RBLX UI Select 02
	Back = { Id = rbx(10066914500), Volume = 0.5 }, -- RBLX UI Back
	Purchase = { Id = rbx(10066947742), Volume = 0.6 }, -- RBLX UI Purchase
	Error = { Id = rbx(10066926605), Volume = 0.45 }, -- RBLX UI Delete
	Whoosh = { Id = rbx(15675024286), Volume = 0.45, Jitter = 0.08 }, -- Roblox_UI_Whoosh_01
	Notify = { Id = rbx(15675055424), Volume = 0.45 }, -- Roblox_UI_Cute_Pop
	PhoneRing = { Layers = { { "Notify", 0, 1.5, 0.6 }, { "Notify", 0.12, 1.8, 0.6 }, { "Notify", 0.24, 1.5, 0.6 }, { "Notify", 0.36, 1.8, 0.6 } } }, -- a brand is calling (UI/SponsorPhone)
	GoldenPhoneRing = { Layers = { { "Notify", 0, 2, 0.5 }, { "Notify", 0.1, 2.4, 0.5 }, { "Notify", 0.3, 2, 0.5 }, { "Notify", 0.4, 2.4, 0.5 } }, Dist = 55 }, -- a hidden golden phone is close (UI/GoldenPhones)
	Announce = { Id = rbx(15675043410), Volume = 0.6 }, -- Roblox_UI_Tonal_Stinger
	Camera = { Id = rbx(10066921516), Volume = 0.5 }, -- RBLX UI Camera

	-- Rewards (crate reveal tiers, unlocks, rebirth)
	WinRare = { Id = rbx(9117885457), Volume = 0.6 }, -- Power Up Sweeteners 1
	WinEpic = { Id = rbx(9117886786), Volume = 0.7 }, -- Power Up Sweeteners 17
	WinLegendary = { Id = rbx(1836860398), Volume = 0.6, Dur = 4 }, -- APM "Winning Spirit" sting
	-- Influencer drop jingles (Legendary+). Pick them with Sounds.DropKey(rarityOrder). Both hit at full loudness
	-- within 0.2 s, so start them exactly on the reveal. NoJitter: random pitch makes a melody sound out of tune.
	DropLegendary = { Id = rbx(133000497392138), Volume = 0.8, NoJitter = true }, -- APM "Kinetic Victory" sting (cinematic hybrid hit)
	DropMythic = { Id = rbx(120558599391303), Volume = 0.9, Dur = 5.2, NoJitter = true }, -- APM "Wings of Destiny" sting 1 (heroic brass), Mythic and up
	Unlock = { Id = rbx(9117887138), Volume = 0.6 }, -- Power Up Sweeteners 3
	Rebirth = { Id = rbx(9117888197), Volume = 0.7 }, -- Power Up Sweeteners 12
	StealSuccess = { Id = rbx(9045298695), Volume = 0.6, Dur = 4 }, -- APM "Crack The Safe" sting

	-- Money
	Cash = { Id = rbx(9113728042), Volume = 0.7, Jitter = 0.05, Dist = 80 }, -- Cash Register 1
	Coins = { Id = rbx(9113849492), Volume = 0.6, Jitter = 0.1, Dist = 60 }, -- Coins Or Keys Jingle 6

	-- Tycoon
	Build = { Id = rbx(9114756916), Volume = 0.6, Jitter = 0.06, Dist = 90 }, -- Hammer Nail Into Wood
	BuildDone = { Id = rbx(9117886560), Volume = 0.6, Dist = 90 }, -- Power Up Sweeteners 15
	Lock = { Id = rbx(9118068265), Volume = 0.6, Dist = 90 }, -- Reactor Ignition Large Electrical Zaps 3
	Denied = { Id = rbx(9119594871), Volume = 0.5, Dist = 60 }, -- Static Zap Body Two Buzzy Impacts

	-- Stealing / loot
	StealHold = { Id = rbx(15675046931), Volume = 0.5, Dist = 40 }, -- Roblox_UI_Sweep
	StealGrab = { Id = rbx(9116405618), Volume = 0.8, Dist = 90 }, -- Magic Poofs Short Breathy Bursts
	Alarm = { Id = rbx(9125709757), Volume = 0.55, Dur = 2.2, Dist = 160 }, -- Neutral Zone Alarm (siren)
	AlarmBeep = { Id = rbx(9125709757), Volume = 0.45, Dur = 0.5 }, -- same siren, short cut (UI alert loop)
	LootDrop = { Id = rbx(9125509503), Volume = 0.8, Dist = 100 }, -- Drop Bronze Gear Giant Coin
	LootPickup = { Id = rbx(9117885276), Volume = 0.7, Dist = 70 }, -- Power Up Sweeteners 14
	Robbed = { Id = rbx(10066914500), Volume = 0.6, Pitch = 0.6 }, -- Back, pitched down = sad

	-- Combat
	Swing = { Id = rbx(9120728815), Volume = 0.6, Jitter = 0.1, Dist = 70 }, -- Whoosh Heavy Punches 1
	Hit = { Id = rbx(9117969717), Volume = 0.8, Jitter = 0.1, Dist = 90 }, -- Punch Kit Beefy Hit 3
	HeavyHit = { Id = rbx(9125672726), Volume = 0.8, Jitter = 0.06, Dist = 110 }, -- Sledge Hammer metal impact
	Shot = { Id = rbx(9114277757), Volume = 0.55, Jitter = 0.1, Dist = 140 }, -- Electric Zaps 12
	Zap = { Id = rbx(9120984892), Volume = 0.7, Dist = 140 }, -- Zap High Pitch Glassy (turret laser)
	Boom = { Id = rbx(9117969584), Volume = 1, Pitch = 0.45, Dist = 220 }, -- Beefy Hit pitched way down = bass layer
	Explosion = { Id = "rbxasset://sounds/impact_explosion_03.mp3", Volume = 0.9, Dist = 250 },
	Oof = { Id = "rbxasset://sounds/oof.ogg", Volume = 0.7, Jitter = 0.08, Dist = 80 },
	Ouch = { Id = "rbxasset://sounds/ouch.ogg", Volume = 0.6, Jitter = 0.08, Dist = 80 },
	Equip = { Id = rbx(10066968815), Volume = 0.4, Pitch = 0.8 },

	-- Vehicles
	Engine = { Id = rbx(80317022777602), Volume = 0.35, Loop = true, Dist = 120, NoJitter = true }, -- Car-Engine-Loop (Roblox Resources)
	Horn = { Id = rbx(9120382641), Volume = 0.8, Dist = 200, Dur = 1.2 }, -- Vehicle Horn 1
	TruckHorn = { Id = rbx(9114661361), Volume = 0.9, Dist = 240, Dur = 1.4 }, -- Greyhound Bus Horn
	-- Horns picked in the Garage (Shared/Horns). Layer = { key, delay, pitch, volume, cut after N s }
	HornClown = { Layers = { { "Horn", 0, 1.9, 0.7, 0.12 }, { "Horn", 0.34, 1.45, 0.7, 0.2 } }, Dist = 200, NoJitter = true },
	HornDuck = { Layers = { { "Notify", 0, 2.4, 0.9 }, { "Horn", 0, 2.7, 0.3, 0.06 }, { "Notify", 0.3, 1.9, 0.9 }, { "Horn", 0.3, 2.3, 0.3, 0.06 } }, Dist = 180 },
	HornTiny = { Layers = { { "Horn", 0, 2.6, 0.6, 0.25 } }, Dist = 180 },
	HornShip = { Layers = { { "TruckHorn", 0, 0.5, 1, 1.5 }, { "TruckHorn", 0, 0.38, 0.7, 1.5 } }, Dist = 220 },
	HornFart = { Layers = { { "TruckHorn", 0, 0.34, 1, 0.2 }, { "TruckHorn", 0.27, 0.42, 0.9, 0.1 }, { "TruckHorn", 0.46, 0.27, 1, 0.45 } }, Dist = 200 },
	HornFanfare = { Layers = { { "Horn", 0, 1, 0.7, 0.08 }, { "Horn", 0.26, 1, 0.7, 0.08 }, { "Horn", 0.52, 1.2, 0.7, 0.08 }, { "Horn", 0.78, 1.5, 0.7, 0.5 } }, Dist = 200, NoJitter = true },
	HornDisaster = { Layers = { { "Horn", 0, 1, 0.7, 0.2 }, { "Horn", 0.38, 0.89, 0.7, 0.2 }, { "Horn", 0.76, 0.75, 0.8, 0.7 } }, Dist = 200, NoJitter = true }, -- slides down = sad fail
	HornOof = { Layers = { { "Oof", 0, 1, 0.8 }, { "Oof", 0.3, 1.3, 0.8 }, { "Oof", 0.6, 1.7, 0.8 } }, Dist = 180 },
	HornRich = { Layers = { { "Cash", 0, 1.2, 0.8 }, { "Coins", 0.3, 1.3, 0.7 } }, Dist = 180 },
	HornLaser = { Layers = { { "Zap", 0, 1.7, 0.6 }, { "Zap", 0.18, 1.3, 0.6 }, { "Zap", 0.36, 0.9, 0.7 } }, Dist = 180 },
	Crash = { Id = rbx(9125669515), Volume = 0.8, Jitter = 0.1, Dist = 150 }, -- Metal crowbar impact
	Skid = { Id = rbx(9126104015), Volume = 0.5, Dist = 120, Dur = 1.5 }, -- Tire Chirp short skid
	CarSpawn = { Id = rbx(9116405618), Volume = 0.6, Pitch = 1.2, Dist = 80 }, -- Magic poof
	CargoLoad = { Id = rbx(9117973587), Volume = 0.8, Dist = 90 }, -- Punch Wood Box 1 (thunk onto trailer)
	CargoUnload = { Id = rbx(9113849492), Volume = 0.7, Dist = 90 }, -- coins jingle

	-- Map crates
	CratePickup = { Id = rbx(9117885276), Volume = 0.7, Dist = 100 }, -- Power Up Sweeteners 14
	CrateHum = { Id = rbx(9125636862), Volume = 0.12, Loop = true, Dist = 45, NoJitter = true }, -- Magic Glow Constant Sizzling
	SupplyHum = { Id = rbx(9125636862), Volume = 0.35, Loop = true, Dist = 140, NoJitter = true, Pitch = 0.8 },
	SandWind = { Id = rbx(9125636862), Volume = 0.5, Loop = true, NoJitter = true, Pitch = 0.4, Dist = 200 }, -- the same sizzle slowed down = hissing sand
	CrateOpen = { Layers = { { "StealGrab", 0, 1.1, 0.6 }, { "Coins", 0.08, 1.3, 0.5 } } },
	CrateDeliver = { Layers = { { "CargoLoad", 0, 0.95, 0.8 }, { "Coins", 0.08, 1.15, 0.55 } }, Dist = 110 },
	CrateReady = { Layers = { { "Unlock", 0, 1.1, 0.65 }, { "WinRare", 0.12, 1.15, 0.65 } }, Dist = 140 },

	-- Vehicle stunts / props
	JumpLaunch = { Id = rbx(15675024286), Volume = 0.6, Pitch = 0.7, Dist = 120 }, -- whoosh, low
	Land = { Id = rbx(9117969584), Volume = 0.8, Pitch = 0.6, Jitter = 0.08, Dist = 140 }, -- thud
	PropFly = { Id = rbx(15675024286), Volume = 0.5, Pitch = 0.85, Jitter = 0.15, Dist = 100 },
	Smash = { Layers = { { "Crash", 0, 1.1, 0.8 }, { "Boom", 0.02, 1.3, 0.6 }, { "PropFly", 0.05, 1, 0.5 } } },
	Firework = { Layers = { { "Whoosh", 0, 1.6, 0.6 }, { "Explosion", 0.45, 1.5, 0.7 }, { "Coins", 0.55, 1.9, 0.6 } } },

	-- bought fireworks and the New Year show (UI/FireworkSky, 2D with its own falloff)
	FireworkRise = { Layers = { { "Whoosh", 0, 1.6, 0.6 } } },
	FireworkBurst = { Layers = { { "Explosion", 0, 1.5, 0.7 }, { "Coins", 0.1, 1.9, 0.5 } } },

	-- Progression
	XP = { Id = rbx(15675032796), Volume = 0.25, Pitch = 1.5 },
	LevelUp = { Layers = { { "Unlock", 0, 1, 0.7 }, { "Announce", 0.15, 1.2, 0.6 } } },
	TitleUnlock = { Layers = { { "WinEpic", 0, 1, 0.7 }, { "Announce", 0.2, 0.9, 0.6 } } },
	ZoneLocked = { Layers = { { "Denied", 0, 1, 0.5 }, { "Error", 0.05, 0.9, 0.5 } } },
	ZoneEnter = { Id = rbx(15675043410), Volume = 0.5, Pitch = 0.85 }, -- tonal stinger, new biome

	-- Influencer battles (Fame Tower, Domain Clash)
	BattleStart = { Layers = { { "Announce", 0, 0.8, 0.7 }, { "AlarmBeep", 0.1, 1.3, 0.4 } } },
	Summon = { Layers = { { "StealGrab", 0, 0.9, 0.7 }, { "Unlock", 0.1, 1.2, 0.5 } } },
	BattleHit = { Id = rbx(9117969717), Volume = 0.8, Jitter = 0.12, Dist = 120 },
	BattleCrit = { Layers = { { "HeavyHit", 0, 1, 0.8 }, { "Zap", 0.03, 1.2, 0.6 } } },
	BattleSpecial = { Layers = { { "Zap", 0, 0.8, 0.7 }, { "Boom", 0.1, 1, 0.7 } } },
	BattleFaint = { Layers = { { "Oof", 0, 0.8, 0.7 }, { "Robbed", 0.1, 1, 0.5 } } },
	BattleWin = { Id = rbx(1836860398), Volume = 0.6, Dur = 4 },
	BattleLose = { Id = rbx(10066914500), Volume = 0.6, Pitch = 0.5 },
	RankUp = { Layers = { { "WinRare", 0, 1.1, 0.7 }, { "Announce", 0.12, 1.35, 0.65 }, { "Coins", 0.22, 1.4, 0.45 } }, Dist = 140 },

	-- Weapons (layers of the sounds above)
	SpamShot = { Layers = { { "Notify", 0, 1.7, 0.35 }, { "Shot", 0, 1.6, 0.2 } }, Dist = 110 },
	SniperShot = { Layers = { { "Camera", 0, 1, 0.9 }, { "Boom", 0.02, 1.8, 0.7 } }, Dist = 260 },
	ConfettiShot = { Layers = { { "Boom", 0, 1.9, 0.8 }, { "Coins", 0.05, 1.8, 0.5 } }, Dist = 150 },
	FreezeZap = { Layers = { { "Zap", 0, 1.35, 0.7 }, { "StealGrab", 0.04, 1.4, 0.4 } }, Dist = 140 },
	MegaphoneBlast = { Layers = { { "Horn", 0, 0.7, 0.8 }, { "Boom", 0, 1.2, 0.8 } }, Dist = 180 },
	RocketLaunch = { Layers = { { "Boom", 0, 1.5, 0.7 }, { "JumpLaunch", 0.03, 1, 0.8 } }, Dist = 180 },
	DroneLaunch = { Layers = { { "Whoosh", 0, 1.7, 0.5 }, { "Tick", 0.05, 1.4, 0.4 } }, Dist = 90 },
	RebirthCharge = { Layers = { { "Lock", 0, 0.6, 0.7 }, { "StealHold", 0.6, 0.7, 0.6 }, { "Lock", 1.6, 0.9, 0.8 }, { "BeamCharge", 2.6, 1.2, 0.8 } }, Dist = 220 },
	RebirthBoom = { Layers = { { "Explosion", 0, 0.6, 1 }, { "Boom", 0, 0.8, 1 }, { "Boom", 0.12, 0.5, 0.9 }, { "Firework", 0.5, 1, 0.8 } } }, -- 2D, whole server
	BeamCharge = { Layers = { { "Lock", 0, 1.5, 0.6 }, { "StealHold", 0, 0.8, 0.6 } }, Dist = 160 },
	BeamFire = { Layers = { { "Zap", 0, 0.6, 0.9 }, { "Boom", 0, 0.9, 1 } }, Dist = 240 },
	TrapPlace = { Layers = { { "Click", 0, 0.8, 0.6 }, { "CargoLoad", 0.02, 1.3, 0.4 } }, Dist = 60 },
	TrapSnap = { Layers = { { "HeavyHit", 0, 1.3, 0.8 }, { "Notify", 0.08, 0.7, 0.6 } }, Dist = 110 },

	-- Frost Peaks ice blocks
	IceHit = { Layers = { { "HeavyHit", 0, 1.5, 0.5 }, { "Zap", 0, 1.7, 0.2 } }, Dist = 90 },
	IceCrack = { Layers = { { "HeavyHit", 0, 1.1, 0.8 }, { "Zap", 0.03, 1.4, 0.5 } }, Dist = 120 },
	IceShatter = { Layers = { { "Smash", 0, 1.3, 0.8 }, { "Zap", 0.02, 1.6, 0.7 }, { "Coins", 0.12, 1.8, 0.6 } }, Dist = 170 },

	-- side island mini-games (DinoNest, ColorCrunch, SwampSoup, BombRun, BooBash, StarHop)
	RexGrowl = { Layers = { { "TruckHorn", 0, 0.32, 0.5 }, { "Boom", 0.05, 0.9, 0.4 } }, Dist = 200 }, -- a truck horn slowed down = deep growl
	RexRoar = { Layers = { { "TruckHorn", 0, 0.45, 0.9 }, { "Horn", 0.04, 0.4, 0.6 }, { "Boom", 0, 0.8, 0.9 } }, Dist = 300 },
	MudrickShout = { Layers = { { "Horn", 0, 0.38, 0.7 }, { "TruckHorn", 0.03, 0.55, 0.45 } }, Dist = 260 },
	MudrickBurp = { Layers = { { "TruckHorn", 0, 0.28, 0.9 }, { "Boom", 0.1, 1.4, 0.4 }, { "Coins", 0.5, 1.1, 0.6 } }, Dist = 260 },
	SoupSplash = { Layers = { { "Land", 0, 1.5, 0.5 }, { "LootDrop", 0.05, 0.7, 0.4 } }, Dist = 130 },
	FuseLit = { Layers = { { "Zap", 0, 1.7, 0.4 }, { "StealGrab", 0.05, 1.3, 0.6 } }, Dist = 90 },
	BombBoom = { Layers = { { "Explosion", 0, 1, 0.8 }, { "Boom", 0, 1, 0.7 } }, Dist = 260 },
	VaultBurst = { Layers = { { "Explosion", 0, 0.75, 1 }, { "Boom", 0.05, 0.8, 0.9 }, { "Crash", 0.2, 0.7, 0.7 }, { "Coins", 0.5, 1.1, 0.8 } }, Dist = 320 },
	GhostLaugh = { Layers = { { "Horn", 0, 1.7, 0.4 }, { "Horn", 0.18, 1.4, 0.4 }, { "Whoosh", 0.1, 0.6, 0.6 } }, Dist = 240 },
	GhostPop = { Layers = { { "Notify", 0, 0.7, 0.6 } } },
	GhostHit = { Layers = { { "Hit", 0, 1.5, 0.5 }, { "StealGrab", 0.02, 1.4, 0.5 } } },
	PumpkinSplat = { Layers = { { "Land", 0, 1.2, 0.8 }, { "Denied", 0.05, 0.8, 0.5 } } },
	StarGrab = { Layers = { { "Coins", 0, 1.5, 0.6 }, { "Notify", 0.02, 1.6, 0.5 } } },
	CrunchDrop = { Layers = { { "Crash", 0, 1.6, 0.4 }, { "Whoosh", 0.05, 0.7, 0.7 } }, Dist = 200 },

	-- hub toys (HubToyService, HubToys.client)
	ToyBoing = { Layers = { { "JumpLaunch", 0, 1.7, 0.6 }, { "Notify", 0.02, 0.7, 0.5 } }, Dist = 90 },
	ToyFart = { Layers = { { "TruckHorn", 0, 0.5, 0.5 }, { "TruckHorn", 0.18, 0.36, 0.5 } }, Dist = 90 }, -- a truck horn slowed down
	ToyGong = { Layers = { { "HeavyHit", 0, 0.45, 0.9 }, { "Announce", 0.02, 0.45, 1 }, { "Boom", 0, 0.7, 0.5 } }, Dist = 260 },
	BeatDrop = { Layers = { { "Boom", 0, 1.2, 0.8 }, { "Announce", 0, 1.3, 0.6 }, { "Boom", 0.4, 1.2, 0.7 }, { "Boom", 0.8, 1.2, 0.7 }, { "Zap", 0.8, 1.6, 0.3 }, { "Boom", 1.2, 1.5, 0.7 } }, Dist = 150 },
	ToyFlush = { Layers = { { "SoupSplash", 0, 1.2, 1 }, { "Boom", 0, 1.4, 0.6 }, { "JumpLaunch", 0.05, 1, 0.8 } }, Dist = 130 },

	-- DO NOT PRESS button (RedButtonService, client/RedButton)
	ButtonPress = { Layers = { { "HeavyHit", 0, 0.8, 0.5 }, { "Click", 0, 0.6, 0.9 }, { "Boom", 0.03, 1.5, 0.5 } }, Dist = 110 },
	ButtonQuack = { Layers = { { "Notify", 0, 2.4, 0.5 }, { "Horn", 0, 2.7, 0.2, 0.06 } }, Dist = 80 },
	ButtonBigQuack = { Layers = { { "Land", 0, 0.7, 1 }, { "Horn", 0.1, 1.1, 0.6, 0.25 }, { "Horn", 0.45, 0.9, 0.6, 0.35 } }, Dist = 130 },
	ButtonCricket = { Layers = { { "Tick", 0, 3, 0.4 }, { "Tick", 0.07, 3.1, 0.4 }, { "Tick", 0.14, 3, 0.4 }, { "Tick", 0.7, 3, 0.4 }, { "Tick", 0.77, 3.1, 0.4 }, { "Tick", 0.84, 3, 0.4 } }, Dist = 60 },
	ButtonStomp = { Layers = { { "Explosion", 0, 0.6, 0.6 }, { "Boom", 0, 0.7, 1 }, { "Crash", 0.05, 0.6, 0.4 } }, Dist = 180 },
	ButtonSqueak = { Layers = { { "WheelTick", 0, 2.2, 0.8 }, { "Notify", 0.05, 2.2, 0.6 } }, Dist = 80 },

	-- weird food (WeirdFood.client)
	FoodEat = { Layers = { { "Click", 0, 0.6, 0.8 }, { "Click", 0.16, 0.7, 0.8 }, { "Click", 0.32, 0.55, 0.9 }, { "Notify", 0.5, 0.7, 0.6 } }, Dist = 60 },
	FoodBurp = { Layers = { { "TruckHorn", 0, 0.3, 0.45, 0.5 } }, Dist = 70 },
	FoodFire = { Layers = { { "Whoosh", 0, 0.5, 1 }, { "SandWind", 0, 1.4, 0.5, 1.1 } }, Dist = 90 },
	FoodBawk = { Layers = { { "Horn", 0, 2.5, 0.25, 0.06 }, { "Horn", 0.12, 2.5, 0.25, 0.06 }, { "Horn", 0.26, 3, 0.35, 0.16 } }, Dist = 70 },

	-- police chase (UI/Police): two toy horns that take turns
	PoliceWee = { Layers = { { "Horn", 0, 1.9, 0.3, 0.3 } }, Dist = 170, NoJitter = true },
	PoliceWoo = { Layers = { { "Horn", 0, 1.4, 0.3, 0.3 } }, Dist = 170, NoJitter = true },
	PoliceOops = { Layers = { { "Skid", 0, 1.3, 0.7 }, { "HornClown", 0.2, 1, 0.6 } }, Dist = 150 },

	-- car radio (UI/Radio): the knob and one jingle per station
	RadioStatic = { Layers = { { "SandWind", 0, 2.2, 0.35, 0.4 }, { "Denied", 0, 1.7, 0.2 }, { "Tick", 0, 0.8, 0.8 } } },
	RadioTire = { Layers = { { "Skid", 0, 1.2, 0.4, 0.6 }, { "Boom", 0.1, 1.4, 0.35 } } },
	RadioGranny = { Layers = { { "Notify", 0, 1, 0.5 }, { "Notify", 0.22, 1.25, 0.5 }, { "Notify", 0.44, 1.5, 0.5 } } },
	RadioHamster = { Layers = { { "WheelTick", 0, 2, 0.5 }, { "WheelTick", 0.06, 2.2, 0.5 }, { "WheelTick", 0.12, 2.4, 0.5 }, { "Notify", 0.18, 2.6, 0.4 } } },
	RadioSnail = { Layers = { { "Notify", 0, 0.5, 0.6 }, { "Notify", 0.5, 0.4, 0.6 } } },
	RadioTinfoil = { Layers = { { "Zap", 0, 0.7, 0.2 }, { "Announce", 0.1, 0.55, 0.35 } } },
	RadioAds = { Layers = { { "Cash", 0, 1.15, 0.4 }, { "Coins", 0.25, 1.3, 0.3 } } },

	-- pranks (PrankService)
	PieSplat = { Layers = { { "Land", 0, 1.4, 0.7 }, { "SoupSplash", 0.02, 1.3, 0.6 } }, Dist = 90 },
	PrankPop = { Layers = { { "JumpLaunch", 0, 1.8, 0.8 }, { "HornClown", 0.1, 1, 0.8 }, { "Coins", 0.05, 1.8, 0.4 } }, Dist = 120 },
	PrankPaper = { Layers = { { "Whoosh", 0, 1.2, 0.8 }, { "Whoosh", 0.18, 1.4, 0.8 }, { "Whoosh", 0.36, 1.1, 0.8 } }, Dist = 160 },

	-- chaos minutes (client/Chaos)
	ChaosSqueak = { Layers = { { "Notify", 0, 2.6, 0.3 }, { "WheelTick", 0.01, 2.4, 0.35 } }, Dist = 55 },

	-- mounts (MountService, client/Mounts)
	MountNeigh = { Layers = { { "Notify", 0, 1.5, 0.5 }, { "Notify", 0.09, 1.9, 0.5 }, { "Notify", 0.18, 1.6, 0.5 }, { "Notify", 0.27, 1.2, 0.4 } }, Dist = 60 },
	MountCluck = { Layers = { { "Notify", 0, 0.9, 0.5 }, { "Notify", 0.12, 0.9, 0.5 }, { "Notify", 0.26, 1.5, 0.7 } }, Dist = 60 },
	MountSqueak = { Layers = { { "WheelTick", 0, 2, 0.5 }, { "WheelTick", 0.08, 2.3, 0.4 }, { "Whoosh", 0, 1.7, 0.3 } }, Dist = 50 },
	MountSneeze = { Layers = { { "Whoosh", 0, 1.8, 0.8 }, { "Land", 0.05, 1.7, 0.6 }, { "TruckHorn", 0.05, 1.9, 0.3 } }, Dist = 80 },
	MountCroak = { Layers = { { "TruckHorn", 0, 0.8, 0.25 }, { "Notify", 0.02, 0.5, 0.5 } }, Dist = 60 },
	MountSnore = { Layers = { { "Whoosh", 0, 0.5, 0.6 }, { "Whoosh", 0.7, 0.8, 0.35 } }, Dist = 45 },
	MountHum = { Layers = { { "Notify", 0, 0.7, 0.5 }, { "Notify", 0.2, 0.62, 0.5 } }, Dist = 60 },
	MountRumble = { Layers = { { "Land", 0, 0.6, 0.6 }, { "Land", 0.14, 0.7, 0.5 }, { "Land", 0.28, 0.8, 0.4 } }, Dist = 70 },

	-- hub locals (client/HubNpcs)
	NpcBonk = { Layers = { { "Hit", 0, 1.7, 0.45 }, { "Notify", 0.02, 0.6, 0.6 } }, Dist = 50 },
	NpcWhistle = { Layers = { { "Notify", 0, 2.4, 0.4 }, { "Notify", 0.09, 2.6, 0.4 }, { "Notify", 0.18, 2.4, 0.4 } }, Dist = 50 },
	NpcFeathers = { Layers = { { "StealGrab", 0, 1.3, 0.5 }, { "Whoosh", 0.03, 1.6, 0.4 } }, Dist = 50 },

	-- cloud fishing (CloudFishingService, UI/CloudFishing)
	FishCast = { Layers = { { "Whoosh", 0, 1.3, 0.6 }, { "Notify", 0.45, 0.8, 0.35 } }, Dist = 60 },
	FishBite = { Layers = { { "Land", 0, 1.8, 0.4 }, { "Notify", 0, 1.3, 0.7 }, { "Notify", 0.14, 1.6, 0.7 } }, Dist = 60 },
	FishSplash = { Layers = { { "Land", 0, 1.5, 0.5 }, { "JumpLaunch", 0.03, 1.5, 0.5 } }, Dist = 80 },
	FishTug = { Layers = { { "WheelTick", 0, 1.2, 0.6 }, { "WheelTick", 0.06, 1.35, 0.6 }, { "WheelTick", 0.12, 1.5, 0.6 } } }, -- a hit on the green field

	GlassTap = { Layers = { { "WheelTick", 0, 0.8, 0.8 }, { "WheelTick", 0.16, 0.8, 0.8 }, { "Notify", 0.02, 2.2, 0.15 } }, Dist = 40 }, -- aquarium in the base

	-- base cat (client/BaseCats)
	CatPurr = { Id = rbx(80317022777602), Volume = 0.45, Pitch = 0.42, Loop = true, NoJitter = true, Dur = 2.8, Dist = 35 }, -- the engine loop slowed down = a purr

	-- Combat UI / Vehicle Nitro
	HitMarker = { Id = rbx(15675059323), Volume = 0.55, Pitch = 1.6, Jitter = 0.05 }, -- crisp short hit confirmation tick
	NitroBoost = { Layers = { { "Lock", 0, 1.35, 0.55 }, { "Boom", 0.02, 1.25, 0.65 }, { "Whoosh", 0.04, 0.75, 0.85 } }, Dist = 180 },
}

-- If a Creator Store id fails to load on this client, play a sound that ships with the client instead
-- (never silent). Filled by the client health check (Sounds.client) via Sounds.MarkFailed.
Sounds.Failed = {} :: { [string]: boolean }
local LOCAL = "rbxasset://sounds/"
local FALLBACK_DEFAULT = LOCAL .. "volume_slider.ogg"
Sounds.Fallback = {
	Hit = LOCAL .. "ouch.ogg", HeavyHit = LOCAL .. "ouch.ogg", BattleHit = LOCAL .. "ouch.ogg", Crash = LOCAL .. "impact_explosion_03.mp3",
	Boom = LOCAL .. "impact_explosion_03.mp3", Land = LOCAL .. "action_jump_land.mp3", JumpLaunch = LOCAL .. "action_jump.mp3",
	Swing = LOCAL .. "action_jump.mp3", Whoosh = LOCAL .. "action_jump.mp3", PropFly = LOCAL .. "action_jump.mp3",
	Robbed = LOCAL .. "oof.ogg", BattleLose = LOCAL .. "oof.ogg", LootDrop = LOCAL .. "action_jump_land.mp3",
	NitroBoost = LOCAL .. "action_jump.mp3", HitMarker = LOCAL .. "volume_slider.ogg", RankUp = LOCAL .. "action_get_up.mp3",
	CrateDeliver = LOCAL .. "action_jump_land.mp3", CrateReady = LOCAL .. "action_get_up.mp3",
	CargoLoad = LOCAL .. "action_jump_land.mp3", Unlock = LOCAL .. "action_get_up.mp3", WinRare = LOCAL .. "action_get_up.mp3",
	DropLegendary = LOCAL .. "action_get_up.mp3", DropMythic = LOCAL .. "action_get_up.mp3",
	Engine = "", CatPurr = "", CrateHum = "", SupplyHum = "", SandWind = "", -- loops: better silent than a looping click
}
function Sounds.MarkFailed(id: string)
	Sounds.Failed[id] = true
end

-- Dead legacy paths -> library keys. Value can be a function(sound) -> key for context-dependent remaps.
local function ancestorNamed(inst: Instance, names: { string }): string?
	local node = inst.Parent
	for _ = 1, 4 do
		if not node then
			return nil
		end
		for _, n in names do
			if node.Name == n then
				return n
			end
		end
		node = node.Parent
	end
	return nil
end

Sounds.Legacy = {
	["rbxasset://sounds/electronicpingshort.wav"] = function(s: Sound)
		local a = ancestorNamed(s, { "BuildFX", "CashBurst", "CratePickupFX" })
		if a == "BuildFX" then
			return "BuildDone"
		elseif a == "CashBurst" then
			return "Cash"
		elseif a == "CratePickupFX" then
			return "CratePickup"
		end
		return "Notify"
	end,
	["rbxasset://sounds/clickfast.wav"] = "Click",
	["rbxasset://sounds/button.wav"] = "Error",
	["rbxasset://sounds/victory.wav"] = "WinEpic",
	["rbxasset://sounds/swoosh.wav"] = "Whoosh",
	["rbxasset://sounds/hit.wav"] = "Hit",
	["rbxasset://sounds/swordlunge.wav"] = "Swing",
	["rbxasset://sounds/swordslash.wav"] = "Hit",
	["rbxasset://sounds/Rocket shot.wav"] = "Shot",
	["rbxasset://sounds/collide.wav"] = "HeavyHit",
	["rbxasset://sounds/Launching rocket.wav"] = "Shot",
	["rbxasset://sounds/Rocket whoosh.wav"] = "Whoosh",
	["rbxasset://sounds/glassbreak.wav"] = "Crash",
	["rbxasset://sounds/snap.wav"] = "Click",
	["rbxasset://sounds/unsheath.wav"] = "Equip",
	["rbxasset://sounds/uuhhh.mp3"] = "Oof",
}

-- Win sound for an influencer of this rarity (Config.Rarities[x].Order). nil = too common for a win sound.
function Sounds.DropKey(order: number): string?
	if order >= 6 then
		return "DropMythic"
	elseif order == 5 then
		return "DropLegendary"
	elseif order == 4 then
		return "WinEpic"
	elseif order == 3 then
		return "WinRare"
	end
	return nil
end

local function strip(a: any, ...: any): ...any
	if a == Sounds then
		return ...
	end
	return a, ...
end

function Sounds.Group(): SoundGroup
	local g = SoundService:FindFirstChild("SFX")
	if g and g:IsA("SoundGroup") then
		return g
	end
	local ng = Instance.new("SoundGroup")
	ng.Name = "SFX"
	ng.Volume = 1
	ng.Parent = SoundService
	return ng
end

local function entry(key: string): any
	local e = Sounds.Library[key]
	if e then
		return e
	end
	if type(key) == "string" and (key:find("^rbxasset") ~= nil) then
		return { Id = key }
	end
	return nil
end

local function layered(e: any, opts: any?, fn: (string, any) -> any): boolean
	if not (e and e.Layers) then
		return false
	end
	local vol = (opts and opts.Volume) or 1
	local pitch = (opts and opts.Pitch) or 1
	for _, L in e.Layers do
		local key, delay, lp, lv, cut = L[1], L[2] or 0, L[3] or 1, L[4], L[5]
		local base = Sounds.Library[key]
		local o = { Pitch = lp * pitch, Volume = (lv or (base and base.Volume) or 0.5) * vol, MaxDistance = (opts and opts.MaxDistance) or e.Dist, Duration = cut, NoJitter = (opts and opts.NoJitter) or e.NoJitter }
		if delay > 0 then
			task.delay(delay, fn, key, o)
		else
			fn(key, o)
		end
	end
	return true
end

local function build(key: string, opts: any?): Sound?
	local e = entry(key)
	if not e then
		warn("[Sounds] unknown sound key: " .. tostring(key))
		return nil
	end
	opts = opts or {}
	local id = e.Id
	if Sounds.Failed[id] then
		id = Sounds.Fallback[key] or FALLBACK_DEFAULT
		if id == "" then
			return nil
		end
	end
	local s = Instance.new("Sound")
	s.Name = "SFX_" .. tostring(key)
	s.SoundId = id
	s.Volume = opts.Volume or e.Volume or 0.5
	local pitch = (opts.Pitch or 1) * (e.Pitch or 1)
	if not (e.NoJitter or opts.NoJitter) then
		local j = e.Jitter or 0.04
		pitch *= 1 + (math.random() * 2 - 1) * j
	end
	s.PlaybackSpeed = pitch
	s.Looped = e.Loop == true
	s.RollOffMaxDistance = opts.MaxDistance or e.Dist or 100
	s.RollOffMinDistance = 8
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.SoundGroup = Sounds.Group()
	return s
end

local function autoClean(s: Sound, holder: Instance?, e: any, opts: any)
	local dur = (opts and opts.Duration) or e.Dur
	if dur then
		task.delay(dur, function()
			if s.Parent then
				local t0 = s.Volume
				for i = 1, 5 do
					s.Volume = t0 * (1 - i / 5)
					task.wait(0.04)
				end
				s:Stop()
			end
		end)
	end
	Debris:AddItem(holder or s, math.max((dur or 0) + 0.5, 6))
end

-- 2D (client only)
function Sounds.Play(...: any): Sound?
	local key, opts = strip(...)
	if RunService:IsServer() then
		return nil
	end
	if layered(entry(key), opts, function(k, o)
		Sounds.Play(k, o)
	end) then
		return nil
	end
	local s = build(key, opts)
	if not s then
		return nil
	end
	s.Parent = SoundService
	s:Play()
	autoClean(s, nil, entry(key), opts)
	return s
end

-- 3D at a position or instance
function Sounds.PlayAt(...: any): Sound?
	local key, where, opts = strip(...)
	if typeof(where) == "Instance" and where:IsA("Model") then
		where = where.PrimaryPart or where:FindFirstChildWhichIsA("BasePart", true)
	end
	if layered(entry(key), opts, function(k, o)
		Sounds.PlayAt(k, where, o)
	end) then
		return nil
	end
	local s = build(key, opts)
	if not s then
		return nil
	end
	local holder: Instance? = nil
	if typeof(where) == "Vector3" then
		local p = Instance.new("Part")
		p.Name = "SFXHolder"
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Transparency = 1
		p.Size = Vector3.new(0.2, 0.2, 0.2)
		p.Position = where
		s.Parent = p
		p.Parent = workspace
		holder = p
	elseif typeof(where) == "Instance" and (where:IsA("BasePart") or where:IsA("Attachment")) then
		if not where.Parent then
			s:Destroy()
			return nil
		end
		s.Parent = where
	else
		s:Destroy()
		return nil
	end
	s:Play()
	autoClean(s, holder, entry(key), opts)
	return s
end

-- Persistent sound on a part (loops etc). Caller plays/stops it; it dies with the part.
function Sounds.Attach(...: any): Sound?
	local key, part, opts = strip(...)
	local s = build(key, opts)
	if not s then
		return nil
	end
	s.Parent = part
	return s
end

-- Remap a dead legacy id (in place) and route into the SFX group. Safe to call on any Sound.
function Sounds.Fix(...: any)
	local s = strip(...)
	if not s or not s:IsA("Sound") then
		return
	end
	if s.SoundGroup == nil and not (s.Name:find("^Music")) then
		pcall(function()
			s.SoundGroup = Sounds.Group()
		end)
	end
	local map = Sounds.Legacy[s.SoundId]
	if map == nil then
		return
	end
	local key = if type(map) == "function" then map(s) else map
	local e = Sounds.Library[key]
	if e then
		local oldVol = s.Volume
		local wasPlaying = s.Playing
		s.SoundId = e.Id
		if wasPlaying then
			-- deferred signals: the dead id may already be "playing"; restart on the new one
			s.TimePosition = 0
			s:Play()
		end
		-- keep the caller's loudness feel but cap it to the library level
		s.Volume = math.min(oldVol, (e.Volume or 0.5) * 1.3)
		if e.Dist and s.RollOffMaxDistance < e.Dist then
			s.RollOffMaxDistance = e.Dist
		end
	end
end

-- Remap any legacy Sound that appears under root (call once per root).
function Sounds.Watch(...: any)
	local root = strip(...)
	for _, d in root:GetDescendants() do
		if d:IsA("Sound") then
			Sounds.Fix(d)
		end
	end
	root.DescendantAdded:Connect(function(d)
		if d:IsA("Sound") then
			Sounds.Fix(d)
		end
	end)
end

-- All ids (for ContentProvider preload / health check)
function Sounds.AllIds(): { string }
	local seen, out = {}, {}
	for _, e in Sounds.Library do
		if e.Id and not seen[e.Id] then
			seen[e.Id] = true
			table.insert(out, e.Id)
		end
	end
	return out
end

return Sounds
