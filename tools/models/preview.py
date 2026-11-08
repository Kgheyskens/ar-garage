"""Preview: auto + onderdelen, painter's algorithm met PIL. python preview.py car.glb out.png part1.glb part2.glb ..."""
import sys, numpy as np, trimesh
from PIL import Image, ImageDraw

car, out, parts = sys.argv[1], sys.argv[2], sys.argv[3:]
PAINT = np.array([0.12, 0.25, 0.6])


def load(path, skip_prefix=()):
    sc = trimesh.load(path, force='scene')
    tris, cols = [], []
    for n in sc.graph.nodes_geometry:
        if n.startswith(skip_prefix):
            continue
        T, g = sc.graph[n]
        m = sc.geometry[g]
        mat = m.visual.material
        name = getattr(mat, 'name', '') or ''
        c = np.array(mat.baseColorFactor[:3]) / 255 if getattr(mat, 'baseColorFactor', None) is not None else np.array([.7, .7, .7])
        a = mat.baseColorFactor[3] / 255 if getattr(mat, 'baseColorFactor', None) is not None else 1
        if a < 0.05:
            continue
        if name == 'paint':
            c = PAINT
        v = trimesh.transform_points(m.vertices, T)
        tris.append(v[m.faces]); cols.append(np.repeat(c[None], len(m.faces), 0))
    return tris, cols


has_wheels = any('wheels_' in p for p in parts)
T, C = load(car, ('Wheels_',) if has_wheels else ())
for p in parts:
    t, c = load(p); T += t; C += c
tri = np.vstack(T) * 1000; col = np.vstack(C)


def render(yaw, pitch, W=640, H=420, scale=2.6):
    cy, sy = np.cos(np.radians(yaw)), np.sin(np.radians(yaw)); cp, sp = np.cos(np.radians(pitch)), np.sin(np.radians(pitch))
    M = np.array([[1, 0, 0], [0, cp, -sp], [0, sp, cp]]) @ np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]])
    t = (tri - [0, 30, 0]) @ M.T
    n = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]); n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-12
    L = np.array([0.3, 0.7, -0.6]); L /= np.linalg.norm(L)
    sh = 0.3 + 0.7 * np.abs(n @ L)
    img = Image.new('RGB', (W, H), (235, 235, 238)); d = ImageDraw.Draw(img)
    order = np.argsort(-t[:, :, 2].mean(1))
    px = t[:, :, 0] * scale + W / 2; py = H / 2 - t[:, :, 1] * scale
    cc = (np.clip(col * sh[:, None], 0, 1) * 255).astype(int)
    for k in order:
        d.polygon([(px[k, 0], py[k, 0]), (px[k, 1], py[k, 1]), (px[k, 2], py[k, 2])], fill=tuple(cc[k]))
    return img


views = [render(90, 0), render(210, -20), render(330, -20), render(0, -89.9, scale=2.4)]
sheet = Image.new('RGB', (1280, 840))
for i, v in enumerate(views):
    sheet.paste(v, ((i % 2) * 640, (i // 2) * 420))
sheet.save(out)
