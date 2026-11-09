"""Rondetijd-simulator voor StreetForge: zelfde rijmodel als RaceWorld.Drive, met een 'ideale' rijder.
Gebruikt voor: haalbare doeltijden van de uitdagingen + de beste build per auto.

Model (zoals in Unity):
- topsnelheid vMax = lerp(52, 75, top/100) m/s, acceleratie a = lerp(8, 13, acc/100) * (1 - v/vMax), rolweerstand 0.05·v
- remmen 26 m/s², sturen max lerp(58, 80, grip/100) °/s × steerCurve(v)
  steerCurve = clamp01(v / (0.12 vMax)) × lerp(1, 0.42, v/vMax)
  → in een bocht met kromming k haal je hoogstens de snelheid waarbij v·k (rad/s) ≤ dat stuurvermogen
- de ideale rijder gebruikt de wegbreedte een beetje (kromming uitgesmeerd, × 0,8)
"""
import json, math, os, sys
import numpy as np

ROOT = os.path.join(os.path.dirname(__file__), '..', '..')
TRACKS = os.path.join(ROOT, 'unity/StreetForge/Assets/Race/Tracks')
LAYOUTS = os.path.join(ROOT, 'unity/StreetForge/Assets/Resources/Tracks')
DEFAULT = dict(lapLength=2000.0, roadWidth=11.0, minCornerRadius=9.0)   # RaceWorld-standaard


def lerp(a, b, t): return a + (b - a) * t


def build_path(uv, lap_len, step=2.0, min_r=9.0):
    uv = np.asarray(uv, float)
    n = len(uv)
    poster_len = np.linalg.norm(np.roll(uv, -1, 0) - uv, axis=1).sum()
    p = uv * (lap_len / poster_len)
    dense = []
    for i in range(n):
        p0, p1, p2, p3 = p[i - 1], p[i], p[(i + 1) % n], p[(i + 2) % n]
        for k in range(8):
            t = k / 8; t2 = t * t; t3 = t2 * t
            dense.append(0.5 * (2 * p1 + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3))
    d = np.array(dense)
    seg = np.linalg.norm(np.roll(d, -1, 0) - d, axis=1)
    cum = np.r_[0, np.cumsum(seg)]
    m = max(16, round(cum[-1] / step))
    s = np.linspace(0, cum[-1], m, endpoint=False)
    dd = np.vstack([d, d[:1]])
    pts = np.c_[np.interp(s, cum, dd[:, 0]), np.interp(s, cum, dd[:, 1])]
    # haarspelden verzachten (zoals TrackPath)
    for _ in range(400):
        a, b, c = np.roll(pts, 3, 0), pts, np.roll(pts, -3, 0)
        ab = np.linalg.norm(b - a, axis=1); bc = np.linalg.norm(c - b, axis=1); ca = np.linalg.norm(a - c, axis=1)
        cross = np.abs((b[:, 0] - a[:, 0]) * (c[:, 1] - a[:, 1]) - (b[:, 1] - a[:, 1]) * (c[:, 0] - a[:, 0]))
        r = ab * bc * ca / np.maximum(2 * cross, 1e-6)
        mask = (r < min_r).astype(float)
        if not mask.any(): break
        for _ in range(4): mask = np.maximum.reduce([mask, np.roll(mask, 1), np.roll(mask, -1)])
        avg = 0.5 * (np.roll(pts, 1, 0) + np.roll(pts, -1, 0))
        pts = pts + (0.5 * mask)[:, None] * (avg - pts)
    return pts


def curvature(pts):
    d = np.roll(pts, -1, 0) - np.roll(pts, 1, 0)
    head = np.arctan2(d[:, 0], d[:, 1])
    h0, h1 = np.roll(head, 3), np.roll(head, -3)
    ang = (h1 - h0 + np.pi) % (2 * np.pi) - np.pi
    dist = np.linalg.norm(np.roll(pts, -3, 0) - np.roll(pts, 3, 0), axis=1)
    return np.abs(ang) / np.maximum(dist, 1e-3)


def load_track(tid):
    lay = os.path.join(LAYOUTS, f'{tid}.track.json')
    if os.path.exists(lay):
        j = json.load(open(lay)); live = {**DEFAULT, **j.get('live', {})}
    else:
        j = json.load(open(os.path.join(TRACKS, f'{tid}.track.json'))); live = dict(DEFAULT)
    pts = build_path(j['points'], live['lapLength'], 2.0, live['minCornerRadius'])
    k = curvature(pts)
    # ideale lijn: kromming uitgesmeerd over ~2× de wegbreedte en wat kleiner
    w = max(1, int(live['roadWidth'] * 2 / 2.0))
    ker = np.ones(2 * w + 1) / (2 * w + 1)
    k = np.convolve(np.r_[k[-w:], k, k[:w]], ker, 'valid') * 0.8
    ds = np.linalg.norm(np.roll(pts, -1, 0) - pts, axis=1)
    return k, ds


def corner_limit(k, vmax, steer_max):
    """hoogste snelheid per punt waarbij het stuurvermogen de bocht nog haalt (bisectie, gevectoriseerd)."""
    lo, hi = np.zeros_like(k), np.full_like(k, vmax)
    for _ in range(30):
        v = (lo + hi) / 2
        curve = np.clip(v / (0.12 * vmax), 0, 1) * (1 - 0.58 * v / vmax)
        ok = v * k * 57.2958 <= steer_max * curve
        lo = np.where(ok, v, lo); hi = np.where(ok, hi, v)
    return lo


def race_time(stats, track, laps=1, flying=False):
    """Totale racetijd in s. stats = (grip, top, acc)."""
    grip, top, acc_s = stats
    k, ds = track
    vmax = lerp(52, 75, top / 100); acc = lerp(8, 13, acc_s / 100); steer = lerp(58, 80, grip / 100)
    lim = np.tile(corner_limit(k, vmax, steer), laps)
    dsl = np.tile(ds, laps)
    n = len(lim)
    v = np.empty(n)
    v[0] = lim[0] * 0.9 if flying else 0.5
    for i in range(1, n):           # vooruit: optrekken
        vp = v[i - 1]; dt = dsl[i - 1] / max(vp, 0.5)
        v[i] = min(lim[i], vp + (acc * max(0, 1 - vp / vmax) - 0.05 * vp) * dt)
    for i in range(n - 2, -1, -1):  # achteruit: op tijd remmen
        v[i] = min(v[i], math.sqrt(v[i + 1] ** 2 + 2 * 26 * dsl[i]))
    vm = np.maximum((v + np.roll(v, -1)) / 2, 0.5)
    return float((dsl / vm).sum())


if __name__ == '__main__':
    tr = load_track(sys.argv[1] if len(sys.argv) > 1 else 'spa')
    for st in [(70, 68, 72), (38, 40, 30), (64, 94, 92)]:
        print(st, round(race_time(st, tr, 1, True), 2), 's per ronde')
