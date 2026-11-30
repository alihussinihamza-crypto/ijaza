class_name PreDriveChecklist
extends RefCounted
## فحص ما قبل الانطلاق: يسجّل ما فعله السائق قبل أول حركة وبأي ترتيب.
## الترتيب الصحيح كما في الملخص: ضبط المقعد والمرايا، الحزام، تشغيل المحرك،
## فحص أضواء التحذير، الإشارة، النظر في المرآة، تحرير فرامل اليد، ثم التحرك.

signal step_done(step: Step)
signal finished(result: Dictionary)

enum Step { ADJUST, SEATBELT, ENGINE, WARNING_LIGHTS, SIGNAL, MIRROR, HANDBRAKE }

const ORDER: Array[Step] = [
	Step.ADJUST, Step.SEATBELT, Step.ENGINE, Step.WARNING_LIGHTS,
	Step.SIGNAL, Step.MIRROR, Step.HANDBRAKE,
]

const LABEL_KEYS := {
	Step.ADJUST: "CHECK_ADJUST",
	Step.SEATBELT: "CHECK_SEATBELT",
	Step.ENGINE: "CHECK_ENGINE",
	Step.WARNING_LIGHTS: "CHECK_WARNING_LIGHTS",
	Step.SIGNAL: "CHECK_SIGNAL",
	Step.MIRROR: "CHECK_MIRROR",
	Step.HANDBRAKE: "CHECK_HANDBRAKE",
}

var is_finished := false
var result: Dictionary = {}

var _done_order: Array[Step] = []


func is_done(step: Step) -> bool:
	return _done_order.has(step)


## يسجّل خطوة. الخطوة المكررة وما يأتي بعد التحرك لا يُحتسب.
func mark(step: Step) -> void:
	if is_finished or is_done(step):
		return
	_done_order.append(step)
	step_done.emit(step)


## يتراجع عن خطوة (مثل فك الحزام أو إطفاء المحرك قبل التحرك).
func unmark(step: Step) -> void:
	if not is_finished:
		_done_order.erase(step)


## يُستدعى عند أول حركة للسيارة، فيُقفل الفحص ويُحسب الناتج.
func on_moved() -> Dictionary:
	if is_finished:
		return result
	is_finished = true
	var missed: Array[Step] = []
	for step in ORDER:
		if not is_done(step):
			missed.append(step)
	result = {
		"done": _done_order.size(),
		"total": ORDER.size(),
		"missed": missed,
		"out_of_order": _out_of_order(),
		"perfect": missed.is_empty() and _out_of_order().is_empty(),
	}
	finished.emit(result)
	return result


## الخطوات التي نُفّذت قبل خطوة كان يجب أن تسبقها.
func _out_of_order() -> Array[Step]:
	var late: Array[Step] = []
	var highest := -1
	for step in _done_order:
		var position := ORDER.find(step)
		if position < highest:
			late.append(step)
		else:
			highest = position
	return late
