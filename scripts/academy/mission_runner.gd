class_name MissionRunner
extends RefCounted
## مهمة عملية: خطوات يُتمّها اللاعب واحدة بعد أخرى، والمدرّب يقول نص الخطوة الحالية.
## منطق خالص: الجلسة تعطيه «حقائق» عن السيارة كل لحظة (step)، وهو يقرر متى تمّت الخطوة.
##
## شرط الخطوة: {"key": ...} مع واحد من: is (يساوي)، min، max، gain (زاد بهذا المقدار منذ بدأت الخطوة).
## hold_s: الشروط تبقى صحيحة هذه المدة. reset_on: حقائق عددية إن زادت تبدأ الخطوة من جديد.
## وللتحديات: time_limit_s (زمن الخطوة) و fail (شروط إن صحّ أحدها فشلت المحاولة). الفشل يُبلَّغ بإشارة failed
## وتتوقف المهمة حتى تُعاد من أولها (restart).

signal step_changed(index: int)
signal step_restarted(index: int)
signal completed
## فشلت المحاولة: reason هو "time" أو مفتاح الحقيقة التي خالفها اللاعب.
signal failed(reason: String)

var mission: Dictionary = {}
var index := 0
var done := false
## فشلت المحاولة وتنتظر الإعادة.
var has_failed := false

var _base: Dictionary = {}
var _held := 0.0
var _step_time := 0.0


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
	_step_time = 0.0
	has_failed = false
	step_changed.emit(index)


## ما بقي من زمن الخطوة الحالية بالثواني، أو -1 إن لم يكن لها زمن.
func time_left() -> float:
	var limit := float(current().get("time_limit_s", 0.0))
	return maxf(limit - _step_time, 0.0) if limit > 0.0 else -1.0


func step(delta: float, facts: Dictionary) -> void:
	if done or has_failed or steps().is_empty():
		return
	if _base.is_empty():
		_base = facts.duplicate()
	var now := current()
	_step_time += delta
	for condition: Dictionary in now.get("fail", []):
		if holds(condition, facts, _base):
			_fail(str(condition.get("key", "")))
			return
	if float(now.get("time_limit_s", 0.0)) > 0.0 and _step_time > float(now.time_limit_s):
		_fail("time")
		return
	for key: String in now.get("reset_on", []):
		if float(facts.get(key, 0.0)) > float(_base.get(key, 0.0)):
			# أخطأ في أثناء الخطوة: تبدأ من جديد من هنا.
			_base = facts.duplicate()
			_held = 0.0
			step_restarted.emit(index)
			return
	var met := true
	for condition: Dictionary in now.get("all", []):
		met = met and holds(condition, facts, _base)
	_held = _held + delta if met else 0.0
	if met and _held >= float(now.get("hold_s", 0.0)):
		index += 1
		_base = facts.duplicate()
		_held = 0.0
		_step_time = 0.0
		if index >= steps().size():
			done = true
			completed.emit()
		else:
			step_changed.emit(index)


func _fail(reason: String) -> void:
	has_failed = true
	failed.emit(reason)


## هل يصحّ الشرط على هذه الحقائق؟ base: الحقائق حين بدأت الخطوة (يُقاس عليها gain).
static func holds(condition: Dictionary, facts: Dictionary, base: Dictionary = {}) -> bool:
	var key := str(condition.get("key", ""))
	var value: Variant = facts.get(key)
	if condition.has("is"):
		var wanted: Variant = condition["is"]
		if wanted is bool:
			# حقيقة غائبة لا تحقق شرطاً (ولا تُحوَّل: bool(null) خطأ).
			return value != null and bool(value) == wanted
		if wanted is String:
			return str(value) == wanted
		return value != null and is_equal_approx(float(value), float(wanted))
	if value == null:
		return false
	if condition.has("gain"):
		return float(value) - float(base.get(key, 0.0)) >= float(condition["gain"])
	if condition.has("min") and float(value) < float(condition["min"]):
		return false
	if condition.has("max") and float(value) > float(condition["max"]):
		return false
	return condition.has("min") or condition.has("max")
