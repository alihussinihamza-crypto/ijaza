extends GutTest
## الدورة النظرية على الشاشة (القرار 200): من الأكاديمية إلى الفصل ودروسه بالأزرار، ثم أسئلة التحقق، ثم الاختبار حين يُفتح، والموسوعة.

const MENU_SCENE := "res://scenes/ui/boot_screen.tscn"
const RECORD := "user://test_theory_record.json"
const PROGRESS := "user://test_theory_academy.json"

var _saved: Dictionary = {}
var _menu: Control
var _screen: LicenceScreen


func before_all() -> void:
	_saved = {"record": DriverRecord.save_path, "progress": AcademyProgress.save_path}
	DriverRecord.save_path = RECORD
	AcademyProgress.save_path = PROGRESS


func before_each() -> void:
	for path: String in [RECORD, PROGRESS]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	Localization.apply_locale("ar", false)
	_menu = (load(MENU_SCENE) as PackedScene).instantiate()
	add_child_autofree(_menu)
	await get_tree().process_frame
	_screen = _menu._academy


func after_all() -> void:
	for path: String in [RECORD, PROGRESS]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	DriverRecord.save_path = _saved.record
	AcademyProgress.save_path = _saved.progress


func _find(node_name: String) -> Node:
	return _screen.find_child(node_name, true, false)


func _press(node_name: String) -> void:
	var button := _find(node_name) as Button
	assert_not_null(button, "button %s is on the page" % node_name)
	if button == null:
		return
	assert_false(button.disabled, "%s can be pressed" % node_name)
	button.pressed.emit()
	await get_tree().process_frame


## يقرأ دروس الفصل كما يقرؤها اللاعب: «ابدأ الدرس الأول» ثم «التالي» حتى آخر شريحة في آخر درس.
func _read_chapter_by_pressing(chapter_id: String) -> int:
	await _press("Chapter_" + chapter_id)
	await _press("StartLessons")
	var slides := 0
	for lesson: Dictionary in TheoryLessons.lessons(chapter_id):
		slides += (lesson.slides as Array).size()
	var pressed := 0
	while _find("SlideNext") != null and pressed < slides + 5:
		pressed += 1
		await _press("SlideNext")
	return pressed


func _total_text() -> String:
	var words := ""
	for node in _screen.find_children("*", "Label", true, false):
		words += (node as Label).text + "\n"
	return words


func test_the_academy_opens_on_the_course_and_the_review_shows_every_card() -> void:
	_screen.open()
	await get_tree().process_frame
	assert_not_null(_find("SignBookHome"), "the sign encyclopedia is in the academy too")
	await _press("TheoryCourse")
	var first := str(TheoryCourse.chapters()[0].id)
	await _press("Chapter_" + first)
	assert_not_null(_find("StartLessons"), "a chapter starts with its lessons")
	assert_true((_find("Practice") as Button).disabled, "the check questions wait for the lessons")
	await _press("Review")
	var correct := 0
	for node in _screen.find_children("*", "Label", true, false):
		if (node as Label).text.begins_with("✔ "):
			correct += 1
	assert_eq(correct, TheoryCourse.records(first).size(), "one card with its answer per question of the chapter")


func test_reading_a_chapter_by_pressing_next_unlocks_its_check_questions() -> void:
	_screen.open_theory()
	await get_tree().process_frame
	var first := str(TheoryCourse.chapters()[0].id)
	var slides := 0
	for lesson: Dictionary in TheoryLessons.lessons(first):
		slides += (lesson.slides as Array).size()
	var balance := Economy.open().balance()
	var pressed := await _read_chapter_by_pressing(first)
	assert_eq(pressed, slides, "one press per slide, lesson after lesson")
	var saved := AcademyProgress.load_saved()
	assert_true(TheoryLessons.chapter_read(saved.theory, first), "every lesson of the chapter is saved as read")
	assert_eq(Economy.open().balance() - balance, TheoryLessons.lessons(first).size() * int(Economy.open().config.rewards.lesson_iqd),
		"each lesson pays its reward once")
	# بعد آخر درس: رجل المرور يهنّئ وزر أسئلة التحقق مفتوح.
	await _press("Practice")
	var pages := _screen.theory
	var rounds := 0
	while not pages._quiz.finished() and rounds < 40:
		rounds += 1
		var question: Dictionary = pages._quiz.current()
		var wanted := ContentDB.localized(question.options[int(question.answer)])
		for node in _screen.find_children("*", "Button", true, false):
			if (node as Button).text == wanted:
				(node as Button).pressed.emit()
				break
		await get_tree().process_frame
		await _press("Next")
	assert_eq(pages._quiz.score(), pages._quiz.total())
	saved = AcademyProgress.load_saved()
	assert_eq((saved.theory.get("mastered", {}) as Dictionary).size(), pages._quiz.total(), "what was answered right is remembered")
	assert_true(TheoryLessons.chapter_done(saved.theory, first), "lessons read and check passed: the chapter is done")


func test_back_and_previous_move_through_the_slides_and_more_opens_the_full_card() -> void:
	var chapter_id := ""
	var lesson_index := -1
	var slide_index := -1
	for entry: Dictionary in TheoryCourse.chapters():
		var lessons := TheoryLessons.lessons(str(entry.id))
		for li in lessons.size():
			for si in (lessons[li].slides as Array).size():
				for point: Dictionary in lessons[li].slides[si].get("points", []):
					if point.has("more") and chapter_id.is_empty():
						chapter_id = str(entry.id)
						lesson_index = li
						slide_index = si
	assert_ne(chapter_id, "", "some point links to its full card")
	_screen.open_page(_screen.theory.lessons.page_lesson.bind(chapter_id, lesson_index, slide_index))
	await get_tree().process_frame
	var before := _total_text()
	await _press("SlidePrevious")
	assert_ne(_total_text(), before, "previous shows another slide")
	await _press("SlideNext")
	assert_eq(_total_text(), before, "and next brings it back")
	var more: Button = null
	for node in _screen.find_children("More_*", "Button", true, false):
		more = node
	more.pressed.emit()
	await get_tree().process_frame
	assert_true(_total_text().contains("✔ "), "the full card with the guide's answer")
	_screen.go_back()
	await get_tree().process_frame
	assert_eq(_total_text(), before, "back returns to the same slide")


func test_the_guide_exam_is_locked_until_every_chapter_is_read_and_then_counts() -> void:
	_screen.open_page(_screen.theory.page_exam_intro)
	await get_tree().process_frame
	assert_null(_find("TheoryExamStart"), "no exam before the lessons")
	assert_not_null(_find("Left_" + str(TheoryCourse.chapters()[0].id)), "the page lists what is left, chapter by chapter")
	await _press("Left_" + str(TheoryCourse.chapters()[0].id))
	assert_not_null(_find("StartLessons"), "and each leads to its lessons")
	# الدروس كلها مقروءة (قراءتها بالأزرار في الاختبار السابق).
	var progress := AcademyProgress.load_saved()
	for lesson: Dictionary in TheoryLessons.all_lessons():
		progress.mark_theory_lesson(str(lesson.id))
	_screen.open_page(_screen.theory.page_exam_intro)
	await get_tree().process_frame
	await _press("TheoryExamStart")
	var pages := _screen.theory
	while not pages._quiz.finished():
		var question: Dictionary = pages._quiz.current()
		var wanted := ContentDB.localized(question.options[int(question.answer)])
		for node in _screen.find_children("*", "Button", true, false):
			if (node as Button).text == wanted:
				(node as Button).pressed.emit()
				break
		await get_tree().process_frame
	assert_true(AcademyProgress.load_saved().theory_passed(), "the certificate and the licence path see the pass")


func test_the_encyclopedia_browses_by_group_and_finds_by_search() -> void:
	_screen.open()
	await get_tree().process_frame
	await _press("SignBookHome")
	await _press("Group_warning")
	var tiles := _screen.find_children("Sign_*", "Button", true, false)
	assert_eq(tiles.size(), TheoryLessons.entries("warning").size(), "a tile for every warning sign")
	(tiles[0] as Button).pressed.emit()
	await get_tree().process_frame
	var first_meaning := (_find("SignMeaning") as Label).text
	assert_eq(first_meaning, ContentDB.localized(TheoryLessons.entries("warning")[0].meaning))
	await _press("SignNext")
	assert_eq((_find("SignMeaning") as Label).text, ContentDB.localized(TheoryLessons.entries("warning")[1].meaning), "next sign in the group")
	_screen.go_back()
	await get_tree().process_frame
	_screen.go_back()
	await get_tree().process_frame
	var search := _find("SignSearch") as LineEdit
	search.text = "جسر"
	search.text_changed.emit(search.text)
	await get_tree().process_frame
	assert_false((_find("SignGroups") as Control).visible, "the groups make way for the results")
	assert_not_null(_find("Sign_guide_61"), "the bridge sign is found")
	await _press("Sign_guide_61")
	assert_eq((_find("SignMeaning") as Label).text, ContentDB.localized(TheoryLessons.entry("guide_61").meaning))
	_screen.go_back()
	await get_tree().process_frame
	assert_not_null(_find("Sign_guide_61"), "back from a sign keeps the search and its results")


func test_the_drivers_guide_sign_gallery_opens_the_encyclopedia() -> void:
	_screen.open_page(_screen._page_signs)
	await get_tree().process_frame
	assert_not_null(_find("SignSearch"))
