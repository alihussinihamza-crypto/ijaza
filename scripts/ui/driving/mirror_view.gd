class_name MirrorView
extends TouchControl
## مرآة على الشاشة: تعرض ما تراه كاميرا المرآة معكوساً أفقياً كالمرآة الحقيقية.
## النقر عليها يُحتسب نظرة في المرآة، والسحب عليها في وضع الضبط يغيّر اتجاهها.

signal glanced
signal adjusted(relative: Vector2)

const FLASH_S := 0.5

var texture: Texture2D
var active := true:
	set(value):
		if active != value:
			active = value
			queue_redraw()
var adjusting := false:
	set(value):
		adjusting = value
		queue_redraw()

var _flash := 0.0


func _init(minimum: Vector2) -> void:
	super()
	custom_minimum_size = minimum
	size = minimum


func _pointer_down(_position: Vector2) -> void:
	_flash = FLASH_S
	glanced.emit()
	queue_redraw()


func _pointer_move(_position: Vector2, relative: Vector2) -> void:
	if adjusting:
		adjusted.emit(relative)


func _process(delta: float) -> void:
	if _flash > 0.0:
		_flash -= delta
		if _flash <= 0.0:
			queue_redraw()


func _draw() -> void:
	var area := Rect2(Vector2.ZERO, size)
	if active and texture != null:
		# قلب أفقي حول منتصف المرآة، كما تعكس المرآة الحقيقية.
		draw_set_transform(Vector2(size.x, 0), 0.0, Vector2(-1, 1))
		draw_texture_rect(texture, area, false)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		draw_rect(area, Color(0.05, 0.06, 0.07, 0.9))
	# إطار مستدير كحلي داكن (يغطي زوايا الصورة)، ذهبي في وضع الضبط وأبيض لحظة النظرة.
	var frame := StyleBoxFlat.new()
	frame.draw_center = false
	frame.set_corner_radius_all(14)
	frame.anti_aliasing = true
	frame.set_border_width_all(5)
	frame.border_color = Color(0.03, 0.06, 0.14)
	frame.expand_margin_left = 3
	frame.expand_margin_right = 3
	frame.expand_margin_top = 3
	frame.expand_margin_bottom = 3
	if adjusting:
		frame.border_color = Color("ffc233")
		frame.set_border_width_all(7)
	elif _flash > 0.0:
		frame.border_color = Color("f4f6fb")
		frame.set_border_width_all(7)
	draw_style_box(frame, area)
