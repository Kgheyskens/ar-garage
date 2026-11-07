"""Leest een PrusaSlicer-gcode en geeft de punten van alle modelextrusies (geen support/brim).
Gebruik: python gcode2pts.py in.gcode out.npy [step_mm]"""
import re, sys
import numpy as np

src, out = sys.argv[1], sys.argv[2]
step = float(sys.argv[3]) if len(sys.argv) > 3 else 0.25
SKIP = ('Support material', 'Support material interface', 'Skirt/Brim', 'Custom', 'Wipe tower')

x = y = z = 0.0
typ = ''
rel_e = True
pts = []
num = re.compile(r'([XYZEF])(-?\d*\.?\d+)')
with open(src, 'r', errors='ignore') as fh:
    for line in fh:
        if line.startswith(';TYPE:'):
            typ = line[6:].strip()
            continue
        if line.startswith('M83'):
            rel_e = True
        elif line.startswith('M82'):
            rel_e = False
        if not (line.startswith('G1 ') or line.startswith('G0 ')):
            continue
        code = line.split(';', 1)[0]
        vals = dict(num.findall(code))
        nx = float(vals['X']) if 'X' in vals else x
        ny = float(vals['Y']) if 'Y' in vals else y
        nz = float(vals['Z']) if 'Z' in vals else z
        e = float(vals['E']) if 'E' in vals else 0.0
        if e > 0 and typ not in SKIP and (nx != x or ny != y):
            L = ((nx - x) ** 2 + (ny - y) ** 2) ** 0.5
            n = max(1, int(L / step))
            t = np.linspace(0, 1, n + 1)
            pts.append(np.stack([x + (nx - x) * t, y + (ny - y) * t, np.full_like(t, nz)], 1))
        x, y, z = nx, ny, nz

P = np.concatenate(pts).astype(np.float32)
np.save(out, P)
print(len(P), 'punten; bbox', P.min(0).round(1), P.max(0).round(1))
