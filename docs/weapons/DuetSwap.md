# Duet Swap

## How it works

- **FIRE / click:** the clapper snaps and a glowing phone frame flies off, slow enough to sidestep. The first player or hater dummy it touches swaps places with the shooter. Both keep their look direction, the shooter keeps the speed, the victim starts from a standstill with a 0.6 s dizzy wobble (no knock). Dummies pop out and fall over.
- Shoot from the air: the victim falls and you stand where they stood. AIR DUET (feet 10+ studs up) and LONG DUET (70+ studs) give cooldown back.
- A miss, a wall, a barrel, a refusal, a parry or a caught frame = "0 VIEWS" and half the cooldown.
- **ALT:** leaves a waving "BRB" hologram for 5 s, ALT again jumps back to it (also out of a fall). Unequip or death ends it.
- Refused: loot or crates in the hands (such a victim gets a normal light hit instead), sitting, knocked or pinned, no floor under the shooter within 150 studs, a zone or base one of the two may not enter, VIP island visitor with a non-visitor, everything in `HomeService.BusyReason` (arena battle, tower, yacht...), a victim swapped in the last 8 s.
- The server simulates the frame (`kit.Stepper`, `kit.AddProjectile` with Kind `duet_frame`) and sends only start and end; each client draws the flight itself. If the server never answers, the client drops its frame after 0.6 s and gives the cooldown back.

## Numbers

In `src/shared/Weapons/DuetSwap.luau` (range 110, cooldown 12 s and damage 10 are in `Config.WeaponList`): frame 75 studs/s, hit radius 3 from the body centre, trick refund 5 s, victim protection 8 s, hologram 5 s, hologram cooldown 12 s, return reach 250 studs.

## Review log

### Round 1 (correctness)

1. The clapper snap set `CFrame` on parts held by a WeldConstraint. In Roblox that drags the whole assembly along (only `Position` moves the part alone), so every shot would have jerked the shooter's character. The fake world does not show it. **Fixed:** The client swaps the constraint for a Weld once and turns its `C0`.
2. `kit.Cooldown` refusals were silent. Client and server count the cooldown from different moments, so with jitter the client could show a shot or a hologram that does not exist on the server. **Fixed:** Every refusal now sends `Refuse { Button, Rest }`; the client takes its prediction back and may retry after `Rest`.
3. When the core drops the message (knocked on the server, client does not know yet), the client frame vanished but the full 12 s cooldown stayed. **Fixed:** A frame that gets no answer within 0.6 s of touching something gives the cooldown back (the server still has the last word).
4. `Return` without a hologram on the server was ignored, so a ghost hologram stayed on screen and the button did nothing. **Fixed:** The server answers `HoloEnd`.
5. The hologram kept layered clothing after its WrapLayer was destroyed: such meshes fall back to their raw shape and would hang around the copy as blobs. **Fixed:** Parts with a WrapLayer are hidden.

### Round 2 (abuse, fairness, other systems, phone)

Read through and fine (tests cover all but drivers, pinned players, VIP tickets and the real arena/tower services): spoofed payloads (only a direction is used), walls (ray from the head plus line of sight to the target), locked zones both ways, bases both ways (own base, foreign base, the air above it: `GetPlotAt` covers 160 studs up), loot picked up while the frame flies, VIP island with or without a ticket, arena / tower / yacht / Viral Run / Cloud Climb, drivers, pinned players, parry filter.

1. Several shooters could ping-pong one player: 3 s of protection against 12 s cooldowns means four of them keep somebody swapping forever. **Fixed:** 8 s of protection after a swap (and a victim with the same weapon can return to their own hologram).
2. A thief or crate carrier who keeps clicking got a full predicted shot (clap, frame, camera) taken back a moment later, plus a server notice per click. **Fixed:** The client checks stolen loot, the Swelling Crate and the floor before the press counts, one hint per second (map crates only on the server, because the player attribute also counts a parked trunk); the server's refusal asks for a 1 s pause.
3. Every client built the 23-part frame and all effects for every shot on the whole map, also islands 3000 studs away. **Fixed:** Effects further than 450 studs from the camera are skipped, except my own cooldown bookkeeping.

### Round 3 (feel and looks)

1. No skill reward: a swap from mid-air or across 70 studs is much harder than point blank, but gave only another caption. **Fixed:** AIR and LONG duets give 5 s of the 12 s cooldown back.
2. A frame coming from behind was silent after the launch click, so the victim had no fair chance to sidestep it. **Fixed:** The flying frame hums (heard up to 90 studs).
3. The victim's side was dull: the same "DUET!" text over both players, nothing that says who is the confused one. **Fixed:** The victim gets a random "WHERE AM I?!" / "HUH?!" line over the head.
4. A miss read as a bug: two falling slabs and a low beep, no text. **Fixed:** "0 VIEWS" floats up from it.
5. Model: the swap arrows on the back sat behind the yellow neck, invisible from the player's own camera (the view they have all the time). **Fixed:** Arrows and camera moved above the neck.

## Check in Studio

- Teleports of client-owned characters with real ping: no snap back, the shooter's jump goes on, two swaps shortly after each other.
- The clapper Weld swap: the stick turns, the character does not move.
- The hologram copy with real avatars (R15 meshes, layered clothes, R6).
- Loudness of the frame's hum, the split-screen size on a small phone, readability of the frame at 60+ studs.
- Balance with real people: is 75 studs/s dodgeable, is 8 s of protection enough.
