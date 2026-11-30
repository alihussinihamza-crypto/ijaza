#!/usr/bin/env bash
# يشغّل الاختبارات الآلية ويطبع ملخصاً قصيراً: الإخفاقات والأخطاء والقياسات، ثم الأعداد.
#
#   tools/test.sh                         كل الاختبارات
#   tools/test.sh test_car_physics.gd     ملف واحد
#
# --fixed-fps 60 يجعل الفيزياء تتقدم بخطوة ثابتة وأسرع من الزمن الحقيقي.
# السجل الكامل في build/tests.log.
#
# تحذيرات المحرك لا تُفشل الاختبار داخل GUT (failure_error_types في .gutconfig.json)، لأن Jolt يطبع
# أحياناً تحذيراً عن عدد المهام حين تجري المحاكاة أسرع من الزمن الحقيقي. أخطاء السكربت تُلتقط هنا من السجل.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
GODOT="${GODOT:-godot}"
LOG="build/tests.log"
ARGS=(-gconfig=.gutconfig.json -gexit)
if [[ -n "${1:-}" ]]; then ARGS+=("-gselect=$1"); fi

# الاستيراد يحدّث سجل الأصناف (class_name) وملفات الترجمة قبل تشغيل الاختبارات.
"$GODOT" --headless --import >build/import.log 2>&1
"$GODOT" --headless --fixed-fps 60 -s addons/gut/gut_cmdln.gd "${ARGS[@]}" >"$LOG" 2>&1
STATUS=$?
# أسطر الألوان تُنظَّف ليسهل البحث.
sed -i 's/\x1b\[[0-9;]*m//g' "$LOG"

grep -E "SCRIPT ERROR|Parse Error|\[Failed\]|\[Risky\]|\[Pending\]" "$LOG" | sort | uniq -c | sort -rn | head -40
grep -E "^\s+(.*measured|0-100|turning radius)" "$LOG" | sed 's/^ */  /'
grep -E "^(Scripts|Tests|Passing Tests|Failing Tests|Risky/Pending|Asserts|Time) " "$LOG"

if grep -qE "SCRIPT ERROR|Parse Error" "$LOG"; then echo "TESTS FAILED: script errors"; exit 1; fi
if grep -qE "^Failing Tests +[1-9]" "$LOG" || [[ $STATUS -ne 0 ]]; then echo "TESTS FAILED"; exit 1; fi
if grep -qE "^Risky/Pending +[1-9]" "$LOG"; then echo "TESTS FAILED: risky or pending tests"; exit 1; fi
if ! grep -qE "^Passing Tests +[1-9]" "$LOG"; then echo "TESTS FAILED: no tests ran"; exit 1; fi
echo "TESTS OK"
