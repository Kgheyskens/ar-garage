using UnityEngine;

/// <summary>
/// Bouwt een eenvoudige auto uit primitives zolang er nog geen echt auto-prefab is.
/// Lengte 1 (langs +Z = voorkant), wordt door de RaceController geschaald.
/// </summary>
public static class PlaceholderCar
{
    public static GameObject Create(Transform parent, Color color)
    {
        var root = new GameObject("PlaceholderCar");
        root.transform.SetParent(parent, false);

        var body = Part(PrimitiveType.Cube, root.transform, new Vector3(0, 0.16f, 0), new Vector3(0.45f, 0.16f, 1f), color);
        body.name = "Body";
        var cabin = Part(PrimitiveType.Cube, root.transform, new Vector3(0, 0.30f, -0.08f), new Vector3(0.38f, 0.14f, 0.45f), color * 0.8f);
        cabin.name = "Cabin";
        var glass = Part(PrimitiveType.Cube, root.transform, new Vector3(0, 0.31f, 0.15f), new Vector3(0.34f, 0.10f, 0.02f), new Color(0.15f, 0.2f, 0.3f));
        glass.name = "Windshield";

        foreach (var (x, z) in new[] { (-0.23f, 0.32f), (0.23f, 0.32f), (-0.23f, -0.32f), (0.23f, -0.32f) })
        {
            var w = Part(PrimitiveType.Cylinder, root.transform, new Vector3(x, 0.09f, z), new Vector3(0.18f, 0.04f, 0.18f), new Color(0.08f, 0.08f, 0.08f));
            w.transform.localRotation = Quaternion.Euler(0, 0, 90);
            w.name = "Wheel";
        }
        return root;
    }

    static GameObject Part(PrimitiveType type, Transform parent, Vector3 pos, Vector3 scale, Color color)
    {
        var go = GameObject.CreatePrimitive(type);
        Object.Destroy(go.GetComponent<Collider>());
        go.transform.SetParent(parent, false);
        go.transform.localPosition = pos;
        go.transform.localScale = scale;
        var r = go.GetComponent<Renderer>();
        // werkt met URP en Built-in: zet beide kleur-properties
        r.material.color = color;
        if (r.material.HasProperty("_BaseColor")) r.material.SetColor("_BaseColor", color);
        return go;
    }
}
