#!/usr/bin/env python3
"""يولّد أيقونات التطبيق بمقاسات أندرويد من الأيقونة الأصلية docs/brand/icon_source.webp.

    python3 tools/make_icons.py        (يحتاج مكتبة Pillow)

الأيقونة الأصلية مربع كحلي بزوايا منحنية على خلفية بيضاء. السكربت:
  1. يجعل الزوايا البيضاء شفافة.
  2. يصغّر الرسم إلى المنطقة الآمنة للأيقونة التكيفية، لأن أندرويد يقصّ الأطراف بقناع دائري.
  3. يولّد نسخة بلون واحد للأيقونة الملوّنة حسب سمة النظام (أندرويد 13 وما بعده).
"""
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "docs" / "brand" / "icon_source.webp"
UI = ROOT / "assets" / "ui"
ANDROID = UI / "android"

ADAPTIVE_SIZE = 432
# الدائرة الآمنة قطرها 66% من اللوحة، ومحتوى الأيقونة يمتد إلى نحو 0.48 من ضلعها عن المركز.
ADAPTIVE_ART_SIZE = 290
# فرق الألوان المسموح عند إزالة الخلفية البيضاء: يتوقف الملء عند الكحلي فقط.
BACKGROUND_FILL_THRESHOLD = 500
MONOCHROME_LUMA_MIN = 150


def cut_out_background(image):
    """يحوّل الخلفية البيضاء خارج المربع المنحني إلى شفافة."""
    image = image.convert("RGBA")
    width, height = image.size
    for corner in [(0, 0), (width - 1, 0), (0, height - 1), (width - 1, height - 1)]:
        ImageDraw.floodfill(image, corner, (0, 0, 0, 0), thresh=BACKGROUND_FILL_THRESHOLD)
    return image


def on_canvas(art, canvas_size, art_size):
    canvas = Image.new("RGBA", (canvas_size, canvas_size), (0, 0, 0, 0))
    scaled = art.resize((art_size, art_size), Image.LANCZOS)
    offset = (canvas_size - art_size) // 2
    canvas.paste(scaled, (offset, offset), scaled)
    return canvas


def monochrome(art):
    """الأجزاء الفاتحة (الأبيض والأصفر) تصير بيضاء، والباقي شفافاً."""
    luma = art.convert("L").point(lambda value: 255 if value >= MONOCHROME_LUMA_MIN else 0)
    alpha = Image.composite(luma, Image.new("L", art.size, 0), art.getchannel("A"))
    white = Image.new("RGBA", art.size, (255, 255, 255, 0))
    white.putalpha(alpha)
    return white


def save(image, path):
    image.save(path, optimize=True)
    print(f"wrote {path.relative_to(ROOT)} {image.size[0]}x{image.size[1]}")


def main():
    source = Image.open(SOURCE)
    navy = source.convert("RGB").getpixel((source.width // 20, source.height // 2))
    art = cut_out_background(source)

    save(art.resize((512, 512), Image.LANCZOS), UI / "icon.png")
    save(art.resize((192, 192), Image.LANCZOS), ANDROID / "icon_192.png")
    save(on_canvas(art, ADAPTIVE_SIZE, ADAPTIVE_ART_SIZE), ANDROID / "icon_fg_432.png")
    save(Image.new("RGBA", (ADAPTIVE_SIZE, ADAPTIVE_SIZE), navy + (255,)), ANDROID / "icon_bg_432.png")
    save(on_canvas(monochrome(art), ADAPTIVE_SIZE, ADAPTIVE_ART_SIZE), ANDROID / "icon_mono_432.png")
    print("background colour: #%02x%02x%02x" % navy)


if __name__ == "__main__":
    main()
