class_name MissionRunner
extends RefCounted
## مهمة عملية: خطوات يُتمّها اللاعب واحدة بعد أخرى، والمدرّب يقول نص الخطوة الحالية.
## منطق خالص: الجلسة تعطيه «حقائق» عن السيارة كل لحظة (step)، وهو يقرر متى تمّت الخطوة.
##
## شرط الخطوة: {"key": ...} مع واحد من: is (يساوي)، min، max، gain (زاد بهذا المقدار منذ بدأت الخطوة).
## hold_s: الشروط تبقى صحيحة هذه المدة. reset_on: حقائق عددية إن زادت تبدأ الخطوة من جديد.

signal step_changed(index: int)
signal step_restarted(index: int)
signal completed

var mission: Dictionary = {}
var index := 0
var done := false

var _base: Dictionary = {}
var _held := 0.0


func _init(record: Dictionary = {}) -> void:
	mission = record


func steps() -> Array:
	return mission.get("steps", [])


func current() -> Dictionary:
	return steps()[index] if index < steps().size() else {}


func progress() -> float:
	return float(index) / maxf(float(steps().size()), 1.0)


## يعود إلى الخطوة الأولى (اللاعب أعاد القيادة من البداية).
func restart() -> void:
	index = 0
	_base = {}
	_held = 0.0
	step_changed.emit(index)


func step(delta: float, facts: Dictionary) -> void:
	if done or steps().is_empty():
		return
	if _base.is_empty():
		_base = facts.duplicate()
	var now := current()
	for key: String in now.get("reset_on", []):
		if float(facts.get(key, 0.0)) > float(_base.get(key, 0.0)):
			# أخطأ في أثناء الخطوة: تبدأ من جديد من هنا.
			_base = facts.duplicate()
			_held = 0.0
			step_restarted.emit(index)
			return
	var holds := true
	for condition: Dictionary in now.get("all", []):
		holds = holds and _holds(condition, facts)
	_held = _held + delta if holds else 0.0
	if holds and _held >= float(now.get("hold_s", 0.0)):
		index += 1
		_base = facts.duplicate()
		_held = 0.0
		if index >= steps().size():
			done = true
			completed.emit()
		else:
			step_changed.emit(index)


func _holds(condition: Dictionary, facts: Dictionary) -> bool:
	var key := str(condition.get("key", ""))
	var value: Variant = facts.get(key)
	if condition.has("is"):
		var wanted: Variant = condition["is"]
		if wanted is bool:
			return bool(value) == wanted
		if wanted is String:
			return str(value) == wanted
		return value != null and is_equal_approx(float(value), float(wanted))
	if value == null:
		return false
	if condition.has("gain"):
		return float(value) - float(_base.get(key, 0.0)) >= float(condition["gain"])
	if condition.has("min") and float(value) < float(condition["min"]):
		return false
	if condition.has("max") and float(value) > float(condition["max"]):
		return false
	return condition.has("min") or condition.has("max")
