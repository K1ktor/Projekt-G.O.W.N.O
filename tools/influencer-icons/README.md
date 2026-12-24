# Influencer portraits

The pictures of influencers in the UI (`Theme.Avatar`) are renders of their 3D models, 30 on a sheet.

```
lune run tools/influencer-icons/dump.luau /tmp/specs.json    # specs + framing; new influencers get the next free cell
node tools/influencer-icons/render.js /tmp/specs.json        # assets/influencer-icons/Sheet*.png (about 20 s)
```

Run both after adding an influencer or changing a look, then upload with `tools/icons/upload-icons.bat`
(same script and key as the UI icons, see `tools/icons/README.md`) and commit `src/shared/InfluencerIconSheets.luau`.
A sheet whose picture changed gets id 0 again, so only that one is uploaded.

- `src/shared/InfluencerIcons.luau`: sheet layout, camera angle and framing.
- `src/shared/InfluencerIconCells.luau`: which cell belongs to whom. Only append.
- `src/client/UI/Portrait.luau`: shows the picture. While a sheet has id 0 it draws the model live (heavier).

Test: `lune run tests/influencer_icons_test`. Playwright must be resolvable by `require('playwright')`.
