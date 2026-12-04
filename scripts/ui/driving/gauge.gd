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


## عدّاد حديث (القرار 373): قوس مسار داكن، وقوس ممتلئ حتى القيمة يتدرّج من الأبيض إلى الذهبي، وأحمر
## بعد خط الخطر؛ علامات صغيرة وأرقام قليلة، ورقم كبير في الوسط، وإبرة رفيعة.
func _draw() -> void:
	var center := size * 0.5
	var radius := size.x * 0.5 - 4.0
	var track := maxf(size.x * 0.055, 6.0)
	draw_circle(center, radius, Color(0.01, 0.03, 0.09, 0.9))
	draw_arc(center, radius, 0.0, TAU, 48, Color(1, 1, 1, 0.1), 1.5, true)
	var ring := radius - track * 0.5 - 5.0
	draw_arc(center, ring, START_ANGLE, START_ANGLE + SWEEP, 48, Color(1, 1, 1, 0.1), track, true)
	if warn_from < max_value:
		draw_arc(center, ring, angle_for(warn_from), START_ANGLE + SWEEP, 12, Color(0.94, 0.31, 0.29, 0.35), track, true)
	# القوس الممتلئ: قطع قصيرة يتدرّج لونها، فيُرى مقدار القيمة من طرف العين.
	var fraction := clampf((value - min_value) / (max_value - min_value), 0.0, 1.0)
	if fraction > 0.002:
		var steps := maxi(int(fraction * 24.0), 1)
		for i in steps:
			var from := START_ANGLE + SWEEP * fraction * float(i) / steps
			var to := START_ANGLE + SWEEP * fraction * float(i + 1) / steps
			var at_value := min_value + (max_value - min_value) * fraction * float(i + 1) / steps
			var tint := Color("dfe7ff").lerp(Color("ffc233"), float(i + 1) / 24.0)
			if at_value > warn_from:
				tint = Color("ef4f4a")
			draw_arc(center, ring, from, to + 0.01, 3, tint, track, true)
	var font := UiTheme.font_bold
	var number_size := int(size.x * 0.075)
	# العلامات كلها أولاً ثم الأرقام كلها، حتى تُجمَع في نداءَي رسم بدل نداء لكل علامة ورقم.
	var inner := ring - track * 0.5 - 3.0
	var mark := min_value
	var index := 0
	while mark <= max_value + 0.001:
		var tick := Vector2.from_angle(angle_for(mark))
		var long := index % 2 == 0
		draw_line(center + tick * (inner - (9.0 if long else 5.0)), center + tick * inner, Color(1, 1, 1, 0.8 if long else 0.4), 2.0 if long else 1.5)
		mark += major_step * 0.5
		index += 1
	mark = min_value
	index = 0
	var label_every := 2 if (max_value - min_value) / major_step > 8.0 else 1
	while mark <= max_value + 0.001:
		if index % label_every == 0:
			var direction := Vector2.from_angle(angle_for(mark))
			var text := str(roundi(mark / number_divisor))
			var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, number_size)
			var at := center + direction * (inner - 12.0 - number_size * 0.8)
			draw_string(font, at + Vector2(-text_size.x * 0.5, number_size * 0.35), text, HORIZONTAL_ALIGNMENT_LEFT, -1, number_size, Color(1, 1, 1, 0.62))
		mark += major_step
		index += 1
	var needle := Vector2.from_angle(angle_for(value))
	var needle_color := Color("ffc233") if value < warn_from else Color("ef4f4a")
	draw_line(center + needle * radius * 0.18, center + needle * (ring + track * 0.5), needle_color, 3.0, true)
	draw_circle(center, radius * 0.12, Color(0.02, 0.05, 0.13))
	draw_arc(center, radius * 0.12, 0.0, TAU, 24, Color(needle_color, 0.9), 2.0, true)
	if show_number:
		var big := int(size.x * 0.24)
		var text := str(roundi(value / number_divisor))
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x
		draw_string(font, center + Vector2(-width * 0.5, radius * 0.66), text, HORIZONTAL_ALIGNMENT_LEFT, -1, big, Color("f4f6fb"))
	if not unit_key.is_empty():
		var small := int(size.x * 0.075)
		var unit := tr(unit_key)
		var width := UiTheme.font_regular.get_string_size(unit, HORIZONTAL_ALIGNMENT_LEFT, -1, small).x
		var unit_y := radius * 0.9 if show_number else radius * 0.62
		draw_string(UiTheme.font_regular, center + Vector2(-width * 0.5, unit_y), unit, HORIZONTAL_ALIGNMENT_LEFT, -1, small, Color(1, 1, 1, 0.6))
