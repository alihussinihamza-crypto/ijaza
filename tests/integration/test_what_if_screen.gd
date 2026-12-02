extends GutTest
## «ماذا تفعل لو؟» على الشاشة: من الأكاديمية إلى الجولة، الاختيار والعدّ التنازلي والشرح، ثم النتيجة.

const MENU_SCENE := "res://scenes/ui/boot_screen.tscn"
const RECORD := "user://test_what_if_record.json"
const PROGRESS := "user://test_what_if_academy.json"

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


func _all_text(node: Node) -> String:
	var words := ""
	if node is Label:
		words += tr((node as Label).text) + "\n"
	elif node is Button:
		words += (node as Button).text + "\n"
	for child in node.get_children():
		words += _all_text(child)
	return words


func test_a_round_is_played_from_the_academy_to_its_result() -> void:
	_screen.open()
	(_find("WhatIf") as Button).pressed.emit()
	assert_string_contains(_all_text(_screen), tr("WHATIF_NOTE"), "the page says the advice does not replace an instructor")
	(_find("WhatIfStart") as Button).pressed.emit()
	var pages := _screen.whatif
	var round := pages.session
	assert_true(pages.live, "the clock runs while the situation is on screen")
	assert_string_contains(_all_text(_screen), str(round.current().situation.ar))
	var start := Economy.open().balance()
	# الموقف الأول: التصرف الصحيح بزرّه.
	var first := round.current()
	(_find("WhatIfOption%d" % int(first.answer)) as Button).pressed.emit()
	assert_true(round.answered())
	var words := _all_text(_screen)
	assert_string_contains(words, tr("QUIZ_RIGHT"))
	assert_string_contains(words, str(first.explanation.ar), "the one-line explanation")
	assert_true((_find("WhatIfOption%d" % ((int(first.answer) + 1) % 3)) as Button).disabled, "no second choice")
	assert_eq(Economy.open().balance(), start + int(ContentDB.get_doc("economy").rewards.what_if_iqd), "a right action pays once")
	var left := round.left
	pages.process(5.0)
	assert_eq(round.left, left, "the clock stands still while the explanation is read")
	(_find("WhatIfNext") as Button).pressed.emit()
	assert_eq(round.index, 1)
	# الموقف الثاني: يمرّ الوقت دون اختيار.
	pages.process(round.seconds - 2.0)
	assert_false(round.answered())
	assert_eq((pages._clock as Label).text, "2")
	pages.process(2.5)
	assert_true(round.answered())
	assert_string_contains(_all_text(_screen), tr("WHATIF_TIME_UP"))
	(_find("WhatIfNext") as Button).pressed.emit()
	# الثالث: تصرف خاطئ.
	var third := round.current()
	(_find("WhatIfOption%d" % ((int(third.answer) + 1) % 3)) as Button).pressed.emit()
	assert_string_contains(_all_text(_screen), tr("QUIZ_WRONG"))
	(_find("WhatIfNext") as Button).pressed.emit()
	while not round.finished():
		pages.choose(int(round.current().answer))
		pages.advance()
	assert_false(pages.live, "the result page has no clock")
	words = _all_text(_screen)
	assert_string_contains(words, tr("QUIZ_RESULT") % [round.total() - 2, round.total()])
	assert_string_contains(words, str(third.explanation.ar), "what was missed is listed to read at leisure")
	assert_not_null(_find("WhatIfAgain"))


func test_leaving_the_page_stops_the_clock() -> void:
	_screen.open_named("what_if")
	_screen.whatif.begin(4)
	var round := _screen.whatif.session
	_menu.go_back()
	assert_false(_screen.visible)
	_screen.whatif.process(round.seconds * 2.0)
	assert_false(round.answered(), "no time passes on a page that is not shown")


func test_a_right_action_is_rewarded_once_only() -> void:
	_screen.open_named("what_if")
	var pages := _screen.whatif
	pages.begin(9)
	var id := str(pages.session.current().id)
	pages.choose(int(pages.session.current().answer))
	var balance := Economy.open().balance()
	# الموقف نفسه في جولة لاحقة لا يدفع ثانية.
	assert_eq(_screen.reward("what_if", id), 0)
	assert_eq(Economy.open().balance(), balance)
