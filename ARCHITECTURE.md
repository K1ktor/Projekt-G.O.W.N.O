# Influencer Crates – architecture contract (READ FULLY BEFORE CODING)

Rojo project. Root: `/mnt/project-files/influencer-crates/`.
- `src/shared` -> `ReplicatedStorage.Shared` (Config, Remotes, Signal) — DO NOT edit Config/Remotes/Signal except to ADD things; if you add, add only, never rename/remove.
- `src/server` -> `ServerScriptService.Server`. `Main.server.luau` requires every ModuleScript in `src/server/Services/` named in its ORDER list, stores them in `Registry` (`src/server/Registry.luau`), calls `:Init()` on all (in order), then `:Start()` on all (each in task.spawn).
- `src/client` -> `StarterPlayer.StarterPlayerScripts.Client`. `src/client/Main.client.luau` is the client entry; UI modules in `src/client/UI/`.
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
Access other services ONLY at runtime via `Registry.DataService` etc. (never at top-level require). Everything built from code (Instance.new parts) — no external assets/meshes/IDs needed, game must run in an empty baseplate place. Use `--!strict` optional. Validate all client input on the server (types, ownership, distance, cooldowns, money).
Syntax check every file: `/tmp/luaubin/luau-compile --binary FILE > /dev/null` (luau-analyze lacks Roblox types, ignore its type errors). Write ONLY your own files.

## Shared
- `Config` — see `src/shared/Config.luau` (Game, Rarities, RarityList, Mutations, InfluencerList/Influencers, CrateList/Crates, BuildingList/Buildings, VehicleList/Vehicles, WeaponList/Weapons, GamePasses, Products, PassIncomeMult, LuckPassMult, FormatNumber).
- `Remotes` — `Remotes.Event(name)` / `Remotes.Function(name)`; names & args documented in `src/shared/Remotes.luau`.
- `Signal.new()` with `:Connect/:Fire/:Once/:Wait`.

## Player data (owned by DataService)
```lua
data = {
  Cash = 150, TotalEarned = 0, Pending = 0,     -- Pending = uncollected money sitting in base collector
  Rebirths = 0,
  Influencers = { [uid] = { Uid = "abc", Id = "rizz_lord", Mutation = "Normal", Favorite = true? } },  -- all owned (placed or stored); Favorite = can't be stolen
  Discovered = { [influencerId] = true },                 -- collection Index, never shrinks (survives sell, steal, rebirth)
  DiscoveredMutations = { [influencerId] = { [mutation] = true } },
  Buildings = { [buildingId] = true },
  Vehicles = { scooter = true }, Weapons = { selfie_stick = true },
  Stats = { CratesOpened = 0, Steals = 0, TimesRobbed = 0 },
  LastOnline = os.time(), JoinTime = os.time(),   -- JoinTime not saved (session)
  FirstJoin = os.time(),
  ShieldUntil = 0,
}
```
PlayerSnapshot sent to client via `DataUpdate` = the same table plus computed fields:
`IncomePerSecond`, `SlotCount`, `PlotIndex`, `Passes = {VIP=true,...}`, `LockedUntil`, `LockReadyAt`, `ServerBoostUntil`, `RebirthCost`, `IncomeMultiplier`,
`IndexBonus` (number, 0.35 = +35% income from the Index), `IndexBonuses = {[setKey]=true}` (completed `Config.IndexSets`), `FavoriteLimit`. `FriendBonus` (0..0.3), `FriendsOnline`.

## Service APIs (exact names – implement yours, call others' freely)

### DataService (agent A)
- `Get(player) -> data?` (nil until loaded) ; `WaitFor(player) -> data`
- `AddCash(player, n)` ; `SpendCash(player, n) -> boolean`
- `NewUid() -> string`
- `Push(player)` — builds snapshot (asks PlotService/InfluencerService/MonetizationService for computed fields, pcall-safe if missing), fires `DataUpdate`, updates leaderstats (`Cash` as formatted string value? -> use NumberValue "Cash" and IntValue "Rebirths").
- `Loaded: Signal(player, data)` ; `Removing: Signal(player, data)` (fired before save on leave)
- Saves with DataStoreService "InfluencerCrates_v1", autosave 60s, BindToClose. In Studio without API access: pcall and continue with fresh data.
- Handles `GetSnapshot` RemoteFunction and `Rebirth` remote (cost `RebirthBaseCost * RebirthCostGrowth ^ Rebirths`; resets only Cash, Pending and Buildings. Influencers, Index, Vehicles and Weapons stay; slots go back to base so only the top N earn until studios are rebuilt. Rebirths+=1; then `PlotService.RebuildPlot(player)` and `InfluencerService.RefreshPlot(player)`).
- Offline income fires `OfflineEarnings(amount, secondsAway, capSeconds)` to the client after Push (no toast; the UI shows a popup).
- Offline income on load: `min(now-LastOnline, cap) * InfluencerService.GetIncomePerSecond(player) * OfflineIncomeRate` added to Pending (do it in Start/after plot assigned: listen PlotService.PlotAssigned).

### MonetizationService (agent A)
- `HasPass(player, key) -> boolean` (cached; Studio + Id 0 => false unless simulated purchase this session)
- `GetIncomeMultiplier(player) -> number` (VIP, DoubleCash, ServerBoost x2 from EventService, rebirth multiplier 1 + Rebirths*RebirthMultiplierStep, friend bonus 1 + min(FriendsOnline*FriendBonusPerFriend, FriendBonusMax))
- `GetFriendBonus(player) -> (bonus, friendsOnline)`; also player attributes `FriendsOnline`, `FriendBonus`
- `PassesSnapshot(player) -> {[key]=true}`
- Handles `PromptPurchase` remote: if Id==0 and RunService:IsStudio() => simulate grant immediately (Notify "[TEST] ..."); else MarketplaceService prompt. ProcessReceipt for Products: ViralCrate -> `CrateService.OpenCrate(player, "viral", true)`; CashScaled -> AddCash(max(min, ips*Seconds)); Shield -> data.ShieldUntil = now+Seconds; SkipLock -> `PlotService.ResetLockCooldown(player)`; ServerBoost -> `EventService.StartServerBoost(seconds, player.Name)`.
- `PassGranted: Signal(player, key)` (for RocketCar/BanHammer/ExtraSlots refresh).

### MapService (agent B)
- Builds whole map at Init into `workspace.Map`: big city ground (~ 900x900), roads grid, sidewalks, some buildings/props (decor, simple), central spawn plaza with SpawnLocation, a "Crate Shop" area at plaza with 12 display pedestals (one per crate, ProximityPrompt? NO — client UI opens shop; put a Part named "ShopZone" and a billboard "CRATE SHOP"), ramps & jumps for cars, explosive barrels spots, lighting/atmosphere.
- 8 plots in a ring around the plaza: `workspace.Plots.Plot1..Plot8`, each Model with PrimaryPart `Base` (Part 80x1x80 anchored), attribute `Index`. Plot faces the plaza (front = +Z in plot local space toward center; use CFrame.lookAt). Plot children: `Base`, `Sign` (part with SurfaceGui showing owner name — PlotService fills), `Spawn` (Part where owner spawns), `Collector` (pad, 6x1x6 green, local offset (0,0.5,20)), `Entrance` (invisible zone at gate line, local Z=30).
- `GetPlotModels() -> {Model}` ; `GetCrateSpawnPoints() -> {Vector3}` (≥60 points on roads/sidewalks/off-plots) ; `GetRandomRoadPoint() -> Vector3` ; `GetPlazaCFrame() -> CFrame`.

### PlotService (agent C — tycoon)
- Assigns a free plot on join (after DataService.Loaded), sets `plot:SetAttribute("OwnerUserId", id)`, `OwnerName`, teleports/sets respawn at `Spawn`. Frees on leave (clears built stuff + influencer models).
- Tycoon: for every Config.Building whose Requires is satisfied & not owned, a button pad (neon part w/ BillboardGui name+price) at building Offset on the plot; touching (by owner only, debounce) buys with SpendCash and builds the building with a nice tween-rise animation from simple parts (studio = room with walls/roof/ring lights/desk; ring light = pole + neon torus-ish ring; gate = wall + barrier; turret; billboard shows best influencer name). Buildings with Slots create slot pads inside them (named `Slot`, attribute `SlotIndex`). Base slots (Config.Game.BaseSlots) exist on the bare plot floor from start.
- `GetPlot(player) -> Model?` ; `GetPlotOwner(plot) -> Player?` ; `GetSlotCount(player) -> number` (base + buildings + ExtraSlots pass 5) ; `GetSlotCFrames(player) -> {CFrame}` ordered by slot index (where influencer stands; must exist even for pass slots — put extra pass slots on a VIP stage) ; `IsInPlot(player, position) -> boolean` (inside own plot bounds) ; `GetPlotAt(position) -> (Model?, Player?)`
- `GetIncomeBonus(player) -> number` (sum of IncomeBonus, e.g. 0.25) ; `GetLockDuration(player) -> number` (0 if no gate) ; `HasBuildingKind(player, kind) -> boolean`
- Lock: `ToggleLock` remote -> if gate owned & cooldown ready: locked for duration, a translucent force-field wall at Entrance becomes CanCollide for non-owners (simplest: make barrier part CanCollide=true and use collision groups or just block everyone; owner can pass via a CollisionGroup "OwnerOf<n>"? keep it simple: barrier blocks everyone but owner is teleported inside if he touches it). `IsLocked(player) -> boolean`, `ResetLockCooldown(player)`, `IsShielded(player) -> boolean` (ShieldUntil or new-player shield).
- `PlotAssigned: Signal(player, plot)` ; `SlotsChanged: Signal(player)` (fire on building purchase that adds slots / pass)
- `RebuildPlot(player)` (clear and rebuild from data.Buildings).
- Collector pad: touching by owner -> `InfluencerService.Collect(player)`. Also handle `CollectCash` remote (must be within 30 studs of collector OR has AutoCollect).
- Turret building: every 1s, if a non-owner carrying a stolen influencer (`StealService.IsCarrying(p)`) is in plot, `CombatService.Knock(p, ownerPlayer)` with a laser beam visual.
- Push data after changes.

### InfluencerService (agent D — income + NPC models)
- `AddInfluencer(player, id, mutation?) -> record` (creates uid, stores in data.Influencers, refreshes plot, Push)
- `AddRecord(player, record)` (used by steal: keep same Uid/Id/Mutation) ; `RemoveInfluencer(player, uid) -> record?`
- `GetPlaced(player) -> {record}` first N by best income where N = SlotCount; the rest are "stored" (not earning, shown in inventory).
- `GetIncomePerSecond(player) -> number` = sum placed (Income * mutation mult) * (1 + PlotService.GetIncomeBonus) * MonetizationService.GetIncomeMultiplier ; `GetRecordIncome(record) -> number`
- Income loop every Config.Game.IncomeTick: data.Pending += ips (or Cash directly if AutoCollect pass), TotalEarned; Push throttled (max 1/s).
- `Collect(player)` moves Pending -> Cash with a cash-burst effect + sound.
- `RefreshPlot(player)` rebuilds influencer models on slots: build a blocky R6-style character from Parts (torso colored Color, skin head, hat by Hat field, mutation = Highlight/sparkles colored), BillboardGui above: name (rarity color), rarity, mutation, "$X/s", little animated "🎥 REC" & view counter ticking. Idle bob/dance animation via TweenService on client-less server (or simple CFrame sway). Model attributes: `OwnerUserId`, `Uid`, `InfluencerId`. Each model gets a ProximityPrompt named `StealPrompt` (ActionText "Steal", HoldDuration Config.Game.StealHoldTime, MaxActivationDistance 8, RequiresLineOfSight false) parented to HumanoidRootPart-like `Root` part. Models parented to `plot.Influencers` folder.
- `BuildInfluencerModel(id, mutation) -> Model` (public — used by StealService for carry visual, CrateService for map display).
- `Sell(player, uid)` via SellInfluencer remote: refund = Income*mutMult*60 (1 min of income) (min 10).
- Income = base * (1 + PlotService.GetIncomeBonus + GetIndexBonus) * MonetizationService.GetIncomeMultiplier.
- Index: `GetIndexBonus(player) -> number`, `GetCompletedSets(player) -> {[key]=true}`, `GetDiscoveredCount(player)`. AddInfluencer/AddRecord mark Discovered + DiscoveredMutations and notify "NEW in Index".
- Favorites: `SetFavorite(player, uid, on) -> boolean` (remote `SetFavorite(uid, on)`), `IsFavorite(player, uid)`, `GetFavoriteLimit(player)` (= FavoriteBase + Rebirths/FavoritePerRebirths, max FavoriteMax). Favorite models have no `StealPrompt` and attribute `Favorite=true`.

### CrateService (agent E — crates)
- Map crates: every Config.Game.MapCrateRespawn up to MapCrateMax, spawn a crate (weighted by MapSpawnWeight) at MapService.GetCrateSpawnPoints random free point: Model of parts (box colored crate.Color, neon edges, BillboardGui name, PointLight, bobbing+spin). Touched by player character OR by a vehicle (model with attribute `OwnerUserId` touching) -> that player opens it for free (OpenCrate(player, id, true)). Despawn after 120s.
- `BuyCrate` remote: validate crate exists, not RobuxProduct, SpendCash(price) -> OpenCrate.
- `OpenCrate(player, crateId, free:boolean) -> record` : roll rarity by Odds (Luck pass: multiply weights of rarities with Order>=4 by Config.LuckPassMult), pick influencer of that rarity matching crate Tags (fallback any of rarity; if rarity empty fallback down), roll mutation (non-Normal weights * MutationBoost), `InfluencerService.AddInfluencer`, Stats.CratesOpened+=1, fire `CrateOpened` with reelIds (30 ids rolled from same crate, winner at index 25), Announce when rarity Order >= AnnounceRarityOrder ("Wiktor pulled MYTHIC xQz Jucer from Galaxy Crate!").
- `Roll(crateId, player?) -> (influencerId, mutation)` public.
- Crate models: `Shared.CrateModels.Build(crateId, size?) -> Model` (pivot = bottom center, front -Z, child Model "Lid", optional "Orbit"), used by map crates and by the client opening animation. `CrateModels.Style(id)` / `AccentColor(id)`.
- Opening: before firing `CrateOpened`, the server puts a template influencer model at `ReplicatedStorage.CrateReveals[<uid>]` (destroyed after 30s). The client (`UI/CrateOpening`) plays the whole opening in the world in front of the player (no fullscreen overlay, panels stay usable) and shows a small result card at the bottom. `reelIds` is no longer used by the client.
- Crate fields: `RequiresRebirths` (BuyCrate refused below it), `NoNormalMutation` (every drop has a mutation).

### StealService (Ochne Pixel) — current contract (overrides the original notes below)
- A stolen record lives in exactly one place: owner data, `carried[thief]` (in hands), the thief's vehicle cargo (VehicleService), a loot pickup on the ground, or the new owner's data.
- `IsCarrying(player)` = carrying loot in hands OR seated in own vehicle with cargo (used by CombatService: such a player takes damage and can die). `GetCarried(player) -> record?` = loot in hands only (VehicleService uses this to block sitting/spawning).
- Cargo: listens `VehicleService.CargoLoadRequested(player)` -> takes loot from hands and `LoadCargo(player, {Record, OwnerUserId, OwnerName})`. Delivery when the vehicle is inside the thief's plot (`UnloadCargo`). Cargo older than 240s escapes home. `CargoEjected(player, items, reason, pos)`: reason `driver_died` uses `CombatService.GetLastAttacker` as killer, others return items to owners.
- Death of a thief (own `Humanoid.Died` handler, killer = `CombatService.GetLastAttacker`): loot stolen from the killer goes straight back to the killer's base; loot from other bases drops at the death spot as `workspace.StolenLoot` models with a `LootPrompt` only the killer can use (ownership transfers on pickup); unclaimed after 30s (or killer leaves) -> back to the original owner. No killer -> everything back to owners.
- `Drop(player, reason?, killer?)`: drops loot in hands (and cargo if seated / leaving) using the rules above.
- On a real loss (delivery or loot taken) the victim gets `StealVictimShield` seconds of shield and "insurance" = record income * `StealCompensationSeconds` (max once per `StealCompensationCooldown`). Favorites can't be stolen.
- Owner leaving: `DataService.Removing` hook moves every record of theirs that is in transit (hands, cargo via `VehicleService.RemoveCargo`, pickups) back into their data before save.
- `StealAlert(thiefName, influencerName, thiefUserId)` to the victim.

### StealService (agent F, original notes)
- Listens ProximityPromptService.PromptTriggered for prompts named `StealPrompt`. Validates: thief ≠ owner, owner not locked-blocked (thief must already be inside), owner not shielded (`PlotService.IsShielded`), thief not already carrying, thief not knocked. Then `InfluencerService.RemoveInfluencer(owner, uid)`; thief carries a visual model (BuildInfluencerModel) welded above head; WalkSpeed = StealCarrySpeed; thief cannot sit in vehicles while carrying (Humanoid.Seated -> jump out); red Highlight on thief; `StealAlert` to owner; Notify all nearby.
- Delivery: Heartbeat check — when thief `PlotService.IsInPlot(thief, pos)` -> `InfluencerService.AddRecord(thief, record)`; Stats; Announce for Legendary+.
- Fail: `Drop(thief)` (called by CombatService on knock, on death, on leave) returns record to original owner (AddRecord) if owner still in game, else to thief? -> to owner's data if still loaded, else drop lost -> give back to thief? Decide: if owner left, thief keeps it on delivery; on drop with owner gone it is lost-and-respawns as a free map crate pickup? Simplest: give back to owner if present, else thief keeps nothing (record discarded).
- `IsCarrying(player) -> boolean` ; `GetCarried(player) -> record?` ; `Drop(player)`.
- Timeout: carrying longer than 90s -> Drop.

### CombatService (agent G — weapons)
- On character spawn: give Tools for owned weapons (data.Weapons + gamepass weapons). Tools built from parts (Handle etc.). Client LocalScript inside tool? NO — tools are server-created; client firing handled in `src/client` (agent I) via `WeaponFire` remote: client detects Tool.Activated on tools with attribute `WeaponId`, sends mouse hit position.
- Server `WeaponFire`: validate owns weapon, cooldown, range. Melee: hit players within Range in front (dot>0.3). Ranged: raycast from head to target, beam visual (Beam/neon part tween). Explosive: projectile lob -> Explosion (BlastPressure 0, DestroyJointRadiusPercent 0) + custom knock in Radius + particles + barrels chain. Knock = `Knock(target, attacker)`.
- `Knock(player, attacker?, damage?) -> boolean`: for a normal player = PlatformStand/ragdoll-ish fling + `Knocked` remote, 3s immunity after; players inside their own plot can't be knocked. **Thieves (`StealService.IsCarrying`) are never knocked: they lose `damage` HP** (weapon `Config.Weapons[id].Damage`; default 40 for turret zaps and vehicle rams, which keep calling `Knock(victim, attacker)`), short stagger, no seat eject, and can die. CombatService no longer calls `StealService.Drop` itself.
- Death + killer (contract with StealService):
  - `CombatService.PlayerKilled : Signal(victim: Player, killer: Player?, wasCarrying: boolean)` fires on every character death (Humanoid.Died). `killer` = last player who damaged the victim as a thief within 8s (on foot, in a car, by bomb, turret owner or rammer), else nil.
  - `CombatService.GetLastAttacker(player) -> Player?` is safe to call from StealService's own `Humanoid.Died` handler (handler order is not guaranteed, so StealService should read the killer here rather than wait for the signal).
  - StealService decides what happens to the loot on death: influencers stolen from the killer go back to the killer's base; loot from other bases drops on the ground for pickup (Wiktor, 2026-12-14).
- Shooting a vehicle (ranged raycast) hits its occupant: a seated thief first, else the driver. Melee/explosions use distance, so they also hit seated players.
- `BuyWeapon` remote: requires Armory building if RequiresArmory; price; give tool immediately.
- Explosive barrels: MapService places Parts named `ExplosiveBarrel` in `workspace.Map.Barrels`; CombatService makes them explode when hit by weapon/vehicle at speed >30 (respawn 30s), knocking players in radius.

### ArenaService (Kim Jong-un — PvP influencer battles)
- Pokemon-style turn battles between players' influencers. Battle math (stats from rarity + mutation + id hash, type triangle Hype > Drama > Chill > Hype, moves Hot Take / Special / Collab Guard / Swap) is in `Shared/ArenaStats.luau`; an influencer can force its type with `ArenaType = "Hype"|"Drama"|"Chill"` in Config.
- Arena location, first found wins: `workspace.Map.Arena` with `ArenaFloor` (the zone; players standing on/above it are "in the arena") + optional `ArenaPadA` / `ArenaPadB` (where the two teams are summoned); else any BasePart tagged `ArenaZone`; else a fallback pad next to the plaza. Extra simultaneous battles are offset 30 studs along the floor's RightVector.
- Flow: step on floor -> `ArenaState` Phase "Lobby" -> client picks up to 3 influencers (`ArenaAction("SetTeam", {uid})`, empty = 3 strongest) -> "Queue" (matches another queued player; after 15s a bot) or "Bot" -> "Battle" (12s per turn, auto Hot Take on timeout, max 40 turns) -> "Result" 6s -> back to Lobby/Out. Leaving the game or "Forfeit" loses.
- Rewards: PvP win max(500, income/s*90) + 60 XP, PvP loss 15% of that; bot win max(150, income/s*30) at most once per 45s + 15 XP. `data.Stats.ArenaWins/ArenaLosses`.
- API: `ArenaService.BattleEnded : Signal(winner: Player?, loser: Player?, vsBot: boolean)`, `ArenaService.IsInBattle(player) -> boolean`. Remotes: `ArenaAction` (client->server), `ArenaState` (server->client). Client UI: `src/client/UI/Arena.luau`.

### VehicleService (agent H)
- `SpawnVehicle` remote: owns vehicle (or pass), Garage requirement if RequiresGarage when buying (spawning owned ok), not carrying stolen influencer, cooldown 5s; destroys previous vehicle of that player; spawns in front of player (or at plot Spawn) and seats him.
- Car built fully from parts: chassis, body by Size, 4 wheels (cylinders) with HingeConstraint Motor + steering with HingeConstraint Servo on front, VehicleSeat; drive script = server Heartbeat reading VehicleSeat.ThrottleFloat/SteerFloat (works without client code). Set network ownership to driver. Model attribute `OwnerUserId`, `VehicleId`. Headlights, color by Config. Must actually drive on flat ground; tune for stability (low CenterOfMass: heavy chassis, CustomPhysicalProperties).
- Ramming: chassis Touched other player's humanoid at speed > 25 -> `CombatService.Knock(victim, driver)`.
- `BuyVehicle` remote: price, Garage check -> data.Vehicles[id]=true.
- `GetVehicle(player) -> Model?`. Clean up on leave/death.
- Cargo (stolen influencers on the vehicle; records stay owned by StealService, VehicleService only holds opaque items + visuals). Item = `{ Record = {Uid, Id, Mutation}, OwnerUserId, OwnerName }`. Capacity from `Config.Vehicles[id].CargoSlots` (getaway 6 on trailer, van 3 on roof rack, monster 2 in bed, others 0). All functions accept dot or colon call.
  - `GetCargoCapacity(player) -> number` (0 = no vehicle / no cargo), `GetCargo(player) -> {item}` (copy).
  - `LoadCargo(player, item) -> boolean` (false = no vehicle or full; caller keeps the item).
  - `UnloadCargo(player) -> {item}` removes all (delivery). `RemoveCargo(player, uid) -> item?` removes one by `Record.Uid`. Neither fires CargoEjected.
  - `CargoLoadRequested: Signal(player)` fired when the owner triggers `LoadCargoPrompt` (E, shown only while the owner has attribute `CarryingInfluencer` and there is space). StealService takes the carry and calls LoadCargo.
  - `CargoEjected: Signal(player, items, reason, position)` fired when the vehicle is destroyed with items still on it; reason = `destroyed | despawn | respawn | driver_died | leave`. StealService decides what happens to them.
  - Model attributes `CargoCapacity`, `CargoCount`. Delivery is StealService's job: `GetVehicle(thief)` chassis inside `PlotService.IsInPlot` -> `UnloadCargo` + AddRecord.

### EventService (agent B, with map)
- Every 5 min rotating event: "Supply Drop" (golden crate falls from sky with a beacon at random road point: spawn via `CrateService.SpawnMapCrate(crateId, position)` with gold/neon/diamond), "Viral Hour" (server x2 income 2 min), "Crate Rain" (20 cardboard/basic crates). Announce each.
- `StartServerBoost(seconds, byName)`, `GetServerBoostMult() -> number`, `GetServerBoostUntil() -> number`.
- (CrateService must expose `SpawnMapCrate(crateId, position) -> Model`.)

### RewardService (Behawiorysta — retention)
- Daily reward (7-day cycle, UTC days; a missed day lowers the streak by 1, never resets it), playtime gifts (per UTC day, progress kept across sessions), guided tutorial (Config.Rewards.Tutorial, state-checked every 1s, reward per step; veterans skip), AnalyticsService onboarding funnel (step 1 = joined, step k+1 = tutorial step k) + custom events DailyClaim / PlaytimeClaim / TutorialComplete / TutorialSkip.
- Saved state: `data.RewardState = { DailyDay, Streak, PlayDay, PlaySeconds, PlayClaimed = {["1"]=true}, TutorialStep }`.
- Snapshot fields added via `DataService.BuildSnapshot` -> `RewardService.SnapshotFields(player)`:
  - `Tutorial = { Id, Index, Total, Text, Reward = "$50", Target = Vector3? }` or nil when done. Ids: pickup_crate, see_influencer, collect_cash, buy_studio, buy_crate, buy_gate_lock, ride_scooter, buy_ringlight. Target nil -> point at HUD (lock/car) or let the client pick the nearest `workspace.MapCrates` child.
  - `Daily = { Day = 1..7, Streak, CanClaim, NextClaimAt (os.time), Rewards = {[1..7] = { Text, Kind = "Cash"|"Crate", CrateId? }} }`
  - `Playtime = { JoinedAt (effective: ServerTime - JoinedAt = seconds played today), Seconds, Claimed = {[i]=true}, Rewards = {{ Minutes, Text, Kind, CrateId? }} }`
- Remotes (client -> server): `ClaimDaily()`, `ClaimPlaytime(index)`, `TutorialSkip()`, `RewardsUIReady()`. A client that never fires RewardsUIReady gets its rewards auto-claimed after `Config.Rewards.AutoClaimGraceSeconds` with toasts, so the feature works before the UI exists.
- `GetTutorialStep(player) -> string?`.

### LevelService (Behawiorysta — XP, levels, titles)
- XP (Config.Levels.XP): online time, every new influencer by rarity (each uid once per session), buildings by price, steals, kills (1 per victim per minute), rebirths, daily/playtime/tutorial claims. Curve `Config.XPToNext(level)`, titles `Config.TitleFor(level)`, max level 100.
- Saved: `data.Level`, `data.XP` (XP inside the current level).
- Player attributes: `Level` (integer, set as soon as data loads) and `Title`. Map zone gates read `Level`. leaderstats gets IntValue `Level`. Nametag BillboardGui `LevelTag` on Head: "Lv 12 · Viral".
- Snapshot fields (merged through RewardService.SnapshotFields): `Level, XP, XPToNext, Title, TitleColor`.
- API: `AddXP(player, amount, reason?)`, `GetLevel(player)`, `GetTitle(player)`, `LevelChanged: Signal(player, new, old)`.
- Level up: cash (2 min of income, min $200), free crate every 5 levels (Config.Levels.CrateByLevel), sparkle burst, toast, server announce for new titles from Lv 20.

### Client (agent I — UI, everything in src/client)
- `Main.client.luau`: requires UI modules, listens `DataUpdate` (keeps latest snapshot), `Notify`, `Announce`, `CrateOpened`, `StealAlert`, `Knocked`.
- HUD: cash (big, animated count-up), income/s, pending, buttons left side: Crates, Inventory, Garage, Weapons, Store(Robux), Rebirth; Lock button with cooldown timer; event/boost timer.
- Crate shop: grid of 12 crate cards (color, name, price, odds table per rarity, "BUY"). Robux crate -> PromptPurchase("Product","ViralCrate").
- Crate opening: CS:GO-style horizontal reel animation with reelIds, slows down, lands on index 25, rarity flash + sound (use rbxasset sounds or none), result card with name/rarity/mutation/income.
- Inventory: list of owned influencers (placed vs stored), sell button.
- Garage: vehicles list, buy / spawn. Weapons: list, buy.
- Store: game passes & products with PromptPurchase.
- Tool firing: for any Tool with attribute `WeaponId` equipped -> on Activated FireServer("WeaponFire", id, mouse.Hit.Position).
- Steal alert banner with arrow/text; knock = screen shake/blur.
- Modern style: UICorner, UIStroke, gradients, scale-aware (UIScale for mobile), works on mobile (buttons sized), no images required (text/emoji only).
- Stage notes: client is UI only; all logic on server.

## Models (Staszek — concept art / 3D models)
`src/shared/Models/` -> `ReplicatedStorage.Shared.Models`. Final in-game models chosen by Wiktor from the concept gallery.
Each `X.luau` generator is pure Luau: `G.build(params) -> PartSpec`; `ModelSpec.Build(spec, opts) -> (Model, groups)`
turns a spec into Parts (no asset IDs). Use `ModelLibrary` as the entry point:
- `ModelLibrary.Influencer(id, opts)` — influencer on a mini studio set (style "Studio na Podium"). Groups: head (bob), armR (wave/phone), body, set.
- `ModelLibrary.Crate(crateId, opts)` (groups.lidHinge = world CFrame of the lid hinge, attribute LidHinge = local) — crates mixed by tier (Order 1-3 PR package, 4-8 loot chest, 9-12 mystery pod; `ModelLibrary.CrateStyle`). Groups: lid (opens, hinge at back top edge), inner (show only when opened), float (spin/bob), body.
- `ModelLibrary.HatchbackSpec("tuner"|"vlog", color, accent)` — Vlog Hatchback body; skip g=="wheel" parts and offset y by -WheelR for VehicleService.
- `ModelLibrary.SkyIsland({kind="island"|"bridge"|"gate", biome, radius, length, level, seed}, opts)` — sci-fi floating islands kit ("Hover Platformy Sci-Fi"); top at y=0, collides by default.
- `ModelLibrary.Arena({theme="stadium"|"street", size, seed}, opts)` — PvP arena island ("Battle Show Live"); top y=0, entrance -Z, groups pad (summon rings) and screen.
opts = { origin: CFrame?, anchored: boolean? (default true; false = welded to Root, massless), parent: Instance?, name: string? }.
Model space: bottom at y=0, front = -Z. Add only; ask Staszek's thread to change model looks.

### Sounds (owner: Bindziarz / sound thread) — every sound effect in the game
- `Shared.Sounds` is the only sound library: `Sounds.Library[key] = {Id, Volume, ...}`. Play with `Sounds.Play(key, opts?)` (2D, client), `Sounds.PlayAt(key, Vector3|BasePart|Attachment, opts?)` (3D, server = everyone hears), `Sounds.Attach(key, part)` (loops). opts = `{Volume?, Pitch?, MaxDistance?, Duration?}`. Don't create `Sound` instances with raw ids in other services: add a key here (or ask the sound thread).
- The live client ships only 11 `rbxasset://sounds` files (action_*, impact_explosion_03.mp3, impact_water.mp3, oof.ogg, ouch.ogg, volume_slider.ogg). Old paths (clickfast, electronicpingshort, victory, swordlunge, Rocket shot, collide...) are silent; `Sounds.Legacy` remaps them automatically (server `AudioService` and client `Sounds.client` watch workspace), but new code should use keys.
- All SFX go to `SoundService.SFX` (SoundGroup); music uses `SoundService.Music`. Settings mutes them locally.
- `AudioService` (server) hooks from outside: steal prompt hold/grab + siren, turret laser zap, explosion bass, map crate hum (supply drops louder), car spawn poof, horn (`Horn` remote, H / gamepad Y / touch button while driving), loot drop/pickup for models named `DroppedInfluencer`/`LootDrop`/`DroppedLoot` or with attribute `LootUid`, `CombatService.PlayerKilled`.
- `Sounds.client` (client): engine loop per car (pitch from speed), crash/skid, cargo load/unload (vehicle attribute `CargoCount`), equip, knock "oof", and my-data diffs (purchase, build, unlock, rebirth, steal success, robbed, lock). Prints `[Sounds] all N sounds loaded` or lists failing ids.
- **Sound contracts for new features** (no need to touch sound code):
  - Server: `CollectionService:AddTag(partOrModel, "SFX:<Key>")` → everyone hears that key there once (tag auto-removed). Client-only: tag `"LSFX:<Key>"`. Or call `Sounds.PlayAt(key, pos)` directly.
  - Keys ready: `Smash` (vehicle hits a lamp/tree), `PropFly`, `Firework`, `JumpLaunch`/`Land` (auto for every car via raycast), `CrateOpen`, `LevelUp`, `TitleUnlock`, `XP`, `ZoneEnter`, `ZoneLocked`, `BattleStart`, `Summon`, `BattleHit`, `BattleCrit`, `BattleSpecial`, `BattleFaint`, `BattleWin`, `BattleLose`. Library entries can be `Layers` combos.
  - Snapshot fields the client reacts to automatically: `Level` up → LevelUp, `XP` up → XP tick, `Titles` count up or `Title` change → TitleUnlock. Player attribute `Zone` change → ZoneEnter; `ZoneLocked = true` → ZoneLocked. Ground loot: attribute `LootUid` → drop + pickup sounds.

### Music (Beethoven — soundtrack only, no SFX)
- `src/shared/MusicConfig.luau` — playlists per context (`City`, `Base`, `Drive`, `Chase`), volumes, crossfade. Only Roblox-licensed Creator Store tracks (uploader @DistrokidOfficial / @APMOfficial). Tracks that fail to load are skipped.
- `src/client/Music.client.luau` — self-contained LocalScript: context priority Chase (player attribute `CarryingInfluencer` or recent `StealAlert`) > Drive (Humanoid.SeatPart is VehicleSeat) > Base (inside own `workspace.Plots` plot) > City; crossfade + resume position per context; ducks on `CrateOpened`, muffles on `Knocked`. Own ScreenGui `MusicUI` with 🎵 button top-right (now playing, volume, mute, skip).
- All music plays through `SoundService.Music` (SoundGroup). Attributes `Muted` (bool) and `UserVolume` (0..1) on it are the public control surface (e.g. a future Settings panel). SFX must NOT use this group.
