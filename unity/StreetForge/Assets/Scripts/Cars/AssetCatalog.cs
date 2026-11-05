using System;
using System.Collections.Generic;
using UnityEngine;

/// <summary>
/// Koppelt assetKeys (uit Firestore) aan prefabs.
/// Maak er één aan via Assets ▸ Create ▸ StreetForge ▸ Asset Catalog.
/// </summary>
[CreateAssetMenu(menuName = "StreetForge/Asset Catalog", fileName = "AssetCatalog")]
public class AssetCatalog : ScriptableObject
{
    [Serializable]
    public class Entry
    {
        public string assetKey;
        public GameObject prefab;
    }

    public List<Entry> cars = new();
    public List<Entry> parts = new();

    public GameObject Car(string key) => Find(cars, key);
    public GameObject Part(string key) => Find(parts, key);

    static GameObject Find(List<Entry> list, string key)
    {
        if (string.IsNullOrEmpty(key)) return null;
        var e = list.Find(x => x.assetKey == key);
        if (e == null) Debug.LogWarning($"[AssetCatalog] onbekende assetKey '{key}'");
        return e?.prefab;
    }
}
