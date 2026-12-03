#!/usr/bin/env python3
"""يكتب أيقونات الواجهة في assets/ui/icons/ (القرار 374): رسم أصلي للمشروع، خطوط بيضاء على شبكة 96.

اللون يُعطى في Godot بـ modulate أو icon_*_color، فكل أيقونة بيضاء. الخط بعرض 7 وأطراف مستديرة،
كي تبقى واضحة من 28 إلى 64 بكسل على شاشة هاتف.

الاستعمال: python3 tools/make_ui_icons.py   ثم   godot --headless --import
"""
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "ui", "icons")

HEAD = ('<svg xmlns="http://www.w3.org/2000/svg" width="96" height="96" viewBox="0 0 96 96" '
        'fill="none" stroke="#ffffff" stroke-width="7" stroke-linecap="round" stroke-linejoin="round">')
FILL = 'fill="#ffffff" stroke="none"'

ICONS = {
    # مسار الإجازة: طريق يتعرّج إلى علم الوصول.
    "path": f'''<path d="M22 84 C22 62 50 62 50 46 C50 32 30 32 30 20"/>
<path d="M58 14 V50"/><path d="M58 16 H80 L74 25 L80 34 H58" {FILL}/>
<circle cx="22" cy="84" r="5" {FILL}/>''',
    # الأكاديمية: قبعة التخرج.
    "academy": '''<path d="M8 38 L48 20 L88 38 L48 56 Z"/>
<path d="M26 47 V66 C26 74 70 74 70 66 V47"/><path d="M88 38 V60"/>''',
    # تحديات اليوم: ساعة إيقاف.
    "challenge": '''<circle cx="48" cy="54" r="30"/><path d="M48 54 L60 42"/><path d="M40 12 H56"/><path d="M48 12 V24"/>
<path d="M76 24 L82 30"/>''',
    # خريطة: دبوس موقع.
    "pin": f'''<path d="M48 88 C48 88 20 58 20 38 A28 28 0 0 1 76 38 C76 58 48 88 48 88 Z"/>
<circle cx="48" cy="38" r="9" {FILL}/>''',
    # قيادة حرة: مقود.
    "wheel": f'''<circle cx="48" cy="48" r="36"/><circle cx="48" cy="48" r="9" {FILL}/>
<path d="M14 44 C30 40 66 40 82 44"/><path d="M48 57 V84"/>''',
    # سجل السائق: بطاقة هوية.
    "record": f'''<rect x="10" y="20" width="76" height="56" rx="10"/><circle cx="34" cy="44" r="8"/>
<path d="M22 64 C24 54 44 54 46 64"/><path d="M56 40 H76"/><path d="M56 54 H70"/>''',
    # الكراج: مقدمة سيارة.
    "garage": f'''<path d="M14 58 L22 34 C24 28 28 26 34 26 H62 C68 26 72 28 74 34 L82 58"/>
<rect x="10" y="56" width="76" height="20" rx="7"/><path d="M18 76 V84"/><path d="M78 76 V84"/>
<circle cx="25" cy="66" r="4" {FILL}/><circle cx="71" cy="66" r="4" {FILL}/>''',
    # حول اللعبة: علامة معلومات.
    "info": f'''<circle cx="48" cy="48" r="38"/><path d="M48 44 V70"/><circle cx="48" cy="29" r="5" {FILL}/>''',
    # اللغة: كرة أرضية.
    "globe": '''<circle cx="48" cy="48" r="38"/><path d="M10 48 H86"/>
<path d="M48 10 C34 24 34 72 48 86"/><path d="M48 10 C62 24 62 72 48 86"/>''',
    # الإعدادات: منزلقات.
    "settings": f'''<path d="M14 26 H82"/><path d="M14 48 H82"/><path d="M14 70 H82"/>
<circle cx="34" cy="26" r="9" fill="#002259"/><circle cx="62" cy="48" r="9" fill="#002259"/>
<circle cx="42" cy="70" r="9" fill="#002259"/>''',
    # الكاميرا: كاميرا فيديو.
    "camera": f'''<rect x="8" y="28" width="58" height="42" rx="9"/><path d="M66 42 L88 30 V68 L66 56"/>''',
    # إيقاف مؤقت.
    "pause": f'''<rect x="24" y="18" width="16" height="60" rx="5" {FILL}/><rect x="56" y="18" width="16" height="60" rx="5" {FILL}/>''',
    # المحرك: زر التشغيل.
    "power": '''<path d="M48 12 V46"/><path d="M28 24 A32 32 0 1 0 68 24"/>''',
    # حزام الأمان: راكب وحزام قطري.
    "seatbelt": f'''<circle cx="48" cy="18" r="9" {FILL}/>
<path d="M28 88 V48 C28 38 36 32 48 32 C60 32 68 38 68 48 V88"/><path d="M30 38 L66 76" stroke-width="9"/>''',
    # مفاتيح الأضواء والماسحات: مصباح أمامي.
    "lights": '''<path d="M44 18 C24 18 16 34 16 48 C16 62 24 78 44 78 Z"/>
<path d="M58 28 H86"/><path d="M58 48 H86"/><path d="M58 68 H86"/>''',
    # الرجوع: سهم دائري (لا يعتمد على اتجاه اللغة).
    "back": '''<path d="M30 30 H60 C74 30 84 40 84 54 C84 68 74 78 60 78 H30"/><path d="M42 16 L28 30 L42 44"/>''',
    # إعادة المحاولة.
    "retry": '''<path d="M78 48 A30 30 0 1 1 68 26"/><path d="M70 10 V28 H52"/>''',
    # الدروس: كتاب مفتوح.
    "book": '''<path d="M48 26 C38 18 22 18 10 22 V76 C22 72 38 72 48 80 C58 72 74 72 86 76 V22 C74 18 58 18 48 26 Z"/>
<path d="M48 26 V80"/>''',
}


def main() -> None:
    os.makedirs(OUT, exist_ok=True)
    for name, body in ICONS.items():
        with open(os.path.join(OUT, name + ".svg"), "w", encoding="utf-8") as handle:
            handle.write(HEAD + "\n" + body + "\n</svg>\n")
    print("wrote %d icons to %s" % (len(ICONS), OUT))


if __name__ == "__main__":
    main()
