class_name Gauge
extends Control
## عدّاد دائري بإبرة: للسرعة ولدورات المحرك.

const START_ANGLE := PI * 0.75
const SWEEP := PI * 1.5

var min_value := 0.0
var max_value := 200.0
var major_step := 20.0
## القيم تُقسَم على هذا الرقم عند كتابتها (1000 لعدّاد الدورات).
var number_divisor := 1.0
## من هذه القيمة فما فوق يُرسم القوس بالأحمر.
var warn_from := INF
var unit_key := ""
## يكتب القيمة رقماً وسط العدّاد.
var show_number := true
var value := 0.0:
	set(new_value):
		if absf(new_value - value) > (max_value - min_value) * 0.002:
			value = new_value
			queue_redraw()


func _init(diameter: float) -> void:
	layout_direction = Control.LAYOUT_DIRECTION_LTR
	custom_minimum_size = Vector2(diameter, diameter)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func angle_for(at_value: float) -> float:
	return START_ANGLE + SWEEP * clampf((at_value - min_value) / (max_value - min_value), 0.0, 1.0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		queue_redraw()


func _draw() -> void:
	var center := size * 0.5
	var radius := size.x * 0.5 - 4.0
	draw_circle(center, radius, Color(0.06, 0.07, 0.08, 0.92))
	draw_arc(center, radius - 3.0, START_ANGLE, START_ANGLE + SWEEP, 40, Color(1, 1, 1, 0.5), 3.0, true)
	if warn_from < max_value:
		draw_arc(center, radius - 3.0, angle_for(warn_from), START_ANGLE + SWEEP, 12, Color("e0483d"), 6.0, true)
	var font := UiTheme.font_bold
	var number_size := int(size.x * 0.085)
	# العلامات كلها أولاً ثم الأرقام كلها، حتى تُجمَع في نداءَي رسم بدل نداء لكل علامة ورقم.
	var mark := min_value
	while mark <= max_value + 0.001:
		var tick := Vector2.from_angle(angle_for(mark))
		draw_line(center + tick * (radius - 14.0), center + tick * (radius - 4.0), Color("f5f5f2"), 3.0)
		mark += major_step
	mark = min_value
	while mark <= max_value + 0.001:
		var direction := Vector2.from_angle(angle_for(mark))
		var text := str(roundi(mark / number_divisor))
		var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, number_size)
		var at := center + direction * (radius - 14.0 - number_size * 0.9)
		draw_string(font, at + Vector2(-text_size.x * 0.5, number_size * 0.35), text, HORIZONTAL_ALIGNMENT_LEFT, -1, number_size, Color(1, 1, 1, 0.85))
		mark += major_step
	var needle := Vector2.from_angle(angle_for(value))
	draw_line(center - needle * 8.0, center + needle * (radius - 18.0), Color("f2b705"), 4.0, true)
	draw_circle(center, 7.0, Color("f2b705"))
	if show_number:
		var big := int(size.x * 0.2)
		var text := str(roundi(value / number_divisor))
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x
		draw_string(font, center + Vector2(-width * 0.5, radius * 0.62), text, HORIZONTAL_ALIGNMENT_LEFT, -1, big, Color("f5f5f2"))
	if not unit_key.is_empty():
		var small := int(size.x * 0.085)
		var unit := tr(unit_key)
		var width := UiTheme.font_regular.get_string_size(unit, HORIZONTAL_ALIGNMENT_LEFT, -1, small).x
		draw_string(UiTheme.font_regular, center + Vector2(-width * 0.5, radius * 0.86), unit, HORIZONTAL_ALIGNMENT_LEFT, -1, small, Color(1, 1, 1, 0.7))
