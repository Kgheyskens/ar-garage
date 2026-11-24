using System;
using Newtonsoft.Json.Linq;
using UnityEngine;

/// <summary>
/// Logica van de Garage-scène.
/// - Elke fysieke auto heeft een Model Target met een TargetReporter (kind = "car").
/// - Bij loadModel / loadConfiguration wordt het juiste prefab op het bijhorende target gezet.
/// - Kleur- en onderdeelwissels gaan naar de CarRig; daarna gaat configurationState terug naar Flutter.
/// - Tikken op een onderdeel (PartTag + collider) stuurt partTapped.
/// </summary>
public class GarageController : MonoBehaviour
{
    [Serializable]
    public class CarTarget
    {
        public string carAssetKey;   // bv. "car_porsche"
        public Transform target;     // het Model Target-GameObject (MT_car_porsche)
    }

    public AssetCatalog catalog;
    public CarTarget[] carTargets;

    CarRig current;
    Camera cam;
    TargetReporter currentReporter;
    GarageDiorama currentDiorama;
    bool introPending;
    readonly System.Collections.Generic.List<GarageDiorama> dioramas = new();

    void OnEnable()
    {
        FlutterBridge.MessageReceived += Handle;
        Season.Changed += OnSeason;
    }

    void OnDisable()
    {
        FlutterBridge.MessageReceived -= Handle;
        Season.Changed -= OnSeason;
    }

    /// <summary>Ander thema gekozen: garage en auto opnieuw versieren.</summary>
    void OnSeason()
    {
        foreach (var d in dioramas) if (d) d.SetSeason(Season.Current);
        if (current != null) SeasonDecor.DecorateCar(current.gameObject, SeasonDecor.DefaultMat);
    }

    void Start()
    {
        cam = Camera.main;
        // mini-garage + schaduw op elk Model Target
        foreach (var ct in carTargets)
            if (ct.target != null) dioramas.Add(GarageDiorama.Build(ct.target));
        foreach (var d in dioramas) d.SetSeason(Season.Current);
    }

    void Handle(string type, JObject p)
    {
        switch (type)
        {
            case Msg.LoadModel:
                SpawnCar((string)p["assetKey"]);
                SendState();
                break;

            case Msg.ApplyColor:
                current?.ApplyColor((string)p["hex"], (string)p["finish"]);
                SendState();
                break;

            case Msg.ApplyPart:
                ApplyPart((string)p["slot"], (string)p["assetKey"]);
                SendState();
                break;

            case Msg.ApplyPartColor:
                if (current != null && Enum.TryParse<Slot>((string)p["slot"], out var colorSlot))
                    current.SetPartColor(colorSlot, (string)p["hex"]);
                SendState();
                break;

            case Msg.SetDiorama:
                bool on = p["on"]?.Value<bool>() ?? true;
                foreach (var d in dioramas) if (d) d.DecorVisible = on;
                break;

            case Msg.LoadConfiguration:
                SpawnCar((string)p["carAssetKey"]);
                current?.LoadConfig((string)p["colorHex"], (string)p["colorFinish"], p["parts"] as JObject, p["partColors"] as JObject, catalog);
                SendState();
                break;
        }
    }

    void SpawnCar(string carKey)
    {
        if (current != null) Destroy(current.gameObject);
        current = null;

        var prefab = catalog.Car(carKey);
        // Je scant altijd je geprinte Porsche; een ander model uit de catalogus komt op dezelfde print.
        // (De prefabs van andere auto's zijn al op printformaat gezet: StreetForge ▸ Auto's in catalogus zetten.)
        var ct = Array.Find(carTargets, c => c.carAssetKey == carKey) ?? (carTargets.Length > 0 ? carTargets[0] : null);
        if (prefab == null || ct == null)
        {
            Debug.LogWarning($"[Garage] geen prefab of target voor '{carKey}'");
            return;
        }

        var go = Instantiate(prefab, ct.target, false);
        // het nulpunt van het prefab = het nulpunt van de Model Target (midden van de auto op de grond),
        // ook als de root van het prefab per ongeluk niet op 0,0,0 bewaard is
        go.transform.localPosition = Vector3.zero;
        go.transform.localRotation = Quaternion.identity;
        go.transform.localScale = Vector3.one;
        current = go.GetComponent<CarRig>();
        if (current == null) Debug.LogError($"[Garage] prefab '{carKey}' mist een CarRig");
        SeasonDecor.DecorateCar(go, SeasonDecor.DefaultMat);
        // de auto rijdt pas binnen zodra je print gescand is (zie Update)
        currentReporter = ct.target.GetComponent<TargetReporter>();
        currentDiorama = ct.target.GetComponentInChildren<GarageDiorama>(true);
        go.SetActive(false);
        introPending = true;
    }

    void ApplyPart(string slotName, string partKey)
    {
        if (current == null) return;
        if (!Enum.TryParse<Slot>(slotName, out var slot))
        {
            Debug.LogWarning($"[Garage] onbekende slot '{slotName}'");
            return;
        }
        current.ApplyPart(slot, catalog.Part(partKey), partKey);
    }

    void SendState()
    {
        if (current != null) FlutterBridge.Send(Msg.ConfigurationState, current.State());
    }

    System.Collections.IEnumerator DriveIn(CarRig car)
    {
        introPending = false;
        var d = currentDiorama;
        bool firstTime = d != null && !d.IntroPlayed;
        if (firstTime) StartCoroutine(d.PlayIntro());
        if (firstTime) yield return new WaitForSeconds(1.0f);

        // achteruit de garage in rijden, tot precies op je print
        var t = car.transform;
        var start = new Vector3(0, 0, 0.36f);
        t.localPosition = start;
        car.gameObject.SetActive(true);
        var wheels = car.GetComponent<WheelSpinner>();
        if (wheels == null) wheels = WheelSpinner.Attach(car.gameObject);
        float dur = 1.6f, prev = 0;
        for (float k = 0; k < dur; k += Time.deltaTime)
        {
            if (car == null) yield break;
            float x = k / dur, e = 1 - (1 - x) * (1 - x) * (1 - x);
            t.localPosition = Vector3.Lerp(start, Vector3.zero, e);
            float speed = (e - prev) * start.z / Mathf.Max(Time.deltaTime, 1e-4f);
            wheels.Spin(-speed, Time.deltaTime);
            d?.SetShadowAlpha(e);
            prev = e;
            yield return null;
        }
        t.localPosition = Vector3.zero;
        d?.SetShadowAlpha(1);
        FlutterBridge.Send(Msg.CarLoaded, new { carAssetKey = car.assetKey });
    }

    void Update()
    {
        // pas binnenrijden als de print echt vast getrackt wordt (anders staat de auto de eerste keer te wiebelen)
        if (introPending && current != null && (currentReporter == null || currentReporter.IsStable))
            StartCoroutine(DriveIn(current));

        // Werkt met de oude Input Manager (ook voor touch). Gebruik je enkel het
        // nieuwe Input System, zet Project Settings ▸ Player ▸ Active Input Handling op "Both".
        if (!Input.GetMouseButtonDown(0) || cam == null) return;
        if (Physics.Raycast(cam.ScreenPointToRay(Input.mousePosition), out var hit, 10f))
        {
            var tag = hit.collider.GetComponentInParent<PartTag>();
            if (tag != null) FlutterBridge.Send(Msg.PartTapped, new { slot = tag.slot.ToString() });
        }
    }
}
