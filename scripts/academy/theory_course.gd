class_name TheoryCourse
extends RefCounted
## الدورة النظرية الرسمية: كل أسئلة دليل الاختبار النظري (مديرية المرور العامة) بأجوبتها كما في الدليل،
## مقسومة على فصول يشرحها رجل المرور، مع شرح لكل سؤال. منطق خالص فوق data/theory_guide.json.
## السؤال هنا بصيغة QuizSession: type, text, options, answer, explanation, image.

const DOC := "theory_guide"


static func doc() -> Dictionary:
	return ContentDB.get_doc(DOC)


static func available() -> bool:
	return not (doc().get("questions", []) as Array).is_empty()


static func chapters() -> Array:
	return doc().get("chapters", [])


static func chapter(chapter_id: String) -> Dictionary:
	for entry: Dictionary in chapters():
		if str(entry.id) == chapter_id:
			return entry
	return {}


## أسئلة الدليل كما هي (السجلات الأصلية).
static func records(chapter_id: String = "") -> Array:
	var all: Array = doc().get("questions", [])
	if chapter_id.is_empty():
		return all
	return all.filter(func(record: Dictionary) -> bool: return str(record.chapter) == chapter_id)


## سجل من الدليل بصيغة سؤال تفهمه QuizSession وصفحات الأسئلة.
static func as_question(record: Dictionary) -> Dictionary:
	var question := {
		"id": str(record.id), "type": "mcq", "text": {"ar": str(record.q)},
		"options": (record.options as Array).map(func(option: String) -> Dictionary: return {"ar": option}),
		"answer": int(record.answer), "explanation": {"ar": str(record.get("explain", ""))},
		"key": str(record.get("key", "")), "chapter": str(record.chapter),
	}
	if record.get("art") != null and str(record.get("art", "")) != "":
		question["image"] = "theory/" + str(record.art)
	return question


## جولة تدريب على فصل: count سؤالاً، تبدأ بما لم يُتقَن بعد. mastered: معرّفات أُجيبت صحيحة.
static func practice(chapter_id: String, mastered: Dictionary = {}, seed_value: int = 0) -> QuizSession:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value if seed_value != 0 else int(Time.get_ticks_usec())
	var count := int(doc().get("practice", {}).get("questions", 12))
	var fresh: Array = []
	var known: Array = []
	for record: Dictionary in records(chapter_id):
		(known if mastered.has(str(record.id)) else fresh).append(record)
	QuizSession._shuffle(fresh, rng)
	QuizSession._shuffle(known, rng)
	var picked := (fresh + known).slice(0, count)
	QuizSession._shuffle(picked, rng)
	var session := QuizSession.new()
	session.questions = picked.map(as_question)
	return session


## الاختبار النظري التجريبي: أسئلة من الدليل كله، موزعة على الفصول بقدر أسئلة كل فصل.
static func exam(seed_value: int = 0) -> QuizSession:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value if seed_value != 0 else int(Time.get_ticks_usec())
	var count := int(exam_config().get("questions", 30))
	var all: Array = records()
	var picked: Array = []
	for entry: Dictionary in chapters():
		var pool: Array = records(str(entry.id))
		QuizSession._shuffle(pool, rng)
		var share := maxi(1, roundi(float(count) * pool.size() / maxf(all.size(), 1.0)))
		picked.append_array(pool.slice(0, share))
	QuizSession._shuffle(picked, rng)
	var session := QuizSession.new()
	session.questions = picked.slice(0, count).map(as_question)
	return session


static func exam_config() -> Dictionary:
	return doc().get("exam", {})


static func pass_percent() -> float:
	return float(exam_config().get("pass_percent", 80))
