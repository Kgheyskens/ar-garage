using System;
using System.Collections.Generic;
using UnityEngine;

public enum Slot { wheels, spoiler, roof, mirrors, decal }

/// <summary>
/// Hangt aan de root van elk auto-prefab (zie CONTRACT.md §3).
/// Kent de ankerpunten per slot, monteert onderdelen en zet de lakkleur.
/// </summary>
public class CarRig : MonoBehaviour
{
    [Serializable]
    public class SlotSetup
    {
        public Slot slot;
        [Tooltip("Montagepunten. Velgen: 4 anchors; spiegels: 2.")]
        public Transform[] anchors;
        [Tooltip("Standaardonderdelen die verborgen worden zodra er een onderdeel op deze slot komt.")]
        public GameObject[] defaultParts;
    }

    public string assetKey = "car_porsche";

    [Header("Lak")]
    public Renderer[] paintRenderers;
    [Tooltip("_BaseColor voor URP Lit, _Color voor Built-in Standard")]
    public string paintColorProperty = "_BaseColor";

    [Header("Slots")]
    public SlotSetup[] slots;

    readonly Dictionary<Slot, List<GameObject>> mounted = new();
    readonly Dictionary<Slot, string> mountedKeys = new();

    public string ColorHex { get; private set; }

    public void ApplyColor(string hex)
    {
        if (!ColorUtility.TryParseHtmlString(hex, out var color)) return;
        foreach (var r in paintRenderers)
            r.material.SetColor(paintColorProperty, color);
        ColorHex = hex;
    }

    /// <param name="prefab">null = onderdeel verwijderen (standaard terugzetten)</param>
    public void ApplyPart(Slot slot, GameObject prefab, string partKey)
    {
        Clear(slot);
        var setup = Array.Find(slots, s => s.slot == slot);
        if (setup == null)
        {
            Debug.LogWarning($"[CarRig] {assetKey} heeft geen slot '{slot}'");
            return;
        }

        foreach (var d in setup.defaultParts) if (d) d.SetActive(prefab == null);
        if (prefab == null) return;

        var instances = new List<GameObject>();
        foreach (var anchor in setup.anchors)
            instances.Add(Instantiate(prefab, anchor, false));
        mounted[slot] = instances;
        mountedKeys[slot] = partKey;
    }

    public void ClearAll()
    {
        foreach (Slot s in Enum.GetValues(typeof(Slot))) ApplyPart(s, null, null);
    }

    /// <summary>Huidige toestand, in de vorm van configurationState.</summary>
    public object State() => new
    {
        carAssetKey = assetKey,
        colorHex = ColorHex,
        parts = PartsBySlotName(),
    };

    Dictionary<string, string> PartsBySlotName()
    {
        var d = new Dictionary<string, string>();
        foreach (var kv in mountedKeys) d[kv.Key.ToString()] = kv.Value;
        return d;
    }

    void Clear(Slot slot)
    {
        if (mounted.TryGetValue(slot, out var list))
            foreach (var go in list) if (go) Destroy(go);
        mounted.Remove(slot);
        mountedKeys.Remove(slot);
    }
}
