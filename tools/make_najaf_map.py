#!/usr/bin/env python3
"""يولّد data/maps/najaf.json من بيانات OpenStreetMap لمركز النجف الأشرف.

الاستعمال: python3 tools/make_najaf_map.py <osm.json>

<osm.json> ملف بصيغة OSM API 0.6 JSON (عُقد بإحداثياتها، وطرق بقوائم عقدها) لمنطقة المدينة القديمة،
خارج المستودع: البيانات © OpenStreetMap contributors برخصة ODbL (CREDITS.md).

الخريطة في اللعبة شبكة قطع مربعة (44 م) بزوايا قائمة، والمدينة الحقيقية ليست كذلك. لذلك لا تُنقل الشوارع
بأشكالها: يُقرأ من البيانات ما يحدد ترتيب المكان ومقاساته، ويُطبَّق على تخطيط ثابت مكتوب هنا (TOPOLOGY):

  - الحرم العلوي: موضعه، ومقاس الصحن الحيدري، ومبنى الحرم، وارتفاع القبة، والمئذنتان، وبرج الساعة:
    من البيانات بالمتر، وتُبنى في اللعبة بمقاسها الحقيقي (1:1).
  - الشوارع الأربعة إلى الحرم: يُحسب اتجاه كل منها من الحرم، ويُسند إلى ذراع الشبكة الذي يقابله
    (الطوسي شمالاً، الرسول جنوباً، الصادق والسوق الكبير شرقاً، زين العابدين غرباً). يتوقف السكربت إن خالفت
    البيانات هذا الترتيب. الشوارع الأربعة قرب الحرم مشاة في البيانات، فهي في اللعبة ممرات مشاة لا تدخلها سيارة.
  - شارع السور يحيط بالمدينة القديمة على بعد 300 إلى 600 م: في اللعبة حلقة حول الحرم على بعد ثلاث قطع (132 م)،
    أي إن المدينة القديمة مضغوطة نحو 1:3 حتى تبقى الخريطة صغيرة على هاتف ضعيف.
  - شارع المدينة جنوب المدينة القديمة: شارع عريض بجزرة نخيل في الصف الأخير.
  - الفنادق: تُعدّ فنادق البيانات في كل ربع حول الحرم، وتأخذ أكثر الأرباع فنادقَ قطعَ الفنادق في اللعبة.
  - مقبرة وادي السلام إلى الشمال: تُرسم خلف حاجز الطرف الشمالي.
"""

import json
import math
import sys
from collections import Counter
from datetime import date
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "data" / "maps" / "najaf.json"

SHRINE_NAME_EN = "Imam Ali Shrine"
COURTYARD_NAME = "الصحن الحيدري"
CLOCK_NAME = "ساعة الحرم"
# اسم الشارع في البيانات -> (الذراع المتوقع من الحرم، مفتاح الاسم في ui.csv).
RADIAL = {
    "شارع الطوسي": ("n", "STREET_TUSI"),
    "شارع الرسول": ("s", "STREET_RASOOL"),
    "شارع الامام الصادق": ("e", "STREET_SADIQ"),
    "شارع الامام زين العابدين": ("w", "STREET_ZAIN"),
}
RING = "شارع السور"
SOUTH_BOULEVARD = "شارع المدينة"

# التخطيط الثابت: 10 صفوف (شمال إلى جنوب) و 9 أعمدة (غرب إلى شرق). '.' قطعة بلا طريق.
TOPOLOGY = [
    [".", ".", ".", ".", "dt_ns", ".", ".", ".", "."],
    [".", "main_se", "main_ew", "main_ew", "nj_ring_t_n", "main_ew", "main_ew", "main_sw", "."],
    [".", "main_ns", ".", ".", ".", ".", ".", "main_ns", "."],
    [".", "main_ns", ".", ".", ".", ".", ".", "main_ns", "."],
    ["dt_ew", "nj_ring_t_w", ".", ".", ".", ".", ".", "nj_ring_t_e", "dt_ew"],
    [".", "main_ns", ".", ".", ".", ".", ".", "main_ns", "."],
    [".", "main_ns", ".", ".", ".", ".", ".", "main_ns", "."],
    [".", "main_ne", "main_ew", "main_ew", "nj_ring_t_s", "main_ew", "main_ew", "main_nw", "."],
    [".", ".", ".", ".", "dt_ns", ".", ".", ".", "."],
    ["main_ew", "main_ew_uturn", "main_ew", "main_ew", "av_t_n", "main_ew", "main_ew", "main_ew_uturn", "main_ew"],
]
SHRINE_CELLS = [[3, 3], [5, 5]]
# ممرات المشاة إلى الحرم: الخلية -> الذراع الذي تقع فيه من الحرم.
WALKWAYS = {(2, 4): "n", (6, 4): "s", (4, 2): "w", (4, 6): "e"}
# قطع المدينة القديمة داخل السور، في كل ربع.
OLD_CITY = {
    "NW": [(2, 2), (2, 3), (3, 2)], "NE": [(2, 5), (2, 6), (3, 6)],
    "SW": [(5, 2), (6, 2), (6, 3)], "SE": [(5, 6), (6, 5), (6, 6)],
}
# قطع خارج السور في كل ربع (بين السور وحد الخريطة أو شارع المدينة).
OUTSIDE = {
    "NW": [(0, 0), (0, 1), (0, 2), (0, 3), (1, 0), (2, 0), (3, 0)],
    "NE": [(0, 5), (0, 6), (0, 7), (0, 8), (1, 8), (2, 8), (3, 8)],
    "SW": [(5, 0), (6, 0), (7, 0), (8, 0), (8, 1), (8, 2), (8, 3)],
    "SE": [(5, 8), (6, 8), (7, 8), (8, 8), (8, 7), (8, 6), (8, 5)],
}
STREETS = [
    {"key": "STREET_SUR", "cells": [[1, 2], [1, 6], [7, 2], [7, 6], [2, 1], [6, 1], [2, 7], [6, 7]]},
    {"key": "STREET_TUSI", "cells": [[0, 4]]},
    {"key": "STREET_RASOOL", "cells": [[8, 4]]},
    {"key": "STREET_SADIQ", "cells": [[4, 8]]},
    {"key": "STREET_ZAIN", "cells": [[4, 0]]},
    {"key": "STREET_MEDINA", "cells": [[9, 2], [9, 6]]},
]


def load(path):
    data = json.load(open(path, encoding="utf-8"))
    elements = data["elements"] if isinstance(data, dict) else data
    nodes = {e["id"]: (e["lat"], e["lon"]) for e in elements if e["type"] == "node"}
    ways = [e for e in elements if e["type"] == "way"]
    return elements, nodes, ways


def centroid(points):
    return (sum(p[0] for p in points) / len(points), sum(p[1] for p in points) / len(points))


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    elements, nodes, ways = load(sys.argv[1])

    def latlon(way):
        return [nodes[i] for i in way["nodes"] if i in nodes]

    shrine = next((w for w in ways if w.get("tags", {}).get("name:en") == SHRINE_NAME_EN), None)
    courtyard = next((w for w in ways if w.get("tags", {}).get("name") == COURTYARD_NAME), None)
    if shrine is None or courtyard is None:
        sys.exit("the shrine or its courtyard is missing from the data")
    origin = centroid(latlon(courtyard))
    scale_x = 111320.0 * math.cos(math.radians(origin[0]))

    def metres(point):
        """(شرق، شمال) بالمتر من مركز الصحن."""
        return ((point[1] - origin[1]) * scale_x, (point[0] - origin[0]) * 110540.0)

    def extent(way):
        pts = [metres(p) for p in latlon(way)]
        xs = [p[0] for p in pts]
        ys = [p[1] for p in pts]
        return pts, (min(xs), max(xs), min(ys), max(ys))

    _, (x0, x1, y0, y1) = extent(courtyard)
    yard = [round(x1 - x0), round(y1 - y0)]

    # أجزاء الحرم داخل الصحن: المبنى (مصلى بارتفاع)، القبة، المئذنتان، برج الساعة.
    parts = []
    for way in ways:
        tags = way.get("tags", {})
        if "height" not in tags:
            continue
        pts, box = extent(way)
        c = centroid(pts)
        if abs(c[0]) > yard[0] * 0.6 or abs(c[1]) > yard[1] * 0.6:
            continue
        parts.append((tags, c, box))
    building = max((p for p in parts if p[0].get("amenity") == "place_of_worship"), key=lambda p: (p[2][1] - p[2][0]))
    dome = max((p for p in parts if p[0].get("roof:shape") == "dome" and p[0].get("tower:type") is None),
               key=lambda p: float(p[0]["height"]))
    minarets = [p for p in parts if p[0].get("tower:type") == "minaret" and p[0].get("name") != CLOCK_NAME]
    clock = next(p for p in parts if p[0].get("name") == CLOCK_NAME)

    def rounded(pair):
        return [round(pair[0], 1), round(pair[1], 1)]

    landmark = {
        "type": "shrine",
        "cells": SHRINE_CELLS,
        "osm_way": shrine["id"],
        "note": "Sizes in metres from OpenStreetMap; offsets are [east, north] from the centre of the courtyard.",
        "courtyard": yard,
        "wall_height": float(building[0]["height"]),
        "building": [round(building[2][1] - building[2][0], 1), round(building[2][3] - building[2][2], 1), float(building[0]["height"])],
        "building_offset": rounded(building[1]),
        "dome": {"offset": rounded(dome[1]), "diameter": round(dome[2][1] - dome[2][0], 1), "height": float(dome[0]["height"])},
        "minarets": [{"offset": rounded(m[1]), "diameter": round(m[2][1] - m[2][0], 1), "height": float(m[0]["height"])} for m in minarets],
        "clock_tower": {"offset": rounded(clock[1]), "height": float(clock[0]["height"])},
    }

    # الشوارع الأربعة: اتجاه أبعد نقطة من الحرم يجب أن يقع في ذراعها من الشبكة.
    bearings = {}
    for name, (arm, _key) in RADIAL.items():
        pts = [metres(p) for w in ways if w.get("tags", {}).get("name") == name and "highway" in w.get("tags", {}) for p in latlon(w)]
        if not pts:
            sys.exit("street missing from the data: " + name)
        if arm == "w":
            pts = [p for p in pts if p[0] < 0]
        far = max(pts, key=lambda p: math.hypot(*p))
        bearing = math.degrees(math.atan2(far[0], far[1])) % 360
        expected = {"n": 0, "e": 90, "s": 180, "w": 270}[arm]
        off = min(abs(bearing - expected), 360 - abs(bearing - expected))
        if off > 45:
            sys.exit("%s runs at %.0f degrees, not towards %s" % (name, bearing, arm))
        bearings[name] = round(bearing)
    ring = [metres(p) for w in ways if w.get("tags", {}).get("name") == RING for p in latlon(w)]
    ring_distance = round(min(math.hypot(*p) for p in ring))
    south = [metres(p) for w in ways if w.get("tags", {}).get("name") == SOUTH_BOULEVARD for p in latlon(w)]
    if not south or sum(p[1] for p in south) / len(south) > 0:
        sys.exit("the boulevard to the south is missing")

    # الفنادق في كل ربع ضمن كيلومتر من الحرم.
    hotels = Counter()
    for e in elements:
        if e.get("tags", {}).get("tourism") != "hotel":
            continue
        if e["type"] == "node":
            p = metres((e["lat"], e["lon"]))
        elif e["type"] == "way" and latlon(e):
            p = centroid([metres(q) for q in latlon(e)])
        else:
            continue
        if math.hypot(*p) < 1000:
            hotels[("N" if p[1] > 0 else "S") + ("E" if p[0] > 0 else "W")] += 1
    ranked = [q for q, _ in hotels.most_common()]
    blocks = {}
    for quarter, cells in OLD_CITY.items():
        for cell in cells:
            blocks["%d,%d" % cell] = "old_city"
    for cell, arm in WALKWAYS.items():
        blocks["%d,%d" % cell] = "walkway_" + arm
    for row in range(SHRINE_CELLS[0][0], SHRINE_CELLS[1][0] + 1):
        for col in range(SHRINE_CELLS[0][1], SHRINE_CELLS[1][1] + 1):
            blocks["%d,%d" % (row, col)] = "shrine"
    # الربعان الأكثر فنادق: نصف قطع المدينة القديمة فيهما فنادق، وقطع خارج السور القريبة من الشوارع كذلك.
    for quarter in ranked[:2]:
        for cell in OLD_CITY[quarter][::2]:
            blocks["%d,%d" % cell] = "hotels"
        for cell in OUTSIDE[quarter][-3:]:
            blocks["%d,%d" % cell] = "hotels"

    layout = {
        "schema_version": 1,
        "id": "najaf",
        "note": ("The old city of Holy Najaf around the shrine of Imam Ali, from OpenStreetMap data "
                 "(c) OpenStreetMap contributors, ODbL. Written by tools/make_najaf_map.py: the real street order and the shrine's "
                 "real sizes snapped to the 44 m road grid. The ring road (Al-Sur Street, %d to 600 m from the shrine in reality) "
                 "is three tiles (132 m) from it here, so the old city is about 1:3. The four streets to the shrine are "
                 "pedestrian near it in reality and in the game; cars reach them from the ring. The shrine is a landmark: "
                 "no road, traffic, police or rule in it.") % ring_distance,
        "name": {"ar": "النجف الأشرف", "en": "Holy Najaf"},
        "surface": "dry_asphalt",
        "style": "najaf",
        "chunk_cells": 2,
        "source": {
            "data": "OpenStreetMap",
            "attribution": "(c) OpenStreetMap contributors",
            "licence": "ODbL 1.0",
            "generated": date.today().isoformat(),
            "street_bearings_from_shrine": bearings,
            "ring_distance_m": ring_distance,
            "hotels_by_quarter": dict(hotels),
        },
        "grid": TOPOLOGY,
        "blocks": dict(sorted(blocks.items())),
        "landmark": landmark,
        "streets": STREETS,
        "beyond": {"n": "cemetery", "e": "city", "s": "city", "w": "city"},
        "spawn": {"cell": [8, 4], "arm": "s", "direction": "in"},
        "traffic": {"vehicles": 18, "pedestrians": 18, "chaos": 0.3},
        "cameras": [{"cell": [9, 4], "type": "red_light"}],
    }
    OUT.write_text(json.dumps(layout, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    print("wrote", OUT.relative_to(ROOT))
    print("courtyard", yard, "building", landmark["building"], "dome", landmark["dome"], "minarets", len(minarets))
    print("bearings", bearings, "ring", ring_distance, "hotels", dict(hotels))


if __name__ == "__main__":
    main()
