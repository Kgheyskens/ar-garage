using UnityEngine;
using UnityEngine.Rendering;
using UnityEngine.Rendering.Universal;

/// <summary>
/// Beeldkwaliteit tijdens de live race (Profiel ▸ Instellingen ▸ Beeldkwaliteit).
/// - high ("Mooi"): volle resolutie, schaduwen, 60 fps
/// - low ("Vlot"): 75 % resolutie, geen schaduwen, kortere zichtafstand, 1 rij 3D-publiek, 60 fps;
///   haalt de gsm geen 45 fps, dan "Zuinig": 60 % resolutie, geen deeltjes, stabiele 30 fps
/// - auto: begint op Mooi en meet de framerate; haalt de gsm geen 45 fps, dan een stap lager
///   (Vlot, en daarna 60 % resolutie met een stabiele 30 fps — liever vlot 30 dan haperend 40-60)
/// Alles wordt teruggezet als je de race verlaat (de AR-garage blijft scherp).
/// </summary>
public class RaceQuality : MonoBehaviour
{
    string mode = "auto";
    int level;                     // 0 = mooi, 1 = vlot, 2 = zuinig
    bool saved;
    float origScale = 1f, origShadow = 50f;
    int origFps, origMsaa = 1, origMip;
    bool origHdr = true;
    float measureFrom, sampleTime;
    int sampleFrames;

    public int Level => level;
    /// <summary>Nieuw niveau (0 mooi, 1 vlot, 2 zuinig): RaceWorld past dan zichtafstand, publiek en deeltjes aan.</summary>
    public event System.Action<int> LevelChanged;

    public void Begin(string m)
    {
        Save();
        mode = string.IsNullOrEmpty(m) ? "auto" : m;
        level = mode == "low" ? 1 : 0;
        Apply();
        measureFrom = Time.unscaledTime + 2f;   // eerst laten inladen
        sampleTime = 0;
        sampleFrames = 0;
        enabled = true;
    }

    public void End()
    {
        Restore();
        enabled = false;
    }

    void Update()
    {
        // auto: Mooi → Vlot → Zuinig; ook "Vlot" zakt naar Zuinig (stabiele 30 fps) als de gsm het niet haalt
        if ((mode != "auto" && mode != "low") || level >= 2 || Time.unscaledTime < measureFrom) return;
        sampleTime += Time.unscaledDeltaTime;
        sampleFrames++;
        if (sampleTime < 3f) return;
        float fps = sampleFrames / sampleTime;
        sampleTime = 0;
        sampleFrames = 0;
        if (fps < 45f)
        {
            level++;
            Apply();
            measureFrom = Time.unscaledTime + 1.5f;
            Debug.Log($"[RaceQuality] {fps:0} fps → niveau {level}");
        }
    }

    static UniversalRenderPipelineAsset Urp => GraphicsSettings.currentRenderPipeline as UniversalRenderPipelineAsset;

    void Save()
    {
        if (saved) return;
        var urp = Urp;
        if (urp != null)
        {
            origScale = urp.renderScale;
            origShadow = urp.shadowDistance;
            origMsaa = urp.msaaSampleCount;
            origHdr = urp.supportsHDR;
        }
        origFps = Application.targetFrameRate;
        origMip = QualitySettings.globalTextureMipmapLimit;
        saved = true;
    }

    void Apply()
    {
        var urp = Urp;
        // lager = minder pixels, geen schaduw, geen anti-aliasing/HDR, en op Zuinig halve textuurresolutie.
        // Op een gsm-scherm met hoge pixeldichtheid zie je 70 % resolutie amper.
        float scale = level switch { 0 => 1f, 1 => 0.7f, _ => 0.6f };
        if (urp != null)
        {
            urp.renderScale = scale;
            urp.shadowDistance = level == 0 ? origShadow : 0f;
            urp.msaaSampleCount = level == 0 ? origMsaa : 1;
            urp.supportsHDR = level == 0 && origHdr;
        }
        QualitySettings.globalTextureMipmapLimit = level >= 2 ? Mathf.Max(origMip, 1) : origMip;
        Application.targetFrameRate = level >= 2 ? 30 : 60;
        QualitySettings.vSyncCount = 0;
        LevelChanged?.Invoke(level);
    }

    void Restore()
    {
        if (!saved) return;
        var urp = Urp;
        if (urp != null)
        {
            urp.renderScale = origScale;
            urp.shadowDistance = origShadow;
            urp.msaaSampleCount = origMsaa;
            urp.supportsHDR = origHdr;
        }
        Application.targetFrameRate = origFps;
        QualitySettings.globalTextureMipmapLimit = origMip;
        saved = false;
    }

    // in de Editor is de URP-asset een echt bestand: altijd terugzetten
    void OnDisable() => Restore();
    void OnApplicationQuit() => Restore();
}
