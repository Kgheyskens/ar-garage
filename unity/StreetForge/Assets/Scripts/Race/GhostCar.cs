using System.Collections.Generic;
using UnityEngine;

/// <summary>
/// Ghost-auto: neemt de volledige race op (positie + richting, 20× per seconde, vanaf GO tot de finish)
/// en speelt een eerder opgenomen race af als doorschijnende auto.
///
/// Formaat (ook in Firestore, zie CONTRACT.md): één lijst gehele getallen,
/// per sample 4 waarden [tijd ms, x dm, z dm, richting in tienden van graden],
/// in de lokale coördinaten van het live-circuit.
/// </summary>
public class GhostCar
{
    const float Interval = 0.05f;

    // ---- opnemen
    readonly List<int> recording = new();
    float nextSample;

    public void StartRecording()
    {
        recording.Clear();
        nextSample = 0;
    }

    public void Record(float time, Vector3 localPos, float heading)
    {
        if (time < nextSample) return;
        nextSample = time + Interval;
        recording.Add(Mathf.RoundToInt(time * 1000));
        recording.Add(Mathf.RoundToInt(localPos.x * 10));
        recording.Add(Mathf.RoundToInt(localPos.z * 10));
        recording.Add(Mathf.RoundToInt(Mathf.Repeat(heading, 360f) * 10));
    }

    public int[] TakeRecording() => recording.ToArray();

    /// <summary>Aantal opgenomen samples tot nu toe (PvP: wat er nog niet verstuurd is).</summary>
    public int RecordedSamples => recording.Count / 4;

    /// <summary>Samples vanaf index 'from' (PvP: elke 0,25 s de nieuwe naar de tegenstander).</summary>
    public int[] Slice(int from) => recording.GetRange(from * 4, recording.Count - from * 4).ToArray();

    // ---- afspelen
    int[] samples;
    Transform car;
    int cursor;
    public bool HasGhost => samples != null && samples.Length >= 8 && car != null;
    public Transform Car => car;

    /// <summary>Maakt de doorschijnende auto en laadt de opname.</summary>
    public void Load(int[] data, GameObject prefab, Transform parent, float length, Color tint,
                     Newtonsoft.Json.Linq.JObject parts = null, AssetCatalog catalog = null)
    {
        Clear();
        if (data == null || data.Length < 8) return;
        samples = data;
        GameObject go = prefab != null ? Object.Instantiate(prefab, parent, false) : PlaceholderCar.Create(parent, tint);
        go.name = "Ghost";
        RaceController.ScaleToLength(go, length);   // zelfde volgorde als je eigen auto: eerst schalen
        // dan de onderdelen van die build erop (spoiler, velgen, ...), daarna alles doorschijnend
        var carRig = go.GetComponent<CarRig>();
        if (carRig != null && parts != null && catalog != null) carRig.LoadConfig(null, null, parts, null, catalog);
        foreach (var c in go.GetComponentsInChildren<Collider>()) Object.Destroy(c);
        foreach (var rig in go.GetComponentsInChildren<CarRig>()) Object.Destroy(rig);
        var mat = GhostMaterial(tint);
        foreach (var r in go.GetComponentsInChildren<Renderer>())
        {
            var mats = new Material[r.sharedMaterials.Length];
            for (int i = 0; i < mats.Length; i++) mats[i] = mat;
            r.sharedMaterials = mats;
            r.shadowCastingMode = UnityEngine.Rendering.ShadowCastingMode.Off;
        }
        car = go.transform;
        car.gameObject.SetActive(false);
    }

    static Material GhostMaterial(Color tint)
    {
        // het transparante unlit-materiaal van de garage-schaduw (zit gegarandeerd in de build)
        var baseMat = Resources.Load<Material>("Garage/GarageShadow");
        var m = baseMat != null ? new Material(baseMat) : new Material(Shader.Find("Universal Render Pipeline/Unlit"));
        if (m.HasProperty("_BaseMap")) m.SetTexture("_BaseMap", null);
        var c = new Color(tint.r, tint.g, tint.b, 0.35f);
        if (m.HasProperty("_BaseColor")) m.SetColor("_BaseColor", c);
        m.color = c;
        return m;
    }

    /// <summary>Zet de ghost op zijn plek voor 'time' seconden na GO.</summary>
    public void Play(float time)
    {
        if (!HasGhost) return;
        int ms = Mathf.RoundToInt(time * 1000);
        int n = samples.Length / 4;
        if (ms <= samples[0] || ms > samples[(n - 1) * 4] + 200)
        {
            car.gameObject.SetActive(ms <= samples[0]);   // voor de start: op de grid; na zijn finish: weg
            if (ms > samples[0]) Apply(n - 1, n - 1, 0);
            if (ms <= samples[0]) Apply(0, 0, 0);
            cursor = 0;
            return;
        }
        car.gameObject.SetActive(true);
        if (cursor >= n - 1 || samples[cursor * 4] > ms) cursor = 0;
        while (cursor < n - 2 && samples[(cursor + 1) * 4] < ms) cursor++;
        int a = cursor, b = Mathf.Min(cursor + 1, n - 1);
        float ta = samples[a * 4], tb = samples[b * 4];
        float t = tb > ta ? Mathf.Clamp01((ms - ta) / (tb - ta)) : 0;
        Apply(a, b, t);
    }

    void Apply(int a, int b, float t)
    {
        var pa = new Vector3(samples[a * 4 + 1], 0, samples[a * 4 + 2]) / 10f;
        var pb = new Vector3(samples[b * 4 + 1], 0, samples[b * 4 + 2]) / 10f;
        float ha = samples[a * 4 + 3] / 10f, hb = samples[b * 4 + 3] / 10f;
        car.localPosition = Vector3.Lerp(pa, pb, t) + Vector3.up * 0.02f;
        car.localRotation = Quaternion.Euler(0, Mathf.LerpAngle(ha, hb, t), 0);
    }

    /// <summary>Positie in postercoördinaten voor de minimap (null als er geen ghost rijdt).</summary>
    public Vector2? PosterPos(float scale) =>
        HasGhost && car.gameObject.activeSelf ? new Vector2(car.localPosition.x / scale, car.localPosition.z / scale) : null;

    public void Clear()
    {
        if (car != null) Object.Destroy(car.gameObject);
        car = null;
        samples = null;
        cursor = 0;
    }
}
