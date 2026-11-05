using System.Collections.Generic;
using Newtonsoft.Json.Linq;
using UnityEngine;

/// <summary>
/// Logica van de Race-scène.
/// - loadConfiguration  → spawnt de auto van de gebruiker op de startlijn (stats bepalen het rijgedrag)
/// - startRace {laps}   → start de race
/// - steer {x, y}       → joystick: x = sturen, y = gas (-1 = remmen/achteruit)
/// - stuurt lapCompleted {lap, ms} en raceFinished {totalMs, bestLapMs} terug naar Flutter.
///
/// Zet dit op hetzelfde GameObject als RaceTrack (child van het Image Target).
/// Editor-testen zonder Flutter: speel de scène, druk Spatie om te starten, pijltjes/WASD om te rijden.
/// </summary>
[RequireComponent(typeof(RaceTrack))]
public class RaceController : MonoBehaviour
{
    [Header("Verwijzingen")]
    public AssetCatalog catalog;
    [Tooltip("TargetReporter op het Image Target: als de track uit beeld is, pauzeert de race")]
    public TargetReporter trackReporter;

    [Header("Auto")]
    [Tooltip("Lengte van de auto op de poster, in meter")]
    public float carLength = 0.028f;

    [Header("Rijgedrag (bij stats 0 → 100)")]
    public Vector2 maxSpeed = new(0.08f, 0.18f);      // m/s
    public Vector2 acceleration = new(0.08f, 0.24f);  // m/s²
    public Vector2 turnRate = new(150f, 280f);        // graden/s bij topsnelheid
    public Vector2 offTrackFactor = new(0.35f, 0.6f); // snelheidslimiet naast de weg
    public float drag = 0.6f;

    RaceTrack track;
    Transform car;
    CarRig carRig;

    // stats van de build (0..100)
    float statGrip = 50, statSpeed = 50, statAcc = 50;

    // toestand
    bool racing;
    int lapsTotal = 3, lapsDone;
    float speed, heading;               // heading in graden rond Y, 0 = +Z
    int nearest, progress;              // progress = aantal waypoints vooruit sinds de start
    float raceTime, lapStart, bestLap = float.MaxValue;
    Vector2 input;

    /// <summary>Het circuit waarop nu geracet wordt. Er staan meerdere tracks in de scène (één per poster).</summary>
    public static RaceController Active { get; private set; }
    bool IsActive => Active == this;

    void Awake() => track = GetComponent<RaceTrack>();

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
        }
    }

    void Deactivate()
    {
        racing = false;
        if (car != null) Destroy(car.gameObject);
        car = null;
        if (IsActive) Active = null;
    }

    // ---------------------------------------------------------------- auto

    void LoadConfiguration(JObject p)
    {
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
        carRig = null;

        var prefab = catalog != null ? catalog.Car(carKey) : null;
        GameObject go;
        if (prefab != null)
        {
            go = Instantiate(prefab, transform, false);
            carRig = go.GetComponent<CarRig>();
            if (carRig != null)
            {
                if (!string.IsNullOrEmpty(colorHex)) carRig.ApplyColor(colorHex);
                if (parts != null)
                    foreach (var kv in parts)
                        if (System.Enum.TryParse<Slot>(kv.Key, out var slot))
                            carRig.ApplyPart(slot, catalog.Part((string)kv.Value), (string)kv.Value);
            }
        }
        else
        {
            go = PlaceholderCar.Create(transform, color);
        }

        car = go.transform;
        ScaleToLength(go, carLength);
    }

    /// <summary>Schaalt een auto zodat zijn lengte (langs Z) gelijk is aan 'length' meter.</summary>
    static void ScaleToLength(GameObject go, float length)
    {
        go.transform.localScale = Vector3.one;
        go.transform.rotation = Quaternion.identity;   // tijdelijk recht, zodat Z = lengte van de auto
        var renderers = go.GetComponentsInChildren<Renderer>();
        if (renderers.Length == 0) return;
        var b = renderers[0].bounds;
        foreach (var r in renderers) b.Encapsulate(r.bounds);
        // bounds zijn in wereldruimte; omzetten naar lokale lengte
        float parentScale = go.transform.parent != null ? go.transform.parent.lossyScale.x : 1f;
        float localLen = b.size.z / Mathf.Max(parentScale, 1e-6f);
        if (localLen > 1e-6f) go.transform.localScale = Vector3.one * (length / localLen);
    }

    void ResetToGrid()
    {
        racing = false;
        speed = 0;
        input = Vector2.zero;
        // 3 waypoints achter de startlijn, in de rijrichting
        nearest = track.Wrap(-3);
        progress = -3;
        var dir = track.Direction(nearest);
        heading = Mathf.Atan2(dir.x, dir.z) * Mathf.Rad2Deg;
        if (car != null)
        {
            car.localPosition = track.Point(nearest);
            car.localRotation = Quaternion.Euler(0, heading, 0);
        }
    }

    // ---------------------------------------------------------------- race

    void StartRace(int laps)
    {
        if (car == null)
        {
            Debug.LogWarning("[Race] startRace zonder auto: eerst loadConfiguration. Placeholder wordt gebruikt.");
            SpawnCar(null, new Color(0.75f, 0.22f, 0.17f), null, null);
        }
        ResetToGrid();
        lapsTotal = Mathf.Max(1, laps);
        lapsDone = 0;
        raceTime = 0;
        lapStart = 0;
        bestLap = float.MaxValue;
        racing = true;
        Debug.Log($"[Race] start: {lapsTotal} rondes");
    }

    void Update()
    {
        EditorShortcuts();
        if (!racing || car == null) return;
        if (trackReporter != null && !trackReporter.IsTracked) return;   // pauze als de poster uit beeld is

        float dt = Time.deltaTime;
        raceTime += dt;

        // rijgedrag uit de stats
        float vMax = Mathf.Lerp(maxSpeed.x, maxSpeed.y, statSpeed / 100f);
        float acc = Mathf.Lerp(acceleration.x, acceleration.y, statAcc / 100f);
        float turn = Mathf.Lerp(turnRate.x, turnRate.y, statGrip / 100f);
        float off = Mathf.Lerp(offTrackFactor.x, offTrackFactor.y, statGrip / 100f);

        nearest = track.Nearest(car.localPosition, nearest);
        bool onTrack = track.DistanceToCenter(car.localPosition, nearest) <= track.HalfWidth;
        float limit = onTrack ? vMax : vMax * off;

        // gas / rem
        float throttle = Mathf.Clamp(input.y, -1f, 1f);
        if (throttle >= 0) speed += throttle * acc * dt;
        else speed += throttle * acc * 1.8f * dt;                      // remmen gaat sneller
        speed -= speed * drag * dt * (throttle == 0 ? 1.5f : 0.3f);
        speed = Mathf.Clamp(speed, -vMax * 0.3f, limit);
        if (!onTrack && speed > limit) speed = Mathf.MoveTowards(speed, limit, acc * 3 * dt);

        // sturen: draaicirkel hangt af van de snelheid
        float steerFactor = Mathf.Clamp01(Mathf.Abs(speed) / (vMax * 0.35f)) * Mathf.Sign(speed);
        heading += Mathf.Clamp(input.x, -1f, 1f) * turn * steerFactor * dt;

        var fwd = Quaternion.Euler(0, heading, 0) * Vector3.forward;
        car.localPosition += fwd * speed * dt;
        car.localRotation = Quaternion.Euler(0, heading, 0);

        UpdateProgress();
    }

    int lastNearest = int.MinValue;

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
                FlutterBridge.Send(Msg.RaceFinished, new
                {
                    totalMs = Mathf.RoundToInt(raceTime * 1000),
                    bestLapMs = Mathf.RoundToInt(bestLap * 1000),
                });
            }
        }
    }

    void LateUpdate()
    {
        // na een reset de voortgangsteller opnieuw ijken
        if (!racing) lastNearest = int.MinValue;
    }

    // ---------------------------------------------------------------- editor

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
            Debug.Log($"[Race] Editor: placeholder-auto op '{track.TrackId}'. Spatie = start, pijltjes/WASD = rijden.");
        }
        if (!IsActive) return;
        if (Input.GetKeyDown(KeyCode.Space) && !racing) StartRace(3);
        float kx = Input.GetAxisRaw("Horizontal"), ky = Input.GetAxisRaw("Vertical");
        if (kx != 0 || ky != 0)
        {
            input = new Vector2(kx, ky);
            usingKeyboard = true;
        }
        else if (usingKeyboard)
        {
            input = Vector2.zero;   // toetsen losgelaten
            usingKeyboard = false;
        }
#endif
    }

#if UNITY_EDITOR
    bool usingKeyboard;
#endif
}
