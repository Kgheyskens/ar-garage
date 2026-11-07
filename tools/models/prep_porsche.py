"""Maakt van de Sketchfab-Porsche (glTF) een lichte overlay die exact op Kay's print past.
- verwijdert de grondplaat en de transparante 'coat'-laag (dubbele carrosserie)
- decimeert met behoud van randen (~650k -> ~200k driehoeken)
- schaalt op de wielbasis van de print, wielen op de grond, voorkant +Z (glTF), midden tussen de wielen
- groepeert in nodes: Paint (lak, kleur wisselbaar), Body (rest), Glass, Wheels_Front, Wheels_Rear
Gebruik: python prep_porsche.py scene.gltf out.glb"""
import sys, json, copy
import numpy as np
import trimesh
import pyfqmr

src, out = sys.argv[1], sys.argv[2]

# textures zitten niet mee; materialen worden hieronder toch opnieuw gezet
g = json.load(open(src))
g['images'] = []; g['textures'] = []; g.pop('samplers', None)
for m in g['materials']:
    for k in list(m.get('pbrMetallicRoughness', {})):
        if 'Texture' in k: del m['pbrMetallicRoughness'][k]
    for k in ('normalTexture', 'emissiveTexture', 'occlusionTexture'): m.pop(k, None)
tmp = src.replace('.gltf', '_notex.gltf')
json.dump(g, open(tmp, 'w'))
scene = trimesh.load(tmp, force='scene')

# ---- doelmaten van de print (Unity-coördinaten, meter) uit tools/print/porsche_print.obj
PRINT_AXLE_REAR, PRINT_AXLE_FRONT = -0.06102, 0.05848

# ---- materialen (PBR): kleur, metallic, roughness, alpha
MATS = {
    'paint':        ((0.75, 0.05, 0.05, 1), 0.6, 0.25),
    'full_black':   ((0.02, 0.02, 0.02, 1), 0.0, 0.6),
    'plastic':      ((0.03, 0.03, 0.03, 1), 0.0, 0.5),
    'silver':       ((0.70, 0.70, 0.72, 1), 1.0, 0.25),
    'rubber':       ((0.02, 0.02, 0.02, 1), 0.0, 0.9),
    'rim':          ((0.55, 0.55, 0.57, 1), 1.0, 0.3),   # Material.001 = velgkern
    'window':       ((0.02, 0.03, 0.04, 0.85), 0.0, 0.05),
    'glass':        ((0.80, 0.85, 0.90, 0.35), 0.0, 0.05),
    'lights':       ((1.00, 1.00, 1.00, 0.5), 0.0, 0.1),
    'taillight':    ((0.55, 0.02, 0.02, 1), 0.0, 0.2),
    'license':      ((0.90, 0.90, 0.90, 1), 0.0, 0.6),
    'logo':         ((0.80, 0.65, 0.20, 1), 1.0, 0.3),
}
RENAME = {'Material.001': 'rim', 'tex_shiny': 'taillight'}
SKIP_NODES = {'Plane_0'}          # grondplaat
SKIP_MATS = {'coat', 'Material'}  # transparante dubbele lak, grondplaat

def group(node, mat):
    if node.startswith('Cylinder.001'): return 'Wheels_Front'
    if node.startswith('Cylinder.000'): return 'Wheels_Rear'
    if mat == 'paint': return 'Paint'
    if mat in ('window', 'glass', 'lights'): return 'Glass'
    return 'Body'

parts = {}
for node in scene.graph.nodes_geometry:
    T, gname = scene.graph[node]
    m = scene.geometry[gname]
    mat = getattr(m.visual.material, 'name', '?')
    mat = RENAME.get(mat, mat)
    if node in SKIP_NODES or mat in SKIP_MATS: continue
    v = trimesh.transform_points(m.vertices, T)
    f = m.faces
    if len(f) > 3000:  # kleine meshes (logo, nummerplaat) niet aanraken
        # zichtbare carrosserie voorzichtig, de rest (interieur, velgen, onderkant) sterker
        keep = 0.5 if mat in ('paint', 'window', 'full_black') else 0.3
        fs = pyfqmr.Simplify(); fs.setMesh(v, f)
        fs.simplify_mesh(target_count=int(len(f) * keep), aggressiveness=5, preserve_border=True, verbose=False)
        v, f, _ = fs.getMesh()
    parts.setdefault((group(node, mat), mat), []).append((v, f))

# ---- uitlijnen: wielbasis van de banden
def bounds(key):
    vs = np.vstack([v for (gk, mk), lst in parts.items() if gk == key and mk == 'rubber' for v, _ in lst])
    return vs.min(0), vs.max(0)
fmin, fmax = bounds('Wheels_Front'); rmin, rmax = bounds('Wheels_Rear')
zf, zr = (fmin[2] + fmax[2]) / 2, (rmin[2] + rmax[2]) / 2
ground = min(fmin[1], rmin[1])
xc = (min(fmin[0], rmin[0]) + max(fmax[0], rmax[0])) / 2
s = (PRINT_AXLE_FRONT - PRINT_AXLE_REAR) / (zf - zr)
mid_t = (PRINT_AXLE_FRONT + PRINT_AXLE_REAR) / 2
def xf(v):
    o = (v - [xc, ground, (zf + zr) / 2]) * s
    o[:, 2] += mid_t
    return o
print(f'schaal {s:.5f}  wielbasis model {zf-zr:.3f} m -> {(zf-zr)*s*1000:.1f} mm')

# ---- glTF-scene opbouwen: één node per groep, één primitive per materiaal
out_scene = trimesh.Scene()
allv = []
tot = 0
for (grp, mat), lst in sorted(parts.items()):
    vs, fs, off = [], [], 0
    for v, f in lst:
        vs.append(xf(v)); fs.append(f + off); off += len(v)
    mesh = trimesh.Trimesh(np.vstack(vs), np.vstack(fs), process=False)
    col, met, rough = MATS[mat]
    pbr = trimesh.visual.material.PBRMaterial(
        name=mat, baseColorFactor=[int(c * 255) for c in col], metallicFactor=met, roughnessFactor=rough,
        alphaMode='BLEND' if col[3] < 1 else 'OPAQUE', doubleSided=mat in ('glass', 'window', 'lights'))
    mesh.visual = trimesh.visual.TextureVisuals(material=pbr)
    out_scene.add_geometry(mesh, geom_name=f'{grp}_{mat}', node_name=f'{grp}_{mat}')
    allv.append(mesh.vertices); tot += len(mesh.faces)

A = np.vstack(allv)
print('driehoeken', tot, '| bbox mm', (A.min(0) * 1000).round(1), (A.max(0) * 1000).round(1))
out_scene.export(out)
np.save(out.replace('.glb', '_preview.npy'), A)
