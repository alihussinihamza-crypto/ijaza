class_name DashboardPanel
extends Control
## لوحة العدادات أسفل الشاشة: السرعة بالكيلومتر/ساعة، دورات المحرك، الوقود، الحرارة،
## وضع الناقل، وأضواء التحذير. النقر على أي ضوء يفتح بطاقة شرحه.

signal light_tapped(id: String)

const PANEL_SIZE := Vector2(486, 206)
const LIGHT_COLORS := {"red": Color("e0483d"), "amber": Color("f2a20c"), "blue": Color("4d9bff")}
const TEMP_MIN_C := 30.0
const TEMP_MAX_C := 130.0

var _speed: Gauge
var _rpm: Gauge
var _tiles: Dictionary = {}
var _abs: HudButton
## حد السرعة على الطريق الحالي، أو صفر لإخفاء الشاخصة.
var speed_limit := 0.0:
	set(value):
		if not is_equal_approx(speed_limit, value):
			speed_limit = value
			queue_redraw()

var _gear := "P"
var _speeding := false
var _fuel := 1.0
var _temperature := 0.0


func _init() -> void:
	layout_direction = Control.LAYOUT_DIRECTION_LTR
	custom_minimum_size = PANEL_SIZE
	size = PANEL_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()


func update_from(car: PlayerCar) -> void:
	_speed.value = car.speed_kmh()
	_rpm.value = car.drivetrain.rpm
	var lights := DashboardLogic.compute(car.dashboard_state())
	for id: String in _tiles:
		_tiles[id].lit = lights.get(id, false)
	_abs.lit = car.abs_active
	var speeding := speed_limit > 0.0 and car.speed_kmh() > speed_limit + 1.0
	if speeding != _speeding:
		_speeding = speeding
		queue_redraw()
	var gear := car.drivetrain.gear_label()
	if gear == "D":
		gear = "D%d" % car.drivetrain.auto_gear
	var fuel := car.drivetrain.fuel_l / car.drivetrain.fuel_tank_l
	var temperature := clampf((car.drivetrain.coolant_c - TEMP_MIN_C) / (TEMP_MAX_C - TEMP_MIN_C), 0.0, 1.0)
	if gear != _gear or absf(fuel - _fuel) > 0.005 or absf(temperature - _temperature) > 0.005:
		_gear = gear
		_fuel = fuel
		_temperature = temperature
		queue_redraw()


func set_redline(redline_rpm: float) -> void:
	_rpm.max_value = ceilf(redline_rpm / 1000.0 + 0.5) * 1000.0
	_rpm.warn_from = redline_rpm
	_rpm.queue_redraw()


func refresh_texts() -> void:
	for record: Dictionary in ContentDB.get_records("dashboard_lights"):
		if _tiles.has(record.id):
			_tiles[record.id].caption = ContentDB.localized(record.get("short", record.name))
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and not _tiles.is_empty():
		refresh_texts()


func _build() -> void:
	var x := 6.0
	for record: Dictionary in ContentDB.get_records("dashboard_lights"):
		var tile := HudButton.new("", Vector2(47, 34))
		tile.font_size = 14
		tile.accent = LIGHT_COLORS.get(record.get("color", "red"), LIGHT_COLORS["red"])
		tile.position = Vector2(x, 6)
		tile.pressed.connect(light_tapped.emit.bind(str(record.id)))
		add_child(tile)
		_tiles[record.id] = tile
		x += 50.0
	_abs = HudButton.new("", Vector2(40, 30))
	_abs.caption = "ABS"
	_abs.font_size = 13
	_abs.accent = LIGHT_COLORS["amber"]
	_abs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_abs.position = Vector2(PANEL_SIZE.x * 0.5 - 20, 170)
	add_child(_abs)

	_speed = Gauge.new(156)
	_speed.max_value = 200.0
	_speed.major_step = 20.0
	_speed.unit_key = "UNIT_KMH"
	_speed.position = Vector2(8, 46)
	add_child(_speed)

	_rpm = Gauge.new(124)
	_rpm.max_value = 7000.0
	_rpm.major_step = 1000.0
	_rpm.number_divisor = 1000.0
	_rpm.show_number = false
	_rpm.unit_key = "HUD_RPM"
	_rpm.position = Vector2(PANEL_SIZE.x - 132, 62)
	add_child(_rpm)
	refresh_texts()


func _draw() -> void:
	# لوحة زجاج كحلي مستديرة بحافة رفيعة وظل ناعم (القرار 373).
	var box := StyleBoxFlat.new()
	box.set_corner_radius_all(24)
	box.anti_aliasing = true
	box.bg_color = Color(0.02, 0.05, 0.13, 0.78)
	box.set_border_width_all(1)
	box.border_color = Color(1, 1, 1, 0.12)
	box.shadow_color = Color(0, 0, 0, 0.3)
	box.shadow_size = 12
	draw_style_box(box, Rect2(Vector2.ZERO, size))
	var font := UiTheme.font_bold
	var middle := size.x * 0.5 + 6.0
	# الناقل في مربع مستدير: الحرف الكبير يُقرأ بنظرة.
	var width := font.get_string_size(_gear, HORIZONTAL_ALIGNMENT_LEFT, -1, 42).x
	var gear_x := middle - width * 0.5 + (22.0 if speed_limit > 0.0 else 0.0)
	var chip := StyleBoxFlat.new()
	chip.set_corner_radius_all(12)
	chip.bg_color = Color(1, 0.76, 0.2, 0.12)
	chip.set_border_width_all(1)
	chip.border_color = Color(1, 0.76, 0.2, 0.5)
	draw_style_box(chip, Rect2(gear_x - 10.0, 52, width + 20.0, 52))
	draw_string(font, Vector2(gear_x, 95), _gear, HORIZONTAL_ALIGNMENT_LEFT, -1, 42, Color("ffc233"))
	if speed_limit > 0.0:
		_draw_limit_sign(Vector2(middle - 58, 68))
	_draw_bar(Vector2(middle - 64, 112), "HUD_FUEL", _fuel, _fuel < DashboardLogic.LOW_FUEL_FRACTION)
	_draw_bar(Vector2(middle - 64, 140), "HUD_TEMP", _temperature, _temperature > 0.82)


## شاخصة حد السرعة: قرص أبيض بإطار أحمر. عند التجاوز يمتلئ القرص أحمر ويكبر الإطار.
func _draw_limit_sign(at: Vector2) -> void:
	var radius := 21.0
	draw_circle(at, radius, Color("e0483d"))
	draw_circle(at, radius - (7.0 if _speeding else 4.5), Color("f5f5f2"))
	var font := UiTheme.font_bold
	var text := str(roundi(speed_limit))
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x
	draw_string(font, at + Vector2(-width * 0.5, 7), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color("15171a"))


func _draw_bar(at: Vector2, label_key: String, fraction: float, warn: bool) -> void:
	var font := UiTheme.font_regular
	var track := StyleBoxFlat.new()
	track.set_corner_radius_all(5)
	track.bg_color = Color(1, 1, 1, 0.12)
	draw_style_box(track, Rect2(at, Vector2(128, 10)))
	var fill := StyleBoxFlat.new()
	fill.set_corner_radius_all(5)
	fill.bg_color = Color("ef4f4a") if warn else Color("dfe7ff")
	var length := 128 * clampf(fraction, 0.0, 1.0)
	if length > 2.0:
		draw_style_box(fill, Rect2(at, Vector2(maxf(length, 10.0), 10)))
	var text := tr(label_key)
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	draw_string(font, at + Vector2(64 - width * 0.5, 25), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1, 0.75))
