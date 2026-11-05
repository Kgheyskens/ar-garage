# Race (Kay)

Scène `Race.unity`, één Image Target per circuit-poster (database `StreetForge_Tracks`):

```
ARCamera
IT_track_spa               ← Image Target + TargetReporter (kind = track)
└── Track                  ← RaceTrack (trackJson = Assets/Race/Tracks/spa.track.json) + RaceController
IT_track_zandvoort
└── Track                  ← RaceTrack (zandvoort.track.json) + RaceController
IT_track_monza
└── Track                  ← RaceTrack (monza.track.json) + RaceController
```

- Posters + parcoursdata komen uit `tools/make_track.py` (echte layouts uit github.com/bacinger/f1-circuits, MIT).
- Flutter stuurt `trackId` mee in `loadConfiguration`; enkel die RaceController wordt actief (`RaceController.Active`).
- Zonder echt auto-prefab in de `AssetCatalog` wordt een `PlaceholderCar` gebouwd.
- Editor: Play, toon een poster aan de webcam → die track wordt actief. Spatie = start, pijltjes/WASD = rijden.
  De race pauzeert als het target uit beeld is.

Auto-prefabs moeten met hun **voorkant naar +Z** wijzen.

Nieuw circuit toevoegen:
```
python tools/make_track.py tools/circuits/gb-1948.geojson silverstone "Silverstone" docs/print assets/branding/logo.png
```
→ PNG naar de Target Manager (breedte 0.277), JSON naar `unity/Assets/Race/Tracks/`, document in Firestore `tracks`.
