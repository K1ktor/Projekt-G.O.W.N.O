# Banana-rang

## How it works

- **FIRE / click:** flies out in a curve to where you aim and comes back to your hand. Everybody it touches slips and slides in the direction they were running (1.2 s, thief 0.7 s), once per throw, on the way out or back. A wall sends it back early.
- **Click again while it comes back** (closer than 16 studs): caught. The cooldown is gone and the next throw is faster, up to 6 in a row. One try per throw, too early = the streak ends.
- Server and clients run the same flight maths (`T.Step`); only start, catch and end are sent.

## Numbers

`src/shared/Weapons/BananaRang.luau`; range 48, cooldown 3.5 s, damage 20 in `Config.WeaponList`. No Armory needed: it is the first weapon to buy.

## Review log

1. Correctness: without an answer of the server the banana circled forever on the thrower's screen. **Fixed:** gone 0.6 s after it is home.
2. Abuse: catch streaks could keep one player on the ground. **Checked:** 3 s without new effects after each one, test covers chaining.
3. Feel: the held banana covered the view from behind. **Fixed:** held by its end, arch forward.

## Check in Studio

- Is a catch possible with real ping (the server allows 4 studs more)?
- Sliding on slopes and bridges.


Test: `lune run tests/weapon_pack2_test server` and `... client banana_rang` (one file for the five weapons of 2026-12-25).
