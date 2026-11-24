using System;
using Newtonsoft.Json;
using Newtonsoft.Json.Linq;
using UnityEngine;
using UnityEngine.SceneManagement;
using FlutterUnityIntegration;

/// <summary>
/// Enige toegangspoort tussen Flutter en Unity.
/// Zet dit op een GameObject met exact de naam "FlutterBridge" in de Bootstrap-scène.
///
/// Flutter → Unity: controller.postMessage("FlutterBridge", "OnFlutterMessage", json)
/// Unity → Flutter: FlutterBridge.Send(Msg.X, new { ... })
///
/// In de Editor worden uitgaande berichten enkel gelogd, zodat je zonder Flutter kan testen
/// (met FlutterMockPanel). Vereist de FlutterUnityIntegration-package (fuw-6000.1.0).
/// </summary>
public class FlutterBridge : MonoBehaviour
{
    public static FlutterBridge Instance { get; private set; }

    /// <summary>Elk binnenkomend bericht: (type, payload).</summary>
    public static event Action<string, JObject> MessageReceived;

    void Awake()
    {
        if (Instance != null && Instance != this)
        {
            Destroy(gameObject);
            return;
        }
        Instance = this;
        gameObject.name = "FlutterBridge";
        DontDestroyOnLoad(gameObject);
    }

    /// <summary>Wordt aangeroepen door Flutter (en door FlutterMockPanel in de Editor).</summary>
    public void OnFlutterMessage(string json)
    {
        JObject envelope;
        try
        {
            envelope = JObject.Parse(json);
        }
        catch (Exception e)
        {
            Debug.LogError($"[FlutterBridge] Ongeldig bericht: {json}\n{e.Message}");
            return;
        }

        var type = (string)envelope["type"];
        var payload = envelope["payload"] as JObject ?? new JObject();
        Debug.Log($"[Flutter→Unity] {type} {payload.ToString(Formatting.None)}");

        if (type == Msg.LoadScene)
        {
            LoadScene((string)payload["scene"]);
            return;
        }

        // seizoensthema: globaal bewaren (blijft over scènes heen), scènes luisteren naar Season.Changed
        if (type == Msg.SetTheme)
            Season.Set((string)payload["theme"], payload["carDeco"]?.Value<bool>() ?? true);

        MessageReceived?.Invoke(type, payload);
    }

    public static void Send(string type, object payload)
    {
        var json = JsonConvert.SerializeObject(new { type, payload });
#if UNITY_EDITOR
        Debug.Log($"[Unity→Flutter] {json}");
#else
        UnityMessageManager.Instance.SendMessageToFlutter(json);
#endif
    }

    void LoadScene(string scene)
    {
        if (string.IsNullOrEmpty(scene)) return;
        if (SceneManager.GetActiveScene().name == scene)
        {
            Send(Msg.SceneReady, new { scene });
            return;
        }
        // Flutter herhaalt loadScene tot er een sceneReady komt: niet twee keer tegelijk laden
        if (loadingScene == scene) return;
        loadingScene = scene;
        var op = SceneManager.LoadSceneAsync(scene);
        // één frame wachten zodat Start() van de scripts in de nieuwe scène gelopen heeft
        op.completed += _ => StartCoroutine(ReadyNextFrame(scene));
    }

    string loadingScene;

    System.Collections.IEnumerator ReadyNextFrame(string scene)
    {
        yield return null;
        loadingScene = null;
        Send(Msg.SceneReady, new { scene });
    }
}
