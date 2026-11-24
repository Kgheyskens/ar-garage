using System.Collections;
using System.Collections.Generic;
using Newtonsoft.Json.Linq;
using UnityEngine;

/// <summary>
/// De live-race: je "duikt" vanaf de poster in het circuit op ware grootte en racet met je build.
///
/// Zet dit op één leeg GameObject "RaceWorld" in de Race-scène en vul de materialen in
/// (een URP Lit- en een URP Unlit-materiaal; daar worden alle circuitmaterialen van afgeleid).
///
/// Berichten van Flutter:
/// - setCameraMode {mode: "live"}  → circuit bouwen, camera-intro boven de startgrid → liveReady {points}
/// - setCameraMode {mode: "ar"}    → terug naar de poster (race stopt)
/// - startRace {laps}              → auto op de grid, startlichten → raceCountdown {lights, go}
/// - steer {x, y}                  → x = sturen -1..1, y = gas 1 / rem -1
/// Berichten naar Flutter: liveReady, raceCountdown, raceTelemetry {kmh, u, v}, lapCompleted, raceFinished.
///
/// Editor zonder Flutter: toon een poster aan de webcam, druk L (live + start), pijltjes/WASD = rijden, Esc = terug.
/// </summary>
[DefaultExecutionOrder(-50)]
public class RaceWorld : MonoBehaviour
{
    public static RaceWorld Instance { get; private set; }

    [Header("Materialen (verplicht: zorgen dat de shaders in de build zitten)")]
    public Material litMaterial;     // URP/Lit
    public Material unlitMaterial;   // URP/Unlit

    [Header("Auto")]
    public AssetCatalog catalog;
    [Tooltip("Lengte van de auto in het live-circuit, in meter")]
    public float carLength = 4.5f;

    [Header("Circuit")]
    [Tooltip("Lengte van één ronde in meter (ingekort t.o.v. het echte circuit, ~45 s per ronde)")]
    public float lapLength = 2000f;
    public float roadWidth = 11f;
    [Tooltip("Maximale afstand van de wegrand tot de vangrail")]
    public float runoff = 20f;
    [Tooltip("Haarspeldbochten worden verzacht tot minstens deze straal")]
    public float minCornerRadius = 9f;
    [Tooltip("Het live-circuit staat ver onder de AR-wereld, zodat ze elkaar nooit zien")]
    public Vector3 worldOffset = new(0, -3000, 0);

    [Header("Rijgedrag (bij stats 0 → 100), in m/s")]
    public Vector2 topSpeed = new(52f, 75f);
    public Vector2 acceleration = new(8f, 13f);
    public Vector2 steerRate = new(58f, 80f);           // graden/s
    public float brakeDecel = 26f;
    public float rollingDrag = 0.05f;
    public float steerSmoothing = 9f;
    public float grassLimit = 0.42f;                     // × topsnelheid
    public float gravelLimit = 0.24f;

    [Header("Sfeer")]
    public Color skyColor = new(0.56f, 0.73f, 0.92f);
    public Color fogColor = new(0.72f, 0.8f, 0.88f);

    // --- toestand
    enum Phase { Off, Intro, Grid, Countdown, Racing, Finished }
    Phase phase = Phase.Off;

    readonly Dictionary<string, LiveTrack> built = new();
    LiveTrack live;
    Transform root, car;
    WheelSpinner wheels;
    ChaseCamera chaseCam;
    Camera arCamera;
    RaceController poster;

    float statGrip = 50, statSpeed = 50, statAcc = 50;
    float speed, heading, steer;
    Vector2 input;
    int nearest, progress, lastNearest;
    int lapsTotal = 3, lapsDone;
    float raceTime, lapStart, bestLap;
    float telemetryTimer;
    Coroutine countdown;

    // geluid en ghost
    RaceAudio sound;
    readonly GhostCar ghost = new();
    int[] ghostData;
    JObject ghostCar;

    RaceQuality quality;
    RaceQuality Quality => quality != null ? quality : quality = gameObject.AddComponent<RaceQuality>();

    // ---- PvP: tegenstanders (zie OpponentCar) en het doorsturen van je eigen posities
    readonly Dictionary<string, OpponentCar> opponents = new();
    readonly Dictionary<string, JObject> opponentConfigs = new();
    bool pvp;
    int mySlot;          // startplaats: 0 = pole, 1 = ernaast/erachter (PvP: host 0, gast 1)
    float pvpTimer;
    int pvpSent;
    int? ghostLapLength;
    Color ghostTint = new(0.45f, 0.8f, 1f);
    float lastSlip;
    float lastCrashHaptic, lastRumbleHaptic;   // trillen in Flutter (raceHaptic)
    float ghostClock;   // tijd sinds GO, loopt na de finish verder zodat de ghost ook uitrijdt

    // ---- bots: computer-tegenstanders in een gewone race (zie BotCar)
    readonly List<BotCar> bots = new();
    int botCount;
    float botSkill = 0.92f;
    string[] botNames = { "Max", "Lotte", "Senna", "Noor", "Jules", "Mila", "Finn" };
    static readonly string[] BotColors = { "#1E88E5", "#43A047", "#FDD835", "#8E24AA", "#FB8C00", "#00ACC1", "#F4511E", "#ECEFF1" };
    static readonly string[] BotFinishes = { "metallic", "gloss", "pearl", "metallic", "gloss" };
    bool BotsActive => botCount > 0 && !pvp;
    int PlayerSlot => BotsActive ? Mathf.Min(3, botCount) : mySlot;   // met bots start je 4e (of achteraan)

    // sfeer van de AR-modus, om terug te zetten
    bool savedFog;
    Color savedAmbient;

    void Awake()
    {
        Instance = this;
        root = new GameObject("LiveWorld").transform;
        root.position = worldOffset;
    }

    void OnEnable() => FlutterBridge.MessageReceived += Handle;
    void OnDisable() => FlutterBridge.MessageReceived -= Handle;
    void OnDestroy() { if (Instance == this) Instance = null; }

    void Handle(string type, JObject p)
    {
        switch (type)
        {
            case Msg.SetCameraMode:
                if ((string)p["mode"] == "live")
                {
                    Enter();
                    Quality.LevelChanged -= ApplyQuality;
                    Quality.LevelChanged += ApplyQuality;
                    Quality.Begin((string)p["quality"]);
                }
                else
                {
                    Exit();
                    if (quality != null) quality.End();
                }
                break;
            case Msg.StartRace:
                StartRace(p["laps"]?.Value<int>() ?? 3);
                break;
            case Msg.Steer:
                input = new Vector2(p["x"]?.Value<float>() ?? 0, p["y"]?.Value<float>() ?? 0);
                break;
            case Msg.LoadOpponent:
                pvp = true;
                mySlot = p["mySlot"]?.Value<int>() ?? mySlot;
                opponentConfigs[(string)p["uid"]] = p;
                if (phase != Phase.Off) SpawnOpponent(p);
                break;
            case Msg.OpponentSamples:
                if (opponents.TryGetValue((string)p["uid"] ?? "", out var opp))
                    opp.Add((p["samples"] as JArray)?.ToObject<int[]>());
                break;
            case Msg.ClearOpponents:
                pvp = false;
                mySlot = 0;
                opponentConfigs.Clear();
                ClearOpponents();
                break;
            case Msg.LoadBots:
                botCount = pvp ? 0 : Mathf.Clamp(p["count"]?.Value<int>() ?? 0, 0, 7);
                botSkill = Mathf.Clamp(p["skill"]?.Value<float>() ?? 0.92f, 0.6f, 1.1f);
                if (p["names"] is JArray names && names.Count > 0) botNames = names.ToObject<string[]>();
                if (phase != Phase.Off) { SpawnBots(); ResetToGrid(PlayerSlot); }
                break;
            case Msg.LoadGhost:
                ghostData = (p["samples"] as JArray)?.ToObject<int[]>();
                // opgenomen op een circuit met een andere lengte? Dan klopt het pad niet meer
                ghostLapLength = p["lapLength"]?.Value<int>();
                if (ColorUtility.TryParseHtmlString((string)p["colorHex"] ?? "", out var gc)) ghostTint = gc;
                ghostCar = p["car"] as JObject;   // de auto waarmee de ghost-tijd gereden is
                if (phase != Phase.Off) LoadGhost();
                break;
        }
    }

    // ------------------------------------------------------------------ materialen

    public Material Lit(string name, Texture2D tex, Color color, float smoothness, float metallic = 0f)
    {
        var m = litMaterial != null ? new Material(litMaterial) : new Material(Shader.Find("Universal Render Pipeline/Lit"));
        m.name = name;
        if (m.HasProperty("_BaseMap")) m.SetTexture("_BaseMap", tex);
        m.mainTexture = tex;
        if (m.HasProperty("_BaseColor")) m.SetColor("_BaseColor", color);
        m.color = color;
        if (m.HasProperty("_Smoothness")) m.SetFloat("_Smoothness", smoothness);
        if (m.HasProperty("_Metallic")) m.SetFloat("_Metallic", metallic);
        return m;
    }

    public Material Unlit(string name, Color color)
    {
        var m = unlitMaterial != null ? new Material(unlitMaterial) : new Material(Shader.Find("Universal Render Pipeline/Unlit"));
        m.name = name;
        if (m.HasProperty("_BaseMap")) m.SetTexture("_BaseMap", null);
        if (m.HasProperty("_BaseColor")) m.SetColor("_BaseColor", color);
        m.color = color;
        return m;
    }

    /// <summary>Gewoon gekleurd URP Lit-materiaal (ook gebruikt door de mini-vangrails op de poster).</summary>
    public static Material SolidLit(Color color)
    {
        if (Instance != null) return Instance.Lit("Solid", null, color, 0.3f);
        var m = new Material(Shader.Find("Universal Render Pipeline/Lit")) { color = color };
        if (m.HasProperty("_BaseColor")) m.SetColor("_BaseColor", color);
        return m;
    }

    // ------------------------------------------------------------------ live in / uit

    void Enter()
    {
        if (phase != Phase.Off) return;   // al live
        poster = RaceController.Active;
        if (poster == null || poster.Track == null)
        {
            Debug.LogWarning("[RaceWorld] geen actief circuit (eerst loadConfiguration)");
            return;
        }
        // extra circuit gekozen in de app (layoutId)? Anders het circuit van de gescande poster
        var layout = !string.IsNullOrEmpty(poster.Config.layoutId) ? TrackLayout.FromResources(poster.Config.layoutId, this) : null;
        layout ??= TrackLayout.FromPoster(poster.Track, this);
        var id = layout.Id;
        foreach (var kv in built) kv.Value.gameObject.SetActive(kv.Key == id);
        if (!built.TryGetValue(id, out live))
        {
            float t0 = Time.realtimeSinceStartup;
            live = LiveTrack.Build(root, layout, this);
            built[id] = live;
            Debug.Log($"[RaceWorld] circuit '{id}' gebouwd in {(Time.realtimeSinceStartup - t0) * 1000:0} ms, {live.Path.Count} punten, {live.Path.Length:0} m");
        }
        // kerst/halloween/pasen-versiering (wordt per circuit en thema maar één keer gebouwd)
        SeasonDecor.ApplyTrack(live, this, Season.Current);

        SpawnCar();
        SpawnBots();
        ResetToGrid(PlayerSlot);

        // AR-camera uit, eigen camera aan
        if (arCamera == null)
        {
            var vb = FindFirstObjectByType<Vuforia.VuforiaBehaviour>();
            arCamera = vb != null ? vb.GetComponent<Camera>() : Camera.main;
        }
        if (arCamera != null) arCamera.enabled = false;
        EnsureCamera();
        chaseCam.gameObject.SetActive(true);
        chaseCam.target = car;
        chaseCam.StartIntro(2.4f);
        LoadGhost();
        foreach (var cfg in opponentConfigs.Values) SpawnOpponent(cfg);
        if (sound != null) sound.engineOn = true;

        savedFog = RenderSettings.fog;
        savedAmbient = RenderSettings.ambientLight;
        RenderSettings.fog = true;
        RenderSettings.fogMode = FogMode.Linear;
        RenderSettings.fogColor = fogColor;
        RenderSettings.fogStartDistance = 350f;
        RenderSettings.fogEndDistance = 1500f;
        // seizoen: andere lucht, mist en zon + sneeuw/bloesem/vonkjes rond de camera
        SeasonDecor.Atmosphere(Season.Current, chaseCam.GetComponent<Camera>(), skyColor, fogColor);
        SeasonDecor.CameraFx(Season.Current, chaseCam.transform, this);
        baseFogStart = RenderSettings.fogStartDistance;
        baseFogEnd = RenderSettings.fogEndDistance;
        if (quality != null) ApplyQuality(quality.Level);

        // liggend racen (Flutter vraagt hetzelfde aan; zo zijn ze het altijd eens)
        Screen.autorotateToPortrait = false;
        Screen.autorotateToPortraitUpsideDown = false;
        Screen.autorotateToLandscapeLeft = true;
        Screen.autorotateToLandscapeRight = true;
        Screen.orientation = ScreenOrientation.AutoRotation;

        phase = Phase.Intro;
        StartCoroutine(IntroDone(2.4f));

        // het parcours van de poster (genormaliseerd) voor de minimap in Flutter
        var pts = new List<float[]>();
        foreach (var uv in layout.UV) pts.Add(new[] { Round(uv.x), Round(uv.y) });
        FlutterBridge.Send(Msg.LiveReady, new { trackId = id, points = pts });
    }

    static float Round(float f) => Mathf.Round(f * 10000f) / 10000f;

    IEnumerator IntroDone(float t)
    {
        yield return new WaitForSeconds(t);
        if (phase == Phase.Intro) phase = Phase.Grid;
    }

    void Exit()
    {
        if (phase == Phase.Off) return;
        if (countdown != null) StopCoroutine(countdown);
        phase = Phase.Off;
        input = Vector2.zero;
        if (live != null) live.gameObject.SetActive(false);
        if (car != null) Destroy(car.gameObject);
        car = null;
        ghost.Clear();
        ClearOpponents();
        ClearBots();
        if (sound != null) sound.engineOn = false;
        if (chaseCam != null) chaseCam.gameObject.SetActive(false);
        if (arCamera != null) arCamera.enabled = true;
        RenderSettings.fog = savedFog;
        RenderSettings.ambientLight = savedAmbient;
        SeasonDecor.RestoreAtmosphere();
        Screen.orientation = ScreenOrientation.Portrait;
    }

    void EnsureCamera()
    {
        if (chaseCam != null) return;
        var go = new GameObject("LiveCamera");
        var cam = go.AddComponent<Camera>();
        cam.depth = 50;
        cam.nearClipPlane = 0.2f;
        cam.farClipPlane = 1800f;
        cam.fieldOfView = 58f;
        cam.clearFlags = CameraClearFlags.SolidColor;
        cam.backgroundColor = skyColor;
        chaseCam = go.AddComponent<ChaseCamera>();
        chaseCam.carLength = carLength;
        sound = go.AddComponent<RaceAudio>();
        go.SetActive(false);
    }

    // ------------------------------------------------------------------ auto

    void SpawnCar()
    {
        if (car != null) Destroy(car.gameObject);
        var cfg = poster.Config;
        statGrip = cfg.grip; statSpeed = cfg.topSpeed; statAcc = cfg.acceleration;

        var prefab = catalog != null ? catalog.Car(cfg.carKey) : null;
        GameObject go;
        if (prefab != null)
        {
            go = Instantiate(prefab, live.transform, false);
            var rig = go.GetComponent<CarRig>();
            if (rig != null)
            {
                rig.LoadConfig(cfg.colorHex, cfg.finish, cfg.parts, cfg.partColors, catalog);
            }
        }
        else
        {
            ColorUtility.TryParseHtmlString(string.IsNullOrEmpty(cfg.colorHex) ? "#C0392B" : cfg.colorHex, out var c);
            go = PlaceholderCar.Create(live.transform, c);
        }
        go.transform.localPosition = Vector3.zero;
        go.transform.localRotation = Quaternion.identity;
        RaceController.ScaleToLength(go, carLength);
        SeasonDecor.DecorateCar(go, (n, c, sm, glow) => glow ? Unlit(n, c) : Lit(n, null, c, sm));
        car = go.transform;
        wheels = WheelSpinner.Attach(go);
    }

    void ResetToGrid(int slot)
    {
        speed = 0; steer = 0; input = Vector2.zero;
        live.GridSlot(slot, out var pos, out var dir, out int idx);
        heading = Mathf.Atan2(dir.x, dir.z) * Mathf.Rad2Deg;
        car.localPosition = pos;
        car.localRotation = Quaternion.Euler(0, heading, 0);
        nearest = idx;
        lastNearest = idx;
        // afstand (in punten) tot de startlijn telt negatief, zodat ronde 1 start bij het passeren van de lijn
        progress = idx > live.Path.Count / 2 ? idx - live.Path.Count : idx;
        live.SetLights(0);
    }

    void SpawnOpponent(JObject cfg)
    {
        var uid = (string)cfg["uid"];
        if (string.IsNullOrEmpty(uid) || live == null) return;
        if (opponents.TryGetValue(uid, out var old)) old.Destroy();
        var prefab = catalog != null ? catalog.Car((string)cfg["carAssetKey"]) : null;
        var go = prefab != null ? Instantiate(prefab, live.transform, false)
                                : PlaceholderCar.Create(live.transform, new Color(1f, 0.6f, 0.1f));
        go.name = $"Opponent_{(string)cfg["name"]}";
        RaceController.ScaleToLength(go, carLength);
        foreach (var c in go.GetComponentsInChildren<Collider>()) Destroy(c);
        var rig = go.GetComponent<CarRig>();
        // de build van de tegenstander: kleur, onderdelen, onderdeelkleuren
        if (rig != null) rig.LoadConfig((string)cfg["colorHex"], (string)cfg["colorFinish"], cfg["parts"] as JObject, cfg["partColors"] as JObject, catalog);
        opponents[uid] = new OpponentCar(uid, (string)cfg["name"], go.transform);
    }

    void ClearOpponents()
    {
        foreach (var o in opponents.Values) o.Destroy();
        opponents.Clear();
    }

    void LoadGhost()
    {
        ghost.Clear();
        if (ghostData == null || ghostData.Length < 8 || live == null) return;
        // opgenomen op een circuit met een andere lengte? Dan klopt het pad niet meer
        if (ghostLapLength.HasValue && ghostLapLength.Value != Mathf.RoundToInt(live.Layout.LapLength)) return;
        // de auto van wie de tijd reed (oude ghosts zonder auto: je eigen auto)
        var key = (string)ghostCar?["carAssetKey"];
        if (string.IsNullOrEmpty(key)) key = poster.Config.carKey;
        var prefab = catalog != null ? catalog.Car(key) : null;
        ghost.Load(ghostData, prefab, live.transform, carLength, ghostTint, ghostCar?["parts"] as JObject, catalog);
    }

    // ------------------------------------------------------------------ race

    void StartRace(int laps)
    {
        if (phase == Phase.Off) Enter();
        if (phase == Phase.Off || live == null) return;
        if (countdown != null) StopCoroutine(countdown);
        lapsTotal = Mathf.Max(1, laps);
        bool fromFinish = phase == Phase.Finished || phase == Phase.Racing;
        ResetToGrid(PlayerSlot);
        BotsToGrid();
        if (fromFinish && chaseCam != null) chaseCam.SnapToTarget();
        foreach (var o in opponents.Values) o.Reset();   // nieuwe race: oude posities weg
        countdown = StartCoroutine(Countdown());
    }

    IEnumerator Countdown()
    {
        while (phase == Phase.Intro) yield return null;
        phase = Phase.Countdown;
        yield return new WaitForSeconds(0.6f);
        for (int k = 1; k <= 5; k++)
        {
            live.SetLights(k);
            if (sound != null) sound.Beep(false);
            FlutterBridge.Send(Msg.RaceCountdown, new { lights = k, go = false });
            yield return new WaitForSeconds(0.8f);
        }
        // PvP: vaste wachttijd, anders gaan de lichten op beide gsm's op een ander moment uit
        yield return new WaitForSeconds(pvp ? 0.7f : Random.Range(0.3f, 1.2f));
        live.SetLights(0);
        if (sound != null) sound.Beep(true);
        ghost.StartRecording();
        pvpSent = 0;
        pvpTimer = 0;
        FlutterBridge.Send(Msg.RaceCountdown, new { lights = 0, go = true });
        lapsDone = 0;
        raceTime = 0;
        lapStart = 0;
        bestLap = float.MaxValue;
        phase = Phase.Racing;
        countdown = null;
    }

    void Update()
    {
        EditorKeys();
        // live.Path is null na een script-hercompilatie tijdens Play mode: dan niets doen
        if (car == null || live == null || live.Path == null) return;
        float dt = Time.deltaTime;
        if (phase == Phase.Racing)
        {
            raceTime += dt;
            Drive(dt, input);
            // ghost = de hele race (alle rondes), niet één ronde
            ghostClock = raceTime;
            ghost.Record(raceTime, car.localPosition, heading);
            StepBots(dt);
            UpdateProgress();
            ghost.Play(ghostClock);
            SendPvp(dt);
            foreach (var o in opponents.Values) o.Play(ghostClock);
        }
        else if (phase == Phase.Countdown || phase == Phase.Grid || phase == Phase.Intro)
        {
            ghost.Play(0);
            foreach (var o in opponents.Values) o.Play(0);
        }
        else if (phase == Phase.Finished)
        {
            // uitrollen na de finish: rustig afremmen tot stilstand, rechtdoor, nooit achteruit
            speed = Mathf.MoveTowards(speed, 0f, 9f * dt);
            Drive(dt, Vector2.zero);
            ghostClock += dt;
            raceClockAfter += dt;
            StepBots(dt);   // de bots rijden hun race uit
            ghost.Play(ghostClock);
            SendPvp(dt);
            foreach (var o in opponents.Values) o.Play(ghostClock);
        }

        wheels?.Spin(speed, dt);
        if (sound != null)
        {
            float vMaxNow = Mathf.LerpUnclamped(topSpeed.x, topSpeed.y, statSpeed / 100f);
            sound.speed01 = Mathf.Abs(speed) / vMaxNow;
            // op de grid mag je al optoeren
            sound.throttle = phase == Phase.Racing || phase == Phase.Countdown ? Mathf.Max(0, input.y) : 0f;
            sound.slip = lastSlip;
        }
        if (dt > 0) fpsSmooth = Mathf.Lerp(fpsSmooth, 1f / dt, 0.05f);
        if (chaseCam != null) chaseCam.speed01 = Mathf.Clamp01(speed / Mathf.LerpUnclamped(topSpeed.x, topSpeed.y, statSpeed / 100f));

        telemetryTimer -= dt;
        if (telemetryTimer <= 0 && (phase == Phase.Racing || phase == Phase.Finished))
        {
            telemetryTimer = 0.1f;
            var lp = car.localPosition;
            FlutterBridge.Send(Msg.RaceTelemetry, new
            {
                kmh = Mathf.RoundToInt(Mathf.Abs(speed) * 3.6f),
                u = Round(lp.x / live.Scale),
                v = Round(lp.z / live.Scale),
                gu = ghost.PosterPos(live.Scale)?.x,
                gv = ghost.PosterPos(live.Scale)?.y,
                // PvP en bots: tegenstanders op de minimap [uid, u, v]
                opp = OpponentDots(),
                // positie in de race (met bots): P pos / of
                pos = BotsActive ? Position() : (int?)null,
                of = BotsActive ? bots.Count + 1 : (int?)null,
                fps = Mathf.RoundToInt(fpsSmooth),   // om te meten op de gsm (zichtbaar in een debug-build)
            });
        }
    }

    List<object[]> OpponentDots()
    {
        if (opponents.Count == 0 && bots.Count == 0) return null;
        var l = new List<object[]>();
        for (int k = 0; k < bots.Count; k++)
        {
            var lp = bots[k].Car.localPosition;
            l.Add(new object[] { $"bot{k}", Round(lp.x / live.Scale), Round(lp.z / live.Scale) });
        }
        foreach (var o in opponents.Values)
        {
            var pp = o.PosterPos(live.Scale);
            if (pp.HasValue) l.Add(new object[] { o.Uid, Round(pp.Value.x), Round(pp.Value.y) });
        }
        return l;
    }

    /// <summary>PvP: elke 0,25 s de nieuwe samples + je voortgang naar Flutter (die zet ze in Firestore).</summary>
    void SendPvp(float dt)
    {
        if (!pvp) return;
        pvpTimer -= dt;
        if (pvpTimer > 0) return;
        pvpTimer = 0.25f;
        int count = ghost.RecordedSamples;
        if (count <= pvpSent && phase != Phase.Finished) return;
        var samples = ghost.Slice(Mathf.Min(pvpSent, count));
        pvpSent = count;
        FlutterBridge.Send(Msg.PvpSamples, new
        {
            samples,
            progress = Round(progress / (float)live.Path.Count),   // 1,5 = halfweg ronde 2
            lap = lapsDone,
        });
    }

    void Drive(float dt, Vector2 inp)
    {
        var path = live.Path;
        float vMax = Mathf.LerpUnclamped(topSpeed.x, topSpeed.y, statSpeed / 100f);
        float acc = Mathf.LerpUnclamped(acceleration.x, acceleration.y, statAcc / 100f);
        float maxSteer = Mathf.LerpUnclamped(steerRate.x, steerRate.y, statGrip / 100f);
        float gripBonus = Mathf.LerpUnclamped(0.9f, 1.1f, statGrip / 100f);

        nearest = path.Nearest(car.localPosition, nearest);
        path.ClosestOnCenter(car.localPosition, nearest, out float dist, out int side);
        var surface = live.SurfaceAt(nearest, dist, side);
        float limit = surface switch
        {
            Surface.Grass => vMax * grassLimit * gripBonus,
            Surface.Gravel => vMax * gravelLimit * gripBonus,
            _ => vMax,
        };

        float throttle = Mathf.Clamp(inp.y, -1f, 1f);
        if (throttle > 0.01f)
            speed += throttle * acc * Mathf.Clamp01(1f - speed / limit) * dt;
        else if (throttle < -0.01f)
            speed += throttle * (speed > 0.5f ? brakeDecel : acc * 0.5f) * dt;   // remmen, daarna achteruit
        speed -= speed * rollingDrag * dt;
        if (speed > limit) speed = Mathf.MoveTowards(speed, limit, (surface == Surface.Gravel ? 22f : 12f) * dt);
        if (sound != null)
            sound.rumble = surface == Surface.Road ? 0f : (surface == Surface.Kerb ? 0.6f : 0.9f) * Mathf.Clamp01(Mathf.Abs(speed) / 15f);
        speed = Mathf.Max(speed, -9f);
        // kerbs/grind/gras: zacht trillen zolang je erover rijdt
        if (surface != Surface.Road && Mathf.Abs(speed) > 8f && Time.time - lastRumbleHaptic > 0.15f)
        {
            lastRumbleHaptic = Time.time;
            FlutterBridge.Send(Msg.RaceHaptic, new { kind = surface == Surface.Kerb ? "kerb" : "offroad", strength = Round(Mathf.Clamp01(Mathf.Abs(speed) / vMax)) });
        }

        steer = Mathf.Lerp(steer, Mathf.Clamp(inp.x, -1f, 1f), 1f - Mathf.Exp(-steerSmoothing * dt));
        float v = Mathf.Abs(speed) / vMax;
        float steerCurve = Mathf.Clamp01(Mathf.Abs(speed) / (vMax * 0.12f)) * Mathf.Lerp(1f, 0.42f, v);
        heading += steer * maxSteer * steerCurve * Mathf.Sign(speed) * dt;
        // bandengepiep: hard sturen bij hoge snelheid, of hard remmen
        lastSlip = Mathf.Clamp01(Mathf.Abs(steer) * Mathf.Clamp01((v - 0.35f) * 2.2f) + (throttle < -0.5f && v > 0.3f ? 0.5f : 0f));

        var fwd = Quaternion.Euler(0, heading, 0) * Vector3.forward;
        var pos = car.localPosition + fwd * speed * dt;

        // vangrail: niet verder dan de vangrail (min. halve autobreedte); botsen kost snelheid
        var c2 = path.ClosestOnCenter(pos, nearest, out float d2, out int side2);
        float wall = live.BarrierDistance(nearest, side2) - 1.0f;
        if (d2 > wall)
        {
            var outward = (pos - c2); outward.y = 0; outward.Normalize();
            pos = c2 + outward * wall;
            var along = path.Direction(nearest) * Mathf.Sign(Vector3.Dot(fwd, path.Direction(nearest)));
            var newFwd = Vector3.Slerp(fwd, along, 0.4f);
            heading = Mathf.Atan2(newFwd.x, newFwd.z) * Mathf.Rad2Deg;
            if (sound != null && Mathf.Abs(speed) > 6f) sound.Thud(Mathf.Abs(speed) / vMax);
            // trillen in Flutter (max. ~3 keer per seconde)
            if (Mathf.Abs(speed) > 6f && Time.time - lastCrashHaptic > 0.3f)
            {
                lastCrashHaptic = Time.time;
                FlutterBridge.Send(Msg.RaceHaptic, new { kind = "crash", strength = Round(Mathf.Clamp01(Mathf.Abs(speed) / vMax)) });
            }
            speed *= 0.6f;
        }
        pos.y = 0;

        car.localPosition = pos;
        // overhellen in de bocht, duiken bij het remmen, trillen op kerbs/grind
        float roll = -steer * Mathf.Clamp01(v) * 3.5f;
        float pitch = throttle < -0.01f && speed > 1f ? 1.2f : (throttle > 0.01f ? -0.6f : 0f);
        float shake = surface == Surface.Kerb || surface == Surface.Gravel ? Mathf.Sin(Time.time * 60f) * 0.6f * Mathf.Clamp01(v * 3f) : 0f;
        car.localRotation = Quaternion.Euler(pitch + shake, heading, roll);
    }

    void UpdateProgress()
    {
        int n = live.Path.Count;
        int delta = nearest - lastNearest;
        if (delta > n / 2) delta -= n;
        if (delta < -n / 2) delta += n;
        progress += delta;
        lastNearest = nearest;

        if (progress >= (lapsDone + 1) * n)
        {
            lapsDone++;
            float lap = raceTime - lapStart;
            lapStart = raceTime;
            int ms = Mathf.RoundToInt(lap * 1000);
            bestLap = Mathf.Min(bestLap, lap);
            Debug.Log($"[Race] ronde {lapsDone}: {ms} ms");
            FlutterBridge.Send(Msg.LapCompleted, new { lap = lapsDone, ms });
            if (lapsDone >= lapsTotal)
            {
                phase = Phase.Finished;
                input = Vector2.zero;
                Debug.Log($"[Race] finish: totaal {raceTime:0.00} s, beste ronde {bestLap:0.00} s (het resultaatscherm staat in de Flutter-app)");
                FlutterBridge.Send(Msg.RaceFinished, new
                {
                    totalMs = Mathf.RoundToInt(raceTime * 1000),
                    bestLapMs = Mathf.RoundToInt(bestLap * 1000),
                    // met bots: einduitslag (wie nog onderweg is krijgt een geschatte tijd)
                    standings = BotsActive ? Standings() : null,
                });
                raceClockAfter = raceTime;
                // de volledige race als ghost; Flutter bewaart ze als ze sneller is dan je vorige
                FlutterBridge.Send(Msg.GhostRecorded, new
                {
                    totalMs = Mathf.RoundToInt(raceTime * 1000),
                    laps = lapsTotal,
                    lapLength = Mathf.RoundToInt(live.Layout.LapLength),
                    samples = ghost.TakeRecording(),
                });
            }
        }
    }

    // ------------------------------------------------------------------ bots

    float raceClockAfter;   // racetijd die na de finish van de speler verder loopt (voor de bots)
    readonly List<(float, float, float)> others = new();   // hergebruikt (geen afval per frame)
    float baseFogStart = 350f, baseFogEnd = 1500f, fpsSmooth = 60f;

    /// <summary>Beeldkwaliteit: lager = minder ver kijken (mist ervoor), en op Zuinig geen deeltjes.
    /// Het publiek blijft altijd volledig (één draw call per rij, zie SeasonDecor.Crowd).</summary>
    void ApplyQuality(int level)
    {
        if (chaseCam == null || phase == Phase.Off) return;
        var cam = chaseCam.GetComponent<Camera>();
        float far = level == 0 ? 1800f : level == 1 ? 900f : 600f;
        if (cam != null) cam.farClipPlane = far;
        RenderSettings.fogEndDistance = Mathf.Min(baseFogEnd, far * 0.9f);
        RenderSettings.fogStartDistance = Mathf.Min(baseFogStart, RenderSettings.fogEndDistance * 0.45f);
        var fx = chaseCam.transform.Find("SeasonFx");
        if (fx != null) fx.gameObject.SetActive(level < 2);
    }

    void SpawnBots()
    {
        ClearBots();
        if (!BotsActive || live == null) return;
        var cfg = poster.Config;
        var keys = new List<string>();
        if (catalog != null) foreach (var e in catalog.cars) if (e.prefab != null) keys.Add(e.assetKey);
        for (int k = 0; k < botCount; k++)
        {
            var rnd = new System.Random(k * 7919 + (live.TrackId ?? "").Length);
            string key = keys.Count > 0 ? keys[rnd.Next(keys.Count)] : cfg.carKey;
            var prefab = catalog != null ? catalog.Car(key) : null;
            GameObject go;
            if (prefab != null)
            {
                go = Instantiate(prefab, live.transform, false);
                var rig = go.GetComponent<CarRig>();
                if (rig != null) rig.LoadConfig(BotColors[k % BotColors.Length], BotFinishes[k % BotFinishes.Length], null, null, catalog);
            }
            else
            {
                ColorUtility.TryParseHtmlString(BotColors[k % BotColors.Length], out var c);
                go = PlaceholderCar.Create(live.transform, c);
            }
            go.name = $"Bot_{k}";
            foreach (var col in go.GetComponentsInChildren<Collider>(true)) Destroy(col);
            RaceController.ScaleToLength(go, carLength);
            SeasonDecor.DecorateCar(go, (n, c, sm, glow) => glow ? Unlit(n, c) : Lit(n, null, c, sm));
            // de bots gebruiken de stats van jouw auto, met een eigen "skill" rond het gekozen niveau
            float skill = botSkill * (0.94f + 0.12f * k / Mathf.Max(1, botCount - 1));
            string name = botNames[k % botNames.Length];
            bots.Add(new BotCar(name, key, go.transform, live, this, cfg.grip, cfg.topSpeed, cfg.acceleration, skill, k + 1));
        }
        BotsToGrid();
    }

    /// <summary>Bots op de grid, rond de speler (die start op PlayerSlot).</summary>
    void BotsToGrid()
    {
        int slot = 0;
        foreach (var b in bots)
        {
            if (slot == PlayerSlot) slot++;
            // zelfde plek als LiveTrack.GridSlot: 12 m + 8 m per plaats achter de lijn, afwisselend links/rechts
            b.ResetToGrid(12f + slot * 8f, slot % 2 == 0 ? -2.4f : 2.4f);
            slot++;
        }
        raceClockAfter = 0;
    }

    void StepBots(float dt)
    {
        if (bots.Count == 0) return;
        float t = phase == Phase.Finished ? raceClockAfter : raceTime;
        var me = PlayerState();
        foreach (var b in bots)
        {
            others.Clear();
            others.Add(me);
            foreach (var o in bots) if (o != b) others.Add((o.S, o.Lane, o.Speed));
            b.Step(dt, others, lapsTotal, t);
        }
        // LOD: veraf een blokmodel (camera in de lokale ruimte van het circuit)
        if (chaseCam != null)
        {
            var camLocal = live.transform.InverseTransformPoint(chaseCam.transform.position);
            foreach (var b in bots) b.UpdateLod(camLocal);
        }
    }

    /// <summary>Voortgang van de speler in dezelfde eenheden als de bots: (afstand, strook, snelheid).</summary>
    (float s, float lane, float speed) PlayerState()
    {
        var path = live.Path;
        float s = progress * (path.Length / path.Count);
        path.ClosestOnCenter(car.localPosition, nearest, out float d, out int side);
        return (s, d * side, speed);
    }

    int Position()
    {
        float me = PlayerState().s;
        int pos = 1;
        foreach (var b in bots) if (b.S > me) pos++;
        return pos;
    }

    /// <summary>Einduitslag bij de finish van de speler: bots die al binnen zijn, dan jij, dan de rest (geschat).</summary>
    List<object> Standings()
    {
        var list = new List<(string name, string car, float t, bool you, bool est)>
        {
            ("Jij", poster.Config.carKey, raceTime, true, false),
        };
        foreach (var b in bots)
            list.Add((b.Name, b.CarKey, b.EstimatedFinish(lapsTotal, raceTime), false, !b.FinishTime.HasValue));
        list.Sort((a, b) => a.t.CompareTo(b.t));
        var result = new List<object>();
        foreach (var e in list)
            result.Add(new { name = e.name, car = e.car, ms = Mathf.RoundToInt(e.t * 1000), you = e.you, estimated = e.est });
        return result;
    }

    void ClearBots()
    {
        foreach (var b in bots) b.Destroy();
        bots.Clear();
    }

    // ------------------------------------------------------------------ editor

    void EditorKeys()
    {
#if UNITY_EDITOR
        if (Input.GetKeyDown(KeyCode.L) && RaceController.Active != null) { Enter(); StartRace(3); }
        if (Input.GetKeyDown(KeyCode.Escape)) Exit();
        if (phase != Phase.Off)
        {
            float kx = Input.GetAxisRaw("Horizontal"), ky = Input.GetAxisRaw("Vertical");
            if (kx != 0 || ky != 0) { input = new Vector2(kx, ky); editorKeys = true; }
            else if (editorKeys) { input = Vector2.zero; editorKeys = false; }
        }
#endif
    }
#if UNITY_EDITOR
    bool editorKeys;
#endif
}
