# Race

Twee delen:

**1. AR op de poster (staand)** — per poster een Image Target met als child een GameObject met:
- `RaceTrack`: leest `Assets/Race/Tracks/<id>.track.json` en bouwt het mini-circuit (vangrails, startportaal) als hologram op de poster.
- `RaceController`: reageert op `loadConfiguration` met het juiste `trackId` en zet jouw auto klein op de startgrid.

**2. Live-circuit (liggend)** — één GameObject `RaceWorld` in de scène met `RaceWorld`:
- bouwt bij `setCameraMode {mode:"live"}` het circuit op ware grootte (`LiveTrack`), 3000 m onder de AR-wereld:
  asfalt met randlijnen, rood-witte kerbs, gras, grindbakken, vangrails/bandenmuren, startgrid,
  portaal met 5 startlichten, tribunes, pitgebouw en bomen. Alles met code (`ProceduralTextures`, `MeshBuilder`).
- ingekort tot `lapLength` (2000 m ≈ 45 s per ronde), haarspelden verzacht tot `minCornerRadius`.
- camera: `ChaseCamera` met een intro (drone-shot boven de grid → achter de auto), snelheidsgevoel via FOV.
- rijgedrag in m/s, afhankelijk van de stats van je build (grip, topSpeed, acceleration).
  Gras en grind remmen af, vangrails kosten snelheid, wielen draaien mee (`WheelSpinner`).

## Setup in de Race-scène
1. Maak twee materialen in `Assets/Race/Materials/`: `Race_Lit` (shader *Universal Render Pipeline/Lit*) en
   `Race_Unlit` (shader *Universal Render Pipeline/Unlit*). Zo zitten die shaders zeker in de build
   (anders wordt alles paars).
2. Leeg GameObject `RaceWorld` → component `RaceWorld` → vul `Lit Material`, `Unlit Material` en `Catalog` in.
3. Lighting-venster (Window → Rendering → Lighting → Environment): zet **Fog** aan (Linear), zodat URP de
   fog-shadervarianten mee in de build steekt.

## Testen in de Editor
Bootstrap openen → Play → mock-paneel **Race** → poster aan de webcam tonen →
**Live** + **startRace 3** (of toets **L**). Rijden met pijltjes/WASD, **Esc** of **AR** = terug.
