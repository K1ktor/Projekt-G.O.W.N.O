# Drama Launcher

## How it works

- **FIRE / click:** a rocket that turns towards where you look (2.4 radians/s) as long as you hold the launcher. **ALT:** blow it up in the air.
- The blast (18 studs, walls protect) throws people high up. Your own rocket closer than 14 studs throws you too, without damage: rocket jump. Not with loot.
- The server moves an invisible part in `workspace.DramaRockets`. The shooter sees their own copy from the press on, everybody else a model on that part.
- `kit.LaunchRocket(player, origin, dir)`: straight rocket for the vacuum and the parry.

## Before the rework (2026-12-25)

A straight rocket that appeared after the server's answer, a normal knockdown.

## Check in Studio

- Does the own copy explode where the real one does with real ping? Same steering maths, but the aim arrives later.
- Steering with a thumb while running.

Test: `lune run tests/weapon_reworked_test server` and `... client drama_rocket`.
