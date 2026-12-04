extends Node
## قاعدة المحتوى: تحمّل ملفات JSON من data/ وتقدّمها لبقية اللعبة.
## المحتوى مفصول عن الكود: تعديل غرامة أو إضافة سؤال لا يحتاج تغيير هذا الملف.

const DATA_DIR := "res://data/"

## اسم المستند -> اسم الملف تحت data/.
const FILES := {
	"app_info": "app_info.json",
	"credits": "credits.json",
	"perf_budget": "perf_budget.json",
	"exam_config": "exam_config.json",
	"violations": "violations.json",
	"law": "law.json",
	"signs": "signs.json",
	"lessons": "lessons.json",
	"questions": "questions.json",
	"missions": "missions.json",
	"vehicles": "vehicles.json",
	"physics": "physics.json",
	"dashboard_lights": "dashboard_lights.json",
	"training_yard": "maps/training_yard.json",
	"residential": "maps/residential.json",
	"downtown": "maps/downtown.json",
	"highway": "maps/highway.json",
	"najaf": "maps/najaf.json",
	"road_pieces": "road_pieces.json",
	"traffic_vehicles": "traffic_vehicles.json",
	"rules": "rules.json",
	"atmosphere": "atmosphere.json",
	"street_signs": "street_signs.json",
	"vehicle_models": "vehicle_models.json",
	"people_models": "people_models.json",
	"people_mix": "people_mix.json",
	"academy": "academy.json",
	"economy": "economy.json",
	"exam": "exam.json",
	"licence_path": "licence_path.json",
	"what_if": "what_if.json",
	"challenges": "challenges.json",
	"theory_guide": "theory_guide.json",
	"theory_lessons": "theory_lessons.json",
	"licence_steps": "licence_steps.json",
	"audio": "audio.json",
	"ads": "ads.json",
}

## الملفات التي تحمل سجلات قانونية وتخضع لقاعدة المصادر.
const LEGAL_DOCS: PackedStringArray = ["violations", "law"]

## الحقول الإلزامية في كل سجل قانوني.
const LEGAL_REQUIRED_FIELDS: PackedStringArray = [
	"id", "article", "source_url", "verified_date", "verified",
]

## جمل المدرّب ورجل المرور: تُسجَّل لاحقاً بأصوات حقيقية وتُستبدل ملفاتها دون تعديل الكود.
const VO_SCRIPT := "vo_script.csv"

var load_errors: PackedStringArray = []

var _docs: Dictionary = {}
var _vo: Dictionary = {}


func _ready() -> void:
	reload()


func reload() -> void:
	_docs.clear()
	load_errors.clear()
	for doc_name: String in FILES:
		var path: String = DATA_DIR + FILES[doc_name]
		var parsed: Variant = load_json(path)
		if parsed is Dictionary:
			_docs[doc_name] = parsed
		else:
			load_errors.append(path)
			push_error("ContentDB: failed to load %s" % path)
	_load_vo_script()


func _load_vo_script() -> void:
	_vo.clear()
	var file := FileAccess.open(DATA_DIR + VO_SCRIPT, FileAccess.READ)
	if file == null:
		load_errors.append(DATA_DIR + VO_SCRIPT)
		push_error("ContentDB: failed to load %s" % VO_SCRIPT)
		return
	var header := file.get_csv_line()
	while not file.eof_reached():
		var row := file.get_csv_line()
		if row.size() < header.size() or row[0].is_empty():
			continue
		var entry := {}
		for index in header.size():
			entry[header[index]] = row[index]
		_vo[row[0]] = entry


## نص جملة منطوقة بلغة الواجهة (مع الرجوع إلى العربية)، أو نص فارغ إن لم توجد.
func vo_line(line_id: String) -> String:
	var entry: Dictionary = _vo.get(line_id, {})
	var locale := TranslationServer.get_locale().substr(0, 2)
	var text := str(entry.get("text_" + locale, ""))
	return text if not text.is_empty() else str(entry.get("text_ar", ""))


func vo_ids() -> Array:
	return _vo.keys()


## يعيد المستند كاملاً، أو قاموساً فارغاً إن لم يُحمَّل.
func get_doc(doc_name: String) -> Dictionary:
	return _docs.get(doc_name, {})


## يعيد قائمة السجلات في المستند.
func get_records(doc_name: String) -> Array:
	var records: Variant = get_doc(doc_name).get("records", [])
	return records if records is Array else []


## يعيد السجل ذا المعرّف المطلوب، أو قاموساً فارغاً.
func find_record(doc_name: String, record_id: String) -> Dictionary:
	for record: Variant in get_records(doc_name):
		if record is Dictionary and record.get("id") == record_id:
			return record
	return {}


## يختار النص بلغة الواجهة من حقل بالشكل {"ar": ..., "en": ...}، مع الرجوع إلى العربية.
func localized(field: Variant) -> String:
	if field is String:
		return field
	if field is Dictionary:
		var locale := TranslationServer.get_locale().substr(0, 2)
		var value: Variant = field.get(locale, field.get("ar", ""))
		return str(value)
	return ""


## سجل قانوني مؤكد = verified صحيح، ومعه رابط مصدر وتاريخ تحقق. ما عداه يُعامَل كغير مؤكد.
static func is_verified(record: Dictionary) -> bool:
	return record.get("verified") == true \
		and not str(record.get("source_url", "")).strip_edges().is_empty() \
		and record.get("verified_date") != null \
		and not str(record.get("verified_date")).strip_edges().is_empty()


## عدد السجلات القانونية التي لم تُراجَع بعد على النص الرسمي.
func count_unverified_legal_records() -> int:
	var count := 0
	for doc_name in LEGAL_DOCS:
		for record: Variant in get_records(doc_name):
			if record is Dictionary and not is_verified(record):
				count += 1
	return count


static func load_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var text := FileAccess.get_file_as_string(path)
	var json := JSON.new()
	if json.parse(text) != OK:
		push_error("ContentDB: %s line %d: %s" % [path, json.get_error_line(), json.get_error_message()])
		return null
	return json.data
