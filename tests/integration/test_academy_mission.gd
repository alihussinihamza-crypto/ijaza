extends GutTest
## معيار قبول المرحلة 4: لاعب جديد يُنهي مهمة الوحدة الأولى باتباع ما يقوله المدرّب على الشاشة وحده.
## الاختبار «يلعب» بأدوات السيارة نفسها، خطوة بعد خطوة، ولا يلمس منطق المهمة.

const SESSION_SCENE := "res://scenes/world/driving_session.tscn"
const SAVE := "user://test_academy_mission.json"

var _session: DrivingSession
var _saved_path := ""


func before_all() -> void:
	_saved_path = AcademyProgress.save_path
	AcademyProgress.save_path = SAVE


func after_all() -> void:
	AcademyProgress.save_path = _saved_path
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))


func before_each() -> void:
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	SaveSystem.set_setting("game/map", "training_yard")
	SaveSystem.set_setting("game/vehicle", "")
	SaveSystem.set_setting(DrivingSession.MISSION_SETTING, "m_unit_1")
	Localization.apply_locale("ar", false)
	_session = load(SESSION_SCENE).instantiate()
	add_child_autofree(_session)
	_session.hud.set_process(false)
	await _frames(10)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _step_id() -> String:
	return str(_session.mission.current().get("id", ""))


func test_the_mission_is_read_once_and_free_driving_has_none() -> void:
	assert_not_null(_session.mission)
	assert_eq(str(SaveSystem.get_setting(DrivingSession.MISSION_SETTING, "")), "", "the request is consumed")
	assert_not_null(_session.hud._mission, "the instructor panel is on screen")
	assert_eq(_session.hud._mission._text.text, ContentDB.localized(_session.mission.current().text))


func test_unit_one_can_be_finished_by_doing_what_the_instructor_says() -> void:
	var car := _session.car
	var controls := car.controls
	var done: Array = []
	_session.mission_completed.connect(func() -> void: done.append(true))
	assert_eq(_step_id(), "adjust")
	_session.note_adjusted()
	await _frames(3)
	assert_eq(_step_id(), "belt")
	controls.seatbelt = true
	await _frames(3)
	assert_eq(_step_id(), "engine")
	_session.toggle_engine()
	await _frames(3)
	assert_eq(_step_id(), "light_card")
	_session.hud._open_card(str(ContentDB.get_records("dashboard_lights")[0].id))
	_session.hud._card.visible = false
	get_tree().paused = false
	await _frames(3)
	assert_eq(_step_id(), "left")
	# كما يضغطها اللاعب: زرّا الإشارة ينادیان toggle_indicator. (الاختبار كان يكتب -1 مباشرة، والزر يكتب 2:
	# فمرّ الاختبار والمهمة لا تكتمل على الهاتف.)
	controls.toggle_indicator(CarControls.Indicator.LEFT)
	await _frames(3)
	assert_eq(_step_id(), "right")
	controls.toggle_indicator(CarControls.Indicator.RIGHT)
	await _frames(3)
	assert_eq(_step_id(), "hazards")
	controls.toggle_indicator(CarControls.Indicator.RIGHT)
	controls.hazards = true
	await _frames(3)
	assert_eq(_step_id(), "hazards_off")
	controls.hazards = false
	await _frames(3)
	assert_eq(_step_id(), "lights")
	controls.lights = CarControls.Lights.LOW
	await _frames(3)
	assert_eq(_step_id(), "handbrake")
	car.input.brake = 1.0
	controls.handbrake = false
	await _frames(3)
	assert_eq(_step_id(), "drive")
	car.drivetrain.selector = Drivetrain.Selector.DRIVE
	car.input.brake = 0.0
	car.input.throttle = 0.45
	for i in 60 * 20:
		await get_tree().physics_frame
		if _step_id() != "drive":
			break
	assert_eq(_step_id(), "stop", "fifteen metres driven")
	car.input.throttle = 0.0
	car.input.brake = 0.7
	for i in 60 * 8:
		await get_tree().physics_frame
		if _step_id() != "stop":
			break
	assert_eq(_step_id(), "secure")
	controls.handbrake = true
	car.drivetrain.selector = Drivetrain.Selector.PARK
	await _frames(3)
	assert_eq(_step_id(), "engine_off")
	_session.toggle_engine()
	await _frames(5)
	assert_true(_session.mission.done)
	assert_eq(done.size(), 1)
	assert_true(AcademyProgress.load_saved().mission_done("m_unit_1"), "progress is saved")
	assert_true(_session.hud._mission._done.visible, "the completion panel offers the way back to the Academy")
	get_tree().paused = false
