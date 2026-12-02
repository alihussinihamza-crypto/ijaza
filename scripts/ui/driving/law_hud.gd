class_name LawHud
extends Control
## واجهة المحاسبة داخل القيادة: أمر التوقف، حوار رجل المرور، بطاقة الغرامة، الهاتف،
## وميض الكاميرا، إجراءات الحادث، وملخص نهاية القيادة.
## النصوص كلها من البيانات: ui.csv و rules.json و violations.json و vo_script.csv.

## اختار اللاعب ما بعد الملخص: LawSession.REASON_EXIT أو REASON_RESTART.
signal summary_closed(action: String)

## أقصى ما يُعرض من ملاحظات المدرّب في ملخص القيادة.
const SUMMARY_NOTES_SHOWN := 4
## ارتفاع جسم الملخص القابل للتمرير (على لوحة 720).
const SUMMARY_BODY_HEIGHT := 470.0
const WIDTH := 700.0
const FLASH_S := 0.4
## فوق هذه السرعة تُخفى لوحة الحادث الكاملة حتى لا تحجب العدادات.
const ACCIDENT_PANEL_MAX_KMH := 3.0
const PORTRAIT_HEIGHT := 560.0
const OFFICER_BUTTONS := {
	PoliceStop.LINE_GREETING: "DIALOG_REPLY_GREETING",
	PoliceStop.LINE_WINDOW: "DIALOG_LOWER_WINDOW",
	PoliceStop.LINE_DOCUMENTS: "DIALOG_HAND_DOCUMENTS",
	PoliceStop.LINE_EXPLAIN: "DIALOG_LISTEN",
	PoliceStop.LINE_FAREWELL: "DIALOG_THANKS",
	PoliceStop.LINE_IMPOUND: "DIALOG_UNDERSTOOD",
}
const SOURCE_KEYS := {
	DriverRecord.SOURCE_OFFICER: "FINE_SOURCE_OFFICER",
	DriverRecord.SOURCE_CAMERA: "FINE_SOURCE_CAMERA",
	DriverRecord.SOURCE_ACCIDENT: "FINE_SOURCE_ACCIDENT",
}
const PAPER := Color("f7f2e4")
const PAPER_EDGE := Color("cfc5aa")
const INK := Color("1b2230")
const INK_MUTED := Color("5a6373")
const RECEIPT_NAVY := Color("11295a")
const RECEIPT_RED := Color("a3211b")


## خط القطع المتقطع في ذيل الوصل.
class Perforation:
	extends Control

	func _init() -> void:
		custom_minimum_size = Vector2(0, 12)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var x := 0.0
		while x < size.x:
			draw_line(Vector2(x, 6), Vector2(minf(x + 9.0, size.x), 6), Color("9d9480"), 2.0)
			x += 16.0


## شريط مرمَّز للزينة: خطوطه تُشتق من رقم الوصل، ولا يحمل بيانات.
class Barcode:
	extends Control
	var seed_value := 1:
		set(value):
			seed_value = value
			queue_redraw()

	func _init() -> void:
		custom_minimum_size = Vector2(150, 54)
		layout_direction = Control.LAYOUT_DIRECTION_LTR
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var random := RandomNumberGenerator.new()
		random.seed = seed_value * 7919 + 17
		var x := 0.0
		while x < size.x - 4.0:
			var width := float(random.randi_range(1, 4))
			draw_rect(Rect2(x, 4, width, size.y - 8), Color("1b2230"))
			x += width + float(random.randi_range(1, 3))


## ختم اللعبة: دائرتان وكلمة «إجازة». ليس ختماً رسمياً ولا يشبه واحداً.
class Stamp:
	extends Control
	const INK := Color(0.64, 0.13, 0.11, 0.82)

	func _init() -> void:
		custom_minimum_size = Vector2(96, 96)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		rotation = -0.16

	func _ready() -> void:
		for child in get_children():
			(child as Control).set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			if child is Label:
				(child as Label).vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	func _draw() -> void:
		var centre := size * 0.5
		draw_arc(centre, 44.0, 0.0, TAU, 40, INK, 3.0, true)
		draw_arc(centre, 37.0, 0.0, TAU, 40, INK, 1.5, true)
		for i in 5:
			var angle := -PI * 0.5 + TAU * i / 5.0
			draw_circle(centre + Vector2(cos(angle), sin(angle)) * 40.5, 1.8, INK)


const ACCIDENT_KEYS := {
	"stopped": "ACCIDENT_STEP_STOP", "hazards": "ACCIDENT_STEP_HAZARDS",
	"triangle": "ACCIDENT_STEP_TRIANGLE", "help": "ACCIDENT_STEP_HELP",
}

var hud: DrivingHud
var law: LawSession

var _banner: PanelContainer
var _banner_left: Label
var _megaphone: Label
var _dialog: PanelContainer
var _dialog_text: Label
var _dialog_button: HudButton
var _portrait: TextureRect
var _portrait_view: SubViewport
var _portrait_player: AnimationPlayer
var _phone: PanelContainer
var _phone_text: Label
var _phone_buttons: Control
var _accident: PanelContainer
var _accident_banner: PanelContainer
var _accident_title: Label
var _accident_left: Label
var _accident_ticks: Dictionary = {}
var _accident_buttons: Dictionary = {}
var _flash: ColorRect
var _flash_left := 0.0
var _card: Control
var _card_fields: Dictionary = {}
var _card_details: Control
var _card_lesson: Control
var _card_learn: HudButton
var _card_next: HudButton
var _card_queue: Array = []
var _card_index := 0
var _card_done := Callable()
var _barcode: Barcode
var _summary: Control
var _summary_fields: Dictionary = {}
var _summary_restart: HudButton
var _pending_summary: Dictionary = {}
var _blink := 0.0


func setup(driving_hud: DrivingHud, law_session: LawSession) -> void:
	hud = driving_hud
	law = law_session
	name = "LawHud"
	# الطبقة تملأ الشاشة: الإزاحات تُصفَّر مع المراسي، وإلا بقي حجمها صفراً وانزاحت لوحاتها.
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layout_direction = Control.LAYOUT_DIRECTION_LTR
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_banner()
	_build_dialog()
	_build_phone()
	_build_accident()
	_flash = ColorRect.new()
	_flash.color = Color(1, 1, 1, 0)
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_flash)
	_build_card()
	_build_summary()
	law.camera_flashed.connect(func() -> void: _flash_left = FLASH_S)
	law.phone_changed.connect(_refresh_phone)
	law.accident_changed.connect(_refresh_accident)
	law.drive_ended.connect(_on_drive_ended)
	rebind()


## بعد «أعد من البداية» يُنشأ إيقاف جديد، فتُربط إشاراته من جديد.
func rebind() -> void:
	law.stop.card_requested.connect(_on_card_requested)
	_card.visible = false
	_summary.visible = false
	_refresh_phone()
	_refresh_accident()
	_refresh_stop()


## لوحة من لوحات المحاسبة ظاهرة الآن.
func on_screen() -> bool:
	return _banner.visible or _dialog.visible or _accident.visible or _accident_banner.visible or is_blocking()


func is_blocking() -> bool:
	return _card.visible or _summary.visible


func _process(delta: float) -> void:
	if _flash_left > 0.0:
		_flash_left = maxf(_flash_left - delta, 0.0)
		_flash.color.a = 0.85 * _flash_left / FLASH_S
	_blink += delta
	_refresh_stop()
	if not law.accident.is_empty():
		_refresh_accident()


# ---------------------------------------------------------------------------
# أمر التوقف والحوار
# ---------------------------------------------------------------------------

func _build_banner() -> void:
	_banner = _panel(Color(0.45, 0.07, 0.07, 0.9), 620.0)
	var box := _column(_banner, -8)
	box.add_child(_centered(hud.text_label("STOP_BANNER_TITLE", 22, UiTheme.LANE_WHITE, true)))
	_megaphone = _value_label(20, UiTheme.TAXI_YELLOW)
	_megaphone.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_megaphone)
	box.add_child(_centered(hud.text_label("STOP_BANNER_HINT", 16, UiTheme.LANE_WHITE)))
	_banner_left = _value_label(16, UiTheme.LANE_WHITE)
	_banner_left.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_banner_left)


## صورة حيّة لرجل المرور: نسخة منه في عالم صغير خاص، كاميرا على صدره ورأسه، وهو يتكلم.
## تُرسم فقط والحوار ظاهر.
func _live_portrait() -> ViewportTexture:
	_portrait_view = SubViewport.new()
	_portrait_view.size = Vector2i(360, 480)
	_portrait_view.own_world_3d = true
	_portrait_view.transparent_bg = true
	_portrait_view.msaa_3d = Viewport.MSAA_2X
	_portrait_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_portrait_view)
	var person := PeopleModels.instance(PeopleModels.staff("officer"))
	_portrait_view.add_child(person)
	for node in person.find_children("*", "MeshInstance3D", true, false):
		(node as MeshInstance3D).visibility_range_end = 0.0
		(node as MeshInstance3D).lod_bias = 4.0
	_portrait_player = person.find_child("Player", true, false) as AnimationPlayer
	_portrait_player.play("talk")
	var eye := Camera3D.new()
	eye.fov = 26.0
	_portrait_view.add_child(eye)
	eye.look_at_from_position(Vector3(0.12, 1.5, 2.25), Vector3(0, 1.42, 0), Vector3.UP)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-32, 28, 0)
	sun.light_energy = 1.15
	_portrait_view.add_child(sun)
	var air := Environment.new()
	air.background_mode = Environment.BG_CLEAR_COLOR
	air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.ambient_light_color = Color("c9d2e0")
	air.ambient_light_energy = 0.75
	var world := WorldEnvironment.new()
	world.environment = air
	_portrait_view.add_child(world)
	return _portrait_view.get_texture()


func _build_dialog() -> void:
	_dialog = _panel(Color(0.09, 0.1, 0.12, 0.94))
	_dialog.mouse_filter = Control.MOUSE_FILTER_STOP
	var officer_look := PatrolView.look()
	if officer_look == "avatar" or (officer_look == "photo" and ResourceLoader.exists(PatrolView.photo_dir + "photo.png")):
		# رجل المرور كبيراً بجانب كلامه: صورة حيّة له وهو يتكلم، أو الصورة المرجعية كما هي. تُضاف قبل اللوحة لتقف خلف حافتها.
		_portrait = TextureRect.new()
		_portrait.texture = _live_portrait() if officer_look == "avatar" else load(PatrolView.photo_dir + "photo.png")
		_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
		_portrait.size = Vector2(PORTRAIT_HEIGHT * _portrait.texture.get_width() / _portrait.texture.get_height(), PORTRAIT_HEIGHT)
		_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_portrait.visible = false
		add_child(_portrait)
		move_child(_portrait, _dialog.get_index())
	var box := _column(_dialog, 4)
	box.add_child(hud.text_label("SPEAKER_OFFICER", 18, UiTheme.TAXI_YELLOW, true))
	_dialog_text = _value_label(24, UiTheme.LANE_WHITE)
	box.add_child(_dialog_text)
	_dialog_button = HudButton.new("", Vector2(320, 62))
	_dialog_button.accent = Color("5fc27e")
	_dialog_button.lit = true
	_dialog_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_dialog_button.pressed.connect(_on_dialog_button)
	box.add_child(_dialog_button)


func _refresh_stop() -> void:
	var stop := law.stop
	# قائمة الإيقاف فوق كل شيء: لوحات المحاسبة تختفي تحتها ولا تُلمس.
	var busy := is_blocking() or law.ended or hud.pause_open()
	# أثناء حادث، لافتة الحادث تكفي: لا لافتتان فوق بعضهما.
	_banner.visible = stop.state == PoliceStop.State.ORDERED and not busy and law.accident.is_empty()
	if _banner.visible:
		_banner.modulate.a = 1.0 if fmod(_blink, 0.9) < 0.6 else 0.72
		_megaphone.text = ContentDB.vo_line("officer_order_stop")
		_banner_left.text = tr("STOP_BANNER_LEFT") % [ceili(stop.time_left()), roundi(stop.distance_left())]
		_place(_banner)
	var talking := stop.state in [PoliceStop.State.TALKING, PoliceStop.State.CLOSING]
	_dialog.visible = (talking or stop.state == PoliceStop.State.OFFICER_WALKING) and not busy
	if _portrait != null:
		_portrait.visible = talking and not busy
		if _portrait_view != null:
			_portrait_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if _portrait.visible else SubViewport.UPDATE_DISABLED
			var motion := "wave" if stop.line == PoliceStop.LINE_GREETING else ("point" if stop.state == PoliceStop.State.CLOSING else "talk")
			if _portrait.visible and _portrait_player.current_animation != motion and _portrait_player.has_animation(motion):
				_portrait_player.play(motion, 0.3)
	if not _dialog.visible:
		return
	if talking:
		_dialog_text.text = ContentDB.vo_line(stop.line)
		_dialog_button.caption = tr(OFFICER_BUTTONS.get(stop.line, "DIALOG_LISTEN"))
	else:
		_dialog_text.text = tr("STOP_OFFICER_COMING")
	_dialog_button.visible = talking
	_place_low(_dialog)
	if _portrait != null:
		# يقف يسار اللوحة فوق منطقة المقود (السيارة واقفة)، ولا يحجب فرامل اليد ولا السيارة.
		var area := hud.safe_area()
		_portrait.position = Vector2(maxf(_dialog.position.x - _portrait.size.x + 46.0, area.position.x + 4.0),
			area.end.y - _portrait.size.y)


func _on_dialog_button() -> void:
	var controls := law.car.controls
	if law.stop.line == PoliceStop.LINE_WINDOW and not controls.window_open:
		controls.toggle(&"window_open")
	law.stop.advance(controls.window_open)


# ---------------------------------------------------------------------------
# الهاتف
# ---------------------------------------------------------------------------

func _build_phone() -> void:
	_phone = _panel(Color(0.07, 0.09, 0.13, 0.95), 300.0)
	_phone.mouse_filter = Control.MOUSE_FILTER_STOP
	var box := _column(_phone, 6)
	_phone_text = hud.text_label("PHONE_RINGING", 22, UiTheme.LANE_WHITE, true)
	_phone_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_phone_text)
	var row := HBoxContainer.new()
	row.layout_direction = Control.LAYOUT_DIRECTION_LTR
	row.add_theme_constant_override("separation", 10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	var decline := HudButton.new("PHONE_IGNORE", Vector2(130, 60))
	decline.accent = Color("e0483d")
	decline.lit = true
	decline.pressed.connect(law.decline_phone)
	var answer := HudButton.new("PHONE_ANSWER", Vector2(130, 60))
	answer.accent = Color("5fc27e")
	answer.lit = true
	answer.pressed.connect(law.answer_phone)
	row.add_child(decline)
	row.add_child(answer)
	_phone_buttons = row


func _refresh_phone() -> void:
	_phone.visible = law.phone != LawSession.Phone.IDLE and not law.ended and not hud.pause_open()
	_phone_text.text = "PHONE_RINGING" if law.phone == LawSession.Phone.RINGING else "PHONE_IN_CALL"
	_phone_buttons.visible = law.phone == LawSession.Phone.RINGING
	_phone.reset_size()
	# يسار الوسط: بعيداً عن قائمة الفحص وفرامل اليد والناقل.
	var area := hud.safe_area()
	_phone.position = Vector2(area.position.x + DrivingHud.EDGE + 140.0, area.position.y + 190.0)


# ---------------------------------------------------------------------------
# الحادث
# ---------------------------------------------------------------------------

func _build_accident() -> void:
	# والسيارة تسير: لافتة صغيرة أعلى الوسط، والعدادات تبقى ظاهرة. اللوحة الكاملة تأتي بعد الوقوف.
	_accident_banner = _panel(Color(0.45, 0.07, 0.07, 0.9), 560.0)
	var strip := _column(_accident_banner, -8)
	strip.add_child(_centered(hud.text_label("ACCIDENT_BANNER", 22, UiTheme.LANE_WHITE, true)))
	_accident_left = _value_label(16, UiTheme.LANE_WHITE)
	_accident_left.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	strip.add_child(_accident_left)
	_accident = _panel(Color(0.09, 0.1, 0.12, 0.96), 690.0)
	_accident.mouse_filter = Control.MOUSE_FILTER_STOP
	var box := _column(_accident, -2)
	_accident_title = hud.text_label("ACCIDENT_TITLE", 22, UiTheme.WARNING_RED, true)
	box.add_child(_accident_title)
	var steps := GridContainer.new()
	steps.columns = 2
	steps.add_theme_constant_override("h_separation", 18)
	steps.add_theme_constant_override("v_separation", -8)
	box.add_child(steps)
	for step_id: String in LawSession.ACCIDENT_STEPS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var tick := DrivingHud.TickBox.new()
		tick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(tick)
		row.add_child(hud.text_label(ACCIDENT_KEYS[step_id], 18, UiTheme.LANE_WHITE))
		steps.add_child(row)
		_accident_ticks[step_id] = tick
	# اللوحة تغطي لوحة العدادات وأزرار الإشارة، فزر أضواء التحذير يتكرر هنا.
	var buttons := HBoxContainer.new()
	buttons.layout_direction = Control.LAYOUT_DIRECTION_APPLICATION_LOCALE
	buttons.add_theme_constant_override("separation", 10)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(buttons)
	for step_id: String in ["hazards", "triangle", "help"]:
		var button := HudButton.new("ACCIDENT_DO_" + step_id.to_upper(), Vector2(206, 60))
		button.accent = Color("f2b705")
		button.pressed.connect(_on_accident_button.bind(step_id))
		buttons.add_child(button)
		_accident_buttons[step_id] = button


func _refresh_accident() -> void:
	var active := not law.accident.is_empty() and not law.ended
	var moving := active and law.car.speed_kmh() > ACCIDENT_PANEL_MAX_KMH
	# رجل المرور أولاً: لوحة الحادث تنتظر حتى ينتهي حواره، فلا تغطي زرّه.
	var shown := not hud.pause_open() and not _dialog.visible
	_accident.visible = active and not moving and shown
	_accident_banner.visible = moving and shown
	if moving:
		_accident_left.text = tr("ACCIDENT_BANNER_LEFT") % ceili(law.accident_distance_left())
		_place(_accident_banner)
	if not _accident.visible:
		return
	_accident_title.text = "ACCIDENT_TITLE_PEDESTRIAN" if law.struck_pedestrian() else "ACCIDENT_TITLE"
	for step_id: String in _accident_ticks:
		_accident_ticks[step_id].done = law.accident[step_id]
	for step_id: String in _accident_buttons:
		_accident_buttons[step_id].lit = not law.accident[step_id]
		_accident_buttons[step_id].disabled = law.accident[step_id] and step_id != "hazards"
	_place_low(_accident)


func _on_accident_button(step_id: String) -> void:
	if step_id == "hazards":
		law.car.controls.toggle_hazards()
	elif not law.accident_action(step_id):
		hud.show_toast(tr("ACCIDENT_STOP_FIRST"))


# ---------------------------------------------------------------------------
# بطاقة الغرامة
# ---------------------------------------------------------------------------

func _build_card() -> void:
	_card = hud.overlay(self)
	var column := VBoxContainer.new()
	column.layout_direction = Control.LAYOUT_DIRECTION_APPLICATION_LOCALE
	column.add_theme_constant_override("separation", 10)
	column.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	column.grow_horizontal = Control.GROW_DIRECTION_BOTH
	column.grow_vertical = Control.GROW_DIRECTION_BOTH
	_card.add_child(column)

	# الوصل ورقة فاتحة بحبر داكن، ككل وصل مطبوع. شعاره وختمه من تصميم اللعبة، وعليه أنه نسخة تعليمية.
	var paper := PanelContainer.new()
	paper.custom_minimum_size = Vector2(860, 0)
	var sheet := StyleBoxFlat.new()
	sheet.bg_color = PAPER
	sheet.border_color = PAPER_EDGE
	sheet.set_border_width_all(2)
	sheet.set_corner_radius_all(6)
	sheet.shadow_color = Color(0, 0, 0, 0.45)
	sheet.shadow_size = 14
	paper.add_theme_stylebox_override("panel", sheet)
	column.add_child(paper)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	paper.add_child(box)

	var band := PanelContainer.new()
	var band_style := StyleBoxFlat.new()
	band_style.bg_color = RECEIPT_NAVY
	band_style.corner_radius_top_left = 4
	band_style.corner_radius_top_right = 4
	band_style.content_margin_left = 18
	band_style.content_margin_right = 18
	band_style.content_margin_top = 4
	band_style.content_margin_bottom = 6
	band.add_theme_stylebox_override("panel", band_style)
	box.add_child(band)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	band.add_child(header)
	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", -12)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(titles)
	titles.add_child(hud.text_label("RECEIPT_TITLE", 28, UiTheme.LANE_WHITE, true))
	titles.add_child(hud.text_label("RECEIPT_SUBTITLE", 15, Color("c9d4e6")))
	var number := VBoxContainer.new()
	number.add_theme_constant_override("separation", -10)
	number.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(number)
	number.add_child(_aligned(hud.text_label("RECEIPT_NUMBER", 14, Color("c9d4e6")), HORIZONTAL_ALIGNMENT_CENTER))
	_card_fields["serial"] = _number_label(22, UiTheme.TAXI_YELLOW)
	_card_fields["serial"].horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	number.add_child(_card_fields["serial"])

	var body := MarginContainer.new()
	for side: String in ["left", "right"]:
		body.add_theme_constant_override("margin_" + side, 18)
	body.add_theme_constant_override("margin_top", 6)
	body.add_theme_constant_override("margin_bottom", 8)
	box.add_child(body)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 2)
	body.add_child(content)

	# سطر البيانات: التاريخ، الوقت، المكان، الجهة.
	var meta := HBoxContainer.new()
	meta.add_theme_constant_override("separation", 10)
	content.add_child(meta)
	_card_fields["date"] = _meta_cell(meta, "RECEIPT_DATE", true)
	_card_fields["time"] = _meta_cell(meta, "RECEIPT_TIME", true)
	_card_fields["place"] = _meta_cell(meta, "RECEIPT_PLACE", false)
	_card_fields["source"] = _meta_cell(meta, "RECEIPT_ISSUED_BY", false)
	_card_fields["count"] = _meta_cell(meta, "RECEIPT_SHEET", true)
	content.add_child(_rule_line())

	content.add_child(hud.text_label("RECEIPT_VIOLATION", 15, INK_MUTED, true))
	_card_fields["title"] = _value_label(23, RECEIPT_RED, true)
	content.add_child(_card_fields["title"])
	content.add_child(_rule_line())

	_card_details = _column(content, 0)
	var split := HBoxContainer.new()
	split.add_theme_constant_override("separation", 16)
	_card_details.add_child(split)
	var facts := _column(split, -2)
	facts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card_fields["law"] = _field_row(facts, "FINE_LAW", false, INK)
	_card_fields["article"] = _field_row(facts, "FINE_ARTICLE", true, INK)
	_card_fields["seen"] = _field_row(facts, "FINE_DETECTED", false, INK)
	_card_fields["payment"] = _field_row(facts, "FINE_PAYMENT", false, INK)
	# خانة المبلغ: أبرز ما في الوصل.
	var amount_box := PanelContainer.new()
	var amount_style := StyleBoxFlat.new()
	amount_style.bg_color = Color("fff4c2")
	amount_style.border_color = RECEIPT_NAVY
	amount_style.set_border_width_all(2)
	amount_style.set_corner_radius_all(6)
	amount_style.set_content_margin_all(8)
	amount_box.add_theme_stylebox_override("panel", amount_style)
	amount_box.custom_minimum_size = Vector2(230, 0)
	amount_box.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	split.add_child(amount_box)
	var amount := VBoxContainer.new()
	amount.add_theme_constant_override("separation", -14)
	amount_box.add_child(amount)
	amount.add_child(_aligned(hud.text_label("RECEIPT_AMOUNT", 16, INK_MUTED, true), HORIZONTAL_ALIGNMENT_CENTER))
	_card_fields["amount"] = _number_label(40, RECEIPT_NAVY)
	_card_fields["amount"].horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	amount.add_child(_card_fields["amount"])
	amount.add_child(_aligned(hud.text_label("RECEIPT_CURRENCY", 16, INK, true), HORIZONTAL_ALIGNMENT_CENTER))

	_card_lesson = _column(content, 0)
	_card_lesson.visible = false
	_card_fields["why"] = _field_row(_card_lesson, "FINE_WHY", false, INK)
	_card_fields["correct"] = _field_row(_card_lesson, "FINE_CORRECT", false, INK)
	_card_fields["unit"] = _value_label(16, INK_MUTED)
	_card_lesson.add_child(_card_fields["unit"])

	# ذيل الوصل: خط القطع، تنبيه عدم التأكيد، ختم اللعبة، وشريط مرمَّز للزينة.
	content.add_child(Perforation.new())
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 14)
	content.add_child(footer)
	_card_fields["unverified"] = hud.text_label("FINE_UNVERIFIED", 15, RECEIPT_RED, true)
	_card_fields["unverified"].autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_card_fields["unverified"].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card_fields["unverified"].add_theme_constant_override("line_spacing", -8)
	footer.add_child(_card_fields["unverified"])
	_barcode = Barcode.new()
	footer.add_child(_barcode)
	var stamp := Stamp.new()
	stamp.add_child(_aligned(hud.text_label("RECEIPT_STAMP", 14, Stamp.INK, true), HORIZONTAL_ALIGNMENT_CENTER))
	footer.add_child(stamp)

	var buttons := HBoxContainer.new()
	buttons.layout_direction = Control.LAYOUT_DIRECTION_APPLICATION_LOCALE
	buttons.add_theme_constant_override("separation", 12)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(buttons)
	_card_learn = HudButton.new("", Vector2(330, 62))
	_card_learn.accent = Color("f2b705")
	_card_learn.lit = true
	_card_learn.pressed.connect(_toggle_lesson)
	buttons.add_child(_card_learn)
	_card_next = HudButton.new("", Vector2(220, 62))
	_card_next.accent = Color("5fc27e")
	_card_next.lit = true
	_card_next.pressed.connect(_next_card)
	buttons.add_child(_card_next)


## خانة في سطر بيانات الوصل: عنوان صغير فوق قيمته.
func _meta_cell(parent: Control, key: String, numeric: bool) -> Label:
	var cell := VBoxContainer.new()
	cell.add_theme_constant_override("separation", -10)
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(cell)
	cell.add_child(hud.text_label(key, 14, INK_MUTED, true))
	var value := _number_label(19, INK) if numeric else _value_label(18, INK, true)
	if numeric:
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if Localization.is_rtl() else HORIZONTAL_ALIGNMENT_LEFT
	cell.add_child(value)
	return value


func _rule_line() -> ColorRect:
	var line := ColorRect.new()
	line.color = PAPER_EDGE
	line.custom_minimum_size = Vector2(0, 2)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line


func _aligned(label: Label, alignment: HorizontalAlignment) -> Label:
	label.horizontal_alignment = alignment
	return label


func _on_card_requested() -> void:
	show_cards(law.cards, law.close_cards)


## يعرض بطاقات الغرامة واحدة بعد أخرى، ثم ينادي done.
func show_cards(queue: Array, done: Callable) -> void:
	_card_queue = queue.duplicate()
	_card_index = 0
	_card_done = done
	if _card_queue.is_empty():
		done.call()
		return
	_card.visible = true
	get_tree().paused = true
	_fill_card()


func _fill_card() -> void:
	var card: Dictionary = _card_queue[_card_index]
	var violation: Dictionary = card.violation
	var entry: Dictionary = card.entry
	var rule: Dictionary = card.rule
	_card_fields["source"].text = tr(SOURCE_KEYS.get(entry.source, ""))
	_card_fields["count"].text = "%d / %d" % [_card_index + 1, _card_queue.size()]
	_card_fields["serial"].text = "%s-%05d" % [str(entry.get("date", "")).left(4), int(entry.get("serial", 0))]
	_card_fields["date"].text = str(entry.get("date", ""))
	_card_fields["time"].text = str(entry.get("time", ""))
	_card_fields["place"].text = ContentDB.localized(law.map.layout.get("name", ""))
	_barcode.seed_value = int(entry.get("serial", 0))
	_card_fields["title"].text = ContentDB.localized(violation.get("title", ""))
	_card_fields["law"].text = str(violation.get("law", ""))
	_card_fields["article"].text = str(violation.get("article", ""))
	var fine := int(entry.fine_iqd)
	_card_fields["amount"].text = format_iqd(fine) if fine > 0 else tr("FINE_NO_AMOUNT")
	_card_fields["payment"].text = payment_rule_text()
	_card_fields["payment"].get_parent().visible = fine > 0
	_card_fields["seen"].text = ContentDB.localized(rule.get("definition", ""))
	var payment := ContentDB.find_record("law", "fine_payment_rule")
	_card_fields["unverified"].visible = not ContentDB.is_verified(violation) or not ContentDB.is_verified(payment)
	_card_fields["why"].text = ContentDB.localized(rule.get("why", ""))
	_card_fields["correct"].text = ContentDB.localized(rule.get("correct", ""))
	_card_fields["unit"].text = tr("FINE_UNIT") % int(rule.get("unit", 0))
	_show_lesson(false)
	_card_next.caption = tr("FINE_NEXT" if _card_index < _card_queue.size() - 1 else "FINE_CONTINUE")


func _toggle_lesson() -> void:
	_show_lesson(not _card_lesson.visible)


func _show_lesson(shown: bool) -> void:
	_card_lesson.visible = shown
	_card_details.visible = not shown
	_card_learn.caption = tr("FINE_BACK" if shown else "FINE_LEARN")


func _next_card() -> void:
	_card_index += 1
	if _card_index < _card_queue.size():
		_fill_card()
		return
	_card.visible = false
	# إن كانت قائمة الإيقاف مفتوحة فاللعبة تبقى واقفة.
	get_tree().paused = hud.pause_open()
	_card_done.call()


## نص قاعدة الدفع من أرقام law.json. لا رقم يُكتب في الكود.
static func payment_rule_text() -> String:
	var payment := ContentDB.find_record("law", "fine_payment_rule")
	if payment.is_empty():
		return ""
	return TranslationServer.translate("FINE_PAYMENT_RULE") % [
		int(payment.get("early_payment_discount_percent", 0)),
		int(payment.get("early_payment_window_hours", 0)),
		int(payment.get("doubles_once_after_days", 0)),
	]


## مبلغ بالدينار بفواصل الآلاف.
static func format_iqd(amount: int) -> String:
	var digits := str(absi(amount))
	var grouped := ""
	while digits.length() > 3:
		grouped = "," + digits.right(3) + grouped
		digits = digits.left(digits.length() - 3)
	return ("-" if amount < 0 else "") + digits + grouped


# ---------------------------------------------------------------------------
# ملخص نهاية القيادة
# ---------------------------------------------------------------------------

func _build_summary() -> void:
	_summary = hud.overlay(self)
	var panel := _center_panel(_summary, 820.0)
	var box := _column(panel, 0)
	_summary_fields["title"] = hud.text_label("", 30, UiTheme.TAXI_YELLOW, true)
	box.add_child(_summary_fields["title"])
	# العنوان والزرّان ثابتان، وما بينهما يُمرَّر: ملخص طويل (سبب، ملاحظات، سحب إجازة) كان يدفع
	# الزرّين خارج الشاشة واللعبة متوقفة عنده.
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, SUMMARY_BODY_HEIGHT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.process_mode = Node.PROCESS_MODE_ALWAYS
	box.add_child(scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)
	_summary_fields["reason"] = _value_label(19, UiTheme.LANE_WHITE)
	body.add_child(_summary_fields["reason"])
	for id: String in ["time", "distance", "officer", "camera", "accidents", "points", "money", "balance"]:
		_summary_fields[id] = _field_row(body, "SUMMARY_" + id.to_upper(), true)
	_summary_fields["notes"] = _field_row(body, "SUMMARY_NOTES", false)
	_summary_fields["suspended"] = hud.text_label("SUMMARY_SUSPENDED", 19, UiTheme.WARNING_RED, true)
	_summary_fields["suspended"].autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(_summary_fields["suspended"])
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(buttons)
	var menu := HudButton.new("PAUSE_EXIT", Vector2(260, 64))
	menu.pressed.connect(func() -> void: summary_closed.emit(LawSession.REASON_EXIT))
	buttons.add_child(menu)
	_summary_restart = HudButton.new("SUMMARY_DRIVE_AGAIN", Vector2(260, 64))
	_summary_restart.accent = Color("5fc27e")
	_summary_restart.lit = true
	_summary_restart.pressed.connect(func() -> void: summary_closed.emit(LawSession.REASON_RESTART))
	buttons.add_child(_summary_restart)


func _on_drive_ended(summary: Dictionary) -> void:
	_refresh_phone()
	_refresh_accident()
	var reason := str(summary.reason)
	var nothing_happened: bool = float(summary.seconds) < 5.0 and summary.officer.is_empty() and summary.camera.is_empty()
	if nothing_happened and reason in [LawSession.REASON_EXIT, LawSession.REASON_RESTART]:
		summary_closed.emit(reason)
		return
	_pending_summary = summary
	get_tree().paused = true
	# إشعارات الكاميرات تصل الآن، بعد انتهاء القيادة.
	show_cards(summary.camera, _show_summary)


func _show_summary() -> void:
	var summary := _pending_summary
	var reason := str(summary.reason)
	_summary_fields["title"].text = "SUMMARY_TITLE_" + (reason.to_upper() if reason != LawSession.REASON_RESTART else "EXIT")
	var lesson := {LawSession.REASON_FLED: "fleeing_police", LawSession.REASON_LEFT_ACCIDENT: "leaving_accident_scene"}
	var reason_text := ""
	if lesson.has(reason):
		var rule := law.rule(lesson[reason])
		reason_text = ContentDB.localized(rule.get("why", "")) + "\n" + ContentDB.localized(rule.get("correct", ""))
	elif reason == LawSession.REASON_IMPOUND:
		reason_text = tr("SUMMARY_IMPOUND_TEXT")
	_summary_fields["reason"].text = reason_text
	_summary_fields["reason"].visible = not reason_text.is_empty()
	var seconds := int(summary.seconds)
	_summary_fields["time"].text = "%d:%02d" % [seconds / 60, seconds % 60]
	_summary_fields["distance"].text = "%.1f" % (float(summary.distance_m) / 1000.0)
	_summary_fields["officer"].text = _fines_text(summary.officer)
	_summary_fields["camera"].text = _fines_text(summary.camera)
	_summary_fields["accidents"].text = str(int(summary.accidents))
	_summary_fields["points"].text = str(int(summary.clean_points))
	var money: Dictionary = summary.get("money", {})
	_summary_fields["money"].text = "+%s  |  -%s" % [format_iqd(int(money.get("clean_iqd", 0))), format_iqd(int(money.get("fuel_iqd", 0)))]
	_summary_fields["balance"].text = format_iqd(int(summary.balance_iqd))
	# الأكثر تكراراً أولاً، وأربع على الأكثر: قائمة طويلة تدفع زرَّي الخروج والإعادة خارج الشاشة،
	# واللعبة متوقفة عندها. ما زاد يُعدّ بالرقم.
	var note_ids: Array = summary.notes.keys()
	note_ids.sort_custom(func(a: String, b: String) -> bool: return int(summary.notes[a]) > int(summary.notes[b]))
	var lines: PackedStringArray = []
	for note_id: String in note_ids.slice(0, SUMMARY_NOTES_SHOWN):
		lines.append("%s (%d)" % [law.note_text(note_id), int(summary.notes[note_id])])
	if note_ids.size() > SUMMARY_NOTES_SHOWN:
		lines.append("+%d" % (note_ids.size() - SUMMARY_NOTES_SHOWN))
	_summary_fields["notes"].text = "\n".join(lines)
	_summary_fields["notes"].get_parent().visible = not lines.is_empty()
	_summary_fields["suspended"].visible = bool(summary.suspended)
	_summary_restart.visible = not bool(summary.suspended)
	_summary.visible = true
	get_tree().paused = true


## «عدد المخالفات × المجموع» بأرقام فقط، ليُعرض في عنصر يسار-يمين.
func _fines_text(cards: Array) -> String:
	var total := 0
	for card: Dictionary in cards:
		total += int(card.entry.fine_iqd)
	return "%d  |  %s" % [cards.size(), format_iqd(total)]


# ---------------------------------------------------------------------------
# أدوات البناء
# ---------------------------------------------------------------------------

func _panel(color: Color, width: float = WIDTH) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.layout_direction = Control.LAYOUT_DIRECTION_APPLICATION_LOCALE
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := hud.panel_style(1.0)
	style.bg_color = color
	panel.add_theme_stylebox_override("panel", style)
	panel.custom_minimum_size = Vector2(width, 0)
	panel.visible = false
	add_child(panel)
	return panel


func _center_panel(parent: Control, width: float) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.layout_direction = Control.LAYOUT_DIRECTION_APPLICATION_LOCALE
	panel.add_theme_stylebox_override("panel", hud.panel_style(0.98))
	panel.custom_minimum_size = Vector2(width, 0)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	parent.add_child(panel)
	return panel


func _column(parent: Control, separation: int) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", separation)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(box)
	return box


func _centered(label: Label) -> Label:
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


## نص من البيانات (لا مفتاح ترجمة): يلتفّ ولا يُترجم تلقائياً.
func _value_label(font_size: int, color: Color, bold: bool = false) -> Label:
	var label := hud.text_label("", font_size, color, bold)
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_constant_override("line_spacing", -6)
	return label


## رقم أو قيمة لاتينية: عنصر مستقل باتجاه يسار-يمين حتى لا يختلّ ترتيبه داخل العربية.
func _number_label(font_size: int, color: Color) -> Label:
	var label := hud.text_label("", font_size, color, true)
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.layout_direction = Control.LAYOUT_DIRECTION_LTR
	label.text_direction = Control.TEXT_DIRECTION_LTR
	return label


## صف «عنوان: قيمة». يعيد عنصر القيمة.
func _field_row(parent: Control, key: String, numeric: bool, ink: Color = UiTheme.LANE_WHITE) -> Label:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(row)
	var on_paper := ink != UiTheme.LANE_WHITE
	var caption := hud.text_label(key, 17 if on_paper else 18, INK_MUTED if on_paper else UiTheme.TEXT_MUTED, true)
	caption.custom_minimum_size = Vector2(150 if on_paper else 190, 0)
	caption.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(caption)
	var value := _number_label(20 if on_paper else 22, ink) if numeric else _value_label(19 if on_paper else 20, ink)
	if numeric and on_paper:
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if Localization.is_rtl() else HORIZONTAL_ALIGNMENT_LEFT
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(value)
	return value


## يضع اللوحة أسفل الوسط فوق لوحة العدادات: السيارة واقفة، والمشهد (رجل المرور والسيارة) يبقى ظاهراً.
func _place_low(panel: Control) -> void:
	panel.reset_size()
	var area := hud.safe_area()
	panel.position = Vector2(area.get_center().x - panel.size.x * 0.5, area.end.y - 12.0 - panel.size.y)


## يضع اللوحة وسط الشاشة تحت المرايا والتنبيهات.
func _place(panel: Control) -> void:
	panel.reset_size()
	var area := hud.safe_area()
	panel.position = Vector2(area.get_center().x - panel.size.x * 0.5, area.position.y + 244.0)
