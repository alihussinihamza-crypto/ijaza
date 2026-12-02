class_name AcademyProgress
extends RefCounted
## تقدّم اللاعب في الأكاديمية: ما قرأه من دروس، أحسن نتيجة في أسئلة كل وحدة، المهمات المنجزة، والاختبارات التجريبية.
## ملف واحد للجهاز. الاختبارات تغيّر save_path حتى لا تمسّ تقدّم اللاعب.

const VERSION := 1

static var save_path := "user://academy.json"

var lessons: Dictionary = {}
var quizzes: Dictionary = {}
var missions: Dictionary = {}
var exams: Array = []
## أحسن عدد نجوم لكل مهمة أُنجزت (1 إلى 3).
var mission_stars: Dictionary = {}
## الاختبار العملي: attempt (نتائج مراحل المحاولة الجارية)، last (آخر ورقة تقييم كاملة)، history (النتائج السابقة).
var practical: Dictionary = {}
## شهادة إتمام التدريب: الاسم الذي كتبه اللاعب وتاريخ إصدارها. تبقى على الجهاز.
var certificate: Dictionary = {}
## الدورة النظرية الرسمية: read (دروس الفصول المقروءة، TheoryLessons)، mastered (معرّفات أسئلة الدليل التي أُجيبت صحيحة)،
## chapters (أحسن نتيجة في أسئلة التحقق لكل فصل)، exams.
var theory: Dictionary = {}


static func load_saved() -> AcademyProgress:
	var progress := AcademyProgress.new()
	var parsed: Variant = ContentDB.load_json(save_path) if FileAccess.file_exists(save_path) else null
	if parsed is Dictionary and int(parsed.get("version", 0)) == VERSION:
		progress.lessons = parsed.get("lessons", {})
		progress.quizzes = parsed.get("quizzes", {})
		progress.missions = parsed.get("missions", {})
		progress.exams = parsed.get("exams", [])
		# حقول المرحلة 6: ملف من نسخة أقدم لا يحملها، فيبدأ بها فارغة.
		progress.mission_stars = parsed.get("mission_stars", {})
		progress.practical = parsed.get("practical", {})
		progress.certificate = parsed.get("certificate", {})
		progress.theory = parsed.get("theory", {})
	return progress


func save() -> void:
	var file := FileAccess.open(save_path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"version": VERSION, "lessons": lessons, "quizzes": quizzes, "missions": missions, "exams": exams,
			"mission_stars": mission_stars, "practical": practical, "certificate": certificate, "theory": theory}))


func mark_lesson(lesson_id: String) -> void:
	lessons[lesson_id] = true
	save()


func lesson_read(lesson_id: String) -> bool:
	return bool(lessons.get(lesson_id, false))


## يسجّل نتيجة أسئلة وحدة ويحتفظ بالأحسن.
func record_quiz(unit_id: String, score: int, total: int) -> void:
	var best: Dictionary = quizzes.get(unit_id, {})
	if best.is_empty() or float(score) / maxf(total, 1) > float(best.score) / maxf(float(best.total), 1.0):
		quizzes[unit_id] = {"score": score, "total": total}
	save()


func quiz_passed(unit_id: String) -> bool:
	var best: Dictionary = quizzes.get(unit_id, {})
	if best.is_empty():
		return false
	var needed := float(ContentDB.get_doc("academy").get("quiz", {}).get("pass_percent", 75))
	return float(best.score) * 100.0 / maxf(float(best.total), 1.0) >= needed


## يسجّل إنجاز المهمة ويحتفظ بأحسن نجومها.
func mark_mission(mission_id: String, earned_stars: int = 1) -> void:
	missions[mission_id] = true
	mission_stars[mission_id] = maxi(stars(mission_id), earned_stars)
	save()


## نجوم المهمة: صفر إن لم تُنجز، وواحدة على الأقل إن أُنجزت (ولو قبل أن تُحسب النجوم).
func stars(mission_id: String) -> int:
	if not mission_done(mission_id):
		return 0
	return maxi(int(mission_stars.get(mission_id, 1)), 1)


func mission_done(mission_id: String) -> bool:
	return bool(missions.get(mission_id, false))


func lessons_read(unit: Dictionary) -> int:
	var count := 0
	for lesson: Dictionary in unit.get("lessons", []):
		count += 1 if lesson_read(str(lesson.id)) else 0
	return count


## الوحدة تمّت: دروسها مقروءة، أسئلتها ناجحة، ومهمتها منجزة.
func unit_complete(unit: Dictionary) -> bool:
	return lessons_read(unit) == (unit.get("lessons", []) as Array).size() \
		and quiz_passed(str(unit.id)) and mission_done(str(unit.get("mission", "")))


## الوحدة الأولى مفتوحة دائماً، وكل وحدة تفتحها التي قبلها حين تتم. units بترتيب الفتح (ترتيب مسار الإجازة).
## وحدة بدأها اللاعب من قبل تبقى مفتوحة: تغيير الترتيب بين نسخة وأخرى لا يقفل ما كان يعمل عليه.
func unit_unlocked(unit: Dictionary, units: Array) -> bool:
	var position := units.find(unit)
	return position <= 0 or unit_complete(units[position - 1]) or unit_started(unit)


func unit_started(unit: Dictionary) -> bool:
	return lessons_read(unit) > 0 or quizzes.has(str(unit.get("id", ""))) or mission_done(str(unit.get("mission", "")))


func record_exam(score: int, total: int, passed: bool) -> void:
	exams.append({"score": score, "total": total, "passed": passed, "date": Time.get_date_string_from_system()})
	save()


## درس من دروس الدورة النظرية قُرئ إلى آخر شريحة.
func mark_theory_lesson(lesson_id: String) -> void:
	var read: Dictionary = theory.get("read", {})
	read[lesson_id] = true
	theory["read"] = read
	save()


func theory_passed() -> bool:
	for entry: Dictionary in exams:
		if bool(entry.get("passed", false)):
			return true
	return false


# --- الاختبار العملي ----------------------------------------------------------

## نتائج مراحل المحاولة الجارية: معرّف المرحلة -> نتيجتها.
func practical_attempt() -> Dictionary:
	return practical.get("attempt", {})


## المرحلة التالية في المحاولة الجارية، أو نص فارغ إن اكتملت.
func next_practical_stage() -> String:
	for stage: Dictionary in ContentDB.get_doc("exam").get("stages", []):
		if not practical_attempt().has(stage.get("id", "")):
			return str(stage.get("id", ""))
	return ""


## يحفظ نتيجة مرحلة. إن كانت الأخيرة، أو رسب فيها فوراً، يُختم الاختبار وتُعاد ورقته الكاملة؛ وإلا يُعاد قاموس فارغ.
func record_practical_stage(result: Dictionary) -> Dictionary:
	var attempt: Dictionary = practical_attempt().duplicate()
	attempt[str(result.get("stage", ""))] = result
	practical["attempt"] = attempt
	var sheet := {}
	if not str(result.get("failed", "")).is_empty() or next_practical_stage().is_empty():
		sheet = _close_practical()
	save()
	return sheet


func _close_practical() -> Dictionary:
	var config := ContentDB.get_doc("exam")
	var stages: Array = []
	for stage: Dictionary in config.get("stages", []):
		if practical_attempt().has(stage.get("id", "")):
			stages.append(practical_attempt()[stage.id])
	var total := ExamSession.overall(stages, float(config.get("pass_percent", 70)))
	var sheet := {"date": Time.get_date_string_from_system(), "stages": stages, "percent": total.percent,
		"passed": total.passed, "failed": total.failed}
	practical["last"] = sheet
	var history: Array = practical.get("history", [])
	history.append({"date": sheet.date, "percent": sheet.percent, "passed": sheet.passed})
	practical["history"] = history
	practical["attempt"] = {}
	return sheet


## يترك المحاولة الجارية ليبدأ الاختبار من مرحلته الأولى.
func abandon_practical() -> void:
	practical["attempt"] = {}
	save()


func practical_last() -> Dictionary:
	return practical.get("last", {})


func practical_passed() -> bool:
	for entry: Dictionary in practical.get("history", []):
		if bool(entry.get("passed", false)):
			return true
	return false


## أحسن نسبة في اختبار عملي ناجح، أو صفر.
func practical_best() -> float:
	var best := 0.0
	for entry: Dictionary in practical.get("history", []):
		if bool(entry.get("passed", false)):
			best = maxf(best, float(entry.get("percent", 0.0)))
	return best
