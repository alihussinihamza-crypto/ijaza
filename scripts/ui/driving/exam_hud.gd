class_name ExamHud
extends Control
## الفاحص في الاختبار العملي: لوحة أعلى الوسط تقول المهمة الحالية وما بقي من وقتها، ولا شيء غير ذلك.
## لا درجة ولا ملاحظة في أثناء القيادة: الورقة تُعرض كاملة بعد آخر مرحلة، في القائمة.
## حين تنتهي المرحلة تظهر لوحة ختام: «تابع إلى المرحلة التالية» أو «اعرض ورقة التقييم».

const WIDTH := 720.0
const TOP := 192.0

var hud: DrivingHud
var session: DrivingSession

var _panel: PanelContainer
var _text: Label
var _count: Label
var _clock: Label
var _flash := 0.0
var _end: Control
var _end_title: Label
var _end_text: Label
var _onward: HudButton
var _later: HudButton
## المرحلة انتهت ولوحة الختام تنتظر أن تخلو الشاشة من لوحات المحاسبة (حادث، أمر توقف).
var _end_pending := false
var _leaving := false


func _init() -> void:
	name = "ExamHud"
	layout_direction = Control.LAYOUT_DIRECTION_LTR
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS


func setup(owner_hud: DrivingHud, driving_session: DrivingSession) -> void:
	hud = owner_hud
	session = driving_session
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.custom_minimum_size = Vector2(WIDTH, 0)
	var style := hud.panel_style(0.86)
	style.border_width_bottom = 4
	style.border_color = UiTheme.SIGN_BLUE_LIGHT
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	_panel.add_child(box)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 18)
	box.add_child(head)
	_count = hud.text_label("", 18, UiTheme.TEXT_MUTED)
	_count.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_count.text_direction = Control.TEXT_DIRECTION_LTR
	head.add_child(_count)
	_clock = hud.text_label("", 20, UiTheme.LANE_WHITE, true)
	_clock.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_clock.text_direction = Control.TEXT_DIRECTION_LTR
	head.add_child(_clock)
	var who := hud.text_label("EXAMINER", 20, UiTheme.SIGN_BLUE_LIGHT.lightened(0.35), true)
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if Localization.is_rtl() else HORIZONTAL_ALIGNMENT_LEFT
	head.add_child(who)
	_text = hud.text_label("", 23, UiTheme.LANE_WHITE, true)
	_text.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(WIDTH - 28.0, 0)
	_text.add_theme_constant_override("line_spacing", -6)
	box.add_child(_text)
	_build_end()
	session.proctor.task_changed.connect(func(_index: int) -> void:
		_flash = 1.0
		GameSettings.vibrate(25)
		_refresh())
	session.proctor.stage_finished.connect(_on_stage_finished)
	_refresh()


func _build_end() -> void:
	_end = hud.overlay(self)
	var panel := PanelContainer.new()
	panel.layout_direction = Control.LAYOUT_DIRECTION_APPLICATION_LOCALE
	panel.add_theme_stylebox_override("panel", hud.panel_style(0.96))
	panel.custom_minimum_size = Vector2(760, 0)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_end.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)
	_end_title = hud.text_label("", 34, UiTheme.TAXI_YELLOW, true)
	_end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_end_title)
	_end_text = hud.text_label("", 24, UiTheme.LANE_WHITE)
	_end_text.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_end_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_end_text.custom_minimum_size = Vector2(720, 0)
	_end_text.add_theme_constant_override("line_spacing", -6)
	box.add_child(_end_text)
	var row := HBoxContainer.new()
	row.layout_direction = Control.LAYOUT_DIRECTION_LTR
	row.add_theme_constant_override("separation", 14)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	_later = HudButton.new("EXAM_LATER", Vector2(260, 76))
	_later.pressed.connect(leave)
	row.add_child(_later)
	_onward = HudButton.new("EXAM_CONTINUE", Vector2(340, 76))
	_onward.accent = Color("5fc27e")
	_onward.lit = true
	_onward.pressed.connect(onward)
	row.add_child(_onward)


## أسفل لوحة الفاحص بوحدات اللوحة، أو صفر إن لم تكن ظاهرة.
func panel_bottom() -> float:
	if _panel == null or not _panel.visible:
		return 0.0
	return _panel.position.y + _panel.size.y


func is_blocking() -> bool:
	return _end.visible


func _refresh() -> void:
	var exam := session.proctor.exam
	_text.text = ContentDB.localized(exam.current().get("text", ""))
	_count.text = "%d / %d" % [mini(exam.index + 1, exam.tasks().size()), exam.tasks().size()]


func _on_stage_finished(_result: Dictionary, sheet: Dictionary) -> void:
	# أي طريق إلى القائمة بعد الآن يفتحها على الاختبار: ورقته إن خُتم، أو صفحته إن بقيت مرحلة.
	SaveSystem.set_setting(LicenceScreen.OPEN_PAGE_SETTING, "exam_sheet" if not sheet.is_empty() else "exam")
	_end_pending = true


func _show_end() -> void:
	_end_pending = false
	var over := not session.proctor.sheet.is_empty()
	_end_title.text = "EXAM_OVER" if over else "EXAM_STAGE_DONE"
	var item := failed_item(session.proctor.exam)
	if over and not item.is_empty():
		# بند من تعليمات الاختبار أنهاه: يُقال فوراً أيّها، والورقة تقول ما قيس.
		_end_text.text = tr("EXAM_OVER_FAILED") % ContentDB.localized(item.get("title", ""))
	elif over:
		_end_text.text = tr("EXAM_OVER_TEXT")
	else:
		var next := ExamSession.stage_config(AcademyProgress.load_saved().next_practical_stage())
		_end_text.text = tr("EXAM_STAGE_DONE_TEXT") % ContentDB.localized(next.get("title", ""))
	_onward.text_key = "EXAM_SHOW_SHEET" if over else "EXAM_CONTINUE"
	_later.visible = not over
	_end.visible = true
	get_tree().paused = true


## البند الذي أنهى المرحلة فوراً (fail أو fail_at)، أو قاموس فارغ.
static func failed_item(exam: ExamSession) -> Dictionary:
	for item: Dictionary in exam.stage.get("items", []):
		if str(item.get("id", "")) == exam.failed_at_once:
			return item
	return {}


## الزر الأخضر: المرحلة التالية الآن، أو ورقة التقييم إن انتهى الاختبار.
func onward() -> void:
	if _leaving:
		return
	if not session.proctor.sheet.is_empty():
		leave()
		return
	var next := ExamSession.stage_config(AcademyProgress.load_saved().next_practical_stage())
	if ContentDB.get_doc(str(next.get("map", ""))).has("grid") \
			and DriverRecord.load_saved(ContentDB.get_doc("rules").get("enforcement", {})).suspended:
		# الإجازة مسحوبة: مرحلة الشارع تنتظر. القائمة تقول ما المطلوب لاستعادتها.
		leave()
		return
	_leaving = true
	request_next_stage()
	# بناء الخريطة التالية يجمّد الشاشة ثواني: تُكتب «جارٍ التحميل» وتُرسم قبله.
	_end_title.text = "LOADING"
	_end_text.text = ""
	_onward.visible = false
	_later.visible = false
	if DisplayServer.get_name() != "headless":
		for i in 2:
			await RenderingServer.frame_post_draw
	session.reload()


## يسجّل طلب المرحلة التالية وخريطتها ليقرأهما مشهد القيادة عند إعادة بنائه.
func request_next_stage() -> void:
	var next := ExamSession.stage_config(AcademyProgress.load_saved().next_practical_stage())
	SaveSystem.set_setting(ExamProctor.SETTING, str(next.get("id", "")))
	SaveSystem.set_setting("game/map", str(next.get("map", "")))


## إلى القائمة. على الطريق تُنهى القيادة أولاً بملخصها (غراماتها تُحفظ)، وهو الذي يكمل الخروج.
func leave() -> void:
	_end.visible = false
	get_tree().paused = false
	session.request_exit()


func _process(delta: float) -> void:
	if hud == null:
		return
	var exam := session.proctor.exam
	if _end_pending and not hud.law_on_screen() and (session.law == null or not session.law.ended):
		_show_end()
	_flash = maxf(_flash - delta * 1.6, 0.0)
	_panel.visible = not exam.done and not hud.pause_open() and not hud.law_on_screen()
	if not _panel.visible:
		return
	var left := exam.time_left()
	_clock.text = "%d:%02d" % [int(left) / 60, int(left) % 60] if left >= 0.0 else ""
	_panel.modulate = Color.WHITE.lerp(Color(0.7, 0.85, 1.0), _flash)
	_panel.reset_size()
	var area := hud.safe_area()
	_panel.position = Vector2(area.get_center().x - _panel.size.x * 0.5, area.position.y + TOP)
