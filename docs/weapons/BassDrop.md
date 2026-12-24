# Bass Drop (`bass_drop`)

A speaker with a face: a trampoline for everyone, a bomb for you.

## How it works
- **Primary = throw.** The speaker leaves the hand on the press, flips through a short arc (max 14 studs) and lands with a squash. Max 2, the third replaces the oldest. Refused in other people's bases, locked zones, special areas, from a car, on slopes, cars and barrels; a refusal costs no cooldown.
- **Trampoline for everyone.** Landing on the cone bounces you, the owner highest, higher with jump held and with every bounce in a row (the pitch climbs too). Walking into the side hops you onto it. The speaker never blocks anybody (no collision), only shots stop on it. Within 25 studs of a base or island its owner may not enter, and while you carry loot, the bounce is only a bit higher than a jump.
- **Alt = drop the bass**, all your rested speakers at once: 0.45 s of rising sound, swelling speaker and a disc with the exact radius (red = not yours, purple = yours), then the shockwave. Strangers and dummies fly up and away from the speaker, two overlapping speakers launch 25% harder, thieves are hurt, barrels explode, enemy speakers take a hit. You next to it: rocket-jump.
- **The launch is not a knock.** The victim somersaults 0.7 s but is not "Knocked", so they have no immunity and the next weapon hits them in the air. Exceptions: drivers and frozen / trapped players get a real knock (that is what frees them), dummies go down.
- **Then the speakers sleep 8 s** (grey, sagging, eyes shut), exactly as long as the Alt cooldown. A speaker thrown meanwhile sleeps too. Chosen over "used up after 3 drops": you always see on the speaker itself if Alt is ready.
- Two hits from others break it (one volley = one hit); breaking it during the warning stops the drop. It lives 90 s, stays when you switch weapons and **when you die** (it is a placed thing like the trap; without you alive and holding the weapon it is only a trampoline). It goes when you leave.
- Roblox friends (`MonetizationService.IsFriend`) get the rocket-jump instead of the hit.

Technical: the server only keeps one invisible part per speaker in `workspace.BassSpeakers` (attributes Owner, State, Hurt). Client weapon modules load for every player, so every client builds the model and bounces its own character; late joiners and streaming work by themselves.

## Numbers
All in `src/shared/Weapons/BassDrop.luau`; Range 14, Cooldown 3, Damage 35 in Config.

## Review log
### Round 1 (correctness)
1. A throw at a wall lands 0.4 studs from it, so half of the 4.4 wide cabinet and half of the landing zone are inside the wall. **Fixed:** pushed out by half a cabinet, with a second ray so it can't pass through a wall behind you.
2. When the server rejects a throw by its cooldown (network jitter) it says nothing: the ghost speaker stands there 1.5 s, vanishes, and the client still waits the full 3 s. **Fixed:** sends "Refused" (ghost gone, ready again).
3. The owner's raised arms are lowered by a timer 0.85 s after the drop. Switch to a charging weapon in that time and the timer cancels that weapon's pose. **Fixed:** no timer; the Slam ends it, or the removal / refusal of the speaker.
4. A side hop counts as a bounce in the chain: the first real bounce already says "x2" and is higher. **Fixed:** own chain clock.
5. Right when the cooldown ends the speaker is still asleep for one ping: Alt then says "Throw a speaker first!" although two stand there. **Fixed:** own text.
6. Every client builds the 50-part model for a throw anywhere on the map, even far outside its streaming range, only to delete it 1.5 s later. **Fixed:** ignored beyond 250 studs (the real part brings the model when it streams in).

### Round 2 (abuse and fairness)
1. The bounce (up to 35 studs) and the rocket-jump (30) clear base walls and the fields of locked islands. PlotService turns its own Gravity Pad off inside foreign bases for exactly this reason ("a boosted jump never clears another player's wall"). **Fixed:** a speaker within 25 studs of a base or island its owner may not enter is "Low": 58 up (a bit more than a normal jump) for bounce and ride.
2. Griefing: throw it under somebody who is AFK or holds a prompt and they bounce on the spot for 90 s, because nothing ever moves them off the cone. **Fixed:** without move input a stranger's speaker slides you off, at once from the side hop, from the 4th bounce on top.
3. The rocket-jump ignores walls: the drop launches you through a floor or from the next room. **Fixed:** wall check.
4. Speakers can be stacked on the same spot: flickering models, and the "two speakers" bonus for free. **Fixed:** refused on top of another speaker (the own one that is being replaced does not count).
5. No rocket-jump with stolen loot, but with the Swelling Crate (`CarryingSwellCrate`, no teleport allowed either) it works. **Fixed.**

### Round 3 (feel and looks)
1. The combo does not work in practice: 46 sideways for about a second puts the victim 45 studs away, out of reach of every melee weapon. **Fixed:** 24 sideways, 70 to 100 up: down again about 20 studs away.
2. The speaker leaves the hand on frame 1, before the arm has even wound up (Throw releases after 0.12 s): it looks like it teleports out of the body. **Fixed:** it waits 0.1 s in the hand while the arm goes back, then flies.
3. At the peak of the drop the speaker turns grey and falls asleep in the same frame, so the biggest moment is its dullest frame. **Fixed:** full colour for 0.35 s, then asleep.
4. One hit out of two is invisible after the "OW!": nobody can tell a damaged speaker from a new one. **Fixed:** after the first hit it stays crooked.
5. Catching three people in one drop feels the same as catching one: no reward for the hard thing. **Fixed:** "3x BASS!" and a rising sting for the owner from 2 victims on.

## Check in Studio
- Bounce at high fall speed and at low frame rates (the check runs once per frame, before the ground stops you).
- The hop from the side and the rocket-jump start with `ChangeState(Jumping)` + one frame: is the full height reached from the ground?
- Holding jump is read from `Humanoid.Jump`: is it true in the air on keyboard, touch and gamepad?
- The somersault: PlatformStand for 0.7 s set by the victim's own client; do they land on their feet, and does a second weapon in the air take over cleanly?
- Phone: with a flat camera the centre of the screen always gives the full 14 studs; is throwing at your own feet comfortable?
- Sounds (rising "Lock", drop layers with two speakers at once, the quiet beat) and the visibility of the red disc on uneven ground.
- Frame time with many speakers in view: 50 parts each, all written only while they squash, the 5 cone parts on every frame.
