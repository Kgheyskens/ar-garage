"""StreetForge — genereert alle onderdelen voor de Porsche als losse .glb-bestanden.

Elk onderdeel staat al op de juiste plek t.o.v. de auto (zelfde assen en schaal als
car_porsche.glb: meter, Y omhoog, voorkant +Z, oorsprong = midden van de auto op de grond),
zodat Unity het gewoon op de root van de auto kan zetten.

Gebruik: python make_parts.py car_porsche.glb uitmap
Schrijft <uitmap>/<assetKey>.glb en <uitmap>/parts.json (catalogus voor de seed)."""
import sys, json, math, os
import numpy as np
import trimesh
from trimesh.visual.material import PBRMaterial
from shapely.geometry import Polygon

SRC, OUT = sys.argv[1], sys.argv[2]
os.makedirs(OUT, exist_ok=True)
MM = 0.001

# ------------------------------------------------------------------ de auto inlezen
car = trimesh.load(SRC, force='scene')
nodes = {}
for n in car.graph.nodes_geometry:
    T, g = car.graph[n]
    m = car.geometry[g].copy()
    m.apply_transform(T)
    nodes[n] = m
body = trimesh.util.concatenate([m for n, m in nodes.items() if n.startswith(('Paint', 'Body', 'Glass'))])
paint = nodes['Paint_paint']

# hoogtekaart van de bovenkant (mm)
HX = np.arange(-48, 49, 1.0)
HZ = np.arange(-108, 109, 1.0)
gx, gz = np.meshgrid(HX, HZ, indexing='ij')
orig = np.column_stack([gx.ravel() * MM, np.full(gx.size, 0.2), gz.ravel() * MM])
dirs = np.tile([0, -1, 0], (gx.size, 1)).astype(float)
loc, idx, _ = body.ray.intersects_location(orig, dirs, multiple_hits=False)
TOP = np.full(gx.size, np.nan)
TOP[idx] = loc[:, 1] / MM
TOP = TOP.reshape(gx.shape)
# gaten opvullen en gladstrijken (de ventilatieroosters gaven trapjes in de spoilers)
from scipy import ndimage
_mask = np.isnan(TOP)
if _mask.any():
    _idx = ndimage.distance_transform_edt(_mask, return_distances=False, return_indices=True)
    TOP = TOP[tuple(_idx)]
TOP_RAW = TOP.copy()
TOP = ndimage.gaussian_filter(TOP, 1.6)


def top(x, z):
    """bovenkant van de carrosserie in mm (bilineair)."""
    i = np.clip((x - HX[0]), 0, len(HX) - 1.001)
    j = np.clip((z - HZ[0]), 0, len(HZ) - 1.001)
    i0, j0 = int(i), int(j)
    fx, fz = i - i0, j - j0
    q = TOP[i0:i0 + 2, j0:j0 + 2]
    if np.isnan(q).any():
        return float(np.nanmax(q)) if not np.isnan(q).all() else 0.0
    return float(q[0, 0] * (1 - fx) * (1 - fz) + q[1, 0] * fx * (1 - fz) + q[0, 1] * (1 - fx) * fz + q[1, 1] * fx * fz)


def hit(o, d):
    l, _, _ = body.ray.intersects_location(np.array([o]) * MM, np.array([d], float))
    return l / MM


def nose_z(x, y):
    h = hit([x, y, 200], [0, 0, -1])
    return h[:, 2].max() if len(h) else None


# ------------------------------------------------------------------ materialen
def M(name, rgb, metal=0.0, rough=0.5, alpha=1.0, emissive=None):
    return PBRMaterial(name=name, baseColorFactor=[int(c * 255) for c in rgb] + [int(alpha * 255)],
                       metallicFactor=metal, roughnessFactor=rough,
                       alphaMode='BLEND' if alpha < 1 else 'OPAQUE',
                       emissiveFactor=emissive)

MAT = {
    'paint': M('paint', (0.75, 0.05, 0.05), 0.6, 0.25),       # krijgt de lakkleur van de auto
    'carbon': M('carbon', (0.05, 0.05, 0.06), 0.4, 0.3),
    'black': M('gloss_black', (0.02, 0.02, 0.02), 0.2, 0.25),
    'matte_black': M('matte_black', (0.03, 0.03, 0.03), 0.0, 0.8),
    'silver': M('silver', (0.72, 0.73, 0.75), 1.0, 0.28),
    'chrome': M('chrome', (0.9, 0.9, 0.92), 1.0, 0.06),
    'gunmetal': M('gunmetal', (0.22, 0.23, 0.25), 1.0, 0.35),
    'gold': M('gold', (0.78, 0.6, 0.22), 1.0, 0.3),
    'bronze': M('bronze', (0.5, 0.33, 0.18), 1.0, 0.35),
    'white': M('white', (0.93, 0.93, 0.92), 0.0, 0.4),
    'red': M('red', (0.8, 0.05, 0.06), 0.2, 0.3),
    'yellow': M('yellow', (0.95, 0.75, 0.05), 0.2, 0.3),
    'rubber': M('rubber', (0.025, 0.025, 0.025), 0.0, 0.92),
    'disc': M('brake_disc', (0.35, 0.35, 0.36), 1.0, 0.45),
    'inner': M('dark_inner', (0.01, 0.01, 0.01), 0.0, 0.9),
    'titanium': M('titanium', (0.38, 0.33, 0.55), 1.0, 0.25),
    'light': M('light', (1, 1, 0.95), 0.0, 0.2, emissive=[1.0, 1.0, 0.9]),
    'light_red': M('light_red', (1, 0.08, 0.06), 0.0, 0.2, emissive=[1.0, 0.05, 0.03]),
    'caliper_red': M('caliper_red', (0.8, 0.05, 0.06), 0.2, 0.3),
    'caliper_yellow': M('caliper_yellow', (0.95, 0.75, 0.05), 0.2, 0.3),
}
# Kleur per onderdeel (gratis, gekozen in de garage): Unity kleurt elk materiaal van een onderdeel
# BEHALVE rubber, brake_disc, dark_inner, light*, caliper*, marker en fixed_* (zie CarRig.IsFixed).
# fixed_<x> = zelfde look als <x>, maar blijft altijd zo (bv. het witte vlak van een dambord).
for _k in list(MAT):
    if _k in ('rubber', 'disc', 'inner', 'light', 'light_red') or _k.startswith('caliper'):
        continue
    _m = MAT[_k]
    MAT['fixed_' + _k] = PBRMaterial(name='fixed_' + _m.name, baseColorFactor=_m.baseColorFactor,
                                     metallicFactor=_m.metallicFactor, roughnessFactor=_m.roughnessFactor,
                                     alphaMode=_m.alphaMode, emissiveFactor=_m.emissiveFactor)


# ------------------------------------------------------------------ bouwstenen (alles in mm)
def box(c, s, rot=None):
    m = trimesh.creation.box(extents=s)
    if rot is not None:
        m.apply_transform(rot)
    m.apply_translation(c)
    return m


def cyl_x(c, r, length, sections=40):
    """cilinder langs de X-as."""
    m = trimesh.creation.cylinder(radius=r, height=length, sections=sections)
    m.apply_transform(trimesh.transformations.rotation_matrix(math.pi / 2, [0, 1, 0]))
    m.apply_translation(c)
    return m


def cyl_z(c, r, length, sections=32):
    m = trimesh.creation.cylinder(radius=r, height=length, sections=sections)
    m.apply_translation(c)
    return m


def revolve_x(profile, sections=64):
    """profile = [(r, x), ...] → omwenteling rond de X-as."""
    pts = np.array([[r, x] for r, x in profile])
    m = trimesh.creation.revolve(pts, sections=sections)
    # revolve draait rond Z: (r, z) → zet Z op X
    m.apply_transform(trimesh.transformations.rotation_matrix(math.pi / 2, [0, 1, 0]))
    return m


def prism(poly2d, x0, x1, axis='x'):
    """2D-veelhoek (in het vlak loodrecht op 'axis') uitgerekt van x0 tot x1."""
    m = trimesh.creation.extrude_polygon(Polygon(poly2d), x1 - x0)
    # extrude gaat langs +Z; (u, v) → plaats
    if axis == 'x':      # u = z, v = y
        R = np.array([[0, 0, 1, 0], [0, 1, 0, 0], [1, 0, 0, 0], [0, 0, 0, 1]], float)
        m.apply_transform(R)
        if np.linalg.det(R[:3, :3]) < 0:
            m.invert()
        m.apply_translation([x0, 0, 0])
    elif axis == 'z':    # u = x, v = y
        m.apply_translation([0, 0, x0])
    m.fix_normals()      # altijd naar buiten (ongeacht de draairichting van de veelhoek)
    return m


def sweep(section, path):
    """section = [(u, v), ...] (u = zijwaarts, v = omhoog), path = [(x, y, z), ...] → buis langs het pad."""
    path = np.asarray(path, float)
    n, k = len(path), len(section)
    verts, faces = [], []
    for i in range(n):
        t = path[min(i + 1, n - 1)] - path[max(i - 1, 0)]
        t /= np.linalg.norm(t)
        up = np.array([0, 1.0, 0])
        side = np.cross(up, t); side /= np.linalg.norm(side)
        up2 = np.cross(t, side)
        for u, v in section:
            verts.append(path[i] + side * u + up2 * v)
    for i in range(n - 1):
        for j in range(k):
            a, b = i * k + j, i * k + (j + 1) % k
            c, d = (i + 1) * k + j, (i + 1) * k + (j + 1) % k
            faces += [[a, c, b], [b, c, d]]
    # dop aan beide kanten
    for i, flip in ((0, True), (n - 1, False)):
        ci = len(verts); verts.append(path[i])
        for j in range(k):
            a, b = i * k + j, i * k + (j + 1) % k
            faces.append([ci, b, a] if flip else [ci, a, b])
    m = trimesh.Trimesh(np.array(verts), np.array(faces), process=True)
    m.fix_normals()
    return m


def airfoil(chord, thick=0.12, camber=0.05, n=48):
    """eenvoudig vleugelprofiel in (z, y), voorkant op z = 0, achterkant op z = -chord."""
    xs = (1 - np.cos(np.linspace(0, math.pi, n))) / 2
    yt = 5 * thick * (0.2969 * np.sqrt(xs) - 0.126 * xs - 0.3516 * xs ** 2 + 0.2843 * xs ** 3 - 0.1036 * xs ** 4)
    yc = camber * 4 * xs * (1 - xs)
    up = [(-x * chord, (c + t) * chord) for x, t, c in zip(xs, yt, yc)]
    lo = [(-x * chord, (c - t) * chord) for x, t, c in zip(xs, yt, yc)][::-1][1:-1]
    return up + lo


def wing(span, chord, y, z_le, pitch_deg=8, thick=0.12, camber=0.06):
    """vleugel over de breedte van de auto (X), aanvalshoek pitch."""
    pts = airfoil(chord, thick, camber)
    a = math.radians(pitch_deg)
    rot = [(z * math.cos(a) - yy * math.sin(a), z * math.sin(a) + yy * math.cos(a)) for z, yy in pts]
    m = prism(rot, -span / 2, span / 2, axis='x')
    m.apply_translation([0, y, z_le])
    return m


def mirror_x(m):
    m = m.copy()
    m.apply_transform(np.diag([-1, 1, 1, 1]))
    m.invert()
    return m


def both_sides(m):
    return [m, mirror_x(m)]


def surface_patch(f_xy, xs, zs, thick):
    """oppervlak y = f(x, z) over een raster, met dikte (onderkant = y - thick)."""
    X, Z = np.meshgrid(xs, zs, indexing='ij')
    Y = np.vectorize(f_xy)(X, Z)
    nx, nz = X.shape
    top_v = np.column_stack([X.ravel(), Y.ravel(), Z.ravel()])
    bot_v = top_v - [0, thick, 0]
    V = np.vstack([top_v, bot_v])
    F = []
    off = nx * nz
    for i in range(nx - 1):
        for j in range(nz - 1):
            a, b, c, d = i * nz + j, (i + 1) * nz + j, i * nz + j + 1, (i + 1) * nz + j + 1
            F += [[a, c, b], [b, c, d]]
            F += [[a + off, b + off, c + off], [b + off, d + off, c + off]]
    # randen
    def edge(ids):
        for p, q in zip(ids[:-1], ids[1:]):
            F.extend([[p, q, p + off], [q, q + off, p + off]])
    edge([i * nz for i in range(nx)][::-1]); edge([i * nz + nz - 1 for i in range(nx)])
    edge([j for j in range(nz)]); edge([(nx - 1) * nz + j for j in range(nz)][::-1])
    m = trimesh.Trimesh(V, np.array(F), process=True)
    m.fix_normals()
    return m


def paint_patch(select, lift=0.25):
    """kopie van de lak-driehoeken die aan 'select(centers_mm, normals)' voldoen, iets naar buiten geschoven."""
    c = paint.triangles_center / MM
    sel = select(c, paint.face_normals)
    sub = paint.submesh([np.nonzero(sel)[0]], append=True)
    sub.vertices = sub.vertices / MM
    sub.merge_vertices()
    vn = sub.vertex_normals
    sub.vertices = sub.vertices + vn * lift
    return sub


# ------------------------------------------------------------------ wielen
R_TIRE, R_RIM = 16.1, 12.8
WHEELS = {  # (x buitenkant, y, z, breedte)
    'Front': (47.0, 16.1, 58.45, 11.5),
    'Rear': (44.0, 16.1, -61.05, 13.5),
}


def spoke(r0, r1, w0, w1, t, x_in, x_out, ang, twist=0.0):
    """spaak van straal r0 tot r1, breedte w0→w1, dikte t; aan de naaf verzonken tot x_in."""
    a0, a1 = ang, ang + twist
    def ring(r, w, x, a):
        d = np.array([0, math.cos(a), math.sin(a)]); s = np.array([0, -math.sin(a), math.cos(a)])
        p = d * r
        return [p + s * w / 2 + [x, 0, 0], p - s * w / 2 + [x, 0, 0], p - s * w / 2 + [x - t, 0, 0], p + s * w / 2 + [x - t, 0, 0]]
    v = np.array(ring(r0, w0, x_in, a0) + ring(r1, w1, x_out, a1))
    f = [[0, 1, 5], [0, 5, 4], [1, 2, 6], [1, 6, 5], [2, 3, 7], [2, 7, 6], [3, 0, 4], [3, 4, 7], [0, 3, 2], [0, 2, 1], [4, 5, 6], [4, 6, 7]]
    m = trimesh.Trimesh(v, np.array(f), process=True); m.fix_normals()
    return m


def wheel(design, w, rim_mat, accent=None, caliper='red'):
    """één wiel rond de oorsprong, as = X, buitenkant naar +X. Geeft [(mesh, matkey)]."""
    parts = []
    xf = w / 2 - 0.6          # vlak van de velg
    r_rim = R_RIM if design != 'offroad' else 10.5
    # band (afgerond)
    prof = [(r_rim - 0.3, -w / 2 + 0.6), (R_TIRE - 1.4, -w / 2), (R_TIRE - 0.3, -w / 2 + 1.0), (R_TIRE, -w / 2 + 2.5),
            (R_TIRE, w / 2 - 2.5), (R_TIRE - 0.3, w / 2 - 1.0), (R_TIRE - 1.4, w / 2), (r_rim - 0.3, w / 2 - 0.6)]
    parts.append((revolve_x(prof[::-1], 72), 'rubber'))
    if design == 'offroad':
        for k in range(28):
            a = k * 2 * math.pi / 28
            for side in (-1, 1):
                if (k % 2 == 0) != (side > 0):
                    continue
                c = np.array([side * w / 4, math.cos(a) * (R_TIRE + 0.5), math.sin(a) * (R_TIRE + 0.5)])
                rot = trimesh.transformations.rotation_matrix(a, [1, 0, 0])
                parts.append((box(c, [w / 2 - 0.5, 1.4, 2.6], rot), 'rubber'))
    # velgbed + lip
    parts.append((revolve_x([(r_rim, -w / 2 + 1.0), (r_rim, xf - 0.4), (r_rim - 1.0, xf - 0.6), (r_rim - 1.0, -w / 2 + 1.2)], 64), 'inner'))
    lip_w = 2.6 if design == 'dish' else 0.9
    acc = ('fixed_' + accent) if accent else None
    parts.append((revolve_x([(r_rim - lip_w, xf), (r_rim + 0.35, xf), (r_rim + 0.35, xf - 0.8), (r_rim - lip_w, xf - 0.8)][::-1], 64), acc or rim_mat))
    # spaken / velgvlak
    hub = 2.9
    dish = {'dish': 3.6, 'mesh': 2.0, 'multi': 1.6, 'y6': 1.4, 'sport5': 1.2, 'mono7': 1.8, 'split5': 1.4, 'centerlock': 2.2}.get(design, 0.8)
    # remschijf + klauw achter de spaken (altijd achter het diepste punt van de velg)
    back = xf - dish - 1.8
    parts.append((cyl_x([back - 1.6, 0, 0], 9.6, 1.2, 48), 'disc'))
    cal = {'red': 'caliper_red', 'yellow': 'caliper_yellow'}.get(caliper, caliper)
    arc = [(math.sin(a) * r, math.cos(a) * r) for a in np.radians(np.linspace(20, 78, 12)) for r in (11.2,)]
    arc += [(math.sin(a) * r, math.cos(a) * r) for a in np.radians(np.linspace(78, 20, 12)) for r in (6.6,)]
    parts.append((prism(arc, back - 1.6, back + 0.6, axis='x'), cal))   # remklauw volgt de schijf
    rin, rout = hub - 0.2, r_rim - (lip_w if design == 'dish' else 0.6)
    if design == 'sport5':
        for k in range(5): parts.append((spoke(rin, rout, 3.6, 2.2, 1.6, xf - dish, xf, k * 2 * math.pi / 5), rim_mat))
    elif design == 'split5':
        for k in range(5):
            for off in (-0.13, 0.13):
                parts.append((spoke(rin + 1, rout, 1.6, 1.3, 1.5, xf - dish, xf, k * 2 * math.pi / 5 + off * 0.3, off), rim_mat))
    elif design == 'y6':
        for k in range(6):
            a = k * 2 * math.pi / 6
            parts.append((spoke(rin, 7.5, 3.2, 2.4, 1.6, xf - dish, xf - dish * 0.35, a), rim_mat))
            for off in (-0.28, 0.28):
                parts.append((spoke(7.2, rout, 1.7, 1.4, 1.5, xf - dish * 0.4, xf, a, off), rim_mat))
    elif design == 'centerlock':
        for k in range(10):
            parts.append((spoke(rin + 0.6, rout, 2.2, 1.3, 1.5, xf - dish, xf, k * 2 * math.pi / 10, 0.06 if k % 2 else -0.06), rim_mat))
        parts.append((cyl_x([xf - dish + 1.9, 0, 0], 3.6, 1.6, 6), acc or 'fixed_red'))     # centrale moer
    elif design == 'multi':
        for k in range(10): parts.append((spoke(rin, rout, 1.7, 1.2, 1.4, xf - dish, xf, k * 2 * math.pi / 10), rim_mat))
    elif design == 'mesh':
        for k in range(10):
            a = k * 2 * math.pi / 10
            parts.append((spoke(rin, rout, 1.4, 1.0, 1.3, xf - dish, xf, a, 0.32), rim_mat))
            parts.append((spoke(rin, rout, 1.4, 1.0, 1.3, xf - dish, xf, a, -0.32), rim_mat))
        parts.append((revolve_x([(7.6, xf - dish * 0.45), (8.3, xf - dish * 0.45), (8.3, xf - dish * 0.45 - 1.0), (7.6, xf - dish * 0.45 - 1.0)][::-1], 48), rim_mat))
    elif design == 'mono7':
        for k in range(7): parts.append((spoke(rin, rout, 3.0, 2.0, 1.6, xf - dish, xf, k * 2 * math.pi / 7, 0.38), rim_mat))
    elif design == 'dish':
        for k in range(8): parts.append((spoke(rin, rout, 2.2, 1.6, 1.4, xf - dish, xf - dish * 0.95, k * 2 * math.pi / 8), rim_mat))
    elif design == 'fan':
        parts.append((revolve_x([(hub, xf - 0.4), (rout, xf), (rout, xf - 0.8), (hub, xf - 1.4)][::-1], 64), rim_mat))
        for k in range(12):
            parts.append((spoke(hub + 0.5, rout - 0.4, 1.0, 1.6, 0.9, xf + 0.3, xf + 0.5, k * 2 * math.pi / 12, 0.45), 'white' if rim_mat == 'black' else rim_mat))
    elif design == 'aero':
        parts.append((revolve_x([(hub, xf + 0.2), (rout, xf), (rout, xf - 0.8), (hub, xf - 0.6)][::-1], 64), rim_mat))
        for k in range(6):
            a = k * 2 * math.pi / 6
            parts.append((box([xf + 0.05, math.cos(a) * 8.5, math.sin(a) * 8.5], [0.4, 1.6, 4.2], trimesh.transformations.rotation_matrix(a, [1, 0, 0])), 'inner'))
    elif design == 'offroad':
        parts.append((revolve_x([(hub, xf - 1.0), (r_rim - 0.5, xf - 0.4), (r_rim - 0.5, xf - 1.2), (hub, xf - 1.8)][::-1], 64), rim_mat))
        for k in range(8):
            a = k * 2 * math.pi / 8
            parts.append((cyl_x([xf - 0.5, math.cos(a) * 7.0, math.sin(a) * 7.0], 1.1, 0.4, 16), 'inner'))
    # naafdop
    parts.append((cyl_x([xf - dish + 0.6, 0, 0], hub, 1.4, 32), rim_mat))
    parts.append((cyl_x([xf - dish + 1.35, 0, 0], hub * 0.62, 0.2, 32), acc or 'fixed_black'))
    return parts


def wheel_set(design, rim_mat, accent=None, caliper='red'):
    out = {}
    for key, (xo, y, z, w) in WHEELS.items():
        meshes = []
        for m, mk in wheel(design, w, rim_mat, accent, caliper):
            m = m.copy(); m.apply_translation([xo - w / 2, y, z])
            meshes.append((m, mk))
            mm = mirror_x(m)
            meshes.append((mm, mk))
        out[f'Wheels_{key}_custom'] = meshes
    return out


# ------------------------------------------------------------------ spoilers
def deck(x, z): return top(x, z)


def _tail_surface(h, z0, z1, half, zc=-99.0):
    def f(x, z):
        base = deck(x, max(z, zc)) - max(0.0, zc - z) * 0.12
        t = np.clip((z1 - z) / (z1 - z0), 0, 1)
        t = t * t * (3 - 2 * t)                       # smoothstep: vloeiende overgang
        edge = max(0.0, 1 - (abs(x) / half) ** 6)
        return base + 0.25 + h * t * edge
    return f


def _edge_trim(f, z0, half, w=1.3, hgt=1.6):
    """rubberen rand langs de achterkant (maakt de vorm zichtbaar, ook in lakkleur)."""
    xs = np.linspace(-half * 0.72, half * 0.72, 45)      # enkel waar de staart echt omhoog staat
    path = [(x, f(x, z0) - 0.4, z0 + 0.35) for x in xs]
    return sweep([(-w / 2, -hgt / 2), (w / 2, -hgt / 2), (w / 2, hgt / 2), (-w / 2, hgt / 2)], path)


def ducktail(mat='paint', h=7.5, z0=-104.5, z1=-91, half=31):
    """achterklep die omhoog krult; voorbij de achterrand hangt hij vrij."""
    f = _tail_surface(h, z0, z1, half)
    return [(surface_patch(f, np.linspace(-half, half, 61), np.linspace(z0, z1, 26), 1.0), mat),
            (_edge_trim(f, z0, half), 'rubber')]


def whaletail():
    h, z0, z1, half = 11.0, -106.0, -85, 31
    f = _tail_surface(h, z0, z1, half)
    out = [(surface_patch(f, np.linspace(-half, half, 61), np.linspace(z0, z1, 30), 1.0), 'paint'),
           (_edge_trim(f, z0, half, 1.6, 2.2), 'rubber')]
    # rooster bovenop de staart
    for z in np.linspace(-100.5, -93.5, 6):
        path = [(x, f(x, z) - 0.05, z) for x in np.linspace(-17, 17, 25)]
        out.append((sweep([(-0.45, 0), (0.45, 0), (0.45, 0.45), (-0.45, 0.45)], path), 'inner'))
    return out


def popup_spoiler():
    """het actieve spoilerblad van een 911: lakkleur, op twee slanke steuntjes boven het rooster."""
    z_le, chord = -93.5, 10.5
    y = deck(0, -99) + 8.0
    out = [(wing(56, chord, y, z_le, 6, 0.1, 0.04), 'paint')]
    for s in (-1, 1):
        x = s * 15
        out += [(m, 'fixed_matte_black') for m in strut(x, z_le - chord * 0.5, deck(x, z_le - chord * 0.5) - 0.3, z_le - chord * 0.5, y - 0.3, 3.0, 2.2, 0.9)]
    return out


def side_plate(profile, x, t):
    """vlakke plaat (profiel in (z, y)) met dikte t, gecentreerd op x."""
    return prism(profile, x - t / 2, x + t / 2, axis='x')


def rounded_rect(z0, z1, y0, y1, r, n=6):
    """afgeronde rechthoek in (z, y)."""
    pts = []
    for cz, cy, a0 in ((z1 - r, y1 - r, 0), (z0 + r, y1 - r, 90), (z0 + r, y0 + r, 180), (z1 - r, y0 + r, 270)):
        for k in range(n + 1):
            a = math.radians(a0 + 90 * k / n)
            pts.append((cz + r * math.cos(a), cy + r * math.sin(a)))
    return pts


def endplate(z_le, chord, y_wing, h_up, h_down, x, t=0.7):
    """eindplaat: voorkant schuin afgerond, achterkant recht, iets langer dan de vleugel."""
    z0, z1 = z_le - chord - 1.0, z_le + 0.8
    y0, y1 = y_wing - h_down, y_wing + h_up
    # schuine voorkant, rechte achterkant, afgeronde hoeken
    pts = [(z1, y0 + h_down * 0.6), (z1 - chord * 0.35, y1), (z0 + 0.8, y1), (z0, y1 - 0.8), (z0, y0 + 0.8), (z0 + 0.8, y0), (z1 - chord * 0.5, y0)]
    return side_plate(pts, x, t)


def strut(x, zb, yb, z_top, y_top, w_bot=6.0, w_top=3.2, t=1.0):
    """steun van het dek naar de vleugel, taps toelopend, met een voetplaatje."""
    pts = [(zb + w_bot / 2, yb), (z_top + w_top / 2, y_top), (z_top - w_top / 2, y_top), (zb - w_bot / 2, yb)]
    out = [side_plate(pts, x, t)]
    foot = prism(rounded_rect(zb - w_bot / 2 - 1, zb + w_bot / 2 + 1, yb - 0.4, yb + 0.4, 0.4), x - 1.6, x + 1.6, axis='x')
    out.append(foot)
    return out


def swan_strut(x, zb, yb, z_le, chord, y_wing, t=1.0):
    """swan neck: steun die achter de vleugel omhoog gaat en er van boven aan hangt."""
    zt = z_le - chord * 0.45          # bevestiging bovenop de vleugel
    yt = y_wing + chord * 0.08 + 0.6
    pts = []
    # binnenrand (van voet naar haak), daarna buitenrand terug
    for k in range(9):
        u = k / 8
        z = zb + (zt - zb) * u - math.sin(u * math.pi) * 2.5
        y = yb + (yt + 2.6 - yb) * math.sin(u * math.pi / 2)
        pts.append((z, y))
    pts += [(zt - 1.5, yt + 2.6), (zt - 1.5, yt), (zt + 1.5, yt)]
    for k in range(8, -1, -1):
        u = k / 8
        z = zb + 3.0 + (zt + 1.5 - zb - 3.0) * u - math.sin(u * math.pi) * 2.5
        y = yb + (yt - yb) * math.sin(u * math.pi / 2) * 0.98
        pts.append((z, y))
    poly = Polygon(pts).buffer(0)
    m = trimesh.creation.extrude_polygon(poly, t)
    R = np.array([[0, 0, 1, 0], [0, 1, 0, 0], [1, 0, 0, 0], [0, 0, 0, 1]], float)
    m.apply_transform(R); m.invert(); m.apply_translation([x - t / 2, 0, 0])
    out = [m, prism(rounded_rect(zb - 1, zb + 4, yb - 0.4, yb + 0.4, 0.4), x - 1.6, x + 1.6, axis='x')]
    return out


def gt_wing(mat='carbon', y_add=14, swan=False, span=76, chord=11, z_le=-89, end_mat=None, pitch=9, flap=False):
    y = deck(0, z_le - chord / 2) + y_add
    out = [(wing(span, chord, y, z_le, pitch, 0.11, 0.07), mat)]
    # gurney flap op de achterrand
    a = math.radians(pitch)
    zt, yt = z_le - chord * math.cos(a), y - chord * math.sin(a) + chord * 0.02
    out.append((prism(rounded_rect(zt - 0.15, zt + 0.25, yt, yt + 0.9, 0.1, 2), -span / 2, span / 2, axis='x'), mat))
    for s in (-1, 1):
        out.append((endplate(z_le, chord, y, 3.0 if not flap else 6.5, 3.2, s * (span / 2 + 0.35)), end_mat or mat))
        x = s * 12.5
        zb = z_le - chord * 0.55
        yb = deck(x, zb)
        if swan:
            out += [(m, 'black') for m in swan_strut(x, zb - 1.5, yb, z_le, chord, y)]
        else:
            out += [(m, 'black') for m in strut(x, zb, yb, z_le - chord * 0.45, y - chord * 0.05)]
    return out


def time_attack():
    out = gt_wing('carbon', 19, swan=True, span=86, chord=13, z_le=-88, end_mat='red', pitch=8, flap=True)
    y = deck(0, -94.5) + 19
    out.append((wing(86, 6, y + 4.4, -97.0, 30, 0.1, 0.09), 'carbon'))   # tweede element (flap)
    return out


def lip_spoiler():
    def zedge(x): return -101.5 + 3.6 * (x / 25) ** 2          # waar het dek naar beneden begint te lopen
    path = [(x, deck(x, zedge(x) + 1.5) - 0.3, zedge(x)) for x in np.linspace(-26, 26, 41)]
    # wig: vooraan vlak op het dek, achteraan 2.8 mm hoog
    return [(sweep([(-3.5, 0), (1.2, 0), (1.4, 2.8), (0.6, 3.0)], path), 'carbon')]


# ------------------------------------------------------------------ voorkant
NOSE = {x: nose_z(x, 8.5) for x in range(-38, 39, 2)}
NOSE = {x: z for x, z in NOSE.items() if z is not None}


def front_lip(mat='carbon', out=3.0, back=7.0, y=7.6, t=1.0, xs=36):
    xsel = [x for x in sorted(NOSE) if abs(x) <= xs]
    pts = [(x, NOSE[x] + out) for x in xsel] + [(x, NOSE[x] - back) for x in xsel[::-1]]
    m = trimesh.creation.extrude_polygon(Polygon(pts), t)
    # extrude: (x, z-als-v) → kantel naar het XZ-vlak
    m.apply_transform(np.array([[1, 0, 0, 0], [0, 0, 1, 0], [0, 1, 0, 0], [0, 0, 0, 1]], float))
    m.invert()
    m.apply_translation([0, y, 0])
    m.fix_normals()
    return [(m, mat)]


def race_splitter():
    out = front_lip('carbon', 6.5, 9.0, 6.8, 0.8, 38)
    for s in (-1, 1):
        x = s * 37
        z = NOSE[int(math.copysign(36, s))]
        out.append((box([x, 8.6, z + 1.5], [0.6, 3.6, 9]), 'carbon'))      # eindplaat
        out.append((box([s * 12, 8.2, NOSE[12] + 3.0], [0.6, 1.4, 0.6]), 'silver'))   # steuntje
    return out


def canards():
    out = []
    for s in (-1, 1):
        for y, ang, L in ((14.0, 9, 10.0), (19.0, 15, 8.0)):
            z = (nose_z(s * 34, y) or 92)
            pts = [(0, 0), (0, -L), (5.6, -L * 0.7), (6.0, -1.2)]          # (uit, terug) in mm
            m = trimesh.creation.extrude_polygon(Polygon(pts), 0.7)
            m.apply_transform(np.array([[1, 0, 0, 0], [0, 0, 1, 0], [0, 1, 0, 0], [0, 0, 0, 1]], float)); m.invert()
            m.apply_transform(trimesh.transformations.rotation_matrix(math.radians(ang), [0, 0, 1]))
            if s < 0:
                m = mirror_x(m)
            m.apply_translation([s * 35.5, y, z + 0.5])
            out.append((m, 'carbon'))
    return out


# ------------------------------------------------------------------ zijkant / achterkant
def skirts(mat='paint', outx=42.6, race=False):
    out = []
    # profiel (x, y) van de rechterkant: tegen de dorpel aan, naar buiten en onder de auto uit
    prof = [(37.0, 9.6), (40.3, 10.6), (outx - 0.4, 8.9), (outx, 7.6), (outx - 0.6, 5.9), (37.0, 5.9)]
    for s in (1, -1):
        m = prism(prof, -43.5, 39.5, axis='z')
        # uiteinden schuin afwerken: korter aan de buitenkant
        v = m.vertices.copy()
        k = np.clip((v[:, 0] - 39.0) / (outx - 39.0), 0, 1)
        v[:, 2] = np.where(v[:, 2] > 0, v[:, 2] - 2.5 * k, v[:, 2] + 2.5 * k)
        m.vertices = v
        if s < 0:
            m = mirror_x(m)
        out.append((m, mat))
        if race:
            for z in (-36, 32):
                out.append((box([s * (outx + 0.6), 8.8, z], [3.4, 5.0, 0.6]), 'carbon'))
    return out


def diffuser(width=27, z0=-84, z1=-104, fins=4, fin_h=3.0, mat='carbon'):
    out = []
    y0, y1 = 7.4, 10.4
    poly = [(-width, z0), (width, z0), (width, z1), (-width, z1)]
    m = trimesh.creation.extrude_polygon(Polygon(poly), 0.8)
    m.apply_transform(np.array([[1, 0, 0, 0], [0, 0, 1, 0], [0, 1, 0, 0], [0, 0, 0, 1]], float)); m.invert()
    # schuin: van y0 (voor) naar y1 (achter)
    v = m.vertices.copy()
    v[:, 1] += y0 + (v[:, 2] - z0) / (z1 - z0) * (y1 - y0) - 0.8
    m.vertices = v
    m.fix_normals()
    out.append((m, mat))
    # vinnen: driehoekig, van niets vooraan tot volle hoogte achteraan, onderkant vlak (niet onder de auto uit)
    for k in range(fins):
        x = -width + (k + 1) * 2 * width / (fins + 1)
        prof = [(z0 - 0.5, y0 - 0.8), (z1, y1 - 0.8), (z1, y0 - 0.8 + (y1 - y0) * 0.25 - fin_h * 0.1)]
        out.append((side_plate(prof, x, 0.6), mat))
    return out


def rain_light():
    out = diffuser(30, -82, -107.5, 6, 4.2)
    out.append((box([0, 11.6, -107.3], [7.0, 2.4, 0.8]), 'fixed_matte_black'))
    out.append((box([0, 11.6, -107.75], [6.0, 1.6, 0.2]), 'light_red'))
    return out


def exhaust(layout, mat='chrome'):
    out = []
    # (x, straal, ovaal-factor in x)
    tips = {'dual': [(22.5, 2.9, 1.65)], 'quad': [(20.0, 2.45, 1.0), (25.2, 2.45, 1.0)],
            'center': [(3.4, 2.7, 1.0)], 'titanium': [(22.5, 3.2, 1.55)]}[layout]
    for x, r, ov in tips:
        for sx in (1, -1):
            # uitlaatpijp met opgerolde rand, binnenin donker
            prof = [(r * 0.82, -101.0), (r, -101.0), (r, -107.6), (r + 0.25, -108.1), (r + 0.1, -108.6), (r * 0.82, -108.3)]
            m = trimesh.creation.revolve(np.array([[pr, pz] for pr, pz in prof]), sections=48)
            m.apply_scale([ov, 1, 1])
            m.apply_translation([sx * x, 12.3, 0])
            out.append((m, mat))
            c = cyl_z([0, 0, -106.0], r * 0.8, 4.0, 32); c.apply_scale([ov, 1, 1]); c.apply_translation([sx * x, 12.3, 0])
            out.append((c, 'inner'))
    if layout == 'center':
        # standaarduitlaten wegwerken achter een zwarte plaat in de bumper
        for sx in (1, -1):
            c = cyl_z([0, 0, -106.6], 2.75, 0.6, 40); c.apply_scale([1.65, 1, 1]); c.apply_translation([sx * 22.5, 12.3, 0])
            out.append((c, 'fixed_matte_black'))
    return out


# ------------------------------------------------------------------ dak
def roof_y(x, z): return top(x, z)


def roof_scoop():
    def f(x, z):
        t = np.clip((z + 16) / 20, 0, 1)        # loopt op naar voren
        e = max(0.0, 1 - (abs(x) / 9.5) ** 4)
        return roof_y(x, z) + 0.2 + 5.6 * t ** 0.8 * e
    out = [(surface_patch(f, np.linspace(-9.5, 9.5, 21), np.linspace(-16, 4, 20), 0.8), 'paint')]
    out.append((box([0, roof_y(0, 4) + 3.0, 4.2], [16.5, 4.8, 0.4]), 'inner'))
    return out


def roof_rack():
    out = []
    for s in (-1, 1):
        x = s * 20
        path = [(x, roof_y(x, z) + 1.6, z) for z in np.linspace(-30, 8, 20)]
        out.append((sweep([(-0.6, -0.5), (0.6, -0.5), (0.6, 0.5), (-0.6, 0.5)], path), 'matte_black'))
        for z in (-28, 6):
            out.append((box([x, roof_y(x, z) + 0.8, z], [1.6, 1.8, 2.2]), 'matte_black'))
    for z in (-21, -1):
        y = max(roof_y(20, z), roof_y(-20, z)) + 3.6
        out.append((box([0, y, z], [50, 1.0, 1.6]), 'silver'))
        for s in (-1, 1):
            out.append((box([s * 20, (y + roof_y(s * 20, z) + 1.6) / 2, z], [1.2, y - roof_y(s * 20, z) - 1.6, 1.2]), 'matte_black'))
    return out


def roof_box():
    out = roof_rack()
    y0 = max(roof_y(0, -21), roof_y(0, -1)) + 4.1
    m = trimesh.creation.capsule(height=30, radius=1.0, count=[24, 12])
    m.apply_scale([14.5, 4.4, 1.12])
    m.apply_translation([0, y0 + 4.4, -12])
    out.append((m, 'black'))
    return out


def light_bar():
    out = []
    z = 10
    y = roof_y(0, z) + 3.0
    out.append((box([0, y, z], [44, 2.6, 2.4]), 'matte_black'))
    for k in range(4):
        out.append((box([-15 + k * 10, y, z + 1.25], [7.2, 1.8, 0.2]), 'light'))
    for s in (-1, 1):
        out.append((box([s * 18, (y + roof_y(s * 18, z)) / 2, z - 0.5], [1.2, y - roof_y(s * 18, z), 1.6]), 'matte_black'))
    return out


def vortex_generators():
    """rij kleine vinnen achteraan op het dak (zoals op rally- en GT-auto's)."""
    out = []
    z0 = -30
    for k in range(9):
        x = -20 + k * 5
        pts = [(0, 0), (-5.0, 0), (-4.2, 2.6)]
        m = trimesh.creation.extrude_polygon(Polygon(pts), 0.6)
        m.apply_transform(np.array([[0, 0, 1, 0], [0, 1, 0, 0], [1, 0, 0, 0], [0, 0, 0, 1]], float)); m.invert()
        m.apply_transform(trimesh.transformations.rotation_matrix(math.radians(14 if k % 2 else -14), [0, 1, 0]))
        m.apply_translation([x - 0.3, roof_y(x, z0) - 0.3, z0 + 2.5])
        m.fix_normals()
        out.append((m, 'carbon'))
    return out


def shark_fin():
    z0 = -36
    pts = [(0, 0), (-9, 0), (-7.5, 4.2), (-5.5, 4.6)]
    m = trimesh.creation.extrude_polygon(Polygon(pts), 2.2)
    m.apply_transform(np.array([[0, 0, 1, 0], [0, 1, 0, 0], [1, 0, 0, 0], [0, 0, 0, 1]], float)); m.invert()
    m.apply_translation([-1.1, roof_y(0, z0) - 0.4, z0 + 4])
    m.fix_normals()
    return [(m, 'black')]


# ------------------------------------------------------------------ spiegels + striping (uit de lak)
def mirror_caps(mat):
    return [(region(lambda c, n: (np.abs(c[:, 0]) > 43.0) & (c[:, 1] > 39) & (c[:, 1] < 48.5) & (c[:, 2] > 2) & (c[:, 2] < 24), 0.22), mat)]


def cut(m, planes):
    """snijdt een mesh (mm) exact bij met vlakken [(punt, normaal)] — houdt de kant waar de normaal naartoe wijst."""
    for o, n in planes:
        if len(m.faces) == 0:
            break
        m = trimesh.intersections.slice_mesh_plane(m, plane_normal=n, plane_origin=o)
    return m


def region(select, lift):
    """lak-driehoeken (ruw geselecteerd) als losse mesh in mm, iets naar buiten geschoven."""
    c = paint.triangles_center / MM
    sel = select(c, paint.face_normals)
    sub = paint.submesh([np.nonzero(sel)[0]], append=True)
    sub.vertices = sub.vertices / MM
    sub.merge_vertices()
    sub.vertices = sub.vertices + sub.vertex_normals * lift
    return sub


def stripes(mat, x0, x1):
    out = []
    for s in ((1, -1) if x0 > 0 else (1,)):
        rough = region(lambda c, n: (c[:, 0] * s >= x0 - 7) & (c[:, 0] * s <= x1 + 7) & (n[:, 1] > 0.2), 0.15)
        planes = [([s * x0, 0, 0], [s, 0, 0]), ([s * x1, 0, 0], [-s, 0, 0])] if x0 > 0 else [([-x1, 0, 0], [1, 0, 0]), ([x1, 0, 0], [-1, 0, 0])]
        out.append((cut(rough, planes), mat))
    return out


def side_band(mat, y0=13.5, y1=17.0):
    rough = region(lambda c, n: (c[:, 1] > y0 - 6) & (c[:, 1] < y1 + 6) & (np.abs(n[:, 0]) > 0.5) & (np.abs(c[:, 2]) < 100), 0.15)
    return [(cut(rough, [([0, y0, 0], [0, 1, 0]), ([0, y1, 0], [0, -1, 0])]), mat)]


def checker_hood(cell=6.0):
    rough = region(lambda c, n: (c[:, 2] > 42) & (c[:, 2] < 100) & (n[:, 1] > 0.7) & (np.abs(c[:, 0]) < 32), 0.15)
    rough = cut(rough, [([0, 0, 48], [0, 0, 1]), ([0, 0, 96], [0, 0, -1]), ([-30, 0, 0], [1, 0, 0]), ([30, 0, 0], [-1, 0, 0])])
    black, white = [], []
    for i in range(-6, 6):
        for j in range(8, 18):
            x0, z0 = i * cell, j * cell
            piece = cut(rough, [([x0, 0, 0], [1, 0, 0]), ([x0 + cell, 0, 0], [-1, 0, 0]), ([0, 0, z0], [0, 0, 1]), ([0, 0, z0 + cell], [0, 0, -1])])
            if len(piece.faces):
                (black if (i + j) % 2 == 0 else white).append(piece)
    return [(trimesh.util.concatenate(black), 'black'), (trimesh.util.concatenate(white), 'fixed_white')]


def two_tone(mat='black', y1=20.5):
    """onderkant van de flanken in een tweede kleur (tot de wielkasten), exact afgesneden op y1."""
    rough = region(lambda c, n: (c[:, 1] < y1 + 6) & (c[:, 1] > 5) & (np.abs(n[:, 0]) > 0.45) & (np.abs(c[:, 2]) < 104), 0.12)
    return [(cut(rough, [([0, y1, 0], [0, -1, 0])]), mat)]


def tow_hook():
    """rode sleeplus aan de voorbumper (racedetail)."""
    x, y = -26, 9.6
    z = (nose_z(x, y) or 99) - 1.0
    ring = trimesh.creation.torus(major_radius=2.6, minor_radius=0.55, major_sections=32, minor_sections=10)
    ring.apply_transform(trimesh.transformations.rotation_matrix(math.pi / 2, [0, 1, 0]))
    ring.apply_translation([x, y - 2.6, z + 1.2])
    strap = box([x, y + 0.2, z + 0.4], [2.6, 3.0, 2.2])
    return [(ring, 'red'), (strap, 'red')]


def door_roundel():
    out = []
    for s in (1, -1):
        for r, mat, lift in ((10.5, 'white', 0.15), (7.5, 'fixed_black', 0.3)):
            rough = region(lambda c, n, s=s, r=r: (np.sign(c[:, 0]) == s) & (np.abs(n[:, 0]) > 0.4) &
                           (((c[:, 1] - 27) ** 2 + (c[:, 2] + 2) ** 2) < (r + 9) ** 2), lift)
            planes = []
            for k in range(28):   # cirkel als 28-hoek: exact bijgesneden, weinig driehoeken
                a = k * 2 * math.pi / 28
                d = np.array([0, math.cos(a), math.sin(a)])
                planes.append((np.array([0, 27, -2]) + d * r, -d))
            out.append((cut(rough, planes), mat))
    return out


# ------------------------------------------------------------------ catalogus
# slot, naam, prijs (€), stats {grip, topSpeed, acceleration}, bouwfunctie
S = lambda g=0, t=0, a=0: {'grip': g, 'topSpeed': t, 'acceleration': a}
PARTS = [
    # velgen
    ('wheels_sport5_silver', 'wheels', 'Sport 5-spaaks · zilver', 900, S(3, 0, 2), lambda: wheel_set('sport5', 'silver')),
    ('wheels_sport5_black', 'wheels', 'Sport 5-spaaks · zwart', 950, S(3, 0, 2), lambda: wheel_set('sport5', 'black')),
    ('wheels_split5_gunmetal', 'wheels', 'Split 5-spaaks · gunmetal', 1300, S(4, 1, 2), lambda: wheel_set('split5', 'gunmetal', caliper='yellow')),
    ('wheels_y6_silver', 'wheels', 'Y-spaak · zilver', 1150, S(4, 0, 3), lambda: wheel_set('y6', 'silver')),
    ('wheels_mesh_gold', 'wheels', 'Kruisspaak · goud', 2400, S(6, 0, 3), lambda: wheel_set('mesh', 'gold', caliper='red')),
    ('wheels_mesh_silver', 'wheels', 'Kruisspaak · zilver', 2100, S(6, 0, 3), lambda: wheel_set('mesh', 'silver', 'chrome')),
    ('wheels_multi10_silver', 'wheels', 'Multispaak 10 · zilver', 1400, S(4, 1, 3), lambda: wheel_set('multi', 'silver')),
    ('wheels_mono7_bronze', 'wheels', 'Monoblock · brons', 2800, S(7, 1, 5), lambda: wheel_set('mono7', 'bronze', caliper='yellow')),
    ('wheels_fan_white', 'wheels', 'Turbo Fan · wit', 1900, S(3, 4, 2), lambda: wheel_set('fan', 'black', caliper='red')),
    ('wheels_dish_chrome', 'wheels', 'Deep Dish · chroom', 2600, S(5, -1, 2), lambda: wheel_set('dish', 'black', 'chrome')),
    ('wheels_aero_carbon', 'wheels', 'Aero disc · carbon', 3400, S(4, 7, 4), lambda: wheel_set('aero', 'carbon', 'red')),
    ('wheels_centerlock_black', 'wheels', 'Centerlock · satijnzwart', 3100, S(6, 1, 4), lambda: wheel_set('centerlock', 'matte_black', 'red')),
    ('wheels_offroad', 'wheels', 'Offroad + noppenbanden', 1500, S(10, -8, -2), lambda: wheel_set('offroad', 'white', caliper='disc')),
    # spoilers
    ('spoiler_lip', 'spoiler', 'Lip spoiler · carbon', 450, S(2, 1, 0), lambda: {'Spoiler': lip_spoiler()}),
    ('spoiler_ducktail', 'spoiler', 'Ducktail', 700, S(4, 0, 0), lambda: {'Spoiler': ducktail()}),
    ('spoiler_ducktail_carbon', 'spoiler', 'Ducktail · carbon', 1000, S(4, 0, 1), lambda: {'Spoiler': ducktail('carbon')}),
    ('spoiler_popup', 'spoiler', 'Pop-up spoiler', 1100, S(5, 0, 0), lambda: {'Spoiler': popup_spoiler()}),
    ('spoiler_whaletail', 'spoiler', 'Whale tail', 1200, S(6, -1, 0), lambda: {'Spoiler': whaletail()}),
    ('spoiler_gtwing', 'spoiler', 'GT-vleugel · carbon', 2200, S(10, -3, 0), lambda: {'Spoiler': gt_wing('carbon', 16, chord=12)}),
    ('spoiler_swanneck', 'spoiler', 'Swan neck-vleugel', 2900, S(12, -3, 0), lambda: {'Spoiler': gt_wing('carbon', 17, swan=True)}),
    ('spoiler_timeattack', 'spoiler', 'Time Attack-vleugel', 4200, S(16, -6, 0), lambda: {'Spoiler': time_attack()}),
    # voorkant
    ('front_lip_carbon', 'front', 'Frontlip · carbon', 600, S(2, 1, 0), lambda: {'Front': front_lip()}),
    ('front_lip_paint', 'front', 'Frontlip · in lakkleur', 500, S(2, 1, 0), lambda: {'Front': front_lip('paint')}),
    ('front_splitter_race', 'front', 'Race-splitter', 1500, S(6, -1, 0), lambda: {'Front': race_splitter()}),
    ('front_towhook', 'front', 'Frontlip + sleeplus', 900, S(2, 1, 0), lambda: {'Front': front_lip() + tow_hook()}),
    ('front_canards', 'front', 'Canards', 800, S(4, -1, 0), lambda: {'Front': canards() + front_lip()}),
    # sideskirts
    ('skirts_paint', 'skirts', 'Sideskirts · in lakkleur', 650, S(1, 1, 0), lambda: {'Skirts': skirts('paint')}),
    ('skirts_carbon', 'skirts', 'Sideskirts · carbon', 1100, S(2, 1, 0), lambda: {'Skirts': skirts('carbon', 43.4)}),
    ('skirts_race', 'skirts', 'Race-skirts met winglets', 1500, S(4, 0, 0), lambda: {'Skirts': skirts('carbon', 43.4, True)}),
    # diffuser
    ('diffuser_street', 'rear', 'Diffuser · street', 700, S(2, 1, 0), lambda: {'Diffuser': diffuser()}),
    ('diffuser_race', 'rear', 'Diffuser · race', 1600, S(6, 0, 0), lambda: {'Diffuser': diffuser(30, -82, -107.5, 6, 4.2)}),
    ('diffuser_gloss', 'rear', 'Diffuser · hoogglans zwart', 900, S(3, 1, 0), lambda: {'Diffuser': diffuser(27, -84, -105, 4, 3.0, 'black')}),
    # uitlaten
    ('diffuser_rainlight', 'rear', 'Race-diffuser + regenlicht', 2000, S(6, 0, 0), lambda: {'Diffuser': rain_light()}),
    ('exhaust_dual_chrome', 'exhaust', 'Dubbele uitlaat · chroom', 600, S(0, 2, 3), lambda: {'Exhaust': exhaust('dual')}),
    ('exhaust_quad', 'exhaust', 'Vierdubbele uitlaat', 1100, S(0, 3, 5), lambda: {'Exhaust': exhaust('quad', 'gunmetal')}),
    ('exhaust_center', 'exhaust', 'Center-exit', 1300, S(0, 3, 6), lambda: {'Exhaust': exhaust('center', 'silver')}),
    ('exhaust_titanium', 'exhaust', 'Titanium race-uitlaat', 1900, S(0, 4, 7), lambda: {'Exhaust': exhaust('titanium', 'titanium')}),
    # dak
    ('roof_scoop', 'roof', 'Luchthapper', 900, S(0, 2, 3), lambda: {'Roof': roof_scoop()}),
    ('roof_rack', 'roof', 'Dakdragers', 350, S(0, -3, -1), lambda: {'Roof': roof_rack()}),
    ('roof_box', 'roof', 'Dakkoffer', 650, S(0, -7, -3), lambda: {'Roof': roof_box()}),
    ('roof_lightbar', 'roof', 'Lightbar', 750, S(0, -2, 0), lambda: {'Roof': light_bar()}),
    ('roof_vortex', 'roof', 'Vortex-generatoren', 600, S(1, 0, 0), lambda: {'Roof': vortex_generators()}),
    ('roof_sharkfin', 'roof', 'Shark fin-antenne', 200, S(0, 0, 0), lambda: {'Roof': shark_fin()}),
    # spiegels
    ('mirrors_carbon', 'mirrors', 'Spiegelkappen · carbon', 480, S(0, 1, 1), lambda: {'Mirrors': mirror_caps('carbon')}),
    ('mirrors_chrome', 'mirrors', 'Spiegelkappen · chroom', 420, S(0, 0, 0), lambda: {'Mirrors': mirror_caps('chrome')}),
    ('mirrors_black', 'mirrors', 'Spiegelkappen · hoogglans zwart', 300, S(0, 0, 0), lambda: {'Mirrors': mirror_caps('black')}),
    # striping
    ('decal_stripes_white', 'decal', 'Racestrepen · wit', 350, S(), lambda: {'Decal': stripes('white', 3.5, 9.5)}),
    ('decal_stripes_black', 'decal', 'Racestrepen · zwart', 350, S(), lambda: {'Decal': stripes('black', 3.5, 9.5)}),
    ('decal_center_red', 'decal', 'Middenstreep · rood', 300, S(), lambda: {'Decal': stripes('red', 0, 5.0)}),
    ('decal_side_white', 'decal', 'Zijbelijning · wit', 280, S(), lambda: {'Decal': side_band('white')}),
    ('decal_side_gold', 'decal', 'Zijbelijning · goud', 380, S(), lambda: {'Decal': side_band('gold')}),
    ('decal_checker_hood', 'decal', 'Dambord-motorkap', 450, S(), lambda: {'Decal': checker_hood()}),
    ('decal_twotone', 'decal', 'Tweekleur (onderkant)', 650, S(), lambda: {'Decal': two_tone()}),
    ('decal_roundel', 'decal', 'Startnummer-rondjes', 250, S(), lambda: {'Decal': door_roundel()}),
    # verlaging (geen mesh: een markering die Unity leest; drop in meter)
    ('stance_lowered', 'stance', 'Verlaagd (-30 mm)', 800, S(4, 1, 0), lambda: {'SF_stance_-0.0014': []}),
    ('stance_track', 'stance', 'Trackverlaging (-50 mm)', 1600, S(7, 2, 0), lambda: {'SF_stance_-0.0024': []}),
    ('stance_lifted', 'stance', 'Verhoogd (+40 mm)', 600, S(-3, -2, 0), lambda: {'SF_stance_0.0019': []}),
    # ruittint (markering: kleur + dekking)
    ('tint_light', 'tint', 'Ruittint · licht', 200, S(), lambda: {'SF_tint_1A1E24_0.78': []}),
    ('tint_dark', 'tint', 'Ruittint · donker', 300, S(), lambda: {'SF_tint_050607_0.96': []}),
    ('tint_blue', 'tint', 'Ruittint · blauw', 350, S(), lambda: {'SF_tint_0E2A55_0.82': []}),
]


def export(key, groups):
    sc = trimesh.Scene()
    for name, items in groups.items():
        if not items:
            # lege markering: een piepklein onzichtbaar driehoekje met de naam (Unity leest de naam)
            m = trimesh.Trimesh([[0, 0, 0], [1e-6, 0, 0], [0, 1e-6, 0]], [[0, 1, 2]], process=False)
            m.visual = trimesh.visual.TextureVisuals(material=M('marker', (0, 0, 0), alpha=0.0))
            sc.add_geometry(m, geom_name=name, node_name=name)
            continue
        by_mat = {}
        for m, mk in items:
            by_mat.setdefault(mk, []).append(m)
        for mk, ms in by_mat.items():
            m = trimesh.util.concatenate(ms)
            m.vertices = m.vertices * MM
            # harde randen scherp, gebogen vlakken glad (anders rekent Unity rare schaduwen uit)
            m = trimesh.graph.smooth_shade(m, angle=math.radians(35))
            m.visual = trimesh.visual.TextureVisuals(material=MAT[mk])
            sc.add_geometry(m, geom_name=f'{name}_{mk}', node_name=f'{name}_{mk}')
    sc.export(os.path.join(OUT, f'{key}.glb'), include_normals=True)
    return sum(len(g.faces) for g in sc.geometry.values())


if __name__ == '__main__':
    only = sys.argv[3:] or None
    catalog = {}
    for key, slot, name, price, stats, build in PARTS:
        if only and key not in only:
            continue
        tris = export(key, build())
        catalog[key] = {'slot': slot, 'name': name, 'price': price, 'compatibleModelIds': ['car_porsche'],
                        'statModifiers': stats, 'assetKey': key}
        print(f'{key:26s} {tris:7d} driehoeken')
    if not only:
        json.dump(catalog, open(os.path.join(OUT, 'parts.json'), 'w'), indent=1, ensure_ascii=False)
