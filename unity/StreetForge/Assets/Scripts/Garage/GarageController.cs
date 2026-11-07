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

    void OnEnable() => FlutterBridge.MessageReceived += Handle;
    void OnDisable() => FlutterBridge.MessageReceived -= Handle;

    void Start() => cam = Camera.main;

    void Handle(string type, JObject p)
    {
        switch (type)
        {
            case Msg.LoadModel:
                SpawnCar((string)p["assetKey"]);
                SendState();
                break;

            case Msg.ApplyColor:
                current?.ApplyColor((string)p["hex"]);
                SendState();
                break;

            case Msg.ApplyPart:
                ApplyPart((string)p["slot"], (string)p["assetKey"]);
                SendState();
                break;

            case Msg.LoadConfiguration:
                SpawnCar((string)p["carAssetKey"]);
                var hex = (string)p["colorHex"];
                if (!string.IsNullOrEmpty(hex)) current?.ApplyColor(hex);
                if (p["parts"] is JObject parts)
                    foreach (var kv in parts) ApplyPart(kv.Key, (string)kv.Value);
                SendState();
                break;
        }
    }

    void SpawnCar(string carKey)
    {
        if (current != null) Destroy(current.gameObject);
        current = null;

        var prefab = catalog.Car(carKey);
        var ct = Array.Find(carTargets, c => c.carAssetKey == carKey);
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

    void Update()
    {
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
