"""Punten uit gcode -> rechtgezette voxelvorm -> mesh (marching cubes).
Gebruik: python pts2mesh.py body_pts.npy outdir"""
import sys
import numpy as np
from scipy import ndimage
from skimage import measure

P = np.load(sys.argv[1]).astype(np.float64)
out = sys.argv[2]
V = 0.35  # voxelgrootte in mm

# 1) rechtzetten in XY met PCA: lengte langs X
xy = P[:, :2]
c = xy.mean(0)
cov = np.cov((xy - c)[::20].T)
w, vecs = np.linalg.eigh(cov)
ax = vecs[:, np.argmax(w)]
ang = np.arctan2(ax[1], ax[0])
R = np.array([[np.cos(-ang), -np.sin(-ang)], [np.sin(-ang), np.cos(-ang)]])
xy2 = (xy - c) @ R.T
Q = np.column_stack([xy2, P[:, 2]])
Q[:, 0] -= (Q[:, 0].max() + Q[:, 0].min()) / 2
Q[:, 1] -= (Q[:, 1].max() + Q[:, 1].min()) / 2
print('rotatie', np.degrees(ang).round(2), 'afmetingen', (Q.max(0) - Q.min(0)).round(1))

# 2) voxeliseren
mn = Q.min(0) - 3
idx = np.floor((Q - mn) / V).astype(int)
shape = idx.max(0) + 4
occ = np.zeros(shape, bool)
occ[idx[:, 0], idx[:, 1], idx[:, 2]] = True
occ = ndimage.binary_dilation(occ, iterations=1)

# 3) buitenkant bepalen: bodem dichtmaken, kleine gaten sluiten, dan alles wat niet 'buiten' is = vast
foot = occ.any(axis=2)
foot = ndimage.binary_fill_holes(foot)
cap = occ.copy()
z0 = int((0 - mn[2]) / V) + 1
cap[:, :, max(z0 - 1, 0):z0 + 2] |= foot[:, :, None]
ball = ndimage.generate_binary_structure(3, 1)
closed = ndimage.binary_closing(cap, structure=ball, iterations=6)
outside = ~closed
lab, n = ndimage.label(outside)
border = set(np.unique(np.concatenate([lab[0].ravel(), lab[-1].ravel(), lab[:, 0].ravel(), lab[:, -1].ravel(),
                                       lab[:, :, 0].ravel(), lab[:, :, -1].ravel()])))
border.discard(0)
real_out = np.isin(lab, list(border))
solid = ~real_out
# de sluiting heeft de buitenkant ~2 mm 'opgeblazen': met dezelfde stap weer krimpen
solid = ndimage.binary_erosion(solid, structure=ball, iterations=6) | occ
# bodemplaat: de open onderkant dichtmaken (de echte auto heeft een bodemplaat), dan de holte vullen
rim = ndimage.binary_fill_holes(ndimage.binary_closing(occ[:, :, max(z0 - 1, 0):z0 + 4].any(axis=2), iterations=3))
solid[:, :, max(z0 - 1, 0):z0 + 3] |= rim[:, :, None]
solid = ndimage.binary_fill_holes(solid)
print('vaste voxels', int(solid.sum()))

# 4) mesh
verts, faces, normals, _ = measure.marching_cubes(np.pad(solid, 1).astype(np.float32), 0.5)
verts = (verts - 1) * V + mn
np.save(f'{out}/body_verts.npy', verts)
np.save(f'{out}/body_faces.npy', faces)
np.save(f'{out}/body_solid.npy', np.packbits(solid))
np.save(f'{out}/body_grid.npy', np.array([*mn, V, *solid.shape]))
print('mesh', len(verts), 'vertices', len(faces), 'driehoeken; bbox', verts.min(0).round(1), verts.max(0).round(1))
