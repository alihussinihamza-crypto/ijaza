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


static func load_saved() -> AcademyProgress:
	var progress := AcademyProgress.new()
	var parsed: Variant = ContentDB.load_json(save_path) if FileAccess.file_exists(save_path) else null
	if parsed is Dictionary and int(parsed.get("version", 0)) == VERSION:
		progress.lessons = parsed.get("lessons", {})
		progress.quizzes = parsed.get("quizzes", {})
		progress.missions = parsed.get("missions", {})
		progress.exams = parsed.get("exams", [])
	return progress


func save() -> void:
	var file := FileAccess.open(save_path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"version": VERSION, "lessons": lessons, "quizzes": quizzes, "missions": missions, "exams": exams}))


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


func mark_mission(mission_id: String) -> void:
	missions[mission_id] = true
	save()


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


## الوحدة الأولى مفتوحة دائماً، وكل وحدة تفتحها التي قبلها حين تتم.
func unit_unlocked(unit: Dictionary, units: Array) -> bool:
	var position := units.find(unit)
	return position <= 0 or unit_complete(units[position - 1])


func record_exam(score: int, total: int, passed: bool) -> void:
	exams.append({"score": score, "total": total, "passed": passed, "date": Time.get_date_string_from_system()})
	save()
