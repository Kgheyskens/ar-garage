using System.Collections.Generic;
using Newtonsoft.Json.Linq;
using UnityEngine;

/// <summary>
/// Het parcours waarop de live race gebouwd wordt.
/// - Poster-circuits (spa, zandvoort, monza): de lijn van de geprinte poster + de standaardinstellingen van RaceWorld.
/// - Extra circuits (monaco, jeddah, ...): enkel live, uit Assets/Resources/Tracks/&lt;id&gt;.track.json,
///   met eigen lengte, wegbreedte en minimale bochtstraal (= moeilijkheid). Je start ze vanaf eender welke poster.
///   Gemaakt met tools/tracks/make_layouts.py uit echte circuitdata (bacinger/f1-circuits, MIT).
/// </summary>
public class TrackLayout
{
    public string Id;
    public readonly List<Vector2> UV = new();
    public float LapLength, RoadWidth, MinCornerRadius;

    public static TrackLayout FromPoster(RaceTrack t, RaceWorld w)
    {
        var l = new TrackLayout { Id = t.TrackId, LapLength = w.lapLength, RoadWidth = w.roadWidth, MinCornerRadius = w.minCornerRadius };
        l.UV.AddRange(t.PosterUV);
        return l;
    }

    /// <returns>null als er geen layout met dit id is</returns>
    public static TrackLayout FromResources(string id, RaceWorld w)
    {
        var ta = Resources.Load<TextAsset>($"Tracks/{id}.track");
        if (ta == null)
        {
            Debug.LogWarning($"[TrackLayout] geen Resources/Tracks/{id}.track.json");
            return null;
        }
        var j = JObject.Parse(ta.text);
        var live = j["live"] as JObject;
        var l = new TrackLayout
        {
            Id = (string)j["id"] ?? id,
            LapLength = live?["lapLength"]?.Value<float>() ?? w.lapLength,
            RoadWidth = live?["roadWidth"]?.Value<float>() ?? w.roadWidth,
            MinCornerRadius = live?["minCornerRadius"]?.Value<float>() ?? w.minCornerRadius,
        };
        foreach (var p in (JArray)j["points"]) l.UV.Add(new Vector2((float)p[0], (float)p[1]));
        return l;
    }
}
