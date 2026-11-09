"""Maakt een zwaar auto-model lichter voor de gsm:
- binnenkant en motor weg (zie je in AR/race nauwelijks, maar ze zijn de helft van de driehoeken)
- alle stukjes met hetzelfde materiaal samengevoegd tot één mesh (1240 meshes → ~20 = veel minder draw calls)
- texturen blijven (max. grootte bepaald door gltf2glb.py)
Gebruik: python simplify_car.py in.glb uit.glb woord1,woord2,...   (materialen met die woorden gaan weg)"""
import sys, collections
import numpy as np
import trimesh

src, out, drop = sys.argv[1], sys.argv[2], [w.lower() for w in sys.argv[3].split(',') if w]
sc = trimesh.load(src, force='scene')
groups = collections.OrderedDict()
removed = 0
for node in sc.graph.nodes_geometry:
    T, g = sc.graph[node]
    m = sc.geometry[g]
    mat = getattr(m.visual, 'material', None)
    name = (getattr(mat, 'name', '') or '').lower()
    if any(w in name for w in drop):
        removed += len(m.faces)
        continue
    m = m.copy()
    m.apply_transform(T)
    groups.setdefault(id(mat), []).append(m)

new = trimesh.Scene()
for i, ms in enumerate(groups.values()):
    merged = trimesh.util.concatenate(ms) if len(ms) > 1 else ms[0]
    name = getattr(getattr(merged.visual, 'material', None), 'name', None) or f'part_{i}'
    new.add_geometry(merged, geom_name=name, node_name=name)
new.export(out)
tris = sum(len(g.faces) for g in new.geometry.values())
print(f'{out}: {len(new.geometry)} meshes, {tris} driehoeken ({removed} weggehaald)')
