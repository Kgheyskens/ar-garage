using System.Collections.Generic;
using UnityEngine;

public enum Surface { Road, Kerb, Grass, Gravel }

/// <summary>
/// Het live-circuit op ware grootte (in meter): weg, kerbs, gras, grindbakken, vangrails,
/// startgrid, startportaal met lichten, tribunes en bomen. Alles wordt met code opgebouwd
/// uit het parcours van de poster. Wordt aangemaakt door RaceWorld.
/// </summary>
public class LiveTrack : MonoBehaviour
{
    public TrackPath Path { get; private set; }
    public float Scale { get; private set; }          // meter per posterbreedte-eenheid (u,v)
    public float HalfWidth { get; private set; }
    public TrackLayout Layout { get; private set; }
    public string TrackId { get; private set; }

    float[] barrierL, barrierR;   // afstand middenlijn → vangrail, per punt
    bool[] kerb, gravelL, gravelR;
    const float KerbWidth = 1.3f;

    readonly List<Renderer> lightsOn = new();
    Material lightOff, lightRed;

    // ---- seizoensthema (zie SeasonDecor): versiering + andere grond/bomen
    [System.NonSerialized] public GameObject seasonRoot;
    [System.NonSerialized] public string seasonTheme;   // null = nog niets toegepast (ook "none" bouwt publiek)
    Material standMat, roofMat, crowdMat, stripeMat;
    Color standColor, roofColor;

    /// <summary>De tribunes: middelpunt van de onderste trede, rijrichting, richting weg van de baan, lengte.
    /// SeasonDecor zet hier het publiek op.</summary>
    public readonly List<(Vector3 basePos, Vector3 d, Vector3 r, float len)> Stands = new();
    public const int StandRows = 8;
    /// <summary>Bovenkant (midden) van trede 'row' van een tribune.</summary>
    public static Vector3 RowTop((Vector3 basePos, Vector3 d, Vector3 r, float len) st, int row) =>
        st.basePos + st.r * (row * 1.4f + 0.7f) + Vector3.up * (row * 0.8f + 0.81f);

    /// <summary>Kleur van tribunes/pitgebouw en daken, en het publiek-textuur (achterste rijen), per thema.</summary>
    public void StandStyle(Color? stand, Color? roof, Texture crowd)
    {
        void Set(Material m, Color c) { if (m == null) return; if (m.HasProperty("_BaseColor")) m.SetColor("_BaseColor", c); m.color = c; }
        Set(standMat, stand ?? standColor);
        Set(roofMat, roof ?? roofColor);
        if (crowdMat != null && crowd != null)
        {
            if (crowdMat.HasProperty("_BaseMap")) crowdMat.SetTexture("_BaseMap", crowd);
            crowdMat.mainTexture = crowd;
        }
    }
    Material groundMat, leavesMat;
    Texture grassTex;
    Color leavesColor;

    public float BarrierHeight(int i, int side) => (side > 0 ? gravelR : gravelL)[Path.Wrap(i)] ? 1.1f : 0.9f;

    /// <summary>Andere grond (bv. sneeuw) en boomkleur (herfst, bloesem). ground = null: gewoon gras.</summary>
    public void SeasonLook(Texture ground, Color groundTint, Color leaves)
    {
        if (groundMat != null)
        {
            var t = ground != null ? ground : grassTex;
            if (groundMat.HasProperty("_BaseMap")) groundMat.SetTexture("_BaseMap", t);
            groundMat.mainTexture = t;
            if (groundMat.HasProperty("_BaseColor")) groundMat.SetColor("_BaseColor", groundTint);
        }
        if (leavesMat != null && leavesMat.HasProperty("_BaseColor")) leavesMat.SetColor("_BaseColor", leaves);
    }

    public void ResetSeasonLook() => SeasonLook(null, Color.white, leavesColor);

    // ------------------------------------------------------------------ vragen tijdens het rijden

    public float BarrierDistance(int i, int side) => side > 0 ? barrierR[Path.Wrap(i)] : barrierL[Path.Wrap(i)];

    public Surface SurfaceAt(int i, float distance, int side)
    {
        i = Path.Wrap(i);
        if (distance <= HalfWidth) return Surface.Road;
        if (kerb[i] && distance <= HalfWidth + KerbWidth) return Surface.Kerb;
        bool gravel = side > 0 ? gravelR[i] : gravelL[i];
        return gravel ? Surface.Gravel : Surface.Grass;
    }

    /// <summary>Startlichten: 0 = alles uit, 1..5 = aantal rode lichten aan.</summary>
    public void SetLights(int count)
    {
        for (int k = 0; k < lightsOn.Count; k++)
            lightsOn[k].sharedMaterial = (k / 2) < count ? lightRed : lightOff;
    }

    /// <summary>Gridpositie (pole = 0) in lokale coördinaten + rijrichting.</summary>
    public void GridSlot(int slot, out Vector3 pos, out Vector3 dir, out int index)
    {
        float back = 12f + slot * 8f;
        index = IndexAtArc(-back);
        dir = Path.Direction(index);
        pos = Path.Point(index) + Path.Right(index) * ((slot % 2 == 0) ? -2.4f : 2.4f);
    }

    int IndexAtArc(float s)
    {
        s = Mathf.Repeat(s, Path.Length);
        for (int i = 0; i < Path.Count; i++)
            if (Path.arc[i] >= s) return i;
        return 0;
    }

    // ------------------------------------------------------------------ opbouw

    public static LiveTrack Build(Transform parent, TrackLayout layout, RaceWorld art)
    {
        var go = new GameObject($"Live_{layout.Id}");
        go.transform.SetParent(parent, false);
        var lt = go.AddComponent<LiveTrack>();
        lt.TrackId = layout.Id;
        lt.Layout = layout;
        lt.HalfWidth = layout.RoadWidth / 2f;
        lt.Path = TrackPath.FromPoster(layout.UV, layout.LapLength, 2f, layout.MinCornerRadius, out float scale);
        lt.Scale = scale;
        lt.Analyse(art);
        lt.BuildAll(art);
        return lt;
    }

    void Analyse(RaceWorld art)
    {
        int n = Path.Count;
        var clearance = Path.Clearance(80f);
        barrierL = new float[n];
        barrierR = new float[n];
        kerb = new bool[n];
        gravelL = new bool[n];
        gravelR = new bool[n];

        for (int i = 0; i < n; i++)
        {
            float k = Path.curvature[i];
            float radius = 1f / Mathf.Max(Mathf.Abs(k), 1e-4f);
            float baseOff = Mathf.Clamp(clearance[i] / 2f - 1f, HalfWidth + 2.5f, HalfWidth + art.runoff);
            // in een bocht naar rechts (k > 0) is rechts de binnenkant
            float inside = Mathf.Clamp(radius * 0.8f, HalfWidth + 1.2f, baseOff);
            barrierR[i] = k > 0 ? inside : baseOff;
            barrierL[i] = k < 0 ? inside : baseOff;
            kerb[i] = radius < 45f;
            bool hard = radius < 38f;
            // grind aan de buitenkant van een snelle/scherpe bocht
            if (hard && k > 0) gravelL[i] = true;
            if (hard && k < 0) gravelR[i] = true;
        }
        // vangrails vloeiend maken (geen sprongen), kerbs en grind iets langer laten doorlopen
        barrierL = SmoothMin(barrierL, 8);
        barrierR = SmoothMin(barrierR, 8);
        kerb = Dilate(kerb, 6);
        gravelL = Dilate(gravelL, 10);
        gravelR = Dilate(gravelR, 10);
        // geen grind waar er nauwelijks plaats is
        for (int i = 0; i < n; i++)
        {
            if (barrierL[i] < HalfWidth + KerbWidth + 3f) gravelL[i] = false;
            if (barrierR[i] < HalfWidth + KerbWidth + 3f) gravelR[i] = false;
        }
    }

    static float[] SmoothMin(float[] a, int w)
    {
        int n = a.Length;
        var m = new float[n];
        for (int i = 0; i < n; i++)
        {
            float v = float.MaxValue;
            for (int k = -w; k <= w; k++) v = Mathf.Min(v, a[(i + k + n) % n]);
            m[i] = v;
        }
        var s = new float[n];
        for (int i = 0; i < n; i++)
        {
            float sum = 0;
            for (int k = -w; k <= w; k++) sum += m[(i + k + n) % n];
            s[i] = sum / (2 * w + 1);
        }
        return s;
    }

    static bool[] Dilate(bool[] a, int w)
    {
        int n = a.Length;
        var r = new bool[n];
        for (int i = 0; i < n; i++)
            for (int k = -w; k <= w && !r[i]; k++)
                r[i] = a[(i + k + n) % n];
        return r;
    }

    void BuildAll(RaceWorld art)
    {
        var asphalt = art.Lit("Asphalt", ProceduralTextures.Asphalt(), Color.white, 0.15f);
        var grass = art.Lit("Grass", ProceduralTextures.Grass(), Color.white, 0.05f);
        var gravel = art.Lit("Gravel", ProceduralTextures.Gravel(), Color.white, 0.02f);
        var kerbMat = art.Lit("Kerb", ProceduralTextures.Kerb(), Color.white, 0.3f);
        var armco = art.Lit("Armco", ProceduralTextures.Armco(), Color.white, 0.6f, 0.5f);
        var tires = art.Lit("TireWall", ProceduralTextures.TireWall(), Color.white, 0.1f);
        var white = art.Lit("Paint", null, new Color(0.95f, 0.95f, 0.95f), 0.2f);
        var checker = art.Lit("Checker", ProceduralTextures.Checker(), Color.white, 0.2f);
        var dark = art.Lit("Steel", null, new Color(0.12f, 0.12f, 0.13f), 0.4f, 0.3f);
        var red = art.Lit("Red", null, new Color(0.8f, 0.07f, 0.09f), 0.4f);
        var crowd = art.Lit("Crowd", ProceduralTextures.Crowd(), Color.white, 0.05f);
        var concrete = art.Lit("Concrete", null, new Color(0.62f, 0.62f, 0.6f), 0.1f);
        var leaves = art.Lit("Leaves", null, new Color(0.13f, 0.3f, 0.12f), 0.05f);
        var bark = art.Lit("Bark", null, new Color(0.3f, 0.2f, 0.12f), 0.05f);
        lightOff = art.Unlit("LightOff", new Color(0.18f, 0.02f, 0.02f));
        lightRed = art.Unlit("LightRed", new Color(1f, 0.08f, 0.05f));
        standMat = concrete; standColor = concrete.color;
        roofMat = red; roofColor = red.color;
        crowdMat = crowd;
        groundMat = grass;
        grassTex = grass.mainTexture;
        leavesMat = leaves;
        leavesColor = leaves.HasProperty("_BaseColor") ? leaves.GetColor("_BaseColor") : leaves.color;

        BuildGround(grass);
        BuildRoad(asphalt);
        BuildSideStrips(kerbMat, gravel);
        BuildBarriers(armco, tires);
        BuildStart(white, checker, dark);
        BuildGrandstands(crowd, concrete, red, dark);
        BuildTrees(leaves, bark);
        SetLights(0);
    }

    // ---- grond
    void BuildGround(Material grass)
    {
        var min = new Vector3(float.MaxValue, 0, float.MaxValue);
        var max = new Vector3(float.MinValue, 0, float.MinValue);
        foreach (var p in Path.points) { min = Vector3.Min(min, p); max = Vector3.Max(max, p); }
        float pad = 900f;
        var mb = new MeshBuilder();
        var a = new Vector3(min.x - pad, 0, min.z - pad);
        var b = new Vector3(max.x + pad, 0, max.z + pad);
        const float tile = 12f;
        mb.Quad(new Vector3(a.x, 0, a.z), new Vector3(a.x, 0, b.z), new Vector3(b.x, 0, b.z), new Vector3(b.x, 0, a.z),
            new Vector2(a.x / tile, a.z / tile), new Vector2(a.x / tile, b.z / tile), new Vector2(b.x / tile, b.z / tile), new Vector2(b.x / tile, a.z / tile));
        mb.Create("Ground", transform, grass);
    }

    // ---- weg
    void BuildRoad(Material asphalt)
    {
        var mb = new MeshBuilder();
        int n = Path.Count;
        for (int i = 0; i <= n; i++)
        {
            var p = Path.Point(i) + Vector3.up * 0.03f;
            var r = Path.Right(i);
            float v = (i == n ? Path.Length : Path.arc[i]) / 10f;
            mb.Vert(p - r * HalfWidth, new Vector2(0, v));
            mb.Vert(p + r * HalfWidth, new Vector2(1, v));
            if (i > 0)
            {
                int s = mb.Count - 4;   // s = links, s+1 = rechts, s+2/s+3 = volgende rij (met de klok mee van boven)
                mb.Tri(s, s + 2, s + 3);
                mb.Tri(s, s + 3, s + 1);
            }
        }
        mb.Create("Road", transform, asphalt);
    }

    // ---- kerbs en grind: strookjes naast de weg waar dat nodig is
    void BuildSideStrips(Material kerbMat, Material gravelMat)
    {
        var kmb = new MeshBuilder();
        var gmb = new MeshBuilder();
        foreach (int side in new[] { -1, 1 })
        {
            Strip(kmb, side, i => kerb[i], i => HalfWidth, i => HalfWidth + KerbWidth, 0.05f, 6f, true);
            var grav = side > 0 ? gravelR : gravelL;
            var bar = side > 0 ? barrierR : barrierL;
            Strip(gmb, side, i => grav[i], i => HalfWidth + (kerb[i] ? KerbWidth : 0f), i => bar[i] - 0.6f, 0.02f, 8f, false);
        }
        kmb.Create("Kerbs", transform, kerbMat);
        gmb.Create("Gravel", transform, gravelMat);
    }

    void Strip(MeshBuilder mb, int side, System.Func<int, bool> on, System.Func<int, float> inner, System.Func<int, float> outer,
        float height, float vTile, bool raisedEdge)
    {
        int n = Path.Count;
        bool open = false;
        for (int i = 0; i <= n; i++)
        {
            int w = Path.Wrap(i);
            bool active = on(w);
            if (!active) { open = false; continue; }
            var p = Path.Point(w);
            var r = Path.Right(w) * side;
            float v = (i == n ? Path.Length : Path.arc[w]) / vTile;
            float a = inner(w), b = Mathf.Max(outer(w), a + 0.2f);
            float hIn = raisedEdge ? height * 0.4f : height;
            var vi = p + r * a + Vector3.up * hIn;
            var vo = p + r * b + Vector3.up * height;
            if (side > 0) { mb.Vert(vi, new Vector2(0, v)); mb.Vert(vo, new Vector2(1, v)); }
            else { mb.Vert(vo, new Vector2(1, v)); mb.Vert(vi, new Vector2(0, v)); }
            if (open)
            {
                int s = mb.Count - 4;
                mb.Tri(s, s + 2, s + 3);
                mb.Tri(s, s + 3, s + 1);
            }
            open = true;
        }
    }

    // ---- vangrails (armco), met een bandenmuur waar er grind ligt
    void BuildBarriers(Material armco, Material tires)
    {
        var amb = new MeshBuilder();
        var tmb = new MeshBuilder();
        int n = Path.Count;
        foreach (int side in new[] { -1, 1 })
        {
            var bar = side > 0 ? barrierR : barrierL;
            var grav = side > 0 ? gravelR : gravelL;
            for (int i = 0; i < n; i++)
            {
                int j = i + 1;
                var mb = grav[i] ? tmb : amb;
                float h = grav[i] ? 1.1f : 0.9f;
                var a = Path.Point(i) + Path.Right(i) * side * bar[i];
                var b = Path.Point(j) + Path.Right(j) * side * bar[Path.Wrap(j)];
                float u0 = Path.arc[i] / 2f, u1 = u0 + Vector3.Distance(Path.Point(i), Path.Point(j)) / 2f;
                // dubbelzijdige wand
                mb.Quad(a, a + Vector3.up * h, b + Vector3.up * h, b, new Vector2(u0, 0), new Vector2(u0, 1), new Vector2(u1, 1), new Vector2(u1, 0));
                mb.Quad(b, b + Vector3.up * h, a + Vector3.up * h, a, new Vector2(u1, 0), new Vector2(u1, 1), new Vector2(u0, 1), new Vector2(u0, 0));
            }
        }
        amb.Create("Armco", transform, armco);
        tmb.Create("TireWalls", transform, tires);
    }

    // ---- startlijn, grid en portaal met lichten
    void BuildStart(Material white, Material checker, Material dark)
    {
        var p = Path.Point(0) + Vector3.up * 0.045f;
        var d = Path.Direction(0);
        var r = Path.Right(0);

        var line = new MeshBuilder();
        var a = p - r * HalfWidth - d * 1f;
        var b = p + r * HalfWidth - d * 1f;
        line.Quad(a, a + d * 2f, b + d * 2f, b, new Vector2(0, 0), new Vector2(0, 1), new Vector2(HalfWidth, 1), new Vector2(HalfWidth, 0));
        line.Create("StartLine", transform, checker);

        var grid = new MeshBuilder();
        for (int slot = 0; slot < 8; slot++)
        {
            GridSlot(slot, out var pos, out var dir, out _);
            var rr = Vector3.Cross(Vector3.up, dir);
            var front = pos + dir * 2.8f + Vector3.up * 0.045f;
            grid.Box(front, new Vector3(2.6f, 0.01f, 0.25f), dir);                      // dwarsstreep
            grid.Box(front - dir * 1.2f - rr * 1.3f, new Vector3(0.25f, 0.01f, 2.4f), dir); // zijstreepje
            grid.Box(front - dir * 1.2f + rr * 1.3f, new Vector3(0.25f, 0.01f, 2.4f), dir);
        }
        grid.Create("Grid", transform, white);

        // portaal
        float span = HalfWidth + 2.5f, h = 7.5f;
        var frame = new MeshBuilder();
        frame.Box(Path.Point(0) + r * span + Vector3.up * h / 2, new Vector3(0.6f, h, 0.6f), d);
        frame.Box(Path.Point(0) - r * span + Vector3.up * h / 2, new Vector3(0.6f, h, 0.6f), d);
        frame.Box(Path.Point(0) + Vector3.up * h, new Vector3(span * 2 + 0.6f, 1.6f, 0.5f), d);
        frame.Create("Gantry", transform, dark);

        // 5 lichtpaar-units die naar de aankomende auto's kijken
        lightsOn.Clear();
        for (int k = 0; k < 5; k++)
        {
            float x = (k - 2) * 1.6f;
            for (int row = 0; row < 2; row++)
            {
                var c = Path.Point(0) + r * x + Vector3.up * (h + 0.35f - row * 0.7f) - d * 0.27f;
                var q = GameObject.CreatePrimitive(PrimitiveType.Quad);
                Destroy(q.GetComponent<Collider>());
                q.name = $"Light_{k}_{row}";
                q.transform.SetParent(transform, false);
                q.transform.localPosition = c;
                q.transform.localRotation = Quaternion.LookRotation(d, Vector3.up);   // quad-voorkant kijkt naar -forward = naar de auto's
                q.transform.localScale = Vector3.one * 0.55f;
                lightsOn.Add(q.GetComponent<Renderer>());
            }
        }
    }

    // ---- tribunes langs het start/finish-recht
    void BuildGrandstands(Material crowd, Material concrete, Material red, Material dark)
    {
        // kant met de meeste ruimte
        int side = barrierR[0] >= barrierL[0] ? 1 : -1;
        var seats = new MeshBuilder();
        var stone = new MeshBuilder();
        var roof = new MeshBuilder();
        foreach (float offsetArc in new[] { -70f, 0f, 70f })
        {
            int i = IndexAtArc(offsetArc);
            var d = Path.Direction(i);
            var r = Path.Right(i) * side;
            const float len = 55f;
            // de hele tribune (13 m diep) moet vrij liggen, anders komt er geen
            float off = SafeOffset(i, side, BarrierDistance(i, side) + 6f, len / 2f, 6f, 13f);
            if (off < 0f) continue;
            var basePos = Path.Point(i) + r * off;
            Stands.Add((basePos, d, r, len));
            for (int row = 0; row < 8; row++)
            {
                var c = basePos + r * (row * 1.4f + 0.7f) + Vector3.up * (row * 0.8f + 0.4f);
                stone.Box(c, new Vector3(1.4f, 0.8f, len), d);
                // publiek op de trede (voorkant + bovenkant)
                var top = c + Vector3.up * 0.41f;
                var fl = top - d * len / 2 - r * 0.7f;
                var fr = top + d * len / 2 - r * 0.7f;
                var bl = top - d * len / 2 + r * 0.3f;
                var br = top + d * len / 2 + r * 0.3f;
                // dubbelzijdig, zodat de kant (links/rechts van de baan) niet uitmaakt
                seats.Quad(fl, bl, br, fr, new Vector2(0, 0), new Vector2(0, 0.25f), new Vector2(len / 6f, 0.25f), new Vector2(len / 6f, 0));
                seats.Quad(fr, br, bl, fl, new Vector2(len / 6f, 0), new Vector2(len / 6f, 0.25f), new Vector2(0, 0.25f), new Vector2(0, 0));
            }
            var back = basePos + r * 11.5f;
            roof.Box(back + Vector3.up * 6f, new Vector3(0.5f, 12f, len), d);
            roof.Box(basePos + r * 5.5f + Vector3.up * 12.2f, new Vector3(12.5f, 0.4f, len + 2f), d);
            stone.Box(basePos + r * 5.5f + Vector3.up * 11.7f - r * 6f, new Vector3(0.3f, 0.6f, len), d);
        }
        seats.Create("Crowd", transform, crowd);
        stone.Create("Grandstands", transform, concrete);
        roof.Create("GrandstandRoofs", transform, red);

        // pitgebouw aan de overkant
        var pit = new MeshBuilder();
        int o = -side;
        int pi = IndexAtArc(-20f);
        var pd = Path.Direction(pi);
        var pr = Path.Right(pi) * o;
        float pitOff = SafeOffset(pi, o, BarrierDistance(pi, o) + 4f, 45f, 4f, 10f);
        if (pitOff < 0f) return;   // geen plek: dan geen pitgebouw
        var pc = Path.Point(pi) + pr * (pitOff + 5f);
        // lichte gevel met donkere garagepoorten, rode band en een wit dak
        pit.Box(pc + Vector3.up * 3.5f, new Vector3(10f, 7f, 90f), pd);
        pit.Create("PitBuilding", transform, concrete);
        var doors = new MeshBuilder();
        for (int k = 0; k < 10; k++)
            doors.Box(pc - pr * 5.02f + pd * (-40.5f + k * 9f) + Vector3.up * 2f, new Vector3(0.1f, 4f, 7f), pd);
        doors.Create("PitDoors", transform, dark);
        var stripe = new MeshBuilder();
        stripe.Box(pc + Vector3.up * 5.6f - pr * 5.05f, new Vector3(0.1f, 1.2f, 90.2f), pd);
        stripe.Create("PitStripe", transform, red);
    }

    /// <summary>Hoe ver een recht gebouw (halve lengte 'halfLen' langs de weg, 'depth' meter diep) van punt i
    /// moet staan zodat het nergens dichter dan 'margin' meter bij een wegrand of vangrail komt, ook niet als
    /// de baan verderop terugdraait (haarspeld, parallel stuk). -1 = geen plek gevonden: dan niet bouwen.</summary>
    float SafeOffset(int i, int side, float offset, float halfLen, float margin, float depth)
    {
        var d = Path.Direction(i);
        var r = Path.Right(i) * side;
        for (int tries = 0; tries < 14; tries++)
        {
            bool ok = true;
            for (float a = -halfLen; a <= halfLen && ok; a += 4f)
                for (float dd = 0f; dd <= depth && ok; dd += 3f)
                {
                    var q = Path.Point(i) + d * a + r * (offset + dd);
                    int n = Path.Nearest(q);
                    Path.ClosestOnCenter(q, n, out float dist, out int s2);
                    if (dist < Mathf.Max(HalfWidth + 2f, BarrierDistance(n, s2)) + margin) ok = false;
                }
            if (ok) return offset;
            offset += 6f;
        }
        return -1f;
    }

    // ---- bomen rondom (niet te dicht bij de baan)
    void BuildTrees(Material leaves, Material bark)
    {
        var rng = new System.Random(TrackId != null ? TrackId.GetHashCode() : 5);
        var min = new Vector3(float.MaxValue, 0, float.MaxValue);
        var max = new Vector3(float.MinValue, 0, float.MinValue);
        foreach (var p in Path.points) { min = Vector3.Min(min, p); max = Vector3.Max(max, p); }
        float pad = 250f;
        var leafMb = new MeshBuilder();
        var barkMb = new MeshBuilder();
        int placed = 0;
        for (int attempt = 0; attempt < 6000 && placed < 650; attempt++)
        {
            var pos = new Vector3(Mathf.Lerp(min.x - pad, max.x + pad, (float)rng.NextDouble()), 0,
                                  Mathf.Lerp(min.z - pad, max.z + pad, (float)rng.NextDouble()));
            int i = Path.Nearest(pos);
            Path.ClosestOnCenter(pos, i, out float dist, out int side);
            if (dist < BarrierDistance(i, side) + 12f) continue;
            float s = 0.8f + (float)rng.NextDouble() * 0.7f;
            Tree(leafMb, barkMb, pos, s, (float)rng.NextDouble() * 360f);
            placed++;
        }
        leafMb.Create("TreeLeaves", transform, leaves);
        barkMb.Create("TreeTrunks", transform, bark);
    }

    static void Tree(MeshBuilder leaf, MeshBuilder bark, Vector3 pos, float s, float rot)
    {
        bark.Box(pos + Vector3.up * 1.5f * s, new Vector3(0.6f, 3f, 0.6f) * s, Quaternion.Euler(0, rot, 0) * Vector3.forward);
        // twee kegels boven elkaar (spar)
        leaf.Cone(pos + Vector3.up * 2.2f * s, 3.4f * s, 6.5f * s, 7, rot);
        leaf.Cone(pos + Vector3.up * 5.5f * s, 2.4f * s, 5.5f * s, 7, rot + 20f);
    }
}

/// <summary>Kleine hulpklasse om meshes met code op te bouwen.</summary>
public class MeshBuilder
{
    readonly List<Vector3> v = new();
    readonly List<Vector2> uv = new();
    readonly List<int> t = new();
    public int Count => v.Count;

    public void Vert(Vector3 p, Vector2 u) { v.Add(p); uv.Add(u); }
    public void Tri(int a, int b, int c) { t.Add(a); t.Add(b); t.Add(c); }

    /// <summary>Vierhoek a-b-c-d (met de klok mee bekeken vanaf de zichtbare kant).</summary>
    public void Quad(Vector3 a, Vector3 b, Vector3 c, Vector3 d, Vector2 ua, Vector2 ub, Vector2 uc, Vector2 ud)
    {
        int s = v.Count;
        Vert(a, ua); Vert(b, ub); Vert(c, uc); Vert(d, ud);
        Tri(s, s + 1, s + 2);
        Tri(s, s + 2, s + 3);
    }

    public void Box(Vector3 center, Vector3 size, Vector3 forward)
    {
        var rot = Quaternion.LookRotation(forward.sqrMagnitude > 0 ? forward : Vector3.forward, Vector3.up);
        Vector3 P(float x, float y, float z) => center + rot * new Vector3(x * size.x / 2, y * size.y / 2, z * size.z / 2);
        var o = Vector2.zero; var u = new Vector2(1, 0); var uv1 = new Vector2(1, 1); var w = new Vector2(0, 1);
        // per vlak 4 hoeken; Face() draait de volgorde zodat de buitenkant zichtbaar is
        void Face(Vector3 a, Vector3 b, Vector3 c, Vector3 d) => Quad(a, d, c, b, o, u, uv1, w);
        Face(P(-1, -1, 1), P(-1, 1, 1), P(1, 1, 1), P(1, -1, 1));       // voor (+z)
        Face(P(1, -1, -1), P(1, 1, -1), P(-1, 1, -1), P(-1, -1, -1));   // achter
        Face(P(-1, -1, -1), P(-1, 1, -1), P(-1, 1, 1), P(-1, -1, 1));   // links
        Face(P(1, -1, 1), P(1, 1, 1), P(1, 1, -1), P(1, -1, -1));       // rechts
        Face(P(-1, 1, 1), P(-1, 1, -1), P(1, 1, -1), P(1, 1, 1));       // boven
        Face(P(-1, -1, -1), P(-1, -1, 1), P(1, -1, 1), P(1, -1, -1));   // onder
    }

    public void Cone(Vector3 basePos, float radius, float height, int seg, float rotDeg)
    {
        int s = v.Count;
        Vert(basePos + Vector3.up * height, new Vector2(0.5f, 1));
        for (int k = 0; k < seg; k++)
        {
            float a = (rotDeg + k * 360f / seg) * Mathf.Deg2Rad;
            Vert(basePos + new Vector3(Mathf.Cos(a), 0, Mathf.Sin(a)) * radius, new Vector2(k / (float)seg, 0));
        }
        for (int k = 0; k < seg; k++)
        {
            int a = s + 1 + k, b = s + 1 + (k + 1) % seg;
            Tri(s, b, a);
        }
    }

    /// <summary>Maakt het object. Strekt de mesh zich over het hele circuit uit (groter dan ChunkSize),
    /// dan wordt hij in vakken van ChunkSize × ChunkSize meter opgesplitst: wat niet in beeld is, tekent
    /// de gsm dan niet (frustum culling werkt per object). Scheelt veel op zwakke toestellen.</summary>
    public GameObject Create(string name, Transform parent, Material mat)
    {
        var go = new GameObject(name);
        go.transform.SetParent(parent, false);
        if (v.Count == 0) return go;
        var b = new Bounds(v[0], Vector3.zero);
        foreach (var p in v) b.Encapsulate(p);
        if (Mathf.Max(b.size.x, b.size.z) <= ChunkSize * 1.5f)
        {
            Attach(go, name, v, uv, t, mat);
            return go;
        }
        // driehoeken per vak verdelen (op hun middelpunt) en per vak opnieuw nummeren
        var cells = new Dictionary<(int, int), (List<Vector3> v, List<Vector2> uv, List<int> t, Dictionary<int, int> map)>();
        for (int i = 0; i < t.Count; i += 3)
        {
            var c = (v[t[i]] + v[t[i + 1]] + v[t[i + 2]]) / 3f;
            var key = (Mathf.FloorToInt(c.x / ChunkSize), Mathf.FloorToInt(c.z / ChunkSize));
            if (!cells.TryGetValue(key, out var cell))
                cells[key] = cell = (new List<Vector3>(), new List<Vector2>(), new List<int>(), new Dictionary<int, int>());
            for (int k = 0; k < 3; k++)
            {
                int src = t[i + k];
                if (!cell.map.TryGetValue(src, out int dst))
                {
                    dst = cell.v.Count;
                    cell.map[src] = dst;
                    cell.v.Add(v[src]);
                    cell.uv.Add(uv[src]);
                }
                cell.t.Add(dst);
            }
        }
        foreach (var kv in cells)
        {
            var child = new GameObject($"{name}_{kv.Key.Item1}_{kv.Key.Item2}");
            child.transform.SetParent(go.transform, false);
            Attach(child, child.name, kv.Value.v, kv.Value.uv, kv.Value.t, mat);
        }
        return go;
    }

    public const float ChunkSize = 220f;

    /// <summary>Alle driehoeken van 'other' toevoegen, met één vaste UV (een vakje in een kleurenpalet-textuur).
    /// Zo kan veel verschillend gekleurd spul (publiek) in één mesh met één materiaal = één draw call.</summary>
    public void AppendWithUV(MeshBuilder other, Vector2 uvAll)
    {
        int s = v.Count;
        v.AddRange(other.v);
        for (int k = 0; k < other.v.Count; k++) uv.Add(uvAll);
        foreach (int i in other.t) t.Add(s + i);
    }

    static void Attach(GameObject go, string name, List<Vector3> v, List<Vector2> uv, List<int> t, Material mat)
    {
        var mesh = new Mesh { name = name, indexFormat = UnityEngine.Rendering.IndexFormat.UInt32 };
        mesh.SetVertices(v);
        mesh.SetUVs(0, uv);
        mesh.SetTriangles(t, 0);
        mesh.RecalculateNormals();
        mesh.RecalculateBounds();
        go.AddComponent<MeshFilter>().sharedMesh = mesh;
        go.AddComponent<MeshRenderer>().sharedMaterial = mat;
    }
}
