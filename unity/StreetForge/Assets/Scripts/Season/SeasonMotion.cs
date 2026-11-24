using UnityEngine;

/// <summary>Zachtjes op en neer zweven (spookjes).</summary>
public class SeasonBob : MonoBehaviour
{
    public float amplitude = 0.3f, speed = 1.2f;
    Vector3 start;
    Quaternion startRot;
    float phase;

    void Start()
    {
        start = transform.localPosition;
        startRot = transform.localRotation;
        phase = Random.value * 10f;
    }

    void Update()
    {
        float t = Time.time * speed + phase;
        transform.localPosition = start + Vector3.up * Mathf.Sin(t) * amplitude;
        transform.localRotation = startRot * Quaternion.Euler(0, Mathf.Sin(t * 0.5f) * 12f, 0);
    }
}

/// <summary>Draait rond zijn eigen as (een zwerm vleermuizen rond een middelpunt).</summary>
public class SeasonOrbit : MonoBehaviour
{
    public float degreesPerSecond = 35f;
    void Update() => transform.Rotate(0, degreesPerSecond * Time.deltaTime, 0, Space.Self);
}

/// <summary>Vleugels flapperen: twee kind-objecten die om de lengteas van de vleermuis kantelen.</summary>
public class SeasonFlap : MonoBehaviour
{
    public Transform left, right;
    public float speed = 14f, angle = 38f;
    float phase;

    void Start() => phase = Random.value * 6f;

    void Update()
    {
        float a = Mathf.Sin(Time.time * speed + phase) * angle;
        if (left) left.localRotation = Quaternion.Euler(0, 0, a);
        if (right) right.localRotation = Quaternion.Euler(0, 0, -a);
    }
}

/// Draait rond een lokale as (opwindsleutel op het dak).
public class SeasonSpin : MonoBehaviour
{
    public Vector3 axis = Vector3.up;
    public float degreesPerSecond = 120f;
    void Update() => transform.Rotate(axis, degreesPerSecond * Time.deltaTime, Space.Self);
}

/// Tuimelkruid: rolt heen en weer over een stuk grond en stuitert een beetje.
public class SeasonTumble : MonoBehaviour
{
    public Vector3 direction = Vector3.right;
    public float distance = 40f, speed = 4f, radius = 0.6f;
    Vector3 start;
    float t;

    void Start()
    {
        start = transform.localPosition;
        t = Random.value * distance;
    }

    void Update()
    {
        t += speed * Time.deltaTime;
        float d = Mathf.PingPong(t, distance);
        float dir = Mathf.Repeat(t, distance * 2f) < distance ? 1f : -1f;
        transform.localPosition = start + direction * d + Vector3.up * (radius + Mathf.Abs(Mathf.Sin(t * 1.7f)) * radius * 0.6f);
        float angle = dir * speed / Mathf.Max(radius, 1e-4f) * Mathf.Rad2Deg * Time.deltaTime;
        transform.localRotation = Quaternion.AngleAxis(angle, Vector3.Cross(Vector3.up, direction)) * transform.localRotation;
    }
}

/// <summary>Publiek dat juicht: de hele groep wipt op en neer (even en oneven rijen om beurten).</summary>
public class SeasonCheer : MonoBehaviour
{
    public float amplitude = 0.07f, speed = 7f, phase;
    Vector3 start;

    void Start() => start = transform.localPosition;

    void Update() => transform.localPosition = start + Vector3.up * Mathf.Abs(Mathf.Sin(Time.time * speed + phase)) * amplitude;
}
