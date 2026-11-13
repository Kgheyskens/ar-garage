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
    Status status;
    StatusInfo info;
    float stableSince = -1, trackedSince = -1;
    Vector3 lastPos;
    Quaternion lastRot;

    public bool IsTracked => tracked;

    /// <summary>
    /// Echt vast: volledig getrackt (TRACKED + NORMAL) en de positie van het target verspringt al 0,6 s niet meer.
    /// Bij de eerste scan moet Vuforia de gsm nog 'kalibreren' en schuift het target nog wat;
    /// pas dan beginnen = de auto staat meteen stil. Na 3 s gaan we toch verder (slecht licht e.d.).
    /// </summary>
    public bool IsStable => tracked && (stableSince >= 0 && Time.time - stableSince >= 0.6f || Time.time - trackedSince >= 3f);
    public string TargetName => observer != null ? observer.TargetName : name;

    void Awake()
    {
        observer = GetComponent<ObserverBehaviour>();
        observer.OnTargetStatusChanged += OnStatusChanged;
    }

    void Update()
    {
        if (!tracked) return;
        var t = transform;
        bool full = status == Status.TRACKED && info == StatusInfo.NORMAL;
        // verspringt het target nog? (meer dan 1,5 mm of 1° per frame)
        bool still = (t.position - lastPos).magnitude < 0.0015f && Quaternion.Angle(t.rotation, lastRot) < 1f;
        if (!full || !still) stableSince = -1;
        else if (stableSince < 0) stableSince = Time.time;
        lastPos = t.position;
        lastRot = t.rotation;
    }

    void OnDestroy()
    {
        if (observer != null) observer.OnTargetStatusChanged -= OnStatusChanged;
    }

    void OnStatusChanged(ObserverBehaviour behaviour, TargetStatus status)
    {
        this.status = status.Status;
        info = status.StatusInfo;
        var now = status.Status == Status.TRACKED || status.Status == Status.EXTENDED_TRACKED;
        if (now == tracked) return;
        tracked = now;
        trackedSince = now ? Time.time : -1;
        stableSince = -1;
        FlutterBridge.Send(now ? Msg.TargetFound : Msg.TargetLost, new { name = behaviour.TargetName, kind });
    }
}
