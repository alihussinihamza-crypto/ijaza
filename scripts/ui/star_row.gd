class_name StarRow
extends Control
## صف نجوم مرسوم (لا حرف نجمة في الخط): المملوءة ما ناله اللاعب، والمفرّغة ما بقي.
## الاتجاه ثابت من اليسار إلى اليمين كالأرقام.

const GOLD := Color("f2b705")
const EMPTY := Color(1, 1, 1, 0.28)

var earned := 0:
	set(value):
		earned = value
		queue_redraw()
var total := 3
var star_size := 26.0


func _init(stars: int = 0, side: float = 26.0, of: int = 3) -> void:
	earned = stars
	star_size = side
	total = of
	layout_direction = Control.LAYOUT_DIRECTION_LTR
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(total * (star_size + 4.0), star_size)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER


func _draw() -> void:
	for i in total:
		var centre := Vector2(i * (star_size + 4.0) + star_size * 0.5 + 2.0, size.y * 0.5)
		var points := PackedVector2Array()
		for corner in 10:
			var radius := star_size * (0.5 if corner % 2 == 0 else 0.21)
			var angle := -PI * 0.5 + corner * PI / 5.0
			points.append(centre + Vector2(cos(angle), sin(angle)) * radius)
		if i < earned:
			draw_colored_polygon(points, GOLD)
		else:
			points.append(points[0])
			draw_polyline(points, EMPTY, 2.0, true)
