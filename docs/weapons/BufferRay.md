# Buffering Ray

## How it works

- **FIRE / click:** a beam with a little aim assist. The target lags for 3.5 s (thief 1.8 s): every 0.7 s they jump back to where they were 0.5 s ago. They can still shoot. Effect `Lag` in `WeaponStatus`, the victim's client moves the body.
- **ALT, Rewind:** you run your own last 3 seconds backwards in 0.45 s. Cooldown 12 s, not with loot, not back through a teleport or into a place you may not enter. The server keeps the path, the client only plays it.

## Before the rework (2026-12-25)

A plain 2 s freeze in an ice block.

## Check in Studio

- Does the lag feel funny or annoying for the victim? `Every` / `Back` in `src/shared/WeaponStatus.luau`.
- Rewind through thin walls or doors that closed meanwhile.

Test: `lune run tests/weapon_reworked_test server` and `... client buffer_ray`.
