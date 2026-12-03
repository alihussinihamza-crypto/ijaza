#!/usr/bin/env python3
"""يحوّل حزمة سيارات بصيغة GLB إلى نماذج اللعبة في assets/vehicles/.

المصدر: «Generic passenger car pack» من Comrade1280 على Sketchfab، برخصة CC Attribution 4.0
(انظر CREDITS.md). الملف الأصلي لا يدخل المستودع: نزّله من صفحته ثم

    python3 tools/make_vehicles.py <المسار إلى الملف.glb>
    godot --headless --import

لكل سيارة يكتب:
  <id>.gltf + <id>.bin  ثلاث شبكات: Full (الهيكل وعجلاته الأربع، نداء رسم واحد لمركبات المرور)،
                        Body (بلا عجلات، لسيارة اللاعب)، Wheel (عجلة واحدة مركزها الأصل).
  <id>.png              خامة واحدة 640x512: الهيكل، ثم عمود فيه المصابيح والعجلة والزجاج.
                        قناة ألفا قناع الطلاء: حيث هي 1 يُضرب اللون بلون الطلاء في vehicle.gdshader.
  data/vehicle_models.json   مقاسات كل سيارة ومواضع عجلاتها (يُصدَّر مع ملفات data).

السيارة في نظام اللعبة: +Z مقدمتها، +Y أعلى، الأرض عند y = 0، ومركزها فوق منتصف هيكلها.
ألوان الرؤوس: r = عجلة (تدور)، g = زجاج، b = مصباح. UV2 للعجلة = مركز محورها (y, z).
"""
import io
import hashlib
import json
import struct
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

OUT = Path(__file__).resolve().parent.parent / "assets" / "vehicles"
# اسم عقدة الهيكل في الحزمة -> معرّف النموذج في اللعبة، وهل تُعكس المقدمة (يُضبط بالنظر إلى المعاينة).
CARS = {
    "Sedan Body": ("sedan", False),
    "Coupe Body": ("saloon", False),
    "Hatchback Body": ("hatchback", False),
    "Compact Body": ("compact", True),
    "SUV Body": ("suv", False),
    "Offroad Body": ("offroad", False),
    "Pickup Body": ("pickup", True),
    "minivan body": ("minivan", True),
    "Wagon Body": ("wagon", False),
}
ATLAS = (640, 512)
BODY_RECT = (0, 0, 512, 512)
OPTICS_RECT = (512, 0, 128, 128)
WHEEL_RECT = (512, 128, 128, 128)
GLASS_RECT = (512, 256, 128, 128)
GLASS_COLOR = (20, 26, 34)
TYPES = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
DTYPES = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}


class Glb:
    def __init__(self, path: str) -> None:
        data = open(path, "rb").read()
        length = struct.unpack("<I", data[12:16])[0]
        self.json = json.loads(data[20:20 + length])
        self.bin = data[20 + length + 8:]
        self.world = {}
        for root in self.json["scenes"][0]["nodes"]:
            self._walk(root, np.eye(4))

    def _walk(self, index: int, parent: np.ndarray) -> None:
        node = self.json["nodes"][index]
        local = np.eye(4)
        if "matrix" in node:
            local = np.array(node["matrix"], dtype=np.float64).reshape(4, 4).T
        else:
            if "scale" in node:
                local = np.diag(list(node["scale"]) + [1.0]) @ local
            if "rotation" in node:
                x, y, z, w = node["rotation"]
                rot = np.array([
                    [1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w), 0],
                    [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w), 0],
                    [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y), 0],
                    [0, 0, 0, 1]])
                local = rot @ local
            if "translation" in node:
                move = np.eye(4)
                move[:3, 3] = node["translation"]
                local = move @ local
        world = parent @ local
        self.world[index] = world
        for child in node.get("children", []):
            self._walk(child, world)

    def accessor(self, index: int) -> np.ndarray:
        acc = self.json["accessors"][index]
        view = self.json["bufferViews"][acc["bufferView"]]
        dtype = DTYPES[acc["componentType"]]
        width = TYPES[acc["type"]]
        start = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
        stride = view.get("byteStride", 0)
        item = np.dtype(dtype).itemsize * width
        if stride and stride != item:
            raw = np.frombuffer(self.bin, dtype=np.uint8, count=stride * acc["count"], offset=start).reshape(acc["count"], stride)
            return raw[:, :item].copy().view(dtype).reshape(acc["count"], width)
        return np.frombuffer(self.bin, dtype=dtype, count=acc["count"] * width, offset=start).reshape(acc["count"], width)

    def image(self, material_index: int) -> Image.Image | None:
        material = self.json["materials"][material_index]
        texture = material.get("pbrMetallicRoughness", {}).get("baseColorTexture")
        if texture is None:
            return None
        source = self.json["images"][self.json["textures"][texture["index"]]["source"]]
        view = self.json["bufferViews"][source["bufferView"]]
        start = view.get("byteOffset", 0)
        return Image.open(io.BytesIO(self.bin[start:start + view["byteLength"]])).convert("RGB")

    def primitives(self, node_index: int) -> list:
        """كل ما تحت العقدة من مضلعات، في إحداثيات العالم: [(اسم المادة، رقمها، مواضع، عموديات، uv، فهارس)]."""
        found = []
        stack = [node_index]
        while stack:
            index = stack.pop()
            node = self.json["nodes"][index]
            stack.extend(node.get("children", []))
            if "mesh" not in node:
                continue
            world = self.world[index]
            rotation = np.linalg.inv(world[:3, :3]).T
            for primitive in self.json["meshes"][node["mesh"]]["primitives"]:
                attributes = primitive["attributes"]
                if primitive.get("mode", 4) != 4 or "NORMAL" not in attributes:
                    continue  # خطوط أو نقاط بلا سطح
                position = self.accessor(attributes["POSITION"]).astype(np.float64)
                position = position @ world[:3, :3].T + world[:3, 3]
                normal = self.accessor(attributes["NORMAL"]).astype(np.float64) @ rotation.T
                normal /= np.maximum(np.linalg.norm(normal, axis=1, keepdims=True), 1e-9)
                uv = self.accessor(attributes["TEXCOORD_0"]).astype(np.float64) if "TEXCOORD_0" in attributes else np.zeros((len(position), 2))
                indices = self.accessor(primitive["indices"]).astype(np.uint32).reshape(-1) if "indices" in primitive else np.arange(len(position), dtype=np.uint32)
                material = primitive.get("material", 0)
                found.append((self.json["materials"][material]["name"], material, position, normal, uv, indices))
        return found


def paint_mask(body: Image.Image) -> tuple[Image.Image, bool]:
    """يفصل الطلاء (مشبع اللون) عن الحواف الداكنة والكروم: الطلاء يصير رمادياً يحمل الظلال فقط، وألفا قناعه."""
    rgb = np.asarray(body, dtype=np.float32) / 255.0
    high = rgb.max(axis=2)
    low = rgb.min(axis=2)
    saturation = (high - low) / np.maximum(high, 1e-4)
    mask = ((saturation > 0.3) & (high > 0.12)).astype(np.float32)
    share = float(mask.mean())
    if share < 0.12:
        # طلاء بلا لون (أسود أو فضي): لا يُميَّز عن الحواف، فتبقى السيارة بلونها.
        return Image.merge("RGBA", (*body.split(), Image.new("L", body.size, 0))), False
    soft = np.asarray(Image.fromarray((mask * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.2)), dtype=np.float32) / 255.0
    reference = float(np.percentile(high[mask > 0.5], 88))
    grey = np.clip(high / reference, 0.0, 1.0)
    mixed = rgb * (1.0 - soft[..., None]) + grey[..., None] * soft[..., None]
    out = np.dstack([mixed, soft])
    return Image.fromarray((out * 255 + 0.5).astype(np.uint8), "RGBA"), True


def into_rect(uv: np.ndarray, rect: tuple) -> np.ndarray:
    wrapped = uv - np.floor(uv)
    inset = 1.5
    x = (rect[0] + inset + wrapped[:, 0] * (rect[2] - inset * 2)) / ATLAS[0]
    y = (rect[1] + inset + wrapped[:, 1] * (rect[3] - inset * 2)) / ATLAS[1]
    return np.stack([x, y], axis=1)


def frame_from_wheels(wheels: np.ndarray, body_points: np.ndarray, glass_points: np.ndarray, flip: bool) -> tuple[np.ndarray, np.ndarray]:
    """محاور السيارة من عجلاتها الأربع: الأعلى عمودي على مستواها، والطول على أبعد زوجين."""
    centre = wheels.mean(axis=0)
    offsets = wheels - centre
    _, _, axes = np.linalg.svd(offsets)
    forward = axes[0]
    up = axes[2]
    if np.dot(body_points.mean(axis=0) - centre, up) < 0:
        up = -up
    # المقصورة خلف منتصف العجلات في أغلب السيارات: المقدمة عكس جهتها.
    if np.dot(glass_points.mean(axis=0) - centre, forward) > 0:
        forward = -forward
    if flip:
        forward = -forward
    side = np.cross(up, forward)
    return np.stack([side, up, forward]), centre


def write_gltf(name: str, meshes: dict) -> int:
    chunks = []
    views = []
    accessors = []

    def add(array: np.ndarray, kind: str, target: int | None, bounds: bool = False) -> int:
        raw = array.tobytes()
        offset = sum(len(c) for c in chunks)
        chunks.append(raw + b"\x00" * ((4 - len(raw) % 4) % 4))
        view = {"buffer": 0, "byteOffset": offset, "byteLength": len(raw)}
        if target is not None:
            view["target"] = target
        views.append(view)
        component = {np.dtype(np.float32): 5126, np.dtype(np.uint32): 5125}[array.dtype]
        accessor = {"bufferView": len(views) - 1, "componentType": component, "count": int(array.shape[0]), "type": kind}
        if bounds:
            accessor["min"] = [float(v) for v in array.min(axis=0)]
            accessor["max"] = [float(v) for v in array.max(axis=0)]
        accessors.append(accessor)
        return len(accessors) - 1

    gltf_meshes = []
    nodes = []
    triangles = 0
    for mesh_name, (position, normal, uv, uv2, color, indices) in meshes.items():
        primitive = {"attributes": {
            "POSITION": add(position.astype(np.float32), "VEC3", 34962, True),
            "NORMAL": add(normal.astype(np.float32), "VEC3", 34962),
            "TEXCOORD_0": add(uv.astype(np.float32), "VEC2", 34962),
            "TEXCOORD_1": add(uv2.astype(np.float32), "VEC2", 34962),
            "COLOR_0": add(color.astype(np.float32), "VEC4", 34962),
        }, "indices": add(indices.astype(np.uint32), "SCALAR", 34963), "material": 0}
        gltf_meshes.append({"name": mesh_name, "primitives": [primitive]})
        nodes.append({"name": mesh_name, "mesh": len(gltf_meshes) - 1})
        if mesh_name == "Full":
            triangles = len(indices) // 3
    blob = b"".join(chunks)
    (OUT / f"{name}.bin").write_bytes(blob)
    document = {
        # بصمة ملف الرؤوس في نص الملف: Godot يعيد الاستيراد حين يتغير نص gltf، لا حين يتغير bin وحده
        # (نموذج قُلب اتجاهه بقيت نسخته المستوردة القديمة).
        "asset": {"version": "2.0", "generator": "ijaza tools/make_vehicles.py", "extras": {"bin_md5": hashlib.md5(blob).hexdigest()}},
        "scene": 0, "scenes": [{"nodes": list(range(len(nodes)))}], "nodes": nodes, "meshes": gltf_meshes,
        "materials": [{"name": name, "pbrMetallicRoughness": {"baseColorTexture": {"index": 0}, "metallicFactor": 0.0, "roughnessFactor": 0.5}}],
        "textures": [{"source": 0}], "images": [{"uri": f"{name}.png"}],
        "buffers": [{"uri": f"{name}.bin", "byteLength": len(blob)}], "bufferViews": views, "accessors": accessors,
    }
    (OUT / f"{name}.gltf").write_text(json.dumps(document))
    return triangles


def convert(path: str) -> None:
    glb = Glb(path)
    nodes = glb.json["nodes"]
    wheel_nodes = [i for i, n in enumerate(nodes) if n.get("name", "").startswith("Wheel_") and "children" in n]
    wheel_centres = {i: glb.world[i][:3, 3] for i in wheel_nodes}
    OUT.mkdir(parents=True, exist_ok=True)
    report = {}
    for index, node in enumerate(nodes):
        if node.get("name") not in CARS:
            continue
        model_id, flip = CARS[node["name"]]
        parts = glb.primitives(index)
        body_points = np.concatenate([p[2] for p in parts])
        glass_points = np.concatenate([p[2] for p in parts if p[0].startswith("Glass")])
        middle = (body_points.min(axis=0) + body_points.max(axis=0)) * 0.5
        nearest = sorted(wheel_nodes, key=lambda i: np.linalg.norm(wheel_centres[i] - middle))[:4]
        wheels = np.stack([wheel_centres[i] for i in nearest])
        axes, _ = frame_from_wheels(wheels, body_points, glass_points, flip)

        def to_car(points: np.ndarray) -> np.ndarray:
            return (points - middle) @ axes.T

        wheel_parts = glb.primitives(nearest[0])
        wheel_points = np.concatenate([p[2] for p in wheel_parts])
        local_wheels = to_car(wheels)
        wheel_local_points = to_car(wheel_points)
        radius = float((wheel_local_points[:, 1].max() - wheel_local_points[:, 1].min()) * 0.5)
        ground = float(local_wheels[:, 1].mean() - radius)
        local_body = to_car(body_points)
        shift = np.array([(local_body[:, 0].min() + local_body[:, 0].max()) * 0.5, ground, (local_body[:, 2].min() + local_body[:, 2].max()) * 0.5])

        atlas = Image.new("RGBA", ATLAS, (*GLASS_COLOR, 0))
        body_texture = None
        tintable = False
        body_arrays = []
        for material_name, material, position, normal, uv, indices in parts:
            local = to_car(position) - shift
            local_normal = normal @ axes.T
            color = np.zeros((len(local), 4))
            color[:, 3] = 1.0
            if material_name.startswith("Glass"):
                color[:, 1] = 1.0
                mapped = np.tile(np.array([[(GLASS_RECT[0] + 64) / ATLAS[0], (GLASS_RECT[1] + 64) / ATLAS[1]]]), (len(local), 1))
            elif material_name.startswith("Optics"):
                color[:, 2] = 1.0
                image = glb.image(material)
                atlas.paste(image.resize(OPTICS_RECT[2:], Image.LANCZOS).convert("RGBA").point(lambda v: v), OPTICS_RECT[:2])
                mapped = into_rect(uv, OPTICS_RECT)
            else:
                image = glb.image(material)
                masked, tintable = paint_mask(image.resize(BODY_RECT[2:], Image.LANCZOS))
                atlas.paste(masked, BODY_RECT[:2])
                body_texture = image
                mapped = into_rect(uv, BODY_RECT)
            body_arrays.append((local, local_normal, mapped, np.zeros((len(local), 2)), color, indices))
        # المصابيح والعجلة بلا قناع طلاء.
        alpha = np.asarray(atlas)[..., 3].copy()
        alpha[:, 512:] = 0
        atlas.putalpha(Image.fromarray(alpha))

        wheel_arrays = []
        for material_name, material, position, normal, uv, indices in wheel_parts:
            image = glb.image(material)
            if image is not None:
                atlas.paste(image.resize(WHEEL_RECT[2:], Image.LANCZOS).convert("RGBA"), WHEEL_RECT[:2])
                alpha = np.asarray(atlas)[..., 3].copy()
                alpha[WHEEL_RECT[1]:WHEEL_RECT[1] + WHEEL_RECT[3], WHEEL_RECT[0]:] = 0
                atlas.putalpha(Image.fromarray(alpha))
            centred = to_car(position) - to_car(wheels[:1])
            color = np.zeros((len(centred), 4))
            color[:, 0] = 1.0
            color[:, 3] = 1.0
            wheel_arrays.append((centred, normal @ axes.T, into_rect(uv, WHEEL_RECT), np.zeros((len(centred), 2)), color, indices))
        atlas.save(OUT / f"{model_id}.png")

        def merge(arrays: list) -> tuple:
            offset = 0
            merged = [[], [], [], [], [], []]
            for position, normal, uv, uv2, color, indices in arrays:
                for slot, value in enumerate((position, normal, uv, uv2, color)):
                    merged[slot].append(value)
                merged[5].append(indices + offset)
                offset += len(position)
            return tuple(np.concatenate(m) for m in merged)

        wheel_mesh = merge(wheel_arrays)
        placed = local_wheels - shift
        # العجلة الأصلية وجهها الخارجي إلى جهة موضعها: تُنسخ للجهة الأخرى بنصف دورة حول العمودي.
        source_side = np.sign(placed[0, 0]) or 1.0
        full = list(body_arrays)
        for hub in placed:
            position, normal, uv, _, color, indices = wheel_mesh
            turned = position.copy()
            turned_normal = normal.copy()
            if np.sign(hub[0]) != source_side:
                turned[:, [0, 2]] *= -1.0
                turned_normal[:, [0, 2]] *= -1.0
            pivot = np.tile(np.array([[hub[1], hub[2]]]), (len(turned), 1))
            full.append((turned + hub, turned_normal, uv, pivot, color, indices))
        size = local_body.max(axis=0) - local_body.min(axis=0)
        triangles = write_gltf(model_id, {"Full": merge(full), "Body": merge(body_arrays), "Wheel": wheel_mesh})
        wheelbase = float(placed[:, 2].max() - placed[:, 2].min())
        track = float(placed[:, 0].max() - placed[:, 0].min())
        report[model_id] = {
            "size": [round(float(size[0]), 3), round(float(local_body[:, 1].max() - ground), 3), round(float(size[2]), 3)],
            "wheel_radius": round(radius, 3), "wheelbase": round(wheelbase, 3), "track": round(track, 3),
            "wheel_height": round(float(placed[:, 1].mean()), 3),
            "axle_front": round(float(placed[:, 2].max()), 3), "axle_rear": round(float(placed[:, 2].min()), 3),
            "wheel_side": float(source_side), "tintable": bool(tintable), "triangles": triangles,
        }
        print(f"  {model_id}: {report[model_id]}")
    # ما أضافه tools/make_vehicles_extra.py (تكتك، فان، شاحنة) يبقى في الملف.
    target = OUT.parent.parent / "data" / "vehicle_models.json"
    kept = json.loads(target.read_text()).get("models", {}) if target.exists() else {}
    kept.update(report)
    target.write_text(json.dumps({
        "schema_version": 1,
        "note": "Written by tools/make_vehicles.py and tools/make_vehicles_extra.py. Sizes in metres as modelled; the game scales each model to the vehicle it stands for.",
        "models": kept}, indent=1) + "\n")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    convert(sys.argv[1])
