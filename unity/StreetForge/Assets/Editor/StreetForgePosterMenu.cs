using System.IO;
using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEngine;
using Vuforia;

/// <summary>
/// Menu StreetForge ▸ Posters koppelen (in de Race-scène).
/// Voor elk Image Target in de scène waarvan de naam (Target Name in Vuforia, bv. "monaco") overeenkomt met
/// Assets/Race/Tracks/&lt;naam&gt;.track.json en dat nog geen circuit heeft:
/// - TargetReporter (kind = "track") erop
/// - een kind "Track" met RaceTrack (die JSON) + RaceController, met dezelfde instellingen als een poster
///   die al werkt (bv. Spa): catalogus, autogrootte, vangrails, positie van het kind.
/// Zo hoef je 6 posters niet met de hand op te bouwen. Daarna: scène bewaren (Ctrl+S).
/// </summary>
public static class StreetForgePosterMenu
{
    const string TracksFolder = "Assets/Race/Tracks";

    [MenuItem("StreetForge/Posters koppelen (Race-scène)")]
    public static void Link()
    {
        var template = Object.FindFirstObjectByType<RaceController>(FindObjectsInactive.Include);
        if (template == null)
        {
            EditorUtility.DisplayDialog("StreetForge", "Geen bestaande poster (RaceController) in deze scène. Open de Race-scène.", "OK");
            return;
        }
        var templateTrack = template.GetComponent<RaceTrack>();
        var templateReporter = template.trackReporter;
        bool childLayout = templateReporter != null && template.transform != templateReporter.transform;

        int linked = 0;
        string report = "";
        foreach (var ob in Object.FindObjectsByType<ImageTargetBehaviour>(FindObjectsInactive.Include, FindObjectsSortMode.None))
        {
            var targetName = ob.TargetName;
            if (string.IsNullOrEmpty(targetName)) continue;
            if (ob.GetComponentInChildren<RaceTrack>(true) != null) continue;   // heeft al een circuit
            var jsonPath = $"{TracksFolder}/{targetName}.track.json";
            var json = AssetDatabase.LoadAssetAtPath<TextAsset>(jsonPath);
            if (json == null)
            {
                report += $"• {targetName}: geen {jsonPath}\n";
                continue;
            }

            Undo.RegisterFullObjectHierarchyUndo(ob.gameObject, "Poster koppelen");
            ob.gameObject.name = $"IT_track_{targetName}";
            var reporter = ob.GetComponent<TargetReporter>();
            if (reporter == null) reporter = Undo.AddComponent<TargetReporter>(ob.gameObject);
            reporter.kind = "track";

            GameObject host = ob.gameObject;
            if (childLayout)
            {
                host = new GameObject("Track");
                Undo.RegisterCreatedObjectUndo(host, "Poster koppelen");
                host.transform.SetParent(ob.transform, false);
                host.transform.localPosition = template.transform.localPosition;
                host.transform.localRotation = template.transform.localRotation;
                host.transform.localScale = template.transform.localScale;
            }
            var rt = Undo.AddComponent<RaceTrack>(host);
            if (templateTrack != null) EditorUtility.CopySerialized(templateTrack, rt);
            rt.trackJson = json;
            rt.posterTexture = AssetDatabase.LoadAssetAtPath<Texture2D>($"Assets/Race/Posters/{targetName}.png");
            var rc = host.GetComponent<RaceController>();
            if (rc == null) rc = Undo.AddComponent<RaceController>(host);
            EditorUtility.CopySerialized(template, rc);
            rc.trackReporter = reporter;
            linked++;
            report += $"✓ {targetName}\n";
        }
        EditorSceneManager.MarkSceneDirty(template.gameObject.scene);
        Debug.Log($"[StreetForge] posters gekoppeld: {linked}\n{report}");
        EditorUtility.DisplayDialog("StreetForge",
            linked == 0 ? "Niets te koppelen.\n\nZijn de Image Targets toegevoegd (GameObject ▸ Vuforia Engine ▸ Image Target) en is bij elk de juiste Database + Image Target gekozen?\n\n" + report
                        : $"{linked} poster(s) gekoppeld:\n{report}\nVergeet de scène niet te bewaren (Ctrl+S).", "OK");
    }
}
