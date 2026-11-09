using UnityEditor;
using UnityEngine;

/// <summary>
/// Maakt (één keer) Assets/Resources/Glitter/GlitterLit.mat: een URP Lit-materiaal met normal map en emissie aan.
/// Daardoor neemt Unity die shader-varianten mee in de build; Glitter.cs maakt er tijdens het spel kopieën van.
/// </summary>
[InitializeOnLoad]
public static class GlitterMaterialSetup
{
    const string Folder = "Assets/Resources/Glitter";
    const string Path = Folder + "/GlitterLit.mat";

    static GlitterMaterialSetup() => EditorApplication.delayCall += Ensure;

    [MenuItem("StreetForge/Glitter-materiaal (opnieuw) maken")]
    public static void Ensure()
    {
        if (AssetDatabase.LoadAssetAtPath<Material>(Path) != null) return;
        var shader = Shader.Find("Universal Render Pipeline/Lit");
        if (shader == null) { Debug.LogWarning("[Glitter] URP Lit niet gevonden"); return; }
        if (!AssetDatabase.IsValidFolder("Assets/Resources")) AssetDatabase.CreateFolder("Assets", "Resources");
        if (!AssetDatabase.IsValidFolder(Folder)) AssetDatabase.CreateFolder("Assets/Resources", "Glitter");
        var m = new Material(shader) { name = "GlitterLit" };
        m.EnableKeyword("_NORMALMAP");
        m.EnableKeyword("_EMISSION");
        m.SetFloat("_Metallic", 0.85f);
        m.SetFloat("_Smoothness", 0.82f);
        m.SetColor("_EmissionColor", Color.white * 0.5f);
        // dummy-texturen zodat de keywords zeker blijven staan
        m.SetTexture("_BumpMap", Texture2D.normalTexture);
        m.SetTexture("_EmissionMap", Texture2D.whiteTexture);
        m.globalIlluminationFlags = MaterialGlobalIlluminationFlags.None;
        AssetDatabase.CreateAsset(m, Path);
        AssetDatabase.SaveAssets();
        Debug.Log("[Glitter] " + Path + " aangemaakt");
    }
}
