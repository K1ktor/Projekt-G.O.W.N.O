# Selfie Hook (`selfie_stick`)

Free starter weapon. A telescopic selfie stick whose phone flies out and grabs things.

## How it works

- **Press** (FIRE / click): the phone flies at once. The client decides what it grabs and tells the server: `Fire { From, Point, Target?, Anchor? }`.
- **Scenery, tap**: zip there in an arc. A hit up to 11 studs under a ledge ends on top of it, other walls end with a small hop.
- **Scenery, hold** (or ALT): swing. Movement keys steer, the stick slowly gets shorter. Letting go keeps the momentum, Jump adds a boost. Jump also works in the middle of a zip. Needs a point above you, otherwise it is a zip.
- **Person / hater dummy**: yanked to 4 studs in front of you, short stagger, flash and a polaroid with their face. Thieves: 10 damage and dragged up to 30 studs, the loot stays with them.
- **Miss**: 2 s cooldown.
- A dot shows what the phone would grab: blue = scenery, pink = a person, no dot = out of range.
- **Chain**: every hook thrown before you land adds speed (up to 4 steps) and a higher whoosh.
- Moving yourself is off with loot, in cars and in special areas (Viral Run, Cloud Climb, ferry, Domain Clash).
- The client moves its own character (own velocity in `PreSimulation`, the real one wins after a bump). The server checks the anchor (same ray), then watches every 0.1 s until `Land`: entering a foreign base or a locked island = `Stop` with the last allowed position.
- Animations `HookCast` and `HookYank` are added to `Feel.Styles` by the client module.

## Numbers

All in `src/shared/Weapons/SelfieHook.luau`, range / damage / cooldown in `Config.WeaponList`.

## Review log

### Round 1 (correctness)

1. Letting go of a swing near a wall threw you backwards: the ledge push of a zip was also used after a swing or a jump (found by the test). **Fix:** the push belongs only to the end of a zip (`glide(m, v, vault)`), test added.
2. The flying phone could be hit by the aim ray (`ModelSpec` leaves `CanQuery` on), so with the phone stuck on a wall the next aim point was the phone itself. **Fix:** `CanQuery = false` on the template.
3. A hit claimed by the client and refused by the server (safe player, lag) started the 2 s miss cooldown only on the server. The next hook then moved the client without any server check, and nobody else saw it. **Fix:** only an honest miss (no Target, no Anchor) costs 2 s on both sides, and an anchor sent during the cooldown gets `Stop`.
4. The phone let go of a yanked person after 0.3 s counted from the throw, so at long range it was gone before they started to fly. **Fix:** it stays for the flight + 0.45 s and follows them in.
5. In a car the ray starts inside the car and always hits it: every press was a miss. **Fix:** no hook from a seat, with a hint; the server ignores it too.
6. `kit.Muzzle` can be nil for a tool that is not fully streamed in: an error every frame for that rope. **Fix:** the rope is dropped.
7. Touching a ladder or water in the glide: the humanoid climbs or swims while we keep pushing for up to 4 s. **Fix:** both states end the move.
8. `Stop` with no character: the denied sound got a nil position. **Fix:** played in 2D.

### Round 2 (abuse and fairness)

1. A friend could speed up a thief: standing in the thief's base he pulled him in 30 studs, because the thief may enter his own base. The same way anyone could pull a thief out of a third player's base. **Fix:** thieves move only where the shooter may go himself (neutral ground, his own base).
2. The allowed distance between the claimed throw point and the real head grew to 37 studs, from a speed the client itself reports: a cheater got 97 studs of range. At the hit itself the distance was not checked again. **Fix:** 0.15 s of movement (at most 25 studs), and range + 15 at the hit.
3. Empty plots count as somebody's base in `kit.MayEnter`: on a quiet server a swing through the hub bounced off invisible walls around empty lots. **Fix:** a plot without an owner is no ban for the hook.
4. A player in the rebirth ascension (`Ascending`) could be pulled out of it, `kit.TargetFromPart` does not know that attribute. **Fix:** `kit.InSpecialArea(target)` = touched, not moved.
5. A hook thrown, then loot picked up while the phone was still flying: the server had already allowed the anchor and only noticed 0.1 s later. Checked: the watch stops it and the client checks again on contact. No change.
6. Spam: a refused hook costs the normal cooldown, `Stop` goes only to the sender, the core caps messages at 20/s. A held-down victim is moved at most once per 4 s. No change.
7. Phone: the server's 4-stud limit beside the line looked tighter than the 4.5 of the touch assist, but the client aims `Point` at the target itself, so only movement during the ping counts. No change.

### Round 3 (feel and looks)

1. A miss costs 2 s, but nothing showed what is in range: 60 studs are hard to judge, worst on a phone with no cursor. **Fix:** a dot on the thing the phone would grab, 20 times a second and only while the stick is in the hand.
2. The skill ceiling was low: the tenth swing in a row felt exactly like the first one. **Fix:** chain: +8 studs/s on the speed limits per hook without landing, up to +32.
3. The model's yellow face with two big eyes and teeth looked like a known cartoon character, and the mouth was three stiff bars. **Fix:** navy screen with one round neon grin, no resemblance left.
4. A miss was silent at the far end: the phone just turned around. **Fix:** a short sad blip.
5. The full-screen white flash on every selfie was strong (0.45) for something that can happen every 0.6 s. **Fix:** 0.22, only for the two people in the picture.
6. All hooks sounded the same, whatever they caught or however fast you were. **Fix:** the take-off sound rises with the chain.

## Check in Studio

- Humanoid feel: take-off from the ground (Jumping state), low swings over the ground, landing on ledges.
- `JumpRequest` repeats while the key is held (only a fresh press may count), and works with the thumb jump button.
- The yanked player really lands about 4 studs in front with real friction and ping.
- The phone on the held tool is hidden while it flies, also in first person.
- Polaroid thumbnail (`rbxthumb`) loads, size on a phone screen.
- Stop at a base border: position correction without a visible jerk.
