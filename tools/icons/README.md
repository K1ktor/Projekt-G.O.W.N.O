# UI icons (image pack)

- `assets/icons/*.png` - the icons the game uses, picked from `Free Icon Pack v3.1 (Basic)` (by @gvesster, commercial use OK, credit optional).
- `src/shared/IconAssets.luau` - Roblox image ids for those PNGs (generated, 0 = not uploaded yet).
- `src/client/UI/Icons.luau` - `Icons.Create` (HUD/menu icons) uses the pack image when its id is set; `Icons.Emoji` maps emoji -> icon; `Icons.AutoSwap` swaps emoji in UI text for the images.
- `src/client/IconSwap.client.luau` - runs AutoSwap on PlayerGui and world billboards.

Until ids are uploaded the game looks exactly as before (emoji + vector icons).

## Upload (once, ~2 min)

1. https://create.roblox.com/dashboard/credentials -> **Create API Key**: add API system **Assets** with **Read + Write**, IP `0.0.0.0/0`, save, copy the key.
2. Double-click `tools/icons/upload-icons.bat`, paste the key and your Roblox user id (or run `upload-icons.ps1 -ApiKey ... -GroupId ...` for a group game).
3. Commit + push `src/shared/IconAssets.luau`. Re-running only uploads icons that still have id 0. The same run uploads the influencer portraits (`assets/influencer-icons`, ids in `src/shared/InfluencerIconSheets.luau`; commit it too).

New icon: copy a PNG into `assets/icons/<Name>.png`, add emoji -> `<Name>` in `Icons.Emoji` (or `CREATE_IMAGE`), run the script again.
