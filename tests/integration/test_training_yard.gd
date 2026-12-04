extends GutTest
## ساحة التدريب المنقولة عن ساحة الاختبار الحقيقية: المنحدر يُصعد ويوقف عليه، والسيارة تُنقَذ عليه،
## ولفّة نظيفة بالسيارة الحقيقية لا تُسقط قمعاً، وكل مناورة تُعدّ حين تُنفَّذ صحيحة ولا تُعدّ حين تُخطأ.

const SESSION_SCENE := "res://scenes/world/driving_session.tscn"
const RECORD := "user://test_training_yard_record.json"
const PROGRESS := "user://test_training_yard_academy.json"
const YardDriver := preload("res://tests/support/yard_driver.gd")
const SETTLE_FRAMES := 45

var _saved: Dictionary = {}
var _layout: Dictionary
var _yard: TrainingYard
var _car: PlayerCar


func before_all() -> void:
	_saved = {"record": DriverRecord.save_path, "progress": AcademyProgress.save_path, "map": GameSettings.value("game/map")}
	DriverRecord.save_path = RECORD
	AcademyProgress.save_path = PROGRESS
	_layout = ContentDB.get_doc("training_yard")


func before_each() -> void:
	_yard = null
	SaveSystem.set_setting("game/vehicle", "")
	SaveSystem.set_setting(DrivingSession.MISSION_SETTING, "")
	SaveSystem.set_setting(ExamProctor.SETTING, "")


func after_all() -> void:
	for path: String in [RECORD, PROGRESS]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	DriverRecord.save_path = _saved.record
	AcademyProgress.save_path = _saved.progress
	SaveSystem.set_setting("game/map", _saved.map)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


## الساحة وحدها وسيارة المدرسة عليها عند s من خط وسط المسار.
func _yard_with_car(s: float) -> void:
	_yard = TrainingYard.new()
	add_child_autofree(_yard)
	_yard.setup(_layout)
	_car = PlayerCar.create(ContentDB.find_record("vehicles", "hatchback_auto"))
	add_child_autofree(_car)
	_car.global_transform = _pose_on_ring(s)
	_car.controls.handbrake = false
	_yard.attach_player(_car)


func _pose_on_ring(s: float) -> Transform3D:
	var course := YardCourse.new(_layout.course)
	var driver_path: YardDriver = YardDriver.new(null, _layout.course)
	var point: Vector2 = driver_path._point_at(fposmod(s, course.length))
	var ahead: Vector2 = driver_path._point_at(fposmod(s + 1.0, course.length))
	var tangent := (ahead - point).normalized()
	var height := _yard.height_at(point.x, point.y) if _yard != null else 0.0
	return Transform3D(Basis(Vector3.UP, atan2(tangent.x, tangent.y)), Vector3(point.x, height + 0.05, point.y))


## هندسة المسار ومعها المنحدر، كما تبنيها الساحة.
func _course() -> YardCourse:
	var hill := {}
	for ramp: Dictionary in _layout.ramps:
		if ramp.id == _layout.course.hill:
			hill = ramp
	return YardCourse.new(_layout.course, hill)


func _hill(course: YardCourse) -> Dictionary:
	return {"from": course.hill_from - YardCourse.HILL_FROM, "to": course.hill_to}


func _ramp() -> Dictionary:
	return _yard.ramp(str(_layout.course.hill))


# --- التخطيط ----------------------------------------------------------------------

func test_the_layout_keeps_the_measured_proportions() -> void:
	var size: Array = _layout.size
	assert_between(float(size[0]), 40.0, 50.0, "the walled yard is about 44 m wide, as measured on the drone frame")
	assert_between(float(size[1]), 30.0, 36.0)
	var course := YardCourse.new(_layout.course)
	assert_between(course.length, 100.0, 140.0, "one lap of the ring")
	assert_eq(course.stop_lines.size(), 2, "two white stop lines across the ring")
	assert_eq(_layout.walls.size(), 4)
	var ids: Array = []
	for bay: Dictionary in _layout.bays:
		ids.append(bay.id)
	assert_eq(ids.size(), 3)
	for id: String in ["parallel", "reverse", "perpendicular"]:
		assert_has(ids, id)
	var spawn := Vector2(_layout.spawn.position[0], _layout.spawn.position[1])
	assert_lt(course.project(spawn).y, 0.3, "the car starts on the ring")
	var tangent := course.tangent_at(course.project(spawn).x)
	var facing := Basis(Vector3.UP, deg_to_rad(float(_layout.spawn.heading_deg))).z
	assert_gt(tangent.dot(Vector2(facing.x, facing.z)), 0.95, "facing the way of the arrows")


func test_no_cone_stands_on_the_lane_or_inside_a_bay() -> void:
	var course := YardCourse.new(_layout.course)
	var half := float(_layout.course.lane_width) * 0.5
	for group: Dictionary in _layout.cone_groups:
		for position: Array in group.positions:
			var point := Vector2(position[0], position[1])
			assert_gt(course.project(point).y, half - 0.12, "%s cone at %s is on the lane edge, not in the lane" % [group.id, position])
			for bay: Dictionary in _layout.bays:
				var local := ParkingJudge.to_local(point - Vector2(bay.center[0], bay.center[1]), deg_to_rad(bay.heading_deg))
				assert_false(absf(local.x) < bay.size[0] * 0.5 - 0.2 and absf(local.y) < bay.size[1] * 0.5 - 0.2,
					"cone at %s stands inside %s" % [position, bay.id])


# --- المنحدر ----------------------------------------------------------------------

func test_the_car_climbs_and_descends_the_ramp_under_its_own_power() -> void:
	var course := _course()
	var hill := _hill(course)
	_yard_with_car(hill.from - 9.0)
	watch_signals(_car)
	var driver: YardDriver = YardDriver.new(_car, _layout.course)
	driver.cruise = 3.0
	await _frames(SETTLE_FRAMES)
	driver.prepare()
	var ramp := _ramp()
	var total := float(ramp.up) + float(ramp.top) + float(ramp.down)
	driver.distance_limit = 9.0 + total + 6.0
	var highest := 0.0
	var lowest_wheels := 4
	var frames := 0
	while not driver.finished and frames < 60 * 40:
		driver.step(1.0 / 60.0)
		await get_tree().physics_frame
		highest = maxf(highest, _car.global_position.y)
		frames += 1
	gut.p("ramp %.2f m high, %.1f m long: the car reached %.2f m, crossed in %.1f s" % [ramp.height, total, highest, frames / 60.0])
	assert_lt(frames, 60 * 40, "the car crosses the whole ramp")
	assert_almost_eq(highest, float(ramp.height), 0.2, "it climbs to the top")
	assert_signal_not_emitted(_car, "crashed")
	assert_eq(_car.damage, 0.0, "no bottoming out, no kerb strike")
	assert_true(_car.is_upright())
	assert_eq(_car.wheels_on_ground(), 4)
	assert_lt(_car.global_position.y, 0.2, "it came down the far side")
	assert_eq(_yard.cones.knocked_count(), 0)


func test_a_stop_on_the_ramp_and_a_start_without_rolling_back_is_a_hill_start() -> void:
	var course := _course()
	var hill := _hill(course)
	_yard_with_car(hill.from - 8.0)
	var driver: YardDriver = YardDriver.new(_car, _layout.course)
	driver.cruise = 2.5
	driver.stop_at(hill.from + 3.5, 4.0)
	await _frames(SETTLE_FRAMES)
	driver.prepare()
	driver.distance_limit = 8.0 + 3.5 + 8.0
	var frames := 0
	while not driver.finished and frames < 60 * 40:
		driver.step(1.0 / 60.0)
		await get_tree().physics_frame
		frames += 1
	assert_eq(_yard.course.hill_starts, 1, "stopped on the slope, then moved off uphill")
	assert_eq(_yard.course.rolled_back, 0)


## ما يفعله الناقل الأوتوماتيك على السفح حين تُرفع القدم عن الفرامل في D (يُطبع للتقرير).
func test_releasing_the_brake_on_the_slope_in_drive_is_reported_and_judged() -> void:
	var course := _course()
	var hill := _hill(course)
	_yard_with_car(hill.from - 8.0)
	var driver: YardDriver = YardDriver.new(_car, _layout.course)
	driver.cruise = 2.5
	# في منتصف السفح، حيث أشدّه.
	driver.stop_at(hill.from + float(_ramp().up) * 0.5, 1.5)
	await _frames(SETTLE_FRAMES)
	driver.prepare()
	var frames := 0
	while driver._stop < 1 and frames < 60 * 30:
		driver.step(1.0 / 60.0)
		await get_tree().physics_frame
		frames += 1
	assert_eq(driver._stop, 1, "the car stopped on the slope")
	# القدم ترتفع عن الفرامل ولا تضغط الوقود: ثلاث ثوانٍ.
	var slope := rad_to_deg(acos(_car.global_basis.y.dot(Vector3.UP)))
	_car.input.brake = 0.0
	_car.input.throttle = 0.0
	var held_at := course.project(Vector2(_car.global_position.x, _car.global_position.z)).x
	var low := 0.0
	for i in 180:
		await get_tree().physics_frame
		var now := course.project(Vector2(_car.global_position.x, _car.global_position.z)).x
		low = minf(low, course.delta_s(now, held_at))
	var moved := course.delta_s(course.project(Vector2(_car.global_position.x, _car.global_position.z)).x, held_at)
	gut.p("brake released on the %.1f-degree slope in D: rolled back at most %.2f m, %.2f m after 3 s" % [
		slope, -low, moved])
	assert_gt(-low, _yard.course.rollback_max_m, "with the foot off both pedals the automatic rolls back past the 75 cm limit")
	# فرامل اليد تمسك السيارة على السفح.
	_car.input.brake = 1.0
	await _frames(60)
	_car.controls.handbrake = true
	_car.input.brake = 0.0
	await _frames(30)
	var at := _car.global_position
	await _frames(120)
	assert_lt(_car.global_position.distance_to(at), 0.05, "the parking brake holds the car on the ramp")


## وقوف تام في منتصف السفح (أشدّه) بالفرامل أربع ثوانٍ، ثم كما يفعل المتعلم: يرفع قدمه عن الفرامل،
## وبعد delay ثانية (انتقال القدم) يضغط الوقود throttle. بفرامل اليد: تُسحب قبل رفع القدم وتُحرَّر مع الوقود.
## يعيد المحاولة كما قاستها الساحة.
func _ramp_move_off(delay: float, throttle: float, handbrake: bool = false) -> Dictionary:
	var course := _course()
	var hill := _hill(course)
	_yard_with_car(hill.from - 8.0)
	var driver: YardDriver = YardDriver.new(_car, _layout.course)
	driver.cruise = 2.5
	driver.stop_at(hill.from + float(_ramp().up) * 0.5, 999.0)
	await _frames(SETTLE_FRAMES)
	driver.prepare()
	var frames := 0
	while driver._held < 4.0 and frames < 60 * 30:
		driver.step(1.0 / 60.0)
		await get_tree().physics_frame
		frames += 1
	if handbrake:
		_car.controls.handbrake = true
		await _frames(10)
	_car.input.brake = 0.0
	_car.input.throttle = 0.0
	await _frames(roundi(delay * 60.0))
	_car.input.throttle = throttle
	if handbrake:
		_car.controls.handbrake = false
	for i in 60 * 5:
		await get_tree().physics_frame
		if _yard.course.hill_attempts > 0:
			break
	_car.input.throttle = 0.0
	_car.input.brake = 1.0
	return _yard.course.last_attempt


func test_moving_the_foot_from_brake_to_accelerator_in_a_third_of_a_second_rolls_back_well_under_75_cm() -> void:
	var attempt := await _ramp_move_off(0.3, 0.5)
	gut.p("brake -> accelerator in 0.3 s on the steepest part of the ramp: stopped %.1f s, rolled back %.2f m" % [attempt.stop_s, attempt.rollback_m])
	assert_false(attempt.is_empty(), "it moved off")
	assert_lt(float(attempt.rollback_m), 0.75 * 0.5, "a normal foot change is fair: well inside the limit")
	assert_true(bool(attempt.good), "a correct start on the ramp")


func test_the_gas_curve_keeps_the_hill_start_fair_for_a_finger_at_mid_pedal() -> void:
	# الواجهة ترسل الوقود بعد منحناه (القرار 372): إصبع في منتصف الدواسة يطلب ثلثها. القياس الذي يحكم على الرجوع
	# (75 سم) يبقى عادلاً لمن ينقل قدمه في ثلث ثانية ويضغط نصف الدواسة (القرار 381).
	var throttle := PedalControl.response(0.5, DrivingHud.GAS_CURVE)
	var attempt := await _ramp_move_off(0.3, throttle)
	gut.p("brake -> mid-pedal (%.2f after the curve) in 0.3 s: rolled back %.2f m" % [throttle, float(attempt.get("rollback_m", -1.0))])
	assert_false(attempt.is_empty(), "it moved off")
	assert_lt(float(attempt.rollback_m), 0.75 * 0.5, "well inside the limit")
	assert_true(bool(attempt.good))


func test_a_slow_foot_change_is_reported() -> void:
	var attempt := await _ramp_move_off(1.0, 0.5)
	gut.p("brake -> accelerator in 1.0 s: rolled back %.2f m" % attempt.rollback_m)
	assert_false(attempt.is_empty())
	assert_gt(float(attempt.rollback_m), 0.11, "the longer the foot is off both pedals, the further back")


func test_a_foot_off_both_pedals_for_a_second_and_a_half_rolls_back_past_the_limit() -> void:
	var attempt := await _ramp_move_off(1.5, 0.5)
	gut.p("brake -> accelerator in 1.5 s: rolled back %.2f m" % float(attempt.get("rollback_m", -1.0)))
	assert_gt(float(attempt.get("rollback_m", 0.0)), 0.75, "this is what the 75 cm rule catches")
	assert_false(bool(attempt.get("good", true)))


func test_the_parking_brake_method_does_not_roll_back() -> void:
	var attempt := await _ramp_move_off(0.5, 0.5, true)
	gut.p("parking brake held, foot off the brake for 0.5 s, then accelerator and release: rolled back %.2f m" % attempt.rollback_m)
	assert_lt(float(attempt.rollback_m), 0.1)
	assert_true(bool(attempt.good))


func test_cutting_the_corners_is_caught_on_the_yellow_line() -> void:
	var course := _course()
	var ramp: Dictionary = _layout.ramps[0]
	_yard_with_car(course.hill_to + float(ramp.down) + 1.5)
	var driver: YardDriver = YardDriver.new(_car, _layout.course)
	# يتبع نقطة بعيدة على خط الوسط: يقطع الزوايا كما يفعل من يستعجل المنعطف.
	driver.lookahead = 9.0
	driver.cruise = 3.0
	await _frames(SETTLE_FRAMES)
	driver.prepare()
	driver.distance_limit = 30.0
	var frames := 0
	while not driver.finished and frames < 60 * 30:
		driver.step(1.0 / 60.0)
		await get_tree().physics_frame
		frames += 1
	gut.p("cutting the corners: %d touches, last at %s" % [_yard.boundaries.touches, _yard.boundaries.last_touch])
	assert_gt(int(_yard.course_facts().lines_touched), 0, "a wheel over the inner yellow line")


func test_driving_up_the_ramp_from_its_side_is_stopped_by_the_kerb() -> void:
	var course := _course()
	var hill := _hill(course)
	_yard_with_car(hill.from + 5.0)
	var ramp := _ramp()
	var pose: Transform3D = _yard.pose_at(ramp.start, ramp.heading_deg)
	# من الساحة الداخلية، عمودياً على المنحدر عند منتصف سفحه.
	var side := pose * Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(float(ramp.width) * 0.5 + 6.0, 0.05, float(ramp.up) * 0.5))
	_car.place_at(side)
	_car.drivetrain.selector = Drivetrain.Selector.NEUTRAL
	await _frames(SETTLE_FRAMES)
	_car.linear_velocity = _car.global_basis.z * 3.0
	await _frames(240)
	assert_true(_car.is_upright(), "the sloped side and kerb stop it instead of tipping it")
	assert_lt(_car.global_position.y, 0.3, "it never gets onto the ramp")


# --- في جلسة القيادة ------------------------------------------------------------

func _session() -> DrivingSession:
	SaveSystem.set_setting("game/map", "training_yard")
	var session: DrivingSession = load(SESSION_SCENE).instantiate()
	add_child_autofree(session)
	session.hud.set_process(false)
	await _frames(10)
	return session


func test_a_clean_lap_knocks_no_cone_and_every_manoeuvre_on_the_ring_is_counted() -> void:
	var session := await _session()
	var yard := session.yard as TrainingYard
	var car := session.car
	var driver: YardDriver = YardDriver.new(car, yard.layout.course)
	var course := yard.course
	# بترتيب ما يلقاه من البداية: المنحدر، ثم خط التوقف الشمالي الغربي، ثم الغربي.
	driver.stop_at(course.hill_from + 3.5, 4.0)
	driver.stop_before_line("north_west")
	driver.stop_before_line("west")
	driver.prepare()
	var frames := 0
	while course.laps < 1 and frames < 60 * 150:
		driver.step(1.0 / 60.0)
		await get_tree().physics_frame
		frames += 1
	var facts := session.mission_facts()
	gut.p("clean lap: %.0f s, %s" % [frames / 60.0, str({"laps": facts.laps, "stopped": facts.stop_lines_stopped,
		"run": facts.stop_lines_run, "hill": facts.hill_starts, "rolled": facts.rolled_back, "cones": facts.cones_knocked})])
	assert_eq(int(facts.laps), 1, "one full lap the way of the arrows")
	assert_eq(int(facts.cones_knocked), 0, "no cone knocked over")
	assert_eq(int(facts.collisions), 0, "nothing hit")
	assert_eq(int(facts.stop_lines_stopped), 2, "a full stop before both stop lines")
	assert_eq(int(facts.stop_lines_run), 0)
	assert_eq(int(facts.hill_starts), 1)
	assert_eq(int(facts.rolled_back), 0)
	assert_eq(int(facts.lines_touched), 0, "no wheel touched the yellow line all the way round")


func test_rolling_over_a_stop_line_is_counted_and_reversing_is_no_lap() -> void:
	var session := await _session()
	var yard := session.yard as TrainingYard
	var car := session.car
	var course := yard.course
	var north_west := 0.0
	for line: Dictionary in course.stop_lines:
		if line.id == "north_west":
			north_west = float(line.s)
	_yard = yard
	car.place_at(_pose_on_ring(north_west - 10.0))
	var driver: YardDriver = YardDriver.new(car, yard.layout.course)
	driver.prepare()
	driver.distance_limit = 14.0
	var frames := 0
	while not driver.finished and frames < 60 * 30:
		driver.step(1.0 / 60.0)
		await get_tree().physics_frame
		frames += 1
	assert_eq(int(session.mission_facts().stop_lines_run), 1, "crossed the line without stopping")
	assert_eq(int(session.mission_facts().stop_lines_stopped), 0)
	# الرجوع على المسار لا يعدّ لفّة ولا عبوراً.
	car.drivetrain.selector = Drivetrain.Selector.REVERSE
	car.input.brake = 0.0
	car.input.throttle = 0.3
	await _frames(240)
	car.input.throttle = 0.0
	assert_eq(int(session.mission_facts().stop_lines_run), 1)
	assert_eq(int(session.mission_facts().laps), 0)


func test_the_rescue_button_works_on_the_ramp() -> void:
	var session := await _session()
	var yard := session.yard as TrainingYard
	var car := session.car
	var course := yard.course
	_yard = yard
	car.place_at(_pose_on_ring(course.hill_from - 6.0))
	var driver: YardDriver = YardDriver.new(car, yard.layout.course)
	driver.cruise = 3.0
	driver.prepare()
	var ramp := _ramp()
	driver.distance_limit = 6.0 + float(ramp.up) + float(ramp.top) * 0.5
	var frames := 0
	while not driver.finished and frames < 60 * 30:
		driver.step(1.0 / 60.0)
		await get_tree().physics_frame
		frames += 1
	assert_gt(car.global_position.y, 0.3, "the car is up on the ramp")
	watch_signals(car)
	session.recover_car()
	await _frames(90)
	assert_true(car.is_upright(), "rescued onto a pose on the slope, it settles upright")
	assert_eq(car.wheels_on_ground(), 4)
	assert_signal_not_emitted(car, "crashed")
	assert_false(session.stuck)
	assert_eq(int(session.mission_facts().cones_knocked), 0)


# --- مهمة الوحدة 2 على الرمبة: الشرط نفسه الذي يقيسه الاختبار ---------------------------

## جلسة بمهمة الوحدة 2 وقد بلغت خطوة الرمبة، والسيارة قبل المنحدر.
func _unit_two_at_the_ramp() -> DrivingSession:
	SaveSystem.set_setting(DrivingSession.MISSION_SETTING, "m_unit_2")
	var session := await _session()
	var mission := session.mission
	assert_not_null(mission)
	for i in mission.steps().size():
		if str(mission.steps()[i].id) == "hill":
			mission.index = i
	mission._base = {}
	_yard = session.yard as TrainingYard
	session.car.place_at(_pose_on_ring(_yard.course.hill_from - 8.0))
	await _frames(SETTLE_FRAMES)
	return session


func _drive_the_ramp(session: DrivingSession, hold: float) -> Array:
	var said: Array = []
	session.toast.connect(func(text: String) -> void: said.append(text))
	var driver: YardDriver = YardDriver.new(session.car, _yard.layout.course)
	driver.cruise = 2.5
	driver.stop_at(_yard.course.hill_from + 3.5, hold)
	driver.prepare()
	driver.distance_limit = 8.0 + 3.5 + 6.0
	var frames := 0
	while not driver.finished and frames < 60 * 40:
		driver.step(1.0 / 60.0)
		await get_tree().physics_frame
		frames += 1
	return said


func test_unit_two_teaches_the_ramp_rule_and_a_four_second_stop_passes_it() -> void:
	var session := await _unit_two_at_the_ramp()
	var text := str(session.mission.current().text.ar)
	for words: String in ["3 ثوانٍ", "30", "75 سم", "«فرامل»", "«وقود»", "«فرامل يد»"]:
		assert_string_contains(text, words, "the hill step teaches the test's ramp rule")
	var said := await _drive_the_ramp(session, 4.0)
	assert_ne(str(session.mission.current().get("id", "")), "hill", "the step is done")
	assert_string_contains(str(said.back()), "انطلاق صحيح", "the instructor says what was measured: %s" % str(said))


func test_unit_two_does_not_accept_a_stop_shorter_than_three_seconds_and_says_why() -> void:
	var session := await _unit_two_at_the_ramp()
	var said := await _drive_the_ramp(session, 1.5)
	assert_eq(str(session.mission.current().get("id", "")), "hill", "the same check as the exam: not done")
	assert_eq(_yard.course.hill_attempts, 1)
	assert_string_contains(str(said.back()), "على الأقل", "and the instructor says why: %s" % str(said))
