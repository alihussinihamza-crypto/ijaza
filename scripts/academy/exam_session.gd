class_name ExamSession
extends RefCounted
## مرحلة من الاختبار العملي التدريبي: الفاحص يقول المهمة الحالية فقط، ويقيّم بصمت على ورقة.
## منطق خالص: الجلسة تعطيه الحقائق كل خطوة (step) والمخالفات حين تقع (record_violation)،
## وهو يحفظ ما يلزم لملء الورقة في النهاية (result). المراحل وبنودها وأوزانها من data/exam.json:
## اختبار من تصميم اللعبة، لا الاختبار الرسمي.
##
## أنواع البنود: check (حقيقة تُقرأ حين تنتهي مهمة)، task (المهمة أُنجزت في وقتها)،
## count (خصم لكل مرة زادت فيها حقيقة، و fail_at ينهي الاختبار فوراً)، violations (خصم لكل مخالفة، والجسيمة تنهيه).

signal task_changed(index: int)
signal finished

const TASK_DONE := "done"
const TASK_TIMEOUT := "timeout"
const FAIL_VIOLATION := "violation"
## سبب رسوب على مستوى الاختبار كله: مهمات كثيرة لم تُنجز.
const FAIL_TASKS := "tasks"

var stage: Dictionary = {}
var index := 0
var done := false
## سبب الرسوب الفوري: فارغ، أو "violation"، أو معرّف بند العدّ الذي بلغ حدّه.
var failed_at_once := ""
var task_results: Dictionary = {}
var checks: Dictionary = {}
## المخالفات كما وقعت: [{rule, grave}].
var violations: Array = []

var _start: Dictionary = {}
var _last: Dictionary = {}
var _base: Dictionary = {}
var _held := 0.0
var _task_time := 0.0


func _init(stage_config: Dictionary = {}) -> void:
	stage = stage_config


## مرحلة الاختبار ذات هذا المعرّف من data/exam.json، أو قاموس فارغ.
static func stage_config(stage_id: String) -> Dictionary:
	for entry: Dictionary in ContentDB.get_doc("exam").get("stages", []):
		if entry.get("id") == stage_id:
			return entry
	return {}


func tasks() -> Array:
	return stage.get("tasks", [])


func current() -> Dictionary:
	return tasks()[index] if index < tasks().size() else {}


## ما بقي من زمن المهمة الحالية بالثواني، أو -1 إن لم يكن لها زمن.
func time_left() -> float:
	var limit := float(current().get("time_limit_s", 0.0))
	return maxf(limit - _task_time, 0.0) if limit > 0.0 else -1.0


func step(delta: float, facts: Dictionary) -> void:
	if done or tasks().is_empty():
		return
	if _start.is_empty():
		_start = facts.duplicate()
		_base = facts.duplicate()
	_last = facts
	for item: Dictionary in stage.get("items", []):
		if item.get("kind") == "count" and item.has("fail_at") and _gain(str(item.key)) >= float(item.fail_at):
			_end(str(item.id))
			return
	var now := current()
	var met := true
	for condition: Dictionary in now.get("all", []):
		met = met and MissionRunner.holds(condition, facts, _base)
	_held = _held + delta if met else 0.0
	_task_time += delta
	if met and _held >= float(now.get("hold_s", 0.0)):
		_close_task(TASK_DONE)
	elif float(now.get("time_limit_s", 0.0)) > 0.0 and _task_time > float(now.time_limit_s):
		# انتهى وقت المهمة: الفاحص ينتقل إلى التالية، والبند يخسر درجته.
		_close_task(TASK_TIMEOUT)


## مخالفة وقعت في أثناء المرحلة. الجسيمة تنهي الاختبار فوراً.
func record_violation(rule_id: String, grave: bool) -> void:
	if done:
		return
	violations.append({"rule": rule_id, "grave": grave})
	if grave:
		_end(FAIL_VIOLATION)


func _close_task(outcome: String) -> void:
	var task_id := str(current().get("id", ""))
	task_results[task_id] = outcome
	for item: Dictionary in stage.get("items", []):
		if item.get("kind") == "check" and item.get("after") == task_id:
			checks[item.id] = MissionRunner.holds(item, _last, _base)
	index += 1
	_base = _last.duplicate()
	_held = 0.0
	_task_time = 0.0
	if index >= tasks().size():
		_end("")
	else:
		task_changed.emit(index)


func _end(reason: String) -> void:
	failed_at_once = reason
	done = true
	finished.emit()


func _gain(key: String) -> float:
	return float(_last.get(key, 0.0)) - float(_start.get(key, 0.0))


## صفوف ورقة التقييم لهذه المرحلة: [{id, kind, weight, earned, count}] بترتيب الملف.
func rows() -> Array:
	var result: Array = []
	for item: Dictionary in stage.get("items", []):
		var weight := float(item.get("weight", 0.0))
		var earned := 0.0
		var count := 0
		match str(item.get("kind", "")):
			"check":
				earned = weight if bool(checks.get(item.id, false)) else 0.0
			"task":
				earned = weight if task_results.get(item.get("task", "")) == TASK_DONE else 0.0
			"count":
				count = roundi(_gain(str(item.key)))
				earned = maxf(weight - count * float(item.get("penalty", 0.0)), 0.0)
			"violations":
				count = violations.size()
				earned = maxf(weight - count * float(item.get("penalty", 0.0)), 0.0)
		result.append({"id": str(item.id), "kind": str(item.get("kind", "")), "weight": weight, "earned": earned, "count": count})
	return result


## نتيجة المرحلة كما تُحفظ وتُعرض: الصفوف، المجموع، المخالفات، وسبب الرسوب الفوري إن وقع.
func result() -> Dictionary:
	var earned := 0.0
	var weight := 0.0
	var sheet := rows()
	for line: Dictionary in sheet:
		earned += float(line.earned)
		weight += float(line.weight)
	return {"stage": str(stage.get("id", "")), "rows": sheet, "earned": earned, "weight": weight,
		"violations": violations.duplicate(true), "failed": failed_at_once, "missed": missed_tasks()}


## مهمات لم تُنجز: انتهى وقتها، أو لم يبلغها الاختبار.
func missed_tasks() -> int:
	var missed := 0
	for task: Dictionary in tasks():
		missed += 0 if task_results.get(task.get("id", "")) == TASK_DONE else 1
	return missed


## نتيجة الاختبار كله من نتائج مراحله: النسبة، وهل نجح. النجاح: النسبة تبلغ الحد، ولا رسوب فوري في أي مرحلة،
## وما فات من المهمات لا يزيد على max_missed (من يقف مكانه لا يرتكب خطأ، ولا ينجح).
static func overall(stage_results: Array, pass_percent: float, all_stages: Array = ContentDB.get_doc("exam").get("stages", []),
		max_missed: int = int(ContentDB.get_doc("exam").get("max_missed_tasks", 0))) -> Dictionary:
	var earned := 0.0
	var weight := 0.0
	var failed := ""
	var missed := 0
	for entry: Dictionary in stage_results:
		earned += float(entry.get("earned", 0.0))
		weight += float(entry.get("weight", 0.0))
		missed += int(entry.get("missed", 0))
		if failed.is_empty():
			failed = str(entry.get("failed", ""))
	# مرحلة لم تُقَد (رسوب فوري قبلها) تدخل بوزنها كاملاً ودرجتها صفراً.
	for config: Dictionary in all_stages:
		var taken := false
		for entry: Dictionary in stage_results:
			taken = taken or entry.get("stage") == config.get("id")
		if not taken:
			for item: Dictionary in config.get("items", []):
				weight += float(item.get("weight", 0.0))
	var percent := earned * 100.0 / maxf(weight, 1.0)
	if failed.is_empty() and missed > max_missed:
		failed = FAIL_TASKS
	return {"earned": earned, "weight": weight, "percent": percent, "failed": failed, "missed": missed,
		"passed": failed.is_empty() and percent >= pass_percent}
