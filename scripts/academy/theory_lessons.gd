class_name TheoryLessons
extends RefCounted
## دروس الدورة النظرية وموسوعة العلامات المرورية: منطق خالص فوق data/theory_lessons.json (يولّده tools/make_theory_lessons.py).
## الفصل دروس، والدرس شرائح (text: شرح ورسوم و«تذكّر»، points: نقاط، pictures: رسوم بشرحها). كل شريحة تذكر أسئلة الدليل
## التي تدرّسها (covers). التقدّم في AcademyProgress.theory: read (الدروس المقروءة)، chapters (أحسن نتيجة أسئلة التحقق).
## القرار 200: الدروس أولاً، ثم أسئلة التحقق، والاختبار التجريبي بعد دروس الفصول كلها.

const DOC := "theory_lessons"


static func doc() -> Dictionary:
	return ContentDB.get_doc(DOC)


static func available() -> bool:
	return not (doc().get("chapters", []) as Array).is_empty()


# --- الدروس -----------------------------------------------------------------------

static func lessons(chapter_id: String) -> Array:
	for entry: Dictionary in doc().get("chapters", []):
		if str(entry.id) == chapter_id:
			return entry.get("lessons", [])
	return []


static func all_lessons() -> Array:
	var result: Array = []
	for entry: Dictionary in doc().get("chapters", []):
		result.append_array(entry.get("lessons", []))
	return result


static func slides(chapter_id: String, lesson_index: int) -> Array:
	var list := lessons(chapter_id)
	if lesson_index < 0 or lesson_index >= list.size():
		return []
	return list[lesson_index].get("slides", [])


static func is_read(theory: Dictionary, lesson_id: String) -> bool:
	return bool((theory.get("read", {}) as Dictionary).get(lesson_id, false))


static func read_count(theory: Dictionary, chapter_id: String) -> int:
	var count := 0
	for lesson: Dictionary in lessons(chapter_id):
		count += 1 if is_read(theory, str(lesson.id)) else 0
	return count


static func chapter_read(theory: Dictionary, chapter_id: String) -> bool:
	return read_count(theory, chapter_id) == lessons(chapter_id).size()


## أول درس لم يُقرأ في الفصل، أو -1 إن قُرئت كلها.
static func next_unread(theory: Dictionary, chapter_id: String) -> int:
	var list := lessons(chapter_id)
	for index in list.size():
		if not is_read(theory, str(list[index].id)):
			return index
	return -1


## الفصول التي بقيت فيها دروس لم تُقرأ، بترتيب الدورة.
static func chapters_left(theory: Dictionary) -> Array:
	var left: Array = []
	for entry: Dictionary in doc().get("chapters", []):
		if not chapter_read(theory, str(entry.id)):
			left.append(str(entry.id))
	return left


static func all_read(theory: Dictionary) -> bool:
	return chapters_left(theory).is_empty()


static func lessons_read_total(theory: Dictionary) -> int:
	var count := 0
	for lesson: Dictionary in all_lessons():
		count += 1 if is_read(theory, str(lesson.id)) else 0
	return count


## أسئلة التحقق في الفصل نجحت (أحسن نتيجة بنسبة التدريب في الدليل أو أكثر).
static func check_passed(theory: Dictionary, chapter_id: String) -> bool:
	var best: Dictionary = (theory.get("chapters", {}) as Dictionary).get(chapter_id, {})
	var needed := float(TheoryCourse.doc().get("practice", {}).get("pass_percent", 80))
	return not best.is_empty() and float(best.get("percent", 0.0)) >= needed


## الفصل تمّ: دروسه مقروءة وأسئلة التحقق فيه ناجحة.
static func chapter_done(theory: Dictionary, chapter_id: String) -> bool:
	return chapter_read(theory, chapter_id) and check_passed(theory, chapter_id)


## الاختبار التجريبي يُفتح بعد دروس الفصول كلها. من نجح فيه من قبل (نسخة أقدم بلا دروس) لا يُقفل عليه.
static func exam_unlocked(progress: AcademyProgress) -> bool:
	return not available() or all_read(progress.theory) or progress.theory_passed()


## أسئلة الدليل التي تدرّسها الدروس (للاختبارات: لا سؤال في الاختبار لم يُدرَّس).
static func covered_questions() -> Dictionary:
	var covered := {}
	for lesson: Dictionary in all_lessons():
		for slide: Dictionary in lesson.get("slides", []):
			for id: Variant in slide.get("covers", []):
				covered[str(id)] = true
	return covered


# --- موسوعة العلامات ------------------------------------------------------------------

static func groups() -> Array:
	return doc().get("encyclopedia", {}).get("groups", [])


static func group(group_id: String) -> Dictionary:
	for entry: Dictionary in groups():
		if str(entry.id) == group_id:
			return entry
	return {}


## علامات المجموعة ("" للموسوعة كلها): علامات الدليل أولاً ثم شواخص اللعبة.
static func entries(group_id: String = "") -> Array:
	var all: Array = doc().get("encyclopedia", {}).get("entries", [])
	if group_id.is_empty():
		return all
	return all.filter(func(entry: Dictionary) -> bool: return str(entry.group) == group_id)


static func entry(entry_id: String) -> Dictionary:
	for item: Dictionary in entries():
		if str(item.id) == entry_id:
			return item
	return {}


## بحث في الاسم والمعنى وما تفعله. الهمزات والتاء المربوطة والألف المقصورة والتشكيل لا تفرّق.
static func search(words: String) -> Array:
	var wanted := normalize(words)
	if wanted.is_empty():
		return []
	var found: Array = []
	var all := entries()
	var texts := _search_texts(all)
	for index in all.size():
		if (texts[index] as String).contains(wanted):
			found.append(all[index])
	return found


## نصوص الموسوعة مطبَّعة للبحث، بلغة العرض الحالية. كانت تُطبَّع كلها (184 علامة) مع كل حرف يُكتب.
static var _search_cache: Dictionary = {}


static func _search_texts(all: Array) -> PackedStringArray:
	var key := "%s/%d/%d" % [TranslationServer.get_locale().substr(0, 2), all.size(), hash(all)]
	if not _search_cache.has(key):
		var texts := PackedStringArray()
		for item: Dictionary in all:
			texts.append(normalize(" ".join([ContentDB.localized(item.get("name", "")), ContentDB.localized(item.get("meaning", "")),
				ContentDB.localized(item.get("action", ""))])))
		_search_cache.clear()
		_search_cache[key] = texts
	return _search_cache[key]


## الحروف العربية بأرقامها: لا حرف عربي في الكود.
static func normalize(text: String) -> String:
	var result := ""
	for character in text.strip_edges().to_lower():
		var code := character.unicode_at(0)
		if code >= 0x064B and code <= 0x0652 or code == 0x0640:
			continue  # التشكيل والتطويل
		if code in [0x0623, 0x0625, 0x0622]:
			code = 0x0627  # أ إ آ -> ا
		elif code == 0x0629:
			code = 0x0647  # ة -> ه
		elif code == 0x0649:
			code = 0x064A  # ى -> ي
		result += String.chr(code)
	return result
