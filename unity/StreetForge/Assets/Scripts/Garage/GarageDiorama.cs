using System.Collections;
using UnityEngine;

/// <summary>
/// Mini-garage rond de auto op de Model Target (op schaal van de print, in meter):
/// epoxyvloer met parkeervak, achterwand met het StreetForge-logo, gereedschapskast,
/// bandenstapel, lichtbalk en een pylon. Plus een zachte schaduw onder de auto
/// (die blijft ook zichtbaar als de garage uit staat).
///
/// Wordt door GarageController aangemaakt. Nodig in Assets/Resources/Garage/:
/// - GarageLit.mat     (shader Universal Render Pipeline/Lit)
/// - GarageShadow.mat  (shader Universal Render Pipeline/Unlit, Surface Type = Transparent)
/// - floor.png, wall.png, chest.png, shadow.png (staan in de repo)
/// </summary>
public class GarageDiorama : MonoBehaviour
{
    const float FloorW = 0.32f, FloorD = 0.40f, WallH = 0.15f;

    GameObject decor;
    Material lit, unlit;
    Material shadowMat;
    Transform floorT, baseT, wallT, wallFrontT, barT, tubesT;
    Transform[] props;
    public bool IntroPlayed { get; private set; }
    GameObject season;

    /// <summary>Kerst/halloween/pasen-versiering in de garage (zie SeasonDecor). Hangt onder de decor,
    /// dus de knop "garage uit" verbergt ze mee.</summary>
    public void SetSeason(string theme)
    {
        if (season != null) Destroy(season);
        season = decor != null ? SeasonDecor.BuildGarage(decor.transform, MakeMat, theme) : null;
        // nog voor de intro? dan pas laten verschijnen als de garage "aangaat"
        if (season != null && !IntroPlayed) season.transform.localScale = Vector3.zero;
    }

    Material MakeMat(string name, Color c, float smooth, bool glow)
    {
        c.a = 1f;
        var m = glow ? Unlit(null, c) : Lit(null, c, smooth);
        m.name = name;
        return m;
    }

    public static GarageDiorama Build(Transform target)
    {
        var go = new GameObject("GarageDiorama");
        go.transform.SetParent(target, false);
        var d = go.AddComponent<GarageDiorama>();
        d.Create();
        return d;
    }

    public bool DecorVisible
    {
        get => decor != null && decor.activeSelf;
        set { if (decor != null) decor.SetActive(value); }
    }

    // ------------------------------------------------------------------ materialen

    Material Lit(Texture2D tex, Color color, float smooth, float metal = 0f)
    {
        var m = lit != null ? new Material(lit) : new Material(Shader.Find("Universal Render Pipeline/Lit"));
        if (m.HasProperty("_BaseMap")) m.SetTexture("_BaseMap", tex);
        if (m.HasProperty("_BaseColor")) m.SetColor("_BaseColor", color);
        if (m.HasProperty("_Smoothness")) m.SetFloat("_Smoothness", smooth);
        if (m.HasProperty("_Metallic")) m.SetFloat("_Metallic", metal);
        return m;
    }

    Material Unlit(Texture2D tex, Color color)
    {
        var m = unlit != null ? new Material(unlit) : new Material(Shader.Find("Universal Render Pipeline/Unlit"));
        if (m.HasProperty("_BaseMap")) m.SetTexture("_BaseMap", tex);
        if (m.HasProperty("_BaseColor")) m.SetColor("_BaseColor", color);
        return m;
    }

    // ------------------------------------------------------------------ opbouw

    void Create()
    {
        lit = Resources.Load<Material>("Garage/GarageLit");
        unlit = Resources.Load<Material>("Garage/GarageShadow");
        if (lit == null || unlit == null)
            Debug.LogWarning("[Garage] maak Assets/Resources/Garage/GarageLit.mat en GarageShadow.mat aan (zie GarageDiorama.cs)");

        var floorTex = Resources.Load<Texture2D>("Garage/floor");
        var wallTex = Resources.Load<Texture2D>("Garage/wall");
        var chestTex = Resources.Load<Texture2D>("Garage/chest");
        var shadowTex = Resources.Load<Texture2D>("Garage/shadow");

        // --- schaduw (altijd zichtbaar)
        var sh = new MeshBuilder();
        float sw = 0.135f, sl = 0.255f, y = 0.0008f;
        sh.Quad(new Vector3(-sw / 2, y, -sl / 2), new Vector3(-sw / 2, y, sl / 2), new Vector3(sw / 2, y, sl / 2), new Vector3(sw / 2, y, -sl / 2),
            new Vector2(0, 0), new Vector2(0, 1), new Vector2(1, 1), new Vector2(1, 0));
        shadowMat = Unlit(shadowTex, Color.black);
        sh.Create("CarShadow", transform, shadowMat);

        decor = new GameObject("Decor");
        decor.transform.SetParent(transform, false);
        var root = decor.transform;

        // --- sokkel + vloer
        var baseMb = new MeshBuilder();
        baseMb.Box(new Vector3(0, -0.0045f, 0), new Vector3(FloorW, 0.009f, FloorD), Vector3.forward);
        baseT = baseMb.Create("Base", root, Lit(null, new Color(0.08f, 0.08f, 0.09f), 0.4f)).transform;

        var floor = new MeshBuilder();
        float x0 = -FloorW / 2, x1 = FloorW / 2, z0 = -FloorD / 2, z1 = FloorD / 2;
        // UV zo dat de vloer rechtop leesbaar is vanaf de voorkant van de auto (camera op +Z)
        floor.Quad(new Vector3(x0, 0.0002f, z0), new Vector3(x0, 0.0002f, z1), new Vector3(x1, 0.0002f, z1), new Vector3(x1, 0.0002f, z0),
            new Vector2(1, 1), new Vector2(1, 0), new Vector2(0, 0), new Vector2(0, 1));
        floorT = floor.Create("Floor", root, Lit(floorTex, Color.white, 0.75f)).transform;

        // --- achterwand (voorkant met logo, rest donker)
        float wz = z0 + 0.003f;
        var wallBody = new MeshBuilder();
        wallBody.Box(new Vector3(0, WallH / 2, z0), new Vector3(FloorW, WallH, 0.006f), Vector3.forward);
        wallT = wallBody.Create("WallBody", root, Lit(null, new Color(0.2f, 0.2f, 0.22f), 0.3f)).transform;
        var wall = new MeshBuilder();
        wall.Quad(new Vector3(x1, 0, wz + 0.0005f), new Vector3(x1, WallH, wz + 0.0005f), new Vector3(x0, WallH, wz + 0.0005f), new Vector3(x0, 0, wz + 0.0005f),
            new Vector2(0, 0), new Vector2(0, 1), new Vector2(1, 1), new Vector2(1, 0));
        // de afbeelding moet van links naar rechts leesbaar zijn vanaf de voorkant (u = 0 links)
        wallFrontT = wall.Create("WallFront", root, Lit(wallTex, Color.white, 0.25f)).transform;

        // --- lichtbalk aan de muur
        var bar = new MeshBuilder();
        bar.Box(new Vector3(0, WallH - 0.004f, z0 + 0.018f), new Vector3(0.24f, 0.006f, 0.03f), Vector3.forward);
        bar.Box(new Vector3(-0.1f, WallH - 0.004f, z0 + 0.008f), new Vector3(0.004f, 0.004f, 0.012f), Vector3.forward);
        bar.Box(new Vector3(0.1f, WallH - 0.004f, z0 + 0.008f), new Vector3(0.004f, 0.004f, 0.012f), Vector3.forward);
        barT = bar.Create("LightBar", root, Lit(null, new Color(0.1f, 0.1f, 0.11f), 0.5f, 0.6f)).transform;
        var tubes = new MeshBuilder();
        for (int k = -1; k <= 1; k += 2)
            tubes.Box(new Vector3(k * 0.055f, WallH - 0.0075f, z0 + 0.022f), new Vector3(0.09f, 0.0015f, 0.008f), Vector3.forward);
        tubesT = tubes.Create("LightTubes", root, Unlit(null, new Color(1f, 0.98f, 0.92f))).transform;

        // --- gereedschapskast rechtsachter
        var chestPos = new Vector3(0.112f, 0, z0 + 0.03f);
        var chest = new MeshBuilder();
        chest.Box(chestPos + new Vector3(0, 0.036f, 0), new Vector3(0.062f, 0.072f, 0.036f), Vector3.forward);
        chest.Box(chestPos + new Vector3(0, 0.0745f, 0), new Vector3(0.064f, 0.003f, 0.038f), Vector3.forward);   // werkblad
        var chestGo = chest.Create("ToolChest", root, Lit(null, new Color(0.72f, 0.06f, 0.08f), 0.55f));
        var chestFront = new MeshBuilder();
        float cz = chestPos.z + 0.0182f, cx0 = chestPos.x - 0.03f, cx1 = chestPos.x + 0.03f;
        chestFront.Quad(new Vector3(cx1, 0.002f, cz), new Vector3(cx1, 0.07f, cz), new Vector3(cx0, 0.07f, cz), new Vector3(cx0, 0.002f, cz),
            new Vector2(1, 0), new Vector2(1, 1), new Vector2(0, 1), new Vector2(0, 0));
        var chestFrontGo = chestFront.Create("ToolChestFront", root, Lit(chestTex, Color.white, 0.55f));

        // --- bandenstapel linksachter
        var tires = new MeshBuilder();
        var rims = new MeshBuilder();
        var tirePos = new Vector3(-0.115f, 0, z0 + 0.03f);
        for (int k = 0; k < 4; k++)
        {
            var c = tirePos + new Vector3(0, 0.0065f + k * 0.0125f, 0);
            Cylinder(tires, c, 0.0165f, 0.012f, 28);
            Cylinder(rims, c + new Vector3(0, 0.0002f, 0), 0.0105f, 0.0124f, 20);
        }
        var tiresGo = tires.Create("Tires", root, Lit(null, new Color(0.03f, 0.03f, 0.03f), 0.15f));
        var rimsGo = rims.Create("TireRims", root, Lit(null, new Color(0.6f, 0.6f, 0.62f), 0.7f, 1f));

        // --- pylon rechtsvoor
        var cone = new MeshBuilder();
        var conePos = new Vector3(0.125f, 0, z1 - 0.035f);
        cone.Box(conePos + new Vector3(0, 0.001f, 0), new Vector3(0.024f, 0.002f, 0.024f), Vector3.forward);
        cone.Cone(conePos + new Vector3(0, 0.002f, 0), 0.0095f, 0.034f, 20, 0f);
        var coneGo = cone.Create("Cone", root, Lit(null, new Color(0.95f, 0.35f, 0.05f), 0.5f));
        var band = new MeshBuilder();
        band.Cone(conePos + new Vector3(0, 0.0165f, 0), 0.0057f, 0.0195f, 20, 0f);
        var bandGo = band.Create("ConeBand", root, Lit(null, new Color(0.95f, 0.95f, 0.95f), 0.5f));
        props = new[] { chestGo.transform, chestFrontGo.transform, tiresGo.transform, rimsGo.transform, coneGo.transform, bandGo.transform };
        foreach (var t in props) PivotAtBottom(t);
    }

    // ------------------------------------------------------------------ intro: de garage "gaat aan"

    /// <summary>Vloer schuift open, muur komt omhoog, spullen verschijnen, tl-lampen flikkeren aan.</summary>
    public IEnumerator PlayIntro()
    {
        IntroPlayed = true;
        var all = new[] { floorT, baseT, wallT, wallFrontT, barT, tubesT };
        foreach (var t in all) if (t) t.localScale = Vector3.zero;
        foreach (var t in props) if (t) t.localScale = Vector3.zero;
        SetShadowAlpha(0);

        yield return Animate(0.45f, e =>
        {
            var s = new Vector3(e, 1, e);
            floorT.localScale = s; baseT.localScale = s;
        });
        yield return Animate(0.4f, e =>
        {
            var s = new Vector3(1, e, 1);
            wallT.localScale = s; wallFrontT.localScale = s; barT.localScale = s;
        });
        tubesT.localScale = Vector3.one;
        // tl-lampen flikkeren aan
        foreach (var on in new[] { true, false, true, false, false, true })
        {
            tubesT.gameObject.SetActive(on);
            yield return new WaitForSeconds(0.07f);
        }
        for (int i = 0; i < props.Length; i++)
        {
            var t = props[i];
            StartCoroutine(Animate(0.25f, e => { if (t) t.localScale = Vector3.one * Back(e); }));
            if (i % 2 == 1) yield return new WaitForSeconds(0.08f);
        }
        if (season != null)
        {
            var st = season.transform;
            st.localScale = Vector3.zero;
            yield return Animate(0.35f, e => { if (st) st.localScale = Vector3.one * Back(e); });
        }
    }

    /// <summary>Zet het draaipunt van een object onderaan in het midden (zodat het "op zijn plek" opschaalt).</summary>
    static void PivotAtBottom(Transform t)
    {
        var mf = t.GetComponent<MeshFilter>();
        if (mf == null || mf.sharedMesh == null) return;
        var mesh = mf.sharedMesh;
        var b = mesh.bounds;
        var pivot = new Vector3(b.center.x, b.min.y, b.center.z);
        var v = mesh.vertices;
        for (int i = 0; i < v.Length; i++) v[i] -= pivot;
        mesh.vertices = v;
        mesh.RecalculateBounds();
        t.localPosition += pivot;
    }

    public void SetShadowAlpha(float a)
    {
        if (shadowMat != null && shadowMat.HasProperty("_BaseColor")) shadowMat.SetColor("_BaseColor", new Color(0, 0, 0, a));
    }

    public static IEnumerator Animate(float duration, System.Action<float> step)
    {
        for (float t = 0; t < duration; t += Time.deltaTime)
        {
            float x = t / duration;
            step(1 - (1 - x) * (1 - x) * (1 - x));   // ease-out
            yield return null;
        }
        step(1);
    }

    /// <summary>klein "pop"-effect: schiet iets voorbij 1 en veert terug.</summary>
    static float Back(float x) => 1 + 1.7f * Mathf.Pow(x - 1, 3) + 0.7f * Mathf.Pow(x - 1, 2);

    /// <summary>staande cilinder (as = Y) met deksels.</summary>
    static void Cylinder(MeshBuilder mb, Vector3 center, float r, float h, int seg)
    {
        float y0 = center.y - h / 2, y1 = center.y + h / 2;
        for (int k = 0; k < seg; k++)
        {
            float a0 = k * Mathf.PI * 2 / seg, a1 = (k + 1) * Mathf.PI * 2 / seg;
            var p0 = new Vector3(center.x + Mathf.Cos(a0) * r, 0, center.z + Mathf.Sin(a0) * r);
            var p1 = new Vector3(center.x + Mathf.Cos(a1) * r, 0, center.z + Mathf.Sin(a1) * r);
            // mantel (met de klok mee gezien van buiten)
            mb.Quad(new Vector3(p0.x, y0, p0.z), new Vector3(p0.x, y1, p0.z), new Vector3(p1.x, y1, p1.z), new Vector3(p1.x, y0, p1.z),
                new Vector2(0, 0), new Vector2(0, 1), new Vector2(1, 1), new Vector2(1, 0));
            // deksels
            int s = mb.Count;
            mb.Vert(new Vector3(center.x, y1, center.z), Vector2.zero);
            mb.Vert(new Vector3(p0.x, y1, p0.z), Vector2.zero);
            mb.Vert(new Vector3(p1.x, y1, p1.z), Vector2.zero);
            mb.Tri(s, s + 2, s + 1);
            s = mb.Count;
            mb.Vert(new Vector3(center.x, y0, center.z), Vector2.zero);
            mb.Vert(new Vector3(p0.x, y0, p0.z), Vector2.zero);
            mb.Vert(new Vector3(p1.x, y0, p1.z), Vector2.zero);
            mb.Tri(s, s + 1, s + 2);
        }
    }
}
