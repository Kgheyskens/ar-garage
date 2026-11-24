using System.Collections.Generic;
using UnityEngine;

/// <summary>
/// Seizoensversiering, volledig met code opgebouwd (geen extra modellen nodig):
/// - live-circuit (op ware grootte, in meter): lichtjes op de vangrails, kerstbomen, sneeuwmannen,
///   pompoenen, grafstenen, spookjes, vleermuizen, reuze-paaseieren, bloemen, vlaggetjes,
///   sneeuw/bloesem in de lucht en een aangepaste lucht/mist/zon;
/// - mini-garage op de print (in meter, op printschaal): kerstboom, cadeautjes, sneeuwman, slinger,
///   pompoenen, spinnenweb, spookje, paashaas, mandje met eieren, bloemen...;
/// - de auto zelf: rendiergewei + rode neus, heksenhoed of konijnenoren.
/// </summary>
public static class SeasonDecor
{
    /// <summary>Maakt een materiaal: glow = onverlicht (lichtjes, gezichten van pompoenen).</summary>
    public delegate Material MatFn(string name, Color color, float smoothness, bool glow);

    static readonly Color[] XmasLights = { new(1f, 0.15f, 0.12f), new(0.2f, 1f, 0.35f), new(1f, 0.8f, 0.25f), new(0.3f, 0.55f, 1f) };
    static readonly Color[] SpookyLights = { new(1f, 0.5f, 0.05f), new(0.62f, 0.2f, 1f) };
    static readonly Color[] Pastels =
    {
        new(1f, 0.72f, 0.82f), new(0.7f, 0.9f, 1f), new(0.75f, 1f, 0.78f), new(1f, 0.95f, 0.6f), new(0.85f, 0.75f, 1f), new(1f, 0.8f, 0.62f)
    };
    static readonly Color Pumpkin = new(0.95f, 0.42f, 0.05f), PumpkinFace = new(1f, 0.78f, 0.2f), Stem = new(0.3f, 0.32f, 0.1f);
    static readonly Color FirGreen = new(0.05f, 0.3f, 0.13f), Trunk = new(0.32f, 0.2f, 0.1f), Gold = new(1f, 0.82f, 0.25f);
    static readonly Color Snow = new(0.95f, 0.97f, 1f), Coal = new(0.04f, 0.04f, 0.05f), Carrot = new(1f, 0.45f, 0.08f);
    static readonly Color BatBlack = new(0.06f, 0.04f, 0.08f), GhostWhite = new(0.86f, 0.95f, 1f), Stone = new(0.46f, 0.46f, 0.5f);
    static readonly Color[] ToonColors =
    {
        new(1f, 0.2f, 0.25f), new(1f, 0.85f, 0.1f), new(0.15f, 0.72f, 1f), new(0.4f, 0.9f, 0.25f), new(0.85f, 0.35f, 1f), new(1f, 0.55f, 0.1f)
    };
    static readonly Color Cactus = new(0.22f, 0.48f, 0.22f), Sand = new(0.9f, 0.76f, 0.52f);
    static readonly Color RedRock = new(0.72f, 0.36f, 0.2f), RedRockDark = new(0.55f, 0.26f, 0.15f), Weed = new(0.55f, 0.4f, 0.22f);

    // ================================================================== hulpjes

    /// <summary>Verzamelt meshes per kleur, zodat elke kleur één mesh (en één draw call) wordt.</summary>
    class Kit
    {
        readonly Dictionary<string, (MeshBuilder mb, Color c, float s, bool glow)> parts = new();

        public MeshBuilder this[Color c, bool glow = false, float smooth = 0.35f]
        {
            get
            {
                var key = $"{ColorUtility.ToHtmlStringRGB(c)}_{glow}_{smooth:0.00}";
                if (!parts.TryGetValue(key, out var p)) parts[key] = p = (new MeshBuilder(), c, smooth, glow);
                return p.mb;
            }
        }

        /// <summary>Alle kleuren in één mesh met een kleurenpalet-textuur (één materiaal, één draw call).</summary>
        public GameObject CreateMerged(string name, Transform parent, System.Func<Texture2D, Material> makeMat)
        {
            var colors = new List<Color>();
            foreach (var kv in parts) if (kv.Value.mb.Count > 0 && !colors.Contains(kv.Value.c)) colors.Add(kv.Value.c);
            if (colors.Count == 0) return Root(parent, name);
            int n = Mathf.Max(1, Mathf.CeilToInt(Mathf.Sqrt(colors.Count)));
            var tex = new Texture2D(n, n, TextureFormat.RGBA32, false) { filterMode = FilterMode.Point, wrapMode = TextureWrapMode.Clamp, name = name + "_Palette" };
            var px = new Color[n * n];
            for (int i = 0; i < px.Length; i++) px[i] = i < colors.Count ? colors[i] : Color.white;
            tex.SetPixels(px);
            tex.Apply(false, true);
            var all = new MeshBuilder();
            foreach (var kv in parts)
            {
                if (kv.Value.mb.Count == 0) continue;
                int idx = colors.IndexOf(kv.Value.c);
                all.AppendWithUV(kv.Value.mb, new Vector2((idx % n + 0.5f) / n, (idx / n + 0.5f) / n));
            }
            var go = all.Create(name, parent, makeMat(tex));
            foreach (var r in go.GetComponentsInChildren<MeshRenderer>())
            {
                r.shadowCastingMode = UnityEngine.Rendering.ShadowCastingMode.Off;
                r.receiveShadows = false;
            }
            return go;
        }

        public void Create(Transform parent, MatFn mat)
        {
            foreach (var kv in parts)
                if (kv.Value.mb.Count > 0)
                {
                    var go = kv.Value.mb.Create("Season_" + kv.Key, parent, mat("Season_" + kv.Key, kv.Value.c, kv.Value.s, kv.Value.glow));
                    // versiering werpt geen schaduw (scheelt veel rekenwerk; ziet er even goed uit)
                    foreach (var r in go.GetComponentsInChildren<MeshRenderer>())
                    {
                        r.shadowCastingMode = UnityEngine.Rendering.ShadowCastingMode.Off;
                        r.receiveShadows = false;
                    }
                }
        }
    }

    static GameObject Root(Transform parent, string name)
    {
        var go = new GameObject(name);
        go.transform.SetParent(parent, false);
        return go;
    }

    static Material baseLit, baseUnlit;

    /// <summary>Materialen voor de Garage-scène (zelfde basis als de mini-garage).</summary>
    public static Material DefaultMat(string name, Color c, float smooth, bool glow)
    {
        Material m;
        if (glow)
        {
            if (baseUnlit == null) baseUnlit = Resources.Load<Material>("Garage/GarageShadow");
            m = baseUnlit != null ? new Material(baseUnlit) : new Material(Shader.Find("Universal Render Pipeline/Unlit"));
        }
        else
        {
            if (baseLit == null) baseLit = Resources.Load<Material>("Garage/GarageLit");
            m = baseLit != null ? new Material(baseLit) : new Material(Shader.Find("Universal Render Pipeline/Lit"));
            if (m.HasProperty("_Smoothness")) m.SetFloat("_Smoothness", smooth);
            if (m.HasProperty("_Metallic")) m.SetFloat("_Metallic", 0f);
        }
        m.name = name;
        if (m.HasProperty("_BaseMap")) m.SetTexture("_BaseMap", null);
        c.a = 1f;
        if (m.HasProperty("_BaseColor")) m.SetColor("_BaseColor", c);
        return m;
    }

    // ================================================================== vormen (schaalbaar: s = 1 → circuitgrootte in meter)

    static void Tree(Kit k, Vector3 b, float s, System.Random rng)
    {
        k[Trunk].BoxR(b + Vector3.up * 0.6f * s, new Vector3(0.5f, 1.2f, 0.5f) * s, Quaternion.identity);
        var layers = new[] { (y: 1.0f, r: 2.6f, h: 4.0f), (y: 3.2f, r: 2.0f, h: 3.6f), (y: 5.4f, r: 1.3f, h: 3.0f) };
        foreach (var l in layers) k[FirGreen, false, 0.15f].ConeR(b + Vector3.up * l.y * s, l.r * s, l.h * s, Quaternion.Euler(0, (float)rng.NextDouble() * 60f, 0), 8);
        k[Gold, true].Star(b + Vector3.up * 8.7f * s, 0.6f * s, Quaternion.Euler(0, (float)rng.NextDouble() * 180f, 0));
        int n = 0;
        foreach (var l in layers)
            for (int j = 0; j < 5; j++)
            {
                float t = 0.15f + (float)rng.NextDouble() * 0.6f;
                float a = (float)rng.NextDouble() * Mathf.PI * 2f;
                float rr = l.r * (1f - t) * 1.02f;
                var p = b + new Vector3(Mathf.Cos(a) * rr, l.y + t * l.h, Mathf.Sin(a) * rr) * s;
                k[XmasLights[n++ % XmasLights.Length], true].Octa(p, 0.22f * s);
            }
    }

    static void Snowman(Kit k, Vector3 b, float s, Vector3 facing)
    {
        var rot = Quaternion.LookRotation(facing, Vector3.up);
        var right = rot * Vector3.right;
        k[Snow, false, 0.2f].Sphere(b + Vector3.up * 1.0f * s, 1.0f * s, 10);
        k[Snow, false, 0.2f].Sphere(b + Vector3.up * 2.55f * s, 0.72f * s, 10);
        var head = b + Vector3.up * 3.7f * s;
        k[Snow, false, 0.2f].Sphere(head, 0.5f * s, 10);
        k[Coal].Octa(head + facing * 0.45f * s + right * 0.18f * s + Vector3.up * 0.12f * s, 0.07f * s);
        k[Coal].Octa(head + facing * 0.45f * s - right * 0.18f * s + Vector3.up * 0.12f * s, 0.07f * s);
        k[Carrot].ConeR(head + facing * 0.42f * s, 0.09f * s, 0.55f * s, rot * Quaternion.Euler(90, 0, 0), 6);
        for (int j = -1; j <= 1; j++) k[Coal].Octa(b + Vector3.up * (2.55f + j * 0.3f) * s + facing * 0.71f * s, 0.07f * s);
        k[new Color(0.8f, 0.08f, 0.1f)].Cylinder(b + Vector3.up * 3.22f * s, 0.55f * s, 0.18f * s, Quaternion.identity, 10);
        k[Coal].Cylinder(b + Vector3.up * 4.12f * s, 0.62f * s, 0.06f * s, Quaternion.identity, 10);
        k[Coal].Cylinder(b + Vector3.up * 4.42f * s, 0.38f * s, 0.6f * s, Quaternion.identity, 10);
    }

    static void Gift(Kit k, Vector3 b, float size, Color box, Color ribbon, float yaw)
    {
        var rot = Quaternion.Euler(0, yaw, 0);
        var c = b + Vector3.up * size / 2f;
        k[box, false, 0.5f].BoxR(c, Vector3.one * size, rot);
        k[ribbon, false, 0.7f].BoxR(c, new Vector3(size * 1.04f, size * 1.04f, size * 0.2f), rot);
        k[ribbon, false, 0.7f].BoxR(c, new Vector3(size * 0.2f, size * 1.04f, size * 1.04f), rot);
        k[ribbon, false, 0.7f].Octa(b + Vector3.up * size * 1.08f + rot * Vector3.right * size * 0.14f, size * 0.16f);
        k[ribbon, false, 0.7f].Octa(b + Vector3.up * size * 1.08f - rot * Vector3.right * size * 0.14f, size * 0.16f);
    }

    /// <summary>Pompoen met lichtgevend gezicht naar 'facing'. r = straal.</summary>
    static void JackOLantern(Kit k, Vector3 b, float r, Vector3 facing, bool face = true)
    {
        var c = b + Vector3.up * r * 0.8f;
        for (int j = 0; j < 3; j++)
            k[Pumpkin, false, 0.45f].Ellipsoid(c, new Vector3(r, r * 0.8f, r * 0.62f), Quaternion.Euler(0, j * 60f, 0), 10);
        k[Stem].Cylinder(c + Vector3.up * r * 0.85f, r * 0.12f, r * 0.4f, Quaternion.Euler(12, 0, 8), 6);
        if (!face) return;
        facing.y = 0;
        facing.Normalize();
        var R = Vector3.Cross(Vector3.up, facing);
        var U = Vector3.up;
        var glow = k[PumpkinFace, true];
        for (int side = -1; side <= 1; side += 2)
        {
            var e = c + facing * r * 0.93f + R * side * 0.33f * r + U * 0.2f * r;
            glow.Face3(e - R * 0.14f * r - U * 0.08f * r, e + R * 0.14f * r - U * 0.08f * r, e + U * 0.17f * r, facing);
        }
        var m = c + facing * r * 0.9f - U * 0.14f * r;
        glow.Face3(m - R * 0.48f * r, m + R * 0.48f * r, m - U * 0.3f * r, facing);
        glow.Face3(m - R * 0.48f * r, m - R * 0.2f * r, m + U * 0.12f * r - R * 0.36f * r, facing);
        glow.Face3(m + R * 0.48f * r, m + R * 0.2f * r, m + U * 0.12f * r + R * 0.36f * r, facing);
    }

    static void Gravestone(Kit k, Vector3 b, float s, Vector3 facing, bool cross)
    {
        facing.y = 0;
        var rot = Quaternion.LookRotation(facing.normalized, Vector3.up);
        if (cross)
        {
            k[Stone, false, 0.1f].BoxR(b + Vector3.up * 0.8f * s, new Vector3(0.22f, 1.6f, 0.22f) * s, rot);
            k[Stone, false, 0.1f].BoxR(b + Vector3.up * 1.15f * s, new Vector3(0.85f, 0.22f, 0.22f) * s, rot);
        }
        else
        {
            k[Stone, false, 0.1f].BoxR(b + Vector3.up * 0.6f * s, new Vector3(0.9f, 1.2f, 0.22f) * s, rot);
            k[Stone, false, 0.1f].Cylinder(b + Vector3.up * 1.2f * s, 0.45f * s, 0.22f * s, rot * Quaternion.Euler(90, 0, 0), 10);
        }
        k[new Color(0.2f, 0.14f, 0.08f)].Ellipsoid(b + facing.normalized * 0.9f * s, new Vector3(0.5f, 0.15f, 0.9f) * s, rot, 8);
    }

    static void Egg(Kit k, Vector3 b, float h, Color c, Color band)
    {
        var center = b + Vector3.up * h * 0.5f;
        k[c, false, 0.55f].Ellipsoid(center, new Vector3(0.36f, 0.5f, 0.36f) * h, Quaternion.identity, 12, 0.22f);
        k[band, false, 0.55f].Cylinder(center + Vector3.up * 0.04f * h, 0.37f * h, 0.07f * h, Quaternion.identity, 12);
        k[Pastels[(System.Array.IndexOf(Pastels, band) + 2) % Pastels.Length], false, 0.55f]
            .Cylinder(center - Vector3.up * 0.16f * h, 0.36f * h, 0.045f * h, Quaternion.identity, 12);
    }

    static void Flower(Kit k, Vector3 b, float s, Color petal)
    {
        k[new Color(0.2f, 0.55f, 0.2f)].BoxR(b + Vector3.up * 0.5f * s, new Vector3(0.12f, 1f, 0.12f) * s, Quaternion.identity);
        var top = b + Vector3.up * s;
        for (int j = 0; j < 5; j++)
        {
            float a = j * Mathf.PI * 2f / 5f;
            k[petal, false, 0.3f].Octa(top + new Vector3(Mathf.Cos(a), 0, Mathf.Sin(a)) * 0.22f * s, 0.2f * s);
        }
        k[new Color(1f, 0.85f, 0.2f)].Octa(top + Vector3.up * 0.05f * s, 0.15f * s);
    }

    static void Bunny(Kit k, Vector3 b, float s, Vector3 facing)
    {
        facing.y = 0;
        var rot = Quaternion.LookRotation(facing.normalized, Vector3.up);
        var fur = new Color(0.96f, 0.94f, 0.9f);
        var pink = new Color(1f, 0.62f, 0.74f);
        Vector3 L(float x, float y, float z) => b + rot * new Vector3(x, y, z) * s;
        k[fur, false, 0.2f].Ellipsoid(L(0, 0.95f, 0), new Vector3(0.8f, 0.95f, 0.72f) * s, rot, 10);
        k[fur, false, 0.2f].Sphere(L(0, 2.2f, 0.2f), 0.55f * s, 10);
        k[fur, false, 0.2f].Sphere(L(0, 0.5f, -0.72f), 0.25f * s, 8);
        for (int side = -1; side <= 1; side += 2)
        {
            var ear = rot * Quaternion.Euler(0, 0, -side * 12f);
            k[fur, false, 0.2f].Ellipsoid(L(side * 0.24f, 3.15f, 0.12f), new Vector3(0.17f, 0.7f, 0.11f) * s, ear, 8);
            k[pink, false, 0.2f].Ellipsoid(L(side * 0.25f, 3.12f, 0.2f), new Vector3(0.09f, 0.55f, 0.06f) * s, ear, 8);
            k[Coal].Octa(L(side * 0.2f, 2.35f, 0.68f), 0.07f * s);
            k[fur, false, 0.2f].Ellipsoid(L(side * 0.35f, 0.18f, 0.45f), new Vector3(0.22f, 0.16f, 0.38f) * s, rot, 8);
        }
        k[pink].Octa(L(0, 2.15f, 0.75f), 0.08f * s);
    }

    /// <summary>Spookje als los object (zweeft op en neer).</summary>
    static GameObject Ghost(Transform parent, Vector3 pos, float s, Vector3 facing, MatFn mat)
    {
        var go = Root(parent, "Ghost");
        go.transform.localPosition = pos;
        facing.y = 0;
        go.transform.localRotation = Quaternion.LookRotation(facing.normalized, Vector3.up);
        var k = new Kit();
        k[GhostWhite, true].Ellipsoid(new Vector3(0, 1.1f, 0) * s, new Vector3(0.5f, 0.55f, 0.5f) * s, Quaternion.identity, 10);
        k[GhostWhite, true].Cylinder(new Vector3(0, 0.62f, 0) * s, 0.5f * s, 0.9f * s, Quaternion.identity, 10);
        for (int j = 0; j < 6; j++)
        {
            float a = j * Mathf.PI / 3f;
            k[GhostWhite, true].ConeR(new Vector3(Mathf.Cos(a) * 0.36f, 0.2f, Mathf.Sin(a) * 0.36f) * s, 0.16f * s, 0.3f * s, Quaternion.Euler(180, 0, 0), 6);
        }
        k[Coal, true].Ellipsoid(new Vector3(-0.17f, 1.2f, 0.46f) * s, new Vector3(0.08f, 0.12f, 0.05f) * s, Quaternion.identity, 6);
        k[Coal, true].Ellipsoid(new Vector3(0.17f, 1.2f, 0.46f) * s, new Vector3(0.08f, 0.12f, 0.05f) * s, Quaternion.identity, 6);
        k[Coal, true].Ellipsoid(new Vector3(0, 0.95f, 0.48f) * s, new Vector3(0.1f, 0.12f, 0.05f) * s, Quaternion.identity, 6);
        k.Create(go.transform, mat);
        var bob = go.AddComponent<SeasonBob>();
        bob.amplitude = 0.12f * s;
        return go;
    }

    /// <summary>Zwerm vleermuizen die rond 'center' cirkelt.</summary>
    static void BatSwarm(Transform parent, Vector3 center, float radius, float span, int count, MatFn mat, System.Random rng)
    {
        var swarm = Root(parent, "Bats");
        swarm.transform.localPosition = center;
        var orbit = swarm.AddComponent<SeasonOrbit>();
        orbit.degreesPerSecond = 25f + (float)rng.NextDouble() * 20f;
        var m = mat("Bat", BatBlack, 0.2f, false);

        // één vleermuis bouwen, de rest kopiëren
        var proto = Root(swarm.transform, "Bat");
        var body = new MeshBuilder();
        body.Ellipsoid(Vector3.zero, new Vector3(0.12f, 0.1f, 0.25f) * span, Quaternion.identity, 6);
        body.Octa(new Vector3(0, 0.08f, 0.22f) * span, 0.08f * span);
        body.Create("Body", proto.transform, m);
        Transform Wing(int side)
        {
            var mb = new MeshBuilder();
            var tip = new Vector3(side * 0.5f, 0.06f, 0) * span;
            mb.TwoSided(new Vector3(0, 0, 0.14f) * span, tip, new Vector3(0, 0, -0.14f) * span);
            mb.TwoSided(tip, new Vector3(side * 0.3f, -0.03f, -0.16f) * span, new Vector3(0, 0, -0.14f) * span);
            return mb.Create(side < 0 ? "WingL" : "WingR", proto.transform, m).transform;
        }
        var flap = proto.AddComponent<SeasonFlap>();
        flap.left = Wing(-1);
        flap.right = Wing(1);

        for (int j = 0; j < count; j++)
        {
            float a = j * Mathf.PI * 2f / count + (float)rng.NextDouble() * 0.4f;
            float rr = radius * (0.7f + (float)rng.NextDouble() * 0.5f);
            var bat = j == 0 ? proto : Object.Instantiate(proto, swarm.transform);
            bat.transform.localPosition = new Vector3(Mathf.Sin(a) * rr, ((float)rng.NextDouble() - 0.5f) * radius * 0.4f, Mathf.Cos(a) * rr);
            bat.transform.localRotation = Quaternion.LookRotation(new Vector3(Mathf.Cos(a), 0, -Mathf.Sin(a)), Vector3.up);
        }
    }

    /// <summary>Slinger met lichtjes van a naar b, licht doorhangend. Geeft het aantal lampjes terug.</summary>
    static void LightString(Kit k, Vector3 a, Vector3 b, float sag, float spacing, float bulb, Color[] colors, Color wire, ref int n)
    {
        int count = Mathf.Max(2, Mathf.RoundToInt(Vector3.Distance(a, b) / spacing));
        Vector3 prev = a;
        for (int j = 0; j <= count; j++)
        {
            float t = j / (float)count;
            var p = Vector3.Lerp(a, b, t) - Vector3.up * sag * Mathf.Sin(t * Mathf.PI);
            if (j > 0) k[wire].Stick(prev, p, bulb * 0.25f);
            k[colors[n++ % colors.Length], true].Octa(p - Vector3.up * bulb * 0.6f, bulb);
            prev = p;
        }
    }


    // ---- toon
    static void Lollipop(Kit k, Vector3 b, float s, Color c)
    {
        k[Snow, false, 0.3f].Cylinder(b + Vector3.up * 1.6f * s, 0.12f * s, 3.2f * s, Quaternion.identity, 8);
        var head = b + Vector3.up * 4.1f * s;
        k[c, false, 0.75f].Sphere(head, 1.1f * s, 12);
        k[Snow, false, 0.75f].Cylinder(head, 1.13f * s, 0.24f * s, Quaternion.Euler(0, 0, 90), 16);
        k[Snow, false, 0.75f].Cylinder(head, 1.13f * s, 0.24f * s, Quaternion.Euler(90, 0, 0), 16);
    }

    /// <summary>Stripboek-ster ("POW!"): gele ster op een grotere rode, op een paal.</summary>
    static void Starburst(Kit k, Vector3 c, float r, Vector3 facing, float postFrom = -1f)
    {
        facing.y = 0;
        var rot = Quaternion.LookRotation(facing.normalized, Vector3.up);
        k[new Color(1f, 0.15f, 0.15f), true].Star(c - facing.normalized * 0.06f * r, r * 1.3f, rot * Quaternion.Euler(0, 0, 18));
        k[new Color(1f, 0.88f, 0.1f), true].Star(c, r, rot);
        k[Coal, true].Octa(c + facing.normalized * 0.2f * r, r * 0.12f);
        if (postFrom >= 0f)
            k[new Color(0.3f, 0.3f, 0.32f)].BoxR(new Vector3(c.x, (postFrom + c.y) / 2f, c.z) - facing.normalized * 0.15f * r,
                new Vector3(0.12f * r, c.y - postFrom, 0.12f * r), rot);
    }

    static void Balloons(Kit k, Vector3 anchor, float s, System.Random rng)
    {
        for (int j = 0; j < 3; j++)
        {
            var top = anchor + new Vector3(((float)rng.NextDouble() - 0.5f) * 1.4f, 3f + (float)rng.NextDouble() * 1.2f, ((float)rng.NextDouble() - 0.5f) * 1.4f) * s;
            k[ToonColors[rng.Next(ToonColors.Length)], false, 0.85f].Ellipsoid(top, new Vector3(0.55f, 0.68f, 0.55f) * s, Quaternion.identity, 10);
            k[Snow].Stick(anchor, top - Vector3.up * 0.68f * s, 0.025f * s);
        }
    }

    static void Cloud(Kit k, Vector3 c, float s, System.Random rng)
    {
        for (int j = 0; j < 6; j++)
        {
            var o = new Vector3(((float)rng.NextDouble() - 0.5f) * 3.2f, (float)rng.NextDouble() * 0.6f, ((float)rng.NextDouble() - 0.5f) * 1.6f) * s;
            k[Color.white, true].Sphere(c + o, (0.8f + (float)rng.NextDouble() * 0.6f) * s, 8);
        }
    }

    static void ToyBlocks(Kit k, Vector3 b, float s)
    {
        int n = 0;
        foreach (var (x, y, z, yaw) in new[] { (-0.55f, 0f, 0f, 10f), (0.55f, 0f, 0.1f, -8f), (0f, 1f, 0.05f, 25f), (0.3f, 0f, 1.1f, 40f) })
            k[ToonColors[n++ % ToonColors.Length], false, 0.4f].BoxR(b + new Vector3(x, y + 0.5f, z) * s, Vector3.one * s, Quaternion.Euler(0, yaw, 0));
    }

    // ---- woestijn
    static void Saguaro(Kit k, Vector3 b, float s, System.Random rng)
    {
        float h = (4f + (float)rng.NextDouble() * 2f) * s;
        k[Cactus, false, 0.2f].Cylinder(b + Vector3.up * h / 2f, 0.38f * s, h, Quaternion.identity, 10);
        k[Cactus, false, 0.2f].Sphere(b + Vector3.up * h, 0.38f * s, 10);
        float yaw = (float)rng.NextDouble() * 360f;
        var R = Quaternion.Euler(0, yaw, 0) * Vector3.right;
        for (int side = -1; side <= 1; side += 2)
        {
            if (rng.NextDouble() < 0.25) continue;
            float y1 = h * (0.35f + (float)rng.NextDouble() * 0.25f);
            var elbow = b + Vector3.up * y1 + R * side * 0.95f * s;
            k[Cactus, false, 0.2f].Cylinder(b + Vector3.up * y1 + R * side * 0.5f * s, 0.26f * s, 0.95f * s,
                Quaternion.FromToRotation(Vector3.up, R), 8);
            float up = (1.1f + (float)rng.NextDouble() * 0.9f) * s;
            k[Cactus, false, 0.2f].Cylinder(elbow + Vector3.up * up / 2f, 0.26f * s, up, Quaternion.identity, 8);
            k[Cactus, false, 0.2f].Sphere(elbow + Vector3.up * up, 0.26f * s, 8);
            k[Cactus, false, 0.2f].Sphere(elbow, 0.26f * s, 8);
        }
    }

    static void Mesa(Kit k, Vector3 c, float r, float h, float yaw)
    {
        var rot = Quaternion.Euler(0, yaw, 0);
        k[RedRock, false, 0.1f].Cylinder(c + Vector3.up * h / 2f, r, h, rot, 9);
        k[RedRockDark, false, 0.1f].Cylinder(c + Vector3.up * h * 0.62f, r * 1.01f, h * 0.08f, rot, 9);
        k[RedRockDark, false, 0.1f].Cylinder(c + Vector3.up * h * 0.3f, r * 1.015f, h * 0.05f, rot, 9);
        k[RedRock, false, 0.1f].Cylinder(c + Vector3.up * h * 0.06f, r * 1.25f, h * 0.12f, rot * Quaternion.Euler(0, 20, 0), 9);
    }

    static void RoadSign(Kit k, Vector3 b, float s, Vector3 facing)
    {
        facing.y = 0;
        var rot = Quaternion.LookRotation(facing.normalized, Vector3.up);
        k[new Color(0.6f, 0.6f, 0.62f), false, 0.5f].BoxR(b + Vector3.up * 1.2f * s, new Vector3(0.1f, 2.4f, 0.1f) * s, rot);
        var c = b + Vector3.up * 2.5f * s + facing.normalized * 0.07f * s;
        k[Coal].BoxR(c, new Vector3(1.0f, 1.0f, 0.05f) * s, rot * Quaternion.Euler(0, 0, 45));
        k[new Color(1f, 0.8f, 0.1f), false, 0.5f].BoxR(c + facing.normalized * 0.03f * s, new Vector3(0.88f, 0.88f, 0.05f) * s, rot * Quaternion.Euler(0, 0, 45));
        k[Coal].BoxR(c + facing.normalized * 0.06f * s, new Vector3(0.1f, 0.42f, 0.02f) * s, rot * Quaternion.Euler(0, 0, -30));
    }

    static void GasStation(Kit k, Vector3 pos, Vector3 toTrack)
    {
        toTrack.y = 0;
        var rot = Quaternion.LookRotation(toTrack.normalized, Vector3.up);
        var back = -toTrack.normalized;
        var white = new Color(0.93f, 0.9f, 0.84f);
        var red = new Color(0.8f, 0.12f, 0.1f);
        k[white, false, 0.3f].BoxR(pos + back * 7f + Vector3.up * 2f, new Vector3(10f, 4f, 6f), rot);
        k[red].BoxR(pos + back * 7f + Vector3.up * 4.2f, new Vector3(10.4f, 0.5f, 6.4f), rot);
        k[new Color(0.15f, 0.25f, 0.35f), false, 0.8f].BoxR(pos + back * 3.95f + Vector3.up * 1.6f, new Vector3(4f, 2f, 0.1f), rot);
        k[red].BoxR(pos + Vector3.up * 4.4f, new Vector3(9f, 0.5f, 5f), rot);
        var R = Vector3.Cross(Vector3.up, toTrack.normalized);
        foreach (int sx in new[] { -1, 1 })
            foreach (int sz in new[] { -1, 1 })
                k[white].BoxR(pos + R * sx * 4f + toTrack.normalized * sz * 2f + Vector3.up * 2.1f, new Vector3(0.3f, 4.2f, 0.3f), rot);
        foreach (int sx in new[] { -1, 1 })
            k[red, false, 0.5f].BoxR(pos + R * sx * 1.6f + Vector3.up * 0.75f, new Vector3(0.7f, 1.5f, 0.5f), rot);
        var pole = pos + R * 6.5f;
        k[new Color(0.5f, 0.5f, 0.52f)].BoxR(pole + Vector3.up * 3.5f, new Vector3(0.25f, 7f, 0.25f), rot);
        k[new Color(1f, 0.8f, 0.1f), true].Cylinder(pole + Vector3.up * 7.6f, 1.3f, 0.2f, rot * Quaternion.Euler(90, 0, 0), 16);
        k[red, true].Cylinder(pole + Vector3.up * 7.6f, 0.9f, 0.24f, rot * Quaternion.Euler(90, 0, 0), 16);
    }

    static GameObject Tumbleweed(Transform parent, Vector3 pos, Vector3 dir, float r, float distance, MatFn mat, System.Random rng)
    {
        var go = Root(parent, "Tumbleweed");
        go.transform.localPosition = pos;
        // een bol van gebogen takjes (bogen over de bol, in verschillende bruintinten) + een warrige kern
        var browns = new[] { new Color(0.42f, 0.31f, 0.18f), Weed, new Color(0.68f, 0.53f, 0.33f) };
        var mbs = new[] { new MeshBuilder(), new MeshBuilder(), new MeshBuilder() };
        for (int j = 0; j < 46; j++)
        {
            var n = Random3(rng);
            var u = Vector3.Cross(n, Mathf.Abs(n.y) < 0.9f ? Vector3.up : Vector3.right).normalized;
            var v = Vector3.Cross(n, u);
            float rr = r * (0.62f + (float)rng.NextDouble() * 0.38f);
            float a0 = (float)rng.NextDouble() * Mathf.PI * 2f;
            float span = Mathf.Deg2Rad * (70f + (float)rng.NextDouble() * 110f);
            var mb = mbs[rng.Next(3)];
            Vector3 prev = (Mathf.Cos(a0) * u + Mathf.Sin(a0) * v) * rr;
            for (int k = 1; k <= 7; k++)
            {
                float a = a0 + span * k / 7f;
                float wob = 1f + ((float)rng.NextDouble() - 0.5f) * 0.12f;
                var p = (Mathf.Cos(a) * u + Mathf.Sin(a) * v) * rr * wob;
                mb.Stick(prev, p, r * (0.028f + (float)rng.NextDouble() * 0.02f));
                prev = p;
            }
        }
        for (int j = 0; j < 22; j++)
            mbs[0].Stick(Random3(rng) * r * 0.5f * (float)rng.NextDouble(), Random3(rng) * r * 0.75f, r * 0.03f);
        for (int c = 0; c < 3; c++) mbs[c].Create("Weed" + c, go.transform, mat("Weed" + c, browns[c], 0.1f, false));
        var tw = go.AddComponent<SeasonTumble>();
        dir.y = 0;
        tw.direction = dir.normalized;
        tw.distance = distance;
        tw.radius = r;
        tw.speed = r * 6f;
        return go;
    }

    static Vector3 Random3(System.Random rng)
    {
        var v = new Vector3((float)rng.NextDouble() - 0.5f, (float)rng.NextDouble() - 0.5f, (float)rng.NextDouble() - 0.5f);
        return v.sqrMagnitude < 1e-6f ? Vector3.up : v.normalized;
    }


    // ================================================================== tribunes en publiek

    static readonly Color[] Skins = { new(0.96f, 0.8f, 0.66f), new(0.86f, 0.66f, 0.5f), new(0.64f, 0.45f, 0.32f), new(0.42f, 0.29f, 0.2f), new(0.98f, 0.86f, 0.74f) };
    static readonly Color[] Hair = { new(0.1f, 0.07f, 0.05f), new(0.35f, 0.22f, 0.1f), new(0.85f, 0.7f, 0.35f), new(0.55f, 0.25f, 0.1f), new(0.5f, 0.5f, 0.5f) };

    static Color[] Palette(string theme) => theme switch
    {
        Season.Christmas => new[] { new Color(0.8f, 0.08f, 0.1f), new Color(0.1f, 0.5f, 0.2f), new Color(0.95f, 0.95f, 0.95f), new Color(0.9f, 0.75f, 0.2f) },
        Season.Halloween => new[] { new Color(0.95f, 0.45f, 0.05f), new Color(0.4f, 0.12f, 0.55f), new Color(0.08f, 0.08f, 0.1f), new Color(0.3f, 0.6f, 0.2f) },
        Season.Easter => Pastels,
        Season.Toon => ToonColors,
        Season.Desert => new[] { new Color(0.55f, 0.35f, 0.2f), new Color(0.25f, 0.35f, 0.55f), new Color(0.7f, 0.15f, 0.12f), new Color(0.85f, 0.75f, 0.55f), new Color(0.3f, 0.25f, 0.2f) },
        Season.Cars => new[] { new Color(0.85f, 0.1f, 0.08f), new Color(0.98f, 0.8f, 0.1f), new Color(0.15f, 0.4f, 0.85f), new Color(0.1f, 0.6f, 0.3f), new Color(0.95f, 0.95f, 0.95f), new Color(0.15f, 0.15f, 0.18f) },
        _ => new[] { new Color(0.85f, 0.1f, 0.1f), new Color(0.95f, 0.95f, 0.95f), new Color(0.1f, 0.2f, 0.6f), new Color(0.95f, 0.75f, 0.1f), new Color(0.1f, 0.1f, 0.1f), new Color(0.95f, 0.45f, 0.05f), new Color(0.2f, 0.55f, 0.25f) },
    };

    static void StandStyle(LiveTrack lt, string theme)
    {
        Color? stand = null, roof = null;
        switch (theme)
        {
            case Season.Christmas: stand = new Color(0.93f, 0.95f, 0.98f); roof = new Color(0.1f, 0.45f, 0.2f); break;
            case Season.Halloween: stand = new Color(0.24f, 0.21f, 0.27f); roof = new Color(0.35f, 0.12f, 0.5f); break;
            case Season.Easter: stand = new Color(0.97f, 0.94f, 0.88f); roof = new Color(1f, 0.68f, 0.8f); break;
            case Season.Toon: stand = new Color(0.35f, 0.65f, 1f); roof = new Color(1f, 0.85f, 0.1f); break;
            case Season.Desert: stand = new Color(0.55f, 0.38f, 0.22f); roof = new Color(0.86f, 0.73f, 0.5f); break;
            case Season.Cars: stand = new Color(0.55f, 0.55f, 0.58f); roof = new Color(0.85f, 0.12f, 0.08f); break;
        }
        lt.StandStyle(stand, roof, CrowdTexture(theme));
    }

    static readonly Dictionary<string, Texture2D> crowdTex = new();

    /// <summary>Textuur voor de achterste rijen: gekleurde "mensjes" in de kleuren van het thema.</summary>
    static Texture2D CrowdTexture(string theme)
    {
        if (crowdTex.TryGetValue(theme, out var t) && t != null) return t;
        const int S = 128;
        t = new Texture2D(S, S, TextureFormat.RGBA32, true) { name = "Crowd_" + theme, wrapMode = TextureWrapMode.Repeat, filterMode = FilterMode.Bilinear };
        var px = new Color32[S * S];
        var rng = new System.Random(4);
        var shirts = Palette(theme);
        var seat = theme == Season.Desert ? new Color(0.45f, 0.3f, 0.18f) : new Color(0.3f, 0.3f, 0.33f);
        for (int i = 0; i < px.Length; i++) px[i] = seat;
        for (int y = 0; y < S; y += 4)
            for (int x = 0; x < S; x += 3)
            {
                if (rng.NextDouble() < 0.15) continue;
                var c = shirts[rng.Next(shirts.Length)];
                var head = theme == Season.Cars ? c * 0.7f : (theme == Season.Toon ? Color.white : Skins[rng.Next(Skins.Length)]);
                for (int dy = 0; dy < 3; dy++)
                    for (int dx = 0; dx < 2; dx++)
                        px[(y + dy) % S * S + (x + dx) % S] = dy == 2 ? head : c;
            }
        t.SetPixels32(px);
        t.Apply(true);
        crowdTex[theme] = t;
        return t;
    }

    /// <summary>Volle tribunes: op alle 8 rijen 3D-publiek (achteraan eenvoudiger figuurtjes).
    /// Elke rij is één mesh met een kleurenpalet en wipt op en neer (juichen), telkens wat later dan de rij ervoor.</summary>
    static void Crowd(LiveTrack lt, Transform root, RaceWorld art, System.Random rng, string theme)
    {
        if (lt.Stands.Count == 0) return;
        const int rows = LiveTrack.StandRows;
        var kits = new Kit[rows];
        for (int r = 0; r < rows; r++) kits[r] = new Kit();
        var shirts = Palette(theme);
        foreach (var st in lt.Stands)
        {
            var f = -st.r;          // gezicht naar de baan
            var side = st.d;
            for (int row = 0; row < rows; row++)
            {
                var top = LiveTrack.RowTop(st, row) - st.r * 0.25f;
                for (float x = -st.len / 2f + 0.6f; x <= st.len / 2f - 0.6f; x += 0.8f)
                {
                    if (rng.NextDouble() < 0.08) continue;   // hier en daar een lege plaats
                    var p = top + side * (x + ((float)rng.NextDouble() - 0.5f) * 0.18f);
                    Spectator(kits[row], p, f, side, rng, theme, shirts, row >= 3);
                }
            }
        }
        // per rij één mesh met een kleurenpalet (= één draw call per rij), die op en neer wipt (juichen)
        for (int row = 0; row < rows; row++)
        {
            var grp = Root(root, "CrowdRow" + row);
            kits[row].CreateMerged("Crowd" + row, grp.transform, tex => art.Lit("CrowdPalette", tex, Color.white, 0.25f));
            var cheer = grp.AddComponent<SeasonCheer>();
            cheer.phase = row * 0.7f;
            cheer.amplitude = theme == Season.Cars ? 0.04f : 0.08f;
        }
    }

    static void Spectator(Kit k, Vector3 p, Vector3 f, Vector3 side, System.Random rng, string theme, Color[] shirts, bool simple = false)
    {
        double r = rng.NextDouble();
        Color shirt = shirts[rng.Next(shirts.Length)];
        if (simple && theme != Season.Cars && theme != Season.Toon)
        {
            // achterste rijen: lijf + hoofd (+ hoed/muts als kleurvlek), zie je van op de baan toch niet in detail
            var rot = Quaternion.LookRotation(f, Vector3.up);
            Color body = theme switch
            {
                Season.Halloween => r < 0.35 ? GhostWhite : (r < 0.65 ? new Color(0.18f, 0.14f, 0.1f) : shirt),
                Season.Easter => r < 0.55 ? new Color(0.96f, 0.94f, 0.9f) : (r < 0.85 ? new Color(1f, 0.88f, 0.2f) : shirt),
                _ => shirt,
            };
            k[body, false, 0.2f].BoxR(p + Vector3.up * 0.3f, new Vector3(0.42f, 0.56f, 0.26f), rot);
            Color head = theme switch
            {
                Season.Halloween => r < 0.35 ? GhostWhite : (r < 0.65 ? Pumpkin : Skins[rng.Next(Skins.Length)]),
                Season.Easter => body,
                Season.Christmas => r < 0.12 ? Snow : Skins[rng.Next(Skins.Length)],
                _ => Skins[rng.Next(Skins.Length)],
            };
            k[head, false, 0.3f].Octa(p + Vector3.up * 0.74f, 0.15f);
            Color? hat = theme switch
            {
                Season.Christmas => r < 0.6 ? new Color(0.85f, 0.08f, 0.1f) : (Color?)null,
                Season.Desert => new Color(0.45f, 0.3f, 0.15f),
                Season.Halloween => r >= 0.65 ? new Color(0.07f, 0.05f, 0.09f) : (Color?)null,
                _ => (Color?)null,
            };
            if (hat.HasValue) k[hat.Value, false, 0.2f].BoxR(p + Vector3.up * 0.9f, new Vector3(0.3f, 0.08f, 0.3f), rot);
            else if (theme == Season.Easter && r < 0.55)
                k[body, false, 0.2f].BoxR(p + Vector3.up * 0.98f, new Vector3(0.14f, 0.3f, 0.04f), rot);
            return;
        }
        switch (theme)
        {
            case Season.Christmas:
                if (r < 0.12) { MiniSnowman(k, p, f); return; }
                Person(k, p, f, side, rng, shirt, r < 0.6 ? 2 : (r < 0.82 ? 3 : 0));
                return;
            case Season.Halloween:
                if (r < 0.35) { MiniGhost(k, p, f, side); return; }
                if (r < 0.65) { PumpkinHead(k, p, f, side); return; }
                Person(k, p, f, side, rng, rng.Next(2) == 0 ? new Color(0.35f, 0.1f, 0.5f) : new Color(0.08f, 0.08f, 0.1f), 4);
                return;
            case Season.Easter:
                if (r < 0.55) { MiniBunny(k, p, f, side, rng); return; }
                if (r < 0.85) { Chick(k, p, f); return; }
                Person(k, p, f, side, rng, shirt, 0);
                return;
            case Season.Toon:
                ToonFigure(k, p, f, side, rng, shirt);
                return;
            case Season.Desert:
                Person(k, p, f, side, rng, shirt, r < 0.85 ? 1 : 0);
                return;
            case Season.Cars:
                MiniCar(k, p, f, side, shirt);
                return;
            default:
                Person(k, p, f, side, rng, shirt, 0);
                return;
        }
    }

    /// <summary>Mensje: lijf, hoofd, haar of hoed, soms de armen in de lucht.
    /// hat: 0 geen, 1 cowboyhoed, 2 kerstmuts, 3 elfenmuts, 4 heksenhoed.</summary>
    static void Person(Kit k, Vector3 p, Vector3 f, Vector3 side, System.Random rng, Color shirt, int hat)
    {
        var rot = Quaternion.LookRotation(f, Vector3.up);
        var up = Vector3.up;
        k[shirt, false, 0.2f].BoxR(p + up * 0.3f, new Vector3(0.42f, 0.56f, 0.26f), rot);
        var head = p + up * 0.74f;
        k[Skins[rng.Next(Skins.Length)], false, 0.3f].Octa(head, 0.15f);
        if (rng.NextDouble() < 0.35)
            for (int s = -1; s <= 1; s += 2)
                k[shirt, false, 0.2f].Stick(p + up * 0.52f + side * s * 0.2f, p + up * 0.98f + side * s * 0.3f, 0.08f);
        switch (hat)
        {
            case 1:
                var brown = rng.Next(2) == 0 ? new Color(0.45f, 0.3f, 0.15f) : new Color(0.2f, 0.15f, 0.1f);
                k[brown, false, 0.2f].Cylinder(head + up * 0.12f, 0.25f, 0.03f, rot, 8);
                k[brown, false, 0.2f].BoxR(head + up * 0.2f, new Vector3(0.2f, 0.13f, 0.22f), rot);
                break;
            case 2:
            case 3:
                var c = hat == 2 ? new Color(0.85f, 0.08f, 0.1f) : new Color(0.1f, 0.55f, 0.2f);
                k[c, false, 0.3f].ConeR(head + up * 0.08f, 0.15f, 0.3f, Quaternion.Euler(0, 0, 0) * Quaternion.AngleAxis(-15f, side), 8);
                k[Snow].Octa(head + up * 0.36f - f * 0.07f, 0.05f);
                k[Snow].Cylinder(head + up * 0.08f, 0.16f, 0.05f, rot, 8);
                break;
            case 4:
                var black = new Color(0.07f, 0.05f, 0.09f);
                k[black, false, 0.3f].Cylinder(head + up * 0.12f, 0.24f, 0.02f, rot, 8);
                k[black, false, 0.3f].ConeR(head + up * 0.12f, 0.13f, 0.38f, Quaternion.AngleAxis(-12f, side), 8);
                break;
            default:
                k[Hair[rng.Next(Hair.Length)], false, 0.2f].BoxR(head + up * 0.1f - f * 0.03f, new Vector3(0.26f, 0.08f, 0.26f), rot);
                break;
        }
    }

    static void MiniSnowman(Kit k, Vector3 p, Vector3 f)
    {
        k[Snow, false, 0.2f].Octa(p + Vector3.up * 0.25f, 0.26f);
        k[Snow, false, 0.2f].Octa(p + Vector3.up * 0.62f, 0.18f);
        k[Snow, false, 0.2f].Octa(p + Vector3.up * 0.88f, 0.13f);
        k[Carrot].ConeR(p + Vector3.up * 0.88f + f * 0.1f, 0.03f, 0.14f, Quaternion.FromToRotation(Vector3.up, f), 5);
        k[Coal].Cylinder(p + Vector3.up * 1.05f, 0.1f, 0.12f, Quaternion.identity, 6);
    }

    static void MiniGhost(Kit k, Vector3 p, Vector3 f, Vector3 side)
    {
        k[GhostWhite, true].ConeR(p, 0.3f, 0.75f, Quaternion.identity, 8);
        k[GhostWhite, true].Ellipsoid(p + Vector3.up * 0.72f, new Vector3(0.2f, 0.22f, 0.2f), Quaternion.identity, 6);
        for (int s = -1; s <= 1; s += 2) k[Coal, true].Octa(p + Vector3.up * 0.76f + f * 0.18f + side * s * 0.07f, 0.04f);
    }

    static void PumpkinHead(Kit k, Vector3 p, Vector3 f, Vector3 side)
    {
        var rot = Quaternion.LookRotation(f, Vector3.up);
        k[new Color(0.18f, 0.14f, 0.1f), false, 0.2f].BoxR(p + Vector3.up * 0.3f, new Vector3(0.42f, 0.56f, 0.26f), rot);
        k[Pumpkin, false, 0.4f].Ellipsoid(p + Vector3.up * 0.76f, new Vector3(0.22f, 0.17f, 0.2f), rot, 8);
        for (int s = -1; s <= 1; s += 2) k[PumpkinFace, true].Octa(p + Vector3.up * 0.8f + f * 0.18f + side * s * 0.08f, 0.045f);
        k[PumpkinFace, true].BoxR(p + Vector3.up * 0.7f + f * 0.18f, new Vector3(0.16f, 0.03f, 0.03f), rot);
    }

    static void MiniBunny(Kit k, Vector3 p, Vector3 f, Vector3 side, System.Random rng)
    {
        var fur = new[] { new Color(0.96f, 0.94f, 0.9f), new Color(0.62f, 0.45f, 0.3f), new Color(0.6f, 0.6f, 0.62f) }[rng.Next(3)];
        k[fur, false, 0.2f].Ellipsoid(p + Vector3.up * 0.3f, new Vector3(0.22f, 0.3f, 0.2f), Quaternion.identity, 8);
        k[fur, false, 0.2f].Octa(p + Vector3.up * 0.66f, 0.15f);
        for (int s = -1; s <= 1; s += 2)
            k[fur, false, 0.2f].BoxR(p + Vector3.up * 0.92f + side * s * 0.06f, new Vector3(0.06f, 0.32f, 0.04f), Quaternion.AngleAxis(s * 8f, f));
        k[new Color(1f, 0.6f, 0.72f)].Octa(p + Vector3.up * 0.64f + f * 0.14f, 0.03f);
    }

    static void Chick(Kit k, Vector3 p, Vector3 f)
    {
        var yellow = new Color(1f, 0.88f, 0.2f);
        k[yellow, false, 0.3f].Octa(p + Vector3.up * 0.24f, 0.24f);
        k[yellow, false, 0.3f].Octa(p + Vector3.up * 0.55f, 0.16f);
        k[Carrot].ConeR(p + Vector3.up * 0.55f + f * 0.12f, 0.04f, 0.1f, Quaternion.FromToRotation(Vector3.up, f), 5);
    }

    /// <summary>Eigen toonfiguurtje: boonvorm in een felle kleur met grote ogen.</summary>
    static void ToonFigure(Kit k, Vector3 p, Vector3 f, Vector3 side, System.Random rng, Color c)
    {
        k[c, false, 0.6f].Ellipsoid(p + Vector3.up * 0.42f, new Vector3(0.25f, 0.42f, 0.22f), Quaternion.identity, 8);
        for (int s = -1; s <= 1; s += 2)
        {
            var eye = p + Vector3.up * 0.6f + f * 0.19f + side * s * 0.09f;
            k[Color.white, true].Octa(eye, 0.085f);
            k[Coal, true].Octa(eye + f * 0.06f, 0.04f);
        }
        k[Coal, true].BoxR(p + Vector3.up * 0.42f + f * 0.21f, new Vector3(0.12f, 0.025f, 0.02f), Quaternion.LookRotation(f, Vector3.up));
        if (rng.NextDouble() < 0.4)
        {
            var tip = p + Vector3.up * 1.05f + side * ((float)rng.NextDouble() - 0.5f) * 0.2f;
            k[c, false, 0.6f].Stick(p + Vector3.up * 0.8f, tip, 0.03f);
            k[ToonColors[rng.Next(ToonColors.Length)], true].Octa(tip, 0.06f);
        }
    }

    /// <summary>Autootje als toeschouwer (thema Cars): kijkt met de neus naar de baan.</summary>
    static void MiniCar(Kit k, Vector3 p, Vector3 f, Vector3 side, Color c)
    {
        var rot = Quaternion.LookRotation(f, Vector3.up);
        k[c, false, 0.7f].BoxR(p + Vector3.up * 0.16f, new Vector3(0.48f, 0.16f, 0.85f), rot);
        k[c * 0.85f, false, 0.7f].BoxR(p + Vector3.up * 0.3f - f * 0.06f, new Vector3(0.4f, 0.13f, 0.42f), rot);
        k[new Color(0.12f, 0.16f, 0.2f), false, 0.9f].BoxR(p + Vector3.up * 0.3f + f * 0.155f, new Vector3(0.36f, 0.1f, 0.02f), rot);
        for (int s = -1; s <= 1; s += 2)
            for (int a = -1; a <= 1; a += 2)
                k[Coal].BoxR(p + Vector3.up * 0.08f + side * s * 0.25f + f * a * 0.27f, new Vector3(0.06f, 0.16f, 0.16f), rot);
        for (int s = -1; s <= 1; s += 2)
            k[new Color(1f, 0.95f, 0.7f), true].BoxR(p + Vector3.up * 0.18f + f * 0.43f + side * s * 0.15f, new Vector3(0.09f, 0.05f, 0.02f), rot);
    }

    // ---- Cars: racefestival in de woestijn
    static void TrackCars(LiveTrack lt, Kit k, Transform root, MatFn mat, System.Random rng)
    {
        lt.SeasonLook(SandTexture(), new Color(1f, 0.93f, 0.86f), new Color(0.42f, 0.45f, 0.25f));
        Mesas(lt, k, rng, 9);
        var red = new Color(0.85f, 0.1f, 0.08f);
        var yellow = new Color(0.98f, 0.8f, 0.1f);
        // dambordvlaggen op palen
        foreach (var (pos, to, _) in Along(lt, 60f, 2.5f, 60f, 0, 0f, 2f))
        {
            var rot = Quaternion.LookRotation(Vector3.Cross(Vector3.up, to), Vector3.up);
            k[new Color(0.6f, 0.6f, 0.62f), false, 0.5f].BoxR(pos + Vector3.up * 2.5f, new Vector3(0.1f, 5f, 0.1f), Quaternion.identity);
            for (int y = 0; y < 4; y++)
                for (int x = 0; x < 6; x++)
                    k[(x + y) % 2 == 0 ? Coal : Snow, false, 0.3f].BoxR(pos + Vector3.up * (4.9f - y * 0.3f) + rot * Vector3.forward * (0.2f + x * 0.3f),
                        new Vector3(0.02f, 0.3f, 0.3f), rot);
        }
        // bandenstapels rood/wit
        foreach (var (pos, to, _) in Along(lt, 45f, 1.4f, 30f, 0, 20f, 1f))
            for (int j = 0; j < 4; j++)
                k[j % 2 == 0 ? red : Snow, false, 0.2f].Cylinder(pos + Vector3.up * (0.14f + j * 0.27f), 0.42f, 0.26f, Quaternion.identity, 12);
        // spandoeken rood/geel bij de start
        foreach (var (pos, to) in NearStart(lt, 2f, 25f, -25f, 55f, -55f))
        {
            var along = Vector3.Cross(to, Vector3.up).normalized;
            var rot = Quaternion.LookRotation(to, Vector3.up);
            for (int s = -1; s <= 1; s += 2)
                k[new Color(0.5f, 0.5f, 0.52f)].BoxR(pos + along * s * 4f + Vector3.up * 1.5f, new Vector3(0.12f, 3f, 0.12f), Quaternion.identity);
            for (int j = 0; j < 8; j++)
                k[j % 2 == 0 ? red : yellow, false, 0.3f].BoxR(pos + along * (-3.5f + j) + Vector3.up * 2.4f, new Vector3(1f, 1.1f, 0.05f), rot);
        }
    }

    // ================================================================== deeltjes (sneeuw, bloesem, vonkjes)

    static ParticleSystem Particles(Transform parent, string name, Material mat, Vector3 localPos, Vector3 box, int max,
        float life, Vector2 size, Vector2 fall, float drift, bool world)
    {
        var go = Root(parent, name);
        go.transform.localPosition = localPos;
        var ps = go.AddComponent<ParticleSystem>();
        ps.Stop(true, ParticleSystemStopBehavior.StopEmittingAndClear);
        var main = ps.main;
        main.loop = true;
        main.prewarm = true;
        main.startLifetime = life;
        main.startSpeed = 0f;
        main.startSize = new ParticleSystem.MinMaxCurve(size.x, size.y);
        main.startRotation = new ParticleSystem.MinMaxCurve(0f, Mathf.PI * 2f);
        main.maxParticles = max;
        main.gravityModifier = 0f;
        main.simulationSpace = world ? ParticleSystemSimulationSpace.World : ParticleSystemSimulationSpace.Local;
        main.scalingMode = ParticleSystemScalingMode.Hierarchy;
        var em = ps.emission;
        em.rateOverTime = max / life;
        var sh = ps.shape;
        sh.shapeType = ParticleSystemShapeType.Box;
        sh.scale = box;
        var vel = ps.velocityOverLifetime;
        vel.enabled = true;
        vel.space = ParticleSystemSimulationSpace.Local;
        vel.x = new ParticleSystem.MinMaxCurve(-drift, drift);
        vel.y = new ParticleSystem.MinMaxCurve(-fall.y, -fall.x);
        vel.z = new ParticleSystem.MinMaxCurve(-drift, drift);
        var r = go.GetComponent<ParticleSystemRenderer>();
        r.sharedMaterial = mat;
        r.renderMode = ParticleSystemRenderMode.Billboard;
        r.shadowCastingMode = UnityEngine.Rendering.ShadowCastingMode.Off;
        r.receiveShadows = false;
        ps.Play();
        return ps;
    }

    // ================================================================== live-circuit

    /// <summary>Zet het thema op het circuit (bouwt de versiering één keer per thema).</summary>
    public static void ApplyTrack(LiveTrack lt, RaceWorld art, string theme)
    {
        if (lt == null || lt.seasonTheme == theme) return;
        if (lt.seasonRoot != null) Object.Destroy(lt.seasonRoot);
        lt.seasonRoot = null;
        lt.seasonTheme = theme;
        lt.ResetSeasonLook();

        float t0 = Time.realtimeSinceStartup;
        var root = Root(lt.transform, "Season_" + theme);
        lt.seasonRoot = root;
        MatFn mat = (n, c, s, glow) => glow ? art.Unlit(n, c) : art.Lit(n, null, c, s);
        var rng = new System.Random((lt.TrackId ?? "x").GetHashCode() ^ theme.GetHashCode());
        // tribunes in de stijl van het thema, met publiek (ook zonder thema: gewone mensen)
        StandStyle(lt, theme);
        Crowd(lt, root.transform, art, rng, theme);
        var k = new Kit();
        switch (theme)
        {
            case Season.Christmas: TrackChristmas(lt, k, root.transform, mat, rng); break;
            case Season.Halloween: TrackHalloween(lt, k, root.transform, mat, rng); break;
            case Season.Easter: TrackEaster(lt, k, root.transform, mat, rng); break;
            case Season.Toon: TrackToon(lt, k, root.transform, mat, rng); break;
            case Season.Desert: TrackDesert(lt, k, root.transform, mat, rng); break;
            case Season.Cars: TrackCars(lt, k, root.transform, mat, rng); break;
        }
        k.Create(root.transform, mat);
        Debug.Log($"[Season] {theme} op '{lt.TrackId}' in {(Time.realtimeSinceStartup - t0) * 1000:0} ms");
    }

    /// <summary>Plekken naast de baan: om de 'every' meter, 'extra' meter achter de vangrail.
    /// sides: 0 = beurtelings links/rechts, 2 = beide kanten. Slaat het start/finish-stuk over.</summary>
    static IEnumerable<(Vector3 pos, Vector3 toTrack, int i)> Along(LiveTrack lt, float every, float extra, float skipStart,
        int sides, float phase = 0f, float clearance = 1.5f)
    {
        var path = lt.Path;
        float next = phase;
        int count = 0;
        for (int i = 0; i < path.Count; i++)
        {
            if (path.arc[i] < next) continue;
            next = path.arc[i] + every;
            count++;
            float fromStart = Mathf.Min(path.arc[i], path.Length - path.arc[i]);
            if (fromStart < skipStart) continue;
            for (int sd = -1; sd <= 1; sd += 2)
            {
                if (sides == 0 && sd != (count % 2 == 0 ? 1 : -1)) continue;
                var r = path.Right(i) * sd;
                var pos = path.Point(i) + r * (lt.BarrierDistance(i, sd) + extra);
                int ni = path.Nearest(pos);
                path.ClosestOnCenter(pos, ni, out float d, out int s2);
                // niet op of vlak naast een ander stuk van het circuit (binnenkant van een haarspeld)
                if (d < lt.BarrierDistance(ni, s2) + clearance) continue;
                yield return (pos, -r, i);
            }
        }
    }

    /// <summary>Lichtjes bovenop de vangrails, om de 'every' meter.</summary>
    static void BarrierLights(LiveTrack lt, Kit k, Color[] colors, float every, float bulb)
    {
        var path = lt.Path;
        int n = 0;
        for (int sd = -1; sd <= 1; sd += 2)
        {
            float next = 0;
            for (int i = 0; i < path.Count; i++)
            {
                if (path.arc[i] < next) continue;
                next = path.arc[i] + every;
                var p = path.Point(i) + path.Right(i) * sd * lt.BarrierDistance(i, sd) + Vector3.up * (lt.BarrierHeight(i, sd) + bulb);
                k[colors[n++ % colors.Length], true].Octa(p, bulb);
            }
        }
    }

    static (Vector3 pos, Vector3 toTrack)[] NearStart(LiveTrack lt, float extra, params float[] arcs)
    {
        var list = new List<(Vector3, Vector3)>();
        var path = lt.Path;
        foreach (float a in arcs)
        {
            float s = Mathf.Repeat(a, path.Length);
            int i = 0;
            while (i < path.Count - 1 && path.arc[i] < s) i++;
            int sd = a < 0 ? -1 : 1;
            var r = path.Right(i) * sd;
            var pos = path.Point(i) + r * (lt.BarrierDistance(i, sd) + extra);
            int ni = path.Nearest(pos);
            path.ClosestOnCenter(pos, ni, out float d, out int s2);
            if (d >= lt.BarrierDistance(ni, s2) + 1f) list.Add((pos, -r));
        }
        return list.ToArray();
    }

    static void TrackChristmas(LiveTrack lt, Kit k, Transform root, MatFn mat, System.Random rng)
    {
        lt.SeasonLook(SnowTexture(), new Color(1f, 1f, 1f), new Color(0.2f, 0.34f, 0.26f));
        BarrierLights(lt, k, XmasLights, 5f, 0.13f);
        foreach (var (pos, to, _) in Along(lt, 65f, 6f, 120f, 0, 0f, 4f))
            Tree(k, pos, 0.9f + (float)rng.NextDouble() * 0.5f, rng);
        foreach (var (pos, to, _) in Along(lt, 160f, 3.5f, 120f, 0, 80f, 2.5f))
            Snowman(k, pos, 0.45f, to);
        // cadeautjes en sneeuwmannen bij de start
        var boxes = new[] { new Color(0.85f, 0.1f, 0.12f), new Color(0.1f, 0.55f, 0.25f), new Color(0.2f, 0.4f, 0.9f), Gold };
        int g = 0;
        foreach (var (pos, to) in NearStart(lt, 1.6f, 25f, -25f, 45f, -45f))
        {
            var along = Vector3.Cross(to, Vector3.up);
            Gift(k, pos, 1.1f, boxes[g % 4], g % 2 == 0 ? Gold : Snow, g * 23f);
            Gift(k, pos + along * 1.4f, 0.8f, boxes[(g + 1) % 4], Snow, g * 40f);
            Gift(k, pos - along * 1.3f + to * 0.3f, 0.6f, boxes[(g + 2) % 4], Gold, g * 11f);
            g++;
        }
    }

    static void TrackHalloween(LiveTrack lt, Kit k, Transform root, MatFn mat, System.Random rng)
    {
        lt.SeasonLook(null, new Color(0.58f, 0.52f, 0.42f), new Color(0.62f, 0.27f, 0.06f));
        BarrierLights(lt, k, SpookyLights, 6f, 0.13f);
        foreach (var (pos, to, _) in Along(lt, 30f, 2.2f, 35f, 0, 0f, 1.5f))
            JackOLantern(k, pos, 0.65f + (float)rng.NextDouble() * 0.3f, to);
        foreach (var (pos, to, _) in Along(lt, 120f, 6f, 120f, 0, 60f, 4f))
        {
            var along = Vector3.Cross(to, Vector3.up);
            int stones = 3 + rng.Next(3);
            for (int j = 0; j < stones; j++)
            {
                var p = pos + along * ((j - stones / 2f) * 2.2f) - to * (float)rng.NextDouble() * 2.5f;
                Gravestone(k, p, 0.9f + (float)rng.NextDouble() * 0.4f, to, rng.Next(4) == 0);
            }
        }
        foreach (var (pos, to, _) in Along(lt, 190f, 5f, 60f, 0, 95f, 3f))
            Ghost(root, pos + Vector3.up * (2.5f + (float)rng.NextDouble() * 2f), 1.4f, to, mat);
        // vleermuizen boven het startportaal en ergens halverwege
        var path = lt.Path;
        BatSwarm(root, path.Point(0) + Vector3.up * 13f, 9f, 1.3f, 9, mat, rng);
        int half = path.Count / 2;
        BatSwarm(root, path.Point(half) + Vector3.up * 11f, 12f, 1.3f, 8, mat, rng);
    }

    static void TrackEaster(LiveTrack lt, Kit k, Transform root, MatFn mat, System.Random rng)
    {
        lt.SeasonLook(null, new Color(1.05f, 1.12f, 1f), new Color(0.97f, 0.68f, 0.8f));   // bloesembomen
        int c = 0;
        foreach (var (pos, to, _) in Along(lt, 32f, 2.6f, 35f, 0, 0f, 2f))
        {
            Egg(k, pos, 2.4f + (float)rng.NextDouble() * 0.8f, Pastels[c % Pastels.Length], Pastels[(c + 3) % Pastels.Length]);
            c++;
        }
        foreach (var (pos, to, _) in Along(lt, 30f, 1.0f, 20f, 2, 15f, 0.8f))
        {
            var along = Vector3.Cross(to, Vector3.up);
            for (int j = 0; j < 5; j++)
            {
                var p = pos + along * ((float)rng.NextDouble() - 0.5f) * 2.4f - to * (float)rng.NextDouble() * 0.6f;
                Flower(k, p, 0.4f + (float)rng.NextDouble() * 0.2f, Pastels[rng.Next(Pastels.Length)]);
            }
        }
        // vlaggetjes langs de hele baan (paaltjes om de 16 m, wimpels ertussen)
        var path = lt.Path;
        var pole = k[Snow, false, 0.3f];
        int f = 0;
        for (int sd = -1; sd <= 1; sd += 2)
        {
            Vector3? prev = null;
            float next = 0;
            for (int i = 0; i <= path.Count; i++)
            {
                int ii = path.Wrap(i);
                float arc = i == path.Count ? path.Length : path.arc[ii];
                if (arc < next) continue;
                next = arc + 16f;
                var top = path.Point(ii) + path.Right(ii) * sd * (lt.BarrierDistance(ii, sd) + 0.4f) + Vector3.up * 2.3f;
                pole.BoxR(top - Vector3.up * 1.15f, new Vector3(0.08f, 2.3f, 0.08f), Quaternion.identity);
                if (prev is Vector3 a && Vector3.Distance(a, top) < 30f)
                {
                    int flags = Mathf.Max(2, Mathf.RoundToInt(Vector3.Distance(a, top) / 1.6f));
                    for (int j = 0; j < flags; j++)
                    {
                        float t0 = j / (float)flags, t1 = (j + 0.8f) / flags, tm = (t0 + t1) / 2f;
                        Vector3 P(float t) => Vector3.Lerp(a, top, t) - Vector3.up * 0.5f * Mathf.Sin(t * Mathf.PI);
                        k[Pastels[f++ % Pastels.Length], false, 0.3f].TwoSided(P(t0), P(t1), P(tm) - Vector3.up * 0.55f);
                    }
                }
                prev = top;
            }
        }
        foreach (var (pos, to) in NearStart(lt, 3f, 40f, -40f, 90f, -90f))
            Bunny(k, pos, 0.75f, to);
    }


    static void TrackToon(LiveTrack lt, Kit k, Transform root, MatFn mat, System.Random rng)
    {
        lt.SeasonLook(null, new Color(0.75f, 1.35f, 0.55f), new Color(0.25f, 0.9f, 0.22f));
        int c = 0;
        foreach (var (pos, to, _) in Along(lt, 45f, 5f, 110f, 0, 0f, 3f))
            Lollipop(k, pos, 0.9f + (float)rng.NextDouble() * 0.4f, ToonColors[c++ % ToonColors.Length]);
        foreach (var (pos, to, _) in Along(lt, 150f, 3.5f, 110f, 0, 70f, 2.5f))
            Starburst(k, pos + Vector3.up * 4.5f, 2.3f, to, 0f);
        foreach (var (pos, to, _) in Along(lt, 40f, 0.6f, 25f, 0, 20f, 0.5f))
            Balloons(k, pos, 1f, rng);
        // wolkjes boven het circuit
        var path = lt.Path;
        for (int j = 0; j < 14; j++)
        {
            var p = path.Point(rng.Next(path.Count));
            Cloud(k, p + new Vector3(((float)rng.NextDouble() - 0.5f) * 160f, 55f + (float)rng.NextDouble() * 35f, ((float)rng.NextDouble() - 0.5f) * 160f),
                6f + (float)rng.NextDouble() * 5f, rng);
        }
        foreach (var (pos, to) in NearStart(lt, 2.5f, 30f, -30f))
            Starburst(k, pos + Vector3.up * 5f, 2.8f, to, 0f);
    }

    static void TrackDesert(LiveTrack lt, Kit k, Transform root, MatFn mat, System.Random rng)
    {
        lt.SeasonLook(SandTexture(), Color.white, new Color(0.42f, 0.45f, 0.25f));
        foreach (var (pos, to, _) in Along(lt, 34f, 4f, 60f, 0, 0f, 3f))
            Saguaro(k, pos + Vector3.Cross(to, Vector3.up) * ((float)rng.NextDouble() - 0.5f) * 6f, 0.9f + (float)rng.NextDouble() * 0.4f, rng);
        foreach (var (pos, to, _) in Along(lt, 50f, 2f, 30f, 0, 25f, 1.5f))
        {
            float r = 0.6f + (float)rng.NextDouble() * 0.9f;
            k[rng.Next(2) == 0 ? RedRock : RedRockDark, false, 0.1f].Ellipsoid(pos + Vector3.up * r * 0.4f,
                new Vector3(r * 1.3f, r * 0.8f, r), Quaternion.Euler(0, (float)rng.NextDouble() * 180f, 0), 7);
        }
        foreach (var (pos, to, _) in Along(lt, 170f, 2f, 110f, 0, 85f, 1.5f))
            RoadSign(k, pos, 1f, to);
        foreach (var (pos, to) in NearStart(lt, 6f, 130f))
            GasStation(k, pos, to);
        Mesas(lt, k, rng, 11);
        // tuimelkruid dat over de grond rolt
        int n = 0;
        foreach (var (pos, to, _) in Along(lt, 260f, 10f, 80f, 0, 40f, 6f))
        {
            if (n++ >= 6) break;
            Tumbleweed(root, pos, Vector3.Cross(to, Vector3.up), 0.6f, 30f, mat, rng);
        }
    }

    /// <summary>Tafelbergen ver rond het circuit.</summary>
    static void Mesas(LiveTrack lt, Kit k, System.Random rng, int count)
    {
        var path = lt.Path;
        var min = new Vector3(float.MaxValue, 0, float.MaxValue);
        var max = new Vector3(float.MinValue, 0, float.MinValue);
        foreach (var p in path.points) { min = Vector3.Min(min, p); max = Vector3.Max(max, p); }
        var center = (min + max) / 2f;
        float radius = (max - min).magnitude / 2f;
        for (int j = 0; j < count; j++)
        {
            float a = j * Mathf.PI * 2f / count + (float)rng.NextDouble() * 0.4f;
            var p = center + new Vector3(Mathf.Cos(a), 0, Mathf.Sin(a)) * (radius + 160f + (float)rng.NextDouble() * 220f);
            Mesa(k, p, 35f + (float)rng.NextDouble() * 40f, 25f + (float)rng.NextDouble() * 45f, (float)rng.NextDouble() * 360f);
        }
    }

    static Texture2D sandTex;

    static Texture2D SandTexture()
    {
        if (sandTex != null) return sandTex;
        const int n = 128;
        sandTex = new Texture2D(n, n, TextureFormat.RGBA32, true) { wrapMode = TextureWrapMode.Repeat, filterMode = FilterMode.Bilinear, name = "Sand" };
        var px = new Color32[n * n];
        var rng = new System.Random(11);
        for (int y = 0; y < n; y++)
            for (int x = 0; x < n; x++)
            {
                float u = x / (float)n, v = y / (float)n;
                float ripple = Mathf.Sin((v * 9f + Mathf.PerlinNoise(u * 3f, v * 3f) * 1.5f) * Mathf.PI * 2f) * 0.5f + 0.5f;
                float l = 0.86f + ripple * 0.07f + (float)rng.NextDouble() * 0.05f;
                px[y * n + x] = new Color(l * Sand.r * 1.08f, l * Sand.g * 1.08f, l * Sand.b * 1.08f, 1f);
            }
        sandTex.SetPixels32(px);
        sandTex.Apply(true, true);
        return sandTex;
    }

    static Texture2D snowTex;

    static Texture2D SnowTexture()
    {
        if (snowTex != null) return snowTex;
        const int n = 128;
        snowTex = new Texture2D(n, n, TextureFormat.RGBA32, true) { wrapMode = TextureWrapMode.Repeat, filterMode = FilterMode.Bilinear, name = "Snow" };
        var px = new Color32[n * n];
        var rng = new System.Random(7);
        for (int y = 0; y < n; y++)
            for (int x = 0; x < n; x++)
            {
                float u = x / (float)n, v = y / (float)n;
                float big = Mathf.PerlinNoise(u * 4f + 3.1f, v * 4f + 1.7f);
                float small = (float)rng.NextDouble();
                float l = 0.86f + big * 0.1f + small * 0.04f;
                px[y * n + x] = new Color(l * 0.97f, l * 0.98f, l, 1f);
            }
        snowTex.SetPixels32(px);
        snowTex.Apply(true, true);
        return snowTex;
    }

    // ================================================================== lucht, mist, zon (live-modus)

    static Light sun;
    static Color sunColor;
    static float sunIntensity;
    static bool sunSaved;

    public static void Atmosphere(string theme, Camera cam, Color sky, Color fog)
    {
        float fogStart = 350f, fogEnd = 1500f, sunMul = 1f;
        Color sunTint = Color.white;
        switch (theme)
        {
            case Season.Christmas:
                sky = new Color(0.74f, 0.8f, 0.88f); fog = new Color(0.88f, 0.91f, 0.95f);
                fogStart = 180f; fogEnd = 1100f; sunTint = new Color(0.92f, 0.95f, 1f);
                break;
            case Season.Halloween:
                sky = new Color(0.2f, 0.1f, 0.28f); fog = new Color(0.26f, 0.14f, 0.3f);
                fogStart = 90f; fogEnd = 650f; sunMul = 0.5f; sunTint = new Color(1f, 0.62f, 0.38f);
                break;
            case Season.Easter:
                sky = new Color(0.6f, 0.8f, 0.98f); fog = new Color(0.84f, 0.9f, 0.97f);
                sunTint = new Color(1f, 0.97f, 0.9f);
                break;
            case Season.Toon:
                sky = new Color(0.35f, 0.75f, 1f); fog = new Color(0.72f, 0.9f, 1f);
                fogStart = 450f; fogEnd = 1700f; sunMul = 1.15f;
                break;
            case Season.Desert:
            case Season.Cars:
                sky = new Color(0.6f, 0.76f, 0.94f); fog = new Color(0.94f, 0.83f, 0.64f);
                fogStart = 220f; fogEnd = 1300f; sunMul = 1.15f; sunTint = new Color(1f, 0.9f, 0.75f);
                break;
        }
        if (cam != null) cam.backgroundColor = sky;
        RenderSettings.fogColor = fog;
        RenderSettings.fogStartDistance = fogStart;
        RenderSettings.fogEndDistance = fogEnd;

        if (!sunSaved)
        {
            sun = RenderSettings.sun;
            if (sun == null)
                foreach (var l in Object.FindObjectsByType<Light>(FindObjectsSortMode.None))
                    if (l.type == LightType.Directional) { sun = l; break; }
            if (sun != null) { sunColor = sun.color; sunIntensity = sun.intensity; sunSaved = true; }
        }
        if (sun != null)
        {
            sun.color = sunColor * sunTint;
            sun.intensity = sunIntensity * sunMul;
        }
    }

    public static void RestoreAtmosphere()
    {
        if (sunSaved && sun != null)
        {
            sun.color = sunColor;
            sun.intensity = sunIntensity;
        }
        sunSaved = false;
        sun = null;
    }

    /// <summary>Sneeuw (kerst), bloesem (pasen) of vonkjes (halloween) rond de racecamera.</summary>
    public static void CameraFx(string theme, Transform cam, RaceWorld art)
    {
        var old = cam.Find("SeasonFx");
        if (old != null) { old.name = "SeasonFx_old"; Object.Destroy(old.gameObject); }
        if (theme == Season.None) return;
        var root = Root(cam, "SeasonFx");
        switch (theme)
        {
            case Season.Christmas:
                Particles(root.transform, "Snow", art.Unlit("Snowflake", Snow), new Vector3(0, 16f, 25f), new Vector3(90f, 1f, 90f),
                    700, 7f, new Vector2(0.08f, 0.18f), new Vector2(2.2f, 3.5f), 0.8f, true);
                break;
            case Season.Easter:
                Particles(root.transform, "Petals", art.Unlit("Petal", new Color(1f, 0.75f, 0.85f)), new Vector3(0, 12f, 25f), new Vector3(90f, 1f, 90f),
                    250, 9f, new Vector2(0.08f, 0.14f), new Vector2(0.8f, 1.6f), 1.2f, true);
                break;
            case Season.Desert:
            case Season.Cars:
                Particles(root.transform, "Dust", art.Unlit("Dust", Sand), new Vector3(0, 2f, 25f), new Vector3(80f, 3f, 80f),
                    220, 5f, new Vector2(0.04f, 0.09f), new Vector2(-0.3f, 0.3f), 3f, true);
                break;
            case Season.Halloween:
                Particles(root.transform, "Embers", art.Unlit("Ember", new Color(1f, 0.55f, 0.1f)), new Vector3(0, 1f, 25f), new Vector3(80f, 1f, 80f),
                    160, 6f, new Vector2(0.05f, 0.1f), new Vector2(-1.2f, -0.4f), 0.6f, true);
                break;
        }
    }

    // ================================================================== mini-garage op de print

    /// <summary>Bouwt de versiering van de mini-garage (coördinaten in meter, zie GarageDiorama: vloer 0,32 × 0,40).</summary>
    public static GameObject BuildGarage(Transform parent, MatFn mat, string theme)
    {
        if (theme == Season.None) return null;
        var root = Root(parent, "Season_" + theme);
        var k = new Kit();
        var rng = new System.Random(theme.GetHashCode());
        const float z0 = -0.2f, wallZ = -0.193f, wallTop = 0.138f;
        var front = Vector3.forward;   // de camera kijkt meestal van voren (+Z)
        int n = 0;
        switch (theme)
        {
            case Season.Christmas:
            {
                Tree(k, new Vector3(-0.125f, 0, 0.135f), 0.0105f, rng);
                Gift(k, new Vector3(-0.094f, 0, 0.168f), 0.018f, new Color(0.85f, 0.1f, 0.12f), Gold, 20f);
                Gift(k, new Vector3(-0.142f, 0, 0.172f), 0.013f, new Color(0.1f, 0.55f, 0.25f), new Color(0.85f, 0.1f, 0.12f), -15f);
                Gift(k, new Vector3(-0.1f, 0, 0.11f), 0.011f, new Color(0.2f, 0.4f, 0.9f), Snow, 40f);
                Snowman(k, new Vector3(0.132f, 0, 0.065f), 0.011f, front);
                LightString(k, new Vector3(-0.155f, wallTop, wallZ), new Vector3(0, wallTop, wallZ), 0.018f, 0.011f, 0.0022f, XmasLights, new Color(0.1f, 0.25f, 0.12f), ref n);
                LightString(k, new Vector3(0, wallTop, wallZ), new Vector3(0.155f, wallTop, wallZ), 0.018f, 0.011f, 0.0022f, XmasLights, new Color(0.1f, 0.25f, 0.12f), ref n);
                // sneeuwhoopjes in de hoeken
                k[Snow, false, 0.2f].Ellipsoid(new Vector3(-0.15f, 0, z0 + 0.012f), new Vector3(0.025f, 0.007f, 0.014f), Quaternion.identity, 8);
                k[Snow, false, 0.2f].Ellipsoid(new Vector3(0.15f, 0, 0.19f), new Vector3(0.02f, 0.006f, 0.014f), Quaternion.identity, 8);
                k.Create(root.transform, mat);
                Particles(root.transform, "Snow", mat("Snowflake", Snow, 0f, true), new Vector3(0, 0.24f, 0), new Vector3(0.3f, 0.01f, 0.38f),
                    220, 7f, new Vector2(0.0018f, 0.0032f), new Vector2(0.025f, 0.04f), 0.006f, false);
                break;
            }
            case Season.Halloween:
            {
                JackOLantern(k, new Vector3(-0.122f, 0, 0.14f), 0.02f, front);
                JackOLantern(k, new Vector3(-0.093f, 0, 0.172f), 0.012f, front);
                JackOLantern(k, new Vector3(0.132f, 0, 0.07f), 0.015f, new Vector3(-0.4f, 0, 1f));
                Gravestone(k, new Vector3(-0.055f, 0, -0.183f), 0.02f, front, false);
                Gravestone(k, new Vector3(0.055f, 0, -0.183f), 0.018f, front, true);
                LightString(k, new Vector3(-0.155f, wallTop, wallZ), new Vector3(0.155f, wallTop, wallZ), 0.02f, 0.012f, 0.0022f, SpookyLights, BatBlack, ref n);
                // spinnenweb in de linkerbovenhoek van de muur
                var web = k[new Color(0.85f, 0.85f, 0.9f), true];
                var corner = new Vector3(-0.158f, 0.149f, wallZ + 0.002f);
                var dirs = new List<Vector3>();
                for (int j = 0; j < 5; j++)
                {
                    float a = -Mathf.PI / 2f + j * (Mathf.PI / 2f) / 4f;
                    dirs.Add(new Vector3(Mathf.Cos(a), Mathf.Sin(a), 0));
                    web.Stick(corner, corner + dirs[j] * 0.055f, 0.0006f);
                }
                foreach (float rr in new[] { 0.018f, 0.032f, 0.047f })
                    for (int j = 0; j < 4; j++)
                        web.Stick(corner + dirs[j] * rr, corner + dirs[j + 1] * rr * 0.92f, 0.0005f);
                k.Create(root.transform, mat);
                Ghost(root.transform, new Vector3(0.11f, 0.092f, -0.168f), 0.017f, front, mat);
                BatSwarm(root.transform, new Vector3(0, 0.2f, 0), 0.13f, 0.022f, 5, mat, rng);
                break;
            }
            case Season.Toon:
            {
                Lollipop(k, new Vector3(-0.125f, 0, 0.14f), 0.013f, ToonColors[0]);
                Lollipop(k, new Vector3(-0.1f, 0, 0.172f), 0.008f, ToonColors[2]);
                ToyBlocks(k, new Vector3(0.128f, 0, 0.07f), 0.014f);
                Balloons(k, new Vector3(0.112f, 0.077f, -0.17f), 0.014f, rng);
                Starburst(k, new Vector3(-0.115f, 0.1f, wallZ + 0.004f), 0.022f, front);
                Starburst(k, new Vector3(0.075f, 0.118f, wallZ + 0.004f), 0.014f, front);
                Cloud(k, new Vector3(-0.06f, 0.21f, -0.05f), 0.012f, rng);
                Cloud(k, new Vector3(0.08f, 0.23f, 0.06f), 0.01f, rng);
                k.Create(root.transform, mat);
                break;
            }
            case Season.Cars:
            {
                // mini-racefestival: bandenstapels, dambordvlag, rood-gele vlaggetjes langs de muur
                var red = new Color(0.85f, 0.1f, 0.08f);
                var yellow = new Color(0.98f, 0.8f, 0.1f);
                foreach (var (x, z) in new[] { (-0.13f, 0.15f), (-0.1f, 0.175f), (0.135f, 0.07f) })
                    for (int j = 0; j < 3; j++)
                        k[j % 2 == 0 ? red : Snow, false, 0.2f].Cylinder(new Vector3(x, 0.004f + j * 0.0075f, z), 0.011f, 0.007f, Quaternion.identity, 12);
                var pole = new Vector3(-0.145f, 0, 0.11f);
                k[new Color(0.6f, 0.6f, 0.62f), false, 0.5f].BoxR(pole + Vector3.up * 0.04f, new Vector3(0.002f, 0.08f, 0.002f), Quaternion.identity);
                for (int y = 0; y < 3; y++)
                    for (int x = 0; x < 4; x++)
                        k[(x + y) % 2 == 0 ? Coal : Snow, false, 0.3f].BoxR(pole + new Vector3(0.004f + x * 0.006f, 0.076f - y * 0.006f, 0), new Vector3(0.006f, 0.006f, 0.0006f), Quaternion.identity);
                for (float x = -0.15f; x < 0.15f; x += 0.019f)
                    k[n++ % 2 == 0 ? red : yellow, false, 0.3f].TwoSided(new Vector3(x, wallTop, wallZ), new Vector3(x + 0.016f, wallTop, wallZ),
                        new Vector3(x + 0.008f, wallTop - 0.017f, wallZ));
                k.Create(root.transform, mat);
                break;
            }
            case Season.Desert:
            {
                Saguaro(k, new Vector3(-0.125f, 0, 0.14f), 0.011f, rng);
                Saguaro(k, new Vector3(-0.142f, 0, 0.07f), 0.007f, rng);
                k[Sand, false, 0.1f].Ellipsoid(new Vector3(-0.12f, 0, 0.15f), new Vector3(0.04f, 0.004f, 0.045f), Quaternion.identity, 10);
                k[Sand, false, 0.1f].Ellipsoid(new Vector3(0.13f, 0, -0.06f), new Vector3(0.03f, 0.004f, 0.06f), Quaternion.identity, 10);
                k[RedRock, false, 0.1f].Ellipsoid(new Vector3(-0.15f, 0.006f, z0 + 0.06f), new Vector3(0.012f, 0.009f, 0.01f), Quaternion.Euler(0, 30, 0), 7);
                k[RedRockDark, false, 0.1f].Ellipsoid(new Vector3(0.1f, 0.004f, 0.18f), new Vector3(0.009f, 0.006f, 0.008f), Quaternion.Euler(0, -20, 0), 7);
                Mesa(k, new Vector3(-0.152f, 0, z0 + 0.022f), 0.012f, 0.03f, 10f);
                RoadSign(k, new Vector3(0.135f, 0, 0.075f), 0.02f, new Vector3(-0.3f, 0, 1f));
                k.Create(root.transform, mat);
                Tumbleweed(root.transform, new Vector3(-0.12f, 0, 0.185f), Vector3.right, 0.008f, 0.24f, mat, rng);
                break;
            }
            case Season.Easter:
            {
                Bunny(k, new Vector3(-0.122f, 0, 0.14f), 0.014f, front);
                // mandje met eieren
                var basket = new Vector3(0.132f, 0, 0.07f);
                var wicker = new Color(0.62f, 0.42f, 0.2f);
                k[wicker, false, 0.2f].Cylinder(basket + Vector3.up * 0.007f, 0.019f, 0.014f, Quaternion.identity, 12);
                for (int j = 0; j < 8; j++)
                {
                    float a0 = Mathf.PI * j / 8f, a1 = Mathf.PI * (j + 1) / 8f;
                    k[wicker, false, 0.2f].Stick(basket + new Vector3(Mathf.Cos(a0) * 0.018f, 0.014f + Mathf.Sin(a0) * 0.022f, 0),
                        basket + new Vector3(Mathf.Cos(a1) * 0.018f, 0.014f + Mathf.Sin(a1) * 0.022f, 0), 0.0018f);
                }
                for (int j = 0; j < 4; j++)
                    Egg(k, basket + new Vector3((j % 2 - 0.5f) * 0.016f, 0.008f, (j / 2 - 0.5f) * 0.016f), 0.014f, Pastels[j], Pastels[(j + 3) % 6]);
                Egg(k, new Vector3(-0.088f, 0, 0.172f), 0.016f, Pastels[4], Pastels[1]);
                Egg(k, new Vector3(-0.142f, 0, 0.06f), 0.014f, Pastels[2], Pastels[5]);
                Egg(k, new Vector3(0.1f, 0, 0.172f), 0.015f, Pastels[0], Pastels[3]);
                Egg(k, new Vector3(0.14f, 0, -0.02f), 0.013f, Pastels[3], Pastels[4]);
                for (float x = -0.072f; x <= 0.073f; x += 0.012f)
                    Flower(k, new Vector3(x, 0, -0.188f), 0.012f + (float)rng.NextDouble() * 0.006f, Pastels[n++ % Pastels.Length]);
                // vlaggetjes langs de muur
                var line = k[Snow];
                line.Stick(new Vector3(-0.155f, wallTop, wallZ), new Vector3(0.155f, wallTop, wallZ), 0.0007f);
                for (float x = -0.15f; x < 0.15f; x += 0.019f)
                    k[Pastels[n++ % Pastels.Length], false, 0.3f].TwoSided(new Vector3(x, wallTop, wallZ), new Vector3(x + 0.016f, wallTop, wallZ),
                        new Vector3(x + 0.008f, wallTop - 0.017f, wallZ));
                k.Create(root.transform, mat);
                break;
            }
        }
        return root;
    }

    // ================================================================== versiering op de auto

    /// <summary>Zet (of verwijdert) de seizoensversiering op een auto: gewei + rode neus, heksenhoed of konijnenoren.</summary>
    public static void DecorateCar(GameObject car, MatFn mat)
    {
        if (car == null) return;
        var old = car.transform.Find("SeasonAccessory");
        if (old != null) { old.name = "SeasonAccessory_old"; Object.Destroy(old.gameObject); }
        if (!Season.Active || !Season.CarDeco) return;
        if (Season.Current == Season.Cars) return;   // de skin is de versiering
        if (!BodyBounds(car.transform, car.GetComponent<CarRig>(), out var b)) return;

        float L = b.size.z, W = b.size.x, H = b.size.y;
        var root = Root(car.transform, "SeasonAccessory");
        var k = new Kit();
        float top = b.max.y;
        switch (Season.Current)
        {
            case Season.Christmas:
            {
                var brown = new Color(0.45f, 0.28f, 0.14f);
                for (int side = -1; side <= 1; side += 2)
                {
                    var bas = new Vector3(b.center.x + side * 0.2f * W, top - 0.03f * H, b.center.z + 0.06f * L);
                    var tip = bas + new Vector3(side * 0.05f, 0.17f, -0.05f) * L;
                    k[brown, false, 0.3f].Stick(bas, tip, 0.022f * L);
                    for (int j = 1; j <= 2; j++)
                    {
                        var fork = Vector3.Lerp(bas, tip, 0.35f + j * 0.25f);
                        k[brown, false, 0.3f].Stick(fork, fork + new Vector3(side * 0.06f, 0.045f, 0.02f) * L, 0.018f * L);
                    }
                    k[Coal].BoxR(bas, new Vector3(0.04f, 0.015f, 0.04f) * L, Quaternion.identity);
                }
                k[new Color(1f, 0.08f, 0.06f), true].Sphere(new Vector3(b.center.x, b.min.y + 0.42f * H, b.max.z + 0.005f * L), 0.045f * L, 10);
                break;
            }
            case Season.Halloween:
            {
                var hat = new Vector3(b.center.x, top - 0.01f * H, b.center.z - 0.02f * L);
                var tilt = Quaternion.Euler(-14f, 0, 6f);
                var black = new Color(0.07f, 0.05f, 0.09f);
                k[black, false, 0.3f].Cylinder(hat + Vector3.up * 0.006f * L, 0.17f * L, 0.012f * L, Quaternion.identity, 16);
                k[new Color(0.5f, 0.15f, 0.7f), false, 0.4f].Cylinder(hat + Vector3.up * 0.026f * L, 0.098f * L, 0.03f * L, Quaternion.identity, 14);
                k[black, false, 0.3f].ConeR(hat + Vector3.up * 0.01f * L, 0.095f * L, 0.27f * L, tilt, 14);
                k[Gold, false, 0.8f].BoxR(hat + new Vector3(0, 0.026f, 0.098f) * L, new Vector3(0.035f, 0.03f, 0.008f) * L, Quaternion.identity);
                break;
            }
            case Season.Toon:
            {
                // opwindsleutel (draait rond) achteraan op het dak
                var key = Root(root.transform, "WindUpKey");
                key.transform.localPosition = new Vector3(b.center.x, top - 0.02f * H, b.center.z - 0.12f * L);
                var kk = new Kit();
                var gold = new Color(1f, 0.78f, 0.25f);
                kk[gold, false, 0.85f].Cylinder(new Vector3(0, 0.04f, 0) * L, 0.012f * L, 0.08f * L, Quaternion.identity, 10);
                kk[gold, false, 0.85f].Sphere(new Vector3(0, 0.085f, 0) * L, 0.02f * L, 10);
                for (int side = -1; side <= 1; side += 2)
                    kk[gold, false, 0.85f].Ellipsoid(new Vector3(side * 0.05f, 0.1f, 0) * L, new Vector3(0.045f, 0.035f, 0.012f) * L, Quaternion.Euler(0, 0, side * 12f), 12);
                kk.Create(key.transform, mat);
                key.AddComponent<SeasonSpin>().degreesPerSecond = 140f;
                break;
            }
            case Season.Desert:
            {
                // dakdrager met reservewiel en jerrycan
                var black = new Color(0.08f, 0.08f, 0.09f);
                for (int side = -1; side <= 1; side += 2)
                    k[black, false, 0.3f].BoxR(new Vector3(b.center.x + side * 0.2f * W, top + 0.012f * L, b.center.z - 0.03f * L), new Vector3(0.02f, 0.02f, 0.3f) * L, Quaternion.identity);
                foreach (float dz in new[] { -0.15f, 0.08f })
                    k[black, false, 0.3f].BoxR(new Vector3(b.center.x, top + 0.024f * L, b.center.z + dz * L), new Vector3(0.44f * W, 0.012f * L, 0.02f * L), Quaternion.identity);
                var tyre = new Vector3(b.center.x - 0.08f * W, top + 0.055f * L, b.center.z - 0.06f * L);
                k[black, false, 0.15f].Cylinder(tyre, 0.095f * L, 0.05f * L, Quaternion.identity, 16);
                k[new Color(0.6f, 0.6f, 0.62f), false, 0.7f].Cylinder(tyre + Vector3.up * 0.002f * L, 0.055f * L, 0.052f * L, Quaternion.identity, 12);
                k[new Color(0.32f, 0.4f, 0.2f), false, 0.4f].BoxR(new Vector3(b.center.x + 0.17f * W, top + 0.065f * L, b.center.z - 0.04f * L),
                    new Vector3(0.05f, 0.085f, 0.11f) * L, Quaternion.identity);
                break;
            }
            case Season.Easter:
            {
                var fur = new Color(0.97f, 0.97f, 0.97f);
                var pink = new Color(1f, 0.62f, 0.74f);
                for (int side = -1; side <= 1; side += 2)
                {
                    var ear = Quaternion.Euler(-6f, 0, -side * 14f);
                    var c = new Vector3(b.center.x + side * 0.12f * W, top + 0.11f * L, b.center.z);
                    k[fur, false, 0.25f].Ellipsoid(c, new Vector3(0.035f, 0.13f, 0.02f) * L, ear, 10);
                    k[pink, false, 0.25f].Ellipsoid(c + Vector3.forward * 0.012f * L, new Vector3(0.02f, 0.1f, 0.012f) * L, ear, 10);
                }
                k[new Color(1f, 0.62f, 0.74f), false, 0.4f].Stick(new Vector3(b.center.x - 0.16f * W, top, b.center.z),
                    new Vector3(b.center.x + 0.16f * W, top, b.center.z), 0.018f * L);
                break;
            }
        }
        k.Create(root.transform, mat);
    }

    /// <summary>Begrenzing van de carrosserie (de lak-renderers) in de lokale ruimte van de auto.</summary>
    static bool BodyBounds(Transform car, CarRig rig, out Bounds b)
    {
        b = default;
        bool any = false;
        var renderers = rig != null ? rig.BodyRenderers() : null;
        if (renderers == null || renderers.Count == 0)
        {
            renderers = new List<Renderer>();
            foreach (var r in car.GetComponentsInChildren<MeshRenderer>(true))
                if (!r.name.StartsWith("Season")) renderers.Add(r);
        }
        foreach (var r in renderers)
        {
            if (r == null) continue;
            var mf = r.GetComponent<MeshFilter>();
            Bounds lb;
            Transform space;
            if (mf != null && mf.sharedMesh != null) { lb = mf.sharedMesh.bounds; space = r.transform; }
            else { lb = r.bounds; space = null; }
            for (int c = 0; c < 8; c++)
            {
                var p = lb.center + Vector3.Scale(lb.extents, new Vector3((c & 1) == 0 ? -1 : 1, (c & 2) == 0 ? -1 : 1, (c & 4) == 0 ? -1 : 1));
                var w = space != null ? space.TransformPoint(p) : p;
                var l = car.InverseTransformPoint(w);
                if (!any) { b = new Bounds(l, Vector3.zero); any = true; }
                else b.Encapsulate(l);
            }
        }
        return any && b.size.z > 1e-5f;
    }
}
