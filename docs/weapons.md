# Weapons: research, design and contract

Stats live only in `Config.WeaponList`. This doc explains why each weapon exists and how code and models fit together.

## 1. What popular Roblox tycoons / steal games use (checked 2026-12-21)

| Archetype | Examples | Our answer |
|---|---|---|
| Slap / bat with knockback, many tiers | Steal a Brainrot: Slap ($500) up to Splatter Slap ($75M) | Clapback Glove, Ban Hammer |
| Trap | Steal a Brainrot: Trap ($1K, max 5), Subspace Mine | Clickbait Trap |
| SMG / assault rifle | War Tycoon: UMP-45, P90, G36C; Military Base Tycoon: Uzi, MP5K, AK-47 | Comment Spammer |
| Shotgun | War Tycoon: Spas-12; Military Base Tycoon: Ithaca | Confetti Cannon |
| Freeze / stun | Steal a Brainrot: Taser, Medusa's Head | Buffering Ray |
| Sniper | War Tycoon: M40, AWP; Military Base Tycoon: Barrett | Paparazzi Lens |
| Area scream | Steal a Brainrot: Megaphone | Beef Megaphone |
| Rocket launcher | Military Base Tycoon: RPG | Drama Launcher |
| Homing | Steal a Brainrot: Heatseeker; Military Base Tycoon: Guided Rocket Launcher | Bot Swarm |
| Late-game super gun | Military Base Tycoon: Railgun; Steal a Brainrot: Laser Cape | Cancel Cannon |

Sources: allthings.how (Steal a Brainrot shop list), ofzenandcomputing.com (gears), sportskeeda.com and supercheats.com
(War Tycoon), DevForum "Military Base Tycoon - Patch Notes".

Lessons: price ladder from pocket change to late game, every step changes HOW you fight, the first upgrade is
cheap and needs no building, and weapons mostly protect the base from thieves.

## 2. Rules

- Everything is a parody of influencer life. Toy look, no real brands, platform logos, real gun names, blood or gore.
- Players without loot get knocked, thieves carrying loot lose HP. Every hit goes through `CombatService.Knock`,
  so base safety, Domain Clash immunity and knock immunity stay in one place.
- Server decides hits. Client sends only `WeaponFire(weaponId, targetPosition)`.

## 3. Model contract (`src/shared/Models/WeaponModels.luau`)

Pure Luau (no Roblox globals, no requires), so the luau CLI can run it.
- `WeaponModels.build({ id = weaponId }) -> spec` (PartSpec, see `ModelSpec.luau`), `nil` for an unknown id.
- `WeaponModels.samples` = list of `{ id = ... }` for every model.
- Hand space: origin = centre of the grip inside the right hand, **-Z = forward (muzzle / striking end), +Y = up**.
  Studs; a character is about 5 tall.
- `spec.meta = { muzzle = {x,y,z}?, grip = {x,y,z,rxDeg,ryDeg,rzDeg}?, length = n }`. `grip` becomes `Tool.Grip`
  (default identity). Every shooting weapon has `muzzle`.
- Optional extra meta: `spin` (pivot of the `g="spin"` parts), `scope`, and for the trap `hingeL`/`hingeR`/`closeDeg`.
- Groups `g`: `"glow"` (parts that light up on fire/charge), `"spin"`, `"body"`.
- World/projectile models, centred on the origin, front -Z: `clickbait_trap_placed` (y=0 is the ground; jaw parts
  `g="jawL"` / `g="jawR"`), `drama_rocket_shell`, `bot_swarm_drone`.
- Max about 60 parts per held weapon, 25 per projectile, 40 for the trap.
