"""يستخرج خامات مجسّم GLB (لون، اتجاهات السطح، خشونة ومعدن) بمقاسات يحتملها الهاتف."""
import io, json, struct, sys
from PIL import Image

glb, out = sys.argv[1], sys.argv[2].rstrip('/') + '/'
data = open(glb, 'rb').read()
size = struct.unpack('<I', data[12:16])[0]
doc = json.loads(data[20:20 + size])
offset = 20 + size
binary = data[offset + 8:offset + 8 + struct.unpack('<I', data[offset:offset + 4])[0]]
material = doc['materials'][0]
slots = {
    'officer_albedo.jpg': (material['pbrMetallicRoughness']['baseColorTexture']['index'], 2048),
    'officer_rm.jpg': (material['pbrMetallicRoughness'].get('metallicRoughnessTexture', {}).get('index'), 1024),
    'officer_normal.png': (material.get('normalTexture', {}).get('index'), 1024),
}
for name, (texture, edge) in slots.items():
    if texture is None:
        continue
    view = doc['bufferViews'][doc['images'][doc['textures'][texture]['source']]['bufferView']]
    start = view.get('byteOffset', 0)
    image = Image.open(io.BytesIO(binary[start:start + view['byteLength']])).convert('RGB').resize((edge, edge), Image.LANCZOS)
    image.save(out + name, **({'quality': 90} if name.endswith('.jpg') else {}))
    print(name, edge)

# خامات رجل المرور تُضغط في ذاكرة كرت الشاشة وتُصغَّر نسخها من بعيد (mipmaps): غير مضغوطة كانت نحو 20MB.
import os
for name in slots:
    path = out + name + '.import'
    settings = ('[params]\n\ncompress/mode=2\ncompress/high_quality=false\nmipmaps/generate=true\n'
                'compress/normal_map=%d\ndetect_3d/compress_to=0\n' % (1 if 'normal' in name else 2))
    open(path, 'w').write('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n' + settings)
    print('import settings', path)
