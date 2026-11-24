using System.Collections.Generic;
using UnityEngine;

/// <summary>
/// Computer-tegenstander in de live-race (geen PvP, geen ghost).
///
/// Een bot rijdt niet met physics maar volgt het pad van het circuit:
/// - Vooraf berekent hij per padpunt hoe snel hij daar mag rijden. In een bocht met straal R is dat
///   de snelheid waarbij jouw eigen auto nog rond kan (zelfde formules als RaceWorld.Drive:
///   draaisnelheid = maxSteer × (1 − 0,58 × v / vMax), dus v = maxSteer·R / (1 + 0,58·maxSteer·R / vMax)).
///   Daarna een "remmen"-pass achterwaarts, zodat hij op tijd afremt voor een bocht.
/// - Tijdens de race versnelt of remt hij naar die snelheid × zijn "skill", en schuift hij opzij
///   (een andere rijstrook) als er iemand trager voor hem rijdt.
/// - S = afgelegde weg in meter sinds de startlijn (negatief op de grid). De stand in de race is
///   gewoon: wie de grootste S heeft, staat vooraan.
/// </summary>
public class BotCar
{
    public readonly string Name, CarKey;
    public readonly Transform Car;
    readonly WheelSpinner wheels;
    readonly float[] vLimit;
    readonly float vMax, acc, brake, halfWidth;
    readonly TrackPath path;
    readonly float homeLane;
    readonly System.Random rng;

    public float S { get; private set; }
    public float Speed { get; private set; }
    public float Lane { get; private set; }
    public float? FinishTime { get; private set; }
    float laneTarget, laneHold;
    int cursor;
    float startS;

    // ---- LOD: veraf (vanaf ~60 m) een eenvoudig blokmodel in plaats van het volledige automodel.
    // Een auto van 4,5 m is op 60 m nog maar een paar pixels breed; het volledige model kost dan
    // tientallen draw calls voor niets.
    GameObject proxy;
    readonly List<Renderer> full = new();
    bool far;
    public const float LodNear = 55f, LodFar = 65f;

    public BotCar(string name, string carKey, Transform car, LiveTrack lt, RaceWorld w,
        float statGrip, float statSpeed, float statAcc, float skill, int seed)
    {
        Name = name;
        CarKey = carKey;
        Car = car;
        path = lt.Path;
        halfWidth = lt.HalfWidth;
        rng = new System.Random(seed);
        wheels = WheelSpinner.Attach(car.gameObject);
        BuildProxy(w);
        vMax = Mathf.LerpUnclamped(w.topSpeed.x, w.topSpeed.y, statSpeed / 100f) * skill;
        acc = Mathf.LerpUnclamped(w.acceleration.x, w.acceleration.y, statAcc / 100f) * Mathf.Lerp(0.9f, 1f, skill);
        brake = w.brakeDecel * 0.7f;
        float steer = Mathf.LerpUnclamped(w.steerRate.x, w.steerRate.y, statGrip / 100f) * Mathf.Deg2Rad * skill;
        homeLane = ((float)rng.NextDouble() - 0.5f) * (halfWidth - 2f);

        // snelheid per padpunt: bochtlimiet, dan achterwaarts remmen (2 keer rond voor de lus)
        int n = path.Count;
        vLimit = new float[n];
        for (int i = 0; i < n; i++)
        {
            float R = Radius(i, 4);
            float cR = steer * R;
            vLimit[i] = Mathf.Min(vMax, cR / (1f + 0.58f * cR / vMax));
        }
        for (int pass = 0; pass < 2; pass++)
            for (int i = n - 1; i >= 0; i--)
            {
                int j = (i + 1) % n;
                float ds = Vector3.Distance(path.Point(i), path.Point(j));
                vLimit[i] = Mathf.Min(vLimit[i], Mathf.Sqrt(vLimit[j] * vLimit[j] + 2f * brake * ds));
            }
    }

    void BuildProxy(RaceWorld w)
    {
        foreach (var r in Car.GetComponentsInChildren<Renderer>(true)) full.Add(r);
        if (full.Count == 0) return;
        // afmetingen in de lokale ruimte van de auto
        var b = new Bounds();
        bool any = false;
        foreach (var r in full)
        {
            if (r.name.StartsWith("Season")) continue;   // gewei/hoed niet meetellen
            var wb = r.bounds;
            for (int c = 0; c < 8; c++)
            {
                var p = wb.center + Vector3.Scale(wb.extents, new Vector3((c & 1) == 0 ? -1 : 1, (c & 2) == 0 ? -1 : 1, (c & 4) == 0 ? -1 : 1));
                var l = Car.InverseTransformPoint(p);
                if (!any) { b = new Bounds(l, Vector3.zero); any = true; } else b.Encapsulate(l);
            }
        }
        // kleur: die van de lak (eerste materiaal met een basiskleur), anders grijs
        var col = new Color(0.6f, 0.6f, 0.62f);
        var rig = Car.GetComponent<CarRig>();
        var body = rig != null ? rig.BodyRenderers() : null;
        if (body != null && body.Count > 0 && body[0].sharedMaterial != null)
        {
            var m = body[0].sharedMaterial;
            col = m.HasProperty("_BaseColor") ? m.GetColor("_BaseColor") : m.color;
        }
        float L = b.size.z, W = b.size.x, H = b.size.y;
        var mb = new MeshBuilder();
        mb.Box(new Vector3(b.center.x, b.min.y + H * 0.3f, b.center.z), new Vector3(W, H * 0.42f, L * 0.98f), Vector3.forward);
        var cabin = new MeshBuilder();
        cabin.Box(new Vector3(b.center.x, b.min.y + H * 0.7f, b.center.z - L * 0.05f), new Vector3(W * 0.82f, H * 0.4f, L * 0.5f), Vector3.forward);
        var tyres = new MeshBuilder();
        for (int sx = -1; sx <= 1; sx += 2)
            for (int sz = -1; sz <= 1; sz += 2)
                tyres.Box(new Vector3(b.center.x + sx * W * 0.42f, b.min.y + H * 0.17f, b.center.z + sz * L * 0.32f), new Vector3(W * 0.18f, H * 0.34f, L * 0.16f), Vector3.forward);
        proxy = new GameObject("Proxy");
        proxy.transform.SetParent(Car, false);
        mb.Create("Body", proxy.transform, w.Lit("ProxyBody", null, col, 0.6f));
        cabin.Create("Cabin", proxy.transform, w.Lit("ProxyCabin", null, Color.Lerp(col, new Color(0.08f, 0.1f, 0.12f), 0.65f), 0.8f));
        tyres.Create("Tyres", proxy.transform, w.Lit("ProxyTyres", null, new Color(0.06f, 0.06f, 0.07f), 0.2f));
        foreach (var r in proxy.GetComponentsInChildren<MeshRenderer>())
            r.shadowCastingMode = UnityEngine.Rendering.ShadowCastingMode.Off;
        proxy.SetActive(false);
    }

    /// <summary>Dichtbij het echte model, veraf het blokmodel (met wat speling, zodat het niet flikkert).</summary>
    public void UpdateLod(Vector3 cameraLocal)
    {
        if (proxy == null) return;
        float d = Vector3.Distance(Car.localPosition, cameraLocal);
        bool want = far ? d > LodNear : d > LodFar;
        if (want == far) return;
        far = want;
        proxy.SetActive(far);
        foreach (var r in full) if (r != null) r.enabled = !far;
    }

    /// <summary>Straal van de cirkel door de punten i-k, i, i+k (heel groot op een recht stuk).</summary>
    float Radius(int i, int k)
    {
        var a = path.Point(path.Wrap(i - k));
        var b = path.Point(i);
        var c = path.Point(path.Wrap(i + k));
        a.y = b.y = c.y = 0;
        float ab = Vector3.Distance(a, b), bc = Vector3.Distance(b, c), ca = Vector3.Distance(c, a);
        float area2 = Mathf.Abs(Vector3.Cross(b - a, c - a).y);
        return area2 < 1e-4f ? 1e5f : ab * bc * ca / (2f * area2);
    }

    /// <summary>Op de grid zetten. back = meter achter de startlijn, lane = zijdelings (+ = rechts).</summary>
    public void ResetToGrid(float back, float lane)
    {
        S = startS = -back;
        Speed = 0;
        Lane = laneTarget = lane;
        laneHold = 3f;
        FinishTime = null;
        cursor = 0;
        Place(0);
        Car.gameObject.SetActive(true);
    }

    /// <summary>Een stapje rijden. others = (S, lane, speed) van de andere auto's (ook de speler).</summary>
    public void Step(float dt, List<(float s, float lane, float speed)> others, int laps, float raceTime)
    {
        float L = path.Length;
        int i = IndexAt(S);
        float target = vLimit[path.Wrap(i + 2)];
        if (Speed < target) Speed = Mathf.Min(target, Speed + acc * Mathf.Clamp01(1f - Speed / (vMax * 1.02f)) * dt);
        else Speed = Mathf.MoveTowards(Speed, target, brake * dt);

        // verkeer: iemand trager voor je op dezelfde strook? Afremmen en opzij gaan
        laneHold -= dt;
        foreach (var o in others)
        {
            float gap = o.s - S;
            if (gap <= 0f || gap > 12f || Mathf.Abs(o.lane - Lane) > 2.4f) continue;
            if (o.speed < Speed)
            {
                Speed = Mathf.Max(o.speed + (gap - 5f) * 0.6f, Mathf.Min(Speed, o.speed));
                float side = o.lane > 0 ? -1f : 1f;
                laneTarget = Mathf.Clamp(o.lane + side * 3f, -(halfWidth - 1.4f), halfWidth - 1.4f);
                laneHold = 2.5f;
            }
        }
        if (laneHold <= 0f) laneTarget = homeLane;
        Lane = Mathf.MoveTowards(Lane, laneTarget, 2.2f * dt);

        S += Speed * dt;
        if (FinishTime == null && S >= laps * L) FinishTime = raceTime;
        Place(dt);
    }

    int IndexAt(float s)
    {
        float L = path.Length;
        float m = Mathf.Repeat(s, L);
        int n = path.Count;
        // vanaf de vorige positie vooruit zoeken (de bot rijdt altijd vooruit)
        if (m < path.arc[cursor]) cursor = 0;
        while (cursor < n - 1 && path.arc[cursor + 1] <= m) cursor++;
        return cursor;
    }

    void Place(float dt)
    {
        float L = path.Length;
        float m = Mathf.Repeat(S, L);
        int i = IndexAt(S);
        int j = path.Wrap(i + 1);
        float a0 = path.arc[i];
        float a1 = j == 0 ? L : path.arc[j];
        float f = Mathf.Clamp01((m - a0) / Mathf.Max(a1 - a0, 1e-3f));
        var p = Vector3.Lerp(path.Point(i), path.Point(j), f);
        var dir = Vector3.Slerp(path.Direction(i), path.Direction(j), f);
        var right = Vector3.Cross(Vector3.up, dir).normalized;
        p += right * Lane;
        p.y = 0;
        Car.localPosition = p;
        float heading = Mathf.Atan2(dir.x, dir.z) * Mathf.Rad2Deg;
        // een klein beetje insturen als hij van strook wisselt
        float yaw = Mathf.Clamp((laneTarget - Lane) * 4f, -8f, 8f);
        Car.localRotation = Quaternion.Euler(0, heading + yaw, 0);
        if (dt > 0) wheels?.Spin(Speed, dt);
    }

    /// <summary>Geschatte finishtijd (voor wie nog onderweg is als de speler finisht).</summary>
    public float EstimatedFinish(int laps, float raceTime)
    {
        if (FinishTime.HasValue) return FinishTime.Value;
        float driven = S - startS;
        float avg = raceTime > 1f ? Mathf.Max(driven / raceTime, 5f) : Mathf.Max(Speed, 5f);
        return raceTime + Mathf.Max(0f, laps * path.Length - S) / avg;
    }

    public void Destroy()
    {
        if (Car != null) Object.Destroy(Car.gameObject);
    }
}
