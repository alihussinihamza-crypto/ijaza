"""يقرأ الشبكة الأولى من ملف GLB غير مضغوط (بعد فكّ EXT_meshopt_compression): المواضع والاتجاهات والخامة والمثلثات."""
import json, struct
import numpy as np

TYPES = {5126: np.float32, 5125: np.uint32, 5123: np.uint16, 5122: np.int16, 5121: np.uint8, 5120: np.int8}
WIDTH = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}


def read_glb(path):
    data = open(path, 'rb').read()
    size = struct.unpack('<I', data[12:16])[0]
    doc = json.loads(data[20:20 + size])
    offset = 20 + size
    binary = data[offset + 8:offset + 8 + struct.unpack('<I', data[offset:offset + 4])[0]]
    if 'EXT_meshopt_compression' in doc.get('extensionsRequired', []) or 'KHR_mesh_quantization' in doc.get('extensionsRequired', []):
        raise SystemExit(path + ': still compressed or quantized (run gltf-transform dequantize first)')

    def accessor(index):
        a = doc['accessors'][index]
        view = doc['bufferViews'][a['bufferView']]
        kind = TYPES[a['componentType']]
        count = WIDTH[a['type']]
        start = view.get('byteOffset', 0) + a.get('byteOffset', 0)
        item = np.dtype(kind).itemsize * count
        stride = view.get('byteStride', item)
        raw = np.frombuffer(binary, np.uint8, count=stride * (a['count'] - 1) + item, offset=start)
        rows = np.lib.stride_tricks.as_strided(raw, shape=(a['count'], item), strides=(stride, 1))
        return np.frombuffer(rows.tobytes(), kind).reshape(-1, count)

    if len(doc['meshes']) != 1 or len(doc['meshes'][0]['primitives']) != 1:
        raise SystemExit(path + ': expected one mesh with one primitive')
    node = next(n for n in doc['nodes'] if 'mesh' in n)
    if any(k in node for k in ('matrix', 'rotation', 'scale', 'translation')):
        raise SystemExit(path + ': mesh node has a transform (not handled)')
    prim = doc['meshes'][0]['primitives'][0]
    attrs = prim['attributes']
    v = accessor(attrs['POSITION']).astype(np.float64)
    n = accessor(attrs['NORMAL']).astype(np.float64)
    uv = accessor(attrs['TEXCOORD_0']).astype(np.float64)
    f = accessor(prim['indices']).reshape(-1, 3).astype(np.int64)
    return v, n, uv, f
