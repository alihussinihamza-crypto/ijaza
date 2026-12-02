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


# --- بنود تعليمات الاختبار: الحركة الأولى، الحزام لحظتها، القياس بين حدّين، والرسوب الفوري ---------

const RULES := {
	"id": "r1",
	"limits": {"move_off_within_s": 30, "stop_min": 3, "stop_max": 30, "back_max": 0.75},
	"tasks": [
		{"id": "go", "all": [{"key": "distance_m", "gain": 3}], "time_limit_s": 60},
		{"id": "ramp", "all": [{"key": "hill_attempts", "gain": 1}], "time_limit_s": 100},
		{"id": "end", "all": [{"key": "stopped", "is": true}], "hold_s": 1},
	],
	"items": [
		{"id": "belt", "kind": "at_move", "key": "seatbelt", "is": true, "fail": true, "weight": 5},
		{"id": "move_off", "kind": "move_off", "key": "moved", "within_s": "move_off_within_s", "fail": true, "weight": 5},
		{"id": "stop", "kind": "measure", "after": "ramp", "key": "hill_stop_s", "min": "stop_min", "max": "stop_max", "fail": true, "weight": 6},
		{"id": "back", "kind": "measure", "after": "ramp", "key": "hill_rollback_m", "max": "back_max", "fail": true, "weight": 6},
		{"id": "lane", "kind": "count", "key": "lines_touched", "fail": true, "weight": 10, "penalty": 10},
		{"id": "signal", "kind": "count", "key": "corridor_turns_unsignalled", "weight": 5, "penalty": 5},
	],
}


func _rule_facts(extra: Dictionary = {}) -> Dictionary:
	var facts := {"distance_m": 0.0, "moved": false, "seatbelt": true, "stopped": true, "hill_attempts": 0, "hill_stop_s": 0.0,
		"hill_rollback_m": 0.0, "lines_touched": 0, "corridor_turns_unsignalled": 0}
	facts.merge(extra, true)
	return facts


## يجلس seconds ثانية عند البداية (يفحص ويتردد)، ثم يتحرك.
func _sit_then_move(exam: ExamSession, seconds: float, belt: bool = true) -> void:
	for i in int(round(seconds * 10.0)) + 1:
		exam.step(0.1, _rule_facts({"seatbelt": belt}))
		if exam.done:
			return
	exam.step(0.1, _rule_facts({"seatbelt": belt, "moved": true, "stopped": false, "distance_m": 0.5}))
	exam.step(0.1, _rule_facts({"seatbelt": belt, "moved": true, "stopped": false, "distance_m": 4.0}))


func test_a_learner_who_takes_twenty_five_seconds_over_the_checks_then_moves_off_passes_that_item() -> void:
	var exam := ExamSession.new(RULES)
	_sit_then_move(exam, 25.0)
	assert_false(exam.done)
	assert_eq(str(exam.current().id), "ramp")
	assert_almost_eq(exam.moved_at, 25.1, 0.15, "measured from the first step, when the first task appears")
	var row := _row(exam, "move_off")
	assert_true(bool(row.passed))
	assert_almost_eq(float(row.value), 25.1, 0.15)
	assert_eq(float(row.earned), 5.0)
	assert_true(bool(_row(exam, "belt").passed))


func test_thirty_five_seconds_at_the_start_fails_the_test_at_thirty() -> void:
	var exam := ExamSession.new(RULES)
	_sit_then_move(exam, 35.0)
	assert_true(exam.done)
	assert_eq(exam.failed_at_once, "move_off")
	assert_almost_eq(exam.clock, 30.1, 0.15, "the examiner ends it as the thirty seconds run out")
	assert_false(bool(_row(exam, "move_off").passed))
	assert_null(_row(exam, "move_off").value, "it never moved")


func test_moving_off_without_the_belt_fails_at_the_first_movement_and_fastening_it_before_does_not() -> void:
	var exam := ExamSession.new(RULES)
	_sit_then_move(exam, 2.0, false)
	assert_true(exam.done)
	assert_eq(exam.failed_at_once, "belt")
	# الحزام يُربط ثم يُفك بعد الحركة: الحزام كان مربوطاً لحظة الحركة.
	var later := ExamSession.new(RULES)
	_sit_then_move(later, 2.0)
	later.step(0.1, _rule_facts({"seatbelt": false, "moved": true, "distance_m": 4.0}))
	assert_false(later.done)
	assert_true(bool(_row(later, "belt").passed))


func _on_ramp(exam: ExamSession, stop_s: float, back_m: float) -> void:
	_sit_then_move(exam, 1.0)
	exam.step(0.1, _rule_facts({"moved": true, "distance_m": 20.0, "hill_stop_s": stop_s, "hill_rollback_m": back_m}))
	exam.step(0.1, _rule_facts({"moved": true, "distance_m": 24.0, "hill_attempts": 1, "hill_stop_s": stop_s, "hill_rollback_m": back_m}))


func test_a_ramp_stop_of_three_to_thirty_seconds_and_a_small_roll_back_pass_with_their_values() -> void:
	var exam := ExamSession.new(RULES)
	_on_ramp(exam, 4.2, 0.31)
	assert_false(exam.done)
	assert_eq(str(exam.current().id), "end")
	assert_true(bool(_row(exam, "stop").passed))
	assert_almost_eq(float(_row(exam, "stop").value), 4.2, 0.001)
	assert_almost_eq(float(_row(exam, "back").value), 0.31, 0.001)
	assert_eq(float(_row(exam, "back").earned), 6.0)


func test_a_ramp_stop_under_three_seconds_fails_when_the_car_moves_off() -> void:
	var exam := ExamSession.new(RULES)
	_on_ramp(exam, 2.4, 0.1)
	assert_true(exam.done)
	assert_eq(exam.failed_at_once, "stop")
	assert_false(bool(_row(exam, "stop").passed))
	assert_almost_eq(float(_row(exam, "stop").value), 2.4, 0.001, "the sheet says how long it was")


func test_going_over_a_maximum_fails_at_once_without_waiting_for_the_task() -> void:
	var exam := ExamSession.new(RULES)
	_sit_then_move(exam, 1.0)
	exam.step(0.1, _rule_facts({"moved": true, "distance_m": 20.0, "hill_stop_s": 3.5, "hill_rollback_m": 0.5}))
	assert_false(exam.done)
	exam.step(0.1, _rule_facts({"moved": true, "distance_m": 20.0, "hill_stop_s": 3.5, "hill_rollback_m": 0.8}))
	assert_true(exam.done, "rolled back past 75 cm: the examiner stops it there")
	assert_eq(exam.failed_at_once, "back")
	assert_almost_eq(float(_row(exam, "back").value), 0.8, 0.001)
	var long := ExamSession.new(RULES)
	_sit_then_move(long, 1.0)
	long.step(0.1, _rule_facts({"moved": true, "distance_m": 20.0, "hill_stop_s": 30.2}))
	assert_eq(long.failed_at_once, "stop", "standing on the ramp for more than thirty seconds")


func test_one_touch_of_the_yellow_line_fails_and_a_turn_without_a_signal_only_costs_marks() -> void:
	var exam := ExamSession.new(RULES)
	_sit_then_move(exam, 1.0)
	exam.step(0.1, _rule_facts({"moved": true, "distance_m": 6.0, "corridor_turns_unsignalled": 1}))
	assert_false(exam.done)
	assert_eq(float(_row(exam, "signal").earned), 0.0)
	assert_false(bool(_row(exam, "signal").passed))
	exam.step(0.1, _rule_facts({"moved": true, "distance_m": 6.0, "corridor_turns_unsignalled": 1, "lines_touched": 1}))
	assert_true(exam.done)
	assert_eq(exam.failed_at_once, "lane")
	var sheet := ExamSession.overall([exam.result()], 70.0, [RULES])
	assert_false(sheet.passed)


func test_a_ramp_task_never_done_leaves_its_measures_unmeasured_and_fails() -> void:
	var exam := ExamSession.new(RULES)
	_sit_then_move(exam, 1.0)
	for i in 1010:
		exam.step(0.1, _rule_facts({"moved": true, "distance_m": 30.0, "stopped": false}))
	assert_true(exam.done, "the ramp was never stopped on")
	assert_eq(exam.failed_at_once, "stop")
	assert_null(_row(exam, "stop").value)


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
				"move_off":
					assert_has(DrivingSession.MISSION_FACTS, item.key)
					assert_gt(ExamSession.new(stage).limit(item, "within_s"), 0.0, "%s has its time" % item.id)
				"at_move":
					assert_has(DrivingSession.MISSION_FACTS, item.key)
				"measure":
					assert_has(DrivingSession.MISSION_FACTS, item.key)
					assert_true(task_ids.has(item.after), "%s is read after a task that exists" % item.id)
					assert_true(item.has("min") or item.has("max"))
				_:
					fail_test("unknown item kind %s" % item.kind)
			for field: String in ["min", "max", "within_s"]:
				if item.get(field) is String:
					assert_true(stage.get("limits", {}).has(item[field]), "%s.%s names a limit of the stage" % [item.id, field])
			if item.has("format"):
				assert_ne(tr(str(item.format)), str(item.format), "%s has its sentence in ui.csv" % item.id)
		assert_gt(weight, 0.0)


func test_the_yard_stage_enforces_the_supplied_test_instructions() -> void:
	var yard := ExamSession.stage_config("yard")
	var limits: Dictionary = yard.limits
	assert_eq(str(limits.source.ar), "تعليمات الاختبار العملي كما زوّدها صاحب المشروع")
	assert_false(bool(limits.verified), "not yet checked against an official publication")
	assert_eq(float(limits.move_off_within_s), 30.0)
	assert_eq(float(limits.ramp_stop_min_s), 3.0)
	assert_eq(float(limits.ramp_stop_max_s), 30.0)
	assert_eq(float(limits.ramp_rollback_max_m), 0.75)
	var items := {}
	for item: Dictionary in yard.items:
		items[item.id] = item
	for id: String in ["belt", "move_off", "ramp_stop", "rollback", "stall", "lane"]:
		assert_true(bool(items[id].get("fail", false)), "%s fails the test, as the instructions say" % id)
	assert_false(bool(items.turn_signal.get("fail", false)), "a turn without a signal is a fault, not a failure")
	assert_eq(str(items.lane.key), "lines_touched")
	assert_eq(str(items.turn_signal.key), "corridor_turns_unsignalled")


func test_the_street_stage_is_driven_where_the_law_is_enforced() -> void:
	# المخالفات تُكتب على الورقة من محرك القواعد: مرحلة الشارع يجب أن تكون خريطة طرق.
	assert_true(ContentDB.get_doc(str(ExamSession.stage_config("street").map)).has("grid"))
	assert_false(ContentDB.get_doc(str(ExamSession.stage_config("yard").map)).has("grid"))
