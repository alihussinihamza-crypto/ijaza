class_name RuleEngine
extends RefCounted
## محرك القواعد: يقرأ لقطات القيادة ويكشف المخالفات وأخطاء السلامة. منطق خالص يُختبَر وحده.
## حدود القياس تأتي من data/rules.json، وهي تعريفات اللعبة لما لا يحدده القانون بأرقام.

signal violation(rule_id: String, details: Dictionary)
signal note(note_id: String)
## تلميح من المدرّب قبل موضع يحتاج انتباهاً. ليس خطأً ولا يُسجَّل.
signal hint(hint_id: String)

const KMH := 3.6
## عرض الاقتراب من خط التوقف، وحدّ «في المسار نفسه» لمركبة خلفك.
const APPROACH_LATERAL := 3.4
const SAME_LANE_M := 1.2
## دون هذا الضغط على الوقود تُعدّ السيارة زاحفة وحدها لا مَقودة.
const CREEP_THROTTLE := 0.05
const CROSSING_ACROSS_MARGIN := 0.5

var params: Dictionary = {}
var note_params: Dictionary = {}
## كل ما كُشف، بالترتيب، للاختبارات والسجل.
var detected: Array[String] = []
var notes: Array[String] = []
var hints: Array[String] = []

# حالة كل قاعدة بين اللقطات.
var _approach_lane: LaneSegment
var _approach_front := 0.0
var _approach_signals: Dictionary = {}
var _approach_min_speed := INF
var _approach_mirror := false
## ما أحسن السائق فعله: تعدّه مهمات الأكاديمية.
var legal_crossings := 0
var stops_at_minor := 0
var signalled_turns := 0
## سيطرات مرّ منها كما يجب: بسرعة المشي، وبلا ضوء عالٍ في الليل.
var checkpoints_passed := 0
var _speeding_time := 0.0
var _arm_limit := 0.0
var _rest_since := -INF
var _speeding_reported := false
var _reckless_time := 0.0
var _reckless_reported := false
var _under_limit_time := 0.0
var _wrong_way_distance := 0.0
var _wrong_way_reported := false
var _phone_reported := false
var _heading_marks: Dictionary = {}
var _uturn_reported_at := -INF
var _belt_time := 0.0
var _belt_reported := false
var _parked_time := 0.0
## آخر لحظة كان فيها واقفاً لسبب مشروع (إشارة، دور، صف).
var _waited_until := -INF
## مسار زحفت السيارة فوق خط توقفه والإشارة حمراء، ولم يُحسم أمره بعد.
var _crept_lane: LaneSegment
var _checkpoint_inside := Vector2i(-1, -1)
var _checkpoint_hinted := Vector2i(-1, -1)
var _checkpoint_faulted := false
var _dark_time := 0.0
var _smeared_time := 0.0
var _parking_judged := false
## حيث أُمر اللاعب بالوقوف (رجل مرور أو حادث): الوقوف هناك معذور حتى يبتعد.
var _hinted := ""
var _off_road_time := 0.0
var _excused_at := Vector2.ZERO
var _excused := false
## هل قاد اللاعب منذ وُضعت السيارة في مكانها؟ الوقوف حيث بدأت القيادة ليس وقوفاً اختاره.
var _has_driven := false
var _last_moving_time := -INF
var _last_right_signal := -INF
var _inside_crossing: Dictionary = {}
var _beam_time := 0.0
var _beam_reported := false
var _passing: Dictionary = {}
var _still_time := 0.0
var _congestion_reported := false
var _tailgate_time := 0.0
var _note_times: Dictionary = {}


func _init(rules_doc: Dictionary = {}) -> void:
	for record: Dictionary in rules_doc.get("records", []):
		params[record.id] = record.get("params", {})
	for record: Dictionary in rules_doc.get("notes", []):
		note_params[record.id] = record.get("params", {})


## السيارة نُقلت قفزاً (زر الإنقاذ): ما كان يُتتبَّع من موضعها السابق يُنسى،
## حتى لا تُحسب القفزة عبوراً لخط توقف أو سيراً عكس الاتجاه.
func forget_position() -> void:
	_approach_lane = null
	_approach_front = 0.0
	_approach_signals = {}
	_approach_min_speed = INF
	_approach_mirror = false
	_wrong_way_distance = 0.0
	_heading_marks.clear()
	_inside_crossing.clear()
	_passing.clear()
	_parked_time = 0.0
	_parking_judged = false
	_waited_until = -INF
	_crept_lane = null
	_still_time = 0.0
	_speeding_time = 0.0
	_reckless_time = 0.0
	_has_driven = false


func observe(o: DrivingObservation) -> void:
	if o.speed() > 0.5:
		_rest_since = INF
	elif o.speed() < 0.2 and _rest_since == INF:
		_rest_since = o.time
	if o.speed() > 2.8:
		_has_driven = true
	if o.indicator == -1 or o.hazards:
		_last_right_signal = o.time
	if o.speed() > 2.8:
		_last_moving_time = o.time
	_check_junction_approach(o)
	_check_crept(o)
	_check_speed(o)
	_check_wrong_way(o)
	_check_phone(o)
	_check_u_turn(o)
	_check_seatbelt(o)
	_check_parking(o)
	_check_pedestrians(o)
	_check_high_beam(o)
	_check_overtaking(o)
	_check_congestion(o)
	_check_checkpoint(o)
	_check_notes(o)


## سيارة زحفت فوق خط التوقف والإشارة حمراء: إن أكمل بها صاحبها (ضغط الوقود أو دخل التقاطع) فقد تجاوز الإشارة.
func _check_crept(o: DrivingObservation) -> void:
	if _crept_lane == null:
		return
	var junction := _crept_lane.junction
	if junction == null or junction.lights == null \
			or junction.lights.state_for(_crept_lane.arm) != SignalController.State.RED:
		_crept_lane = null
		return
	if o.throttle >= CREEP_THROTTLE or junction.contains(o.position):
		var arm := _crept_lane.arm
		_crept_lane = null
		_emit("red_light", o, {"arm": arm})


## السيطرة: المدرّب ينبّه قبلها، ويعلّق إن دخلها السائق مسرعاً أو بضوء عالٍ في الليل.
## ملاحظات لا مخالفات: لا نص قانوني عندنا في آداب السيطرات، والحدود من تصميمنا.
func _check_checkpoint(o: DrivingObservation) -> void:
	if o.network == null or o.network.checkpoints.is_empty():
		return
	var limit := _np("checkpoint_too_fast", "max_speed_kmh", 25.0) / KMH
	var zone := _np("checkpoint_too_fast", "zone_half_m", 10.0)
	for checkpoint: Dictionary in o.network.checkpoints:
		var axis: Vector2 = checkpoint.axis
		var offset: Vector2 = (checkpoint.center as Vector2) - o.position
		var along := offset.dot(axis)
		var across := absf(offset.dot(Vector2(-axis.y, axis.x)))
		if across > float(checkpoint.half) + 2.0 or absf(o.heading.dot(axis)) < 0.7:
			continue
		var ahead := offset.dot(o.heading)
		var inside := absf(along) < zone
		var key: Vector2i = checkpoint.cell
		if not inside:
			if _checkpoint_inside == key:
				# خرج منها: مرور صحيح إن لم يُعلَّق عليه.
				_checkpoint_inside = Vector2i(-1, -1)
				if not _checkpoint_faulted:
					checkpoints_passed += 1
			if ahead > zone and ahead < _np("checkpoint_too_fast", "hint_m", 150.0) and o.speed() > limit and _checkpoint_hinted != key:
				_checkpoint_hinted = key
				hints.append("checkpoint_ahead")
				hint.emit("checkpoint_ahead")
			elif ahead < -zone * 3.0 and _checkpoint_hinted == key:
				_checkpoint_hinted = Vector2i(-1, -1)
			continue
		if _checkpoint_inside != key:
			_checkpoint_inside = key
			_checkpoint_faulted = false
		if o.speed() > limit and not _checkpoint_faulted:
			_checkpoint_faulted = true
			_note("checkpoint_too_fast", o)
		elif o.night and o.high_beam and not _checkpoint_faulted:
			_checkpoint_faulted = true
			_note("checkpoint_high_beam", o)


## يُبلَّغ المحرك باصطدام: السرعة العالية عنده رعونة.
func report_collision(o: DrivingObservation, speed_kmh: float) -> void:
	if speed_kmh > _p("reckless_driving", "crash_kmh", 40.0):
		_emit("reckless_driving", o, {"speed_kmh": speed_kmh})


## يُبلَّغ المحرك بأن السيارة صدمت ماشياً.
func report_struck(o: DrivingObservation, speed_kmh: float) -> void:
	_emit("struck_pedestrian", o, {"speed_kmh": speed_kmh})


func _p(rule: String, key: String, fallback: float) -> float:
	return float(params.get(rule, {}).get(key, fallback))


func _np(rule: String, key: String, fallback: float) -> float:
	return float(note_params.get(rule, {}).get(key, fallback))


func _emit(rule_id: String, o: DrivingObservation, details: Dictionary = {}) -> void:
	details["time"] = o.time
	details["position"] = o.position
	if o.network != null:
		details["cell"] = o.network.cell_at(o.position)
	detected.append(rule_id)
	violation.emit(rule_id, details)


func _note(note_id: String, o: DrivingObservation) -> void:
	var cooldown := _np(note_id, "cooldown_s", 20.0)
	if o.time - float(_note_times.get(note_id, -INF)) < cooldown:
		return
	_note_times[note_id] = o.time
	notes.append(note_id)
	note.emit(note_id)


func _moving_forward_on(o: DrivingObservation, lane: LaneSegment) -> bool:
	return o.velocity.dot(lane.direction_at(o.lane_s)) > 0.5


# ---------------------------------------------------------------------------
# الاقتراب من التقاطع: الأحمر، التوقف عند الخروج من فرعي، الإشارة قبل الانعطاف
# ---------------------------------------------------------------------------

func _check_junction_approach(o: DrivingObservation) -> void:
	var lane := o.lane
	# حتى حافة الإسفلت: من يلتزم اليمين داخل شريط الوقوف ما زال يقترب من الخط نفسه.
	var approaching := lane != null and lane.kind == LaneSegment.Kind.ARM_IN and o.lane_lateral < APPROACH_LATERAL
	if approaching and _same_approach(lane):
		var front := o.front_s()
		var to_line := lane.stop_s - front
		_hint_before_line(o, lane, to_line)
		if to_line < _p("no_signal", "approach_m", 25.0):
			if o.indicator != 0:
				_approach_signals[o.indicator] = true
			if o.time - o.last_mirror_check < _np("no_mirror_check", "within_s", 8.0):
				_approach_mirror = true
		if to_line < _p("no_stop_minor_to_major", "window_m", 8.0) and to_line > -1.0:
			_approach_min_speed = minf(_approach_min_speed, o.speed())
		if _approach_front < lane.stop_s and front >= lane.stop_s and _moving_forward_on(o, lane):
			_crossed_stop_line(o, lane)
		_approach_front = front
		_approach_lane = lane
		return
	if approaching:
		# اقتراب جديد من تقاطع آخر.
		_approach_lane = lane
		_approach_front = o.front_s()
		_approach_signals = {}
		_approach_min_speed = INF
		_approach_mirror = false
		return
	if _approach_lane != null and lane != null:
		if lane.kind == LaneSegment.Kind.CONNECTOR and lane.cell == _approach_lane.cell:
			# دخل الصندوق دون أن يُرصد عبوره للخط (قفزة بين مسارين).
			if _approach_front < _approach_lane.stop_s:
				_approach_front = _approach_lane.stop_s
				_crossed_stop_line(o, _approach_lane)
		elif lane.kind == LaneSegment.Kind.ARM_OUT and lane.cell == _approach_lane.cell and o.lane_lateral < 2.0:
			_left_junction(o, _approach_lane, lane)
			_approach_lane = null
		elif lane.cell != _approach_lane.cell:
			_approach_lane = null


## المدرّب ينبّه قبل خط التوقف: شارع رئيسي أمامك، أو إشارة حمراء. مرة لكل اقتراب.
func _hint_before_line(o: DrivingObservation, lane: LaneSegment, to_line: float) -> void:
	if to_line > _np("stop_line_ahead", "within_m", 34.0) or to_line < 3.0 or o.speed() < 2.0:
		return
	var key := "%s/%s" % [lane.cell, lane.arm]
	if _hinted == key:
		return
	var id := ""
	if lane.is_minor:
		id = "stop_line_ahead"
	elif lane.junction != null and lane.junction.lights != null \
			and lane.junction.lights.state_for(lane.arm) == SignalController.State.RED:
		id = "red_light_ahead"
	if id.is_empty():
		return
	_hinted = key
	hints.append(id)
	hint.emit(id)


## مساران في الذراع نفسها اقتراب واحد (تغيير المسار لا يبدأ اقتراباً جديداً).
func _same_approach(lane: LaneSegment) -> bool:
	return _approach_lane != null and _approach_lane.kind == LaneSegment.Kind.ARM_IN \
		and _approach_lane.cell == lane.cell and _approach_lane.arm == lane.arm


func _crossed_stop_line(o: DrivingObservation, lane: LaneSegment) -> void:
	var junction := lane.junction
	var before := detected.size()
	if junction != null and junction.lights != null \
			and junction.lights.state_for(lane.arm) == SignalController.State.RED:
		if o.throttle < CREEP_THROTTLE and o.speed() < _np("crept_over_line", "max_speed_ms", 2.4):
			# السيارة الأوتوماتيك زحفت فوق الخط واللاعب رفع إصبعه عن الفرامل ليلمس زراً: ليست قراراً بتجاوز الإشارة.
			# ينبّهه المدرّب، وتُسجَّل المخالفة إن أكمل إلى داخل التقاطع أو ضغط الوقود والإشارة ما زالت حمراء.
			_note("crept_over_line", o)
			_crept_lane = lane
		else:
			_emit("red_light", o, {"arm": lane.arm})
	if lane.is_minor and _approach_min_speed > _p("no_stop_minor_to_major", "stop_speed_ms", 0.6):
		_emit("no_stop_minor_to_major", o)
	if detected.size() == before and junction != null and (junction.lights != null or lane.is_minor):
		# عبور صحيح لخط توقف: تعدّه مهمات الأكاديمية.
		legal_crossings += 1
		if lane.is_minor:
			stops_at_minor += 1


func _left_junction(o: DrivingObservation, from: LaneSegment, to: LaneSegment) -> void:
	if o.network == null or (o.network.tiles[from.cell].arms as Dictionary).size() < 3:
		return
	var heading: Vector2 = -RoadNetwork.DIRS[from.arm]
	var out: Vector2 = RoadNetwork.DIRS[to.arm]
	var needed := 0
	if out.is_equal_approx(RoadNetwork.right_of(heading)):
		needed = -1
	elif not out.is_equal_approx(heading):
		needed = 1
	if needed == 0:
		return
	if not _approach_signals.has(needed) and o.indicator != needed:
		_emit("no_signal", o, {"turn": needed})
	else:
		signalled_turns += 1
	if not _approach_mirror:
		_note("no_mirror_check", o)


# ---------------------------------------------------------------------------
# السرعة والرعونة
# ---------------------------------------------------------------------------

func _check_speed(o: DrivingObservation) -> void:
	var limit := 0.0
	if o.lane != null and o.lane_lateral < 4.0:
		# داخل صندوق التقاطع أقرب مسار قد يكون وصلة من شارع آخر بحدّ آخر:
		# الحد هناك حدّ الشارع الذي جاءت منه السيارة.
		if o.lane.kind != LaneSegment.Kind.CONNECTOR or _arm_limit <= 0.0:
			_arm_limit = o.lane.posted_limit
		limit = _arm_limit * KMH
	var over := o.speed() * KMH - limit if limit > 0.0 else -1.0
	if over > _p("speeding", "tolerance_kmh", 5.0):
		_under_limit_time = 0.0
		_speeding_time += o.delta
		if not _speeding_reported and _speeding_time >= _np("over_speed_limit", "sustain_s", 0.7):
			# المدرّب ينبّه أولاً: للسائق مهلة ليخفّف قبل أن تصير مخالفة.
			_note("over_speed_limit", o)
		if _speeding_time >= _p("speeding", "sustain_s", 2.0) and not _speeding_reported:
			_speeding_reported = true
			_emit("speeding", o, {"speed_kmh": o.speed() * KMH, "limit_kmh": limit})
	else:
		_speeding_time = 0.0
		_under_limit_time += o.delta
		if _under_limit_time > 3.0:
			# عاد إلى الحد: التجاوز القادم مخالفة جديدة.
			_speeding_reported = false
			_reckless_reported = false
	if over > _p("reckless_driving", "over_limit_kmh", 30.0):
		_reckless_time += o.delta
		if _reckless_time >= _p("reckless_driving", "sustain_s", 1.0) and not _reckless_reported:
			_reckless_reported = true
			_emit("reckless_driving", o, {"speed_kmh": o.speed() * KMH, "limit_kmh": limit})
	else:
		_reckless_time = 0.0


func _check_wrong_way(o: DrivingObservation) -> void:
	var lane := o.lane
	var against := 0.0
	if lane != null and lane.kind != LaneSegment.Kind.CONNECTOR and o.lane_lateral < 1.6:
		against = -o.velocity.dot(lane.direction_at(o.lane_s))
	if against > _p("wrong_way", "min_speed_ms", 2.0):
		_wrong_way_distance += against * o.delta
		if _wrong_way_distance > _p("wrong_way", "distance_m", 20.0) and not _wrong_way_reported:
			_wrong_way_reported = true
			_emit("wrong_way", o)
	elif against < -1.0:
		# يسير مع اتجاه مساره: يبدأ العدّ من جديد.
		_wrong_way_distance = 0.0
		_wrong_way_reported = false


func _check_phone(o: DrivingObservation) -> void:
	if not o.phone_in_use:
		_phone_reported = false
	elif o.speed() > _p("phone_use", "min_speed_ms", 1.5) and not _phone_reported:
		_phone_reported = true
		_emit("phone_use", o)


## استدارة ممنوعة: مقدمة السيارة انعكست على محور الطريق داخل قطعة معلَّمة بالمنع.
func _check_u_turn(o: DrivingObservation) -> void:
	if o.network == null or o.lane == null:
		return
	var cell := o.network.cell_at(o.position)
	var tile: Dictionary = o.network.tiles.get(cell, {})
	if not tile.get("piece", {}).get("uturn_forbidden", false):
		_heading_marks.clear()
		return
	if o.speed() < 1.0:
		return
	for axis_name: String in ["x", "z"]:
		var along := o.heading.x if axis_name == "x" else o.heading.y
		if absf(along) < 0.85:
			continue
		var facing := signf(along)
		var key := "%s/%s" % [cell, axis_name]
		var mark: Array = _heading_marks.get(key, [])
		if not mark.is_empty() and mark[0] != facing and o.time - float(mark[1]) < _p("illegal_u_turn", "window_s", 12.0):
			if o.time - _uturn_reported_at > 5.0:
				_uturn_reported_at = o.time
				_emit("illegal_u_turn", o)
		_heading_marks[key] = [facing, o.time]


func _check_seatbelt(o: DrivingObservation) -> void:
	if o.seatbelt:
		_belt_time = 0.0
		_belt_reported = false
	elif o.speed() > _p("no_seatbelt", "min_speed_ms", 2.8):
		_belt_time += o.delta
		if _belt_time >= _p("no_seatbelt", "sustain_s", 3.0) and not _belt_reported:
			_belt_reported = true
			_emit("no_seatbelt", o)


# ---------------------------------------------------------------------------
# الوقوف والتحرك من الوقوف
# ---------------------------------------------------------------------------

func _check_parking(o: DrivingObservation) -> void:
	if o.stop_is_required and o.speed() < 0.5:
		_excused_at = o.position
		_excused = true
	elif _excused and o.position.distance_to(_excused_at) > _p("illegal_parking", "excused_within_m", 3.0):
		_excused = false
	if not o.parked_on_purpose():
		if o.speed() > 0.5:
			# لحظة التحرك من الوقوف: هل قطع الطريق على قادم من الخلف؟
			if _parked_time >= _p("moving_off_unsafely", "parked_s", 3.0) and _has_driven:
				_moved_off(o)
			_parked_time = 0.0
			_parking_judged = false
		return
	if not _parking_judged and o.lane != null and o.lane_lateral <= _p("illegal_parking", "lane_lateral_m", 1.5):
		# ينتظر إشارة حمراء أو دوره أو صفاً أمامه: سحب فرامل اليد أو وضع P هنا ليس وقوفاً ممنوعاً.
		# وحين يزول السبب (اخضرّت الإشارة) له مهلة ليحرّر الفرامل ويتحرك قبل أن تبدأ مهلة الوقوف:
		# اللعبة نفسها تعلّمه أن يسحب فرامل اليد في الانتظار الطويل.
		if _waiting_in_traffic(o):
			_waited_until = o.time
		if o.time - _waited_until < _p("illegal_parking", "after_waiting_s", 10.0):
			_parked_time = 0.0
			return
	_parked_time += o.delta
	if _excused or not _has_driven:
		# أوقفه رجل المرور أو حادث هنا، أو لم يتحرك بعد من حيث بدأ: هذه الوقفة لا يُحكم عليها.
		_parking_judged = true
	if _parking_judged or _parked_time < _p("illegal_parking", "after_s", 4.0):
		return
	_parking_judged = true
	if o.network == null:
		return
	var near_road := not o.network.locate(o.position, 6.0).is_empty()
	var pulled_over := o.time - _last_moving_time < 12.0 + _parked_time
	# الإشارة تُحسب إلى لحظة وقوف السيارة، لا إلى لحظة سحب فرامل اليد: المؤشر ينطفئ وحده بعد الانعطاف إلى اليمين.
	var rested := _rest_since if _rest_since != INF else o.time - _parked_time
	if near_road and pulled_over and rested - _last_right_signal > _p("no_signal", "before_stop_s", 5.0):
		_emit("no_signal", o, {"turn": -1})
	var cell := o.network.cell_at(o.position)
	var tile: Dictionary = o.network.tiles.get(cell, {})
	var real_junction: bool = (tile.get("arms", {}) as Dictionary).size() >= 3
	if real_junction and (tile.junction as RoadJunction).contains(o.position):
		_emit("illegal_parking", o, {"where": "junction"})
		return
	if _crossing_under(o) >= 0:
		_emit("illegal_parking", o, {"where": "crossing"})
		return
	var lane := o.lane
	if lane == null or lane.kind == LaneSegment.Kind.CONNECTOR or o.lane_lateral > _p("illegal_parking", "lane_lateral_m", 1.5):
		return
	var to_box := lane.length - o.lane_s if lane.kind == LaneSegment.Kind.ARM_IN else o.lane_s
	if real_junction and to_box < _p("stopping_right_of_junction", "within_m", 15.0):
		_emit("stopping_right_of_junction", o)
	else:
		_emit("illegal_parking", o, {"where": "lane"})


func _moved_off(o: DrivingObservation) -> void:
	if o.network == null or o.network.locate(o.position, 6.0).is_empty():
		return
	var back := -o.heading
	var side := Vector2(-o.heading.y, o.heading.x)
	for other: Dictionary in o.vehicles:
		var offset: Vector2 = (other.position as Vector2) - o.position
		var behind := offset.dot(back)
		var closing := (other.velocity as Vector2).dot(o.heading)
		if behind > 1.0 and behind < _p("moving_off_unsafely", "behind_m", 25.0) \
				and absf(offset.dot(side)) > SAME_LANE_M \
				and absf(offset.dot(side)) < _p("moving_off_unsafely", "side_m", 3.5) \
				and closing > _p("moving_off_unsafely", "approach_speed_ms", 3.0):
			_emit("moving_off_unsafely", o)
			return


## رقم خط العبور الذي تقف السيارة فوقه، أو -1.
func _crossing_under(o: DrivingObservation) -> int:
	if o.network == null:
		return -1
	var half_zone := _p("pedestrian_priority", "zone_half_m", 1.6)
	for index in o.network.crossings.size():
		var crossing: Dictionary = o.network.crossings[index]
		var offset: Vector2 = o.position - (crossing.center as Vector2)
		if absf(offset.dot(crossing.outward)) < half_zone + o.car_length * 0.5 \
				and absf(offset.dot(crossing.across)) < float(crossing.half):
			return index
	return -1


func _check_pedestrians(o: DrivingObservation) -> void:
	if o.network == null:
		return
	var inside := _crossing_under(o)
	if inside >= 0 and not _inside_crossing.get(inside, false) and o.speed() > _p("pedestrian_priority", "min_speed_ms", 1.0):
		var crossing: Dictionary = o.network.crossings[inside]
		var near := _p("pedestrian_priority", "near_m", 7.5)
		for walker in o.walkers:
			var offset: Vector2 = walker - (crossing.center as Vector2)
			# الماشي على خط العبور وفي جهة السيارة من الطريق (أو يكاد يبلغها)، لا في الاتجاه الآخر خلف الجزرة.
			if absf(offset.dot(crossing.outward)) < 2.0 and absf(offset.dot(crossing.across)) < float(crossing.half) + CROSSING_ACROSS_MARGIN \
					and absf((walker - o.position).dot(crossing.across)) < near:
				_emit("pedestrian_priority", o)
				break
	for index: int in _inside_crossing.keys():
		_inside_crossing[index] = false
	if inside >= 0:
		_inside_crossing[inside] = true


func _check_high_beam(o: DrivingObservation) -> void:
	var dazzling := false
	if o.night and o.high_beam:
		for other: Dictionary in o.vehicles:
			var offset: Vector2 = (other.position as Vector2) - o.position
			if offset.dot(o.heading) > 0.0 and offset.length() < _p("high_beam", "within_m", 120.0):
				dazzling = true
	if not dazzling:
		_beam_time = 0.0
		if not o.high_beam:
			_beam_reported = false
		return
	_beam_time += o.delta
	if _beam_time >= _p("high_beam", "sustain_s", 2.0) and not _beam_reported:
		_beam_reported = true
		_emit("high_beam", o)


## اجتياز من اليمين: كانت خلف مركبة في خطها، ثم خرجت إلى يمينها ومرّت بمحاذاتها وصارت أمامها.
## من يسير في مساره الأيمن أصلاً ويسبق مركبة أبطأ في المسار الأيسر لا يجتاز.
func _check_overtaking(o: DrivingObservation) -> void:
	var seen := {}
	for other: Dictionary in o.vehicles:
		var id: Variant = other.get("id")
		var their_velocity: Vector2 = other.velocity
		var their_speed := their_velocity.length()
		if their_speed < _p("overtaking_from_right", "min_other_speed_ms", 3.0):
			continue
		var along := their_velocity / their_speed
		if o.heading.dot(along) < 0.7:
			continue
		var offset: Vector2 = o.position - (other.position as Vector2)
		var ahead := offset.dot(along)
		var to_right := offset.dot(RoadNetwork.right_of(along))
		seen[id] = true
		var state: Dictionary = _passing.get(id, {"was_behind": false, "right": false, "since": 0.0})
		if state.was_behind and o.time - float(state.since) > _p("overtaking_from_right", "window_s", 12.0):
			state.was_behind = false
		if ahead < -2.0:
			# الاجتياز يبدأ من خلف المركبة في خطها، لا من مسار مجاور يسير فيه اللاعب أصلاً.
			if absf(to_right) < _p("overtaking_from_right", "in_line_m", 1.2):
				state.was_behind = true
				state.since = o.time
			state.right = false
		elif absf(ahead) <= 2.0 and state.was_behind:
			if to_right > _p("overtaking_from_right", "side_min_m", 1.2) and to_right < _p("overtaking_from_right", "side_max_m", 4.5):
				state.right = true
		elif ahead > 2.0:
			if state.was_behind and state.right:
				_emit("overtaking_from_right", o)
			state.was_behind = false
			state.right = false
		_passing[id] = state
	for id: Variant in _passing.keys():
		if not seen.has(id):
			_passing.erase(id)


## الوقوف في مسار السير بلا سبب وطابور خلفك.
func _check_congestion(o: DrivingObservation) -> void:
	var lane := o.lane
	var blocking := o.speed() < 0.3 and lane != null and lane.kind != LaneSegment.Kind.CONNECTOR \
		and o.lane_lateral < 1.5 and not o.stop_is_required and _has_driven and not _has_cause_to_wait(o)
	if not blocking:
		_still_time = 0.0
		_congestion_reported = false
		return
	_still_time += o.delta
	if _still_time < _p("causing_congestion", "after_s", 20.0) or _congestion_reported:
		return
	var queued := 0
	var side := Vector2(-o.heading.y, o.heading.x)
	for other: Dictionary in o.vehicles:
		var offset: Vector2 = (other.position as Vector2) - o.position
		var behind := -offset.dot(o.heading)
		if behind > 0.0 and behind < _p("causing_congestion", "queue_within_m", 30.0) \
				and absf(offset.dot(side)) < 2.5 and (other.velocity as Vector2).length() < 0.5:
			queued += 1
	if queued >= int(_p("causing_congestion", "queue", 2.0)):
		_congestion_reported = true
		_emit("causing_congestion", o, {"queued": queued})


## سبب مشروع للوقوف في المسار: إشارة غير خضراء، مركبة أو ماشٍ أمامك.
## واقف لأن السير يوقفه: إشارة غير خضراء، أو عند خط التوقف ينتظر دوره، أو خلف مركبة أو ماشٍ.
## أضيق من _has_cause_to_wait: الوقوف بعيداً عن الخط في شارع بلا إشارة ليس انتظاراً.
func _waiting_in_traffic(o: DrivingObservation) -> bool:
	var lane := o.lane
	if lane.kind == LaneSegment.Kind.ARM_IN and lane.junction != null:
		if lane.junction.lights != null:
			if lane.junction.lights.state_for(lane.arm) != SignalController.State.GREEN:
				return true
		elif lane.stop_s - o.front_s() < _p("illegal_parking", "waiting_at_line_m", 10.0) and (lane.is_minor or o.indicator != 0):
			return true
	return _blocked_ahead(o)


func _blocked_ahead(o: DrivingObservation) -> bool:
	var side := Vector2(-o.heading.y, o.heading.x)
	for other: Dictionary in o.vehicles:
		var offset: Vector2 = (other.position as Vector2) - o.position
		var ahead := offset.dot(o.heading)
		if ahead > 0.0 and ahead < 12.0 and absf(offset.dot(side)) < 2.2:
			return true
	for walker in o.walkers:
		var offset: Vector2 = walker - o.position
		if offset.dot(o.heading) > 0.0 and offset.length() < 12.0:
			return true
	return false


func _has_cause_to_wait(o: DrivingObservation) -> bool:
	var lane := o.lane
	if lane.kind == LaneSegment.Kind.ARM_IN and lane.junction != null:
		if lane.junction.lights != null and lane.junction.lights.state_for(lane.arm) != SignalController.State.GREEN:
			return true
		if lane.is_minor:
			# الفرعي ينتظر خلوّ الرئيسي.
			return true
		if o.indicator != 0:
			# ينتظر فجوة لينعطف وإشارته تعمل.
			return true
	return _blocked_ahead(o)


# ---------------------------------------------------------------------------
# ملاحظات المدرّب: أخطاء سلامة ليست مخالفات
# ---------------------------------------------------------------------------

func _check_notes(o: DrivingObservation) -> void:
	_off_road_time = _off_road_time + o.delta if o.off_road and o.speed() > 1.0 else 0.0
	if _off_road_time > _np("on_sidewalk", "sustain_s", 0.8):
		_note("on_sidewalk", o)
	if o.braking > _np("harsh_braking", "decel_ms2", 6.5) and o.speed() > _np("harsh_braking", "min_speed_ms", 5.0):
		_note("harsh_braking", o)
	var speed := o.speed()
	var close := false
	if speed > _np("tailgating", "min_speed_ms", 5.5):
		var side := Vector2(-o.heading.y, o.heading.x)
		for other: Dictionary in o.vehicles:
			var offset: Vector2 = (other.position as Vector2) - o.position
			var ahead := offset.dot(o.heading)
			if ahead <= 0.0 or absf(offset.dot(side)) > 1.5 or (other.velocity as Vector2).dot(o.heading) < 1.0:
				continue
			var gap := ahead - o.car_length * 0.5 - float(other.get("length", 4.4)) * 0.5
			if gap / speed < _np("tailgating", "time_gap_s", 0.8):
				close = true
	# الرؤية الضعيفة تحتاج الضوء الواطئ، والمطر يحتاج الماسحات. ملاحظات: المدرّب يذكّر ولا يغرّم.
	var driving := speed > 3.0 and o.engine_running
	_dark_time = _dark_time + o.delta if driving and o.low_visibility and not o.lights_on else 0.0
	if _dark_time > _np("no_lights_poor_visibility", "sustain_s", 5.0):
		_dark_time = 0.0
		_note("no_lights_poor_visibility", o)
	_smeared_time = _smeared_time + o.delta if driving and o.raining and not o.wipers_on else 0.0
	if _smeared_time > _np("wipers_off_in_rain", "sustain_s", 5.0):
		_smeared_time = 0.0
		_note("wipers_off_in_rain", o)
	_tailgate_time = _tailgate_time + o.delta if close else 0.0
	if _tailgate_time >= _np("tailgating", "sustain_s", 2.0):
		_tailgate_time = 0.0
		_note("tailgating", o)
