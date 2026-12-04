#!/usr/bin/env python3
"""ينسخ نماذج المشاة من مكتبة Microsoft Rocketbox إلى assets/people/ ويصغّر خاماتها للهاتف، ويصبغ منها أزياء أخرى.

المصدر: https://github.com/microsoft/Microsoft-Rocketbox (رخصة MIT، انظر CREDITS.md).
المكتبة كبيرة ولا تدخل المستودع. نزّل منها ما في القائمتين أدناه في مجلد بهذا الشكل:

    <المجلد>/<اسم الشخص>/<اسم الشخص>.fbx  ومعه ملفات *_color.tga من مجلد Textures
    <المجلد>/<اسم الحركة>.fbx              (من Assets/Animations، بلا اللاحقة .max)

ثم:  python3 tools/make_people.py <المجلد>   و   godot --headless --import

الخامات الأصلية 2048 بكسل لكل شخص (جسم ورأس وشعر وشماغ): تُصغَّر إلى 512 و 256، وتُترك خامات التضاريس واللمعان.
الأزياء المصبوغة (VARIANTS) خامة أخرى للشخص نفسه: <الشخص>/<الزي>_<الجزء>.png. الصبغ يحفظ الظل والطيّات:
يُحسب قناع القماش بلونه (درجة اللون والإشباع والإضاءة) ويُضرب لون الزي الجديد في إضاءة كل بكسل.
"""
import colorsys
import shutil
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

OUT = Path(__file__).resolve().parent.parent / "assets" / "people"
# المشاة، ثم أصحاب الأدوار: رجل المرور (قميص أبيض وقبعة بيضاء) والمسعف.
PEOPLE = ["Business_Male_02", "Male_Adult_05", "Male_Adult_14", "Male_Adult_09", "Delivery_Male_01", "Business_Female_02",
          "Male_Adult_02", "Female_Adult_05", "Male_Child_01", "Female_Child_01", "Police_Male_05", "Medical_Male_01",
          # الشارع العراقي (القرار 330): دشداشة بطاقية، ودشداشة بشماغ أحمر، وعباءة، وحجاب بثوب طويل، وطالبة بحجاب،
          # وكبار في السن، وقمصان وبناطيل.
          "Male_Adult_15", "Male_Adult_19", "Male_Adult_21", "Female_Adult_06", "Female_Adult_10", "Female_Child_02",
          "Male_Child_02", "Male_Adult_03", "Business_Male_04", "Business_Male_06", "Male_Adult_17", "Male_Adult_08",
          "Male_Adult_20"]
ANIMATIONS = ["m_walk_neutral_01", "f_walk_neutral_01", "m_idle_neutral_01", "f_idle_neutral_01",
              "m_gestic_talk_neutral_01", "m_documents_note", "m_wave_01", "m_gestic_presentation_right_01",
              "m_walk_slow_01", "f_walk_slow_01"]
SIZES = {"body": 512, "head": 256, "opacity": 256, "keffiyeh": 256}

# أقنعة القماش: (درجة اللون من، إلى بالدرجات، أدنى إشباع، أعلى إشباع، أدنى إضاءة، أعلى إضاءة).
WHITE_CLOTH = (0, 360, 0.0, 0.16, 0.42, 1.0)
OLIVE_CLOTH = (36, 80, 0.18, 1.0, 0.08, 1.0)
GREEN_CLOTH = (80, 170, 0.12, 1.0, 0.05, 1.0)
MAROON_CLOTH = (300, 360, 0.25, 1.0, 0.05, 1.0)
BLUE_CLOTH = (190, 235, 0.3, 1.0, 0.1, 1.0)
DENIM = (180, 240, 0.06, 1.0, 0.05, 1.0)
ANY = (0, 360, 0.0, 1.0, 0.0, 1.0)
# أجزاء الخامة بإحداثيات نسبية (يسار، أعلى، يمين، أسفل): بنطال الطفل في الربعين العلويين.
CHILD_JEANS = [(0.0, 0.0, 0.3, 0.42), (0.7, 0.0, 1.0, 0.42)]
CHILD_TOP = [(0.0, 0.42, 1.0, 0.85), (0.3, 0.0, 0.7, 0.42)]
# رسم على صدر قميص الطفل: يُغطّى بلون القميص.
CHILD_PRINT = [(0.43, 0.5, 0.62, 0.72)]

# الزي: الشخص، اسم الزي، ثم لكل جزء من الخامة قائمة صبغات (قناع، اللون الجديد، مناطق اختيارية).
VARIANTS = [
    ("Male_Adult_15", "grey", {"body": [(WHITE_CLOTH, "a9a7a0")]}),
    ("Male_Adult_15", "beige", {"body": [(WHITE_CLOTH, "c9b994")]}),
    ("Male_Adult_15", "brown", {"body": [(WHITE_CLOTH, "6e5c47")]}),
    ("Male_Adult_19", "grey", {"body": [(WHITE_CLOTH, "9c9ea2")]}),
    ("Male_Adult_21", "beige", {"body": [(WHITE_CLOTH, "d2c4a2")]}),
    ("Male_Adult_21", "navy", {"body": [(WHITE_CLOTH, "3f4656")]}),
    ("Female_Adult_06", "black", {"body": [(OLIVE_CLOTH, "2a2a2e")], "head": [(WHITE_CLOTH, "1d1d20")]}),
    ("Female_Adult_06", "navy", {"body": [(OLIVE_CLOTH, "2f3954")], "head": [(WHITE_CLOTH, "e9e6df")]}),
    ("Female_Adult_06", "brown", {"body": [(OLIVE_CLOTH, "5b4636")], "head": [(WHITE_CLOTH, "3a2f2b")]}),
    ("Female_Adult_06", "maroon", {"body": [(OLIVE_CLOTH, "5a2630")], "head": [(WHITE_CLOTH, "202024")]}),
    # زي المدرسة: طالبة بصدرية كحلية وحجاب أبيض، وتلميذ بقميص أزرق فاتح وبنطال رمادي.
    ("Female_Child_02", "school", {"body": [(GREEN_CLOTH, "2b3350")], "head": [(MAROON_CLOTH, "eeeeec")]}),
    ("Female_Child_02", "school_grey", {"body": [(GREEN_CLOTH, "6a6c70")], "head": [(MAROON_CLOTH, "f2f2f0")]}),
    ("Male_Child_01", "school", {"body": [(DENIM, "5c6066", CHILD_JEANS), (ANY, "c8d9ea", CHILD_PRINT),
                                        (BLUE_CLOTH, "c8d9ea", CHILD_TOP)]}),
    ("Male_Child_01", "school_white", {"body": [(DENIM, "2e3442", CHILD_JEANS), (ANY, "eef0f2", CHILD_PRINT),
                                              (BLUE_CLOTH, "eef0f2", CHILD_TOP)]}),
]


def cloth_mask(rgb: np.ndarray, spec: tuple, regions: list | None) -> np.ndarray:
    low_hue, high_hue, low_sat, high_sat, low_val, high_val = spec
    flat = rgb.reshape(-1, 3) / 255.0
    hsv = np.array([colorsys.rgb_to_hsv(*p) for p in flat]).reshape(rgb.shape)
    hue = hsv[..., 0] * 360.0
    mask = (hue >= low_hue) & (hue <= high_hue) & (hsv[..., 1] >= low_sat) & (hsv[..., 1] <= high_sat) \
        & (hsv[..., 2] >= low_val) & (hsv[..., 2] <= high_val)
    if regions:
        inside = np.zeros(mask.shape, dtype=bool)
        height, width = mask.shape
        for left, top, right, bottom in regions:
            inside[int(top * height):int(bottom * height), int(left * width):int(right * width)] = True
        mask &= inside
    # حافة ناعمة حتى لا يظهر خط بين المصبوغ وما حوله.
    soft = Image.fromarray((mask * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.2))
    return np.asarray(soft).astype(np.float64) / 255.0


def recolour(image: Image.Image, rules: list) -> Image.Image:
    rgba = np.asarray(image.convert("RGBA")).astype(np.float64)
    rgb = rgba[..., :3]
    for rule in rules:
        spec, colour = rule[0], rule[1]
        regions = rule[2] if len(rule) > 2 else None
        mask = cloth_mask(rgb.astype(np.uint8), spec, regions)
        if mask.max() <= 0.0:
            continue
        luma = rgb @ np.array([0.299, 0.587, 0.114])
        # الإضاءة منسوبة إلى ما هو أفتح من متوسط القماش قليلاً: الطيّات تبقى، واللون الجديد يبلغ قيمته.
        reference = np.percentile(luma[mask > 0.5], 70) if (mask > 0.5).any() else 128.0
        target = np.array([int(colour[i:i + 2], 16) for i in (0, 2, 4)], dtype=np.float64)
        shade = np.clip(luma / max(reference, 1.0), 0.0, 1.35)[..., None]
        if spec == ANY:
            # رسم يُمحى: لون مسطّح بظل القماش المعتاد، فلا يبقى أثر خطوطه.
            shade = np.full_like(shade, 0.9)
        dyed = np.clip(target[None, None, :] * shade, 0, 255)
        rgb = rgb * (1.0 - mask[..., None]) + dyed * mask[..., None]
    rgba[..., :3] = rgb
    return Image.fromarray(rgba.astype(np.uint8), "RGBA")


def convert(source: Path) -> None:
    for person in PEOPLE:
        folder = OUT / person
        folder.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(source / person / f"{person}.fbx", folder / f"{person}.fbx")
        for texture in sorted((source / person).glob("*_color.tga")):
            kind = texture.stem.split("_")[-2]
            if kind not in SIZES:
                continue
            image = Image.open(texture)
            image = image.convert("RGBA" if kind == "opacity" else "RGB")
            image.resize((SIZES[kind], SIZES[kind]), Image.LANCZOS).save(folder / f"{kind}.png")
        print(" ", person, sorted(p.name for p in folder.iterdir()))
    for person, name, parts in VARIANTS:
        for kind, rules in parts.items():
            base = Image.open(OUT / person / f"{kind}.png")
            dyed = recolour(base, rules)
            dyed.convert(base.mode).save(OUT / person / f"{name}_{kind}.png")
        print("  variant", person, name, sorted(parts))
    (OUT / "anim").mkdir(parents=True, exist_ok=True)
    for name in ANIMATIONS:
        shutil.copyfile(source / f"{name}.fbx", OUT / "anim" / f"{name}.fbx")
    print("  animations:", ANIMATIONS)


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    convert(Path(sys.argv[1]))
