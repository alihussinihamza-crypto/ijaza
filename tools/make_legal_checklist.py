#!/usr/bin/env python3
"""يكتب docs/LEGAL_CHECKLIST.md: كل سجل قانوني غير مؤكد في جدول يملؤه صاحب المشروع أو المراجع القانوني.

لا يغيّر أي سجل. التأكيد (verified) يُكتب بتعليمة صريحة من صاحب المشروع بعد مطابقة النص الرسمي.
الاستعمال: python3 tools/make_legal_checklist.py
"""
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
HEAD = """# قائمة التأكيد القانوني — بوابة الإصدار

بوابة الإصدار (`tools/build.sh --release`) لا تمرّ ما دام سجل قانوني واحد غير مؤكد (معيار قبول المرحلة 7). **التأكيد لا يفعله المطوّر ولا جلسة العمل:** يفعله صاحب المشروع أو مراجع قانوني بمطابقة كل بند على النص الرسمي النافذ (قانون المرور رقم 8 لسنة 2019 في الوقائع العراقية، وما تنشره مديرية المرور العامة).

**طريقة الرد:** لكل بند اكتب ✓ (مطابق) أو التصحيح، واذكر المصدر الرسمي مرة واحدة (رقم عدد الوقائع أو الرابط). بعدها، وبتعليمة صريحة منك، يُكتب في كل سجل مؤكد `verified: true` و `verified_date` و `source_url`. والبنود التي لا يمكن تأكيدها تُحذف من اللعبة أو تُعرض بلا مبلغ.

يولّد هذا الملف `python3 tools/make_legal_checklist.py`.
"""


def load(name):
    with open(os.path.join(ROOT, "data", name), encoding="utf-8") as handle:
        return json.load(handle)


def cell(text, limit=0):
    text = str(text).replace("|", "/").replace("\n", " ").strip()
    return text[:limit] + "…" if limit and len(text) > limit else text


def main():
    violations = [r for r in load("violations.json")["records"] if not r.get("verified")]
    law = [r for r in load("law.json")["records"] if not r.get("verified")]
    exam = load("exam_config.json")
    out = [HEAD, "## المخالفات والغرامات (`data/violations.json`): %d بنداً\n" % len(violations),
           "| # | المعرّف | المخالفة كما في اللعبة | المادة | الغرامة (دينار) | ✓ أو التصحيح |", "|---|---|---|---|---|---|"]
    for r in violations:
        fine = r.get("fine_iqd")
        fine = "{:,}".format(fine) if isinstance(fine, int) else (str(fine) if fine else "—")
        out.append("| %s | `%s` | %s | %s | %s | |" % (r.get("table_no", ""), r["id"], cell(r["title"]["ar"]), r.get("article", ""), fine))
    out += ["", "## سجلات القانون (`data/law.json`): %d\n" % len(law), "| المعرّف | ما يقوله | المادة | ✓ أو التصحيح |", "|---|---|---|---|"]
    for r in law:
        text = r.get("text") or r.get("title") or r.get("summary") or {}
        if isinstance(text, dict):
            text = text.get("ar", "")
        out.append("| `%s` | %s | %s | |" % (r["id"], cell(text, 220), r.get("article", "")))
    out += ["", "## إعدادات الاختبار (`data/exam_config.json`)\n", "| القسم | ما يحمله | ✓ أو التصحيح |", "|---|---|---|"]
    for key in ("theory_exam", "practical_exam", "emergency_numbers", "target_license_category"):
        section = exam.get(key)
        if isinstance(section, dict) and section.get("verified"):
            continue
        out.append("| `%s` | %s | |" % (key, cell(json.dumps(section, ensure_ascii=False), 260)))
    with open(os.path.join(ROOT, "docs", "LEGAL_CHECKLIST.md"), "w", encoding="utf-8") as handle:
        handle.write("\n".join(out) + "\n")
    print("checklist: %d violations, %d law records" % (len(violations), len(law)))


if __name__ == "__main__":
    main()
