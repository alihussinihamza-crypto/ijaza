class_name LawSession
extends Node
## يربط محرك القواعد بالقيادة الفعلية: يبني لقطات القيادة، ويقرر من يحاسب على كل مخالفة
## (رجل المرور أو الكاميرا)، ويدير الهاتف، وإجراءات الحادث، ونقاط القيادة النظيفة، وسجل السائق.

signal toast(text: String)
signal camera_flashed
signal phone_changed
signal accident_changed
## انتهت القيادة. summary: ما يعرضه ملخص نهاية القيادة.
signal drive_ended(summary: Dictionary)

enum Phone { IDLE, RINGING, IN_CALL }

const REASON_EXIT := "exit"
const REASON_RESTART := "restart"
const REASON_FLED := "fled"
const REASON_IMPOUND := "impound"
const REASON_SUSPENDED := "suspended"
const REASON_LEFT_ACCIDENT := "left_accident"
const REASON_STRUCK := "struck_pedestrian"
## اللقطة كل خطوتَي فيزياء: 30 مرة في الثانية تكفي للقواعد وتخفّف الحمل.
const OBSERVE_EVERY := 2
const TRAIL_SPACING := 1.0
const TRAIL_POINTS := 60
const CAMERA_RULES := {"red_light": ["red_light"], "speed": ["speeding", "reckless_driving"]}
## تجاوز السرعة الكبير رعونة: لا يُغرَّم اللاعب عن الفعل نفسه مرتين.
const SUPERSEDES := {"reckless_driving": "speeding"}
const ACCIDENT_STEPS: PackedStringArray = ["stopped", "hazards", "triangle", "help"]
const ACCIDENT_TOUCH_KMH := 5.0
const ACCIDENT_COOLDOWN_S := 8.0
const PHONE_SAFE_POINTS := 5
const TRIANGLE_BEHIND_M := 12.0
const TRIANGLE_PICKUP_M := 30.0
## ضغط الوقود فوق هذا الحد ورجل المرور عند السيارة قرار بالتحرك، لا زحف.
const HOLD_RELEASE_THROTTLE := 0.35
const EDGE_WARNING_M := 45.0

var session: DrivingSession
var map: RoadMap
var car: PlayerCar
var enforcement: Dictionary = {}
var engine: RuleEngine
var stop: PoliceStop
var record: DriverRecord
## مخالفات رآها رجل المرور وينتظر إيقاف اللاعب عليها.
var pending: Array[String] = []
## مخالفات سجّلتها الكاميرات: تُكشف في ملخص نهاية القيادة.
var camera_notices: Array[String] = []
## بطاقات الإيقاف الجاري: [{entry, rule, violation}].
var cards: Array = []
var issued: Array = []
var drive_notes: Dictionary = {}
var phone: Phone = Phone.IDLE
## الحادث الجاري: فارغ، أو {position, stopped, hazards, triangle, help}.
var accident: Dictionary = {}
## مواضع السيارة الأخيرة: تتبعها الدورية.
var trail: Array[Vector3] = []
var ended := false
var time := 0.0
var drive_seconds := 0.0
var clean_points_earned := 0
var accidents_in_drive := 0
var last_observation: DrivingObservation
var patrol: PatrolView
var ambulance: AmbulanceView
## ماشٍ صدمته السيارة في هذه القيادة: {walker, called, taken}، أو فارغ.
var _struck: Dictionary = {}
var _edge_cooldown := 0.0

var _rules: Dictionary = {}
var _notes: Dictionary = {}
var _hints: Dictionary = {}
var _cameras: Array = []
var _rng := RandomNumberGenerator.new()
var _frame := 0
var _officer_wait := 0.0
var _cooldown := 0.0
var _last_mirror := -INF
var _last_forward_speed := 0.0
var _start_odometer := 0.0
var _phone_timer := 0.0
var _phone_left := 0.0
var _call_moved := false
var _accident_cooldown := 0.0
var _clean_time := 0.0
var _clean_minutes := 0
var _triangle: MeshInstance3D


func setup(driving_session: DrivingSession) -> void:
	session = driving_session
	map = session.yard as RoadMap
	car = session.car
	name = "LawSession"
	var doc := ContentDB.get_doc("rules")
	enforcement = doc.get("enforcement", {})
	for rule: Dictionary in doc.get("records", []):
		_rules[rule.id] = rule
	for entry: Dictionary in doc.get("notes", []):
		_notes[entry.id] = entry
	for entry: Dictionary in doc.get("hints", []):
		_hints[entry.id] = entry
	_cameras = map.layout.get("cameras", [])
	record = DriverRecord.load_saved(enforcement)
	_rng.randomize()
	car.crashed.connect(_on_crashed)
	car.touched.connect(_on_touched)
	car.teleported.connect(_on_teleported)
	_begin()
	patrol = PatrolView.new()
	map.add_child(patrol)
	patrol.setup(self)
	ambulance = AmbulanceView.new()
	map.add_child(ambulance)
	ambulance.finished.connect(_on_ambulance_finished)
	map.pedestrian_struck.connect(_on_pedestrian_struck)
	var audio := LawAudio.new()
	add_child(audio)
	audio.setup(self)


## يبدأ قيادة جديدة من أولها (عند التشغيل وبعد «أعد من البداية»).
func reset() -> void:
	_begin()


func _begin() -> void:
	engine = RuleEngine.new(ContentDB.get_doc("rules"))
	engine.violation.connect(_on_violation)
	engine.note.connect(_on_note)
	engine.hint.connect(func(hint_id: String) -> void: toast.emit(ContentDB.localized(_hints.get(hint_id, {}).get("text", ""))))
	stop = PoliceStop.new(enforcement)
	stop.pulled_over.connect(_on_pulled_over)
	stop.line_changed.connect(_on_line_changed)
	stop.card_requested.connect(_on_card_requested)
	stop.fled.connect(_on_fled)
	stop.finished.connect(_on_stop_finished)
	pending.clear()
	camera_notices.clear()
	cards.clear()
	issued.clear()
	drive_notes.clear()
	trail.clear()
	accident = {}
	_struck = {}
	# قيادة جديدة في المشهد نفسه: لا إسعاف واقف من الحادث السابق، ولا ماشٍ ممدَّد على الطريق.
	if ambulance != null:
		ambulance.reset()
	if map != null:
		map.walkers.revive_all()
	phone = Phone.IDLE
	ended = false
	time = 0.0
	drive_seconds = 0.0
	clean_points_earned = 0
	accidents_in_drive = 0
	_officer_wait = 0.0
	_cooldown = 0.0
	_last_mirror = -INF
	_accident_cooldown = 0.0
	_clean_time = 0.0
	_clean_minutes = 0
	_start_odometer = car.odometer_m
	car.held = false
	_phone_timer = float(enforcement.get("phone_first_ring_s", 50.0))
	_remove_triangle()
	phone_changed.emit()
	accident_changed.emit()


func _on_teleported() -> void:
	var position := Vector2(car.global_position.x, car.global_position.z)
	engine.forget_position()
	stop.forget_position(position)
	trail.clear()
	if not accident.is_empty():
		accident.position = position


func rule(rule_id: String) -> Dictionary:
	return _rules.get(rule_id, {})


func note_text(note_id: String) -> String:
	return ContentDB.localized(_notes.get(note_id, {}).get("text", ""))


## سجل المخالفة القانوني الذي تشير إليه القاعدة (من violations.json أو law.json).
func violation_of(rule_id: String) -> Dictionary:
	var entry := rule(rule_id)
	return ContentDB.find_record(str(entry.get("violation_doc", "violations")), str(entry.get("violation_id", "")))


func mirror_checked() -> void:
	_last_mirror = time


func distance_m() -> float:
	return car.odometer_m - _start_odometer


# ---------------------------------------------------------------------------
# كل خطوة
# ---------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if ended:
		return
	_frame += 1
	if _frame % OBSERVE_EVERY != 0:
		return
	step(delta * OBSERVE_EVERY)


func step(delta: float) -> void:
	time += delta
	var o := _observe(delta)
	last_observation = o
	_track_trail()
	map.extra_obstacles = patrol.obstacles() + ambulance.obstacles()
	engine.observe(o)
	_step_officer(delta, o)
	_step_phone(delta, o)
	_step_accident(delta, o)
	car.held = _should_hold()
	_warn_before_edge(delta, o)
	_step_clean_driving(delta, o)
	if car.drivetrain.engine_running:
		drive_seconds += delta


## المدرّب ينبّه قبل حد منطقة القيادة: الشارع ينتهي هناك، والعودة من فتحة الجزرة.
func _warn_before_edge(delta: float, o: DrivingObservation) -> void:
	_edge_cooldown = maxf(_edge_cooldown - delta, 0.0)
	if _edge_cooldown > 0.0 or o.speed() < 2.0:
		return
	# على الطريق السريع 45 متراً ثانية ونصف: التنبيه يسبق الحد بمسافة وقوف مريح من السرعة الحالية.
	var speed := o.speed()
	if map.distance_to_edge(o.position, o.heading) < maxf(EDGE_WARNING_M, speed * speed / 6.0 + speed * 2.0):
		_edge_cooldown = 25.0
		toast.emit(ContentDB.localized(_hints.get("map_edge_ahead", {}).get("text", "")))


func _observe(delta: float) -> DrivingObservation:
	var o := DrivingObservation.new()
	var controls := car.controls
	var forward := car.global_transform.basis.z
	o.time = time
	o.delta = delta
	o.position = Vector2(car.global_position.x, car.global_position.z)
	o.heading = Vector2(forward.x, forward.z).normalized()
	o.velocity = Vector2(car.linear_velocity.x, car.linear_velocity.z)
	o.car_length = car.body_size.z
	o.network = map.network
	var found := map.network.locate(o.position)
	if not found.is_empty():
		o.lane = found.segment
		o.lane_s = found.s
		o.lane_lateral = found.lateral
	o.seatbelt = controls.seatbelt
	o.indicator = 1 if controls.indicator == CarControls.Indicator.LEFT else (-1 if controls.indicator == CarControls.Indicator.RIGHT else 0)
	o.hazards = controls.hazards
	o.high_beam = controls.high_beam
	o.handbrake = controls.handbrake
	o.in_park = car.drivetrain.is_parked()
	o.engine_running = car.drivetrain.engine_running
	o.phone_in_use = phone == Phone.IN_CALL
	o.night = session.atmosphere.is_night()
	o.last_mirror_check = _last_mirror
	# الفرملة العنيفة تُقاس والسائق يضغط الفرامل فقط: الاصطدام ليس فرملة.
	var slowing := (_last_forward_speed - car.forward_speed) / delta
	# «يضغط الفرامل» و«يضغط الوقود» بموضع الإصبع لا بما بعد منحنى الدواسة (القرار 381).
	o.braking = slowing if car.input.brake_pressed() > 0.5 and car.forward_speed > 0.0 else 0.0
	o.throttle = car.input.gas_pressed()
	o.raining = session.atmosphere.is_raining()
	o.low_visibility = session.atmosphere.low_visibility()
	o.lights_on = controls.lights == CarControls.Lights.LOW
	o.wipers_on = controls.wipers != CarControls.Wipers.OFF
	_last_forward_speed = car.forward_speed
	for agent: TrafficAgent in map.traffic.agents:
		o.vehicles.append({"id": agent.id, "position": agent.position(),
			"velocity": agent.direction() * agent.speed, "length": agent.length})
	o.walkers = map.traffic.pedestrians_on_road.duplicate()
	o.stop_is_required = stop.requires_stop() or not accident.is_empty()
	o.off_road = _is_off_road(o)
	return o


func _track_trail() -> void:
	var position := car.global_position
	if trail.is_empty() or trail.back().distance_to(position) >= TRAIL_SPACING:
		trail.append(position)
		if trail.size() > TRAIL_POINTS:
			trail.pop_front()


# ---------------------------------------------------------------------------
# من يحاسب: الكاميرا أو رجل المرور
# ---------------------------------------------------------------------------

func _on_violation(rule_id: String, details: Dictionary) -> void:
	if ended:
		return
	_clean_time = 0.0
	if _camera_sees(rule_id, details):
		# المخالفة الأشد تغني عن الأخف في الفعل الواحد، أمام الكاميرا أيضاً.
		for stronger: String in SUPERSEDES:
			if stronger == rule_id:
				camera_notices.erase(SUPERSEDES[stronger])
				pending.erase(SUPERSEDES[stronger])
			elif SUPERSEDES[stronger] == rule_id and camera_notices.has(stronger):
				return
		if not camera_notices.has(rule_id) or rule_id == "red_light":
			camera_notices.append(rule_id)
		camera_flashed.emit()
		GameSettings.vibrate(30)
		return
	for stronger: String in SUPERSEDES:
		if SUPERSEDES[stronger] == rule_id and (pending.has(stronger) or stop.violations.has(stronger) or camera_notices.has(stronger)):
			return
		if stronger == rule_id and details.has("limit_kmh"):
			pending.erase(SUPERSEDES[stronger])
			if stop.state == PoliceStop.State.ORDERED:
				stop.violations.erase(SUPERSEDES[stronger])
	if stop.is_active():
		if not stop.add_violation(rule_id) and not stop.violations.has(rule_id) and not pending.has(rule_id):
			pending.append(rule_id)
	elif not pending.has(rule_id):
		pending.append(rule_id)


func _camera_sees(rule_id: String, details: Dictionary) -> bool:
	var cell: Variant = details.get("cell")
	for camera: Dictionary in _cameras:
		var at: Array = camera.get("cell", [])
		if cell is Vector2i and at.size() == 2 and Vector2i(at[0], at[1]) == cell \
				and (CAMERA_RULES.get(camera.get("type", ""), []) as Array).has(rule_id):
			# الرعونة باصطدام ليست مما يقيسه الرادار.
			return rule_id != "reckless_driving" or details.has("limit_kmh")
	return false


func _on_note(note_id: String) -> void:
	if note_id == "no_mirror_check" and session.rig.mode == CameraRig.Mode.TOP:
		# المنظور العلوي بلا مرايا ولا زرّي النظرة: لا يُلام على ما لا يستطيعه.
		return
	_record_note(note_id)
	toast.emit(note_text(note_id))


## عدد ملاحظات المدرّب التي قيلت للاعب في هذه القيادة.
var notes_shown: int:
	get:
		var total := 0
		for count: int in drive_notes.values():
			total += count
		return total


func _record_note(note_id: String) -> void:
	_clean_time = 0.0
	drive_notes[note_id] = int(drive_notes.get(note_id, 0)) + 1
	record.add_note(note_id)


func _step_officer(delta: float, o: DrivingObservation) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)
	if stop.is_active():
		stop.step(delta, {
			"speed": o.speed(), "position": o.position,
			"handbrake": o.handbrake or o.in_park, "in_lane": _in_traffic_lane(o),
			"right_signal": o.indicator == -1 or o.hazards, "window_open": car.controls.window_open,
			"officer_ready": patrol == null or patrol.is_parked(),
		})
		return
	if pending.is_empty() or not accident.is_empty():
		_officer_wait = 0.0
		return
	_officer_wait += delta
	if _officer_wait >= float(enforcement.get("officer_delay_s", 3.0)) and _cooldown <= 0.0:
		_officer_wait = 0.0
		var seen := pending.duplicate()
		pending.clear()
		record.stops += 1
		_end_call()
		stop.order(seen)
		GameSettings.vibrate(200)


## مركز السيارة تجاوز حافة الإسفلت: هي على الرصيف أو ما وراءه.
func _is_off_road(o: DrivingObservation) -> bool:
	if o.lane == null:
		return not map.network.locate(o.position, 30.0).is_empty()
	if o.lane.kind == LaneSegment.Kind.CONNECTOR:
		return false
	var tile: Dictionary = map.network.tiles[o.lane.cell]
	var profile: Dictionary = map.network.profiles[tile.arms[o.lane.arm].profile]
	var offsets: Array = profile.get("lane_offsets", [0.0])
	var to_edge := float(profile.half_width) - float(offsets[mini(o.lane.lane_index, offsets.size() - 1)])
	return o.lane_lateral > to_edge + 0.5


## كم بقي قبل أن يُعدّ اللاعب مغادراً موقع الحادث، بالمتر. صفر إن لم يكن هناك حادث.
func accident_distance_left() -> float:
	if accident.is_empty():
		return 0.0
	var position := Vector2(car.global_position.x, car.global_position.z)
	return maxf(float(accident.leave_m) - position.distance_to(accident.position), 0.0)


## السيارة تُثبَّت ما دام رجل المرور عندها أو الحادث قيد المعالجة، إلا إن ضغط اللاعب الوقود عمداً.
func _should_hold() -> bool:
	if ended:
		return false
	# صدم ماشياً ووقف: السيارة لا تتحرك حتى يُنقل المصاب، ولو ضغط الوقود.
	if not _struck.is_empty() and bool(accident.get("stopped", false)):
		return true
	if car.input.gas_pressed() > HOLD_RELEASE_THROTTLE:
		return false
	return stop.state > PoliceStop.State.ORDERED or bool(accident.get("stopped", false))


## واقف في مسار يسير فيه غيره؟ في الشارع الرئيسي المسار الأيمن هو أقصى اليمين المتاح.
func _in_traffic_lane(o: DrivingObservation) -> bool:
	if o.lane == null or o.lane_lateral > 1.5:
		return false
	if o.lane.kind == LaneSegment.Kind.CONNECTOR:
		return true
	var tile: Dictionary = map.network.tiles[o.lane.cell]
	var profile: Dictionary = map.network.profiles[tile.arms[o.lane.arm].profile]
	if float(profile.get("parking_strip", 0.0)) > 0.0:
		return true
	return (profile.get("lane_offsets", []) as Array).size() > 1 and o.lane.lane_index == 0


func _on_pulled_over(notes: Array) -> void:
	for note_id: String in notes:
		_record_note(note_id)
	if not notes.is_empty():
		toast.emit(note_text(notes[0]))


func _on_line_changed(line_id: String) -> void:
	if line_id == PoliceStop.LINE_GREETING and stop.notes.has("pull_over_no_handbrake"):
		_record_note("pull_over_no_handbrake")
		toast.emit(note_text("pull_over_no_handbrake"))


func _on_card_requested() -> void:
	cards.clear()
	for rule_id: String in stop.violations:
		cards.append(_issue(rule_id, DriverRecord.SOURCE_OFFICER))
	issued.append_array(cards)
	record.save()


func _issue(rule_id: String, source: String) -> Dictionary:
	var violation := violation_of(rule_id)
	var entry := record.add_violation(rule(rule_id), violation, source, session.map_id,
		Time.get_date_string_from_system())
	return {"entry": entry, "rule": rule(rule_id), "violation": violation}


## اللاعب أغلق بطاقات الغرامة. يُقرَّر هنا إن كانت السيارة تُحجز.
func close_cards() -> void:
	stop.close_card(_should_impound())


func _should_impound() -> bool:
	var serious := 0
	for card: Dictionary in issued:
		if record.is_serious(card.entry):
			serious += 1
	if serious >= int(enforcement.get("impound_after_serious_in_drive", 2)):
		return true
	for rule_id: String in stop.violations:
		if rule(rule_id).get("impound", false):
			return true
	return false


func _on_stop_finished(outcome: String) -> void:
	cards.clear()
	_cooldown = float(enforcement.get("officer_cooldown_s", 25.0))
	if outcome == PoliceStop.OUTCOME_IMPOUND:
		record.impounds += 1
		end_drive(REASON_IMPOUND)
	elif record.suspended:
		end_drive(REASON_SUSPENDED)


func _on_fled() -> void:
	for rule_id: String in stop.violations:
		issued.append(_issue(rule_id, DriverRecord.SOURCE_OFFICER))
	issued.append(_issue("fleeing_police", DriverRecord.SOURCE_OFFICER))
	record.fled += 1
	end_drive(REASON_FLED)


# ---------------------------------------------------------------------------
# الهاتف
# ---------------------------------------------------------------------------

func ring_phone() -> void:
	if phone != Phone.IDLE or ended:
		return
	phone = Phone.RINGING
	_phone_left = float(enforcement.get("phone_ring_for_s", 9.0))
	phone_changed.emit()


func answer_phone() -> void:
	if phone != Phone.RINGING:
		return
	phone = Phone.IN_CALL
	_phone_left = float(enforcement.get("phone_call_s", 4.0))
	_call_moved = false
	phone_changed.emit()


func decline_phone() -> void:
	if phone != Phone.RINGING:
		return
	_end_call()
	if car.is_moving():
		toast.emit(tr("TOAST_PHONE_IGNORED"))


func _end_call() -> void:
	if phone == Phone.IDLE:
		return
	phone = Phone.IDLE
	var gaps: Array = enforcement.get("phone_ring_every_s", [90.0, 170.0])
	_phone_timer = _rng.randf_range(float(gaps[0]), float(gaps[1]))
	phone_changed.emit()


func _step_phone(delta: float, o: DrivingObservation) -> void:
	match phone:
		Phone.IDLE:
			# الهاتف يرنّ والسيارة تسير: هذا هو الموقف الذي نعلّم التصرف فيه.
			if o.speed() > 3.0 and not stop.is_active() and accident.is_empty():
				_phone_timer -= delta
				if _phone_timer <= 0.0:
					ring_phone()
		Phone.RINGING:
			_phone_left -= delta
			if _phone_left <= 0.0 or stop.is_active():
				_end_call()
		Phone.IN_CALL:
			_call_moved = _call_moved or o.speed() > engine._p("phone_use", "min_speed_ms", 1.5)
			_phone_left -= delta
			if _phone_left <= 0.0:
				_end_call()
				if not _call_moved:
					_award(PHONE_SAFE_POINTS)
					toast.emit(tr("TOAST_PHONE_SAFE"))


# ---------------------------------------------------------------------------
# الحادث: قف، أضواء التحذير، المثلث، النجدة، ولا تغادر
# ---------------------------------------------------------------------------

func _on_crashed(speed_kmh: float) -> void:
	if ended or last_observation == null:
		return
	engine.report_collision(last_observation, speed_kmh)
	if speed_kmh >= float(enforcement.get("accident_crash_kmh", 25.0)):
		_start_accident()


func _on_touched(body: Node, speed_kmh: float) -> void:
	if not ended and body.has_meta("traffic_agent") and speed_kmh >= ACCIDENT_TOUCH_KMH:
		_start_accident()


func _start_accident() -> void:
	if not accident.is_empty() or _accident_cooldown > 0.0 or stop.state > PoliceStop.State.ORDERED:
		return
	_open_accident()


## يفتح إجراءات الحادث بلا شرط (صدم الماشي يفتحها ولو كان رجل المرور عند النافذة).
func _open_accident() -> void:
	# من اصطدم مسرعاً يحتاج مسافة ليقف: مسافة «ترك الموقع» تزيد بمسافة الفرملة من سرعة الاصطدام.
	var speed := car.linear_velocity.length()
	accident = {"position": Vector2(car.global_position.x, car.global_position.z),
		"leave_m": float(enforcement.get("accident_leave_m", 45.0)) + speed * 2.0 + speed * speed / 8.0}
	for step_id in ACCIDENT_STEPS:
		accident[step_id] = false
	accidents_in_drive += 1
	record.accidents += 1
	record.save()
	_clean_time = 0.0
	_end_call()
	accident_changed.emit()


## خطوة يؤديها اللاعب بزر: triangle أو help. لا تُقبل والسيارة تتحرك.
## سيارة اللاعب صدمت ماشياً: يسقط، وتبدأ إجراءات الحادث، وتُسجَّل المخالفة فوراً.
## حين يطلب اللاعب النجدة يحضر الإسعاف، وبعد أن يُنقل المصاب تنتهي القيادة.
func _on_pedestrian_struck(walker: PedestrianSim.Walker, speed_kmh: float) -> void:
	if ended or last_observation == null or not _struck.is_empty():
		return
	_struck = {"walker": walker, "called": false, "taken": false}
	issued.append(_issue("struck_pedestrian", DriverRecord.SOURCE_ACCIDENT))
	engine.detected.append("struck_pedestrian")
	GameSettings.vibrate(300)
	accident = {}
	_accident_cooldown = 0.0
	_open_accident()
	accident["kind"] = "pedestrian"
	toast.emit(tr("TOAST_STRUCK_PEDESTRIAN") % roundi(speed_kmh))
	accident_changed.emit()


## هل الحادث الجاري صدم ماشٍ؟
func struck_pedestrian() -> bool:
	return not _struck.is_empty()


func _on_ambulance_finished() -> void:
	if _struck.is_empty():
		return
	(_struck.walker as PedestrianSim.Walker).gone = true
	(_struck.walker as PedestrianSim.Walker).on_road = false
	_struck.taken = true


func accident_action(step_id: String) -> bool:
	if accident.is_empty() or not accident.stopped or not accident.has(step_id):
		return false
	accident[step_id] = true
	if step_id == "triangle":
		_place_triangle()
	if step_id == "help" and not _struck.is_empty() and not _struck.called:
		_struck.called = true
		var walker: PedestrianSim.Walker = _struck.walker
		# المسعف يقف بجانب صدر المصاب (الممدَّد أمام السيارة)، ويدور حول سيارة اللاعب.
		var lying: Vector2 = walker.fell_toward
		var beside := walker.position + lying * 1.5 + Vector2(-lying.y, lying.x) * 0.75
		var car := session.car
		var forward := Vector2(car.global_basis.z.x, car.global_basis.z.z).normalized()
		var around: Array[Dictionary] = [{"position": Vector2(car.global_position.x, car.global_position.z),
			"heading": forward, "half": Vector2(car.body_size.x * 0.5, car.body_size.z * 0.5)}]
		ambulance.bodies = Callable(map, "_vehicle_bodies")
		ambulance.call_to(walker.position, map.network, beside, around)
		toast.emit(tr("TOAST_AMBULANCE_COMING"))
	accident_changed.emit()
	return true


func _step_accident(delta: float, o: DrivingObservation) -> void:
	_accident_cooldown = maxf(_accident_cooldown - delta, 0.0)
	if accident.is_empty():
		# المثلث يُرفع حين يبتعد اللاعب بعد إكمال الإجراءات: لا يبقى في الشارع.
		if _triangle != null and _triangle.global_position.distance_to(car.global_position) > TRIANGLE_PICKUP_M:
			_remove_triangle()
		return
	var changed := false
	if not accident.stopped and o.speed() < PoliceStop.STOPPED_SPEED:
		accident.stopped = true
		changed = true
	if accident.hazards != o.hazards:
		accident.hazards = o.hazards
		changed = true
	if o.position.distance_to(accident.position) > float(accident.leave_m):
		issued.append(_issue("leaving_accident_scene", DriverRecord.SOURCE_ACCIDENT))
		end_drive(REASON_LEFT_ACCIDENT)
		return
	var done := true
	for step_id in ACCIDENT_STEPS:
		done = done and accident[step_id]
	if not _struck.is_empty():
		# صدم ماشٍ: السيارة تبقى واقفة حتى يُنقل المصاب، ثم تنتهي القيادة.
		if accident.stopped:
			car.held = true
		if done and _struck.taken:
			car.held = false
			accident = {}
			end_drive(REASON_STRUCK)
			return
		if changed:
			accident_changed.emit()
		return
	if done:
		accident = {}
		_accident_cooldown = ACCIDENT_COOLDOWN_S
		toast.emit(tr("TOAST_ACCIDENT_DONE"))
		changed = true
	if changed:
		accident_changed.emit()


func _place_triangle() -> void:
	_remove_triangle()
	var builder := MeshBuilder.new()
	var red := Color("d8281e")
	# مثلث قائم من ثلاثة أضلاع رفيعة.
	builder.add_box(Transform3D(Basis(), Vector3(0, 0.04, 0)), Vector3(0.46, 0.05, 0.05), red)
	for side: float in [-1.0, 1.0]:
		var lean := Basis(Vector3.BACK, side * deg_to_rad(30.0))
		builder.add_box(Transform3D(lean, Vector3(side * 0.115, 0.24, 0)), Vector3(0.05, 0.46, 0.05), red)
	_triangle = builder.build_instance("WarningTriangle")
	var body := car.global_transform
	var behind := body.origin - body.basis.z * (car.body_size.z * 0.5 + TRIANGLE_BEHIND_M)
	_triangle.transform = Transform3D(Basis(Vector3.UP, car.global_rotation.y), Vector3(behind.x, 0.0, behind.z))
	map.add_child(_triangle)


func _remove_triangle() -> void:
	if _triangle != null:
		_triangle.queue_free()
		_triangle = null


# ---------------------------------------------------------------------------
# القيادة النظيفة ونهاية القيادة
# ---------------------------------------------------------------------------

func _step_clean_driving(delta: float, o: DrivingObservation) -> void:
	if o.lane == null or o.speed() < 1.0 or stop.is_active() or not accident.is_empty():
		return
	_clean_time += delta
	if _clean_time < 60.0:
		return
	_clean_time = 0.0
	_clean_minutes += 1
	_award(int(enforcement.get("clean_minute_points", 10)))
	if _clean_minutes % int(enforcement.get("salute_after_clean_minutes", 3)) == 0:
		toast.emit(ContentDB.vo_line("officer_salute"))


func _award(points: int) -> void:
	clean_points_earned += points
	record.clean_points += points


## ينهي القيادة ويبني ملخصها. مخالفات الكاميرات تُكشف وتُخصم هنا.
func end_drive(reason: String) -> Dictionary:
	if ended:
		return {}
	ended = true
	car.held = false
	_end_call()
	# الخروج من القيادة لا يُسقط ما رآه رجل المرور ولم يُحرَّر بعد.
	var unsettled := pending.duplicate()
	if stop.state in [PoliceStop.State.ORDERED, PoliceStop.State.OFFICER_WALKING, PoliceStop.State.TALKING]:
		unsettled.append_array(stop.violations)
	for rule_id: String in unsettled:
		issued.append(_issue(rule_id, DriverRecord.SOURCE_OFFICER))
	pending.clear()
	var serious_in_drive := false
	for card: Dictionary in issued:
		serious_in_drive = serious_in_drive or record.is_serious(card.entry) or card.rule.get("gravest", false)
	if not serious_in_drive and camera_notices.is_empty() \
			and _clean_minutes >= int(enforcement.get("forgive_after_clean_minutes", 2)):
		record.forgive_one()
	var camera_cards: Array = []
	for rule_id: String in camera_notices:
		camera_cards.append(_issue(rule_id, DriverRecord.SOURCE_CAMERA))
	record.drive_seconds += drive_seconds
	record.distance_m += distance_m()
	# الاقتصاد: مكافأة المقاطع النظيفة وكلفة الوقود تدخلان الرصيد قبل الحفظ.
	var money: Dictionary = session.ledger.settle(record) if session.ledger != null else {}
	record.save()
	var summary := {
		"reason": reason,
		"seconds": drive_seconds,
		"distance_m": distance_m(),
		"officer": issued.duplicate(),
		"camera": camera_cards,
		"notes": drive_notes.duplicate(),
		"accidents": accidents_in_drive,
		"clean_points": clean_points_earned,
		"balance_iqd": record.balance_iqd,
		"suspended": record.suspended,
		"money": money,
	}
	drive_ended.emit(summary)
	return summary


func _notification(what: int) -> void:
	# التطبيق ذهب إلى الخلفية: يُحفظ السجل حتى لا يضيع إن أُغلق.
	if what == NOTIFICATION_APPLICATION_PAUSED and record != null:
		record.save()
