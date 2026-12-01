class_name WalkObstacles
extends RefCounted
## ما يقف على الأرض في طريق الماشي ولا يتحرك: جدران ومبانٍ وأعمدة وشواخص وشجر وحاويات وسيارات واقفة.
## كل عائق صندوق مسطّح بصيغة أجسام المركبات في PedestrianSim: {position, heading, half}
## (half.x نصف العرض، half.y نصف الطول على heading). شبكة مربعات تجعل السؤال عن نقطة لا يمرّ إلا بما حولها.

const CELL := 4.0
## أكبر هامش يُسأل به (نصف جسم الماشي وما يتركه بينه وبين العائق): الصندوق يُسجَّل في كل مربع يبلغه به.
const MAX_MARGIN := 0.8

var boxes: Array[Dictionary] = []
var _grid: Dictionary = {}


func add_box(center: Vector2, heading: Vector2, half: Vector2, label: String = "") -> void:
	var direction := heading.normalized() if heading.length() > 0.001 else Vector2(0, 1)
	var box := {"position": center, "heading": direction, "half": half, "label": label}
	var index := boxes.size()
	boxes.append(box)
	# كل مربع يلمسه الصندوق (بنصف قطره المحيط) يحمل رقمه.
	var reach := half.length() + MAX_MARGIN
	var low := _cell(center - Vector2(reach, reach))
	var high := _cell(center + Vector2(reach, reach))
	for x in range(low.x, high.x + 1):
		for y in range(low.y, high.y + 1):
			var key := Vector2i(x, y)
			if not _grid.has(key):
				_grid[key] = []
			(_grid[key] as Array).append(index)


## عمود أو جذع: مربع بنصف عرض radius.
func add_post(center: Vector2, radius: float, label: String = "") -> void:
	add_box(center, Vector2(0, 1), Vector2(radius, radius), label)


func size() -> int:
	return boxes.size()


func is_empty() -> bool:
	return boxes.is_empty()


## العوائق التي قد تبلغها نقطة ضمن reach متراً.
func near(point: Vector2, reach: float) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var seen := {}
	var low := _cell(point - Vector2(reach, reach))
	var high := _cell(point + Vector2(reach, reach))
	for x in range(low.x, high.x + 1):
		for y in range(low.y, high.y + 1):
			var key := Vector2i(x, y)
			if not _grid.has(key):
				continue
			for index: int in _grid[key]:
				if seen.has(index):
					continue
				seen[index] = true
				found.append(boxes[index])
	return found


## العائق الذي تقع فيه النقطة (موسَّعاً بـ margin)، أو قاموس فارغ.
func hit(point: Vector2, margin: float) -> Dictionary:
	var key := _cell(point)
	if not _grid.has(key):
		return {}
	for index: int in _grid[key]:
		if inside(boxes[index], point, margin):
			return boxes[index]
	return {}


func blocks(point: Vector2, margin: float) -> bool:
	return not hit(point, margin).is_empty()


## أقصر إزاحة تُخرج النقطة من الصندوق (موسَّعاً بـ margin). صفر إن كانت خارجه.
static func push_out(box: Dictionary, point: Vector2, margin: float) -> Vector2:
	var heading: Vector2 = box.heading
	var side := Vector2(-heading.y, heading.x)
	var half: Vector2 = box.half
	var offset: Vector2 = point - (box.position as Vector2)
	var along := offset.dot(heading)
	var across := offset.dot(side)
	var out_along := half.y + margin - absf(along)
	var out_across := half.x + margin - absf(across)
	if out_along <= 0.0 or out_across <= 0.0:
		return Vector2.ZERO
	if out_across < out_along:
		return side * (out_across + 0.001) * (1.0 if across >= 0.0 else -1.0)
	return heading * (out_along + 0.001) * (1.0 if along >= 0.0 else -1.0)


static func inside(box: Dictionary, point: Vector2, margin: float) -> bool:
	var offset: Vector2 = point - (box.position as Vector2)
	var heading: Vector2 = box.heading
	var half: Vector2 = box.half
	return absf(offset.dot(heading)) < half.y + margin and absf(offset.dot(Vector2(-heading.y, heading.x))) < half.x + margin


func _cell(point: Vector2) -> Vector2i:
	return Vector2i(floori(point.x / CELL), floori(point.y / CELL))
