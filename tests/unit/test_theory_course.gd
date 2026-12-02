extends GutTest
## الدورة النظرية الرسمية: كل سؤال في دليل مديرية المرور العامة موجود بجوابه كما في الدليل، ومشروح، وفي فصل.

func _doc() -> Dictionary:
	return ContentDB.get_doc("theory_guide")


func test_every_question_of_the_guide_is_there_once() -> void:
	var records: Array = _doc().get("questions", [])
	assert_eq(records.size(), 431, "281 general and 150 picture questions in the guide")
	var seen := {}
	for record: Dictionary in records:
		assert_false(seen.has(record.id), "no question twice: %s" % record.id)
		seen[record.id] = true
	for n in range(1, 282):
		assert_true(seen.has("g%d" % n), "general question %d" % n)
	for n in range(1, 151):
		assert_true(seen.has("s%d" % n), "picture question %d" % n)


func test_each_question_has_three_options_a_marked_answer_an_explanation_and_a_chapter() -> void:
	var chapters := {}
	for entry: Dictionary in TheoryCourse.chapters():
		chapters[entry.id] = true
		assert_ne(ContentDB.localized(entry.get("intro", "")), "", "the officer introduces chapter %s" % entry.id)
	for record: Dictionary in TheoryCourse.records():
		assert_eq((record.options as Array).size(), 3, str(record.id))
		assert_between(int(record.answer), 0, 2, str(record.id))
		assert_gt(str(record.explain).length(), 20, "explained: %s" % record.id)
		assert_true(chapters.has(record.chapter), "%s in a known chapter" % record.id)


func test_pictures_are_our_own_drawings_and_exist() -> void:
	var drawn := 0
	for record: Dictionary in TheoryCourse.records():
		if record.get("art") == null:
			continue
		drawn += 1
		assert_true(str(record.art).begins_with("sign_"), "our own drawing, not the guide's picture: %s" % record.id)
		assert_true(ResourceLoader.exists("res://assets/theory/" + str(record.art)), str(record.art))
	assert_gt(drawn, 120, "almost every picture question has its picture")


func test_the_pass_mark_is_the_guides() -> void:
	# الدليل، السؤال 24: درجة النجاح في الاختبار النظري 80%.
	var q24: Dictionary = TheoryCourse.records().filter(func(r: Dictionary) -> bool: return r.id == "g24")[0]
	assert_eq(str(q24.options[int(q24.answer)]), "80%")
	assert_eq(TheoryCourse.pass_percent(), 80.0)


func test_practice_starts_with_what_is_not_yet_mastered() -> void:
	var chapter_id := str(TheoryCourse.chapters()[0].id)
	var records := TheoryCourse.records(chapter_id)
	var mastered := {}
	for record: Dictionary in records.slice(0, records.size() - 3):
		mastered[record.id] = true
	var quiz := TheoryCourse.practice(chapter_id, mastered, 7)
	var fresh := 0
	for question: Dictionary in quiz.questions:
		if not mastered.has(question.id):
			fresh += 1
	assert_eq(fresh, 3, "the three unmastered questions are all in the round")
	assert_eq(quiz.total(), mini(records.size(), int(_doc().practice.questions)))


func test_the_exam_draws_from_every_chapter_and_marks_like_the_guide() -> void:
	var quiz := TheoryCourse.exam(11)
	assert_eq(quiz.total(), int(TheoryCourse.exam_config().questions))
	var chapters := {}
	for question: Dictionary in quiz.questions:
		chapters[question.chapter] = true
	assert_gt(chapters.size(), TheoryCourse.chapters().size() - 3, "questions from (almost) every chapter")
	var question: Dictionary = quiz.current()
	assert_true(quiz.answer(int(question.answer)), "the guide's marked answer counts as right")
