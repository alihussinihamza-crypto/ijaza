#!/usr/bin/env python3
"""يحوّل مركبات إضافية (تكتك، فان، شاحنة صندوق) إلى assets/vehicles بالصيغة التي يقرؤها VehicleModels.

    python3 tools/make_vehicles_extra.py <مجلد فيه ملفات GLB>     (يحتاج numpy و Pillow)

الملفات الأصلية خارج المستودع، وروابطها ورخصها في CREDITS.md. أسماء الملفات في MODELS أدناه.
الفان والشاحنة من مجموعة واحدة بأسماء عقد ومواد متشابهة: يُصنَّف كل جزء من اسم مادته وعقدته
(هيكل، زجاج، مصابيح، عجلات، ما تحت الهيكل)، وتُجمع خاماته في أطلس واحد، ويُحذف ما لا يُرى (المقصورة، اللوحات، الشارات).
التكتك شبكة واحدة بخامة واحدة: يدخل كما هو، بلا عجلات تدور ولا مصابيح تضيء.
يضيف إلى data/vehicle_models.json ولا يمسّ ما فيه من سيارات tools/make_vehicles.py.
"""
import json
import re
import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from make_vehicles import (ATLAS, BODY_RECT, GLASS_COLOR, GLASS_RECT, OPTICS_RECT, OUT, WHEEL_RECT, Glb, into_rect,
                           paint_mask, write_gltf)

SPARE_RECT = (512, 384, 128, 128)
MODELS = {
    "09d718c9cf72401b8534d265a06a803f.glb": {"id": "van", "kind": "parts", "length": 5.1},
    "663a0953c038434a918cb85725c88ffa.glb": {"id": "box_truck", "kind": "parts", "length": 6.6},
    "5775d012693741008acff9dad410e92d.glb": {"id": "tuktuk", "kind": "single", "length": 2.7, "flip": True},
    # سيارات الشارع العراقي (القرار 332): صالون متوسط، صالون قديم، صغيرة، رباعية صغيرة، بيك أب، شاحنة توزيع.
    "d43bb748da364af2b3f0a9348365f0fb.glb": {"id": "tozzo", "kind": "parts", "optics": "large", "length": 4.55},
    "5c17c582ef9549798f694b660feea42a.glb": {"id": "kiri", "kind": "parts", "optics": "large", "length": 4.45},
    "055ff8a21b8d4d279debca089e2fafcd.glb": {"id": "ace", "kind": "parts", "optics": "large", "length": 4.0},
    "2866efdfa943484391ef8313768e074d.glb": {"id": "urban", "kind": "parts", "optics": "large", "length": 4.45},
    "6c48c94be8974dc7a5932f697c0ba68f.glb": {"id": "conquer", "kind": "parts", "optics": "large", "length": 5.0},
    "3be03b6a43aa41898c9ca806b8787052.glb": {"id": "lct", "kind": "parts", "optics": "large", "length": 6.2},
    "57aee03dbd5840109a72921d3a0bb950.glb": {"id": "minibus", "kind": "single", "length": 5.4, "width": 2.05},
    "9c662e4666c54d51a008541cb8cb1869.glb": {"id": "city_bus", "kind": "single", "length": 11.0, "width": 2.5},
}
DROP = ("Interior", "Steering_Wheel", "Numberplate", "Badges", "Headlights_Glass", "Headlight_Glass", "Taillights_Glass",
        "Rearlights_Glass", "_Inner", "_INNER", "_inner")
LAMPS = ("Headlights", "Brakelights", "Blinkers", "Reverse")


def material_image(glb: Glb, material: int) -> tuple:
    """خامة المادة، أو لون مسطّح من لونها الأساسي إن لم تكن لها خامة. تعيد (الصورة، هل هي لون مسطّح)."""
    image = glb.image(material)
    if image is not None:
        return image, False
    factor = glb.json["materials"][material].get("pbrMetallicRoughness", {}).get("baseColorFactor", [0.8, 0.8, 0.8, 1.0])
    # اللون الأساسي خطّي: يُحوَّل إلى sRGB كما تُخزَّن الخامات.
    rgb = tuple(int(round(255 * (c ** (1 / 2.2)))) for c in factor[:3])
    return Image.new("RGB", (64, 64), rgb), True


def optics_image(glb: Glb, material: int, rect: tuple, lift: bool) -> Image.Image:
    """خامة المصابيح بمقاس مربعها. lift: عدسات هذه المجموعة داكنة (مصباح مطفأ، أحمر 50 من 255):
    تُفتَّح كما تبدو في النهار، فالخلفي أحمر يُرى والأمامي أبيض، والظلمة بينها تبقى."""
    image = material_image(glb, material)[0].resize(rect[2:], Image.LANCZOS).convert("RGBA")
    if not lift:
        return image
    rgba = np.asarray(image).astype(np.float64) / 255.0
    rgba[..., :3] = 1.0 - (1.0 - rgba[..., :3]) ** 2.5
    return Image.fromarray((rgba * 255 + 0.5).astype(np.uint8), "RGBA")


def merge(arrays: list) -> tuple:
    offset = 0
    merged = [[], [], [], [], [], []]
    for position, normal, uv, uv2, color, indices in arrays:
        for slot, value in enumerate((position, normal, uv, uv2, color)):
            merged[slot].append(value)
        merged[5].append(indices + offset)
        offset += len(position)
    return tuple(np.concatenate(m) for m in merged)


def named_nodes(glb: Glb) -> dict:
    """العقد المسمّاة التي تحمل أجزاء المركبة: الاسم -> رقم العقدة."""
    found = {}
    for index, node in enumerate(glb.json["nodes"]):
        name = node.get("name", "")
        if "children" in node and "_" in name and not name.startswith(("Object", "Sketchfab", "Root")):
            found.setdefault(name, []).append(index)
    return found


def convert_parts(glb: Glb, spec: dict) -> dict:
    nodes = named_nodes(glb)
    groups = {"wheel": [], "lamp_front": [], "lamp_rear": [], "other": []}
    for name, indices in nodes.items():
        if any(word in name for word in DROP):
            continue
        for index in indices:
            if "WheelStock" in name or re.search(r"_Wheel_[FR][LR]$", name):
                groups["wheel"].append(index)
            elif "Headlights" in name:
                groups["lamp_front"].append(index)
            elif any(word in name for word in LAMPS):
                groups["lamp_rear"].append(index)
            else:
                groups["other"].append(index)

    def points_of(indices: list) -> np.ndarray:
        return np.concatenate([p[2] for i in indices for p in glb.primitives(i)])

    hubs = np.stack([(points_of([i]).min(axis=0) + points_of([i]).max(axis=0)) * 0.5 for i in groups["wheel"]])
    everything = points_of(groups["other"])
    centre = hubs.mean(axis=0)
    _, _, axes = np.linalg.svd(hubs - centre)
    forward = axes[0]
    up = axes[2]
    if np.dot(everything.mean(axis=0) - centre, up) < 0:
        up = -up
    # المقدمة حيث المصابيح الأمامية: لا تخمين من شكل المقصورة.
    if np.dot(points_of(groups["lamp_front"]).mean(axis=0) - points_of(groups["lamp_rear"]).mean(axis=0), forward) < 0:
        forward = -forward
    side = np.cross(up, forward)
    frame = np.stack([side, up, forward])
    middle = (everything.min(axis=0) + everything.max(axis=0)) * 0.5

    def to_car(points: np.ndarray) -> np.ndarray:
        return (points - middle) @ frame.T

    wheel_points = to_car(points_of([groups["wheel"][0]]))
    radius = float((wheel_points[:, 1].max() - wheel_points[:, 1].min()) * 0.5)
    local_hubs = to_car(hubs)
    ground = float(local_hubs[:, 1].mean() - radius)
    local_all = to_car(everything)
    shift = np.array([(local_all[:, 0].min() + local_all[:, 0].max()) * 0.5, ground,
                      (local_all[:, 2].min() + local_all[:, 2].max()) * 0.5])
    scale = spec["length"] / float(local_all[:, 2].max() - local_all[:, 2].min())

    atlas = Image.new("RGBA", ATLAS, (*GLASS_COLOR, 0))
    tintable = False
    pasted = set()
    body = []
    # optics: "large" لمركبة هيكلها بلون واحد بلا خامة (القرار 332): خامة المصابيح المشتركة في المربع الكبير
    # (512) فتبقى المصابيح الحمراء حمراء، والطلاء لون واحد في مربع المصابيح الصغير.
    large = spec.get("optics") == "large"
    optics_rect = BODY_RECT if large else OPTICS_RECT
    for group in ("other", "lamp_front", "lamp_rear"):
        for index in groups[group]:
            for material_name, material, position, normal, uv, indices in glb.primitives(index):
                local = (to_car(position) - shift) * scale
                color = np.zeros((len(local), 4))
                color[:, 3] = 1.0
                lowered = material_name.lower()
                if "transperent" in lowered:
                    color[:, 1] = 1.0
                    mapped = np.tile(np.array([[(GLASS_RECT[0] + 64) / ATLAS[0], (GLASS_RECT[1] + 64) / ATLAS[1]]]), (len(local), 1))
                elif group != "other":
                    color[:, 2] = 1.0
                    if material not in pasted:
                        atlas.paste(optics_image(glb, material, optics_rect, large), optics_rect[:2])
                    mapped = into_rect(uv, optics_rect)
                elif "bodymat" in lowered:
                    if material not in pasted:
                        image, flat = material_image(glb, material)
                        if large:
                            if not flat:
                                sys.exit(spec["id"] + ": optics 'large' needs a body of one flat colour")
                            atlas.paste(Image.new("RGBA", OPTICS_RECT[2:], (236, 236, 236, 255)), OPTICS_RECT[:2])
                            tintable = True
                        elif flat:
                            # هيكل بلون واحد بلا خامة: كله طلاء، يأخذ لون المركبة في اللعبة.
                            masked = Image.new("RGBA", BODY_RECT[2:], (236, 236, 236, 255))
                            tintable = True
                        else:
                            masked, tintable = paint_mask(image.resize(BODY_RECT[2:], Image.LANCZOS))
                        if not large:
                            atlas.paste(masked, BODY_RECT[:2])
                    if large:
                        centre = [[(OPTICS_RECT[0] + OPTICS_RECT[2] * 0.5) / ATLAS[0], (OPTICS_RECT[1] + OPTICS_RECT[3] * 0.5) / ATLAS[1]]]
                        mapped = np.tile(np.array(centre), (len(local), 1))
                    else:
                        mapped = into_rect(uv, BODY_RECT)
                elif "bottom" in lowered or "lights_and_glass" in lowered:
                    rect = SPARE_RECT if "bottom" in lowered else optics_rect
                    if material not in pasted:
                        if rect == optics_rect:
                            atlas.paste(optics_image(glb, material, optics_rect, large), rect[:2])
                        else:
                            atlas.paste(material_image(glb, material)[0].resize(rect[2:], Image.LANCZOS).convert("RGBA"), rect[:2])
                    mapped = into_rect(uv, rect)
                else:
                    continue
                pasted.add(material)
                body.append((local, normal @ frame.T, mapped, np.zeros((len(local), 2)), color, indices))
    # قناع الطلاء في خامة الهيكل وحدها.
    alpha = np.asarray(atlas)[..., 3].copy()
    if large:
        alpha[:] = 0
        alpha[OPTICS_RECT[1]:OPTICS_RECT[1] + OPTICS_RECT[3], OPTICS_RECT[0]:OPTICS_RECT[0] + OPTICS_RECT[2]] = 255
    else:
        alpha[:, 512:] = 0
    atlas.putalpha(Image.fromarray(alpha))

    wheel = []
    hub0 = hubs[0]
    for material_name, material, position, normal, uv, indices in glb.primitives(groups["wheel"][0]):
        image = material_image(glb, material)[0]
        if material not in pasted:
            atlas.paste(image.resize(WHEEL_RECT[2:], Image.LANCZOS).convert("RGBA"), WHEEL_RECT[:2])
            alpha = np.asarray(atlas)[..., 3].copy()
            alpha[WHEEL_RECT[1]:WHEEL_RECT[1] + WHEEL_RECT[3], WHEEL_RECT[0]:] = 0
            atlas.putalpha(Image.fromarray(alpha))
            pasted.add(material)
        centred = (to_car(position) - to_car(hub0[None, :])) * scale
        color = np.zeros((len(centred), 4))
        color[:, 0] = 1.0
        color[:, 3] = 1.0
        wheel.append((centred, normal @ frame.T, into_rect(uv, WHEEL_RECT), np.zeros((len(centred), 2)), color, indices))
    atlas.save(OUT / f"{spec['id']}.png")
    wheel_mesh = merge(wheel)
    placed = (local_hubs - shift) * scale
    source_side = np.sign(placed[0, 0]) or 1.0
    full = list(body)
    for hub in placed:
        position, normal, uv, _, color, indices = wheel_mesh
        turned = position.copy()
        turned_normal = normal.copy()
        if np.sign(hub[0]) != source_side:
            turned[:, [0, 2]] *= -1.0
            turned_normal[:, [0, 2]] *= -1.0
        pivot = np.tile(np.array([[hub[1], hub[2]]]), (len(turned), 1))
        full.append((turned + hub, turned_normal, uv, pivot, color, indices))
    triangles = write_gltf(spec["id"], {"Full": merge(full), "Body": merge(body), "Wheel": wheel_mesh})
    size = (local_all.max(axis=0) - local_all.min(axis=0)) * scale
    return {
        "size": [round(float(size[0]), 3), round(float((local_all[:, 1].max() - ground) * scale), 3), round(float(size[2]), 3)],
        "wheel_radius": round(radius * scale, 3), "wheelbase": round(float(placed[:, 2].max() - placed[:, 2].min()), 3),
        "track": round(float(placed[:, 0].max() - placed[:, 0].min()), 3), "wheel_height": round(float(placed[:, 1].mean()), 3),
        "axle_front": round(float(placed[:, 2].max()), 3), "axle_rear": round(float(placed[:, 2].min()), 3),
        "wheel_side": float(source_side), "tintable": bool(tintable), "triangles": triangles,
    }


def convert_single(glb: Glb, spec: dict) -> dict:
    parts = []
    for index, node in enumerate(glb.json["nodes"]):
        if "mesh" in node:
            parts.extend(glb.primitives(index))
    points = np.concatenate([p[2] for p in parts])
    low = points.min(axis=0)
    high = points.max(axis=0)
    span = high - low
    # العمودي Y. الطول على الأطول من المحورين الأفقيين.
    long_axis = 0 if span[0] > span[2] else 2
    forward = np.zeros(3)
    forward[long_axis] = -1.0 if spec.get("flip", False) else 1.0
    up = np.array([0.0, 1.0, 0.0])
    side = np.cross(up, forward)
    frame = np.stack([side, up, forward])
    middle = (low + high) * 0.5
    scale = spec["length"] / float(span[long_axis])
    # نموذج كرتوني أعرض من الحقيقة: «width» يضيّقه وحده دون أن يغيّر طوله.
    narrow = spec.get("width", float(span[2 - long_axis]) * scale) / (float(span[2 - long_axis]) * scale)
    atlas = Image.new("RGBA", ATLAS, (*GLASS_COLOR, 0))
    arrays = []
    for material_name, material, position, normal, uv, indices in parts:
        local = (position - middle) @ frame.T
        local[:, 1] += span[1] * 0.5
        local *= scale
        local[:, 0] *= narrow
        normal = normal @ frame.T
        normal[:, 0] /= narrow
        normal /= np.maximum(np.linalg.norm(normal, axis=1, keepdims=True), 1e-9)
        image = material_image(glb, material)[0]
        atlas.paste(image.resize(BODY_RECT[2:], Image.LANCZOS).convert("RGBA"), BODY_RECT[:2])
        color = np.zeros((len(local), 4))
        color[:, 3] = 1.0
        if np.linalg.det(frame) < 0:
            indices = indices.reshape(-1, 3)[:, ::-1].reshape(-1)
        arrays.append((local, normal, into_rect(uv, BODY_RECT), np.zeros((len(local), 2)), color, indices))
    alpha = Image.new("L", ATLAS, 0)
    atlas.putalpha(alpha)
    atlas.save(OUT / f"{spec['id']}.png")
    mesh = merge(arrays)
    triangles = write_gltf(spec["id"], {"Full": mesh, "Body": mesh})
    size = np.abs(span @ np.abs(frame.T)) * scale
    size[0] *= narrow
    return {"size": [round(float(size[0]), 3), round(float(span[1] * scale), 3), round(float(size[2]), 3)],
            "tintable": False, "lamps": False, "triangles": triangles}


def main(folder: str) -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    path = OUT.parent.parent / "data" / "vehicle_models.json"
    document = json.loads(path.read_text())
    for file_name, spec in MODELS.items():
        source = Path(folder) / file_name
        if not source.exists():
            print(f"  missing {source}: skipped")
            continue
        glb = Glb(str(source))
        report = convert_parts(glb, spec) if spec["kind"] == "parts" else convert_single(glb, spec)
        document["models"][spec["id"]] = report
        print(f"  {spec['id']}: {report}")
    path.write_text(json.dumps(document, indent=1) + "\n")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    main(sys.argv[1])
