# Contract Flutter ↔ Unity ↔ Firestore

Dit document is de **enige bron van waarheid** tussen Flutter en Unity.
Wijzig je iets aan een bericht of veld? Pas het eerst hier aan, en dan pas in de code aan beide kanten.

---

## 1. Berichten tussen Flutter en Unity

Elk bericht is JSON in deze vorm:

```json
{ "type": "applyPart", "payload": { "slot": "spoiler", "assetKey": "spoiler_gt_01" } }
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
| `applyColor` | `{ "hex": "#C0392B" }` | Kleur gekozen |
| `applyPart` | `{ "slot": "wheels", "assetKey": "wheels_sport_01" }` — `assetKey: null` = onderdeel verwijderen | Onderdeel gekozen |
| `loadConfiguration` | `{ "carAssetKey": "car_porsche", "colorHex": "#C0392B", "parts": { "wheels": "wheels_sport_01", "spoiler": "spoiler_gt_01" }, "stats": { "grip": 63, "topSpeed": 62, "acceleration": 54 } }` — `stats` en `trackId` zijn optioneel en worden gebruikt door de race (`trackId`: enkel die track rijdt) | Bewaarde build openen (garage of race) |
| `startRace` | `{ "laps": 3 }` | Na `liveReady` (en bij "Opnieuw"): auto op de grid, Unity doet de startlichten |
| `steer` | `{ "x": -1..1, "y": -1..1 }` | x = sturen, y = gas (1) / rem (-1), ±20× per seconde |
| `setCameraMode` | `{ "mode": "live" \| "ar" }` | Live = het circuit op ware grootte (de app staat dan liggend); AR = terug naar de poster (race stopt) |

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
| `liveReady` | `{ "trackId": "spa", "points": [[u, v], ...] }` | Live-circuit gebouwd, camera-intro gestart. `points` = parcours van de poster (genormaliseerd) voor de minimap |
| `raceCountdown` | `{ "lights": 0..5, "go": false }` | Startlichten; `go: true` = lichten uit, racen |
| `raceTelemetry` | `{ "kmh": 184, "u": 0.12, "v": -0.05 }` | ±10× per seconde tijdens de race: snelheid en positie (postercoördinaten) |

**Taakverdeling van de logica:** Flutter is eigenaar van de data. Prijs en stats worden in Flutter berekend (`lib/logic/totals.dart`) en meegegeven. Unity toont alleen wat het krijgt en meldt wat er gemonteerd is.

---

## 2. Namen (assetKeys en targets)

| Soort | Patroon | Voorbeeld |
| --- | --- | --- |
| Auto | `car_<slug>` | `car_porsche` (later `car_ferrari`) |
| Onderdeel | `<slot>_<slug>_<nn>` | `wheels_sport_01`, `spoiler_gt_01` |
| Model Target | `MT_car_<slug>` | `MT_car_porsche` |
| Image Target | `IT_track_<slug>` | `IT_track_spa`, `IT_track_zandvoort`, `IT_track_monza` |

- Het Firestore-document-ID van een auto, onderdeel of track **is** zijn assetKey / slug. Zo is er maar één naam per ding.
- Slots: `wheels`, `spoiler`, `roof`, `mirrors`, `decal`.

---

## 3. Prefab-afspraak voor een auto (gebruikt in de garage én de race)

```
car_porsche (prefab)          ← CarRig.cs, assetKey = "car_porsche"
├── Body                      ← Renderer(s) met lak → in CarRig.paintRenderers
├── Anchor_Wheels_FL / FR / RL / RR   ← slot "wheels" (4 anchors, rechts 180° gedraaid)
├── Anchor_Spoiler            ← slot "spoiler"
├── Anchor_Roof               ← slot "roof"
├── Anchor_Mirror_L / R       ← slot "mirrors"
├── Anchor_Decal              ← slot "decal"
└── Default_Wheels, ...       ← standaardonderdelen, worden verborgen als er een onderdeel op die slot komt
```

- Onderdeel-prefabs hebben hun oorsprong op het montagepunt en een `PartTag` met hun slot + een collider (voor `partTapped`).
- Schaal: het prefab moet passen op de grootte van het fysieke autootje in de Model Target. De garage gebruikt de schaal van het autootje; de race-scène schaalt de auto zelf naar het circuit.

---

## 4. Firestore-schema

Code gebruikt Engelse veldnamen. Stats lopen van 0 tot 100.

| Collectie (doc-ID) | Velden |
| --- | --- |
| `users/{uid}` | `displayName`, `email`, `createdAt` |
| `carModels/{assetKey}` | `brand`, `model`, `variant`, `basePrice`, `baseStats {grip, topSpeed, acceleration}`, `modelTargetName`, `assetKey`, `thumbnailUrl` |
| `parts/{assetKey}` | `slot`, `name`, `price`, `compatibleModelIds [carModelId]`, `statModifiers {grip, topSpeed, acceleration}`, `assetKey` |
| `colors/{id}` | `name`, `hex`, `finish` (`gloss` \| `matte` \| `metallic`), `extraPrice` |
| `configurations/{auto}` | `userId`, `name`, `carModelId`, `colorId`, `parts {slot: partAssetKey}`, `totalPrice`, `stats {…}`, `isFavorite`, `isPublic`, `likes`, `likedBy [uid]`, `createdAt`, `updatedAt` |
| `tracks/{slug}` | `name`, `imageTargetName`, `laps`, `difficulty`, `thumbnailUrl` |
| `lapTimes/{auto}` | `userId`, `displayName`, `configurationId`, `trackId`, `lapMs`, `createdAt` |

Toegangsregels: zie `firebase/firestore.rules`.
