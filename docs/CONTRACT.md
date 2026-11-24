# Contract Flutter ↔ Unity ↔ Firestore

Dit document is de **enige bron van waarheid** tussen Flutter en Unity.
Wijzig je iets aan een bericht of veld? Pas het eerst hier aan, en dan pas in de code aan beide kanten.

---

## 1. Berichten tussen Flutter en Unity

Elk bericht is JSON in deze vorm:

```json
{ "type": "applyPart", "payload": { "slot": "spoiler", "assetKey": "spoiler_gtwing" } }
```

- **Flutter → Unity:** `controller.postMessage("FlutterBridge", "OnFlutterMessage", json)`
- **Unity → Flutter:** `FlutterBridge.Send(type, payload)` → komt binnen in `UnityWidget.onUnityMessage`

De type-namen staan in code op twee plaatsen en moeten **exact** gelijk zijn:
`lib/unity/unity_message.dart` (`MsgType`) en `unity/Assets/Scripts/Bridge/Msg.cs`.

### Flutter → Unity

| type | payload | Wanneer |
| --- | --- | --- |
| `loadScene` | `{ "scene": "Garage" \| "Race" }` | Bij openen van AR Garage of AR Race |
| `loadModel` | `{ "assetKey": "car_porsche" }` | Auto gekozen; vervangt de huidige auto, alle onderdelen worden gereset |
| `applyColor` | `{ "hex": "#C0392B", "finish": "gloss" }` — finish: `gloss`, `metallic`, `matte`, `chrome`, `pearl` | Kleur gekozen |
| `applyPart` | `{ "slot": "wheels", "assetKey": "wheels_mesh_gold" }` — `assetKey: null` = onderdeel verwijderen | Onderdeel gekozen |
| `applyPartColor` | `{ "slot": "spoiler", "hex": "#E10600" }` — `hex`: eigen kleur (`"#E10600"`, afwerking van het onderdeel zelf) of met afwerking (`"#E10600|chrome"`; `gloss`, `metallic`, `matte`, `chrome`, `pearl`, `glitter`), `"paint"` = lakkleur van de auto, `null` = originele kleur. Gratis. Kleurt alle materialen van het onderdeel behalve de vaste (`rubber`, `brake_disc`, `dark_inner`, `light*`, `caliper*`, `fixed_*`); afwerking (glans/metaal) blijft die van het onderdeel. Geldt per slot, dus ook voor een later gekozen onderdeel op die slot | Kleur van een onderdeel gekozen |
| `loadConfiguration` | `{ "carAssetKey": "car_porsche", "colorHex": "#C0392B", "colorFinish": "gloss", "parts": { "wheels": "wheels_mesh_gold", "spoiler": "spoiler_gtwing" }, "partColors": { "spoiler": "paint", "wheels": "#111111" }, "stats": { "grip": 63, "topSpeed": 62, "acceleration": 54 } }` — `stats`, `trackId` en `layoutId` zijn optioneel en worden gebruikt door de race (`trackId`: enkel die poster doet mee; `null` = eender welke poster. `layoutId`: live-circuit uit `Resources/Tracks/<layoutId>.track.json` in plaats van het circuit van de poster) | Bewaarde build openen (garage of race) |
| `startRace` | `{ "laps": 3 }` | Na `liveReady` (en bij "Opnieuw"): auto op de grid, Unity doet de startlichten |
| `steer` | `{ "x": -1..1, "y": -1..1 }` | x = sturen, y = gas (1) / rem (-1), ±20× per seconde |
| `loadGhost` | `{ "samples": [t, x, z, h, ...], "lapLength": 2000, "colorHex": "#7FD1FF" }` | Vóór `startRace`: ghost-race (alle rondes) om tegen te racen (lege lijst = geen ghost) |
| `setDiorama` | `{ "on": true }` | Mini-garage rond de auto tonen/verbergen (de schaduw blijft) |
| `loadOpponent` | `{ "uid": "…", "name": "Robin", "mySlot": 1, "carAssetKey": "car_porsche", "colorHex": "#1F3A93", "colorFinish": "gloss", "parts": {…}, "partColors": {…} }` | PvP: een tegenstander (met zijn build). `mySlot` = jouw startplaats. Zet Unity in PvP-modus (vaste startvertraging, `pvpSamples` sturen) |
| `opponentSamples` | `{ "uid": "…", "samples": [t, x, z, h, ...] }` | PvP: de laatste posities van een tegenstander (uit Firestore), ±2× per seconde |
| `clearOpponents` | `{}` | PvP voorbij / iemand vertrokken: tegenstanders weg, PvP-modus uit |
| `setCameraMode` | `{ "mode": "live" \| "ar", "quality": "auto" \| "low" \| "high" }` (quality optioneel, zie RaceQuality) | Live = het circuit op ware grootte (de app staat dan liggend); AR = terug naar de poster (race stopt) |
| `setTheme` | `{ "theme": "none" \| "christmas" \| "halloween" \| "easter" \| "toon" \| "desert" \| "cars", "carDeco": bool }` | Seizoensthema: versiering in de garage, op het live-circuit en (carDeco) op de auto. Wordt bewaard over scènes heen; Flutter stuurt het na elke `sceneReady` |

### Unity → Flutter

| type | payload | Wanneer |
| --- | --- | --- |
| `sceneReady` | `{ "scene": "Garage" }` | Scène klaar na `loadScene` |
| `targetFound` | `{ "name": "MT_car_porsche", "kind": "car" \| "track" }` | Target begint te tracken |
| `targetLost` | `{ "name": "MT_car_porsche", "kind": "car" \| "track" }` | Target uit beeld |
| `partTapped` | `{ "slot": "spoiler" }` | Gebruiker tikt op een onderdeel in AR |
| `configurationState` | zelfde vorm als `loadConfiguration` | Na elke wijziging aan de auto |
| `lapCompleted` | `{ "lap": 1, "ms": 31245 }` | Ronde voorbij |
| `raceFinished` | `{ "totalMs": 95012, "bestLapMs": 30877 }` | Race voorbij |
| `ghostRecorded` | `{ "totalMs": 138400, "laps": 3, "lapLength": 2000, "samples": [t, x, z, h, ...] }` | Na de finish: de volledige race; Flutter bewaart ze als ze je beste totaaltijd verbetert |
| `carLoaded` | `{ "carAssetKey": "car_porsche" }` | Garage: de auto is (na het scannen) de garage binnengereden — pas dan toont Flutter het aanpaspaneel |
| `liveReady` | `{ "trackId": "spa", "points": [[u, v], ...] }` | Live-circuit gebouwd, camera-intro gestart. `points` = parcours van de poster (genormaliseerd) voor de minimap |
| `raceCountdown` | `{ "lights": 0..5, "go": false }` | Startlichten; `go: true` = lichten uit, racen |
| `raceTelemetry` | `{ "kmh": 184, "u": 0.12, "v": -0.05, "gu": 0.1, "gv": -0.04, "opp": [["uid", u, v], ...] }` (gu/gv = ghost, opp = PvP-tegenstanders; kunnen null zijn) | ±10× per seconde tijdens de race: snelheid en positie (postercoördinaten) |
| `raceHaptic` | `{ "kind": "crash" \| "kerb" \| "offroad", "strength": 0..1 }` | Trillen in Flutter (Instellingen ▸ Trillen): klap tegen de vangrail, rijden over kerbs/grind/gras |
| `pvpSamples` | `{ "samples": [t, x, z, h, ...], "progress": 1.42, "lap": 1 }` | PvP, elke 0,25 s: je nieuwe posities (zelfde formaat als de ghost) + voortgang in rondes. Flutter schrijft ze naar `pvpRaces/{code}/pos/{uid}` |

**Taakverdeling van de logica:** Flutter is eigenaar van de data. Prijs en stats worden in Flutter berekend (`lib/logic/totals.dart`) en meegegeven. Unity toont alleen wat het krijgt en meldt wat er gemonteerd is.

---

## 2. Namen (assetKeys en targets)

| Soort | Patroon | Voorbeeld |
| --- | --- | --- |
| Auto | `car_<slug>` | `car_porsche` (later `car_ferrari`) |
| Onderdeel | `<slot>_<slug>` (= bestandsnaam van de .glb) | `wheels_mesh_gold`, `spoiler_gtwing` |
| Model Target | `MT_car_<slug>` | `MT_car_porsche` |
| Image Target | `IT_track_<slug>` | `IT_track_spa`, `IT_track_zandvoort`, `IT_track_monza` |

- Het Firestore-document-ID van een auto, onderdeel of track **is** zijn assetKey / slug. Zo is er maar één naam per ding.
- Slots: `wheels`, `spoiler`, `front`, `skirts`, `rear`, `exhaust`, `roof`, `mirrors`, `decal`, `stance`, `tint`.

---

## 3. Auto-prefab en onderdelen (Unity)

```
car_porsche (prefab)          ← CarRig (paintRenderers = Paint_paint, paintColorProperty = baseColorFactor)
└── car_porsche (glb)         ← Body_*, Paint_*, Glass_*, Wheels_Front_*, Wheels_Rear_*
```
- Onderdelen zijn `.glb`-bestanden in `Assets/Cars/Parts/<assetKey>.glb`, gemaakt met `tools/models/make_parts.py`.
  Ze staan al op de juiste plek t.o.v. de auto, dus `CarRig` zet ze gewoon op de root (geen anchors nodig).
- Menu **StreetForge ▸ Onderdelen in catalogus zetten** zet ze allemaal in de `AssetCatalog`.
- `wheels`: verbergt de standaardwielen (`Wheels_Front*`/`Wheels_Rear*`); de nieuwe wielen heten `Wheels_*_custom_*`.
- Materiaal `paint` in een onderdeel krijgt de lakkleur en afwerking van de auto.
- `stance`/`tint` hebben geen zichtbaar model, enkel een node-naam die `CarRig` leest:
  `SF_stance_-0.0014` (carrosserie in meter omlaag/omhoog), `SF_tint_0A0C0E_0.95` (ruitkleur + dekking).
- Gemonteerde onderdelen krijgen een `PartTag` + MeshColliders (tikken → `partTapped`).

---

## 4. Firestore-schema

Code gebruikt Engelse veldnamen. Stats lopen van 0 tot 100.

| Collectie (doc-ID) | Velden |
| --- | --- |
| `carModels/{assetKey}` | `brand`, `model`, `variant`, `basePrice`, `baseStats {grip, topSpeed, acceleration}`, `modelTargetName`, `assetKey`, `thumbnailUrl` |
| `parts/{assetKey}` | `slot`, `name`, `price`, `compatibleModelIds [carModelId]`, `statModifiers {grip, topSpeed, acceleration}`, `assetKey` |
| `ghosts/{uid}_{trackId}` | je snelste volledige race als ghost: `uid`, `displayName`, `trackId`, `totalMs`, `laps`, `lapLength`, `samples` (per 50 ms: tijd ms sinds GO, x dm, z dm, richting×10) |
| `ghostRecords/{trackId}` | zelfde velden: de snelste ghost van iedereen op dat circuit |
| `users/{uid}` | `displayName`, `email`, `credits` (saldo, start 10.000), `ownedParts [partId]`, `ownedColors [colorId]` — kleuren/onderdelen met prijs 0 zijn altijd van jou |
| `colors/{id}` | `name`, `hex`, `finish` (`gloss` \| `metallic` \| `matte` \| `pearl` \| `chrome`), `extraPrice`, `order` |
| `configurations/{auto}` | `userId`, `name`, `carModelId`, `colorId`, `parts {slot: partAssetKey}`, `totalPrice`, `stats {…}`, `isFavorite`, `isPublic`, `likes`, `likedBy [uid]`, `createdAt`, `updatedAt` |
| `tracks/{slug}` | `name`, `imageTargetName`, `laps`, `difficulty`, `thumbnailUrl` |
| `lapTimes/{auto}` | `userId`, `displayName`, `configurationId`, `trackId`, `lapMs`, `createdAt` |

Toegangsregels: zie `firebase/firestore.rules`.


## PvP (Firestore)

- `pvpRaces/{code}`: `{ hostUid, trackId, status: "lobby" | "racing", round, players: { uid: { name, slot, live, finishedMs, car: {carAssetKey, colorHex, colorFinish, parts, partColors} } } }`
- `pvpRaces/{code}/pos/{uid}`: `{ round, samples: [laatste ~20 samples], progress }` — ±2× per seconde
- Verloop: host maakt lobby → anderen doen mee met de code → iedereen scant een poster en gaat live (`live: true`) → host start (`status: racing`, `round + 1`) → elke gsm stuurt `startRace` → posities via `pos` → `finishedMs` → laagste tijd wint (+1500). Rematch: host zet `status: lobby`.
- Waarom eerlijk: elke gsm meet zijn eigen racetijd vanaf zijn eigen GO; een paar honderd ms verschil in starten verandert de uitslag niet, enkel waar je de ander op het scherm ziet.

## Extra circuits

`tracks/{id}` met `layoutId` (en `imageTargetName: ""`): enkel live, start met eender welke poster. De lijn staat in `unity/.../Resources/Tracks/<id>.track.json` (`points` + `live: {lapLength, roadWidth, minCornerRadius}`), gemaakt met `tools/tracks/make_layouts.py` uit echte circuitdata (bacinger/f1-circuits, MIT).

## Meerdere auto's

Elke auto in `carModels` heeft een eigen `assetKey`; het Model Target blijft `MT_car_porsche` (je scant altijd je geprinte Porsche). Unity zet het gekozen model op dat target (GarageController valt terug op het eerste target). Nieuwe auto: `.glb` in `Assets/Cars/Models/<assetKey>.glb` → menu StreetForge ▸ Auto's in catalogus zetten (prefab op printformaat + CarRig) → doc in `carModels` + `assets/cars/<assetKey>.png` voor de carrousel. Onderdelen zijn enkel voor de Porsche (`compatibleModelIds`).


## Seizoensthema's

- Flutter kiest het thema (`lib/theme/season.dart`): automatisch volgens de datum (kerst 1/12–6/1, halloween 15/10–2/11, pasen 10 dagen voor tot 8 dagen na Paaszondag) of vastgezet in Instellingen (`users/{uid}.settings.theme` = `auto|off|christmas|halloween|easter`, `themeCar`, `themeIcon`).
- De app krijgt andere kleuren en een animatie op de hoofdschermen (sneeuw, vleermuizen, bloesem).
- Unity (`Scripts/Season/`): `Season` bewaart het thema, `SeasonDecor` bouwt de versiering met code (geen extra modellen): circuit, mini-garage, accessoires op de auto, lucht/mist/zon en deeltjes.
- App-icoon (Android, enkel release-build): activity-aliassen `.IconDefault/.IconChristmas/.IconHalloween/.IconEaster` + MethodChannel `streetforge/icon` (`set {name}`, `current`). Installeren: `tools/android/thema_icoon_installeren.ps1`. Iconen: `tools/icons/make_season_icons.py`.

## Vaste thema's en limited edition

- Naast de seizoenen zijn er twee vaste thema's die je zelf kiest: `toon` (stripboekwereld) en `desert` (woestijnroute). Zelfde `setTheme`-bericht.
- Seizoensuitdagingen (`challenges/{id}`): extra velden `season` (christmas/halloween/easter), `rewardParts` en `rewardColors`. Enkel zichtbaar en speelbaar als dat thema actief is (datum, of vastgezet in Instellingen). Bij voltooien: credits + de onderdelen/laks in `ownedParts`/`ownedColors`.
- Limited-edition onderdelen en laks: `limited: true`, `season`, prijs 0, niet te koop (verschijnen in de garage zodra je ze bezit).
- `superBoost: true` (onderdelen): de stats van de build mogen tot 130 i.p.v. 100 (`kSuperCap`). Unity rekent de rijstats met `LerpUnclamped`, dus > 100 is echt sneller.

## Skins (thema "cars")

- `Assets/Cars/Skins/<thema>/<assetKey>.glb` → StreetForge ▸ Auto's in catalogus zetten maakt er een prefab van en zet die in `AssetCatalog.skins`.
- `AssetCatalog.Car(key)` geeft de skin terug zolang dat thema actief is (garage, race, ghost en PvP-tegenstanders). Stats, prijs en onderdelen blijven die van de auto; een skin houdt zijn eigen textuur (lakkleur en afwerking doen niets).

## Bots (computer-tegenstanders)

- Flutter → Unity `loadBots {count 0..7, skill, names[]}` vóór `startRace` (Race-scherm ▸ Tegenstanders ▸ 🤖 Bots; niveau in Instellingen: makkelijk 0,84 · normaal 0,92 · moeilijk 0,99). Niet in PvP.
- Unity (`Race/BotCar.cs`): elke bot volgt het pad met een vooraf berekende snelheid per padpunt (bochtlimiet met dezelfde formules als de speler, daarna een rem-pass) × skill, en wisselt van strook om tragere auto's in te halen. Jij start 4e.
- `raceTelemetry` krijgt `pos` en `of` (P3/6); bots staan in `opp` met uid `bot0…` (grijs op de minimap).
- `raceFinished` krijgt `standings: [{name, car, ms, you, estimated}]` (wie nog onderweg is: geschatte tijd). Flutter toont het podium; podiumbonus 1500 / 800 / 400 credits.

## Tribunes en publiek

- `LiveTrack.Stands` + `StandStyle(...)`: kleur van tribunes, daken en pitgebouw per thema. `SeasonDecor.Crowd`: 3D-publiek op de voorste 3 rijen (mensen, cowboys, toonfiguurtjes, autootjes, kerstmutsen/sneeuwmannen, spoken/pompoenkoppen/heksen, paashazen/kuikens), achterste rijen als textuur in de themakleuren. Even/oneven rijen wippen om beurten (SeasonCheer).
