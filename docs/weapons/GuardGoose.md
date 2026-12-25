# Guard Goose

## How it works

- **FIRE / click:** a goose runs after the person closest to where you aim (9 s). A bite makes them hop and lose a little health if they are a thief. After 4 bites it leaves, proud.
- **ALT, Stand guard:** the goose stays here for 45 s and chases everybody who comes closer than 20 studs, never further than 45 from its post.
- Two hits with any weapon send it away. One goose per player. It never enters a foreign base or an island its owner has not unlocked.
- The server moves one invisible part in `workspace.GuardGeese` (attributes `Owner`, `Mode`); every client draws the bird on it.

## Numbers

`src/shared/Weapons/GuardGoose.luau`; range 45, cooldown 12 s, damage 8 in `Config.WeaponList`.

## Review log

1. Correctness: the floor was looked for from 8 studs up, so under a low ceiling the goose jumped on the roof. **Fixed:** 3 studs, 8 only while it hops a wall. A goose that stopped right after a hop also stayed in the air, now it comes down.
2. Abuse: a shotgun blast as many hits. **Checked:** one hit per attacker in 0.25 s.
3. Feel: geese on other islands were animated too. **Fixed:** 450 stud limit.

## Check in Studio

- Path over bridges, stairs and hub decorations (it walks straight, no path finding).
- Loudness of the honking when several geese are out.


Test: `lune run tests/weapon_pack2_test server` and `... client guard_goose` (one file for the five weapons of 2026-12-25).
