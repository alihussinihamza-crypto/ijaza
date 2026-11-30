class_name DriverRecordScreen
extends ColorRect
## صفحة سجل السائق في القائمة الرئيسية: الرصيد، المخالفات، الحوادث، وقت القيادة، ونقاط الضعف.
## تقرأ السجل المحفوظ على الهاتف. لا شيء منه يغادر الجهاز.

const LAST_SHOWN := 4
const WEAK_SHOWN := 3

var _box: VBoxContainer


func _init() -> void:
	color = Color(0, 0, 0, 0.72)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


func _ready() -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.card_style(UiTheme.SIGN_BLUE))
	panel.custom_minimum_size = Vector2(980, 0)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(panel)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 2)
	panel.add_child(_box)


## يعرض السجل من جديد. suspended_notice: فُتحت الصفحة لأن الإجازة مسحوبة.
func open() -> void:
	for child in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	var rules := ContentDB.get_doc("rules")
	var record := DriverRecord.load_saved(rules.get("enforcement", {}))
	_box.add_child(_label("MENU_RECORD", UiTheme.SIZE_HEADING, UiTheme.TAXI_YELLOW, true))
	if record.suspended:
		var notice := _label("SUMMARY_SUSPENDED", UiTheme.SIZE_SMALL, UiTheme.WARNING_RED, true)
		notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_box.add_child(notice)

	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", -6)
	_box.add_child(grid)
	var minutes := int(record.drive_seconds / 60.0)
	_stat(grid, "SUMMARY_BALANCE", LawHud.format_iqd(record.balance_iqd))
	_stat(grid, "RECORD_FINES", LawHud.format_iqd(record.total_fines_iqd()))
	_stat(grid, "RECORD_VIOLATIONS", str(record.entries.size()))
	_stat(grid, "SUMMARY_ACCIDENTS", str(record.accidents))
	_stat(grid, "RECORD_TIME", "%d:%02d" % [minutes / 60, minutes % 60])
	_stat(grid, "SUMMARY_DISTANCE", "%.1f" % (record.distance_m / 1000.0))
	_stat(grid, "SUMMARY_POINTS", str(record.clean_points))
	_stat(grid, "RECORD_STOPS", str(record.stops))

	_box.add_child(_label("RECORD_WEAK", UiTheme.SIZE_SMALL, UiTheme.TAXI_YELLOW, true))
	var weak := record.weak_points(WEAK_SHOWN)
	if weak.is_empty():
		_box.add_child(_label("RECORD_WEAK_NONE", UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED))
	for item: Dictionary in weak:
		var source := _find(rules.get("records" if item.kind == "rule" else "notes", []), item.id)
		var text := ContentDB.localized(source.get("correct", source.get("text", "")))
		_box.add_child(_row(text, tr("RECORD_WEAK_HINT") % [int(item.count), int(source.get("unit", 0))]))

	_box.add_child(_label("RECORD_LAST", UiTheme.SIZE_SMALL, UiTheme.TAXI_YELLOW, true))
	if record.entries.is_empty():
		_box.add_child(_label("RECORD_NONE", UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED))
	var latest := record.entries.slice(maxi(record.entries.size() - LAST_SHOWN, 0))
	latest.reverse()
	for entry: Dictionary in latest:
		var rule := _find(rules.get("records", []), entry.rule)
		var violation := ContentDB.find_record(str(rule.get("violation_doc", "violations")), entry.violation)
		var amount := LawHud.format_iqd(int(entry.fine_iqd)) if int(entry.fine_iqd) > 0 else "-"
		_box.add_child(_row(ContentDB.localized(violation.get("title", "")), "%s   %s" % [entry.date, amount]))

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 20)
	_box.add_child(footer)
	var local := _label("RECORD_LOCAL", UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED)
	local.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(local)
	var close := Button.new()
	close.text = "CARD_CLOSE"
	close.custom_minimum_size = Vector2(200, 64)
	close.pressed.connect(func() -> void: visible = false)
	footer.add_child(close)
	visible = true


func _find(records: Array, id: String) -> Dictionary:
	for record: Dictionary in records:
		if record.get("id") == id:
			return record
	return {}


func _stat(grid: GridContainer, key: String, value: String) -> void:
	var caption := _label(key, UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(caption)
	grid.add_child(_number(value))


## صف: نص عربي يلتفّ، وبجانبه قيمة رقمية في عنصر مستقل.
func _row(text: String, value: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var label := _label(text, UiTheme.SIZE_SMALL, UiTheme.LANE_WHITE)
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.clip_text = true
	row.add_child(label)
	var number := _number(value)
	number.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	row.add_child(number)
	return row


func _number(value: String) -> Label:
	var label := _label(value, UiTheme.SIZE_BODY, UiTheme.LANE_WHITE, true)
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	# الأرقام والتواريخ في عنصر يسار-يمين حتى لا يختلّ ترتيبها داخل العربية.
	label.layout_direction = Control.LAYOUT_DIRECTION_LTR
	label.text_direction = Control.TEXT_DIRECTION_LTR
	return label


func _label(text: String, font_size: int, font_color: Color, bold: bool = false) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", font_color)
	if bold:
		label.add_theme_font_override("font", UiTheme.font_bold)
	return label
