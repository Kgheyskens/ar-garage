using System.Collections.Generic;
using System.IO;
using System.Linq;
using UnityEditor;
using UnityEngine;

/// <summary>
/// Menu StreetForge ▸ Auto's in catalogus zetten.
/// Voor elk .glb-bestand in Assets/Cars/Models (assetKey = bestandsnaam, bv. car_bmw_m3.glb):
/// 1. maakt een prefab Assets/Cars/Models/&lt;key&gt;.prefab (enkel als die nog niet bestaat):
///    root "&lt;key&gt;" met CarRig  →  kind "Model" = het glb-model,
///    geschaald tot de lengte van je geprinte Porsche (0,214 m), gecentreerd, wielen op y = 0, voorkant +Z.
///    Zo komt elk model netjes op dezelfde print (Model Target MT_car_porsche).
/// 2. kiest de lak-materialen (CarRig ▸ Paint Material Names): voor de bekende modellen uit de lijst KnownCars
///    (daar staan ook de wielposities, eigen wielen en ruiten, zodat de onderdelen van de 911 passen),
///    anders materialen met "paint", "body", "carpaint", "lak" of "exterior" in de naam.
/// 3. zet de prefab in de AssetCatalog (cars).
/// Staat een model achterstevoren of op zijn kant? Draai het kind "Model" in de prefab en klaar.
/// </summary>
public static class StreetForgeCarsMenu
{
    const string Folder = "Assets/Cars/Models";
    const float PrintLength = 0.214f;
    static readonly string[] PaintWords = { "paint", "body", "carpaint", "lak", "exterior" };

    // Bekende modellen (gemeten met tools/models/simplify_car.py + fitdata in printformaat):
    // lak-materialen, lak in textuur?, rechtervoor- en rechterachterwiel (x, y, z, straal), eigen wielen, ruiten
    sealed class Known
    {
        public readonly string[] paint, wheels, glass;
        public readonly bool clearTexture;
        public readonly Vector4 front, rear;
        public readonly float uvUnit;
        public Known(string[] paint, bool clearTexture, Vector4 front, Vector4 rear, string[] wheels, string[] glass, float uvUnit)
        {
            this.paint = paint; this.clearTexture = clearTexture; this.front = front; this.rear = rear; this.wheels = wheels; this.glass = glass;
            this.uvUnit = uvUnit;
        }
    }
    static readonly Dictionary<string, Known> KnownCars = new()
    {
        ["car_boxster"] = new Known(new[] { "LOD_A_BODY_mm_ext", "LOD_A_DOOR_LEFT_mm_ext", "LOD_A_DOOR_RIGHT_mm_ext", "LOD_A_BOOT_mm_ext", "LOD_A_HOOD_mm_ext", "LOD_A_FRONTBUMPER_mm_ext", "LOD_A_REARBUMPER_mm_ext", "LOD_A_MIRROR_LEFT_mm_ext", "LOD_A_MIRROR_RIGHT_mm_ext" }, true,
            new Vector4(0.0357f, 0.0163f, 0.0571f, 0.0163f), new Vector4(0.0365f, 0.0163f, -0.0627f, 0.0163f),
            new[] { "LOD_A_TYRE", "LOD_A_WHEEL_mm_wheel", "LOD_A_ROTOR", "LOD_A_BRAKE_CALIPER" },
            new[] { "LOD_A_GLASS_FRONT", "LOD_A_GLASS_mm_windows" }, 0.2292f),
        ["car_exorcist"] = new Known(new[] { "Hennessey_CamaroExorcistRewardRecycled_2017Paint_Material" }, true,
            new Vector4(0.0355f, 0.0152f, 0.0641f, 0.0152f), new Vector4(0.0347f, 0.0155f, -0.0607f, 0.0154f),
            new[] { "Hennessey_CamaroExorcistRewardRecycled_2017CalliperAnodised_Material", "Hennessey_CamaroExorcistRewardRecycled_2017_Wheel1A_3D_3DWheel1A_Material" },
            new[] { "Hennessey_CamaroExorcistRewardRecycled_2017Window_Material" }, 0.2059f),
        ["car_sprinter"] = new Known(new[] { "CarPaint" }, false,
            new Vector4(0.0269f, 0.012f, 0.0745f, 0.012f), new Vector4(0.0269f, 0.012f, -0.0585f, 0.012f),
            new[] { "Tires" },
            new[] { "M_2019_Mercedes_Benz_Sprinter_glass", "Windows" }, 0.008f),
        ["car_camaro"] = new Known(new[] { "sennapaintmain" }, false,
            new Vector4(0.0364f, 0.0168f, 0.0662f, 0.0168f), new Vector4(0.0364f, 0.0168f, -0.0614f, 0.0168f),
            new[] { "amdb11_brake.002", "amdb11_caliper.002", "tire" },
            new[] { "senna_glass", "senna_glass.001" }, 0.3392f),
    };

    [MenuItem("StreetForge/Auto's in catalogus zetten")]
    public static void FillCars()
    {
        var guids = AssetDatabase.FindAssets("t:AssetCatalog");
        if (guids.Length == 0) { EditorUtility.DisplayDialog("StreetForge", "Geen AssetCatalog gevonden.", "OK"); return; }
        var catalog = AssetDatabase.LoadAssetAtPath<AssetCatalog>(AssetDatabase.GUIDToAssetPath(guids[0]));
        if (!AssetDatabase.IsValidFolder(Folder)) AssetDatabase.CreateFolder("Assets/Cars", "Models");

        int made = 0;
        foreach (var guid in AssetDatabase.FindAssets("", new[] { Folder }))
        {
            var path = AssetDatabase.GUIDToAssetPath(guid);
            if (!path.EndsWith(".glb") && !path.EndsWith(".gltf")) continue;
            var key = Path.GetFileNameWithoutExtension(path);
            var prefabPath = $"{Folder}/{key}.prefab";
            var prefab = AssetDatabase.LoadAssetAtPath<GameObject>(prefabPath);
            if (prefab == null)
            {
                prefab = MakePrefab(path, key, prefabPath);
                if (prefab == null) continue;
                made++;
            }
            else
            {
                // bestaande prefab: opnieuw op printformaat zetten (het .glb kan vervangen zijn, bv. door een
                // vereenvoudigde versie met andere eenheden) en de CarRig bijwerken. Jouw rotatie van "Model" blijft.
                var contents = PrefabUtility.LoadPrefabContents(prefabPath);
                Normalize(contents);
                var rig = contents.GetComponent<CarRig>();
                if (rig != null && KnownCars.ContainsKey(key)) ApplyKnown(rig, key);
                PrefabUtility.SaveAsPrefabAsset(contents, prefabPath);
                PrefabUtility.UnloadPrefabContents(contents);
                prefab = AssetDatabase.LoadAssetAtPath<GameObject>(prefabPath);
            }
            var entry = catalog.cars.Find(e => e.assetKey == key);
            if (entry == null) catalog.cars.Add(new AssetCatalog.Entry { assetKey = key, prefab = prefab });
            else entry.prefab = prefab;
        }
        catalog.cars.RemoveAll(e => e.prefab == null);
        made += FillSkins(catalog);
        EditorUtility.SetDirty(catalog);
        AssetDatabase.SaveAssets();
        var keys = string.Join(", ", catalog.cars.Select(e => e.assetKey));
        Debug.Log($"[StreetForge] auto's: {made} nieuwe prefab(s); catalogus: {keys}");
        EditorUtility.DisplayDialog("StreetForge", $"{made} nieuwe auto-prefab(s).\nIn de catalogus: {keys}", "OK");
    }

    static GameObject MakePrefab(string modelPath, string key, string prefabPath)
    {
        var model = AssetDatabase.LoadAssetAtPath<GameObject>(modelPath);
        if (model == null) { Debug.LogWarning($"[StreetForge] kan {modelPath} niet laden"); return null; }

        var root = new GameObject(key);
        var inst = (GameObject)PrefabUtility.InstantiatePrefab(model);
        inst.name = "Model";
        inst.transform.SetParent(root.transform, false);

        // grootte en positie: lengte (Z) = printlengte, midden op x/z = 0, onderkant op y = 0
        var b = Bounds(root);
        float len = Mathf.Max(b.size.z, 1e-6f);
        if (b.size.x > b.size.z * 1.2f)
        {
            // model ligt dwars (voorkant langs X): een kwartslag draaien
            inst.transform.localRotation = Quaternion.Euler(0, 90, 0) * inst.transform.localRotation;
            b = Bounds(root);
            len = Mathf.Max(b.size.z, 1e-6f);
        }
        float s = PrintLength / len;
        inst.transform.localScale *= s;
        b = Bounds(root);
        inst.transform.localPosition -= new Vector3(b.center.x, b.min.y, b.center.z);

        var rig = root.AddComponent<CarRig>();
        rig.assetKey = key;
        rig.paintRenderers = new Renderer[0];
        if (KnownCars.ContainsKey(key))
            ApplyKnown(rig, key);
        else
        {
            // onbekend model: materialen met een lak-woord in de naam
            rig.paintMaterialNames = root.GetComponentsInChildren<Renderer>(true)
                .SelectMany(r => r.sharedMaterials)
                .Where(m => m != null && PaintWords.Any(w => m.name.ToLowerInvariant().Contains(w)))
                .Select(m => m.name).Distinct().ToArray();
        }
        if (rig.paintMaterialNames.Length == 0)
            Debug.LogWarning($"[StreetForge] {key}: geen lak-materiaal herkend. Vul CarRig ▸ Paint Material Names zelf in.");
        else
            Debug.Log($"[StreetForge] {key}: lak = {string.Join(", ", rig.paintMaterialNames)}");

        var prefab = PrefabUtility.SaveAsPrefabAsset(root, prefabPath);
        Object.DestroyImmediate(root);
        return prefab;
    }

    // ------------------------------------------------------------------ skins per thema

    const string SkinsFolder = "Assets/Cars/Skins";

    // Wielen van de skin-modellen (printformaat, gemeten op de glb's): rechtervoor, rechterachter, materiaal van de eigen wielen
    static readonly Dictionary<string, (Vector4 front, Vector4 rear, string wheels)> KnownSkins = new()
    {
        ["cars/car_porsche"] = (new Vector4(0.0392f, 0.018f, 0.0577f, 0.018f), new Vector4(0.0404f, 0.018f, -0.0559f, 0.018f), "Material.031"),
        ["cars/car_exorcist"] = (new Vector4(0.0377f, 0.0207f, 0.0626f, 0.0207f), new Vector4(0.0377f, 0.0207f, -0.0564f, 0.0207f), "Material.030"),
        ["cars/car_boxster"] = (new Vector4(0.0365f, 0.0141f, 0.0746f, 0.0141f), new Vector4(0.0365f, 0.0141f, -0.0515f, 0.0141f), "Tires"),
        ["cars/car_sprinter"] = (new Vector4(0.0326f, 0.0175f, 0.0506f, 0.0175f), new Vector4(0.0326f, 0.0175f, -0.064f, 0.0175f), "Material.039"),
        ["cars/car_camaro"] = (new Vector4(0.0377f, 0.0156f, 0.0715f, 0.0156f), new Vector4(0.0317f, 0.0156f, -0.0608f, 0.0156f), "Material.020"),
    };

    /// <summary>Assets/Cars/Skins/&lt;thema&gt;/&lt;assetKey&gt;.glb → prefab op printformaat → catalog.skins.
    /// Een skin houdt zijn eigen textuur (geen lakkleur); onderdelen worden passend gemaakt zoals bij de andere auto's.</summary>
    static int FillSkins(AssetCatalog catalog)
    {
        if (!AssetDatabase.IsValidFolder(SkinsFolder)) return 0;
        int made = 0;
        foreach (var guid in AssetDatabase.FindAssets("", new[] { SkinsFolder }))
        {
            var path = AssetDatabase.GUIDToAssetPath(guid);
            if (!path.EndsWith(".glb") && !path.EndsWith(".gltf")) continue;
            var key = Path.GetFileNameWithoutExtension(path);
            var theme = Path.GetFileName(Path.GetDirectoryName(path));
            var prefabPath = $"{Path.GetDirectoryName(path).Replace('\\', '/')}/{key}.prefab";
            var prefab = AssetDatabase.LoadAssetAtPath<GameObject>(prefabPath);
            if (prefab == null)
            {
                var model = AssetDatabase.LoadAssetAtPath<GameObject>(path);
                if (model == null) { Debug.LogWarning($"[StreetForge] kan {path} niet laden"); continue; }
                var root = new GameObject($"{theme}_{key}");
                var inst = (GameObject)PrefabUtility.InstantiatePrefab(model);
                inst.name = "Model";
                inst.transform.SetParent(root.transform, false);
                Normalize(root);
                var rig = root.AddComponent<CarRig>();
                rig.assetKey = key;
                rig.paintRenderers = new Renderer[0];
                rig.paintMaterialNames = new string[0];   // eigen textuur houden
                if (KnownSkins.TryGetValue($"{theme}/{key}", out var k))
                {
                    rig.fitParts = true;
                    rig.frontWheel = k.front;
                    rig.rearWheel = k.rear;
                    rig.wheelMaterialNames = new[] { k.wheels };
                }
                prefab = PrefabUtility.SaveAsPrefabAsset(root, prefabPath);
                Object.DestroyImmediate(root);
                made++;
            }
            else
            {
                var contents = PrefabUtility.LoadPrefabContents(prefabPath);
                Normalize(contents);
                PrefabUtility.SaveAsPrefabAsset(contents, prefabPath);
                PrefabUtility.UnloadPrefabContents(contents);
                prefab = AssetDatabase.LoadAssetAtPath<GameObject>(prefabPath);
            }
            var entry = catalog.skins.Find(e => e.theme == theme && e.assetKey == key);
            if (entry == null) catalog.skins.Add(new AssetCatalog.Skin { theme = theme, assetKey = key, prefab = prefab });
            else entry.prefab = prefab;
            Debug.Log($"[StreetForge] skin {theme}/{key}");
        }
        catalog.skins.RemoveAll(e => e.prefab == null);
        return made;
    }

    static void ApplyKnown(CarRig rig, string key)
    {
        var k = KnownCars[key];
        rig.paintMaterialNames = k.paint;
        rig.paintClearsTexture = k.clearTexture;
        rig.fitParts = true;               // onderdelen van de 911 passend maken
        rig.frontWheel = k.front;
        rig.rearWheel = k.rear;
        rig.wheelMaterialNames = k.wheels;
        rig.glassMaterialNames = k.glass;
        rig.paintUvUnit = k.uvUnit;   // gemeten op het model: grootte van de glitterschilfers
    }

    /// <summary>Kind "Model" zo schalen en verschuiven dat de auto 0,214 m lang is, gecentreerd, wielen op y = 0.
    /// Herhaalbaar: een prefab die al klopt, blijft hetzelfde.</summary>
    static void Normalize(GameObject root)
    {
        var inst = root.transform.Find("Model");
        if (inst == null || root.GetComponentsInChildren<Renderer>(true).Length == 0) return;
        var b = Bounds(root);
        inst.localScale *= PrintLength / Mathf.Max(b.size.z, 1e-6f);
        b = Bounds(root);
        inst.localPosition -= new Vector3(b.center.x, b.min.y, b.center.z);
    }

    static Bounds Bounds(GameObject root)
    {
        var rs = root.GetComponentsInChildren<Renderer>(true);
        if (rs.Length == 0) return new Bounds(Vector3.zero, Vector3.one * 0.1f);
        var b = rs[0].bounds;
        foreach (var r in rs) b.Encapsulate(r.bounds);
        // bounds zijn in wereldcoördinaten; root staat op 0 zonder rotatie/schaal
        return b;
    }
}
