using UnityEngine;

/// <summary>
/// 3rd-person camera laag achter de auto, zoals in een racegame.
/// Wordt door RaceWorld aangemaakt; geen setup in de scène nodig.
/// Afstanden zijn in "autolengtes", zodat het op elke schaal werkt.
/// StartIntro(): drone-shot hoog boven de startgrid die naar achter de auto zakt ("de duik in het circuit").
/// </summary>
[RequireComponent(typeof(Camera))]
public class ChaseCamera : MonoBehaviour
{
    public Transform target;
    public float carLength = 4.5f;

    [Header("Positie (in autolengtes)")]
    public float distance = 1.55f;
    public float height = 0.45f;
    public float lookAhead = 1.4f;
    public float lookHeight = 0.12f;

    [Header("Volgen")]
    public float positionSmooth = 0.08f;   // seconden
    public float rotationSharpness = 10f;

    [Header("Snelheidsgevoel")]
    public float baseFov = 58f;
    public float extraFovAtTopSpeed = 14f;
    [HideInInspector] public float speed01;   // 0..1, gezet door RaceWorld

    Camera cam;
    Vector3 velocity;
    float introT = 1f, introDuration = 1f;
    Vector3 introFrom;

    void Awake() => cam = GetComponent<Camera>();

    public void SnapToTarget()
    {
        if (target == null) return;
        introT = 1f;
        transform.position = DesiredPosition();
        transform.rotation = DesiredRotation(transform.position);
        velocity = Vector3.zero;
    }

    public void StartIntro(float duration)
    {
        if (target == null) return;
        introDuration = Mathf.Max(0.1f, duration);
        introT = 0f;
        introFrom = target.position - target.forward * carLength * 9f + Vector3.up * carLength * 14f;
        transform.position = introFrom;
        transform.rotation = Quaternion.LookRotation(target.position - introFrom, Vector3.up);
    }

    Vector3 DesiredPosition()
    {
        var flatFwd = target.forward; flatFwd.y = 0; flatFwd.Normalize();
        return target.position - flatFwd * distance * carLength + Vector3.up * height * carLength;
    }

    Quaternion DesiredRotation(Vector3 from)
    {
        var flatFwd = target.forward; flatFwd.y = 0; flatFwd.Normalize();
        Vector3 focus = target.position + flatFwd * lookAhead * carLength + Vector3.up * lookHeight * carLength;
        return Quaternion.LookRotation(focus - from, Vector3.up);
    }

    void LateUpdate()
    {
        if (target == null) return;
        if (introT < 1f)
        {
            introT = Mathf.Min(1f, introT + Time.deltaTime / introDuration);
            float e = introT * introT * (3f - 2f * introT);   // smoothstep
            // boog: eerst vooral zakken, op het einde achter de auto inschuiven
            var pos = Vector3.Lerp(introFrom, DesiredPosition(), e);
            pos.y = Mathf.Lerp(introFrom.y, DesiredPosition().y, Mathf.Sqrt(e));
            transform.position = pos;
            transform.rotation = Quaternion.Slerp(Quaternion.LookRotation(target.position - pos, Vector3.up), DesiredRotation(pos), e);
            velocity = Vector3.zero;
            if (cam != null) cam.fieldOfView = baseFov;
            return;
        }
        transform.position = Vector3.SmoothDamp(transform.position, DesiredPosition(), ref velocity, positionSmooth);
        transform.rotation = Quaternion.Slerp(transform.rotation, DesiredRotation(transform.position), 1f - Mathf.Exp(-rotationSharpness * Time.deltaTime));
        if (cam != null) cam.fieldOfView = Mathf.Lerp(cam.fieldOfView, baseFov + extraFovAtTopSpeed * speed01 * speed01, 1f - Mathf.Exp(-3f * Time.deltaTime));
    }
}
