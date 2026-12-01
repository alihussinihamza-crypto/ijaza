extends GutTest
## مسار الإجازة: المراحل الخمس، ترتيب فتح الوحدات، النجوم، والخطوة التالية. منطق خالص فوق تقدّم اللاعب.

const SAVE := "user://test_licence_path.json"

var _saved_path := ""


func before_all() -> void:
	_saved_path = AcademyProgress.save_path
	AcademyProgress.save_path = SAVE


func before_each() -> void:
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))


func after_all() -> void:
	before_each()
	AcademyProgress.save_path = _saved_path


func _unit(number: int) -> Dictionary:
	return ContentDB.find_record("lessons", "unit_%d" % number)


func _stage(id: String) -> Dictionary:
	for stage: Dictionary in LicencePath.stages():
		if stage.id == id:
			return stage
	return {}


## يُتمّ الوحدة: دروسها، أسئلتها، ومهمتها بهذه النجوم.
func _finish(progress: AcademyProgress, number: int, stars: int = 3) -> void:
	var unit := _unit(number)
	for lesson: Dictionary in unit.lessons:
		progress.mark_lesson(str(lesson.id))
	progress.record_quiz(str(unit.id), 8, 8)
	progress.mark_mission(str(unit.mission), stars)


func _pass_exams(progress: AcademyProgress) -> void:
	progress.record_exam(20, 20, true)
	for stage: Dictionary in ContentDB.get_doc("exam").stages:
		var weight := 0.0
		for item: Dictionary in stage.items:
			weight += float(item.weight)
		progress.record_practical_stage({"stage": stage.id, "rows": [], "earned": weight, "weight": weight, "violations": [], "failed": ""})


func test_the_path_has_the_five_stages_of_the_brief_and_every_unit_once() -> void:
	var stages := LicencePath.stages()
	assert_eq(stages.map(func(stage: Dictionary) -> String: return str(stage.id)), ["yard", "residential", "downtown", "highway", "final"])
	var seen := {}
	for stage: Dictionary in stages:
		assert_ne(str(stage.title.ar), "")
		assert_ne(str(stage.title.en), "")
		assert_ne(str(stage.summary.ar), "")
		if not str(stage.map).is_empty():
			assert_false(ContentDB.get_doc(str(stage.map)).is_empty(), "%s has its map" % stage.id)
		for unit_id: String in stage.units:
			assert_false(ContentDB.find_record("lessons", unit_id).is_empty(), unit_id)
			assert_false(seen.has(unit_id), "%s is in one stage only" % unit_id)
			seen[unit_id] = true
	assert_eq(seen.size(), ContentDB.get_records("lessons").size(), "all fourteen units are on the path")
	assert_true(bool(_stage("final").exams), "the last stage holds the two exams")
	assert_eq(LicencePath.ordered_units().size(), 14)
	assert_eq(str(LicencePath.ordered_units()[0].id), "unit_1")
	assert_eq(str(LicencePath.stage_of("unit_9").id), "highway")


func test_units_open_one_after_another_in_path_order() -> void:
	var progress := AcademyProgress.load_saved()
	var order := LicencePath.ordered_units()
	assert_true(progress.unit_unlocked(_unit(1), order))
	assert_false(progress.unit_unlocked(_unit(2), order))
	assert_false(progress.unit_unlocked(_unit(3), order), "the street waits for the whole yard stage")
	_finish(progress, 1)
	_finish(progress, 2)
	assert_true(progress.unit_unlocked(_unit(7), order), "parking comes next in the yard, before the street units")
	assert_false(progress.unit_unlocked(_unit(3), order))
	_finish(progress, 7)
	_finish(progress, 13)
	assert_true(progress.unit_unlocked(_unit(3), order))
	assert_false(progress.unit_unlocked(_unit(4), order))


func test_a_unit_the_player_had_already_begun_stays_open() -> void:
	# لاعب من نسخة أقدم وصل الوحدة 3 بالترتيب القديم: لا تُقفل عليه بترتيب المسار الجديد.
	var progress := AcademyProgress.load_saved()
	_finish(progress, 1)
	_finish(progress, 2)
	progress.mark_lesson(str(_unit(3).lessons[0].id))
	assert_true(progress.unit_unlocked(_unit(3), LicencePath.ordered_units()))
	assert_true(LicencePath.stage_unlocked(_stage("residential"), progress))
	assert_false(progress.unit_unlocked(_unit(4), LicencePath.ordered_units()))


func test_a_stage_opens_when_the_one_before_is_done_and_counts_its_stars() -> void:
	var progress := AcademyProgress.load_saved()
	var yard := _stage("yard")
	var street := _stage("residential")
	assert_true(LicencePath.stage_unlocked(yard, progress))
	assert_false(LicencePath.stage_unlocked(street, progress))
	assert_eq(LicencePath.stage_stars(yard, progress), [0, 12])
	_finish(progress, 1, 3)
	_finish(progress, 2, 2)
	_finish(progress, 7, 1)
	assert_eq(LicencePath.units_done(yard, progress), 3)
	assert_false(LicencePath.stage_complete(yard, progress))
	assert_false(LicencePath.stage_unlocked(street, progress))
	_finish(progress, 13, 3)
	assert_true(LicencePath.stage_complete(yard, progress))
	assert_true(LicencePath.stage_unlocked(street, progress))
	assert_eq(LicencePath.stage_stars(yard, progress), [9, 12])
	# إعادة المهمة بنجوم أقل لا تُنقص ما ناله.
	progress.mark_mission(str(_unit(1).mission), 1)
	assert_eq(progress.stars(str(_unit(1).mission)), 3)
	progress.mark_mission(str(_unit(7).mission), 3)
	assert_eq(LicencePath.stage_stars(yard, AcademyProgress.load_saved()), [11, 12], "stars are saved")


func test_the_final_stage_needs_its_unit_and_both_exams() -> void:
	var progress := AcademyProgress.load_saved()
	for number in range(1, 15):
		_finish(progress, number)
	var final := _stage("final")
	assert_false(LicencePath.stage_complete(final, progress), "the exams are still to be passed")
	assert_false(LicencePath.certificate_unlocked(progress))
	progress.record_exam(20, 20, true)
	assert_false(LicencePath.stage_complete(final, progress))
	_pass_exams(progress)
	assert_true(LicencePath.stage_complete(final, progress))
	assert_true(LicencePath.certificate_unlocked(progress))


func test_stars_follow_the_rule_in_the_data_file() -> void:
	var rule := {"three": {"violations": 0, "notes": 0, "cones": 0, "restarts": 0}, "two": {"violations": 0, "notes": 2, "cones": 1, "restarts": 2}}
	assert_eq(LicencePath.stars_for({"violations": 0, "notes": 0, "cones": 0, "restarts": 0}, rule), 3)
	assert_eq(LicencePath.stars_for({"violations": 0, "notes": 1, "cones": 0, "restarts": 0}, rule), 2)
	assert_eq(LicencePath.stars_for({"violations": 0, "notes": 2, "cones": 1, "restarts": 2}, rule), 2)
	assert_eq(LicencePath.stars_for({"violations": 0, "notes": 3, "cones": 0, "restarts": 0}, rule), 1)
	assert_eq(LicencePath.stars_for({"violations": 1, "notes": 0, "cones": 0, "restarts": 0}, rule), 1, "a violation leaves one star")
	assert_eq(LicencePath.stars_for({}, rule), 3, "a yard mission has nothing to count against it")
	assert_eq(LicencePath.stars_for({"violations": 5}, {}), 1, "no rule: finishing is one star")
	# قاعدة الملف نفسه: محاولة نظيفة ثلاث نجوم، ومخالفة واحدة تُنزلها.
	assert_eq(LicencePath.stars_for({"violations": 0, "notes": 0, "cones": 0, "restarts": 0}), 3)
	assert_lt(LicencePath.stars_for({"violations": 1, "notes": 0, "cones": 0, "restarts": 0}), 3)


func test_the_next_step_walks_the_whole_path() -> void:
	var progress := AcademyProgress.load_saved()
	var step := LicencePath.next_step(progress)
	assert_eq(str(step.kind), LicencePath.NEXT_LESSON)
	assert_eq(str(step.lesson.id), str(_unit(1).lessons[0].id))
	for lesson: Dictionary in _unit(1).lessons:
		progress.mark_lesson(str(lesson.id))
	step = LicencePath.next_step(progress)
	assert_eq(str(step.kind), LicencePath.NEXT_QUIZ)
	progress.record_quiz("unit_1", 8, 8)
	step = LicencePath.next_step(progress)
	assert_eq(str(step.kind), LicencePath.NEXT_MISSION)
	assert_eq(str(step.unit.id), "unit_1")
	progress.mark_mission(str(_unit(1).mission), 2)
	step = LicencePath.next_step(progress)
	assert_eq(str(step.unit.id), "unit_2", "then the next unit of the path")
	_finish(progress, 2)
	assert_eq(str(LicencePath.next_step(progress).unit.id), "unit_7", "path order, not number order")
	for number in range(3, 15):
		_finish(progress, number)
	assert_eq(str(LicencePath.next_step(progress).kind), LicencePath.NEXT_THEORY)
	progress.record_exam(10, 20, false)
	assert_eq(str(LicencePath.next_step(progress).kind), LicencePath.NEXT_THEORY, "a failed exam is not a pass")
	progress.record_exam(18, 20, true)
	assert_eq(str(LicencePath.next_step(progress).kind), LicencePath.NEXT_PRACTICAL)
	_pass_exams(progress)
	assert_eq(str(LicencePath.next_step(progress).kind), LicencePath.NEXT_CERTIFICATE)
	progress.certificate = {"name": "x", "date": "2026-12-01"}
	assert_eq(str(LicencePath.next_step(progress).kind), LicencePath.NEXT_DONE)
