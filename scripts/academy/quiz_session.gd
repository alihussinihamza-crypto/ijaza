class_name QuizSession
extends RefCounted
## جولة أسئلة: لوحدة واحدة أو اختبار تجريبي من كل الوحدات. منطق خالص.
## الأسئلة من data/questions.json، ومعها أسئلة «ما معنى هذه الشاخصة؟» تُولَّد من data/signs.json.
## السؤال: type (mcq / tf)، text أو text_key، options، answer (رقم الخيار أو صح/خطأ)، explanation، image.

const SIGN_QUESTION_KEY := "QUIZ_WHAT_SIGN"

var questions: Array = []
var answers: Array = []
var index := 0


## أسئلة وحدة: count سؤالاً مخلوطاً، منها أسئلة شواخص إن كانت الوحدة وحدتها.
static func for_unit(unit: Dictionary, seed_value: int = 0) -> QuizSession:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value if seed_value != 0 else int(Time.get_ticks_usec())
	var config: Dictionary = ContentDB.get_doc("academy")
	var count := int(config.get("quiz", {}).get("questions", 8))
	var number := int(unit.get("number", 0))
	var pool: Array = ContentDB.get_records("questions").filter(func(q: Dictionary) -> bool: return int(q.unit) == number)
	_shuffle(pool, rng)
	var session := QuizSession.new()
	if number == 3:
		var signs := sign_questions(rng)
		session.questions.append_array(signs.slice(0, int(config.get("sign_questions_per_quiz", 3))))
	session.questions.append_array(pool.slice(0, maxi(count - session.questions.size(), 0)))
	_shuffle(session.questions, rng)
	return session


## اختبار تجريبي: أسئلة من كل الوحدات ومن الشواخص.
static func mock_exam(seed_value: int = 0) -> QuizSession:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value if seed_value != 0 else int(Time.get_ticks_usec())
	var count := int(ContentDB.get_doc("academy").get("mock_exam", {}).get("questions", 20))
	var pool: Array = ContentDB.get_records("questions").duplicate()
	pool.append_array(sign_questions(rng))
	_shuffle(pool, rng)
	var session := QuizSession.new()
	session.questions = pool.slice(0, count)
	return session


## سؤال لكل شاخصة: اسمها الصحيح بين اسمين من الفئة نفسها.
static func sign_questions(rng: RandomNumberGenerator) -> Array:
	var signs: Array = ContentDB.get_records("signs")
	var made: Array = []
	for sign: Dictionary in signs:
		var others: Array = signs.filter(func(other: Dictionary) -> bool: return other.category == sign.category and other.id != sign.id)
		if others.size() < 2:
			others = signs.filter(func(other: Dictionary) -> bool: return other.id != sign.id)
		_shuffle(others, rng)
		var options: Array = [sign.name, others[0].name, others[1].name]
		var order: Array = [0, 1, 2]
		_shuffle(order, rng)
		made.append({
			"id": "sign_" + str(sign.id), "unit": 3, "type": "mcq", "text_key": SIGN_QUESTION_KEY, "image": sign.image,
			"options": order.map(func(slot: int) -> Variant: return options[slot]), "answer": order.find(0), "explanation": sign.meaning,
		})
	_shuffle(made, rng)
	return made


static func _shuffle(items: Array, rng: RandomNumberGenerator) -> void:
	for i in range(items.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var kept: Variant = items[i]
		items[i] = items[j]
		items[j] = kept


func total() -> int:
	return questions.size()


func current() -> Dictionary:
	return questions[index] if index < questions.size() else {}


func finished() -> bool:
	return index >= questions.size()


## يسجّل إجابة السؤال الحالي (رقم خيار، أو true/false) ويعيد هل هي صحيحة. لا ينتقل إلى التالي.
func answer(choice: Variant) -> bool:
	var question := current()
	if question.is_empty() or answers.size() > index:
		return false
	var right: bool
	if str(question.type) == "tf":
		right = bool(choice) == bool(question.answer)
	else:
		right = int(choice) == int(question.answer)
	answers.append({"choice": choice, "right": right})
	return right


func next() -> void:
	if answers.size() > index:
		index += 1


func score() -> int:
	return answers.filter(func(entry: Dictionary) -> bool: return entry.right).size()


func percent() -> float:
	return score() * 100.0 / maxf(total(), 1.0)
