using System.IO;
using UnityEditor;
using UnityEngine;

/// <summary>
/// Menu StreetForge ▸ Onderdelen in catalogus zetten:
/// zet elk .glb-bestand uit Assets/Cars/Parts in de AssetCatalog (assetKey = bestandsnaam).
/// Zo hoef je ~50 onderdelen niet met de hand te slepen.
/// </summary>
public static class StreetForgeCatalogMenu
{
    const string PartsFolder = "Assets/Cars/Parts";

    [MenuItem("StreetForge/Onderdelen in catalogus zetten")]
    public static void FillParts()
    {
        var catalogs = AssetDatabase.FindAssets("t:AssetCatalog");
        if (catalogs.Length == 0)
        {
            EditorUtility.DisplayDialog("StreetForge", "Geen AssetCatalog gevonden.", "OK");
            return;
        }
        var catalog = AssetDatabase.LoadAssetAtPath<AssetCatalog>(AssetDatabase.GUIDToAssetPath(catalogs[0]));
        if (!AssetDatabase.IsValidFolder(PartsFolder))
        {
            EditorUtility.DisplayDialog("StreetForge", $"Map {PartsFolder} bestaat niet.", "OK");
            return;
        }

        int added = 0, updated = 0;
        foreach (var guid in AssetDatabase.FindAssets("", new[] { PartsFolder }))
        {
            var path = AssetDatabase.GUIDToAssetPath(guid);
            if (!path.EndsWith(".glb")) continue;
            var go = AssetDatabase.LoadAssetAtPath<GameObject>(path);
            if (go == null) continue;
            var key = Path.GetFileNameWithoutExtension(path);
            var entry = catalog.parts.Find(e => e.assetKey == key);
            if (entry == null)
            {
                catalog.parts.Add(new AssetCatalog.Entry { assetKey = key, prefab = go });
                added++;
            }
            else
            {
                entry.prefab = go;
                updated++;
            }
        }
        // oude onderdelen zonder prefab opruimen
        int removed = catalog.parts.RemoveAll(e => e.prefab == null);
        catalog.parts.Sort((a, b) => string.CompareOrdinal(a.assetKey, b.assetKey));
        EditorUtility.SetDirty(catalog);
        AssetDatabase.SaveAssets();
        Debug.Log($"[StreetForge] catalogus: {added} toegevoegd, {updated} bijgewerkt, {removed} verwijderd → {catalog.parts.Count} onderdelen");
        EditorUtility.DisplayDialog("StreetForge", $"{catalog.parts.Count} onderdelen in de catalogus ({added} nieuw).", "OK");
    }
}
