extends GutTest
## الاختبار العملي التدريبي: منطق الورقة (ExamSession)، حفظ المحاولة (AcademyProgress)، وسلامة data/exam.json.

const SAVE := "user://test_exam_academy.json"

const STAGE := {
	"id": "s1",
	"tasks": [
		{"id": "go", "all": [{"key": "distance_m", "gain": 5}], "time_limit_s": 10},
		{"id": "park", "all": [{"key": "parked_bay", "is": "a"}], "time_limit_s": 20},
		{"id": "stop", "all": [{"key": "stopped", "is": true}], "hold_s": 1},
	],
	"items": [
		{"id": "belt", "kind": "check", "after": "go", "key": "seatbelt", "is": true, "weight": 10},
		{"id": "park", "kind": "task", "task": "park", "weight": 20},
		{"id": "stop", "kind": "task", "task": "stop", "weight": 10},
		{"id": "cones", "kind": "count", "key": "cones_knocked", "weight": 10, "penalty": 4},
		{"id": "rules", "kind": "violations", "weight": 20, "penalty": 10},
		{"id": "crash", "kind": "count", "key": "accidents", "weight": 0, "penalty": 0, "fail_at": 1},
	],
}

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


func _facts(extra: Dictionary = {}) -> Dictionary:
	var facts := {"distance_m": 0.0, "parked_bay": "", "stopped": false, "seatbelt": false, "cones_knocked": 0, "accidents": 0}
	facts.merge(extra, true)
	return facts


func _row(exam: ExamSession, id: String) -> Dictionary:
	for line: Dictionary in exam.rows():
		if line.id == id:
			return line
	return {}


## يُتمّ المرحلة كلها بلا خطأ.
func _clean_run(exam: ExamSession) -> void:
	exam.step(0.1, _facts({"seatbelt": true}))
	exam.step(0.1, _facts({"seatbelt": true, "distance_m": 6.0}))
	exam.step(0.1, _facts({"seatbelt": true, "distance_m": 9.0, "parked_bay": "a"}))
	for i in 12:
		exam.step(0.1, _facts({"seatbelt": true, "distance_m": 9.0, "stopped": true}))


func test_the_examiner_gives_one_task_at_a_time_and_a_clean_run_earns_everything() -> void:
	var exam := ExamSession.new(STAGE)
	watch_signals(exam)
	assert_eq(str(exam.current().id), "go")
	_clean_run(exam)
	assert_true(exam.done)
	assert_signal_emit_count(exam, "task_changed", 2)
	assert_signal_emit_count(exam, "finished", 1)
	var result := exam.result()
	assert_eq(result.earned, 70.0)
	assert_eq(result.weight, 70.0)
	assert_eq(str(result.failed), "")


func test_a_check_is_read_when_its_task_ends_not_later() -> void:
	var exam := ExamSession.new(STAGE)
	exam.step(0.1, _facts())
	exam.step(0.1, _facts({"distance_m": 6.0}))
	assert_eq(str(exam.current().id), "park", "moved off without the belt")
	exam.step(0.1, _facts({"distance_m": 7.0, "seatbelt": true}))
	assert_eq(float(_row(exam, "belt").earned), 0.0, "fastening it afterwards does not earn the mark")


func test_a_task_that_runs_out_of_time_is_marked_and_the_examiner_moves_on() -> void:
	var exam := ExamSession.new(STAGE)
	exam.step(0.1, _facts())
	exam.step(0.1, _facts({"distance_m": 6.0}))
	assert_almost_eq(exam.time_left(), 20.0, 0.01)
	for i in 205:
		exam.step(0.1, _facts({"distance_m": 6.0}))
	assert_eq(str(exam.current().id), "stop", "twenty seconds are over")
	assert_false(exam.done, "running out of time on one task does not end the exam")
	assert_eq(exam.task_results.park, ExamSession.TASK_TIMEOUT)
	assert_eq(float(_row(exam, "park").earned), 0.0)
	assert_eq(exam.time_left(), -1.0, "the last task has no clock")


func test_a_hold_condition_must_last() -> void:
	var exam := ExamSession.new(STAGE)
	exam.step(0.1, _facts())
	exam.step(0.1, _facts({"distance_m": 6.0}))
	exam.step(0.1, _facts({"distance_m": 6.0, "parked_bay": "a"}))
	for i in 5:
		exam.step(0.1, _facts({"distance_m": 6.0, "stopped": true}))
	exam.step(0.1, _facts({"distance_m": 6.5}))
	for i in 8:
		exam.step(0.1, _facts({"distance_m": 6.5, "stopped": true}))
	assert_false(exam.done, "it rolled in between: the second starts again")
	for i in 4:
		exam.step(0.1, _facts({"distance_m": 6.5, "stopped": true}))
	assert_true(exam.done)


func test_each_cone_costs_marks_down_to_nothing_and_no_further() -> void:
	var exam := ExamSession.new(STAGE)
	exam.step(0.1, _facts({"cones_knocked": 2}))
	exam.step(0.1, _facts({"cones_knocked": 3}))
	assert_eq(int(_row(exam, "cones").count), 1, "cones already down when the stage began are not his")
	assert_eq(float(_row(exam, "cones").earned), 6.0)
	exam.step(0.1, _facts({"cones_knocked": 9}))
	assert_eq(float(_row(exam, "cones").earned), 0.0)


func test_a_violation_goes_on_the_sheet_and_a_grave_one_ends_the_exam_at_once() -> void:
	var exam := ExamSession.new(STAGE)
	exam.step(0.1, _facts())
	exam.record_violation("no_signal", false)
	assert_false(exam.done)
	assert_eq(float(_row(exam, "rules").earned), 10.0)
	exam.record_violation("red_light", true)
	assert_true(exam.done)
	assert_eq(exam.failed_at_once, ExamSession.FAIL_VIOLATION)
	assert_eq(exam.result().violations.size(), 2)
	exam.record_violation("speeding", false)
	assert_eq(exam.violations.size(), 2, "nothing is written after the exam has ended")


func test_a_crash_ends_the_exam_at_once() -> void:
	var exam := ExamSession.new(STAGE)
	exam.step(0.1, _facts())
	exam.step(0.1, _facts({"accidents": 1}))
	assert_true(exam.done)
	assert_eq(exam.failed_at_once, "crash")


func test_overall_needs_the_pass_mark_and_no_instant_failure() -> void:
	var stages := [STAGE, {"id": "s2", "items": [{"id": "x", "kind": "task", "task": "t", "weight": 30}]}]
	var good := {"stage": "s1", "earned": 60.0, "weight": 70.0, "failed": ""}
	var second := {"stage": "s2", "earned": 20.0, "weight": 30.0, "failed": ""}
	var total := ExamSession.overall([good, second], 70.0, stages)
	assert_almost_eq(float(total.percent), 80.0, 0.01)
	assert_true(total.passed)
	assert_false(ExamSession.overall([good, second], 85.0, stages).passed)
	var grave := {"stage": "s2", "earned": 30.0, "weight": 30.0, "failed": "violation"}
	assert_false(ExamSession.overall([good, grave], 70.0, stages).passed, "full marks do not outweigh a grave violation")
	var cut_short := ExamSession.overall([{"stage": "s1", "earned": 70.0, "weight": 70.0, "failed": "crash"}], 70.0, stages)
	assert_almost_eq(float(cut_short.percent), 70.0, 0.01, "the stage that was never driven counts as zero of its weight")
	assert_false(cut_short.passed)


func test_standing_still_commits_no_fault_and_still_does_not_pass() -> void:
	# لاعب لا يفعل شيئاً في مرحلة الشارع: لا مخالفة ولا اصطدام، فبنود «عدم الخطأ» كلها له. لا ينجح بذلك.
	var street := ExamSession.new(ExamSession.stage_config("street"))
	var idle := {}
	for key: String in DrivingSession.MISSION_FACTS:
		idle[key] = 0
	idle["stopped"] = true
	idle["handbrake"] = false
	idle["seatbelt"] = false
	for i in 60 * 20:
		street.step(1.0, idle)
	assert_true(street.done, "every task ran out of time")
	var result := street.result()
	assert_eq(int(result.missed), street.tasks().size())
	assert_gt(float(result.earned), 0.0, "the no-fault items are his")
	var yard_weight := 0.0
	for item: Dictionary in ExamSession.stage_config("yard").items:
		yard_weight += float(item.weight)
	var perfect_yard := {"stage": "yard", "earned": yard_weight, "weight": yard_weight, "failed": "", "missed": 0}
	var total := ExamSession.overall([perfect_yard, result], float(ContentDB.get_doc("exam").pass_percent))
	assert_false(total.passed)
	assert_eq(str(total.failed), ExamSession.FAIL_TASKS)


func test_one_missed_task_can_still_pass_and_two_cannot() -> void:
	var stages := [STAGE]
	var one := {"stage": "s1", "earned": 60.0, "weight": 70.0, "failed": "", "missed": 1}
	assert_true(ExamSession.overall([one], 70.0, stages, 1).passed)
	var two := {"stage": "s1", "earned": 60.0, "weight": 70.0, "failed": "", "missed": 2}
	var total := ExamSession.overall([two], 70.0, stages, 1)
	assert_false(total.passed)
	assert_eq(str(total.failed), ExamSession.FAIL_TASKS)
	# رسوب فوري يبقى هو السبب المكتوب.
	var grave := {"stage": "s1", "earned": 10.0, "weight": 70.0, "failed": "violation", "missed": 3}
	assert_eq(str(ExamSession.overall([grave], 70.0, stages, 1).failed), ExamSession.FAIL_VIOLATION)


func test_a_stage_counts_the_tasks_left_undone() -> void:
	var exam := ExamSession.new(STAGE)
	assert_eq(exam.missed_tasks(), 3)
	_clean_run(exam)
	assert_eq(exam.missed_tasks(), 0)
	assert_eq(int(exam.result().missed), 0)


# --- حفظ المحاولة -------------------------------------------------------------

func _stage_result(stage_id: String, share: float, failed: String = "") -> Dictionary:
	var weight := 0.0
	for item: Dictionary in ExamSession.stage_config(stage_id).items:
		weight += float(item.weight)
	return {"stage": stage_id, "rows": [], "earned": weight * share, "weight": weight, "violations": [], "failed": failed}


func test_the_exam_remembers_a_finished_stage_and_closes_after_the_last() -> void:
	var progress := AcademyProgress.load_saved()
	assert_eq(progress.next_practical_stage(), "yard")
	assert_true(progress.record_practical_stage(_stage_result("yard", 0.9)).is_empty(), "one stage left: no sheet yet")
	progress = AcademyProgress.load_saved()
	assert_eq(progress.next_practical_stage(), "street", "the attempt survives leaving the game")
	assert_false(progress.practical_passed())
	var sheet := progress.record_practical_stage(_stage_result("street", 0.8))
	assert_true(sheet.passed)
	assert_eq(sheet.stages.size(), 2)
	progress = AcademyProgress.load_saved()
	assert_true(progress.practical_passed())
	assert_gt(progress.practical_best(), 80.0)
	assert_eq(progress.next_practical_stage(), "yard", "a new exam starts from the first stage")
	assert_eq(progress.practical_last().stages.size(), 2, "the last sheet is kept to be read again")


func test_an_instant_failure_closes_the_exam_without_the_remaining_stage() -> void:
	var progress := AcademyProgress.load_saved()
	var sheet := progress.record_practical_stage(_stage_result("yard", 1.0, "cones"))
	assert_false(sheet.is_empty())
	assert_false(sheet.passed)
	assert_eq(str(sheet.failed), "cones")
	assert_false(AcademyProgress.load_saved().practical_passed())


func test_a_weak_exam_is_recorded_as_not_passed_and_a_later_pass_counts() -> void:
	var progress := AcademyProgress.load_saved()
	progress.record_practical_stage(_stage_result("yard", 0.5))
	assert_false(progress.record_practical_stage(_stage_result("street", 0.5)).passed)
	assert_false(progress.practical_passed())
	progress.record_practical_stage(_stage_result("yard", 1.0))
	progress.abandon_practical()
	assert_eq(progress.next_practical_stage(), "yard", "starting over forgets the stage already driven")
	progress.record_practical_stage(_stage_result("yard", 1.0))
	assert_true(progress.record_practical_stage(_stage_result("street", 1.0)).passed)
	assert_true(AcademyProgress.load_saved().practical_passed())
	assert_eq(AcademyProgress.load_saved().practical.history.size(), 2)


func test_progress_saved_before_phase_six_still_loads() -> void:
	var file := FileAccess.open(SAVE, FileAccess.WRITE)
	file.store_string(JSON.stringify({"version": AcademyProgress.VERSION, "lessons": {"l1": true}, "quizzes": {}, "missions": {"m_unit_1": true}, "exams": []}))
	file.close()
	var progress := AcademyProgress.load_saved()
	assert_true(progress.lesson_read("l1"))
	assert_eq(progress.stars("m_unit_1"), 1, "a mission finished before stars existed has one")
	assert_eq(progress.stars("m_unit_2"), 0)
	assert_false(progress.practical_passed())
	assert_false(progress.theory_passed())


# --- ملف الاختبار -------------------------------------------------------------

func test_the_exam_file_is_consistent() -> void:
	var config := ContentDB.get_doc("exam")
	assert_between(float(config.pass_percent), 1.0, 100.0)
	assert_eq((config.stages as Array).size(), 2, "the yard, then the street")
	for stage: Dictionary in config.stages:
		assert_false(ContentDB.get_doc(str(stage.map)).is_empty(), "%s has its map" % stage.id)
		for field: String in ["title", "brief"]:
			assert_ne(str(stage[field].ar), "")
			assert_ne(str(stage[field].en), "")
		var task_ids := {}
		for task: Dictionary in stage.tasks:
			task_ids[task.id] = true
			assert_ne(str(task.text.ar), "", str(task.id))
			assert_ne(str(task.text.en), "", str(task.id))
			assert_gt((task.all as Array).size(), 0)
			for condition: Dictionary in task.all:
				assert_has(DrivingSession.MISSION_FACTS, condition.key, "%s.%s" % [stage.id, task.id])
		var weight := 0.0
		var seen := {}
		for item: Dictionary in stage.items:
			assert_false(seen.has(item.id), "duplicate item %s" % item.id)
			seen[item.id] = true
			assert_ne(str(item.title.ar), "")
			assert_ne(str(item.title.en), "")
			weight += float(item.weight)
			match str(item.kind):
				"check":
					assert_true(task_ids.has(item.after), "%s is read after a task that exists" % item.id)
					assert_has(DrivingSession.MISSION_FACTS, item.key)
				"task":
					assert_true(task_ids.has(item.task), "%s marks a task that exists" % item.id)
				"count":
					assert_has(DrivingSession.MISSION_FACTS, item.key)
				"violations":
					assert_gt(float(item.penalty), 0.0)
				_:
					fail_test("unknown item kind %s" % item.kind)
		assert_gt(weight, 0.0)


func test_the_street_stage_is_driven_where_the_law_is_enforced() -> void:
	# المخالفات تُكتب على الورقة من محرك القواعد: مرحلة الشارع يجب أن تكون خريطة طرق.
	assert_true(ContentDB.get_doc(str(ExamSession.stage_config("street").map)).has("grid"))
	assert_false(ContentDB.get_doc(str(ExamSession.stage_config("yard").map)).has("grid"))
