class_name DriverRecord
extends RefCounted
## سجل السائق: الرصيد، المخالفات، الحوادث، وقت القيادة، ونقاط السائق المثالي.
## منطق خالص يُحفظ ملف JSON على الجهاز فقط. لا يغادر الهاتف.

const MAX_ENTRIES := 200
## الإصدار 1 كتبته نسخة 0.3.0، وفيها كانت السيارة الزاحفة تُحتسب هروباً. سجلّاته لا تُحمَّل.
const VERSION := 2
const SOURCE_OFFICER := "officer"
const SOURCE_CAMERA := "camera"
const SOURCE_ACCIDENT := "accident"

## مسار الحفظ. الاختبارات تغيّره حتى لا تمسّ سجل اللاعب.
static var save_path := "user://driver_record.json"

var balance_iqd := 0
## كل مخالفة: rule, violation, fine_iqd, tier, source, map, date.
var entries: Array = []
var accidents := 0
var drive_seconds := 0.0
var distance_m := 0.0
var clean_points := 0
var stops := 0
var impounds := 0
var fled := 0
var suspended := false
var suspensions := 0
## المخالفات الجسيمة منذ آخر استعادة للإجازة.
var serious_since_lift := 0
var note_counts: Dictionary = {}
## عدد كل ما حُرِّر من وصولات: منه رقم الوصل.
var receipts := 0
## حالة الكراج والمكافآت (السيارات المملوكة، عدّادات الصيانة، ما دُفع). يقرؤها ويكتبها Economy وحده.
var garage: Dictionary = {}

var _serious_tier := ""
var _suspend_after := 3


func _init(enforcement: Dictionary = {}) -> void:
	balance_iqd = int(enforcement.get("starting_balance_iqd", 0))
	_serious_tier = str(enforcement.get("serious_tier", ""))
	_suspend_after = int(enforcement.get("suspend_after_serious", 3))


## يسجّل مخالفة ويخصم غرامتها. rule من rules.json و violation من violations.json أو law.json.
func add_violation(rule: Dictionary, violation: Dictionary, source: String, map: String, date: String) -> Dictionary:
	var fine := int(violation.get("fine_iqd", 0)) if violation.get("fine_iqd") != null else 0
	receipts += 1
	var entry := {
		"serial": receipts,
		"time": Time.get_time_string_from_system().left(5),
		"rule": str(rule.get("id", "")),
		"violation": str(violation.get("id", "")),
		"fine_iqd": fine,
		"tier": str(violation.get("tier", "")) if violation.get("tier") != null else "",
		"source": source,
		"map": map,
		"date": date,
	}
	entries.append(entry)
	if entries.size() > MAX_ENTRIES:
		entries.pop_front()
	balance_iqd -= fine
	if is_serious(entry) or rule.get("gravest", false):
		serious_since_lift += 1
		if serious_since_lift >= _suspend_after and not suspended:
			suspended = true
			suspensions += 1
	return entry


func is_serious(entry: Dictionary) -> bool:
	return not _serious_tier.is_empty() and entry.get("tier", "") == _serious_tier


func add_note(note_id: String) -> void:
	note_counts[note_id] = int(note_counts.get(note_id, 0)) + 1


## قيادة نظيفة تُسقط مخالفة جسيمة واحدة من العدّ نحو سحب الإجازة.
func forgive_one() -> void:
	serious_since_lift = maxi(serious_since_lift - 1, 0)


## استعادة الإجازة بعد إكمال التمرين المطلوب.
func lift_suspension() -> void:
	suspended = false
	serious_since_lift = 0


func total_fines_iqd() -> int:
	var total := 0
	for entry: Dictionary in entries:
		total += int(entry.get("fine_iqd", 0))
	return total


## أكثر الأخطاء تكراراً: [{id, count, kind}] حيث kind هو rule أو note.
func weak_points(limit: int = 3) -> Array:
	var counts := {}
	for entry: Dictionary in entries:
		counts[entry.rule] = int(counts.get(entry.rule, 0)) + 1
	var result: Array = []
	for id: String in counts:
		result.append({"id": id, "count": counts[id], "kind": "rule"})
	for id: String in note_counts:
		result.append({"id": id, "count": int(note_counts[id]), "kind": "note"})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.count > b.count if a.count != b.count else str(a.id) < str(b.id))
	return result.slice(0, limit)


## وحدات الأكاديمية التي يحتاجها السائق، من أخطائه المتكررة: [{unit, count}] الأكثر تكراراً أولاً.
## rules_doc: مستند القواعد (كل قاعدة وكل ملاحظة تحمل رقم وحدتها). الوحدة تُقترح إن بلغ مجموع أخطائها min_repeats.
func suggested_units(rules_doc: Dictionary, min_repeats: int = 2, limit: int = 3) -> Array:
	var unit_of := {}
	for rule: Dictionary in rules_doc.get("records", []):
		unit_of[str(rule.get("id", ""))] = int(rule.get("unit", 0))
	for note: Dictionary in rules_doc.get("notes", []):
		unit_of[str(note.get("id", ""))] = int(note.get("unit", 0))
	var counts := {}
	for entry: Dictionary in entries:
		var unit := int(unit_of.get(str(entry.get("rule", "")), 0))
		if unit > 0:
			counts[unit] = int(counts.get(unit, 0)) + 1
	for id: String in note_counts:
		var unit := int(unit_of.get(id, 0))
		if unit > 0:
			counts[unit] = int(counts.get(unit, 0)) + int(note_counts[id])
	var result: Array = []
	for unit: int in counts:
		if int(counts[unit]) >= min_repeats:
			result.append({"unit": unit, "count": int(counts[unit])})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.count > b.count if a.count != b.count else a.unit < b.unit)
	return result.slice(0, limit)


func to_dict() -> Dictionary:
	return {
		"version": VERSION,
		"balance_iqd": balance_iqd, "entries": entries, "accidents": accidents,
		"drive_seconds": drive_seconds, "distance_m": distance_m, "clean_points": clean_points,
		"stops": stops, "impounds": impounds, "fled": fled, "suspended": suspended,
		"suspensions": suspensions, "serious_since_lift": serious_since_lift, "note_counts": note_counts,
		"receipts": receipts, "garage": garage,
	}


func load_dict(data: Dictionary) -> void:
	balance_iqd = int(data.get("balance_iqd", balance_iqd))
	entries = (data.get("entries", []) as Array).duplicate(true)
	for entry: Dictionary in entries:
		entry["fine_iqd"] = int(entry.get("fine_iqd", 0))
		entry["serial"] = int(entry.get("serial", 0))
	receipts = int(data.get("receipts", entries.size()))
	accidents = int(data.get("accidents", 0))
	drive_seconds = float(data.get("drive_seconds", 0.0))
	distance_m = float(data.get("distance_m", 0.0))
	clean_points = int(data.get("clean_points", 0))
	stops = int(data.get("stops", 0))
	impounds = int(data.get("impounds", 0))
	fled = int(data.get("fled", 0))
	suspended = bool(data.get("suspended", false))
	suspensions = int(data.get("suspensions", 0))
	serious_since_lift = int(data.get("serious_since_lift", 0))
	note_counts = {}
	for id: String in data.get("note_counts", {}):
		note_counts[id] = int(data.note_counts[id])
	# سجل من نسخة قبل الاقتصاد لا يحمل الحقل: يبدأ الكراج فارغاً والرصيد كما هو.
	var saved_garage: Variant = data.get("garage", {})
	garage = (saved_garage as Dictionary).duplicate(true) if saved_garage is Dictionary else {}


func save() -> void:
	var file := FileAccess.open(save_path, FileAccess.WRITE)
	if file == null:
		push_warning("DriverRecord: could not write %s" % save_path)
		return
	file.store_string(JSON.stringify(to_dict()))


## يحمّل سجل اللاعب المحفوظ، أو يبدأ سجلاً جديداً بالرصيد الابتدائي.
static func load_saved(enforcement: Dictionary) -> DriverRecord:
	var record := DriverRecord.new(enforcement)
	if FileAccess.file_exists(save_path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(save_path))
		if parsed is Dictionary and int(parsed.get("version", 0)) == VERSION:
			record.load_dict(parsed)
	return record
