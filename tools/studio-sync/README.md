# GownoSync: Studio auto-updates from repo files

After a `git pull` (or any edit in `src/`), the open place in Roblox Studio updates by itself within ~2 s.

- `server.py` serves the scripts mapped in `default.project.json` on `http://localhost:34873/state`.
- `GownoSync.plugin.lua` is a local Studio plugin. In Edit mode it polls the server and mirrors scripts and folders into
  `ReplicatedStorage.Shared`, `ServerScriptService.Server` and `StarterPlayerScripts.Client`.
  It only acts on places that have `ServerScriptService.Server` and `ReplicatedStorage.Shared`.

Install, or reinstall after changing these files:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\studio-sync\install.ps1
```

This copies the server to `~\.gowno-sync`, starts it hidden at Windows login (HKCU Run key `GownoSync`), and puts the
plugin in `%LOCALAPPDATA%\Roblox\Plugins`.

Notes:
- Script edits made in Studio are overwritten by the files the next time those files change. Edit code in the repo.
- Simple `$properties` on services (numbers, booleans, strings, e.g. `Workspace.FallenPartsDestroyHeight`) are applied too.
  Typed values (Color3, Vector3, and so on) are not, and need `rojo build`.
- Uninstall: delete the `GownoSync` value under `HKCU\Software\Microsoft\Windows\CurrentVersion\Run`,
  `%LOCALAPPDATA%\Roblox\Plugins\GownoSync.lua`, and `~\.gowno-sync`.
