# Piano Delivery

## How it works

- **FIRE / click:** you call the courier. 1.5 s later a piano, a fridge, a giant rubber duck or a bathtub lands on the spot. Everybody sees the danger zone, the shadow and hears the whistle.
- Closer than 8 studs = flattened to a pancake for 2 s (thief 1 s and 70 damage), 8 to 15 studs = blown away. A roof above the head saves you. Your own delivery flattens you too.
- Refused (no cooldown): no ground, a roof above the spot, a foreign base or locked island, a mini-game.

## Numbers

`src/shared/Weapons/PianoDrop.luau`; range 120, cooldown 14 s, damage 70 in `Config.WeaponList`.

## Review log

1. Correctness: hiding under a roof after the order. **Checked:** the roof counts per person on landing, test covers it.
2. Abuse: ordering into a base. **Checked:** refused, and players in their own base are not targets.
3. Feel: far deliveries. **Checked:** the shake fades with distance, nothing is drawn beyond 450 studs.

## Check in Studio

- Is 1.5 s enough to run out, and is the shadow visible on dark ground?
- Frame rate on a phone when several fall at once.


Test: `lune run tests/weapon_pack2_test server` and `... client piano_drop` (one file for the five weapons of 2026-12-25).
