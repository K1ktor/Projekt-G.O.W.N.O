# Clapback Glove

Files: `src/{shared,server,client}/Weapons/ClapbackGlove.luau`, model `src/shared/Models/Weapons/ClapbackGlove.luau`,
test `tests/weapon_clapback_glove_test.luau`.

## How it works

- **Press = slap at once** (step forward, light shove). Three landed in a row on the same target knock it over.
- **Keep holding = charge.** The same press flows into the wind-up after 0.2 s. The glove grows through 3 levels, you walk
  slower, everybody sees it. Let go = charged slap. Held too long = fizzle. Alt cancels a charge into a parry (a feint).
- **Level 3 = HOME RUN.** The server shortens the throw until it ends on an island, not in a locked zone or a base.
  Everybody sees a live distance counter, the server measures the final result.
- **Alt = parry.** Any blockable hit in the window does nothing; an attacker close by gets it back ("CLAPBACK!"), a home
  run comes back as a home run. The return hit is `Unblockable`, so two parries never loop. Rockets fly off where you aim.
- Thieves with loot are hurt and only shoved a little, so a friend can't throw the loot home.

Messages client -> server: `Slap(aim)`, `Charge`, `Release(aim)`, `Drop`, `Parry(aim)`. The server times the charge itself.
Effects server -> others: `Slap`, `Charge`, `Uncharge`, `Swing(level)`, `Parry`; to everybody: `Clap`, `HomeRun`, `Landed`.

## Numbers

All in `src/shared/Weapons/ClapbackGlove.luau`.

| | press after | reach | thief damage | launch out / up | knocked |
|---|---|---|---|---|---|
| Slap | tap, every 0.45 s | 9 | 10 | 26 / 9 (shove) | no; third in a row 1 s |
| Level 1 | 0.45 s | 9 | 30 | 55 / 40 | 1 s |
| Level 2 | 0.9 s | 10 | 45 | 95 / 65 | 1.15 s |
| Level 3 | 1.4 s | 11 | 70 | 165 / 135, perfect x1.18 | 1.8 s, perfect 2.05 s |

Fizzle after 4 s. Recovery after a charged slap 0.7 s. Parry window 0.35 s, a miss costs 1 s, answers up to 14 studs away.

## Review log

### Round 1 (correctness)

1. Client: `WalkSpeed` is a 32-bit float. `20.5 * 0.6` read back differs from the Lua number, so the "nobody changed it"
   check fails and the player stays slow for good.
   Fixed: the value is read back after setting it.
2. Server: `PlatformStand` bodies slide. A home run lands after about 1.4 s but lay knocked until 2.4 s: a slide of 100+ studs,
   far past the checked landing spot and into the void. Level 2 has the same problem.
   Fixed: knock time = flight + about 0.4 s, and the slide (`T.Slide`) is part of the ground check.
3. Client: after a charged swing the big glove stays 0.4 s. Unequip or death in that time left it loose, falling through the map.
   Fixed: the copy goes away as soon as the tool changes its parent.
4. Client: a slap pressed early waits up to 0.17 s. Switching weapons in that time sent `Slap` to the other weapon.
   Fixed: only when the same tool is still in the hand.
5. Server: `measure` gives up when nothing moves for 0.3 s after 0.5 s. A victim with a slow connection launches later than
   that: "0 m". A lag gap of 0.4 s counted as a teleport.
   Fixed: 0.9 s before "stopped" counts, teleport limit 120 studs per frame.
6. Server: rays to barrels and rockets stop on invisible non-colliding trigger parts.
   Fixed: `firstSolid` respects CanCollide.

### Round 2 (abuse and fairness)

1. Server: a modified client could send `Charge` + `Release` every 0.25 s and get a level 1 knock each time: `Release` set the
   recovery but nothing checked it. About 120 damage per second against thieves.
   Fixed: no charge and no slap before `RecoverUntil`; the client waits with the charge too.
2. Server: `Charge` / `Drop` spam (20 per second) goes to every player, and each one makes the others build a 27-part glove.
   Fixed: a new charge at most every 0.25 s.
3. Server: slapping a driver pushed the root, which is part of the whole car: one slap stopped a racing car (`kit.Tap` does not
   check seats).
   Fixed: no push on seated targets. Better fixed in the core for all weapons.
4. Server: a parry answered attackers on the other side of a wall (an explosion next door).
   Fixed: `kit.Sees` before the answer.
5. Server: the slide after a home run could end in a base or a locked zone; only the landing spot was checked.
   Fixed: both ends of the slide are checked.
6. Server: the distance is made from the victim's own position, so a cheating victim could show any number.
   Fixed: capped (`MaxMeters`, above the longest real throw).
7. Client, phone and gamepad: aim = middle of the screen. A player standing between the camera and you made the slap go backwards.
   Fixed: slaps go where the camera looks. The parry keeps the exact point, because it aims rockets.

### Round 3 (feel and looks)

1. No skill in the charge: hold to the end, wait up to 4 s, let go. The best release should need timing.
   Fixed: letting go in the first 0.25 s of level 3 is PERFECT (about 40% further); the charge bar turns white then.
2. Level 3 glowed pink-red on a pink glove: the most dangerous state was the hardest to see.
   Fixed: green, yellow, red, and the glow gets stronger.
3. A home run into the nearest wall said "3 m!". That is the funniest case and it looked like a failure.
   Fixed: under 12 m it says "SPLAT!".
4. The fizzle was only a sound; nobody understood why the glove shrank.
   Fixed: "pfff..." over your head.
5. `Feel.Impact` draws nothing further than 250 studs from the camera, and home runs land beyond that. The attacker saw a
   plain text pop in.
   Fixed: the result text grows in and carries the stars itself; text has no distance limit.
6. The wind-up pose jumped in: a held pose waits for the running slap animation (0.36 s) but eases in unseen meanwhile.
   Fixed: the pose starts when the slap animation ends.
7. At 1.9x plus the pop the glove is 13 studs tall and can cover the view, worst on a phone.
   Fixed: 1.7x at full charge. To be checked in Studio.
8. The client picks the third (uppercut) animation by its own presses, the server counts landed hits. After a miss the
   uppercut may come without a knock.
   Not fixed: waiting for the server would cost the instant response. It is only the animation.

## Check in Studio

- The big glove: size on screen while charging (PC and phone), no jump when it appears, copy follows the hand of others.
- Real flight and slide length, bouncing on buildings and base roofs, and that victims stay on the island.
- The step forward: does it feel like a lunge (Humanoid brakes it fast), and does turning the character fight the walking.
- Parry timing with real ping, and against the other weapons.
- Slap directions of the three animations, and which side of the glove hits.
- Home run counter when the victim is far away or streamed out.
- Sounds: levels, crack of the bat, volume next to several players.
