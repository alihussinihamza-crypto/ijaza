class_name YardCourse
extends RefCounted
## مناورات المسار المحيطي في ساحة التدريب: اللفّات في اتجاه الأسهم، الوقوف عند خطوط التوقف،
## البدء على المنحدر («الرمبة»)، والانعطاف إلى الممر الداخلي بالإشارة. منطق هندسي خالص على المستوى الأفقي:
## الساحة تعطيه موضع السيارة وسرعتها وإشارتها وحال محركها كل خطوة (observe)، وهو يقيس ويعدّ.
##
## كل موضع يُقاس بالمسافة s على خط وسط المسار باتجاه السير (data/maps/training_yard.json: course.centerline).
## حدود الرمبة (مدة الوقوف، أقصى رجوع) من تعليمات الاختبار العملي كما زوّدها صاحب المشروع، وتصل من
## data/exam.json (limits في مرحلة الساحة، القرار 182). بقية الحدود هنا من تصميم اللعبة (القرار 161).

## السيارة على المسار ما دام مركزها لا يبعد عن خط الوسط أكثر من نصف العرض وهذا الهامش.
const LANE_MARGIN := 0.8
## واقفة: أبطأ من هذا (م/ث).
const STOPPED_SPEED := 0.15
## الوقوف عند خط التوقف يُحسب ما دامت مقدمة السيارة قبله بهذا المدى (م)، أو تجاوزته بالقليل.
const STOP_REACH := 4.0
const STOP_OVERRUN := 0.3
## على المنحدر: محاولة البدء تُفتح بوقوف تام نصف ثانية على الأقل، وتُختم بتقدّم مترين عن موضع الوقوف
## (أو بالرجوع حتى النزول عن المنحدر).
const HILL_HOLD_S := 0.5
const HILL_MOVE_OFF := 2.0
## مركز السيارة على السفح أو القمة: من هذا البعد عن قدم المنحدر.
const HILL_FROM := 1.5
## الانعطاف إلى الممر: الخروج من المسار على بعد هذا المدى (م) من فتحته، والإشارة مشتعلة في آخر هذه المدة (ث).
const ENTRY_REACH := 8.0
const SIGNAL_MEMORY_S := 3.0

## خُتمت محاولة بدء على المنحدر: {stop_s، rollback_m، stalled، good}.
signal hill_attempt_finished(attempt: Dictionary)

var points := PackedVector2Array()
var cumulative := PackedFloat32Array()
var length := 0.0
var lane_width := 3.6
## [{id, s}]
var stop_lines: Array[Dictionary] = []
var hill_from := -1.0
var hill_to := -1.0
## حدود الرمبة: أقل وقوف وأطوله (ث)، وأقصى رجوع (م). بلا حدود من الملف لا تُرفض محاولة.
var stop_min_s := 0.0
var stop_max_s := INF
var rollback_max_m := INF
## فتحات الخروج من المسار: [{id, s, side}]، side 1 يسار و -1 يمين.
var entries: Array[Dictionary] = []

var laps := 0
var stop_lines_stopped := 0
var stop_lines_run := 0
## محاولات بدء على المنحدر خُتمت، وما صحّ منها بكل حدوده، وما رجع فيها أكثر من الحد، وما انطفأ فيها المحرك.
var hill_attempts := 0
var hill_starts := 0
var rolled_back := 0
var hill_stalls := 0
## آخر محاولة خُتمت، أو قاموس فارغ.
var last_attempt: Dictionary = {}
## مرات الانعطاف من المسار إلى الممر، وما كان منها بلا إشارة.
var corridor_turns := 0
var corridor_turns_unsignalled := 0

var _s := -1.0
var _front := -1.0
var _index := -1
var _progress := 0.0
var _ready: Dictionary = {}
var _still := 0.0
## المحاولة المفتوحة على المنحدر: {stop_s، run، hold، rollback_m، stalled}، أو فارغ.
var _attempt: Dictionary = {}
## منذ متى (ث) لم تشتعل إشارة اليسار، وإشارة اليمين.
var _signal_age := {1: INF, -1: INF}


## course: قسم course من تخطيط الساحة. ramp: المنحدر الذي يسمّيه course.hill، أو قاموس فارغ.
## limits: حدود مرحلة الساحة في data/exam.json (ramp_stop_min_s، ramp_stop_max_s، ramp_rollback_max_m).
func _init(course: Dictionary = {}, ramp: Dictionary = {}, limits: Dictionary = {}) -> void:
	stop_min_s = float(limits.get("ramp_stop_min_s", stop_min_s))
	stop_max_s = float(limits.get("ramp_stop_max_s", stop_max_s))
	rollback_max_m = float(limits.get("ramp_rollback_max_m", rollback_max_m))
	lane_width = float(course.get("lane_width", lane_width))
	for point: Array in course.get("centerline", []):
		points.append(Vector2(point[0], point[1]))
	var total := 0.0
	for i in points.size():
		cumulative.append(total)
		total += points[i].distance_to(points[(i + 1) % points.size()])
	length = total
	for line: Dictionary in course.get("stop_lines", []):
		stop_lines.append({"id": str(line.id), "s": project(Vector2(line.position[0], line.position[1])).x})
	for entry: Dictionary in course.get("entries", []):
		entries.append({"id": str(entry.id), "s": project(Vector2(entry.position[0], entry.position[1])).x,
			"side": -1 if str(entry.get("side", "left")) == "right" else 1})
	_index = -1
	if not ramp.is_empty():
		var foot := project(Vector2(ramp.start[0], ramp.start[1])).x
		hill_from = foot + HILL_FROM
		hill_to = foot + float(ramp.up) + float(ramp.top)


func is_empty() -> bool:
	return points.size() < 2


## أقرب نقطة على خط الوسط: (s، البعد الجانبي عنه).
func project(point: Vector2) -> Vector2:
	var best := Vector2(0.0, INF)
	var count := points.size()
	var from := 0
	var to := count
	if _index >= 0:
		# قرب الموضع السابق تكفي نافذة صغيرة: السيارة لا تقطع أكثر من بضعة أمتار في خطوة.
		from = _index - 12
		to = _index + 12
	var best_index := -1
	for k in range(from, to):
		var i := posmod(k, count)
		var a := points[i]
		var b := points[(i + 1) % count]
		var ab := b - a
		var t := clampf((point - a).dot(ab) / maxf(ab.length_squared(), 0.000001), 0.0, 1.0)
		var distance := point.distance_to(a + ab * t)
		if distance < best.y:
			best = Vector2(cumulative[i] + ab.length() * t, distance)
			best_index = i
	if _index >= 0 and best.y > lane_width:
		# النافذة فقدت السيارة (قفزة): بحث كامل.
		_index = -1
		return project(point)
	_index = best_index
	return best


## فرق بين موضعين على المسار المغلق، في (-length/2, length/2].
func delta_s(to_s: float, from_s: float) -> float:
	var d := fposmod(to_s - from_s + length * 0.5, length) - length * 0.5
	return d


## اتجاه السير عند s.
func tangent_at(s: float) -> Vector2:
	var count := points.size()
	for i in count:
		var end := cumulative[i + 1] if i + 1 < count else length
		if s <= end:
			return (points[(i + 1) % count] - points[i]).normalized()
	return (points[1] - points[0]).normalized()


## يُنادى كل خطوة فيزياء. center: مركز السيارة (x, z)، forward: اتجاه مقدمتها، speed: سرعتها الأمامية،
## half_length: نصف طولها، indicator: الإشارة المشتعلة (1 يسار، -1 يمين، 0 لا شيء)، engine_ok: المحرك دائر لم ينطفئ.
func observe(center: Vector2, forward: Vector2, speed: float, delta: float, half_length: float,
		indicator: int = 0, engine_ok: bool = true) -> void:
	if is_empty():
		return
	for side: int in [1, -1]:
		_signal_age[side] = 0.0 if indicator == side else float(_signal_age[side]) + delta
	var hit := project(center)
	if hit.y > lane_width * 0.5 + LANE_MARGIN:
		# خارج المسار (في الساحة الداخلية): لا لفّة ولا خط توقف يُحسب.
		if _s >= 0.0:
			_watch_entries(_s)
		_leave()
		return
	var s := hit.x
	var ahead := 1.0 if forward.dot(tangent_at(s)) >= 0.0 else -1.0
	var front := fposmod(s + half_length * ahead, length)
	var still := absf(speed) < STOPPED_SPEED
	if _s >= 0.0:
		_progress += delta_s(s, _s)
		if _progress >= length:
			laps += 1
			_progress -= length
		_watch_stop_lines(front, still)
	_watch_hill(s, still, delta, engine_ok)
	_s = s
	_front = front


## السيارة نُقلت قفزاً (إنقاذ، إعادة): ما كان قبل النقل لا يُكمَل بعده.
func forget() -> void:
	_leave()
	_progress = 0.0
	_index = -1
	last_attempt = {}


func _leave() -> void:
	_s = -1.0
	_front = -1.0
	_ready.clear()
	_still = 0.0
	_attempt.clear()


## خرجت السيارة من المسار وآخر موضع لها عليه s: إن كان عند فتحة فهو انعطاف إليها، بإشارة أو بدونها.
func _watch_entries(s: float) -> void:
	for entry: Dictionary in entries:
		if absf(delta_s(s, float(entry.s))) <= ENTRY_REACH:
			corridor_turns += 1
			if float(_signal_age[int(entry.side)]) > SIGNAL_MEMORY_S:
				corridor_turns_unsignalled += 1
			return


func _watch_stop_lines(front: float, still: bool) -> void:
	for line: Dictionary in stop_lines:
		var before := delta_s(float(line.s), front)
		if still and before >= -STOP_OVERRUN and before <= STOP_REACH:
			_ready[line.id] = true
		var was_before := delta_s(float(line.s), _front)
		if was_before > 0.0 and before <= 0.0 and before > -STOP_REACH:
			# عبرت المقدمة الخط باتجاه السير.
			if _ready.get(line.id, false):
				stop_lines_stopped += 1
			else:
				stop_lines_run += 1
			_ready.erase(line.id)
		elif before > STOP_REACH:
			_ready.erase(line.id)


func _watch_hill(s: float, still: bool, delta: float, engine_ok: bool) -> void:
	if hill_from < 0.0:
		return
	if _attempt.is_empty():
		var on_hill := delta_s(s, hill_from) >= 0.0 and delta_s(s, hill_to) <= 0.0
		_still = _still + delta if still and on_hill else 0.0
		if _still >= HILL_HOLD_S:
			# وقوف تام على السفح أو القمة: تبدأ المحاولة، ووقتها من لحظة الوقوف.
			_attempt = {"stop_s": _still, "run": _still, "hold": s, "rollback_m": 0.0, "stalled": not engine_ok}
		return
	if still:
		_attempt.run = float(_attempt.run) + delta
		_attempt.stop_s = maxf(float(_attempt.stop_s), float(_attempt.run))
		# موضع الوقوف أعلى ما وقفت عنده السيارة: الرجوع يُقاس منه، والزحف الأمامي ثم الوقوف يرفعه.
		if delta_s(s, float(_attempt.hold)) > 0.0:
			_attempt.hold = s
	else:
		_attempt.run = 0.0
	var moved := delta_s(s, float(_attempt.hold))
	_attempt.rollback_m = maxf(float(_attempt.rollback_m), -moved)
	if not engine_ok:
		_attempt.stalled = true
	if moved > HILL_MOVE_OFF or moved < -HILL_FROM * 2.0:
		# انطلق صاعداً، أو رجع حتى نزل عن المنحدر.
		_finish_attempt()


func _finish_attempt() -> void:
	var stop_s := float(_attempt.stop_s)
	var rollback := float(_attempt.rollback_m)
	var stalled := bool(_attempt.stalled)
	var good := stop_s >= stop_min_s and stop_s <= stop_max_s and rollback <= rollback_max_m and not stalled
	hill_attempts += 1
	hill_starts += 1 if good else 0
	rolled_back += 1 if rollback > rollback_max_m else 0
	hill_stalls += 1 if stalled else 0
	last_attempt = {"stop_s": stop_s, "rollback_m": rollback, "stalled": stalled, "good": good}
	_attempt = {}
	_still = 0.0
	hill_attempt_finished.emit(last_attempt)


## المحاولة المفتوحة على المنحدر إن وُجدت، وإلا آخر محاولة خُتمت.
func hill_attempt() -> Dictionary:
	return _attempt if not _attempt.is_empty() else last_attempt


## ما تبلّغه الساحة لمهمات الأكاديمية والاختبار (انظر DrivingSession.MISSION_FACTS).
## hill_stop_s و hill_rollback_m للمحاولة المفتوحة أو آخر محاولة، وتزيد في أثنائها (للاختبار أن يرسب فور تجاوز الحد).
func facts() -> Dictionary:
	var attempt := hill_attempt()
	return {"laps": laps, "stop_lines_stopped": stop_lines_stopped, "stop_lines_run": stop_lines_run,
		"hill_starts": hill_starts, "rolled_back": rolled_back, "hill_attempts": hill_attempts,
		"hill_stop_s": float(attempt.get("stop_s", 0.0)), "hill_rollback_m": float(attempt.get("rollback_m", 0.0)),
		"hill_stalls": hill_stalls + (1 if bool(_attempt.get("stalled", false)) else 0),
		"corridor_turns": corridor_turns, "corridor_turns_unsignalled": corridor_turns_unsignalled}
