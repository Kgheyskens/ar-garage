using System.Collections.Generic;
using Newtonsoft.Json.Linq;
using UnityEngine;

/// <summary>
/// Het parcours van één racetrack-poster, ingelezen uit een *.track.json
/// (gegenereerd samen met de poster, zie tools/make_track.py).
///
/// Coördinaten: de poster ligt in het XZ-vlak van het Image Target,
/// X = rechts, Z = boven op de afdruk, Y = omhoog uit de poster. Eenheid = meter.
/// Zet dit script op een leeg GameObject als child van het Image Target.
///
/// Bouwt bij het starten ook de 3D-wereld van het circuit:
/// - vangrails (rood/wit) langs beide kanten van de weg  → altijd zichtbaar, ook in AR
/// - de poster als ondergrond                             → enkel in chase-modus (in AR ligt de echte poster er al)
/// - een start/finish-portaal
/// </summary>
public class RaceTrack : MonoBehaviour
{
    [Tooltip("bv. spa.track.json")]
    public TextAsset trackJson;

    [Tooltip("De poster als textuur (Assets/Race/Posters/spa.png) — ondergrond in chase-modus")]
    public Texture2D posterTexture;

    [Tooltip("Breedte van de poster in meter. 0 = waarde uit de JSON. Moet gelijk zijn aan de breedte in de Vuforia Target Manager.")]
    public float posterWidthOverride = 0f;

    [Header("Vangrails")]
    [Tooltip("Afstand van de wegrand tot de vangrail (gras/uitloopzone), in meter")]
    public float runoff = 0.006f;
    public float barrierHeight = 0.006f;
    public bool buildBarriers = true;

    [Tooltip("Toon het parcours als lijn in de Scene-view")]
    public bool drawGizmos = true;

    public string TrackId { get; private set; }
    public float PosterWidth { get; private set; }
    public float PosterHeight { get; private set; }
    public float HalfWidth { get; private set; }          // halve wegbreedte in meter
    public float BarrierDistance => HalfWidth + runoff;   // afstand middenlijn → vangrail
    public IReadOnlyList<Vector3> Points => points;       // lokaal t.o.v. dit GameObject
    public int Count => points.Count;

    readonly List<Vector3> points = new();
    GameObject ground;

    void Awake()
    {
        Load();
        BuildVisuals();
        SetGroundVisible(false);
    }

    // Inspector gewijzigd (bv. andere Track Json) → gele lijn opnieuw inladen
    void OnValidate() => points.Clear();

    public void Load()
    {
        points.Clear();
        if (trackJson == null)
        {
            Debug.LogError("[RaceTrack] geen trackJson ingesteld");
            return;
        }
        var j = JObject.Parse(trackJson.text);
        TrackId = (string)j["id"];
        PosterWidth = posterWidthOverride > 0 ? posterWidthOverride : (float)j["posterWidthMeters"];
        float hMeters = j["posterHeightMeters"]?.Value<float>() ?? PosterWidth * 190f / 277f;
        PosterHeight = hMeters * (PosterWidth / (float)j["posterWidthMeters"]);
        HalfWidth = (float)j["halfWidth"] * PosterWidth;
        foreach (var p in (JArray)j["points"])
            points.Add(new Vector3((float)p[0] * PosterWidth, 0f, (float)p[1] * PosterWidth));
    }

    // ------------------------------------------------------------------ geometrie

    public Vector3 Point(int i) => points[Wrap(i)];

    public int Wrap(int i) => ((i % Count) + Count) % Count;

    /// <summary>Richting van de weg bij waypoint i (lokaal, genormaliseerd).</summary>
    public Vector3 Direction(int i) => (Point(i + 1) - Point(i - 1)).normalized;

    /// <summary>Dichtstbijzijnde waypoint, zoekend rond een vorige index (snel) of overal (hint &lt; 0).</summary>
    public int Nearest(Vector3 local, int hint = -1, int window = 12)
    {
        int best = 0;
        float bestD = float.MaxValue;
        int from = hint < 0 ? 0 : hint - window;
        int to = hint < 0 ? Count - 1 : hint + window;
        for (int i = from; i <= to; i++)
        {
            float d = (Point(i) - local).sqrMagnitude;
            if (d < bestD) { bestD = d; best = Wrap(i); }
        }
        return best;
    }

    /// <summary>Dichtstbijzijnde punt op de middenlijn rond waypoint i, en de afstand ernaartoe.</summary>
    public Vector3 ClosestOnCenter(Vector3 local, int i, out float distance)
    {
        var a = Closest(local, Point(i - 1), Point(i));
        var b = Closest(local, Point(i), Point(i + 1));
        float da = Vector3.Distance(local, a), db = Vector3.Distance(local, b);
        distance = Mathf.Min(da, db);
        return da < db ? a : b;
    }

    public float DistanceToCenter(Vector3 local, int i)
    {
        ClosestOnCenter(local, i, out var d);
        return d;
    }

    static Vector3 Closest(Vector3 p, Vector3 a, Vector3 b)
    {
        Vector3 ab = b - a;
        float t = Mathf.Clamp01(Vector3.Dot(p - a, ab) / Mathf.Max(ab.sqrMagnitude, 1e-9f));
        return a + ab * t;
    }

    // ------------------------------------------------------------------ 3D-wereld

    public void SetGroundVisible(bool visible)
    {
        if (ground != null) ground.SetActive(visible);
    }

    void BuildVisuals()
    {
        if (Count < 3) return;
        var baseMat = DefaultMaterial();

        // ondergrond: de poster zelf (enkel zichtbaar in chase-modus)
        ground = new GameObject("Ground");
        ground.transform.SetParent(transform, false);
        ground.transform.localPosition = new Vector3(0, -0.0002f, 0);
        var gmesh = new Mesh { name = "PosterGround" };
        float hw = PosterWidth / 2, hh = PosterHeight / 2;
        gmesh.vertices = new[] { new Vector3(-hw, 0, -hh), new Vector3(-hw, 0, hh), new Vector3(hw, 0, hh), new Vector3(hw, 0, -hh) };
        gmesh.uv = new[] { new Vector2(0, 0), new Vector2(0, 1), new Vector2(1, 1), new Vector2(1, 0) };
        gmesh.triangles = new[] { 0, 1, 2, 0, 2, 3 };
        gmesh.RecalculateNormals();
        ground.AddComponent<MeshFilter>().sharedMesh = gmesh;
        var gmat = new Material(baseMat) { name = "PosterGround" };
        if (posterTexture != null)
        {
            gmat.mainTexture = posterTexture;
            if (gmat.HasProperty("_BaseMap")) gmat.SetTexture("_BaseMap", posterTexture);
        }
        SetColor(gmat, Color.white);
        ground.AddComponent<MeshRenderer>().sharedMaterial = gmat;

        // vangrails: afwisselend rood en wit, aan beide kanten van de weg
        if (buildBarriers)
        {
            var red = new Material(baseMat) { name = "BarrierRed" };
            SetColor(red, new Color(0.85f, 0.1f, 0.12f));
            var white = new Material(baseMat) { name = "BarrierWhite" };
            SetColor(white, new Color(0.95f, 0.95f, 0.95f));
            foreach (int side in new[] { -1, 1 })
            {
                BuildBarrierSide(side, true, red);
                BuildBarrierSide(side, false, white);
            }
        }

        // start/finish-portaal
        var dir = Direction(0);
        var right = Vector3.Cross(Vector3.up, dir).normalized;
        var gantry = new GameObject("StartGantry").transform;
        gantry.SetParent(transform, false);
        float span = BarrierDistance;
        float h = barrierHeight * 4f;
        var dark = new Material(baseMat);
        SetColor(dark, new Color(0.08f, 0.08f, 0.08f));
        Box(gantry, Point(0) + right * span + Vector3.up * h / 2, new Vector3(0.002f, h, 0.002f), dir, dark);
        Box(gantry, Point(0) - right * span + Vector3.up * h / 2, new Vector3(0.002f, h, 0.002f), dir, dark);
        Box(gantry, Point(0) + Vector3.up * h, new Vector3(span * 2 + 0.002f, 0.003f, 0.002f), dir, dark);
    }

    void BuildBarrierSide(int side, bool redSegments, Material mat)
    {
        var verts = new List<Vector3>();
        var tris = new List<int>();
        float off = BarrierDistance * side;
        float t = 0.0012f;   // dikte
        for (int i = 0; i < Count; i++)
        {
            bool isRed = (i / 2) % 2 == 0;
            if (isRed != redSegments) continue;
            Vector3 n0 = Vector3.Cross(Vector3.up, Direction(i)).normalized;
            Vector3 n1 = Vector3.Cross(Vector3.up, Direction(i + 1)).normalized;
            Vector3 a = Point(i) + n0 * off, b = Point(i + 1) + n1 * off;
            Vector3 ao = a + n0 * t * side, bo = b + n1 * t * side;
            Vector3 up = Vector3.up * barrierHeight;
            int s = verts.Count;
            // binnenkant, buitenkant en bovenkant
            verts.AddRange(new[] { a, b, b + up, a + up, ao, bo, bo + up, ao + up });
            int[] q =
            {
                0, 2, 1, 0, 3, 2,   0, 1, 2, 0, 2, 3,    // binnenkant (dubbelzijdig)
                4, 5, 6, 4, 6, 7,   4, 6, 5, 4, 7, 6,    // buitenkant (dubbelzijdig)
                3, 7, 6, 3, 6, 2,   3, 6, 7, 3, 2, 6,    // bovenkant
            };
            foreach (var k in q) tris.Add(s + k);
        }
        var mesh = new Mesh { name = $"Barrier_{side}_{(redSegments ? "red" : "white")}" };
        mesh.indexFormat = UnityEngine.Rendering.IndexFormat.UInt32;
        mesh.SetVertices(verts);
        mesh.SetTriangles(tris, 0);
        mesh.RecalculateNormals();
        var go = new GameObject(mesh.name);
        go.transform.SetParent(transform, false);
        go.AddComponent<MeshFilter>().sharedMesh = mesh;
        go.AddComponent<MeshRenderer>().sharedMaterial = mat;
    }

    static void Box(Transform parent, Vector3 localPos, Vector3 size, Vector3 forward, Material mat)
    {
        var go = GameObject.CreatePrimitive(PrimitiveType.Cube);
        Destroy(go.GetComponent<Collider>());
        go.transform.SetParent(parent, false);
        go.transform.localPosition = localPos;
        go.transform.localRotation = Quaternion.LookRotation(forward, Vector3.up);
        go.transform.localScale = size;
        go.GetComponent<Renderer>().sharedMaterial = mat;
    }

    /// <summary>Het standaardmateriaal van de render pipeline (zit altijd in de build).</summary>
    static Material DefaultMaterial()
    {
        var tmp = GameObject.CreatePrimitive(PrimitiveType.Cube);
        var mat = tmp.GetComponent<Renderer>().sharedMaterial;
        Destroy(tmp);
        return mat;
    }

    static void SetColor(Material m, Color c)
    {
        m.color = c;
        if (m.HasProperty("_BaseColor")) m.SetColor("_BaseColor", c);
    }

    void OnDrawGizmos()
    {
        if (!drawGizmos || trackJson == null) return;
        if (points.Count == 0) Load();
        Gizmos.matrix = transform.localToWorldMatrix;
        Gizmos.color = Color.yellow;
        for (int i = 0; i < Count; i++) Gizmos.DrawLine(Point(i), Point(i + 1));
        Gizmos.color = Color.green;
        Gizmos.DrawSphere(Point(0), HalfWidth * 0.5f);
    }
}
