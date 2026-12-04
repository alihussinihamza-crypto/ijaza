class_name DrivingHud
extends CanvasLayer
## واجهة القيادة: كل ما يلمسه السائق ويقرؤه أثناء القيادة.
## مواضع الأدوات ثابتة يساراً ويميناً ولا تنعكس مع اتجاه اللغة:
## الدواسات بترتيبها الحقيقي (الوقود يمين، الفرامل يساره)، وإشارة اليسار على اليسار.

const EDGE := 18.0
const TOAST_S := 3.2
const CHECK_RESULT_S := 7.0
const HINT_COOLDOWN_S := 4.0
const BUTTON_STEER_RATE := 2.4
const BUTTON_STEER_RETURN := 4.5
const TILT_FULL_LOCK := 0.45
## منحنيا الدواستين (PedalControl.curve، القرار 372). القابض خطي: نقطة التعشيق تُحسّ بالموضع نفسه.
const GAS_CURVE := 1.6
const BRAKE_CURVE := 1.3
const GAS_COLOR := Color("5fc27e")
const BRAKE_COLOR := Color("e0483d")
const CLUTCH_COLOR := Color("b8bec9")
const LIGHT_KEYS := ["LIGHTS_OFF", "LIGHTS_PARKING", "LIGHTS_LOW"]
const WIPER_KEYS := ["WIPERS_OFF", "WIPERS_SLOW", "WIPERS_FAST"]
const MIRROR_KEYS := {3: "MIRRORS_ALL", 1: "MIRRORS_ONE", 0: "MIRRORS_NONE"}
const LEVEL_KEYS := ["LEVEL_LOW", "LEVEL_MEDIUM", "LEVEL_HIGH"]


## منطقة السحب الحرة خلف الأدوات: تدير رأس السائق.
class LookArea:
	extends TouchControl
	signal dragged(relative: Vector2)
	signal let_go

	func _pointer_move(_position: Vector2, relative: Vector2) -> void:
		dragged.emit(relative)

	func _pointer_up() -> void:
		let_go.emit()


## مربع صغير بعلامة صح، لقائمة فحص ما قبل الانطلاق.
class TickBox:
	extends Control
	var done := false:
		set(value):
			done = value
			queue_redraw()

	func _init() -> void:
		custom_minimum_size = Vector2(22, 22)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_rect(Rect2(1, 1, 20, 20), Color(1, 1, 1, 0.7), false, 2.0)
		if done:
			draw_rect(Rect2(2, 2, 18, 18), Color("2e7d4f"))
			draw_polyline(PackedVector2Array([Vector2(5, 11), Vector2(9, 16), Vector2(17, 6)]), Color.WHITE, 3.0, true)


var session: DrivingSession
var car: PlayerCar

var _root: Control
var _wheel: SteeringControl
var _steer_left: HudButton
var _steer_right: HudButton
var _gas: PedalControl
var _brake: PedalControl
var _clutch: PedalControl
var _gear_buttons: Dictionary = {}
var _gear_row: Control
var _handbrake: HudButton
var _dashboard: DashboardPanel
var _signal_left: HudButton
var _signal_right: HudButton
var _hazards: HudButton
var _mirror_views: Dictionary = {}
var _look_left: HudButton
var _look_right: HudButton
var _pause_button: HudButton
var _camera_button: HudButton
var _engine: HudButton
var _belt: HudButton
var _switches_toggle: HudButton
var _switches: Control
var _switch_buttons: Dictionary = {}
var _recover: HudButton
var _toast_panel: PanelContainer
var _toast_label: Label
var _toast_left := 0.0
var _checklist_panel: PanelContainer
var _ticks: Dictionary = {}
var _checklist_hide_in := -1.0
var _yard_label: Label
var _adjust_panel: PanelContainer
var _pause_menu: Control
var _mission: MissionHud
var _exam: ExamHud
var _pause_buttons: Dictionary = {}
## «كمية المرور تتغير من القيادة التالية»: تظهر حين يختار اللاعب مستوى رسوم بأعداد غير التي بُنيت بها القيادة (القرار 252).
var _pause_notice: Label
var _card: Control
var _card_labels: Dictionary = {}
var _adjusting := false
var _button_steer := 0.0
var _hint_cooldown := 0.0
var _was_stalled := false
var _camera_before_adjust: CameraRig.Mode = CameraRig.Mode.CHASE
var _law: LawHud
var _abs_pulse := 0.0
var _last_gear := ""
const ABS_PULSE_S := 0.11


func setup(driving_session: DrivingSession) -> void:
	session = driving_session
	car = session.car
	name = "DrivingHud"
	layer = 10
	# الواجهة تبقى تعمل أثناء الإيقاف المؤقت حتى تُستعمل قائمة الإيقاف.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	session.toast.connect(show_toast)
	session.checklist_changed.connect(_refresh_checklist)
	session.yard_changed.connect(_refresh_yard)
	session.restarted.connect(_on_restarted)
	session.stuck_changed.connect(_on_stuck_changed)
	session.rig.mode_changed.connect(func(_mode: CameraRig.Mode) -> void:
		_refresh_mirrors()
		_refresh_camera_caption())
	GameSettings.changed.connect(func(key: String) -> void:
		# المنظور المحفوظ (camera/view) يغيّر ما تحدّثه mode_changed وحدها، لا تخطيط الواجهة كله.
		if not key.begins_with("camera/"):
			_apply_settings())
	get_viewport().size_changed.connect(_layout)
	_apply_settings()
	_refresh_all()


func show_toast(text: String) -> void:
	_toast_label.text = text
	_toast_panel.visible = true
	_toast_panel.reset_size()
	_toast_left = TOAST_S
	_layout_toast()


func pause_open() -> bool:
	return _pause_menu.visible


## هل على الشاشة شيء من لوحات المحاسبة (أمر توقف، حوار، حادث)؟ المدرّب يسكت عندها.
func law_on_screen() -> bool:
	return _law != null and _law.on_screen()


## زر الرجوع في أندرويد، وخروج التطبيق إلى الخلفية (مكالمة مثلاً): تتوقف اللعبة على قائمة الإيقاف.
func _handle_app_event(what: int) -> void:
	if _pause_menu == null or session == null:
		return
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _pause_menu.visible:
			_close_pause()
		elif not is_paused():
			_open_pause()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		if not is_paused() and (session.law == null or not session.law.ended):
			_open_pause()


func is_paused() -> bool:
	return _pause_menu.visible or _card.visible or _law_blocks()


func _law_blocks() -> bool:
	return (_law != null and _law.is_blocking()) or (_mission != null and _mission.is_blocking()) \
		or (_exam != null and _exam.is_blocking())


# ---------------------------------------------------------------------------
# كل إطار
# ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	if _toast_left > 0.0:
		_toast_left -= delta
		if _toast_left <= 0.0:
			_toast_panel.visible = false
	if _checklist_hide_in > 0.0:
		_checklist_hide_in -= delta
		if _checklist_hide_in <= 0.0:
			_checklist_panel.visible = false
	if get_tree().paused:
		return
	_hint_cooldown = maxf(_hint_cooldown - delta, 0.0)
	_write_input(delta)
	_dashboard.update_from(car)
	_dashboard.speed_limit = session.speed_limit_kmh()
	_refresh_states()
	_hint_engine_problems()
	_haptics(delta)


## اهتزاز خفيف يحسّه السائق (إذن الاهتزاز موجود، ويطفئه خيار controls/vibration): نبض ABS ونقلة الناقل.
func _haptics(delta: float) -> void:
	_abs_pulse = maxf(_abs_pulse - delta, 0.0)
	if car.abs_active and _abs_pulse <= 0.0:
		_abs_pulse = ABS_PULSE_S
		GameSettings.vibrate(16)
	var gear := car.drivetrain.gear_label()
	if gear != _last_gear:
		if not _last_gear.is_empty():
			GameSettings.vibrate(12)
		_last_gear = gear


const CAMERA_VIEW_KEYS := ["CAMERA_VIEW_CHASE", "CAMERA_VIEW_FAR", "CAMERA_VIEW_HOOD", "CAMERA_VIEW_COCKPIT", "CAMERA_VIEW_TOP"]


## زر الكاميرا يكتب المنظور الحالي تحت اسمه.
func _refresh_camera_caption() -> void:
	if _camera_button != null:
		_camera_button.caption = tr(CAMERA_VIEW_KEYS[session.rig.mode])


func _write_input(delta: float) -> void:
	var input := car.input
	match str(GameSettings.value("controls/steering_mode")):
		"buttons":
			var wanted := float(_steer_left.is_held()) - float(_steer_right.is_held())
			var rate := BUTTON_STEER_RATE if wanted != 0.0 else BUTTON_STEER_RETURN
			_button_steer = move_toward(_button_steer, wanted, rate * delta)
			input.steer = _button_steer
		"tilt":
			var gravity := Input.get_accelerometer()
			if gravity.length() > 1.0:
				# ميل الهاتف يميناً يجعل محور x سالباً، والمقود السالب يمين.
				var tilt := gravity.x / gravity.length()
				input.steer = clampf(tilt / TILT_FULL_LOCK * float(GameSettings.value("controls/sensitivity")), -1.0, 1.0)
		_:
			input.steer = _wheel.steer
	input.write_pedals(_gas.value, _gas.output(), _brake.value, _brake.output())
	input.clutch = _clutch.output() if car.drivetrain.is_manual else 0.0
	# اللاعب يقود باللمس: عون المقود يعمل (السائق الآلي يكتب المدخل والواجهة متوقفة، فيبقى بلا عون).
	car.steer_assist = true
	if OS.has_feature("pc"):
		_read_keyboard(input)


## لوحة المفاتيح للتجربة على الحاسوب: الأسهم للقيادة، ومسطرة المسافة لفرامل اليد.
func _read_keyboard(input: DriverInput) -> void:
	var steer := float(Input.is_physical_key_pressed(KEY_LEFT)) - float(Input.is_physical_key_pressed(KEY_RIGHT))
	if steer != 0.0:
		input.steer = steer
	if Input.is_physical_key_pressed(KEY_UP):
		input.throttle = 1.0
	if Input.is_physical_key_pressed(KEY_DOWN):
		input.brake = 1.0
	if Input.is_physical_key_pressed(KEY_SHIFT):
		input.clutch = 1.0


func _hint_engine_problems() -> void:
	var stalled := car.drivetrain.stalled
	if stalled and not _was_stalled:
		show_toast(tr("HINT_STALLED"))
		GameSettings.vibrate(120)
	_was_stalled = stalled
	if not car.drivetrain.engine_running and not stalled and car.input.throttle > 0.4 and _hint_cooldown <= 0.0:
		_hint_cooldown = HINT_COOLDOWN_S
		show_toast(tr("HINT_ENGINE_OFF"))


# ---------------------------------------------------------------------------
# البناء
# ---------------------------------------------------------------------------

func _build() -> void:
	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.layout_direction = Control.LAYOUT_DIRECTION_LTR
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = get_tree().root.theme
	add_child(_root)

	var look := LookArea.new()
	look.set_anchors_preset(Control.PRESET_FULL_RECT)
	look.dragged.connect(_on_look_dragged)
	look.let_go.connect(func() -> void: session.rig.end_drag_look())
	_root.add_child(look)

	_wheel = SteeringControl.new(264.0)
	_wheel.horn_changed.connect(_on_horn)
	_root.add_child(_wheel)
	_steer_left = _button("", Vector2(124, 150))
	_steer_left.glyph = HudButton.Glyph.ARROW_LEFT
	_steer_right = _button("", Vector2(124, 150))
	_steer_right.glyph = HudButton.Glyph.ARROW_RIGHT

	_gas = PedalControl.new("HUD_GAS", GAS_COLOR, Vector2(98, 204))
	_brake = PedalControl.new("HUD_BRAKE", BRAKE_COLOR, Vector2(112, 172))
	_clutch = PedalControl.new("HUD_CLUTCH", CLUTCH_COLOR, Vector2(92, 172))
	_gas.curve = GAS_CURVE
	_brake.curve = BRAKE_CURVE
	for pedal: PedalControl in [_gas, _brake, _clutch]:
		_root.add_child(pedal)
	_clutch.visible = car.drivetrain.is_manual

	_build_gear_row()
	_handbrake = _button("HUD_HANDBRAKE", Vector2(132, 60))
	_handbrake.accent = Color("e0483d")
	_handbrake.pressed.connect(func() -> void: car.controls.toggle(&"handbrake"))

	_dashboard = DashboardPanel.new()
	_dashboard.set_redline(car.drivetrain.redline_rpm)
	_dashboard.light_tapped.connect(_open_card)
	_root.add_child(_dashboard)

	_signal_left = _button("", Vector2(96, 76))
	_signal_left.glyph = HudButton.Glyph.ARROW_LEFT
	_signal_left.accent = Color("5fc27e")
	_signal_left.pressed.connect(func() -> void: car.controls.toggle_indicator(CarControls.Indicator.LEFT))
	_signal_right = _button("", Vector2(96, 76))
	_signal_right.glyph = HudButton.Glyph.ARROW_RIGHT
	_signal_right.accent = Color("5fc27e")
	_signal_right.pressed.connect(func() -> void: car.controls.toggle_indicator(CarControls.Indicator.RIGHT))
	_hazards = _button("", Vector2(72, 48))
	_hazards.glyph = HudButton.Glyph.TRIANGLE
	_hazards.accent = Color("e0483d")
	_hazards.pressed.connect(func() -> void: car.controls.toggle_hazards())

	var mirror_sizes := {
		MirrorSystem.Mirror.LEFT: Vector2(156, 106),
		MirrorSystem.Mirror.CENTER: Vector2(330, 98),
		MirrorSystem.Mirror.RIGHT: Vector2(156, 106),
	}
	for mirror: MirrorSystem.Mirror in mirror_sizes:
		var view := MirrorView.new(mirror_sizes[mirror])
		view.texture = session.mirrors.texture(mirror)
		view.glanced.connect(session.note_mirror_checked)
		view.adjusted.connect(func(relative: Vector2) -> void: session.mirrors.adjust(mirror, relative))
		_root.add_child(view)
		_mirror_views[mirror] = view

	_look_left = _button("HUD_LOOK_LEFT", Vector2(156, 54))
	_look_left.pressed.connect(_on_look.bind(1))
	_look_left.released.connect(_on_look.bind(0))
	_look_right = _button("HUD_LOOK_RIGHT", Vector2(156, 54))
	_look_right.pressed.connect(_on_look.bind(-1))
	_look_right.released.connect(_on_look.bind(0))

	_pause_button = _button("", Vector2(72, 66))
	_pause_button.icon = UiTheme.icon("pause")
	_pause_button.pressed.connect(_open_pause)
	_camera_button = _button("", Vector2(150, 66))
	_camera_button.icon = UiTheme.icon("camera")
	_camera_button.pressed.connect(func() -> void: session.rig.cycle_mode())

	_engine = _button("HUD_ENGINE", Vector2(126, 70))
	_engine.icon = UiTheme.icon("power")
	_engine.accent = Color("5fc27e")
	_engine.pressed.connect(session.toggle_engine)
	_belt = _button("HUD_SEATBELT", Vector2(126, 70))
	_belt.icon = UiTheme.icon("seatbelt")
	_belt.accent = Color("5fc27e")
	_belt.pressed.connect(func() -> void: car.controls.toggle(&"seatbelt"))
	_switches_toggle = _button("HUD_SWITCHES", Vector2(126, 70))
	_switches_toggle.icon = UiTheme.icon("lights")
	_switches_toggle.pressed.connect(func() -> void: _switches.visible = not _switches.visible)

	_recover = _button("HUD_RECOVER", Vector2(360, 76))
	_recover.accent = Color("f2b705")
	_recover.lit = true
	_recover.font_size = 24
	_recover.visible = false
	_recover.pressed.connect(session.recover_car)

	_build_switches()
	_build_checklist()
	_build_toast()
	_build_adjust_panel()
	_build_pause_menu()
	_build_card()
	if session.law != null:
		# فوق كل ما سبق: بطاقة الغرامة وملخص القيادة يغطيان الشاشة.
		_law = LawHud.new()
		_root.add_child(_law)
		_law.setup(self, session.law)
		_law.summary_closed.connect(_on_summary_closed)
	if session.mission != null:
		_mission = MissionHud.new()
		_root.add_child(_mission)
		_mission.setup(self, session)
	if session.proctor != null:
		_exam = ExamHud.new()
		_root.add_child(_exam)
		_exam.setup(self, session)
	_layout()


func _button(key: String, minimum: Vector2) -> HudButton:
	var button := HudButton.new(key, minimum)
	_root.add_child(button)
	return button


func _build_gear_row() -> void:
	_gear_row = Control.new()
	_gear_row.layout_direction = Control.LAYOUT_DIRECTION_LTR
	_gear_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_gear_row)
	var labels: Array = []
	if car.drivetrain.is_manual:
		labels.append(["R", Drivetrain.MANUAL_REVERSE])
		labels.append(["N", Drivetrain.MANUAL_NEUTRAL])
		for gear in range(1, car.drivetrain.gear_count() + 1):
			labels.append([str(gear), gear])
	else:
		labels = [["P", Drivetrain.Selector.PARK], ["R", Drivetrain.Selector.REVERSE],
			["N", Drivetrain.Selector.NEUTRAL], ["D", Drivetrain.Selector.DRIVE]]
	var width := 56.0 if car.drivetrain.is_manual else 66.0
	var x := 0.0
	for entry: Array in labels:
		var button := HudButton.new("", Vector2(width, 62))
		button.caption = entry[0]
		button.font_size = 26
		button.position = Vector2(x, 0)
		button.pressed.connect(_on_gear.bind(entry[1]))
		_gear_row.add_child(button)
		_gear_buttons[entry[0]] = button
		x += width + 6.0
	_gear_row.size = Vector2(x - 6.0, 62)


func _build_switches() -> void:
	_switches = PanelContainer.new()
	_switches.visible = false
	_root.add_child(_switches)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	_switches.add_child(grid)
	var actions := {
		"lights": func() -> void: car.controls.cycle_lights(),
		"high_beam": _on_high_beam,
		"wipers": func() -> void: car.controls.cycle_wipers(),
		"defog": func() -> void: car.controls.toggle(&"defog"),
		"cabin_light": func() -> void: car.controls.toggle(&"cabin_light"),
		"window_open": func() -> void: car.controls.toggle(&"window_open"),
		"adjust": _toggle_adjust,
	}
	for id: String in actions:
		var button := HudButton.new("", Vector2(168, 62))
		button.pressed.connect(actions[id])
		grid.add_child(button)
		_switch_buttons[id] = button


func _build_checklist() -> void:
	_checklist_panel = PanelContainer.new()
	_checklist_panel.layout_direction = Control.LAYOUT_DIRECTION_APPLICATION_LOCALE
	_checklist_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_checklist_panel.add_theme_stylebox_override("panel", panel_style(0.74))
	_root.add_child(_checklist_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", -6)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_checklist_panel.add_child(box)
	var title := text_label("CHECK_TITLE", 18, UiTheme.TAXI_YELLOW, true)
	box.add_child(title)
	for step in PreDriveChecklist.ORDER:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var tick := TickBox.new()
		tick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(tick)
		row.add_child(text_label(PreDriveChecklist.LABEL_KEYS[step], 16, UiTheme.LANE_WHITE))
		box.add_child(row)
		_ticks[step] = tick
	_yard_label = text_label("", 17, UiTheme.LANE_WHITE, true)
	_yard_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_yard_label.layout_direction = Control.LAYOUT_DIRECTION_APPLICATION_LOCALE
	# خلفية داكنة حتى يُقرأ النص فوق الجدار والسماء.
	var yard_style := panel_style(0.74)
	yard_style.set_content_margin_all(8)
	_yard_label.add_theme_stylebox_override("normal", yard_style)
	_root.add_child(_yard_label)


func _build_toast() -> void:
	_toast_panel = PanelContainer.new()
	_toast_panel.visible = false
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.layout_direction = Control.LAYOUT_DIRECTION_APPLICATION_LOCALE
	_toast_panel.add_theme_stylebox_override("panel", panel_style(0.9))
	_root.add_child(_toast_panel)
	_toast_label = text_label("", 22, UiTheme.LANE_WHITE, true)
	_toast_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_toast_panel.add_child(_toast_label)


func _build_adjust_panel() -> void:
	_adjust_panel = PanelContainer.new()
	_adjust_panel.visible = false
	_adjust_panel.layout_direction = Control.LAYOUT_DIRECTION_APPLICATION_LOCALE
	_adjust_panel.add_theme_stylebox_override("panel", panel_style(0.92))
	_root.add_child(_adjust_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	_adjust_panel.add_child(box)
	box.add_child(text_label("HUD_ADJUST", 20, UiTheme.TAXI_YELLOW, true))
	box.add_child(text_label("ADJUST_HINT", 16, UiTheme.LANE_WHITE))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	var up := HudButton.new("ADJUST_SEAT_UP", Vector2(140, 58))
	up.pressed.connect(func() -> void: session.rig.adjust_seat(0.02))
	var down := HudButton.new("ADJUST_SEAT_DOWN", Vector2(140, 58))
	down.pressed.connect(func() -> void: session.rig.adjust_seat(-0.02))
	var done := HudButton.new("ADJUST_DONE", Vector2(110, 58))
	done.accent = Color("5fc27e")
	done.lit = true
	done.pressed.connect(_toggle_adjust)
	for button: HudButton in [up, down, done]:
		row.add_child(button)


func _build_pause_menu() -> void:
	_pause_menu = overlay()
	var panel := PanelContainer.new()
	panel.layout_direction = Control.LAYOUT_DIRECTION_APPLICATION_LOCALE
	panel.add_theme_stylebox_override("panel", panel_style(0.97))
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_pause_menu.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	var title := text_label("PAUSE_TITLE", 30, UiTheme.TAXI_YELLOW, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	_pause_notice = text_label("PAUSE_COUNTS_NEXT_DRIVE", 18, UiTheme.TAXI_YELLOW)
	_pause_notice.name = "CountsNotice"
	_pause_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pause_notice.visible = false
	box.add_child(_pause_notice)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	box.add_child(grid)
	var actions := {
		"resume": _close_pause,
		"restart": _restart_from_pause,
		"exit": _exit_from_pause,
		"steering": func() -> void: GameSettings.cycle("controls/steering_mode", Array(GameSettings.STEERING_MODES)),
		"sensitivity": func() -> void: GameSettings.cycle("controls/sensitivity", GameSettings.SENSITIVITY_LEVELS),
		"left_handed": func() -> void: GameSettings.set_value("controls/left_handed", not GameSettings.value("controls/left_handed")),
		"vibration": func() -> void: GameSettings.set_value("controls/vibration", not GameSettings.value("controls/vibration")),
		# مستوى الرسوم يضع الخيارات كلها معاً، وحارس الأداء يبقى يعمل فوقه.
		"quality": func() -> void: GameSettings.cycle_quality(),
		# من غيّر الرسوم بيده لا يُعاكسه حارس الأداء: يتوقف حتى يعيد تشغيله.
		"mirrors": func() -> void:
			GameSettings.set_value(QualityGovernor.SETTING, false)
			GameSettings.cycle("graphics/mirrors", GameSettings.MIRROR_COUNTS),
		"resolution": func() -> void:
			GameSettings.set_value(QualityGovernor.SETTING, false)
			GameSettings.cycle("graphics/resolution_scale", GameSettings.RESOLUTION_SCALES),
		"shadows": func() -> void:
			GameSettings.set_value(QualityGovernor.SETTING, false)
			GameSettings.set_value("graphics/shadows", not GameSettings.value("graphics/shadows")),
		"glow": func() -> void:
			GameSettings.set_value(QualityGovernor.SETTING, false)
			GameSettings.set_value("graphics/glow", not GameSettings.value("graphics/glow")),
		"auto_quality": func() -> void: GameSettings.set_value(QualityGovernor.SETTING, not GameSettings.value(QualityGovernor.SETTING)),
		"time": func() -> void:
			if session.mission_fixes("time"):
				show_toast(tr("MISSION_WEATHER_FIXED"))
				return
			var times := Atmosphere.time_ids()
			GameSettings.set_value("graphics/time_of_day", times[(times.find(session.time_of_day()) + 1) % times.size()]),
		"weather": func() -> void:
			if session.mission_fixes("weather"):
				show_toast(tr("MISSION_WEATHER_FIXED"))
				return
			var kinds := Atmosphere.weather_ids()
			GameSettings.set_value("graphics/weather", kinds[(kinds.find(session.weather()) + 1) % kinds.size()]),
		"vehicle": _next_vehicle,
		"surface": _next_surface,
		"language": func() -> void: Localization.apply_locale(Localization.next_locale()),
		"music": func() -> void: GameSettings.cycle(AudioMix.MUSIC_SETTING, AudioMix.VOLUME_LEVELS),
		"effects": func() -> void: GameSettings.cycle(AudioMix.EFFECTS_SETTING, AudioMix.VOLUME_LEVELS),
	}
	for id: String in actions:
		var button := HudButton.new("", Vector2(250, 70))
		button.pressed.connect(actions[id])
		grid.add_child(button)
		_pause_buttons[id] = button
	_pause_buttons["resume"].accent = Color("5fc27e")
	_pause_buttons["resume"].lit = true


func _build_card() -> void:
	_card = overlay()
	var panel := PanelContainer.new()
	panel.layout_direction = Control.LAYOUT_DIRECTION_APPLICATION_LOCALE
	panel.add_theme_stylebox_override("panel", panel_style(0.97))
	panel.custom_minimum_size = Vector2(680, 0)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_card.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	_card_labels["name"] = text_label("", 30, UiTheme.TAXI_YELLOW, true)
	box.add_child(_card_labels["name"])
	box.add_child(text_label("CARD_MEANING", 18, UiTheme.TEXT_MUTED, true))
	_card_labels["meaning"] = text_label("", 22, UiTheme.LANE_WHITE)
	box.add_child(_card_labels["meaning"])
	box.add_child(text_label("CARD_ACTION", 18, UiTheme.TEXT_MUTED, true))
	_card_labels["action"] = text_label("", 22, UiTheme.LANE_WHITE)
	box.add_child(_card_labels["action"])
	for id: String in _card_labels:
		var label: Label = _card_labels[id]
		label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_constant_override("line_spacing", -8)
	var close := HudButton.new("CARD_CLOSE", Vector2(180, 64))
	close.accent = Color("5fc27e")
	close.lit = true
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close.pressed.connect(_close_card)
	box.add_child(close)


## طبقة داكنة تغطي الشاشة وتمنع اللمس عمّا تحتها.
func overlay(parent: Control = null) -> Control:
	var overlay := ColorRect.new()
	overlay.color = Color(0, 0, 0, 0.62)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.visible = false
	(parent if parent != null else _root).add_child(overlay)
	return overlay


func panel_style(opacity: float) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.02, 0.05, 0.13, opacity)
	style.set_corner_radius_all(18)
	style.set_content_margin_all(14)
	style.set_border_width_all(1)
	style.border_color = Color(1, 1, 1, 0.12)
	style.anti_aliasing = true
	return style


func text_label(key: String, font_size: int, color: Color, bold: bool = false) -> Label:
	var label := Label.new()
	label.text = key
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	if bold:
		label.add_theme_font_override("font", UiTheme.font_bold)
	return label


# ---------------------------------------------------------------------------
# المواضع
# ---------------------------------------------------------------------------

func _layout() -> void:
	if _root == null:
		return
	var area := safe_area()
	var left := area.position.x + EDGE
	var right := area.end.x - EDGE
	var top := area.position.y + 10.0
	var bottom := area.end.y - 12.0
	var middle := area.get_center().x
	var lefty: bool = GameSettings.value("controls/left_handed")

	# المقود في جهة، والدواسات والناقل في الجهة الأخرى. وضع الأعسر يبدّل الجهتين فقط.
	var wheel_x := right - _wheel.size.x if lefty else left
	_wheel.position = Vector2(wheel_x, bottom - _wheel.size.y)
	_steer_left.position = Vector2(wheel_x, bottom - 150)
	_steer_right.position = Vector2(wheel_x + 140, bottom - 150)

	var pedals_width := _gas.size.x + 14.0 + _brake.size.x
	if _clutch.visible:
		pedals_width += 14.0 + _clutch.size.x
	var pedals_x := left if lefty else right - pedals_width
	var x := pedals_x
	if _clutch.visible:
		_clutch.position = Vector2(x, bottom - _clutch.size.y)
		x += _clutch.size.x + 14.0
	_brake.position = Vector2(x, bottom - _brake.size.y)
	x += _brake.size.x + 14.0
	_gas.position = Vector2(x, bottom - _gas.size.y)

	var gear_y := bottom - _gas.size.y - 14.0 - _gear_row.size.y
	var gear_x := left if lefty else right - _gear_row.size.x
	_gear_row.position = Vector2(gear_x, gear_y)
	var handbrake_x := left if lefty else right - _handbrake.size.x
	_handbrake.position = Vector2(handbrake_x, gear_y - 10.0 - _handbrake.size.y)

	_dashboard.position = Vector2(middle - _dashboard.size.x * 0.5, bottom - _dashboard.size.y)
	# الإشارتان على جانبَي لوحة العدادات والتحذير فوق اليسرى: يبقى ما فوق اللوحة للسيارة والطريق
	# (القرار 373). إن ضاق الجانبان (قابض في سيارة يدوية على شاشة ضيقة) تعود الإشارتان فوق اللوحة.
	var flank_y := _dashboard.position.y + (_dashboard.size.y - _signal_left.size.y) * 0.5 + 20.0
	var left_x := _dashboard.position.x - 12.0 - _signal_left.size.x
	var right_x := _dashboard.position.x + _dashboard.size.x + 12.0
	var occupied: Array[Rect2] = [Rect2(_wheel.position, _wheel.size)]
	for pedal: PedalControl in [_gas, _brake, _clutch]:
		if pedal.visible:
			occupied.append(Rect2(pedal.position, pedal.size))
	var flanks_free := true
	for rect: Rect2 in occupied:
		if rect.intersects(Rect2(Vector2(left_x, flank_y), _signal_left.size).grow(4.0)) \
				or rect.intersects(Rect2(Vector2(right_x, flank_y), _signal_right.size).grow(4.0)):
			flanks_free = false
	var signal_y := _dashboard.position.y - _hazards.size.y - 8.0
	_hazards.position = Vector2(middle - _hazards.size.x * 0.5, signal_y)
	if flanks_free:
		_signal_left.position = Vector2(left_x, flank_y)
		_signal_right.position = Vector2(right_x, flank_y)
		_hazards.position = Vector2(left_x + (_signal_left.size.x - _hazards.size.x) * 0.5, flank_y - _hazards.size.y - 10.0)
	else:
		_signal_left.position = Vector2(_hazards.position.x - 10.0 - _signal_left.size.x, signal_y)
		_signal_right.position = Vector2(_hazards.position.x + _hazards.size.x + 10.0, signal_y)

	var center_view: MirrorView = _mirror_views[MirrorSystem.Mirror.CENTER]
	var left_view: MirrorView = _mirror_views[MirrorSystem.Mirror.LEFT]
	var right_view: MirrorView = _mirror_views[MirrorSystem.Mirror.RIGHT]
	center_view.position = Vector2(middle - center_view.size.x * 0.5, top)
	left_view.position = Vector2(center_view.position.x - 10.0 - left_view.size.x, top)
	right_view.position = Vector2(center_view.position.x + center_view.size.x + 10.0, top)
	_look_left.position = left_view.position + Vector2(0, left_view.size.y + 8.0)
	_look_right.position = right_view.position + Vector2(0, right_view.size.y + 8.0)

	_pause_button.position = Vector2(left, top)
	_camera_button.position = Vector2(left + _pause_button.size.x + 8.0, top)
	var column_y := top + 86.0
	for button: HudButton in [_engine, _belt, _switches_toggle]:
		button.position = Vector2(left, column_y)
		column_y += button.size.y + 8.0
	_switches.position = Vector2(left + 136.0, top + 86.0)

	_checklist_panel.reset_size()
	_checklist_panel.position = Vector2(right - _checklist_panel.size.x, top)
	_yard_label.reset_size()
	_yard_label.position = Vector2(right - _yard_label.size.x, top + _checklist_panel.size.y + 6.0 if _checklist_panel.visible else top)
	_adjust_panel.reset_size()
	_adjust_panel.position = Vector2(middle - _adjust_panel.size.x * 0.5, _below_instructor(top + 190.0))
	# تحت موضع لافتة أمر التوقف، فلا تغطيه وهو مطلوب.
	_recover.position = Vector2(middle - _recover.size.x * 0.5, top + 396.0)
	_layout_toast()


func _layout_toast() -> void:
	var area := safe_area()
	_toast_panel.position = Vector2(area.get_center().x - _toast_panel.size.x * 0.5, _below_instructor(area.position.y + 184.0))


## لوحة المدرّب في المهمات تأخذ أعلى الوسط: ما كان يُعرض هناك (التنبيه، لوحة ضبط المقعد) ينزل تحتها،
## وإلا غطّته فلا يقرأ اللاعب لماذا رُفض طلبه ولا يرى زر «تم».
func _below_instructor(y: float) -> float:
	if _exam != null:
		return maxf(y, _exam.panel_bottom() + 8.0)
	if _mission == null:
		return y
	return maxf(y, _mission.panel_bottom() + 8.0)


## المساحة الآمنة بوحدات اللوحة، بعيداً عن ثقب الكاميرا والحواف المنحنية.
func safe_area() -> Rect2:
	var view := _root.get_viewport_rect().size
	var area := Rect2(Vector2.ZERO, view)
	if OS.has_feature("mobile"):
		var window := Vector2(DisplayServer.window_get_size())
		var safe := Rect2(DisplayServer.get_display_safe_area())
		if window.x > 0.0 and window.y > 0.0:
			var scale := view / window
			var from := Vector2(maxf(safe.position.x, 0.0), maxf(safe.position.y, 0.0)) * scale
			var to := Vector2(minf(safe.end.x, window.x), minf(safe.end.y, window.y)) * scale
			area = Rect2(from, to - from)
	return area


# ---------------------------------------------------------------------------
# تحديث الحالة والنصوص
# ---------------------------------------------------------------------------

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _root != null:
		_refresh_all()
	else:
		_handle_app_event(what)


func _refresh_all() -> void:
	_refresh_states()
	_refresh_camera_caption()
	_refresh_switch_texts()
	_refresh_pause_texts()
	_refresh_checklist()
	_refresh_yard()
	_layout()


func _apply_settings() -> void:
	var mode := str(GameSettings.value("controls/steering_mode"))
	_wheel.visible = mode == "wheel"
	_wheel.sensitivity = float(GameSettings.value("controls/sensitivity"))
	_steer_left.visible = mode == "buttons"
	_steer_right.visible = mode == "buttons"
	_refresh_mirrors()
	_refresh_pause_texts()
	_layout()


func _refresh_mirrors() -> void:
	var top_view := session.rig.mode == CameraRig.Mode.TOP
	session.mirrors.enabled = not top_view
	for mirror: MirrorSystem.Mirror in _mirror_views:
		var view: MirrorView = _mirror_views[mirror]
		view.active = session.mirrors.is_active(mirror)
		view.visible = not top_view and int(GameSettings.value("graphics/mirrors")) > 0
	_look_left.visible = not top_view
	_look_right.visible = not top_view


func _refresh_states() -> void:
	var controls := car.controls
	_signal_left.lit = controls.left_lamp_on() or (controls.indicator == CarControls.Indicator.LEFT and not controls.hazards)
	_signal_right.lit = controls.right_lamp_on() or (controls.indicator == CarControls.Indicator.RIGHT and not controls.hazards)
	_hazards.lit = controls.hazards
	_handbrake.lit = controls.handbrake
	_engine.lit = car.drivetrain.engine_running
	_belt.lit = controls.seatbelt
	var current := car.drivetrain.gear_label()
	for label: String in _gear_buttons:
		_gear_buttons[label].lit = label == current
	_switch_buttons["lights"].lit = controls.lights != CarControls.Lights.OFF
	_switch_buttons["high_beam"].lit = controls.high_beam
	_switch_buttons["wipers"].lit = controls.wipers != CarControls.Wipers.OFF
	_switch_buttons["defog"].lit = controls.defog
	_switch_buttons["cabin_light"].lit = controls.cabin_light
	_switch_buttons["window_open"].lit = controls.window_open
	_switch_buttons["adjust"].lit = _adjusting
	_switch_buttons["lights"].sub_caption = tr(LIGHT_KEYS[controls.lights])
	_switch_buttons["wipers"].sub_caption = tr(WIPER_KEYS[controls.wipers])
	_switch_buttons["window_open"].sub_caption = tr("STATE_OPEN" if controls.window_open else "STATE_CLOSED")


func _refresh_switch_texts() -> void:
	var keys := {
		"lights": "HUD_LIGHTS", "high_beam": "HUD_HIGH_BEAM", "wipers": "HUD_WIPERS", "defog": "HUD_DEFOG",
		"cabin_light": "HUD_CABIN_LIGHT", "window_open": "HUD_WINDOW", "adjust": "HUD_ADJUST",
	}
	for id: String in keys:
		_switch_buttons[id].caption = tr(keys[id])


func _refresh_pause_texts() -> void:
	if _pause_buttons.is_empty():
		return
	var on_off := func(enabled: Variant) -> String: return tr("STATE_ON" if enabled else "STATE_OFF")
	_set_pause_text("resume", "PAUSE_RESUME", "")
	_set_pause_text("restart", "PAUSE_RESTART", "")
	_set_pause_text("exit", "PAUSE_EXIT", "")
	_set_pause_text("steering", "SETTING_STEERING", tr("STEERING_" + str(GameSettings.value("controls/steering_mode")).to_upper()))
	var level := GameSettings.SENSITIVITY_LEVELS.find(float(GameSettings.value("controls/sensitivity")))
	_set_pause_text("sensitivity", "SETTING_SENSITIVITY", tr(LEVEL_KEYS[clampi(level, 0, 2)]))
	_set_pause_text("left_handed", "SETTING_LEFT_HANDED", on_off.call(GameSettings.value("controls/left_handed")))
	_set_pause_text("vibration", "SETTING_VIBRATION", on_off.call(GameSettings.value("controls/vibration")))
	_set_pause_text("quality", "SETTING_QUALITY", tr(quality_key(GameSettings.quality_label())))
	# عدد المركبات والمشاة يُقرأ عند بناء الخريطة: المستوى الجديد يغيّره في القيادة التالية.
	_pause_notice.visible = session.yard is RoadMap and (session.yard as RoadMap).counts_wait_for_next_drive()
	_set_pause_text("mirrors", "SETTING_MIRRORS", tr(MIRROR_KEYS.get(int(GameSettings.value("graphics/mirrors")), "MIRRORS_ALL")))
	_set_pause_text("resolution", "SETTING_RESOLUTION", "%d%%" % roundi(float(GameSettings.value("graphics/resolution_scale")) * 100.0))
	_set_pause_text("shadows", "SETTING_SHADOWS", on_off.call(GameSettings.value("graphics/shadows")))
	_set_pause_text("glow", "SETTING_GLOW", on_off.call(GameSettings.value("graphics/glow")))
	_set_pause_text("auto_quality", "SETTING_AUTO_QUALITY", on_off.call(GameSettings.value(QualityGovernor.SETTING)))
	_set_pause_text("time", "SETTING_TIME", tr("TIME_" + session.time_of_day().to_upper()))
	_set_pause_text("weather", "SETTING_WEATHER", tr("WEATHER_" + session.weather().to_upper()))
	_set_pause_text("vehicle", "SETTING_VEHICLE", ContentDB.localized(session.car.spec.get("name", "")))
	var surfaces: Dictionary = ContentDB.get_doc("physics").get("surfaces", {})
	var surface: Dictionary = surfaces.get(GameSettings.surface_id(session.yard.layout.get("surface", "")), {})
	_set_pause_text("surface", "SETTING_SURFACE", ContentDB.localized(surface.get("label", "")))
	_set_pause_text("language", "LANG_SWITCH", "")
	_set_pause_text("music", "SETTING_MUSIC", volume_text(GameSettings.value(AudioMix.MUSIC_SETTING)))
	_set_pause_text("effects", "SETTING_EFFECTS", volume_text(GameSettings.value(AudioMix.EFFECTS_SETTING)))


## مفتاح نص مستوى الرسوم: منخفضة، متوسطة، عالية، مخصصة.
static func quality_key(label: String) -> String:
	return "QUALITY_CUSTOM" if label == GameSettings.QUALITY_CUSTOM else "LEVEL_" + label.to_upper()


## مستوى صوت كما يراه اللاعب: نسبة مئوية، أو «مطفأ».
static func volume_text(amount: Variant) -> String:
	var level := float(amount)
	return TranslationServer.translate("STATE_OFF") if level <= 0.0 else "%d%%" % roundi(level * 100.0)


func _set_pause_text(id: String, key: String, value: String) -> void:
	_pause_buttons[id].caption = tr(key)
	_pause_buttons[id].sub_caption = value


func _refresh_checklist() -> void:
	var checklist := session.checklist
	for step: PreDriveChecklist.Step in _ticks:
		_ticks[step].done = checklist.is_done(step)
	if session.proctor != null:
		# في الاختبار العملي لا قائمة تذكّر بالخطوات ولا علامات: الفاحص يقيّم ما يتذكره اللاعب.
		_checklist_panel.visible = false
		_layout()
		return
	if checklist.is_finished:
		if _checklist_hide_in < 0.0 and _checklist_panel.visible:
			_checklist_hide_in = CHECK_RESULT_S
	else:
		_checklist_panel.visible = true
		_checklist_hide_in = -1.0
	_layout()


func _refresh_yard() -> void:
	var text := ""
	if session.yard.cones != null:
		text = tr("YARD_CONES") % session.yard.cones.knocked_count()
	if not session.parked_bay.is_empty():
		for bay: Dictionary in session.yard.bays():
			if bay.id == session.parked_bay:
				text += "\n" + tr("TOAST_PARKED") % ContentDB.localized(bay.name)
	if session.licence_goal:
		text += "\n" + tr("YARD_LICENCE_GOAL")
	_yard_label.text = text.strip_edges()
	_yard_label.visible = not _yard_label.text.is_empty() and not session.silent()
	_layout()


func _on_stuck_changed(stuck: bool) -> void:
	_recover.visible = stuck
	if stuck:
		show_toast(tr("HINT_STUCK"))
		GameSettings.vibrate(80)


func _on_restarted() -> void:
	car = session.car
	_was_stalled = false
	_checklist_hide_in = -1.0
	_checklist_panel.visible = true
	if _adjusting:
		_toggle_adjust()
	if _law != null:
		_law.rebind()
	_refresh_all()


# ---------------------------------------------------------------------------
# الأحداث
# ---------------------------------------------------------------------------

func _on_gear(target: int) -> void:
	var refusal := ""
	if car.drivetrain.is_manual:
		refusal = car.drivetrain.request_manual_gear(target, car.input.clutch, car.forward_speed)
	else:
		refusal = car.drivetrain.request_selector(target as Drivetrain.Selector, car.forward_speed)
	if not refusal.is_empty():
		show_toast(tr(refusal))


func _on_high_beam() -> void:
	if not car.controls.toggle_high_beam():
		show_toast(tr("HINT_HIGH_BEAM_NEEDS_LOW"))


func _on_horn(sounding: bool) -> void:
	car.controls.horn = sounding
	if sounding:
		GameSettings.vibrate(60)


func _on_look(side: int) -> void:
	session.rig.shoulder_look = side
	if side != 0:
		session.note_mirror_checked()


func _on_look_dragged(relative: Vector2) -> void:
	if not _adjusting:
		session.rig.drag_look(relative)


func _toggle_adjust() -> void:
	_adjusting = not _adjusting
	_adjust_panel.visible = _adjusting
	_switches.visible = false
	for mirror: MirrorSystem.Mirror in _mirror_views:
		_mirror_views[mirror].adjusting = _adjusting
	if _adjusting:
		_camera_before_adjust = session.rig.mode
		session.rig.set_mode(CameraRig.Mode.COCKPIT, false)
	else:
		session.rig.set_mode(_camera_before_adjust, false)
		session.note_adjusted()
	_layout()


func _next_vehicle() -> void:
	if (session.mission != null and not session.mission.done) or session.proctor != null:
		# المهمة (والاختبار) تُقاد بسيارة المدرسة الأوتوماتيك، وتبديل السيارة يبني الجلسة من جديد فتضيع.
		show_toast(tr("MISSION_CAR_FIXED"))
		return
	# السيارات التي يملكها اللاعب فقط: الشراء من الكراج في القائمة الرئيسية.
	var owned := Economy.open().owned()
	var ids: Array = []
	for record: Dictionary in ContentDB.get_records("vehicles"):
		if owned.has(record.id):
			ids.append(record.id)
	if ids.size() < 2:
		show_toast(tr("PAUSE_ONE_CAR"))
		return
	var next: String = ids[(ids.find(session.car.spec.get("id", "")) + 1) % ids.size()]
	GameSettings.set_value("game/vehicle", next)


func _next_surface() -> void:
	var ids: Array = ContentDB.get_doc("physics").get("surfaces", {}).keys()
	var current := GameSettings.surface_id(session.yard.layout.get("surface", ""))
	GameSettings.set_value("game/surface", ids[(ids.find(current) + 1) % ids.size()])


func _restart_from_pause() -> void:
	_close_pause()
	session.request_restart()


func _exit_from_pause() -> void:
	_close_pause()
	session.request_exit()


## اللاعب أغلق ملخص نهاية القيادة.
func _on_summary_closed(action: String) -> void:
	get_tree().paused = false
	if action == LawSession.REASON_RESTART:
		session.restart()
	else:
		session.exit_to_menu()


func _open_pause() -> void:
	_refresh_pause_texts()
	_pause_menu.visible = true
	get_tree().paused = true


func _close_pause() -> void:
	_pause_menu.visible = false
	get_tree().paused = _card.visible or _law_blocks()


func _open_card(id: String) -> void:
	var record := ContentDB.find_record("dashboard_lights", id)
	if record.is_empty():
		return
	for field: String in _card_labels:
		_card_labels[field].text = ContentDB.localized(record.get(field, ""))
	_card.visible = true
	session.light_card_seen = true
	get_tree().paused = true


func _close_card() -> void:
	_card.visible = false
	get_tree().paused = false
