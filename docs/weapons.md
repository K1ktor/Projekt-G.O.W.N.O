# Weapons: research, design and contract

Stats live only in `Config.WeaponList`. This doc explains why each weapon exists and how code and models fit together.

## 1. Direction (2026-12-24)

Owner's verdict on the first 14 weapons: tragic. Causes: no attack animation, effects waited for the server, and almost
every weapon was "click = knocked for 2.5 s". Six duplicates were retired (`Config.RetiredWeapons`, price refunded by
`DataService.reconcile`). Every new weapon must have its own verb, a skill to learn, and a weakness.

What research says: react on the client the moment the button goes down and let the server validate; hit stop 50 ms
(light) to 120 ms (heavy); shake that adds up and fades; knockback the victim's own client applies; short time on the
floor; weapons are good when they connect to movement, the map and the economy, not because of effects alone.

## 2. Rules

- Everything is a parody of influencer life. Toy look, no real brands, platform logos, real gun names, blood or gore.
- Players without loot get knocked, thieves carrying loot lose HP. Every hit goes through `CombatService.Knock`,
  so base safety, Domain Clash immunity and knock immunity stay in one place.
- Server decides hits. Weapons send `WeaponAction(weaponId, action, payload)`.
- In-game text is English. Audience: kids. No alcohol, no gore, no real brands.

## 3. Model contract (`src/shared/Models/WeaponModels.luau`)

Pure Luau (no Roblox globals, no requires), so the luau CLI can run it.
- `WeaponModels.build({ id = weaponId }) -> spec` (PartSpec, see `ModelSpec.luau`), `nil` for an unknown id.
- `WeaponModels.samples` = list of `{ id = ... }` for every model.
- Hand space: origin = centre of the grip inside the right hand, **-Z = forward (muzzle / striking end), +Y = up**.
  Studs; a character is about 5 tall.
- `spec.meta = { muzzle = {x,y,z}?, grip = {x,y,z,rxDeg,ryDeg,rzDeg}?, length = n }`. `grip` becomes `Tool.Grip`
  (default identity). Every shooting weapon has `muzzle`.
- Optional extra meta: `spin` (pivot of the `g="spin"` parts), `scope`, for the trap `hingeL`/`hingeR`/`closeDeg`.
- Groups `g`: `"glow"` (parts that light up on fire/charge), `"spin"`, `"body"`.
- World/projectile models, centred on the origin, front -Z: `clickbait_trap_placed` (y=0 is the ground; jaw parts
  `g="jawL"` / `g="jawR"`), `drama_rocket_shell`, `bot_swarm_drone`.
- Max about 60 parts per held weapon, 25 per projectile, 40 for the trap.
- Weapons with their own module keep their models in `src/shared/Models/Weapons/<Module>.luau`:
  `return function(newBuilder) return { [modelId] = function() local b = newBuilder(modelId, "Title") ... return b:done({ ... }) end } end`
  (builder API: top of `WeaponModels.luau`). The held model's id = the weapon id.

## 4. Weapon modules

A weapon with `Module = "X"` in `Config.WeaponList` is made of these files. **BanHammer is the reference example.**

| File | Holds |
|---|---|
| `src/shared/Weapons/X.luau` | numbers + pure maths used by both sides (testable without Roblox) |
| `src/server/Weapons/X.luau` | rules: validates everything, hits, state. `Init(kit)`, `OnAction(who, action, payload)`, `OnLeave(player)?` |
| `src/client/Weapons/X.luau` | feel: input, prediction, effects. `Init(ctx, kit)?`, `Begin(button, aim)`, `End(button, aim)?`, `Cancel(button)?`, `Equip(tool, def)?`, `Unequip()?`, `OnFx(kind, attacker, data)?` |
| `src/shared/Models/Weapons/X.luau` | models |
| `tests/weapon_x_test.luau` | Lune test |
| `docs/weapons/X.md` | mechanics + review log |

Server: `who = { Player, Weapon, Tool, Char, Humanoid, Root }`; already checked: owned, equipped, alive, not knocked or pinned,
not in a Domain Clash, 20 messages/s. The module checks payload types, distances and cooldowns. State kept across time must
be cleaned up when the player dies, unequips, leaves or gets knocked.

Server kit (`CombatService`, "weapon modules"): `Targets(attacker, center, radius)`, `TargetFromPart(part, attacker)`,
`Sees(from, target)`, `Hit(target, attacker, opts)` (knock / hurt), `Tap` (no knock), `Pin`, `Unpin`, `Explode`, `Push(player, velocity)`,
`DropLoot`, `IsCarrying`, `MayEnter(player, position, allowPlots?)`, `InSpecialArea(char)` (`Shared/SpecialArea`: new mini-games add their attribute there; nobody can hit you, so your own weapons must do nothing either: check it, `tests/untouchable_test`), `OnHitFilter(fn)` (parry),
`OnBusy(fn(player) -> boolean)` (no weapons for now), `Cooldown(player, key, seconds)`, `ClearCooldown`, `Fx(weaponId, kind, attacker, data, except?)`, `FxTo`, `RayParams(char)`,
`MuzzlePos`, `BuildModel(modelId, anchored, cframe)`, `Stepper(fn, cleanup)`, `GetBarrel`, `ExplodeBarrel`, `HitBarrels(center, radius, attacker)`, `VehicleFromPart`, `Notify`, `Sfx`,
`IsKnocked`, `IsPinned`, `VehicleOf`, `GetAlive`, `IsVector`, `AddProp` / `HitProps` (breakable placed things: area hits call
`HitProps(center, radius, attacker, damage)`), `AddProjectile` / `Projectiles` (things in flight that can be caught),
`LaunchRocket(player, origin, dir)`.
A target is a player (`State` "player" | "thief") or a hater dummy (`State` "dummy", `DummyService`): weapons work on both.
`target.Dummy.Giant` = the server boss: hits count, but don't move, swap, capture or put effects on it (`tests/weapon_boss_test`).

Client kit (`UI/Weapons`): `Send(action, payload)`, `Aim(range, center?)` -> `{ Position, Origin, Direction, Touch }`, `CanUse()`,
`Tool()`, `Def()`, `Muzzle(tool)`, `SetCharge(alpha?, color?)`, `SetCooldown("Primary" | "Alt", seconds)`.
Buttons: "Primary" = click / FIRE, "Alt" = right mouse / L2 / ALT. `Cancel` comes instead of `End` when the player is knocked,
dies, unequips or opens a panel.

`UI/WeaponFeel` (API in its header): body animations, held poses, hit stop, camera, impact, trail, launch.
A landed `kit.Hit` / `kit.Tap` already gives everyone the impact, and the attacker hit stop, shake, marker and sound.

**The shooter's own effects start on the button press.** The server sends `kit.Fx(..., except = shooter)` for the others.
Moving a player = `kit.Push` (their client applies it). Never set the velocity or network owner of a player on the server.

### Effects that last (`WeaponStatus`)

Bubble, Chicken, Cone, Slip, Flat, Lag and Cancelled are shared by all weapons: numbers `src/shared/WeaponStatus.luau`, rules
`src/server/WeaponStatus.luau`, drawing and body movement `src/client/UI/WeaponStatus.luau`, models `status_<kind>`.
`kit.Status.Apply(target, attacker, kind, { Dir?, Self? }) -> boolean` after a landed `kit.Tap`; `End(player)`, `Of(player)`.
One effect at a time, 3 s without a new one afterwards, any real hit ends it, thieves get the short version, loot ends those with `Self`.
`Busy` kinds set the character attribute `StatusBusy` (no weapons). Words over a head: `Feel.Word(pos, text)`.

### Checking without Studio

`tests/lib/weapon_world.luau` is a small fake Roblox that runs the real CombatService, dummies and your server module, or the real
client UI + your client module (API in its header, example `tests/weapon_ban_hammer_test.luau`, one process per side):
`lune run tests/weapon_ban_hammer_test server` and `... client`.
