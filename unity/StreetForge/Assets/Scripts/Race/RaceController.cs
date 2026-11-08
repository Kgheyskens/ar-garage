using Newtonsoft.Json.Linq;
using UnityEngine;

/// <summary>
/// Eén racetrack-poster in AR (staat als child van het Image Target, samen met RaceTrack).
/// - loadConfiguration {trackId, carAssetKey, colorHex, parts, stats}: enkel de poster met dit trackId
///   wordt actief en toont jouw auto op de startgrid van het mini-circuit (hologram op de poster).
/// - De race zelf rijdt in het live-circuit op ware grootte: zie RaceWorld.
/// </summary>
[RequireComponent(typeof(RaceTrack))]
public class RaceController : MonoBehaviour
{
    [Header("Verwijzingen")]
    public AssetCatalog catalog;
    [Tooltip("TargetReporter op het Image Target")]
    public TargetReporter trackReporter;

    [Header("Mini-auto op de poster")]
    [Tooltip("Lengte van de auto op de poster, in meter")]
    public float carLength = 0.028f;

    /// <summary>De poster waarop nu geracet wordt. Er staan meerdere posters in de scène.</summary>
    public static RaceController Active { get; private set; }

    public RaceTrack Track { get; private set; }
    public RaceConfig Config { get; private set; } = new();

    Transform previewCar;

    public class RaceConfig
    {
        public string carKey;
        public string colorHex;
        public string finish;
        public JObject parts;
        public float grip = 50, topSpeed = 50, acceleration = 50;
    }

    void Awake() => Track = GetComponent<RaceTrack>();

    void OnEnable() => FlutterBridge.MessageReceived += Handle;
    void OnDisable()
    {
        FlutterBridge.MessageReceived -= Handle;
        if (Active == this) Active = null;
    }

    void Handle(string type, JObject p)
    {
        if (type != Msg.LoadConfiguration) return;
        var trackId = (string)p["trackId"];
        if (!string.IsNullOrEmpty(trackId) && trackId != Track.TrackId)
        {
            if (Active == this) Active = null;
            if (previewCar != null) Destroy(previewCar.gameObject);
            return;
        }
        Active = this;
        var s = p["stats"] as JObject;
        Config = new RaceConfig
        {
            carKey = (string)p["carAssetKey"],
            colorHex = (string)p["colorHex"],
            finish = (string)p["colorFinish"],
            parts = p["parts"] as JObject,
            grip = s?["grip"]?.Value<float>() ?? 50,
            topSpeed = s?["topSpeed"]?.Value<float>() ?? 50,
            acceleration = s?["acceleration"]?.Value<float>() ?? 50,
        };
        SpawnPreview();
    }

    /// <summary>Jouw auto, klein, op de startlijn van de poster.</summary>
    void SpawnPreview()
    {
        if (previewCar != null) Destroy(previewCar.gameObject);
        var prefab = catalog != null ? catalog.Car(Config.carKey) : null;
        GameObject go;
        if (prefab != null)
        {
            go = Instantiate(prefab, transform, false);
            var rig = go.GetComponent<CarRig>();
            if (rig != null)
            {
                if (!string.IsNullOrEmpty(Config.colorHex)) rig.ApplyColor(Config.colorHex, Config.finish);
                if (Config.parts != null)
                    foreach (var kv in Config.parts)
                        if (System.Enum.TryParse<Slot>(kv.Key, out var slot))
                            rig.ApplyPart(slot, catalog.Part((string)kv.Value), (string)kv.Value);
            }
        }
        else
        {
            ColorUtility.TryParseHtmlString(string.IsNullOrEmpty(Config.colorHex) ? "#C0392B" : Config.colorHex, out var c);
            go = PlaceholderCar.Create(transform, c);
        }
        ScaleToLength(go, carLength);
        previewCar = go.transform;
        int i = Track.Wrap(-3);
        var dir = Track.Direction(i);
        previewCar.localPosition = Track.Point(i);
        previewCar.localRotation = Quaternion.LookRotation(dir, Vector3.up);
    }

    /// <summary>Schaalt een auto zodat zijn lengte (langs zijn eigen Z-as) gelijk is aan 'length',
    /// in de eenheid van zijn parent. Werkt los van hoe de poster/parent gedraaid staat.</summary>
    public static void ScaleToLength(GameObject go, float length)
    {
        go.transform.localScale = Vector3.one;
        float minZ = float.MaxValue, maxZ = float.MinValue;
        foreach (var mf in go.GetComponentsInChildren<MeshFilter>())
        {
            if (mf.sharedMesh == null) continue;
            var b = mf.sharedMesh.bounds;
            for (int k = 0; k < 8; k++)
            {
                var corner = new Vector3((k & 1) == 0 ? b.min.x : b.max.x, (k & 2) == 0 ? b.min.y : b.max.y, (k & 4) == 0 ? b.min.z : b.max.z);
                var local = go.transform.InverseTransformPoint(mf.transform.TransformPoint(corner));
                minZ = Mathf.Min(minZ, local.z);
                maxZ = Mathf.Max(maxZ, local.z);
            }
        }
        float len = maxZ - minZ;
        if (len > 1e-6f) go.transform.localScale = Vector3.one * (length / len);
    }

#if UNITY_EDITOR
    // Zonder Flutter: de eerste poster die de webcam ziet, wordt actief (met de standaardauto).
    void Update()
    {
        if (Active != null || trackReporter == null || !trackReporter.IsTracked) return;
        Active = this;
        Config = new RaceConfig { carKey = "car_porsche", colorHex = "#C0392B" };
        SpawnPreview();
        Debug.Log($"[Race] Editor: '{Track.TrackId}' actief. L = live racen, pijltjes/WASD = rijden, Esc = terug.");
    }
#endif
}
