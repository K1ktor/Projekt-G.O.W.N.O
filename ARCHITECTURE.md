# Influencer Crates – architecture contract (READ FULLY BEFORE CODING)

Rojo project (root = repo root, `default.project.json` sets `Workspace.FallenPartsDestroyHeight = -260`, `Lighting.ClockTime = 14.5`, `Lighting.Brightness = 2.5`).
- `src/shared` -> `ReplicatedStorage.Shared` (`Config`, `BasePlan`, `Remotes`, `Signal`, `Sounds`, `MusicConfig`, `ArenaStats`, `CrateModels`, `Models`) — DO NOT edit Config/Remotes/Signal except to ADD things; if you add, add only, never rename/remove.
- `src/server` -> `ServerScriptService.Server`. `Main.server.luau` requires every ModuleScript in `src/server/Services/` named in its `ORDER` list (`DataService`, `MonetizationService`, `MapService`, `PlotService`, `InfluencerService`, `CrateService`, `StealService`, `CombatService`, `VehicleService`, `EventService`, `LuckService`, `LevelService`, `RewardService`, `AudioService`, `ArenaService`, `TowerService`, `LeaderboardService`, `CodeService`, `InviteService`, `AchievementService`, `MissionService`, `TradeService`, `TradeUpService`, `DevService`), stores them in `Registry` (`src/server/Registry.luau`), calls `:Init()` on all (in order), then `:Start()` on all (each in `task.spawn`).
- `src/client` -> `StarterPlayer.StarterPlayerScripts.Client`. `src/client/Main.client.luau` is the client entry; UI modules in `src/client/UI/` (`UI/Juice.luau` = client-only dopamine layer: "+$X" pops over influencers each income tick, coins flying into the cash counter on collect, HYPE combo, cash milestones, banners for upgrades/level/rebirth/heists, world damage numbers on `HitConfirm`; quality Full/Low/Off saved as `data.Settings.Effects`, exposed as `ctx.Juice` with `Pop/Banner/FlyCoins/CoinRain/Hype/SetQuality`); standalone LocalScripts: `HideOwnStealPrompts.client.luau`, `Music.client.luau`, `Sounds.client.luau`, `Speedometer.client.luau`, `TitleAuras.client.luau` (ground aura per level title for every player, drawn by each client, tier designs in the file, follows FxQuality Full/Low/Off), `ZoneGates.client.luau`.
- File naming (Rojo): `X.luau` = ModuleScript, `X.server.luau` = Script, `X.client.luau` = LocalScript.

Rules for every service module:
```lua
local Registry = require(script.Parent.Parent.Registry)
local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local Remotes = require(game:GetService("ReplicatedStorage").Shared.Remotes)
local Svc = {}
function Svc:Init() end   -- connect remotes, create folders. Other services may be not Init-ed yet: don't call them here except DataService.Get.
function Svc:Start() end  -- loops, spawning
return Svc
```
Access other services ONLY at runtime via `Registry.DataService` etc. (never at top-level require). Everything built from code (`Instance.new` parts) — no external mesh/model asset IDs needed, game must run in an empty baseplate place. Use `--!strict` optional. Validate all client input on the server (types, ownership, distance, cooldowns, money). Public service functions must accept both `.` and `:` call styles.
Syntax check every changed file: `luau-compile --binary FILE > /dev/null` (`luau-analyze` lacks Roblox types, ignore its type errors). Write ONLY your own files.

## Shared
- `Config` — see `src/shared/Config.luau` (`Game`, `Rarities`, `RarityList`, `Mutations`, `InfluencerList`/`Influencers` (each has a home `Crate`), `CrateList`/`Crates`, `CratePool(crateId, rarity)`, `IsHomeCrate(crateId)`, `BiomeCrates`, `IndexSets`, `IndexMutationBonus`, `BuildingList`/`Buildings`, `VehicleList`/`Vehicles`, `WeaponList`/`Weapons`, `GamePasses`, `Products`, `PassIncomeMult`, `LuckPassMult`, `Rewards`, `Levels`, `XPToNext`, `TitleFor`, `FormatNumber`).
- `Remotes` — `Remotes.Event(name)` / `Remotes.Function(name)`; all EventNames and FunctionNames (`GetSnapshot`, `RedeemCode`) are documented in `src/shared/Remotes.luau`.
- `Signal.new()` with `:Connect/:Fire/:Once/:Wait`.
- `Sounds`, `MusicConfig`, `ArenaStats`, `CrateModels`, `Models/*` — see sections below.

## Player data (owned by DataService)
```lua
data = {
  Version = 1,
  Cash = 150, TotalEarned = 0, Pending = 0,     -- Pending = uncollected money sitting in base collector
  Rebirths = 0,
  Influencers = { [uid] = { Uid = "abc", Id = "rizz_lord", Mutation = "Normal", Copies = 1, Favorite = true? } },  -- all owned (placed or stored); Favorite = can't be stolen; ONE record per Id+Mutation, duplicates add Copies (stars, Config.Stars)
  Discovered = { [influencerId] = true },                 -- collection Index, never shrinks (survives sell, steal, rebirth)
  DiscoveredMutations = { [influencerId] = { [mutation] = true } },
  Buildings = { [pieceId] = true },                       -- mirror of Base (built pieces), kept for HasBuildingKind / XP
  Base = { [upgradeId] = level },                        -- buy-circle base v2 (Shared/BasePlan); BaseVersion = 2
  BaseCrates = { ["1".."6"] = { Uid = "abc", CrateId = "silver", PlacedAt = os.time(), UnlockAt = os.time() } },
  CrateStash = { { Uid = "def", CrateId = "gold" } },    -- overflow queue (max Config.Game.MaxCrateStash)
  Vehicles = { scooter = true }, Weapons = { selfie_stick = true },
  Stats = { CratesOpened = 0, CratesDelivered = 0, Steals = 0, TimesRobbed = 0, ArenaWins = 0, ArenaLosses = 0, ArenaRating = 1000 },
  Settings = { MusicMuted = false, SfxMuted = false, MusicVolume = 0.5, SfxVolume = 1 },
  RewardState = { DailyDay = 0, Streak = 0, PlayDay = day, PlaySeconds = 0, PlayClaimed = {}, TutorialStep = 1 },
  Level = 1, XP = 0,
  LastOnline = os.time(), JoinTime = os.time(),   -- JoinTime not saved (session)
  FirstJoin = os.time(),
  ShieldUntil = 0,
  Receipts = { [purchaseId] = timestamp },        -- private (stripped from snapshots), pruned to 50 newest
  _SessionLock = { Id = sessionId, At = os.time() }, -- private DataStore session lock
}
```
`PlayerSnapshot` sent to client via `DataUpdate` / `GetSnapshot` = the saved table (minus `Receipts` and `_SessionLock`) plus computed fields:
`IncomePerSecond`, `SlotCount`, `UnboxPadCount`, `CarriedCrates = { Count, Max, Items }`, `PlotIndex`, `Passes = {VIP=true,...}`, `LivePrices = {Passes={[key]=price}, Products={[key]=price}}`, `LockedUntil`, `LockReadyAt`, `ServerBoostUntil`, `RebirthCost`, `IncomeMultiplier`, `IndexBonus` (number, 0.35 = +35% income from the Index), `IndexBonuses = {[setKey]=true}` (completed `Config.IndexSets`), `FavoriteLimit`, `Tutorial`, `Daily`, `Playtime`, `Level`, `XP`, `XPToNext`, `Title`, `TitleColor`, `FriendBonus` (0..0.3), `FriendsOnline`, `ServerTime`.

## Service APIs (exact names – implement yours, call others' freely)

### DataService (agent A / Netanyahu)
- `Get(player) -> data?` (nil until loaded) ; `WaitFor(player) -> data?`
- `AddCash(player, n)` ; `SpendCash(player, n) -> boolean`
- `NewUid() -> string`
- `Push(player)` ; `QueuePush(player)` (coalesced push, ~5/s max) — builds snapshot (asks PlotService/InfluencerService/CrateService/MonetizationService/EventService/RewardService/LevelService for computed fields, pcall-safe if missing), fires `DataUpdate`, updates `leaderstats` (`NumberValue "Cash"` and `IntValue "Rebirths"`).
- `SaveNow(player) -> boolean` (immediate save used by MonetizationService receipts); `IsSaveDisabled(player) -> boolean`; `BuildSnapshot(player) -> table?`.
- `Loaded: Signal(player, data)` ; `Removing: Signal(player, data)` (fired once before save on leave and in `BindToClose`).
- Saves with DataStoreService `"InfluencerCrates_v1"` with session locking (`_SessionLock` via `UpdateAsync`, 30 min stale timeout, retry backoffs `{1,2,3,4,5}`s; live server kicks on active lock / stolen lock / DataStore error, Studio falls back with `SaveDisabled = true`), autosave 60s, `BindToClose`, receipt pruning (`MAX_STORED_RECEIPTS = 50`).
- Handles `GetSnapshot` RemoteFunction, the data side of a rebirth: `RebirthRefusal(player, free?) -> string?` and `ApplyRebirth(player)` (cost `RebirthBaseCost * RebirthCostGrowth ^ Rebirths`; resets Cash, Pending, Base/Buildings and Fame; Influencers, Index, Vehicles and Weapons stay; slots go back to base so only the top N earn until studios are rebuilt; Rebirths += 1), called by `RebirthService`, and `SaveSettings` remote (validates booleans + 0..1 volumes, rate-limited 2/s, pushes updated snapshot).
- Offline income on load (listens `PlotService.PlotAssigned` + 10s fallback): `min(now - LastOnline, cap) * InfluencerService.GetIncomePerSecond(player) * OfflineIncomeRate` added to `Pending` and `TotalEarned`, then fires `OfflineEarnings(amount, secondsAway, capSeconds)` after Push.

### MonetizationService (agent A / Netanyahu)
- `HasPass(player, key) -> boolean` (cached; Studio + Id 0 => false unless simulated purchase this session)
- `GetIncomeMultiplier(player) -> number` (VIP, DoubleCash, ServerBoost x2 from EventService, rebirth multiplier `1 + Rebirths * RebirthMultiplierStep`, friend bonus `1 + min(FriendsOnline * FriendBonusPerFriend, FriendBonusMax)`)
- `GetFriendBonus(player) -> (bonus, friendsOnline)`; also sets player attributes `FriendsOnline`, `FriendBonus`
- `PassesSnapshot(player) -> {[key]=true}`
- `GetLivePrices() -> { Passes = {[key]=number}, Products = {[key]=number} }` (fetches `MarketplaceService:GetProductInfo` asynchronously for IDs > 0 with Config price fallback; queues push when prices resolve)
- Handles `PromptPurchase` remote: if `Id == 0` and `RunService:IsStudio()` => simulate grant immediately (`Notify "[TEST] ..."`), else `MarketplaceService` prompt. `ProcessReceipt` for Products (idempotent via `data.Receipts` + `SaveNow`): `ViralCrate` -> `CrateService.OpenCrate(player, "viral", true)`; `CashScaled` -> `AddCash(max(min, ips * Seconds))`; `Shield` -> `data.ShieldUntil = max(now, ShieldUntil) + Seconds`; `SkipLock` -> `PlotService.ResetLockCooldown(player)`; `ServerBoost` -> `EventService.StartServerBoost(seconds, player.Name)`; `LuckPotion` -> `LuckService.AddPotion(player, seconds)`; `ServerLuck` -> `LuckService.StartLuckEvent(seconds, player.Name)`.
- `PassGranted: Signal(player, key)` (for RocketCar/BanHammer/ExtraSlots refresh).

### MapService (Mapa)
- Lava Rift / Cloud Kingdom decorations live in `src/server/IslandDecor/` (`LavaRiftDecor`, `CloudKingdomDecor`, shared helpers `LavaCloudKit`). MapService only calls `Reserve(ctx)` (blocks the fixed landmark spots) before the island builder and `Build(ctx)` after it, both before `liftIslands`, so decor is built at Y = 0. Small props: no collision/raycast/shadow; medium props go through `registerBreakable` so cars smash them. Lava pools must be registered with `ctx.LavaPool` (they hurt on foot).
- Neon Desert / Frost Peaks decorations: `IslandDecor/NeonDesertDecor`, `IslandDecor/FrostPeaksDecor` (helpers `BiomeKit`), same hooks: `Reserve` places the hand-positioned landmarks before the island builder, `Build` scatters small props on free ground after it. `Lanes` in each file = kicker landing zones where nothing solid may stand.
- Builds whole sky-island world at Init into `workspace.Map` (all island tops at `Y = 0`, roads `Y = 0.3`, sea of clouds below):
  - `Creator Island` (`hub`, lvl 0): spawn plaza + `SpawnLocation`, ring/boulevard roads, 8 plots (`workspace.Plots.Plot1..Plot8`) 4 north / 4 south of `Z = 0` (`X = -480, -160, 160, 480`, `Z = ±105`). Each Plot Model has `PrimaryPart = Base` (96x1x84, local `+Z` faces boulevard), attribute `Index`, children `Base`, `BoundaryCurb`, `EntranceArch`, `Sign` (SurfaceGui `OwnerLabel`), `Spawn`, `Collector` (6x1x6 green at `(0, 0.5, 16)`), `Entrance` (invisible zone at `Z = 30`).
  - `Crate Market` (no own island since 2026-12-20, no level gate): in the middle of `Creator Island` north of the boulevard (`MapService MARKET_CENTER = (0, 0, 140)`, entrance faces the boulevard, spawn right in front at `(0, 1, 44)`): `CrateMegaStore` with `ShopZone` + `ShopBillboard` + display pedestals for all 15 crates (`CrateModels`). The global leaderboards (`Config.Leaderboards`) stand on the neon ring around it. No `shop` zone id anymore. No YouTube-like logos (play buttons) anywhere.
  - Hub + arena decorations (2026-12-21): `src/server/IslandDecor/` `HubDecor` / `ArenaDecor` (layout), `HubProps` / `ArenaProps` (models), `DecorKit` (builder + `Placer`). Built last in `buildWorld`, into `Map.Decor` (trees/parasols/topiaries go to `Map.Breakables`). `Placer:Put` skips a spot that is near a road, a plot or a `block(...)` circle, so new hub features only need to call `block(pos, radius)` in MapService before the `decorHubArena` section.
  - `PvP Arena` (`arena`, lvl 5): `ModelLibrary.Arena` (`BattleShowArena`), exposes `ArenaFloor` (with `Radius` attribute) + `ArenaPadA` / `ArenaPadB`.
  - `Neon Desert` (`desert`, lvl 10), `Frost Peaks` (`frost`, lvl 20), `Lava Rift` (`lava`, lvl 35, lava pools hurt on foot), `Cloud Kingdom` (`cloud`, lvl 50, golden temple + VIRALO HQ).
  - Islands linked by bridges; gated islands have a `Gate_<id>` with `LevelField` (`ZoneId`, `ZoneName`, `MinLevel`, `CanCollide = false` on server, made solid locally by `ZoneGates.client.luau` if below level).
  - Breakable props (`MapBreakables` collision group, non-collidable with `MapVehicles` for cars + seated characters) launch with fireworks and respawn after 10s.
  - Void rescue (`Y < -110` on foot -> back to plaza); server-authoritative zone enforcement (`ZoneLockedName`, `ZoneLockedLevel`, `ZoneLocked` attributes on reject; `Zone = z.Id` attribute on valid island entry for `ZoneEnter` SFX).
  - Publishes `workspace.Map.Zones` Configuration folder.
- Public API: `GetPlotModels() -> {Model}`, `GetCrateSpawnPoints() -> {Vector3}`, `GetRandomRoadPoint() -> Vector3`, `GetPlazaCFrame() -> CFrame`, `GetPlotCFrame(index) -> CFrame?`, `GetZones() -> {Zone}`, `GetZoneAt(pos) -> Zone?`, `CanEnter(player, zoneId) -> boolean`, `GetArenaInfo() -> {Center, Radius, PadA, PadB, Floor}`.

### PlotService (agent C — tycoon)
- Assigns a free plot on join (after `DataService.Loaded`), sets `plot:SetAttribute("OwnerUserId", id)`, `OwnerName`, `player:SetAttribute("PlotIndex", index)`, teleports/sets respawn at `Spawn`. Frees on leave (clears `Owned`, `Influencers`, `UnboxCrates`).
- Builds `CrateDropZone` on the front driveway apron (`Z = 37.5`) and `UnboxPads` (`UnboxPad_1..6`: 1–4 unlocked at start, 5 via `studio2`, 6 via `studio4`).
- Base v2 (2026-12-19, replaced the PR #40 tiered building): classic tycoon BUY CIRCLES on the floor, everything neon. `Shared/BasePlan.luau` = rules: 60 upgrades (HQ tower + floors, 10 studios, crate center, garages, walls/gate/towers/lasers, armory & security, VIP rooms, tech, extras) + `expand` (4 levels: West wing, East wing, Back deck, Corner decks) + `fametower` = 241 levels. One global ordered list of steps (`BasePlan.Steps`, by Rank/Gap per upgrade); price from the step index (bent geometric curve $100 -> $250M). `BasePlan.Offered(data)` = circles shown now: among the first `WINDOW` (6) unbought steps, `Needs` met, first unbought step of its station. Stations (`BasePlan.Stations`) are fixed circle spots; models are placed so they never cover a station. `src/server/BaseBuilder.luau` = neon geometry: `BuildLevel(id, level)` builds only what that level adds (one Model `Base_<id>_<level>`); composites `defense` (wall/reinforce/wallheight/towers/lasers), `lamps`, `neonfloor` are rebuilt whole (`BuildComposite`) because they follow the land size (`BaseBuilder.Land(expandLevel)`). Scale: every plot-local number in BasePlan/BaseBuilder is a design unit, the world is `BasePlan.Scale` (1.5) times bigger (BaseBuilder scales in `at`/`sub`/`part`; PlotService multiplies stations/land/yard by it). Walls 10.5-27 studs high, watchtowers stand on the land corners. Plots are 144x126 (MapService: plots X +-218/+-580, Z +-108, hub island 1800x680, cross streets/bridges at X +-390). `Config.BuildingList` is a generated mirror (Kind Slot/Income/Lock/Garage/Armory/Turret/Offline/Speed/Jump/Fence/Unbox/UnboxSpeed/Stash/Defense/Structure/Expansion/Tower).
- Buying: the owner walks into a circle (`Tycoon/Circles/BuyButton_<id>` model, hitbox Touched; a new circle must be stepped out of once before it works; standing in it buys as soon as the cash is there). `PlotService.UpgradeBase(player, id)` buys the offered next level server-side. Levels >= 2 give XP via `LevelService.AddXP`; level 1 via LevelService's Buildings diff. The model rises next to the circle (`riseAnimate` + `burst`), client `UI/Juice` shows the banner and sparks over `Base_<id>_<level>`. Old saves: PR #40 tiered bases and pre-2026-12 buildings are refunded once (`data.BaseRefund`).
- Player power-ups (left front yard, stations PS/PJ): `sprint` Sprint Track (+2 WalkSpeed/lv) and `jumppad` Gravity Pad (+3 JumpPower/lv); totals capped by `BasePlan.MaxSpeedBonus` (16) / `MaxJumpBonus` (25); PlotService `jumpGate` drops the jump boost inside other players' bases.
- Crate automation (`CrateDroneService`, 2026-12-19): Unboxing Machine (`machine` Lv4+ = midgame, `BasePlan.AutoOpenLevel`/`HasAutoOpen`; owner toggles it with the prompt on the machine screen, `data.AutoOpenOff`) opens finished pad crates in the background via `CrateService.AutoOpenReady` (same server roll, no cutscene), log `data.UnboxFeed` shown on the machine's `UnboxFeed` screen. Endgame `cratedrones` (5 lv, station DR, `BasePlan.DroneLevels`: drone count + reachable island zone ids) flies drones from the hub `DroneDock` to landed map crates (highest Crate Order first, then nearest) using `CrateService.ListMapCrates` / `ClaimMapCrate` / `FreeBaseSpace` / `DeliverToBase` (into pads/stash).
- Effects from `BasePlan.Totals(data)`: Slots (studios: +1 at levels 1/3/5), Income, Lock (Main Gate 30-75s, + Wall Armor / Wall Height / Security Center; 0 without a gate), Offline (Power Generator), Speed/Jump (skybridges, outside elevators / glass elevator, floating platforms), UnboxPads (Unboxing Machine: pad 5 at lv1, pad 6 at lv3), Stash (`PlotService.GetStashBonus`, used by CrateService), UnboxSpeed (`PlotService.GetUnboxSpeedBonus`, Timer Booster up to -25% open time), turret (Watchtowers on, range from towers + Monitoring, damage 20 + Lasers + Drones, cooldown 3s - 0.25s per Laser level). Expansion land counts as plot area (`IsInPlot`/`GetPlotAt`); MapService keeps props off the back deck. Base slots (`Config.Game.BaseSlots`) sit on the yard stage, VIP stage (`ExtraSlots` pass) in the left yard.
- Old saves (no `Base` table) get every old building refunded as Cash once (`data.BaseRefund` note on join). Rebirth resets `Base` and `Buildings`.
- Public API: `GetPlot(player) -> Model?`, `GetPlotOwner(plot) -> Player?`, `GetPlotIndex(player) -> number?`, `GetSpawnCFrame(player) -> CFrame?`, `GetSlotCount(player) -> number`, `GetSlotCFrames(player) -> {CFrame}`, `IsInPlot(player, position) -> boolean`, `GetPlotAt(position) -> (Model?, Player?)`, `GetUnboxPadCount(player) -> number`, `GetUnboxPadCFrames(player) -> {CFrame}`, `GetUnboxPadPart(player, padIndex) -> BasePart?`, `GetCrateDropZone(player) -> BasePart?`, `IsAtDeliveryZone(player, position) -> boolean`, `GetIncomeBonus(player) -> number`, `GetOfflineBonus(player) -> number`, `GetLockDuration(player) -> number`, `HasBuildingKind(player, kind) -> boolean`, `GetSpeedBonus(player) -> (walkBonus, jumpBonus)`, `GetBaseLevel(player, upgradeId?) -> number`, `UpgradeBase(player, upgradeId)`, `GetStashBonus(player) -> number`, `GetUnboxSpeedBonus(player) -> number`, `IsLocked(player) -> boolean`, `GetLockedUntil(player) -> number`, `GetLockReadyAt(player) -> number`, `GetLockInfo(player) -> {LockedUntil, LockReadyAt}`, `ResetLockCooldown(player)`, `IsShielded(player) -> boolean`, `RebuildPlot(player)`, `ToggleLock(player)`.
- Lock: `ToggleLock` remote -> if gate owned & cooldown ready: locked for duration, force-field `LockBarrier` at Entrance becomes `CanCollide = true` (owner touching it is teleported through). Sets plot attributes `LockedUntil`, `LockReadyAt`, `Locked`.
- `PlotAssigned: Signal(player, plot)` ; `SlotsChanged: Signal(player)` ; `UnboxPadsChanged: Signal(player)`.
- Collector pad: touching by owner -> `InfluencerService.Collect(player)`. Also handles `CollectCash` remote (within 30 studs of Collector OR `AutoCollect` pass).
- Turret (first Watchtower): every 1s, a non-owner carrying a stolen influencer (`StealService.IsCarrying(p)`) inside the plot and within range gets `CombatService.Knock(p, owner, damage)` with a laser beam (`TurretLaser`), per-target cooldown from the Laser System level.

### InfluencerService (agent D / Ochne Pixel — income + NPC models)
- `AddInfluencer(player, id, mutation?) -> record?` (creates uid, stores in `data.Influencers`, updates Index, refreshes plot, pushes)
- `AddRecord(player, record) -> (boolean, info)` (steal/trade/return: keeps Uid/Id/Mutation/Copies; if the player already owns the same Id+Mutation the Copies are merged into that record); `RemoveInfluencer(player, uid) -> record?` (whole record incl. Copies)
- Duplicate stars (gacha): `AddInfluencer(player, id, mutation, opts?) -> (record, info)` merges a duplicate (same Id+Mutation) into the existing record (`Copies += 1`). `Config.Stars`: 1-5★ at 1/2/4/7/12 copies, income x1/1.5/2.25/3.25/5 (`Config.StarMult`, `StarsFromCopies`, `StarProgress`, `StarText`); copies beyond 5★ turn into cash (one copy's sell value). `info = {Duplicate, Copies, StarsBefore, Stars, StarUp, Progress, Need, OverflowCash}`; `opts.Quiet` skips the dupe toast (crate scene shows it). Sell value = one copy's value x Copies. `DataService.reconcile` merges old saves' duplicate records.
- `GetPlaced(player) -> {record}`, `GetStored(player) -> {record}`, `IsPlaced(player, uid) -> boolean` (first `SlotCount` by best income are placed; the rest are stored).
- `GetRecordIncome(record) -> number`; `GetBaseIncome(player) -> number`; `GetIncomePerSecond(player) -> number` = `base * (1 + PlotService.GetIncomeBonus + GetIndexBonus) * MonetizationService.GetIncomeMultiplier`.
- Income loop every `Config.Game.IncomeTick`: `data.Pending += ips` (or `Cash` directly if `AutoCollect` pass), `TotalEarned`; throttled Push (max 1/s).
- `Collect(player) -> number` moves `Pending -> Cash` with `CashBurst` effect + sound.
- `RefreshPlot(player)` rebuilds influencer models (`BuildInfluencerModel(id, mutation, { Prop = true })`) on slots, parented to `plot.Influencers`, with `OwnerUserId`, `Uid`, `InfluencerId`, `SlotIndex`, `Favorite` attributes, live BillboardGui, idle head/arm animation, and `StealPrompt` on `PromptAnchor` Attachment on `Root` (omitted when `Favorite == true`).
- `BuildInfluencerModel(id, mutation, opts?) -> Model` (uses `ModelLibrary.Influencer`; `opts.Prop` / `opts.includeSet = true` keeps studio set for plots; false/omitted removes `"set"` parts and grounds feet at `y = 0` for carry/loot/cargo/arena/crate reveal).
- `Sell(player, uid) -> number?` via `SellInfluencer` remote: refund = `max(10, floor(Income * mutMult * 60))` (rejects selling an item currently carried).
- Index: `GetIndexBonus(player) -> number`, `GetCompletedSets(player) -> {[key]=true}`, `GetDiscoveredCount(player) -> number`. `AddInfluencer`/`AddRecord` mark `Discovered` + `DiscoveredMutations` and notify `"NEW in Index"`.
- Favorites: `SetFavorite(player, uid, on) -> boolean` (remote `SetFavorite(uid, on)`), `IsFavorite(player, uid)`, `GetFavoriteLimit(player)`.

### CrateService (agent E / Ochne Pixel — crates)
- Map crates (`workspace.MapCrates/MapCrate_<id>`): every `Config.Game.MapCrateRespawn` up to `MapCrateMax`, spawns a crate (`CrateModels.Build`) picked by `Config.BiomeCrates[zone.Id]` (via `MapService.GetZoneAt`, fallback `MapSpawnWeight`) at `MapService.GetCrateSpawnPoints`. Despawn after 120s (180s for event drops).
- Touch/overlap pickup: driving or touching with own vehicle loads into `VehicleService.LoadCrate` (up to `CrateSlots`); on foot loads 1 carried crate onto character (`CarriedCrate`, auto-transfers into vehicle trunk when seated). Sets player attributes `CrateCarryCount`, `CrateCarryMax`.
- Base delivery & Unboxing Pads: delivery loop (`0.35s`) checks `PlotService.IsAtDeliveryZone` and places carried/trunk crates onto unlocked `UnboxPads` (`data.BaseCrates["1".."6"]` with timer `OpenTime * VipUnboxSpeedMult` if VIP, 0s instant for cardboard/basic) or overflow `data.CrateStash` (max `MaxCrateStash = 20`); increments `Stats.CratesDelivered` and adds `SFX:CrateDeliver` tag.
- `BuyCrate` remote: rate-limited (4/s), validates crate exists, not `RobuxProduct`, `Rebirths >= RequiresRebirths`, cutscene not busy (`openingUntil`), `SpendCash(price)` -> opens immediately (`OpenCrate` flow, NOT base pads).
- `OpenBaseCrate(padIndex)` remote & `OpenBaseCratePrompt` (`[E]`): validates unlock timer, proximity (for prompt), and cutscene lock (`openingUntil`) -> opens crate -> promotes next crate from `CrateStash` onto freed pad. `RefreshBasePads` relocates crates off locked pads (> `UnboxPadCount`, e.g. after Rebirth) to free pads or `CrateStash`.
- `CrateCutsceneDone` remote: clears `openingUntil[player]` early when the client finishes or skips the crate cutscene.
- `OpenCrate(player, crateId, free?) -> record?` (used directly for Robux `ViralCrate`, `RewardService`, `LevelService`, shop buys, and internal pad opens): roll rarity by `Odds` (`Luck` pass multiplies `Order >= 4` by `Config.LuckPassMult`), pick influencer matching `Tags` (fallback any/lower rarity), roll mutation (`MutationBoost`, `NoNormalMutation`), `InfluencerService.AddInfluencer`, `Stats.CratesOpened += 1`, puts cloneable reveal model at `ReplicatedStorage.CrateReveals[<uid>]` (30s Debris), first rolls hammer upgrades (`Config.CrateUpgrade`: `Hits` (4) hits, flat `ChancePerHit` (5%) + hidden pity `data.CrateUpgradePity = {Count, Threshold}` (private, not in snapshot; after Threshold in `PityMin..PityMax` upgradable hits without an upgrade the next one always upgrades, re-rolled after each upgrade), max `MaxUpgrades`, path `Next[crateId]`, never into Robux/rebirth-gated crates) and rolls the influencer from the FINAL crate, sets `openingUntil` lock (30 s, cleared by `CrateCutsceneDone`), fires `CrateOpened(crateId, {Uid, Id, Mutation, IsNew?, CrateId = finalCrateId, Upgrades = { {Hit, CrateId} }, Source? ("shop" when bought with cash via `BuyCrate` -> client offers OPEN AGAIN), Copies, Dupe = info?}, reelIds, padPos?)`; `Announce` (when `Order >= AnnounceRarityOrder`) is held until the opener's `CrateCutsceneDone` (or 40 s) so it never spoils the cutscene. Reveal models live 120 s in `ReplicatedStorage.CrateReveals`.
- Public API: `OpenCrate(player, crateId, free?)`, `Roll(crateId, player?)`, `SpawnMapCrate(crateId, position?)`, `GetActiveCrates() -> {Model}`, `GetCarrySnapshot(player) -> {Count, Max, Items}`, `RefreshBasePads(player)`.
- Hooks `DataService.Removing` (stashes on-foot & trunk crates into `CrateStash`/free pads) and `VehicleService.CrateTrunkEjected` (saves ejected trunk crates to base/stash).

### StealService (Ochne Pixel)
- A stolen record lives in exactly one place: owner data, `carried[thief]` (in hands), the thief's vehicle cargo (`VehicleService`), a loot pickup on the ground (`workspace.StolenLoot`), or the new owner's data.
- `IsCarrying(player) -> boolean` = carrying loot in hands OR seated in own vehicle with cargo (used by CombatService/Turret: such a player takes damage and can die). `GetCarried(player) -> record?` = loot in hands only (used by VehicleService to block sitting/spawning and InfluencerService to block selling).
- When carrying ends (deliver/drop/load into cargo), `WalkSpeed` is restored to `Config.Game.NormalWalkSpeed + walkBonus` via `PlotService.GetSpeedBonus(player)` so bought Speed upgrades persist.
- Cargo: listens `VehicleService.CargoLoadRequested(player)` -> takes loot from hands and `LoadCargo(player, {Record, OwnerUserId, OwnerName})`. Delivery when the vehicle is inside the thief's plot (`UnloadCargo`). Cargo older than 240s escapes home. `CargoEjected(player, items, reason, pos)`: reason `driver_died` uses `CombatService.GetLastAttacker` as killer, others return items to owners.
- Death of a thief (own `Humanoid.Died` handler, killer = `CombatService.GetLastAttacker`): loot stolen from the killer goes straight back to the killer's base; loot from other bases drops at the death spot as `DroppedInfluencer` models in `workspace.StolenLoot` with `LootPrompt` (attribute `LootUid`, `KillerUserId`) only the killer can use within 30s; unclaimed or killer leaves -> back to original owner. No killer -> everything back to owners.
- `Drop(player, reason?, killer?)`: drops loot in hands (and cargo if seated / leaving / shutdown).
- On a real loss (delivery or loot taken), victim gets `StealVictimShield` seconds of shield and insurance = record income * `StealCompensationSeconds` (once per `StealCompensationCooldown`). Favorites can't be stolen.
- Owner leaving: `DataService.Removing` hook moves every record of theirs in transit (hands, cargo via `VehicleService.RemoveCargo`, pickups) back into their data before save. `BindToClose` settles any remaining transit items.
- Fires `StealAlert(thiefName, influencerName, thiefUserId)` to victim.

### CombatService (agent G / Kim Jong-un — weapons)
- On character spawn / `DataService.Loaded` / `MonetizationService.PassGranted`: gives Tools for owned weapons (`data.Weapons` + `GamePass` weapons) with attribute `WeaponId`.
- Server `WeaponFire(weaponId, targetPos)`: validates ownership, equipped tool, cooldowns, range.
  - Melee: hits players within `Range` in front (`dot > 0.3`) or `Radius`, guarded by `hasMeleeLOS` (raycast excluding attacker/target characters, their seated vehicles, `CombatFX`, `StolenLoot`, respecting `CanCollide`).
  - Ranged: raycast from head to target, neon beam visual, hits character or vehicle occupant (seated thief first, else driver).
  - Explosive: lobbed projectile -> `Explode(position, radius, attacker?, damage?)`.
  - Shotgun (pellets summed into one hit per victim), Freeze (pin), Cone (flat angle + LOS), Rocket (swept straight flight -> explosion), Homing (turn-limited drones, thieves first, blast does not pass walls), Beam (`ChargeTime` telegraph with locked direction, re-checks shooter alive/equipped/not knocked, pierces players and cars, stops at walls), Trap (ground raycast, `MaxPlaced`/`Lifetime`, refused in other players' plots, 1s arming).
  - Optional fields `Auto`, `StaggerHits`, `Spread`, `Fling`, `Zoom`, `RequiresRebirths`...: see the comment above `Config.WeaponList` and `docs/weapons.md`. Held models come from `ModelLibrary.WeaponSpec(id)`, simple handle when missing.
- `affectState(target, attacker)` is the single protection check (Domain Clash, knock immunity, own base; thief vs player) used by knock, stagger hits, freeze, traps and drones. Thief i-frames (0.2s, auto weapons 0.1s) count per attacker.
- Pin (freeze/trap) anchors the root only (no WalkSpeed/JumpPower changes), sets character attribute `Pinned = "freeze"|"trap"`; released by timer, knock, death, respawn, leaving, sitting or Domain Clash start, then 4s pin immunity. Seated players are never pinned. `IsPinned(player) -> boolean`.
- Projectiles, charging beams and traps share one Heartbeat connection that exists only while something is active.
- `Knock(player, attacker?, damage?) -> boolean`: normal players = `PlatformStand` fling + `Knocked(seconds)` remote + 3s immunity (safe inside own plot unless carrying). **Thieves (`StealService.IsCarrying`) take `damage` HP** (default 40 for turret zaps/vehicle rams), stagger without seat eject, and can die. Fires `HitConfirm(targetPos, isKill, isThief, damage)` to `attacker`.
- Signals & queries: `PlayerKnocked: Signal(victim, attacker?)`, `PlayerKilled: Signal(victim, killer?, wasCarrying)` (on `Humanoid.Died`), `GetLastAttacker(player) -> Player?` (within 8s thief-hit window), `IsKnocked(player) -> boolean`, `OwnsWeapon(player, weaponId) -> boolean`, `GiveWeapon(player, weaponId)`, `GiveWeapons(player)`.
- `BuyWeapon` remote: checks `RequiresRebirths`, `Armory` building if `RequiresArmory`, `SpendCash`, gives tool immediately.
- Client (`UI/Weapons`): shop cards with 3D models, hold-to-fire for `Auto`, right-mouse scope for `Zoom`, FIRE/SCOPE thumb buttons on touch.
- Explosive barrels: `workspace.Map.Barrels/ExplosiveBarrel` explode when hit by weapon or vehicle speed > 30 (30s respawn).

### ArenaService (Kim Jong-un — PvP influencer battles)
- Pokemon-style turn battles between players' influencers using `Shared/ArenaStats.luau` (`Hype > Drama > Chill > Hype`, moves `Attack` / `Special` / `Guard` / `Swap`).
- Arena location, first found wins: `workspace.Map.Arena` with `ArenaFloor` + optional `ArenaPadA` / `ArenaPadB`; else any BasePart tagged `ArenaZone`; else fallback pad near plaza. Extra simultaneous battles offset 30 studs along `ArenaFloor.RightVector`.
- Flow: step on floor -> `ArenaState` Phase `"Lobby"` -> pick up to 3 influencers (`ArenaAction("SetTeam", {uid})`, empty = 3 strongest) -> `"Queue"` (matches another queued player, or bot after 15s) or `"Bot"` -> `"Battle"` (12s turn timer, max 40 turns) -> `"Result"` 6s -> `"Lobby"`/`"Out"`.
- ELO Ranking & Leaderboard: `data.Stats.ArenaRating` (default 1000, floor 100), tiers `Bronze` (0+), `Silver` (1050+), `Gold` (1200+), `Diamond` (1400+), `Viral Legend` (1650+). PvP updates ELO (K=32, min delta 8) and `OrderedDataStore` `"InfluencerCrates_ArenaRating_v1"` (top 10 refreshed every 60s, live-server fallback in Studio). Bot wins give +5 ELO below 1100 cap. Tier ups add `SFX:RankUp` tag and notify.
- Rewards: PvP win `max(500, ips*90)` + 60 XP, PvP loss 15% of that; bot win `max(150, ips*30)` (45s cooldown) + 15 XP. Updates `data.Stats.ArenaWins/ArenaLosses`.
- API: `ArenaService.BattleEnded : Signal(winner: Player?, loser: Player?, vsBot: boolean)`, `ArenaService.IsInBattle(player) -> boolean`, `ArenaService.TierFor(rating) -> string`.
- Remotes: `ArenaAction(action, arg)`, `ArenaState({ Phase, Team, Result?, MyRating, MyWins, MyLosses, MyTier, Leaderboard, QueueTime?, BotAfter?, Battle? })`.

### VehicleService (agent H / Samochodziarz)
- `SpawnVehicle` remote: owns vehicle (or pass), not carrying stolen influencer (`GetCarried`), 5s cooldown; preserves `CrateTrunk` items across respawns (ejects overflow if new vehicle has smaller `CrateSlots`); destroys previous vehicle; spawns facing plot `Entrance` (or player look) and seats driver after `SEAT_DELAY`.
- Cars built from parts (`BodyStyle = "vlog"|"tuner"` uses `ModelLibrary.HatchbackSpec`; `rocket` uses `ModelLibrary.RocketSpec`; `getaway` uses `ModelLibrary.GetawayCabSpec` + `ModelLibrary.GetawayTrailerSpec` skipping `g=="wheel"` and matching Neon `Headlight`/`Taillight` only; others built procedurally): heavy chassis, 4 wheels with `HingeConstraint` Motor + front steering servos, `VehicleSeat`, server Heartbeat drive physics, network ownership to driver, attributes `OwnerUserId`, `VehicleId`, `OwnerName`, `CargoCapacity`, `CargoCount`, `CrateTrunkCount`, `CrateTrunkMax`.
- `VehicleAction(action: "Nitro"|"Handbrake", active: boolean)` remote:
  - `"Nitro"` (`rocket` only): 3s boost (`155` max speed, `1.7x` accel), 7s cooldown, thruster flame/trail/spark FX, `SFX:NitroBoost` tag, model attributes `NitroActive`, `NitroEndAt`, `NitroReadyAt` (`GetServerTimeNow`).
  - `"Handbrake"` (non-scooter): enters drift >20 speed / exits <15 or release; lowers rear wheel friction, loosens stabilizer torque, enables tire smoke, sets model attribute `Drifting`.
- Ramming: speed > 25 checks bounds box -> `CombatService.Knock(victim, driver)`.
- `BuyVehicle` remote: price + `Garage` building check -> `data.Vehicles[id] = true`.
- `GetVehicle(player) -> Model?` ; `DespawnVehicle(player)`.
- Stolen-influencer Cargo API (`Item = { Record, OwnerUserId, OwnerName }`): `GetCargoCapacity(player) -> number`, `GetCargo(player) -> {item}`, `LoadCargo(player, item) -> boolean`, `UnloadCargo(player) -> {item}`, `RemoveCargo(player, uid) -> item?`.
- Crate Trunk API (`{ Uid, CrateId }`): `GetCrateCapacity(player) -> number`, `GetCrateTrunk(player) -> {item}`, `LoadCrate(player, item) -> boolean`, `UnloadAllCrates(player) -> {item}`.
- Signals: `CargoLoadRequested: Signal(player)` (from `LoadCargoPrompt`), `CargoEjected: Signal(player, items, reason, position)`, `CrateTrunkEjected: Signal(player, items, reason)` (`destroyed | despawn | respawn | driver_died | leave`).

### LuckService (crate luck)
- Player luck multiplier, starts x1: `(1 + BasePlan.LuckBonus(data)) * pass Luck (x2) * Luck Potion (x2, data.LuckPotionUntil) * Lucky Hour (x2, server)`, capped `Config.Luck.Max` (10).
- API: `GetLuck(player)`, `GetBreakdown(player)`, `AddPotion(player, seconds)`, `StartLuckEvent(seconds, byName?)`, `Refresh(player)`. Player attributes `Luck`, `LuckBase`, `LuckPass`, `LuckPotionUntil`; Workspace `LuckEventUntil`, `LuckEventMult`.
- Luck multiplies rarity weights from Epic up (`Config.LuckWeightMult`); CrateService rolls with it and sends `Luck` in the `CrateOpened` result so the client "1 in N" matches; CrateShop odds read the `Luck` attribute.

### CrateEventService (server-wide moments from crates)
- Server luck bar: every opened crate (`CrateOpened(player)`, called by CrateService for scene opens and Unboxing Machine opens) adds `1 / (Config.ServerBar.CratesPerPlayer * players)`, with a per-player token bucket against spam. Full = `LuckService.StartMegaLuck(300)` (x5, multiplies, total still capped at `Config.Luck.Max`); the bar stands still while it runs. Product `ServerBar` -> `FillBar(player)`: same effect at once (extends a running one) and everyone sees the buyer. Workspace attributes `ServerBar` (0..1), `MegaLuckBy` (buyer name or ""), `MegaLuckUntil`, `MegaLuckMult`.
- Server stop: `SecretPulled(player, infId, mutation, crateId) -> boolean` when a crate gives a Secret. CrateService calls it only after the opener's scene is over (`CrateCutsceneDone`), instead of the `Announce` banner. `false` = queue full, caller sends the normal banner. Trade-ups and purchases from the dealer do not trigger it.
- Moments are queued on the server and sent one at a time through the `ServerMoment` remote. `UI/ServerMoments` shows them: black sky + muted music + the nick across half the screen (Secret), or the MEGA LUCK banner; it also draws the bar in the HUD `StatusRow`. A client that is inside its own crate scene sees the moment after leaving it.

### EventService (Mapa)
- Every 5 min rotating server event: `"Supply Drop"` (`gold`/`neon`/`diamond` sky drop via `CrateService.SpawnMapCrate`), `"Viral Hour"` (x2 server income for 2 min), `"Crate Rain"` (20 `cardboard`/`basic` crates).
- `StartServerBoost(seconds, byName?)`, `GetServerBoostMult() -> number`, `GetServerBoostUntil() -> number`, `GetNextEvent() -> (name, os.time)`.
- Workspace attributes: `ServerBoostUntil`, `NextEventAt`, `NextEventName` (`os.time()` based).

### RewardService (retention)
- Daily reward (7-day UTC cycle; missed day lowers streak by 1), playtime gifts (UTC day across sessions), 8-step guided tutorial (veterans `TotalEarned >= VeteranEarned` skip), `AnalyticsService` onboarding funnel + custom events.
- `SnapshotFields(player) -> { Tutorial, Daily, Playtime, Level?, XP?, XPToNext?, Title?, TitleColor? }` ; `GetTutorialStep(player) -> string?`.
- Remotes: `ClaimDaily()`, `ClaimPlaytime(index)`, `TutorialSkip()`, `RewardsUIReady()` (auto-claims after `AutoClaimGraceSeconds` if UI never reports ready).

### LevelService (XP, levels, titles)
- XP sources (`Config.Levels.XP`): online time, new influencers by rarity, buildings by price, steals, kills (1/victim/min), daily/playtime/tutorial claims. Curve `Config.XPToNext(level)`, titles `Config.TitleFor(level)`, max level 100.
- Player attributes: `Level` (integer), `Title` (string), `Rebirths` (integer). `leaderstats` IntValue `Level`. Character Head BillboardGui `LevelTag`.
- API: `AddXP(player, amount, reason?)`, `ResetFame(player)` (rebirth), `Refresh(player)` (after changing `data.Level`/`data.Rebirths` directly), `GetLevel(player) -> number`, `GetTitle(player) -> string`, `SnapshotFields(player)`, `LevelChanged: Signal(player, newLevel, oldLevel)`.
- Level up: scaled cash, free crate every 5 levels, sparkle burst, toast, server announce from Lv 20.

### ViralRunService (Viral Run: outrun the haters, bring loot home)
- Place: separate island `viral` (gate level 1), reached by the road and bridge at X = -390 or by the portal at the Crate Market (`Config.ViralRun.HubPortal`) and back. `MapService` builds only the island and the road; `ViralRunService` builds the lobby and the 10 stages (380 studs each, 80 wide) into `workspace.Map.ViralRun`. Track geometry, hazard motion, hit tests and wave timing are pure functions in `Shared/ViralRunPlan.luau`, used by server, client and test (x = sideways, s = distance from the start line).
- Entry: the start line is a solid gate. Standing in front of it sends `Gate` (fee, boosts); `ViralRunAction("Enter")` pays and teleports behind the gate. Fee = max(`FeePerLevel` x Fame level, `FeeIncomeSeconds` x income/s), two significant digits.
- Run: 10 Hz server check (wave, level doors, speed budget against teleporting, no cars). The wave speed is at least the stage's `KeepUp` x the runner's speed. Caught = ragdoll, this run's loot lost, back to the lobby. The safe zone after each stage has an exit portal.
- Loot is shared and respawns. A run has `Slots` loot slots; with full slots better loot replaces the worst item. Exit sends everything to the base: influencers through `AddInfluencer`, crates through `CrateService.FreeBaseSpace` / `DeliverToBase`; crates that don't fit wait in `data.ViralRun.Pending` and are retried every few seconds.
- Hazards (sliding blocks, rolling comments, hammers, spinning bars, crushers, lasers, clickbait doors) exist only on clients, posed from server time. The client decides about hits on its own runner; a hit only costs time. Walls, platforms, glitch floor, belts, mud and boost pads are server parts.
- Robux: products of `Kind = "ViralBoost"` (`ViralSpeed`, `ViralSlots`) call `GrantBoost`; one use per run. `Config.ViralRun.Offer` decides how often the offer window appears; the server only sends it with `Gate` or `Secured`, never during a run or after being caught, and never for a product that can't be bought.
- Save field `data.ViralRun = { Best, Runs, Caught, Secured, SpeedRuns, SlotsRuns, Pending = { crateId } }`. Player attributes: `InViralRun`, `ViralRunSpeed`, `ViralRunNormal`, `ViralBest`. `ReplicatedStorage.ViralRunState` holds attribute `Origin` and one Configuration per runner (`UserId`, `Stage`, `T0`, `Wave`) with one child Model per picked item (attribute `Slot`), which every client clones and runs beside the player. Tags: `ViralDoor`, `ViralBelt`. Server -> client event `ViralRunState({ Kind, ... })`: Gate, GateClose, Start, Stage, Loot, Safe, Caught, Secured, Cancel, Boost.
- API: `IsRunning(player) -> boolean`, `EntryFee(player) -> number`, `GrantBoost(player, "Speed"|"Slots", runs)`. During a run `CombatService.Knock` returns false, `VehicleService` refuses to spawn and Domain Clash is unavailable. Uses `CrateService.IsCarryingOnFoot(player)`.
- Tuning: `Config.ViralRun`; obstacle order per stage is `MIX` in `ViralRunPlan`. After changing speeds, levels or layout run `lune run tests/viral_run_test`: it runs every stage through the real hazard motion and fails if a stage is unbeatable or not harder than the one before. Client: `ViralRun.client.luau`.

### SwellCrateService (Swelling Crate: grows until someone takes it)
- One per server, on a random island (weighted by how many online players may enter it, never `viral`). Every stage it becomes the next crate of `Config.SwellCrate.Ladders[zoneId]`, the last stage stays at MAX. Rules in `Shared/SwellPlan.luau`, numbers in `Config.SwellCrate`.
- Hold E to take it: it stops growing, the carrier is slowed (bigger = slower), no car, no BASE teleport, no stealing. Knock, death, leaving, falling off or any teleport drops it where they last stood and anybody can take it. Ignored for `DroppedReturn` s or dropped inside a plot = back to its island, growing continues. In the carrier's own plot it opens at once (`CrateService.OpenCrate`, no pad or timer).
- The server only has a prompt part and `ReplicatedStorage.SwellCrateState` (attributes, see file header); each client draws the model (`UI/SwellCrate`, chip in the StatusRow, beam). Player attributes: `CarryingSwellCrate` (Vector3 = own plot spawn), `SwellCrateLocked`.
- API: `ForceSpawn(position?, speed?) -> boolean`, `GetCarrier() -> Player?`. Dev console: "Swelling Crate" (10x growth). Test: `lune run tests/swell_crate_test`.

### HomeService (BASE button: back to your own plot)
- Client `GoHome()` (HUD button next to Lock/Car, key B) -> stand still for `Config.HomeTeleport.CastSeconds` -> teleport to `PlotService.GetSpawnCFrame`. Moving, damage or a blocked state cancels it. The cast equals the respawn time so it is never faster than resetting the character.
- Blocked: knocked, pinned, Domain Clash, Viral Run in progress, arena battle, tower fight. With loot (stolen influencer, crates in hands or trunk) or in a car: no teleport, the server answers `GoHome("Guide", basePos)` and `UI/HomeButton` draws a path to the plot. A new way of carrying loot must be added to `mustTravel` in `HomeService`.
- Player attributes: `HomeCastEnds`, `HomeReadyAt` (server time).

### RebirthService (rebirth = charge up and explode)
- `Rebirth()` remote -> character anchored and untouchable for `Config.Rebirth.ChargeSeconds` -> explosion. Price is taken and data reset only at the explosion; dying, leaving or spending the cash before it cancels for free. Refused in a vehicle, with a stolen influencer and in every state of `HomeService.BusyReason`.
- Remote `RebirthFx(userId, "Charge"|"Boom"|"Cancel", info)` to all clients; `UI/RebirthFx` lifts the character locally and draws everything. Character attribute `Ascending`.
- Fame gates: one rebirth opens every Fame gate for good. Never compare `Level` with a requirement directly, use `Config.PlayerFameUnlocked(player, need)` (server and client).
- Permanent bonuses per rebirth: `Config.RebirthBonus(n)` (Viral Run speed, aura farming Fame, aura size at Lv 100; capped at `BonusCap`), income `RebirthMultiplierStep` (no cap). `TitleAuras.client` adds a gold ring per rebirth (max 5), the nametag shows the count.
- Test: `lune run tests/rebirth_test`.

### TowerService (Fame Tower: one-influencer auto-battler)
- Place: every player has their own tower: base upgrade `fametower` (BasePlan, station `FT`, front yard, step 27 of 241; removed by a rebirth like the rest of the base, the record stays). `BaseBuilder` builds the lobby (door with `TowerPrompt`, `TowerSign` screens, `RoofCF` attribute). Only the owner can climb, standing in their own base. The hub park holds just the leaderboard.
- Height is the owner's record and the same for everybody: TowerService publishes `ReplicatedStorage.FameTowers.<UserId>` (attributes `RoofCF`, `Owner`, `Floors`, `Live`), each client draws the floors of all towers as local parts (`UI/TowerScene`; the picture stops growing at 200 floors).
- Rules in `Shared/TowerStats` (deterministic per floor + seed), numbers in `Config.Tower`. Stats = `ArenaStats.Get` x stars x Fame level (+2%/lv) x training x boost/continues. HP carries over, `HealAfterWin` after each win, boss and checkpoint every 5 floors. The server simulates a fight, sends the hit list in `TowerState`, pays the floor when the playback time is over.
- Save: `data.Tower` (private, see file header) + `data.Stats.TowerBest`. `Tower.Run` survives a disconnect and is resumed from the window.
- Robux: `Config.Products.TowerContinue` (adds a token, used at once if the player is knocked out, otherwise kept; max `MaxContinues` per climb; prompt refused unless `CanBuyContinue`) and `TowerBoost` (next N runs). `HideInStore = true` keeps a product out of the Store window. The knocked-out screen always shows free TRY AGAIN / LEAVE and the live price, no timers.
- Speed: arrows in the battle HUD step through `Config.Tower.Speeds` (1/2/5/10x); above `FreeSpeed` needs the game pass `TowerSpeed` (one purchase, both speeds, forever; the server falls back to 2x without it). The speed divides the whole floor (intro, fight, knock-out). Repeat floors above 2x pay `FreeSpeed / speed` of the reward, first clears always pay in full.
- API: `GrantContinue(player)`, `GrantBoost(player, runs)`, `CanBuyContinue(player)`, `IsClimbing(player)`, `FloorCleared: Signal(player, floor, first)`.

### DomainClashService (Domain Clash: aura domains + tap tug-of-war)
- Opt-in: `DomainAction("Toggle")` opens/closes the player's domain (radius `Config.DomainRadius(level)`, `OpenSeconds`, `Cooldown`). Two open domains that touch start a clash automatically; `DomainAction("Challenge", targetUserId)` invites a player inside your domain, who answers `DomainAction("Respond", fromUserId, accept)` (server sends `DomainChallenge(fromUserId, fromName, expiresIn)`).
- Clash: both frozen (root anchored, hidden ForceField, character attribute `InDomainClash`; `CombatService.Knock` skips them), `IntroSeconds` + `ClashSeconds` of `DomainAction("Tap")` (server caps `TapsPerSecondCap`), bar -1..1 moved by `PushPerTap * (1 + PowerPerLevel * level)`. Winner: Fame (`LevelService.AddXP`) + cash; loser only consolation Fame, loses nothing; same pair paid once per `PairRewardCooldown`. Leave/death = draw.
- Broadcast `DomainClashState({ Id, Phase, A, B, Bar, StartsAt, EndsAt, Winner?, Rewards? })` to all clients. Player attributes: `DomainOpen`, `DomainRadius`, `DomainUntil`, `DomainReadyAt`, `InDomainClash`.
- API: `IsInClash(player) -> boolean`, `IsDomainOpen(player) -> boolean`. Tuning: `Config.DomainClash`. Client: `DomainClash.client.luau` (domes, clash wall/lightning/shake/flash, DOMAIN button + `Q`, CHALLENGE button, ACCEPT card, tap bar).
- Test bots: `Shared/DomainBots.luau` — Models tagged `DomainClashBot` (attrs `BotUserId` < 0, `Level`, `BotTps`, `BotMode` passive/aggressive) act as fighters through a Player-like proxy on server and client (`DomainBots.ById`, `DomainBots.Fighters`). `Showroom.server` spawns two bots on a test pad in front of the car platform. Clashes vs a bot pay rewards only in Studio.

### LeaderboardService (global rankings)
- Config: `Config.Leaderboards` (`TopN`, `WriteEvery`, `RefreshEvery`, `LiveEvery`, `StorePrefix`, `Boards = { {Id, Title, Stat, Log?, Prefix?, Color, Pos, Face} }`). `Stat` is a dotted path into player data (`"TotalEarned"`, `"Rebirths"`, `"Stats.Steals"`, `"Stats.CratesOpened"`); `Log = true` stores `floor(log10(v+1)*1e12)` (cash can exceed int64).
- One `OrderedDataStore` per board (`LB_v1_<Id>`, key = UserId). Writes online players every `WriteEvery` s + on `DataService.Removing` (skips UserId <= 0 and save-disabled sessions, only when changed); reads `GetSortedAsync(false, TopN)` every `RefreshEvery` s; merges online players' live values every `LiveEvery` s. All DataStore calls pcall-ed; without API access the boards show only this server.
- World: `workspace.Leaderboards.<Id>` (Model, `Screen` part with SurfaceGui on Front + Back) on the spawn plaza (`x = ±50`, `z = 95 / 135`), built in `Start`.
- API: `LeaderboardService.GetTop(boardId) -> { {UserId, Name, Value} }`, `LeaderboardService.GetValue(player, boardId) -> number`.

### InviteService (friend invites -> Squad Crates)
- Config: `Config.Invites` (rules, rewards, milestones); invite-only crates `squad`, `ultra_squad` have `RewardOnly = true` (not buyable, not in the mall/map; CrateShop button opens the Invite panel).
- Verified referral only: new player (FirstJoin <= `NewPlayerWindow`, account >= `MinAccountAgeDays`) joins via `GetJoinData().ReferredByPlayerId`, LaunchData `ref=<id>` or FollowUserId, then plays `PlayMinutes`. Inviter elsewhere/offline -> DataStore `InviteInbox_v1` + MessagingService topic `InviteCredit`. Each friend once, `DailyCap`/day. Off-platform shares are never rewarded directly.
- Data: `data.Invites` (private); client gets `snapshot.Invite`. Rewards go to `Invites.Crates` and are opened from UI/Invite via `InviteAction("Claim", crateId)`.

### CodeService (redeem codes)
- Config: `Config.Codes = { [CODE] = { Rewards = { {Kind="Cash", Amount} | {Kind="Crate", CrateId} }, Expires? = unix, Active? = false } }` (keys UPPERCASE).
- RemoteFunction `RedeemCode(code) -> (ok, message)`: trim + upper, `[%w_-]`, max 32 chars; rate limit 1 s gap / 8 per minute; once per account via `data.RedeemedCodes = { [CODE] = os.time() }` (saved). Grants via `DataService.AddCash` / `CrateService.OpenCrate(player, id, true)`, then `Notify`.
- Client: "🎁 Codes" row (TextBox + REDEEM) in the Settings panel (`UI/Settings.luau`).
- API: `CodeService.Redeem(player, code) -> (ok, message)`.

### AchievementService (achievements + Roblox badges)
- Config: `Config.Achievements = { CheckEvery, List = { {Id, Name, Desc, Stat, Count?, Min, BadgeId} } }`. `Stat` = dotted path into player data; `Count = true` counts table keys (e.g. `Discovered`). `BadgeId = 0` = in-game only; put the real Roblox badge id there to award it too.
- Checks online players every `CheckEvery` s; unlocked saved in `data.Achievements = { [id] = os.time() }` (in snapshot). Toast via `Notify` (summary when > 3 at once). Once per session re-awards Roblox badges for earlier unlocks (pcall `UserHasBadgeAsync` / `AwardBadge`).
- API: `AchievementService.Has(player, id) -> boolean`, `AchievementService.Unlocked: Signal(player, id)`.

### MissionService (daily + story missions with rewards)
- Config: `Config.Missions` (`DailyCount` 3, `DailyPool`, `DailyBonus`, `Story` chain, `RepeatFrom`, `LoopGrowth`). Stats: `CratesOpened`, `CratesDelivered`, `Steals`, `ArenaWins`, `Earned` (TotalEarned), `BaseUpgrades` (sum of `data.Base` levels), `Discovered`, `PlayMinutes`, `DriveMeters` (last two tracked by the service).
- Progress = positive stat increments since assignment (`data.Missions.Last`), so it differs from lifetime achievements; drops (rebirth) never remove progress. Rewards fixed at assignment (cash scaled to income, crate = best normal crate within budget). Unclaimed finished daily rewards move to `Pending` at the UTC day change.
- Remote: client `ClaimMission(kind "Daily"|"DailyBonus"|"Story"|"Pending", index?)`. `data.Missions.Pending` = rewards claimed by hand: tutorial step rewards (`MissionService.AddPending`, called by RewardService instead of granting) and yesterday's unclaimed daily rewards. Nothing is auto-granted or auto-opened. Saved in `data.Missions` (in snapshot). UI: `UI/Missions.luau`, MORE tile "Missions" with claimable badge.

### TradeService (player-to-player influencer trading)
- Config: `Config.Trade` (`Enabled`, `MaxItems` 6, `RequestTimeout` 20, `RequestCooldown` 3, `ConfirmSeconds` 3, `IdleTimeout` 180).
- Remotes: client `TradeAction(action, arg, arg2)` with `"Request"(targetUserId)`, `"Respond"(fromUserId, accept)`, `"SetOffer"({uid})`, `"Accept"(bool)`, `"Cancel"`; server `TradeRequest(fromUserId, fromName, expiresIn)`, `TradeState(state | nil)`.
- Any offer change clears both accepts; both accepted -> `ConfirmSeconds` countdown -> commit. Cancelled on leave, Arena battle, idle.
- Dupe-safe commit: sync validation of every offered uid, then `InfluencerService.RemoveInfluencer` for ALL (any miss -> `AddRecord` rollback to owners + cancel), then `AddRecord` to new owners (fail -> back to old owner), then `DataService.SaveNow` both; `data.Stats.Trades += 1`.
- Client: `UI/Trade.luau` panel "Trade" (HUD tile 10): player list with REQUEST, request popup (Accept/Decline), trade window (YOU GIVE / YOU GET / your influencers, ACCEPT, CANCEL); closing the panel cancels.
- API: `TradeService.IsTrading(player) -> boolean`.

### TradeUpService (10 influencers -> 1 of the next rarity, same crate)
- Rules in `src/shared/TradeUp.luau` (pure, shared by server and UI): `Cost` 10; every copy (`Copies`) counts as one influencer; all from one home crate (`Crate` field in `Config.InfluencerList`) and one rarity. Result = next higher rarity that crate has (gaps skipped; top rarity can't be traded). 10 of the same mutation keep the mutation, otherwise Normal. Pure luck: everyone in the result pool has an equal chance. Favorites are rejected.
- Remote `TradeUp`: client `(crateId, rarity, { [uid] = copies })`, server `(result | nil)`. Blocked during a player trade or Arena battle. Validation, `InfluencerService.TakeCopies(player, picks) -> boolean` (all or nothing) and `AddInfluencer` run without yields, then `SaveNow`; `data.Stats.TradeUps += 1`.
- Client: `UI/TradeUp.luau` panel "TradeUp", opened from the Inventory header. TRADE UP closes it and opens the wheel of fortune `UI/TradeUpWheel.luau` (one field per possible influencer, unknown ones as silhouettes; SPIN sends the remote, the server rolls, the wheel lands on the answer). While the wheel is open `ctx.IsOpeningCrate()` is true. "NEW in Index" is delayed (`AddInfluencer` opts `NotifyDelay`) so it can't spoil the spin. Auto fill never picks mutated influencers. Test: `tests/trade_up_test.luau`.

### DevService (testing / creator console)
- Authorized only in `RunService:IsStudio()` or when `game.CreatorId > 0 and player.UserId == game.CreatorId`.
- Listens `DevCommand(cmd, arg1, arg2)` remote (15 commands/s rate limit): `SetLevel(1..100)`, `AddCash(amount)`, `FinishTimers` (completes all `BaseCrates` timers & calls `CrateService.RefreshBasePads`), `UnlockVehicles`, `UnlockWeapons`, `AddRebirth` (number only), `Rebirth` (the full show and reset, free), `GiveCrate(crateId)`, `TeleportZone(zoneId)`, `SwellCrate`, `CrateUpgradeChance(percent|"reset")`, `CrateUpgradePity(bool)` (runtime override of the hammer upgrade chance / pity via `CrateService.DevSetUpgradeChance` / `DevSetUpgradePity`, resets on server restart).

### Client (`src/client/`)
- `Main.client.luau`: creates `ScreenGui` `InfluencerCratesUI`, initializes `src/client/UI/*`, polls `GetSnapshot` initially, listens `DataUpdate`, `Notify`, `Announce`, `CrateOpened` (`crateId, result, reelIds?, padPos?`), `StealAlert`, `OfflineEarnings`, `Knocked`, and binds `C/I/G/L/F` + `` ` `` (DevConsole) hotkeys.
- UI modules (`src/client/UI/`):
  - `Theme`: shared palette, `Money`, `Time`, `Now` (`GetServerTimeNow`), `SoundGroup`, `PlaySound`, responsive `UIScale` helpers (`AutoScale`, `HudScale`, `CustomScale`, `HudBaseScale`).
  - `Icons`: custom Cyber vector icons + `Icons.AssetIds` hook (`Crates`, `Inventory`, `Garage`, `Weapons`, `Store`, `Rebirth`, `Rewards`, `Index`, `Achievements`, `Lock`, `Cash`, `Unlock`, `Car`, `Settings`, `Dev`).
  - `Achievements`: panel "Achievements" (HUD menu tile "Trophies", 9th) listing `Config.Achievements.List` with progress from the snapshot and unlock dates from `snapshot.Achievements`.
  - `HUD`: chunky cartoon HUD (LuckiestGuy outlined text, box-less pack icons, red "!" badges). Top centre `TopBar`: `Capsule` (level star + XP bar), `ObjectiveSlot`, `StatusRow` timer pills (next event, boosts, shield, cargo, unboxing, luck). Left `Menu`: `Currencies` (Cash + income, Pending + COLLECT, Luck, green "+" opens Store) and `Dock` grid (Crates, Inventory, Garage, Missions, Rewards, Menu/M -> `MorePanel`: Invite, Index, Trophies, Settings). Right `RightButtons` column: Store, Rebirth, Trade, Weapons (above the touch jump button). Bottom centre `ActionBar.Inner`: Lock, Car (hidden while seated in a VehicleSeat). Menu icons with a visible red badge pulse/wobble with a flashing caption (no standalone CLAIM beacon). `ctx.MenuButtons` entries expose `Caption`, `Badge`(+`Text`), `PressScale`.
  - `CrateShop`: Robux crates on top, a gap, then the cash crates, with odds (with Luck pass), `⚡ INSTANT` badge, Rebirth gates, `LivePrices` for Robux crates (`ViralCrate`, `TurboCrate`, `TurboOpCrate`), `CrateModels` 3D `ViewportFrame` previews.
  - `CrateMarket`: buying at the hub pedestals. `MapService` adds a `MarketCratePrompt` (attribute `CrateId`) per display crate; the client shows price + odds and calls `CrateShop.Buy`.
  - `CrateOpening`: interactive hammer scene in a separate local studio room (`workspace.LocalCrateScene`, pre-built at Init far from the map, so nothing covers the crate): crate drops, player taps/clicks `Config.CrateUpgrade.Hits` times (any tap, Space/Enter/E; AFK auto-hit after 12 s), each tap = hammer hit; server-decided `result.Upgrades` swap the crate model on that hit. Below `Config.CrateUpgrade.CutsceneFromOrder` (Legendary) quick reveal; Legendary+ = suspense cutscene (dim, hum + drumroll, words SUPER/MEGA/..., rarity spelled letter by letter with waving letters + `!`, real `1 in N`, letters explode, black silhouette (Highlight) + name pieces, transform). Faster tapping = faster hammer, sparks on every hit. Camera frames the whole influencer between the top title and the result card for any aspect ratio. Result screen: OK, plus OPEN AGAIN (price, key R) for `Source == "shop"` cash crates: fires `CrateCutsceneDone` + `BuyCrate(sameId)` and stays in the scene for the new reveal. The studio has 5 scene tiers picked per crate (`SCENE_TIER` in CrateOpening, fallback by price; Robux crates = 5) and raised with hammer upgrades: 1 dusty garage (pallet, cardboard, flickering bare bulb), 2 curtain studio (ring lights, fairy lights), 3 club stage (halo, LED wall, bulbs, speakers), 4 full show (+ trusses, moving heads, prize crates, confetti), 5 gold mega show (+ crown, gold steps, sparkler fountains, laser fan, fireworks). All built once at Init in group folders toggled by tier. The first shot waits ~0.5 s behind the black fade so the lights are up before the scene shows. Each rarity has its own opener/reveal (Common wobble, Uncommon hops, Rare beam + spin, Epic lightning; Legendary gold pillars + drumroll, Mythic red alarm + heartbeat + ring of fire, Godly god rays + floating crate + sunburst, Secret blackout + glitches + implosion). Fake drop (client-only, visual): about every 5th Legendary+ drop first shows the crate's lowest rarity, the lights and the music die (own EqualizerSoundEffect `CrateFakeDropCut` on the Music group, Music.client state untouched), the lid slams shut ("WAIT...!") and the real cutscene plays; skipped when the crate has no lower rarity; never fakes a mutation. Fires `CrateCutsceneDone` when the queue ends.
  - `Inventory`: owned influencers (On Air vs Stored), Favorite toggle (`SetFavorite`), Sell with confirm (`SellInfluencer`).
  - `Garage`: 3D `ViewportFrame` turntable showroom carousel for all 8 vehicles (`ModelLibrary.HatchbackSpec`, `RocketSpec`, `GetawayCabSpec`, `GetawayTrailerSpec` + procedural fallbacks), speed/power/`CrateSlots` trunk bars, perks badges (`NITRO` / `DRIFT` / `CARGO`), `LivePrices` for `RocketCar`, buy/spawn.
  - `Weapons`: weapons list, `LivePrices` for `BanHammer`, Tool `Activated` firing (`WeaponFire`), crosshair hit marker (`HitConfirm` + `HitMarker` SFX).
  - `Store`: GamePasses & Developer Products with `LivePrices` and `PromptPurchase`.
  - `Index`: 200-influencer collection book, one page per home crate (`Config.IndexSets`, Kind `Crate`) with silhouettes and a permanent page bonus, mutation badges, `IndexBonus`.
  - `Settings`: Music/SFX mute & volume sliders, persists via `SaveSettings` (coalesced) and stays synced with `Music.client.luau`'s top-right widget (`SoundService.Music` attributes).
  - `Rewards`, `Objective` (tutorial & post-tutorial ready-pad/cargo/building/hauler waypoints), `OfflineEarnings`, `Notifications` (with thief `Waypoint`), `ZoneLock`, `Arena` (Lobby/Team/Queue/Battle/Result + ELO & Top-10 Leaderboard; `openBtn` positioned dynamically below `TopBar` via `GuiService:GetGuiInset()`), `DevConsole` (Studio/Creator only, `[~]` toggle + fallback chip), `Effects`.
- Standalone client scripts:
  - `HideOwnStealPrompts.client.luau`: disables `DrivePrompt` for non-owners and `StealPrompt` on the player's own influencers.
  - `Speedometer.client.luau`: driver HUD (`km/h`, `TrunkPill` from `CrateTrunkCount`/`CrateTrunkMax`), Rocket Nitro button/`LeftShift` (`VehicleAction("Nitro", true)`), Handbrake drift button/`LeftControl` (`VehicleAction("Handbrake", held)`).
  - `Retinue.client.luau` (+ `Shared/Retinue`, `Config.Retinue`): a player's 3 best placed influencers run behind them. Cosmetic and client-only: the server just sets the player attribute `Retinue` (`"id|mutation|stars;..."`) in `InfluencerService.RefreshPlot`. Hidden in the owner's own base, in a seat, while carrying a stolen influencer, in Viral Run (loot runs beside the player there) and in a Domain Clash. Figure and distance limits follow Settings "Effects"; under 30 FPS only your own stay. Kill switch: `Config.Retinue.Enabled = false`. Models come from `ModelLibrary.InfluencerSpec`, so a restyle carries over. Test: `lune run tests/retinue_test`.
  - `ZoneGates.client.luau`: client-side solid barrier toggle on `LevelField` parts and island entry banner.
  - `Music.client.luau` / `Sounds.client.luau`: see below.

## Models (`src/shared/Models/` -> `ReplicatedStorage.Shared.Models`)
Each generator is pure Luau: `G.build(params) -> PartSpec`; `ModelSpec.Build(spec, opts) -> (Model, groups)`. `ModelLibrary` is the entry point:
- `ModelLibrary.Influencer(id, opts)` — influencer on a mini studio set ("Studio na Podium"). Groups: `head`, `armR`, `body`, `set`.
- `ModelLibrary.Crate(crateId, opts)` (`groups.lidHinge` = world CFrame, attribute `LidHinge` = local CFrame) — mixed by tier (Order 1–3 PR package, 4–8 loot chest, 9+ mystery pod; `ModelLibrary.CrateStyle`). Groups: `lid`, `inner`, `float`, `body`.
- `ModelLibrary.HatchbackSpec("tuner"|"vlog", color, accent)` — Hatchback body; skip `g == "wheel"` parts and offset `y` by `-WheelR` for VehicleService.
- `ModelLibrary.RocketSpec(color, accent)` — Viral Rocket Car (`RocketCyber`); `meta` provides `wheelR`, `wheelX`, `nozzleX/Y/Z/PitchDeg`, `seatY/Z`, `crateMounts`.
- `ModelLibrary.GetawayCabSpec(color, accent)` / `ModelLibrary.GetawayTrailerSpec(color, accent, trailerLen)` — Getaway Truck cab + heist-cage trailer (`GetawayCyber`).
- `ModelLibrary.StudioSpec(params)` / `ModelLibrary.Studio(params, opts)` — Cyber RGB Gaming Pod tycoon studio (`StudioCyber`, tiers 1–6); `meta` provides `floorTopY`, `interiorWidth`, `slotZ`, etc.
- `ModelLibrary.SkyIsland({kind="island"|"bridge"|"gate", biome, radius, length, level, seed}, opts)` — sci-fi floating islands kit ("Hover Platformy Sci-Fi"); top at `y=0`, collides by default.
- `ModelLibrary.Arena({theme="stadium"|"street", size, seed}, opts)` — PvP arena island ("Battle Show Live"); top `y=0`, entrance `-Z`, groups `pad` and `screen`.
- `ModelLibrary.Build(spec, opts)` — alias for `ModelSpec.Build(spec, opts)`.
`opts = { origin: CFrame?, anchored: boolean? (default true; false = welded to Root, massless), parent: Instance?, name: string?, collide: boolean? }`. Model space: bottom at `y=0`, front = `-Z`.

## Sounds (owner: Bindziarz — every sound effect in the game)
- `Shared.Sounds` is the only sound library: `Sounds.Library[key] = {Id, Volume, ...}` with `Sounds.Fallback` for failed Creator Store IDs and `Sounds.Legacy` for remapping old `rbxasset://sounds/` paths. API: `Sounds.Play(key, opts?)` (2D client), `Sounds.PlayAt(key, where, opts?)` (3D), `Sounds.Attach(key, part, opts?)` (loops), `Sounds.Fix(sound)`, `Sounds.Group() -> SoundGroup` (`SoundService.SFX`).
- All SFX route to `SoundService.SFX` (controlled locally via `Muted` / `UserVolume` attributes); music uses `SoundService.Music`.
- `AudioService` (server) hooks: steal prompt hold/grab + alarm, turret laser zap, explosion bass, map crate hum, car spawn poof, horn (`Horn` remote), loot drop/pickup (`DroppedInfluencer` / `LootUid`), `LevelService.LevelChanged`, `CombatService.PlayerKilled`.
- `Sounds.client` (client): engine loop per car (pitch from speed & `NitroActive`), crash/skid (`Drifting` / high steer), jump/land raycast, cargo load/unload (`CargoCount`), weapon equip, knock `Oof`, horn input (`H`/`ButtonY`/touch), and snapshot diffs (`Rebirth`, `LevelUp`, `XP`, `TitleUnlock`, `StealSuccess`, `Robbed`, `Build`, `Unlock`, `Lock`, `Purchase`).
- **Tag & attribute contracts**:
  - Server tag `"SFX:<Key>"` on Part/Attachment/Model/Player (`NitroBoost` attaches 3D sound directly to `where` so it moves with chassis; others play at position; tag auto-removed). Client-only tag: `"LSFX:<Key>"`.
  - Ready keys include: `Smash`, `PropFly`, `Firework`, `JumpLaunch`, `Land`, `CrateOpen`, `CrateDeliver`, `CrateReady`, `CrateHum`, `SupplyHum`, `CargoLoad`, `CargoUnload`, `LevelUp`, `TitleUnlock`, `XP`, `ZoneEnter`, `ZoneLocked`, `BattleStart`, `Summon`, `BattleHit`, `BattleCrit`, `BattleSpecial`, `BattleFaint`, `BattleWin`, `BattleLose`, `RankUp`, `HitMarker`, `NitroBoost`.
  - Player attribute `Zone` change (from `MapService`) -> `ZoneEnter`; `ZoneLocked` truthy -> `ZoneLocked`.

## Music (soundtrack only, no SFX)
- `src/shared/MusicConfig.luau` — playlists per context (`City`, `Base`, `Drive`, `Chase`), `MasterVolume = 0.5`, crossfade. Only Roblox-licensed Creator Store tracks (`@DistrokidOfficial` / `@APMOfficial`).
- `src/client/Music.client.luau` — self-contained LocalScript: context priority `Chase` (`CarryingInfluencer` or recent `StealAlert`) > `Drive` (`VehicleSeat`) > `Base` (inside own plot) > `City`; crossfade + resume position per context; ducks on `CrateOpened`, muffles on `Knocked`. Own ScreenGui `MusicUI` with `🎵` button top-right.
- All music plays through `SoundService.Music` (`Muted` bool and `UserVolume` 0..1 attributes).
