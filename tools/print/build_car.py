"""Bouwt de volledige auto (carrosserie + 4 banden) als OBJ voor de Vuforia Model Target Generator en Unity.
Uitvoer in METER, Y omhoog, voorkant van de auto naar +Z, oorsprong = midden van de auto op de grond."""
import sys
import numpy as np
from scipy import ndimage
from skimage import measure

d = sys.argv[1]
out = sys.argv[2]
g = np.load(f'{d}/body_grid.npy'); mn = g[:3]; V = g[3]; shp = tuple(int(v) for v in g[4:])
solid = np.unpackbits(np.load(f'{d}/body_solid.npy'))[:np.prod(shp)].reshape(shp).astype(bool)

# ---- carrosserie: printlagen wat gladmaken, dan mesh op ~0.7 mm resolutie
f = ndimage.gaussian_filter(solid.astype(np.float32), sigma=1.0)
bv, bf, _, _ = measure.marching_cubes(np.pad(f, 2), 0.5, step_size=2)
bv = (bv - 2) * V + mn

# ---- wielen: posities uit de as-gaten, maten uit de gcode van de banden
R_TIRE, W_TIRE = 15.5, 15.0
AXLE_X = (-58.65, 60.85)
AXLE_Z = 7.4
ymin_grid, ymax_grid = mn[1], mn[1] + shp[1] * V
face_depth = {('L', -58.65): 17.8, ('L', 60.85): 18.2, ('R', -58.65): 16.1, ('R', 60.85): 15.7}

def cylinder(cx, cz, y0, y1, r, seg=72):
    a = np.linspace(0, 2 * np.pi, seg, endpoint=False)
    ring = np.stack([cx + r * np.cos(a), np.zeros(seg), cz + r * np.sin(a)], 1)
    v0 = ring.copy(); v0[:, 1] = y0
    v1 = ring.copy(); v1[:, 1] = y1
    verts = np.vstack([v0, v1, [[cx, y0, cz], [cx, y1, cz]]])
    faces = []
    for i in range(seg):
        j = (i + 1) % seg
        faces += [[i, j, seg + j], [i, seg + j, seg + i]]          # mantel
        faces += [[2 * seg, j, i], [2 * seg + 1, seg + i, seg + j]]  # zijkanten
    return verts, np.array(faces)

parts = [(bv, bf)]
for side in ('L', 'R'):
    for ax in AXLE_X:
        dep = face_depth[(side, ax)]
        if side == 'L':
            y_in = ymin_grid + dep
            y_out = y_in - W_TIRE
        else:
            y_in = ymax_grid - dep
            y_out = y_in + W_TIRE
        parts.append(cylinder(ax, AXLE_Z, min(y_in, y_out), max(y_in, y_out), R_TIRE))
        print(f'wiel {side} x={ax:+.1f}: y {y_in:+.1f} .. {y_out:+.1f}')

# ---- samenvoegen
verts, faces, off = [], [], 0
for v, fc in parts:
    verts.append(v); faces.append(fc + off); off += len(v)
V3 = np.vstack(verts); F = np.vstack(faces)

# ---- naar Unity/Vuforia-assen: X = -y (OBJ is rechtshandig; Unity spiegelt X bij import), Y = omhoog, Z = voorkant
ground = AXLE_Z - R_TIRE
O = np.column_stack([-V3[:, 1], V3[:, 2] - ground, -V3[:, 0]]) / 1000.0
O[:, 0] -= (O[:, 0].max() + O[:, 0].min()) / 2
O[:, 2] -= (O[:, 2].max() + O[:, 2].min()) / 2
size = (O.max(0) - O.min(0)) * 1000
print('afmetingen (mm) breed x hoog x lang:', size.round(1), '| driehoeken:', len(F))

with open(out, 'w') as fh:
    fh.write('# StreetForge - Porsche 911 print (gereconstrueerd uit gcode), eenheid: meter\n')
    fh.write('# Y omhoog, voorkant naar +Z, oorsprong = midden op de grond\n')
    fh.write('o porsche_print\n')
    for v in O:
        fh.write(f'v {v[0]:.6f} {v[1]:.6f} {v[2]:.6f}\n')
    for t in F:
        # na de spiegeling (X = -y) moet de volgorde om, anders wijzen de normalen naar binnen
        fh.write(f'f {t[0]+1} {t[2]+1} {t[1]+1}\n')
np.save(out.replace('.obj', '_verts.npy'), O)
np.save(out.replace('.obj', '_faces.npy'), F)
