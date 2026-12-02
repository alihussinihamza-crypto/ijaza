#!/usr/bin/env python3
"""ينسخ نماذج المشاة من مكتبة Microsoft Rocketbox إلى assets/people/ ويصغّر خاماتها للهاتف.

المصدر: https://github.com/microsoft/Microsoft-Rocketbox (رخصة MIT، انظر CREDITS.md).
المكتبة كبيرة ولا تدخل المستودع. نزّل منها ما في القائمتين أدناه في مجلد بهذا الشكل:

    <المجلد>/<اسم الشخص>/<اسم الشخص>.fbx  ومعه ملفات *_color.tga من مجلد Textures
    <المجلد>/<اسم الحركة>.fbx

ثم:  python3 tools/make_people.py <المجلد>   و   godot --headless --import

الخامات الأصلية 2048 بكسل لكل شخص (جسم ورأس وشعر): تُصغَّر إلى 512 و 256، وتُترك خامات التضاريس واللمعان.
"""
import shutil
import sys
from pathlib import Path

from PIL import Image

OUT = Path(__file__).resolve().parent.parent / "assets" / "people"
# المشاة، ثم أصحاب الأدوار: رجل المرور (قميص أبيض وقبعة بيضاء) والمسعف.
PEOPLE = ["Business_Male_02", "Male_Adult_05", "Male_Adult_14", "Male_Adult_09", "Delivery_Male_01", "Business_Female_02",
          "Male_Adult_02", "Female_Adult_05", "Male_Child_01", "Female_Child_01", "Police_Male_05", "Medical_Male_01"]
ANIMATIONS = ["m_walk_neutral_01", "f_walk_neutral_01", "m_idle_neutral_01", "f_idle_neutral_01",
              "m_gestic_talk_neutral_01", "m_documents_note", "m_wave_01", "m_gestic_presentation_right_01"]
SIZES = {"body": 512, "head": 256, "opacity": 256}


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
    (OUT / "anim").mkdir(parents=True, exist_ok=True)
    for name in ANIMATIONS:
        shutil.copyfile(source / f"{name}.fbx", OUT / "anim" / f"{name}.fbx")
    print("  animations:", ANIMATIONS)


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    convert(Path(sys.argv[1]))
