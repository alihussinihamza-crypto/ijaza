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

RECORD_FILES = ["violations", "law", "signs", "lessons", "questions", "missions", "challenges", "what_if"]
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


def _both_languages(report, label, field):
    for language in UI_LANGUAGES:
        if not str((field or {}).get(language, "")).strip():
            report.error(f"{label}: no {language} text")


def check_progress_files(report):
    """ملفات المرحلة 6: الاقتصاد، الاختبار العملي، مسار الإجازة، التحديات، «ماذا تفعل لو؟».
    كلها أرقام ونصوص من تصميم اللعبة: يُفحص اتساقها مع بقية البيانات، لا مصدرها."""
    def records(name):
        return (load_json(DATA / f"{name}.json", report) or {}).get("records", [])

    vehicles = {record.get("id") for record in records("vehicles")}
    units = {record.get("id") for record in records("lessons")}
    maps = {path.stem for path in (DATA / "maps").glob("*.json")}

    economy = load_json(DATA / "economy.json", report) or {}
    priced = economy.get("vehicles", {})
    for vehicle_id in vehicles - set(priced):
        report.error(f"economy.json: vehicle '{vehicle_id}' has no price")
    for vehicle_id in set(priced) - vehicles:
        report.error(f"economy.json: price for unknown vehicle '{vehicle_id}'")
    default = (load_json(DATA / "vehicles.json", report) or {}).get("default_vehicle")
    if priced.get(default, {}).get("price_iqd") != 0:
        report.error("economy.json: the first car (default_vehicle) must be free")
    for service in economy.get("services", []):
        label = f"economy.json service '{service.get('id')}'"
        if not service.get("every_km", 0) > 0 or not service.get("price_iqd", 0) > 0:
            report.error(f"{label}: every_km and price_iqd must be positive")
        _both_languages(report, label + " title", service.get("title"))
        _both_languages(report, label + " why", service.get("why"))

    exam = load_json(DATA / "exam.json", report) or {}
    if not 0 < exam.get("pass_percent", 0) <= 100:
        report.error("exam.json: pass_percent must be between 1 and 100")
    for stage in exam.get("stages", []):
        label = f"exam.json stage '{stage.get('id')}'"
        if stage.get("map") not in maps:
            report.error(f"{label}: unknown map '{stage.get('map')}'")
        task_ids = {task.get("id") for task in stage.get("tasks", [])}
        for task in stage.get("tasks", []):
            _both_languages(report, f"{label} task '{task.get('id')}'", task.get("text"))
        for item in stage.get("items", []):
            item_label = f"{label} item '{item.get('id')}'"
            _both_languages(report, item_label, item.get("title"))
            if item.get("kind") not in ("check", "task", "count", "violations", "move_off", "at_move", "measure"):
                report.error(f"{item_label}: unknown kind '{item.get('kind')}'")
            needed = {"check": "after", "task": "task", "measure": "after"}.get(item.get("kind"))
            if needed and item.get(needed) not in task_ids:
                report.error(f"{item_label}: '{needed}' names a task that is not in the stage")
            # رقم بند قد يكون اسم حدّ من limits المرحلة (تعليمات الاختبار بمصدرها).
            for field in ("min", "max", "within_s"):
                value = item.get(field)
                if isinstance(value, str) and value not in stage.get("limits", {}):
                    report.error(f"{item_label}: '{field}' names a limit that is not in the stage")
        if stage.get("limits") and not stage["limits"].get("source"):
            report.error(f"{label}: limits need their source")

    path = load_json(DATA / "licence_path.json", report) or {}
    placed = [unit for stage in path.get("stages", []) for unit in stage.get("units", [])]
    for unit_id in placed:
        if unit_id not in units:
            report.error(f"licence_path.json: unknown unit '{unit_id}'")
    if sorted(placed) != sorted(units):
        report.error("licence_path.json: every Academy unit must sit in exactly one stage")
    for stage in path.get("stages", []):
        _both_languages(report, f"licence_path.json stage '{stage.get('id')}'", stage.get("title"))
        if stage.get("map") and stage.get("map") not in maps:
            report.error(f"licence_path.json stage '{stage.get('id')}': unknown map '{stage.get('map')}'")

    for challenge in records("challenges"):
        label = f"challenges.json:{challenge.get('id')}"
        if challenge.get("map") not in maps:
            report.error(f"{label}: unknown map '{challenge.get('map')}'")
        if not isinstance(challenge.get("reward_iqd"), int) or challenge["reward_iqd"] <= 0:
            report.error(f"{label}: reward_iqd must be a positive whole number")
        _both_languages(report, label + " title", challenge.get("title"))
        for step in challenge.get("steps", []):
            _both_languages(report, f"{label} step '{step.get('id')}'", step.get("text"))

    for situation in records("what_if"):
        label = f"what_if.json:{situation.get('id')}"
        options = situation.get("options", [])
        if len(options) != 3:
            report.error(f"{label}: must offer three actions")
        if not isinstance(situation.get("answer"), int) or not 0 <= situation["answer"] < max(len(options), 1):
            report.error(f"{label}: 'answer' must be the number of one of its options")
        for field in ("title", "situation", "explanation"):
            _both_languages(report, f"{label} {field}", situation.get(field))
        for option in options:
            _both_languages(report, label + " option", option)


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
    check_progress_files(report)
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
