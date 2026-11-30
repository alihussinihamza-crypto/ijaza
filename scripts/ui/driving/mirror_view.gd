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
	var border := Color(0.08, 0.09, 0.1)
	var thickness := 4.0
	if adjusting:
		border = Color("f2b705")
		thickness = 6.0
	elif _flash > 0.0:
		border = Color("f5f5f2")
		thickness = 6.0
	draw_rect(area, border, false, thickness)
