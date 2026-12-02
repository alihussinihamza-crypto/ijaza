class_name LicencePath
extends RefCounted
## مسار الإجازة: خمس مراحل (ساحة التدريب، الحي السكني، مركز المدينة، الطريق السريع، الاختبار النهائي)،
## كل مرحلة مجموعة من وحدات الأكاديمية. منطق خالص فوق AcademyProgress: ما المفتوح، ما المنجز، وما الخطوة التالية.
## توزيع الوحدات على المراحل وقاعدة النجوم في data/licence_path.json (من تصميم اللعبة).

const NEXT_LESSON := "lesson"
const NEXT_QUIZ := "quiz"
const NEXT_MISSION := "mission"
const NEXT_THEORY := "theory"
const NEXT_PRACTICAL := "practical"
const NEXT_CERTIFICATE := "certificate"
const NEXT_DONE := "done"
const MAX_STARS := 3


static func stages() -> Array:
	return ContentDB.get_doc("licence_path").get("stages", [])


## وحدات المرحلة (سجلاتها من lessons.json) بترتيبها في المسار.
static func stage_units(stage: Dictionary) -> Array:
	var units: Array = []
	for unit_id: String in stage.get("units", []):
		var unit := ContentDB.find_record("lessons", unit_id)
		if not unit.is_empty():
			units.append(unit)
	return units


## كل الوحدات بترتيب المسار: به تُفتح وحدة بعد أخرى.
static func ordered_units() -> Array:
	var units: Array = []
	for stage: Dictionary in stages():
		units.append_array(stage_units(stage))
	return units


static func stage_of(unit_id: String) -> Dictionary:
	for stage: Dictionary in stages():
		if (stage.get("units", []) as Array).has(unit_id):
			return stage
	return {}


static func units_done(stage: Dictionary, progress: AcademyProgress) -> int:
	var count := 0
	for unit: Dictionary in stage_units(stage):
		count += 1 if progress.unit_complete(unit) else 0
	return count


## المرحلة تمّت: وحداتها كلها، ومعها الاختباران في المرحلة الأخيرة.
static func stage_complete(stage: Dictionary, progress: AcademyProgress) -> bool:
	if units_done(stage, progress) < stage_units(stage).size():
		return false
	return not bool(stage.get("exams", false)) or (progress.theory_passed() and progress.practical_passed())


## المرحلة مفتوحة: الأولى دائماً، وكل مرحلة حين تتم وحدات ما قبلها (أو كان اللاعب بدأ إحدى وحداتها من قبل).
static func stage_unlocked(stage: Dictionary, progress: AcademyProgress) -> bool:
	var order := ordered_units()
	for unit: Dictionary in stage_units(stage):
		if progress.unit_unlocked(unit, order):
			return true
	return stage_units(stage).is_empty()


## [ما ناله اللاعب من نجوم مهمات المرحلة، أقصى ما يمكن].
static func stage_stars(stage: Dictionary, progress: AcademyProgress) -> Array:
	var earned := 0
	var units := stage_units(stage)
	for unit: Dictionary in units:
		earned += progress.stars(str(unit.get("mission", "")))
	return [earned, units.size() * MAX_STARS]


## نجوم مهمة أُنجزت، من نتيجتها: {violations, notes, cones, restarts}. واحدة على الأقل.
static func stars_for(result: Dictionary, rule: Dictionary = ContentDB.get_doc("licence_path").get("stars", {})) -> int:
	if _within(result, rule.get("three", {})):
		return 3
	if _within(result, rule.get("two", {})):
		return 2
	return 1


static func _within(result: Dictionary, limits: Dictionary) -> bool:
	if limits.is_empty():
		return false
	for key: String in limits:
		if float(result.get(key, 0.0)) > float(limits[key]):
			return false
	return true


## الخطوة التالية في المسار: {kind, unit, lesson} بحسب النوع.
static func next_step(progress: AcademyProgress) -> Dictionary:
	for unit: Dictionary in ordered_units():
		if progress.unit_complete(unit):
			continue
		for lesson: Dictionary in unit.get("lessons", []):
			if not progress.lesson_read(str(lesson.id)):
				return {"kind": NEXT_LESSON, "unit": unit, "lesson": lesson}
		if not progress.quiz_passed(str(unit.id)):
			return {"kind": NEXT_QUIZ, "unit": unit}
		return {"kind": NEXT_MISSION, "unit": unit}
	if not progress.theory_passed():
		return {"kind": NEXT_THEORY}
	if not progress.practical_passed():
		return {"kind": NEXT_PRACTICAL}
	if progress.certificate.is_empty():
		return {"kind": NEXT_CERTIFICATE}
	return {"kind": NEXT_DONE}


## الشهادة تُفتح باجتياز الاختبارين، النظري والعملي.
static func certificate_unlocked(progress: AcademyProgress) -> bool:
	return progress.theory_passed() and progress.practical_passed()
