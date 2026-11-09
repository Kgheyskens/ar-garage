using System.Collections.Generic;
using UnityEngine;

/// <summary>
/// Een tegenstander in een PvP-race (zelfde techniek als de ghost).
/// De andere gsm stuurt elke ~0,25 s zijn laatste posities (via Flutter en Firestore):
/// [tijd ms, x dm, z dm, richting × 10] per sample, in de lokale coördinaten van het live-circuit.
/// Hier worden ze in een buffer gezet en afgespeeld op de eigen raceklok:
/// - tussen twee samples: lineair interpoleren
/// - voorbij het laatste sample (data is nog onderweg): kort doorrekenen met de laatste snelheid
///   (dead reckoning, max. 1 s), zodat de auto niet stilvalt of schokt.
/// Geen botsingen: de auto's rijden door elkaar heen (zoals de ghost).
/// </summary>
public class OpponentCar
{
    const float MaxExtrapolate = 1.0f;

    public readonly string Uid;
    public readonly string Name;
    public Transform Car { get; private set; }
    readonly List<int> s = new();
    int cursor;

    public OpponentCar(string uid, string name, Transform car)
    {
        Uid = uid;
        Name = name;
        Car = car;
        car.gameObject.SetActive(false);
    }

    public int LastMs => s.Count >= 4 ? s[^4] : -1;

    /// <summary>Nieuwe samples toevoegen (dubbele of oudere samples worden overgeslagen).</summary>
    public void Add(int[] data)
    {
        if (data == null) return;
        for (int i = 0; i + 3 < data.Length; i += 4)
        {
            if (s.Count >= 4 && data[i] <= s[^4]) continue;
            s.Add(data[i]); s.Add(data[i + 1]); s.Add(data[i + 2]); s.Add(data[i + 3]);
        }
    }

    public void Reset()
    {
        s.Clear();
        cursor = 0;
        if (Car) Car.gameObject.SetActive(false);
    }

    /// <summary>Zet de auto op zijn plek voor 'time' seconden na GO.</summary>
    public void Play(float time)
    {
        if (Car == null) return;
        int n = s.Count / 4;
        if (n == 0) { Car.gameObject.SetActive(false); return; }
        Car.gameObject.SetActive(true);
        float ms = time * 1000f;
        if (ms <= s[0]) { Apply(Pos(0), Heading(0)); return; }
        if (n == 1 || ms >= s[(n - 1) * 4])
        {
            // voorbij de laatste data: doorrekenen met de snelheid tussen de laatste twee samples
            int last = n - 1;
            if (n == 1) { Apply(Pos(last), Heading(last)); return; }
            float dtS = (s[last * 4] - s[(last - 1) * 4]) / 1000f;
            var v = dtS > 0 ? (Pos(last) - Pos(last - 1)) / dtS : Vector3.zero;
            float ahead = Mathf.Min((ms - s[last * 4]) / 1000f, MaxExtrapolate);
            Apply(Pos(last) + v * ahead, Heading(last));
            return;
        }
        if (cursor >= n - 1 || s[cursor * 4] > ms) cursor = 0;
        while (cursor < n - 2 && s[(cursor + 1) * 4] < ms) cursor++;
        int a = cursor, b = cursor + 1;
        float t = Mathf.Clamp01((ms - s[a * 4]) / Mathf.Max(1f, s[b * 4] - s[a * 4]));
        Apply(Vector3.Lerp(Pos(a), Pos(b), t), Mathf.LerpAngle(Heading(a), Heading(b), t));
    }

    Vector3 Pos(int i) => new Vector3(s[i * 4 + 1], 0, s[i * 4 + 2]) / 10f;
    float Heading(int i) => s[i * 4 + 3] / 10f;

    void Apply(Vector3 p, float heading)
    {
        Car.localPosition = p;
        Car.localRotation = Quaternion.Euler(0, heading, 0);
    }

    public Vector2? PosterPos(float scale) =>
        Car != null && Car.gameObject.activeSelf ? new Vector2(Car.localPosition.x / scale, Car.localPosition.z / scale) : null;

    public void Destroy()
    {
        if (Car) Object.Destroy(Car.gameObject);
        Car = null;
    }
}
