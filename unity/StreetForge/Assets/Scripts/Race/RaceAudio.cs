using System.Collections.Generic;
using UnityEngine;

/// <summary>
/// Race-geluid op basis van opgenomen motorloops, zoals in racegames:
/// - motor: loops van een flat-six op 8 toerentallen, telkens met gas en zonder gas
///   (Assets/Resources/Audio/engine_on_XXXX / engine_off_XXXX, gemaakt met tools/audio/synth.py).
///   De twee loops rond het huidige toerental worden gemengd en in toonhoogte bijgesteld.
/// - 6 versnellingen: opschakelen bij hoog toerental (toerental zakt, klik + knal uit de uitlaat)
/// - gas los op hoog toerental: geknetter uit de uitlaat
/// - bandengepiep, gerommel op kerbs/grind/gras, rijwind, klap tegen de vangrail, startpiepjes
/// RaceWorld zet elke frame: speed01 (0..1 van de topsnelheid), throttle, slip, rumble, engineOn.
/// </summary>
public class RaceAudio : MonoBehaviour
{
    [Range(0, 1)] public float volume = 0.8f;

    [HideInInspector] public float speed01, throttle, slip, rumble;
    [HideInInspector] public bool engineOn;

    static readonly int[] Rpms = { 900, 2000, 3000, 4000, 5000, 6000, 7000, 8200 };
    static readonly float[] GearTop = { 0.21f, 0.35f, 0.5f, 0.65f, 0.82f, 1.0f };   // deel van de topsnelheid bij 7800 tpm
    const float Redline = 7800f, ShiftUp = 7600f, ShiftDown = 4200f;

    AudioSource[] on, off;
    AudioSource squeal, rumbleSrc, wind, oneShot;
    AudioClip crash, shift, beep, beepGo;
    readonly List<AudioClip> pops = new();

    public int Gear { get; private set; }
    public float Rpm { get; private set; } = 900;
    float load, cutTimer, popTimer, master;

    void Awake()
    {
        on = new AudioSource[Rpms.Length];
        off = new AudioSource[Rpms.Length];
        for (int i = 0; i < Rpms.Length; i++)
        {
            on[i] = Loop($"Audio/engine_on_{Rpms[i]}");
            off[i] = Loop($"Audio/engine_off_{Rpms[i]}");
        }
        squeal = Loop("Audio/tire_squeal");
        rumbleSrc = Loop("Audio/rumble");
        wind = Loop("Audio/wind");
        oneShot = gameObject.AddComponent<AudioSource>();
        oneShot.spatialBlend = 0;
        crash = Resources.Load<AudioClip>("Audio/crash");
        shift = Resources.Load<AudioClip>("Audio/shift");
        for (int k = 0; k < 3; k++)
        {
            var c = Resources.Load<AudioClip>($"Audio/pop_{k}");
            if (c) pops.Add(c);
        }
        beep = Tone(880, 0.18f);
        beepGo = Tone(1320, 0.45f);
        if (on[0] == null || on[0].clip == null)
            Debug.LogWarning("[RaceAudio] geen motorgeluiden gevonden in Assets/Resources/Audio");
    }

    // BELANGRIJK: RaceWorld maakt dit component op de LiveCamera en zet dat object daarna uit tot je live gaat.
    // Een AudioSource stopt als zijn object uitgaat en start NIET vanzelf opnieuw (playOnAwake = false),
    // dus elke keer dat we weer aan gaan: alle loops opnieuw starten. (Piepjes werkten wel: PlayOneShot.)
    void OnEnable()
    {
        if (on == null) return;
        foreach (var src in AllLoops())
            if (src != null && src.clip != null && !src.isPlaying)
            {
                src.time = Random.Range(0f, src.clip.length);
                src.Play();
            }
    }

    IEnumerable<AudioSource> AllLoops()
    {
        foreach (var s in on) yield return s;
        foreach (var s in off) yield return s;
        yield return squeal;
        yield return rumbleSrc;
        yield return wind;
    }

    AudioSource Loop(string path)
    {
        var src = gameObject.AddComponent<AudioSource>();
        src.clip = Resources.Load<AudioClip>(path);
        src.loop = true;
        src.spatialBlend = 0;
        src.volume = 0;
        src.playOnAwake = false;
        if (src.clip != null)
        {
            src.time = Random.Range(0f, src.clip.length);   // niet allemaal in fase
            src.Play();
        }
        return src;
    }

    static AudioClip Tone(float freq, float seconds)
    {
        int sr = 44100, n = (int)(sr * seconds);
        var data = new float[n];
        for (int i = 0; i < n; i++)
        {
            float env = Mathf.Min(1f, i / (sr * 0.005f)) * Mathf.Min(1f, (n - i) / (sr * 0.03f));
            data[i] = Mathf.Sin(2 * Mathf.PI * freq * i / sr) * 0.5f * env;
        }
        var clip = AudioClip.Create($"tone{freq}", n, 1, sr, false);
        clip.SetData(data, 0);
        return clip;
    }

    // ------------------------------------------------------------------ effecten

    public void Beep(bool go) => oneShot.PlayOneShot(go ? beepGo : beep, 0.6f);

    public void Thud(float strength)
    {
        if (crash) oneShot.PlayOneShot(crash, Mathf.Clamp(0.4f + strength, 0.4f, 1f) * volume);
    }

    void Pop(float vol)
    {
        if (pops.Count > 0) oneShot.PlayOneShot(pops[Random.Range(0, pops.Count)], vol * volume);
    }

    // ------------------------------------------------------------------ motor

    void Update()
    {
        float dt = Time.deltaTime;
        master = Mathf.MoveTowards(master, engineOn ? 1f : 0f, dt * 2f);
        float s = Mathf.Clamp01(speed01);
        float thr = Mathf.Clamp01(throttle);

        // versnellingsbak
        float RpmIn(int g) => s / GearTop[g] * Redline;
        float target = RpmIn(Gear);
        if (Gear < GearTop.Length - 1 && target > ShiftUp)
        {
            Gear++;
            cutTimer = 0.12f;                       // gas even weg tijdens het schakelen
            if (shift) oneShot.PlayOneShot(shift, 0.4f * volume);
            if (thr > 0.6f && Random.value < 0.7f) Pop(0.7f);
            target = RpmIn(Gear);
        }
        else if (Gear > 0 && target < ShiftDown && RpmIn(Gear - 1) < ShiftUp - 300)
        {
            Gear--;
            if (Random.value < 0.5f) Pop(0.4f);     // tussengas bij terugschakelen
            target = RpmIn(Gear);
        }
        // stilstand / koppeling: stationair of opgetoerd in z'n vrij
        if (s < 0.03f) target = Mathf.Lerp(900, 3200, thr);
        else if (Gear == 0) target = Mathf.Max(target, 1800 + 1400 * thr);   // slippende koppeling bij wegrijden
        target = Mathf.Clamp(target, 900, 8200);

        cutTimer -= dt;
        float wantLoad = cutTimer > 0 ? 0f : thr;
        load = Mathf.MoveTowards(load, wantLoad, dt * 6f);
        Rpm = Mathf.Lerp(Rpm, cutTimer > 0 ? target * 0.93f : target, 1f - Mathf.Exp(-dt * 14f));

        // gas los op hoog toerental: geknetter
        popTimer -= dt;
        if (load < 0.1f && Rpm > 4800 && s > 0.2f && popTimer <= 0)
        {
            Pop(0.5f);
            popTimer = Random.Range(0.08f, 0.45f);
        }

        // de twee loops rond dit toerental mengen (equal power) en bijstellen in toonhoogte
        int i0 = 0;
        while (i0 < Rpms.Length - 2 && Rpm > Rpms[i0 + 1]) i0++;
        int i1 = i0 + 1;
        float w = Mathf.Clamp01((Rpm - Rpms[i0]) / (Rpms[i1] - Rpms[i0]));
        float g0 = Mathf.Cos(w * Mathf.PI / 2), g1 = Mathf.Sin(w * Mathf.PI / 2);
        float onVol = Mathf.Lerp(0.35f, 1f, load), offVol = 1f - load * 0.85f;
        float rpmVol = Mathf.Lerp(0.55f, 1f, Rpm / 8200f);
        for (int i = 0; i < Rpms.Length; i++)
        {
            float gw = i == i0 ? g0 : i == i1 ? g1 : 0f;
            float pitch = Rpm / Rpms[i];
            Set(on[i], gw * onVol * load * rpmVol, pitch);
            Set(off[i], gw * offVol * (1f - load * 0.7f) * rpmVol * 0.8f, pitch);
        }

        Set(squeal, Mathf.Clamp01(slip) * 0.7f, 0.9f + 0.2f * Mathf.Clamp01(slip));
        Set(rumbleSrc, Mathf.Clamp01(rumble) * 0.8f, 0.8f + 0.5f * s);
        Set(wind, Mathf.Clamp01(s * s) * 0.35f, 0.8f + 0.4f * s);
    }

    void Set(AudioSource a, float vol, float pitch)
    {
        if (a == null || a.clip == null) return;
        a.volume = vol * volume * master;
        a.pitch = Mathf.Clamp(pitch, 0.3f, 3f);
    }
}
