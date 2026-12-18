# Influencer Crates: Steal & Stream (Projekt G.O.W.N.O)

Multiplayerowy tycoon na Robloxa: zbierasz skrzynki, losujesz fikcyjnych influencerów, oni w bazie nagrywają rolki i zarabiają kasę. Budujesz bazę (studia, Ring Lighty, bramy), jeździsz autami, strzelasz i kradniesz influencerów innym graczom.

## Jak odpalić (Windows + Roblox Studio)

1. Zainstaluj Rojo 7.x (`aftman`/`rokit` albo plik exe z https://github.com/rojo-rbx/rojo/releases) i plugin Rojo w Studio.
2. W folderze repo: `rojo serve` (albo po prostu `play.bat`).
3. W Roblox Studio otwórz pusty **Baseplate**, w zakładce Plugins kliknij **Rojo → Connect**.
4. Wciśnij **Play**. Mapa, bazy i całe UI budują się z kodu.
5. Żeby DataStore działał w Studio: Game Settings → Security → **Enable Studio Access to API Services** (opublikuj grę najpierw).

## Struktura

- `src/shared/Config.luau` – CAŁA zawartość: influencerzy, skrzynki, szanse, budynki, auta, bronie, ceny, ID gamepassów.
- `src/server/Services/` – logika serwera (dane, mapa, baza, skrzynki, dochód, kradzież, walka, auta, eventy, monetyzacja).
- `src/client/` – UI i sterowanie (`UI/` – ekrany: garaż, skrzynki, bronie, arena).
- `src/shared/Models/` – zatwierdzone modele 3D (PartSpec w Luau).
- `tools/` – skrypty pomocnicze (`studio-sync`, `cars`); `docs/` – notatki techniczne.
- `play.bat` / `fix-sync.bat` – szybkie odpalenie / naprawa synchronizacji ze Studio.
- `concept-art/` – galerie konceptów i modeli do oceny.
- `ARCHITECTURE.md` – kontrakt między modułami.

## Monetyzacja

Utwórz gamepassy i developer products na create.roblox.com i wpisz ich ID w `Config.GamePasses` / `Config.Products`. Dopóki ID = 0, w Studio zakupy są symulowane do testów.

## Sterowanie

C – skrzynki, I – ekwipunek, G – garaż, L – zamek bazy, F – przywołaj auto, E (przytrzymaj) – kradzież.

## Gemini CLI

Projekt jest przygotowany pod Gemini CLI: odpal `gemini` w folderze repo.
- `GEMINI.md` – Gemini czyta to sam na starcie: opis gry, zasady, stan projektu. Główna sesja to **Ultron**.
- `.gemini/agents/*.md` – subagenci z tymi samymi ksywkami (po jednym obszarze każdy). Ultron sam ich woła,
  albo piszesz np. `@samochodziarz dodaj nitro do Rocketa`.
- `concept-art/` – koncepty i modele 3D robi teraz tylko New Staszek w Gemini (Nano Banana).
