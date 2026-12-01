class_name MissionHud
extends Control
## المدرّب في مهمات الأكاديمية: لوحة أعلى الوسط تقول الخطوة الحالية وعددها، ولوحة ختام حين تُنجز المهمة.
## تختفي تحت لوحات المحاسبة وقائمة الإيقاف: رجل المرور أولى بالانتباه.

const WIDTH := 640.0
const TOP := 192.0

var hud: DrivingHud
var session: DrivingSession

var _panel: PanelContainer
var _text: Label
var _count: Label
var _clock: Label
var _failed: Control
var _failed_reason: Label
var _flash := 0.0
var _done: Control
var _done_title: Label
var _done_stars: StarRow
var _done_reward: Label
var _done_hint: Label


func _init() -> void:
	name = "MissionHud"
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
	style.border_color = UiTheme.TAXI_YELLOW
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	_panel.add_child(box)
	var head := HBoxContainer.new()
	box.add_child(head)
	_count = hud.text_label("", 18, UiTheme.TEXT_MUTED)
	_count.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_count.text_direction = Control.TEXT_DIRECTION_LTR
	head.add_child(_count)
	# زمن الخطوة في التحديات التي لها وقت: عدّ تنازلي بجانب رقم الخطوة.
	_clock = hud.text_label("", 20, UiTheme.LANE_WHITE, true)
	_clock.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_clock.text_direction = Control.TEXT_DIRECTION_LTR
	head.add_child(_clock)
	head.add_theme_constant_override("separation", 18)
	var who := hud.text_label("CHALLENGE" if session.is_challenge() else "INSTRUCTOR", 20, UiTheme.TAXI_YELLOW, true)
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if Localization.is_rtl() else HORIZONTAL_ALIGNMENT_LEFT
	head.add_child(who)
	_text = hud.text_label("", 23, UiTheme.LANE_WHITE, true)
	_text.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(WIDTH - 28.0, 0)
	_text.add_theme_constant_override("line_spacing", -6)
	box.add_child(_text)
	_build_done()
	_build_failed()
	session.mission_failed.connect(_on_failed)
	var runner := session.mission
	runner.step_changed.connect(func(_index: int) -> void:
		_flash = 1.0
		GameSettings.vibrate(25)
		_refresh())
	runner.step_restarted.connect(func(_index: int) -> void: hud.show_toast(tr("MISSION_STEP_RESTART")))
	session.mission_completed.connect(_on_completed)
	_refresh()


func _build_done() -> void:
	_done = hud.overlay(self)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", hud.panel_style(0.96))
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_done.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)
	var title := hud.text_label("MISSION_DONE", 34, UiTheme.TAXI_YELLOW, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	_done_title = hud.text_label("", 24, UiTheme.LANE_WHITE)
	_done_title.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_done_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_done_title)
	# النجوم والمكافأة: ما ناله اللاعب في هذه المحاولة.
	var prize := HBoxContainer.new()
	prize.add_theme_constant_override("separation", 18)
	prize.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(prize)
	_done_stars = StarRow.new(0, 40.0)
	prize.add_child(_done_stars)
	_done_reward = hud.text_label("", 26, UiTheme.TAXI_YELLOW, true)
	_done_reward.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_done_reward.text_direction = Control.TEXT_DIRECTION_LTR
	prize.add_child(_done_reward)
	prize.add_child(hud.text_label("REWARD_EARNED", 18, UiTheme.TEXT_MUTED))
	_done_hint = hud.text_label("MISSION_STARS_HINT", 18, UiTheme.TEXT_MUTED)
	_done_hint.layout_direction = Control.LAYOUT_DIRECTION_APPLICATION_LOCALE
	_done_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_done_hint)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	var stay := HudButton.new("MISSION_KEEP_DRIVING", Vector2(250, 76))
	stay.pressed.connect(func() -> void:
		_done.visible = false
		get_tree().paused = hud.pause_open())
	row.add_child(stay)
	var back := HudButton.new("CHALLENGE_BACK" if session.is_challenge() else "MISSION_BACK_TO_ACADEMY", Vector2(320, 76))
	back.accent = Color("5fc27e")
	back.lit = true
	back.pressed.connect(func() -> void:
		# ملخص القيادة (على الطريق) يظهر تحت هذه اللوحة: تُخفى قبله.
		_done.visible = false
		get_tree().paused = false
		session.exit_to_academy())
	row.add_child(back)


## لوحة «لم يكتمل التحدي»: السبب، ثم إعادة المحاولة أو العودة.
func _build_failed() -> void:
	_failed = hud.overlay(self)
	var panel := PanelContainer.new()
	panel.layout_direction = Control.LAYOUT_DIRECTION_APPLICATION_LOCALE
	panel.add_theme_stylebox_override("panel", hud.panel_style(0.96))
	panel.custom_minimum_size = Vector2(700, 0)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_failed.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)
	var title := hud.text_label("CHALLENGE_FAILED", 32, UiTheme.TAXI_YELLOW, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	_failed_reason = hud.text_label("", 24, UiTheme.LANE_WHITE)
	_failed_reason.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_failed_reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_failed_reason.custom_minimum_size = Vector2(660, 0)
	box.add_child(_failed_reason)
	var row := HBoxContainer.new()
	row.layout_direction = Control.LAYOUT_DIRECTION_LTR
	row.add_theme_constant_override("separation", 14)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	var leave := HudButton.new("PAUSE_EXIT", Vector2(260, 76))
	leave.pressed.connect(func() -> void:
		_failed.visible = false
		get_tree().paused = false
		SaveSystem.set_setting(LicenceScreen.OPEN_PAGE_SETTING, "challenges" if session.is_challenge() else "")
		session.request_exit())
	row.add_child(leave)
	var again := HudButton.new("CHALLENGE_RETRY", Vector2(320, 76))
	again.accent = Color("5fc27e")
	again.lit = true
	again.pressed.connect(retry)
	row.add_child(again)


## «أعد المحاولة»: القيادة تُعاد من البداية (على الطريق بعد ملخصها) والمهمة من خطوتها الأولى.
func retry() -> void:
	_failed.visible = false
	get_tree().paused = false
	session.request_restart()


func _on_failed(reason: String) -> void:
	var key := "CHALLENGE_FAIL_" + reason.to_upper()
	_failed_reason.text = key if tr(key) != key else "CHALLENGE_FAIL_OTHER"
	_failed.visible = true
	get_tree().paused = true


## أسفل لوحة المدرّب بوحدات اللوحة، أو صفر إن لم تكن ظاهرة.
func panel_bottom() -> float:
	if _panel == null or not _panel.visible:
		return 0.0
	return _panel.position.y + _panel.size.y


func is_blocking() -> bool:
	return _done.visible or _failed.visible


func _refresh() -> void:
	var runner := session.mission
	var now := runner.current()
	_text.text = ContentDB.localized(now.get("text", ""))
	_count.text = "%d / %d" % [mini(runner.index + 1, runner.steps().size()), runner.steps().size()]


func _on_completed() -> void:
	_done_title.text = ContentDB.localized(session.mission.mission.get("title", ""))
	_done_stars.earned = session.mission_stars
	_done_reward.text = "+" + LawHud.format_iqd(session.mission_reward)
	_done_hint.visible = session.mission_stars < LicencePath.MAX_STARS
	if session.is_challenge():
		# التحدي بلا نجوم. إن كان أُنجز اليوم من قبل فلا مكافأة ثانية، ويقال ذلك.
		_done_stars.visible = false
		_done_hint.text = "CHALLENGE_ALREADY_PAID"
		_done_hint.visible = session.mission_reward <= 0
	_done.visible = true
	get_tree().paused = true


func _process(delta: float) -> void:
	if hud == null:
		return
	_flash = maxf(_flash - delta * 1.6, 0.0)
	_panel.visible = not session.mission.done and not hud.pause_open() and not hud.law_on_screen()
	if not _panel.visible:
		return
	var left := session.mission.time_left()
	_clock.text = "%d:%02d" % [int(left) / 60, int(left) % 60] if left >= 0.0 else ""
	_panel.modulate = Color.WHITE.lerp(Color(1.0, 0.95, 0.6), _flash)
	_panel.reset_size()
	var area := hud.safe_area()
	_panel.position = Vector2(area.get_center().x - _panel.size.x * 0.5, area.position.y + TOP)
