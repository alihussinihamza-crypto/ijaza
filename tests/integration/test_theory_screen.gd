extends GutTest
## الدورة النظرية على الشاشة: من الأكاديمية إلى الفصل وبطاقاته، ثم التدريب بالأزرار، ثم الاختبار.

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


func test_the_academy_opens_on_the_course_and_a_chapter_shows_every_card() -> void:
	_screen.open()
	await get_tree().process_frame
	var course := _find("TheoryCourse") as Button
	assert_not_null(course, "the official course is in the academy")
	course.pressed.emit()
	await get_tree().process_frame
	var first := str(TheoryCourse.chapters()[0].id)
	(_find("Chapter_" + first) as Button).pressed.emit()
	await get_tree().process_frame
	var correct := 0
	for node in _screen.find_children("*", "Label", true, false):
		if (node as Label).text.begins_with("✔ "):
			correct += 1
	assert_eq(correct, TheoryCourse.records(first).size(), "one card with its answer per question of the chapter")


func test_practice_by_pressing_the_buttons_counts_and_explains() -> void:
	_screen.open_theory()
	await get_tree().process_frame
	var first := str(TheoryCourse.chapters()[0].id)
	(_find("Chapter_" + first) as Button).pressed.emit()
	await get_tree().process_frame
	(_find("Practice") as Button).pressed.emit()
	await get_tree().process_frame
	var pages := _screen.theory
	var rounds := 0
	while not pages._quiz.finished() and rounds < 40:
		rounds += 1
		var question: Dictionary = pages._quiz.current()
		var wanted := ContentDB.localized(question.options[int(question.answer)])
		var pressed := false
		for node in _screen.find_children("*", "Button", true, false):
			if (node as Button).text == wanted:
				(node as Button).pressed.emit()
				pressed = true
				break
		assert_true(pressed, "the right answer is on a button")
		await get_tree().process_frame
		(_find("Next") as Button).pressed.emit()
		await get_tree().process_frame
	assert_eq(pages._quiz.score(), pages._quiz.total())
	var saved := AcademyProgress.load_saved()
	assert_eq((saved.theory.get("mastered", {}) as Dictionary).size(), pages._quiz.total(), "what was answered right is remembered")


func test_passing_the_guide_exam_counts_as_the_theory_exam() -> void:
	_screen.open_page(_screen.theory.page_exam_intro)
	await get_tree().process_frame
	(_find("TheoryExamStart") as Button).pressed.emit()
	await get_tree().process_frame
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
