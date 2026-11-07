using UnityEngine;

/// <summary>
/// 3rd-person camera die laag achter de auto hangt (zoals in een racegame).
/// Wordt door de RaceController aangemaakt; geen setup in de scène nodig.
/// Afstanden zijn in "autolengtes", zodat het werkt op elke schaal (de auto is ~3 cm).
/// </summary>
[RequireComponent(typeof(Camera))]
public class ChaseCamera : MonoBehaviour
{
    public Transform target;
    public float carLength = 0.028f;

    [Header("Positie (in autolengtes)")]
    public float distance = 2.6f;
    public float height = 0.9f;
    public float lookAhead = 1.5f;
    public float lookHeight = 0.25f;

    [Header("Volgen")]
    public float positionSmooth = 0.12f;   // seconden
    public float rotationSharpness = 8f;

    Vector3 velocity;

    public void SnapToTarget()
    {
        if (target == null) return;
        transform.position = DesiredPosition();
        transform.rotation = DesiredRotation();
        velocity = Vector3.zero;
    }

    Vector3 DesiredPosition()
    {
        Vector3 back = -target.forward;
        Vector3 up = target.parent != null ? target.parent.up : Vector3.up;
        return target.position + back * distance * carLength + up * height * carLength;
    }

    Quaternion DesiredRotation()
    {
        Vector3 up = target.parent != null ? target.parent.up : Vector3.up;
        Vector3 focus = target.position + target.forward * lookAhead * carLength + up * lookHeight * carLength;
        return Quaternion.LookRotation(focus - transform.position, up);
    }

    void LateUpdate()
    {
        if (target == null) return;
        transform.position = Vector3.SmoothDamp(transform.position, DesiredPosition(), ref velocity, positionSmooth);
        transform.rotation = Quaternion.Slerp(transform.rotation, DesiredRotation(), 1f - Mathf.Exp(-rotationSharpness * Time.deltaTime));
    }
}
