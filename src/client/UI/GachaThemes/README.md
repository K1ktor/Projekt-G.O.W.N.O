# Gacha animation per crate

`<crate id>.luau` is what happens when a big drop comes out of that crate. `GachaScene` loads it by name; without a file
the crate gets the plain beam. `bedrock.luau` is a good example to copy from. Building blocks: `UI/GachaKit`.

The whole scene is one shot: hammer room, `LAUNCH` (the crate bursts), the theme's own trip, `IMPACT` (white flash),
close-ups of the silhouette, `REVEAL`. The theme owns everything between LAUNCH and IMPACT plus the world behind the
influencer afterwards. Words, spelled rarity, name plate and close-ups are shared.

| time | | what the theme does |
|---|---|---|
| 1.6 | CHARGE | optional: something starts to happen around the crate (camera is not yours yet) |
| 3.4 | LAUNCH | the main thing bursts out of the crate; `Camera` takes over |
| 3.7 to 6.2 | | the trip; big words at the top third of the screen |
| 6.5 | APEX | the climax; the rarity is spelled at 72% of the screen height, `view.Magic` turns into the rarity colour |
| 7.9 | RAYS | the way back to the crate |
| 9.8 | IMPACT | white flash, the influencer lands on (0, 0, 0). Everything that could cover them must be gone |
| 12.2 | REVEAL | camera about 14 studs in front, looking along +Z; your world is the background |

Coordinates are "stage coordinates": (0, 0, 0) is the crate, the camera starts at -Z. The studio floor is an 86 x 86
plate at y = -0.6 centred on z = -18. `Kit.put/solid/glow/line/softLine/placeText/placeBeam/placeShaft` take stage
coordinates; `placeCard/placeCircle` take world CFrames (`Kit.Origin * cf`).

```lua
local Theme = {
	Floor = false,      -- the studio floor vanishes during the flight (needed when the camera goes below y = 0)
	Crate = false,      -- the crate vanishes at LAUNCH
	Use = { Stars = true }, -- ready-made things. Off by default: Beam SkyCircle Rays Streaks Clouds Sea Stars Nebula Moon.
	                    -- On by default: Circle Motes Mist Pillar Halo Back Confetti (landing and hero shot)
	SkyWall = { 6 colours, top to bottom }, SkyRoof = { 3 colours, zenith first },
	Ambient = colour (only its hue counts, every scene gets the same strength), Glow = 1 (less = darker scene), Sun = 2 (strength of the sunlight), Mist = { 3 }, Sea = { dark, light }, Cloud = { dark, light }, Nebula = { colours },
	Disc = dark colour right behind the influencer, DiscGlow = colour, Back = { 2 colours of the rays behind },
	Confetti = { colours }, HaloColor = colour,
	Magic = { 3 colours of the charge steps },
	LaunchFlash = 0.85, ApexFlash = 0.6,
	Shakes = { { time, power, seconds } }, -- replaces the shakes of the flight
	Sounds = { { time, name in shared/Sounds, volume, pitch } }, -- replaces the sounds between LAUNCH and IMPACT
}
function Theme.Build(stage, folder) return state end          -- create parts once
function Theme.Update(stage, state, t, view) end               -- place every part for time t
function Theme.Camera(stage, t, aspect) return pos, look, fov, roll end -- LAUNCH <= t < IMPACT, stage coordinates
```

Rules
- `Update` and `Camera` depend on `t` only (`Kit.hash(i, salt)` instead of `math.random`): SKIP jumps in time.
- The camera starts at (0, 1.6, -13) looking at (0, 5.4, 0) with fov 46 and moves without cuts or snaps.
- Hide with `Kit.hide` / alpha 0, never create or destroy parts in `Update`.
- Never light a scene with lamps (PointLight etc.): in the game they come on late, or not at all while the camera moves
  fast. The ambient light from `UI/SceneLight` does the work; things that shine are Neon or cards.
- At most 750 parts. Parts that never move go through `Kit.solid` in `Build`.
- No asset ids, no real brands or logos. Neon and cards glow in the game, so no big white neon near the influencer.
- Portrait phones too (aspect 0.5): the main thing stays near the middle of the picture.

`wheel.luau` is not a crate: the trade-up wheel of fortune plays it (`UI/TradeUpWheel`). It has no room around it, so it
builds its own floor, `HostCam` / `HostFov` are its first camera, and `stage.Host.Wheel` says how the 2D wheel stopped.

Check: `lune run tests/gacha_themes_test <crate id>`
