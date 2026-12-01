class_name LaneBoundaries
extends RefCounted
## الخطوط الصفراء التي تحدّ المسار المحيطي والممر الداخلي في ساحة التدريب، ولمس العجلات لها (القرار 181).
## تعليمات الاختبار العملي كما زوّدها صاحب المشروع: «القيادة داخل المسار المحدد، وتجنّب ملامسة أو تجاوز
## الخط الأصفر أو حدود المسار».
## منطق هندسي خالص: الساحة تعطيه مواضع العجلات الأربع كل خطوة (observe)، وهو يعدّ مرات اللمس.
## الخطوط من تخطيط الساحة (lines) ما حمل منها boundary: صحيحاً.

## نصف عرض الإطار (م): الإطار يلمس الخط حين يقع أي جزء من عرضه على الطلاء.
const TYRE_HALF_WIDTH := 0.09
## اللمسة الجديدة لا تُعدّ قبل أن تبتعد العجلات كلها عن الطلاء بهذا القدر (م): ارتجاف على حافة الخط لمسة واحدة.
const CLEAR_MARGIN := 0.05
## خلايا البحث (م): كل عجلة تُقارن بقطع خليتها فقط.
const CELL := 2.0

## قطع الخطوط: [{a, b, half}] بالإحداثيات (x, z).
var segments: Array[Dictionary] = []
var touches := 0
## عجلة على خط الآن (أو لم تبتعد عنه بعد).
var touching := false
## موضع العجلة عند آخر لمسة، أو INF.
var last_touch := Vector2.INF

var _grid: Dictionary = {}


## lines: خطوط تخطيط الساحة كما هي. لا يؤخذ منها إلا ما حمل boundary.
func _init(lines: Array = []) -> void:
	for line: Dictionary in lines:
		if not bool(line.get("boundary", false)):
			continue
		var points: Array = line.get("points", [])
		var half := float(line.get("width", 0.15)) * 0.5
		var count := points.size() if bool(line.get("closed", false)) else points.size() - 1
		for i in count:
			var a := Vector2(points[i][0], points[i][1])
			var b := Vector2(points[(i + 1) % points.size()][0], points[(i + 1) % points.size()][1])
			_add(a, b, half)


func is_empty() -> bool:
	return segments.is_empty()


func _add(a: Vector2, b: Vector2, half: float) -> void:
	var index := segments.size()
	segments.append({"a": a, "b": b, "half": half})
	var reach := half + TYRE_HALF_WIDTH + CLEAR_MARGIN
	var low := _cell(Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2(reach, reach))
	var high := _cell(Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2(reach, reach))
	for x in range(low.x, high.x + 1):
		for y in range(low.y, high.y + 1):
			var key := Vector2i(x, y)
			if not _grid.has(key):
				_grid[key] = []
			(_grid[key] as Array).append(index)


func _cell(point: Vector2) -> Vector2i:
	return Vector2i(floori(point.x / CELL), floori(point.y / CELL))


## أقرب مسافة من طرف الإطار إلى طرف الطلاء (م): سالبة أو صفر حين يلمسه.
func clearance(wheel: Vector2) -> float:
	var best := INF
	for index: int in _grid.get(_cell(wheel), []):
		var segment: Dictionary = segments[index]
		var closest := Geometry2D.get_closest_point_to_segment(wheel, segment.a, segment.b)
		best = minf(best, wheel.distance_to(closest) - float(segment.half) - TYRE_HALF_WIDTH)
	return best


## يُنادى كل خطوة فيزياء بمواضع العجلات (x, z).
func observe(wheels: PackedVector2Array) -> void:
	var nearest := INF
	var at := Vector2.INF
	for wheel in wheels:
		var gap := clearance(wheel)
		if gap < nearest:
			nearest = gap
			at = wheel
	if nearest <= 0.0:
		if not touching:
			touches += 1
			last_touch = at
		touching = true
	elif nearest > CLEAR_MARGIN:
		touching = false


## السيارة نُقلت قفزاً (إنقاذ، إعادة): إن وُضعت على خط فلا تُحسب عليها لمسة حتى تبتعد عنه.
func forget() -> void:
	touching = true

