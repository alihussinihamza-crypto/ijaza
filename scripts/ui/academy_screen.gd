class_name AcademyScreen
extends ColorRect
## الأكاديمية فوق القائمة الرئيسية: الوحدات، الدرس بطاقة بطاقة، الأسئلة، دليل السائق، والاختبار التجريبي.
## صفحة واحدة تُعرض في كل مرة، وزر الرجوع يعود إلى التي قبلها. المحتوى كله من data/، ولا نص في الكود.

signal mission_requested(mission: Dictionary)

const TOUCH := 78
const SIGN_SIZE := 150

var progress: AcademyProgress

var _title: Label
var _content: VBoxContainer
var _scroll: ScrollContainer
## شريط ثابت تحت الصفحة (أزرار السابق والتالي في الدروس): لا يبتعد مع التمرير. يُفرَّغ مع كل صفحة.
var _footer: HBoxContainer
var _stack: Array[Callable] = []
## موضع التمرير في كل صفحة من المكدّس: الرجوع يعيد اللاعب إلى حيث كان في الصفحة الطويلة.
var _scrolls: Array[int] = []
var _exam_left := -1.0
var _exam_clock: Label
var _exam_quiz: QuizSession


func _init() -> void:
	name = "AcademyScreen"
	color = UiTheme.ASPHALT_DARK
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_backdrop())
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 96)
	margin.add_theme_constant_override("margin_top", 54)
	margin.add_theme_constant_override("margin_bottom", 22)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	margin.add_child(column)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	column.add_child(header)
	_title = _label("", UiTheme.SIZE_HEADING, UiTheme.TAXI_YELLOW, true)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.clip_text = true
	header.add_child(_title)
	_exam_clock = _label("", UiTheme.SIZE_VALUE, UiTheme.LANE_WHITE, true)
	_exam_clock.text_direction = Control.TEXT_DIRECTION_LTR
	header.add_child(_exam_clock)
	var back := _button("ACADEMY_BACK", Vector2(170, 70))
	UiTheme.set_button_icon(back, "back", 30)
	back.pressed.connect(go_back)
	header.add_child(back)
	# خط رفيع تحت الرأس يفصله عن المحتوى.
	var rule := ColorRect.new()
	rule.color = UiTheme.HAIRLINE
	rule.custom_minimum_size = Vector2(0, 2)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(rule)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(_scroll)
	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 12)
	_scroll.add_child(_content)
	_footer = HBoxContainer.new()
	_footer.name = "Footer"
	_footer.add_theme_constant_override("separation", 14)
	_footer.visible = false
	column.add_child(_footer)


func open() -> void:
	progress = AcademyProgress.load_saved()
	_stack.clear()
	visible = true
	_push(_page_home)


## زر الرجوع (وزر الرجوع في أندرويد): الصفحة السابقة، ومن الأولى يُغلق.
func go_back() -> void:
	_exam_left = -1.0
	_exam_clock.text = ""
	_stack.pop_back()
	if _stack.is_empty():
		visible = false
	else:
		_render()
		if _scrolls.size() >= _stack.size():
			_restore_scroll(_scrolls[_stack.size() - 1])


func _push(page: Callable) -> void:
	if not _stack.is_empty():
		_scrolls.resize(_stack.size())
		_scrolls[_stack.size() - 1] = _scroll.scroll_vertical
	_stack.append(page)
	_render()


func _replace(page: Callable) -> void:
	_stack[_stack.size() - 1] = page
	_render()


func _render() -> void:
	for child in _content.get_children():
		_content.remove_child(child)
		child.queue_free()
	for child in _footer.get_children():
		_footer.remove_child(child)
		child.queue_free()
	_scroll.scroll_vertical = 0
	_stack.back().call()
	_footer.visible = _footer.get_child_count() > 0
	UiTheme.fade_in(_content)


func _process(delta: float) -> void:
	if _exam_left < 0.0 or not visible:
		return
	_exam_left = maxf(_exam_left - delta, 0.0)
	_exam_clock.text = "%d:%02d" % [int(_exam_left) / 60, int(_exam_left) % 60]
	if _exam_left <= 0.0:
		_exam_left = -1.0
		_replace(_page_result.bind(_exam_quiz, {}, true))


# --- الصفحات -----------------------------------------------------------------

func _page_home() -> void:
	_title.text = tr("ACADEMY_TITLE")
	var units: Array = ContentDB.get_records("lessons")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 12)
	_content.add_child(grid)
	# الوحدات تُعرض بأرقامها وتُفتح بترتيب مسار الإجازة.
	var order := LicencePath.ordered_units()
	for unit: Dictionary in units:
		var open_now := progress.unit_unlocked(unit, order)
		var status := ""
		if progress.unit_complete(unit):
			status = tr("ACADEMY_UNIT_DONE")
		elif not open_now:
			status = tr("ACADEMY_LOCKED")
		else:
			status = "%d / %d" % [progress.lessons_read(unit), (unit.lessons as Array).size()]
		var entry := _entry(tr("ACADEMY_UNIT") % int(unit.number) + "  " + ContentDB.localized(unit.title), status,
			UiTheme.PALM_GREEN if progress.unit_complete(unit) else UiTheme.SIGN_BLUE)
		entry.disabled = not open_now
		entry.pressed.connect(_push.bind(_page_unit.bind(unit)))
		grid.add_child(entry)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	_content.add_child(row)
	var guide := _entry(tr("ACADEMY_GUIDE"), "", UiTheme.ASPHALT_LIGHT)
	guide.pressed.connect(_push.bind(_page_guide))
	row.add_child(guide)
	var exam := _entry(tr("ACADEMY_EXAM"), "", UiTheme.ASPHALT_LIGHT)
	exam.pressed.connect(_push.bind(_page_exam_intro))
	row.add_child(exam)
	_extend_home()


## ما تضيفه الشاشة الوارثة إلى صفحة الأكاديمية الأولى (الاختبار العملي، «ماذا تفعل لو؟»...).
func _extend_home() -> void:
	pass


func _page_unit(unit: Dictionary) -> void:
	_title.text = tr("ACADEMY_UNIT") % int(unit.number) + "  " + ContentDB.localized(unit.title)
	_content.add_child(_text(ContentDB.localized(unit.summary), UiTheme.SIZE_BODY, UiTheme.TEXT_MUTED))
	_content.add_child(_label("ACADEMY_LESSONS", UiTheme.SIZE_VALUE, UiTheme.TAXI_YELLOW, true))
	for lesson: Dictionary in unit.lessons:
		var entry := _entry(ContentDB.localized(lesson.title),
			tr("ACADEMY_LESSON_READ") if progress.lesson_read(str(lesson.id)) else "", UiTheme.SIGN_BLUE)
		entry.pressed.connect(_push.bind(_page_lesson.bind(lesson, 0)))
		_content.add_child(entry)
	var best: Dictionary = progress.quizzes.get(str(unit.id), {})
	var quiz := _entry(tr("ACADEMY_QUIZ"),
		tr("ACADEMY_QUIZ_NONE") if best.is_empty() else tr("ACADEMY_QUIZ_BEST") % [int(best.score), int(best.total)],
		UiTheme.PALM_GREEN if progress.quiz_passed(str(unit.id)) else UiTheme.ASPHALT_LIGHT)
	quiz.pressed.connect(func() -> void: _push(_page_question.bind(QuizSession.for_unit(unit), unit, false)))
	_content.add_child(quiz)
	var mission := ContentDB.find_record("missions", str(unit.mission))
	var done := progress.mission_done(str(unit.mission))
	var practical := _entry(tr("ACADEMY_MISSION") + "  " + ContentDB.localized(mission.get("title", "")),
		tr("ACADEMY_MISSION_DONE") if done else tr("ACADEMY_MISSION_START"), UiTheme.PALM_GREEN if done else UiTheme.TAXI_YELLOW.darkened(0.45))
	practical.pressed.connect(_push.bind(_page_mission.bind(mission)))
	_content.add_child(practical)


func _page_lesson(lesson: Dictionary, index: int) -> void:
	var cards: Array = lesson.cards
	var card: Dictionary = cards[index]
	_title.text = ContentDB.localized(lesson.title)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 28)
	body.custom_minimum_size = Vector2(0, 330)
	_content.add_child(body)
	if card.has("image"):
		body.add_child(_picture(str(card.image), 260))
	var words := _text(ContentDB.localized(card.text), 34, UiTheme.LANE_WHITE)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	body.add_child(words)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	_content.add_child(row)
	var previous := _button("ACADEMY_PREVIOUS", Vector2(220, TOUCH))
	previous.disabled = index == 0
	previous.pressed.connect(_replace.bind(_page_lesson.bind(lesson, index - 1)))
	row.add_child(previous)
	var count := _label(tr("ACADEMY_CARD_OF") % [index + 1, cards.size()], UiTheme.SIZE_VALUE, UiTheme.TEXT_MUTED)
	count.text_direction = Control.TEXT_DIRECTION_LTR
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(count)
	var last := index == cards.size() - 1
	var forward := _button("ACADEMY_FINISH_LESSON" if last else "ACADEMY_NEXT", Vector2(260, TOUCH), UiTheme.PALM_GREEN)
	if last:
		forward.pressed.connect(func() -> void:
			progress.mark_lesson(str(lesson.id))
			_reward("lesson", str(lesson.id))
			go_back())
	else:
		forward.pressed.connect(_replace.bind(_page_lesson.bind(lesson, index + 1)))
	row.add_child(forward)


func _page_mission(mission: Dictionary) -> void:
	_title.text = ContentDB.localized(mission.get("title", ""))
	_content.add_child(_text(ContentDB.localized(mission.get("brief", "")), 30, UiTheme.LANE_WHITE))
	var number := 1
	for step: Dictionary in mission.get("steps", []):
		_content.add_child(_text("%d.  %s" % [number, ContentDB.localized(step.text)], UiTheme.SIZE_BODY, UiTheme.TEXT_MUTED))
		number += 1
	var start := _button("ACADEMY_MISSION_START", Vector2(360, TOUCH), UiTheme.PALM_GREEN)
	start.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	start.pressed.connect(func() -> void: mission_requested.emit(mission))
	_content.add_child(start)


## سؤال. في أسئلة الوحدة يظهر الصواب والشرح بعد كل إجابة، وفي الاختبار التجريبي لا يظهر شيء حتى النهاية.
func _page_question(quiz: QuizSession, unit: Dictionary, exam: bool) -> void:
	var question := quiz.current()
	_title.text = tr("QUIZ_QUESTION_OF") % [quiz.index + 1, quiz.total()]
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 24)
	_content.add_child(top)
	if question.has("image"):
		top.add_child(_picture(str(question.image), 190))
	var asked := tr(str(question.text_key)) if question.has("text_key") else ContentDB.localized(question.text)
	var words := _text(asked, 30, UiTheme.LANE_WHITE)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(words)
	var feedback := VBoxContainer.new()
	var buttons: Array[Button] = []
	var choices: Array = [true, false] if question.type == "tf" else range((question.options as Array).size())
	if question.type != "tf":
		# ترتيب الخيارات يتغير في كل مرة: الجواب يُعرف بمعناه لا بموضعه (كان الثاني في أغلب البنك).
		choices.shuffle()
	for choice: Variant in choices:
		var caption := (tr("QUIZ_TRUE") if choice else tr("QUIZ_FALSE")) if question.type == "tf" else ContentDB.localized(question.options[choice])
		var option := _entry(caption, "", UiTheme.ASPHALT_LIGHT)
		buttons.append(option)
		_content.add_child(option)
		option.pressed.connect(func() -> void:
			var right := quiz.answer(choice)
			if exam:
				_advance(quiz, unit, exam)
				return
			for index in buttons.size():
				buttons[index].disabled = true
				var is_answer: bool = (choices[index] == question.answer) if question.type == "tf" else (int(choices[index]) == int(question.answer))
				if is_answer:
					buttons[index].add_theme_stylebox_override("disabled", _entry_style(UiTheme.PALM_GREEN))
				elif buttons[index] == option:
					buttons[index].add_theme_stylebox_override("disabled", _entry_style(UiTheme.WARNING_RED.darkened(0.3)))
			feedback.add_child(_label("QUIZ_RIGHT" if right else "QUIZ_WRONG", UiTheme.SIZE_VALUE,
				Color("5fc27e") if right else UiTheme.WARNING_RED, true))
			feedback.add_child(_text(ContentDB.localized(question.explanation), UiTheme.SIZE_BODY, UiTheme.LANE_WHITE))
			var onward := _button("ACADEMY_NEXT", Vector2(260, TOUCH), UiTheme.PALM_GREEN)
			onward.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			onward.pressed.connect(_advance.bind(quiz, unit, exam))
			feedback.add_child(onward)
			# الشرح وزر «التالي» قد يقعان تحت أسفل الشاشة مع سؤال بصورة: تنزل الصفحة إليهما.
			_reveal.call_deferred(onward))
	_content.add_child(feedback)


func _restore_scroll(value: int) -> void:
	# الصفحة تُبنى الآن: ارتفاعها يُعرف بعد إطارين.
	await get_tree().process_frame
	await get_tree().process_frame
	_scroll.scroll_vertical = value


func _reveal(control: Control) -> void:
	await get_tree().process_frame
	if is_instance_valid(control) and control.is_inside_tree():
		_scroll.ensure_control_visible(control)


func _advance(quiz: QuizSession, unit: Dictionary, exam: bool) -> void:
	quiz.next()
	if quiz.finished():
		_replace(_page_result.bind(quiz, unit, exam))
	else:
		_replace(_page_question.bind(quiz, unit, exam))


func _page_result(quiz: QuizSession, unit: Dictionary, exam: bool) -> void:
	_exam_left = -1.0
	_exam_clock.text = ""
	var config: Dictionary = ContentDB.get_doc("academy").get("mock_exam" if exam else "quiz", {})
	var passed := quiz.percent() >= float(config.get("pass_percent", 75))
	_title.text = tr("ACADEMY_EXAM") if exam else tr("ACADEMY_QUIZ")
	if not quiz.has_meta("recorded"):
		# النتيجة تُسجَّل مرة واحدة ولو أُعيد عرض الصفحة.
		quiz.set_meta("recorded", true)
		if exam:
			progress.record_exam(quiz.score(), quiz.total(), passed)
		else:
			progress.record_quiz(str(unit.id), quiz.score(), quiz.total())
		if passed:
			quiz.set_meta("paid", _reward("theory_pass", "mock") if exam else _reward("quiz_pass", str(unit.id)))
	var score := _label(tr("QUIZ_RESULT") % [quiz.score(), quiz.total()], 44, UiTheme.LANE_WHITE, true)
	score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_content.add_child(score)
	var verdict := _text(tr("QUIZ_PASSED") if passed else tr("QUIZ_FAILED"), 30, Color("5fc27e") if passed else UiTheme.WARNING_RED)
	verdict.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_content.add_child(verdict)
	if int(quiz.get_meta("paid", 0)) > 0:
		_content.add_child(_reward_line(int(quiz.get_meta("paid", 0))))
	var again := _button("QUIZ_AGAIN", Vector2(300, TOUCH))
	again.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	again.pressed.connect(func() -> void:
		if exam:
			_replace(_page_exam_intro)
		else:
			_replace(_page_question.bind(QuizSession.for_unit(unit), unit, false)))
	_content.add_child(again)
	# مراجعة الأخطاء: السؤال، إجابتك، الصحيح، والشرح.
	var mistakes := 0
	for index in quiz.answers.size():
		if quiz.answers[index].right:
			continue
		if mistakes == 0:
			_content.add_child(_label("EXAM_REVIEW", UiTheme.SIZE_VALUE, UiTheme.TAXI_YELLOW, true))
		mistakes += 1
		var question: Dictionary = quiz.questions[index]
		var asked := tr(str(question.text_key)) if question.has("text_key") else ContentDB.localized(question.text)
		var correct := (tr("QUIZ_TRUE") if question.answer else tr("QUIZ_FALSE")) if question.type == "tf" else ContentDB.localized(question.options[int(question.answer)])
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _entry_style(UiTheme.ASPHALT))
		var box := VBoxContainer.new()
		card.add_child(box)
		box.add_child(_text(asked, UiTheme.SIZE_BODY, UiTheme.LANE_WHITE))
		box.add_child(_text(tr("EXAM_RIGHT_ANSWER") + ": " + correct, UiTheme.SIZE_BODY, Color("5fc27e")))
		box.add_child(_text(ContentDB.localized(question.explanation), UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED))
		_content.add_child(card)


func _page_exam_intro() -> void:
	var config: Dictionary = ContentDB.get_doc("academy").get("mock_exam", {})
	_title.text = tr("ACADEMY_EXAM")
	_content.add_child(_text(tr("EXAM_NOTE") % [int(config.get("questions", 20)), int(config.get("pass_percent", 80)), int(config.get("minutes", 15))],
		28, UiTheme.LANE_WHITE))
	var start := _button("EXAM_START", Vector2(340, TOUCH), UiTheme.PALM_GREEN)
	start.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	start.pressed.connect(func() -> void:
		_exam_quiz = QuizSession.mock_exam()
		_exam_left = float(config.get("minutes", 15)) * 60.0
		_replace(_page_question.bind(_exam_quiz, {}, true)))
	_content.add_child(start)


func _page_guide() -> void:
	_title.text = tr("ACADEMY_GUIDE")
	var signs := _entry(tr("GUIDE_SIGNS"), str(ContentDB.get_records("signs").size()), UiTheme.SIGN_BLUE)
	signs.pressed.connect(_push.bind(_page_signs))
	_content.add_child(signs)
	var fines := _entry(tr("GUIDE_FINES"), str(ContentDB.get_records("violations").size()), UiTheme.SIGN_BLUE)
	fines.pressed.connect(_push.bind(_page_fines))
	_content.add_child(fines)
	var licence := _entry(tr("GUIDE_LICENCE"), "", UiTheme.SIGN_BLUE)
	licence.pressed.connect(_push.bind(_page_licence))
	_content.add_child(licence)


## الإجازة والمركبة كما في السجلات القانونية (data/law.json): الفئات والأعمار، شروط المنح، مدة النفاذ،
## الاختبارات، ومعدات السيارة الإلزامية. تُعرض حقول السجل كما هي: لا رقم ولا نص من عندنا.
func _page_licence() -> void:
	_title.text = tr("GUIDE_LICENCE")
	_content.add_child(_text(tr("GUIDE_LAW_UNVERIFIED"), UiTheme.SIZE_SMALL, UiTheme.TAXI_YELLOW))
	var shown: Array = ContentDB.get_doc("academy").get("guide_law_records", [])
	var fields: Array = ContentDB.get_doc("academy").get("guide_law_fields", [])
	for record: Dictionary in ContentDB.get_records("law"):
		if not shown.has(record.get("id", "")):
			continue
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _entry_style(UiTheme.ASPHALT))
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 2)
		card.add_child(box)
		box.add_child(_text(ContentDB.localized(record.get("title", "")), UiTheme.SIZE_VALUE, UiTheme.TAXI_YELLOW))
		box.add_child(_text("%s · %s %s" % [str(record.get("law", "")), tr("GUIDE_ARTICLE"), str(record.get("article", ""))],
			UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED))
		for field: String in fields:
			if not record.has(field) or record[field] == null:
				continue
			var value: Variant = record[field]
			var lines: Array = []
			if value is Array:
				for item: Variant in value:
					lines.append("• " + str(item))
			elif value is Dictionary:
				for key: Variant in value:
					lines.append("• %s: %s" % [str(key), _plain(value[key])])
			else:
				lines.append(_plain(value))
			var label_key := "LAW_" + field.to_upper()
			if tr(label_key) != label_key:
				box.add_child(_text(tr(label_key), UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED))
			box.add_child(_text("\n".join(lines), UiTheme.SIZE_BODY, UiTheme.LANE_WHITE))
		_content.add_child(card)


## رقم صحيح بلا كسر عشري (JSON يقرأ 10 على أنها 10.0).
func _plain(value: Variant) -> String:
	if value is float and is_equal_approx(value, roundf(value)):
		return str(int(value))
	return str(value)


func _page_signs() -> void:
	_title.text = tr("GUIDE_SIGNS")
	_content.add_child(_text(tr("GUIDE_SIGN_UNVERIFIED"), UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED))
	for category: Dictionary in ContentDB.get_doc("signs").get("categories", []):
		_content.add_child(_label(ContentDB.localized(category.name), UiTheme.SIZE_VALUE, UiTheme.TAXI_YELLOW, true))
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 12)
		flow.add_theme_constant_override("v_separation", 12)
		_content.add_child(flow)
		for sign: Dictionary in ContentDB.get_records("signs"):
			if sign.category != category.id:
				continue
			var tile := Button.new()
			tile.custom_minimum_size = Vector2(SIGN_SIZE + 24, SIGN_SIZE + 24)
			tile.icon = load("res://assets/" + str(sign.image))
			tile.expand_icon = true
			tile.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			tile.add_theme_stylebox_override("normal", _entry_style(UiTheme.ASPHALT))
			tile.add_theme_stylebox_override("hover", _entry_style(UiTheme.ASPHALT_LIGHT))
			tile.add_theme_stylebox_override("pressed", _entry_style(UiTheme.ASPHALT_LIGHT))
			tile.pressed.connect(_push.bind(_page_sign.bind(sign)))
			flow.add_child(tile)


func _page_sign(sign: Dictionary) -> void:
	_title.text = ContentDB.localized(sign.name)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 30)
	_content.add_child(body)
	body.add_child(_picture(str(sign.image), 300))
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	body.add_child(words)
	words.add_child(_text(ContentDB.localized(sign.meaning), 32, UiTheme.LANE_WHITE))
	words.add_child(_text(tr("GUIDE_SIGN_UNVERIFIED"), UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED))


func _page_fines() -> void:
	_title.text = tr("GUIDE_FINES")
	_content.add_child(_text(tr("GUIDE_FINES_UNVERIFIED"), UiTheme.SIZE_SMALL, UiTheme.TAXI_YELLOW))
	for record: Dictionary in ContentDB.get_records("violations"):
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _entry_style(UiTheme.ASPHALT))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 18)
		card.add_child(row)
		var title := _text(ContentDB.localized(record.get("title", "")), UiTheme.SIZE_BODY, UiTheme.LANE_WHITE)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(title)
		# المبلغ والمادة من السجل كما هما. ما لا مبلغ له يُترك فارغاً.
		var amount: Variant = record.get("fine_iqd")
		var numbers := _label(LawHud.format_iqd(int(amount)) if amount != null else "", UiTheme.SIZE_VALUE, UiTheme.TAXI_YELLOW, true)
		numbers.text_direction = Control.TEXT_DIRECTION_LTR
		numbers.custom_minimum_size = Vector2(150, 0)
		row.add_child(numbers)
		var article := _label(tr("GUIDE_ARTICLE") + " " + str(record.get("article", "")), UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED)
		article.custom_minimum_size = Vector2(130, 0)
		row.add_child(article)
		_content.add_child(card)


## مكافأة بدنانير اللعبة تُدفع مرة واحدة لكل مفتاح (درس، أسئلة وحدة ناجحة، اختبار ناجح). تعيد ما دُفع.
func _reward(kind: String, key: String) -> int:
	var economy := Economy.open()
	var paid := economy.reward_once(kind, key)
	if paid > 0:
		economy.save()
	return paid


## سطر «مكافأة» ومبلغها في عنصر يسار-يمين.
func _reward_line(amount: int) -> Control:
	var line := HBoxContainer.new()
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_theme_constant_override("separation", 12)
	line.add_child(_label("REWARD_EARNED", UiTheme.SIZE_BODY, UiTheme.TAXI_YELLOW, true))
	var sum := _label("+" + LawHud.format_iqd(amount), UiTheme.SIZE_VALUE, UiTheme.TAXI_YELLOW, true)
	sum.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	sum.text_direction = Control.TEXT_DIRECTION_LTR
	line.add_child(sum)
	return line


# --- عناصر ------------------------------------------------------------------

func _label(text: String, font_size: int, font_color: Color, bold: bool = false) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", font_color)
	if bold:
		label.add_theme_font_override("font", UiTheme.font_bold)
	return label


## نص من المحتوى: يلتفّ على السطور ولا يُترجَم مرة ثانية.
func _text(text: String, font_size: int, font_color: Color) -> Label:
	var label := _label(text, font_size, font_color)
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_constant_override("line_spacing", -8)
	return label


func _button(key: String, minimum: Vector2, tint: Color = UiTheme.SIGN_BLUE) -> Button:
	var button := Button.new()
	button.text = key
	button.custom_minimum_size = minimum
	UiTheme.tint_button(button, tint)
	return button


## زر عريض بعنوان وحالة على طرفه.
func _entry(caption: String, status: String, tint: Color) -> Button:
	var entry := _button("", Vector2(0, TOUCH), tint)
	entry.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	entry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	entry.text = caption if status == "" else "%s   ·   %s" % [caption, status]
	entry.add_theme_font_size_override("font_size", UiTheme.SIZE_BODY)
	entry.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	entry.alignment = HORIZONTAL_ALIGNMENT_CENTER
	return entry


func _entry_style(tint: Color) -> StyleBoxFlat:
	if UiTheme.is_surface(tint):
		var surface := UiTheme.surface_style(tint, 16)
		surface.set_content_margin_all(14)
		return surface
	return UiTheme.button_style(tint)


## خلفية الشاشة: تدرّج كحلي عمودي هادئ بدل لون مسطح.
func _backdrop() -> Control:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 1.0])
	gradient.colors = PackedColorArray([UiTheme.NAVY_850, UiTheme.NAVY_950])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_from = Vector2(0.5, 0)
	texture.fill_to = Vector2(0.5, 1)
	texture.width = 4
	texture.height = 128
	var back := TextureRect.new()
	back.name = "Backdrop"
	back.texture = texture
	back.stretch_mode = TextureRect.STRETCH_SCALE
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return back


func _picture(image: String, side: int) -> TextureRect:
	var picture := TextureRect.new()
	picture.texture = load("res://assets/" + image)
	picture.custom_minimum_size = Vector2(side, side)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return picture
