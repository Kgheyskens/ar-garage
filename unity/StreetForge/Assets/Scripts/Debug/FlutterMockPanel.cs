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
    public string[] partKeys = { "wheels_mesh_gold", "wheels_offroad", "spoiler_gtwing", "spoiler_timeattack", "front_splitter_race",
        "skirts_race", "diffuser_race", "exhaust_quad", "roof_box", "mirrors_carbon", "decal_stripes_white", "stance_track", "tint_dark" };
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

            GUILayout.BeginHorizontal();
            if (GUILayout.Button("5 bots")) Send("loadBots", "{\"count\":5,\"skill\":0.92}");
            if (GUILayout.Button("geen bots")) Send("loadBots", "{\"count\":0}");
            GUILayout.EndHorizontal();

            GUILayout.Label("Thema");
            GUILayout.BeginHorizontal();
            foreach (var t in new[] { "none", "christmas", "halloween", "easter" })
                if (GUILayout.Button(t == "none" ? "geen" : t)) Send("setTheme", $"{{\"theme\":\"{t}\",\"carDeco\":true}}");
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
                var slot = p.Split('_')[0] == "diffuser" ? "rear" : p.Split('_')[0];
                if (GUILayout.Button($"applyPart {p}")) Send("applyPart", $"{{\"slot\":\"{slot}\",\"assetKey\":\"{p}\"}}");
            }
            if (GUILayout.Button("spoiler verwijderen")) Send("applyPart", "{\"slot\":\"spoiler\",\"assetKey\":null}");
            GUILayout.BeginHorizontal();
            GUILayout.Label("kleur spoiler/velgen:");
            if (GUILayout.Button("rood")) { Send("applyPartColor", "{\"slot\":\"spoiler\",\"hex\":\"#E10600\"}"); Send("applyPartColor", "{\"slot\":\"wheels\",\"hex\":\"#E10600\"}"); }
            if (GUILayout.Button("goud chroom")) { Send("applyPartColor", "{\"slot\":\"spoiler\",\"hex\":\"#C9A13B|chrome\"}"); Send("applyPartColor", "{\"slot\":\"wheels\",\"hex\":\"#C9A13B|chrome\"}"); }
            if (GUILayout.Button("roze glitter")) { Send("applyPartColor", "{\"slot\":\"spoiler\",\"hex\":\"#FF4FA3|glitter\"}"); Send("applyPartColor", "{\"slot\":\"wheels\",\"hex\":\"#FF4FA3|glitter\"}"); }
            if (GUILayout.Button("lak")) { Send("applyPartColor", "{\"slot\":\"spoiler\",\"hex\":\"paint\"}"); Send("applyPartColor", "{\"slot\":\"wheels\",\"hex\":\"paint\"}"); }
            if (GUILayout.Button("origineel")) { Send("applyPartColor", "{\"slot\":\"spoiler\",\"hex\":null}"); Send("applyPartColor", "{\"slot\":\"wheels\",\"hex\":null}"); }
            GUILayout.EndHorizontal();
            GUILayout.BeginHorizontal();
            foreach (var f in new[] { "gloss", "metallic", "matte", "chrome" })
                if (GUILayout.Button(f)) Send("applyColor", $"{{\"hex\":\"#1F3A93\",\"finish\":\"{f}\"}}");
            GUILayout.EndHorizontal();

            GUILayout.BeginHorizontal();
            if (GUILayout.Button("Garage-decor aan")) Send("setDiorama", "{\"on\":true}");
            if (GUILayout.Button("uit")) Send("setDiorama", "{\"on\":false}");
            GUILayout.EndHorizontal();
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
