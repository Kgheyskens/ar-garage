using System;
using Newtonsoft.Json;
using Newtonsoft.Json.Linq;
using UnityEngine;
using UnityEngine.SceneManagement;
#if FLUTTER_UNITY
using FlutterUnityIntegration;
#endif

/// <summary>
/// Enige toegangspoort tussen Flutter en Unity.
/// Zet dit op een GameObject met exact de naam "FlutterBridge" in de Bootstrap-scène.
///
/// Flutter → Unity: controller.postMessage("FlutterBridge", "OnFlutterMessage", json)
/// Unity → Flutter: FlutterBridge.Send(Msg.X, new { ... })
///
/// Zolang het scripting define symbol FLUTTER_UNITY niet gezet is (vóór de
/// FlutterUnityIntegration-package geïmporteerd is), worden uitgaande berichten
/// enkel gelogd. Zo kan je in de Editor werken zonder Flutter.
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

        MessageReceived?.Invoke(type, payload);
    }

    public static void Send(string type, object payload)
    {
        var json = JsonConvert.SerializeObject(new { type, payload });
#if FLUTTER_UNITY && !UNITY_EDITOR
        UnityMessageManager.Instance.SendMessageToFlutter(json);
#else
        Debug.Log($"[Unity→Flutter] {json}");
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
        var op = SceneManager.LoadSceneAsync(scene);
        op.completed += _ => Send(Msg.SceneReady, new { scene });
    }
}
