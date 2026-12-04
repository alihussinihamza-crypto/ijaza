class_name SteeringControl
extends TouchControl
## المقود: يُدار بسحب الإصبع من أي مكان عليه، ويعود للوسط عند رفعه.
## الضغط على وسطه دون سحب منبّه. من يبدأ من الوسط ثم يسحب يوجّه السيارة ولا يزمّر.

signal horn_changed(sounding: bool)

const BASE_MAX_ANGLE := 2.5
const RETURN_RATE := 6.0
const HUB_FRACTION := 0.34
## الإصبع الثابت على الوسط هذه المدة يشغّل المنبّه.
const HUB_HOLD_S := 0.15
## حركة أكبر من هذه (بوحدات اللوحة) تعني أن السائق يوجّه لا يزمّر.
const HUB_SLOP := 14.0
## نقرة سريعة على الوسط تعطي زمّارة بهذه المدة.
const HORN_TAP_S := 0.25
## قرب المركز تُحسب الحركة كأن الإصبع على هذا الجزء من نصف القطر، فلا يدور المقود بعنف.
const MIN_GRIP_FRACTION := 0.45

## من -1 (أقصى اليمين) إلى 1 (أقصى اليسار).
var steer := 0.0
var sensitivity := 1.0

var _angle := 0.0
var _last := Vector2.ZERO
var _hub_origin := Vector2.ZERO
var _hub_pending := false
## من بدأ السحب من الوسط يوجّه كذراع: الحركة الأفقية تدير المقود.
var _lever := false
var _hub_time := 0.0
var _horn_on := false
var _horn_tail := 0.0


func _init(diameter: float = 260.0) -> void:
	super()
	custom_minimum_size = Vector2(diameter, diameter)
	size = custom_minimum_size


func max_angle() -> float:
	return BASE_MAX_ANGLE / maxf(sensitivity, 0.1)


func _pointer_down(position: Vector2) -> void:
	_last = position - size * 0.5
	_hub_origin = position
	_hub_time = 0.0
	_hub_pending = _last.length() < size.x * 0.5 * HUB_FRACTION
	_lever = _hub_pending


func _pointer_move(position: Vector2, _relative: Vector2) -> void:
	var offset := position - size * 0.5
	if _hub_pending or _horn_on:
		if position.distance_to(_hub_origin) < HUB_SLOP:
			return
		# تحرّك الإصبع: هذا توجيه.
		_hub_pending = false
		_set_horn(false)
		_last = offset
		return
	_turn(offset)


func _pointer_up() -> void:
	if _hub_pending:
		# نقرة سريعة على الوسط.
		_hub_pending = false
		_horn_tail = HORN_TAP_S
		_set_horn(true)
	elif _horn_on and _horn_tail <= 0.0:
		_set_horn(false)


## يدير المقود بمقدار الحركة المماسية للإصبع حول المركز.
func _turn(offset: Vector2) -> void:
	var minimum := size.x * 0.5 * MIN_GRIP_FRACTION
	if _lever:
		# السحب من الوسط نحو اليمين حركة قطرية لا تدير مقوداً حقيقياً، لكن السائق يقصد بها الانعطاف.
		_angle = clampf(_angle + (offset.x - _last.x) / minimum, -max_angle(), max_angle())
		_last = offset
		_apply()
		return
	var from_radius := maxf(_last.length(), minimum)
	var to_radius := maxf(offset.length(), minimum)
	# الجداء الاتجاهي موجب حين تكون الحركة مع عقارب الساعة على الشاشة، أي انعطاف يميناً.
	var turn := asin(clampf(_last.cross(offset) / (from_radius * to_radius), -1.0, 1.0))
	_angle = clampf(_angle + turn, -max_angle(), max_angle())
	_last = offset
	_apply()


func _process(delta: float) -> void:
	if _hub_pending and is_held():
		_hub_time += delta
		if _hub_time >= HUB_HOLD_S:
			_hub_pending = false
			_set_horn(true)
	if _horn_tail > 0.0:
		_horn_tail -= delta
		if _horn_tail <= 0.0 and not is_held():
			_set_horn(false)
	var steering := is_held() and not _hub_pending and not _horn_on
	if not steering and _angle != 0.0:
		_angle = lerpf(_angle, 0.0, clampf(RETURN_RATE * delta, 0.0, 1.0))
		if absf(_angle) < 0.004:
			_angle = 0.0
		_apply()


func _set_horn(sounding: bool) -> void:
	if _horn_on != sounding:
		_horn_on = sounding
		horn_changed.emit(sounding)
		queue_redraw()


func _apply() -> void:
	steer = -_angle / max_angle()
	queue_redraw()


func _notification(what: int) -> void:
	super(what)
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		queue_redraw()


func _draw() -> void:
	# مقود حديث: حلقة داكنة بلمعة علوية، ثلاثة أذرع، علامة ذهبية في الأعلى تُظهر الدوران، ووسط المنبّه.
	var center := size * 0.5
	var radius := size.x * 0.5 - 14.0
	draw_circle(center, radius + 12.0, Color(0.02, 0.05, 0.13, 0.42))
	draw_arc(center, radius, 0.0, TAU, 64, Color(0.05, 0.07, 0.12, 0.96), 26.0, true)
	draw_arc(center, radius + 11.0, 0.0, TAU, 64, Color(1, 1, 1, 0.14), 1.5, true)
	# لمعة على النصف العلوي من الحلقة، تدور معها.
	draw_arc(center, radius + 6.0, -PI * 0.85 + _angle, -PI * 0.15 + _angle, 24, Color(1, 1, 1, 0.16), 4.0, true)
	var spoke := Color(0.1, 0.13, 0.2, 0.96)
	for base: float in [PI, 0.0, PI * 0.5]:
		var direction := Vector2.from_angle(base + _angle)
		draw_line(center + direction * size.x * 0.12, center + direction * (radius - 8.0), spoke, 18.0, true)
	var top := Vector2.from_angle(-PI * 0.5 + _angle)
	draw_line(center + top * (radius - 12.0), center + top * (radius + 12.0), Color("ffc233"), 8.0, true)
	var hub := Color(0.2, 0.28, 0.48, 0.98) if _horn_on else Color(0.07, 0.1, 0.18, 0.98)
	draw_circle(center, size.x * 0.5 * HUB_FRACTION, hub)
	draw_arc(center, size.x * 0.5 * HUB_FRACTION, 0.0, TAU, 40, Color(1, 1, 1, 0.18), 2.0, true)
	var font := UiTheme.font_bold
	var text := tr("HUD_HORN")
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	draw_string(font, center + Vector2(-width * 0.5, 7), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("f4f6fb"))
