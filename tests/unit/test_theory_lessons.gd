extends GutTest
## دروس الدورة النظرية وموسوعة العلامات (القراران 200 و 201): لا سؤال في الاختبار لم يُدرَّس، ولا رسم في الدليل
## غائب عن الموسوعة، ولا مبلغ ولا مادة ولا ذكر لقانون في نص الشرائح.

const PROGRESS := "user://test_theory_lessons_academy.json"

var _saved_path := ""


func before_all() -> void:
	_saved_path = AcademyProgress.save_path
	AcademyProgress.save_path = PROGRESS


func before_each() -> void:
	if FileAccess.file_exists(PROGRESS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PROGRESS))


func after_all() -> void:
	if FileAccess.file_exists(PROGRESS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PROGRESS))
	AcademyProgress.save_path = _saved_path


func _slides() -> Array:
	var all: Array = []
	for lesson: Dictionary in TheoryLessons.all_lessons():
		all.append_array(lesson.slides)
	return all


## نص الشريحة كما يُقرأ على الشاشة: النص و«تذكّر» وتعليقات الرسوم والنقاط.
func _words(slide: Dictionary) -> String:
	var parts: Array = [ContentDB.localized(slide.get("text", "")), ContentDB.localized(slide.get("remember", ""))]
	for item: Dictionary in slide.get("art", []):
		parts.append(ContentDB.localized(item.caption))
	for point: Dictionary in slide.get("points", []):
		parts.append(ContentDB.localized(point.key))
		parts.append(ContentDB.localized(point.get("text", "")))
	return " ".join(parts)


# --- التغطية ---------------------------------------------------------------------

func test_every_guide_question_is_taught_by_some_slide() -> void:
	var covered := TheoryLessons.covered_questions()
	var missing: Array = []
	for record: Dictionary in TheoryCourse.records():
		if not covered.has(str(record.id)):
			missing.append(record.id)
	assert_eq(missing, [], "every exam question's topic is in a lesson")
	assert_eq(covered.size(), TheoryCourse.records().size(), "and slides name no question that is not in the guide")


func test_a_slide_shows_what_it_claims_to_teach() -> void:
	# كل سؤال تذكره الشريحة له على الشاشة سطره («تذكّر»، أو تعليق رسمه، أو نقطة).
	var keys := {}
	for record: Dictionary in TheoryCourse.records():
		keys[str(record.id)] = str(record.key)
	for slide: Dictionary in _slides():
		var words := _words(slide)
		for id: Variant in slide.covers:
			assert_true(words.contains(keys[str(id)]), "%s shows the key line of %s" % [slide.id, id])


func test_the_drawing_of_a_picture_question_is_on_the_slide_that_teaches_it() -> void:
	var art := {}
	for record: Dictionary in TheoryCourse.records():
		if record.get("art") != null:
			art[str(record.id)] = "theory/" + str(record.art)
	for slide: Dictionary in _slides():
		var shown := {}
		for item: Dictionary in slide.get("art", []):
			shown[str(item.image)] = true
		for point: Dictionary in slide.get("points", []):
			shown[str(point.get("image", ""))] = true
		for id: Variant in slide.covers:
			if art.has(str(id)):
				assert_true(shown.has(art[str(id)]), "%s shows the drawing of %s" % [slide.id, id])


func test_every_chapter_of_the_guide_has_lessons_in_its_order() -> void:
	var ids := {}
	for entry: Dictionary in TheoryCourse.chapters():
		var lessons := TheoryLessons.lessons(str(entry.id))
		assert_eq(lessons.size(), (entry.sections as Array).size(), "a lesson per section of %s" % entry.id)
		for index in lessons.size():
			assert_eq(ContentDB.localized(lessons[index].title), ContentDB.localized(entry.sections[index].title))
			assert_false(ids.has(lessons[index].id), "lesson ids are unique")
			ids[lessons[index].id] = true
			assert_false((lessons[index].slides as Array).is_empty(), str(lessons[index].id))


func test_slides_are_short_enough_to_read_without_scrolling() -> void:
	for slide: Dictionary in _slides():
		assert_has(["text", "points", "pictures"], slide.kind, str(slide.id))
		assert_has(["talk", "point", "wave", "idle", "write"], slide.motion, str(slide.id))
		if slide.kind == "text":
			assert_lt(ContentDB.localized(slide.text).length(), 340, str(slide.id))
			assert_lte((slide.get("art", []) as Array).size(), 2, str(slide.id))
		else:
			assert_between((slide.points as Array).size(), 1, 2, str(slide.id))


func test_lesson_text_states_no_fine_amount_article_or_law() -> void:
	# المبالغ والمواد وما يقوله القانون حين يخالف الدليل في بطاقة السؤال وحدها (زر «الشرح الكامل»).
	var amount := RegEx.create_from_string("\\d{1,3},\\d{3}")
	for slide: Dictionary in _slides():
		var words := _words(slide)
		for word in ["دينار", "المادة", "IQD", "dinar", "قانون المرور رقم"]:
			assert_false(words.contains(word), "%s: '%s' belongs in the legal records, not in a lesson" % [slide.id, word])
		assert_null(amount.search(words), "%s states no amount" % slide.id)


func test_a_point_cut_short_of_its_law_note_links_to_the_full_card() -> void:
	var linked := 0
	for slide: Dictionary in _slides():
		for point: Dictionary in slide.get("points", []):
			if point.has("more"):
				linked += 1
				assert_has(slide.covers, point.more)
	assert_gt(linked, 10, "the guide's fine questions keep their full explanation one tap away")


# --- الموسوعة ---------------------------------------------------------------------

func test_every_drawing_of_the_guide_and_every_game_sign_is_in_the_encyclopedia() -> void:
	var images := {}
	for item: Dictionary in TheoryLessons.entries():
		images[str(item.image)] = item
		assert_true(ResourceLoader.exists("res://assets/" + str(item.image)), str(item.image))
	for record: Dictionary in TheoryCourse.records():
		if record.get("art") != null:
			assert_true(images.has("theory/" + str(record.art)), "drawing of %s" % record.id)
	for sign: Dictionary in ContentDB.get_records("signs"):
		assert_true(images.has(str(sign.image)), "game sign %s" % sign.id)


func test_every_entry_has_a_known_group_a_name_and_a_meaning() -> void:
	var groups := {}
	for group: Dictionary in TheoryLessons.groups():
		groups[str(group.id)] = true
		assert_ne(ContentDB.localized(group.intro), "", str(group.id))
	var ids := {}
	for item: Dictionary in TheoryLessons.entries():
		assert_true(groups.has(str(item.group)), str(item.id))
		assert_false(ids.has(item.id), "unique: %s" % item.id)
		ids[item.id] = true
		assert_ne(ContentDB.localized(item.name), "", str(item.id))
		assert_ne(ContentDB.localized(item.meaning), "", str(item.id))
		assert_has(["guide", "game"], item.source)
		for question_id: Variant in item.get("questions", []):
			assert_false(TheoryCourse.records().filter(func(r: Dictionary) -> bool: return r.id == question_id).is_empty(), str(question_id))
	for wanted in ["warning", "priority", "prohibitory", "mandatory", "info", "markings", "lights_officer"]:
		assert_false(TheoryLessons.entries(wanted).is_empty(), "the %s group has signs" % wanted)


func test_search_finds_a_sign_by_name_or_meaning_whatever_the_hamza() -> void:
	var bridge := TheoryLessons.search("جسر")
	assert_false(bridge.filter(func(item: Dictionary) -> bool: return item.id == "guide_61").is_empty(), "the bridge sign")
	# «اشارة» بلا همزة تجد «إشارة».
	assert_eq(TheoryLessons.search("اشارة ضوئية").size(), TheoryLessons.search("إشارة ضوئية").size())
	assert_false(TheoryLessons.search("اشارة ضوئية").is_empty())
	assert_eq(TheoryLessons.search("   "), [], "an empty search shows the groups, not everything")


# --- التقدّم ----------------------------------------------------------------------

func test_the_exam_opens_only_when_every_chapter_has_been_read() -> void:
	var progress := AcademyProgress.load_saved()
	assert_false(TheoryLessons.exam_unlocked(progress))
	assert_eq(TheoryLessons.chapters_left(progress.theory).size(), TheoryCourse.chapters().size())
	for lesson: Dictionary in TheoryLessons.all_lessons():
		progress.mark_theory_lesson(str(lesson.id))
	assert_true(TheoryLessons.all_read(progress.theory))
	assert_true(TheoryLessons.exam_unlocked(AcademyProgress.load_saved()), "saved")


func test_a_player_who_passed_the_exam_before_the_lessons_existed_is_not_locked_out() -> void:
	var progress := AcademyProgress.load_saved()
	progress.record_exam(28, 30, true)
	assert_true(TheoryLessons.exam_unlocked(progress))


func test_a_chapter_is_done_when_its_lessons_are_read_and_its_check_passed() -> void:
	var progress := AcademyProgress.load_saved()
	var chapter_id := str(TheoryCourse.chapters()[0].id)
	assert_eq(TheoryLessons.next_unread(progress.theory, chapter_id), 0)
	for lesson: Dictionary in TheoryLessons.lessons(chapter_id):
		progress.mark_theory_lesson(str(lesson.id))
	assert_true(TheoryLessons.chapter_read(progress.theory, chapter_id))
	assert_eq(TheoryLessons.next_unread(progress.theory, chapter_id), -1)
	assert_false(TheoryLessons.chapter_done(progress.theory, chapter_id), "the check questions are still to come")
	progress.theory["chapters"] = {chapter_id: {"score": 10, "total": 12, "percent": 83.3}}
	assert_true(TheoryLessons.chapter_done(progress.theory, chapter_id))
