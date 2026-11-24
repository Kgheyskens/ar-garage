using System;
using System.Collections.Generic;
using System.Globalization;
using Newtonsoft.Json.Linq;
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
/// - kleur per onderdeel (gratis): SetPartColor(slot, "#RRGGBB" | "paint" | null). Alle materialen van
///   het onderdeel krijgen die kleur, behalve de vaste: rubber, remschijf, binnenkant, lampen,
///   remklauwen en alles wat met "fixed_" begint (zie IsFixed en tools/models/make_parts.py).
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
    [Tooltip("Extra: materialen waarvan de naam zo begint, zijn lak (handig bij renderers met meerdere materialen)")]
    public string[] paintMaterialNames = Array.Empty<string>();
    [Tooltip("De lak zit in een textuur (bv. een zwarte auto): die weghalen zodat de gekozen kleur zichtbaar is")]
    public bool paintClearsTexture;
    [Tooltip("Grootte van 1 UV-eenheid van de lak in autocoördinaten (printformaat), voor de grootte van de glitterschilfers. " +
             "911: 0,008 (UV's van tools/models/add_uvs.py). Meten in een build lukt niet (meshes zijn daar niet leesbaar).")]
    public float paintUvUnit = 0.008f;

    [Header("Slots (optioneel: zonder instelling gaat alles op de root)")]
    public SlotSetup[] slots = Array.Empty<SlotSetup>();

    [Header("Andere auto's: onderdelen passend maken (niet voor de 911, daarvoor zijn ze gemaakt)")]
    [Tooltip("Onderdelen schalen van de 911 naar de maten van deze auto; velgen op de eigen wielposities")]
    public bool fitParts;
    [Tooltip("Rechtervoorwiel: x-midden, y-midden, z-midden, straal (printformaat)")]
    public Vector4 frontWheel;
    [Tooltip("Rechterachterwiel: x-midden, y-midden, z-midden, straal")]
    public Vector4 rearWheel;
    [Tooltip("Materialen van de eigen wielen (verborgen bij andere velgen, zakken niet mee bij verlaging)")]
    public string[] wheelMaterialNames = Array.Empty<string>();
    [Tooltip("Materialen van de ruiten (voor ruittint)")]
    public string[] glassMaterialNames = Array.Empty<string>();

    // de 911 (printformaat) waarvoor alle onderdelen gemaakt zijn: buitenmaten en de wielen van de onderdelen
    // (carrosserie zonder wielen: de onderkant van de bumper telt, niet de onderkant van de banden)
    static readonly Vector3 RefMin = new(-0.0482f, 0.0046f, -0.1073f), RefMax = new(0.0485f, 0.0615f, 0.1071f);
    static readonly Vector4 RefFront = new(0.0412f, 0.0161f, 0.0585f, 0.0161f), RefRear = new(0.0373f, 0.0161f, -0.0611f, 0.0161f);
    Transform partFit;   // kind waarin onderdelen (behalve velgen) van 911-maten naar deze auto geschaald worden

    [Header("Ruiten")]
    [Tooltip("Kleur + dekking van de ramen zonder ruittint")]
    public Color factoryGlass = new(0.10f, 0.12f, 0.14f, 0.55f);

    readonly Dictionary<Slot, List<GameObject>> mounted = new();
    readonly Dictionary<Slot, string> mountedKeys = new();

    // kleur per onderdeel: per slot de kleurbare materialen + hun oorspronkelijke look
    class PartMat { public Renderer r; public Material m; public Color color; public float metal, rough; public bool paint; }
    readonly Dictionary<Slot, List<PartMat>> partMats = new();
    readonly Dictionary<Slot, string> partColors = new();

    // stance: carrosserie-onderdelen en hun oorspronkelijke positie
    readonly List<(Transform t, Vector3 pos)> bodyParts = new();
    float drop;
    // tint: ruiten en hun oorspronkelijke kleur
    readonly List<(Renderer r, Color c)> windows = new();

    public string ColorHex { get; private set; }
    public string Finish { get; private set; } = "gloss";
    Color paintColor = new(0.75f, 0.05f, 0.05f);
    bool hasColor;
    readonly List<(Renderer r, Material m)> paintMats = new();

    /// <summary>De renderers van de carrosserie (lak), bv. om versiering op het dak te zetten.</summary>
    public List<Renderer> BodyRenderers()
    {
        var list = new List<Renderer>();
        foreach (var (r, _) in paintMats) if (r != null && !list.Contains(r)) list.Add(r);
        return list;
    }
    const float PartUv = 0.008f;   // onderdelen: 1 UV = 8 mm (make_parts.py), voor de grootte van de glitter

    void Awake()
    {
        Reflections.Ensure();   // chroom/metallic/glitter hebben iets nodig om in te weerkaatsen
        // alle lak-materialen (eigen kopieën): de renderers uit de Inspector + materialen op naam
        foreach (var r in paintRenderers) if (r) paintMats.Add((r, r.material));
        if (paintMaterialNames.Length > 0)
            foreach (var r in GetComponentsInChildren<Renderer>(true))
            {
                var mats = r.materials;
                foreach (var m in mats)
                    if (m != null && !paintMats.Exists(x => x.m == m) && Array.Exists(paintMaterialNames, n => m.name.StartsWith(n)))
                        paintMats.Add((r, m));
            }

        if (fitParts) BuildFit();
        foreach (var r in GetComponentsInChildren<Renderer>(true))
        {
            if (r.name.StartsWith("Wheels_") || IsOwnWheel(r)) continue;
            bodyParts.Add((r.transform, r.transform.localPosition));
            if ((r.name.StartsWith("Glass_window") || HasMaterial(r, glassMaterialNames)) && r.sharedMaterial != null)
            {
                // fabrieksglas iets lichter dan in het model, zodat ruittint zichtbaar verschil maakt
                windows.Add((r, factoryGlass));
                SetGlass(r, factoryGlass);
            }
        }
    }

    // ------------------------------------------------------------------ andere auto's

    static bool HasMaterial(Renderer r, string[] names)
    {
        if (names == null || names.Length == 0) return false;
        foreach (var m in r.sharedMaterials)
            if (m != null && Array.Exists(names, n => m.name.StartsWith(n))) return true;
        return false;
    }

    bool IsOwnWheel(Renderer r) => fitParts && HasMaterial(r, wheelMaterialNames);

    /// <summary>Kind "PartFit": schaal en verschuiving van de 911-maten naar de buitenmaten van deze auto.</summary>
    void BuildFit()
    {
        var rs = GetComponentsInChildren<Renderer>(true);
        if (rs.Length == 0) return;
        // buitenmaten in de coördinaten van de root (zonder de rotatie/schaal van de root zelf)
        var min = Vector3.positiveInfinity;
        var max = Vector3.negativeInfinity;
        foreach (var r in rs)
        {
            if (IsOwnWheel(r)) continue;   // enkel de carrosserie
            var b = r.localBounds;
            for (int k = 0; k < 8; k++)
            {
                var corner = new Vector3((k & 1) == 0 ? b.min.x : b.max.x, (k & 2) == 0 ? b.min.y : b.max.y, (k & 4) == 0 ? b.min.z : b.max.z);
                var p = transform.InverseTransformPoint(r.transform.TransformPoint(corner));
                min = Vector3.Min(min, p);
                max = Vector3.Max(max, p);
            }
        }
        var refSize = RefMax - RefMin;
        var size = max - min;
        var scale = new Vector3(size.x / refSize.x, size.y / refSize.y, size.z / refSize.z);
        partFit = new GameObject("PartFit").transform;
        partFit.SetParent(transform, false);
        partFit.localScale = scale;
        partFit.localPosition = min - Vector3.Scale(scale, RefMin);
    }

    /// <summary>Velgen (gemaakt voor de 911) op de wielposities en wielmaat van deze auto zetten, per as.</summary>
    void FitWheels(GameObject wheelPart)
    {
        foreach (var t in wheelPart.GetComponentsInChildren<Transform>(true))
        {
            Vector4 me, refW;
            if (t.name.StartsWith("Wheels_Front")) { me = frontWheel; refW = RefFront; }
            else if (t.name.StartsWith("Wheels_Rear")) { me = rearWheel; refW = RefRear; }
            else continue;
            if (me.w <= 0) continue;
            float k = me.w / refW.w;                        // wielmaat
            float sx = me.x / refW.x;                       // spoorbreedte
            t.localScale = new Vector3(sx, k, k);
            t.localPosition = new Vector3(0, me.y - k * refW.y, me.z - k * refW.z);
        }
    }

    /// <summary>Verlaging in de coördinaten van het anker (PartFit is geschaald).</summary>
    Vector3 DropOffset(Transform anchor) =>
        new(0, anchor == partFit && partFit != null ? drop / Mathf.Max(partFit.localScale.y, 1e-4f) : drop, 0);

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
        foreach (var (r, m) in paintMats) if (m) Paint(r, m, paintUvUnit, true);
        foreach (var slot in partMats.Keys) Recolor(slot);
    }

    /// <summary>Lakkleur + afwerking op één materiaal (carrosserie of onderdeel "in lakkleur").</summary>
    void Paint(Renderer r, Material m, float uvUnit, bool body)
    {
        Glitter.Off(r, m);
        if (body && paintClearsTexture)
        {
            if (m.HasProperty("baseColorTexture")) m.SetTexture("baseColorTexture", null);
            if (m.HasProperty("_BaseMap")) m.SetTexture("_BaseMap", null);
        }
        SetColor(m, paintColor);
        var (metal, rough) = FinishLook(Finish);
        SetLook(m, metal, rough);
        if (Finish == "glitter") Glitter.On(r, m, paintColor, transform, uvUnit);
    }

    /// <summary>Afwerking → (metallic, roughness) in het glTF-PBR-model.</summary>
    public static (float metal, float rough) FinishLook(string finish) => finish switch
    {
        "matte" => (0.05f, 0.75f),
        "metallic" => (0.85f, 0.28f),
        "chrome" => (1f, 0.04f),
        "pearl" => (0.55f, 0.15f),
        "glitter" => (0.8f, 0.32f),
        _ => (0.35f, 0.18f),            // gloss
    };

    static void SetLook(Material m, float metal, float rough)
    {
        if (m.HasProperty("metallicFactor")) m.SetFloat("metallicFactor", metal);
        if (m.HasProperty("roughnessFactor")) m.SetFloat("roughnessFactor", rough);
        if (m.HasProperty("_Metallic")) m.SetFloat("_Metallic", metal);
        if (m.HasProperty("_Smoothness")) m.SetFloat("_Smoothness", 1f - rough);
    }

    static float GetFloat(Material m, string gltf, string urp, float fallback, bool invert = false)
    {
        if (m.HasProperty(gltf)) return m.GetFloat(gltf);
        if (m.HasProperty(urp)) return invert ? 1f - m.GetFloat(urp) : m.GetFloat(urp);
        return fallback;
    }

    // ------------------------------------------------------------------ kleur per onderdeel

    /// <summary>Materialen die nooit meekleuren (banden, remmen, lampen, ...).</summary>
    public static bool IsFixed(string matName)
    {
        foreach (var prefix in new[] { "rubber", "brake_disc", "dark_inner", "light", "caliper", "marker", "fixed_" })
            if (matName.StartsWith(prefix)) return true;
        return false;
    }

    /// <param name="value">"#RRGGBB" (afwerking van het onderdeel zelf), "#RRGGBB|chrome" (met afwerking:
    /// gloss, metallic, matte, chrome, pearl, glitter), "paint" = lakkleur van de auto, null/"" = origineel</param>
    public void SetPartColor(Slot slot, string value)
    {
        if (string.IsNullOrEmpty(value) || value == "original") partColors.Remove(slot);
        else partColors[slot] = value;
        Recolor(slot);
    }

    void Recolor(Slot slot)
    {
        if (!partMats.TryGetValue(slot, out var list)) return;
        partColors.TryGetValue(slot, out var mode);
        // "#RRGGBB|finish" opsplitsen
        string hexPart = mode, finish = null;
        if (mode != null && mode.Contains("|"))
        {
            var bits = mode.Split('|');
            hexPart = bits[0];
            finish = bits[1];
        }
        Color c = default;
        bool custom = mode != null && mode != "paint" && ColorUtility.TryParseHtmlString(hexPart, out c);
        foreach (var pm in list)
        {
            if (pm.m == null) continue;
            Glitter.Off(pm.r, pm.m);
            if ((mode == "paint" || (mode == null && pm.paint)) && hasColor)
            {
                Paint(pm.r, pm.m, PartUv, false);
            }
            else if (custom)
            {
                SetColor(pm.m, new Color(c.r, c.g, c.b, pm.color.a));
                if (finish == null)
                    SetLook(pm.m, pm.metal, pm.rough);   // afwerking van het onderdeel zelf (chroom blijft chroom)
                else
                {
                    var (metal, rough) = FinishLook(finish);
                    SetLook(pm.m, metal, rough);
                    if (finish == "glitter") Glitter.On(pm.r, pm.m, c, transform, PartUv);
                }
            }
            else
            {
                SetColor(pm.m, pm.color);
                SetLook(pm.m, pm.metal, pm.rough);
            }
        }
    }

    /// <summary>Volledige configuratie in één keer (garage + race): kleur, onderdelen, kleuren per onderdeel.</summary>
    public void LoadConfig(string hex, string finish, JObject parts, JObject colors, AssetCatalog catalog)
    {
        if (!string.IsNullOrEmpty(hex)) ApplyColor(hex, finish);
        if (colors != null)
            foreach (var kv in colors)
                if (Enum.TryParse<Slot>(kv.Key, out var slot)) SetPartColor(slot, (string)kv.Value);
        if (parts != null && catalog != null)
            foreach (var kv in parts)
                if (Enum.TryParse<Slot>(kv.Key, out var slot)) ApplyPart(slot, catalog.Part((string)kv.Value), (string)kv.Value);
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
            go.transform.localPosition = slot == Slot.wheels ? Vector3.zero : DropOffset(anchor);
            go.transform.localRotation = Quaternion.identity;
            if (fitParts && slot == Slot.wheels) FitWheels(go);
            ReadMarkers(go);
            if (!partMats.TryGetValue(slot, out var mats)) partMats[slot] = mats = new List<PartMat>();
            foreach (var r in go.GetComponentsInChildren<Renderer>(true))
            {
                var shared = r.sharedMaterial;
                if (shared == null || IsFixed(shared.name)) continue;
                var m = r.material;   // eigen kopie, zodat andere onderdelen niet meekleuren
                mats.Add(new PartMat
                {
                    r = r, m = m, color = GetColor(m),
                    metal = GetFloat(m, "metallicFactor", "_Metallic", 0f),
                    rough = GetFloat(m, "roughnessFactor", "_Smoothness", 0.5f, invert: true),
                    paint = shared.name.StartsWith("paint"),
                });
            }
            AddTapTarget(go, slot);
            instances.Add(go);
        }
        mounted[slot] = instances;
        mountedKeys[slot] = partKey;
        Recolor(slot);
    }

    IEnumerable<Transform> Anchors(Slot slot)
    {
        var setup = Array.Find(slots, s => s.slot == slot);
        if (setup != null && setup.anchors != null && setup.anchors.Length > 0) return setup.anchors;
        if (partFit != null && slot != Slot.wheels) return new[] { partFit };
        return new[] { transform };
    }

    IEnumerable<GameObject> Defaults(Slot slot)
    {
        var setup = Array.Find(slots, s => s.slot == slot);
        if (setup != null && setup.defaultParts != null && setup.defaultParts.Length > 0) return setup.defaultParts;
        var list = new List<GameObject>();
        if (slot == Slot.wheels)
            foreach (var r in GetComponentsInChildren<Renderer>(true))
                if ((r.name.StartsWith("Wheels_") && !r.name.Contains("_custom")) || IsOwnWheel(r)) list.Add(r.gameObject);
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
                foreach (var go in kv.Value) if (go) go.transform.localPosition = DropOffset(go.transform.parent);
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
        partColors = PartColorsBySlotName(),
    };

    Dictionary<string, string> PartColorsBySlotName()
    {
        var d = new Dictionary<string, string>();
        foreach (var kv in partColors) d[kv.Key.ToString()] = kv.Value;
        return d;
    }

    Dictionary<string, string> PartsBySlotName()
    {
        var d = new Dictionary<string, string>();
        foreach (var kv in mountedKeys) d[kv.Key.ToString()] = kv.Value;
        return d;
    }

    void Clear(Slot slot)
    {
        if (partMats.TryGetValue(slot, out var mats))
            foreach (var pm in mats) if (pm.m) Destroy(pm.m);   // materiaalkopieën opruimen
        partMats.Remove(slot);
        if (mounted.TryGetValue(slot, out var list))
            foreach (var go in list)
                if (go) Destroy(go);
        mounted.Remove(slot);
        mountedKeys.Remove(slot);
    }
}
