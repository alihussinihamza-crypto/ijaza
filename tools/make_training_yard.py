#!/usr/bin/env python3
"""يولّد تخطيط ساحة التدريب data/maps/training_yard.json.

الساحة على طراز ساحات اختبار المرور العراقية كما تظهر في صور زوّدها صاحب المشروع:
مسار محيطي باتجاه واحد بخطوط برتقالية وأسهم بيضاء، منعطف متعرّج، خط توقف،
موقف على شكل T للرجوع، وموقف عمودي. أُضيف إليها ما طلبه الملخص: أقماع متعرجة،
مسار على شكل 8، ركن طولي، ومنحدر.

الأبعاد تقديرية من الصور، وليست من مخطط رسمي.

التخطيط يُرسم هنا على خريطة: u نحو الشرق (يمين)، v نحو الشمال (أعلى).
في اللعبة: x = -u (لأن +X يسار السائق المتجه شمالاً)، z = v.
الاتجاه بالدرجات: 0 شمالاً، 90 غرباً، 180 جنوباً، -90 شرقاً.

    python3 tools/make_training_yard.py
"""
import json
import math
from pathlib import Path

OUT = Path(__file__).resolve().parent.parent / "data" / "maps" / "training_yard.json"

HALF_W, HALF_L = 38.0, 53.0      # نصف عرض الساحة ونصف طولها حتى الحافة الخارجية للمسار
LANE = 4.2                        # عرض المسار المحيطي
CORNER = 9.0                      # نصف قطر زاوية الحافة الخارجية
BEND_FROM, BEND_TO, BEND_DEPTH = -28.0, 0.0, 6.0   # المنعطف المتعرّج في الضلع الجنوبي
NORTH, WEST, SOUTH, EAST = 0, 90, 180, -90


def world(u, v):
    return [round(-u, 2), round(v, 2)]


def bend(u):
    """إزاحة الضلع الجنوبي نحو الشمال عند المنعطف المتعرّج."""
    if u <= BEND_FROM or u >= BEND_TO:
        return 0.0
    return BEND_DEPTH * 0.5 * (1 - math.cos(2 * math.pi * (u - BEND_FROM) / (BEND_TO - BEND_FROM)))


def loop_edge(inset, gap=None):
    """حافة المسار المحيطي: مستطيل بزوايا مدوّرة، مزاح للداخل بمقدار inset.

    gap = (v_south, v_north): فتحة في الضلع الغربي (مدخل ممر موقف T). عندها يعود الخط مفتوحاً.
    """
    hw, hl, r = HALF_W - inset, HALF_L - inset, CORNER - inset
    points = []
    # الضلع الجنوبي من الغرب إلى الشرق، مع المنعطف المتعرّج.
    u = -(hw - r)
    while u <= hw - r + 1e-6:
        points.append((u, -hl + bend(u)))
        u += 1.5
    def arc(cu, cv, start):
        return [(cu + r * math.cos(math.radians(start + step * 15)), cv + r * math.sin(math.radians(start + step * 15))) for step in range(0, 7)]

    points += arc(hw - r, -(hl - r), -90) + arc(hw - r, hl - r, 0) + arc(-(hw - r), hl - r, 90)
    south_west = arc(-(hw - r), -(hl - r), 180)
    if gap is None:
        points += south_west
    else:
        points = [(-hw, gap[0])] + south_west + points + [(-hw, gap[1])]
    return [world(u, v) for u, v in points]


def polyline(points, color, width, closed=False):
    return {"color": color, "width": width, "closed": closed, "points": [world(u, v) for u, v in points]}


def rect(u0, v0, u1, v1, color="orange", width=0.15):
    return polyline([(u0, v0), (u1, v0), (u1, v1), (u0, v1)], color, width, True)


def circle(cu, cv, radius, color="white", width=0.12):
    points = [(cu + radius * math.cos(math.radians(a)), cv + radius * math.sin(math.radians(a))) for a in range(0, 360, 15)]
    return polyline(points, color, width, True)


def ring_cones(cu, cv, radius, count):
    return [world(cu + radius * math.cos(2 * math.pi * i / count), cv + radius * math.sin(2 * math.pi * i / count)) for i in range(count)]


lane_mid = HALF_W - LANE / 2
inner = HALF_W - LANE

# --- موقف T للرجوع: ممر شرقي-غربي يتفرع من الضلع الغربي، وساق تنزل جنوباً ---
BAR_S, BAR_N = 6.0, 10.4

lines = [
    {"color": "orange", "width": 0.18, "closed": True, "points": loop_edge(0.0)},
    {"color": "orange", "width": 0.18, "closed": False, "points": loop_edge(LANE, (BAR_S, BAR_N))},
]

STEM_W, STEM_E, STEM_S = -1.6, 1.6, -4.0
BAR_END = 22.0
lines += [
    polyline([(-inner, BAR_S), (STEM_W, BAR_S), (STEM_W, STEM_S), (STEM_E, STEM_S), (STEM_E, BAR_S), (BAR_END, BAR_S), (BAR_END, BAR_N)], "orange", 0.15),
    polyline([(STEM_W, STEM_S + 0.5), (STEM_E, STEM_S + 0.5)], "white", 0.3),
]

# --- موقف عمودي شمال الممر، وموقفان مجاوران مشغولان ---
GAR_S, GAR_N = BAR_N, BAR_N + 5.6
lines += [
    polyline([(-inner, BAR_N), (-31.6, BAR_N)], "orange", 0.15),
    polyline([(-10.6, BAR_N), (1.2, BAR_N), (1.2, GAR_N), (9.6, GAR_N), (9.6, BAR_N), (BAR_END, BAR_N)], "orange", 0.15),
    polyline([(4.0, BAR_N), (4.0, GAR_N)], "orange", 0.12),
    polyline([(6.8, BAR_N), (6.8, GAR_N)], "orange", 0.12),
    polyline([(4.0, GAR_N - 0.5), (6.8, GAR_N - 0.5)], "white", 0.3),
]

# --- ركن طولي شمال الممر بين سيارتين واقفتين ---
PAR_W, PAR_E, PAR_N = -24.6, -17.6, BAR_N + 2.5
lines += [
    polyline([(PAR_W - 7.0, BAR_N), (PAR_W - 7.0, PAR_N), (PAR_E + 7.0, PAR_N), (PAR_E + 7.0, BAR_N)], "orange", 0.15),
    polyline([(PAR_W, BAR_N), (PAR_W, PAR_N)], "white", 0.12),
    polyline([(PAR_E, BAR_N), (PAR_E, PAR_N)], "white", 0.12),
]

# --- خط توقف على الضلع الغربي قبل مدخل الممر ---
lines.append(polyline([(-HALF_W + 0.3, BAR_N + 3.0), (-inner - 0.3, BAR_N + 3.0)], "white", 0.45))

# --- مسار على شكل 8 ---
EIGHT = [(16.0, -13.0), (16.0, -33.0)]
EIGHT_R = 10.0
for cu, cv in EIGHT:
    lines.append(circle(cu, cv, EIGHT_R))

arrows = [
    {"position": world(-lane_mid, 34), "heading_deg": SOUTH},
    {"position": world(-lane_mid, -10), "heading_deg": SOUTH},
    {"position": world(-18, -HALF_L + LANE / 2), "heading_deg": EAST},
    {"position": world(31, -HALF_L + LANE / 2), "heading_deg": EAST},
    {"position": world(lane_mid, -15), "heading_deg": NORTH},
    {"position": world(lane_mid, 25), "heading_deg": NORTH},
    {"position": world(12, HALF_L - LANE / 2), "heading_deg": WEST},
    {"position": world(-18, HALF_L - LANE / 2), "heading_deg": WEST},
    {"position": world(-20, (BAR_S + BAR_N) / 2), "heading_deg": EAST},
]

# --- الأقماع ---
bend_cones = []
u = BEND_FROM
while u <= BEND_TO + 1e-6:
    bend_cones.append(world(u, -HALF_L + bend(u) - 0.25))
    bend_cones.append(world(u, -HALF_L + LANE + bend(u) + 0.25))
    u += 3.75
cone_groups = [
    {"id": "s_bend", "positions": bend_cones},
    {"id": "slalom", "positions": [world(-20, v) for v in (-38, -31, -24, -17, -10, -3)]},
    {"id": "figure_eight", "positions": ring_cones(*EIGHT[0], 3.2, 6) + ring_cones(*EIGHT[1], 3.2, 6)},
    {"id": "t_bay", "positions": [world(STEM_W - 0.3, BAR_S - 0.3), world(STEM_E + 0.3, BAR_S - 0.3), world(STEM_W - 0.3, STEM_S), world(STEM_E + 0.3, STEM_S)]},
    {"id": "garage", "positions": [world(3.7, BAR_N + 0.2), world(7.1, BAR_N + 0.2)]},
    {"id": "parallel", "positions": [world(PAR_W, BAR_N - 0.2), world(PAR_E, BAR_N - 0.2)]},
]

layout = {
    "schema_version": 2,
    "id": "training_yard",
    "note": "Generated by tools/make_training_yard.py. Styled after Iraqi traffic test yards as seen in photos supplied by the project owner. Dimensions are estimates from those photos, not an official drawing. Coordinates are [x, z] in metres: +Z is north, +X is west (the left of a driver facing north). heading_deg: 0 north, 90 west, 180 south, -90 east.",
    "name": {"ar": "ساحة التدريب", "en": "Training yard"},
    "size": [2 * HALF_W + 8, 2 * HALF_L + 8],
    "surface": "dry_asphalt",
    "spawn": {"position": world(-lane_mid, 40), "heading_deg": SOUTH},
    "lines": lines,
    "arrows": arrows,
    "cone_groups": cone_groups,
    "bays": [
        {
            "id": "reverse", "kind": "reverse",
            "name": {"ar": "الرجوع إلى موقف T", "en": "Reversing into the T bay"},
            "center": world(0, 0.9), "size": [STEM_E - STEM_W, 9.2], "heading_deg": NORTH, "either_direction": False,
        },
        {
            "id": "perpendicular", "kind": "perpendicular",
            "name": {"ar": "ركن عمودي", "en": "Perpendicular parking"},
            "center": world(5.4, (GAR_S + GAR_N) / 2), "size": [2.8, GAR_N - GAR_S], "heading_deg": NORTH, "either_direction": True,
        },
        {
            "id": "parallel", "kind": "parallel",
            "name": {"ar": "ركن طولي", "en": "Parallel parking"},
            "center": world((PAR_W + PAR_E) / 2, (BAR_N + PAR_N) / 2), "size": [PAR_N - BAR_N, PAR_E - PAR_W], "heading_deg": EAST, "either_direction": False,
        },
    ],
    "parked_cars": [
        {"center": world(2.6, GAR_S + 2.7), "heading_deg": NORTH, "size": [1.7, 4.2], "color": "8a8f98"},
        {"center": world(8.2, GAR_S + 2.7), "heading_deg": SOUTH, "size": [1.75, 4.4], "color": "f2b705"},
        {"center": world(PAR_W - 3.2, BAR_N + 1.25), "heading_deg": EAST, "size": [1.7, 4.2], "color": "c9ccd1"},
        {"center": world(PAR_E + 3.2, BAR_N + 1.25), "heading_deg": EAST, "size": [1.75, 4.4], "color": "8a8f98"},
    ],
    "ramps": [
        # شرق الساحة، ومدخله الجنوبي مكشوف من نهاية ممر موقف T: اقتراب مستقيم بلا عوائق.
        {"start": world(16, 14), "heading_deg": NORTH, "width": 6.0, "length": 11.0, "top_length": 5.0, "angle_deg": 7.0},
    ],
}

OUT.write_text(json.dumps(layout, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
cones = sum(len(group["positions"]) for group in cone_groups)
print(f"wrote {OUT.name}: {len(lines)} lines, {len(arrows)} arrows, {cones} cones, {len(layout['bays'])} bays")
