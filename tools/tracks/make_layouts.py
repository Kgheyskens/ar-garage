"""Echte F1-circuits (github.com/bacinger/f1-circuits, MIT) → StreetForge live-layouts.
Uitvoer: Assets/Resources/Tracks/<id>.track.json (zelfde 'points'-formaat als de posters + 'live'-instellingen)."""
import json, math, sys, os
import numpy as np
sys.path.insert(0, os.path.dirname(__file__))
from geo2track import load_geo, resample

SRC, OUT = sys.argv[1], sys.argv[2]
LAYOUTS = [
    # id, bestand, naam, land, moeilijkheid, ronden, schaal (live lengte = echt × schaal), wegbreedte, min. bochtstraal
    ('monaco', 'mc-1929', 'Monaco', 'Monaco', 'extreem', 2, 1.05, 8.0, 5.0),
    ('marinabay', 'sg-2008', 'Marina Bay', 'Singapore', 'moeilijk', 2, 0.5, 9.0, 6.0),
    ('jeddah', 'sa-2021', 'Jeddah Corniche', 'Saoedi-Arabië', 'extreem', 2, 0.46, 9.0, 6.0),
    ('hungaroring', 'hu-1986', 'Hungaroring', 'Hongarije', 'moeilijk', 3, 0.5, 9.5, 6.5),
    ('imola', 'it-1953', 'Imola', 'Italië', 'gemiddeld', 3, 0.5, 10.0, 7.0),
    ('interlagos', 'br-1940', 'Interlagos', 'Brazilië', 'gemiddeld', 3, 0.5, 10.0, 7.0),
]
summary = {}
for lid, f, name, country, diff, laps, sc, width, rmin in LAYOUTS:
    p, props = load_geo(os.path.join(SRC, f + '.geojson'))
    # hoofdas horizontaal (zelfde idee als een poster in landschap)
    c = p - p.mean(0)
    w, v = np.linalg.eigh(np.cov(c.T)); ax = v[:, w.argmax()]
    ang = math.atan2(ax[1], ax[0]); R = np.array([[math.cos(-ang), -math.sin(-ang)], [math.sin(-ang), math.cos(-ang)]])
    c = c @ R.T
    q, L = resample(c, 220)
    lap = round(props['length'] * sc / 50) * 50
    # controle: komen twee stukken weg (ver uit elkaar langs het parcours) te dicht bij elkaar?
    m = q * (lap / L)
    n = len(m); step = lap / n
    D = np.linalg.norm(m[:, None] - m[None], axis=2)
    idx = np.arange(n); gap = np.abs(idx[:, None] - idx[None]); gap = np.minimum(gap, n - gap) * step
    close = D[gap > 80].min()
    # normaliseren voor de minimap: u in ±0.44
    span = (q.max(0) - q.min(0)); k = 0.88 / span[0]
    if span[1] * k > 0.6: k = 0.6 / span[1]
    uv = (q - (q.max(0) + q.min(0)) / 2) * k
    d = {'id': lid, 'name': name, 'country': country, 'source': 'github.com/bacinger/f1-circuits (MIT), ' + props['Name'],
         'realLengthMeters': props['length'],
         'live': {'lapLength': lap, 'roadWidth': width, 'minCornerRadius': rmin},
         'coordinates': 'u,v genormaliseerd (u rechts, v boven); index 0 = start/finish, oplopend = rijrichting',
         'points': [[round(float(a), 5), round(float(b), 5)] for a, b in uv]}
    json.dump(d, open(os.path.join(OUT, f'{lid}.track.json'), 'w'), indent=1, ensure_ascii=False)
    summary[lid] = dict(name=name, country=country, difficulty=diff, laps=laps, realLengthKm=props['length'] / 1000, lap=lap, closest=round(float(close), 1), width=width)
    print(lid, summary[lid])
json.dump(summary, open(os.path.join(OUT, 'summary.json'), 'w'), indent=1, ensure_ascii=False)
