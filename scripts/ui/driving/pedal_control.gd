class_name PedalControl
extends TouchControl
## دواسة تناظرية: قوة الضغط بحسب موضع الإصبع. أعلى الدواسة ضغط كامل، وأسفلها ضغط خفيف.

const MIN_PRESS := 0.2
const RISE_RATE := 5.0
const FALL_RATE := 9.0

## قيمة الدواسة بعد التنعيم، من 0 إلى 1 (موضع الإصبع).
var value := 0.0
## منحنى الاستجابة (القرار 372): ما تطلبه الدواسة = value ^ curve. فوق 1 يعطي تحكماً أدق في الضغط الخفيف
## (زحف هادئ، فرملة ناعمة قبل الوقوف) ويبقى أعلى الدواسة ضغطاً كاملاً.
var curve := 1.0
var label_key := ""
var color := Color("f5f5f2")

var _target := 0.0


func _init(key: String, pedal_color: Color, minimum: Vector2) -> void:
	super()
	label_key = key
	color = pedal_color
	custom_minimum_size = minimum
	size = minimum


## قيمة الضغط لموضع إصبع عمودي داخل دواسة بارتفاع معيّن.
static func press_for(y: float, height: float) -> float:
	return clampf(1.0 - y / maxf(height, 1.0), MIN_PRESS, 1.0)


## ما يصل إلى السيارة: موضع الإصبع بعد منحنى الاستجابة.
func output() -> float:
	return response(value, curve)


static func response(amount: float, exponent: float) -> float:
	return pow(clampf(amount, 0.0, 1.0), exponent)


func _pointer_down(position: Vector2) -> void:
	_target = press_for(position.y, size.y)


func _pointer_move(position: Vector2, _relative: Vector2) -> void:
	_target = press_for(position.y, size.y)


func _pointer_up() -> void:
	_target = 0.0


func _process(delta: float) -> void:
	var rate := RISE_RATE if _target > value else FALL_RATE
	var next := move_toward(value, _target, rate * delta)
	if next != value:
		value = next
		queue_redraw()


func _notification(what: int) -> void:
	super(what)
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		queue_redraw()


func _draw() -> void:
	var box := StyleBoxFlat.new()
	box.set_corner_radius_all(14)
	box.bg_color = Color(0.11, 0.12, 0.14, 0.86)
	box.set_border_width_all(3)
	box.border_color = color
	draw_style_box(box, Rect2(Vector2.ZERO, size))
	# مقدار الضغط يظهر كعمود يرتفع من الأسفل.
	var fill := (size.y - 8.0) * value
	if fill > 1.0:
		var bar := color
		bar.a = 0.55
		draw_rect(Rect2(4, size.y - 4 - fill, size.x - 8, fill), bar)
	for i in 4:
		var y := size.y * (0.18 + 0.16 * i)
		draw_line(Vector2(size.x * 0.22, y), Vector2(size.x * 0.78, y), Color(1, 1, 1, 0.25), 3.0)
	var font := UiTheme.font_bold
	var text := tr(label_key)
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	draw_string(font, Vector2((size.x - width) * 0.5, size.y - 14), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("f5f5f2"))
