class_name SteeringControl
extends TouchControl
## المقود: يُدار بسحب الإصبع حول مركزه، ويعود للوسط عند رفعه. الضغط على وسطه منبّه.

signal horn_changed(sounding: bool)

const BASE_MAX_ANGLE := 2.5
const RETURN_RATE := 6.0
const HUB_FRACTION := 0.34

## من -1 (أقصى اليمين) إلى 1 (أقصى اليسار).
var steer := 0.0
var sensitivity := 1.0

var _angle := 0.0
var _grab := 0.0
var _on_hub := false


func _init(diameter: float = 260.0) -> void:
	super()
	custom_minimum_size = Vector2(diameter, diameter)
	size = custom_minimum_size


func max_angle() -> float:
	return BASE_MAX_ANGLE / maxf(sensitivity, 0.1)


func _pointer_down(position: Vector2) -> void:
	var offset := position - size * 0.5
	if offset.length() < size.x * 0.5 * HUB_FRACTION:
		_on_hub = true
		horn_changed.emit(true)
	else:
		_grab = offset.angle()


func _pointer_move(position: Vector2, _relative: Vector2) -> void:
	if _on_hub:
		return
	var angle := (position - size * 0.5).angle()
	# زاوية الشاشة تزيد مع عقارب الساعة، أي مع الانعطاف يميناً.
	_angle = clampf(_angle + wrapf(angle - _grab, -PI, PI), -max_angle(), max_angle())
	_grab = angle
	_apply()


func _pointer_up() -> void:
	if _on_hub:
		_on_hub = false
		horn_changed.emit(false)


func _process(delta: float) -> void:
	if (not is_held() or _on_hub) and _angle != 0.0:
		_angle = lerpf(_angle, 0.0, clampf(RETURN_RATE * delta, 0.0, 1.0))
		if absf(_angle) < 0.004:
			_angle = 0.0
		_apply()


func _apply() -> void:
	steer = -_angle / max_angle()
	queue_redraw()


func _notification(what: int) -> void:
	super(what)
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		queue_redraw()


func _draw() -> void:
	var center := size * 0.5
	var radius := size.x * 0.5 - 12.0
	draw_circle(center, radius + 10.0, Color(0, 0, 0, 0.28))
	draw_arc(center, radius, 0.0, TAU, 48, Color(0.1, 0.11, 0.13, 0.95), 24.0, true)
	draw_arc(center, radius, 0.0, TAU, 48, Color(1, 1, 1, 0.35), 3.0, true)
	var spoke := Color(0.16, 0.17, 0.2, 0.95)
	for base: float in [PI, 0.0, PI * 0.5]:
		var direction := Vector2.from_angle(base + _angle)
		draw_line(center + direction * size.x * 0.12, center + direction * (radius - 8.0), spoke, 20.0, true)
	# علامة أعلى المقود تُظهر مقدار الدوران.
	var top := Vector2.from_angle(-PI * 0.5 + _angle)
	draw_line(center + top * (radius - 12.0), center + top * (radius + 12.0), Color("f2b705"), 7.0, true)
	var hub := Color(0.3, 0.33, 0.38, 0.98) if _on_hub else Color(0.16, 0.17, 0.2, 0.98)
	draw_circle(center, size.x * 0.5 * HUB_FRACTION, hub)
	var font := UiTheme.font_bold
	var text := tr("HUD_HORN")
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	draw_string(font, center + Vector2(-width * 0.5, 7), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("f5f5f2"))
