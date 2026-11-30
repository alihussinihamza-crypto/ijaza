class_name TrafficAgent
extends RefCounted
## مركبة مرور واحدة في المحاكاة: موضعها على مسار وسرعتها ونيّتها. بلا رسم ولا فيزياء.

var id := 0
var spec: Dictionary = {}
var length := 4.4
var width := 1.7
var color := Color.WHITE
var segment: LaneSegment
## موضع مركز المركبة على المقطع بالمتر.
var s := 0.0
var speed := 0.0
var acceleration := 0.0
## المقطع الذي ستدخله بعد الحالي (الوصلة المختارة عند التقاطع).
var route_next: LaneSegment
## سائق أسرع أو أبطأ قليلاً من حد السرعة.
var desired_factor := 1.0
## الوصلة المحجوزة لها داخل التقاطع.
var claimed: LaneSegment
## وقت وصولها إلى طابور التقاطع، أو -1.
var arrival_time := -1.0
var has_stopped := false
var stationary_time := 0.0
## وقوف لتحميل راكب: الثواني الباقية، ثم مهلة قبل وقوف آخر.
var pause_timer := 0.0
var pause_cooldown := 0.0
var crashed_timer := 0.0
## بعض السائقين لا يعطون إشارة (معامل الفوضى).
var signals_turns := true


func front() -> float:
	return s + length * 0.5


func rear() -> float:
	return s - length * 0.5


func position() -> Vector2:
	return segment.position_at(s)


func direction() -> Vector2:
	return segment.direction_at(s)


## 1 إشارة يسار، -1 يمين، 0 بلا إشارة.
func indicator() -> int:
	if not signals_turns:
		return 0
	var turning := segment if segment.kind == LaneSegment.Kind.CONNECTOR else route_next
	if turning == null or turning.kind != LaneSegment.Kind.CONNECTOR:
		return 0
	match turning.turn:
		LaneSegment.Turn.LEFT, LaneSegment.Turn.UTURN:
			return 1
		LaneSegment.Turn.RIGHT:
			return -1
	return 0


func hazards() -> bool:
	return pause_timer > 0.0 or crashed_timer > 0.0


func braking() -> bool:
	return acceleration < -0.7 or speed < 0.15
