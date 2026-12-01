#!/usr/bin/env python3
"""يحوّل صور Poly Haven (رخصة CC0) إلى خامات اللعبة: خامات العالم المصوَّرة، السماء، وأطلس الشجر والنخيل.

الاستعمال:
    python3 tools/make_photo_assets.py <مجلد الصور الأصلية>
    godot --headless --import

المجلد يحوي الملفات بأسمائها في Poly Haven (انظر SOURCES و SKIES و BARK). الأصول خارج المستودع، وروابطها في CREDITS.md.
يحتاج numpy و Pillow.

صيغة خامات العالم (يقرؤها world.gdshader):
    R تفصيل الإضاءة (0.5 = بلا تغيير)، G و B ميل السطح من خريطة الأعمدة، A = 1.
وخامة الطابوق الملوّنة (brick_color): نسبة لون الصورة إلى متوسطها (0.5 = بلا تغيير)، فيبقى لون البيت من الرؤوس.
"""
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WORLD = os.path.join(ROOT, "assets", "textures", "world")
SKY = os.path.join(ROOT, "assets", "textures", "sky")
FOLIAGE = os.path.join(ROOT, "assets", "textures", "foliage")

# اسم الخامة في اللعبة: (اسم الأصل في Poly Haven، المقاس، تباين التفصيل).
SOURCES = {
    "asphalt": ("asphalt_02", 1024, 1.0),
    "brick": ("yellow_brick", 1024, 1.0),
    "paver": ("interlocking_concrete_pavers", 1024, 1.0),
    "plaster": ("plastered_wall_04", 512, 1.6),
    "ground": ("sand_01", 512, 1.0),
}
# اسم السماء في اللعبة: اسم الأصل (صورة كاملة 2:1).
SKIES = {
    "noon": "kloofendal_48d_partly_cloudy_puresky",
    "morning": "qwantani_morning_puresky",
    "sunset": "qwantani_sunset_puresky",
    "night": "qwantani_night_puresky",
    "overcast": "kloofendal_overcast_puresky",
}
BARK = {"palm": "palm_tree_bark", "tree": "eucalyptus_bark"}
SKY_SIZE = (4096, 1024)
SKY_SMALL = (256, 64)
ATLAS = 1024


def load(folder, name, kind):
    path = os.path.join(folder, "%s_%s.jpg" % (name, kind))
    if not os.path.exists(path):
        sys.exit("missing source: " + path)
    return Image.open(path).convert("RGB")


def world_textures(folder):
    os.makedirs(WORLD, exist_ok=True)
    for out, (name, size, contrast) in SOURCES.items():
        diffuse = np.asarray(load(folder, name, "Diffuse").resize((size, size), Image.LANCZOS), dtype=np.float32) / 255.0
        normal = np.asarray(load(folder, name, "nor_gl").resize((size, size), Image.LANCZOS), dtype=np.float32) / 255.0
        luminance = diffuse @ np.array([0.299, 0.587, 0.114], dtype=np.float32)
        detail = np.clip(0.5 + (luminance / luminance.mean() - 1.0) * 0.5 * contrast, 0.0, 1.0)
        packed = np.dstack([detail, normal[:, :, 0], normal[:, :, 1], np.ones_like(detail)])
        Image.fromarray((packed * 255.0 + 0.5).astype(np.uint8), "RGBA").save(os.path.join(WORLD, out + ".png"))
        print("world", out, size)
        if out == "brick":
            ratio = np.clip(diffuse / diffuse.reshape(-1, 3).mean(axis=0) * 0.5, 0.0, 1.0)
            Image.fromarray((ratio * 255.0 + 0.5).astype(np.uint8), "RGB").save(os.path.join(WORLD, "brick_color.png"))


def skies(folder):
    os.makedirs(SKY, exist_ok=True)
    for out, name in SKIES.items():
        path = os.path.join(folder, name + ".jpg")
        if not os.path.exists(path):
            sys.exit("missing source: " + path)
        full = Image.open(path).convert("RGB")
        upper = full.crop((0, 0, full.width, full.height // 2))
        # موضع الشمس: مركز أسطع البكسلات. يُكتب في data/atmosphere.json (sky_sun_u) وميل الشمس (sun_pitch).
        small = np.asarray(upper.resize((1024, 256), Image.BILINEAR), dtype=np.float32).sum(axis=2)
        bright = small >= np.percentile(small, 99.95)
        rows, cols = np.nonzero(bright)
        # المتوسط الدائري للعمود: الشمس قد تقع على حافة الصورة.
        angle = np.arctan2(np.sin(cols / 1024.0 * 2 * math.pi).mean(), np.cos(cols / 1024.0 * 2 * math.pi).mean())
        sun_u = (angle / (2 * math.pi)) % 1.0
        elevation = 90.0 * (1.0 - (rows.mean() + 0.5) / 256.0)
        upper.resize(SKY_SIZE, Image.LANCZOS).save(os.path.join(SKY, out + ".jpg"), quality=90)
        upper.resize(SKY_SMALL, Image.LANCZOS).filter(ImageFilter.GaussianBlur(0.6)).save(os.path.join(SKY, out + "_small.png"))
        print("sky %-9s sun_u %.4f elevation %.1f" % (out, sun_u, elevation))


def _bleed(image):
    """يمدّ لون الورق إلى ما حوله من الشفاف، حتى لا تظهر حافة داكنة عند التصغير."""
    data = np.asarray(image, dtype=np.float32)
    rgb, alpha = data[:, :, :3], data[:, :, 3:4] / 255.0
    filled = rgb * alpha
    weight = alpha.copy()
    for radius in (2, 6, 16, 40):
        blurred = np.asarray(Image.fromarray((np.clip(filled, 0, 255)).astype(np.uint8)).filter(ImageFilter.GaussianBlur(radius)), dtype=np.float32)
        blurred_w = np.asarray(Image.fromarray((weight[:, :, 0] * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(radius)), dtype=np.float32)[:, :, None] / 255.0
        estimate = blurred / np.maximum(blurred_w, 1e-3)
        missing = weight < 0.01
        take = missing & (blurred_w > 0.01)
        filled = np.where(take, estimate, filled)
        weight = np.where(take, 1.0, weight)
    out = np.where(alpha > 0.01, rgb, filled)
    return Image.fromarray(np.dstack([np.clip(out, 0, 255), data[:, :, 3]]).astype(np.uint8), "RGBA")


def _frond(width, height, rng):
    """سعفة نخلة تمر: عِرق وسطي وخوص ضيق مائل نحو الطرف، أخضر مزرقّ يفتح عند الطرف."""
    scale = 4
    image = Image.new("RGBA", (width * scale, height * scale), (0, 0, 0, 0))
    draw = ImageDraw.Draw(image)
    w, h = width * scale, height * scale
    mid = h / 2.0
    count = 86
    for i in range(count):
        t = i / (count - 1.0)
        x = (0.06 + 0.92 * t) * w
        # الخوص قصير عند القاعدة (شوك)، أطول في الوسط، ويقصر عند الطرف.
        length = h * 0.47 * (0.25 + 0.75 * math.sin(math.pi * min(1.0, t * 1.15 + 0.08)) ** 0.7) * (1.0 - 0.55 * t ** 3)
        lean = math.radians(52 - 22 * t + rng.uniform(-5, 5))
        for side in (-1, 1):
            reach = length * rng.uniform(0.88, 1.06)
            tip = (x + math.cos(lean) * reach, mid + side * math.sin(lean) * reach)
            shade = rng.uniform(0.78, 1.12)
            green = (int(62 * shade + 26 * t), int(104 * shade + 22 * t), int(58 * shade + 4 * t), 255)
            half = h * 0.021 * (1.0 - 0.35 * t)
            draw.polygon([(x - half, mid), (x + half, mid), tip], fill=green)
            # ضلع أفتح في وسط الخوصة.
            draw.line([(x, mid), tip], fill=(green[0] + 26, green[1] + 30, green[2] + 14, 255), width=max(1, scale // 2))
    # العِرق: يبدأ عريضاً بلون القش ويدقّ.
    for i in range(60):
        t0, t1 = i / 60.0, (i + 1) / 60.0
        thick = h * 0.045 * (1.0 - 0.85 * t0) + scale
        color = (int(150 - 70 * t0), int(140 - 26 * t0), int(84 - 30 * t0), 255)
        draw.line([(t0 * 0.98 * w, mid), (t1 * 0.98 * w, mid)], fill=color, width=int(thick))
    return image.resize((width, height), Image.LANCZOS)


def _leaves(size, rng, base, bright, leaf_len, count):
    """عنقود أوراق: أوراق بيضوية كثيرة فوق بعضها، أغمق في العمق وأفتح في الأعلى."""
    scale = 3
    s = size * scale
    image = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    for layer in range(count):
        depth = layer / (count - 1.0)
        # انتشار دائري أكثف في الوسط.
        # أكثف في الوسط ومتفرّق عند الحافة: حافة العنقود مشرشرة لا قرصاً مستديراً.
        radius = s * 0.46 * rng.random() ** 0.8
        angle = rng.uniform(0, 2 * math.pi)
        cx, cy = s / 2 + math.cos(angle) * radius, s / 2 + math.sin(angle) * radius
        length = leaf_len * scale * rng.uniform(0.7, 1.25)
        width = length * rng.uniform(0.34, 0.5)
        tone = 0.55 + 0.45 * depth + rng.uniform(-0.1, 0.1)
        color = tuple(int(base[c] + (bright[c] - base[c]) * max(0.0, min(1.0, tone))) for c in range(3)) + (255,)
        leaf = Image.new("RGBA", (int(length) + 4, int(width) + 4), (0, 0, 0, 0))
        leaf_draw = ImageDraw.Draw(leaf)
        leaf_draw.ellipse([2, 2, length + 2, width + 2], fill=color)
        leaf_draw.line([(2, width / 2 + 2), (length + 2, width / 2 + 2)], fill=(min(255, color[0] + 30), min(255, color[1] + 34), min(255, color[2] + 18), 255), width=scale)
        leaf = leaf.rotate(rng.uniform(0, 360), expand=True, resample=Image.BICUBIC)
        image.alpha_composite(leaf, (int(cx - leaf.width / 2), int(cy - leaf.height / 2)))
    return image.resize((size, size), Image.LANCZOS)


def foliage(folder):
    import random

    os.makedirs(FOLIAGE, exist_ok=True)
    rng = random.Random(20261201)
    atlas = Image.new("RGBA", (ATLAS, ATLAS), (0, 0, 0, 0))
    # الصف العلوي: سعفة (1024x256). الوسط: عنقودا أوراق (512x512). الأسفل: لحاء النخلة ولحاء الشجرة (512x256).
    atlas.paste(_bleed(_frond(1024, 256, rng)), (0, 0))
    atlas.paste(_bleed(_leaves(512, rng, (22, 52, 20), (96, 142, 58), 50, 380)), (0, 256))
    atlas.paste(_bleed(_leaves(512, rng, (40, 62, 30), (132, 158, 86), 38, 460)), (512, 256))
    for index, key in enumerate(("palm", "tree")):
        bark = load(folder, BARK[key], "Diffuse").resize((512, 512), Image.LANCZOS).crop((0, 0, 512, 256)).convert("RGBA")
        atlas.paste(bark, (index * 512, 768))
    atlas.save(os.path.join(FOLIAGE, "foliage.png"))
    print("foliage atlas", ATLAS)


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    folder = sys.argv[1]
    only = sys.argv[2:] or ["world", "sky", "foliage"]
    if "world" in only:
        world_textures(folder)
    if "sky" in only:
        skies(folder)
    if "foliage" in only:
        foliage(folder)


if __name__ == "__main__":
    main()
