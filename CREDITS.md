# المصادر والرخص

كل أصل أو مكتبة من خارج المشروع يُسجَّل هنا بمصدره ورخصته قبل أن يدخل المستودع.

## داخل التطبيق

| الأصل | المصدر | الرخصة | الملفات |
|---|---|---|---|
| Godot Engine 4.7.2 | https://godotengine.org | MIT. يحمل داخله مكتبات برخصها (منها Jolt Physics برخصة MIT، و FreeType و HarfBuzz و ICU). نص الرخص يجب أن يظهر في شاشة «حول اللعبة» قبل الإصدار | المحرك نفسه |
| نماذج السيارات: «Generic passenger car pack» من Comrade1280 | https://sketchfab.com/3d-models/generic-passenger-car-pack-20f9af9b8a404d5cb022ac6fe87f21f5 | Creative Commons Attribution 4.0 (CC BY 4.0): يجوز الاستخدام التجاري والتعديل مع ذكر المؤلف. **ما عدّلناه:** فُصلت تسع سيارات من الحزمة، دُمجت خامات كل سيارة في خامة واحدة مصغّرة، استُخرج قناع للطلاء ليتغير لونه، ووُحّد اتجاهها ومقاسها (`tools/make_vehicles.py`). الحزمة سيارات عامة لا تمثل طرازاً حقيقياً ولا تحمل علامة تجارية. **يجب أن يظهر هذا الإسناد في شاشة «حول اللعبة» قبل الإصدار** | `assets/vehicles/*.gltf`، `*.bin`، `*.png`، و `data/vehicle_models.json`. الملف الأصلي لا يدخل المستودع |
| نماذج المشاة وحركاتهم: Microsoft Rocketbox Avatar Library | https://github.com/microsoft/Microsoft-Rocketbox | MIT. حقوق النشر: Copyright (c) 2020 Microsoft. نص الرخصة في `assets/people/LICENSE-Rocketbox.txt` ويجب أن يرافق التطبيق. **ما عدّلناه:** ستة أشخاص من المكتبة بخامات مصغّرة (الجسم 512، الرأس والشعر 256) دون خامات التضاريس واللمعان، وحركتا مشي ووقوف ثُبّت جذرهما في مكانه (`tools/make_people.py`, `PeopleModels`) | `assets/people/` و `data/people_models.json` |
| خط Cairo (متغيّر الوزن) | https://github.com/google/fonts/tree/main/ofl/cairo | SIL Open Font License 1.1. حقوق النشر: The Cairo Project Authors | `assets/fonts/Cairo-Variable.ttf`، ونص الرخصة في `assets/fonts/Cairo-OFL.txt` |

كل ما عدا ذلك داخل التطبيق من صنع المشروع: المجسّمات (المباني، الأعمدة، تجهيزات الدورية) تُبنى بالكود، والأصوات (المحرك، المنبّه، صفارة الدورية، رنين الهاتف) تُولَّد بالكود. لا ملف مأخوذ من مصدر خارجي.

## مولَّد داخل المشروع

| الأصل | كيف صُنع | الملفات |
|---|---|---|
| شواخص المرور (39) | مرسومة بسكربت `tools/make_signs.py` من أشكال هندسية وفق الاتفاقية الدولية للشواخص؛ حروفها من خط Cairo (OFL) محوَّلة إلى مسارات | `assets/signs/*.svg` |
| خامات العالم: إسفلت، طابوق، لبخ، مقرنص، باب محل | محسوبة بسكربت `tools/make_textures.py` من ضجيج وأشكال هندسية. بلا صورة ولا مصدر خارجي | `assets/textures/world/*.png` |
| لافتات المحلات | تُرسم داخل اللعبة بخط Cairo من أسماء مؤلَّفة في `data/street_signs.json` | تُولَّد عند بدء الخريطة |
| المجسّمات والمظلّلات كلها | مكتوبة بالكود في `scripts/world/` و `assets/shaders/` | — |

## أدوات تطوير (لا تدخل التطبيق)

| الأداة | المصدر | الرخصة | الملفات |
|---|---|---|---|
| fontTools | https://github.com/fonttools/fonttools | MIT. يحوّل حروف خط Cairo إلى مسارات داخل رسوم الشواخص (`tools/make_signs.py`). لا يدخل التطبيق | يُثبَّت على جهاز البناء بـ `pip install fonttools` عند إعادة رسم الشواخص فقط |
| GUT 9.7.1 (Godot Unit Test) | https://github.com/bitwes/Gut | MIT. حقوق النشر: Tom "Butch" Wesley | `addons/gut/`، مستثنى من التصدير |

## من صاحب المشروع

| الأصل | الملفات |
|---|---|
| أيقونة وشعار «إجازة» | الأصل `docs/brand/icon_source.webp`، والمقاسات المولَّدة في `assets/ui/icon.png` و `assets/ui/android/` |

## مواد مرجعية (لا تدخل التطبيق ولا المستودع)

انظر `docs/reference/README.md`.

## مطلوب قبل الإصدار

- شاشة داخل اللعبة تعرض رخصة Godot ورخص مكتباته ورخصة الخط.
