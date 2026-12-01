class_name LaneSegment
extends RefCounted
## مقطع من مسار: خط متعدد النقاط تسير عليه المركبات في اتجاه واحد.
## ثلاثة أنواع: مسار داخل إلى التقاطع، وصلة داخل صندوق التقاطع، مسار خارج منه.
## الإحداثيات في المستوى الأفقي: Vector2(x, z).

enum Kind { ARM_IN, CONNECTOR, ARM_OUT }
enum Turn { STRAIGHT, RIGHT, LEFT, UTURN }

var id := 0
var kind: Kind = Kind.ARM_IN
var turn: Turn = Turn.STRAIGHT
var points := PackedVector2Array()
var length := 0.0
## السرعة التي تسير بها مركبات المرور على المقطع بالمتر/ثانية (أبطأ في الانعطاف).
var speed_limit := 8.0
## حد السرعة المكتوب على الشاخصة لهذا الطريق بالمتر/ثانية: هو ما يُحاسَب عليه اللاعب.
var posted_limit := 8.0
var next: Array[LaneSegment] = []
## للوصلة: المسار الداخل الذي تبدأ منه.
var previous: LaneSegment
## المقاطع التي تصبّ في هذا المقطع (للنظر إلى القادمين من القطعة السابقة).
var feeders: Array[LaneSegment] = []
var junction: RoadJunction
## اسم الذراع (n, e, s, w) ورقم المسار فيها (0 الأقرب للوسط).
var arm := ""
var lane_index := 0
var cell := Vector2i.ZERO
## مدخل إلى الخريطة أو مخرج منها عند حافتها.
var is_entry := false
var is_exit := false
## ذراع فرعية في تقاطع يُلزم الفرعي بالتوقف.
var is_minor := false
## موضع خط التوقف على المسار الداخل (بالمتر من بدايته).
var stop_s := 0.0
## مناطق بطيئة (مطبات، سيطرات): كل عنصر Vector3(من، إلى، السرعة).
var slow_zones: Array[Vector3] = []
## المقطع يمرّ داخل سيطرة (كله).
var checkpoint := false
## الوصلات التي تتقاطع مع هذه الوصلة أو تندمج معها.
var conflicts: Array[LaneSegment] = []
## المركبات الموجودة على المقطع الآن، وعدد من حُجزت لهم الوصلة ولم يغادروها بعد.
var vehicles: Array = []
var claims := 0

var _cumulative := PackedFloat32Array()


func set_points(new_points: PackedVector2Array) -> void:
	points = new_points
	_cumulative.resize(points.size())
	length = 0.0
	for i in points.size():
		if i > 0:
			length += points[i - 1].distance_to(points[i])
		_cumulative[i] = length
	stop_s = length


func position_at(s: float) -> Vector2:
	var index := _index_for(s)
	var span := _cumulative[index + 1] - _cumulative[index]
	var t := 0.0 if span <= 0.0 else (s - _cumulative[index]) / span
	return points[index].lerp(points[index + 1], clampf(t, 0.0, 1.0))


func direction_at(s: float) -> Vector2:
	var index := _index_for(s)
	return (points[index + 1] - points[index]).normalized()


## حد السرعة عند موضع، مع المناطق البطيئة.
func limit_at(s: float) -> float:
	for zone in slow_zones:
		if s >= zone.x and s <= zone.y:
			return minf(speed_limit, zone.z)
	return speed_limit


## أقرب منطقة بطيئة أمام الموضع: Vector2(المسافة إليها، سرعتها)، أو (INF, 0).
func next_slow_zone(s: float) -> Vector2:
	var best := Vector2(INF, 0.0)
	for zone in slow_zones:
		if zone.y > s and zone.x - s < best.x:
			best = Vector2(maxf(zone.x - s, 0.0), zone.z)
	return best


## إسقاط نقطة على المقطع: Vector2(الموضع على المسار، البعد الجانبي المطلق).
func project(point: Vector2) -> Vector2:
	var best := Vector2(0.0, INF)
	for i in points.size() - 1:
		var a := points[i]
		var b := points[i + 1]
		var along := b - a
		var span := along.length_squared()
		var t := 0.0 if span <= 0.0 else clampf((point - a).dot(along) / span, 0.0, 1.0)
		var distance := point.distance_to(a + along * t)
		if distance < best.y:
			best = Vector2(_cumulative[i] + sqrt(span) * t, distance)
	return best


func _index_for(s: float) -> int:
	var last := points.size() - 2
	for i in last + 1:
		if s <= _cumulative[i + 1]:
			return i
	return maxi(last, 0)
