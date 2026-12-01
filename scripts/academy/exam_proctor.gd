class_name ExamProctor
extends Node
## الفاحص في جلسة القيادة: يغذّي مرحلة الاختبار العملي (ExamSession) بحقائق الجلسة وبالمخالفات حين تقع،
## وحين تنتهي المرحلة يحفظ نتيجتها في تقدّم اللاعب. يعيش تحت DrivingSession حين تُطلب مرحلة اختبار.
## المرحلة تُطلب بإعداد exam/stage يُقرأ مرة ويُمحى، كما تُطلب مهمات الأكاديمية.

signal task_changed(index: int)
## انتهت المرحلة. sheet: ورقة الاختبار الكاملة إن خُتم الاختبار بها، وإلا قاموس فارغ (بقيت مرحلة).
signal stage_finished(result: Dictionary, sheet: Dictionary)

const SETTING := "exam/stage"

var session: DrivingSession
var exam: ExamSession
## ورقة الاختبار بعد ختمه، وما دُفع مكافأةً للنجاح.
var sheet: Dictionary = {}
var paid := 0

var _seen := 0


## المرحلة المطلوبة (تُمحى بعد قراءتها)، أو نص فارغ.
## طلب لا يخص هذه الخريطة (بقي من جلسة انقطعت) يُمحى ولا يُنفَّذ.
static func requested(map_id: String) -> String:
	var stage_id := str(SaveSystem.get_setting(SETTING, ""))
	if not stage_id.is_empty():
		SaveSystem.set_setting(SETTING, "")
	return stage_id if str(ExamSession.stage_config(stage_id).get("map", "-")) == map_id else ""


func setup(driving_session: DrivingSession, stage_id: String) -> void:
	name = "ExamProctor"
	session = driving_session
	_begin(stage_id)
	if session.law != null:
		session.law.drive_ended.connect(_on_drive_ended)


## «أعد من البداية»: المرحلة تبدأ من مهمتها الأولى بورقة بيضاء.
func restart() -> void:
	if exam.done:
		return
	_begin(str(exam.stage.get("id", "")))
	task_changed.emit(0)


func _begin(stage_id: String) -> void:
	exam = ExamSession.new(ExamSession.stage_config(stage_id))
	exam.task_changed.connect(func(index: int) -> void: task_changed.emit(index))
	exam.finished.connect(_on_finished)
	_seen = 0


func _physics_process(delta: float) -> void:
	if exam.done:
		return
	var law := session.law
	if law != null:
		var detected := law.engine.detected
		# محرك القواعد يبدأ من جديد مع كل قيادة: قائمته أقصر مما رأينا.
		_seen = mini(_seen, detected.size())
		while _seen < detected.size() and not exam.done:
			exam.record_violation(detected[_seen], is_grave(detected[_seen]))
			_seen += 1
	# رجل المرور عند السيارة أو حادث قيد المعالجة: وقت المهمة يقف، والوقوف له لا يُحسب «وقوفاً على اليمين».
	var held := law != null and (law.stop.is_active() or not law.accident.is_empty())
	if not exam.done and not held:
		exam.step(delta, session.mission_facts())


## الجسيمة هنا ما تعدّه المحاسبة جسيماً (فئة serious_tier في السجل القانوني، أو قاعدة موسومة gravest):
## لا تعريف جديد من عندنا.
func is_grave(rule_id: String) -> bool:
	var law := session.law
	if law == null:
		return false
	var tier: Variant = law.violation_of(rule_id).get("tier")
	return bool(law.rule(rule_id).get("gravest", false)) \
		or (tier != null and str(tier) == str(law.enforcement.get("serious_tier", "-")))


## المحاسبة أنهت القيادة قبل أن تنتهي المرحلة (هروب، حجز، سحب إجازة، ترك موقع حادث): رسوب فوري.
## خروج اللاعب بنفسه ليس رسوباً: المرحلة تُترك بلا نتيجة ويعيدها متى شاء.
func _on_drive_ended(summary: Dictionary) -> void:
	if exam.done or str(summary.get("reason", "")) in [LawSession.REASON_EXIT, LawSession.REASON_RESTART]:
		return
	var cards: Array = summary.get("officer", [])
	exam.record_violation(str(cards.back().rule.get("id", "")) if not cards.is_empty() else "", true)


func _on_finished() -> void:
	var progress := AcademyProgress.load_saved()
	var result := exam.result()
	sheet = progress.record_practical_stage(result)
	if bool(sheet.get("passed", false)):
		paid = int(session.ledger.with_economy(func(economy: Economy) -> int: return economy.reward_once("practical_pass", "exam")))
	GameSettings.vibrate(60)
	stage_finished.emit(result, sheet)
