#!/usr/bin/env python3
"""يكتب data/credits.json: ما تعرضه شاشة «المصادر والرخص» داخل اللعبة.

المرجع CREDITS.md؛ هذا السكربت يحمل الإسناد المطلوب لكل أصل بنصّه، ويضيف نصوص الرخص من ملفاتها
(assets/people/LICENSE-Rocketbox.txt و assets/fonts/Cairo-OFL.txt) حتى ترافق التطبيق.
رخص المحرك ومكتباته تقرؤها اللعبة من المحرك نفسه (Engine.get_license_text و get_copyright_info).

الاستعمال: python3 tools/make_credits.py
"""
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

ENTRIES = [
    {
        "id": "vehicles",
        "title": {"ar": "نماذج السيارات", "en": "Car models"},
        "work": "Generic passenger car pack",
        "author": "Comrade1280",
        "url": "https://sketchfab.com/3d-models/generic-passenger-car-pack-20f9af9b8a404d5cb022ac6fe87f21f5",
        "license": "CC BY 4.0 — https://creativecommons.org/licenses/by/4.0/",
        "changes": {"ar": "فُصلت تسع سيارات، ودُمجت خاماتها وصُغّرت، واستُخرج قناع للطلاء، ووُحّد الاتجاه والمقاس.",
                    "en": "Nine cars separated; textures merged and reduced; paint mask extracted; orientation and size normalised."},
    },
    {
        "id": "tuktuk",
        "title": {"ar": "التكتك", "en": "Tuk-tuk"},
        "work": "Autorikshaw - Indian Tuk Tuk",
        "author": "bhagathartworks",
        "url": "https://sketchfab.com/3d-models/autorikshaw-indian-tuk-tuk-5775d012693741008acff9dad410e92d",
        "license": "CC BY 4.0 — https://creativecommons.org/licenses/by/4.0/",
        "changes": {"ar": "صُغّرت خامته، ووُحّد اتجاهه ومقاسه.", "en": "Texture reduced; orientation and size normalised."},
    },
    {
        "id": "van_truck",
        "title": {"ar": "الفان وشاحنة الصندوق", "en": "Van and box truck"},
        "work": "Shvan '92 - Low poly model; LCT 3000 '95 - Low poly model",
        "author": "Daniel Zhabotinsky",
        "url": "https://sketchfab.com/3d-models/shvan-92-low-poly-model-09d718c9cf72401b8534d265a06a803f ; https://sketchfab.com/3d-models/lct-3000-95-low-poly-model-663a0953c038434a918cb85725c88ffa",
        "license": "CC BY 4.0 — https://creativecommons.org/licenses/by/4.0/",
        "changes": {"ar": "حُذفت المقصورة ولوحات الأرقام والشارات، ودُمجت الخامات وصُغّرت، وصار الهيكل يأخذ لون المركبة.",
                    "en": "Cab interior, plates and badges removed; textures merged and reduced; body takes the vehicle colour."},
    },
    {
        "id": "street_cars",
        "title": {"ar": "سيارات الشارع: صالونان وصغيرة ورباعية وبيك أب وشاحنة توزيع", "en": "Street cars: two saloons, small car, SUV, pickup, delivery truck"},
        "work": "Tozzo '98, Kiri '86, Ace '11, Urban '10, Conquer '89 Pickup, LCT 3000 '07 - Low poly models",
        "author": "Daniel Zhabotinsky",
        "url": "https://sketchfab.com/3d-models/tozzo-98-low-poly-model-d43bb748da364af2b3f0a9348365f0fb ; "
               "https://sketchfab.com/3d-models/kiri-86-low-poly-model-5c17c582ef9549798f694b660feea42a ; "
               "https://sketchfab.com/3d-models/ace-11-low-poly-model-055ff8a21b8d4d279debca089e2fafcd ; "
               "https://sketchfab.com/3d-models/urban-10-low-poly-model-2866efdfa943484391ef8313768e074d ; "
               "https://sketchfab.com/3d-models/conquer-89-pickup-low-poly-model-6c48c94be8974dc7a5932f697c0ba68f ; "
               "https://sketchfab.com/3d-models/lct-3000-07-low-poly-model-3be03b6a43aa41898c9ca806b8787052",
        "license": "CC BY 4.0 — https://creativecommons.org/licenses/by/4.0/",
        "changes": {"ar": "حُذفت المقصورة ولوحات الأرقام والشارات، ودُمجت الخامات وصُغّرت، وصار الهيكل يأخذ لون المركبة.",
                    "en": "Cab interior, plates and badges removed; textures merged and reduced; body takes the vehicle colour."},
    },
    {
        "id": "minibus",
        "title": {"ar": "حافلة الركاب الصغيرة", "en": "Passenger minibus"},
        "work": "MiniBus",
        "author": "Tuna Bozankaya",
        "url": "https://sketchfab.com/3d-models/minibus-57aee03dbd5840109a72921d3a0bb950",
        "license": "CC BY 4.0 — https://creativecommons.org/licenses/by/4.0/",
        "changes": {"ar": "ضُيّق عرضه، ووُحّد اتجاهه ومقاسه.", "en": "Narrowed; orientation and size normalised."},
    },
    {
        "id": "city_bus",
        "title": {"ar": "حافلة النقل العام", "en": "City bus"},
        "work": "Green Bus Low Poly",
        "author": "goart (cgart.com)",
        "url": "https://sketchfab.com/3d-models/green-bus-low-poly-9c662e4666c54d51a008541cb8cb1869",
        "license": "CC BY 4.0 — https://creativecommons.org/licenses/by/4.0/",
        "changes": {"ar": "ضُيّق عرضه، وصُغّرت خامته، ووُحّد اتجاهه ومقاسه.", "en": "Narrowed; texture reduced; orientation and size normalised."},
    },
    {
        "id": "people",
        "title": {"ar": "المشاة ورجل المرور الاحتياطي والمسعف وحركاتهم", "en": "Pedestrians, fallback officer, medic and their animations"},
        "work": "Microsoft Rocketbox Avatar Library",
        "author": "Copyright (c) 2020 Microsoft",
        "url": "https://github.com/microsoft/Microsoft-Rocketbox",
        "license": "MIT (full text below)",
        "license_file": "assets/people/LICENSE-Rocketbox.txt",
        "changes": {"ar": "خمسة وعشرون شخصاً بخامات مصغّرة، وأربعة عشر زياً مصبوغاً من خاماتهم (ألوان الدشداشة والثوب والحجاب، وزي المدرسة)، وعشر حركات ثُبّت جذرها في مكانه.",
                    "en": "Twenty-five characters with reduced textures; fourteen outfits dyed from their textures (dishdasha, dress and hijab colours, school uniforms); ten animations with the root fixed in place."},
    },
    {
        "id": "polyhaven",
        "title": {"ar": "الخامات المصوَّرة والسماء ولحاء الشجر", "en": "Photo textures, skies and bark"},
        "work": "asphalt_02, yellow_brick, interlocking_concrete_pavers, plastered_wall_04, sand_01, palm_tree_bark, eucalyptus_bark, kloofendal_48d_partly_cloudy_puresky, qwantani_morning_puresky, qwantani_sunset_puresky, qwantani_night_puresky, kloofendal_overcast_puresky",
        "author": "Poly Haven",
        "url": "https://polyhaven.com",
        "license": "CC0 1.0 — https://creativecommons.org/publicdomain/zero/1.0/",
        "changes": {"ar": "صُغّرت وحُزمت في قنوات، وقُصّ النصف العلوي من صور السماء. نذكرها شكراً.",
                    "en": "Reduced and channel-packed; upper half of the sky panoramas. Credited with thanks."},
    },
    {
        "id": "osm",
        "title": {"ar": "خريطة النجف الأشرف", "en": "Map of Najaf"},
        "work": "OpenStreetMap",
        "author": "© OpenStreetMap contributors",
        "url": "https://www.openstreetmap.org/copyright",
        "license": "Open Database License (ODbL) 1.0 — https://opendatacommons.org/licenses/odbl/",
        "changes": {"ar": "أُخذ ترتيب الشوارع حول الحرم العلوي الشريف واتجاهاتها ومقاسات الحرم، وقُرّبت إلى شبكة اللعبة.",
                    "en": "Street order and bearings around the shrine and the shrine's dimensions, approximated to the game's grid."},
    },
    {
        "id": "font",
        "title": {"ar": "خط Cairo", "en": "Cairo typeface"},
        "work": "Cairo",
        "author": "Copyright The Cairo Project Authors",
        "url": "https://github.com/google/fonts/tree/main/ofl/cairo",
        "license": "SIL Open Font License 1.1 (full text below)",
        "license_file": "assets/fonts/Cairo-OFL.txt",
        "changes": {"ar": "", "en": ""},
    },
    {
        "id": "music",
        "title": {"ar": "الموسيقى", "en": "Music"},
        "work": "Suspense",
        "author": "nastelbom (Pixabay)",
        "url": "https://pixabay.com/service/license-summary/",
        "license": "Pixabay Content License",
        "changes": {"ar": "حُوّلت إلى OGG.", "en": "Converted to OGG."},
    },
]


def main():
    entries = []
    for entry in ENTRIES:
        entry = dict(entry)
        path = entry.pop("license_file", "")
        if path:
            with open(os.path.join(ROOT, path), encoding="utf-8") as handle:
                entry["license_text"] = handle.read().strip()
        entries.append(entry)
    doc = {"schema_version": 1, "note": "Generated by tools/make_credits.py from CREDITS.md. Do not edit by hand.", "entries": entries}
    with open(os.path.join(ROOT, "data", "credits.json"), "w", encoding="utf-8") as handle:
        json.dump(doc, handle, ensure_ascii=False, indent=2)
        handle.write("\n")
    print("credits", len(entries))


if __name__ == "__main__":
    main()
