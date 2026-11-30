# المصادر والرخص

كل أصل أو مكتبة من خارج المشروع يُسجَّل هنا بمصدره ورخصته قبل أن يدخل المستودع.

## داخل التطبيق

| الأصل | المصدر | الرخصة | الملفات |
|---|---|---|---|
| Godot Engine 4.7.2 | https://godotengine.org | MIT. يحمل داخله مكتبات برخصها (منها Jolt Physics برخصة MIT، و FreeType و HarfBuzz و ICU). نص الرخص يجب أن يظهر في شاشة «حول اللعبة» قبل الإصدار | المحرك نفسه |
| خط Cairo (متغيّر الوزن) | https://github.com/google/fonts/tree/main/ofl/cairo | SIL Open Font License 1.1. حقوق النشر: The Cairo Project Authors | `assets/fonts/Cairo-Variable.ttf`، ونص الرخصة في `assets/fonts/Cairo-OFL.txt` |

## أدوات تطوير (لا تدخل التطبيق)

| الأداة | المصدر | الرخصة | الملفات |
|---|---|---|---|
| GUT 9.7.1 (Godot Unit Test) | https://github.com/bitwes/Gut | MIT. حقوق النشر: Tom "Butch" Wesley | `addons/gut/`، مستثنى من التصدير |

## من صاحب المشروع

| الأصل | الملفات |
|---|---|
| أيقونة وشعار «إجازة» | الأصل `docs/brand/icon_source.webp`، والمقاسات المولَّدة في `assets/ui/icon.png` و `assets/ui/android/` |

## مواد مرجعية (لا تدخل التطبيق ولا المستودع)

انظر `docs/reference/README.md`.

## مطلوب قبل الإصدار

- شاشة داخل اللعبة تعرض رخصة Godot ورخص مكتباته ورخصة الخط.
