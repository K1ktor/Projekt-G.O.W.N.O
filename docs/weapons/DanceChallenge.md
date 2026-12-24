# Dance Challenge (`dance_challenge`)

Disco ball grenade. Everybody near it has to dance, thieves drop their loot, good rhythm sets you free sooner.

## How it works

- Hold = the arc and the party radius are shown, release = throw. A tap throws at the aim point. Walls bounce the ball (bank shots).
- The server computes the whole flight at once (`T.Path`) and sends start, aim and landing point. Every client flies its own
  copy of the ball on that path, so it is smooth for everybody and the thrower sees it at once. The ball can be caught in flight (`Kind = "disco"`).
- The radius is on the ground from the throw on. After landing: 0.7 s fuse with a shrinking ring. Then the ball rises, the floor
  lights up and everybody in range **with a free line to the ball** dances, the thrower too. One dance per ball, all in sync.
- Protected: owners in their own base, special areas, everyone sitting in a vehicle, knocked / pinned / anchored, 4 s after a dance.
  No party in a zone the thrower may not enter.
- Dancer (server): tools stay in the backpack, the root is anchored once it stands on the ground (so nobody hangs in the air).
  Not `kit.Pin`: that can't end early. A real hit ends the dance and knocks as usual. The tool comes back into the hand afterwards.
- Rhythm escape: one tap per beat (click, touch anywhere, Space, A, R2). The client sends the time of the tap; the server judges
  it on its own clock, it may be at most 0.5 s old. Route: the server module listens to `WeaponAction` itself, because
  CombatService drops messages from players who don't hold the weapon.
- Client modules are loaded for everybody by `UI/Weapons` and `WeaponFx` goes to all players, so people without the weapon see
  the ball, the dances and their own beat ring too.

Messages: `Throw` (aim point), `Beat` (server time of the tap). Effects: `Throw`, `Gone`, `Pop`, `Done` (bow), `Broken` (no bow).

## Numbers

`src/shared/Weapons/DanceChallenge.luau`; range 70 and cooldown 20 s in `Config.WeaponList`.

| | |
|---|---|
| Flight | 0.45 - 1.3 s, fuse 0.7 s |
| Radius | 16, ball hovers 6 up (lower under a roof) |
| Dance | 3 s, never under 1.2 s, then 4 s immunity |
| Beat | first after 0.6 s, then every 0.5 s |
| GOOD | within 0.18 s: -0.35 s (all good = free after 1.95 s) |
| PERFECT | within 0.07 s: -0.6 s (three perfect = free after 1.6 s) |

## Review log

### Round 1 (correctness)

1. Two overlapping parties take the same dummy: the client stores a "home" position in the middle of a wiggle, the dummy stays crooked. **Fixed:** a dancing dummy can't join a second party (server).
2. If the shared stepper ever throws an error it is removed, and the dancers stay anchored forever. **Fixed:** every dance has its own `task.delay` that frees the player after 3.5 s.
3. The beat ring shows a full approach before the first beat (at 0.1 s), but a tap there counts for nothing. **Fixed:** the ring closes once, slowly, towards the first real beat.
4. The server refuses a throw (knocked a moment earlier, message dropped): the client still shows 20 s of cooldown and no ball in the hand. **Fixed:** a throw the server never confirms gives the cooldown and the ball back.
5. The held ball comes back at exactly the moment the next throw is possible; if that throw comes first, the timer shows the ball again. **Fixed:** it returns 0.1 s earlier.
6. `Broken` for a character that is already gone arrives as nil, the beat ring and the Space key stay taken until the party ends. **Fixed:** the ring closes when the local character is not the one that danced.

### Round 2 (abuse and fairness)

1. Level locks: only the landing point was checked. A ball thrown against the gate made people up to 16 studs inside the locked island dance. **Fixed:** every player's own position is checked against the thrower's locks too.
2. A dancer who gets into somebody's car: freeing them called `SetNetworkOwner` on the whole car, the driver lost control of it. **Fixed:** no ownership change for someone in a seat.
3. Opening a crate while the ball pops: the beat ring lay over the crate cutscene. **Fixed:** hidden during a cutscene.
4. An exploiter can equip a tool and fire in the same network frame, before the server puts the tool away again. Single shots get through. **Not fixed here:** needs one line in CombatService (see the end of this file).
5. Knowing the script, a client can send a perfect tap for every beat. The gain is 1.6 s instead of 1.95 s; the time between
   beats still has to pass on the server. Spam does not help: one tap per beat, and a tap from the future or older than 0.5 s is refused. Accepted.
6. A dancer in range of a teammate can be freed by a hit, but then takes the knock. Intended.

### Round 3 (feel and looks; the dances were rendered on a blocky R15 rig, four frames each)

1. The sprinkler's "hand behind the head" ended up in front of the chest, the dance read as a guard pose. **Fixed:** the arm goes over the shoulder. Chicken and disco point read well.
2. The warning ring looked the same whether you stood in it or not. At 16 studs you can't tell where the edge is. **Fixed:** after landing the ring is red for whoever stands in it, pink for the others.
3. A thief losing the loot is the best moment of the weapon and the thrower was told nothing. **Fixed:** message to the thrower + loot sound.
4. The beat itself was hard to see: the shrinking ring met the white one without any accent, and the stinger sound (over a second long) overlapped into mush. **Fixed:** the white ring jumps on every beat, the stinger is cut to 0.3 s.
5. Breaking out early looked exactly like serving the full 3 seconds, so good rhythm got no applause. **Fixed:** burst, golden flash and fanfare, visible to all.
6. The ball only had 4 of its 6 colours (cyan and purple were never picked). **Fixed** (found in the first pictures).

## Check in Studio

- The dances and the bow on real avatars: R15 with `Motor6D` and with `AnimationConstraint` joints, wide and tiny bodies, everything back at rest afterwards.
- Freeze and release feel for the dancer (server anchors the root, so it comes one trip late), camera stays free, Space does not cause a jump after the dance.
- Being hit while dancing: the launch must work although the root was anchored a moment earlier (order of the property and the `Knocked` message).
- Rhythm with 100 - 250 ms of ping; does the kick drum sound in time with the ring?
- Beat ring size and touch anywhere on a real phone, A / R2 on a gamepad.
- The ball: thrower's copy and server landing point agree near gates and doors whose collision differs per client.
- Frame rate with a party of 15+ dancers on a weak phone (37 floor tiles, 12 light parts, 23 parts of the ball).
- A dance on a moving platform: the dancer stays where it is while the platform moves on.

## Wanted in CombatService

A public "busy" check, so a dancer can't fire in the frame before the tool is taken away. In `kit`:

```lua
local busy: { (Player) -> boolean } = {}
kit.OnBusy = function(fn: (Player) -> boolean) table.insert(busy, fn) end
local function isBusy(player: Player): boolean
	for _, fn in busy do
		if fn(player) then return true end
	end
	return false
end
```

and `or isBusy(player)` in the `IsKnocked` line of `onWeaponFire` and `onWeaponAction` (declare it above both).
Then in `DanceChallenge.Init`: `kit.OnBusy(function(p) return dances[p] ~= nil end)`.
