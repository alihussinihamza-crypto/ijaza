#!/usr/bin/env python3
"""يرسم إعلانات الشوارع في أطالس لكل مجموعة (القرارات 350 وما بعده).

    python3 tools/make_ads.py <مجلد الصور>     المجموعتان: الخاصة (بالصور) والعامة (أشكال وكتابة)
    python3 tools/make_ads.py --public          العامة وحدها (لا تحتاج صوراً)
    ثم   godot --headless --import

النصوص والألوان وترتيب الخانات كلها من data/ads.json: لا نص يراه اللاعب هنا.
المجموعة الخاصة تُكتب في assets/ads/private/ (خارج المستودع: صور أشخاص حقيقيين)، والعامة في assets/ads/public/.
الصورة تُعرَّف في البيانات بمفتاح محايد (donut, doctor_photo...)، ويُبحث عنها في المجلد بملف يحمل المفتاح في اسمه.
لكل مجموعة أطلسان: عريض (خانات 2:1 للوحات الطرق والشاحنات) وطويل (9:16 للجدران وألواح الأرصفة).
يُرسم كل إعلان بضعف مقاسه ثم يُصغَّر (حواف ناعمة)، والعربية تُشكَّل بـ libraqm (Pillow مبني بها: يُفحص).
وتُكتب ملفات .import معها: مضغوطة للبطاقة بمستويات تصغير (القرار 233)، لأن المجلد الخاص لا يدخل المستودع.
"""
import json
import math
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont, features

ROOT = Path(__file__).resolve().parent.parent
DATA = json.loads((ROOT / "data" / "ads.json").read_text(encoding="utf-8"))
FONT = ROOT / "assets" / "fonts" / "Cairo-Variable.ttf"
SS = 2  # يُرسم بضعف المقاس
IMPORT = """[remap]

importer="texture"
type="CompressedTexture2D"

[deps]

source_file="res://{path}"

[params]

compress/mode=2
compress/high_quality=false
compress/lossy_quality=0.9
compress/uastc_level=0
compress/rdo_quality_loss=0.0
compress/hdr_compression=1
compress/normal_map=0
compress/channel_pack=0
mipmaps/generate=true
mipmaps/limit=-1
roughness/mode=0
roughness/src_normal=""
process/channel_remap/red=0
process/channel_remap/green=1
process/channel_remap/blue=2
process/channel_remap/alpha=3
process/fix_alpha_border=false
process/premult_alpha=false
process/normal_map_invert_y=false
process/hdr_as_srgb=false
process/hdr_clamp_exposure=false
process/size_limit=0
detect_3d/compress_to=0
"""

_fonts = {}


def font(size: int, weight: int) -> ImageFont.FreeTypeFont:
    key = (size, weight)
    if key not in _fonts:
        face = ImageFont.truetype(str(FONT), size, layout_engine=ImageFont.Layout.RAQM)
        face.set_variation_by_axes([weight, 0])
        _fonts[key] = face
    return _fonts[key]


def rgb(hex_color: str, alpha: int = 255) -> tuple:
    return tuple(int(hex_color[i:i + 2], 16) for i in (0, 2, 4)) + (alpha,)


def text_width(text: str, face) -> float:
    return face.getlength(text, direction="rtl", language="ar")


def wrap(text: str, face, width: float) -> list:
    """يلفّ النص على كلمات حتى لا يتجاوز سطر العرض. الأسطر متوازنة: لا كلمة وحيدة في الأخير إن أمكن."""
    words = text.split()
    lines = []
    current = ""
    for word in words:
        trial = (current + " " + word).strip()
        if current and text_width(trial, face) > width:
            lines.append(current)
            current = word
        else:
            current = trial
    if current:
        lines.append(current)
    if len(lines) == 2 and len(lines[1].split()) == 1 and len(lines[0].split()) > 2:
        first = lines[0].split()
        moved = [" ".join(first[:-1]), first[-1] + " " + lines[1]]
        if text_width(moved[1], face) <= width:
            lines = moved
    return lines


def fit(text: str, width: float, height: float, weight: int, start: int, max_lines: int, leading: float = 1.12):
    """أكبر مقاس يسع فيه النص العرض والارتفاع وعدد الأسطر."""
    size = start
    while size > 10:
        face = font(size, weight)
        lines = wrap(text, face, width)
        if len(lines) <= max_lines and len(lines) * size * leading * 1.25 <= height \
                and all(text_width(line, face) <= width for line in lines):
            return face, lines, size
        size -= 2
    face = font(size, weight)
    return face, wrap(text, face, width), size


def draw_lines(draw, lines, face, size, x, y, color, align="right", leading=1.12):
    """يكتب أسطراً عربية. x حافة السطر اليمنى (right) أو مركزه (center). يعيد أسفل آخر سطر."""
    step = size * leading * 1.25
    for line in lines:
        anchor = "ra" if align == "right" else "ma"
        draw.text((x, y), line, font=face, fill=color, anchor=anchor, direction="rtl", language="ar")
        y += step
    return y


def pill(draw, text, face, right, top, back, ink, pad_x, pad_y, align="right"):
    """شريط صغير مدوّر حوله نص (اسم المحل، وسم الحملة)."""
    width = text_width(text, face)
    box = draw.textbbox((0, 0), text, font=face, anchor="la", direction="rtl", language="ar")
    height = box[3] - box[1]
    if align == "center":
        left = right - width / 2 - pad_x
        rect = (left, top, left + width + pad_x * 2, top + height + pad_y * 2)
    else:
        rect = (right - width - pad_x * 2, top, right, top + height + pad_y * 2)
    draw.rounded_rectangle(rect, radius=(rect[3] - rect[1]) / 2, fill=back)
    draw.text(((rect[0] + rect[2]) / 2, rect[1] + pad_y - box[1]), text, font=face, fill=ink, anchor="ma",
              direction="rtl", language="ar")
    return rect


def cover(image: Image.Image, size: tuple, crop=None) -> Image.Image:
    """يقصّ الصورة (crop: كسور الطول والعرض) ثم يملأ بها المقاس من غير تشويه، مركز القص في الوسط."""
    w, h = image.size
    if crop:
        image = image.crop((int(crop[0] * w), int(crop[1] * h), int(crop[2] * w), int(crop[3] * h)))
        w, h = image.size
    target = size[0] / size[1]
    if w / h > target:
        new_w = int(h * target)
        image = image.crop(((w - new_w) // 2, 0, (w - new_w) // 2 + new_w, h))
    else:
        new_h = int(w / target)
        # القص من الأعلى قليلاً: الوجوه في أعلى الصورة.
        top = int((h - new_h) * 0.4)
        image = image.crop((0, top, w, top + new_h))
    return image.resize(size, Image.LANCZOS)


def shadow(canvas: Image.Image, mask: Image.Image, offset=(0, 10), blur=18, alpha=90):
    """ظل ناعم تحت شكل (القناع بمقاس اللوح)."""
    shade = Image.new("L", canvas.size, 0)
    shade.paste(mask.point(lambda v: v * alpha // 255), offset)
    shade = shade.filter(ImageFilter.GaussianBlur(blur))
    dark = Image.new("RGBA", canvas.size, (0, 0, 0, 255))
    canvas.paste(dark, (0, 0), shade)


def theme(entry: dict) -> dict:
    return {key: rgb(value) for key, value in DATA["themes"][entry.get("theme", "campaign")].items()}


def texts(entry: dict) -> dict:
    block = DATA["texts"].get(entry.get("text", ""), {})
    sub = block.get(entry.get("sub", "sub"), block.get("sub", {}))
    return {
        "brand": block.get("brand", {}).get("ar", ""),
        "headline": block.get("headline", {}).get("ar", ""),
        "sub": sub.get("ar", ""),
        "tag": DATA["campaign_tag"]["ar"] if entry.get("kind") == "safety" else "",
    }


# ------------------------------------------------------------ زخارف وأيقونات

def decor_back(canvas, entry, colors, area):
    """زخرفة خفيفة في الخلفية: دوائر كبيرة شفافة، أو خطوط عبور مشاة."""
    layer = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    x0, y0, x1, y1 = area
    w, h = x1 - x0, y1 - y0
    if entry.get("decor") == "zebra":
        stripe = w / 9
        for i in range(0, 10, 2):
            d.polygon([(x0 + i * stripe, y1), (x0 + (i + 1) * stripe, y1),
                       (x0 + (i + 1) * stripe + stripe * 0.6, y1 - h * 0.22), (x0 + i * stripe + stripe * 0.6, y1 - h * 0.22)],
                      fill=colors["ink"][:3] + (26,))
    else:
        d.ellipse((x0 + w * 0.55, y0 - h * 0.5, x0 + w * 1.35, y0 + h * 0.75), fill=colors["panel"][:3] + (150,))
        d.ellipse((x0 - w * 0.25, y0 + h * 0.62, x0 + w * 0.35, y0 + h * 1.4), fill=colors["panel"][:3] + (110,))
    canvas.alpha_composite(layer)


def icon(canvas, name, colors, center, radius):
    """أيقونات مرسومة بأشكال (المجموعة العامة)."""
    layer = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    cx, cy = center
    r = radius
    ink, accent, panel = colors["ink"], colors["accent"], colors["panel"]
    d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=panel)
    if name == "seatbelt":
        # راكب جالس من الجانب (رأس وجذع وفخذ وساق) وحزام كتف وحزام حضن.
        person = ink
        d.ellipse((cx - r * 0.2, cy - r * 0.78, cx + r * 0.12, cy - r * 0.46), fill=person)
        d.line((cx - r * 0.12, cy - r * 0.36, cx - r * 0.2, cy + r * 0.2), fill=person, width=int(r * 0.3))
        d.ellipse((cx - r * 0.27, cy - r * 0.51, cx + r * 0.03, cy - r * 0.21), fill=person)
        d.line((cx - r * 0.2, cy + r * 0.22, cx + r * 0.38, cy + r * 0.22), fill=person, width=int(r * 0.26))
        d.line((cx + r * 0.36, cy + r * 0.2, cx + r * 0.42, cy + r * 0.66), fill=person, width=int(r * 0.2))
        d.ellipse((cx - r * 0.35, cy + r * 0.09, cx - r * 0.09, cy + r * 0.35), fill=person)
        # المقعد خلفه.
        d.line((cx - r * 0.42, cy - r * 0.6, cx - r * 0.46, cy + r * 0.3), fill=accent[:3] + (110,), width=int(r * 0.08))
        d.line((cx + r * 0.08, cy - r * 0.42, cx - r * 0.24, cy + r * 0.16), fill=accent, width=int(r * 0.1))
        d.line((cx - r * 0.3, cy + r * 0.14, cx + r * 0.14, cy + r * 0.14), fill=accent, width=int(r * 0.1))
        d.rounded_rectangle((cx - r * 0.33, cy + r * 0.05, cx - r * 0.15, cy + r * 0.23), radius=r * 0.04, fill=accent)
    elif name == "phone":
        d.rounded_rectangle((cx - r * 0.3, cy - r * 0.55, cx + r * 0.3, cy + r * 0.55), radius=r * 0.1, fill=ink)
        d.rounded_rectangle((cx - r * 0.24, cy - r * 0.43, cx + r * 0.24, cy + r * 0.38), radius=r * 0.04, fill=panel)
        d.ellipse((cx - r * 0.05, cy + r * 0.42, cx + r * 0.05, cy + r * 0.52), fill=panel)
        red = (220, 40, 46, 255)
        d.ellipse((cx - r * 0.74, cy - r * 0.74, cx + r * 0.74, cy + r * 0.74), outline=red, width=int(r * 0.13))
        a = math.radians(45)
        d.line((cx - math.cos(a) * r * 0.68, cy - math.sin(a) * r * 0.68, cx + math.cos(a) * r * 0.68, cy + math.sin(a) * r * 0.68),
               fill=red, width=int(r * 0.13))
    elif name == "gauge":
        d.arc((cx - r * 0.7, cy - r * 0.62, cx + r * 0.7, cy + r * 0.78), 160, 380, fill=ink, width=int(r * 0.1))
        d.arc((cx - r * 0.7, cy - r * 0.62, cx + r * 0.7, cy + r * 0.78), 160, 220, fill=(46, 170, 90, 255), width=int(r * 0.1))
        d.arc((cx - r * 0.7, cy - r * 0.62, cx + r * 0.7, cy + r * 0.78), 330, 380, fill=(220, 40, 46, 255), width=int(r * 0.1))
        for k in range(7):
            t = math.radians(160 + k * 220 / 6)
            d.line((cx + math.cos(t) * r * 0.5, cy + r * 0.08 + math.sin(t) * r * 0.5,
                    cx + math.cos(t) * r * 0.58, cy + r * 0.08 + math.sin(t) * r * 0.58), fill=ink, width=int(r * 0.04))
        t = math.radians(190)
        d.line((cx, cy + r * 0.08, cx + math.cos(t) * r * 0.5, cy + r * 0.08 + math.sin(t) * r * 0.5), fill=accent if accent != ink else (220, 40, 46, 255), width=int(r * 0.07))
        d.ellipse((cx - r * 0.09, cy - r * 0.01, cx + r * 0.09, cy + r * 0.17), fill=ink)
    elif name == "zebra":
        # خطوط عبور على طريق يبتعد (منظور): أعرض قريباً وأضيق بعيداً.
        d.polygon([(cx - r * 0.78, cy + r * 0.5), (cx + r * 0.78, cy + r * 0.5), (cx + r * 0.42, cy - r * 0.42), (cx - r * 0.42, cy - r * 0.42)],
                  fill=(60, 64, 72, 255))
        for k in range(5):
            near_l = -0.7 + k * 0.3
            far_l = -0.38 + k * 0.165
            d.polygon([(cx + near_l * r, cy + r * 0.44), (cx + (near_l + 0.18) * r, cy + r * 0.44),
                       (cx + (far_l + 0.1) * r, cy - r * 0.36), (cx + far_l * r, cy - r * 0.36)], fill=(255, 255, 255, 255))
        d.line((cx - r * 0.5, cy - r * 0.52, cx + r * 0.5, cy - r * 0.52), fill=accent, width=int(r * 0.07))
    elif name == "donut":
        d.ellipse((cx - r * 0.72, cy - r * 0.62, cx + r * 0.72, cy + r * 0.72), fill=(214, 150, 84, 255))
        d.ellipse((cx - r * 0.66, cy - r * 0.62, cx + r * 0.66, cy + r * 0.6), fill=(240, 90, 140, 255))
        d.ellipse((cx - r * 0.2, cy - r * 0.16, cx + r * 0.2, cy + r * 0.2), fill=panel)
        sprinkles = [(255, 255, 255), (255, 214, 64), (80, 200, 230), (120, 70, 40), (140, 220, 110)]
        for k in range(34):
            t = k * 2.399
            rr = r * (0.3 + 0.3 * ((k * 37) % 10) / 10)
            px, py = cx + math.cos(t) * rr, cy + math.sin(t) * rr * 0.92
            ang = (k * 53) % 180
            dx, dy = math.cos(math.radians(ang)) * r * 0.05, math.sin(math.radians(ang)) * r * 0.05
            d.line((px - dx, py - dy, px + dx, py + dy), fill=sprinkles[k % 5] + (255,), width=max(2, int(r * 0.035)))
    elif name == "cross":
        arm = r * 0.22
        d.rounded_rectangle((cx - arm, cy - r * 0.62, cx + arm, cy + r * 0.62), radius=r * 0.06, fill=accent)
        d.rounded_rectangle((cx - r * 0.62, cy - arm, cx + r * 0.62, cy + arm), radius=r * 0.06, fill=accent)
    elif name == "balloons":
        for (ox, oy, col) in [(-0.3, -0.2, (255, 107, 74)), (0.18, -0.36, (255, 214, 64)), (0.32, 0.05, (120, 220, 120))]:
            bx, by = cx + ox * r, cy + oy * r
            d.line((bx, by + r * 0.26, cx, cy + r * 0.72), fill=ink, width=max(2, int(r * 0.025)))
            d.ellipse((bx - r * 0.22, by - r * 0.27, bx + r * 0.22, by + r * 0.27), fill=col + (255,))
            d.ellipse((bx - r * 0.12, by - r * 0.18, bx - r * 0.04, by - r * 0.06), fill=(255, 255, 255, 150))
    elif name == "book":
        page = (255, 255, 255, 255)
        d.polygon([(cx, cy - r * 0.32), (cx - r * 0.62, cy - r * 0.46), (cx - r * 0.62, cy + r * 0.42), (cx, cy + r * 0.56)], fill=page)
        d.polygon([(cx, cy - r * 0.32), (cx + r * 0.62, cy - r * 0.46), (cx + r * 0.62, cy + r * 0.42), (cx, cy + r * 0.56)], fill=(240, 240, 236, 255))
        for k in range(4):
            y = cy - r * 0.22 + k * r * 0.16
            d.line((cx - r * 0.5, y - r * 0.06, cx - r * 0.1, y), fill=accent, width=max(2, int(r * 0.03)))
            d.line((cx + r * 0.1, y, cx + r * 0.5, y - r * 0.06), fill=accent, width=max(2, int(r * 0.03)))
        d.line((cx, cy - r * 0.32, cx, cy + r * 0.56), fill=accent, width=max(2, int(r * 0.04)))
    canvas.alpha_composite(layer)


# ------------------------------------------------------------ التخطيطات

def text_block(canvas, entry, colors, box, align="right"):
    """اسم المحل أو وسم الحملة، ثم العنوان، ثم السطر الثاني. box: (يسار، أعلى، يمين، أسفل)."""
    draw = ImageDraw.Draw(canvas)
    words = texts(entry)
    x0, y0, x1, y1 = box
    width = x1 - x0
    height = y1 - y0
    x = x1 if align == "right" else (x0 + x1) / 2
    label = words["brand"] or words["tag"]
    small = int(height * 0.075)
    head_face, head_lines, head_size = fit(words["headline"], width, height * 0.5, 900, int(height * 0.2), 3, 1.0)
    sub_face, sub_lines, sub_size = fit(words["sub"], width, height * 0.2, 600, int(min(height * 0.085, head_size * 0.5)), 2, 1.0)
    label_face = font(small, 800)
    label_h = small * 2.5 if label else 0
    gap = height * 0.05
    head_h = len(head_lines) * head_size * 1.25
    sub_h = len(sub_lines) * sub_size * 1.25
    total = label_h + gap + head_h + gap * 1.1 + sub_h
    y = y0 + (height - total) / 2
    if label:
        if words["brand"]:
            pill(draw, label, label_face, x, y, colors["accent"], colors["accent_ink"], small * 0.7, small * 0.32, align)
        else:
            # وسم الحملة: خط قصير وكتابة بلون التمييز.
            right = x if align == "right" else x + text_width(label, label_face) / 2
            draw.text((right, y + small * 0.2), label, font=label_face, fill=colors["accent"], anchor="ra", direction="rtl", language="ar")
            bar_y = y + small * 2.15
            bar_right = right if align == "right" else x + small * 1.1
            draw.rounded_rectangle((bar_right - small * 2.2, bar_y, bar_right, bar_y + small * 0.22), radius=small * 0.1, fill=colors["accent"])
        y += label_h + gap
    y = draw_lines(draw, head_lines, head_face, head_size, x, y, colors["ink"], align, 1.0)
    y += gap * 1.1
    draw_lines(draw, sub_lines, sub_face, sub_size, x, y, colors["soft"], align, 1.0)


def slanted_mask(size, side, slant):
    """قناع لوح الصورة بحافة داخلية مائلة."""
    w, h = size
    mask = Image.new("L", size, 0)
    d = ImageDraw.Draw(mask)
    if side == "left":
        d.polygon([(0, 0), (w, 0), (w - slant, h), (0, h)], fill=255)
    else:
        d.polygon([(slant, 0), (w, 0), (w, h), (0, h)], fill=255)
    return mask


def layout_split(entry, colors, size, photo):
    w, h = size
    canvas = Image.new("RGBA", size, colors["back"])
    side = entry.get("photo_side", "left")
    panel_w = int(w * 0.44)
    slant = int(w * 0.07)
    text_area = (panel_w + w * 0.02, 0, w, h) if side == "left" else (0, 0, w - panel_w - w * 0.02, h)
    decor_back(canvas, entry, colors, text_area)
    picture = cover(photo, (panel_w, h), entry.get("crop"))
    mask = slanted_mask((panel_w, h), side, slant)
    at = (0, 0) if side == "left" else (w - panel_w, 0)
    # شريط تمييز على الحافة المائلة.
    stripe = Image.new("L", size, 0)
    sd = ImageDraw.Draw(stripe)
    edge = int(w * 0.016)
    if side == "left":
        sd.polygon([(panel_w, 0), (panel_w + edge, 0), (panel_w - slant + edge, h), (panel_w - slant, h)], fill=255)
    else:
        sd.polygon([(w - panel_w + slant - edge, 0), (w - panel_w + slant, 0), (w - panel_w, h), (w - panel_w - edge, h)], fill=255)
    canvas.paste(Image.new("RGBA", size, colors["accent"]), (0, 0), stripe)
    canvas.paste(picture.convert("RGBA"), at, mask)
    margin_x = w * 0.05
    if side == "left":
        box = (panel_w + margin_x * 0.9, h * 0.09, w - margin_x, h * 0.91)
    else:
        box = (margin_x, h * 0.09, w - panel_w - margin_x * 0.4, h * 0.91)
    text_block(canvas, entry, colors, box)
    return canvas


def layout_poster_side(entry, colors, size, photo):
    """ملصق جاهز (9:16) على جانب، وكتابة على الجانب الآخر."""
    w, h = size
    canvas = Image.new("RGBA", size, colors["back"])
    pad = int(h * 0.07)
    poster_h = h - pad * 2
    poster_w = int(poster_h * photo.size[0] / photo.size[1])
    left = int(w * 0.06)
    text_area = (left + poster_w, 0, w, h)
    decor_back(canvas, entry, colors, text_area)
    picture = photo.resize((poster_w, poster_h), Image.LANCZOS).convert("RGBA")
    mask = Image.new("L", (poster_w, poster_h), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, poster_w, poster_h), radius=int(h * 0.035), fill=255)
    full = Image.new("L", size, 0)
    full.paste(mask, (left, pad))
    shadow(canvas, full, (0, int(h * 0.02)), int(h * 0.03), 110)
    # إطار أبيض رفيع حول الملصق.
    frame = Image.new("L", size, 0)
    ImageDraw.Draw(frame).rounded_rectangle((left - 6 * SS, pad - 6 * SS, left + poster_w + 6 * SS, pad + poster_h + 6 * SS), radius=int(h * 0.04), fill=255)
    canvas.paste(Image.new("RGBA", size, (255, 255, 255, 255)), (0, 0), frame)
    canvas.paste(picture, (left, pad), mask)
    margin_x = w * 0.06
    text_block(canvas, entry, colors, (left + poster_w + margin_x, h * 0.09, w - margin_x, h * 0.91))
    return canvas


def layout_stack(entry, colors, size, photo):
    """إعلان طويل: الصورة في الأعلى بحافة سفلية مائلة، والكتابة تحتها في الوسط."""
    w, h = size
    canvas = Image.new("RGBA", size, colors["back"])
    photo_h = int(h * 0.6)
    slant = int(h * 0.05)
    decor_back(canvas, entry, colors, (0, photo_h - slant, w, h))
    picture = cover(photo, (w, photo_h), entry.get("crop"))
    mask = Image.new("L", (w, photo_h), 0)
    ImageDraw.Draw(mask).polygon([(0, 0), (w, 0), (w, photo_h - slant), (0, photo_h)], fill=255)
    stripe = Image.new("L", size, 0)
    edge = int(h * 0.012)
    ImageDraw.Draw(stripe).polygon([(0, photo_h), (w, photo_h - slant), (w, photo_h - slant + edge), (0, photo_h + edge)], fill=255)
    canvas.paste(Image.new("RGBA", size, colors["accent"]), (0, 0), stripe)
    canvas.paste(picture.convert("RGBA"), (0, 0), mask)
    margin = w * 0.08
    text_block(canvas, entry, colors, (margin, photo_h + h * 0.03, w - margin, h * 0.97), align="center")
    return canvas


def layout_poster(entry, colors, size, photo):
    """الملصق كما هو، يملأ الخانة."""
    return cover(photo, size).convert("RGBA")


def layout_icon(entry, colors, size, _photo):
    """بلا صورة: أيقونة في دائرة وكتابة."""
    w, h = size
    canvas = Image.new("RGBA", size, colors["back"])
    if w > h:
        r = h * 0.3
        decor_back(canvas, entry, colors, (0, 0, w, h))
        icon(canvas, entry["icon"], colors, (w * 0.2, h * 0.5), r)
        text_block(canvas, entry, colors, (w * 0.38, h * 0.1, w * 0.95, h * 0.9))
    else:
        r = w * 0.3
        decor_back(canvas, entry, colors, (0, 0, w, h))
        icon(canvas, entry["icon"], colors, (w * 0.5, h * 0.27), r)
        text_block(canvas, entry, colors, (w * 0.08, h * 0.5, w * 0.92, h * 0.95), align="center")
    return canvas


LAYOUTS = {"split": layout_split, "poster_side": layout_poster_side, "stack": layout_stack,
           "poster": layout_poster, "icon": layout_icon}


# ------------------------------------------------------------ الصور والأطالس

def find_photo(folder: Path, key: str) -> Image.Image:
    matches = sorted(p for p in folder.iterdir() if key in p.stem and p.suffix.lower() in (".png", ".jpg", ".jpeg", ".webp"))
    if not matches:
        sys.exit(f"make_ads: no photo for '{key}' in {folder}")
    # الأقصر اسماً: doctor_photo لا baby_doctor_photo.
    image = Image.open(min(matches, key=lambda p: len(p.stem))).convert("RGB")
    return remove_sparkle(image)


def remove_sparkle(image: Image.Image) -> Image.Image:
    """علامة مائية صغيرة (نجمة بأربعة رؤوس) في الركن الأيمن السفلي لبعض الصور: يُقصّ الشريط الأسفل الذي يحملها."""
    w, h = image.size
    if h > w * 2:
        return image.crop((0, 0, w, h - int(h * 0.075)))
    return image


def render(entry: dict, cell: tuple, photos: Path | None) -> Image.Image:
    size = (cell[0] * SS, cell[1] * SS)
    photo = None
    if entry.get("photo"):
        photo = find_photo(photos, entry["photo"])
    image = LAYOUTS[entry["layout"]](entry, theme(entry), size, photo)
    return image.convert("RGB").resize(cell, Image.LANCZOS)


def build_set(name: str, photos: Path | None, preview: Path | None):
    out = ROOT / "assets" / "ads" / name
    out.mkdir(parents=True, exist_ok=True)
    for form, spec in DATA["atlas"].items():
        cell = tuple(spec["cell"])
        entries = [e for e in DATA["sets"][name] if e["format"] == form]
        if len(entries) > spec["columns"] * spec["rows"]:
            sys.exit(f"make_ads: {name}/{form} has more designs than cells")
        atlas = Image.new("RGB", (cell[0] * spec["columns"], cell[1] * spec["rows"]), (40, 40, 40))
        for index, entry in enumerate(entries):
            image = render(entry, cell, photos)
            atlas.paste(image, ((index % spec["columns"]) * cell[0], (index // spec["columns"]) * cell[1]))
            if preview:
                image.save(preview / f"{name}_{entry['id']}.png")
        path = out / f"ads_{form}.png"
        atlas.save(path, optimize=True)
        relative = path.relative_to(ROOT).as_posix()
        import_file = path.with_name(path.name + ".import")
        if not import_file.exists():
            import_file.write_text(IMPORT.format(path=relative), encoding="utf-8")
        print(f"make_ads: {relative} {atlas.size[0]}x{atlas.size[1]}, {len(entries)} designs, {path.stat().st_size // 1024} KB")


def main():
    if not features.check("raqm"):
        sys.exit("make_ads: Pillow has no libraqm: Arabic would not join. Install libraqm and reinstall Pillow.")
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    preview = None
    for a in sys.argv[1:]:
        if a.startswith("--preview="):
            preview = Path(a.split("=", 1)[1])
            preview.mkdir(parents=True, exist_ok=True)
    build_set("public", None, preview)
    if "--public" in sys.argv:
        return
    if not args:
        sys.exit(__doc__)
    build_set("private", Path(args[0]), preview)


if __name__ == "__main__":
    main()
