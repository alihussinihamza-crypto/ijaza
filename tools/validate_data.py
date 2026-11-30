#!/usr/bin/env python3
"""يفحص ملفات البيانات تحت data/ قبل البناء.

الوضع العادي: يفشل عند خطأ في البنية، ويكتفي بالتحذير من السجلات القانونية غير المؤكدة.
وضع الإصدار (--release): يفشل إن بقي أي سجل قانوني غير مؤكد أو بلا مصدر أو بلا تاريخ تحقق.

    python3 tools/validate_data.py            # للتطوير ونسخ التجربة
    python3 tools/validate_data.py --release  # بوابة الإصدار النهائي
"""
import argparse
import csv
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "data"

RECORD_FILES = ["violations", "law", "signs", "lessons", "questions", "missions"]
LEGAL_FILES = ["violations", "law"]
LEGAL_REQUIRED = ["id", "article", "source_url", "verified_date", "verified"]
EXAM_SECTIONS = ["theory_exam", "practical_exam", "emergency_numbers", "target_license_category"]
UI_LANGUAGES = ["ar", "en"]


class Report:
    def __init__(self):
        self.errors = []
        self.warnings = []

    def error(self, message):
        self.errors.append(message)

    def warn(self, message):
        self.warnings.append(message)


def load_json(path, report):
    try:
        with open(path, encoding="utf-8") as handle:
            return json.load(handle)
    except FileNotFoundError:
        report.error(f"{path.name}: file is missing")
    except json.JSONDecodeError as exc:
        report.error(f"{path.name}: invalid JSON at line {exc.lineno}: {exc.msg}")
    return None


def is_verified(record):
    """سجل مؤكد = verified صحيح، ومعه رابط مصدر وتاريخ تحقق."""
    return (
        record.get("verified") is True
        and bool(str(record.get("source_url") or "").strip())
        and bool(record.get("verified_date"))
    )


def check_record_files(report):
    unverified = []
    for name in RECORD_FILES:
        doc = load_json(DATA / f"{name}.json", report)
        if doc is None:
            continue
        records = doc.get("records")
        if not isinstance(records, list):
            report.error(f"{name}.json: 'records' must be a list")
            continue
        seen = set()
        for index, record in enumerate(records):
            label = f"{name}.json[{index}]"
            if not isinstance(record, dict):
                report.error(f"{label}: record must be an object")
                continue
            record_id = record.get("id")
            if not record_id:
                report.error(f"{label}: missing 'id'")
            elif record_id in seen:
                report.error(f"{name}.json: duplicate id '{record_id}'")
            seen.add(record_id)
            if name not in LEGAL_FILES:
                continue
            label = f"{name}.json:{record_id}"
            for field in LEGAL_REQUIRED:
                if field not in record:
                    report.error(f"{label}: missing legal field '{field}'")
            if not isinstance(record.get("verified"), bool):
                report.error(f"{label}: 'verified' must be true or false")
            if not str(record.get("article") or "").strip():
                report.error(f"{label}: 'article' is empty")
            if record.get("verified") is True and not is_verified(record):
                report.error(f"{label}: marked verified without source_url and verified_date")
            if "fine_iqd" in record and (
                not isinstance(record["fine_iqd"], int) or record["fine_iqd"] <= 0
            ):
                report.error(f"{label}: 'fine_iqd' must be a positive whole number")
            if not is_verified(record):
                unverified.append(label)
    return unverified


def check_exam_config(report):
    doc = load_json(DATA / "exam_config.json", report)
    if doc is None:
        return []
    unverified = []
    for section in EXAM_SECTIONS:
        block = doc.get(section)
        if not isinstance(block, dict):
            report.error(f"exam_config.json: missing section '{section}'")
            continue
        if not is_verified(block):
            unverified.append(f"exam_config.json:{section}")
    return unverified


def check_simple_json(report):
    """كل ملف JSON تحت data/ يجب أن يكون سليم الصياغة، حتى ما لا قاعدة خاصة له."""
    for path in sorted(DATA.rglob("*.json")):
        load_json(path, report)


def check_rules(report):
    """قواعد الكشف: كل قاعدة تشير إلى سجل قانوني موجود، وتشرح نفسها باللغتين. لا مبلغ ولا مادة هنا."""
    doc = load_json(DATA / "rules.json", report)
    if doc is None:
        return
    legal = {}
    for name in LEGAL_FILES:
        records = (load_json(DATA / f"{name}.json", report) or {}).get("records", [])
        legal[name] = {record.get("id") for record in records if isinstance(record, dict)}
    seen = set()
    for rule in doc.get("records", []):
        rule_id = rule.get("id", "?")
        label = f"rules.json:{rule_id}"
        if rule_id in seen:
            report.error(f"rules.json: duplicate id '{rule_id}'")
        seen.add(rule_id)
        source = rule.get("violation_doc", "violations")
        if rule.get("violation_id") not in legal.get(source, set()):
            report.error(f"{label}: violation_id '{rule.get('violation_id')}' is not in {source}.json")
        for field in ("definition", "why", "correct"):
            for language in UI_LANGUAGES:
                if not str((rule.get(field) or {}).get(language, "")).strip():
                    report.error(f"{label}: '{field}' has no {language} text")
        for forbidden in ("fine_iqd", "article"):
            if forbidden in rule:
                report.error(f"{label}: '{forbidden}' belongs in the legal record, not in the detection rule")
    for note in doc.get("notes", []):
        for language in UI_LANGUAGES:
            if not str((note.get("text") or {}).get(language, "")).strip():
                report.error(f"rules.json note '{note.get('id')}': no {language} text")


def check_vo_script(report):
    path = DATA / "vo_script.csv"
    try:
        with open(path, encoding="utf-8", newline="") as handle:
            rows = list(csv.reader(handle))
    except FileNotFoundError:
        report.error("vo_script.csv: file is missing")
        return
    header = ["id", "speaker", "context", "text_ar", "text_en", "audio_file", "status"]
    if not rows or rows[0] != header:
        report.error(f"vo_script.csv: header must be {','.join(header)}")
        return
    seen = set()
    for line, row in enumerate(rows[1:], start=2):
        if not any(cell.strip() for cell in row):
            continue
        if len(row) != len(header):
            report.error(f"vo_script.csv line {line}: expected {len(header)} columns, found {len(row)}")
            continue
        if row[0] in seen:
            report.error(f"vo_script.csv line {line}: duplicate id '{row[0]}'")
        seen.add(row[0])
        if not row[3].strip():
            report.error(f"vo_script.csv line {line}: '{row[0]}' has no Arabic text")


def check_ui_strings(report):
    path = DATA / "i18n" / "ui.csv"
    try:
        with open(path, encoding="utf-8", newline="") as handle:
            rows = list(csv.reader(handle))
    except FileNotFoundError:
        report.error("i18n/ui.csv: file is missing")
        return
    if not rows or rows[0] != ["keys"] + UI_LANGUAGES:
        report.error(f"i18n/ui.csv: header must be keys,{','.join(UI_LANGUAGES)}")
        return
    seen = set()
    for line, row in enumerate(rows[1:], start=2):
        if not any(cell.strip() for cell in row):
            continue
        if len(row) != len(rows[0]):
            report.error(f"i18n/ui.csv line {line}: expected {len(rows[0])} columns, found {len(row)}")
            continue
        key = row[0]
        if key in seen:
            report.error(f"i18n/ui.csv line {line}: duplicate key '{key}'")
        seen.add(key)
        for language, text in zip(UI_LANGUAGES, row[1:]):
            if not text.strip():
                report.error(f"i18n/ui.csv line {line}: '{key}' has no {language} text")


def main():
    parser = argparse.ArgumentParser(description="Validate ijaza data files.")
    parser.add_argument("--release", action="store_true",
                        help="fail if any legal record is still unverified")
    args = parser.parse_args()

    report = Report()
    check_simple_json(report)
    unverified = check_record_files(report) + check_exam_config(report)
    check_ui_strings(report)
    check_rules(report)
    check_vo_script(report)

    if unverified:
        message = f"{len(unverified)} legal record(s) not verified against the official text"
        if args.release:
            report.error(message + ":")
            report.errors.extend(f"    {label}" for label in unverified)
        else:
            report.warn(message + " (allowed in test builds, blocks a release build)")

    for warning in report.warnings:
        print(f"WARNING: {warning}")
    for error in report.errors:
        print(f"ERROR: {error}")
    if report.errors:
        print("validate_data: FAILED")
        return 1
    print("validate_data: OK")
    return 0


if __name__ == "__main__":
    sys.exit(main())
