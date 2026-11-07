using Newtonsoft.Json.Linq;
using UnityEngine;

/// <summary>
/// Logica van de Race-scène.
/// Berichten van Flutter:
/// - loadConfiguration {trackId, carAssetKey, colorHex, parts, stats} → auto op de startlijn
/// - startRace {laps}                → race start
/// - steer {x, y}                    → x = sturen (-1 links .. 1 rechts), y = gas (1) / rem (-1)
/// - setCameraMode {mode}            → "chase" (3rd person achter de auto) of "ar" (camera van de gsm)
/// Berichten naar Flutter: lapCompleted {lap, ms}, raceFinished {totalMs, bestLapMs}.
///
/// Zet dit op hetzelfde GameObject als RaceTrack (child van het Image Target).
/// Editor zonder Flutter: Play, toon de poster aan de webcam, Spatie = start,
/// pijltjes/WASD = rijden, C = camera wisselen.
/// </summary>
[RequireComponent(typeof(RaceTrack))]
public class RaceController : MonoBehaviour
{
    [Header("Verwijzingen")]
    public AssetCatalog catalog;
    [Tooltip("TargetReporter op het Image Target: in AR-modus pauzeert de race als de poster uit beeld is")]
    public TargetReporter trackReporter;

    [Header("Auto")]
    [Tooltip("Lengte van de auto op de poster, in meter")]
    public float carLength = 0.028f;

    [Header("Rijgedrag (bij stats 0 → 100)")]
    public Vector2 topSpeed = new(0.10f, 0.22f);       // m/s  (0.2 m/s ≈ 7 autolengtes/s)
    public Vector2 acceleration = new(0.10f, 0.26f);   // m/s²
    public Vector2 steerRate = new(110f, 190f);        // graden/s bij middelhoge snelheid
    public Vector2 grassFactor = new(0.40f, 0.65f);    // max snelheid in het gras (× topsnelheid)
    public float brakeDecel = 0.45f;                   // m/s²
    public float rollingDrag = 0.35f;
    public float steerSmoothing = 10f;                 // hoe snel het stuur naar de input draait

    /// <summary>Het circuit waarop nu geracet wordt. Er staan meerdere tracks in de scène (één per poster).</summary>
    public static RaceController Active { get; private set; }
    bool IsActive => Active == this;

    RaceTrack track;
    Transform car;
    ChaseCamera chaseCam;
    Transform homeParent;   // het Image Target

    // stats van de build (0..100)
    float statGrip = 50, statSpeed = 50, statAcc = 50;

    // toestand
    bool racing, chaseMode;
    int lapsTotal = 3, lapsDone;
    float speed, heading, steer;      // heading in graden rond Y, 0 = +Z
    int nearest, progress, lastNearest = int.MinValue;
    float raceTime, lapStart, bestLap = float.MaxValue;
    Vector2 input;

    void Awake()
    {
        track = GetComponent<RaceTrack>();
        homeParent = transform.parent;
    }

    void OnEnable() => FlutterBridge.MessageReceived += Handle;
    void OnDisable()
    {
        FlutterBridge.MessageReceived -= Handle;
        if (IsActive) Active = null;
    }

    void Handle(string type, JObject p)
    {
        switch (type)
        {
            case Msg.LoadConfiguration:
                // Flutter zegt op welk circuit de gebruiker rijdt; de andere tracks doen niets.
                var trackId = (string)p["trackId"];
                if (!string.IsNullOrEmpty(trackId) && trackId != track.TrackId)
                {
                    Deactivate();
                    return;
                }
                Active = this;
                LoadConfiguration(p);
                break;
            case Msg.StartRace:
                if (IsActive) StartRace(p["laps"]?.Value<int>() ?? 3);
                break;
            case Msg.Steer:
                if (IsActive) input = new Vector2(p["x"]?.Value<float>() ?? 0, p["y"]?.Value<float>() ?? 0);
                break;
            case Msg.SetCameraMode:
                if (IsActive) SetChaseMode((string)p["mode"] == "chase");
                break;
        }
    }

    void Deactivate()
    {
        SetChaseMode(false);
        racing = false;
        if (car != null) Destroy(car.gameObject);
        car = null;
        if (IsActive) Active = null;
    }

    // ---------------------------------------------------------------- auto

    void LoadConfiguration(JObject p)
    {
        SetChaseMode(false);   // nieuwe race: eerst weer AR, zodat de gebruiker de poster kan scannen
        if (p["stats"] is JObject s)
        {
            statGrip = s["grip"]?.Value<float>() ?? 50;
            statSpeed = s["topSpeed"]?.Value<float>() ?? 50;
            statAcc = s["acceleration"]?.Value<float>() ?? 50;
        }
        var colorHex = (string)p["colorHex"];
        ColorUtility.TryParseHtmlString(string.IsNullOrEmpty(colorHex) ? "#C0392B" : colorHex, out var color);
        SpawnCar((string)p["carAssetKey"], color, p["parts"] as JObject, colorHex);
        ResetToGrid();
    }

    void SpawnCar(string carKey, Color color, JObject parts, string colorHex)
    {
        if (car != null) Destroy(car.gameObject);

        var prefab = catalog != null ? catalog.Car(carKey) : null;
        GameObject go;
        if (prefab != null)
        {
            go = Instantiate(prefab, transform, false);
            var rig = go.GetComponent<CarRig>();
            if (rig != null)
            {
                if (!string.IsNullOrEmpty(colorHex)) rig.ApplyColor(colorHex);
                if (parts != null)
                    foreach (var kv in parts)
                        if (System.Enum.TryParse<Slot>(kv.Key, out var slot))
                            rig.ApplyPart(slot, catalog.Part((string)kv.Value), (string)kv.Value);
            }
        }
        else
        {
            go = PlaceholderCar.Create(transform, color);
        }
        car = go.transform;
        ScaleToLength(go, carLength);
        if (chaseCam != null) chaseCam.target = car;
    }

    /// <summary>Schaalt een auto zodat zijn lengte (langs Z) gelijk is aan 'length' meter.</summary>
    static void ScaleToLength(GameObject go, float length)
    {
        go.transform.localScale = Vector3.one;
        go.transform.rotation = Quaternion.identity;
        var renderers = go.GetComponentsInChildren<Renderer>();
        if (renderers.Length == 0) return;
        var b = renderers[0].bounds;
        foreach (var r in renderers) b.Encapsulate(r.bounds);
        float parentScale = go.transform.parent != null ? go.transform.parent.lossyScale.x : 1f;
        float localLen = b.size.z / Mathf.Max(parentScale, 1e-6f);
        if (localLen > 1e-6f) go.transform.localScale = Vector3.one * (length / localLen);
    }

    void ResetToGrid()
    {
        racing = false;
        speed = 0;
        steer = 0;
        input = Vector2.zero;
        nearest = track.Wrap(-3);       // 3 waypoints achter de startlijn
        progress = -3;
        lastNearest = int.MinValue;
        var dir = track.Direction(nearest);
        heading = Mathf.Atan2(dir.x, dir.z) * Mathf.Rad2Deg;
        if (car != null)
        {
            car.localPosition = track.Point(nearest);
            car.localRotation = Quaternion.Euler(0, heading, 0);
        }
        if (chaseCam != null) chaseCam.SnapToTarget();
    }

    // ---------------------------------------------------------------- camera

    void SetChaseMode(bool on)
    {
        chaseMode = on;
        if (on)
        {
            // Het circuit loskoppelen van het Image Target, zodat het blijft staan
            // als Vuforia de poster even kwijt is (de chase-camera kijkt er niet meer naar).
            if (transform.parent == homeParent) transform.SetParent(null, true);
            EnsureChaseCamera();
            chaseCam.target = car;
            chaseCam.gameObject.SetActive(true);
            chaseCam.SnapToTarget();
        }
        else
        {
            if (chaseCam != null) chaseCam.gameObject.SetActive(false);
            if (homeParent != null && transform.parent != homeParent)
            {
                transform.SetParent(homeParent, false);
                transform.localPosition = Vector3.zero;
                transform.localRotation = Quaternion.identity;
                transform.localScale = Vector3.one;
            }
        }
        track.SetGroundVisible(on);
    }

    void EnsureChaseCamera()
    {
        if (chaseCam != null) return;
        var go = new GameObject("ChaseCamera");
        var cam = go.AddComponent<Camera>();
        cam.depth = 50;                          // boven de AR-camera
        cam.nearClipPlane = 0.002f;
        cam.farClipPlane = 5f;
        cam.fieldOfView = 62f;
        cam.clearFlags = CameraClearFlags.Skybox;
        chaseCam = go.AddComponent<ChaseCamera>();
        chaseCam.carLength = carLength;
        go.SetActive(false);
    }

    // ---------------------------------------------------------------- race

    void StartRace(int laps)
    {
        if (car == null) SpawnCar(null, new Color(0.75f, 0.22f, 0.17f), null, null);
        ResetToGrid();
        lapsTotal = Mathf.Max(1, laps);
        lapsDone = 0;
        raceTime = 0;
        lapStart = 0;
        bestLap = float.MaxValue;
        racing = true;
        Debug.Log($"[Race] start: {lapsTotal} rondes op {track.TrackId}");
    }

    void Update()
    {
        EditorShortcuts();
        if (!racing || car == null) return;
        // In AR-modus pauzeren als de poster uit beeld is; in chase-modus rijdt de race gewoon door.
        if (!chaseMode && trackReporter != null && !trackReporter.IsTracked) return;

        float dt = Time.deltaTime;
        raceTime += dt;
        Drive(dt);
        UpdateProgress();
    }

    void Drive(float dt)
    {
        float vMax = Mathf.Lerp(topSpeed.x, topSpeed.y, statSpeed / 100f);
        float acc = Mathf.Lerp(acceleration.x, acceleration.y, statAcc / 100f);
        float maxSteer = Mathf.Lerp(steerRate.x, steerRate.y, statGrip / 100f);
        float grass = Mathf.Lerp(grassFactor.x, grassFactor.y, statGrip / 100f);

        // waar staan we op het parcours?
        nearest = track.Nearest(car.localPosition, nearest);
        track.ClosestOnCenter(car.localPosition, nearest, out float dist);
        bool onRoad = dist <= track.HalfWidth;
        float limit = onRoad ? vMax : vMax * grass;

        // gas / rem: versnelling neemt af naarmate je de topsnelheid nadert
        float throttle = Mathf.Clamp(input.y, -1f, 1f);
        if (throttle > 0.01f)
            speed += throttle * acc * Mathf.Clamp01(1f - speed / limit) * dt;
        else if (throttle < -0.01f)
            speed += throttle * (speed > 0.005f ? brakeDecel : acc * 0.6f) * dt;   // remmen, daarna achteruit
        speed -= speed * rollingDrag * dt;
        if (speed > limit) speed = Mathf.MoveTowards(speed, limit, brakeDecel * 1.5f * dt);   // gras remt af
        speed = Mathf.Max(speed, -vMax * 0.3f);

        // sturen: vloeiend, sterk bij lage/middelhoge snelheid, rustiger bij topsnelheid
        steer = Mathf.Lerp(steer, Mathf.Clamp(input.x, -1f, 1f), 1f - Mathf.Exp(-steerSmoothing * dt));
        float v = Mathf.Abs(speed) / vMax;
        float steerCurve = Mathf.Clamp01(v / 0.15f) * Mathf.Lerp(1f, 0.55f, v);
        heading += steer * maxSteer * steerCurve * Mathf.Sign(speed) * dt;

        var fwd = Quaternion.Euler(0, heading, 0) * Vector3.forward;
        var pos = car.localPosition + fwd * speed * dt;

        // vangrails: niet verder dan de vangrail; botsen kost snelheid
        var c2 = track.ClosestOnCenter(pos, nearest, out float d2);
        if (d2 > track.BarrierDistance)
        {
            var outward = (pos - c2).normalized;
            pos = c2 + outward * track.BarrierDistance;
            // langs de vangrail laten schuren: de richting een beetje bijdraaien
            var along = track.Direction(nearest) * Mathf.Sign(Vector3.Dot(fwd, track.Direction(nearest)));
            var newFwd = Vector3.Slerp(fwd, along, 0.35f);
            heading = Mathf.Atan2(newFwd.x, newFwd.z) * Mathf.Rad2Deg;
            speed *= 0.55f;
        }

        car.localPosition = pos;
        // lichte helling in de bocht voor het gevoel
        float roll = -steer * Mathf.Clamp01(v) * 6f;
        car.localRotation = Quaternion.Euler(0, heading, roll);
    }

    void UpdateProgress()
    {
        if (lastNearest == int.MinValue) lastNearest = nearest;
        int delta = nearest - lastNearest;
        int half = track.Count / 2;
        if (delta > half) delta -= track.Count;
        if (delta < -half) delta += track.Count;
        progress += delta;
        lastNearest = nearest;

        if (progress >= (lapsDone + 1) * track.Count)
        {
            lapsDone++;
            float lap = raceTime - lapStart;
            lapStart = raceTime;
            bestLap = Mathf.Min(bestLap, lap);
            int ms = Mathf.RoundToInt(lap * 1000);
            Debug.Log($"[Race] ronde {lapsDone}: {ms} ms");
            FlutterBridge.Send(Msg.LapCompleted, new { lap = lapsDone, ms });

            if (lapsDone >= lapsTotal)
            {
                racing = false;
                speed = 0;
                FlutterBridge.Send(Msg.RaceFinished, new
                {
                    totalMs = Mathf.RoundToInt(raceTime * 1000),
                    bestLapMs = Mathf.RoundToInt(bestLap * 1000),
                });
            }
        }
    }

    // ---------------------------------------------------------------- editor

#if UNITY_EDITOR
    bool usingKeyboard;
#endif

    void EditorShortcuts()
    {
#if UNITY_EDITOR
        // Zonder Flutter: de eerste poster die de webcam ziet, wordt het actieve circuit.
        bool seen = trackReporter == null || trackReporter.IsTracked;
        if (Active == null && car == null && seen && Time.timeSinceLevelLoad > 1f)
        {
            Active = this;
            SpawnCar(null, new Color(0.75f, 0.22f, 0.17f), null, null);
            ResetToGrid();
            Debug.Log($"[Race] Editor: placeholder-auto op '{track.TrackId}'. Spatie = start, pijltjes/WASD = rijden, C = camera.");
        }
        if (!IsActive) return;
        if (Input.GetKeyDown(KeyCode.Space) && !racing) { SetChaseMode(true); StartRace(3); }
        if (Input.GetKeyDown(KeyCode.C)) SetChaseMode(!chaseMode);
        float kx = Input.GetAxisRaw("Horizontal"), ky = Input.GetAxisRaw("Vertical");
        if (kx != 0 || ky != 0)
        {
            input = new Vector2(kx, ky);
            usingKeyboard = true;
        }
        else if (usingKeyboard)
        {
            input = Vector2.zero;
            usingKeyboard = false;
        }
#endif
    }
}
