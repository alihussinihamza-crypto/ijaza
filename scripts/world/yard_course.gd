class_name YardCourse
extends RefCounted
## مناورات المسار المحيطي في ساحة التدريب: اللفّات في اتجاه الأسهم، الوقوف عند خطوط التوقف،
## والبدء على المنحدر (وقوف عليه ثم انطلاق دون رجوع). منطق هندسي خالص على المستوى الأفقي:
## الساحة تعطيه موضع السيارة وسرعتها كل خطوة (observe)، وهو يعدّ.
##
## كل موضع يُقاس بالمسافة s على خط وسط المسار باتجاه السير (data/maps/training_yard.json: course.centerline).
## حدود القياس هنا من تصميم اللعبة (القرار 161)، لا من تعليمات الاختبار الرسمي.

## السيارة على المسار ما دام مركزها لا يبعد عن خط الوسط أكثر من نصف العرض وهذا الهامش.
const LANE_MARGIN := 0.8
## واقفة: أبطأ من هذا (م/ث).
const STOPPED_SPEED := 0.15
## الوقوف عند خط التوقف يُحسب ما دامت مقدمة السيارة قبله بهذا المدى (م)، أو تجاوزته بالقليل.
const STOP_REACH := 4.0
const STOP_OVERRUN := 0.3
## على المنحدر: وقوف ثانية على الأقل، ثم تقدّم مترين. الرجوع أكثر من نصف متر عن موضع الوقوف «رجوع».
const HILL_HOLD_S := 1.0
const HILL_MOVE_OFF := 2.0
const HILL_ROLLBACK := 0.5
## مركز السيارة على السفح أو القمة: من هذا البعد عن قدم المنحدر.
const HILL_FROM := 1.5

var points := PackedVector2Array()
var cumulative := PackedFloat32Array()
var length := 0.0
var lane_width := 3.6
## [{id, s}]
var stop_lines: Array[Dictionary] = []
var hill_from := -1.0
var hill_to := -1.0

var laps := 0
var stop_lines_stopped := 0
var stop_lines_run := 0
var hill_starts := 0
var rolled_back := 0

var _s := -1.0
var _front := -1.0
var _index := -1
var _progress := 0.0
var _ready: Dictionary = {}
var _still := 0.0
var _hold := -1.0
var _hold_rolled := false


## course: قسم course من تخطيط الساحة. ramp: المنحدر الذي يسمّيه course.hill، أو قاموس فارغ.
func _init(course: Dictionary = {}, ramp: Dictionary = {}) -> void:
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
## half_length: نصف طولها.
func observe(center: Vector2, forward: Vector2, speed: float, delta: float, half_length: float) -> void:
	if is_empty():
		return
	var hit := project(center)
	if hit.y > lane_width * 0.5 + LANE_MARGIN:
		# خارج المسار (في الساحة الداخلية): لا لفّة ولا خط توقف يُحسب.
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
	_watch_hill(s, still, delta)
	_s = s
	_front = front


## السيارة نُقلت قفزاً (إنقاذ، إعادة): ما كان قبل النقل لا يُكمَل بعده.
func forget() -> void:
	_leave()
	_progress = 0.0
	_index = -1


func _leave() -> void:
	_s = -1.0
	_front = -1.0
	_ready.clear()
	_still = 0.0
	_hold = -1.0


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


func _watch_hill(s: float, still: bool, delta: float) -> void:
	if hill_from < 0.0:
		return
	var on_hill := delta_s(s, hill_from) >= 0.0 and delta_s(s, hill_to) <= 0.0
	_still = _still + delta if still and on_hill else 0.0
	if _hold < 0.0 and _still >= HILL_HOLD_S:
		_hold = s
		_hold_rolled = false
	if _hold < 0.0:
		return
	var moved := delta_s(s, _hold)
	if moved < -HILL_ROLLBACK and not _hold_rolled:
		rolled_back += 1
		_hold_rolled = true
	if moved > HILL_MOVE_OFF:
		if not _hold_rolled:
			hill_starts += 1
		_hold = -1.0
	elif moved < -HILL_FROM * 2.0:
		# رجع حتى نزل عن المنحدر: انتهت المحاولة.
		_hold = -1.0


## ما تبلّغه الساحة لمهمات الأكاديمية والاختبار (انظر DrivingSession.MISSION_FACTS).
func facts() -> Dictionary:
	return {"laps": laps, "stop_lines_stopped": stop_lines_stopped, "stop_lines_run": stop_lines_run,
		"hill_starts": hill_starts, "rolled_back": rolled_back}
