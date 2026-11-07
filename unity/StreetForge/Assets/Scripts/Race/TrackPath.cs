using System.Collections.Generic;
using UnityEngine;

/// <summary>
/// Een gesloten parcours als lijst punten in het XZ-vlak (lokaal, Y = omhoog).
/// Index 0 = start/finish, oplopende index = rijrichting.
/// Wordt gebruikt voor het live-circuit (ware grootte, in meter).
/// </summary>
public class TrackPath
{
    public readonly List<Vector3> points = new();
    public float[] arc;          // afgelegde afstand tot punt i
    public float[] curvature;    // 1/m, positief = bocht naar rechts
    public float Length { get; private set; }
    public int Count => points.Count;

    // ------------------------------------------------------------------ opbouw

    /// <summary>
    /// Maakt een live-parcours uit de genormaliseerde posterpunten (u rechts, v boven):
    /// geschaald tot 'lapLength' meter, vloeiend herbemonsterd om de 'step' meter,
    /// en haarspeldbochten verzacht tot een straal van minstens 'minRadius' meter.
    /// </summary>
    public static TrackPath FromPoster(IReadOnlyList<Vector2> uv, float lapLength, float step, float minRadius, out float scale)
    {
        // 1) schaal: posterlengte → lapLength
        float posterLen = 0;
        for (int i = 0; i < uv.Count; i++) posterLen += Vector2.Distance(uv[i], uv[(i + 1) % uv.Count]);
        scale = lapLength / Mathf.Max(posterLen, 1e-6f);

        // 2) Catmull-Rom verdichten (×8) en daarna op gelijke afstanden herbemonsteren
        var dense = new List<Vector2>();
        int n = uv.Count;
        for (int i = 0; i < n; i++)
        {
            Vector2 p0 = uv[(i - 1 + n) % n] * scale, p1 = uv[i] * scale, p2 = uv[(i + 1) % n] * scale, p3 = uv[(i + 2) % n] * scale;
            for (int k = 0; k < 8; k++)
            {
                float t = k / 8f, t2 = t * t, t3 = t2 * t;
                dense.Add(0.5f * (2 * p1 + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3));
            }
        }
        var cum = new float[dense.Count + 1];
        for (int i = 0; i < dense.Count; i++) cum[i + 1] = cum[i] + Vector2.Distance(dense[i], dense[(i + 1) % dense.Count]);
        float total = cum[dense.Count];
        int m = Mathf.Max(16, Mathf.RoundToInt(total / step));
        var pts = new Vector2[m];
        int seg = 0;
        for (int i = 0; i < m; i++)
        {
            float s = total * i / m;
            while (seg < dense.Count - 1 && cum[seg + 1] < s) seg++;
            float segLen = Mathf.Max(cum[seg + 1] - cum[seg], 1e-6f);
            pts[i] = Vector2.Lerp(dense[seg], dense[(seg + 1) % dense.Count], (s - cum[seg]) / segLen);
        }

        // 3) te scherpe bochten verzachten (lokaal gladstrijken waar de straal te klein is)
        var mask = new float[m];
        for (int iter = 0; iter < 400; iter++)
        {
            bool any = false;
            for (int i = 0; i < m; i++)
            {
                mask[i] = Radius(pts, i, 3) < minRadius ? 1f : 0f;
                if (mask[i] > 0) any = true;
            }
            if (!any) break;
            for (int spread = 0; spread < 4; spread++)
            {
                var copy = (float[])mask.Clone();
                for (int i = 0; i < m; i++) mask[i] = Mathf.Max(copy[i], Mathf.Max(copy[(i + 1) % m], copy[(i - 1 + m) % m]));
            }
            var next = (Vector2[])pts.Clone();
            for (int i = 0; i < m; i++)
            {
                if (mask[i] <= 0) continue;
                var avg = 0.5f * (pts[(i - 1 + m) % m] + pts[(i + 1) % m]);
                next[i] = pts[i] + 0.5f * (avg - pts[i]);
            }
            pts = next;
        }

        var path = new TrackPath();
        foreach (var p in pts) path.points.Add(new Vector3(p.x, 0, p.y));
        path.Measure();
        return path;
    }

    static float Radius(Vector2[] q, int i, int k)
    {
        int m = q.Length;
        Vector2 a = q[(i - k + m) % m], b = q[i], c = q[(i + k) % m];
        float ab = Vector2.Distance(a, b), bc = Vector2.Distance(b, c), ca = Vector2.Distance(c, a);
        float cross = Mathf.Abs((b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x));
        return ab * bc * ca / Mathf.Max(2 * cross, 1e-6f);
    }

    void Measure()
    {
        int n = Count;
        arc = new float[n];
        curvature = new float[n];
        float s = 0;
        for (int i = 0; i < n; i++)
        {
            arc[i] = s;
            s += Vector3.Distance(Point(i), Point(i + 1));
        }
        Length = s;
        for (int i = 0; i < n; i++)
        {
            var d0 = Direction(i - 3);
            var d1 = Direction(i + 3);
            float ang = Vector3.SignedAngle(d0, d1, Vector3.up) * Mathf.Deg2Rad;
            float dist = Vector3.Distance(Point(i - 3), Point(i + 3));
            curvature[i] = ang / Mathf.Max(dist, 1e-3f);
        }
    }

    // ------------------------------------------------------------------ geometrie

    public int Wrap(int i) => ((i % Count) + Count) % Count;
    public Vector3 Point(int i) => points[Wrap(i)];
    public Vector3 Direction(int i) => (Point(i + 1) - Point(i - 1)).normalized;
    /// <summary>Rechterkant van de weg bij punt i.</summary>
    public Vector3 Right(int i) => Vector3.Cross(Vector3.up, Direction(i)).normalized;

    public int Nearest(Vector3 local, int hint = -1, int window = 20)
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

    /// <summary>Dichtstbijzijnde punt op de middenlijn rond punt i, de afstand, en de kant (+1 rechts, -1 links).</summary>
    public Vector3 ClosestOnCenter(Vector3 local, int i, out float distance, out int side)
    {
        var a = Closest(local, Point(i - 1), Point(i));
        var b = Closest(local, Point(i), Point(i + 1));
        float da = Vector3.Distance(local, a), db = Vector3.Distance(local, b);
        var c = da < db ? a : b;
        distance = Mathf.Min(da, db);
        side = Vector3.Dot(local - c, Right(i)) >= 0 ? 1 : -1;
        return c;
    }

    static Vector3 Closest(Vector3 p, Vector3 a, Vector3 b)
    {
        Vector3 ab = b - a;
        float t = Mathf.Clamp01(Vector3.Dot(p - a, ab) / Mathf.Max(ab.sqrMagnitude, 1e-9f));
        return a + ab * t;
    }

    /// <summary>Voor elk punt: de afstand tot het dichtste stuk weg dat minstens 'minArc' meter verder ligt
    /// (bv. een parallel stuk van het circuit). Bepaalt hoe ver de vangrail mag staan.</summary>
    public float[] Clearance(float minArc)
    {
        int n = Count;
        var c = new float[n];
        for (int i = 0; i < n; i++)
        {
            float best = float.MaxValue;
            var p = points[i];
            for (int j = 0; j < n; j++)
            {
                float da = Mathf.Abs(arc[i] - arc[j]);
                da = Mathf.Min(da, Length - da);
                if (da < minArc) continue;
                float d = (points[j] - p).sqrMagnitude;
                if (d < best) best = d;
            }
            c[i] = best == float.MaxValue ? 1e4f : Mathf.Sqrt(best);
        }
        return c;
    }
}
