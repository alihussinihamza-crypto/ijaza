#!/usr/bin/env python3
"""يرسم شواخص المرور ملفات SVG أصلية في assets/signs/.

الأشكال والألوان وفق الاتفاقية الدولية للشواخص (مثلث تحذير بإطار أحمر، دائرة منع بإطار أحمر،
دائرة إلزام زرقاء، مستطيل إرشاد أزرق، مثمّن «قف»). **لم تُطابَق على دليل الشواخص الرسمي العراقي**
(لم يصلنا): كل شاخصة في data/signs.json تحمل verified = false حتى تُراجَع.

الرسم كله هنا بأشكال هندسية، والحروف والأرقام تُحوَّل من خط Cairo (رخصة OFL) إلى مسارات،
فلا يحتاج الملف خطاً عند العرض. الملف نفسه يُستعمل في «دليل السائق» وفي الشارع.

    python3 tools/make_signs.py      (يحتاج fonttools)   ثم   godot --headless --import
"""
import math
from pathlib import Path

from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "signs"
RED = "#c8102e"
BLUE = "#0b5cad"
WHITE = "#ffffff"
BLACK = "#16181b"
AMBER = "#f2b705"
GREEN = "#2e9e4f"
_font = None


def font() -> TTFont:
    global _font
    if _font is None:
        _font = instancer.instantiateVariableFont(TTFont(ROOT / "assets" / "fonts" / "Cairo-Variable.ttf"), {"wght": 800})
    return _font


def text(chars: str, cx: float, baseline: float, size: float, fill: str) -> str:
    """حروف بترتيبها البصري من اليسار إلى اليمين، مسارات لا نصاً."""
    face = font()
    glyphs = face.getGlyphSet()
    cmap = face.getBestCmap()
    scale = size / face["head"].unitsPerEm
    names = [cmap[ord(c)] for c in chars]
    width = sum(glyphs[n].width for n in names) * scale
    x = cx - width * 0.5
    parts = []
    for name in names:
        pen = SVGPathPen(glyphs)
        glyphs[name].draw(TransformPen(pen, (scale, 0, 0, -scale, x, baseline)))
        parts.append(f'<path d="{pen.getCommands()}" fill="{fill}"/>')
        x += glyphs[name].width * scale
    return "".join(parts)


def poly(points: list, fill: str, stroke: str = "none", width: float = 0) -> str:
    joined = " ".join(f"{x:.1f},{y:.1f}" for x, y in points)
    return f'<polygon points="{joined}" fill="{fill}" stroke="{stroke}" stroke-width="{width}" stroke-linejoin="round"/>'


def line(points: list, stroke: str, width: float, cap: str = "round") -> str:
    joined = " ".join(f"{x:.1f},{y:.1f}" for x, y in points)
    return f'<polyline points="{joined}" fill="none" stroke="{stroke}" stroke-width="{width}" stroke-linecap="{cap}" stroke-linejoin="round"/>'


def circle(cx: float, cy: float, r: float, fill: str, stroke: str = "none", width: float = 0) -> str:
    return f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="{fill}" stroke="{stroke}" stroke-width="{width}"/>'


def rect(x: float, y: float, w: float, h: float, fill: str, radius: float = 0, stroke: str = "none", width: float = 0) -> str:
    return f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{radius}" fill="{fill}" stroke="{stroke}" stroke-width="{width}"/>'


def path(d: str, stroke: str, width: float, fill: str = "none") -> str:
    return f'<path d="{d}" fill="{fill}" stroke="{stroke}" stroke-width="{width}" stroke-linecap="round" stroke-linejoin="round"/>'


def arrow(points: list, color: str, width: float = 20, head: float = 30) -> str:
    """سهم على خط متعدد النقاط، رأسه عند آخر نقطة."""
    (x0, y0), (x1, y1) = points[-2], points[-1]
    angle = math.atan2(y1 - y0, x1 - x0)
    tip = (x1 + math.cos(angle) * head * 0.55, y1 + math.sin(angle) * head * 0.55)
    left = (x1 + math.cos(angle + 2.3) * head, y1 + math.sin(angle + 2.3) * head)
    right = (x1 + math.cos(angle - 2.3) * head, y1 + math.sin(angle - 2.3) * head)
    return line(points, color, width, "butt") + poly([tip, left, right], color, color, 4)


# --- الأطر -------------------------------------------------------------------------

def warning(inner: str) -> str:
    return poly([(128, 20), (242, 222), (14, 222)], RED, RED, 14) + poly([(128, 58), (208, 202), (48, 202)], WHITE, WHITE, 6) + inner


def prohibit(inner: str, slash: bool = False) -> str:
    out = circle(128, 128, 112, RED) + circle(128, 128, 86, WHITE) + inner
    if slash:
        out += line([(67, 67), (189, 189)], RED, 20, "butt")
    return out


def mandatory(inner: str) -> str:
    return circle(128, 128, 112, BLUE, WHITE, 6) + inner


def guide(inner: str) -> str:
    return rect(22, 22, 212, 212, BLUE, 22, WHITE, 6) + inner


# --- الرسوم ------------------------------------------------------------------------

def person(cx: float, base: float, scale: float = 1.0, color: str = BLACK) -> str:
    s = scale
    return (circle(cx, base - 74 * s, 10 * s, color)
        + line([(cx, base - 60 * s), (cx, base - 30 * s)], color, 12 * s)
        + line([(cx - 14 * s, base), (cx, base - 30 * s), (cx + 16 * s, base)], color, 10 * s)
        + line([(cx - 18 * s, base - 38 * s), (cx, base - 56 * s), (cx + 18 * s, base - 40 * s)], color, 9 * s))


def car_front(cx: float, cy: float, color: str, scale: float = 1.0) -> str:
    s = scale
    return (poly([(cx - 26 * s, cy - 6 * s), (cx - 18 * s, cy - 26 * s), (cx + 18 * s, cy - 26 * s), (cx + 26 * s, cy - 6 * s),
                  (cx + 30 * s, cy - 6 * s), (cx + 30 * s, cy + 16 * s), (cx - 30 * s, cy + 16 * s), (cx - 30 * s, cy - 6 * s)], color, color, 3)
        + rect(cx - 28 * s, cy + 14 * s, 12 * s, 12 * s, color, 2) + rect(cx + 16 * s, cy + 14 * s, 12 * s, 12 * s, color, 2))


SIGNS = {
    # تنظيمية
    "stop": lambda: poly([(128 + 114 * math.cos(math.radians(22.5 + 45 * i)), 128 + 114 * math.sin(math.radians(22.5 + 45 * i))) for i in range(8)], RED, WHITE, 8)
        + text("ﻒﻗ", 128, 122, 96, WHITE) + text("STOP", 128, 188, 50, WHITE),
    "give_way": lambda: poly([(18, 34), (238, 34), (128, 228)], RED, RED, 14) + poly([(62, 60), (194, 60), (128, 176)], WHITE, WHITE, 6),
    "no_entry": lambda: circle(128, 128, 112, RED, WHITE, 6) + rect(52, 106, 152, 44, WHITE, 4),
    "speed_limit_30": lambda: prohibit(text("30", 128, 164, 104, BLACK)),
    "speed_limit_40": lambda: prohibit(text("40", 128, 164, 104, BLACK)),
    "speed_limit_60": lambda: prohibit(text("60", 128, 164, 104, BLACK)),
    "speed_limit_100": lambda: prohibit(text("100", 128, 160, 84, BLACK)),
    "no_parking": lambda: circle(128, 128, 112, RED) + circle(128, 128, 86, BLUE) + line([(67, 67), (189, 189)], RED, 20, "butt"),
    "no_stopping": lambda: circle(128, 128, 112, RED) + circle(128, 128, 86, BLUE) + line([(67, 67), (189, 189)], RED, 20, "butt")
        + line([(189, 67), (67, 189)], RED, 20, "butt"),
    "no_u_turn": lambda: prohibit(path("M 160 186 L 160 116 A 34 34 0 0 0 92 116 L 92 150", BLACK, 18) + poly([(92, 178), (70, 146), (114, 146)], BLACK), True),
    "no_left_turn": lambda: prohibit(arrow([(156, 190), (156, 122), (100, 122)], BLACK, 18, 28), True),
    "no_right_turn": lambda: prohibit(arrow([(100, 190), (100, 122), (156, 122)], BLACK, 18, 28), True),
    "no_overtaking": lambda: prohibit(car_front(92, 132, RED, 1.15) + car_front(164, 132, BLACK, 1.15)),
    "no_horn": lambda: prohibit(poly([(84, 112), (112, 112), (150, 84), (150, 172), (112, 144), (84, 144)], BLACK, BLACK, 4)
        + path("M 168 104 Q 186 128 168 152", BLACK, 9), True),
    "no_pedestrians": lambda: prohibit(person(128, 180, 1.25), True),
    "straight_only": lambda: mandatory(arrow([(128, 200), (128, 84)], WHITE, 24, 36)),
    "turn_right_only": lambda: mandatory(arrow([(96, 198), (96, 118), (170, 118)], WHITE, 24, 34)),
    "turn_left_only": lambda: mandatory(arrow([(160, 198), (160, 118), (86, 118)], WHITE, 24, 34)),
    "keep_right": lambda: mandatory(arrow([(92, 78), (170, 170)], WHITE, 24, 36)),
    "roundabout": lambda: mandatory("".join(
        path("M %.1f %.1f A 58 58 0 0 0 %.1f %.1f" % (128 + 58 * math.cos(a), 128 + 58 * math.sin(a), 128 + 58 * math.cos(a - 1.5), 128 + 58 * math.sin(a - 1.5)), WHITE, 18)
        + poly([(128 + 58 * math.cos(a - 1.95), 128 + 58 * math.sin(a - 1.95)),
                (128 + 84 * math.cos(a - 1.5), 128 + 84 * math.sin(a - 1.5)),
                (128 + 32 * math.cos(a - 1.5), 128 + 32 * math.sin(a - 1.5))], WHITE)
        for a in (0.3, 0.3 + 2.094, 0.3 + 4.189))),
    # تحذيرية
    "warn_crossroads": lambda: warning(line([(128, 96), (128, 192)], BLACK, 16, "butt") + line([(86, 144), (170, 144)], BLACK, 16, "butt")),
    "warn_side_road": lambda: warning(line([(128, 92), (128, 194)], BLACK, 20, "butt") + line([(128, 146), (172, 146)], BLACK, 12, "butt")),
    "warn_roundabout": lambda: warning("".join(
        path("M %.1f %.1f A 30 30 0 0 0 %.1f %.1f" % (128 + 30 * math.cos(a), 152 + 30 * math.sin(a), 128 + 30 * math.cos(a - 1.4), 152 + 30 * math.sin(a - 1.4)), BLACK, 10)
        + poly([(128 + 30 * math.cos(a - 1.9), 152 + 30 * math.sin(a - 1.9)),
                (128 + 46 * math.cos(a - 1.4), 152 + 46 * math.sin(a - 1.4)),
                (128 + 15 * math.cos(a - 1.4), 152 + 15 * math.sin(a - 1.4))], BLACK)
        for a in (0.3, 0.3 + 2.094, 0.3 + 4.189))),
    "warn_traffic_signals": lambda: warning(rect(108, 92, 40, 102, BLACK, 8) + circle(128, 112, 12, RED) + circle(128, 143, 12, AMBER) + circle(128, 174, 12, GREEN)),
    "warn_pedestrian_crossing": lambda: warning(person(122, 190, 0.92) + "".join(rect(86 + i * 22, 192, 12, 8, BLACK) for i in range(4))),
    "warn_children": lambda: warning(person(108, 194, 0.95) + person(150, 194, 0.72)),
    "warn_speed_bump": lambda: warning(path("M 76 180 L 100 180 Q 128 128 156 180 L 180 180", BLACK, 12)),
    "warn_road_narrows": lambda: warning(line([(102, 196), (102, 160), (116, 128), (116, 100)], BLACK, 11, "butt")
        + line([(154, 196), (154, 160), (140, 128), (140, 100)], BLACK, 11, "butt")),
    "warn_slippery": lambda: warning(car_front(128, 122, BLACK, 0.95)
        + path("M 104 150 q 12 14 0 26 q -12 12 0 22", BLACK, 7) + path("M 152 150 q 12 14 0 26 q -12 12 0 22", BLACK, 7)),
    "warn_bend_right": lambda: warning(path("M 112 198 L 112 160 Q 112 126 146 118", BLACK, 14) + poly([(166, 112), (140, 98), (144, 134)], BLACK)),
    "warn_bend_left": lambda: warning(path("M 144 198 L 144 160 Q 144 126 110 118", BLACK, 14) + poly([(90, 112), (116, 98), (112, 134)], BLACK)),
    "warn_two_way": lambda: warning(arrow([(108, 110), (108, 176)], BLACK, 12, 22) + arrow([(148, 190), (148, 124)], BLACK, 12, 22)),
    "warn_road_works": lambda: warning(person(112, 196, 0.9) + line([(132, 170), (160, 150)], BLACK, 8) + poly([(140, 196), (178, 196), (160, 172)], BLACK)),
    "warn_other_danger": lambda: warning(rect(120, 98, 16, 64, BLACK, 5) + circle(128, 184, 10, BLACK)),
    # إرشادية
    "parking": lambda: guide(text("P", 128, 182, 170, WHITE)),
    "hospital": lambda: guide(text("H", 128, 182, 170, WHITE)),
    "one_way": lambda: rect(14, 78, 228, 100, BLUE, 12, WHITE, 6) + arrow([(48, 128), (186, 128)], WHITE, 26, 40),
    "pedestrian_crossing": lambda: guide(poly([(128, 52), (212, 204), (44, 204)], WHITE) + person(124, 192, 1.0) + "".join(rect(86 + i * 22, 192, 12, 8, BLACK) for i in range(4))),
    "dead_end": lambda: guide(rect(114, 96, 28, 110, WHITE) + rect(70, 60, 116, 36, RED, 2, WHITE, 4)),
    "fuel_station": lambda: guide(rect(60, 48, 136, 160, WHITE, 8) + rect(96, 84, 44, 96, BLACK, 4) + rect(104, 92, 28, 26, WHITE)
        + path("M 140 124 L 158 124 L 158 168", BLACK, 8)),
    "bus_stop": lambda: guide(rect(56, 62, 144, 132, WHITE, 8) + rect(76, 86, 104, 70, BLACK, 10) + rect(86, 96, 84, 26, WHITE, 3)
        + circle(98, 164, 11, BLACK) + circle(158, 164, 11, BLACK)),
}


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    for sign_id, draw in SIGNS.items():
        svg = f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" width="256" height="256">{draw()}</svg>\n'
        (OUT / f"{sign_id}.svg").write_text(svg)
    print(f"{len(SIGNS)} signs -> {OUT}")


if __name__ == "__main__":
    main()
