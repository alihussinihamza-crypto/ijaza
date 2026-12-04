#!/usr/bin/env python3
"""يولّد خريطة المدينة data/maps/city.json وقطع طرقها (city_*) في data/road_pieces.json.

مدينة عراقية من تصميمنا، بروح بغداد والمدن العراقية، لا نسخة من مكان حقيقي (القرار 301):
نهر يشقّها من الشمال إلى الجنوب عليه جسران، شارع شرياني بإشارات ضوئية يخرج جنوباً إلى طريق سريع عليه سيطرة،
شارع تجاري بجزرة وسطية مزروعة، سوق شعبي، مدرسة، جامعة وشارع طلابها، مستشفى بمدخل إسعاف، جامع، حديقة،
كورنيش على ضفتي النهر، وأحياء سكنية.

كل شيء هنا بيانات: الشوارع خطوط على شبكة القطع، ومن تلاقيها تُحسب أذرع كل قطعة ونوع كل ذراع،
ومنها يُختار التحكم (إشارة، قف للفرعي، لا شيء) وخطوط العبور والمطبات. القطع التي تحتاجها الخريطة تُكتب
في road_pieces.json باسم يصفها (city_...) وتُستبدل كلها عند كل توليد: لا تعدّلها يدوياً، عدّل هذا السكربت.

الأماكن (places) أسماء تختارها القائمة ويشير إليها ما يُكتب من مهمات: لكل مكان مفتاح اسمه في ui.csv،
وموضع بداية القيادة عنده، والقطع التي يشغلها إن كان معلماً يُبنى (مدرسة، جامعة، مستشفى، جامع، حديقة).

حدود السرعة أرقام لعب مؤقتة (انظر ملاحظة road_pieces.json): لا رقم جديد هنا، فقط 30 و 40 و 60 و 100
التي لها شواخص.

    python3 tools/make_city_map.py
"""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PIECES = ROOT / "data" / "road_pieces.json"
OUT = ROOT / "data" / "maps" / "city.json"

ROWS, COLS = 14, 14
RIVER_COL = 9

# أنواع الشوارع (مقاطع road_pieces.json). city_* تُكتب هنا، highway موجود أصلاً.
PROFILES = {
    "city_arterial": {
        "lane_offsets": [3.35, 6.85], "half_width": 8.6, "parking_strip": 0.0, "median_half": 1.6,
        "sidewalk": 3.6, "speed_limit_kmh": 60, "centre_line": "median", "major": True, "frontage": "shops",
        "storeys": [3, 6], "kerb_paint": True, "median_rail": True, "median_lamps": True,
    },
    "city_avenue": {
        "lane_offsets": [4.15, 7.65], "half_width": 9.4, "parking_strip": 0.0, "median_half": 2.4,
        "sidewalk": 4.4, "speed_limit_kmh": 40, "centre_line": "median", "major": True, "frontage": "shops",
        "storeys": [4, 8], "kerb_paint": True, "median_lamps": True, "median_garden": True,
    },
    "city_souq": {
        "lane_offsets": [1.7], "half_width": 5.6, "parking_strip": 2.2, "median_half": 0.0,
        "sidewalk": 3.8, "speed_limit_kmh": 30, "centre_line": "dashed", "frontage": "souq",
        "storeys": [2, 3], "double_parked": True,
    },
    "city_campus": {
        "lane_offsets": [1.75], "half_width": 5.7, "parking_strip": 2.2, "median_half": 0.0,
        "sidewalk": 4.0, "speed_limit_kmh": 30, "centre_line": "dashed", "frontage": "shops",
        "storeys": [2, 4], "kerb_paint": True,
    },
    "city_local": {
        "lane_offsets": [1.6], "half_width": 5.4, "parking_strip": 2.2, "median_half": 0.0,
        "sidewalk": 3.0, "speed_limit_kmh": 30, "centre_line": "dashed", "frontage": "houses",
        "storeys": [1, 3],
    },
}
SHORT = {"city_arterial": "art", "city_avenue": "ave", "city_souq": "souq", "city_campus": "cam",
         "city_local": "loc", "highway": "hw"}
MAJOR = {"city_arterial", "city_avenue", "highway"}

# الشوارع: (نوع، [خلايا متتالية (صف، عمود)]). الصفوف من الشمال إلى الجنوب، والأعمدة من الغرب إلى الشرق.
def run(profile, cells):
    return (profile, cells)

def row_run(profile, row, c0, c1):
    return run(profile, [(row, c) for c in range(c0, c1 + 1)])

def col_run(profile, col, r0, r1):
    return run(profile, [(r, col) for r in range(r0, r1 + 1)])

STREETS = [
    # الشارع الشرياني من الحد الشمالي إلى الجنوب، ثم الطريق السريع إلى الحد الجنوبي.
    col_run("city_arterial", 4, 0, 11),
    col_run("highway", 4, 11, 13),
    # الشارع التجاري بجزرته المزروعة، من الحد الغربي إلى الشرقي عبر الجسر الأول.
    row_run("city_avenue", 4, 0, 13),
    # الشريان الجنوبي من الغرب إلى الشرق عبر الجسر الثاني.
    row_run("city_arterial", 10, 0, 13),
    # شارع المدرسة والحي الغربي.
    col_run("city_local", 1, 1, 10),
    row_run("city_local", 1, 1, 7),
    row_run("city_local", 7, 1, 7),
    # شارع الحي الشمالي ثم السوق ثم الحي الجنوبي.
    col_run("city_local", 7, 1, 4),
    col_run("city_souq", 7, 4, 7),
    col_run("city_local", 7, 7, 10),
    # الضفة الشرقية: شارع الحي من الحد الشمالي، ثم شارع الجامعة.
    col_run("city_local", 11, 0, 4),
    col_run("city_campus", 11, 4, 10),
]

# التحكم في التقاطعات حيث لا يكفي الحساب (الإشارة على الشارع الشرياني والتجاري).
CONTROL = {
    (4, 4): "signals", (4, 7): "signals", (4, 11): "signals", (7, 4): "signals", (10, 4): "signals",
    (4, 1): "signals", (10, 11): "signals",
}
SCHOOL = {(2, 1), (3, 1)}
SCHOOL_CROSSING = (3, 1)
CAMPUS_CROSSINGS = {(6, 11): ["s"], (8, 11): ["n"]}
SOUQ = {(5, 7), (6, 7)}
BRIDGES = {(4, RIVER_COL), (10, RIVER_COL)}
CHECKPOINT = (12, 4)
UTURN = {(2, 4), (8, 4), (4, 2), (4, 12), (10, 2), (10, 6)}
BUMPS = {(8, 1): ["n"], (2, 7): ["s"], (9, 7): ["n"], (2, 11): ["s"]}
# المركبة تبطئ في السوق كما تبطئ عند المطب: منطقة بطيئة على مساراته (لا حدّ قانوني جديد، الشاخصة 30).
SOUQ_SLOW_KMH = 15
# المشاة يتوزعون على خطوط العبور بأوزانها: السوق والمدرسة والجامعة أكثر زحاماً.
CROWDS = {"souq": 3, "school": 2, "campus": 3}

# الأماكن: القائمة تختار منها موضع بداية القيادة، والمعالم منها تُبنى على قطعها.
PLACES = [
    {"id": "souq", "kind": "souq", "key": "PLACE_SOUQ", "spawn": {"cell": [5, 7], "arm": "n", "direction": "in"},
     "cells": [[5, 5], [6, 6]], "also": [[[5, 8], [6, 8]]]},
    {"id": "school", "kind": "school", "key": "PLACE_SCHOOL", "spawn": {"cell": [1, 1], "arm": "e", "direction": "in"},
     "cells": [[2, 2], [3, 3]], "front": "w"},
    {"id": "university", "kind": "university", "key": "PLACE_UNIVERSITY", "spawn": {"cell": [5, 11], "arm": "n", "direction": "in"},
     "cells": [[5, 12], [9, 13]], "front": "w"},
    {"id": "hospital", "kind": "hospital", "key": "PLACE_HOSPITAL", "spawn": {"cell": [8, 4], "arm": "n", "direction": "in"},
     "cells": [[8, 2], [9, 3]], "front": "e"},
    {"id": "mosque", "kind": "mosque", "key": "PLACE_MOSQUE", "spawn": {"cell": [7, 2], "arm": "w", "direction": "in"},
     "cells": [[5, 2], [6, 3]], "front": "s"},
    {"id": "park", "kind": "park", "key": "PLACE_PARK", "spawn": {"cell": [7, 6], "arm": "e", "direction": "in"},
     "cells": [[8, 5], [9, 6]], "front": "n"},
    {"id": "avenue", "kind": "avenue", "key": "PLACE_AVENUE", "spawn": {"cell": [4, 2], "arm": "w", "direction": "in"}},
    {"id": "bridge", "kind": "bridge", "key": "PLACE_BRIDGE", "spawn": {"cell": [10, 8], "arm": "w", "direction": "in"}},
    {"id": "residential", "kind": "residential", "key": "PLACE_RESIDENTIAL", "spawn": {"cell": [2, 7], "arm": "n", "direction": "in"}},
    {"id": "expressway", "kind": "expressway", "key": "PLACE_EXPRESSWAY", "spawn": {"cell": [9, 4], "arm": "n", "direction": "in"}},
]
DEFAULT_PLACE = "avenue"

STREET_NAMES = [
    {"key": "STREET_RASHEED", "cells": [[2, 4], [8, 4]]},
    {"key": "STREET_PALESTINE", "cells": [[4, 2], [4, 12]]},
    {"key": "STREET_SOUQ", "cells": [[5, 7]]},
    {"key": "STREET_UNIVERSITY", "cells": [[6, 11]]},
    {"key": "STREET_KARRADA", "cells": [[10, 2], [10, 12]]},
]

DIRS = {"n": (-1, 0), "s": (1, 0), "w": (0, -1), "e": (0, 1)}
OPPOSITE = {"n": "s", "s": "n", "e": "w", "w": "e"}


def build_arms():
    arms = {}
    for profile, cells in STREETS:
        for i, cell in enumerate(cells):
            for j in (i - 1, i + 1):
                if 0 <= j < len(cells):
                    other = cells[j]
                    step = (other[0] - cell[0], other[1] - cell[1])
                    side = next(d for d, v in DIRS.items() if v == step)
                    arms.setdefault(cell, {})[side] = profile
            # أول الشارع وآخره على حد الخريطة: ذراع على امتداده يخرج منها.
            if i in (0, len(cells) - 1) and len(cells) > 1:
                inner = cells[1] if i == 0 else cells[-2]
                back = (cell[0] - inner[0], cell[1] - inner[1])
                r, c = cell[0] + back[0], cell[1] + back[1]
                if not (0 <= r < ROWS and 0 <= c < COLS):
                    side = next(d for d, v in DIRS.items() if v == back)
                    arms.setdefault(cell, {})[side] = profile
    # كل ذراع يجب أن يقابله ذراع من النوع نفسه، أو يخرج من الخريطة.
    for cell, sides in arms.items():
        for side, profile in sides.items():
            r, c = cell[0] + DIRS[side][0], cell[1] + DIRS[side][1]
            if 0 <= r < ROWS and 0 <= c < COLS:
                facing = arms.get((r, c), {}).get(OPPOSITE[side])
                assert facing == profile, f"{cell} {side}: {profile} meets {facing}"
    return arms


def piece_for(cell, sides):
    count = len(sides)
    majors = [s for s, p in sides.items() if p in MAJOR]
    piece = {"arms": dict(sorted(sides.items()))}
    straight = count == 2 and (set(sides) == {"n", "s"} or set(sides) == {"e", "w"})
    same = len(set(sides.values())) == 1
    tags = []
    if count >= 3:
        if cell in CONTROL:
            control = CONTROL[cell]
        elif majors and len(majors) < count:
            control = "stop_minor"
        else:
            control = "none"
        piece["control"] = control
        tags.append({"signals": "sig", "stop_minor": "stop", "none": "free"}[control])
        if control == "signals":
            piece["crossings"] = sorted(sides)
        elif control == "stop_minor":
            piece["crossings"] = sorted(s for s in sides if sides[s] not in MAJOR)
        if majors:
            piece["uturn_forbidden"] = True
    else:
        piece["control"] = "none"
        has_median = all(PROFILES.get(p, {}).get("median_half", 1.5 if p == "highway" else 0) > 0 for p in sides.values())
        if straight and has_median:
            if cell in UTURN:
                piece["uturn"] = True
                tags.append("uturn")
            else:
                piece["median_through"] = True
        if not same:
            tags.append("to")
    if cell in SCHOOL:
        piece["school"] = True
        piece["bumps"] = sorted(sides)
        tags.append("school")
        if cell == SCHOOL_CROSSING:
            piece["crossings"] = ["s"]
            piece["crowd"] = CROWDS["school"]
            tags.append("x")
    if cell in BUMPS:
        piece["bumps"] = BUMPS[cell]
        tags.append("bump" + "".join(BUMPS[cell]))
    if cell in SOUQ:
        # ممر واحد عند الطرف الشمالي: الطرف الآخر للسيارات الواقفة صفّين.
        piece["crossings"] = ["n"]
        piece["slow_kmh"] = SOUQ_SLOW_KMH
        piece["crowd"] = CROWDS["souq"]
        tags.append("market")
    if cell in CAMPUS_CROSSINGS:
        piece["crossings"] = CAMPUS_CROSSINGS[cell]
        piece["crowd"] = CROWDS["campus"]
        tags.append("x" + "".join(CAMPUS_CROSSINGS[cell]))
    if cell in BRIDGES:
        piece["bridge"] = True
        tags.append("bridge")
    if cell == CHECKPOINT:
        piece["checkpoint"] = True
        piece.pop("uturn", None)
        piece["median_through"] = True
        tags.append("checkpoint")
    name = "city_" + "_".join(f"{s}{SHORT[p]}" for s, p in sorted(sides.items()))
    if tags:
        name += "_" + "_".join(tags)
    return name, piece


TILE_M = 44.0
ZONE_MIX = {"souq": "market", "school": "school", "university": "university"}


def cell_center(r, c):
    """The same as RoadNetwork.cell_center: +X west, +Z north, the map centred on the origin."""
    return [round(((COLS - 1) * 0.5 - c) * TILE_M, 1), round(((ROWS - 1) * 0.5 - r) * TILE_M, 1)]


def people_zones():
    zones = []
    for place in PLACES:
        mix = ZONE_MIX.get(place["kind"])
        if not mix:
            continue
        (r0, c0), (r1, c1) = place["cells"]
        a, b = cell_center(r0, c0), cell_center(r1, c1)
        span = max(abs(a[0] - b[0]), abs(a[1] - b[1])) + TILE_M
        zones.append({"mix": mix, "at": [round((a[0] + b[0]) / 2, 1), round((a[1] + b[1]) / 2, 1)],
                      "radius": round(span * 0.5 + 26.0, 1)})
    return zones


def main():
    arms = build_arms()
    pieces_doc = json.loads(PIECES.read_text(encoding="utf-8"))
    pieces_doc["profiles"] = {k: v for k, v in pieces_doc["profiles"].items() if not k.startswith("city_")}
    pieces_doc["profiles"].update(PROFILES)
    pieces_doc["pieces"] = {k: v for k, v in pieces_doc["pieces"].items() if not k.startswith("city_")}
    grid = [["." for _ in range(COLS)] for _ in range(ROWS)]
    for cell, sides in sorted(arms.items()):
        name, piece = piece_for(cell, sides)
        known = pieces_doc["pieces"].get(name)
        assert known is None or known == piece, f"two different pieces named {name}"
        pieces_doc["pieces"][name] = piece
        grid[cell[0]][cell[1]] = name

    blocks = {}
    for r in range(ROWS):
        for c in range(COLS):
            if grid[r][c] != ".":
                continue
            kind = "houses"
            if c == RIVER_COL:
                kind = "river"
            elif c in (RIVER_COL - 1, RIVER_COL + 1):
                kind = "riverside"
            elif r >= 11 and c not in (0, 13):
                kind = "open" if r >= 12 else "houses"
            elif 5 <= r <= 9 and c >= 12:
                kind = "houses"
            elif (r in (2, 3) and c in (5, 6)) or (r in (8, 9) and c == 8):
                kind = "towers"
            blocks[f"{r},{c}"] = kind
    for place in PLACES:
        rects = ([place["cells"]] if "cells" in place else []) + place.get("also", [])
        for (r0, c0), (r1, c1) in rects:
            for r in range(r0, r1 + 1):
                for c in range(c0, c1 + 1):
                    assert grid[r][c] == ".", f"{place['id']} sits on a road at {r},{c}"
                    blocks[f"{r},{c}"] = "place:" + place["id"]
        spawn = place["spawn"]
        sides = arms.get(tuple(spawn["cell"]), {})
        assert spawn["arm"] in sides, f"{place['id']}: spawn is not on a road arm"

    default = next(p for p in PLACES if p["id"] == DEFAULT_PLACE)
    layout = {
        "schema_version": 1,
        "id": "city",
        "note": ("A fictional Iraqi city of our own design in the spirit of Baghdad and Iraqi cities, not a copy of a real "
                 "place (decision 301). Written by tools/make_city_map.py: edit the script, not this file. Rows run north "
                 "to south, columns west to east. A river crosses it north to south (column %d) under two bridges. "
                 "places are named spots the menu can start a drive at and missions can refer to; place blocks are "
                 "built as landmarks on their cells. Speed limits are game placeholders (road_pieces.json)." % RIVER_COL),
        "name": {"ar": "المدينة", "en": "The city"},
        "surface": "dry_asphalt",
        "style": "city",
        "chunk_cells": 2,
        "grid": grid,
        "blocks": blocks,
        "river": {"col": RIVER_COL, "depth": 1.7},
        "beyond": {"s": "open"},
        # Who walks where (data/people_mix.json): the city's own mix, with school, campus and market crowds.
        "people_mix": "downtown",
        "people_zones": people_zones(),
        "places": PLACES,
        "spawn": default["spawn"],
        "streets": STREET_NAMES,
        "backdrop": {"cell": [4, 7], "radius": 34.0, "height": 9.0},
        "traffic": {"vehicles": 30, "pedestrians": 40, "chaos": 0.3},
        "cameras": [{"cell": [4, 4], "type": "red_light"}, {"cell": [6, 4], "type": "speed"},
                    {"cell": [10, 4], "type": "red_light"}],
    }
    OUT.write_text(json.dumps(layout, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    PIECES.write_text(json.dumps(pieces_doc, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    used = sorted({name for row in grid for name in row if name != "."})
    print(f"city: {ROWS}x{COLS} tiles, {sum(1 for row in grid for n in row if n != '.')} road tiles, {len(used)} pieces")
    for row in grid:
        print(" ".join(("#" if n != "." else (".")) for n in row))


if __name__ == "__main__":
    main()
