#!/usr/bin/env python3
"""يجهّز صورة رجل المرور التي زوّدها صاحب المشروع لتدخل اللعبة كما هي.

    python3 tools/make_officer_photo.py <الصورة الأصلية>

الصورة نفسها لا تُعدَّل: تُزال خلفية المربعات المطبوعة فقط. الناتج ملفان:
  photo.png     الصورة مقصوصة من خلفيتها، تظهر كبيرة بجانب حوار رجل المرور
  standee.png   الصورة نفسها واقفة في العالم. الصورة تنتهي عند الفخذين، فتُكمَّل الساقان تحتها
                بمدّ قماش البنطال الظاهر في أسفلها، وحذاءين. ما فوق ذلك هو الصورة بلا تغيير.
الناتج في assets/characters/officer_photo/ وهو خارج المستودع (انظر README هناك).
المواضع مضبوطة على الصورة المرجعية بمقاس 1042x1509. يحتاج Pillow و numpy.
"""
import sys
from collections import deque
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = Path(__file__).resolve().parent.parent / "assets" / "characters" / "officer_photo"
EXPECTED_SIZE = (1042, 1509)
## في الصورة المرجعية 1200 بكسل تقابل متراً واحداً، فأعلى القبعة على ارتفاع 1.87 متر تقريباً.
PIXELS_PER_METRE = 1200.0
## فراغان بين الذراعين والجذع تحيط بهما السترة، فلا يبلغهما ملء الخلفية من الحواف.
ENCLOSED_GAPS = [(228, 850, 316, 1250), (722, 850, 846, 1300)]
## أصغر مساحة تُعدّ فراغاً: ما دونها زر فضي أو لمعة، وهو من الصورة.
MIN_GAP_PIXELS = 500
## حدود البنطال في آخر صف من الصورة: الساق اليمنى في الصورة ثم اليسرى.
LEGS_AT_BOTTOM = [(259, 518), (522, 776)]
LEGS_AT_ANKLE = [(318, 500), (540, 722)]
LEG_PIXELS = 660
SHOE_PIXELS = 76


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
    """يعيد الصورة بقناة شفافية: الشخص معتم والخلفية شفافة. ألوان الشخص لا تُمسّ."""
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
    for x0, y0, x1, y1 in ENCLOSED_GAPS:
        window = checker[y0:y1, x0:x1] & mask[y0:y1, x0:x1]
        seen = np.zeros_like(window)
        for y in range(0, window.shape[0], 3):
            for x in range(0, window.shape[1], 3):
                if window[y, x] and not seen[y, x]:
                    patch = flood(window, [(y, x)])
                    seen |= patch
                    if patch.sum() >= MIN_GAP_PIXELS:
                        mask[y0:y1, x0:x1] &= ~patch
    alpha = Image.fromarray((mask * 255).astype(np.uint8))
    alpha = alpha.filter(ImageFilter.MinFilter(5)).filter(ImageFilter.MaxFilter(3)).filter(ImageFilter.GaussianBlur(1.0))
    result = image.convert("RGBA")
    result.putalpha(alpha)
    return result


def with_legs(figure):
    """يكمّل الساقين تحت الصورة بمدّ قماش البنطال من آخر صفوفها، ثم حذاءين."""
    width, height = figure.size
    source = np.asarray(figure)[height - 26:height - 2, :, :3].astype(np.float32).mean(axis=0)
    total = height + LEG_PIXELS + SHOE_PIXELS
    canvas = np.zeros((total, width, 4), np.uint8)
    canvas[:height] = np.asarray(figure)
    for t in range(LEG_PIXELS):
        k = t / float(LEG_PIXELS - 1)
        shade = 1.0 - 0.22 * k
        for (top_left, top_right), (low_left, low_right) in zip(LEGS_AT_BOTTOM, LEGS_AT_ANKLE):
            left = top_left + (low_left - top_left) * k
            right = top_right + (low_right - top_right) * k
            xs = np.arange(int(round(left)), int(round(right)))
            if xs.size == 0:
                continue
            along = (xs - left) / max(right - left, 1.0)
            # العيّنة تبتعد عن حافتَي البنطال: عندهما يختلط القماش بما وراءه.
            picked = source[np.clip((top_left + 6 + along * (top_right - top_left - 12)).astype(int), 0, width - 1)]
            # استدارة الساق: أغمق عند الحافتين.
            round_off = 0.72 + 0.28 * np.sin(along * np.pi)
            canvas[height + t, xs, :3] = np.clip(picked * shade * round_off[:, None], 0, 255)
            canvas[height + t, xs, 3] = 255
    image = Image.fromarray(canvas)
    draw = ImageDraw.Draw(image)
    top = height + LEG_PIXELS - 14
    for low_left, low_right in LEGS_AT_ANKLE:
        draw.rounded_rectangle((low_left - 22, top, low_right + 22, total - 2), radius=30, fill=(16, 16, 19, 255))
        draw.rounded_rectangle((low_left - 10, top + 10, low_right + 10, top + 24), radius=7, fill=(46, 46, 52, 255))
    return image


def main():
    if len(sys.argv) != 2:
        print(__doc__)
        return 2
    source = Image.open(sys.argv[1])
    if source.size != EXPECTED_SIZE:
        print(f"make_officer_photo: expected a {EXPECTED_SIZE[0]}x{EXPECTED_SIZE[1]} image, got {source.size[0]}x{source.size[1]}")
        return 1
    figure = cut_out(source)
    OUT.mkdir(parents=True, exist_ok=True)
    for stale in ("face.png", "torso.png", "portrait.png"):
        for path in (OUT / stale, OUT / (stale + ".import")):
            if path.exists():
                path.unlink()
    photo = figure.resize((figure.width * 3 // 5, figure.height * 3 // 5), Image.LANCZOS)
    photo.save(OUT / "photo.png")
    standee = with_legs(figure)
    standee = standee.resize((standee.width // 2, standee.height // 2), Image.LANCZOS)
    standee.save(OUT / "standee.png")
    metres = (figure.height + LEG_PIXELS + SHOE_PIXELS) / PIXELS_PER_METRE
    print(f"make_officer_photo: wrote photo.png {photo.size} and standee.png {standee.size}, standing {metres:.2f} m tall, to {OUT}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
