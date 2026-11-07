using UnityEngine;

/// <summary>
/// Texturen voor het live-circuit, met code gemaakt (geen externe bestanden nodig).
/// </summary>
public static class ProceduralTextures
{
    static Texture2D New(int w, int h, string name, bool repeat = true)
    {
        var t = new Texture2D(w, h, TextureFormat.RGBA32, true)
        {
            name = name,
            wrapMode = repeat ? TextureWrapMode.Repeat : TextureWrapMode.Clamp,
            filterMode = FilterMode.Trilinear,
            anisoLevel = 4,
        };
        return t;
    }

    static float Noise(float x, float y, float scale) => Mathf.PerlinNoise(x * scale + 13.1f, y * scale + 7.7f);

    /// <summary>Asfalt; u = dwars over de weg (witte randlijnen), v = langs de weg.</summary>
    public static Texture2D Asphalt()
    {
        const int W = 256, H = 256;
        var t = New(W, H, "Asphalt");
        var px = new Color32[W * H];
        var rng = new System.Random(1);
        for (int y = 0; y < H; y++)
        for (int x = 0; x < W; x++)
        {
            float n = 0.22f + 0.05f * Noise(x, y, 0.08f) + 0.04f * (float)rng.NextDouble();
            // rijsporen: iets donkerder waar de banden rijden
            float u = x / (float)W;
            n -= 0.025f * Mathf.Exp(-Mathf.Pow((u - 0.33f) / 0.06f, 2)) + 0.025f * Mathf.Exp(-Mathf.Pow((u - 0.67f) / 0.06f, 2));
            Color c = new Color(n, n, n * 1.04f);
            if (u < 0.035f || u > 0.965f) c = new Color(0.92f, 0.92f, 0.9f);     // witte randlijn
            px[y * W + x] = c;
        }
        t.SetPixels32(px);
        t.Apply(true);
        return t;
    }

    public static Texture2D Grass()
    {
        const int S = 256;
        var t = New(S, S, "Grass");
        var px = new Color32[S * S];
        var rng = new System.Random(2);
        for (int y = 0; y < S; y++)
        for (int x = 0; x < S; x++)
        {
            float n = Noise(x, y, 0.05f) * 0.6f + Noise(x, y, 0.2f) * 0.4f;
            float r = (float)rng.NextDouble() * 0.06f;
            // gemaaide banen
            float stripe = ((x / 32) % 2 == 0) ? 0.03f : -0.01f;
            px[y * S + x] = new Color(0.20f + 0.08f * n + r * 0.5f, 0.42f + 0.12f * n + r + stripe, 0.14f + 0.05f * n);
        }
        t.SetPixels32(px);
        t.Apply(true);
        return t;
    }

    public static Texture2D Gravel()
    {
        const int S = 128;
        var t = New(S, S, "Gravel");
        var px = new Color32[S * S];
        var rng = new System.Random(3);
        for (int i = 0; i < px.Length; i++)
        {
            float n = 0.62f + (float)rng.NextDouble() * 0.25f;
            px[i] = new Color(n, n * 0.9f, n * 0.72f);
        }
        t.SetPixels32(px);
        t.Apply(true);
        return t;
    }

    /// <summary>Rood-witte kerb; v = langs de weg (2 strepen per herhaling).</summary>
    public static Texture2D Kerb()
    {
        const int W = 16, H = 64;
        var t = New(W, H, "Kerb");
        t.filterMode = FilterMode.Bilinear;
        var px = new Color32[W * H];
        for (int y = 0; y < H; y++)
        for (int x = 0; x < W; x++)
            px[y * W + x] = y < H / 2 ? new Color(0.85f, 0.08f, 0.1f) : new Color(0.95f, 0.95f, 0.95f);
        t.SetPixels32(px);
        t.Apply(true);
        return t;
    }

    /// <summary>Vangrail: grijs metaal met twee glanzende banden; v = hoogte.</summary>
    public static Texture2D Armco()
    {
        const int W = 8, H = 64;
        var t = New(W, H, "Armco");
        var px = new Color32[W * H];
        for (int y = 0; y < H; y++)
        {
            float v = y / (float)H;
            bool band = (v > 0.45f && v < 0.62f) || (v > 0.72f && v < 0.9f);
            Color c = band ? new Color(0.78f, 0.8f, 0.82f) : new Color(0.45f, 0.46f, 0.48f);
            for (int x = 0; x < W; x++) px[y * W + x] = c;
        }
        t.SetPixels32(px);
        t.Apply(true);
        return t;
    }

    /// <summary>Bandenmuur: zwarte banden met witte en rode banden ertussen.</summary>
    public static Texture2D TireWall()
    {
        const int W = 64, H = 64;
        var t = New(W, H, "TireWall");
        var px = new Color32[W * H];
        for (int y = 0; y < H; y++)
        for (int x = 0; x < W; x++)
        {
            int row = y / 16;
            float cx = (x % 16) - 7.5f, cy = (y % 16) - 7.5f;
            float r = Mathf.Sqrt(cx * cx + cy * cy);
            Color c = r < 3 ? new Color(0.02f, 0.02f, 0.02f) : r < 7 ? new Color(0.08f, 0.08f, 0.08f) : new Color(0.03f, 0.03f, 0.03f);
            if (row == 3 && r >= 3 && r < 7) c = ((x / 16) % 2 == 0) ? new Color(0.85f, 0.1f, 0.1f) : new Color(0.95f, 0.95f, 0.95f);
            px[y * W + x] = c;
        }
        t.SetPixels32(px);
        t.Apply(true);
        return t;
    }

    public static Texture2D Checker()
    {
        const int S = 32;
        var t = New(S, S, "Checker");
        t.filterMode = FilterMode.Point;
        var px = new Color32[S * S];
        for (int y = 0; y < S; y++)
        for (int x = 0; x < S; x++)
            px[y * S + x] = ((x / 8 + y / 8) % 2 == 0) ? new Color32(240, 240, 240, 255) : new Color32(20, 20, 20, 255);
        t.SetPixels32(px);
        t.Apply(true);
        return t;
    }

    /// <summary>Publiek op de tribune: bontgekleurde stipjes.</summary>
    public static Texture2D Crowd()
    {
        const int S = 128;
        var t = New(S, S, "Crowd");
        var px = new Color32[S * S];
        var rng = new System.Random(4);
        Color[] shirts =
        {
            new(0.85f, 0.1f, 0.1f), new(0.95f, 0.95f, 0.95f), new(0.1f, 0.2f, 0.6f), new(0.95f, 0.75f, 0.1f),
            new(0.1f, 0.1f, 0.1f), new(0.95f, 0.45f, 0.05f), new(0.2f, 0.55f, 0.25f),
        };
        for (int i = 0; i < px.Length; i++) px[i] = new Color(0.3f, 0.3f, 0.33f);
        for (int y = 0; y < S; y += 4)
        for (int x = 0; x < S; x += 3)
        {
            if (rng.NextDouble() < 0.15) continue;   // lege stoel
            var c = shirts[rng.Next(shirts.Length)];
            for (int dy = 0; dy < 3; dy++)
            for (int dx = 0; dx < 2; dx++)
                px[(y + dy) % S * S + (x + dx) % S] = dy == 2 ? new Color(0.85f, 0.65f, 0.5f) : c;
        }
        t.SetPixels32(px);
        t.Apply(true);
        return t;
    }
}
