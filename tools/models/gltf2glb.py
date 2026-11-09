"""scene.gltf (+ scene.bin + textures/) → één .glb, met texturen verkleind tot max. 1024 px (gsm-vriendelijk).
Gebruik: python gltf2glb.py <map met scene.gltf> <uit.glb> [maxTextuur]"""
import io, json, os, struct, sys
from PIL import Image

src, out = sys.argv[1], sys.argv[2]
MAX = int(sys.argv[3]) if len(sys.argv) > 3 else 1024
g = json.load(open(os.path.join(src, 'scene.gltf')))

blob = bytearray()
def add(data):
    while len(blob) % 4: blob.append(0)
    off = len(blob); blob.extend(data); return off

# 1) bestaande buffers achter elkaar; bufferViews verschuiven
offsets = []
for b in g.get('buffers', []):
    data = open(os.path.join(src, b['uri']), 'rb').read()
    offsets.append(add(data))
for bv in g.get('bufferViews', []):
    bv['byteOffset'] = bv.get('byteOffset', 0) + offsets[bv.get('buffer', 0)]
    bv['buffer'] = 0
# 2) afbeeldingen inbakken (verkleind)
for img in g.get('images', []):
    if 'uri' not in img: continue
    path = os.path.join(src, img.pop('uri').replace('%20', ' '))
    im = Image.open(path)
    if max(im.size) > MAX:
        s = MAX / max(im.size); im = im.resize((max(1, int(im.width * s)), max(1, int(im.height * s))), Image.LANCZOS)
    buf = io.BytesIO()
    if path.lower().endswith(('.jpg', '.jpeg')):
        im.convert('RGB').save(buf, 'JPEG', quality=88); mime = 'image/jpeg'
    else:
        im.save(buf, 'PNG', optimize=True); mime = 'image/png'
    data = buf.getvalue()
    off = add(data)
    g['bufferViews'].append({'buffer': 0, 'byteOffset': off, 'byteLength': len(data)})
    img['bufferView'] = len(g['bufferViews']) - 1
    img['mimeType'] = mime
while len(blob) % 4: blob.append(0)
g['buffers'] = [{'byteLength': len(blob)}]

js = json.dumps(g, separators=(',', ':')).encode()
while len(js) % 4: js += b' '
with open(out, 'wb') as f:
    f.write(struct.pack('<III', 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(blob)))
    f.write(struct.pack('<II', len(js), 0x4E4F534A)); f.write(js)
    f.write(struct.pack('<II', len(blob), 0x004E4942)); f.write(blob)
print(out, round(os.path.getsize(out) / 1e6, 1), 'MB')
