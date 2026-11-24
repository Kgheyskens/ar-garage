# StreetForge

<img src="assets/branding/logo.png" width="160" alt="StreetForge logo">

**StreetForge** is een Flutter-app met een ingebedde Unity/Vuforia-module en Firebase.
Scan een schaalautootje (Model Target) en pas de echte auto aan in AR; scan een geprinte F1-circuitposter (Image Target) en race met je build.

| Wie | GitHub | Rol |
| --- | --- | --- |
| Kayn Gheyskens | [Kgheyskens](https://github.com/Kgheyskens) | Volledig project: Flutter, Firebase, Unity AR Garage en AR Race |

> Dit project startte als duo-project; teamgenoot Robin (ArvealTM) is gestopt met de opleiding. Kay werkt het volledige project alleen af.

**Lees [`docs/CONTRACT.md`](docs/CONTRACT.md)** voor de berichten tussen Flutter en Unity, de namen van assets en targets, de prefab-afspraak en het Firestore-schema.

---

## Functionaliteit

- **Account** via Firebase Authentication (e-mail/wachtwoord).
- **AR Garage** (Vuforia **Model Target**): scan het schaalautootje, het 3D-model van de echte auto verschijnt erop; wissel kleur, velgen, spoiler, … en bewaar je build in Firestore.
- **AR Race** (Vuforia **Image Target**): scan een poster van Spa-Francorchamps, Zandvoort of Monza en race met je eigen build — in AR op tafel of met een 3rd-person chase-camera. Onderdelen beïnvloeden grip, topsnelheid en acceleratie. Rondetijden gaan naar Firestore.
- **Leaderboard** per circuit, **community** met gedeelde builds en likes.
- **Thema's**: seizoenen (kerst, halloween, pasen) automatisch volgens de datum, plus de vaste thema's Toon, Woestijn en Cars (andere automodellen als skin). Andere kleuren en animaties in de app, versiering in de AR-garage en op de circuits, accessoires op je auto en een eigen app-icoon (Android).
- **Seizoensuitdagingen** met limited-edition laks en onderdelen; sommige onderdelen hebben een **SUPERboost** (stats boven 100).
- **Trillen** in de race (crash, kerbs, start, rondes), uit te zetten in Instellingen.
- Flutter en Unity praten via JSON-berichten (`FlutterBridge` ↔ `UnityBridge`).

## Structuur

```
/                        Flutter-app (pubspec.yaml, lib/, android/)
├── lib/
│   ├── models/          Firestore-modellen
│   ├── data/            Auth + repositories (alle Firestore-toegang)
│   ├── logic/           Prijs- en stats-berekening
│   ├── unity/           UnityBridge (echt + mock), ArView, berichttypes, schakelaar unity_backend.dart
│   ├── screens/         Schermen
│   └── widgets/         o.a. RaceControls (stuur + gas/rem)
├── unity/StreetForge/   Unity 6.3-project
│   └── Assets/
│       ├── Scripts/Bridge/   FlutterBridge, Msg, TargetReporter
│       ├── Scripts/Cars/     CarRig, PartTag, AssetCatalog
│       ├── Scripts/Garage/   GarageController
│       ├── Scripts/Race/     RaceTrack, RaceController, ChaseCamera, PlaceholderCar
│       ├── Scripts/Debug/    FlutterMockPanel (doet zich voor als Flutter in de Editor)
│       └── Race/             Tracks (*.track.json), Posters, AssetCatalog
├── firebase/            firestore.rules + seed-data
├── tools/               make_track.py (posters + parcoursdata uit echte circuit-layouts)
└── docs/                CONTRACT.md, print/ (posters om te printen)
```

---

## Setup

### Flutter + Firebase
1. `flutter pub get`
2. Firebase-project met **Authentication → E-mail/wachtwoord** en **Firestore** (europe-west1). `lib/firebase_options.dart` staat in de repo; voor een eigen project: `flutterfire configure`.
3. Regels: `firebase/firestore.rules` → Firestore → Rules → Publish.
4. Seed-data: Project settings → Service accounts → *Generate new private key* (**nooit committen**), dan
   ```powershell
   cd firebase/seed
   npm install firebase-admin
   $env:GOOGLE_APPLICATION_CREDENTIALS="pad\naar\key.json"
   node seed.js
   ```

### Unity (6000.3.24f1)
1. **Vuforia Engine 11.4.4** staat niet in Git (132 MB). Download *Add Vuforia Engine to a Unity Project* (11.4.4) van developer.vuforia.com en importeer het, of kopieer `com.ptc.vuforia.engine-11.4.4.tgz` naar `unity/StreetForge/Packages/`. Open het project pas daarna.
2. Open `unity/StreetForge` in Unity Hub met **6000.3.24f1**.
3. Scènes in Build Profiles: `Bootstrap` (0), `Race` (1), `Garage` (2).
4. Player (Android): minimum API 29, IL2CPP, ARM64, OpenGLES3, Strip Engine Code uit.
5. Exporteren: **Flutter → Export Android (Debug)** → `android/unityLibrary/` (staat in `.gitignore`, lokaal exporteren).

### Starten
```powershell
flutter run --dart-define=MOCK_UNITY=false   # met echte Unity
flutter run                                  # met de Unity-mock (zonder export)
```
Zonder Unity-export: zet `lib/unity/unity_backend.dart` op `real_unity_stub.dart` en zet `flutter_unity_widget` in `pubspec.yaml` in commentaar.

**Editor-testen zonder Flutter:** speel `Race`, toon een poster aan de webcam, Spatie = start, pijltjes/WASD = rijden, C = camera wisselen. Of start `Bootstrap` en gebruik het mock-paneel.

---

## Roadmap

- [x] Flutter + Firebase (login, catalogus, garage, detail, community, circuitkeuze, leaderboard)
- [x] StreetForge-branding
- [x] F1-circuitposters als Image Targets (Spa, Zandvoort, Monza)
- [x] Unity in Flutter (flutter_unity_widget, Unity 6-branch)
- [ ] Race: chase-camera, besturing en rijgedrag finetunen
- [ ] AR Garage: Porsche 911 Carrera 4S als Model Target + 3D-model + kleuren
- [ ] Onderdelen (velgen, spoiler, …) als 3D-modellen
- [ ] Tweede auto (Ferrari F8 Tributo)
- [ ] Uitbreiding: online PvP-race
- [ ] Afwerking + demovideo

## Bronnen en licenties

**Thema "Cars" (skins, aangeleverd door de gebruiker, CC BY 4.0 volgens Sketchfab):**
- "Sally Carrera", "Lightning McQueen (Xbox 360)" en "Doc Hudson (The Fabulous Hudson Hornet)" door DinseyPixarCarsModels (https://sketchfab.com/DinseyPixarCarsModels)
- "Ramone" en "Fillmore" door LukeMcQueen02 (https://sketchfab.com/lukemcqueen02)
- Bronlinks per model in `unity/StreetForge/Assets/Cars/Skins/cars/*_LICENSE.txt`. Cars-personages zijn eigendom van Disney/Pixar; enkel voor privégebruik in dit schoolproject.

- Circuit-layouts: [bacinger/f1-circuits](https://github.com/bacinger/f1-circuits), © Tomislav Bacinger, MIT-licentie (zie `tools/circuits/`). De posters zijn eigen ontwerpen; StreetForge is niet verbonden met Formule 1 of de circuits.
- Porsche-overlay (`unity/StreetForge/Assets/Cars/Porsche/car_porsche.glb`): gebaseerd op ["(FREE) Porsche 911 Carrera 4S"](https://sketchfab.com/3d-models/free-porsche-911-carrera-4s-d01b254483794de3819786d93e0e1ebf) door [Karol Miklas](https://sketchfab.com/karolmiklas), CC BY-SA 4.0. Aangepast (geschaald, vereenvoudigd, materialen) met `tools/models/prep_porsche.py`; de aangepaste versie valt onder dezelfde licentie.
- Extra auto's (`unity/StreetForge/Assets/Cars/Models/`, omgezet naar .glb met `tools/models/gltf2glb.py`, texturen verkleind; licentie per model in `*_LICENSE.txt`):
  - ["2016 Porsche Boxster GTS"](https://sketchfab.com/3d-models/2016-porsche-boxster-gts-36c0f00b8cb843db8f61d51fc8dd5ba8) door [OUTPISTON](https://sketchfab.com/outpiston), CC BY-NC-SA 4.0
  - ["2018 Hennessey THE EXORCIST Camaro ZL1"](https://sketchfab.com/3d-models/2018-hennessey-the-exorcist-camaro-zl1-a0d1b13a7e3a4fdd9eea0bbec25c52ab) door [Ddiaz Design](https://sketchfab.com/ddiaz-design), CC BY-NC-SA 4.0
  - ["2019 Mercedes-Benz Sprinter"](https://sketchfab.com/3d-models/2019-mercedes-benz-sprinter-5788a290ddb5483fbbd5831aeef829a1) door [tonielpro520](https://sketchfab.com/tonielpro520), CC BY 4.0
  - ["Chevrolet Camaro car Freee"](https://sketchfab.com/3d-models/chevrolet-camaro-car-freee-0daac42293c6425682e98df2bf525108) door [N3ON_fx](https://sketchfab.com/N3ON_fx), Sketchfab Standard-licentie
- Extra circuits: circuitlijnen uit [bacinger/f1-circuits](https://github.com/bacinger/f1-circuits) (MIT), omgezet met `tools/tracks/make_layouts.py`.
- Onderdelen (`unity/StreetForge/Assets/Cars/Parts/*.glb`): eigen werk, met code gemaakt door `tools/models/make_parts.py` op maat van de Porsche-overlay. Spiegelkappen en striping zijn afgeleid van de lak van dat model en vallen daardoor ook onder CC BY-SA 4.0.
- Unity in Flutter: [flutter_unity_widget](https://github.com/juicycleff/flutter-unity-view-widget) (MIT), branch `experimental/unity_6000`.
