extends Control
## شاشة البداية للمرحلة 0.
## تثبت سلامة الحروف العربية والاتجاه من اليمين إلى اليسار،
## وتعرض بيانات المطوّر والتنبيهات الثلاثة كما وردت في الملخص.

const NOTICE_KEYS: PackedStringArray = [
	"NOTICE_TRAINING", "NOTICE_UNOFFICIAL", "NOTICE_LAW_CHANGES",
]

const DRIVING_SCENE := "res://scenes/world/driving_session.tscn"
## الخرائط المتاحة: [معرّف الخريطة، مفتاح نص الزر].
## المدينة أولاً: الخريطة الرئيسية، وزرّها يفتح اختيار مكان البداية (القراران 301 و 303).
const MAPS := [["city", "MENU_START_CITY"], ["training_yard", "MENU_START_YARD"], ["residential", "MENU_START_RESIDENTIAL"],
	["downtown", "MENU_START_DOWNTOWN"], ["highway", "MENU_START_HIGHWAY"]]
const CITY_MAP := "city"

var _margin: MarginContainer
var _version_label: Label
var _record_screen: DriverRecordScreen
var _suspended_dialog: ColorRect
var _about_dialog: ColorRect
var _credits_dialog: ColorRect
var _credits_list: VBoxContainer
var _exit_dialog: ColorRect
## اختيار مكان البداية في المدينة: زر لكل مكان من layout.places.
var _places_dialog: ColorRect
var _sound_dialog: ColorRect
## أزرار مستوى الصوت في نافذة «الصوت»: مفتاح الإعداد -> الزر.
var _sound_buttons: Dictionary = {}
var _quality_button: Button
var _academy: LicenceScreen
var _balance: Label
var _garage_button: Button
var _backdrop: MenuBackdrop
var _loading: Control
var _backdrop_requested := false
## بلا شاشة (الاختبارات) لا مشهد خلف القائمة ولا انتظار.
var _live := DisplayServer.get_name() != "headless"
## سطر «نسخة تجريبية» في أسفل القائمة يظهر في نسخ debug وحدها، لا في نسخة المتجر (القرار 257). يُضبط قبل _ready.
var debug_build := OS.is_debug_build()


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	# طلب مهمة أو مرحلة اختبار لم يقرأه مشهد القيادة (أُغلق التطبيق أثناء التحميل) لا يبقى
	# ليخطف القيادة الحرة التالية: الطلب يُكتب من جديد عند كل زر.
	SaveSystem.set_setting(DrivingSession.MISSION_SETTING, "")
	SaveSystem.set_setting(ExamProctor.SETTING, "")
	SaveSystem.set_setting(DrivingSession.PLACE_SETTING, "")
	_build()
	_apply_safe_area()
	get_viewport().size_changed.connect(_apply_safe_area)
	_refresh_dynamic_text()
	# العائد من مهمة يجد الأكاديمية فوق القائمة: لا يُبنى المشهد خلفها حتى تُغلق.
	if _live and not _academy.visible:
		_load_backdrop()


## هل شاشة التحميل ظاهرة الآن؟
func loading() -> bool:
	return _loading.visible


## بناء الحي خلف القائمة يأخذ ثواني على الهاتف، وكان اللاعب يرى فيها شاشة سوداء.
## شاشة التحميل تُرسم أولاً، ثم يُبنى المشهد، ثم تنكشف القائمة حين يكون المشهد مرسوماً.
func _load_backdrop() -> void:
	if _backdrop != null or _backdrop_requested:
		return
	_backdrop_requested = true
	_show_loading()
	await _cover_drawn()
	_backdrop = MenuBackdrop.new()
	add_child(_backdrop)
	move_child(_backdrop, 0)
	# الإطارات الأولى تترجم المظلّلات: تبقى تحت الغطاء.
	for i in 2:
		await RenderingServer.frame_post_draw
	_backdrop.set_live(not _academy.visible)
	var fade := create_tween()
	fade.tween_property(_loading, "modulate:a", 0.0, 0.25)
	fade.tween_callback(func() -> void: _loading.visible = false)


## ينتظر حتى يكون الغطاء مرسوماً على الشاشة فعلاً (إطاران)، قبل عمل يجمّدها.
func _cover_drawn() -> void:
	for i in 2:
		await RenderingServer.frame_post_draw


func _show_loading() -> void:
	_loading.modulate.a = 1.0
	_loading.visible = true
	move_child(_loading, -1)


## غطاء بلون شاشة الإقلاع وشعارها، فلا يرى اللاعب انتقالاً بينهما. يحجب اللمس حتى يُرفع.
func _build_loading() -> void:
	var cover := ColorRect.new()
	cover.color = UiTheme.BRAND_NAVY
	cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	cover.visible = false
	_loading = cover
	add_child(cover)
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 6)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover.add_child(column)
	var logo := TextureRect.new()
	logo.texture = load("res://assets/ui/icon.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.custom_minimum_size = Vector2(340, 340)
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(logo)
	var text := _label("LOADING", UiTheme.SIZE_BODY, UiTheme.LANE_WHITE)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(text)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_dynamic_text()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST and is_node_ready():
		go_back()


## زر الرجوع يغلق ما فُتح فوق القائمة. ومن القائمة نفسها يسأل قبل الخروج: ضغطة بالخطأ لا تغلق اللعبة.
func go_back() -> void:
	if _loading.visible:
		return
	if _exit_dialog.visible:
		_exit_dialog.visible = false
	elif _places_dialog.visible:
		_places_dialog.visible = false
	elif _credits_dialog.visible:
		_credits_dialog.visible = false
	elif _about_dialog.visible:
		_about_dialog.visible = false
	elif _sound_dialog.visible:
		_sound_dialog.visible = false
	elif _suspended_dialog.visible:
		_suspended_dialog.visible = false
	elif _academy.visible:
		_academy.go_back()
	elif _record_screen.visible:
		_record_screen.visible = false
	else:
		_exit_dialog.visible = true


func exit_dialog_open() -> bool:
	return _exit_dialog.visible


func _build() -> void:
	if _live:
		# خلف القائمة: الحي نفسه حيّاً، وكاميرا تدور فوقه (يُبنى بعد أن تظهر شاشة التحميل، انظر _load_backdrop).
		# بلا شاشة (الاختبارات) تبقى الخلفية لوناً.
		add_child(_build_veil())
	else:
		var background := ColorRect.new()
		background.color = UiTheme.ASPHALT_DARK
		background.set_anchors_preset(Control.PRESET_FULL_RECT)
		background.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(background)

	_margin = MarginContainer.new()
	_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	_margin.add_child(column)

	column.add_child(_build_header())

	# المشهد يملأ وسط الشاشة، وبطاقة التنبيهات في الأسفل. «حول اللعبة» نافذة تُفتح بزرّها فوق القائمة.
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(gap)
	column.add_child(_build_actions())
	column.add_child(_build_footer())

	_record_screen = DriverRecordScreen.new()
	add_child(_record_screen)
	_academy = LicenceScreen.new()
	add_child(_academy)
	_academy.mission_requested.connect(_on_mission_requested)
	_academy.drive_requested.connect(_on_drive_requested)
	# الرصيد وتنبيه الصيانة يتغيّران داخل الشاشات: يُحدَّثان حين تُغلق.
	_academy.visibility_changed.connect(_refresh_wallet)
	_record_screen.visibility_changed.connect(_refresh_wallet)
	# درس مقترح في سجل السائق: يُغلق السجل وتُفتح وحدته.
	_record_screen.unit_requested.connect(func(unit: Dictionary) -> void:
		_record_screen.visible = false
		_academy.open_unit(unit))
	_refresh_wallet()
	# الأكاديمية تغطي الشاشة كلها: المشهد خلفها يتوقف حتى تُغلق، ويُبنى عند إغلاقها إن لم يكن بُني.
	_academy.visibility_changed.connect(func() -> void:
		if _backdrop != null:
			_backdrop.set_live(not _academy.visible)
		elif _live and not _academy.visible and is_inside_tree() and _loading != null:
			_load_backdrop())
	# العائد من مهمة أكاديمية يجدها مفتوحة.
	if bool(SaveSystem.get_setting(DrivingSession.OPEN_ACADEMY_SETTING, false)):
		SaveSystem.set_setting(DrivingSession.OPEN_ACADEMY_SETTING, false)
		_academy.open()
	# العائد من اختبار أو تحدٍّ يجد صفحته مفتوحة.
	var page := str(SaveSystem.get_setting(LicenceScreen.OPEN_PAGE_SETTING, ""))
	if not page.is_empty():
		SaveSystem.set_setting(LicenceScreen.OPEN_PAGE_SETTING, "")
		_academy.open_named(page)
	_build_suspended_dialog()
	_build_about_dialog()
	_build_credits_dialog()
	_build_sound_dialog()
	_build_exit_dialog()
	_build_places_dialog()
	_build_loading()


## القائمة (القرار 373): العلامة والرصيد في رأس، والتنبيهات بطاقة صغيرة مقابلها. في الأسفل عمودان:
## «ابدأ» (مسار الإجازة بطاقة ذهبية كبيرة، وتحتها الأكاديمية والتحديات) و«قيادة حرة» (الخرائط)، ثم شريط أدوات.
## المشهد الحي يُرى في الوسط بينهما.
func _build_header() -> Control:
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 24)

	var brand := HBoxContainer.new()
	brand.add_theme_constant_override("separation", 18)
	brand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(brand)
	var logo := TextureRect.new()
	logo.texture = load("res://assets/ui/icon.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.custom_minimum_size = Vector2(96, 96)
	logo.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	brand.add_child(logo)
	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", -22)
	brand.add_child(titles)
	var title := _label("APP_TITLE", UiTheme.SIZE_TITLE, UiTheme.TAXI_YELLOW, true)
	titles.add_child(title)
	var subtitle := _label("APP_SUBTITLE", UiTheme.SIZE_SUBTITLE, UiTheme.LANE_WHITE)
	subtitle.add_theme_font_override("font", UiTheme.font_semibold)
	titles.add_child(subtitle)
	for heading: Label in [title, subtitle]:
		# ظل تحت العنوان: يُقرأ فوق أي مشهد.
		heading.add_theme_color_override("font_shadow_color", Color(0, 0.02, 0.1, 0.75))
		heading.add_theme_constant_override("shadow_offset_x", 0)
		heading.add_theme_constant_override("shadow_offset_y", 3)
		heading.add_theme_constant_override("shadow_outline_size", 6)
	# الرصيد تحت العنوان: يراه اللاعب أول ما تفتح القائمة.
	var purse := MarginContainer.new()
	purse.add_theme_constant_override("margin_top", 22)
	purse.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	purse.add_child(_build_wallet())
	titles.add_child(purse)
	header.add_child(_build_notices_card())
	return header


## العمودان في أسفل القائمة: «ابدأ» و«قيادة حرة».
func _build_actions() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)

	var start := VBoxContainer.new()
	start.name = "Start"
	start.add_theme_constant_override("separation", 12)
	start.size_flags_vertical = Control.SIZE_SHRINK_END
	row.add_child(start)
	# الزر الأول والأبرز: مسار الإجازة، وهو الطور الرئيسي. تحته الأكاديمية والتحديات.
	var path := _tile("MENU_PATH", "MENU_PATH_HINT", "path", Vector2(560, 116), true)
	path.name = "Path"
	path.pressed.connect(func() -> void: _academy.open_path())
	start.add_child(path)
	var study := HBoxContainer.new()
	study.name = "Study"
	study.add_theme_constant_override("separation", 12)
	start.add_child(study)
	var academy := _tile("MENU_ACADEMY", "MENU_ACADEMY_HINT", "academy", Vector2(274, 86))
	academy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	academy.pressed.connect(func() -> void: _academy.open())
	study.add_child(academy)
	var daily := _tile("MENU_CHALLENGES", "MENU_CHALLENGES_HINT", "challenge", Vector2(274, 86))
	daily.name = "Challenges"
	daily.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	daily.pressed.connect(func() -> void: _academy.open_challenges())
	study.add_child(daily)

	var room := Control.new()
	room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	room.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(room)

	var drive := PanelContainer.new()
	drive.name = "FreeDrive"
	var panel := _glass(UiTheme.surface_style(UiTheme.NAVY_900, UiTheme.RADIUS_CARD))
	panel.set_content_margin_all(16)
	drive.add_theme_stylebox_override("panel", panel)
	drive.size_flags_vertical = Control.SIZE_SHRINK_END
	row.add_child(drive)
	var maps := VBoxContainer.new()
	maps.add_theme_constant_override("separation", 10)
	drive.add_child(maps)
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 10)
	maps.add_child(heading)
	heading.add_child(_icon("wheel", 28, UiTheme.TAXI_YELLOW))
	heading.add_child(_label("MENU_FREE_DRIVE", UiTheme.SIZE_BODY, UiTheme.LANE_WHITE, true))
	# الخرائط في شبكة من عمودين، المدينة أولاً.
	var map_grid := GridContainer.new()
	map_grid.columns = 2
	map_grid.add_theme_constant_override("h_separation", 10)
	map_grid.add_theme_constant_override("v_separation", 10)
	maps.add_child(map_grid)
	for entry: Array in MAPS:
		var start_map := Button.new()
		start_map.text = entry[1]
		start_map.custom_minimum_size = Vector2(232, 62)
		start_map.add_theme_font_size_override("font_size", UiTheme.SIZE_BODY - 2)
		start_map.alignment = HORIZONTAL_ALIGNMENT_LEFT
		UiTheme.tint_button(start_map, UiTheme.PALM_GREEN if entry[0] != CITY_MAP else UiTheme.SIGN_BLUE)
		UiTheme.set_button_icon(start_map, "pin", 26)
		_compact(start_map)
		if entry[0] == CITY_MAP:
			start_map.name = "CityButton"
			start_map.pressed.connect(open_places)
		else:
			start_map.pressed.connect(_on_start_pressed.bind(entry[0]))
		map_grid.add_child(start_map)
	return row


## شريط الأدوات في الأسفل: سجل السائق، الكراج، حول اللعبة، اللغة، الإعدادات.
func _build_dock() -> Control:
	var dock := HBoxContainer.new()
	dock.name = "Dock"
	dock.add_theme_constant_override("separation", 10)
	var record := _dock_button("MENU_RECORD", "record")
	record.pressed.connect(func() -> void: _record_screen.open())
	dock.add_child(record)
	_garage_button = _dock_button("MENU_GARAGE", "garage")
	_garage_button.name = "Garage"
	_garage_button.pressed.connect(func() -> void: _academy.open_garage())
	dock.add_child(_garage_button)
	var about := _dock_button("ABOUT_HEADING", "info")
	about.pressed.connect(func() -> void: _about_dialog.visible = true)
	dock.add_child(about)
	var language := _dock_button("LANG_SWITCH", "globe")
	language.pressed.connect(_on_language_pressed)
	dock.add_child(language)
	var sound := _dock_button("MENU_SETTINGS", "settings")
	sound.name = "Sound"
	sound.pressed.connect(func() -> void:
		# حارس الأداء ربما خفّف شيئاً منذ آخر مرة: الزر يعرض الحال الآن.
		_refresh_sound_buttons()
		_sound_dialog.visible = true)
	dock.add_child(sound)
	return dock


func _dock_button(key: String, icon_name: String) -> Button:
	var button := Button.new()
	button.text = key
	button.custom_minimum_size = Vector2(0, 60)
	button.add_theme_font_size_override("font_size", UiTheme.SIZE_SMALL + 1)
	for state: String in ["normal", "hover", "pressed"]:
		button.add_theme_stylebox_override(state, _glass(UiTheme.button_style(UiTheme.NAVY_800, state)))
	UiTheme.set_button_icon(button, icon_name, 26)
	_compact(button)
	return button


## بطاقة كبيرة بأيقونة وعنوان وسطر شرح. primary: ذهبية بنص كحلي (الفعل الأول في القائمة).
func _tile(title_key: String, hint_key: String, icon_name: String, minimum: Vector2, primary: bool = false) -> Button:
	var tile := Button.new()
	tile.custom_minimum_size = minimum
	if primary:
		UiTheme.primary_button(tile)
	else:
		UiTheme.tint_button(tile, UiTheme.SIGN_BLUE)
	var ink := UiTheme.NAVY_950 if primary else UiTheme.LANE_WHITE
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 16)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pad := 26 if primary else 18
	row.offset_left = pad
	row.offset_right = -pad
	tile.add_child(row)
	var badge := PanelContainer.new()
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var round := StyleBoxFlat.new()
	round.bg_color = Color(UiTheme.NAVY_950, 0.14) if primary else Color(1, 1, 1, 0.08)
	round.set_corner_radius_all(40)
	round.set_content_margin_all(12 if primary else 9)
	badge.add_theme_stylebox_override("panel", round)
	badge.add_child(_icon(icon_name, 44 if primary else 30, ink))
	row.add_child(badge)
	var words := VBoxContainer.new()
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", -8)
	row.add_child(words)
	var heading := _label(title_key, UiTheme.SIZE_HEADING + 4 if primary else UiTheme.SIZE_BODY, ink, true)
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	words.add_child(heading)
	var hint := _label(hint_key, UiTheme.SIZE_SMALL if primary else UiTheme.SIZE_SMALL - 3,
		Color(ink, 0.78) if primary else UiTheme.TEXT_MUTED)
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	words.add_child(hint)
	return tile


func _icon(icon_name: String, side: int, tint: Color) -> TextureRect:
	var picture := TextureRect.new()
	picture.texture = UiTheme.icon(icon_name)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.custom_minimum_size = Vector2(side, side)
	picture.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	picture.modulate = tint
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return picture


## يقلّل الحشوة العمودية للزر (ارتفاعه يحدده custom_minimum_size لا حشوة السمة).
func _compact(button: Button) -> void:
	for state: String in ["normal", "hover", "pressed"]:
		var base := button.get_theme_stylebox(state) if button.has_theme_stylebox_override(state) else get_theme_stylebox(state, "Button")
		var style := base.duplicate() as StyleBoxFlat
		style.content_margin_top = 4
		style.content_margin_bottom = 4
		style.content_margin_left = 18
		style.content_margin_right = 18
		button.add_theme_stylebox_override(state, style)


## الرصيد بدنانير اللعبة: عنوان صغير ورقم في عنصر يسار-يمين.
func _build_wallet() -> Control:
	var chip := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(UiTheme.NAVY_950, 0.78)
	style.set_corner_radius_all(30)
	style.set_content_margin_all(2)
	style.content_margin_left = 20
	style.content_margin_right = 20
	style.set_border_width_all(1)
	style.border_color = Color(UiTheme.TAXI_YELLOW, 0.35)
	chip.add_theme_stylebox_override("panel", style)
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	chip.add_child(box)
	var caption := _label("MENU_BALANCE", UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED)
	box.add_child(caption)
	_balance = _label("", UiTheme.SIZE_VALUE, UiTheme.TAXI_YELLOW, true)
	_balance.name = "Balance"
	_balance.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_balance.text_direction = Control.TEXT_DIRECTION_LTR
	_balance.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_balance)
	return chip


func _refresh_wallet() -> void:
	if _balance == null or _garage_button == null:
		return
	var economy := Economy.open()
	_balance.text = LawHud.format_iqd(economy.balance())
	# صيانة فات موعدها على السيارة المختارة: زر الكراج يقول ذلك.
	var due := not economy.due_services(GaragePages.current_vehicle(economy)).is_empty()
	_garage_button.text = "MENU_GARAGE_DUE" if due else "MENU_GARAGE"
	_garage_button.add_theme_color_override("font_color", UiTheme.TAXI_YELLOW if due else UiTheme.LANE_WHITE)


## ستار داكن فوق المشهد: أغمق في الأعلى والأسفل حيث النص، وشفاف في الوسط.
func _build_veil() -> Control:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.34, 0.62, 1.0])
	gradient.colors = PackedColorArray([Color(0.04, 0.05, 0.08, 0.82), Color(0.04, 0.05, 0.08, 0.12),
		Color(0.04, 0.05, 0.08, 0.1), Color(0.04, 0.05, 0.08, 0.86)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_from = Vector2(0, 0)
	texture.fill_to = Vector2(0, 1)
	texture.width = 8
	texture.height = 256
	var veil := TextureRect.new()
	veil.texture = texture
	veil.stretch_mode = TextureRect.STRETCH_SCALE
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return veil


## بطاقة شبه شفافة: المشهد يُرى من خلفها.
func _glass(style: StyleBoxFlat) -> StyleBoxFlat:
	var glass := style.duplicate() as StyleBoxFlat
	glass.bg_color = Color(glass.bg_color, 0.84)
	return glass


func _start_style(color: Color, state: String = "normal") -> StyleBoxFlat:
	return UiTheme.button_style(color, state)


## خط مسار متقطع، كالعلامة الأرضية وسط الشارع.
func _build_lane_line() -> Control:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 28)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in 14:
		var dash := ColorRect.new()
		dash.color = UiTheme.LANE_WHITE
		dash.custom_minimum_size = Vector2(0, 6)
		dash.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		dash.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(dash)
	return line


## نافذة فوق القائمة: ستار داكن وبطاقة في الوسط. اللمس على الستار خارج البطاقة يغلقها.
## تعيد [الستار، صندوق المحتوى].
func _build_dialog(accent: Color, width: float) -> Array:
	var shade := ColorRect.new()
	shade.color = Color(0.0, 0.02, 0.08, 0.78)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.visible = false
	shade.gui_input.connect(func(event: InputEvent) -> void:
		# اللمس يصل كنقرة فأرة محاكاة: نوع واحد من الأحداث يكفي.
		var click := event as InputEventMouseButton
		if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
			shade.visible = false)
	add_child(shade)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.card_style(accent))
	panel.custom_minimum_size = Vector2(width, 0)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	shade.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)
	# تظهر النافذة بتلاشٍ قصير مع تكبير خفيف من وسطها.
	shade.visibility_changed.connect(func() -> void:
		if shade.visible and shade.is_inside_tree():
			UiTheme.fade_in(shade)
			panel.pivot_offset = panel.size * 0.5
			panel.scale = Vector2(0.96, 0.96)
			panel.create_tween().tween_property(panel, "scale", Vector2.ONE, UiTheme.FADE_S * 1.4) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))
	return [shade, box]


func _dialog_buttons(box: VBoxContainer) -> HBoxContainer:
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 16)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(buttons)
	return buttons


func _build_about_dialog() -> void:
	var parts := _build_dialog(UiTheme.SIGN_BLUE, 860)
	_about_dialog = parts[0]
	var box: VBoxContainer = parts[1]
	box.add_child(_label("ABOUT_HEADING", UiTheme.SIZE_HEADING, UiTheme.TAXI_YELLOW, true))

	var developer: Dictionary = ContentDB.get_doc("app_info").get("developer", {})
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 28)
	grid.add_theme_constant_override("v_separation", 0)
	box.add_child(grid)

	_add_row(grid, "DEV_LABEL_PRODUCED_BY", "DEV_NAME", false)
	_add_row(grid, "DEV_LABEL_TITLE", "DEV_TITLE", false)
	_add_row(grid, "DEV_LABEL_EMAIL", str(developer.get("email", "")), true)
	_add_row(grid, "DEV_LABEL_PHONE", str(developer.get("phone", "")), true)
	_add_row(grid, "DEV_LABEL_WEBSITE", str(developer.get("website", "")), true)

	var buttons := _dialog_buttons(box)
	var credits := Button.new()
	credits.name = "CreditsButton"
	credits.text = "CREDITS_OPEN"
	credits.custom_minimum_size = Vector2(300, 68)
	credits.pressed.connect(open_credits)
	buttons.add_child(credits)
	var close := Button.new()
	close.text = "CARD_CLOSE"
	close.custom_minimum_size = Vector2(240, 68)
	close.pressed.connect(func() -> void: _about_dialog.visible = false)
	buttons.add_child(close)


## «المصادر والرخص»: إسناد كل أصل من خارج المشروع بنصّه (data/credits.json يولّده tools/make_credits.py)،
## ونصوص الرخص كاملة، ورخص المحرك ومكتباته من المحرك نفسه. الإسناد يُبنى عند أول فتح، والنصوص الطويلة
## (نحو 77,000 حرف) أقسام مطوية لا يُبنى نصها إلا حين يُضغط عنوانها (القرار 255).
func _build_credits_dialog() -> void:
	var parts := _build_dialog(UiTheme.SIGN_BLUE, 1180)
	_credits_dialog = parts[0]
	_credits_dialog.name = "CreditsDialog"
	var box: VBoxContainer = parts[1]
	box.add_child(_label("CREDITS_HEADING", UiTheme.SIZE_HEADING, UiTheme.TAXI_YELLOW, true))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(1120, 470)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_credits_list = VBoxContainer.new()
	_credits_list.name = "CreditsList"
	_credits_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_credits_list.add_theme_constant_override("separation", 6)
	scroll.add_child(_credits_list)
	var close := Button.new()
	close.text = "CARD_CLOSE"
	close.custom_minimum_size = Vector2(240, 68)
	close.pressed.connect(func() -> void: _credits_dialog.visible = false)
	_dialog_buttons(box).add_child(close)
	# المشهد خلف القائمة يتوقف ما دامت النافذة مفتوحة (تُغلق بالزر أو بالرجوع أو بلمس الستار).
	_credits_dialog.visibility_changed.connect(func() -> void:
		if _backdrop != null:
			_backdrop.set_live(not _credits_dialog.visible and not _academy.visible))


func open_credits() -> void:
	if _credits_list.get_child_count() == 0:
		_fill_credits()
	_credits_dialog.visible = true


func _fill_credits() -> void:
	var locale := Localization.current()
	var texts: Array[Dictionary] = []
	for entry: Dictionary in ContentDB.get_doc("credits").get("entries", []):
		var title: Dictionary = entry.get("title", {})
		_credits_list.add_child(_label(str(title.get(locale, title.get("ar", ""))), UiTheme.SIZE_VALUE, UiTheme.TAXI_YELLOW, true))
		for line: String in ["%s — %s" % [entry.get("work", ""), entry.get("author", "")], str(entry.get("url", "")), str(entry.get("license", ""))]:
			_credits_list.add_child(_latin(line))
		var changes: Dictionary = entry.get("changes", {})
		var note := str(changes.get(locale, changes.get("ar", "")))
		if not note.is_empty():
			var label := _label(note, UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED)
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			_credits_list.add_child(label)
		if entry.has("license_text"):
			texts.append(entry)
	var hint := _label("CREDITS_SECTIONS_HINT", UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_credits_list.add_child(hint)
	# المحرك: رخصته ومكوّناته ورخصها كما يحملها المحرك نفسه.
	_add_credits_section(tr("CREDITS_ENGINE"), func() -> String:
		var components := PackedStringArray()
		for component: Dictionary in Engine.get_copyright_info():
			for part: Dictionary in component.get("parts", []):
				components.append("%s — %s — %s" % [component.get("name", ""), "; ".join(PackedStringArray(part.get("copyright", []))), part.get("license", "")])
		return "%s\n\n%s" % [Engine.get_license_text(), "\n".join(components)], false)
	_credits_list.add_child(_label("CREDITS_LICENCE_TEXTS", UiTheme.SIZE_VALUE, UiTheme.TAXI_YELLOW, true))
	for entry: Dictionary in texts:
		var text := str(entry.license_text)
		_add_credits_section("%s — %s" % [entry.get("work", ""), entry.get("license", "")], func() -> String: return text)
	var licences: Dictionary = Engine.get_license_info()
	for name: String in licences:
		var text := str(licences[name])
		_add_credits_section(name, func() -> String: return text)


## قسم مطوي: عنوانه زر، ونصه يُبنى عند أول ضغطة (Label واحد)، والضغطة التالية تطويه.
## latin: عنوان لاتيني يُقرأ من اليسار مثل نصه.
func _add_credits_section(title: String, text: Callable, latin: bool = true) -> void:
	var header := Button.new()
	if latin:
		header.layout_direction = Control.LAYOUT_DIRECTION_LTR
		header.text_direction = Control.TEXT_DIRECTION_LTR
	else:
		# العلامة قبل العنوان بلغة اللاعب (بلا هذا وقعت بعد العنوان العربي).
		header.text_direction = Control.TEXT_DIRECTION_RTL if Localization.is_rtl() else Control.TEXT_DIRECTION_LTR
	header.set_meta(&"credits_section", true)
	header.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	header.alignment = HORIZONTAL_ALIGNMENT_LEFT
	header.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	header.custom_minimum_size = Vector2(0, 56)
	header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.text = "+   " + title
	_credits_list.add_child(header)
	var holder := VBoxContainer.new()
	holder.visible = false
	_credits_list.add_child(holder)
	header.pressed.connect(func() -> void:
		if holder.get_child_count() == 0:
			holder.add_child(_latin(str(text.call())))
		holder.visible = not holder.visible
		header.text = ("-   " if holder.visible else "+   ") + title)


## يمحو نافذة المصادر لتُبنى من جديد بلغة اللاعب (العناوين والملاحظات بلغتين). تُبنى الآن إن كانت مفتوحة.
func _reset_credits() -> void:
	for child in _credits_list.get_children():
		_credits_list.remove_child(child)
		child.free()
	if _credits_dialog.visible:
		_fill_credits()


func _latin(text: String) -> Label:
	var label := _label(text, UiTheme.SIZE_SMALL, UiTheme.LANE_WHITE)
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.text_direction = Control.TEXT_DIRECTION_LTR
	# المحاذاة تتبع اتجاه العنصر لا اتجاه النص: نص الرخص يُقرأ من اليسار.
	label.layout_direction = Control.LAYOUT_DIRECTION_LTR
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.custom_minimum_size.x = 1080
	return label


## «الإعدادات»: جودة الرسوم (منخفضة، متوسطة، عالية)، ومستوى الموسيقى والمؤثرات، كل زر ينقل إلى المستوى التالي
## (الصوت: 100% ثم 50% ثم 25% ثم مطفأ). باقي خيارات الرسوم في قائمة الإيقاف أثناء القيادة.
func _build_sound_dialog() -> void:
	var parts := _build_dialog(UiTheme.SIGN_BLUE, 640)
	_sound_dialog = parts[0]
	_sound_dialog.name = "SoundDialog"
	var box: VBoxContainer = parts[1]
	box.add_child(_label("MENU_SETTINGS", UiTheme.SIZE_HEADING, UiTheme.TAXI_YELLOW, true))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 28)
	grid.add_theme_constant_override("v_separation", 12)
	box.add_child(grid)
	var quality_label := _label("SETTING_QUALITY", UiTheme.SIZE_BODY, UiTheme.LANE_WHITE)
	quality_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quality_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	grid.add_child(quality_label)
	_quality_button = Button.new()
	_quality_button.name = "Quality"
	_quality_button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_quality_button.custom_minimum_size = Vector2(200, 66)
	_quality_button.pressed.connect(func() -> void:
		GameSettings.cycle_quality()
		_refresh_sound_buttons())
	grid.add_child(_quality_button)
	for entry: Array in [[AudioMix.MUSIC_SETTING, "SETTING_MUSIC"], [AudioMix.EFFECTS_SETTING, "SETTING_EFFECTS"]]:
		var label := _label(entry[1], UiTheme.SIZE_BODY, UiTheme.LANE_WHITE)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		grid.add_child(label)
		var level := Button.new()
		level.name = str(entry[0]).get_file().capitalize()
		level.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		level.custom_minimum_size = Vector2(200, 66)
		level.pressed.connect(func() -> void:
			GameSettings.cycle(entry[0], AudioMix.VOLUME_LEVELS)
			_refresh_sound_buttons())
		grid.add_child(level)
		_sound_buttons[entry[0]] = level
	var close := Button.new()
	close.text = "CARD_CLOSE"
	close.custom_minimum_size = Vector2(240, 68)
	close.pressed.connect(func() -> void: _sound_dialog.visible = false)
	_dialog_buttons(box).add_child(close)
	_refresh_sound_buttons()


func _refresh_sound_buttons() -> void:
	_quality_button.text = tr(DrivingHud.quality_key(GameSettings.quality_label()))
	for key: String in _sound_buttons:
		(_sound_buttons[key] as Button).text = DrivingHud.volume_text(GameSettings.value(key))


func sound_dialog_open() -> bool:
	return _sound_dialog.visible


## «هل تريد الخروج من اللعبة؟»: البقاء هو الزر البارز، فالخروج لا يكون بلمسة عابرة.
func _build_exit_dialog() -> void:
	var parts := _build_dialog(UiTheme.TAXI_YELLOW, 700)
	_exit_dialog = parts[0]
	var box: VBoxContainer = parts[1]
	var question := _label("EXIT_QUESTION", UiTheme.SIZE_HEADING, UiTheme.LANE_WHITE, true)
	question.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	question.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(question)
	var buttons := _dialog_buttons(box)
	var stay := Button.new()
	stay.name = "Stay"
	stay.text = "EXIT_NO"
	stay.custom_minimum_size = Vector2(300, 72)
	UiTheme.primary_button(stay)
	stay.pressed.connect(func() -> void: _exit_dialog.visible = false)
	buttons.add_child(stay)
	var leave := Button.new()
	leave.name = "Leave"
	leave.text = "EXIT_YES"
	leave.custom_minimum_size = Vector2(220, 72)
	leave.pressed.connect(func() -> void: get_tree().quit())
	buttons.add_child(leave)


func _build_notices_card() -> Control:
	var card := PanelContainer.new()
	card.name = "Notices"
	card.custom_minimum_size = Vector2(520, 0)
	card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var style := _glass(UiTheme.surface_style(UiTheme.NAVY_900, 18))
	style.set_content_margin_all(14)
	style.content_margin_left = 18
	style.content_margin_right = 18
	card.add_theme_stylebox_override("panel", style)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	card.add_child(box)
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 8)
	box.add_child(heading)
	heading.add_child(_icon("info", 22, UiTheme.TAXI_YELLOW))
	heading.add_child(_label("NOTICES_HEADING", UiTheme.SIZE_SMALL, UiTheme.TAXI_YELLOW, true))

	for i in NOTICE_KEYS.size():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		box.add_child(row)

		var number := _label(str(i + 1), UiTheme.SIZE_SMALL - 6, UiTheme.ASPHALT_DARK, true)
		number.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		number.custom_minimum_size = Vector2(22, 22)
		number.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		var badge := StyleBoxFlat.new()
		badge.bg_color = UiTheme.TAXI_YELLOW
		badge.set_corner_radius_all(20)
		number.add_theme_stylebox_override("normal", badge)
		row.add_child(number)

		var text := _label(NOTICE_KEYS[i], UiTheme.SIZE_SMALL - 4, Color(UiTheme.LANE_WHITE, 0.86))
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text.add_theme_constant_override("line_spacing", -10)
		row.add_child(text)
	return card


func _build_footer() -> Control:
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 18)
	footer.add_child(_build_dock())
	var room := Control.new()
	room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	room.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer.add_child(room)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", -10)
	lines.size_flags_vertical = Control.SIZE_SHRINK_END
	footer.add_child(lines)
	var versions := HBoxContainer.new()
	versions.add_theme_constant_override("separation", 14)

	var phase := _label("BUILD_PHASE", UiTheme.SIZE_SMALL - 4, UiTheme.TEXT_MUTED)
	phase.name = "BuildPhase"
	phase.visible = debug_build
	lines.add_child(phase)
	lines.add_child(versions)
	_version_label = _label("", UiTheme.SIZE_SMALL - 4, UiTheme.TEXT_MUTED)
	_version_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	versions.add_child(_version_label)

	var engine := Engine.get_version_info()
	var engine_label := _label(
		"Godot %d.%d.%d" % [engine.major, engine.minor, engine.patch],
		UiTheme.SIZE_SMALL - 4, UiTheme.TEXT_MUTED)
	engine_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	engine_label.text_direction = Control.TEXT_DIRECTION_LTR
	versions.add_child(engine_label)
	return footer


## صف في بطاقة «حول اللعبة». القيم اللاتينية (بريد، هاتف، موقع) تُعرض من اليسار إلى اليمين
## حتى لا تنقلب علامة + أو النقاط داخل السياق العربي.
func _add_row(grid: GridContainer, label_key: String, value: String, latin_value: bool) -> void:
	grid.add_child(_label(label_key, UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED))
	var value_label := _label(value, UiTheme.SIZE_VALUE, UiTheme.LANE_WHITE)
	value_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# القيمة في سطر واحد إن وسعتها النافذة، وتلتف إن طالت.
	value_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	value_label.custom_minimum_size.x = 560
	value_label.add_theme_constant_override("line_spacing", -10)
	if latin_value:
		value_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		value_label.text_direction = Control.TEXT_DIRECTION_LTR
	grid.add_child(value_label)


func _label(text: String, font_size: int, color: Color, bold: bool = false) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	if bold:
		label.add_theme_font_override("font", UiTheme.font_bold)
	return label


func _refresh_dynamic_text() -> void:
	var version := str(ProjectSettings.get_setting("application/config/version", ""))
	_version_label.text = tr("BUILD_VERSION") % version
	if _sound_dialog != null:
		_refresh_sound_buttons()


## يبعد المحتوى عن الحواف المنحنية وثقب الكاميرا في الهواتف.
func _apply_safe_area() -> void:
	var margins := {"left": 0.0, "top": 0.0, "right": 0.0, "bottom": 0.0}
	if OS.has_feature("mobile"):
		var window := Vector2(DisplayServer.window_get_size())
		var safe := Rect2(DisplayServer.get_display_safe_area())
		if window.x > 0.0 and window.y > 0.0:
			var scale := get_viewport_rect().size / window
			margins.left = maxf(safe.position.x, 0.0) * scale.x
			margins.top = maxf(safe.position.y, 0.0) * scale.y
			margins.right = maxf(window.x - safe.end.x, 0.0) * scale.x
			margins.bottom = maxf(window.y - safe.end.y, 0.0) * scale.y
	for side: String in margins:
		_margin.add_theme_constant_override(
			"margin_" + side, int(margins[side]) + UiTheme.SCREEN_PADDING)


## مهمة عملية من الأكاديمية: تُسجَّل ليقرأها مشهد القيادة، ثم يبدأ على خريطتها.
func _on_mission_requested(mission: Dictionary) -> void:
	SaveSystem.set_setting(DrivingSession.MISSION_SETTING, str(mission.id))
	_on_start_pressed(str(mission.map))
	if _suspended_dialog.visible:
		# الإجازة مسحوبة: لا مهمة في الشارع الآن.
		SaveSystem.set_setting(DrivingSession.MISSION_SETTING, "")
		_academy.visible = false


## قيادة تطلبها صفحة (مرحلة اختبار، تحدٍّ): إعداداتها تُسجَّل ليقرأها مشهد القيادة، ثم تُفتح خريطتها.
func _on_drive_requested(map_id: String, settings: Dictionary) -> void:
	for key: String in settings:
		SaveSystem.set_setting(key, settings[key])
	_on_start_pressed(map_id)
	if _suspended_dialog.visible:
		# الإجازة مسحوبة: لا قيادة في الشارع الآن، والطلب يُلغى.
		for key: String in settings:
			SaveSystem.set_setting(key, "")
		_academy.visible = false


func _on_start_pressed(map_id: String) -> void:
	# الإجازة المسحوبة تمنع القيادة في الشارع حتى تُستعاد في ساحة التدريب.
	if ContentDB.get_doc(map_id).has("grid") \
			and DriverRecord.load_saved(ContentDB.get_doc("rules").get("enforcement", {})).suspended:
		_suspended_dialog.visible = true
		return
	GameSettings.set_value("game/map", map_id)
	# بناء الخريطة يجمّد الشاشة ثواني: شاشة التحميل تُرسم قبله، فلا يظن اللاعب أن الزر لم يستجب.
	_show_loading()
	if _live:
		await _cover_drawn()
	get_tree().change_scene_to_file(DRIVING_SCENE)


## نافذة «من أين تبدأ؟»: زر لكل مكان في المدينة، يبدأ القيادة عنده.
func _build_places_dialog() -> void:
	var parts := _build_dialog(UiTheme.PALM_GREEN, 1000)
	_places_dialog = parts[0]
	_places_dialog.name = "PlacesDialog"
	var box: VBoxContainer = parts[1]
	box.add_child(_label("PLACES_HEADING", UiTheme.SIZE_HEADING, UiTheme.TAXI_YELLOW, true))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	box.add_child(grid)
	for entry: Dictionary in ContentDB.get_doc(CITY_MAP).get("places", []):
		var button := Button.new()
		button.name = "Place_" + str(entry.get("id", ""))
		button.text = str(entry.get("key", ""))
		button.custom_minimum_size = Vector2(300, 62)
		button.add_theme_font_size_override("font_size", UiTheme.SIZE_BODY - 2)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		UiTheme.tint_button(button, UiTheme.PALM_GREEN)
		UiTheme.set_button_icon(button, "pin", 26)
		button.pressed.connect(start_at_place.bind(str(entry.get("id", ""))))
		grid.add_child(button)
	var close := Button.new()
	close.text = "CARD_CLOSE"
	close.custom_minimum_size = Vector2(240, 64)
	close.pressed.connect(func() -> void: _places_dialog.visible = false)
	_dialog_buttons(box).add_child(close)


func open_places() -> void:
	_places_dialog.visible = true


func places_open() -> bool:
	return _places_dialog.visible


## يبدأ القيادة الحرة في المدينة عند مكان: يُسجَّل ليقرأه مشهد القيادة مرة.
func start_at_place(place_id: String) -> void:
	_places_dialog.visible = false
	SaveSystem.set_setting(DrivingSession.PLACE_SETTING, place_id)
	_on_start_pressed(CITY_MAP)
	if _suspended_dialog.visible:
		SaveSystem.set_setting(DrivingSession.PLACE_SETTING, "")


## رسالة قصيرة تقول ما حدث وما المطلوب، وزر يأخذ اللاعب إلى حيث يستعيد إجازته.
func _build_suspended_dialog() -> void:
	var parts := _build_dialog(UiTheme.WARNING_RED, 820)
	_suspended_dialog = parts[0]
	var box: VBoxContainer = parts[1]
	box.add_child(_label("SUSPENDED_TITLE", UiTheme.SIZE_HEADING, UiTheme.WARNING_RED, true))
	var text := _label("SUMMARY_SUSPENDED", UiTheme.SIZE_BODY, UiTheme.LANE_WHITE)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_theme_constant_override("line_spacing", -8)
	box.add_child(text)
	var buttons := _dialog_buttons(box)
	var yard := Button.new()
	yard.text = "SUSPENDED_GO_YARD"
	yard.custom_minimum_size = Vector2(340, 72)
	yard.add_theme_stylebox_override("normal", _start_style(UiTheme.PALM_GREEN))
	yard.add_theme_stylebox_override("hover", _start_style(UiTheme.PALM_GREEN.lightened(0.12)))
	yard.add_theme_stylebox_override("pressed", _start_style(UiTheme.PALM_GREEN.darkened(0.2)))
	yard.pressed.connect(_on_start_pressed.bind("training_yard"))
	buttons.add_child(yard)
	var close := Button.new()
	close.text = "CARD_CLOSE"
	close.custom_minimum_size = Vector2(200, 72)
	close.pressed.connect(func() -> void: _suspended_dialog.visible = false)
	buttons.add_child(close)


func _on_language_pressed() -> void:
	Localization.apply_locale(Localization.next_locale())
	# نافذة المصادر بُنيت بلغة أول فتح: تُبنى من جديد بالجديدة (القرار 257).
	_reset_credits()
