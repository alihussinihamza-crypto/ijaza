extends GutTest
## محرك القواعد: لكل مخالفة اختبار يثبت كشفها، واختبار يثبت أنها لا تُكشف خطأً.

const STEP := 1.0 / 30.0
const KMH := 1.0 / 3.6

var _network: RoadNetwork
var _engine: RuleEngine
var _time := 0.0


func before_each() -> void:
	_network = RoadNetwork.new()
	_network.build(ContentDB.get_doc("residential"), ContentDB.get_doc("road_pieces"))
	_engine = RuleEngine.new(ContentDB.get_doc("rules"))
	_time = 100.0


func _lane(row: int, col: int, arm: String, direction: String, index: int = 0) -> LaneSegment:
	return _network.tiles[Vector2i(row, col)].arms[arm][direction][index]


func _connector(row: int, col: int, from_arm: String, to_arm: String, lane: int = 0) -> LaneSegment:
	for connector: LaneSegment in (_network.tiles[Vector2i(row, col)].junction as RoadJunction).connectors:
		if connector.arm == from_arm and connector.lane_index == lane and connector.next[0].arm == to_arm:
			return connector
	return null


func _lights() -> SignalController:
	return (_network.tiles[Vector2i(2, 3)].junction as RoadJunction).lights


## لقطة لسيارة على مسار، متجهة مع اتجاهه. side: إزاحة نحو يمين المسار بالمتر.
func _on(lane: LaneSegment, s: float, speed: float = 0.0, side: float = 0.0) -> DrivingObservation:
	var o := DrivingObservation.new()
	var along := lane.direction_at(s)
	o.network = _network
	o.lane = lane
	o.lane_s = s
	o.lane_lateral = absf(side)
	o.heading = along
	o.velocity = along * speed
	o.position = lane.position_at(s) + RoadNetwork.right_of(along) * side
	o.delta = STEP
	return o


func _feed(o: DrivingObservation) -> void:
	o.time = _time
	_engine.observe(o)
	_time += STEP


func _hold(o: DrivingObservation, seconds: float) -> void:
	for i in int(seconds / STEP):
		_feed(o)


## يسير بمركز السيارة على سلسلة مسارات بسرعة ثابتة. tweak يعدّل كل لقطة.
func _travel(lanes: Array, speed: float, tweak: Callable = Callable(), from_s: float = 0.0) -> void:
	var s := from_s
	for lane: LaneSegment in lanes:
		while s < lane.length:
			var o := _on(lane, s, speed)
			if tweak.is_valid():
				tweak.call(o)
			_feed(o)
			s += speed * STEP
		s -= lane.length


func _count(rule_id: String) -> int:
	return _engine.detected.count(rule_id)


func _vehicle(position: Vector2, velocity: Vector2, id: int = 1) -> Dictionary:
	return {"id": id, "position": position, "velocity": velocity, "length": 4.4}


# --- الإشارة الضوئية ---------------------------------------------------------

func test_crossing_the_stop_line_on_red_is_detected() -> void:
	assert_eq(_lights().state_for("n"), SignalController.State.RED)
	_travel([_lane(2, 3, "n", "in"), _connector(2, 3, "n", "s")], 8.0)
	assert_eq(_count("red_light"), 1)


func test_green_yellow_and_stopping_at_the_line_are_not_violations() -> void:
	_travel([_lane(2, 3, "w", "in", 1), _connector(2, 3, "w", "e", 1)], 8.0)
	assert_eq(_count("red_light"), 0, "the main street is green")
	while _lights().state_for("w") != SignalController.State.YELLOW:
		_lights().advance(0.1)
	_travel([_lane(2, 3, "w", "in", 1), _connector(2, 3, "w", "e", 1)], 8.0)
	assert_eq(_count("red_light"), 0, "crossing on yellow is not running a red light")
	var lane := _lane(2, 3, "n", "in")
	_lights().time = 0.0
	_travel([lane], 4.0, Callable(), 0.0)
	_engine.detected.clear()
	_hold(_on(lane, lane.stop_s - 2.5, 0.0), 2.0)
	assert_eq(_count("red_light"), 0, "waiting behind the line on red is correct")


## الأوتوماتيك يزحف في D: لاعب رفع إصبعه عن الفرامل ليلمس زراً لم يقرر تجاوز الإشارة.
func test_creeping_over_the_line_on_red_is_a_remark_until_the_driver_goes_on() -> void:
	var lane := _lane(2, 3, "n", "in")
	assert_eq(_lights().state_for("n"), SignalController.State.RED)
	_travel([lane], 1.4, func(o: DrivingObservation) -> void: o.throttle = 0.0, lane.stop_s - 6.0)
	assert_eq(_count("red_light"), 0, "the car crept, nobody drove it")
	assert_has(_engine.notes, "crept_over_line", "the instructor says so")
	var driven := _on(lane, lane.length - 0.3, 1.4)
	driven.throttle = 0.4
	_hold(driven, 0.2)
	assert_eq(_count("red_light"), 1, "pressing the accelerator past a red line is running the light")


func test_creeping_on_into_the_junction_on_red_is_running_the_light() -> void:
	var lane := _lane(2, 3, "n", "in")
	_travel([lane, _connector(2, 3, "n", "s")], 1.4, func(o: DrivingObservation) -> void: o.throttle = 0.0, lane.stop_s - 6.0)
	assert_eq(_count("red_light"), 1, "letting the car creep into the junction is no excuse")


func test_a_car_that_crept_and_then_waited_for_green_is_not_fined() -> void:
	var lane := _lane(2, 3, "n", "in")
	_travel([lane], 1.4, func(o: DrivingObservation) -> void: o.throttle = 0.0, lane.stop_s - 6.0)
	assert_has(_engine.notes, "crept_over_line")
	var waiting := _on(lane, lane.length - 0.5, 0.0)
	while _lights().state_for("n") != SignalController.State.GREEN:
		_lights().advance(0.1)
		_feed(waiting)
	var going := _on(lane, lane.length - 0.3, 3.0)
	going.throttle = 0.6
	_hold(going, 0.5)
	assert_eq(_count("red_light"), 0)


# --- السرعة ------------------------------------------------------------------

func test_speeding_is_warned_first_and_detected_after_four_seconds_over_the_limit() -> void:
	var lane := _lane(2, 0, "w", "in", 0)
	_hold(_on(lane, 5.0, 70.0 * KMH), 0.3)
	assert_eq(_engine.notes, [] as Array[String], "a blink over the limit is not remarked on")
	_hold(_on(lane, 5.0, 70.0 * KMH), 0.6)
	assert_eq(_engine.notes, ["over_speed_limit"] as Array[String], "the instructor warns within a second")
	_hold(_on(lane, 5.0, 70.0 * KMH), 2.6)
	assert_eq(_count("speeding"), 0, "three and a half seconds: still time to slow down")
	_hold(_on(lane, 5.0, 70.0 * KMH), 1.0)
	assert_eq(_count("speeding"), 1, "70 on a 60 road")
	_hold(_on(lane, 5.0, 70.0 * KMH), 5.0)
	assert_eq(_count("speeding"), 1, "one violation per episode")
	_hold(_on(lane, 5.0, 50.0 * KMH), 4.0)
	_hold(_on(lane, 5.0, 70.0 * KMH), 4.5)
	assert_eq(_count("speeding"), 2, "slowing down and speeding again is a new violation")


func test_slowing_down_after_the_warning_avoids_the_violation() -> void:
	var lane := _lane(1, 1, "n", "in")
	_hold(_on(lane, 5.0, 50.0 * KMH), 3.0)
	_hold(_on(lane, 5.0, 28.0 * KMH), 6.0)
	assert_eq(_engine.detected, [] as Array[String])
	assert_has(_engine.notes, "over_speed_limit")


func test_small_or_brief_excess_is_not_speeding() -> void:
	var lane := _lane(1, 1, "n", "in")
	_hold(_on(lane, 5.0, 33.0 * KMH), 6.0)
	assert_eq(_count("speeding"), 0, "33 on a 30 road is inside the tolerance")
	_hold(_on(lane, 5.0, 45.0 * KMH), 1.0)
	_hold(_on(lane, 5.0, 28.0 * KMH), 1.0)
	assert_eq(_count("speeding"), 0, "one second over is not enough")
	var off_road := _on(lane, 5.0, 90.0 * KMH)
	off_road.lane = null
	_hold(off_road, 5.0)
	assert_eq(_count("speeding"), 0, "no limit where there is no road")


func test_the_limit_inside_a_junction_is_the_road_you_came_from() -> void:
	var turn := _connector(2, 3, "w", "n")
	assert_almost_eq(turn.posted_limit / KMH, 60.0, 0.01)
	_hold(_on(turn, 4.0, 50.0 * KMH), 4.0)
	assert_eq(_count("speeding"), 0, "50 while turning off a 60 road is not speeding")


func test_reckless_driving_by_speed_and_by_hard_collision() -> void:
	var lane := _lane(1, 1, "n", "in")
	_hold(_on(lane, 5.0, 65.0 * KMH), 2.0)
	assert_eq(_count("reckless_driving"), 0, "two seconds: a moment's lapse is not reckless driving yet")
	_hold(_on(lane, 5.0, 65.0 * KMH), 1.0)
	assert_eq(_count("reckless_driving"), 1, "35 over the limit for three seconds")
	_engine.report_collision(_on(lane, 5.0), 50.0)
	assert_eq(_count("reckless_driving"), 2, "a collision at 50 km/h")
	_engine.report_collision(_on(lane, 5.0), 20.0)
	assert_eq(_count("reckless_driving"), 2, "a bump at 20 km/h is not reckless driving")


# --- عكس الاتجاه --------------------------------------------------------------

func test_driving_against_the_lane_is_detected_after_twenty_metres() -> void:
	var lane := _lane(2, 0, "w", "in", 0)
	var o := _on(lane, 12.0, 0.0)
	o.velocity = -lane.direction_at(12.0) * 8.0
	o.heading = -lane.direction_at(12.0)
	_hold(o, 2.0)
	assert_eq(_count("wrong_way"), 0, "16 metres so far")
	_hold(o, 1.0)
	assert_eq(_count("wrong_way"), 1)


func test_reversing_a_little_and_driving_with_the_lane_are_not_wrong_way() -> void:
	var lane := _lane(1, 1, "n", "in")
	var reversing := _on(lane, 10.0, 0.0)
	reversing.velocity = -lane.direction_at(10.0) * 2.5
	_hold(reversing, 4.0)
	assert_eq(_count("wrong_way"), 0, "ten metres in reverse to park")
	_hold(_on(lane, 5.0, 8.0), 10.0)
	assert_eq(_count("wrong_way"), 0)


# --- الهاتف والحزام -----------------------------------------------------------

func test_answering_the_phone_while_moving_is_detected_once_per_call() -> void:
	var o := _on(_lane(1, 1, "n", "in"), 5.0, 6.0)
	o.phone_in_use = true
	_hold(o, 3.0)
	assert_eq(_count("phone_use"), 1)
	o.phone_in_use = false
	_hold(o, 1.0)
	o.phone_in_use = true
	_hold(o, 1.0)
	assert_eq(_count("phone_use"), 2, "a second call is a second violation")


func test_answering_the_phone_while_stopped_is_fine() -> void:
	var o := _on(_lane(1, 1, "n", "in"), 5.0, 0.0, 3.3)
	o.phone_in_use = true
	o.handbrake = true
	_hold(o, 5.0)
	assert_eq(_count("phone_use"), 0)


func test_driving_unbelted_is_detected_and_belted_or_crawling_is_not() -> void:
	var o := _on(_lane(1, 1, "n", "in"), 5.0, 5.0)
	o.seatbelt = false
	_hold(o, 2.0)
	assert_eq(_count("no_seatbelt"), 0, "not yet three seconds")
	_hold(o, 2.0)
	assert_eq(_count("no_seatbelt"), 1)
	_hold(o, 5.0)
	assert_eq(_count("no_seatbelt"), 1, "reported once")
	_engine.detected.clear()
	var crawling := _on(_lane(1, 1, "n", "in"), 5.0, 2.0)
	crawling.seatbelt = false
	_hold(crawling, 6.0)
	assert_eq(_count("no_seatbelt"), 0, "below 10 km/h")
	_hold(_on(_lane(1, 1, "n", "in"), 5.0, 9.0), 6.0)
	assert_eq(_count("no_seatbelt"), 0, "belt fastened")


# --- الاستدارة ----------------------------------------------------------------

func test_turning_round_inside_the_signalled_crossing_is_detected() -> void:
	var center: Vector2 = _network.tiles[Vector2i(2, 3)].center
	var east := _on(_lane(2, 3, "w", "in", 0), 10.0, 5.0)
	_hold(east, 0.5)
	var west := _on(_lane(2, 3, "w", "out", 0), 3.0, 5.0)
	assert_lt(east.heading.dot(west.heading), -0.9, "the two lanes face opposite ways")
	assert_eq(_network.cell_at(center), _network.cell_at(west.position))
	_hold(west, 0.5)
	assert_eq(_count("illegal_u_turn"), 1)


func test_u_turn_at_a_median_opening_and_reversing_are_allowed() -> void:
	_hold(_on(_lane(2, 2, "w", "in", 0), 10.0, 5.0), 0.5)
	_hold(_on(_lane(2, 2, "w", "out", 0), 3.0, 5.0), 0.5)
	assert_eq(_count("illegal_u_turn"), 0, "the opening is there for U-turns")
	var lane := _lane(2, 3, "w", "in", 0)
	_hold(_on(lane, 10.0, 5.0), 0.5)
	var reversing := _on(lane, 9.0, 0.0)
	reversing.velocity = -lane.direction_at(9.0) * 3.0
	_hold(reversing, 0.5)
	assert_eq(_count("illegal_u_turn"), 0, "backing up does not turn the car round")


# --- الخروج من فرعي إلى رئيسي -------------------------------------------------

func test_rolling_out_of_a_side_street_without_stopping_is_detected() -> void:
	_travel([_lane(2, 1, "n", "in"), _connector(2, 1, "n", "w")], 3.0)
	assert_eq(_count("no_stop_minor_to_major"), 1)


func test_stopping_at_the_line_first_is_correct_and_main_road_needs_no_stop() -> void:
	var lane := _lane(2, 1, "n", "in")
	var s := 0.0
	while s < lane.stop_s - 2.2:
		_feed(_on(lane, s, 3.0))
		s += 3.0 * STEP
	_hold(_on(lane, s, 0.0), 1.0)
	_travel([lane, _connector(2, 1, "n", "w")], 3.0, Callable(), s)
	assert_eq(_count("no_stop_minor_to_major"), 0)
	_travel([_lane(2, 1, "w", "in", 1), _connector(2, 1, "w", "e", 1)], 12.0)
	assert_eq(_count("no_stop_minor_to_major"), 0, "the main road has priority")


# --- الوقوف -------------------------------------------------------------------

## يقف وفرامل اليد مسحوبة، بعد أن كان يسير (الوقوف حيث بدأت القيادة لا يُحكم عليه).
func _park(o: DrivingObservation, seconds: float = 5.0) -> void:
	_engine._has_driven = true
	o.handbrake = true
	_hold(o, seconds)


func test_sitting_where_the_drive_begins_is_not_parking_or_blocking() -> void:
	# اللاعب يبدأ في المسار وفرامل اليد مسحوبة، ويأخذ وقته في فحص ما قبل الانطلاق.
	var start := _on(_lane(1, 1, "n", "in"), 3.0)
	start.handbrake = true
	start.vehicles = _queue_behind(start, 3)
	_hold(start, 40.0)
	assert_eq(_engine.detected, [] as Array[String], "he has not driven yet")
	_hold(_on(_lane(1, 1, "n", "in"), 5.0, 6.0), 1.0)
	var later := _on(_lane(1, 1, "n", "in"), 9.0)
	later.handbrake = true
	_hold(later, 5.0)
	assert_eq(_count("illegal_parking"), 1, "after driving, parking in the lane counts")


func test_parking_in_a_traffic_lane_is_detected() -> void:
	_park(_on(_lane(1, 1, "n", "in"), 3.0))
	assert_eq(_count("illegal_parking"), 1)
	_park(_on(_lane(1, 1, "n", "in"), 3.0), 20.0)
	assert_eq(_count("illegal_parking"), 1, "one violation per stop")


func test_parking_in_the_parking_strip_or_merely_waiting_is_fine() -> void:
	_park(_on(_lane(1, 1, "n", "out"), 8.0, 0.0, 2.7))
	assert_eq(_count("illegal_parking"), 0, "the strip beside the lane is for parking")
	var waiting := _on(_lane(1, 1, "n", "in"), 3.0)
	_hold(waiting, 8.0)
	assert_eq(_count("illegal_parking"), 0, "standing without handbrake, P or engine off is not parking")
	var ordered := _on(_lane(1, 1, "n", "in"), 3.0)
	ordered.stop_is_required = true
	_park(ordered)
	assert_eq(_count("illegal_parking"), 0, "stopped by the traffic officer")


func test_staying_where_the_officer_stopped_you_is_not_judged_after_he_leaves() -> void:
	var lane := _lane(1, 1, "n", "in")
	_hold(_on(lane, 1.0, 6.0), 1.0)
	var ordered := _on(lane, 3.0)
	ordered.stop_is_required = true
	_park(ordered, 20.0)
	_park(_on(lane, 3.0), 15.0)
	assert_eq(_engine.detected, [] as Array[String], "the same stop, with the officer gone")
	_hold(_on(lane, 5.0, 6.0), 2.0)
	_park(_on(lane, 9.0), 6.0)
	assert_eq(_count("illegal_parking"), 1, "driving on and parking in the lane again is a new stop")


func test_parking_on_a_crossing_or_inside_a_junction_is_detected() -> void:
	var crossing: Dictionary = _network.crossings[0]
	var on_zebra := DrivingObservation.new()
	on_zebra.network = _network
	on_zebra.position = crossing.center
	on_zebra.delta = STEP
	_park(on_zebra)
	assert_eq(_count("illegal_parking"), 1, "on the pedestrian crossing")
	_engine = RuleEngine.new(ContentDB.get_doc("rules"))
	_park(_on(_connector(2, 3, "w", "e", 1), 6.0))
	assert_eq(_count("illegal_parking"), 1, "inside the junction")


func test_parking_in_the_lane_close_to_a_junction_is_its_own_violation() -> void:
	var lane := _lane(2, 3, "w", "in", 1)
	assert_eq(_lights().state_for("w"), SignalController.State.GREEN)
	_park(_on(lane, lane.length - 12.0))
	assert_eq(_count("stopping_right_of_junction"), 1)
	assert_eq(_count("illegal_parking"), 0)


func test_pulling_the_handbrake_while_waiting_at_a_red_light_is_not_parking() -> void:
	var lane := _lane(2, 3, "n", "in")
	assert_eq(_lights().state_for("n"), SignalController.State.RED)
	_park(_on(lane, lane.stop_s - 2.5))
	assert_eq(_engine.detected, [] as Array[String], "handbrake or P at a red light is how a learner rests his foot")
	# الإشارة تخضرّ وهو ما زال واقفاً: الآن يُحكم على وقوفه.
	while _lights().state_for("n") != SignalController.State.GREEN:
		_lights().advance(0.1)
	_park(_on(lane, lane.stop_s - 2.5))
	assert_eq(_engine.detected, [] as Array[String], "five seconds into the green: still time to release the handbrake and go")
	_park(_on(lane, lane.stop_s - 2.5), 12.0)
	assert_gt(_engine.detected.size(), 0, "staying parked on green is judged")


func test_a_stalled_engine_is_not_parking() -> void:
	var lane := _lane(2, 3, "w", "in", 1)
	var o := _on(lane, lane.length - 12.0)
	o.engine_running = false
	_engine._has_driven = true
	_hold(o, 8.0)
	assert_eq(_engine.detected, [] as Array[String])


func test_the_limit_inside_a_junction_is_the_limit_of_the_road_you_came_from() -> void:
	# على الرئيسي بسرعة 55 والحد 60، ثم داخل الصندوق أقرب مسار وصلة من الفرعي (حدّها 30).
	_hold(_on(_lane(2, 3, "w", "in", 1), 10.0, 55.0 * KMH), 0.5)
	_hold(_on(_connector(2, 3, "n", "s"), 5.0, 55.0 * KMH), 2.0)
	assert_eq(_engine.notes, [] as Array[String], "crossing a junction on the main road is not speeding")



# --- المشاة -------------------------------------------------------------------

func _crossing_of(row: int, col: int, arm: String) -> Dictionary:
	for crossing: Dictionary in _network.crossings:
		if crossing.cell == Vector2i(row, col) and crossing.arm == arm:
			return crossing
	return {}


func test_driving_onto_a_crossing_with_a_pedestrian_on_it_is_detected() -> void:
	var crossing := _crossing_of(1, 3, "s")
	var lane := _lane(1, 3, "s", "out")
	var walker: Vector2 = (crossing.center as Vector2) - (crossing.across as Vector2) * 2.0
	_travel([lane], 6.0, func(o: DrivingObservation) -> void: o.walkers = [walker])
	assert_eq(_count("pedestrian_priority"), 1)


func test_an_empty_crossing_or_a_pedestrian_elsewhere_is_no_violation() -> void:
	var lane := _lane(1, 3, "s", "out")
	_travel([lane], 6.0)
	assert_eq(_count("pedestrian_priority"), 0, "nobody on the crossing")
	var other: Vector2 = _crossing_of(2, 3, "n").center
	_travel([lane], 6.0, func(o: DrivingObservation) -> void: o.walkers = [other])
	assert_eq(_count("pedestrian_priority"), 0, "the pedestrian is on a different crossing")


func test_a_pedestrian_on_the_far_carriageway_of_a_divided_road_is_not_in_your_way() -> void:
	var crossing := _crossing_of(2, 3, "w")
	var lane := _lane(2, 3, "w", "in", 1)
	var mine := lane.position_at(lane.stop_s)
	var across: Vector2 = crossing.across
	var far_side: Vector2 = (crossing.center as Vector2) - across * signf((mine - (crossing.center as Vector2)).dot(across)) * 6.0
	assert_gt(absf((far_side - mine).dot(across)), 7.5)
	_travel([lane, _connector(2, 3, "w", "e", 1)], 6.0, func(o: DrivingObservation) -> void: o.walkers = [far_side])
	assert_eq(_count("pedestrian_priority"), 0, "beyond the median, 12 m away")
	var refuge: Vector2 = crossing.center
	_travel([lane, _connector(2, 3, "w", "e", 1)], 6.0, func(o: DrivingObservation) -> void: o.walkers = [refuge])
	assert_eq(_count("pedestrian_priority"), 1, "on the median, about to step into your carriageway")


# --- الضوء العالي --------------------------------------------------------------

func test_high_beam_at_night_with_a_vehicle_ahead_is_detected() -> void:
	var o := _on(_lane(2, 0, "w", "in", 0), 5.0, 10.0)
	o.night = true
	o.high_beam = true
	o.vehicles = [_vehicle(o.position + o.heading * 60.0, -o.heading * 10.0)]
	_hold(o, 3.0)
	assert_eq(_count("high_beam"), 1)


func test_high_beam_is_fine_by_day_on_an_empty_road_or_when_dipped() -> void:
	var o := _on(_lane(2, 0, "w", "in", 0), 5.0, 10.0)
	o.high_beam = true
	o.vehicles = [_vehicle(o.position + o.heading * 60.0, -o.heading * 10.0)]
	_hold(o, 4.0)
	assert_eq(_count("high_beam"), 0, "daytime")
	o.night = true
	o.vehicles = [_vehicle(o.position - o.heading * 30.0, o.heading * 10.0)]
	_hold(o, 4.0)
	assert_eq(_count("high_beam"), 0, "the only vehicle is behind")
	o.high_beam = false
	o.vehicles = [_vehicle(o.position + o.heading * 60.0, -o.heading * 10.0)]
	_hold(o, 4.0)
	assert_eq(_count("high_beam"), 0, "low beam")


# --- الاجتياز من اليمين ---------------------------------------------------------

## يمرّ اللاعب بجانب مركبة أبطأ. side موجب = عن يمينها.
## pulls_out: يبدأ خلفها في خطها ثم يخرج إلى جانبها. وإلا فهو في مسار مجاور من البداية.
func _overtake(side: float, their_speed: float, pulls_out: bool = true) -> void:
	var lane := _lane(2, 0, "w", "in", 0)
	var along := lane.direction_at(1.0)
	var them_start := lane.position_at(1.0) + along * 10.0
	var me_start := lane.position_at(1.0)
	for i in int(5.0 / STEP):
		var elapsed := i * STEP
		var o := DrivingObservation.new()
		var shift := side * (minf(elapsed / 0.5, 1.0) if pulls_out else 1.0)
		o.network = _network
		o.delta = STEP
		o.heading = along
		o.velocity = along * 12.0
		o.position = me_start + along * 12.0 * elapsed + RoadNetwork.right_of(along) * shift
		o.vehicles = [_vehicle(them_start + along * their_speed * elapsed, along * their_speed)]
		_feed(o)


func test_passing_a_moving_vehicle_on_its_right_is_detected() -> void:
	_overtake(3.5, 6.0)
	assert_eq(_count("overtaking_from_right"), 1)


func test_passing_on_the_left_or_passing_a_parked_car_is_fine() -> void:
	_overtake(-3.5, 6.0)
	assert_eq(_count("overtaking_from_right"), 0, "overtaking on the left")
	_overtake(3.5, 0.0)
	assert_eq(_count("overtaking_from_right"), 0, "a parked car is not being overtaken")
	_overtake(3.5, 6.0, false)
	assert_eq(_count("overtaking_from_right"), 0, "keeping to the right lane past slower traffic on the left is not overtaking")


# --- الإشارة -------------------------------------------------------------------

func test_turning_at_a_junction_without_the_indicator_is_detected() -> void:
	_travel([_lane(2, 3, "w", "in", 0), _connector(2, 3, "w", "n"), _lane(2, 3, "n", "out")], 6.0)
	assert_eq(_count("no_signal"), 1)


func test_signalling_the_turn_or_going_straight_needs_nothing_more() -> void:
	var left := func(o: DrivingObservation) -> void: o.indicator = 1
	_travel([_lane(2, 3, "w", "in", 0), _connector(2, 3, "w", "n"), _lane(2, 3, "n", "out")], 6.0, left)
	assert_eq(_count("no_signal"), 0, "left indicator on for the left turn")
	_travel([_lane(2, 3, "w", "in", 1), _connector(2, 3, "w", "e", 1), _lane(2, 3, "e", "out", 1)], 6.0)
	assert_eq(_count("no_signal"), 0, "straight on needs no indicator")
	_travel([_lane(0, 1, "s", "in"), _connector(0, 1, "s", "e"), _lane(0, 1, "e", "out")], 6.0)
	assert_eq(_count("no_signal"), 0, "following a bend in the road is not a turn")


func test_the_wrong_indicator_does_not_count() -> void:
	var right := func(o: DrivingObservation) -> void: o.indicator = -1
	_travel([_lane(2, 3, "w", "in", 0), _connector(2, 3, "w", "n"), _lane(2, 3, "n", "out")], 6.0, right)
	assert_eq(_count("no_signal"), 1, "right indicator for a left turn")


func test_pulling_over_needs_a_right_signal() -> void:
	var lane := _lane(1, 1, "n", "out")
	_hold(_on(lane, 4.0, 6.0), 1.0)
	_park(_on(lane, 8.0, 0.0, 2.7))
	assert_eq(_count("no_signal"), 1, "pulled over without signalling")
	_engine = RuleEngine.new(ContentDB.get_doc("rules"))
	var signalling := _on(lane, 4.0, 6.0)
	signalling.indicator = -1
	_hold(signalling, 1.0)
	_park(_on(lane, 8.0, 0.0, 2.7))
	assert_eq(_count("no_signal"), 0, "signalled right before stopping")


# --- التحرك من الوقوف والازدحام --------------------------------------------------

func test_moving_off_in_front_of_an_approaching_vehicle_is_detected() -> void:
	var lane := _lane(1, 1, "n", "out")
	var parked := _on(lane, 8.0, 0.0, 2.7)
	parked.stop_is_required = true
	_park(parked, 4.0)
	var moving := _on(lane, 8.5, 2.0, 1.5)
	moving.vehicles = [_vehicle(lane.position_at(8.5) - moving.heading * 14.0, moving.heading * 8.0)]
	_hold(moving, 0.2)
	assert_eq(_count("moving_off_unsafely"), 1)


func test_moving_off_with_a_clear_road_is_fine() -> void:
	var lane := _lane(1, 1, "n", "out")
	var parked := _on(lane, 8.0, 0.0, 2.7)
	parked.stop_is_required = true
	_park(parked, 4.0)
	var moving := _on(lane, 8.5, 2.0, 1.5)
	moving.vehicles = [_vehicle(lane.position_at(8.5) - moving.heading * 45.0, moving.heading * 8.0)]
	_hold(moving, 0.2)
	assert_eq(_count("moving_off_unsafely"), 0, "the nearest vehicle is 45 m back")
	_park(parked, 4.0)
	moving.vehicles = [_vehicle(lane.position_at(8.5) + moving.heading * 14.0, moving.heading * 8.0)]
	_hold(moving, 0.2)
	assert_eq(_count("moving_off_unsafely"), 0, "a vehicle ahead is not a threat from behind")


func _queue_behind(o: DrivingObservation, count: int) -> Array:
	var queue: Array = []
	for i in count:
		queue.append(_vehicle(o.position - o.heading * (7.0 + 6.0 * i), Vector2.ZERO, i + 1))
	return queue


func test_standing_in_the_lane_with_a_queue_behind_is_detected() -> void:
	_engine._has_driven = true
	var o := _on(_lane(2, 0, "w", "in", 0), 6.0)
	o.vehicles = _queue_behind(o, 2)
	_hold(o, 19.0)
	assert_eq(_count("causing_congestion"), 0, "not yet twenty seconds")
	_hold(o, 2.0)
	assert_eq(_count("causing_congestion"), 1)


func test_waiting_for_a_red_light_or_behind_traffic_is_not_congestion() -> void:
	var red := _on(_lane(2, 3, "n", "in"), 6.0)
	assert_eq(_lights().state_for("n"), SignalController.State.RED)
	red.vehicles = _queue_behind(red, 3)
	_hold(red, 20.5)
	assert_eq(_count("causing_congestion"), 0, "waiting at a red light")
	var queued := _on(_lane(2, 0, "w", "in", 0), 6.0)
	queued.vehicles = _queue_behind(queued, 3) + [_vehicle(queued.position + queued.heading * 7.0, Vector2.ZERO, 9)]
	_hold(queued, 25.0)
	assert_eq(_count("causing_congestion"), 0, "stuck behind another vehicle")
	var alone := _on(_lane(2, 0, "w", "in", 0), 6.0)
	alone.vehicles = _queue_behind(alone, 1)
	_hold(alone, 25.0)
	assert_eq(_count("causing_congestion"), 0, "one car behind is not a queue")
	var turning := _on(_lane(2, 1, "w", "in", 0), 8.0)
	turning.indicator = 1
	turning.vehicles = _queue_behind(turning, 3)
	_hold(turning, 25.0)
	assert_eq(_count("causing_congestion"), 0, "signalling and waiting for a gap to turn left")


# --- ملاحظات المدرّب -----------------------------------------------------------

func test_instructor_notes_for_tailgating_and_harsh_braking_are_not_violations() -> void:
	var o := _on(_lane(2, 0, "w", "in", 0), 5.0, 12.0)
	o.vehicles = [_vehicle(o.position + o.heading * 9.0, o.heading * 12.0)]
	_hold(o, 3.0)
	assert_has(_engine.notes, "tailgating")
	_hold(o, 5.0)
	assert_eq(_engine.notes.count("tailgating"), 1, "the instructor does not nag: one note per half minute")
	var braking := _on(_lane(2, 0, "w", "in", 0), 5.0, 10.0)
	braking.braking = 7.5
	_feed(braking)
	assert_has(_engine.notes, "harsh_braking")
	assert_eq(_engine.detected.size(), 0, "notes are not fines")


func test_a_safe_gap_and_gentle_braking_earn_no_note() -> void:
	var o := _on(_lane(2, 0, "w", "in", 0), 5.0, 12.0)
	o.vehicles = [_vehicle(o.position + o.heading * 30.0, o.heading * 12.0)]
	o.braking = 3.0
	_hold(o, 6.0)
	assert_eq(_engine.notes.size(), 0)


func test_turning_without_a_mirror_check_earns_a_note_and_checking_avoids_it() -> void:
	var left := func(o: DrivingObservation) -> void: o.indicator = 1
	_travel([_lane(2, 3, "w", "in", 0), _connector(2, 3, "w", "n"), _lane(2, 3, "n", "out")], 6.0, left)
	assert_has(_engine.notes, "no_mirror_check")
	_engine = RuleEngine.new(ContentDB.get_doc("rules"))
	var checked := func(o: DrivingObservation) -> void:
		o.indicator = 1
		o.last_mirror_check = _time - 1.0
	_travel([_lane(2, 3, "w", "in", 0), _connector(2, 3, "w", "n"), _lane(2, 3, "n", "out")], 6.0, checked)
	assert_eq(_engine.notes.size(), 0)


# --- تلميحات المدرّب قبل خط التوقف ------------------------------------------------

func test_the_instructor_warns_once_before_a_main_road_and_before_a_red_light() -> void:
	_travel([_lane(2, 1, "n", "in")], 5.0)
	assert_eq(_engine.hints, ["stop_line_ahead"] as Array[String], "one hint for the approach to the main road")
	assert_eq(_lights().state_for("n"), SignalController.State.RED)
	var lane := _lane(2, 3, "n", "in")
	var s := 0.0
	while s < lane.stop_s - 4.0:
		_feed(_on(lane, s, 5.0))
		s += 5.0 * STEP
	assert_eq(_engine.hints, ["stop_line_ahead", "red_light_ahead"] as Array[String])
	assert_eq(_engine.notes, [] as Array[String], "a hint is not a remark on the driver")


func test_no_hint_on_green_or_on_the_main_road() -> void:
	_travel([_lane(2, 3, "w", "in", 1), _connector(2, 3, "w", "e", 1)], 8.0)
	_travel([_lane(2, 1, "w", "in", 1)], 8.0)
	assert_eq(_engine.hints, [] as Array[String])


func test_driving_on_the_pavement_earns_a_remark() -> void:
	var o := _on(_lane(1, 1, "n", "in"), 5.0, 4.0)
	o.off_road = true
	_hold(o, 0.5)
	assert_eq(_engine.notes, [] as Array[String], "a wheel over the kerb for a moment")
	_hold(o, 0.6)
	assert_eq(_engine.notes, ["on_sidewalk"] as Array[String])
	assert_eq(_engine.detected, [] as Array[String], "a remark, not a fine")


# --- البيانات ------------------------------------------------------------------

func test_every_rule_points_at_a_violation_record_and_explains_itself() -> void:
	var rules := ContentDB.get_doc("rules")
	for rule: Dictionary in rules.records:
		var record := ContentDB.find_record(str(rule.get("violation_doc", "violations")), rule.violation_id)
		assert_false(record.is_empty(), "%s points at a real violation" % rule.id)
		for field in ["definition", "why", "correct"]:
			assert_false(str(rule.get(field, {}).get("ar", "")).is_empty(), "%s.%s in Arabic" % [rule.id, field])
	for entry: Dictionary in rules.notes:
		assert_false(str(entry.text.ar).is_empty())


func test_a_clean_drive_through_the_map_detects_nothing() -> void:
	# قيادة نظيفة: ضمن الحد، على الأخضر، بإشارة ومرآة عند الانعطاف.
	var clean := func(o: DrivingObservation) -> void:
		o.indicator = 1
		o.last_mirror_check = _time - 2.0
	_travel([_lane(2, 0, "w", "in", 1), _connector(2, 0, "w", "e", 1), _lane(2, 0, "e", "out", 1),
		_lane(2, 1, "w", "in", 1), _connector(2, 1, "w", "e", 1), _lane(2, 1, "e", "out", 1)], 14.0)
	_travel([_lane(2, 3, "w", "in", 0), _connector(2, 3, "w", "n"), _lane(2, 3, "n", "out"),
		_lane(1, 3, "s", "in"), _connector(1, 3, "s", "n"), _lane(1, 3, "n", "out")], 7.0, clean)
	assert_eq(_engine.detected, [] as Array[String])
	assert_eq(_engine.notes, [] as Array[String])
