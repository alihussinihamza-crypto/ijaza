class_name HudButton
extends TouchControl
## زر في واجهة القيادة: يعمل مع أي إصبع، وله حالة «مشتعل» تظهر باللون وبإطار سميك وشريط علوي
## حتى لا تعتمد على اللون وحده.

signal pressed
signal released

enum Glyph { NONE, ARROW_LEFT, ARROW_RIGHT, TRIANGLE }

const RADIUS := 16
## زجاج كحلي داكن (القرار 373): يُقرأ فوق السماء والإسفلت معاً.
const BACKGROUND := Color(0.02, 0.05, 0.13, 0.74)
const BACKGROUND_HELD := Color(0.13, 0.2, 0.38, 0.9)
const BORDER := Color(1, 1, 1, 0.16)
const INK := Color("f4f6fb")

## مفتاح ترجمة للسطر الرئيسي. يُترجم تلقائياً.
var text_key := "":
	set(value):
		text_key = value
		queue_redraw()
## نص جاهز للسطر الرئيسي (مثل حرف الناقل). يتقدم على text_key.
var caption := "":
	set(value):
		caption = value
		queue_redraw()
## سطر ثانٍ صغير (مثل الحالة الحالية).
var sub_caption := "":
	set(value):
		sub_caption = value
		queue_redraw()
var lit := false:
	set(value):
		if lit != value:
			lit = value
			queue_redraw()
var accent := Color("ffc233")
var glyph := Glyph.NONE
## أيقونة من assets/ui/icons تُرسم فوق السطر الرئيسي (أو وحدها إن لم يكن نص).
var icon: Texture2D:
	set(value):
		icon = value
		queue_redraw()
var font_size := 20
var disabled := false:
	set(value):
		disabled = value
		modulate.a = 0.4 if value else 1.0


func _init(key: String = "", minimum: Vector2 = Vector2(88, 60)) -> void:
	super()
	text_key = key
	custom_minimum_size = minimum
	size = minimum


func _notification(what: int) -> void:
	super(what)
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		queue_redraw()


func _pointer_down(_position: Vector2) -> void:
	if disabled:
		return
	queue_redraw()
	pressed.emit()


func _pointer_up() -> void:
	queue_redraw()
	if not disabled:
		released.emit()


func _draw() -> void:
	var box := StyleBoxFlat.new()
	box.set_corner_radius_all(mini(RADIUS, int(minf(size.x, size.y) * 0.3)))
	box.anti_aliasing = true
	box.bg_color = BACKGROUND_HELD if is_held() else BACKGROUND
	box.set_border_width_all(1)
	box.border_color = BORDER
	var ink := INK
	if lit:
		# مشتعل: سطح بلون الإشارة، وإطار سميك منها، وشريط علوي (لا يعتمد على اللون وحده).
		box.bg_color = Color(accent.darkened(0.55), 0.92)
		box.set_border_width_all(3)
		box.border_color = accent
		box.shadow_color = Color(accent, 0.35)
		box.shadow_size = 10
		ink = accent.lightened(0.45)
	draw_style_box(box, Rect2(Vector2.ZERO, size))
	if lit:
		var corner := float(box.corner_radius_top_left)
		draw_rect(Rect2(corner, 3, size.x - corner * 2.0, 4), accent)

	if glyph != Glyph.NONE:
		_draw_glyph(ink)
		return
	var main := caption if not caption.is_empty() else tr(text_key)
	var font := UiTheme.font_bold
	if icon != null:
		var side := minf(size.y * (0.42 if not main.is_empty() else 0.56), size.x * 0.6)
		var top := size.y * (0.12 if not main.is_empty() else 0.22)
		draw_texture_rect(icon, Rect2(Vector2((size.x - side) * 0.5, top), Vector2(side, side)), false, ink)
		if not main.is_empty():
			_draw_centered(UiTheme.font_semibold, main, size.y * 0.76, font_size - 4, ink)
		return
	if sub_caption.is_empty():
		_draw_centered(font, main, size.y * 0.5, font_size, ink)
	else:
		_draw_centered(UiTheme.font_regular, main, size.y * 0.31, font_size - 6, Color(ink, 0.72))
		_draw_centered(font, sub_caption, size.y * 0.68, font_size - 2, ink)


func _draw_centered(font: Font, text: String, center_y: float, wanted_size: int, color: Color) -> void:
	if text.is_empty():
		return
	var text_size := wanted_size
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, text_size).x
	var room := size.x - 12.0
	if width > room:
		text_size = maxi(int(text_size * room / width), 10)
		width = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, text_size).x
	var baseline := center_y + (font.get_ascent(text_size) - font.get_descent(text_size)) * 0.5
	draw_string(font, Vector2((size.x - width) * 0.5, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, text_size, color)


func _draw_glyph(color: Color) -> void:
	var c := size * 0.5
	var s := minf(size.x, size.y) * 0.3
	match glyph:
		Glyph.ARROW_LEFT:
			draw_colored_polygon(PackedVector2Array([
				c + Vector2(-s * 1.3, 0), c + Vector2(0, -s), c + Vector2(0, -s * 0.4),
				c + Vector2(s * 1.2, -s * 0.4), c + Vector2(s * 1.2, s * 0.4), c + Vector2(0, s * 0.4), c + Vector2(0, s)]), color)
		Glyph.ARROW_RIGHT:
			draw_colored_polygon(PackedVector2Array([
				c + Vector2(s * 1.3, 0), c + Vector2(0, s), c + Vector2(0, s * 0.4),
				c + Vector2(-s * 1.2, s * 0.4), c + Vector2(-s * 1.2, -s * 0.4), c + Vector2(0, -s * 0.4), c + Vector2(0, -s)]), color)
		Glyph.TRIANGLE:
			var points := PackedVector2Array([c + Vector2(0, -s * 1.1), c + Vector2(s * 1.2, s * 0.9), c + Vector2(-s * 1.2, s * 0.9)])
			points.append(points[0])
			draw_polyline(points, color, 5.0, true)
			draw_line(c + Vector2(0, -s * 0.3), c + Vector2(0, s * 0.3), color, 4.0)
