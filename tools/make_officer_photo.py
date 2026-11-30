#!/usr/bin/env python3
"""يجهّز صورة رجل المرور التي زوّدها صاحب المشروع لتدخل اللعبة.

    python3 tools/make_officer_photo.py <الصورة الأصلية>

يزيل خلفية المربعات المطبوعة، يغطي شعار القبعة (الملخص يمنع الشعارات الرسمية)، ثم يقتطع:
  face.png      الوجه، يُسقَط على مقدمة رأس المجسّم
  torso.png     صدر السترة، على مقدمة الجذع
  portrait.png  صورة شخصية تظهر بجانب الحوار
الناتج في assets/characters/officer_photo/ وهو خارج المستودع (انظر README هناك).
مواضع الاقتطاع مضبوطة على الصورة المرجعية بمقاس 1042x1509. يحتاج Pillow و numpy.
"""
import sys
from collections import deque
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = Path(__file__).resolve().parent.parent / "assets" / "characters" / "officer_photo"
EXPECTED_SIZE = (1042, 1509)
FACE_BOX = (392, 182, 642, 422)
TORSO_BOX = (236, 430, 800, 1380)
PORTRAIT_BOX = (290, 0, 750, 640)
NAVY = (30, 32, 53)


def flood(mask, seeds):
    """يملأ من البذور عبر ما هو صحيح في mask. يعيد ما بلغه الملء."""
    height, width = mask.shape
    reached = np.zeros_like(mask)
    queue = deque()
    for y, x in seeds:
        if mask[y, x] and not reached[y, x]:
            reached[y, x] = True
            queue.append((y, x))
    while queue:
        y, x = queue.popleft()
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            ny, nx = y + dy, x + dx
            if 0 <= ny < height and 0 <= nx < width and mask[ny, nx] and not reached[ny, nx]:
                reached[ny, nx] = True
                queue.append((ny, nx))
    return reached


def cut_out(image):
    pixels = np.asarray(image.convert("RGB")).astype(np.int16)
    height, width, _ = pixels.shape
    # مربعات الخلفية رمادي فاتح أو أبيض بلا لون.
    checker = ((pixels.max(axis=2) - pixels.min(axis=2)) < 14) & (pixels.min(axis=2) > 188)
    border = [(y, x) for x in range(width) for y in (0, height - 1)]
    border += [(y, x) for y in range(height) for x in (0, width - 1)]
    figure = ~flood(checker, border)
    # يبقى الجسم الذي في وسط الصورة: تزول النقاط الشاردة.
    figure = flood(figure, [(height // 2, width // 2)])
    # ما تسرّب إليه الملء من بياض الشخص نفسه (شريط القبعة) يُستعاد.
    rows = np.zeros_like(figure)
    cols = np.zeros_like(figure)
    for y in range(height):
        xs = np.flatnonzero(figure[y])
        if xs.size:
            rows[y, xs[0]:xs[-1] + 1] = True
    for x in range(width):
        ys = np.flatnonzero(figure[:, x])
        if ys.size:
            cols[ys[0]:ys[-1] + 1, x] = True
    mask = figure | (rows & cols)
    alpha = Image.fromarray((mask * 255).astype(np.uint8))
    alpha = alpha.filter(ImageFilter.MinFilter(9)).filter(ImageFilter.MaxFilter(7)).filter(ImageFilter.GaussianBlur(1.2))
    result = image.convert("RGBA")
    result.putalpha(alpha)
    # الفراغ بين الذراع والجذع ما زال مربعات: يُطلى بلون السترة حيث يقع داخل اقتطاع الصدر.
    data = np.asarray(result).copy()
    x0, y0, x1, y1 = TORSO_BOX
    edge = np.zeros_like(checker)
    edge[y0:y1, x0:x0 + 70] = True
    edge[y0:y1, x1 - 70:x1] = True
    gaps = checker & edge
    data[gaps, 0:3] = NAVY
    # اليدان تتدليان أمام زاويتَي السترة السفليتين: المجسّم له يداه، فتُطلى الزاويتان بلون السترة.
    data[y1 - 100:y1, x0:x0 + 78, 0:3] = NAVY
    data[y1 - 100:y1, x1 - 78:x1, 0:3] = NAVY
    return Image.fromarray(data)


def cover_badge(image):
    """بيضاوي معدني أملس مكان شعار القبعة."""
    badge = Image.new("RGBA", image.size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(badge)
    draw.ellipse((492, 8, 562, 98), fill=(27, 31, 43, 255), outline=(196, 200, 207, 255), width=5)
    draw.ellipse((510, 28, 544, 78), fill=(168, 173, 182, 255))
    draw.ellipse((518, 36, 536, 62), fill=(205, 209, 215, 255))
    image.alpha_composite(badge.filter(ImageFilter.GaussianBlur(0.8)))


def main():
    if len(sys.argv) != 2:
        print(__doc__)
        return 2
    source = Image.open(sys.argv[1])
    if source.size != EXPECTED_SIZE:
        print(f"make_officer_photo: expected a {EXPECTED_SIZE[0]}x{EXPECTED_SIZE[1]} image, got {source.size[0]}x{source.size[1]}")
        return 1
    figure = cut_out(source)
    cover_badge(figure)
    OUT.mkdir(parents=True, exist_ok=True)
    figure.crop(FACE_BOX).resize((256, 246), Image.LANCZOS).save(OUT / "face.png")
    torso = figure.crop(TORSO_BOX).resize((282, 475), Image.LANCZOS)
    opaque = Image.new("RGBA", torso.size, NAVY + (255,))
    opaque.alpha_composite(torso)
    opaque.convert("RGB").save(OUT / "torso.png")
    figure.crop(PORTRAIT_BOX).resize((230, 320), Image.LANCZOS).save(OUT / "portrait.png")
    print(f"make_officer_photo: wrote face.png, torso.png, portrait.png to {OUT}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
