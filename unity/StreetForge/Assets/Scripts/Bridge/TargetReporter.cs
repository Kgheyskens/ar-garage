using UnityEngine;
using Vuforia;

/// <summary>
/// Zet dit op elk Model Target (kind = "car") en Image Target (kind = "track").
/// Meldt targetFound / targetLost aan Flutter met de naam van het target.
/// </summary>
[RequireComponent(typeof(ObserverBehaviour))]
public class TargetReporter : MonoBehaviour
{
    [Tooltip("\"car\" voor Model Targets, \"track\" voor Image Targets")]
    public string kind = "car";

    ObserverBehaviour observer;
    bool tracked;

    public bool IsTracked => tracked;
    public string TargetName => observer != null ? observer.TargetName : name;

    void Awake()
    {
        observer = GetComponent<ObserverBehaviour>();
        observer.OnTargetStatusChanged += OnStatusChanged;
    }

    void OnDestroy()
    {
        if (observer != null) observer.OnTargetStatusChanged -= OnStatusChanged;
    }

    void OnStatusChanged(ObserverBehaviour behaviour, TargetStatus status)
    {
        var now = status.Status == Status.TRACKED || status.Status == Status.EXTENDED_TRACKED;
        if (now == tracked) return;
        tracked = now;
        FlutterBridge.Send(now ? Msg.TargetFound : Msg.TargetLost, new { name = behaviour.TargetName, kind });
    }
}
