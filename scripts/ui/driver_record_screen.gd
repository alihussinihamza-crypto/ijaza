class_name DriverRecordScreen
extends ColorRect
## صفحة سجل السائق في القائمة الرئيسية: الرصيد، المخالفات، الحوادث، وقت القيادة، ونقاط الضعف.
## تقرأ السجل المحفوظ على الهاتف. لا شيء منه يغادر الجهاز.
## العنوان وزر الإغلاق ثابتان في الأعلى، وما تحتهما يُمرَّر: الصفحة تصلح لأي ارتفاع شاشة.

## اللاعب طلب فتح وحدة مقترحة: القائمة تغلق السجل وتفتح صفحة الوحدة في الأكاديمية.
signal unit_requested(unit: Dictionary)

const LAST_SHOWN := 6
const WEAK_SHOWN := 3
## هامش علوي يترك مكاناً لعدّاد الأداء في نسخ التجربة.
const MARGIN_TOP := 62
const MARGIN_SIDE := 110
const MARGIN_BOTTOM := 22

var _box: VBoxContainer
var _scroll: ScrollContainer


func _init() -> void:
	color = Color(0, 0, 0, 0.72)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


func _ready() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_top", MARGIN_TOP)
	margin.add_theme_constant_override("margin_bottom", MARGIN_BOTTOM)
	margin.add_theme_constant_override("margin_left", MARGIN_SIDE)
	margin.add_theme_constant_override("margin_right", MARGIN_SIDE)
	add_child(margin)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.card_style(UiTheme.SIGN_BLUE))
	margin.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	panel.add_child(column)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 20)
	column.add_child(header)
	var title := _label("MENU_RECORD", UiTheme.SIZE_HEADING, UiTheme.TAXI_YELLOW, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var local := _label("RECORD_LOCAL", UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED)
	local.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(local)
	var close := Button.new()
	close.text = "CARD_CLOSE"
	close.custom_minimum_size = Vector2(190, 62)
	close.pressed.connect(func() -> void: visible = false)
	header.add_child(close)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(_scroll)
	_box = VBoxContainer.new()
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_box.add_theme_constant_override("separation", 0)
	_scroll.add_child(_box)


func open() -> void:
	for child in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	_scroll.scroll_vertical = 0
	var rules := ContentDB.get_doc("rules")
	var record := DriverRecord.load_saved(rules.get("enforcement", {}))
	if record.suspended:
		var notice := _label("SUMMARY_SUSPENDED", UiTheme.SIZE_SMALL, UiTheme.WARNING_RED, true)
		notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_box.add_child(notice)

	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", -8)
	_box.add_child(grid)
	var seconds := int(record.drive_seconds)
	_stat(grid, "SUMMARY_BALANCE", LawHud.format_iqd(record.balance_iqd))
	_stat(grid, "RECORD_FINES", LawHud.format_iqd(record.total_fines_iqd()))
	_stat(grid, "RECORD_VIOLATIONS", str(record.entries.size()))
	_stat(grid, "SUMMARY_ACCIDENTS", str(record.accidents))
	_stat(grid, "RECORD_TIME", "%d:%02d:%02d" % [seconds / 3600, seconds / 60 % 60, seconds % 60])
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
		_box.add_child(_row(text, tr("RECORD_WEAK_HINT") % [int(item.count), int(source.get("unit", 0))], false))

	_add_suggestions(record, rules)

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
	visible = true


## دروس مقترحة: الوحدات التي تكررت أخطاؤها، وزر يفتح كل وحدة. لا شيء يُعرض إن لم يتكرر خطأ.
func _add_suggestions(record: DriverRecord, rules: Dictionary) -> void:
	var config: Dictionary = ContentDB.get_doc("academy").get("suggestions", {})
	var suggested := record.suggested_units(rules, int(config.get("min_repeats", 2)), int(config.get("max_units", 3)))
	if suggested.is_empty():
		return
	_box.add_child(_label("RECORD_SUGGESTED", UiTheme.SIZE_SMALL, UiTheme.TAXI_YELLOW, true))
	for item: Dictionary in suggested:
		var unit := ContentDB.find_record("lessons", "unit_%d" % int(item.unit))
		if unit.is_empty():
			continue
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		row.custom_minimum_size = Vector2(0, 70)
		_box.add_child(row)
		var name := _label(tr("ACADEMY_UNIT") % int(unit.number) + "  " + ContentDB.localized(unit.title), UiTheme.SIZE_BODY, UiTheme.LANE_WHITE, true)
		name.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name.clip_text = true
		row.add_child(name)
		row.add_child(_label("RECORD_SUGGESTED_COUNT", UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED))
		row.add_child(_number(str(int(item.count)), UiTheme.SIZE_BODY))
		var open_unit := Button.new()
		open_unit.name = "Suggest_%s" % str(unit.id)
		open_unit.text = "RECORD_OPEN_UNIT"
		open_unit.custom_minimum_size = Vector2(240, 62)
		open_unit.add_theme_font_size_override("font_size", UiTheme.SIZE_BODY)
		open_unit.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		open_unit.pressed.connect(func() -> void: unit_requested.emit(unit))
		row.add_child(open_unit)


func _find(records: Array, id: String) -> Dictionary:
	for record: Dictionary in records:
		if record.get("id") == id:
			return record
	return {}


func _stat(grid: GridContainer, key: String, value: String) -> void:
	var caption := _label(key, UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(caption)
	grid.add_child(_number(value, UiTheme.SIZE_BODY))


## صف: نص عربي يلتفّ، وبجانبه قيمة رقمية في عنصر مستقل.
func _row(text: String, value: String, numeric: bool = true) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var label := _label(text, UiTheme.SIZE_SMALL, UiTheme.LANE_WHITE)
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_constant_override("line_spacing", -8)
	row.add_child(label)
	var number := _number(value, UiTheme.SIZE_SMALL)
	if not numeric:
		# جملة عربية فيها أرقام: تبقى باتجاه اللغة.
		number.layout_direction = Control.LAYOUT_DIRECTION_INHERITED
		number.text_direction = Control.TEXT_DIRECTION_AUTO
	number.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	number.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(number)
	return row


func _number(value: String, font_size: int) -> Label:
	var label := _label(value, font_size, UiTheme.LANE_WHITE, true)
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
