# Projekt G.O.W.N.O — Message for Ultron (Claude / Anthropic & Gemini)

Read `GEMINI.md` and `ARCHITECTURE.md` for the full project rules, tech stack, and contracts.

## Roster Changes (Directive from Wiktor — 2026-12-15)

**Permanently DELETE / DO NOT USE these 4 subagents (including in Claude):**
1. **Beethoven** — Music is already done. Leave `src/shared/MusicConfig.luau` and `src/client/Music.client.luau` intact, delete the subagent.
2. **Kontroler wizuali** — Wiktor reviews visuals himself in Roblox Studio. Delete the subagent.
3. **Behawiorysta** — Dropped. Leave `src/server/Services/RewardService.luau`, `src/server/Services/LevelService.luau`, and `Config.Levels` intact, delete the subagent.
4. **Staszek (Old)** — **Delete Staszek in Claude completely.** Do NOT use Claude for concept art, visualizations, or 3D renders anymore — Claude's visualizations were bad.

## Concept Art / Visualizations Rule (New Staszek — Gemini-only, ACTIVE)

- Concept art & visualizations now live **exclusively in Gemini**, handled by **New Staszek** using **Nano Banana** (`generate_image`). Never run Staszek or generate concept art in Claude.
- **2-Stage Workflow**:
  1. **Stage 1 (Concept Art)**: New Staszek generates multiple distinct style variants per asset via Nano Banana -> packs them into ONE standalone HTML gallery (`concept-art/concept-gallery.html`) where Wiktor marks **Zostaje** (`k`) or **Wypad** (`d`) and exports ratings.
  2. **Stage 2 (3D Models)**: New Staszek reads Wiktor's approved concepts, builds pure-Luau `PartSpec` 3D models only for kept concepts -> presents a model gallery for Wiktor's `Zostaje` / `Wypad` -> ONLY approved models go into `src/shared/Models/`.

## Git Auto-Push Rule (Directive from Wiktor — 2026-12-16)

- **Every agent pushes its own work straight to `main` immediately upon finishing** — NEVER wait for other parallel agents to finish before committing & pushing progress! Stage ONLY your own files (`git add <your files>`), compile-check, commit, and `git push origin main` (on rejection: `git pull --rebase --autostash origin main`, re-compile, push).

## Active Code Roster

- `Samochodziarz` — Cars (`VehicleService`, `Config.VehicleList`, `UI/Garage`, `Speedometer`)
- `Ochne Pixel` — Crates, influencers, economy, stealing (`CrateService`, `InfluencerService`, `StealService`, `CrateModels`, `UI/CrateOpening`)
- `Kim Jong-un` — Weapons, combat, PvP Arena (`CombatService`, `ArenaService`, `ArenaStats`, `UI/Weapons`, `UI/Arena`)
- `Ping-Pong` — UI/HUD (`src/client/**` not owned by others)
- `Netanyahu` — Monetization, DataStore, publishing (`MonetizationService`, `DataService`)
- `Bindziarz` — All SFX (`Shared/Sounds`, `AudioService`, `Sounds.client`)
- `Mapa` — Map, sky islands, bridges, plots, lighting (`MapService`, `PlotService`, `EventService`, `ZoneGates.client`)
- `Integrator` — Cross-area bugs, merges, `ARCHITECTURE.md`, `Main.server`, `Registry`, `Remotes`, `Signal`, `default.project.json`
