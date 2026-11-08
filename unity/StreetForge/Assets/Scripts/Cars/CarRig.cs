using System;
using System.Collections.Generic;
using System.Globalization;
using UnityEngine;

public enum Slot { wheels, spoiler, roof, mirrors, decal, front, skirts, rear, exhaust, stance, tint }

/// <summary>
/// Hangt aan de root van elk auto-prefab (zie CONTRACT.md §3).
/// Monteert onderdelen, zet de lakkleur en afwerking.
///
/// Onderdelen (tools/models/make_parts.py) staan al op de juiste plek t.o.v. de auto,
/// dus zonder extra instellingen komen ze gewoon op de root. Speciale gevallen:
/// - wheels: de standaardwielen (children "Wheels_Front*"/"Wheels_Rear*") worden verborgen
/// - materiaal "paint" in een onderdeel krijgt de lakkleur van de auto
/// - stance: een node "SF_stance_-0.0014" verlaagt/verhoogt de carrosserie (meter)
/// - tint: een node "SF_tint_0A0C0E_0.95" kleurt de ruiten (hex + dekking)
/// </summary>
public class CarRig : MonoBehaviour
{
    [Serializable]
    public class SlotSetup
    {
        public Slot slot;
        [Tooltip("Montagepunten. Leeg = de root van de auto.")]
        public Transform[] anchors;
        [Tooltip("Standaardonderdelen die verborgen worden zodra er een onderdeel op deze slot komt.")]
        public GameObject[] defaultParts;
    }

    public string assetKey = "car_porsche";

    [Header("Lak")]
    public Renderer[] paintRenderers;
    [Tooltip("baseColorFactor voor glTFast-materialen, _BaseColor voor URP Lit")]
    public string paintColorProperty = "baseColorFactor";

    [Header("Slots (optioneel: zonder instelling gaat alles op de root)")]
    public SlotSetup[] slots = Array.Empty<SlotSetup>();

    [Header("Ruiten")]
    [Tooltip("Kleur + dekking van de ramen zonder ruittint")]
    public Color factoryGlass = new(0.10f, 0.12f, 0.14f, 0.55f);

    readonly Dictionary<Slot, List<GameObject>> mounted = new();
    readonly Dictionary<Slot, string> mountedKeys = new();
    readonly List<Renderer> partPaint = new();

    // stance: carrosserie-onderdelen en hun oorspronkelijke positie
    readonly List<(Transform t, Vector3 pos)> bodyParts = new();
    float drop;
    // tint: ruiten en hun oorspronkelijke kleur
    readonly List<(Renderer r, Color c)> windows = new();

    public string ColorHex { get; private set; }
    public string Finish { get; private set; } = "gloss";
    Color paintColor = new(0.75f, 0.05f, 0.05f);
    bool hasColor;

    void Awake()
    {
        foreach (var r in GetComponentsInChildren<Renderer>(true))
        {
            if (r.name.StartsWith("Wheels_")) continue;
            bodyParts.Add((r.transform, r.transform.localPosition));
            if (r.name.StartsWith("Glass_window") && r.sharedMaterial != null)
            {
                // fabrieksglas iets lichter dan in het model, zodat ruittint zichtbaar verschil maakt
                windows.Add((r, factoryGlass));
                SetGlass(r, factoryGlass);
            }
        }
    }

    // ------------------------------------------------------------------ lak

    public void ApplyColor(string hex) => ApplyColor(hex, Finish);

    /// <param name="finish">gloss, metallic, matte, chrome, pearl</param>
    public void ApplyColor(string hex, string finish)
    {
        if (!ColorUtility.TryParseHtmlString(hex, out var color)) return;
        ColorHex = hex;
        Finish = string.IsNullOrEmpty(finish) ? "gloss" : finish;
        paintColor = color;
        hasColor = true;
        foreach (var r in paintRenderers) Paint(r);
        foreach (var r in partPaint) if (r) Paint(r);
    }

    void Paint(Renderer r)
    {
        if (r == null) return;
        var m = r.material;
        SetColor(m, paintColor);
        var (metal, rough) = Finish switch
        {
            "matte" => (0.05f, 0.75f),
            "metallic" => (0.85f, 0.28f),
            "chrome" => (1f, 0.04f),
            "pearl" => (0.55f, 0.15f),
            _ => (0.35f, 0.18f),            // gloss
        };
        if (m.HasProperty("metallicFactor")) m.SetFloat("metallicFactor", metal);
        if (m.HasProperty("roughnessFactor")) m.SetFloat("roughnessFactor", rough);
        if (m.HasProperty("_Metallic")) m.SetFloat("_Metallic", metal);
        if (m.HasProperty("_Smoothness")) m.SetFloat("_Smoothness", 1f - rough);
    }

    void SetColor(Material m, Color c)
    {
        if (m.HasProperty(paintColorProperty)) m.SetColor(paintColorProperty, c);
        else if (m.HasProperty("_BaseColor")) m.SetColor("_BaseColor", c);
        else m.color = c;
    }

    static Color GetColor(Material m)
    {
        if (m.HasProperty("baseColorFactor")) return m.GetColor("baseColorFactor");
        if (m.HasProperty("_BaseColor")) return m.GetColor("_BaseColor");
        return m.color;
    }

    // ------------------------------------------------------------------ onderdelen

    /// <param name="prefab">null = onderdeel verwijderen (standaard terugzetten)</param>
    public void ApplyPart(Slot slot, GameObject prefab, string partKey)
    {
        Clear(slot);
        foreach (var d in Defaults(slot)) if (d) d.SetActive(prefab == null);
        if (prefab == null)
        {
            if (slot == Slot.stance) SetDrop(0);
            if (slot == Slot.tint) SetTint(null, 0);
            return;
        }

        var instances = new List<GameObject>();
        foreach (var anchor in Anchors(slot))
        {
            var go = Instantiate(prefab, anchor, false);
            go.transform.localPosition = slot == Slot.wheels ? Vector3.zero : new Vector3(0, drop, 0);
            go.transform.localRotation = Quaternion.identity;
            ReadMarkers(go);
            foreach (var r in go.GetComponentsInChildren<Renderer>(true))
            {
                var mat = r.sharedMaterial;
                if (mat != null && mat.name.StartsWith("paint"))
                {
                    partPaint.Add(r);
                    if (hasColor) Paint(r);
                }
            }
            AddTapTarget(go, slot);
            instances.Add(go);
        }
        mounted[slot] = instances;
        mountedKeys[slot] = partKey;
    }

    IEnumerable<Transform> Anchors(Slot slot)
    {
        var setup = Array.Find(slots, s => s.slot == slot);
        if (setup != null && setup.anchors != null && setup.anchors.Length > 0) return setup.anchors;
        return new[] { transform };
    }

    IEnumerable<GameObject> Defaults(Slot slot)
    {
        var setup = Array.Find(slots, s => s.slot == slot);
        if (setup != null && setup.defaultParts != null && setup.defaultParts.Length > 0) return setup.defaultParts;
        var list = new List<GameObject>();
        if (slot == Slot.wheels)
            foreach (var r in GetComponentsInChildren<Renderer>(true))
                if (r.name.StartsWith("Wheels_") && !r.name.Contains("_custom")) list.Add(r.gameObject);
        return list;
    }

    /// <summary>Markeringen in de node-namen van een onderdeel (stance/tint).</summary>
    void ReadMarkers(GameObject go)
    {
        foreach (var t in go.GetComponentsInChildren<Transform>(true))
        {
            var n = t.name;
            if (!n.StartsWith("SF_")) continue;
            var bits = n.Split('_');
            if (bits.Length >= 3 && bits[1] == "stance" && float.TryParse(bits[2], NumberStyles.Float, CultureInfo.InvariantCulture, out var d))
                SetDrop(d);
            else if (bits.Length >= 4 && bits[1] == "tint" && ColorUtility.TryParseHtmlString("#" + bits[2], out var c)
                     && float.TryParse(bits[3], NumberStyles.Float, CultureInfo.InvariantCulture, out var a))
                SetTint(c, a);
            var r = t.GetComponent<Renderer>();
            if (r) r.enabled = false;   // de markering zelf niet tonen
        }
    }

    void SetDrop(float d)
    {
        drop = d;
        foreach (var (t, pos) in bodyParts) if (t) t.localPosition = pos + new Vector3(0, d, 0);
        foreach (var kv in mounted)
            if (kv.Key != Slot.wheels)
                foreach (var go in kv.Value) if (go) go.transform.localPosition = new Vector3(0, d, 0);
    }

    void SetTint(Color? c, float alpha)
    {
        foreach (var (r, orig) in windows)
            if (r) SetGlass(r, c.HasValue ? new Color(c.Value.r, c.Value.g, c.Value.b, alpha) : orig);
    }

    static void SetGlass(Renderer r, Color col)
    {
        var m = r.material;
        if (m.HasProperty("baseColorFactor")) m.SetColor("baseColorFactor", col);
        else if (m.HasProperty("_BaseColor")) m.SetColor("_BaseColor", col);
        else m.color = col;
    }

    /// <summary>Tikbaar maken in de garage (PartTag + exacte MeshColliders).</summary>
    static void AddTapTarget(GameObject go, Slot slot)
    {
        if (slot == Slot.decal || slot == Slot.stance || slot == Slot.tint) return;   // ligt op de carrosserie / onzichtbaar
        foreach (var mf in go.GetComponentsInChildren<MeshFilter>())
        {
            if (mf.sharedMesh == null || mf.name.StartsWith("SF_")) continue;
            var mc = mf.gameObject.AddComponent<MeshCollider>();
            mc.sharedMesh = mf.sharedMesh;
        }
        go.AddComponent<PartTag>().slot = slot;
    }

    public void ClearAll()
    {
        foreach (Slot s in Enum.GetValues(typeof(Slot))) ApplyPart(s, null, null);
    }

    /// <summary>Huidige toestand, in de vorm van configurationState.</summary>
    public object State() => new
    {
        carAssetKey = assetKey,
        colorHex = ColorHex,
        finish = Finish,
        parts = PartsBySlotName(),
    };

    Dictionary<string, string> PartsBySlotName()
    {
        var d = new Dictionary<string, string>();
        foreach (var kv in mountedKeys) d[kv.Key.ToString()] = kv.Value;
        return d;
    }

    void Clear(Slot slot)
    {
        if (mounted.TryGetValue(slot, out var list))
            foreach (var go in list)
                if (go)
                {
                    foreach (var r in go.GetComponentsInChildren<Renderer>(true)) partPaint.Remove(r);
                    Destroy(go);
                }
        mounted.Remove(slot);
        mountedKeys.Remove(slot);
    }
}
