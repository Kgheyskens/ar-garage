# Race (Kay, fase 4)

Hier komt `RaceController.cs` voor de scène `Race.unity`:

- Image Target `IT_track_<slug>` met `TargetReporter` (kind = `track`) en het 3D-circuit als child.
- Luistert via `FlutterBridge.MessageReceived` naar `loadConfiguration`, `startRace` en `steer`.
- Spawnt de auto via `AssetCatalog.Car(...)` en monteert onderdelen met `CarRig`, net zoals de garage.
- Stuurt `lapCompleted` en `raceFinished` terug.

Robin past `Garage.unity` en de auto-prefabs aan; Kay alleen `Race.unity` en deze map.
