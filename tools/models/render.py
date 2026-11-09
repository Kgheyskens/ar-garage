"""Mooie preview met pyrender (PBR). python render.py out.png PAINTHEX view1,view2 car.glb [parts.glb ...]
views: yaw:pitch:dist (graden, mm), bv. 210:-20:420"""
import os, sys, math
os.environ['PYOPENGL_PLATFORM'] = 'osmesa'
import numpy as np, trimesh, pyrender
from PIL import Image

out, paint_hex, views, car, parts = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4], sys.argv[5:]
paint = [int(paint_hex[i:i + 2], 16) / 255 for i in (0, 2, 4)] + [1]
has_wheels = any('wheels_' in p for p in parts)

scene = pyrender.Scene(bg_color=[0, 0, 0, 0] if os.environ.get('CUTOUT') else [0.93, 0.93, 0.95, 1], ambient_light=[0.35, 0.35, 0.37])


def add(path, skip=()):
    sc = trimesh.load(path, force='scene')
    for n in sc.graph.nodes_geometry:
        if n.startswith(skip) or n.startswith('SF_'):
            continue
        T, g = sc.graph[n]
        m = sc.geometry[g].copy()
        mat = m.visual.material
        name = getattr(mat, 'name', '') or ''
        base = list(np.array(mat.baseColorFactor) / 255) if getattr(mat, 'baseColorFactor', None) is not None else [.7, .7, .7, 1]
        if name == 'paint':
            base = paint
        pm = pyrender.MetallicRoughnessMaterial(
            baseColorFactor=base, metallicFactor=float(mat.metallicFactor if mat.metallicFactor is not None else 0),
            roughnessFactor=float(mat.roughnessFactor if mat.roughnessFactor is not None else 0.5),
            alphaMode='BLEND' if base[3] < 0.99 else 'OPAQUE', doubleSided=True,
            emissiveFactor=mat.emissiveFactor if getattr(mat, 'emissiveFactor', None) is not None else None)
        m.apply_scale(1000)
        scene.add(pyrender.Mesh.from_trimesh(m, material=pm, smooth=True), pose=T @ np.diag([1, 1, 1, 1]) if False else _scaled(T))


def _scaled(T):
    S = T.copy(); S[:3, 3] *= 1000
    return S


add(car, ('Wheels_',) if has_wheels else ())
for p in parts:
    add(p)

# grond
g = trimesh.creation.box(extents=[600, 0.5, 600]); g.apply_translation([0, -0.3, 0])
if not os.environ.get('CUTOUT'): scene.add(pyrender.Mesh.from_trimesh(g, material=pyrender.MetallicRoughnessMaterial(baseColorFactor=[0.85, 0.85, 0.87, 1], roughnessFactor=0.9)))

for d, inten in (([-0.4, -1, -0.5], 3.5), ([0.6, -0.5, 0.7], 1.6), ([0.3, -0.2, -0.9], 1.2)):
    d = np.array(d) / np.linalg.norm(d)
    z = -d; x = np.cross([0, 1, 0], z); x /= np.linalg.norm(x); y = np.cross(z, x)
    P = np.eye(4); P[:3, 0], P[:3, 1], P[:3, 2] = x, y, z
    scene.add(pyrender.DirectionalLight(color=[1, 1, 1], intensity=inten), pose=P)

cam = pyrender.PerspectiveCamera(yfov=math.radians(30))
cam_node = scene.add(cam)
r = pyrender.OffscreenRenderer(800, 520)
imgs = []
for v in views.split(','):
    yaw, pitch, dist = (float(t) for t in v.split(':'))
    target = np.array([float(t) for t in os.environ['TARGET'].split(',')]) if os.environ.get('TARGET') else (np.array([0, 25, 0]) if dist > 250 else np.array([0, 40, -85]))
    a, b = math.radians(yaw), math.radians(pitch)
    eye = target + dist * np.array([math.sin(a) * math.cos(b), -math.sin(b), math.cos(a) * math.cos(b)])
    z = eye - target; z /= np.linalg.norm(z)
    x = np.cross([0, 1, 0], z); x /= np.linalg.norm(x); y = np.cross(z, x)
    P = np.eye(4); P[:3, 0], P[:3, 1], P[:3, 2], P[:3, 3] = x, y, z, eye
    scene.set_pose(cam_node, P)
    c, _ = r.render(scene, flags=pyrender.RenderFlags.SHADOWS_DIRECTIONAL | (pyrender.RenderFlags.RGBA if os.environ.get('CUTOUT') else 0))
    if os.environ.get('CUTOUT'):
        c = np.dstack([c[..., :3], ((_ > 0) * 255).astype(np.uint8)])   # alles zonder diepte = transparant
    imgs.append(Image.fromarray(c))
W = 800 * min(2, len(imgs)); H = 520 * ((len(imgs) + 1) // 2)
sheet = Image.new('RGBA' if os.environ.get('CUTOUT') else 'RGB', (W, H))
for i, im in enumerate(imgs):
    sheet.paste(im, ((i % 2) * 800, (i // 2) * 520))
sheet.save(out)
