# UI preview (screenshots without Roblox Studio)

Runs the real client code (`Main.client.luau` and every `UI/*` module) on a small fake Roblox in
Lune, then draws the resulting instance tree in Chromium and saves a PNG.

```
export LUNE=/path/to/lune                 # lune 0.10.4 (github.com/lune-org/lune releases)
export UI_FONTS=/path/to/node_modules/@fontsource
#   npm i @fontsource/luckiest-guy @fontsource/fredoka-one @fontsource/montserrat
node tools/ui-preview/shot.js out 1024x768:touch hud rewards crates   # tablet
node tools/ui-preview/shot.js out 844x390:touch hud rewards crates    # phone
node tools/ui-preview/shot.js out 1920x1080 hud rewards crates        # PC
```

Playwright has to be resolvable by `require('playwright')`. Each scenario gives
`<scenario>_<size>.png` and `<scenario>_<size>.issues.txt` (cut-off text, elements off screen,
tiny text, small buttons).

- `scenarios.luau`: player profiles (new, mid, rich) and what to open. Add one entry per new panel.
- `run.luau`: the fake Roblox (instances, services, scheduler; tweens jump to their end).
- `layout.html`: Roblox layout rules in the browser (UIListLayout, UIGrid, AutomaticSize, UIStroke...).

Limits: 3D viewports show as a "3D" box, animations are not visible, emoji and text widths differ
slightly from Roblox. It catches layout and colour mistakes, it does not replace a test in Studio.
