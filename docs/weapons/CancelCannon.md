# Cancel Cannon

## How it works

- **Hold FIRE:** charges (0.5 s minimum, full at 1.8 s, fires by itself after 4 s). A fuller charge = a wider beam (2.5 to 6 studs) and more damage to thieves (60 to 100).
- **Let go:** the line locks and shows for 0.35 s where it will hit, then the beam goes through people, cars and barrels up to the first wall.
- Everybody in it flies away and is a grey "deleted user" without weapons for 5 s (thief 2.5 s): effect `Cancelled` in `WeaponStatus`.
- Knocked, held or put away while charging = no shot.

## Before the rework (2026-12-25)

One click, 0.8 s wait with a direction locked from the start, a normal knockdown.

## Check in Studio

- Is 0.35 s of warning fair, is the line visible from the side?
- Letting go of the button on touch after sliding the thumb off it.

Test: `lune run tests/weapon_reworked_test server` and `... client cancel_cannon`.
