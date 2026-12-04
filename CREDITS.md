# المصادر والرخص

كل أصل أو مكتبة من خارج المشروع يُسجَّل هنا بمصدره ورخصته قبل أن يدخل المستودع.

## داخل التطبيق

| الأصل | المصدر | الرخصة | الملفات |
|---|---|---|---|
| Godot Engine 4.7.2 | https://godotengine.org | MIT. يحمل داخله مكتبات برخصها (منها Jolt Physics برخصة MIT، و FreeType و HarfBuzz و ICU). نص الرخص يجب أن يظهر في شاشة «حول اللعبة» قبل الإصدار | المحرك نفسه |
| أيقونات الواجهة (18 أيقونة خطية) | رسم أصلي للمشروع بالكود (`tools/make_ui_icons.py`، القرار 374) | ملك المشروع، بلا قيد | `assets/ui/icons/*.svg` |
| نماذج السيارات: «Generic passenger car pack» من Comrade1280 | https://sketchfab.com/3d-models/generic-passenger-car-pack-20f9af9b8a404d5cb022ac6fe87f21f5 | Creative Commons Attribution 4.0 (CC BY 4.0): يجوز الاستخدام التجاري والتعديل مع ذكر المؤلف. **ما عدّلناه:** فُصلت تسع سيارات من الحزمة، دُمجت خامات كل سيارة في خامة واحدة مصغّرة، استُخرج قناع للطلاء ليتغير لونه، ووُحّد اتجاهها ومقاسها (`tools/make_vehicles.py`). الحزمة سيارات عامة لا تمثل طرازاً حقيقياً ولا تحمل علامة تجارية. **يجب أن يظهر هذا الإسناد في شاشة «حول اللعبة» قبل الإصدار** | `assets/vehicles/*.gltf`، `*.bin`، `*.png`، و `data/vehicle_models.json`. الملف الأصلي لا يدخل المستودع |
| التكتك: «Autorikshaw - Indian Tuk Tuk» من bhagathartworks | https://sketchfab.com/3d-models/autorikshaw-indian-tuk-tuk-5775d012693741008acff9dad410e92d | CC BY 4.0. **ما عدّلناه:** خامته مصغّرة إلى 512، ووُحّد اتجاهه ومقاسه (`tools/make_vehicles_extra.py`). بلا علامة تجارية. الإسناد يجب أن يظهر في «حول اللعبة» | `assets/vehicles/tuktuk.*` |
| الفان وشاحنة الصندوق: «Shvan '92 - Low poly model» و «LCT 3000 '95 - Low poly model» من Daniel Zhabotinsky | https://sketchfab.com/3d-models/shvan-92-low-poly-model-09d718c9cf72401b8534d265a06a803f و https://sketchfab.com/3d-models/lct-3000-95-low-poly-model-663a0953c038434a918cb85725c88ffa | CC BY 4.0. مركبتان بأسماء متخيَّلة من صانعهما، لا طراز حقيقي. **ما عدّلناه:** حُذفت المقصورة ولوحات الأرقام والشارات، دُمجت الخامات في خامة واحدة مصغّرة، صار الهيكل يأخذ لون المركبة في اللعبة، ووُحّد الاتجاه والمقاس (`tools/make_vehicles_extra.py`). الإسناد يجب أن يظهر في «حول اللعبة» | `assets/vehicles/van.*`، `assets/vehicles/box_truck.*` |
| سيارات الشارع العراقي (القرار 332): «Tozzo '98» و «Kiri '86» و «Ace '11» و «Urban '10» و «Conquer '89 Pickup» و «LCT 3000 '07» (Low poly model) من Daniel Zhabotinsky | https://sketchfab.com/3d-models/tozzo-98-low-poly-model-d43bb748da364af2b3f0a9348365f0fb و https://sketchfab.com/3d-models/kiri-86-low-poly-model-5c17c582ef9549798f694b660feea42a و https://sketchfab.com/3d-models/ace-11-low-poly-model-055ff8a21b8d4d279debca089e2fafcd و https://sketchfab.com/3d-models/urban-10-low-poly-model-2866efdfa943484391ef8313768e074d و https://sketchfab.com/3d-models/conquer-89-pickup-low-poly-model-6c48c94be8974dc7a5932f697c0ba68f و https://sketchfab.com/3d-models/lct-3000-07-low-poly-model-3be03b6a43aa41898c9ca806b8787052 | CC BY 4.0. مركبات بأسماء متخيَّلة من صانعها، لا طراز حقيقي ولا شعار. **ما عدّلناه:** حُذفت المقصورة ولوحات الأرقام والشارات، دُمجت الخامات في خامة واحدة مصغّرة، صار الهيكل يأخذ لون المركبة في اللعبة، ووُحّد الاتجاه والمقاس (`tools/make_vehicles_extra.py`) | `assets/vehicles/{tozzo,kiri,ace,urban,conquer,lct}.*` |
| حافلة الركاب الصغيرة: «MiniBus» من Tuna Bozankaya | https://sketchfab.com/3d-models/minibus-57aee03dbd5840109a72921d3a0bb950 | CC BY 4.0. بلا شعار. **ما عدّلناه:** ضُيّق عرضه ووُحّد اتجاهه ومقاسه (`tools/make_vehicles_extra.py`) | `assets/vehicles/minibus.*` |
| حافلة النقل العام: «Green Bus Low Poly» من goart (cgart.com) | https://sketchfab.com/3d-models/green-bus-low-poly-9c662e4666c54d51a008541cb8cb1869 | CC BY 4.0. بلا شعار. **ما عدّلناه:** ضُيّق عرضه، صُغّرت خامته، ووُحّد اتجاهه ومقاسه (`tools/make_vehicles_extra.py`) | `assets/vehicles/city_bus.*` |
| نماذج المشاة وحركاتهم: Microsoft Rocketbox Avatar Library | https://github.com/microsoft/Microsoft-Rocketbox | MIT. حقوق النشر: Copyright (c) 2020 Microsoft. نص الرخصة في `assets/people/LICENSE-Rocketbox.txt` ويجب أن يرافق التطبيق. **ما عدّلناه:** خمسة وعشرون شخصاً من المكتبة (ثلاثة وعشرون ماشياً، منهم رجال بالدشداشة والشماغ، ونساء بالعباءة والحجاب، وأطفال وكبار في السن؛ ورجل مرور Police_Male_05، ومسعف Medical_Male_01) بخامات مصغّرة (الجسم 512، الرأس والشعر والشماغ 256) دون خامات التضاريس واللمعان، وأربعة عشر زياً مصبوغاً من خاماتهم (ألوان الدشداشة والثوب والحجاب، وزي المدرسة، القرار 330)، وعشر حركات (مشي ومشي بطيء، وقوف، حديث، كتابة، تلويح، إشارة) ثُبّت جذرها في مكانه (`tools/make_people.py`, `PeopleModels`) | `assets/people/` و `data/people_models.json` |
| خامات مصوَّرة وصور السماء ولحاء الشجر من Poly Haven: الإسفلت `asphalt_02`، الطابوق `yellow_brick`، المقرنص `interlocking_concrete_pavers`، اللبخ `plastered_wall_04`، التراب `sand_01`، اللحاء `palm_tree_bark` و `eucalyptus_bark`، والسماء `kloofendal_48d_partly_cloudy_puresky` و `qwantani_morning_puresky` و `qwantani_sunset_puresky` و `qwantani_night_puresky` و `kloofendal_overcast_puresky` | https://polyhaven.com/a/<اسم الأصل> (مثلاً https://polyhaven.com/a/asphalt_02) | CC0 1.0 (ملك عام: لا يُشترط ذكر المصدر، ونذكره شكراً). **ما عدّلناه:** صُغّرت وحُزمت في قنوات (تفصيل الإضاءة وميل السطح)، وقُصّ النصف العلوي من صور السماء (`tools/make_photo_assets.py`). الأصول بمقاسها الكامل خارج المستودع | `assets/textures/world/` (asphalt, brick, brick_color, paver, plaster, ground)، `assets/textures/sky/`، ولحاء الجذوع في `assets/textures/foliage/foliage.png` |
| بيانات خريطة النجف الأشرف: OpenStreetMap | https://www.openstreetmap.org/copyright | «© OpenStreetMap contributors»، برخصة Open Database License 1.0 (ODbL): يجوز الاستخدام التجاري مع ذكر المصدر، وما اشتُقّ من القاعدة نفسها يُشارك بالرخصة نفسها. **ما أخذناه:** ترتيب الشوارع حول الحرم العلوي (الطوسي، الرسول، الإمام الصادق، الإمام زين العابدين، شارع السور، شارع المدينة) واتجاهاتها، ومقاسات الحرم (الصحن الحيدري، مبنى الحرم، ارتفاع القبة، المئذنتان، برج الساعة)، وعدد الفنادق في كل ربع. حوّلها `tools/make_najaf_map.py` إلى شبكة قطع اللعبة (تقريب لا نسخ). **يجب أن يظهر الإسناد «© OpenStreetMap contributors» في شاشة «حول اللعبة» قبل الإصدار** | `data/maps/najaf.json`. ملف البيانات الخام (OSM JSON) خارج المستودع |
| خط Cairo (متغيّر الوزن) | https://github.com/google/fonts/tree/main/ofl/cairo | SIL Open Font License 1.1. حقوق النشر: The Cairo Project Authors | `assets/fonts/Cairo-Variable.ttf`، ونص الرخصة في `assets/fonts/Cairo-OFL.txt` |

كل ما عدا ذلك داخل التطبيق من صنع المشروع: المجسّمات (المباني، الأعمدة، تجهيزات الدورية) تُبنى بالكود، والأصوات كلها من صنع المشروع (انظر «مولَّد داخل المشروع»). لا ملف صوت مأخوذ من مصدر خارجي إلا موسيقى صاحب المشروع (انظر «من صاحب المشروع»).

## مولَّد داخل المشروع

| الأصل | كيف صُنع | الملفات |
|---|---|---|
| شواخص المرور (39) | مرسومة بسكربت `tools/make_signs.py` من أشكال هندسية وفق الاتفاقية الدولية للشواخص؛ حروفها من خط Cairo (OFL) محوَّلة إلى مسارات | `assets/signs/*.svg` |
| رسوم أسئلة الدورة النظرية (142) | أعدنا رسمها بالفكتور يدوياً من وصف صور دليل مديرية المرور العامة، بلا نسخ لصوره (`tools/make_theory_guide.py` يحوّلها PNG) | `assets/theory/` |
| خامة باب المحل اللفّاف | محسوبة بسكربت `tools/make_textures.py` من ضجيج وأشكال هندسية. بلا صورة ولا مصدر خارجي. (السكربت يولّد أيضاً نسخاً محسوبة من الإسفلت والطابوق واللبخ والمقرنص: بدائل إن غابت الصور، فلا تُشغّله فوق الخامات المصوَّرة إلا قصداً) | `assets/textures/world/shutter.png` |
| سعف النخيل وعناقيد أوراق الشجر | مرسومة بسكربت `tools/make_photo_assets.py` (أشكال هندسية: عِرق وخوص، أوراق بيضوية). بلا صورة خارجية | `assets/textures/foliage/foliage.png` (الثلثان العلويان) |
| لافتات المحلات | تُرسم داخل اللعبة بخط Cairo من أسماء مؤلَّفة في `data/street_signs.json` | تُولَّد عند بدء الخريطة |
| المجسّمات والمظلّلات كلها | مكتوبة بالكود في `scripts/world/` و `assets/shaders/` | — |
| أصوات القيادة: المحرك (ست سرعات × طبقتان)، المشغّل والإطفاء، المنبّه، طقطقة الإشارة، الإطارات، الهواء، الصرير، المطر، أجواء الشارع | مولَّدة بسكربت `tools/make_audio.py` (numpy وحده: نبضات احتراق وأنماط رنين وضجيج مرشَّح). بلا تسجيل ولا مصدر خارجي (القرار 170) | `assets/audio/*.wav` و `data/audio.json` |
| إعلانات الشوارع العامة (16 تصميماً: حملات سلامة ومحلات مؤلَّفة) | مرسومة بسكربت `tools/make_ads.py` من أشكال هندسية وخط Cairo (OFL)، نصوصها من `data/ads.json`. بلا صورة خارجية (القرار 350) | `assets/ads/public/` |
| صفارة الدورية والإسعاف، رنين الهاتف، طقّة الكاميرا | تُولَّد بالكود عند البدء في `scripts/rules/law_audio.gd` | — |

## أدوات تطوير (لا تدخل التطبيق)

| الأداة | المصدر | الرخصة | الملفات |
|---|---|---|---|
| fontTools | https://github.com/fonttools/fonttools | MIT. يحوّل حروف خط Cairo إلى مسارات داخل رسوم الشواخص (`tools/make_signs.py`). لا يدخل التطبيق | يُثبَّت على جهاز البناء بـ `pip install fonttools` عند إعادة رسم الشواخص فقط |
| GUT 9.7.1 (Godot Unit Test) | https://github.com/bitwes/Gut | MIT. حقوق النشر: Tom "Butch" Wesley | `addons/gut/`، مستثنى من التصدير |

## من صاحب المشروع

| الأصل | الملفات |
|---|---|
| مجسّم رجل المرور بزيّه: زوّده صاحب المشروع، مولَّداً في Tripo (tripo3d.ai) باشتراكه المدفوع، وأكّد في 2026-12-01 أن له حق استعماله في اللعبة. النسخة الحالية (2026-12-03، القرار 320) GLB من Tripo بلا هيكل، مجلود على هيكل Mixamo للنسخة السابقة وحركاتنا منقولة إليه (`tools/make_officer_model.sh`). تأكيد الحق في استعمال هذه النسخة لم يُكتب بعد، ويُفترض أنها من الاشتراك نفسه | `assets/characters/officer_model/` (خارج المستودع العام) |
| الموسيقى الرسمية للعبة (القائمة والأكاديمية): زوّدها صاحب المشروع ملف MP3، وأكّد في 2026-12-01 أنها مجانية عامة بلا حقوق. اسم الملف (`nastelbom-suspense-suspense-music-623762.mp3`) يدل على مقطوعة «Suspense» من nastelbom على Pixabay، ورخصتها تسمح بها داخل منتج ولو تجارياً ولا تسمح بتوزيع الملف وحده، فيبقى خارج المستودع العام | `assets/audio/music/theme.ogg` (خارج المستودع العام) |
| صور إعلانات الشوارع الخاصة: صور زوّدها صاحب المشروع بموافقته لتصميم إعلانات داخل اللعبة. تُركَّب بـ `tools/make_ads.py <مجلد>`، والصور والأطالس لا تدخل المستودع العام (القرار 351) | `assets/ads/private/` (خارج المستودع العام) |
| أيقونة وشعار «إجازة» | الأصل `docs/brand/icon_source.webp`، والمقاسات المولَّدة في `assets/ui/icon.png` و `assets/ui/android/` |

## مواد مرجعية (لا تدخل التطبيق ولا المستودع)

انظر `docs/reference/README.md`.

## داخل اللعبة

شاشة «حول اللعبة» ← «المصادر والرخص» تعرض إسناد كل أصل أعلاه بنصّه (مؤلفه ومصدره ورخصته وما عدّلناه)، ونص رخصة MIT لمكتبة Rocketbox ونص رخصة خط Cairo كاملين، ورخصة Godot ومكوّناته ورخصها من المحرك نفسه. محتواها `data/credits.json` يولّده `python3 tools/make_credits.py`: **أي أصل جديد يُضاف هنا وفي السكربت معاً**، واختبار في `test_menu.gd` يتحقق أن كل إسناد يظهر.
