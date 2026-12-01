#!/usr/bin/env python3
"""يولّد تخطيط ساحة التدريب data/maps/training_yard.json.

الساحة منقولة عن ساحة اختبار حقيقية صوّرتها طائرة مسيّرة من فوقها (مقطع زوّده صاحب المشروع، خارج المستودع).
كل موضع هنا مقيس بالبكسل على اللقطة العمودية للمقطع (1280x714، اللحظة 27 ث)، ثم حُوّل إلى أمتار بمقياس واحد
S = 0.046 م لكل بكسل، أُخذ من سيارة الاختبار فيها (طولها نحو 100 بكسل، عرضها مع المرايا نحو 43).
الحافة الجنوبية خارج اللقطة: موضعها تقدير من اللقطات المائلة (القرار 160).

ما في الساحة (من الشمال إلى الجنوب، وبترتيب ما يفعله المتقدّم في المقطع):
- مسار محيطي باتجاه واحد عكس عقارب الساعة (جنوباً على الضلع الغربي، شرقاً في الجنوب، شمالاً في الشرق،
  غرباً في الشمال)، مسفلت أغمق من أرض الساحة، بحافتين صفراوين وأسهم بيضاء.
- الضلع الشمالي مرتفع: منحدر يصعده المتقدّم ويقف عليه ثم ينطلق (البدء على مرتفع)، حافته الداخلية جدار مائل.
- خطا توقف أبيضان عبر المسار: قبل الزاوية الشمالية الغربية، وعلى الضلع الغربي بعد مدخل الساحة الداخلية.
- الضلع الجنوبي يلتوي نحو الجنوب في وسطه (منعطف متعرّج).
- في الداخل ممر شرقي-غربي يُدخل إليه من الضلع الغربي: شماله صندوق الركن الطولي بخطين أبيضين،
  وموقفان عموديان إلى شرقه، وجنوبه ساق T يُركن فيها بالرجوع بين خطين أبيضين.
  الممر وساق T مسفلتان مثل المسار (خطّهما صاحب المشروع بالأحمر على اللقطة، القرار 180).
- الخطوط التي تحدّ المسار والممر تحمل boundary: لمسها بعجلة خطأ في الاختبار (القرار 181). الخط عبر أفواه
  الموقفين العموديين ليس حداً: يُعبر إليهما.

الخطوط صفراء: صاحب المشروع يسمّيها الخط الأصفر، ولونها البرتقالي في المقطع من تلوينه (السماء والسور مائلان
إلى الأخضر المزرق فيه).

إحداثيات الخريطة هنا: u نحو الشرق، v نحو الشمال. في اللعبة: x = -u (لأن +X يسار السائق المتجه شمالاً)، z = v.
الاتجاه بالدرجات: 0 شمالاً، 90 غرباً، 180 جنوباً، -90 شرقاً.

    python3 tools/make_training_yard.py
"""
import json
import math
import re
from pathlib import Path

OUT = Path(__file__).resolve().parent.parent / "data" / "maps" / "training_yard.json"

S = 0.046                          # متر لكل بكسل في اللقطة العمودية
# الأوجه الداخلية للأسوار بالبكسل: الغربي والشرقي والشمالي مقيسة، والجنوبي مقدَّر.
WALL_W, WALL_E, WALL_N, WALL_S = 198, 1162, 45, 765
PX0, PY0 = (WALL_W + WALL_E) / 2, (WALL_N + WALL_S) / 2
LANE = 3.6                         # عرض المسار المحيطي (المقيس 3.2 إلى 3.6)
NORTH, WEST, SOUTH, EAST = 0, 90, 180, -90


def m(px, py):
    """بكسل اللقطة -> (u, v) بالمتر."""
    return ((px - PX0) * S, (PY0 - py) * S)


def world(u, v):
    return [round(-u, 3), round(v, 3)]


def wp(px, py):
    return world(*m(px, py))


# --- المنحنيات ------------------------------------------------------------------

def fillet_path(vertices, radii, closed, step=0.5):
    """خط منكسر بزوايا مدوّرة: كل رأس يُستبدل بقوس نصف قطره من radii (بالمتر). يعيد نقاطاً كل step متر تقريباً."""
    pts = [m(*p) for p in vertices]
    count = len(pts)
    out = []

    def add_line(a, b):
        length = math.dist(a, b)
        pieces = max(1, int(math.ceil(length / step)))
        for i in range(pieces):
            t = i / pieces
            out.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t))

    corners = []
    for i in range(count):
        p = pts[i]
        r = radii[i]
        if (not closed and (i == 0 or i == count - 1)) or r <= 0:
            corners.append((p, p, None))
            continue
        a, b = pts[i - 1], pts[(i + 1) % count]
        d1 = ((p[0] - a[0]) / math.dist(a, p), (p[1] - a[1]) / math.dist(a, p))
        d2 = ((b[0] - p[0]) / math.dist(p, b), (b[1] - p[1]) / math.dist(p, b))
        turn = math.atan2(d1[0] * d2[1] - d1[1] * d2[0], d1[0] * d2[0] + d1[1] * d2[1])
        tangent = r * math.tan(abs(turn) / 2)
        enter = (p[0] - d1[0] * tangent, p[1] - d1[1] * tangent)
        leave = (p[0] + d2[0] * tangent, p[1] + d2[1] * tangent)
        side = 1 if turn > 0 else -1
        centre = (enter[0] - d1[1] * r * side, enter[1] + d1[0] * r * side)
        corners.append((enter, leave, (centre, r, turn)))
    for i in range(count if closed else count - 1):
        enter, leave, arc = corners[i]
        if arc is not None:
            centre, r, turn = arc
            start = math.atan2(enter[1] - centre[1], enter[0] - centre[0])
            pieces = max(2, int(math.ceil(abs(turn) * r / step)))
            for k in range(pieces):
                angle = start + turn * k / pieces
                out.append((centre[0] + r * math.cos(angle), centre[1] + r * math.sin(angle)))
        nxt = corners[(i + 1) % count]
        add_line(leave, nxt[0])
    if not closed:
        out.append(pts[-1])
    return out


def offset(points, distance, closed=True):
    """إزاحة خط بمقدار distance إلى يسار اتجاه السير (موجب) أو يمينه (سالب)."""
    result = []
    count = len(points)
    for i in range(count):
        a = points[i - 1] if (closed or i > 0) else points[i]
        b = points[(i + 1) % count] if (closed or i < count - 1) else points[i]
        dx, dy = b[0] - a[0], b[1] - a[1]
        length = math.hypot(dx, dy) or 1.0
        result.append((points[i][0] - dy / length * distance, points[i][1] + dx / length * distance))
    return result


def polyline(points, color="orange", width=0.15, closed=False):
    return {"color": color, "width": width, "closed": closed, "points": [world(u, v) for u, v in points]}


def bar(p0, p1, width=0.4):
    return polyline([m(*p0), m(*p1)], "white", width)


def along(points, spacing, closed=False, skip=None):
    """مواضع أقماع على خط كل spacing متر. skip(u, v) يُسقط ما لا يُزرع."""
    cones = []
    carry = 0.0
    count = len(points)
    for i in range(count if closed else count - 1):
        a, b = points[i], points[(i + 1) % count]
        length = math.dist(a, b)
        t = carry
        while t < length:
            u = a[0] + (b[0] - a[0]) * t / length
            v = a[1] + (b[1] - a[1]) * t / length
            if skip is None or not skip(u, v):
                cones.append(world(u, v))
            t += spacing
        carry = t - length
    return cones


# --- المسار المحيطي ---------------------------------------------------------------
# رؤوس خط الوسط بالبكسل بترتيب السير، ونصف قطر كل زاوية بالمتر.
RING = [
    ((1110, 534), 4.0),   # الزاوية الجنوبية الشرقية
    ((1110, 95), 4.0),    # الشمالية الشرقية
    ((260, 95), 4.0),     # الشمالية الغربية
    ((260, 596), 4.0),    # الجنوبية الغربية
    ((470, 596), 5.0),    # المنعطف المتعرّج: نزول إلى الجنوب
    ((610, 668), 5.0),
    ((754, 668), 5.0),    # ثم صعود حاد إلى الشمال
    ((853, 534), 5.0),
]
centre = fillet_path([p for p, _ in RING], [r for _, r in RING], True)
inner = offset(centre, LANE / 2)       # السير عكس العقارب: الداخل على اليسار
outer = offset(centre, -LANE / 2)

# --- الممر الداخلي ومداخله (بالبكسل) -----------------------------------------------
INNER_X = 260 + LANE / 2 / S            # الحافة الداخلية للضلع الغربي
CORR_N, CORR_S = 258, 350               # حافتا الممر
STEM_W, STEM_E, STEM_END = 612, 678, 560
CORR_EAST = 937
BOX = (572, 190, 745, 258)              # صندوق الركن الطولي
STALLS = [790, 860, 930]                # خطوط الموقفين العموديين
STALL_TOP = 150


def in_gap(u, v):
    """الحافة الداخلية للضلع الغربي مقطوعة عند مدخل الممر."""
    gu, _ = m(INNER_X, 0)
    _, top = m(0, CORR_N - 30)
    _, bottom = m(0, CORR_S + 10)
    return abs(u - gu) < 0.6 and bottom < v < top


def split(points, cut):
    """يقطع خطاً مغلقاً حيث cut(u, v) صحيح، فيعيد خطوطاً مفتوحة."""
    start = next(i for i, p in enumerate(points) if cut(*p))
    rolled = points[start:] + points[:start]
    pieces, current = [], []
    for p in rolled:
        if cut(*p):
            if len(current) > 1:
                pieces.append(current)
            current = []
        else:
            current.append(p)
    if len(current) > 1:
        pieces.append(current)
    return pieces


inner_pieces = split(inner, in_gap)
corridor_north = fillet_path([(INNER_X, CORR_N - 40), (INNER_X, CORR_N), (BOX[0], CORR_N)], [0, 1.6, 0], False)
corridor_south = fillet_path(
    [(INNER_X, CORR_S + 25), (INNER_X, CORR_S), (STEM_W, CORR_S), (STEM_W, STEM_END), (STEM_E, STEM_END),
     (STEM_E, CORR_S), (CORR_EAST, CORR_S), (CORR_EAST, CORR_N), (BOX[2], CORR_N)],
    [0, 1.6, 1.4, 0.05, 0.05, 1.4, 0.2, 0.05, 0], False)

# الجزء من الحافة الجنوبية للممر الذي يحدّه فعلاً: حتى زاويته الشمالية الشرقية. ما بعدها (غرباً على حافته الشمالية
# حتى الصندوق) أفواه الموقفين العموديين.
corridor_south_edge = fillet_path(
    [(INNER_X, CORR_S + 25), (INNER_X, CORR_S), (STEM_W, CORR_S), (STEM_W, STEM_END), (STEM_E, STEM_END),
     (STEM_E, CORR_S), (CORR_EAST, CORR_S), (CORR_EAST, CORR_N)],
    [0, 1.6, 1.4, 0.05, 0.05, 1.4, 0.2, 0], False)
stall_mouths = [m(CORR_EAST, CORR_N), m(BOX[2], CORR_N)]


def edge(points, width=0.15, closed=False):
    """خط أصفر يحدّ المسار أو الممر: لمسه بعجلة خطأ في الاختبار."""
    line = polyline(points, "yellow", width, closed)
    line["boundary"] = True
    return line


# حافتا المسار في المقطع أعرض من خطوط الداخل (نحو 6 بكسل: ربع متر).
lines = [edge(piece, 0.24) for piece in inner_pieces]
lines.append(edge(outer, 0.24, True))
lines += [edge(corridor_north), edge(corridor_south_edge), polyline(stall_mouths, "yellow")]
bx0, by0, bx1, by1 = BOX
lines.append(polyline([m(bx0, by0), m(bx1, by0), m(bx1, by1), m(bx0, by1)], "yellow", 0.15, True))
for x in STALLS:
    lines.append(polyline([m(x, STALL_TOP), m(x, CORR_N)], "yellow", 0.13))

# --- الإسفلت داخل الساحة: الممر الشرقي-الغربي وساق T (القرار 180) ---------------------------
# مضلع على خطوط الوسط للحواف نفسها، بزواياها المدوّرة: يبدأ على الحافة الداخلية للمسار قبل قوس المدخل الشمالي
# وينتهي عليها بعد قوس المدخل الجنوبي، فيُغلَق على الحافة نفسها حيث ينتهي إسفلت المسار.
FILLET_PX = 1.6 / S + 2
paved_outline = fillet_path(
    [(INNER_X, CORR_N - FILLET_PX), (INNER_X, CORR_N), (CORR_EAST, CORR_N), (CORR_EAST, CORR_S), (STEM_E, CORR_S),
     (STEM_E, STEM_END), (STEM_W, STEM_END), (STEM_W, CORR_S), (INNER_X, CORR_S), (INNER_X, CORR_S + FILLET_PX)],
    [0, 1.6, 0.05, 0.2, 1.4, 0.05, 0.05, 1.4, 1.6, 0], False)
paved_points = []
for point in paved_outline:
    if not paved_points or math.dist(point, paved_points[-1]) > 0.02:
        paved_points.append(point)
if math.dist(paved_points[0], paved_points[-1]) < 0.02:
    paved_points.pop()
paved = [{"id": "corridor", "points": [world(u, v) for u, v in paved_points]}]
# خطوط بيضاء: جانبا الصندوق الطويلان، ومدخل ساق T ونهايتها، وخطا التوقف على المسار.
STOP_TOP_X = 362                       # خط التوقف قبل الزاوية الشمالية الغربية (بعد نزول المنحدر)
STOP_WEST_Y = 372                      # خط التوقف على الضلع الغربي (بعد مدخل الممر)
lines += [
    bar((bx0 + 8, 205), (bx1 - 8, 205), 0.35),
    bar((bx0 + 4, by1), (bx1 - 4, by1), 0.35),
    bar((STEM_W + 3, 412), (STEM_E - 3, 412), 0.35),
    bar((STEM_W + 3, 522), (STEM_E - 3, 522), 0.35),
    bar((STOP_TOP_X, 95 - LANE / 2 / S + 3), (STOP_TOP_X, 95 + LANE / 2 / S - 3), 0.45),
    bar((260 - LANE / 2 / S + 3, STOP_WEST_Y), (260 + LANE / 2 / S - 3, STOP_WEST_Y), 0.45),
]

# --- المنحدر (الضلع الشمالي) --------------------------------------------------------
# الظل الهلالي في اللقطة يمتد من 590 إلى 930 بكسل (15.6 م): الجزء العالي. السفحان يمتدان أبعد قليلاً.
RAMP_MID_X = 750
RAMP_UP, RAMP_TOP, RAMP_DOWN, RAMP_HEIGHT = 6.5, 4.5, 6.5, 0.7
ramp_length = RAMP_UP + RAMP_TOP + RAMP_DOWN
ramp_inner_y = 95 + LANE / 2 / S + 0.25 / S       # الحافة الداخلية: خط المسار ثم حافة 25 سم
ramp_width = (ramp_inner_y - WALL_N) * S
ramp_centre_y = (ramp_inner_y + WALL_N) / 2
ramp_start = m(RAMP_MID_X + ramp_length / 2 / S, ramp_centre_y)   # القدم الشرقية: يُصعد من الشرق
ramps = [{
    "id": "hill", "start": world(*ramp_start), "heading_deg": WEST, "width": round(ramp_width, 3),
    "up": RAMP_UP, "top": RAMP_TOP, "down": RAMP_DOWN, "height": RAMP_HEIGHT,
    # حافة على الجهة اليسرى للصاعد (الداخل)، وجدار مائل تحتها حتى الأرض. الجهة اليمنى السور.
    "kerb_side": "left", "kerb_height": 0.2, "kerb_width": 0.15, "batter": 0.55,
}]

# --- الأسهم -------------------------------------------------------------------------
arrows = [
    {"position": wp(260, 262), "heading_deg": SOUTH},
    {"position": wp(260, 480), "heading_deg": SOUTH},
    {"position": wp(400, 598), "heading_deg": EAST},
    {"position": wp(675, 668), "heading_deg": EAST},
    {"position": wp(955, 534), "heading_deg": EAST},
    {"position": wp(1110, 360), "heading_deg": NORTH},
    {"position": wp(1110, 230), "heading_deg": NORTH},
]

# --- الأقماع: على الخطوط الصفراء كما في المقطع -------------------------------------
ramp_u0, _ = m(RAMP_MID_X - ramp_length / 2 / S - 10, 0)
ramp_u1, _ = m(RAMP_MID_X + ramp_length / 2 / S + 10, 0)
_, north_v = m(0, 140)


def on_ramp(u, v):
    return ramp_u0 < u < ramp_u1 and v > north_v


def near_wall(u, v):
    """الحافة الخارجية ملاصقة للسور في الشمال والشرق والغرب: الأقماع على الجنوبية وحدها."""
    _, v_bend = m(0, 560)
    return v > v_bend


cone_groups = [
    {"id": "ring_inner", "positions": [c for piece in inner_pieces for c in along(piece, 3.0, skip=on_ramp)]},
    {"id": "ring_outer", "positions": along(outer, 3.0, True, skip=near_wall)},
    {"id": "corridor", "positions": along(corridor_north, 2.5) + along(corridor_south, 2.5)},
    {"id": "stalls", "positions": [wp(x, STALL_TOP) for x in STALLS]},
]

# --- المواقف ---------------------------------------------------------------------
def bay_rect(px0, py0, px1, py1):
    (u0, v0), (u1, v1) = m(px0, py0), m(px1, py1)
    return world((u0 + u1) / 2, (v0 + v1) / 2), abs(u1 - u0), abs(v1 - v0)


box_centre, box_long, box_deep = bay_rect(bx0, by0, bx1, by1)
stem_centre, stem_w, stem_len = bay_rect(STEM_W, 412, STEM_E, STEM_END - 4)
stall_centre, stall_w, stall_len = bay_rect(STALLS[0], STALL_TOP, STALLS[1], CORR_N)
bays = [
    {
        "id": "parallel", "kind": "parallel",
        "name": {"ar": "صندوق الركن الطولي", "en": "Parallel parking box"},
        "center": box_centre, "size": [round(box_deep, 2), round(box_long, 2)], "heading_deg": EAST, "either_direction": True,
    },
    {
        "id": "reverse", "kind": "reverse",
        "name": {"ar": "ساق T (بالرجوع)", "en": "The T (reversing in)"},
        "center": stem_centre, "size": [round(stem_w, 2), round(stem_len, 2)], "heading_deg": NORTH, "either_direction": False,
    },
    {
        "id": "perpendicular", "kind": "perpendicular",
        "name": {"ar": "موقف عمودي", "en": "Perpendicular bay"},
        "center": stall_centre, "size": [round(stall_w, 2), round(stall_len, 2)], "heading_deg": NORTH, "either_direction": True,
    },
]

# --- الأسوار والعلامات المرسومة عليها ---------------------------------------------
corners_px = {"nw": (WALL_W, WALL_N), "ne": (WALL_E, WALL_N), "se": (WALL_E, WALL_S), "sw": (WALL_W, WALL_S)}
walls = [
    # سور بناء أبيض بأعمدة (الشمال والشرق والغرب)، وسياج ألواح منخفض في الجنوب تُرى منه المباني.
    {"from": wp(*corners_px["nw"]), "to": wp(*corners_px["ne"]), "style": "masonry", "inside": "south"},
    {"from": wp(*corners_px["ne"]), "to": wp(*corners_px["se"]), "style": "masonry", "inside": "west"},
    {"from": wp(*corners_px["sw"]), "to": wp(*corners_px["nw"]), "style": "masonry", "inside": "east"},
    {"from": wp(*corners_px["se"]), "to": wp(*corners_px["sw"]), "style": "fence", "inside": "north"},
]
# شواخص اللعبة نفسها (assets/signs) مرسومة على الوجه الداخلي للسور، في مواضع ما رُسم على السور في المقطع.
wall_signs = [
    {"sign": "no_horn", "position": wp(560, WALL_N), "facing": SOUTH},
    {"sign": "hospital", "position": wp(700, WALL_N), "facing": SOUTH},
    {"sign": "warn_other_danger", "position": wp(840, WALL_N), "facing": SOUTH},
    {"sign": "parking", "position": wp(WALL_E, 250), "facing": WEST},
    {"sign": "no_parking", "position": wp(WALL_E, 420), "facing": WEST},
    {"sign": "stop", "position": wp(WALL_E, 600), "facing": WEST},
]

# شاخصة «قف» على عمود عند الحافة الداخلية لقمة المنحدر، تواجه الصاعد (في المقطع عمود بلوحة حمراء هناك).
pole_signs = [
    {"sign": "stop", "position": wp(RAMP_MID_X - 20, ramp_inner_y + RAMP_HEIGHT * 0.55 / S + 8), "facing": EAST},
]

# --- ما حول الساحة (من اللقطة) --------------------------------------------------------
parked_cars = [
    # صف سيارات الاختبار البيضاء خارج السور الغربي، ومقدماتها نحو السور.
    *[{"center": wp(128, y), "heading_deg": EAST, "size": [1.7, 4.4], "color": "f1f2f0", "style": "sedan"} for y in (455, 512, 575, 632, 700)],
    # سيارتان واقفتان داخل الزاوية الجنوبية الشرقية، تحت المسار.
    {"center": wp(982, 668), "heading_deg": SOUTH, "size": [1.7, 4.4], "color": "eef0ee", "style": "sedan"},
    {"center": wp(1068, 668), "heading_deg": SOUTH, "size": [1.7, 4.4], "color": "e9ebe9", "style": "sedan"},
]
props = {
    # مظلات خيمية بلون الرمل خارج السور الغربي، وكشك أبيض بجانب كل منها، وسقيفة ظل داكنة.
    "tents": [{"center": wp(70, 60), "size": 5.2}, {"center": wp(100, 372), "size": 4.4}],
    "booths": [{"center": wp(150, 108), "size": [2.2, 2.6]}, {"center": wp(160, 382), "size": [1.6, 2.0]}],
    "shades": [{"center": wp(105, 188), "size": [6.4, 5.0], "height": 3.0}],
    # مبانٍ: كرفانات شمال الطريق، مبنى بطابقين جنوب السياج، وكرفان شرق الساحة.
    "buildings": [
        {"center": wp(320, -230), "size": [9.0, 3.2, 4.2], "color": "dcd6c8", "kind": "facade"},
        {"center": wp(700, -230), "size": [12.0, 3.4, 5.0], "color": "cfc9b9", "kind": "facade"},
        {"center": wp(1290, 120), "size": [4.0, 2.8, 7.0], "color": "b9c3c0", "kind": "facade"},
        {"center": wp(560, 960), "size": [26.0, 6.8, 9.0], "color": "e3cfb2", "kind": "facade"},
        {"center": wp(1000, 960), "size": [14.0, 4.0, 9.0], "color": "dccbb0", "kind": "shop"},
    ],
    "road": {"from": wp(0, -110), "to": wp(1400, -110), "width": 8.0},
    "palms": [wp(300, -150), wp(1240, 700)],
    "shrubs": [wp(420, -140), wp(1230, 330)],
    "lamps": [wp(375, 205), wp(160, 300), wp(1200, 600)],
}

centre_world = [world(u, v) for u, v in centre]
spawn = {"position": wp(1110, 470), "heading_deg": NORTH}

layout = {
    "schema_version": 3,
    "id": "training_yard",
    "note": "Generated by tools/make_training_yard.py from a drone video of a real Iraqi driving-test yard supplied by the project owner (kept outside the repository). Positions are measured in pixels on its straight-down frame and scaled by %.3f m per pixel from the test car; the south fence is estimated from the oblique frames. Not an official drawing. Coordinates are [x, z] in metres: +Z is north, +X is west (the left of a driver facing north). heading_deg: 0 north, 90 west, 180 south, -90 east." % S,
    "name": {"ar": "ساحة التدريب", "en": "Training yard"},
    "size": [round((WALL_E - WALL_W) * S, 2), round((WALL_S - WALL_N) * S, 2)],
    "surface": "dry_asphalt",
    "spawn": spawn,
    "walls": walls,
    "wall_signs": wall_signs,
    "pole_signs": pole_signs,
    "course": {
        # خط وسط المسار المحيطي باتجاه السير، مغلق. منه يُرسم المسار الأغمق وتُعدّ اللفّات.
        "lane_width": LANE,
        "centerline": centre_world,
        "stop_lines": [
            {"id": "north_west", "position": wp(STOP_TOP_X, 95)},
            {"id": "west", "position": wp(260, STOP_WEST_Y)},
        ],
        "hill": "hill",
        # فتحة الممر الداخلي في الحافة الداخلية للضلع الغربي: من يدخلها ينعطف يساراً (القرار 182).
        "entries": [{"id": "corridor", "position": wp(260, (CORR_N + CORR_S) / 2), "side": "left"}],
    },
    # مناطق مسفلتة غير المسار، مضلعات مغلقة.
    "paved": paved,
    "ramps": ramps,
    "lines": lines,
    "arrows": arrows,
    "cone_groups": cone_groups,
    "bays": bays,
    "parked_cars": parked_cars,
    "props": props,
}

text = json.dumps(layout, ensure_ascii=False, indent=1)
# أزواج الإحداثيات في سطر واحد: الملف أقصر بكثير ويُقرأ.
text = re.sub(r"\[\s*(-?[\d.]+),\s*(-?[\d.]+)\s*\]", r"[\1, \2]", text)
OUT.write_text(text + "\n", encoding="utf-8")
ring = sum(math.dist(centre[i], centre[(i + 1) % len(centre)]) for i in range(len(centre)))
cones = sum(len(group["positions"]) for group in cone_groups)
print(f"wrote {OUT.name}: yard {layout['size'][0]} x {layout['size'][1]} m, ring {ring:.1f} m, "
      f"ramp {ramp_length:.1f} x {ramp_width:.2f} m, {len(lines)} lines, {len(arrows)} arrows, {cones} cones, {len(bays)} bays")
for bay in bays:
    print(f"  bay {bay['id']}: {bay['size'][0]:.2f} x {bay['size'][1]:.2f} m")
