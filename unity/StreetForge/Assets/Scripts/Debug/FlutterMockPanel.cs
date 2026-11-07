using UnityEngine;

/// <summary>
/// Alleen in de Editor: knoppen die zich voordoen als Flutter.
/// Zet dit op hetzelfde GameObject als FlutterBridge (Bootstrap-scène).
/// Zo kan je de garage testen zonder Flutter-app.
/// </summary>
public class FlutterMockPanel : MonoBehaviour
{
#if UNITY_EDITOR
    public string[] carKeys = { "car_porsche" };
    public string[] partKeys = { "wheels_sport_01", "wheels_offroad_01", "spoiler_gt_01", "roof_rack_01" };
    public string[] colors = { "#C0392B", "#1F3A93", "#F1C40F", "#111111" };

    bool open = true;

    void OnGUI()
    {
        GUILayout.BeginArea(new Rect(10, 10, 260, Screen.height - 20), GUI.skin.box);
        open = GUILayout.Toggle(open, " Flutter mock");
        if (open)
        {
            GUILayout.Label("Scène");
            GUILayout.BeginHorizontal();
            if (GUILayout.Button("Garage")) Send("loadScene", "{\"scene\":\"Garage\"}");
            if (GUILayout.Button("Race")) Send("loadScene", "{\"scene\":\"Race\"}");
            GUILayout.EndHorizontal();

            GUILayout.Label("Auto");
            foreach (var k in carKeys)
                if (GUILayout.Button($"loadModel {k}")) Send("loadModel", $"{{\"assetKey\":\"{k}\"}}");

            GUILayout.Label("Kleur");
            GUILayout.BeginHorizontal();
            foreach (var c in colors)
                if (GUILayout.Button(c)) Send("applyColor", $"{{\"hex\":\"{c}\"}}");
            GUILayout.EndHorizontal();

            GUILayout.Label("Onderdelen");
            foreach (var p in partKeys)
            {
                var slot = p.Split('_')[0];
                if (GUILayout.Button($"applyPart {p}")) Send("applyPart", $"{{\"slot\":\"{slot}\",\"assetKey\":\"{p}\"}}");
            }
            if (GUILayout.Button("spoiler verwijderen")) Send("applyPart", "{\"slot\":\"spoiler\",\"assetKey\":null}");

            GUILayout.Label("Race (eerst een poster scannen)");
            GUILayout.BeginHorizontal();
            if (GUILayout.Button("Live")) Send("setCameraMode", "{\"mode\":\"live\"}");
            if (GUILayout.Button("startRace 3")) Send("startRace", "{\"laps\":3}");
            if (GUILayout.Button("AR")) Send("setCameraMode", "{\"mode\":\"ar\"}");
            GUILayout.EndHorizontal();
            GUILayout.Label("Rijden: pijltjes/WASD");
        }
        GUILayout.EndArea();
    }

    static void Send(string type, string payloadJson)
    {
        if (FlutterBridge.Instance == null)
        {
            Debug.LogWarning("[FlutterMockPanel] geen FlutterBridge in de scène");
            return;
        }
        FlutterBridge.Instance.OnFlutterMessage($"{{\"type\":\"{type}\",\"payload\":{payloadJson}}}");
    }
#endif
}
