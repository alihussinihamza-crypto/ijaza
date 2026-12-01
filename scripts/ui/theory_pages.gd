class_name TheoryPages
extends RefCounted
## الدورة النظرية الرسمية في الأكاديمية (القراران 150 و 200): لكل فصل من دليل الاختبار النظري دروس يشرحها رجل المرور
## شريحة شريحة (LessonPages)، ثم أسئلة التحقق من الفصل، ثم مراجعة: بطاقة لكل سؤال من الدليل بجوابه وشرحه.
## الاختبار التجريبي من الدليل كله يُفتح بعد دروس الفصول كلها. وموسوعة العلامات المرورية في SignBookPages.

const GOOD := Color("5fc27e")
const PORTRAIT := Vector2(230, 300)
const SMALL_PORTRAIT := Vector2(150, 200)
const ART := 170

var screen: LicenceScreen
## صفحة الاختبار معروضة الآن: يمرّ وقته.
var live := false

var _left := -1.0
var _quiz: QuizSession
var _officer: OfficerPortrait
var lessons: LessonPages
var signs: SignBookPages


func _init(owner_screen: LicenceScreen) -> void:
	screen = owner_screen
	lessons = LessonPages.new(owner_screen, self)
	signs = SignBookPages.new(owner_screen, self)


# --- الصفحة الأولى ---------------------------------------------------------------

func page_home() -> void:
	var source: Dictionary = TheoryCourse.doc().get("source", {})
	var theory := _progress()
	screen.set_title(screen.tr("THEORY_TITLE"))
	officer_says(ContentDB.localized(source.get("welcome", "")), "wave", PORTRAIT)
	if TheoryLessons.available():
		var summary := screen.row(12)
		summary.name = "TheorySummary"
		screen.add(summary)
		summary.add_child(screen.label("THEORY_LESSONS_READ", UiTheme.SIZE_BODY, UiTheme.TEXT_MUTED))
		summary.add_child(screen.number("%d / %d" % [TheoryLessons.lessons_read_total(theory), TheoryLessons.all_lessons().size()], UiTheme.SIZE_VALUE, UiTheme.TAXI_YELLOW))
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(30, 0)
		summary.add_child(gap)
		summary.add_child(screen.label("THEORY_CHAPTERS_DONE", UiTheme.SIZE_BODY, UiTheme.TEXT_MUTED))
		var done := 0
		for entry: Dictionary in TheoryCourse.chapters():
			done += 1 if TheoryLessons.chapter_done(theory, str(entry.id)) else 0
		summary.add_child(screen.number("%d / %d" % [done, TheoryCourse.chapters().size()], UiTheme.SIZE_VALUE, UiTheme.TAXI_YELLOW))
	var grid := GridContainer.new()
	grid.name = "Chapters"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 12)
	screen.add(grid)
	var number := 0
	for entry: Dictionary in TheoryCourse.chapters():
		number += 1
		var id := str(entry.id)
		var button := screen.entry("%d. %s" % [number, ContentDB.localized(entry.title)], _chapter_status(id),
			UiTheme.PALM_GREEN if _chapter_finished(id) else UiTheme.SIGN_BLUE)
		button.name = "Chapter_" + id
		button.pressed.connect(screen.push.bind(page_chapter.bind(id)))
		grid.add_child(button)
	var tools := screen.row(14)
	screen.add(tools)
	if TheoryLessons.available():
		var book := screen.entry(screen.tr("SIGNBOOK_TITLE"), str(TheoryLessons.entries().size()), UiTheme.TAXI_YELLOW.darkened(0.5))
		book.name = "SignBook"
		book.pressed.connect(signs.start)
		tools.add_child(book)
	var unlocked := TheoryLessons.exam_unlocked(screen.progress)
	var exam := screen.entry(screen.tr("THEORY_EXAM"), _best_text() if unlocked else screen.tr("THEORY_EXAM_LOCKED_STATUS"),
		UiTheme.BRAND_NAVY.lightened(0.15) if unlocked else UiTheme.ASPHALT_LIGHT)
	exam.name = "TheoryExam"
	exam.pressed.connect(screen.push.bind(page_exam_intro))
	tools.add_child(exam)
	if not ContentDB.get_doc("licence_steps").is_empty():
		var steps := screen.entry(screen.tr("LICENCE_STEPS_TITLE"), "", UiTheme.PALM_GREEN.darkened(0.2))
		steps.name = "LicenceSteps"
		steps.pressed.connect(screen.push.bind(page_licence_steps))
		screen.add(steps)
	var origin := screen.card(UiTheme.ASPHALT, 4)
	screen.add(origin.get_parent())
	origin.add_child(screen.text(screen.tr("THEORY_SOURCE") + " " + ContentDB.localized(source.get("title", "")), UiTheme.SIZE_SMALL, UiTheme.LANE_WHITE))
	origin.add_child(screen.text(ContentDB.localized(source.get("note", "")), UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED))


## حالة الفصل على زره: دروسه المقروءة، ثم «أسئلة التحقق»، ثم «تمّ».
func _chapter_status(chapter_id: String) -> String:
	var theory := _progress()
	if not TheoryLessons.available():
		var records := TheoryCourse.records(chapter_id)
		return "%d / %d" % [_count_in(theory.get("mastered", {}), records), records.size()]
	if TheoryLessons.chapter_done(theory, chapter_id):
		return screen.tr("THEORY_DONE")
	if TheoryLessons.chapter_read(theory, chapter_id):
		return screen.tr("THEORY_CHECK_NEXT")
	return screen.tr("THEORY_LESSONS_STATUS") % [TheoryLessons.read_count(theory, chapter_id), TheoryLessons.lessons(chapter_id).size()]


func _chapter_finished(chapter_id: String) -> bool:
	if TheoryLessons.available():
		return TheoryLessons.chapter_done(_progress(), chapter_id)
	var records := TheoryCourse.records(chapter_id)
	return not records.is_empty() and _count_in(_progress().get("mastered", {}), records) == records.size()


# --- طريق الإجازة: من باب المديرية إلى استلامها -------------------------------------

func page_licence_steps() -> void:
	var doc := ContentDB.get_doc("licence_steps")
	screen.set_title(screen.tr("LICENCE_STEPS_TITLE"))
	officer_says(ContentDB.localized(doc.get("intro", "")), "point", PORTRAIT)
	if not (doc.get("categories", []) as Array).is_empty():
		screen.add(screen.plain(ContentDB.localized(doc.get("categories_title", "")), UiTheme.SIZE_HEADING, UiTheme.TAXI_YELLOW, true))
		for category: Dictionary in doc.get("categories", []):
			var box := screen.card(UiTheme.SIGN_BLUE.darkened(0.45), 4)
			screen.add(box.get_parent())
			var head := screen.row(16)
			box.add_child(head)
			var code := screen.number(str(category.code), 40, UiTheme.TAXI_YELLOW)
			code.custom_minimum_size = Vector2(110, 0)
			head.add_child(code)
			var lines := VBoxContainer.new()
			head.add_child(screen.wide(lines))
			lines.add_child(screen.text(ContentDB.localized(category.vehicles), UiTheme.SIZE_BODY, UiTheme.LANE_WHITE))
			var age := ContentDB.localized(category.age_text)
			if str(category.get("requires", "")) != "":
				age += "  " + screen.tr("LICENCE_REQUIRES") % str(category.requires)
			lines.add_child(screen.text(age, UiTheme.SIZE_SMALL, Color("9fd3ff")))
		screen.add(screen.text(ContentDB.localized(doc.get("categories_note", "")), UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED))
	for section: Dictionary in doc.get("sections", []):
		var box := screen.card(UiTheme.ASPHALT, 6)
		screen.add(box.get_parent())
		box.add_child(screen.plain(ContentDB.localized(section.get("title", "")), UiTheme.SIZE_VALUE, UiTheme.TAXI_YELLOW, true))
		var number := 0
		for item: Dictionary in section.get("items", []):
			number += 1
			box.add_child(screen.text("%d. %s" % [number, ContentDB.localized(item)], UiTheme.SIZE_BODY, UiTheme.LANE_WHITE))
	screen.add(screen.text(ContentDB.localized(doc.get("source", "")), UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED))


# --- الفصل: الدروس أولاً، ثم أسئلة التحقق، ثم المراجعة -------------------------------

func page_chapter(chapter_id: String) -> void:
	if not TheoryLessons.available():
		page_review(chapter_id)
		return
	var entry := TheoryCourse.chapter(chapter_id)
	var theory := _progress()
	var list := TheoryLessons.lessons(chapter_id)
	var read := TheoryLessons.read_count(theory, chapter_id)
	screen.set_title(ContentDB.localized(entry.get("title", "")))
	officer_says(ContentDB.localized(entry.get("intro", "")), "talk", PORTRAIT)
	# الخطوة الأولى: الدروس. الزر الكبير يكمل من أول درس لم يُقرأ.
	var head := screen.row(16)
	screen.add(head)
	head.add_child(screen.label("THEORY_STEP_LESSONS", UiTheme.SIZE_VALUE, UiTheme.TAXI_YELLOW, true))
	head.add_child(screen.number("%d / %d" % [read, list.size()], UiTheme.SIZE_VALUE, UiTheme.LANE_WHITE))
	var next := TheoryLessons.next_unread(theory, chapter_id)
	var key := "THEORY_START_LESSONS" if read == 0 else ("THEORY_CONTINUE" if next >= 0 else "THEORY_READ_AGAIN")
	var start := screen.button(key, Vector2(460, AcademyScreen.TOUCH), UiTheme.PALM_GREEN if next >= 0 else UiTheme.SIGN_BLUE)
	start.name = "StartLessons"
	start.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	start.pressed.connect(screen.push.bind(lessons.page_lesson.bind(chapter_id, maxi(next, 0), 0)))
	screen.add(start)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10)
	screen.add(grid)
	var number := 0
	for lesson: Dictionary in list:
		number += 1
		var done := TheoryLessons.is_read(theory, str(lesson.id))
		var button := screen.entry("%d. %s" % [number, ContentDB.localized(lesson.title)], "✔" if done else "",
			UiTheme.PALM_GREEN.darkened(0.3) if done else UiTheme.ASPHALT_LIGHT)
		button.name = "Lesson_%d" % number
		button.pressed.connect(screen.push.bind(lessons.page_lesson.bind(chapter_id, number - 1, 0)))
		grid.add_child(button)
	# الخطوة الثانية: أسئلة التحقق، تُفتح بعد الدروس.
	screen.add(screen.label("THEORY_STEP_CHECK", UiTheme.SIZE_VALUE, UiTheme.TAXI_YELLOW, true))
	if not TheoryLessons.chapter_read(theory, chapter_id):
		screen.add(screen.text(screen.tr("THEORY_CHECK_LOCKED"), UiTheme.SIZE_BODY, UiTheme.TEXT_MUTED))
	screen.add(practice_button(chapter_id))
	# الخطوة الثالثة: مراجعة أسئلة الدليل بأجوبتها.
	screen.add(screen.label("THEORY_STEP_REVIEW", UiTheme.SIZE_VALUE, UiTheme.TAXI_YELLOW, true))
	var review := screen.entry(screen.tr("THEORY_REVIEW"), str(TheoryCourse.records(chapter_id).size()), UiTheme.ASPHALT_LIGHT)
	review.name = "Review"
	review.pressed.connect(screen.push.bind(page_review.bind(chapter_id)))
	screen.add(review)


## المراجعة: بطاقة لكل سؤال من الدليل في الفصل، بجوابه وشرحه الكامل.
func page_review(chapter_id: String) -> void:
	screen.set_title(ContentDB.localized(TheoryCourse.chapter(chapter_id).get("title", "")))
	screen.add(screen.label("THEORY_CARDS", UiTheme.SIZE_VALUE, UiTheme.TAXI_YELLOW, true))
	var mastered: Dictionary = _progress().get("mastered", {})
	for record: Dictionary in TheoryCourse.records(chapter_id):
		screen.add(_study_card(TheoryCourse.as_question(record), mastered.has(str(record.id))))
	screen.add(practice_button(chapter_id))


## بطاقة سؤال واحد من الدليل (زر «الشرح الكامل» في الدرس): الشرح كله، وفيه ما يقوله القانون حين يختلف.
func page_card(question_id: String) -> void:
	for record: Dictionary in TheoryCourse.records():
		if str(record.id) == question_id:
			screen.set_title(ContentDB.localized(TheoryCourse.chapter(str(record.chapter)).get("title", "")))
			screen.add(_study_card(TheoryCourse.as_question(record), false))
			return


func _study_card(question: Dictionary, known: bool) -> Control:
	var box := screen.card(UiTheme.ASPHALT.lightened(0.04) if not known else UiTheme.PALM_GREEN.darkened(0.55), 6)
	var top := screen.row(18)
	box.add_child(top)
	if question.has("image"):
		top.add_child(art(str(question.image), ART))
	var words := screen.text(ContentDB.localized(question.text), UiTheme.SIZE_BODY, UiTheme.LANE_WHITE)
	top.add_child(screen.wide(words))
	box.add_child(screen.text("✔ " + ContentDB.localized(question.options[int(question.answer)]), UiTheme.SIZE_BODY, GOOD))
	if str(question.get("key", "")) != "":
		box.add_child(screen.text(str(question.key), UiTheme.SIZE_SMALL, UiTheme.TAXI_YELLOW))
	box.add_child(screen.text(ContentDB.localized(question.explanation), UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED))
	return box.get_parent()


## أسئلة التحقق من الفصل (تدريب على أسئلة الدليل فيه). مقفلة حتى تُقرأ دروس الفصل.
func practice_button(chapter_id: String) -> Button:
	var best: Dictionary = _progress().get("chapters", {}).get(chapter_id, {})
	var caption := screen.tr("THEORY_PRACTICE")
	if not best.is_empty():
		caption += "   ·   %d%%" % roundi(float(best.get("percent", 0.0)))
	var go := screen.button(caption, Vector2(480, AcademyScreen.TOUCH), UiTheme.PALM_GREEN)
	go.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	go.name = "Practice"
	go.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	go.disabled = TheoryLessons.available() and not TheoryLessons.chapter_read(_progress(), chapter_id)
	go.pressed.connect(func() -> void:
		_quiz = TheoryCourse.practice(chapter_id, _progress().get("mastered", {}))
		screen.push(page_question.bind(chapter_id, false)))
	return go


# --- الاختبار التجريبي من الدليل كله -----------------------------------------------

func page_exam_intro() -> void:
	var config := TheoryCourse.exam_config()
	screen.set_title(screen.tr("THEORY_EXAM"))
	if not TheoryLessons.exam_unlocked(screen.progress):
		_exam_locked()
		return
	officer_says(screen.tr("THEORY_EXAM_NOTE") % [int(config.get("questions", 30)), int(TheoryCourse.pass_percent()), int(config.get("minutes", 30))], "point", PORTRAIT)
	screen.add(screen.text(ContentDB.localized(config.get("note", "")), UiTheme.SIZE_SMALL, UiTheme.TEXT_MUTED))
	var start := screen.button("THEORY_EXAM_START", Vector2(380, AcademyScreen.TOUCH), UiTheme.PALM_GREEN)
	start.name = "TheoryExamStart"
	start.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	start.pressed.connect(begin_exam)
	screen.add(start)


## الاختبار مقفل: رجل المرور يقول لماذا، وتحته الفصول التي بقيت فيها دروس، كل فصل زر إليه.
func _exam_locked() -> void:
	var left := TheoryLessons.chapters_left(_progress())
	officer_says(screen.tr("THEORY_EXAM_LOCKED") % [left.size(), TheoryCourse.chapters().size()], "point", PORTRAIT)
	for chapter_id: String in left:
		var button := screen.entry(ContentDB.localized(TheoryCourse.chapter(chapter_id).get("title", "")), _chapter_status(chapter_id), UiTheme.SIGN_BLUE)
		button.name = "Left_" + chapter_id
		button.pressed.connect(screen.push.bind(page_chapter.bind(chapter_id)))
		screen.add(button)


func begin_exam(seed_value: int = 0) -> void:
	_quiz = TheoryCourse.exam(seed_value)
	_left = float(TheoryCourse.exam_config().get("minutes", 30)) * 60.0
	screen.replace(page_question.bind("", true))


## يمرّ وقت الاختبار ما دامت صفحته معروضة (LicenceScreen تناديها كل إطار).
func process(delta: float) -> void:
	if not live or _left < 0.0:
		return
	_left = maxf(_left - delta, 0.0)
	screen.set_clock("%d:%02d" % [int(_left) / 60, int(_left) % 60])
	if _left <= 0.0:
		_left = -1.0
		screen.replace(page_result.bind("", true))


# --- السؤال --------------------------------------------------------------------

func page_question(chapter_id: String, exam: bool) -> void:
	live = exam
	var question := _quiz.current()
	screen.set_title(screen.tr("QUIZ_QUESTION_OF") % [_quiz.index + 1, _quiz.total()])
	var top := screen.row(20)
	screen.add(top)
	# رجل مرور واحد يرافق الجولة كلها: لا يُبنى عالمه ونموذجه من جديد مع كل سؤال.
	if _officer == null or not is_instance_valid(_officer):
		_officer = OfficerPortrait.new("bust", "talk" if not exam else "idle")
		_officer.custom_minimum_size = SMALL_PORTRAIT
	elif _officer.get_parent() != null:
		_officer.get_parent().remove_child(_officer)
	top.add_child(_officer)
	if question.has("image"):
		top.add_child(art(str(question.image), 200))
	var words := screen.text(ContentDB.localized(question.text), 30, UiTheme.LANE_WHITE)
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(screen.wide(words))
	var order: Array = range((question.options as Array).size())
	# ترتيب الخيارات يتغير: الجواب يُعرف بمعناه لا بموضعه.
	order.shuffle()
	var buttons: Array[Button] = []
	var feedback := VBoxContainer.new()
	for choice: int in order:
		var option := screen.entry(ContentDB.localized(question.options[choice]), "", UiTheme.ASPHALT_LIGHT)
		buttons.append(option)
		screen.add(option)
		option.pressed.connect(func() -> void:
			var right := _quiz.answer(choice)
			if right:
				_master(str(question.id))
			if exam:
				_next(chapter_id, exam)
				return
			for index in buttons.size():
				buttons[index].disabled = true
				if order[index] == int(question.answer):
					buttons[index].add_theme_stylebox_override("disabled", screen._entry_style(UiTheme.PALM_GREEN))
				elif buttons[index] == option:
					buttons[index].add_theme_stylebox_override("disabled", screen._entry_style(UiTheme.WARNING_RED.darkened(0.3)))
			_officer.play("point" if right else "talk")
			feedback.add_child(screen.label("QUIZ_RIGHT" if right else "QUIZ_WRONG", UiTheme.SIZE_VALUE, GOOD if right else UiTheme.WARNING_RED, true))
			if str(question.get("key", "")) != "":
				feedback.add_child(screen.text(str(question.key), UiTheme.SIZE_BODY, UiTheme.TAXI_YELLOW))
			feedback.add_child(screen.text(ContentDB.localized(question.explanation), UiTheme.SIZE_BODY, UiTheme.LANE_WHITE))
			var onward := screen.button("ACADEMY_NEXT", Vector2(260, AcademyScreen.TOUCH), UiTheme.PALM_GREEN)
			onward.name = "Next"
			onward.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			onward.pressed.connect(_next.bind(chapter_id, exam))
			feedback.add_child(onward)
			screen.reveal(onward))
	screen.add(feedback)


func _next(chapter_id: String, exam: bool) -> void:
	_quiz.next()
	if _quiz.finished():
		screen.replace(page_result.bind(chapter_id, exam))
	else:
		screen.replace(page_question.bind(chapter_id, exam))


# --- النتيجة -------------------------------------------------------------------

func page_result(chapter_id: String, exam: bool) -> void:
	live = false
	_left = -1.0
	screen.set_clock("")
	var needed := TheoryCourse.pass_percent() if exam else float(TheoryCourse.doc().get("practice", {}).get("pass_percent", 80))
	var passed := _quiz.percent() >= needed
	screen.set_title(screen.tr("THEORY_EXAM") if exam else ContentDB.localized(TheoryCourse.chapter(chapter_id).get("title", "")))
	if not _quiz.has_meta("recorded"):
		_quiz.set_meta("recorded", true)
		_record(chapter_id, exam, passed)
		if passed:
			_quiz.set_meta("paid", screen.reward("theory_pass", "mock") if exam else screen.reward("quiz_pass", "theory_" + chapter_id))
	officer_says(screen.tr("THEORY_PASSED" if passed else "THEORY_FAILED"), "wave" if passed else "talk", SMALL_PORTRAIT)
	var score := screen.number("%d / %d   (%d%%)" % [_quiz.score(), _quiz.total(), roundi(_quiz.percent())], 44, GOOD if passed else UiTheme.WARNING_RED)
	score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	screen.add(score)
	if int(_quiz.get_meta("paid", 0)) > 0:
		screen.add(screen.reward_line(int(_quiz.get_meta("paid", 0))))
	var again := screen.button("QUIZ_AGAIN", Vector2(300, AcademyScreen.TOUCH))
	again.name = "Again"
	again.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	again.pressed.connect(func() -> void:
		if exam:
			begin_exam()
		else:
			_quiz = TheoryCourse.practice(chapter_id, _progress().get("mastered", {}))
			screen.replace(page_question.bind(chapter_id, false)))
	screen.add(again)
	var mistakes := 0
	for index in _quiz.answers.size():
		if _quiz.answers[index].right:
			continue
		if mistakes == 0:
			screen.add(screen.label("EXAM_REVIEW", UiTheme.SIZE_VALUE, UiTheme.TAXI_YELLOW, true))
		mistakes += 1
		screen.add(_study_card(_quiz.questions[index], false))
	# ما لم يُجَب (انتهى الوقت) يُعرض أيضاً.
	for index in range(_quiz.answers.size(), _quiz.total()):
		screen.add(_study_card(_quiz.questions[index], false))


# --- عناصر وحفظ ------------------------------------------------------------------

## رجل المرور حياً بجانب ما يقوله: صورته على جهة، وفقاعة كلامه على الأخرى.
func officer_says(words: String, motion: String, size: Vector2) -> void:
	var line := screen.row(16)
	screen.add(line)
	var officer := OfficerPortrait.new("bust", motion)
	officer.custom_minimum_size = size
	line.add_child(officer)
	var bubble := screen.card(UiTheme.SIGN_BLUE.darkened(0.35), 6)
	bubble.add_child(screen.label("SPEAKER_OFFICER", UiTheme.SIZE_SMALL, UiTheme.TAXI_YELLOW, true))
	bubble.add_child(screen.text(words, UiTheme.SIZE_BODY, UiTheme.LANE_WHITE))
	var holder := bubble.get_parent() as Control
	holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(holder)


func art(image: String, side: int) -> TextureRect:
	var picture := TextureRect.new()
	if ResourceLoader.exists("res://assets/" + image):
		picture.texture = load("res://assets/" + image)
	picture.custom_minimum_size = Vector2(side * (1.5 if image.contains("diagram") else 1.0), side)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return picture


func _progress() -> Dictionary:
	return screen.progress.theory


func _master(question_id: String) -> void:
	var theory := screen.progress.theory
	var mastered: Dictionary = theory.get("mastered", {})
	mastered[question_id] = true
	theory["mastered"] = mastered
	# يُحفظ فوراً: من يخرج من التدريب في منتصفه لا يخسر ما أتقنه.
	screen.progress.save()


func _record(chapter_id: String, exam: bool, passed: bool) -> void:
	var theory := screen.progress.theory
	if exam:
		var exams: Array = theory.get("exams", [])
		exams.append({"score": _quiz.score(), "total": _quiz.total(), "passed": passed, "date": Time.get_date_string_from_system()})
		theory["exams"] = exams
		# الاختبار التجريبي من الدليل هو الاختبار النظري في مسار الإجازة والشهادة.
		screen.progress.record_exam(_quiz.score(), _quiz.total(), passed)
	else:
		var best: Dictionary = theory.get("chapters", {})
		var previous: Dictionary = best.get(chapter_id, {})
		if _quiz.percent() >= float(previous.get("percent", -1.0)):
			best[chapter_id] = {"score": _quiz.score(), "total": _quiz.total(), "percent": _quiz.percent()}
		theory["chapters"] = best
	screen.progress.save()


func _best_text() -> String:
	var best := -1.0
	for entry: Dictionary in _progress().get("exams", []):
		best = maxf(best, float(entry.score) * 100.0 / maxf(float(entry.total), 1.0))
	return "" if best < 0.0 else "%d%%" % roundi(best)


static func _count_in(mastered: Dictionary, records: Array) -> int:
	var count := 0
	for record: Dictionary in records:
		if mastered.has(str(record.id)):
			count += 1
	return count
