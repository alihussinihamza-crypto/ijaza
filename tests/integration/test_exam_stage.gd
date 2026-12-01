extends GutTest
## الاختبار العملي في جلسة قيادة حقيقية: مرحلة الساحة تُقاد حتى نهايتها بما تناديه أزرار الواجهة،
## والفاحص صامت، ومرحلة الشارع تكتب المخالفات على الورقة وتنهي الاختبار عند الجسيمة.

const SESSION_SCENE := "res://scenes/world/driving_session.tscn"
const MENU_SCENE := "res://scenes/ui/boot_screen.tscn"
const RECORD := "user://test_exam_stage_record.json"
const PROGRESS := "user://test_exam_stage_academy.json"
const YardDriver := preload("res://tests/support/yard_driver.gd")

var _session: DrivingSession
var _saved: Dictionary = {}


func before_all() -> void:
	_saved = {"record": DriverRecord.save_path, "progress": AcademyProgress.save_path, "map": GameSettings.value("game/map")}
	DriverRecord.save_path = RECORD
	AcademyProgress.save_path = PROGRESS


func before_each() -> void:
	for path: String in [RECORD, PROGRESS]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	SaveSystem.set_setting("game/vehicle", "")
	SaveSystem.set_setting(DrivingSession.MISSION_SETTING, "")
	SaveSystem.set_setting(LicenceScreen.OPEN_PAGE_SETTING, "")
	Localization.apply_locale("ar", false)


func after_each() -> void:
	get_tree().paused = false


func after_all() -> void:
	before_each()
	SaveSystem.set_setting(ExamProctor.SETTING, "")
	DriverRecord.save_path = _saved.record
	AcademyProgress.save_path = _saved.progress
	SaveSystem.set_setting("game/map", _saved.map)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _start(stage_id: String) -> void:
	var stage := ExamSession.stage_config(stage_id)
	SaveSystem.set_setting("game/map", str(stage.map))
	SaveSystem.set_setting(ExamProctor.SETTING, stage_id)
	_session = load(SESSION_SCENE).instantiate()
	add_child_autofree(_session)
	_session.hud.set_process(false)
	await _frames(10)


func _task() -> String:
	return str(_session.proctor.exam.current().get("id", ""))


## يضع السيارة في الموقف واقفة ومؤمَّنة، كما يتركها من ركن فيه.
func _park_in(bay_id: String) -> void:
	var car := _session.car
	for bay: Dictionary in _session.yard.bays():
		if bay.id == bay_id:
			car.input.throttle = 0.0
			car.input.brake = 1.0
			car.place_at(TrainingYard.pose_at(bay.center, bay.heading_deg, 0.05))
			if not car.controls.handbrake:
				car.controls.toggle(&"handbrake")
	await _frames(50)


func test_an_exam_stage_is_asked_for_once_and_the_examiner_is_on_screen() -> void:
	await _start("yard")
	assert_not_null(_session.proctor)
	assert_eq(str(SaveSystem.get_setting(ExamProctor.SETTING, "")), "", "the request is consumed")
	assert_null(_session.mission)
	assert_false(_session.ledger.own_car, "the exam is driven in the school's car")
	var panel: ExamHud = _session.hud._exam
	assert_not_null(panel)
	assert_eq(panel._text.text, str(ExamSession.stage_config("yard").tasks[0].text.ar), "only the task is said")
	assert_false(_session.hud._checklist_panel.visible, "no list reminding the candidate of the checks")
	assert_false(_session.hud._yard_label.visible)


func test_free_driving_has_no_examiner() -> void:
	SaveSystem.set_setting("game/map", "training_yard")
	_session = load(SESSION_SCENE).instantiate()
	add_child_autofree(_session)
	await _frames(5)
	assert_null(_session.proctor)
	assert_null(_session.hud._exam)
	assert_false(_session.silent())


func test_the_yard_stage_can_be_driven_to_its_end_and_the_examiner_stays_silent() -> void:
	await _start("yard")
	var car := _session.car
	var controls := car.controls
	var said: Array = []
	_session.toast.connect(func(text: String) -> void: said.append(text))
	assert_eq(_task(), "prepare")
	# التهيّؤ كما يفعله اللاعب بالأزرار: الضبط، الحزام، المحرك، انتظار الأضواء، الإشارة، المرآة، فرامل اليد.
	_session.note_adjusted()
	controls.toggle(&"seatbelt")
	_session.toggle_engine()
	for i in 60 * 6:
		await get_tree().physics_frame
		if _session.checklist.is_done(PreDriveChecklist.Step.WARNING_LIGHTS):
			break
	assert_true(_session.checklist.is_done(PreDriveChecklist.Step.WARNING_LIGHTS), "the warning lights went out")
	controls.toggle_indicator(CarControls.Indicator.LEFT)
	_session.note_mirror_checked()
	car.input.brake = 1.0
	await _frames(2)
	assert_eq(car.drivetrain.request_selector(Drivetrain.Selector.DRIVE, car.forward_speed), "", "D is accepted with the brake pressed")
	controls.toggle(&"handbrake")
	assert_false(controls.handbrake)
	await _frames(3)
	car.input.brake = 0.0
	car.input.throttle = 0.4
	for i in 60 * 10:
		await get_tree().physics_frame
		if _task() != "prepare":
			break
	assert_eq(_task(), "hill", "three metres driven: the next instruction")
	assert_eq(said, [], "nothing was said about the checks")
	controls.toggle_indicator(CarControls.Indicator.LEFT)
	# المسار المحيطي بالمقود والدواسات: وقوف على المنحدر ثم انطلاق، ووقوف تام قبل خطّي التوقف، حتى تتم اللفّة.
	var yard := _session.yard as TrainingYard
	var driver: YardDriver = YardDriver.new(car, yard.layout.course)
	# على الرمبة: وقوف تام أربع ثوانٍ (تعليمات الاختبار: من 3 إلى 30).
	driver.stop_at(yard.course.hill_from + 3.5, 4.0)
	driver.stop_before_line("north_west")
	driver.stop_before_line("west")
	var frames := 0
	while _task() in ["hill", "lap"] and frames < 60 * 150:
		driver.step(1.0 / 60.0)
		await get_tree().physics_frame
		frames += 1
	assert_eq(_task(), "parallel", "the hill start and the lap are done")
	var measured := {}
	for line: Dictionary in _session.proctor.exam.rows():
		measured[line.id] = line
	gut.p("exam on the ramp: stopped %.1f s, rolled back %.2f m, moved off %.1f s after the start, %d line touches" % [
		float(measured.ramp_stop.value), float(measured.rollback.value), float(measured.move_off.value), int(measured.lane.count)])
	assert_between(float(measured.ramp_stop.value), 3.0, 30.0)
	assert_lt(float(measured.rollback.value), 0.75)
	assert_eq(int(measured.lane.count), 0, "a clean lap inside the lane")
	car.input.throttle = 0.0
	for bay_id: String in ["parallel", "reverse"]:
		assert_eq(_task(), bay_id)
		await _park_in(bay_id)
	assert_eq(_task(), "secure")
	assert_eq(car.drivetrain.request_selector(Drivetrain.Selector.PARK, car.forward_speed), "")
	await _frames(3)
	_session.toggle_engine()
	await _frames(5)
	var exam := _session.proctor.exam
	assert_true(exam.done, "the stage is over")
	assert_eq(said, [], "and the examiner said nothing all the way")
	var result := exam.result()
	assert_eq(str(result.failed), "")
	assert_eq(float(result.earned), float(result.weight), "a faultless stage earns every mark: %s" % str(result.rows))
	# النتيجة محفوظة، والاختبار لم يُختم: بقيت مرحلة الشارع.
	var progress := AcademyProgress.load_saved()
	assert_true(progress.practical_attempt().has("yard"))
	assert_eq(progress.next_practical_stage(), "street")
	assert_true(_session.proctor.sheet.is_empty(), "no sheet before the last stage")
	await get_tree().process_frame
	await get_tree().process_frame
	var panel: ExamHud = _session.hud._exam
	assert_true(panel._end.visible, "the end panel offers the next stage")
	assert_eq(panel._onward.text_key, "EXAM_CONTINUE")
	assert_eq(str(SaveSystem.get_setting(LicenceScreen.OPEN_PAGE_SETTING, "")), "exam", "the menu will open on the exam page")
	panel.request_next_stage()
	assert_eq(str(SaveSystem.get_setting(ExamProctor.SETTING, "")), "street")
	assert_eq(str(SaveSystem.get_setting("game/map")), str(ExamSession.stage_config("street").map))
	SaveSystem.set_setting(ExamProctor.SETTING, "")


## يجهّز السيارة بالأزرار ثم ينطلق: المحرك، D بالفرامل، تحرير فرامل اليد، الوقود.
func _move_off(belt: bool) -> void:
	var car := _session.car
	if belt:
		car.controls.toggle(&"seatbelt")
	_session.toggle_engine()
	car.input.brake = 1.0
	await _frames(2)
	car.drivetrain.request_selector(Drivetrain.Selector.DRIVE, car.forward_speed)
	car.controls.toggle(&"handbrake")
	car.input.brake = 0.0
	car.input.throttle = 0.4
	for i in 60 * 10:
		await get_tree().physics_frame
		if _task() != "prepare" or _session.proctor.exam.done:
			break
	car.input.throttle = 0.0


func _rows() -> Dictionary:
	var rows := {}
	for line: Dictionary in _session.proctor.exam.rows():
		rows[line.id] = line
	return rows


func test_moving_off_unprepared_loses_those_marks_and_a_cone_costs_too() -> void:
	await _start("yard")
	await _move_off(true)
	assert_eq(_task(), "hill")
	var rows := _rows()
	assert_true(bool(rows.belt.passed), "the belt was on when the car moved")
	assert_eq(float(rows.signal.earned), 0.0, "no signal")
	assert_eq(float(rows.mirror.earned), 0.0, "no mirror")
	assert_eq(float(rows.handbrake.earned), float(rows.handbrake.weight), "the handbrake was released")
	assert_eq(float(rows.cones.earned), float(rows.cones.weight))
	# «أعد من البداية» تبدأ المرحلة بورقة بيضاء.
	_session.restart()
	await _frames(3)
	assert_eq(_task(), "prepare")
	assert_true(_session.proctor.exam.checks.is_empty())
	assert_eq(_session.proctor.exam.moved_at, -1.0, "and the thirty seconds start again")


func test_moving_off_without_the_seat_belt_ends_the_exam_at_the_first_movement() -> void:
	await _start("yard")
	await _move_off(false)
	var exam := _session.proctor.exam
	assert_true(exam.done)
	assert_eq(exam.failed_at_once, "belt")
	assert_lt(_session.car.odometer_m, 1.0, "the examiner stopped it as the car began to move")
	await get_tree().process_frame
	await get_tree().process_frame
	var panel: ExamHud = _session.hud._exam
	assert_true(panel._end.visible)
	assert_string_contains(panel._end_text.text, str(ExamSession.stage_config("yard").items[0].title.ar), "the end panel says which item")
	assert_false(_session.proctor.sheet.passed)


## يجلس اللاعب عند البداية seconds ثانية يفحص ويتردد (حزام، محرك، ضبط، مرآة) ثم ينطلق.
func _sit_at_the_start(seconds: float) -> void:
	await _start("yard")
	var car := _session.car
	car.controls.toggle(&"seatbelt")
	_session.note_adjusted()
	_session.toggle_engine()
	_session.note_mirror_checked()
	car.input.brake = 1.0
	var frames := 0
	while frames < int(seconds * 60.0) and not _session.proctor.exam.done:
		await get_tree().physics_frame
		frames += 1
	if _session.proctor.exam.done:
		return
	car.drivetrain.request_selector(Drivetrain.Selector.DRIVE, car.forward_speed)
	car.controls.toggle(&"handbrake")
	car.input.brake = 0.0
	car.input.throttle = 0.4
	for i in 60 * 5:
		await get_tree().physics_frame
		if _task() != "prepare" or _session.proctor.exam.done:
			break
	car.input.throttle = 0.0


func test_a_learner_who_takes_twenty_five_seconds_over_the_checks_moves_off_in_time() -> void:
	await _sit_at_the_start(25.0)
	var exam := _session.proctor.exam
	assert_false(exam.done)
	assert_eq(_task(), "hill")
	var row: Dictionary = _rows().move_off
	gut.p("moved off %.1f s after the first task appeared" % float(row.value))
	assert_true(bool(row.passed))
	assert_between(float(row.value), 25.0, 30.0)


func test_a_learner_who_sits_thirty_five_seconds_fails_at_thirty() -> void:
	await _sit_at_the_start(35.0)
	var exam := _session.proctor.exam
	assert_true(exam.done)
	assert_eq(exam.failed_at_once, "move_off")
	assert_almost_eq(exam.clock, 30.0, 0.1)
	assert_true(_session.car.forward_speed < 0.1, "it never moved")


func test_on_the_street_a_violation_is_written_down_and_a_grave_one_ends_the_exam() -> void:
	await _start("street")
	var law := _session.law
	assert_not_null(law, "the street stage is driven under enforcement")
	var said: Array = []
	_session.toast.connect(func(text: String) -> void: said.append(text))
	law.toast.emit("a note from the instructor")
	assert_eq(said, [], "the instructor's notes are not spoken in the exam")
	assert_false(_session.proctor.is_grave("no_signal"))
	assert_true(_session.proctor.is_grave("red_light"), "the tier the game already treats as grave")
	law.engine.detected.append("no_signal")
	await _frames(3)
	var exam := _session.proctor.exam
	assert_eq(exam.violations.size(), 1)
	assert_false(exam.done)
	law.engine.detected.append("red_light")
	await _frames(3)
	assert_true(exam.done)
	assert_eq(exam.failed_at_once, ExamSession.FAIL_VIOLATION)
	var sheet := _session.proctor.sheet
	assert_false(sheet.is_empty(), "the exam is closed at once")
	assert_false(sheet.passed)
	assert_eq(str(SaveSystem.get_setting(LicenceScreen.OPEN_PAGE_SETTING, "")), "exam_sheet")
	assert_false(AcademyProgress.load_saved().practical_passed())
	law.toast.emit("after the exam the instructor may speak again")
	assert_eq(said.size(), 1)
	law.end_drive(LawSession.REASON_EXIT)


func test_the_task_clock_waits_while_the_officer_has_the_driver_stopped() -> void:
	await _start("street")
	var exam := _session.proctor.exam
	await _frames(30)
	var before := exam.time_left()
	_session.law.stop.order(["no_signal"] as Array[String])
	assert_true(_session.law.stop.is_active())
	await _frames(120)
	assert_almost_eq(exam.time_left(), before, 0.2, "two seconds with the officer cost the task no time")
	_session.law.end_drive(LawSession.REASON_EXIT)


func test_a_request_left_over_from_another_map_is_dropped() -> void:
	# الطلب بقي من جلسة انقطعت، واللاعب دخل قيادة حرة على خريطة أخرى: لا اختبار، والطلب يُمحى.
	SaveSystem.set_setting("game/map", "training_yard")
	SaveSystem.set_setting(ExamProctor.SETTING, "street")
	_session = load(SESSION_SCENE).instantiate()
	add_child_autofree(_session)
	await _frames(5)
	assert_null(_session.proctor)
	assert_eq(str(SaveSystem.get_setting(ExamProctor.SETTING, "")), "")
	_session.queue_free()
	await _frames(2)
	SaveSystem.set_setting(DrivingSession.MISSION_SETTING, "m_unit_3")
	var second: DrivingSession = load(SESSION_SCENE).instantiate()
	add_child_autofree(second)
	await _frames(5)
	assert_null(second.mission, "a street mission is not started in the yard")
	assert_eq(str(SaveSystem.get_setting(DrivingSession.MISSION_SETTING, "")), "")


func test_the_car_cannot_be_changed_in_the_middle_of_the_exam() -> void:
	await _start("yard")
	var economy := Economy.open()
	economy.record.balance_iqd = 5000000
	economy.buy("sedan_manual")
	economy.save()
	_session.hud._next_vehicle()
	assert_eq(str(SaveSystem.get_setting("game/vehicle", "")), "", "the pause-menu button changes nothing during the exam")


func test_fleeing_the_officer_during_the_exam_fails_it() -> void:
	await _start("street")
	var law := _session.law
	law.end_drive(LawSession.REASON_FLED)
	assert_true(_session.proctor.exam.done)
	assert_eq(_session.proctor.exam.failed_at_once, ExamSession.FAIL_VIOLATION)


func test_leaving_by_choice_is_not_a_failure_and_the_stage_can_be_taken_again() -> void:
	await _start("street")
	_session.law.end_drive(LawSession.REASON_EXIT)
	assert_false(_session.proctor.exam.done)
	assert_true(AcademyProgress.load_saved().practical_attempt().is_empty())


# --- صفحات القائمة ------------------------------------------------------------

func test_the_exam_page_starts_the_first_stage_and_shows_the_sheet_after() -> void:
	var menu: Control = (load(MENU_SCENE) as PackedScene).instantiate()
	add_child_autofree(menu)
	await get_tree().process_frame
	var screen: LicenceScreen = menu._academy
	screen.open()
	(screen.find_child("PracticalExam", true, false) as Button).pressed.emit()
	assert_not_null(screen.find_child("ExamStart", true, false))
	assert_null(screen.find_child("ExamLastSheet", true, false), "no sheet before any exam")
	var asked: Array = []
	# القائمة نفسها تبدّل المشهد عند الطلب: يُفصل طلبها هنا ويُفحص ما طُلب فقط.
	screen.drive_requested.disconnect(menu._on_drive_requested)
	screen.drive_requested.connect(func(map_id: String, settings: Dictionary) -> void: asked.append([map_id, settings]))
	screen.exam.start_stage("yard")
	assert_eq(asked.size(), 1)
	assert_eq(str(asked[0][0]), "training_yard")
	assert_eq(str(asked[0][1][ExamProctor.SETTING]), "yard")
	# ورقة اختبار منتهٍ: كل بند من الملف له صف، والمخالفة مكتوبة بعنوانها من السجل القانوني.
	var yard := ExamSession.new(ExamSession.stage_config("yard"))
	yard.step(0.1, _session_facts())
	var progress := AcademyProgress.load_saved()
	progress.record_practical_stage(yard.result())
	var street := ExamSession.new(ExamSession.stage_config("street"))
	street.step(0.1, _session_facts())
	street.record_violation("red_light", true)
	progress.record_practical_stage(street.result())
	screen.open_named("exam_sheet")
	await get_tree().process_frame
	var words := _all_text(screen)
	assert_string_contains(words, tr("EXAM_NOT_PASSED"))
	assert_string_contains(words, tr("EXAM_FAILED_VIOLATION"))
	assert_string_contains(words, str(ContentDB.find_record("violations", "signal_or_officer_disobeyed").title.ar))
	assert_string_contains(words, str(ExamSession.stage_config("yard").items[0].title.ar))
	assert_string_contains(words, tr("EXAM_PRACTICAL_NOTE"), "the sheet says it is not the official test")
	menu.go_back()
	assert_true(screen.visible, "back from the sheet is the exam page")
	assert_not_null(screen.find_child("ExamLastSheet", true, false))
	menu.go_back()
	assert_false(screen.visible)


func _session_facts() -> Dictionary:
	var facts := {}
	for key: String in DrivingSession.MISSION_FACTS:
		facts[key] = 0
	return facts


func _all_text(node: Node) -> String:
	var words := ""
	if node is Label:
		words += tr((node as Label).text) + "\n"
	for child in node.get_children():
		words += _all_text(child)
	return words
