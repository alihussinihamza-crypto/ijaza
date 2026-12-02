class_name QualityGovernor
extends Node
## حارس الأداء: يقيس الإطارات، وإن بقيت تحت الحد خفّف خياراً واحداً من خيارات الرسوم ثم قاس من جديد.
## لا يرفع شيئاً من نفسه، ويتوقف إن أطفأه اللاعب (graphics/auto_quality) أو غيّر الرسوم بيده.
## الأرقام وترتيب الخطوات في data/perf_budget.json تحت governor.

signal lowered(key: String)

const SETTING := "graphics/auto_quality"

var config: Dictionary = {}
## هل في المشهد مرايا؟ خلف القائمة لا مرايا: خطوة المرايا لا تخفّف شيئاً هناك فتُتخطّى (القرار 253).
var has_mirrors := true

var _wait := 0.0
var _time := 0.0
var _frames := 0
## الحارس نفسه يكتب الإعداد الآن: ذلك لا يُعدّ تغييراً من اللاعب.
var _lowering := false


func _init(settings: Dictionary = {}) -> void:
	config = settings if not settings.is_empty() else ContentDB.get_doc("perf_budget").get("governor", {})
	_wait = float(config.get("warmup_s", 4.0))
	# اللاعب اختار مستوى أو غيّر خياراً: المظلّلات تُترجم من جديد في الثواني التالية، وتلك ليست بطء اللعبة.
	# كان الحارس يقيسها فيخفّف التوهج فوق المستوى الذي اختاره اللاعب للتو، ويصير الزر «مخصصة» (القرار 253).
	GameSettings.changed.connect(_on_setting_changed)
	# بلا شاشة (الاختبارات) لا إطارات تُقاس، ولا يُمسّ إعداد محفوظ. الاختبار ينادي observe مباشرة.
	set_process(DisplayServer.get_name() != "headless")


func _process(delta: float) -> void:
	observe(delta)


## يسجّل إطاراً مدته delta. يعيد مفتاح الإعداد الذي خُفّف الآن، أو نصاً فارغاً.
func observe(delta: float) -> String:
	if not bool(GameSettings.value(SETTING)):
		return ""
	# إطار طويل جداً ليس أداءً: تحميل، أو عودة التطبيق من الخلفية.
	if delta > float(config.get("ignore_frame_over_s", 0.25)):
		_restart(float(config.get("settle_s", 2.0)))
		return ""
	if _wait > 0.0:
		_wait -= delta
		return ""
	_time += delta
	_frames += 1
	if _time < float(config.get("window_s", 3.0)):
		return ""
	var fps := _frames / _time
	_restart(0.0)
	if fps >= float(config.get("min_fps", 29.0)):
		return ""
	var step := next_step()
	if step.is_empty():
		return ""
	var key := str(step.get("key", ""))
	_lowering = true
	GameSettings.set_value(key, step.get("value"))
	_lowering = false
	# التغيير نفسه يكلّف إطارات (ترجمة مظلّل، إعادة بناء لوحة): لا يُقاس قبل أن يهدأ.
	_restart(float(config.get("settle_s", 2.0)))
	lowered.emit(key)
	return key


## أول خطوة في القائمة ما زالت تخفّف شيئاً. قاموس فارغ إن لم يبقَ ما يُخفَّف.
func next_step() -> Dictionary:
	for step: Dictionary in config.get("steps", []):
		if not has_mirrors and str(step.get("key", "")) == "graphics/mirrors":
			continue
		var current: Variant = GameSettings.value(str(step.get("key", "")))
		var target: Variant = step.get("value")
		if target is bool:
			if bool(current) and not bool(target):
				return step
		elif float(current) > float(target) + 0.001:
			return step
	return {}


func _on_setting_changed(key: String) -> void:
	if _lowering or not key.begins_with("graphics/"):
		return
	_restart(float(config.get("after_player_change_s", config.get("warmup_s", 4.0))))


func _restart(wait: float) -> void:
	_wait = wait
	_time = 0.0
	_frames = 0
