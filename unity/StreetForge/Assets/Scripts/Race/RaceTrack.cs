using System.Collections.Generic;
using Newtonsoft.Json.Linq;
using UnityEngine;

/// <summary>
/// Het parcours van één racetrack-poster, ingelezen uit een *.track.json
/// (gegenereerd samen met de poster, zie docs/print/).
///
/// Coördinaten: de poster ligt in het XZ-vlak van het Image Target,
/// X = rechts, Z = boven op de afdruk, Y = omhoog uit de poster. Eenheid = meter.
/// Zet dit script op een leeg GameObject als child van het Image Target.
/// </summary>
public class RaceTrack : MonoBehaviour
{
    [Tooltip("campus.track.json")]
    public TextAsset trackJson;

    [Tooltip("Breedte van de poster in meter. 0 = waarde uit de JSON. Moet gelijk zijn aan de breedte in de Vuforia Target Manager.")]
    public float posterWidthOverride = 0f;

    [Tooltip("Toon het parcours als lijn in de Scene-view")]
    public bool drawGizmos = true;

    public string TrackId { get; private set; }
    public float PosterWidth { get; private set; }
    public float HalfWidth { get; private set; }          // halve wegbreedte in meter
    public IReadOnlyList<Vector3> Points => points;       // lokaal t.o.v. dit GameObject
    public int Count => points.Count;

    readonly List<Vector3> points = new();

    void Awake() => Load();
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
        HalfWidth = (float)j["halfWidth"] * PosterWidth;
        foreach (var p in (JArray)j["points"])
            points.Add(new Vector3((float)p[0] * PosterWidth, 0f, (float)p[1] * PosterWidth));
    }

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

    /// <summary>Afstand van een punt tot de middenlijn rond waypoint i.</summary>
    public float DistanceToCenter(Vector3 local, int i)
    {
        float a = DistToSegment(local, Point(i - 1), Point(i));
        float b = DistToSegment(local, Point(i), Point(i + 1));
        return Mathf.Min(a, b);
    }

    static float DistToSegment(Vector3 p, Vector3 a, Vector3 b)
    {
        Vector3 ab = b - a;
        float t = Mathf.Clamp01(Vector3.Dot(p - a, ab) / Mathf.Max(ab.sqrMagnitude, 1e-9f));
        return Vector3.Distance(p, a + ab * t);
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
