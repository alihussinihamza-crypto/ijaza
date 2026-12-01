extends GutTest
## الأكاديمية: المحتوى مكتمل ومتّسق، والمنطق (المهمات، الأسئلة، التقدّم) يعمل.

const SAVE := "user://test_academy.json"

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


func _units() -> Array:
	return ContentDB.get_records("lessons")


# --- المحتوى -----------------------------------------------------------------

func test_all_fourteen_units_have_lessons_a_mission_and_enough_questions() -> void:
	var units := _units()
	assert_eq(units.size(), 14, "the curriculum of the brief")
	var needed := int(ContentDB.get_doc("academy").quiz.questions)
	for unit: Dictionary in units:
		assert_gt((unit.lessons as Array).size(), 1, str(unit.id))
		for lesson: Dictionary in unit.lessons:
			assert_gt((lesson.cards as Array).size(), 1, str(lesson.id))
			for card: Dictionary in lesson.cards:
				assert_ne(str(card.text.ar), "")
				assert_ne(str(card.text.en), "")
				if card.has("image"):
					assert_true(ResourceLoader.exists("res://assets/" + str(card.image)), "%s shows %s" % [lesson.id, card.image])
		assert_false(ContentDB.find_record("missions", str(unit.mission)).is_empty(), "%s has its mission" % unit.id)
		var bank := ContentDB.get_records("questions").filter(func(q: Dictionary) -> bool: return int(q.unit) == int(unit.number))
		assert_gte(bank.size(), needed, "unit %d has enough questions for a quiz" % unit.number)


func test_every_question_is_well_formed() -> void:
	var seen := {}
	for question: Dictionary in ContentDB.get_records("questions"):
		assert_false(seen.has(question.id), "duplicate id %s" % question.id)
		seen[question.id] = true
		assert_ne(str(question.explanation.ar), "", "%s explains its answer" % question.id)
		if question.type == "mcq":
			assert_between(int(question.answer), 0, (question.options as Array).size() - 1, str(question.id))
			assert_gte((question.options as Array).size(), 3)
		else:
			assert_eq(question.type, "tf")
			assert_true(question.answer is bool)
		if question.has("image"):
			assert_true(ResourceLoader.exists("res://assets/" + str(question.image)), str(question.id))


func test_every_sign_has_its_drawing_and_is_marked_unverified() -> void:
	var signs := ContentDB.get_records("signs")
	assert_gt(signs.size(), 30)
	var categories: Array = (ContentDB.get_doc("signs").categories as Array).map(func(c: Dictionary) -> String: return c.id)
	for sign: Dictionary in signs:
		assert_true(ResourceLoader.exists("res://assets/" + str(sign.image)), str(sign.id))
		assert_has(categories, sign.category)
		assert_false(bool(sign.verified), "%s waits for the official sign manual" % sign.id)
	var files := DirAccess.get_files_at("res://assets/signs")
	for file in files:
		if file.ends_with(".svg"):
			assert_false(ContentDB.find_record("signs", file.get_basename()).is_empty(), "%s is described in signs.json" % file)


func test_lessons_and_questions_state_no_fines() -> void:
	# لا مبلغ ولا رقم مادة في الدروس والأسئلة: هذه تأتي من السجلات القانونية وحدها.
	var text := JSON.stringify(ContentDB.get_doc("lessons")) + JSON.stringify(ContentDB.get_doc("questions"))
	for word in ["دينار", "غرامة", "المادة", "IQD", "dinar"]:
		assert_false(text.contains(word), "'%s' belongs in the legal records, not in lessons" % word)


func test_mission_steps_use_only_facts_the_session_reports() -> void:
	for mission: Dictionary in ContentDB.get_records("missions"):
		assert_has(["training_yard", "residential", "downtown", "highway"], mission.map)
		if mission.has("time"):
			assert_has(Atmosphere.time_ids(), mission.time, mission.id)
		if mission.has("weather"):
			assert_has(Atmosphere.weather_ids(), mission.weather, mission.id)
		for step: Dictionary in mission.steps:
			assert_ne(str(step.text.ar), "")
			for condition: Dictionary in step.all:
				assert_has(DrivingSession.MISSION_FACTS, condition.key, "%s.%s" % [mission.id, step.id])
			for key: String in step.get("reset_on", []):
				assert_has(DrivingSession.MISSION_FACTS, key)


# --- المهمة ------------------------------------------------------------------

func test_restarting_the_drive_takes_the_mission_back_to_its_first_step() -> void:
	var runner := MissionRunner.new({"steps": [
		{"id": "go", "all": [{"key": "distance_m", "gain": 10.0}]},
		{"id": "far", "all": [{"key": "distance_m", "gain": 100.0}]},
	]})
	runner.step(0.1, {"distance_m": 0.0})
	runner.step(0.1, {"distance_m": 12.0})
	assert_eq(runner.index, 1)
	runner.step(0.1, {"distance_m": 80.0})
	# «إعادة من البداية»: عدّاد المسافة يعود إلى الصفر.
	runner.restart()
	assert_eq(runner.index, 0)
	runner.step(0.1, {"distance_m": 0.0})
	runner.step(0.1, {"distance_m": 11.0})
	assert_eq(runner.index, 1, "ten metres from the new start, not from the old odometer")
	runner.step(0.1, {"distance_m": 90.0})
	assert_eq(runner.index, 1, "the second step measures from where it began")


func test_a_mission_advances_step_by_step_and_completes() -> void:
	var runner := MissionRunner.new({"steps": [
		{"id": "belt", "all": [{"key": "seatbelt", "is": true}]},
		{"id": "go", "all": [{"key": "distance_m", "gain": 10.0}, {"key": "selector", "is": "D"}]},
		{"id": "stop", "all": [{"key": "stopped", "is": true}], "hold_s": 0.5},
	]})
	var events: Array = []
	runner.step_changed.connect(func(index: int) -> void: events.append(index))
	runner.completed.connect(func() -> void: events.append("done"))
	var facts := {"seatbelt": false, "distance_m": 100.0, "selector": "P", "stopped": true}
	runner.step(0.1, facts)
	assert_eq(runner.index, 0)
	facts.seatbelt = true
	runner.step(0.1, facts)
	assert_eq(runner.index, 1, "belt on")
	facts.selector = "D"
	facts.distance_m = 105.0
	runner.step(0.1, facts)
	assert_eq(runner.index, 1, "five metres is not ten: distance counts from when the step began")
	facts.distance_m = 111.0
	facts.stopped = false
	runner.step(0.1, facts)
	assert_eq(runner.index, 2)
	facts.stopped = true
	runner.step(0.3, facts)
	assert_false(runner.done, "must hold still for half a second")
	runner.step(0.3, facts)
	assert_true(runner.done)
	assert_eq(events, [1, 2, "done"])


func test_a_mistake_restarts_the_step_not_the_mission() -> void:
	var runner := MissionRunner.new({"steps": [
		{"id": "a", "all": [{"key": "distance_m", "gain": 5.0}]},
		{"id": "clean", "all": [{"key": "distance_m", "gain": 100.0}], "reset_on": ["violations"]},
	]})
	var restarts: Array = []
	runner.step_restarted.connect(func(index: int) -> void: restarts.append(index))
	var facts := {"distance_m": 0.0, "violations": 0}
	runner.step(0.1, facts)
	facts.distance_m = 6.0
	runner.step(0.1, facts)
	assert_eq(runner.index, 1)
	facts.distance_m = 90.0
	facts.violations = 1
	runner.step(0.1, facts)
	assert_eq(restarts, [1])
	facts.distance_m = 150.0
	runner.step(0.1, facts)
	assert_false(runner.done, "the hundred metres count again from the mistake")
	facts.distance_m = 191.0
	runner.step(0.1, facts)
	assert_true(runner.done)


# --- الأسئلة -----------------------------------------------------------------

func test_a_unit_quiz_draws_from_its_own_unit_and_scores_answers() -> void:
	var unit: Dictionary = _units()[0]
	var quiz := QuizSession.for_unit(unit, 7)
	assert_eq(quiz.total(), int(ContentDB.get_doc("academy").quiz.questions))
	var right := 0
	while not quiz.finished():
		var question := quiz.current()
		assert_eq(int(question.unit), 1)
		# يجيب صحيحاً عن الأسئلة الزوجية فقط.
		var correct: Variant = question.answer
		var wrong: Variant = (not bool(correct)) if question.type == "tf" else (int(correct) + 1) % (question.options as Array).size()
		var give: Variant = correct if quiz.index % 2 == 0 else wrong
		assert_eq(quiz.answer(give), quiz.index % 2 == 0)
		assert_false(quiz.answer(correct), "one answer per question")
		right += 1 if quiz.index % 2 == 0 else 0
		quiz.next()
	assert_eq(quiz.score(), right)


func test_the_signs_unit_asks_about_signs_and_the_mock_exam_mixes_units() -> void:
	var quiz := QuizSession.for_unit(_units()[2], 11)
	var about_signs := quiz.questions.filter(func(q: Dictionary) -> bool: return q.has("text_key"))
	assert_eq(about_signs.size(), int(ContentDB.get_doc("academy").sign_questions_per_quiz))
	for question: Dictionary in about_signs:
		var names: Array = (question.options as Array).map(func(option: Dictionary) -> String: return option.ar)
		var sign := ContentDB.find_record("signs", str(question.id).trim_prefix("sign_"))
		assert_eq(names[int(question.answer)], sign.name.ar, "the right answer is the sign's own name")
		assert_eq(names.size(), 3)
	var exam := QuizSession.mock_exam(5)
	assert_eq(exam.total(), int(ContentDB.get_doc("academy").mock_exam.questions))
	var units := {}
	for question: Dictionary in exam.questions:
		units[int(question.unit)] = true
	assert_gt(units.size(), 3, "questions from several units")


# --- التقدّم -----------------------------------------------------------------

func test_a_unit_opens_the_next_only_when_it_is_complete_and_progress_is_saved() -> void:
	var units := _units()
	var progress := AcademyProgress.load_saved()
	assert_true(progress.unit_unlocked(units[0], units))
	assert_false(progress.unit_unlocked(units[1], units))
	for lesson: Dictionary in units[0].lessons:
		progress.mark_lesson(str(lesson.id))
	progress.record_quiz("unit_1", 4, 8)
	assert_false(progress.quiz_passed("unit_1"), "half is not a pass")
	progress.record_quiz("unit_1", 7, 8)
	progress.record_quiz("unit_1", 3, 8)
	assert_true(progress.quiz_passed("unit_1"), "the best result is kept")
	assert_false(progress.unit_complete(units[0]), "the mission is still to do")
	progress.mark_mission(str(units[0].mission))
	assert_true(progress.unit_complete(units[0]))
	var again := AcademyProgress.load_saved()
	assert_true(again.unit_unlocked(units[1], units), "saved and read back")
	assert_false(again.unit_unlocked(units[2], units))
