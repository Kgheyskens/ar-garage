"""Voegt UV's (box-projectie, 1 UV = 8 mm) toe aan meshes zonder TEXCOORD_0 in een .glb.
Nodig voor glitter op de lak: de lak van car_porsche.glb had geen UV's, dus de schilfertextuur
kon nergens 'vastgrijpen' en de lak bleef egaal.
Gebruik: python add_uvs.py in.glb uit.glb [materiaalnaam ...]   (zonder namen: alle meshes zonder UV's)"""
import json, struct, sys
import numpy as np

src, out, names = sys.argv[1], sys.argv[2], set(sys.argv[3:])
data = open(src, 'rb').read()
jl = struct.unpack('<I', data[12:16])[0]
j = json.loads(data[20:20 + jl])
bin_off = 20 + jl + 8
bl = struct.unpack('<I', data[20 + jl:24 + jl])[0]
blob = bytearray(data[bin_off:bin_off + bl])
CT = {5126: np.float32, 5125: np.uint32, 5123: np.uint16, 5121: np.uint8}
NC = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}

def read(ai):
    a = j['accessors'][ai]; bv = j['bufferViews'][a['bufferView']]
    off = bv.get('byteOffset', 0) + a.get('byteOffset', 0)
    dt = CT[a['componentType']]; n = NC[a['type']]
    stride = bv.get('byteStride', 0) or np.dtype(dt).itemsize * n
    raw = np.frombuffer(bytes(blob), dtype=np.uint8, count=stride * (a['count'] - 1) + np.dtype(dt).itemsize * n, offset=off)
    arr = np.lib.stride_tricks.as_strided(raw, shape=(a['count'], np.dtype(dt).itemsize * n), strides=(stride, 1))
    return np.frombuffer(arr.copy().tobytes(), dtype=dt).reshape(a['count'], n)

added = 0
for mesh in j['meshes']:
    for p in mesh['primitives']:
        if 'TEXCOORD_0' in p['attributes']: continue
        mat = j['materials'][p['material']]['name'] if 'material' in p else ''
        if names and mat not in names: continue
        pos = read(p['attributes']['POSITION']).astype(np.float64)
        idx = read(p['indices']).reshape(-1).astype(np.int64) if 'indices' in p else np.arange(len(pos))
        tri = idx.reshape(-1, 3)
        fn = np.cross(pos[tri[:, 1]] - pos[tri[:, 0]], pos[tri[:, 2]] - pos[tri[:, 0]])
        vn = np.zeros_like(pos)
        for k in range(3): np.add.at(vn, tri[:, k], fn)
        ax = np.abs(vn).argmax(1)
        v = pos / 0.008
        uv = np.where(ax[:, None] == 0, v[:, [2, 1]], np.where(ax[:, None] == 1, v[:, [0, 2]], v[:, [0, 1]])).astype(np.float32)
        while len(blob) % 4: blob.append(0)
        off = len(blob); blob.extend(uv.tobytes())
        j['bufferViews'].append({'buffer': 0, 'byteOffset': off, 'byteLength': uv.nbytes, 'target': 34962})
        j['accessors'].append({'bufferView': len(j['bufferViews']) - 1, 'componentType': 5126, 'count': len(uv), 'type': 'VEC2',
                               'min': uv.min(0).tolist(), 'max': uv.max(0).tolist()})
        p['attributes']['TEXCOORD_0'] = len(j['accessors']) - 1
        added += 1
        print('UV toegevoegd:', mesh.get('name'), mat, len(uv), 'vertices')
while len(blob) % 4: blob.append(0)
j['buffers'][0]['byteLength'] = len(blob)
js = json.dumps(j, separators=(',', ':')).encode()
while len(js) % 4: js += b' '
with open(out, 'wb') as f:
    f.write(struct.pack('<III', 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(blob)))
    f.write(struct.pack('<II', len(js), 0x4E4F534A)); f.write(js)
    f.write(struct.pack('<II', len(blob), 0x004E4942)); f.write(blob)
print(added, 'mesh(es) aangepast →', out)
