"""StreetForge racetrack-poster generator.

Zet een echte circuit-layout (GeoJSON uit github.com/bacinger/f1-circuits, MIT-licentie)
om naar:
  - <id>.png               : de poster-art (upload naar de Vuforia Target Manager)
  - <id>_A4_print.pdf      : dezelfde poster op een A4-pagina, op ware grootte (print op 100%)
  - <id>.track.json        : waypoints voor Unity (RaceTrack.cs)

Gebruik:
  python tools/make_track.py <circuit.geojson> <id> "<Weergavenaam>" <outdir> <logo.png> [seed]

Coördinaten in de JSON: genormaliseerd op de posterbreedte, u rechts, v boven,
oorsprong = midden van de poster, index 0 = start/finish, oplopend = rijrichting.
"""
import json, math, random, sys
from PIL import Image, ImageDraw, ImageFont

W_MM, H_MM, DPI = 277.0, 190.0, 200
PX = lambda mm: int(round(mm / 25.4 * DPI))
W, H = PX(W_MM), PX(H_MM)
ASPECT = H_MM / W_MM
N_WP = 200
MAX_HALF = 0.030      # max halve wegbreedte (fractie van de posterbreedte, ~8.3 mm)
MIN_HALF = 0.020      # kleiner wordt te krap voor de auto (~5.5 mm)

# zones (genormaliseerd u,v) waar logo en titelblok staan: daar mag het parcours niet komen
LOGO_ZONE = (-0.5, ASPECT / 2 - 0.11, -0.5 + 0.11, ASPECT / 2)
TITLE_ZONE = (0.5 - 0.30, -ASPECT / 2, 0.5, -ASPECT / 2 + 0.075)


# ---------------------------------------------------------------- geometrie

def load_geojson(path):
    d = json.load(open(path, encoding='utf-8'))
    f = d['features'][0]
    coords = f['geometry']['coordinates']
    lat0 = sum(c[1] for c in coords) / len(coords)
    k = math.cos(math.radians(lat0))
    pts = [((c[0]) * 111320 * k, c[1] * 110540) for c in coords]   # meter (equirectangular)
    if math.dist(pts[0], pts[-1]) < 1:
        pts = pts[:-1]
    return pts, f['properties']


def catmull(pts, per_seg=12):
    n, out = len(pts), []
    for i in range(n):
        p0, p1, p2, p3 = pts[i - 1], pts[i], pts[(i + 1) % n], pts[(i + 2) % n]
        for s in range(per_seg):
            t = s / per_seg
            t2, t3 = t * t, t * t * t
            out.append(tuple(0.5 * ((2 * p1[a]) + (-p0[a] + p2[a]) * t + (2 * p0[a] - 5 * p1[a] + 4 * p2[a] - p3[a]) * t2
                                    + (-p0[a] + 3 * p1[a] - 3 * p2[a] + p3[a]) * t3) for a in (0, 1)))
    return out


def resample(pts, n):
    m = len(pts)
    seg = [math.dist(pts[i], pts[(i + 1) % m]) for i in range(m)]
    L = sum(seg)
    out, acc, j = [], 0.0, 0
    for k in range(n):
        target = k * L / n
        while acc + seg[j] < target:
            acc += seg[j]; j += 1
        f = (target - acc) / seg[j] if seg[j] else 0
        a, b = pts[j], pts[(j + 1) % m]
        out.append((a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f))
    return out, L


def clearance(wps):
    """Kleinste afstand tussen twee stukken weg die langs het parcours ver uit elkaar liggen."""
    n, best = len(wps), 9.9
    skip = max(6, n // 25)
    for i in range(0, n, 2):
        for j in range(0, n, 2):
            dij = min(abs(i - j), n - abs(i - j))
            if dij > skip:
                best = min(best, math.dist(wps[i], wps[j]))
    return best


def in_zone(p, z, pad):
    return z[0] - pad < p[0] < z[2] + pad and z[1] - pad < p[1] < z[3] + pad


def fit(raw):
    """Zoek rotatie + schaal + positie zodat het parcours zo groot mogelijk op de poster past."""
    smooth = catmull(raw)
    best = None
    for deg in range(0, 360, 3):
        a = math.radians(deg)
        rot = [(x * math.cos(a) - y * math.sin(a), x * math.sin(a) + y * math.cos(a)) for x, y in smooth]
        xs, ys = [p[0] for p in rot], [p[1] for p in rot]
        w, h = max(xs) - min(xs), max(ys) - min(ys)
        margin = 0.035 + MAX_HALF
        s0 = min((1 - 2 * margin) / w, (ASPECT - 2 * margin) / h)
        cx, cy = (max(xs) + min(xs)) / 2, (max(ys) + min(ys)) / 2
        for shrink in [1.0, 0.95, 0.9, 0.85, 0.8, 0.75]:
            s = s0 * shrink
            slack_u = (1 - 2 * margin - w * s) / 2
            slack_v = (ASPECT - 2 * margin - h * s) / 2
            for du in [0, -slack_u, slack_u, -slack_u / 2, slack_u / 2]:
                for dv in [0, -slack_v, slack_v, -slack_v / 2, slack_v / 2]:
                    pts = [((x - cx) * s + du, (y - cy) * s + dv) for x, y in rot]
                    if any(in_zone(p, LOGO_ZONE, MAX_HALF + 0.012) or in_zone(p, TITLE_ZONE, MAX_HALF + 0.012) for p in pts[::3]):
                        continue
                    if best is None or s > best[0]:
                        best = (s, pts, deg)
                    break
                else:
                    continue
                break
            if best is not None and best[0] >= s:
                break
    assert best, 'parcours past niet op de poster'
    return best


# ---------------------------------------------------------------- tekenen

def font(size, bold=True):
    try:
        return ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf' if bold
                                  else '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf', size)
    except OSError:
        try:
            return ImageFont.truetype('arialbd.ttf' if bold else 'arial.ttf', size)
        except OSError:
            return ImageFont.load_default()


def render(track_id, name, wps, half, lap_m, logo_path, seed, outdir, credit):
    random.seed(seed)
    n = len(wps)
    to_px = lambda u, v: ((u + 0.5) * W, (ASPECT / 2 - v) * W)
    img = Image.new('RGB', (W, H), (58, 112, 52))
    d = ImageDraw.Draw(img)
    near_road = lambda u, v, pad: min(math.dist((u, v), p) for p in wps[::2]) < half + pad

    # gras: willekeurige vlekken (veel unieke hoeken voor Vuforia)
    greens = [(40, 92, 38), (76, 136, 62), (98, 158, 74), (30, 70, 30), (120, 170, 90)]
    for _ in range(2800):
        x, y, r = random.uniform(0, W), random.uniform(0, H), random.uniform(6, 34)
        c = random.choice(greens)
        k = random.random()
        if k < 0.5:
            pts = [(x + r * math.cos(a), y + r * math.sin(a)) for a in
                   sorted(random.uniform(0, 2 * math.pi) for _ in range(random.randint(3, 6)))]
            d.polygon(pts, fill=c)
        elif k < 0.8:
            d.ellipse((x - r, y - r * 0.7, x + r, y + r * 0.7), fill=c)
        else:
            d.rectangle((x, y, x + r * 1.6, y + r * 0.5), fill=c)
    for _ in range(80):   # bomen
        x, y, r = random.uniform(0, W), random.uniform(0, H), random.uniform(14, 34)
        d.ellipse((x - r, y - r, x + r, y + r), fill=(22, 58, 26), outline=(170, 210, 120), width=4)
        d.ellipse((x - r * 0.4, y - r * 0.5, x + r * 0.1, y), fill=(60, 110, 50))
    for _ in range(18):   # gebouwen
        x, y = random.uniform(0, W - 200), random.uniform(0, H - 140)
        w, h = random.uniform(70, 200), random.uniform(45, 130)
        col = random.choice([(210, 205, 195), (180, 70, 60), (70, 90, 140), (230, 190, 70), (90, 90, 95)])
        d.rectangle((x, y, x + w, y + h), fill=col, outline=(20, 20, 20), width=5)
        for k in range(random.randint(2, 6)):
            yy = y + h * (k + 1) / 7
            d.line((x + 6, yy, x + w - 6, yy), fill=(30, 30, 30), width=3)

    # weg
    pts_px = [to_px(*p) for p in wps] + [to_px(*wps[0])]
    road_w = int(2 * half * W)
    d.line(pts_px, fill=(250, 250, 250), width=road_w + 20, joint='curve')
    for p in pts_px[:-1]:
        rr = road_w / 2 + 10
        d.ellipse((p[0] - rr, p[1] - rr, p[0] + rr, p[1] + rr), fill=(250, 250, 250))
    d.line(pts_px, fill=(42, 42, 46), width=road_w, joint='curve')
    for p in pts_px[:-1]:
        rr = road_w / 2
        d.ellipse((p[0] - rr, p[1] - rr, p[0] + rr, p[1] + rr), fill=(42, 42, 46))

    def heading(i):
        a, b = wps[i - 1], wps[(i + 1) % n]
        return math.atan2(b[1] - a[1], b[0] - a[0])

    curv = []
    for i in range(n):
        dh = heading((i + 1) % n) - heading(i)
        curv.append((dh + math.pi) % (2 * math.pi) - math.pi)

    # curbs (rood/wit) aan de buitenkant van bochten
    for i in range(n):
        if abs(curv[i]) < 0.05:
            continue
        side = 1 if curv[i] < 0 else -1
        h = heading(i)
        nx, ny = -math.sin(h) * side, math.cos(h) * side
        off = half + 0.0045
        a = (wps[i][0] + nx * off, wps[i][1] + ny * off)
        b = (wps[(i + 1) % n][0] + nx * off, wps[(i + 1) % n][1] + ny * off)
        d.line([to_px(*a), to_px(*b)], fill=(220, 30, 35) if i % 2 else (255, 255, 255), width=14)

    # middenstreep
    for i in range(0, n, 3):
        if random.random() < 0.25:
            continue
        d.line([to_px(*wps[i]), to_px(*wps[(i + 1) % n])], fill=(235, 220, 120), width=4)

    # start/finish dambord
    h0 = heading(0)
    nx, ny, tx, ty = -math.sin(h0), math.cos(h0), math.cos(h0), math.sin(h0)
    cells = 6
    cw = 2 * half / cells
    for r in range(2):
        for c in range(cells):
            s = -half + c * cw
            base = (wps[0][0] + nx * s + tx * r * cw, wps[0][1] + ny * s + ty * r * cw)
            quad = [base, (base[0] + nx * cw, base[1] + ny * cw),
                    (base[0] + nx * cw + tx * cw, base[1] + ny * cw + ty * cw), (base[0] + tx * cw, base[1] + ty * cw)]
            d.polygon([to_px(*q) for q in quad], fill=(0, 0, 0) if (r + c) % 2 else (255, 255, 255))

    # bochtnummers bij de scherpste bochten
    window = 5
    sharp = [abs(sum(curv[(i + k) % n] for k in range(-window, window + 1))) for i in range(n)]
    picked = []
    for i in sorted(range(n), key=lambda i: -sharp[i]):
        if sharp[i] < 0.5:
            break
        if all(min(abs(i - j), n - abs(i - j)) > n // 14 for j in picked):
            picked.append(i)
        if len(picked) == 9:
            break
    for num, i in enumerate(sorted(picked), 1):
        h = heading(i)
        side = -1 if curv[i] < 0 else 1
        for off in (half + 0.04, -(half + 0.04)):
            nx, ny = -math.sin(h) * side, math.cos(h) * side
            u, v = wps[i][0] + nx * off, wps[i][1] + ny * off
            if not near_road(u, v, 0.02) and -0.48 < u < 0.48 and -ASPECT / 2 + 0.02 < v < ASPECT / 2 - 0.02:
                p = to_px(u, v)
                d.ellipse((p[0] - 26, p[1] - 26, p[0] + 26, p[1] + 26), fill=(255, 255, 255), outline=(0, 0, 0), width=4)
                d.text(p, f'T{num}', fill=(0, 0, 0), font=font(24), anchor='mm')
                break

    # sponsorborden
    taken = [(0, 0, PX(32), PX(32)), (W - PX(85), H - PX(22), W, H)]
    free = lambda r: all(r[2] < t[0] or r[0] > t[2] or r[3] < t[1] or r[1] > t[3] for t in taken)
    labels = ['STREETFORGE', 'TUNE', 'NITRO', 'PIT', '1:64', 'APEX', 'GRIP+', 'TURBO', 'SCAN', 'PADDOCK', track_id.upper()]
    for t in labels:
        f = font(random.randint(28, 42))
        bb = d.textbbox((0, 0), t, font=f)
        w, h = bb[2] - bb[0] + 28, bb[3] - bb[1] + 20
        for _ in range(500):
            x, y = random.uniform(30, W - w - 30), random.uniform(30, H - h - 30)
            corners = [(x, y), (x + w, y), (x, y + h), (x + w, y + h), (x + w / 2, y + h / 2)]
            if all(not near_road(cx / W - 0.5, ASPECT / 2 - cy / W, 0.02) for cx, cy in corners) \
                    and free((x - 10, y - 10, x + w + 10, y + h + 10)):
                taken.append((x - 10, y - 10, x + w + 10, y + h + 10))
                col = random.choice([(240, 30, 35), (20, 20, 20), (255, 255, 255), (250, 200, 30), (30, 90, 200)])
                txt = (255, 255, 255) if col in [(240, 30, 35), (20, 20, 20), (30, 90, 200)] else (0, 0, 0)
                d.rectangle((x, y, x + w, y + h), fill=col, outline=(0, 0, 0), width=4)
                d.text((x + 14, y + 7), t, fill=txt, font=f)
                break

    # logo + titelblok
    logo = Image.open(logo_path).convert('RGBA').resize((PX(26), PX(26)), Image.LANCZOS)
    img.paste(logo, (PX(3), PX(3)), logo)
    bx0, by0 = W - PX(82), H - PX(19)
    d.rectangle((bx0, by0, W - PX(3), H - PX(3)), fill=(12, 12, 12), outline=(240, 30, 35), width=5)
    d.text((bx0 + 22, by0 + 12), name.upper(), fill=(255, 255, 255), font=font(46))
    d.text((bx0 + 24, by0 + 74), f'{lap_m * 100:.0f} cm per ronde · IT_track_{track_id}', fill=(200, 200, 200), font=font(24, False))
    d.text((W - PX(3) - 8, H - PX(3) - 6), credit, fill=(150, 150, 150), font=font(14, False), anchor='rd')
    d.rectangle((0, 0, W - 1, H - 1), outline=(0, 0, 0), width=6)

    img.save(f'{outdir}/{track_id}.png')
    A4w, A4h = PX(297), PX(210)
    page = Image.new('RGB', (A4w, A4h), (255, 255, 255))
    page.paste(img, ((A4w - W) // 2, (A4h - H) // 2))
    page.save(f'{outdir}/{track_id}_A4_print.pdf', resolution=DPI)


# ---------------------------------------------------------------- main

def main():
    geo, track_id, name, outdir, logo = sys.argv[1:6]
    seed = int(sys.argv[6]) if len(sys.argv) > 6 else sum(map(ord, track_id))
    raw, props = load_geojson(geo)
    real_len = props.get('length')
    s, pts, deg = fit(raw)
    wps, L = resample(pts, N_WP)
    clr = clearance(wps)
    half = max(MIN_HALF, min(MAX_HALF, clr / 2.7))
    if clr / 2.7 < MIN_HALF:
        print(f'LET OP: weg overlapt mogelijk (vrije ruimte {clr * W_MM:.1f} mm)')
    lap_m = L * W_MM / 1000
    render(track_id, name, wps, half, lap_m, logo, seed, outdir,
           'Layout: github.com/bacinger/f1-circuits (MIT)')
    data = {
        'id': track_id,
        'name': name,
        'imageTargetName': f'IT_track_{track_id}',
        'posterWidthMeters': W_MM / 1000,
        'posterHeightMeters': H_MM / 1000,
        'halfWidth': round(half, 5),
        'lapLengthMeters': round(lap_m, 4),
        'realLengthMeters': real_len,
        'source': 'github.com/bacinger/f1-circuits (MIT)',
        'coordinates': 'u,v genormaliseerd op posterbreedte; u rechts, v boven; oorsprong = midden poster; index 0 = start/finish, oplopend = rijrichting',
        'points': [[round(u, 5), round(v, 5)] for u, v in wps],
    }
    with open(f'{outdir}/{track_id}.track.json', 'w', encoding='utf-8') as fh:
        json.dump(data, fh, indent=1)
    print(f'{track_id}: rotatie {deg}°, ronde {lap_m * 100:.1f} cm, weg {2 * half * W_MM:.1f} mm breed, vrije ruimte {clr * W_MM:.1f} mm')


if __name__ == '__main__':
    main()
