extends GutTest
## التحديات اليومية في جلسة قيادة حقيقية: التحدي يُطلب كالمهمة، له عدّ تنازلي ولوحة فشل وإعادة،
## ومكافأته مرة واحدة في اليوم. وصفحة التحديات في القائمة.

const SESSION_SCENE := "res://scenes/world/driving_session.tscn"
const MENU_SCENE := "res://scenes/ui/boot_screen.tscn"
const RECORD := "user://test_challenge_record.json"
const PROGRESS := "user://test_challenge_academy.json"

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
	SaveSystem.set_setting(LicenceScreen.OPEN_PAGE_SETTING, "")
	Localization.apply_locale("ar", false)


func after_each() -> void:
	get_tree().paused = false


func after_all() -> void:
	before_each()
	SaveSystem.set_setting(DrivingSession.MISSION_SETTING, "")
	DriverRecord.save_path = _saved.record
	AcademyProgress.save_path = _saved.progress
	SaveSystem.set_setting("game/map", _saved.map)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _start(challenge_id: String) -> void:
	SaveSystem.set_setting("game/map", str(DailyChallenges.find(challenge_id).map))
	SaveSystem.set_setting(DrivingSession.MISSION_SETTING, challenge_id)
	_session = load(SESSION_SCENE).instantiate()
	add_child_autofree(_session)
	_session.hud.set_process(false)
	await _frames(10)


func _park_in(bay_id: String) -> void:
	var car := _session.car
	for bay: Dictionary in _session.yard.bays():
		if bay.id == bay_id:
			car.input.brake = 1.0
			car.place_at(TrainingYard.pose_at(bay.center, bay.heading_deg, 0.05))
			if not car.controls.handbrake:
				car.controls.toggle(&"handbrake")
	await _frames(50)


func _step_id() -> String:
	return str(_session.mission.current().get("id", ""))


func test_timed_parking_is_played_to_its_reward_and_pays_once_a_day() -> void:
	await _start("c_timed_parking")
	assert_not_null(_session.mission, "a challenge runs as a mission")
	assert_true(_session.is_challenge())
	assert_eq(str(SaveSystem.get_setting(DrivingSession.MISSION_SETTING, "")), "", "the request is consumed")
	var panel: MissionHud = _session.hud._mission
	await get_tree().process_frame
	assert_ne(panel._clock.text, "", "the countdown is on screen")
	assert_eq(_step_id(), "perpendicular")
	await _park_in("perpendicular")
	assert_eq(_step_id(), "parallel")
	await _park_in("parallel")
	assert_true(_session.mission.done)
	var prize := int(DailyChallenges.find("c_timed_parking").reward_iqd)
	assert_eq(_session.mission_reward, prize)
	var economy := Economy.open()
	assert_eq(economy.balance(), int(ContentDB.get_doc("rules").enforcement.starting_balance_iqd) + prize)
	assert_true(economy.daily_done("c_timed_parking", DailyChallenges.today()))
	assert_true(AcademyProgress.load_saved().missions.is_empty(), "a challenge is not Academy progress")
	assert_true(panel._done.visible)
	assert_false(panel._done_stars.visible, "no stars on a challenge")
	get_tree().paused = false
	# المرة الثانية في اليوم نفسه: يُنجز ولا يدفع.
	await _start("c_timed_parking")
	await _park_in("perpendicular")
	await _park_in("parallel")
	assert_true(_session.mission.done)
	assert_eq(_session.mission_reward, 0)
	assert_eq(Economy.open().balance(), int(ContentDB.get_doc("rules").enforcement.starting_balance_iqd) + prize)
	assert_true(_session.hud._mission._done_hint.visible, "the panel says it pays once a day")


func test_running_out_of_time_shows_why_and_trying_again_starts_over() -> void:
	await _start("c_timed_parking")
	var failed: Array = []
	_session.mission_failed.connect(func(reason: String) -> void: failed.append(reason))
	var limit := float(_session.mission.current().time_limit_s)
	_session.mission.step(limit + 1.0, _session.mission_facts())
	assert_eq(failed, ["time"])
	var panel: MissionHud = _session.hud._mission
	assert_true(panel._failed.visible, "the failure panel is on screen")
	assert_eq(panel._failed_reason.text, "CHALLENGE_FAIL_TIME")
	assert_true(get_tree().paused)
	assert_true(_session.hud.is_paused())
	panel.retry()
	assert_false(panel._failed.visible)
	assert_false(get_tree().paused)
	assert_false(_session.mission.has_failed)
	assert_eq(_step_id(), "perpendicular")
	assert_almost_eq(_session.mission.time_left(), limit, 0.5, "a fresh clock")
	assert_eq(Economy.open().balance(), int(ContentDB.get_doc("rules").enforcement.starting_balance_iqd), "no reward for a failed attempt")


func test_a_knocked_cone_ends_the_parking_challenge() -> void:
	await _start("c_timed_parking")
	await _frames(5)
	var cones: ConeField = _session.yard.cones
	cones._knocked[0] = true
	await _frames(3)
	assert_true(_session.mission.has_failed)
	assert_eq(_session.hud._mission._failed_reason.text, "CHALLENGE_FAIL_CONES_KNOCKED")


func test_rush_hour_puts_more_traffic_on_the_street() -> void:
	await _start("c_rush_hour")
	var map := _session.yard as RoadMap
	var usual := int(ContentDB.get_doc("residential").traffic.vehicles)
	assert_eq(map.traffic.agents.size(), roundi(usual * float(DailyChallenges.find("c_rush_hour").traffic_scale)))
	assert_gt(map.traffic.agents.size(), usual)
	assert_eq(_session.hud._mission._clock.text, "", "no clock on a challenge without a time limit")
	_session.law.end_drive(LawSession.REASON_EXIT)


func test_hard_braking_spoils_the_important_passengers_ride() -> void:
	await _start("c_vip")
	var car := _session.car
	car.controls.toggle(&"seatbelt")
	_session.toggle_engine()
	car.input.brake = 1.0
	await _frames(2)
	car.drivetrain.request_selector(Drivetrain.Selector.DRIVE, car.forward_speed)
	car.controls.toggle(&"handbrake")
	car.input.brake = 0.0
	car.input.throttle = 0.3
	for i in 60 * 12:
		await get_tree().physics_frame
		if _step_id() == "ride" and car.speed_kmh() > 28.0:
			break
	assert_eq(_step_id(), "ride", "a gentle take-off is accepted")
	assert_false(_session.mission.has_failed)
	# فرملة كاملة من الثلاثين: الراكب لا يرضى.
	car.input.throttle = 0.0
	car.input.brake = 1.0
	for i in 60 * 4:
		await get_tree().physics_frame
		if _session.mission.has_failed:
			break
	assert_true(_session.mission.has_failed)
	assert_eq(_session.hud._mission._failed_reason.text, "CHALLENGE_FAIL_HARSH_BRAKES")
	get_tree().paused = false
	_session.law.end_drive(LawSession.REASON_EXIT)


# --- القائمة ------------------------------------------------------------------

func test_the_menu_lists_todays_challenges_and_starts_one() -> void:
	var menu: Control = (load(MENU_SCENE) as PackedScene).instantiate()
	add_child_autofree(menu)
	await get_tree().process_frame
	(menu.find_child("Challenges", true, false) as Button).pressed.emit()
	var screen: LicenceScreen = menu._academy
	assert_true(screen.visible)
	var today := DailyChallenges.for_date(DailyChallenges.today())
	for challenge: Dictionary in today:
		assert_not_null(screen.find_child("Challenge_" + str(challenge.id), true, false), str(challenge.id))
	var asked: Array = []
	screen.drive_requested.disconnect(menu._on_drive_requested)
	screen.drive_requested.connect(func(map_id: String, settings: Dictionary) -> void: asked.append([map_id, settings]))
	var first: Dictionary = today[0]
	(screen.find_child("Challenge_" + str(first.id), true, false) as Button).pressed.emit()
	assert_eq(asked.size(), 1)
	assert_eq(str(asked[0][0]), str(first.map))
	assert_eq(str(asked[0][1][DrivingSession.MISSION_SETTING]), str(first.id))
	# تحدٍّ أُنجز اليوم يُعرض منجزاً.
	var economy := Economy.open()
	economy.reward_daily(str(first.id), DailyChallenges.today(), int(first.reward_iqd))
	economy.save()
	screen.open_named("challenges")
	assert_eq((screen.find_child("Challenge_" + str(first.id), true, false) as Button).text, "CHALLENGE_AGAIN")
	menu.go_back()
	assert_false(screen.visible)


func test_a_wheel_on_the_yellow_line_ends_the_parking_challenge_as_in_the_test() -> void:
	await _start("c_timed_parking")
	await _frames(5)
	var yard := _session.yard as TrainingYard
	yard.boundaries.touches += 1
	await _frames(3)
	assert_true(_session.mission.has_failed)
	assert_eq(_session.hud._mission._failed_reason.text, "CHALLENGE_FAIL_LINES_TOUCHED")
	assert_ne(tr("CHALLENGE_FAIL_LINES_TOUCHED"), "CHALLENGE_FAIL_LINES_TOUCHED", "the reason has its sentence")
