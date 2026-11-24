using UnityEngine;

/// <summary>
/// Extra vormen voor MeshBuilder (bollen, eieren, cilinders, kegels, sterren...) met een vrije rotatie.
/// Elke driehoek krijgt zijn eigen hoekpunten (low-poly, facetten) en wordt automatisch naar buiten gedraaid.
/// </summary>
public static class SeasonMesh
{
    /// <summary>Driehoek die zichtbaar is vanaf de kant waar 'outward' naar wijst.</summary>
    public static void Face3(this MeshBuilder mb, Vector3 a, Vector3 b, Vector3 c, Vector3 outward)
    {
        if (Vector3.Dot(Vector3.Cross(b - a, c - a), outward) < 0) (b, c) = (c, b);
        int s = mb.Count;
        mb.Vert(a, Vector2.zero);
        mb.Vert(b, new Vector2(1, 0));
        mb.Vert(c, new Vector2(0, 1));
        mb.Tri(s, s + 1, s + 2);
    }

    /// <summary>Driehoek die van beide kanten zichtbaar is (vlaggetjes, vleugels, spinnenweb).</summary>
    public static void TwoSided(this MeshBuilder mb, Vector3 a, Vector3 b, Vector3 c)
    {
        var n = Vector3.Cross(b - a, c - a);
        mb.Face3(a, b, c, n);
        mb.Face3(a, b, c, -n);
    }

    static void Quad4(MeshBuilder mb, Vector3 a, Vector3 b, Vector3 c, Vector3 d, Vector3 outward)
    {
        mb.Face3(a, b, c, outward);
        mb.Face3(a, c, d, outward);
    }

    /// <summary>Ellipsoïde rond c. egg &gt; 0 maakt de bovenkant smaller (ei-vorm).</summary>
    public static void Ellipsoid(this MeshBuilder mb, Vector3 c, Vector3 r, Quaternion rot, int seg = 8, float egg = 0f)
    {
        seg = Mathf.Max(4, seg);
        int rings = Mathf.Max(3, seg / 2);
        Vector3 P(int i, int j)
        {
            float th = Mathf.PI * i / rings, ph = 2f * Mathf.PI * j / seg;
            float y = Mathf.Cos(th);
            float k = 1f - egg * Mathf.Max(0f, y);
            var p = new Vector3(Mathf.Sin(th) * Mathf.Cos(ph) * r.x * k, y * r.y, Mathf.Sin(th) * Mathf.Sin(ph) * r.z * k);
            return c + rot * p;
        }
        for (int i = 0; i < rings; i++)
            for (int j = 0; j < seg; j++)
            {
                Vector3 a = P(i, j), b = P(i, j + 1), cc = P(i + 1, j + 1), d = P(i + 1, j);
                var o = (a + b + cc + d) / 4f - c;
                if (i < rings - 1) mb.Face3(a, cc, d, o);
                if (i > 0) mb.Face3(a, b, cc, o);
            }
    }

    public static void Sphere(this MeshBuilder mb, Vector3 c, float r, int seg = 8) => mb.Ellipsoid(c, Vector3.one * r, Quaternion.identity, seg);

    /// <summary>Balk met willekeurige rotatie.</summary>
    public static void BoxR(this MeshBuilder mb, Vector3 c, Vector3 size, Quaternion rot)
    {
        Vector3 X = rot * Vector3.right * size.x / 2, Y = rot * Vector3.up * size.y / 2, Z = rot * Vector3.forward * size.z / 2;
        Vector3 P(int x, int y, int z) => c + X * x + Y * y + Z * z;
        Quad4(mb, P(-1, -1, 1), P(-1, 1, 1), P(1, 1, 1), P(1, -1, 1), Z);
        Quad4(mb, P(-1, -1, -1), P(-1, 1, -1), P(1, 1, -1), P(1, -1, -1), -Z);
        Quad4(mb, P(1, -1, -1), P(1, 1, -1), P(1, 1, 1), P(1, -1, 1), X);
        Quad4(mb, P(-1, -1, -1), P(-1, 1, -1), P(-1, 1, 1), P(-1, -1, 1), -X);
        Quad4(mb, P(-1, 1, -1), P(1, 1, -1), P(1, 1, 1), P(-1, 1, 1), Y);
        Quad4(mb, P(-1, -1, -1), P(1, -1, -1), P(1, -1, 1), P(-1, -1, 1), -Y);
    }

    /// <summary>Balk van punt a naar punt b (bv. een tak of een draadje).</summary>
    public static void Stick(this MeshBuilder mb, Vector3 a, Vector3 b, float thickness)
    {
        var d = b - a;
        if (d.sqrMagnitude < 1e-12f) return;
        var up = Mathf.Abs(Vector3.Dot(d.normalized, Vector3.up)) > 0.95f ? Vector3.forward : Vector3.up;
        mb.BoxR((a + b) / 2f, new Vector3(thickness, thickness, d.magnitude), Quaternion.LookRotation(d, up));
    }

    /// <summary>Cilinder rond de as rot*up, met deksels. c = midden.</summary>
    public static void Cylinder(this MeshBuilder mb, Vector3 c, float r, float h, Quaternion rot, int seg = 10)
    {
        var up = rot * Vector3.up;
        var top = c + up * h / 2f;
        var bot = c - up * h / 2f;
        for (int k = 0; k < seg; k++)
        {
            float a0 = k * Mathf.PI * 2f / seg, a1 = (k + 1) * Mathf.PI * 2f / seg;
            var o0 = rot * new Vector3(Mathf.Cos(a0), 0, Mathf.Sin(a0)) * r;
            var o1 = rot * new Vector3(Mathf.Cos(a1), 0, Mathf.Sin(a1)) * r;
            Quad4(mb, bot + o0, top + o0, top + o1, bot + o1, o0 + o1);
            mb.Face3(top, top + o0, top + o1, up);
            mb.Face3(bot, bot + o0, bot + o1, -up);
        }
    }

    /// <summary>Kegel: grondvlak rond 'basePos', punt op rot*up*h.</summary>
    public static void ConeR(this MeshBuilder mb, Vector3 basePos, float r, float h, Quaternion rot, int seg = 10)
    {
        var up = rot * Vector3.up;
        var tip = basePos + up * h;
        for (int k = 0; k < seg; k++)
        {
            float a0 = k * Mathf.PI * 2f / seg, a1 = (k + 1) * Mathf.PI * 2f / seg;
            var p0 = basePos + rot * new Vector3(Mathf.Cos(a0), 0, Mathf.Sin(a0)) * r;
            var p1 = basePos + rot * new Vector3(Mathf.Cos(a1), 0, Mathf.Sin(a1)) * r;
            mb.Face3(tip, p0, p1, (p0 + p1) / 2f - basePos + up * r * 0.3f);
            mb.Face3(basePos, p0, p1, -up);
        }
    }

    /// <summary>Klein achtvlak: goedkoop lichtje, bal of bloemhart.</summary>
    public static void Octa(this MeshBuilder mb, Vector3 c, float r)
    {
        var ax = new[] { Vector3.right, Vector3.forward, Vector3.left, Vector3.back };
        for (int k = 0; k < 4; k++)
        {
            var a = c + ax[k] * r;
            var b = c + ax[(k + 1) % 4] * r;
            mb.Face3(c + Vector3.up * r, a, b, a + b - 2 * c + Vector3.up * r);
            mb.Face3(c - Vector3.up * r, a, b, a + b - 2 * c - Vector3.up * r);
        }
    }

    /// <summary>Vijfpuntige ster (dik), plat in het vlak loodrecht op rot*forward.</summary>
    public static void Star(this MeshBuilder mb, Vector3 c, float r, Quaternion rot)
    {
        var f = rot * Vector3.forward * r * 0.18f;
        var pts = new Vector3[10];
        for (int k = 0; k < 10; k++)
        {
            float a = Mathf.PI / 2f + k * Mathf.PI / 5f;
            float rr = k % 2 == 0 ? r : r * 0.45f;
            pts[k] = c + rot * new Vector3(Mathf.Cos(a) * rr, Mathf.Sin(a) * rr, 0);
        }
        for (int k = 0; k < 10; k++)
        {
            var a = pts[k];
            var b = pts[(k + 1) % 10];
            mb.Face3(c + f, a, b, f);
            mb.Face3(c - f, a, b, -f);
        }
    }
}
