# Bubblegum Blaster

## How it works

- **FIRE / click:** a slow gum bubble (62 studs/s). The first player or hater dummy it touches is swallowed: a small hit, then they float up for 4 s (thief 1.6 s) without weapons. Tapping fast (10 taps) or any real hit pops it.
- **ALT, Bubble ride:** a bubble around yourself, you steer it for 4 s. One tap pops it. Not with loot or a crate, and grabbing loot ends it.
- A bubble bursts at a base wall or a locked island, so it is no way in. Walls stop the shot.
- The effect itself is `Bubble` in `WeaponStatus` (`docs/weapons.md`, "Effects that last").

## Numbers

`src/shared/Weapons/BubbleBlaster.luau`, `src/shared/WeaponStatus.luau`; range 85, cooldown 5 s, damage 10 in `Config.WeaponList`.

## Review log

1. Correctness: a bubble that rose straight up into a locked zone pushed the player with a NaN velocity (unit vector of zero). **Fixed**, test added.
2. Abuse: a thief could grab loot during a ride and float home. **Fixed:** loot ends every effect you gave yourself.
3. Feel: every client drew every shot on the whole map. **Fixed:** nothing is drawn further than 450 studs from the camera.

## Check in Studio

- Floating with real physics: height, wobble, landing on the feet after the pop.
- Ten taps on a phone: too easy or too hard? The FIRE button must not swallow them.


Test: `lune run tests/weapon_pack2_test server` and `... client bubble_blaster` (one file for the five weapons of 2026-12-25).
