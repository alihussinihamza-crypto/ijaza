class_name RoadJunction
extends RefCounted
## صندوق تقاطع: يجمع الوصلات بين الأذرع ونوع التحكم فيها.

## none: بلا تحكم. signals: إشارة ضوئية. stop_minor: الفرعي يتوقف ويعطي الأسبقية للرئيسي.
var control := "none"
var center := Vector2.ZERO
var half := 6.0
var cell := Vector2i.ZERO
var connectors: Array[LaneSegment] = []
var in_lanes: Array[LaneSegment] = []
var lights: SignalController


func contains(point: Vector2, margin: float = 0.0) -> bool:
	return absf(point.x - center.x) <= half + margin and absf(point.y - center.y) <= half + margin
