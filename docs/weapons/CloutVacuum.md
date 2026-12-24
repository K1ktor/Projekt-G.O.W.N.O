# Clout Vacuum

Files: `src/{shared,server,client}/Weapons/CloutVacuum.luau`, `src/shared/Models/Weapons/CloutVacuum.luau`, `tests/weapon_clout_vacuum_test.luau`.

## How it works

- **Hold** = suck. The client repeats `Suck(aim)` 8 times a second, the server runs the cone (26 studs, 30 degrees each side, line of sight).
  - Barrels and smashable map props leave the map for a while (`Parent = nil`, then back): their services skip things without a parent, so nothing has to be registered again.
  - Rockets and other catchable projectiles go into the tank. Your own do not.
  - Nothing around for 0.8 s: junk (duck, cone, ring light) pops out of the ground, so there is always ammo.
  - People are tugged (`kit.Push`, 5 times a second, running away works). At the nozzle they are pinned head first for 0.8 s, then spat out in the aim direction. Dummies too.
- **Release or tap** = shoot the last item: barrel explodes, rocket flies as yours, junk knocks on a direct hit and bounces for show. Empty tank = a puff that shoves.
- With somebody in the nozzle, letting go only aims the spit.
- **Alt** = empty the tank.
- Skill: catch rockets, order of the tank (last in, first out), lead and arc of the shot, recoil jump (shoot down), aiming the spit.
- Weak: slow, one victim at a time, full tank = 15% slower walk, no use without line of sight.
- The tank is on the tool: parts `Slot1..3` and attribute `Tank` ("duck,barrel").

## Numbers

All in `src/shared/Weapons/CloutVacuum.luau`; cooldown 1 s and junk / spit damage 45 in `Config.WeaponList`.

## Review log

### Round 1 (correctness)

1. Client `End` returned early in a special area without stopping: walk into the Viral Run while holding = sucking forever (sound, cone, messages). Sitting down in a car while holding had the same result. **Fix:** `End` always stops first; the step stops when seated or in a special area.
2. Client `syncItems` runs 0.7 s after a shot. Switch to another weapon in that time and it hides that weapon's charge bar. **Fix:** ignored when the vacuum is put away.
3. A swallowed dummy whose hold is aborted (shooter dies or unequips) stayed wherever the nozzle was, for good. **Fix:** goes back home.
4. Car hits a prop in the 0.1 s between "taken" and "removed": MapService builds a fresh one after 10 s, and the vacuum then puts the flying debris back as a second copy. **Fix:** only things still anchored in their place are removed.
5. `End` removes the closest shot of the shooter at any distance: a late `End` of a barrel that is already gone deletes a junk that still bounces elsewhere. **Fix:** only within 40 studs.
6. The client thinks the nozzle is free after 0.8 s, the server after 0.96 s: a release in between was shown as a shot that never happened. **Fix:** plugged until the spit arrives (or 1 s).

### Round 2 (abuse, fairness, phone)

1. Projectiles were caught through walls: no line of sight check, unlike everything else in the cone. **Fix:** same ray as for barrels.
2. Pinning somebody who blocks (hit filter of a parry weapon) or is pin-immune was tried again every 0.1 s: ten parries a second with their effects. **Fix:** one try per second and victim.
3. Teleporting (Home button) with a victim in the nozzle took the victim along, for a thief even into the owner's base. **Fix:** a jump of more than 12 studs leaves the victim where they are.
4. Suck, drop, suck: 30 players could strip the map of props and make the server re-replicate hundreds of parts a second. **Fix:** at most 40 things missing at once, then only ground junk (sent as an effect, no instances).

### Round 3 (feel and looks)

1. The victim only learned about the suction by moving strangely: with the vacuum behind them there was no sign of it before they were in the nozzle. **Fix:** whoever stands in a cone gets a light shake and a wind sound, from any side.
2. A junk hit had no punchline: the duck just vanished on contact. **Fix:** it hops off the head of the victim.
3. All shots sounded the same, so you could not hear whether a barrel or a duck is coming. **Fix:** a pitch per item, barrel low, duck high; the spit is a low burp.
4. Nothing said "full" except the small bar: people hold on for a fourth item that never comes. **Fix:** the motor chokes audibly, for everybody around.
5. Dropping a barrel showed a traffic cone (a workaround, because barrels vanish on the first contact). **Fix:** dropped things have their own flag and all bounce.
6. No kick when an item lands in the tank; the refill felt weightless. **Fix:** small shake and a stronger pop in the item colour.
7. Frozen or swallowed while holding, your own cone and motor kept running although the server had stopped (the core's `CanUse` ignores `Pinned`). **Fix:** `Pinned` counts as blocked here.

Model: silhouette, face and tank read well from all sides; three empty bubbles in the tank show the capacity. Nothing to change.

## Check in Studio

- Tug strength: the humanoid brakes after every push. Standing still should drift in within about 3 s, running away should escape. Tune `TugFar` / `TugNear`.
- The victim in the nozzle: pose (head in, legs out), spin, no jerk when released, and that the anchored body does not block the shooter's walking.
- A swallowed barrel, tree or lamp: the client copy appears before the original disappears, also with lag and streaming; the original comes back in one piece.
- Shots: the predicted arc matches where the server hits; barrel explosion against walls.
- Recoil jump height, camera shake while holding, the motor sound (car engine loop, pitched up) and the choking.
- FIRE / ALT on a phone and the triggers on a gamepad; the size of the model on screen.
