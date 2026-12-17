# Studio Sync & Launchers

## Recommended: `play.bat` / `build_place.py` (Zero-HTTP, Zero-Plugin)

Works offline and avoids Roblox Studio restrictions blocking local plugin HTTP (`Request to private/reserved IP addresses is not allowed`):

- Double-click **`play.bat`** in the repo root (or run `powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\studio-sync\play.ps1`).
- It pulls `main`, builds a fresh `Projekt-G.O.W.N.O.rbxlx` directly from `src/` via `rojo build` or `tools/studio-sync/build_place.py`, and opens it in Roblox Studio.
- Standalone build: `python tools/studio-sync/build_place.py -o Projekt-G.O.W.N.O.rbxlx`

---

# GownoSync: Studio auto-updates from repo files

After a `git pull` (or any edit in `src/`), the open place in Roblox Studio updates by itself within ~2 s (if Studio allows `http://localhost` requests in plugins).

- `server.py` serves the scripts mapped in `default.project.json` on `http://localhost:34873/state`.
- `GownoSync.plugin.lua` is a local Studio plugin. In Edit mode it polls the server and mirrors scripts and folders into
  `ReplicatedStorage.Shared`, `ServerScriptService.Server` and `StarterPlayerScripts.Client`.
  It only acts on places that have `ServerScriptService.Server` and `ReplicatedStorage.Shared`.

Install, or repair/reinstall after changing these files (double-click **`fix-sync.bat`** in the repo root, or run PowerShell):

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\studio-sync\install.ps1
```

This points Windows autostart directly at `tools/studio-sync/server.py` inside the repo and copies the plugin to
`%LOCALAPPDATA%\Roblox\Plugins\GownoSync.lua` (`server.py` also keeps the plugin synced automatically on future `git pull`s).

Notes:
- Script edits made in Studio are overwritten by the files the next time those files change. Edit code in the repo.
- Simple `$properties` on services (numbers, booleans, strings, e.g. `Workspace.FallenPartsDestroyHeight`) are applied too.
  Typed values (Color3, Vector3, and so on) are not, and need `rojo build`.
- Uninstall: delete the `GownoSync` value under `HKCU\Software\Microsoft\Windows\CurrentVersion\Run`,
  `%LOCALAPPDATA%\Roblox\Plugins\GownoSync.lua`, and `~\.gowno-sync`.
