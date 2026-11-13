using System.Collections.Generic;
using UnityEngine;

/// <summary>
/// Glitter-afwerking (lak van de auto én kleur per onderdeel).
///
/// Waarom niet gewoon het glTF-materiaal? Dat heeft geen normal map en de schilfers werden zo klein
/// (± 0,03 mm) dat de gsm ze uitmiddelde tot een egale, matte kleur.
/// Dus: tijdens glitter krijgt de renderer een eigen URP Lit-materiaal (Resources/Glitter/GlitterLit, met
/// _NORMALMAP en _EMISSION aan, zodat die shader-varianten zeker in de build zitten):
/// - _BumpMap: elke schilfer (± 0,4 mm op printformaat) staat een beetje anders gekanteld → bij elke
///   beweging van je gsm vangen andere schilfers het licht = fonkelen
/// - _BaseMap: lichte ruis + heldere schilfers in de gekozen kleur
/// - _EmissionMap: een paar losse puntjes die oplichten; GlitterTwinkle verschuift ze met de camera mee
/// - Point-filter zonder mipmaps: schilfers blijven scherp (niet uitgesmeerd)
/// Uit = het originele materiaal terug op zijn plek.
/// </summary>
public static class Glitter
{
    /// <summary>Grootte van één textuur-herhaling in de coördinaten van de auto (printformaat: 0,214 m lang).</summary>
    const float TileSize = 0.05f;

    static Texture2D flakes, normals, sparkles;
    static Material template;
    // origineel → glitter-kopie (per materiaalinstantie)
    static readonly Dictionary<Material, Material> active = new();

    // ------------------------------------------------------------------ texturen

    static Texture2D NewTex(string name, bool linear) =>
        new(128, 128, TextureFormat.RGBA32, false, linear) { name = name, wrapMode = TextureWrapMode.Repeat, filterMode = FilterMode.Point };

    static Texture2D Flakes()
    {
        if (flakes != null) return flakes;
        flakes = NewTex("GlitterFlakes", false);
        var rnd = new System.Random(7);
        var px = new Color32[128 * 128];
        for (int i = 0; i < px.Length; i++)
        {
            double r = rnd.NextDouble();
            // lichte ondergrond met veel heldere schilfers (zoals glitterfolie)
            float v = r < 0.25 ? 1f : 0.78f + 0.2f * (float)rnd.NextDouble();
            byte b = (byte)(v * 255);
            px[i] = new Color32(b, b, b, 255);
        }
        flakes.SetPixels32(px);
        flakes.Apply(false);
        return flakes;
    }

    static Texture2D Normals()
    {
        if (normals != null) return normals;
        normals = NewTex("GlitterNormals", true);
        var rnd = new System.Random(3);
        var px = new Color32[128 * 128];
        for (int i = 0; i < px.Length; i++)
        {
            // willekeurige kanteling tot ± 35°, als RGB-normal (a = 1 → werkt met RGB- én AG-decodering)
            float a = (float)(rnd.NextDouble() * Mathf.PI * 2), t = (float)rnd.NextDouble() * 0.6f;
            var n = new Vector3(Mathf.Cos(a) * t, Mathf.Sin(a) * t, 1f).normalized;
            px[i] = new Color32((byte)((n.x * 0.5f + 0.5f) * 255), (byte)((n.y * 0.5f + 0.5f) * 255), (byte)((n.z * 0.5f + 0.5f) * 255), 255);
        }
        normals.SetPixels32(px);
        normals.Apply(false);
        return normals;
    }

    static Texture2D Sparkles()
    {
        if (sparkles != null) return sparkles;
        sparkles = NewTex("GlitterSparkles", false);
        var rnd = new System.Random(11);
        var px = new Color32[128 * 128];
        for (int i = 0; i < px.Length; i++) px[i] = new Color32(0, 0, 0, 255);
        // ± 9 % van de pixels licht op, met wisselende sterkte (sommige fel, sommige zacht)
        for (int k = 0; k < 1500; k++)
        {
            byte b = (byte)(110 + rnd.Next(146));
            px[rnd.Next(px.Length)] = new Color32(b, b, b, 255);
        }
        sparkles.SetPixels32(px);
        sparkles.Apply(false);
        return sparkles;
    }

    static Material Template()
    {
        if (template != null) return template;
        template = Resources.Load<Material>("Glitter/GlitterLit");
        if (template == null)
        {
            Debug.LogWarning("[Glitter] Resources/Glitter/GlitterLit.mat ontbreekt (wordt gemaakt door het Editor-script GlitterMaterialSetup)");
            template = new Material(Shader.Find("Universal Render Pipeline/Lit"));
        }
        return template;
    }

    // ------------------------------------------------------------------ aan / uit

    /// <param name="r">renderer waarop 'original' staat</param>
    /// <param name="original">het materiaal (instantie) dat nu op de renderer staat</param>
    /// <param name="root">de auto (voor de schaal van de schilfers)</param>
    /// <param name="uvUnit">grootte van 1 UV-eenheid in autocoördinaten als je die kent (onderdelen: 0,008), anders 0</param>
    public static void On(Renderer r, Material original, Color c, Transform root, float uvUnit = 0f)
    {
        if (r == null || original == null) return;
        Reflections.Ensure();
        if (!active.TryGetValue(original, out var g) || g == null)
        {
            g = new Material(Template()) { name = original.name + " (glitter)" };
            active[original] = g;
        }
        float tiling = (uvUnit > 0 ? uvUnit : UvUnit(r, root)) / TileSize;
        var scale = new Vector2(tiling, tiling);
        g.SetColor("_BaseColor", c);
        g.SetTexture("_BaseMap", Flakes());
        g.SetTextureScale("_BaseMap", scale);
        g.SetTexture("_BumpMap", Normals());
        g.SetTextureScale("_BumpMap", scale);
        g.SetFloat("_BumpScale", 1f);
        // niet te metallic: in AR is er geen omgeving om te weerkaatsen, dan wordt metaal donker
        g.SetFloat("_Metallic", 0.35f);
        g.SetFloat("_Smoothness", 0.86f);
        g.SetTexture("_EmissionMap", Sparkles());
        g.SetTextureScale("_EmissionMap", scale);
        // fonkelpuntjes: bijna wit, met een tint van de kleur, fel
        g.SetColor("_EmissionColor", Color.Lerp(c, Color.white, 0.75f) * 1.8f);
        g.EnableKeyword("_NORMALMAP");
        g.EnableKeyword("_EMISSION");
        g.globalIlluminationFlags = MaterialGlobalIlluminationFlags.None;
        Swap(r, original, g);

        var tw = r.GetComponent<GlitterTwinkle>();
        if (tw == null) tw = r.gameObject.AddComponent<GlitterTwinkle>();
        tw.Add(g, tiling);
    }

    public static void Off(Renderer r, Material original)
    {
        if (r == null || original == null) return;
        if (active.TryGetValue(original, out var g) && g != null)
        {
            Swap(r, g, original);
            var tw = r.GetComponent<GlitterTwinkle>();
            if (tw != null) tw.Remove(g);
        }
    }

    static void Swap(Renderer r, Material from, Material to)
    {
        var mats = r.sharedMaterials;
        bool changed = false;
        for (int i = 0; i < mats.Length; i++)
            if (mats[i] == from) { mats[i] = to; changed = true; }
        if (changed) r.sharedMaterials = mats;
    }

    /// <summary>Hoe groot één UV-eenheid is in de coördinaten van de auto.
    /// Onderdelen: 1 UV = 8 mm (make_parts.py). Anders gemeten op de mesh, of geschat uit de grootte.</summary>
    static float UvUnit(Renderer r, Transform root)
    {
        var mf = r.GetComponent<MeshFilter>();
        var mesh = mf != null ? mf.sharedMesh : null;
        float toRoot = root != null ? r.transform.lossyScale.x / Mathf.Max(root.lossyScale.x, 1e-6f) : 1f;
        if (mesh != null && mesh.isReadable && mesh.uv != null && mesh.uv.Length == mesh.vertexCount && mesh.vertexCount > 0)
        {
            var v = mesh.vertices;
            var uv = mesh.uv;
            var tri = mesh.triangles;
            double a3 = 0, a2 = 0;
            int step = Mathf.Max(1, tri.Length / 3 / 3000) * 3;   // max. ~3000 driehoeken bekijken
            for (int i = 0; i + 2 < tri.Length; i += step)
            {
                Vector3 p0 = v[tri[i]], p1 = v[tri[i + 1]], p2 = v[tri[i + 2]];
                Vector2 q0 = uv[tri[i]], q1 = uv[tri[i + 1]], q2 = uv[tri[i + 2]];
                a3 += Vector3.Cross(p1 - p0, p2 - p0).magnitude * 0.5;
                a2 += Mathf.Abs((q1.x - q0.x) * (q2.y - q0.y) - (q2.x - q0.x) * (q1.y - q0.y)) * 0.5;
            }
            if (a2 > 1e-12 && a3 > 0) return (float)System.Math.Sqrt(a3 / a2) * toRoot;
        }
        // onbekend: neem aan dat de UV's (0..1) over het hele object liggen
        var size = mesh != null ? mesh.bounds.size : Vector3.one * 0.1f;
        return Mathf.Max(size.x, Mathf.Max(size.y, size.z)) * toRoot;
    }
}

/// <summary>Laat de glitter fonkelen: verschuift de oplichtende puntjes mee met de camera.</summary>
public class GlitterTwinkle : MonoBehaviour
{
    readonly Dictionary<Material, float> mats = new();

    public void Add(Material m, float tiling)
    {
        mats[m] = tiling;
        enabled = true;
    }

    public void Remove(Material m)
    {
        mats.Remove(m);
        if (mats.Count == 0) enabled = false;
    }

    void Update()
    {
        Camera cam = null;
        foreach (var c in Camera.allCameras)
            if (cam == null || c.depth > cam.depth) cam = c;   // in de live race is de LiveCamera de bovenste
        if (cam == null) return;
        var p = cam.transform.position * 37f + cam.transform.forward * 5f;
        var off = new Vector2(p.x + p.y * 0.37f, p.z - p.y * 0.61f);
        foreach (var kv in mats)
            if (kv.Key != null) kv.Key.SetTextureOffset("_EmissionMap", off);
    }
}

/// <summary>
/// Een eenvoudige omgeving om in te weerkaatsen (lucht boven, lichte horizon, donkere grond).
/// In AR is er geen skybox, dus zonder dit worden chroom, metallic en glitter bijna zwart.
/// </summary>
public static class Reflections
{
    static Cubemap cube;

    public static void Ensure()
    {
        if (cube != null) return;
        const int n = 32;
        cube = new Cubemap(n, TextureFormat.RGBA32, false) { name = "StreetForgeReflections" };
        var top = new Color(0.82f, 0.88f, 0.98f);
        var horizon = new Color(1f, 0.97f, 0.92f);
        var ground = new Color(0.22f, 0.22f, 0.24f);
        foreach (CubemapFace face in System.Enum.GetValues(typeof(CubemapFace)))
        {
            if (face == CubemapFace.Unknown) continue;
            var px = new Color[n * n];
            for (int y = 0; y < n; y++)
                for (int x = 0; x < n; x++)
                {
                    var d = Direction(face, (x + 0.5f) / n * 2 - 1, (y + 0.5f) / n * 2 - 1);
                    float h = d.y;
                    var c = h > 0 ? Color.Lerp(horizon, top, Mathf.Pow(h, 0.6f)) : Color.Lerp(horizon, ground, Mathf.Pow(-h, 0.35f));
                    // een paar 'lampen' (zoals in een garage): heldere banden bovenaan
                    if (h > 0.55f && Mathf.Abs(Mathf.Sin(Mathf.Atan2(d.x, d.z) * 3f)) > 0.93f) c = Color.white * 1.0f;
                    px[y * n + x] = c;
                }
            cube.SetPixels(px, face);
        }
        cube.Apply(false);
        RenderSettings.defaultReflectionMode = UnityEngine.Rendering.DefaultReflectionMode.Custom;
        RenderSettings.customReflectionTexture = cube;
        RenderSettings.reflectionIntensity = 1f;
        DynamicGI.UpdateEnvironment();
    }

    static Vector3 Direction(CubemapFace f, float u, float v)
    {
        // Unity-cubemapconventie (v loopt naar beneden)
        return (f switch
        {
            CubemapFace.PositiveX => new Vector3(1, -v, -u),
            CubemapFace.NegativeX => new Vector3(-1, -v, u),
            CubemapFace.PositiveY => new Vector3(u, 1, v),
            CubemapFace.NegativeY => new Vector3(u, -1, -v),
            CubemapFace.PositiveZ => new Vector3(u, -v, 1),
            _ => new Vector3(-u, -v, -1),
        }).normalized;
    }
}
