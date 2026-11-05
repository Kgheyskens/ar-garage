# StreetForge

<img src="assets/branding/logo.png" width="160" alt="StreetForge logo">

**StreetForge** is een Flutter-app met een ingebedde Unity/Vuforia-module en Firebase.
Scan een schaalautootje (Model Target) en pas de echte auto aan in AR; scan een geprinte racetrack (Image Target) en race met je build.

| Wie | GitHub | Verantwoordelijk |
| --- | --- | --- |
| Kay | [Kgheyskens](https://github.com/Kgheyskens) | Flutter, Firebase, AR Race (Image Target) |
| Robin | [ArvealTM](https://github.com/ArvealTM) | Unity AR Garage (Model Targets, auto-prefabs, onderdelen) |

**Lees eerst [`docs/CONTRACT.md`](docs/CONTRACT.md).** Daarin staan de berichten tussen Flutter en Unity, de namen van assets en targets, de prefab-afspraak en het Firestore-schema.

---

## Structuur

```
/                      Flutter-app (pubspec.yaml, lib/, android/)
├── lib/
│   ├── models/        Firestore-modellen
│   ├── data/          Auth + repositories (alle Firestore-toegang)
│   ├── logic/         Prijs- en stats-berekening
│   ├── unity/         UnityBridge (echt + mock), ArView, berichttypes
│   ├── screens/       Schermen
│   └── widgets/
├── unity/             Unity-project (Robin: Garage, Kay: Race)
│   └── Assets/Scripts/
│       ├── Bridge/    FlutterBridge, Msg, TargetReporter
│       ├── Cars/      CarRig, PartTag, AssetCatalog
│       ├── Garage/    GarageController
│       ├── Race/      (fase 4)
│       └── Debug/     FlutterMockPanel (doet zich voor als Flutter in de Editor)
├── firebase/          firestore.rules + seed-data
└── docs/CONTRACT.md
```

---

## Setup Flutter + Firebase (Kay)

1. In de root van de repo, de platformmappen laten aanmaken (bestaande bestanden in `lib/` blijven staan):
   ```bash
   flutter create --org be.thomasmore --project-name ar_garage --platforms android .
   rm test/widget_test.dart
   flutter pub add firebase_core firebase_auth cloud_firestore go_router flutter_unity_widget
   ```
2. Firebase-project aanmaken in de console, **Authentication → E-mail/wachtwoord** aanzetten, **Firestore** aanmaken.
3. Koppelen (maakt `lib/firebase_options.dart`):
   ```bash
   dart pub global activate flutterfire_cli
   flutterfire configure
   ```
4. Regels: kopieer `firebase/firestore.rules` naar Firestore → Rules → Publish.
5. Seed-data laden: Project settings → Service accounts → *Generate new private key* (**niet committen**), dan:
   ```bash
   cd firebase/seed
   npm install firebase-admin
   export GOOGLE_APPLICATION_CREDENTIALS=/pad/naar/serviceAccountKey.json
   node seed.js
   ```
6. In `android/app/build.gradle(.kts)`: `minSdk` op minstens 24 zetten (controleer ook de vereisten van Vuforia en `flutter_unity_widget`).
7. Starten **zonder Unity** (standaard, gebruikt de mock):
   ```bash
   flutter run
   ```
   Met echte Unity-export: `flutter run --dart-define=MOCK_UNITY=false`

## Setup Unity (Robin)

1. Unity-project aanmaken in `unity/`. Gebruik de Unity-versie die de README van [`flutter_unity_widget`](https://github.com/juicycleff/flutter-unity-view-widget) ondersteunt.
2. Vuforia Engine importeren + license key.
3. Package Manager → *Add package by name* → `com.unity.nuget.newtonsoft-json`.
4. De scripts staan al in `unity/Assets/Scripts/`.
5. Scènes in Build Settings, in deze volgorde:
   1. `Bootstrap` – leeg GameObject **`FlutterBridge`** met `FlutterBridge` + `FlutterMockPanel`
   2. `Garage` – ARCamera, Model Targets (`MT_car_a`, `MT_car_b`) met `TargetReporter` (kind = car), `GarageController`
   3. `Race` – (Kay, fase 4)
6. `AssetCatalog` aanmaken (Create ▸ StreetForge ▸ Asset Catalog) en de auto- en onderdeelprefabs koppelen aan hun assetKey.
7. **Pas later, voor de koppeling (fase 3):** de FlutterUnityIntegration-unitypackage uit de `flutter_unity_widget`-repo importeren, `FLUTTER_UNITY` toevoegen aan *Project Settings ▸ Player ▸ Scripting Define Symbols*, en exporteren via het menu *Flutter ▸ Export Android*. De export komt in `android/unityLibrary/` (staat in `.gitignore`: iedereen exporteert lokaal).

Testen in de Editor: start bij `Bootstrap`, gebruik de knoppen van het mock-paneel links (`loadScene Garage`, `loadModel car_a`, `applyPart …`). Uitgaande berichten verschijnen in de Console als `[Unity→Flutter] …`.

---

## Werkafspraken

- **Contract eerst.** Een nieuw bericht of veld? Eerst `docs/CONTRACT.md` aanpassen in een eigen PR.
- **Eén scène per persoon.** Robin: `Garage.unity` + prefabs. Kay: `Race.unity`. Nooit elkaars scène committen.
- **Branches:** `feature/<korte-naam>`, kleine PR's naar `main`, de ander reviewt kort.
- **Grote 3D-bestanden:** hou ze klein (≤ 50 MB per bestand op GitHub). Overweeg Git LFS voor `.fbx`/`.glb` als het repo te groot wordt.
- **Geen secrets in Git:** service-account-keys en `google-services.json` van anderen blijven lokaal.

## Fase 1 – checklist

**Robin**
- [ ] Unity-project in `unity/` met Vuforia en Newtonsoft
- [ ] Model Targets van de 2 fysieke auto's (`MT_car_a`, `MT_car_b`)
- [ ] 3D-modellen van de echte auto's als prefabs volgens CONTRACT §3 (CarRig, anchors)
- [ ] Minstens 2 onderdeel-prefabs (bv. `wheels_sport_01`, `spoiler_gt_01`) met `PartTag`
- [ ] Bootstrap + Garage-scène: `loadModel` en `applyPart` werken via het mock-paneel

**Kay**
- [ ] Firebase-project, Auth, Firestore, regels gepubliceerd
- [ ] Seed-data geladen; `car_a`/`car_b` hernoemen zodra de merken vastliggen
- [ ] `flutter run` werkt: registreren, inloggen, catalogus, AR Garage met mock, build opslaan
- [ ] Racetrack-poster ontwerpen voor het Image Target (veel contrast, geen herhalende patronen)

## Bronnen en licenties

- Circuit-layouts: [bacinger/f1-circuits](https://github.com/bacinger/f1-circuits), © Tomislav Bacinger, MIT-licentie (zie `tools/circuits/`). De posters zijn eigen ontwerpen; StreetForge is niet verbonden met Formule 1 of de circuits.
- Porsche 911 Carrera 4S 3D-model: [Lionsharp Studios op Sketchfab](https://sketchfab.com/3d-models/free-porsche-911-carrera-4s-d01b254483794de3819786d93e0e1ebf), CC BY-SA 4.0.
