using System.Collections.Generic;
using UnityEngine;

/// <summary>
/// Laat de wielen van een auto draaien tijdens het rijden.
/// Zoekt de children "Wheels_Front*" en "Wheels_Rear*" (zie tools/models/prep_porsche.py),
/// zet ze onder een draaipunt op de as, en draait dat draaipunt rond de X-as.
/// </summary>
public class WheelSpinner : MonoBehaviour
{
    readonly List<Transform> pivots = new();
    float radius = 0.33f, angle;

    public static WheelSpinner Attach(GameObject car)
    {
        var ws = car.AddComponent<WheelSpinner>();
        foreach (var prefix in new[] { "Wheels_Front", "Wheels_Rear" })
        {
            var parts = new List<Transform>();
            foreach (var t in car.GetComponentsInChildren<Transform>(true))
                if (t.name.StartsWith(prefix) && t.GetComponent<Renderer>() != null) parts.Add(t);
            if (parts.Count == 0) continue;

            var b = parts[0].GetComponent<Renderer>().bounds;
            foreach (var t in parts) b.Encapsulate(t.GetComponent<Renderer>().bounds);
            var pivot = new GameObject(prefix + "_Pivot").transform;
            pivot.SetParent(parts[0].parent, false);
            pivot.position = b.center;
            pivot.rotation = car.transform.rotation;
            foreach (var t in parts) t.SetParent(pivot, true);
            ws.pivots.Add(pivot);
            ws.radius = Mathf.Max(b.extents.y, 0.05f);
        }
        return ws;
    }

    public void Spin(float speed, float dt)
    {
        if (pivots.Count == 0) return;
        angle += speed / radius * Mathf.Rad2Deg * dt;
        angle %= 360f;
        foreach (var p in pivots) p.localRotation = Quaternion.Euler(angle, 0, 0);
    }
}
