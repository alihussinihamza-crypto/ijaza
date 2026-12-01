class_name WhatIfPages
extends RefCounted
## «ماذا تفعل لو؟» في القائمة: موقف خطر، عدّ تنازلي، ثلاثة تصرفات، ثم سطر يشرح الصحيح.
## الوقت يمرّ ما دامت صفحة الموقف معروضة ولم يُجَب (الشاشة تنادي process كل إطار).

const GOOD := Color("5fc27e")

var screen: LicenceScreen
var session: WhatIfSession
## صفحة الموقف معروضة الآن: يمرّ وقتها. أي صفحة أخرى تُطفئه (LicenceScreen._render).
var live := false

var _clock: Label
var _bar: ProgressBar
var _buttons: Array[Button] = []
var _feedback: VBoxContainer


func _init(owner_screen: LicenceScreen) -> void:
	screen = owner_screen


func page_intro() -> void:
	var config := ContentDB.get_doc("what_if")
	screen.set_title(screen.tr("WHATIF_TITLE"))
	screen.add(screen.text(screen.tr("WHATIF_INTRO"), 28, UiTheme.LANE_WHITE))
	screen.add(screen.text(screen.tr("WHATIF_NOTE"), UiTheme.SIZE_SMALL, UiTheme.TAXI_YELLOW))
	var figures := screen.row(40)
	screen.add(figures)
	figures.add_child(_figure("WHATIF_ROUND", str(int(config.get("round", 0)))))
	figures.add_child(_figure("WHATIF_SECONDS", str(int(config.get("seconds", 0)))))
	var start := screen.button("WHATIF_START", Vector2(340, AcademyScreen.TOUCH), UiTheme.PALM_GREEN)
	start.name = "WhatIfStart"
	start.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	start.pressed.connect(begin)
	screen.add(start)


func begin(seed_value: int = 0) -> void:
	session = WhatIfSession.start(seed_value)
	screen.replace(page_situation)


func page_situation() -> void:
	var situation := session.current()
	live = true
	screen.set_title(screen.tr("WHATIF_OF") % [session.index + 1, session.total()])
	var head := screen.row(18)
	screen.add(head)
	head.add_child(screen.wide(screen.plain(ContentDB.localized(situation.get("title", "")), UiTheme.SIZE_HEADING, UiTheme.TAXI_YELLOW, true)))
	_clock = screen.number("", 40, UiTheme.LANE_WHITE)
	_clock.custom_minimum_size = Vector2(70, 0)
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_child(_clock)
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.max_value = session.seconds
	_bar.custom_minimum_size = Vector2(0, 10)
	# الشريط ينقص من جهة واحدة مهما كانت اللغة.
	_bar.layout_direction = Control.LAYOUT_DIRECTION_LTR
	var fill := StyleBoxFlat.new()
	fill.bg_color = UiTheme.TAXI_YELLOW
	fill.set_corner_radius_all(5)
	_bar.add_theme_stylebox_override("fill", fill)
	var back := StyleBoxFlat.new()
	back.bg_color = UiTheme.ASPHALT
	back.set_corner_radius_all(5)
	_bar.add_theme_stylebox_override("background", back)
	screen.add(_bar)
	screen.add(screen.text(ContentDB.localized(situation.get("situation", "")), 30, UiTheme.LANE_WHITE))
	_buttons.clear()
	for choice: int in session.order():
		var option := screen.entry(ContentDB.localized(situation.options[choice]), "", UiTheme.ASPHALT_LIGHT)
		option.name = "WhatIfOption%d" % choice
		option.pressed.connect(choose.bind(choice))
		_buttons.append(option)
		screen.add(option)
	_feedback = VBoxContainer.new()
	_feedback.add_theme_constant_override("separation", 8)
	screen.add(_feedback)
	_show_clock()
	if session.answered():
		# الصفحة أُعيد رسمها بعد الإجابة (تبديل اللغة مثلاً): تُعرض النتيجة لا العدّ.
		_reveal()


## كل إطار: الوقت يمرّ، ومن انتهى وقته يُعرض له الصحيح.
func process(delta: float) -> void:
	if not live or session == null or session.finished() or session.answered():
		return
	var out := session.tick(delta)
	_show_clock()
	if out:
		_reveal()


func choose(choice: int) -> void:
	if session.answered():
		return
	session.answer(choice)
	_reveal()


func _show_clock() -> void:
	if is_instance_valid(_clock):
		_clock.text = str(ceili(session.left))
		_clock.add_theme_color_override("font_color", UiTheme.WARNING_RED if session.left <= 3.0 else UiTheme.LANE_WHITE)
	if is_instance_valid(_bar):
		_bar.value = session.left


## يلوّن الخيارات (الصحيح أخضر، والمختار خطأً أحمر) ويعرض الشرح وزر التالي.
func _reveal() -> void:
	var situation := session.current()
	var given: Dictionary = session.answers[session.index]
	var order := session.order()
	for slot in _buttons.size():
		var option := _buttons[slot]
		option.disabled = true
		if int(order[slot]) == int(situation.get("answer", 0)):
			option.add_theme_stylebox_override("disabled", _style(UiTheme.PALM_GREEN))
		elif int(order[slot]) == int(given.choice):
			option.add_theme_stylebox_override("disabled", _style(UiTheme.WARNING_RED.darkened(0.3)))
		option.add_theme_color_override("font_disabled_color", UiTheme.LANE_WHITE)
	var verdict := "QUIZ_RIGHT" if given.right else ("WHATIF_TIME_UP" if int(given.choice) == WhatIfSession.TIMED_OUT else "QUIZ_WRONG")
	_feedback.add_child(screen.label(verdict, UiTheme.SIZE_VALUE, GOOD if given.right else UiTheme.WARNING_RED, true))
	_feedback.add_child(screen.text(ContentDB.localized(situation.get("explanation", "")), UiTheme.SIZE_BODY, UiTheme.LANE_WHITE))
	var paid := 0
	if given.right:
		paid = screen.reward("what_if", str(situation.get("id", "")))
	if paid > 0:
		_feedback.add_child(screen.reward_line(paid))
		screen.refresh_wallet()
	var onward := screen.button("ACADEMY_NEXT", Vector2(260, AcademyScreen.TOUCH), UiTheme.PALM_GREEN)
	onward.name = "WhatIfNext"
	onward.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	onward.pressed.connect(advance)
	_feedback.add_child(onward)
	screen.reveal(onward)


func advance() -> void:
	session.next()
	screen.replace(page_result if session.finished() else page_situation)


func page_result() -> void:
	screen.set_title(screen.tr("WHATIF_TITLE"))
	var score := screen.label(screen.tr("QUIZ_RESULT") % [session.score(), session.total()], 44, UiTheme.LANE_WHITE, true)
	score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	screen.add(score)
	var all_right := session.score() == session.total()
	var words := screen.text(screen.tr("WHATIF_ALL_RIGHT" if all_right else "WHATIF_REVIEW"), 28, GOOD if all_right else UiTheme.LANE_WHITE)
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	screen.add(words)
	var again := screen.button("WHATIF_AGAIN", Vector2(320, AcademyScreen.TOUCH), UiTheme.PALM_GREEN)
	again.name = "WhatIfAgain"
	again.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	again.pressed.connect(begin)
	screen.add(again)
	# ما أخطأ فيه: الموقف والتصرف الصحيح، ليقرأه بلا عدّ تنازلي.
	for slot in session.answers.size():
		if session.answers[slot].right:
			continue
		var situation: Dictionary = session.situations[slot]
		var box := screen.card()
		screen.add(box.get_parent())
		box.add_child(screen.text(ContentDB.localized(situation.get("title", "")), UiTheme.SIZE_BODY, UiTheme.TAXI_YELLOW))
		box.add_child(screen.text(ContentDB.localized(situation.options[int(situation.get("answer", 0))]), UiTheme.SIZE_BODY, GOOD))
		box.add_child(screen.text(ContentDB.localized(situation.get("explanation", "")), UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED))


func _style(tint: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = tint
	style.set_corner_radius_all(12)
	style.set_content_margin_all(14)
	return style


func _figure(key: String, value: String) -> Control:
	var line := screen.row(12)
	line.add_child(screen.label(key, UiTheme.SIZE_BODY, UiTheme.TEXT_MUTED))
	line.add_child(screen.number(value, UiTheme.SIZE_VALUE))
	return line
