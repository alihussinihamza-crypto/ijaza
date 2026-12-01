extends GutTest
## مناورات الساحة منطقاً خالصاً: اللفّة وخطوط التوقف والبدء على الرمبة والانعطاف إلى الممر بالإشارة (YardCourse)،
## والمواقف الثلاثة (ParkingJudge على مواقف الساحة): كل مناورة تُعدّ حين تُنفَّذ صحيحة، ولا تُعدّ حين تُخطأ.
## حدود الرمبة من data/exam.json (تعليمات الاختبار كما زوّدها صاحب المشروع): وقوف من 3 إلى 30 ثانية، ورجوع 75 سم على الأكثر.

const STEP := 1.0 / 30.0
const HALF_LENGTH := 2.1
const CAR := Vector2(1.75, 4.2)

var _layout: Dictionary
var _course: YardCourse
var _limits: Dictionary


func before_each() -> void:
	_layout = ContentDB.get_doc("training_yard")
	var hill := {}
	for ramp: Dictionary in _layout.ramps:
		if ramp.id == _layout.course.hill:
			hill = ramp
	_limits = ExamSession.yard_limits()
	_course = YardCourse.new(_layout.course, hill, _limits)


func _point(s: float) -> Vector2:
	s = fposmod(s, _course.length)
	for i in _course.points.size():
		var end := _course.cumulative[i + 1] if i + 1 < _course.points.size() else _course.length
		if s <= end:
			var a := _course.points[i]
			var b := _course.points[(i + 1) % _course.points.size()]
			return a.lerp(b, (s - _course.cumulative[i]) / maxf(end - _course.cumulative[i], 0.0001))
	return _course.points[0]


## يقود «سيارة» على خط الوسط من s إلى s + distance بسرعة ثابتة (سالبة للرجوع).
func _drive(from: float, distance: float, speed: float, facing: float = 1.0, indicator: int = 0, engine_ok: bool = true) -> float:
	var s := from
	var travelled := 0.0
	while travelled < absf(distance):
		var step := absf(speed) * STEP
		s += step * signf(distance)
		travelled += step
		var forward := _course.tangent_at(fposmod(s, _course.length)) * facing
		_course.observe(_point(s), forward, speed, STEP, HALF_LENGTH, indicator, engine_ok)
	return s


func _wait(s: float, seconds: float, engine_ok: bool = true) -> void:
	for i in int(round(seconds / STEP)):
		_course.observe(_point(s), _course.tangent_at(fposmod(s, _course.length)), 0.0, STEP, HALF_LENGTH, 0, engine_ok)


func _line_s(line_id: String) -> float:
	for line: Dictionary in _course.stop_lines:
		if line.id == line_id:
			return float(line.s)
	return -1.0


func test_a_lap_the_way_of_the_arrows_counts_and_one_driven_backwards_does_not() -> void:
	var s := _drive(10.0, _course.length - 0.5, 4.0)
	assert_eq(_course.laps, 0, "not yet round")
	_drive(s, 1.0, 4.0)
	assert_eq(_course.laps, 1)
	var wrong := YardCourse.new(_layout.course)
	_course = wrong
	_drive(10.0, -(_course.length + 5.0), 4.0, -1.0)
	assert_eq(_course.laps, 0, "round the wrong way is no lap")


func test_a_full_stop_before_a_stop_line_is_counted_and_rolling_over_it_is_not() -> void:
	var line := _line_s("north_west")
	# المقدمة تقف قبل الخط بنصف متر.
	var s := _drive(line - 20.0, 20.0 - HALF_LENGTH - 0.5, 4.0)
	_wait(s, 1.0)
	_drive(s, 6.0, 3.0)
	assert_eq(_course.stop_lines_stopped, 1)
	assert_eq(_course.stop_lines_run, 0)
	var west := _line_s("west")
	_drive(west - 15.0, 20.0, 2.0)
	assert_eq(_course.stop_lines_run, 1, "slowing down is not stopping")
	assert_eq(_course.stop_lines_stopped, 1)


func test_stopping_far_before_the_line_is_not_a_stop_at_it() -> void:
	var line := _line_s("west")
	var s := _drive(line - 13.0, 13.0 - HALF_LENGTH - 8.0, 3.0)
	_wait(s, 2.0)
	_drive(s, 12.0, 3.0)
	assert_eq(_course.stop_lines_run, 1)


func test_the_ramp_limits_come_from_the_supplied_test_instructions() -> void:
	assert_eq(float(_limits.ramp_stop_min_s), 3.0)
	assert_eq(float(_limits.ramp_stop_max_s), 30.0)
	assert_eq(float(_limits.ramp_rollback_max_m), 0.75)
	assert_eq(str(_limits.source.ar), "تعليمات الاختبار العملي كما زوّدها صاحب المشروع")
	assert_eq(_course.stop_min_s, 3.0)
	assert_eq(_course.rollback_max_m, 0.75)


## يصعد إلى منتصف السفح، ويقف seconds، ثم يرجع back متراً (إن طُلب) وينطلق صاعداً.
func _ramp_start(seconds: float, back: float = 0.0, engine_ok: bool = true) -> void:
	var on_slope := _course.hill_from + 2.0
	var s := _drive(on_slope - 10.0, 10.0, 3.0)
	_wait(s, seconds, engine_ok)
	if back > 0.0:
		s = _drive(s, -back, -0.6, 1.0, 0, engine_ok)
	_drive(s, 4.0, 2.0)


func test_a_stop_of_three_to_thirty_seconds_without_rolling_back_is_a_hill_start() -> void:
	_ramp_start(3.5)
	assert_eq(_course.hill_attempts, 1)
	assert_eq(_course.hill_starts, 1)
	assert_eq(_course.rolled_back, 0)
	var facts := _course.facts()
	assert_almost_eq(float(facts.hill_stop_s), 3.5, 0.05, "the stop is measured from the full stop to moving off")
	assert_almost_eq(float(facts.hill_rollback_m), 0.0, 0.01)
	assert_eq(int(facts.hill_stalls), 0)


func test_a_stop_shorter_than_three_seconds_is_measured_and_is_no_hill_start() -> void:
	watch_signals(_course)
	_ramp_start(2.0)
	assert_eq(_course.hill_attempts, 1, "it did stop and move off")
	assert_eq(_course.hill_starts, 0, "but for two seconds, not three")
	assert_almost_eq(float(_course.facts().hill_stop_s), 2.0, 0.05)
	assert_signal_emitted(_course, "hill_attempt_finished")
	assert_false(bool(_course.last_attempt.good))


func test_a_stop_longer_than_thirty_seconds_shows_while_it_lasts_and_is_no_hill_start() -> void:
	var on_slope := _course.hill_from + 2.0
	var s := _drive(on_slope - 10.0, 10.0, 3.0)
	_wait(s, 30.5)
	assert_gt(float(_course.facts().hill_stop_s), 30.0, "the stop is measured while the car stands: the exam can end it at once")
	_drive(s, 4.0, 2.0)
	assert_eq(_course.hill_attempts, 1)
	assert_eq(_course.hill_starts, 0)


func test_rolling_back_up_to_seventy_five_centimetres_passes_and_more_does_not() -> void:
	_ramp_start(3.5, 0.6)
	assert_eq(_course.hill_starts, 1, "60 cm back is within the limit")
	assert_eq(_course.rolled_back, 0)
	assert_almost_eq(float(_course.facts().hill_rollback_m), 0.6, 0.06, "measured along the ramp from the stop point")
	_ramp_start(3.5, 1.0)
	assert_eq(_course.hill_attempts, 2)
	assert_eq(_course.hill_starts, 1, "a metre back is no hill start")
	assert_eq(_course.rolled_back, 1, "and it is counted")
	assert_almost_eq(float(_course.facts().hill_rollback_m), 1.0, 0.06)


func test_the_roll_back_shows_while_the_car_is_still_rolling() -> void:
	var on_slope := _course.hill_from + 2.0
	var s := _drive(on_slope - 10.0, 10.0, 3.0)
	_wait(s, 3.5)
	_drive(s, -0.9, -0.6)
	assert_eq(_course.hill_attempts, 0, "not moved off yet")
	assert_gt(float(_course.facts().hill_rollback_m), 0.75, "the exam sees the limit passed at once")


func test_creeping_back_too_slowly_to_count_as_moving_is_still_a_roll_back() -> void:
	var on_slope := _course.hill_from + 2.0
	var s := _drive(on_slope - 10.0, 10.0, 3.0)
	_wait(s, 3.5)
	# أبطأ من حد «الوقوف» (0.15 م/ث): يبدو واقفاً لكنه يرجع.
	s = _drive(s, -0.9, -0.1)
	_drive(s, 4.0, 2.0)
	assert_eq(_course.rolled_back, 1)
	assert_eq(_course.hill_starts, 0)


func test_a_stall_while_moving_off_the_ramp_is_counted_and_is_no_hill_start() -> void:
	_ramp_start(3.5, 0.2, false)
	assert_eq(_course.hill_stalls, 1)
	assert_eq(_course.hill_starts, 0)
	assert_true(bool(_course.last_attempt.stalled))


func test_driving_over_the_ramp_or_stopping_before_it_is_no_attempt() -> void:
	_drive(_course.hill_from - 5.0, 20.0, 3.0)
	assert_eq(_course.hill_attempts, 0, "driving over it without stopping")
	var s := _drive(_course.hill_from - 12.0, 9.0, 3.0)
	_wait(s, 4.0)
	_drive(s, 10.0, 2.0)
	assert_eq(_course.hill_attempts, 0, "a stop on the flat before the ramp")
	assert_eq(_course.hill_starts, 0)


func test_a_jump_forgets_the_last_attempt() -> void:
	_ramp_start(3.5, 1.0)
	assert_gt(float(_course.facts().hill_rollback_m), 0.75)
	_course.forget()
	assert_eq(float(_course.facts().hill_rollback_m), 0.0, "a restarted exam does not inherit the last roll back")


# --- الانعطاف إلى الممر ---------------------------------------------------------

## يقود على المسار حتى فتحة الممر، ثم يخرج منها إلى اليسار (نحو الساحة الداخلية) بالإشارة أو بدونها.
func _turn_in(indicator: int) -> void:
	var entry := float(_course.entries[0].s)
	var s := _drive(entry - 15.0, 15.0, 3.0, 1.0, indicator)
	var tangent := _course.tangent_at(s)
	var left := Vector2(tangent.y, -tangent.x)
	for i in 40:
		_course.observe(_point(s) + left * (0.15 * i), tangent.lerp(left, 0.7).normalized(), 2.0, STEP, HALF_LENGTH, indicator)


func test_the_corridor_opening_is_on_the_left_of_the_west_side() -> void:
	assert_eq(_course.entries.size(), 1)
	var entry := _course.entries[0]
	assert_eq(int(entry.side), 1, "a left turn")
	var tangent := _course.tangent_at(float(entry.s))
	assert_gt(tangent.dot(Vector2(0, -1)), 0.95, "the west side runs south")
	assert_lt(_course.project(_point(float(entry.s))).y, 0.01)


func test_turning_into_the_corridor_with_the_left_signal_is_signalled() -> void:
	_turn_in(1)
	assert_eq(_course.corridor_turns, 1)
	assert_eq(_course.corridor_turns_unsignalled, 0)


func test_turning_into_the_corridor_without_a_signal_or_with_the_wrong_one_is_counted() -> void:
	_turn_in(0)
	assert_eq(_course.corridor_turns, 1)
	assert_eq(_course.corridor_turns_unsignalled, 1)
	_course.forget()
	_turn_in(-1)
	assert_eq(_course.corridor_turns, 2)
	assert_eq(_course.corridor_turns_unsignalled, 2, "the right signal is the wrong one")


func test_leaving_the_ring_elsewhere_is_no_turn_into_the_corridor() -> void:
	var tangent := _course.tangent_at(20.0)
	var left := Vector2(tangent.y, -tangent.x)
	var s := _drive(5.0, 15.0, 3.0)
	for i in 40:
		_course.observe(_point(s) + left * (0.15 * i), tangent, 2.0, STEP, HALF_LENGTH)
	assert_eq(_course.corridor_turns, 0)


func test_leaving_the_ring_or_a_jump_breaks_the_lap() -> void:
	var s := _drive(10.0, _course.length * 0.5, 4.0)
	_course.forget()
	_drive(s, _course.length * 0.6, 4.0)
	assert_eq(_course.laps, 0, "after a rescue the lap starts again")
	_course.observe(Vector2(0.0, 0.0), Vector2(0, 1), 3.0, STEP, HALF_LENGTH)
	assert_eq(_course.facts().laps, 0)


# --- المواقف ------------------------------------------------------------------------

func _bay(bay_id: String) -> Dictionary:
	for bay: Dictionary in _layout.bays:
		if bay.id == bay_id:
			return bay
	return {}


func _judge(bay_id: String, offset: Vector2, heading_deg: float) -> ParkingJudge.Status:
	var bay := _bay(bay_id)
	var centre := Vector2(bay.center[0], bay.center[1]) + offset
	return ParkingJudge.judge(bay, centre, deg_to_rad(heading_deg), CAR, 0.0, true).status


func test_reversing_into_the_t_counts_and_driving_in_forwards_does_not() -> void:
	assert_eq(_judge("reverse", Vector2.ZERO, 0.0), ParkingJudge.Status.PARKED, "reversed in: the nose faces out of the stem, north")
	assert_eq(_judge("reverse", Vector2.ZERO, 180.0), ParkingJudge.Status.INSIDE, "driven in nose first: not the manoeuvre")
	assert_eq(_judge("reverse", Vector2(0, 3.0), 0.0), ParkingJudge.Status.OUTSIDE, "stopped across the mouth line")


func test_the_box_takes_a_car_parallel_to_its_white_lines_and_not_across_them() -> void:
	assert_eq(_judge("parallel", Vector2.ZERO, -90.0), ParkingJudge.Status.PARKED)
	assert_eq(_judge("parallel", Vector2.ZERO, 90.0), ParkingJudge.Status.PARKED, "either way round")
	assert_eq(_judge("parallel", Vector2.ZERO, 0.0), ParkingJudge.Status.OUTSIDE, "across the box sticks out of it")
	assert_eq(_judge("parallel", Vector2(0, -1.2), -90.0), ParkingJudge.Status.OUTSIDE, "a wheel over the white line")


func test_the_perpendicular_bay_takes_a_car_square_in_it() -> void:
	assert_eq(_judge("perpendicular", Vector2.ZERO, 0.0), ParkingJudge.Status.PARKED)
	assert_eq(_judge("perpendicular", Vector2.ZERO, 180.0), ParkingJudge.Status.PARKED)
	assert_eq(_judge("perpendicular", Vector2(-3.2, 0), 0.0), ParkingJudge.Status.OUTSIDE, "the next bay along is not this one")
	assert_eq(_judge("perpendicular", Vector2.ZERO, 35.0), ParkingJudge.Status.OUTSIDE, "askew across the lines")
