class_name PoliceStop
extends RefCounted
## تسلسل إيقاف رجل المرور: أمر التوقف، تقييم طريقة الوقوف، الحوار، بطاقة الغرامة، ثم الانصراف.
## منطق خالص: الدورية والشخصية والواجهة تتبعه. لا خيار فيه غير الامتثال: الهروب يُنهي القيادة.

signal ordered
## توقف اللاعب. notes: ملاحظات على طريقة الوقوف (معرّفات من rules.json).
signal pulled_over(notes: Array)
signal line_changed(line_id: String)
signal card_requested
signal fled
## outcome: OUTCOME_RELEASED أو OUTCOME_IMPOUND.
signal finished(outcome: String)

enum State { IDLE, ORDERED, OFFICER_WALKING, TALKING, CARD, CLOSING }

const OUTCOME_RELEASED := "released"
const OUTCOME_IMPOUND := "impound"
const LINE_GREETING := "officer_greeting"
const LINE_WINDOW := "officer_window"
const LINE_DOCUMENTS := "officer_documents"
const LINE_EXPLAIN := "officer_explain"
const LINE_FAREWELL := "officer_farewell"
const LINE_IMPOUND := "officer_impound"
const STOPPED_SPEED := 0.3
const STOPPED_FOR_S := 1.0
## بعد التوقف: الابتعاد هذه المسافة هروب.
const LEAVE_DISTANCE := 6.0
const STANDING_ORDER_M := 3.0

var state: State = State.IDLE
## معرّفات القواعد التي أُوقف اللاعب بسببها، بلا تكرار.
var violations: Array[String] = []
var notes: Array[String] = []
var line := ""
var outcome := ""
var stop_position := Vector2.ZERO
var time_ordered := 0.0
var distance_ordered := 0.0
var officer_walk_s := 4.0

var _flee_after_s := 35.0
var _flee_after_m := 350.0
var _still := 0.0
var _signalled := false
var _last_position := Vector2.ZERO
var _has_last := false
var _walk := 0.0
var _queue: Array[String] = []


func _init(enforcement: Dictionary = {}) -> void:
	_flee_after_s = float(enforcement.get("flee_after_s", 35.0))
	_flee_after_m = float(enforcement.get("flee_after_m", 350.0))
	officer_walk_s = float(enforcement.get("officer_walk_s", 4.0))


func is_active() -> bool:
	return state != State.IDLE


## اللاعب مأمور بالوقوف أو واقف لرجل المرور: وقوفه هنا ليس مخالفة وقوف.
func requires_stop() -> bool:
	return state != State.IDLE


func time_left() -> float:
	return maxf(_flee_after_s - time_ordered, 0.0)


func distance_left() -> float:
	return maxf(_flee_after_m - distance_ordered, 0.0)


## كم قطع رجل المرور من طريقه إلى نافذة السائق (0 إلى 1).
func walk_fraction() -> float:
	return clampf(_walk / officer_walk_s, 0.0, 1.0) if officer_walk_s > 0.0 else 1.0


## السيارة نُقلت قفزاً: القفزة ليست مسافة مقطوعة ولا ابتعاداً عن رجل المرور.
func forget_position(position: Vector2) -> void:
	_has_last = false
	if state > State.ORDERED:
		stop_position = position


## يبدأ الإيقاف. يعيد false إن كان إيقاف آخر جارياً.
func order(rule_ids: Array) -> bool:
	if state != State.IDLE:
		return false
	violations.clear()
	notes.clear()
	for id: String in rule_ids:
		add_violation(id)
	state = State.ORDERED
	time_ordered = 0.0
	distance_ordered = 0.0
	_still = 0.0
	_signalled = false
	_has_last = false
	outcome = ""
	line = ""
	ordered.emit()
	return true


## مخالفة تُرتكب قبل وصول رجل المرور تُضاف إلى الإيقاف نفسه.
func add_violation(rule_id: String) -> bool:
	if state in [State.TALKING, State.CARD, State.CLOSING] or violations.has(rule_id):
		return false
	violations.append(rule_id)
	return true


## context: speed, position (Vector2), handbrake, in_lane, right_signal, window_open،
## و officer_ready (true إن غاب): الدورية وقفت، فيبدأ رجل المرور مشيه. لا ينزل من سيارة ما زالت تتحرك.
func step(delta: float, context: Dictionary) -> void:
	var position: Vector2 = context.get("position", Vector2.ZERO)
	var speed := float(context.get("speed", 0.0))
	match state:
		State.ORDERED:
			time_ordered += delta
			if _has_last:
				distance_ordered += position.distance_to(_last_position)
			_last_position = position
			_has_last = true
			_signalled = _signalled or bool(context.get("right_signal", false))
			_still = _still + delta if speed < STOPPED_SPEED else 0.0
			if _still >= STOPPED_FOR_S:
				_on_pulled_over(context)
			elif time_ordered > _flee_after_s or distance_ordered > _flee_after_m:
				_flee()
		State.OFFICER_WALKING:
			if position.distance_to(stop_position) > LEAVE_DISTANCE:
				_flee()
				return
			if bool(context.get("officer_ready", true)):
				_walk += delta
			if _walk >= officer_walk_s:
				_on_officer_arrived(context)
		State.TALKING, State.CARD:
			if position.distance_to(stop_position) > LEAVE_DISTANCE:
				_flee()
		State.CLOSING:
			# انتهت المحاسبة ورجل المرور يودّع: من تحرك دون أن يضغط الزر لم يهرب.
			if position.distance_to(stop_position) > LEAVE_DISTANCE:
				advance()


## اللاعب أنهى السطر الحالي (ضغط الزر تحته). سطر الزجاج لا يمرّ حتى يُنزَل الزجاج.
func advance(window_open: bool = true) -> void:
	if state == State.CLOSING:
		state = State.IDLE
		line = ""
		finished.emit(outcome)
		return
	if state != State.TALKING:
		return
	if line == LINE_WINDOW and not window_open:
		return
	if _queue.is_empty():
		state = State.CARD
		line = ""
		card_requested.emit()
		return
	_say(_queue.pop_front())


## أُغلقت بطاقة الغرامة. impound: السيارة تُحجز وتنتهي القيادة.
func close_card(impound: bool) -> void:
	if state != State.CARD:
		return
	outcome = OUTCOME_IMPOUND if impound else OUTCOME_RELEASED
	state = State.CLOSING
	_say(LINE_IMPOUND if impound else LINE_FAREWELL)


func reset() -> void:
	state = State.IDLE
	violations.clear()
	notes.clear()
	line = ""


func _on_pulled_over(context: Dictionary) -> void:
	stop_position = context.get("position", Vector2.ZERO)
	# من جاءه الأمر وهو واقف أصلاً (عند إشارة مثلاً) لم يُتح له أن يؤشر ويتنحى: لا يُلام على ذلك.
	var had_a_chance := distance_ordered > STANDING_ORDER_M
	if not _signalled and had_a_chance:
		notes.append("pull_over_no_signal")
	if bool(context.get("in_lane", false)) and had_a_chance:
		notes.append("pull_over_in_lane")
	state = State.OFFICER_WALKING
	_walk = 0.0
	pulled_over.emit(notes.duplicate())


func _on_officer_arrived(context: Dictionary) -> void:
	if not bool(context.get("handbrake", false)):
		notes.append("pull_over_no_handbrake")
	state = State.TALKING
	_queue = [LINE_DOCUMENTS, LINE_EXPLAIN]
	if not bool(context.get("window_open", false)):
		_queue.push_front(LINE_WINDOW)
	_say(LINE_GREETING)


func _say(line_id: String) -> void:
	line = line_id
	line_changed.emit(line_id)


func _flee() -> void:
	state = State.IDLE
	line = ""
	fled.emit()
