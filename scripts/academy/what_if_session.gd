class_name WhatIfSession
extends RefCounted
## جولة «ماذا تفعل لو؟»: مواقف خطر مفاجئة، لكل موقف ثوانٍ معدودة يختار فيها اللاعب التصرف الصحيح.
## منطق خالص: الشاشة تنادي tick كل إطار، و answer حين يختار. من انتهى وقته أخطأ.
## المواقف والزمن وعدد مواقف الجولة من data/what_if.json.

## خيار لم يُختر: انتهى الوقت.
const TIMED_OUT := -1

var situations: Array = []
## ترتيب عرض خيارات كل موقف (أرقام الخيارات الأصلية مخلوطة): الجواب يُعرف بمعناه لا بموضعه.
var orders: Array = []
## لكل موقف أُجيب: {choice, right}.
var answers: Array = []
var index := 0
var seconds := 12.0
var left := 12.0


## جولة جديدة: count موقفاً مخلوطاً من الملف (كلها إن كان count صفراً).
static func start(seed_value: int = 0, count: int = -1) -> WhatIfSession:
	var config := ContentDB.get_doc("what_if")
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value if seed_value != 0 else int(Time.get_ticks_usec())
	var pool: Array = (config.get("records", []) as Array).duplicate()
	QuizSession._shuffle(pool, rng)
	var wanted := int(config.get("round", pool.size())) if count < 0 else count
	var session := WhatIfSession.new()
	session.situations = pool.slice(0, wanted) if wanted > 0 else pool
	session.seconds = float(config.get("seconds", 12.0))
	session.left = session.seconds
	for situation: Dictionary in session.situations:
		var order: Array = range((situation.get("options", []) as Array).size())
		QuizSession._shuffle(order, rng)
		session.orders.append(order)
	return session


func total() -> int:
	return situations.size()


func current() -> Dictionary:
	return situations[index] if index < situations.size() else {}


## أرقام خيارات الموقف الحالي بترتيب عرضها.
func order() -> Array:
	return orders[index] if index < orders.size() else []


func answered() -> bool:
	return answers.size() > index


func finished() -> bool:
	return index >= situations.size()


## يمرّ الوقت على الموقف الحالي. يعيد true في اللحظة التي ينتهي فيها الوقت (ويُسجَّل الموقف خطأً).
func tick(delta: float) -> bool:
	if finished() or answered():
		return false
	left = maxf(left - delta, 0.0)
	if left > 0.0:
		return false
	answers.append({"choice": TIMED_OUT, "right": false})
	return true


## يسجّل اختيار اللاعب (رقم الخيار الأصلي) ويعيد هل هو الصحيح. لا يُقبل اختيار ثانٍ ولا اختيار بعد الوقت.
func answer(choice: int) -> bool:
	if finished() or answered():
		return false
	var right := choice == int(current().get("answer", 0))
	answers.append({"choice": choice, "right": right})
	return right


func next() -> void:
	if answered():
		index += 1
		left = seconds


func score() -> int:
	return answers.filter(func(entry: Dictionary) -> bool: return entry.right).size()
