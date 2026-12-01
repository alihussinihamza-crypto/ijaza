extends GutTest
## المحاسبة في جلسة قيادة حقيقية: سيارة بفيزيائها يقودها سائق آلي على الحي السكني.

const SESSION_SCENE := "res://scenes/world/driving_session.tscn"
const AutoDriver := preload("res://tests/support/auto_driver.gd")
const RECORD_PATH := "user://test_driver_record.json"

var _session: DrivingSession
var _map: RoadMap
var _law: LawSession
var _hud: LawHud
var _saved_map: Variant
var _saved_path := ""
var _endings: Array = []


func before_all() -> void:
	_saved_map = GameSettings.value("game/map")
	_saved_path = DriverRecord.save_path
	DriverRecord.save_path = RECORD_PATH


func before_each() -> void:
	_delete_record()
	SaveSystem.set_setting("game/map", "residential")
	SaveSystem.set_setting("game/vehicle", "")
	Localization.apply_locale("ar", false)
	_session = load(SESSION_SCENE).instantiate()
	add_child_autofree(_session)
	_map = _session.yard as RoadMap
	_law = _session.law
	_hud = _session.hud._law
	_endings = []
	_law.drive_ended.connect(func(summary: Dictionary) -> void: _endings.append(summary))
	# السائق الآلي يكتب المقود والدواسات، فتُوقَف قراءة الواجهة لها. والطريق يُخلى من المرور والمشاة.
	_session.hud.set_process(false)
	_map.traffic.target_count = 0
	for agent in _map.traffic.agents.duplicate():
		_map.traffic._remove(agent)
	_map.walkers.walkers.clear()
	await _frames(10)


func after_each() -> void:
	get_tree().paused = false
	_set_gut_layer_visible(true)


## واجهة إطار الاختبارات تلتقط اللمس المحاكى، فتُخفى في اختبارات اللمس.
func _set_gut_layer_visible(shown: bool) -> void:
	var layer := get_tree().root.get_node_or_null("GutRunner/GutLayer") as CanvasLayer
	if layer != null:
		layer.visible = shown


## لمسة إصبع حقيقية (ضغط ثم رفع) وسط عنصر، بإحداثيات النافذة كما يرسلها الهاتف.
func _tap(control: Control) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 0
		event.position = get_viewport().get_final_transform() * (control.global_position + control.size * 0.5)
		event.pressed = pressed
		Input.parse_input_event(event)
		await get_tree().process_frame
		await get_tree().process_frame


func after_all() -> void:
	SaveSystem.set_setting("game/map", _saved_map)
	_delete_record()
	DriverRecord.save_path = _saved_path


func _delete_record() -> void:
	if FileAccess.file_exists(RECORD_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(RECORD_PATH))


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _lane(row: int, col: int, arm: String, direction: String, index: int = 0) -> LaneSegment:
	return _map.network.tiles[Vector2i(row, col)].arms[arm][direction][index]


func _lights() -> SignalController:
	return (_map.network.tiles[Vector2i(2, 3)].junction as RoadJunction).lights


func _put_on(lane: LaneSegment, s: float) -> void:
	var point := lane.position_at(s)
	var heading := lane.direction_at(s)
	_session.car.reset_to(Transform3D(Basis(Vector3.UP, atan2(heading.x, heading.y)), Vector3(point.x, 0.05, point.y)))


func _driver(start: LaneSegment, out_arms: Array, at_s: float = 2.0) -> AutoDriver:
	_put_on(start, at_s)
	var driver := AutoDriver.new(_session.car, AutoDriver.plan(_map.network, start, out_arms))
	driver.on_mirror = _session.note_mirror_checked
	driver.prepare()
	return driver


## يقود حتى يتحقق الشرط أو تنتهي المهلة. يعيد true إن تحقق.
func _drive(driver: AutoDriver, seconds: float, until: Callable = Callable()) -> bool:
	for i in int(seconds * 60.0):
		driver.step(1.0 / 60.0)
		await get_tree().physics_frame
		if until.is_valid() and until.call():
			return true
		if driver.finished and absf(_session.car.forward_speed) < 0.2:
			break
	return until.is_valid() and until.call()


func _balance_at_start() -> int:
	return int(_law.enforcement.starting_balance_iqd)


# --- لا مخالفة على القيادة السليمة ------------------------------------------------

func test_taking_your_time_before_moving_off_brings_no_patrol() -> void:
	# كما يبدأ اللاعب فعلاً: السيارة في المسار، المحرك مطفأ، فرامل اليد مسحوبة، والمرور حوله.
	# جلسة التهيئة تُزال أولاً: سيارتان في نقطة البداية نفسها تتدافعان.
	_session.free()
	await _frames(2)
	var fresh: DrivingSession = load(SESSION_SCENE).instantiate()
	add_child_autofree(fresh)
	_session = fresh
	assert_true(fresh.car.controls.handbrake)
	await _frames(60 * 30)
	assert_eq(fresh.law.engine.detected, [] as Array[String], "thirty seconds on the pre-drive check")
	assert_false(fresh.law.stop.is_active())
	assert_eq(fresh.law.pending, [] as Array[String])


func test_a_careful_lap_of_the_quarter_is_charged_with_nothing() -> void:
	# من شارع الحي إلى الرئيسي (توقف ثم يسار)، عبر الإشارة الضوئية، يسار إلى الحي، ثم دورة كاملة إلى البداية.
	var driver := _driver(_lane(1, 1, "n", "in"), ["s", "e", "e", "e", "e", "n", "n", "w", "w", "w", "w", "s"])
	await _drive(driver, 240.0, func() -> bool: return driver.finished)
	assert_true(driver.finished, "the lap was completed (stopped at segment %d of %d)" % [driver.index, driver.route.size()])
	assert_eq(_law.engine.detected, [] as Array[String], "no violation on a careful lap")
	assert_eq(_law.engine.notes, [] as Array[String], "and no remark from the instructor")
	assert_false(_law.stop.is_active())
	assert_gt(_law.clean_points_earned, 0, "clean minutes earn model-driver points")
	assert_gt(_law.distance_m(), 500.0)


func test_a_careful_lap_among_traffic_and_pedestrians_is_charged_with_nothing() -> void:
	# المرور والمشاة يعودون: 14 مركبة و 12 ماشياً كما في اللعب الفعلي.
	var fresh: DrivingSession = load(SESSION_SCENE).instantiate()
	add_child_autofree(fresh)
	fresh.hud.set_process(false)
	_session.queue_free()
	_session = fresh
	_map = fresh.yard as RoadMap
	_law = fresh.law
	await _frames(20)
	var driver := AutoDriver.new(fresh.car, AutoDriver.plan(_map.network, _lane(1, 1, "n", "in"),
		["s", "e", "e", "e", "e", "n", "n", "w", "w", "w", "w", "s"]))
	driver.on_mirror = fresh.note_mirror_checked
	driver.vehicles = func() -> Array: return _law.last_observation.vehicles if _law.last_observation != null else []
	driver.walkers = func() -> Array: return _map.traffic.pedestrians_on_road
	driver.network = _map.network
	driver.prepare()
	var seen: Array = []
	_law.engine.violation.connect(func(rule_id: String, details: Dictionary) -> void:
		seen.append("%s at cell %s, %.0f s, %.0f km/h" % [rule_id, details.get("cell"), _law.time, fresh.car.speed_kmh()]))
	await _drive(driver, 420.0, func() -> bool: return driver.finished or _law.ended)
	if not driver.finished:
		var me := Vector2(fresh.car.global_position.x, fresh.car.global_position.z)
		gut.p("DBG car at %s speed %.1f lane kind %s" % [me, fresh.car.speed_kmh(), driver.route[driver.index].kind])
		for walker in _map.walkers.walkers:
			if walker.position.distance_to(me) < 25.0:
				gut.p("DBG walker %s rel %s waiting %s on_road %s leg %s down %s" % [walker.position, walker.position - me, walker.waiting, walker.on_road, walker.current_leg(), walker.down])
		for body in _map.walkers.bodies:
			if (body.position as Vector2).distance_to(me) < 25.0:
				gut.p("DBG body rel %s half %s speed %.1f player %s" % [(body.position as Vector2) - me, body.half, body.speed, body.get("player", false)])
	assert_true(driver.finished, "the lap was completed (stopped at segment %d of %d)" % [driver.index, driver.route.size()])
	assert_eq(seen, [], "no violation on a careful lap in traffic")
	assert_eq(_law.engine.detected, [] as Array[String])
	assert_eq(_law.engine.notes, [] as Array[String], "and no remark from the instructor")
	assert_eq(_law.accidents_in_drive, 0)
	assert_eq(_law.camera_notices, [] as Array[String])


# --- الكاميرا --------------------------------------------------------------------

func test_running_the_red_light_is_caught_by_the_camera_and_billed_after_the_drive() -> void:
	watch_signals(_law)
	assert_eq(_lights().state_for("n"), SignalController.State.RED)
	var driver := _driver(_lane(1, 3, "n", "in"), ["s", "s"], 10.0)
	driver.obeys_lights = false
	await _drive(driver, 30.0, func() -> bool: return not _law.camera_notices.is_empty())
	assert_eq(_law.camera_notices, ["red_light"] as Array[String])
	assert_signal_emitted(_law, "camera_flashed")
	assert_gt(_hud._flash_left, 0.0, "the screen flashes")
	await _frames(60 * 6)
	assert_false(_law.stop.is_active(), "no officer: the camera has it")
	assert_eq(_law.record.balance_iqd, _balance_at_start(), "nothing is charged while driving")

	_session.request_exit()
	var fine := int(ContentDB.find_record("violations", "signal_or_officer_disobeyed").fine_iqd)
	assert_eq(_endings.size(), 1)
	assert_eq(_endings[0].camera.size(), 1, "the notice arrives when the drive ends")
	# نهاية القيادة تحاسب أيضاً على وقودها ومقاطعها النظيفة (الاقتصاد): الغرامة والحساب معاً هما الفرق.
	assert_eq(_law.record.balance_iqd, _balance_at_start() - fine + int(_endings[0].money.net_iqd))
	assert_true(_hud._card.visible, "the camera notice is shown as a fine card")
	assert_eq(_hud._card_fields["source"].text, tr("FINE_SOURCE_CAMERA"))
	assert_eq(_hud._card_fields["amount"].text, "200,000")
	assert_true(_hud._card_fields["unverified"].visible, "the record is not verified yet and says so")
	_hud._next_card()
	assert_true(_hud._summary.visible)
	assert_true(get_tree().paused)
	assert_eq(DriverRecord.load_saved(_law.enforcement).entries.size(), 1, "saved to the driver record")


func test_waiting_for_green_is_not_caught() -> void:
	var driver := _driver(_lane(1, 3, "n", "in"), ["s", "s"], 10.0)
	await _drive(driver, 60.0, func() -> bool: return driver.finished)
	assert_true(driver.finished)
	assert_eq(_law.camera_notices, [] as Array[String])
	assert_eq(_law.engine.detected, [] as Array[String])


# --- إيقاف رجل المرور --------------------------------------------------------------

## يسرع في شارع الحي حتى يأمره رجل المرور بالتوقف.
func _speed_until_ordered() -> AutoDriver:
	var driver := _driver(_lane(0, 4, "e", "in"), ["w", "w", "w"])
	driver.cruise_factor = 1.5
	var ordered := await _drive(driver, 30.0, func() -> bool: return _law.stop.state == PoliceStop.State.ORDERED)
	assert_true(ordered, "speeding where there is no camera brings the patrol")
	return driver


func test_speeding_brings_the_patrol_and_a_proper_stop_ends_with_one_fine() -> void:
	var driver := await _speed_until_ordered()
	assert_eq(_law.stop.violations, ["speeding"] as Array[String])
	await _frames(3)
	assert_true(_law.patrol.visible, "the patrol car appears behind the player")
	assert_true(_hud._banner.visible, "the order to pull over is on screen")
	var behind := _session.car.global_transform.affine_inverse() * _law.patrol._car.global_position
	assert_lt(behind.z, -5.0, "behind the car, where the mirrors show it")

	driver.pulling_over = true
	await _drive(driver, 20.0, func() -> bool: return _law.stop.state == PoliceStop.State.OFFICER_WALKING)
	_session.car.controls.handbrake = true
	_session.car.controls.window_open = true
	await _drive(driver, 8.0, func() -> bool: return _law.stop.state == PoliceStop.State.TALKING)
	assert_eq(_law.stop.state, PoliceStop.State.TALKING)
	assert_eq(_law.stop.notes, [] as Array[String], "signalled, off the lane, handbrake on: nothing to remark")
	assert_true(_hud._dialog.visible)
	assert_eq(_hud._dialog_text.text, ContentDB.vo_line(PoliceStop.LINE_GREETING))
	assert_lt(_law.patrol.officer_position().distance_to(_session.car.global_position), 2.5, "the officer stands at the driver's window")

	for i in 3:
		_hud._on_dialog_button()
	assert_true(_hud._card.visible, "after the explanation comes the fine card")
	assert_true(get_tree().paused)
	var violation := ContentDB.find_record("violations", "speeding")
	assert_eq(_hud._card_fields["title"].text, violation.title.ar, "the legal wording comes from the data file")
	assert_eq(_hud._card_fields["article"].text, str(violation.article))
	assert_eq(_hud._card_fields["source"].text, tr("FINE_SOURCE_OFFICER"))
	assert_string_contains(_hud._card_fields["payment"].text, "72")
	_hud._toggle_lesson()
	assert_true(_hud._card_lesson.visible, "'learn the correct behaviour' opens the explanation")
	assert_eq(_hud._card_fields["correct"].text, _law.rule("speeding").correct.ar)
	_hud._next_card()
	assert_false(get_tree().paused)
	assert_eq(_law.stop.line, PoliceStop.LINE_FAREWELL)
	_hud._on_dialog_button()
	assert_false(_law.stop.is_active(), "free to go")
	assert_eq(_endings, [], "an ordinary fine does not end the drive")
	assert_eq(_law.record.balance_iqd, _balance_at_start() - int(violation.fine_iqd))
	assert_eq(_law.record.stops, 1)
	# يعود إلى سيارته ماشياً بخطوة طبيعية، ثم تنصرف الدورية.
	await _frames(60 * 20)
	assert_false(_law.patrol.visible, "the patrol leaves")


func test_a_sloppy_stop_earns_remarks() -> void:
	var driver := await _speed_until_ordered()
	driver.cruise_factor = 0.0
	driver.signals = false
	_session.car.controls.indicator = CarControls.Indicator.OFF
	await _drive(driver, 20.0, func() -> bool: return _law.stop.state == PoliceStop.State.TALKING)
	assert_has(_law.stop.notes, "pull_over_no_signal")
	assert_has(_law.stop.notes, "pull_over_in_lane")
	assert_has(_law.stop.notes, "pull_over_no_handbrake")
	assert_eq(_law.drive_notes.keys(), ["over_speed_limit", "pull_over_no_signal", "pull_over_in_lane", "pull_over_no_handbrake"],
		"the instructor warned about the speed first, then remarked on the stop")
	for i in 5:
		_hud._on_dialog_button()
	_hud._next_card()
	_hud._on_dialog_button()
	assert_false(_law.stop.is_active())
	_session.car.controls.handbrake = true
	await _drive(driver, 8.0)
	assert_eq(_law.engine.detected, ["speeding"] as Array[String], "staying where the officer stopped you is not a parking offence")
	assert_eq(_law.pending, [] as Array[String])


func test_quitting_during_a_stop_does_not_cancel_the_fine() -> void:
	await _speed_until_ordered()
	_law.pending.append("no_seatbelt")
	_session.request_exit()
	var rules: Array = _endings[0].officer.map(func(card: Dictionary) -> String: return card.entry.rule)
	assert_eq(rules, ["no_seatbelt", "speeding"], "what the officer saw is charged even if the player leaves")
	assert_eq(_law.record.entries.size(), 2)
	assert_eq(_law.record.fled, 0, "leaving the game is not fleeing")


## ما وقع لصاحب المشروع: توقّف في وضع D، رفع إصبعه عن الفرامل ليضغط زر الحوار،
## فزحفت السيارة وحدها واحتُسب هروباً، ومرّ رجل المرور خلالها.
func test_lifting_the_brake_in_drive_while_stopped_for_the_officer_is_not_fleeing() -> void:
	var driver := await _speed_until_ordered()
	driver.cruise_factor = 0.0
	await _drive(driver, 20.0, func() -> bool: return _law.stop.state == PoliceStop.State.OFFICER_WALKING)
	var car := _session.car
	var stopped_at := car.global_position
	car.input.brake = 0.0
	car.input.throttle = 0.0
	assert_eq(car.drivetrain.selector, Drivetrain.Selector.DRIVE)
	assert_false(car.controls.handbrake)
	var inside := 0
	for i in 60 * 9:
		await get_tree().physics_frame
		var local := car.global_transform.affine_inverse() * _law.patrol.officer_position()
		if _law.patrol._officer.visible and absf(local.x) < car.body_size.x * 0.5 + 0.2 and absf(local.z) < car.body_size.z * 0.5 + 0.2:
			inside += 1
	assert_false(_law.ended, "creeping in D is not fleeing")
	assert_eq(_law.stop.state, PoliceStop.State.TALKING)
	assert_lt(car.global_position.distance_to(stopped_at), 0.5, "the car is held while the officer is at the window")
	assert_eq(inside, 0, "the officer walks round the car, never through it")
	assert_has(_law.stop.notes, "pull_over_no_handbrake", "the handbrake is still assessed")
	# الضغط المتعمد على الوقود يبقى هروباً.
	car.input.throttle = 1.0
	for i in 60 * 8:
		await get_tree().physics_frame
		if _law.ended:
			break
	assert_true(_law.ended, "driving off on purpose is still fleeing")
	assert_eq(_endings[0].reason, LawSession.REASON_FLED)


func test_the_officer_walks_at_a_human_pace_from_a_patrol_that_is_solid_once_parked() -> void:
	var driver := await _speed_until_ordered()
	var patrol := _law.patrol
	await _frames(3)
	assert_true(patrol._block.disabled, "a patrol on the move has no body: it must never shove the player")
	driver.pulling_over = true
	await _drive(driver, 20.0, func() -> bool: return _law.stop.state == PoliceStop.State.OFFICER_WALKING)
	_session.car.controls.handbrake = true
	var travelled := 0.0
	var fastest := 0.0
	var door := 0.0
	var frames := 0
	var last := Vector3.ZERO
	while _law.stop.state == PoliceStop.State.OFFICER_WALKING and frames < 60 * 16:
		await get_tree().physics_frame
		frames += 1
		var now := patrol.officer_position()
		now.y = 0.0
		if frames > 3:
			travelled += now.distance_to(last)
			fastest = maxf(fastest, now.distance_to(last) * 60.0)
		last = now
		door = maxf(door, patrol._door_open)
	assert_eq(_law.stop.state, PoliceStop.State.TALKING)
	var pace := travelled / (frames / 60.0)
	assert_between(pace, 0.9, 1.6, "a walking pace, %.2f m/s over %.1f m" % [pace, travelled])
	assert_lt(fastest, 1.9, "no sliding and no jumps: every frame is a small step")
	assert_gt(door, 0.9, "he opens the patrol's door to get out")
	assert_false(patrol._block.disabled, "the parked patrol cannot be driven through")
	assert_lt(patrol._door_open, 0.05, "and the door is shut again")
	# بعد انصراف الدورية لا يبقى جسمها في الشارع.
	for i in 5:
		_hud._on_dialog_button()
	_hud._next_card()
	_hud._on_dialog_button()
	assert_false(_law.stop.is_active())
	await _frames(60 * 20)
	assert_false(patrol.visible)
	assert_true(patrol._block.disabled, "nothing invisible is left in the road")


func test_the_officer_returns_to_the_patrol_without_crossing_the_car() -> void:
	var driver := await _speed_until_ordered()
	driver.pulling_over = true
	await _drive(driver, 20.0, func() -> bool: return _law.stop.state == PoliceStop.State.TALKING)
	for i in 5:
		_hud._on_dialog_button()
	_hud._next_card()
	_hud._on_dialog_button()
	assert_false(_law.stop.is_active())
	var car := _session.car
	var inside := 0
	for i in 60 * 4:
		await get_tree().physics_frame
		var local := car.global_transform.affine_inverse() * _law.patrol.officer_position()
		if _law.patrol._officer.visible and absf(local.x) < car.body_size.x * 0.5 + 0.2 and absf(local.z) < car.body_size.z * 0.5 + 0.2:
			inside += 1
	assert_eq(inside, 0)
	assert_false(car.held, "free to go once the officer has finished")


## صاحب المشروع: «دخول شخص بشخص ... ودخول الأشخاص في الأشياء». ماشٍ واقف في طريق رجل المرور يتنحّى له،
## ورجل المرور لا يمرّ من خلال ماشٍ ولا مركبة، والمرور حوله يقف دونه.
func test_the_officer_walks_through_no_pedestrian_and_no_vehicle() -> void:
	_map.traffic.target_count = 10
	_map.traffic.populate()
	var driver := await _speed_until_ordered()
	driver.pulling_over = true
	await _drive(driver, 20.0, func() -> bool: return _law.stop.state == PoliceStop.State.OFFICER_WALKING)
	_session.car.controls.handbrake = true
	# ماشٍ واقف في منتصف آخر جزء من طريق رجل المرور إلى النافذة.
	var path := _law.patrol._path_to_window()
	var middle := path[path.size() - 2].lerp(path[path.size() - 1], 0.5)
	var spot := Vector2(middle.x, middle.z)
	var walker := PedestrianSim.Walker.new()
	walker.points = [spot, spot + Vector2(0, 0.01)]
	walker.legs = [PedestrianSim.SIDEWALK]
	walker.position = spot
	walker.frozen = 9999.0
	_map.walkers.walkers.append(walker)
	var seen := {"closest": INF, "through_vehicles": 0}
	var watch := func() -> void:
		var officer := _law.patrol.officer_position()
		if not _law.patrol._officer.visible:
			return
		var at := Vector2(officer.x, officer.z)
		seen.closest = minf(seen.closest, at.distance_to(walker.position))
		for body: Dictionary in _map.walkers.bodies:
			if not body.get("player", false) and PedestrianSim._inside(body, at, 0.0):
				seen.through_vehicles += 1
	for i in 60 * 16:
		await get_tree().physics_frame
		watch.call()
		if _law.stop.state == PoliceStop.State.TALKING:
			break
	assert_eq(_law.stop.state, PoliceStop.State.TALKING)
	for i in 5:
		_hud._on_dialog_button()
	_hud._next_card()
	_hud._on_dialog_button()
	for i in 60 * 8:
		await get_tree().physics_frame
		watch.call()
	gut.p("officer: closest pedestrian %.2f m, inside a vehicle on %d frames" % [seen.closest, seen.through_vehicles])
	assert_gt(seen.closest, PedestrianSim.PERSON_GAP - 0.05, "the pedestrian in his way stepped aside: he never walked through him")
	assert_eq(seen.through_vehicles, 0, "and he walked through no vehicle")


func test_not_stopping_for_the_officer_ends_the_drive_as_the_gravest_violation() -> void:
	var driver := await _speed_until_ordered()
	_law.stop._flee_after_s = 4.0
	driver.cruise_factor = 0.9
	await _drive(driver, 10.0, func() -> bool: return _law.ended)
	assert_true(_law.ended)
	assert_eq(_endings[0].reason, LawSession.REASON_FLED)
	var rules: Array = _law.record.entries.map(func(entry: Dictionary) -> String: return entry.rule)
	assert_eq(rules, ["speeding", "fleeing_police"], "the original violation and the flight are both recorded")
	assert_eq(_law.record.fled, 1)
	assert_true(_hud._summary.visible)
	assert_eq(_hud._summary_fields["title"].text, "SUMMARY_TITLE_FLED")
	assert_string_contains(_hud._summary_fields["reason"].text, _law.rule("fleeing_police").correct.ar)
	assert_eq(_endings[0].clean_points, 0, "fleeing is never rewarded")


func test_a_grave_violation_gets_the_car_impounded() -> void:
	_law.pending.append("wrong_way")
	var driver := _driver(_lane(0, 4, "e", "in"), ["w", "w"])
	await _drive(driver, 15.0, func() -> bool: return _law.stop.state == PoliceStop.State.ORDERED)
	driver.pulling_over = true
	await _drive(driver, 30.0, func() -> bool: return _law.stop.state == PoliceStop.State.TALKING)
	for i in 4:
		_hud._on_dialog_button()
	assert_true(_hud._card.visible)
	_hud._next_card()
	assert_eq(_law.stop.line, PoliceStop.LINE_IMPOUND)
	_hud._on_dialog_button()
	assert_eq(_endings[0].reason, LawSession.REASON_IMPOUND)
	assert_eq(_law.record.impounds, 1)


func test_repeated_grave_violations_suspend_the_licence_and_the_yard_restores_it() -> void:
	for i in int(_law.enforcement.suspend_after_serious) - 1:
		_law._issue("speeding", DriverRecord.SOURCE_CAMERA)
	assert_false(_law.record.suspended)
	_law.camera_notices.append("red_light")
	_session.request_exit()
	assert_true(_endings[0].suspended)
	_hud._next_card()
	assert_true(_hud._summary_fields["suspended"].visible)
	assert_false(_hud._summary_restart.visible, "no new drive on the road while suspended")
	get_tree().paused = false

	SaveSystem.set_setting("game/map", "training_yard")
	var yard_session: DrivingSession = load(SESSION_SCENE).instantiate()
	add_child_autofree(yard_session)
	await _frames(5)
	assert_null(yard_session.law, "no enforcement inside the training yard")
	assert_true(yard_session.licence_goal, "the yard tells the suspended driver what to do")
	assert_string_contains(yard_session.hud._yard_label.text, tr("YARD_LICENCE_GOAL"))
	yard_session._restore_licence()
	assert_false(DriverRecord.load_saved(_law.enforcement).suspended, "a clean park in the yard restores the licence")
	assert_false(yard_session.licence_goal)


func test_a_clean_drive_takes_one_grave_violation_off_the_count() -> void:
	_law._issue("speeding", DriverRecord.SOURCE_CAMERA)
	_law._issue("speeding", DriverRecord.SOURCE_CAMERA)
	_law._clean_minutes = 2
	_law.drive_seconds = 150.0
	_session.request_exit()
	assert_eq(_law.record.serious_since_lift, 1)


func test_a_record_written_by_the_faulty_build_is_not_carried_over() -> void:
	var file := FileAccess.open(RECORD_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify({"version": 1, "balance_iqd": 200000, "suspended": true, "entries": []}))
	file.close()
	var record := DriverRecord.load_saved(_law.enforcement)
	assert_false(record.suspended)
	assert_eq(record.balance_iqd, int(_law.enforcement.starting_balance_iqd))


# --- الهاتف ----------------------------------------------------------------------

func test_answering_the_phone_on_the_move_is_a_violation_and_stopping_first_is_praised() -> void:
	var driver := _driver(_lane(0, 4, "e", "in"), ["w", "w"])
	await _drive(driver, 4.0)
	_law.ring_phone()
	assert_true(_hud._phone.visible)
	_law.answer_phone()
	await _drive(driver, 1.0)
	assert_eq(_law.pending, ["phone_use"] as Array[String])

	_law.pending.clear()
	driver.pulling_over = true
	await _drive(driver, 20.0, func() -> bool: return absf(_session.car.forward_speed) < 0.1)
	_law._end_call()
	var points := _law.clean_points_earned
	_law.ring_phone()
	_law.answer_phone()
	await _drive(driver, 6.0, func() -> bool: return _law.phone == LawSession.Phone.IDLE)
	assert_eq(_law.pending, [] as Array[String], "answering while stopped is fine")
	assert_eq(_law.clean_points_earned, points + LawSession.PHONE_SAFE_POINTS)
	assert_false(_hud._phone.visible)


func test_the_phone_rings_by_itself_only_while_driving() -> void:
	_law._phone_timer = 1.0
	await _frames(120)
	assert_eq(_law.phone, LawSession.Phone.IDLE, "parked: the lesson is about the moving car")
	var driver := _driver(_lane(0, 4, "e", "in"), ["w", "w"])
	await _drive(driver, 8.0, func() -> bool: return _law.phone == LawSession.Phone.RINGING)
	assert_eq(_law.phone, LawSession.Phone.RINGING)
	_law.decline_phone()
	assert_eq(_law.phone, LawSession.Phone.IDLE)
	assert_gt(_law._phone_timer, 60.0, "the next call comes later")


# --- الحادث ----------------------------------------------------------------------

func _crash_into_a_vehicle() -> void:
	_map.traffic.target_count = 1
	var agent := _map.traffic._spawn(_lane(0, 4, "e", "in"), 12.0, 0.0)
	agent.crashed_timer = 30.0
	await _frames(5)
	_put_on(_lane(0, 4, "e", "in"), 2.0)
	_session.car.controls.handbrake = false
	_session.car.drivetrain.selector = Drivetrain.Selector.NEUTRAL
	await _frames(10)
	_session.car.linear_velocity = _session.car.global_basis.z * 7.0
	for i in 180:
		await get_tree().physics_frame
		if not _law.accident.is_empty():
			break


func test_after_an_accident_the_player_must_complete_the_procedure() -> void:
	await _crash_into_a_vehicle()
	assert_false(_law.accident.is_empty(), "hitting a vehicle starts the accident procedure")
	assert_eq(_law.record.accidents, 1)
	_session.car.linear_velocity = Vector3.ZERO
	_session.car.controls.handbrake = true
	await _frames(30)
	assert_true(_hud._accident.visible, "once stopped, the steps are on screen")
	await _frames(30)
	assert_true(_law.accident.stopped)
	assert_false(_law.accident.hazards)
	_session.car.controls.toggle_hazards()
	assert_true(_law.accident_action("triangle"))
	assert_not_null(_law._triangle, "the warning triangle is placed behind the car")
	assert_true(_law.accident_action("help"))
	await _frames(10)
	assert_true(_law.accident.is_empty(), "all four steps done")
	assert_false(_hud._accident.visible)
	assert_eq(_endings, [])
	assert_eq(_law.pending, [] as Array[String], "standing at the scene is not a parking offence")


func test_while_the_car_still_moves_the_accident_shows_as_a_banner_and_the_gauges_stay_visible() -> void:
	await _crash_into_a_vehicle()
	_law.accident.stopped = false
	_session.car.controls.handbrake = false
	for i in 20:
		_session.car.linear_velocity = -_session.car.global_basis.z * 3.0
		await get_tree().physics_frame
	assert_true(_hud._accident_banner.visible, "moving: a small banner under the mirrors")
	assert_false(_hud._accident.visible, "the full panel would hide the speedometer")
	assert_lt(_hud._accident_banner.position.y + _hud._accident_banner.size.y, _session.hud._dashboard.position.y)
	_session.car.linear_velocity = Vector3.ZERO
	_session.car.controls.handbrake = true
	await _frames(40)
	assert_true(_hud._accident.visible, "stopped: the steps and their buttons")
	assert_false(_hud._accident_banner.visible)


func test_the_triangle_is_picked_up_once_the_player_has_driven_on() -> void:
	await _crash_into_a_vehicle()
	_session.car.linear_velocity = Vector3.ZERO
	_session.car.controls.handbrake = true
	await _frames(30)
	_session.car.controls.toggle_hazards()
	_law.accident_action("triangle")
	_law.accident_action("help")
	await _frames(10)
	assert_true(_law.accident.is_empty())
	assert_not_null(_law._triangle)
	_put_on(_lane(0, 2, "e", "in"), 2.0)
	await _frames(10)
	assert_null(_law._triangle, "it does not stay in the road for ever")


func test_reaching_the_edge_of_the_map_is_not_a_crash() -> void:
	# الشارع الرئيسي ينتهي عند حد الخريطة. من يبلغه مسرعاً يقف، ولا يُحسب عليه اصطدام ولا حادث.
	var exit_lane: LaneSegment
	for arm: String in ["w", "e"]:
		for cell: Vector2i in _map.network.tiles:
			var arms: Dictionary = _map.network.tiles[cell].arms
			if arms.has(arm) and arms[arm].profile == "main" and (arms[arm]["in"][0] as LaneSegment).is_entry:
				exit_lane = arms[arm]["out"][0]
	assert_not_null(exit_lane, "the main road reaches the edge of the map")
	_put_on(exit_lane, 0.5)
	var car := _session.car
	car.controls.handbrake = false
	car.drivetrain.selector = Drivetrain.Selector.NEUTRAL
	await _frames(5)
	var warned: Array = []
	_law.toast.connect(func(text: String) -> void: warned.append(text))
	car.controls.seatbelt = true
	for i in 300:
		# تسارع تدريجي، والسرعة الأفقية فقط: السقوط والتعليق لهما الفيزياء.
		var push := car.global_basis.z * minf(9.0, i * 0.12)
		car.linear_velocity = Vector3(push.x, car.linear_velocity.y, push.z)
		await get_tree().physics_frame
	var edge := _map.network.bounds().size * 0.5
	assert_lt(absf(car.global_position.x), edge.x + 1.5, "the boundary still holds the car in")
	assert_true(_law.accident.is_empty(), "the edge of the map is not an accident")
	# دفع السيارة بالسرعة في الاختبار يحكّ بطنها بالأرض قليلاً عند الانطلاق. ضربة الحد بهذه السرعة كانت تساوي 0.3 وأكثر.
	assert_lt(car.damage, 0.1, "nor damage")
	assert_eq(_law.engine.detected, [] as Array[String], "nor a violation")
	assert_has(warned, ContentDB.localized(_law._hints["map_edge_ahead"].text), "the instructor warned before it")


func test_the_pause_menu_covers_the_law_panels_and_closing_a_card_does_not_unpause_it() -> void:
	_set_gut_layer_visible(false)
	_law.stop.order(["no_signal"])
	await _frames(3)
	assert_true(_hud._banner.visible)
	_session.hud._open_pause()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_false(_hud._banner.visible, "nothing of the stop shows over the pause menu")
	_hud._card_queue = []
	_hud._card_index = 0
	_hud._card_done = func() -> void: pass
	_hud._next_card()
	assert_true(get_tree().paused, "the game stays paused under the pause menu")
	_session.hud._close_pause()
	_set_gut_layer_visible(true)


func test_night_is_a_setting_and_the_law_knows_it() -> void:
	assert_false(_session.atmosphere.is_night(), "the default time of day is daylight")
	assert_false(_law.last_observation != null and _law.last_observation.night)
	GameSettings.set_value("graphics/time_of_day", "night")
	await _frames(4)
	assert_true(_session.atmosphere.is_night())
	assert_false(_session.atmosphere.sun.shadow_enabled, "no sun shadows at night")
	assert_true(_law.last_observation.night, "the high-beam rule can now apply")
	GameSettings.set_value("graphics/time_of_day", "")
	await _frames(2)
	assert_false(_session.atmosphere.is_night())


func test_the_map_is_built_in_pieces_so_that_what_is_off_screen_is_not_drawn() -> void:
	var solid := 0
	for child in _map.get_children():
		if str(child.name).begins_with("Solid_"):
			solid += 1
			assert_gt(((child as MeshInstance3D).mesh as ArrayMesh).get_surface_count(), 0)
	assert_gt(solid, 10, "one mesh per tile, not one for the whole map")
	assert_not_null(_map.get_node_or_null("Signs"), "shop signs are one mesh")
	assert_not_null(_map.get_node_or_null("LightPools"), "lamp pools for the night")


func test_the_signs_from_the_guide_stand_in_the_street() -> void:
	var posts: SignPosts = _map._posts
	assert_gt(posts.count, 10, "signs stand along the streets")
	for sign_id in ["stop", "speed_limit_30", "speed_limit_60", "pedestrian_crossing", "no_u_turn"]:
		assert_not_null(_map.get_node_or_null("Sign_" + sign_id), "%s is on a post somewhere" % sign_id)
		assert_false(ContentDB.find_record("signs", sign_id).is_empty(), "and it is explained in the guide")


func test_the_plots_beside_the_pavement_are_walled_off() -> void:
	# من شارع الحي، السيارة تتجه إلى الرصيف وما وراءه بسرعة: السور يوقفها عند حافة الرصيف.
	var lane := _lane(1, 1, "n", "in")
	_put_on(lane, 6.0)
	var car := _session.car
	var sideways := RoadNetwork.right_of(lane.direction_at(6.0))
	var start := Vector2(car.global_position.x, car.global_position.z)
	car.reset_to(Transform3D(Basis(Vector3.UP, atan2(sideways.x, sideways.y)), car.global_position))
	car.controls.handbrake = false
	car.drivetrain.selector = Drivetrain.Selector.NEUTRAL
	await _frames(5)
	for i in 150:
		car.linear_velocity = car.global_basis.z * 5.0
		await get_tree().physics_frame
	var gone := (Vector2(car.global_position.x, car.global_position.z) - start).dot(sideways)
	var profile: Dictionary = _map.network.profiles["residential"]
	var wall := float(profile.half_width) + float(profile.sidewalk) - float(profile.lane_offsets[0])
	assert_lt(gone + car.body_size.z * 0.5, wall + 0.6, "the front of the car stops at the wall")


func test_driving_along_the_pavement_brings_a_remark_from_the_instructor() -> void:
	var lane := _lane(1, 1, "n", "in")
	var along := lane.direction_at(2.0)
	var on_pavement := lane.position_at(2.0) + RoadNetwork.right_of(along) * 4.9
	var car := _session.car
	car.reset_to(Transform3D(Basis(Vector3.UP, atan2(along.x, along.y)), Vector3(on_pavement.x, 0.2, on_pavement.y)))
	car.controls.handbrake = false
	car.controls.seatbelt = true
	car.drivetrain.selector = Drivetrain.Selector.NEUTRAL
	await _frames(10)
	for i in 100:
		car.linear_velocity = car.global_basis.z * 3.0
		await get_tree().physics_frame
	assert_has(_law.engine.notes, "on_sidewalk", "the pavement is for pedestrians")
	assert_eq(_law.engine.detected, [] as Array[String], "a remark, not a fine")


func test_the_triangle_cannot_be_placed_from_a_moving_car() -> void:
	await _crash_into_a_vehicle()
	_law.accident.stopped = false
	assert_false(_law.accident_action("triangle"))


func test_leaving_the_scene_of_an_accident_ends_the_drive() -> void:
	await _crash_into_a_vehicle()
	# يرجع إلى الخلف مبتعداً عن موقع الحادث. الشارع قصير، فتُقصَّر مسافة «المغادرة» للاختبار.
	_law.accident.leave_m = 15.0
	for i in 60 * 8:
		_session.car.linear_velocity = -_session.car.global_basis.z * 7.0
		await get_tree().physics_frame
		if _law.ended:
			break
	assert_true(_law.ended)
	assert_eq(_endings[0].reason, LawSession.REASON_LEFT_ACCIDENT)
	var left: Array = _law.record.entries.filter(func(entry: Dictionary) -> bool: return entry.rule == "leaving_accident_scene")
	assert_eq(left.size(), 1)
	assert_eq(left[0].fine_iqd, 0, "no amount is invented where the data has none")
	assert_eq(_hud._summary_fields["title"].text, "SUMMARY_TITLE_LEFT_ACCIDENT")


# --- الإنقاذ من العلقة ---------------------------------------------------------------

func test_putting_the_car_back_on_track_is_never_read_as_a_violation() -> void:
	assert_eq(_lights().state_for("n"), SignalController.State.RED)
	# السيارة قبل خط التوقف والإشارة حمراء، ثم تُنقل قفزاً إلى ما بعد التقاطع وتكمل سيرها.
	var approach := _lane(2, 3, "n", "in")
	_put_on(approach, 2.0)
	await _frames(20)
	var beyond := _lane(2, 3, "s", "out")
	_put_on(beyond, 1.0)
	_session.car.controls.handbrake = false
	_session.car.controls.seatbelt = true
	for i in 90:
		_session.car.linear_velocity = _session.car.global_basis.z * 6.0
		await get_tree().physics_frame
	assert_eq(_law.engine.detected, [] as Array[String], "a jump is not a crossing of the stop line")
	assert_eq(_law.camera_notices, [] as Array[String])
	# وأثناء أمر التوقف لا تُحسب القفزة مسافة هروب.
	_law.pending.append("no_signal")
	_law._officer_wait = 99.0
	await _frames(4)
	assert_eq(_law.stop.state, PoliceStop.State.ORDERED)
	_put_on(_lane(0, 1, "e", "in"), 2.0)
	await _frames(10)
	assert_lt(_law.stop.distance_ordered, 20.0)
	assert_false(_law.ended)


# --- صورة رجل المرور -----------------------------------------------------------------

## الهيئة الافتراضية من 0.6.0: شخص بهيكل عظمي وحركات مسجّلة (طلب صاحب المشروع حركة طبيعية).
func test_the_officer_is_an_animated_person_by_default() -> void:
	if PeopleModels.staff("officer").is_empty():
		pending("people models are not imported on this machine")
		return
	assert_eq(PatrolView.look(), "avatar")
	var officer: Node3D = _law.patrol._officer
	var avatar := officer.get_node_or_null("Avatar")
	assert_not_null(avatar, "a rigged person, not a picture")
	assert_null(officer.get_node_or_null("Standee"))
	var player: AnimationPlayer = _law.patrol._avatar_player
	for motion in ["idle", "walk", "talk", "write", "wave", "point"]:
		assert_true(player.has_animation(motion), motion)
	# يمشي إلى النافذة بحركة المشي، ثم يسلّم، ثم يتكلم.
	_law.stop.order(["no_signal"])
	_law.stop.stop_position = Vector2(_session.car.global_position.x, _session.car.global_position.z)
	_law.stop.state = PoliceStop.State.TALKING
	_law.stop.line = PoliceStop.LINE_GREETING
	await _frames(4)
	assert_eq(player.current_animation, "wave", "a raised hand with the greeting")
	_law.stop.line = PoliceStop.LINE_WINDOW
	await _frames(4)
	assert_eq(player.current_animation, "talk")
	assert_not_null(_hud._portrait, "and he is on screen beside what he says")
	assert_true(_hud._portrait.visible)
	assert_true(_hud._portrait.texture is ViewportTexture, "a live picture of him talking")


## مجسّم رجل المرور الذي زوّده صاحب المشروع (خارج المستودع): بهيكله الخاص وحركات الشخصية منقولة إليه.
func test_the_owners_officer_model_moves_on_its_own_skeleton_when_installed() -> void:
	var record := PeopleModels.staff("officer")
	var rig := str(record.get("rig", ""))
	if record.is_empty() or rig.is_empty() or not ResourceLoader.exists(rig + "_rig.scn"):
		pending("the owner's officer model is not installed on this machine")
		return
	var person := PeopleModels.instance(record)
	add_child_autofree(person)
	var skeleton := person.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	assert_ne(skeleton.find_bone("mixamorig_Hips"), -1, "the model's own skeleton")
	var meshes := person.find_children("*", "MeshInstance3D", true, false)
	assert_eq(meshes.size(), 1)
	var body := meshes[0] as MeshInstance3D
	assert_lt((body.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3, 32000, "light enough for the weak phone")
	var player := person.find_child("Player", true, false) as AnimationPlayer
	for motion in ["idle", "walk", "talk", "write", "wave", "point"]:
		assert_true(player.has_animation(motion), motion)
	# الطول: من القدم إلى القبعة طول الشخص المكتوب في الملف.
	var hand := skeleton.find_bone("mixamorig_RightHand")
	var head := skeleton.find_bone("mixamorig_Head")
	player.play("idle")
	player.seek(0.0, true)
	var standing := (skeleton.global_transform * skeleton.get_bone_global_pose(head)).origin.y
	assert_between(standing, 1.4, 1.8, "head at a man's height")
	var hand_down := (skeleton.global_transform * skeleton.get_bone_global_pose(hand)).origin.y
	assert_lt(hand_down, standing * 0.62, "at rest his hands hang at his sides, not out in the model's A-pose")
	# التحية ترفع يداً فوق الرأس تقريباً.
	player.play("wave")
	var highest := -INF
	for i in 12:
		player.seek(player.current_animation_length * i / 12.0, true)
		for side in ["mixamorig_RightHand", "mixamorig_LeftHand"]:
			highest = maxf(highest, (skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(side))).origin.y)
	assert_gt(highest, standing - 0.15, "the greeting raises a hand to head height")
	# بلا ملفاته تبقى شخصية المكتبة.
	var plain := record.duplicate()
	plain["rig"] = "res://assets/characters/no_such_model/officer"
	plain["dress"] = ""
	var other := PeopleModels.instance(plain)
	add_child_autofree(other)
	assert_eq((other.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D).find_bone("mixamorig_Hips"), -1)


func test_the_officer_is_the_reference_photo_when_it_is_installed() -> void:
	PatrolView.officer_look = "photo"
	_session.free()
	await _frames(2)
	_session = load(SESSION_SCENE).instantiate()
	add_child_autofree(_session)
	_session.hud.set_process(false)
	_law = _session.law
	_hud = _session.hud._law
	PatrolView.officer_look = ""
	await _frames(5)
	var officer: Node3D = _law.patrol._officer
	if not PatrolView.has_photo():
		# المستودع العام لا يحمل الصورة: هذه النسخة تبني الزيّ بالكود.
		assert_null(officer.get_node_or_null("Standee"))
		assert_not_null(officer.get_node_or_null("Body"))
		assert_null(_hud._portrait)
		return
	var standee := officer.get_node_or_null("Standee") as MeshInstance3D
	assert_not_null(standee, "the photo itself stands in the world")
	assert_null(officer.get_node_or_null("Body"), "no modelled figure beside it")
	var material := standee.material_override as StandardMaterial3D
	var texture := material.albedo_texture
	assert_eq(material.shading_mode, BaseMaterial3D.SHADING_MODE_UNSHADED, "the photo keeps its own colours")
	assert_eq(material.billboard_mode, BaseMaterial3D.BILLBOARD_FIXED_Y, "it always faces the viewer")
	# الصورة فوق الخصر لوح واحد لا يُمسّ، وتحته ساقان تخطوان. المقاس واحد: 600 بكسل للمتر.
	var legs: Array[MeshInstance3D] = [officer.get_node("LegRight"), officer.get_node("LegLeft")]
	var body_box := standee.get_aabb()
	var top := standee.position.y + body_box.end.y
	var feet := 100.0
	var legs_width := 0.0
	for leg in legs:
		assert_eq(leg.material_override, material, "the same picture, cut in three")
		var box := leg.get_aabb()
		feet = minf(feet, leg.position.y + box.position.y)
		legs_width += box.size.x
		assert_almost_eq(leg.position.y + box.end.y, standee.position.y + body_box.position.y, 0.005, "no gap at the waist")
	assert_almost_eq(feet, 0.0, 0.001, "feet on the ground")
	assert_almost_eq(top, 1.87, 0.03, "life size")
	assert_almost_eq(body_box.size.x / top, float(texture.get_width()) / texture.get_height(), 0.001, "never stretched")
	assert_almost_eq(legs_width, body_box.size.x, 0.001)
	assert_not_null(_hud._portrait, "his photo stands beside what he says")
	var art := _hud._portrait.texture
	assert_almost_eq(_hud._portrait.size.x / _hud._portrait.size.y, float(art.get_width()) / art.get_height(), 0.01)
	# يظهر مع كلامه ويختفي حين لا يتكلم.
	assert_false(_hud._portrait.visible)
	_law.stop.order(["no_signal"])
	_law.stop.stop_position = Vector2(_session.car.global_position.x, _session.car.global_position.z)
	_law.stop.state = PoliceStop.State.TALKING
	_law.stop.line = PoliceStop.LINE_GREETING
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(_hud._portrait.visible)
	assert_lt(_hud._portrait.position.x + _hud._portrait.size.x, _session.hud._handbrake.global_position.x,
		"it does not cover the handbrake")


func test_without_the_photo_the_officer_is_built_in_code() -> void:
	var saved := PatrolView.photo_dir
	PatrolView.photo_dir = "res://no_such_folder/"
	PatrolView.officer_look = "photo"
	_session.free()
	await _frames(2)
	var fresh: DrivingSession = load(SESSION_SCENE).instantiate()
	add_child_autofree(fresh)
	_session = fresh
	PatrolView.photo_dir = saved
	PatrolView.officer_look = ""
	await _frames(5)
	var officer: Node3D = fresh.law.patrol._officer
	assert_null(officer.get_node_or_null("Standee"))
	assert_not_null(officer.get_node_or_null("Body"), "the uniform is modelled instead")
	assert_null(fresh.hud._law._portrait)


# --- اللمس -----------------------------------------------------------------------

func test_the_panels_answer_to_a_finger_even_while_the_game_is_paused() -> void:
	_set_gut_layer_visible(false)
	assert_eq(_hud.size, _hud.get_parent_control().size, "the layer covers the screen, so its panels sit where they are drawn")
	_law.ring_phone()
	await _frames(2)
	await _tap(_hud._phone_buttons.get_child(1))
	assert_eq(_law.phone, LawSession.Phone.IN_CALL, "the answer button")
	_law._end_call()

	_law.camera_notices.append("red_light")
	_session.request_exit()
	await get_tree().process_frame
	assert_true(_hud._card.visible)
	var gas := _session.hud._gas
	await _tap(gas)
	assert_eq(gas.value, 0.0, "the card covers the pedals")
	await _tap(_hud._card_learn)
	assert_true(_hud._card_lesson.visible, "'learn the correct behaviour' works while paused")
	await _tap(_hud._card_next)
	assert_false(_hud._card.visible)
	assert_true(_hud._summary.visible)
	var centre := _hud._summary.size * 0.5
	var panel: Control = _hud._summary.get_child(0)
	assert_almost_eq(panel.position.x + panel.size.x * 0.5, centre.x, 2.0, "the summary is centred on the screen")


# --- بداية جديدة والخروج -----------------------------------------------------------

func test_restart_begins_a_new_drive_with_the_same_record() -> void:
	_law.pending.append("no_seatbelt")
	_law.camera_notices.append("red_light")
	_session.request_restart()
	assert_eq(_endings[0].reason, LawSession.REASON_RESTART)
	_hud._next_card()
	_hud.summary_closed.emit(LawSession.REASON_RESTART)
	await _frames(5)
	assert_false(_law.ended)
	assert_eq(_law.pending, [] as Array[String])
	assert_eq(_law.camera_notices, [] as Array[String])
	assert_eq(_law.record.entries.size(), 2, "what was seen before the restart stays on the record")
	assert_false(_hud._summary.visible)
	assert_false(get_tree().paused)


func test_leaving_at_once_skips_the_summary() -> void:
	# في اللعبة تنتقل الواجهة إلى القائمة الرئيسية عند هذه الإشارة. هنا نكتفي برصدها.
	_hud.summary_closed.disconnect(_session.hud._on_summary_closed)
	watch_signals(_hud)
	_session.request_exit()
	assert_signal_emitted_with_parameters(_hud, "summary_closed", [LawSession.REASON_EXIT])
	assert_false(_hud._summary.visible)


# --- صدم ماشٍ ---------------------------------------------------------------------

## صاحب المشروع: «إذا اصطدمت السيارة بالشخص تمرّ من خلاله ولا يسقط. يجب أن يسقط ويحضر الإسعاف وتُسجَّل مخالفة».
func test_hitting_a_pedestrian_knocks_him_down_brings_the_ambulance_and_is_recorded() -> void:
	var lane := _lane(2, 0, "w", "in", 1)
	var driver := _driver(lane, ["e", "e"], 5.0)
	# ماشٍ واقف في المسار أمام السيارة. السائق الآلي لا يُخبَر به.
	var walker := PedestrianSim.Walker.new()
	# على طريق السيارة نفسه: المقطع الثاني من مسارها.
	var ahead: LaneSegment = driver.route[4]
	var spot: Vector2 = ahead.position_at(ahead.length * 0.5)
	walker.points = [spot, spot + Vector2(0, 0.01)]
	walker.legs = [PedestrianSim.SIDEWALK]
	walker.position = spot
	walker.frozen = 9999.0
	_map.walkers.walkers.append(walker)
	var struck: Array = []
	_map.pedestrian_struck.connect(func(_who: PedestrianSim.Walker, kmh: float) -> void: struck.append(kmh))
	await _drive(driver, 30.0, func() -> bool: return walker.down)
	assert_true(walker.down, "he fell")
	assert_eq(struck.size(), 1)
	assert_true(_law.struck_pedestrian())
	assert_eq(_law.accident.get("kind"), "pedestrian", "the accident procedure starts")
	assert_eq(_law.issued.size(), 1, "and it is on the record at once, no officer needed")
	assert_eq(str(_law.issued[0].rule.id), "struck_pedestrian")
	assert_eq(str(_law.issued[0].violation.id), "reckless_driving", "under the legal record for negligent driving")
	# اللاعب يقف ويكمل الإجراءات، ويطلب النجدة: الإسعاف يحضر.
	driver.pulling_over = true
	_session.car.input.throttle = 0.0
	_session.car.input.brake = 1.0
	for i in 60 * 6:
		_session.car.input.brake = 1.0
		_session.car.input.throttle = 0.0
		await get_tree().physics_frame
	assert_true(_law.accident.stopped)
	_session.car.controls.hazards = true
	assert_true(_law.accident_action("triangle"))
	assert_false(_law.ambulance.active)
	assert_true(_law.accident_action("help"))
	assert_true(_law.ambulance.active, "calling for help brings the ambulance")
	assert_false(_law.ended, "the drive waits for it")
	var gone := false
	for i in 60 * 60:
		await get_tree().physics_frame
		if _law.ended:
			gone = true
			break
	assert_true(gone, "once he is taken to hospital the drive ends")
	assert_true(walker.gone)
	assert_eq(str(_endings[0].reason), LawSession.REASON_STRUCK)
	assert_ne(tr("SUMMARY_TITLE_STRUCK_PEDESTRIAN"), "SUMMARY_TITLE_STRUCK_PEDESTRIAN")


func test_driving_off_after_hitting_a_pedestrian_is_leaving_the_scene() -> void:
	var lane := _lane(2, 0, "w", "in", 1)
	var driver := _driver(lane, ["e", "e", "e"], 5.0)
	var walker := PedestrianSim.Walker.new()
	# على طريق السيارة نفسه: المقطع الثاني من مسارها.
	var ahead: LaneSegment = driver.route[4]
	var spot: Vector2 = ahead.position_at(ahead.length * 0.5)
	walker.points = [spot, spot + Vector2(0, 0.01)]
	walker.legs = [PedestrianSim.SIDEWALK]
	walker.position = spot
	walker.frozen = 9999.0
	_map.walkers.walkers.append(walker)
	await _drive(driver, 40.0, func() -> bool: return _law.ended)
	assert_true(walker.down)
	assert_true(_law.ended, "he kept driving")
	assert_eq(str(_endings[0].reason), LawSession.REASON_LEFT_ACCIDENT)
