class_name DrivingSession
extends Node3D
## جلسة قيادة: تجمع الخريطة والسيارة والكاميرات والمرايا وواجهة القيادة،
## وتتابع فحص ما قبل الانطلاق والركن والأقماع.

signal toast(text: String)
signal checklist_changed
signal yard_changed
signal restarted
signal stuck_changed(stuck: bool)
signal mission_completed
## فشلت محاولة التحدي: reason هو "time" أو مفتاح الحقيقة التي خالفها اللاعب.
signal mission_failed(reason: String)

const MENU_SCENE := "res://scenes/ui/boot_screen.tscn"
const SKY := Color("a8cbe6")
const JUDGE_INTERVAL := 0.25
const MIN_CRASH_VIBRATION_MS := 60
## السيارة عالقة إذا طُلب منها التحرك ولم تتحرك هذه المدة، أو بقيت مقلوبة.
const STUCK_AFTER_S := 2.5
const RESCUE_CLEARANCE := 5.5
const MISSION_SETTING := "academy/mission"
## مكان البداية في خريطة المدينة (layout.places، القرار 303): يختاره اللاعب من القائمة، يُقرأ مرة ويُمحى.
const PLACE_SETTING := "game/place"
const OPEN_ACADEMY_SETTING := "academy/open_on_menu"
## الحقائق التي تبلّغها الجلسة لمهمات الأكاديمية (انظر mission_facts و MissionRunner).
const MISSION_FACTS: PackedStringArray = [
	"check_adjust", "check_warning_lights", "check_mirror", "light_card", "seatbelt", "engine", "handbrake", "selector", "lights",
	"indicator", "hazards", "speed_kmh", "stopped", "distance_m", "reversed_m", "parked_bay",
	"violations", "notes", "legal_crossings", "stops_at_minor", "signalled_turns", "checkpoints_passed",
	"wipers", "high_beam", "weather", "night",
	# المرحلة 6 (الاختبار العملي والتحديات): ما سُجّل في فحص ما قبل الانطلاق، وعدّادات القيادة.
	"check_belt", "check_signal", "check_handbrake", "check_in_order", "cones_knocked", "collisions", "accidents",
	"harsh_brakes", "harsh_accels", "fuel_ml", "elapsed_s",
	# ساحة التدريب (YardCourse): لفّات المسار المحيطي، خطوط التوقف، والبدء على المنحدر.
	"laps", "stop_lines_stopped", "stop_lines_run", "hill_starts", "rolled_back",
	# تعليمات الاختبار العملي (القرارات 181 إلى 183): الحركة الأولى، لمس الخط الأصفر، قياس البدء على الرمبة،
	# والانعطاف إلى الممر بالإشارة.
	"moved", "lines_touched", "hill_attempts", "hill_stop_s", "hill_rollback_m", "hill_stalls",
	"corridor_turns", "corridor_turns_unsignalled",
]
const STUCK_SPEED := 0.3
const STUCK_THROTTLE := 0.3
## آخر مواضع آمنة تُسجَّل كل نصف ثانية، وعند الإنقاذ تعود السيارة إلى أقدمها.
const SAFE_POSE_INTERVAL := 0.5
const SAFE_POSE_COUNT := 8
const SAFE_POSE_MIN_SPEED := 1.5

## معرّف الخريطة المحمَّلة (training_yard, residential...).
var map_id := "training_yard"
## الخريطة. الاسم yard باقٍ من المرحلة 1 حين كانت الساحة الخريطة الوحيدة.
var yard: DrivingWorld
var car: PlayerCar
var rig: CameraRig
var mirrors: MirrorSystem
var hud: DrivingHud
var audio: CarAudio
## محاسبة المخالفات. موجودة في خرائط الطرق فقط، وفارغة في ساحة التدريب.
var law: LawSession
var checklist := PreDriveChecklist.new()
## الإجازة مسحوبة واللاعب في الساحة ليستعيدها: الواجهة تعرض المطلوب منه.
var licence_goal := false
## معرّف الموقف الذي رُكنت فيه السيارة الآن، أو نص فارغ.
var parked_bay := ""

## صحيح حين تعلق السيارة (على حافة، أو مقلوبة) ويُعرض زر الإنقاذ.
var stuck := false

var _judge_timer := 0.0
var atmosphere: Atmosphere
## مهمة الأكاديمية الجارية، إن دخل اللاعب من درس. فارغة في القيادة الحرة.
var mission: MissionRunner
## دفتر هذه القيادة: المسافة والوقود والمقاطع النظيفة، ومنه حساب الاقتصاد عند نهايتها.
var ledger: DriveLedger
## الفاحص في الاختبار العملي، إن دخل اللاعب من شاشة الاختبار. فارغ في غيره.
var proctor: ExamProctor
## اللاعب فتح بطاقة ضوء تحذير وقرأها (تسأل عنه مهمة الوحدة الأولى).
var light_card_seen := false
var _adjusted_seen := false
var _mirror_seen := false
var _reversed_m := 0.0
var _collisions := 0
var _mission_restarts := 0
## نجوم المهمة التي أُنجزت الآن وما دُفع عنها: تعرضهما لوحة الختام.
var mission_stars := 0
var mission_reward := 0
var _hinted_handbrake := false
var _stuck_time := 0.0
var _safe_timer := 0.0
var _safe_poses: Array[Transform3D] = []


func _ready() -> void:
	_build_environment()
	map_id = GameSettings.map_id()
	# تحدٍّ يزيد زحام خريطته (ساعة الذروة) يبنيها بنسخة من تخطيطها بأعداد أكبر.
	var map_layout := DailyChallenges.scaled_layout(ContentDB.get_doc(map_id), str(SaveSystem.get_setting(MISSION_SETTING, "")))
	# الخريطة التي فيها شبكة قطع تُبنى طرقاً، وما عداها ساحة تدريب.
	yard = RoadMap.new() if map_layout.has("grid") else TrainingYard.new()
	if yard is RoadMap:
		(yard as RoadMap).place_id = str(SaveSystem.get_setting(PLACE_SETTING, ""))
	SaveSystem.set_setting(PLACE_SETTING, "")
	yard.setup(map_layout)
	add_child(yard)
	if yard.cones != null:
		yard.cones.cone_knocked.connect(_on_cone_knocked)
	if yard is RoadMap:
		(yard as RoadMap).pedestrian_endangered.connect(func() -> void: _warn("TOAST_PEDESTRIAN"))
		(yard as RoadMap).traffic_hit.connect(func() -> void: GameSettings.vibrate(150))

	# مهمة من الأكاديمية تُطلب مرة واحدة: تُقرأ ثم تُمحى، فالدخول التالي قيادة حرة.
	var mission_record := ContentDB.find_record("missions", str(SaveSystem.get_setting(MISSION_SETTING, "")))
	if mission_record.is_empty():
		# التحديات اليومية مهمات بالصيغة نفسها، وتُطلب بالإعداد نفسه.
		mission_record = DailyChallenges.find(str(SaveSystem.get_setting(MISSION_SETTING, "")))
	SaveSystem.set_setting(MISSION_SETTING, "")
	if str(mission_record.get("map", map_id)) != map_id:
		# طلب بقي من جلسة انقطعت قبل أن يُقرأ، واللاعب الآن على خريطة أخرى: لا يُنفَّذ.
		mission_record = {}
	if not mission_record.is_empty():
		mission = MissionRunner.new(mission_record)
		mission.completed.connect(_on_mission_completed)
		mission.step_restarted.connect(func(_index: int) -> void: _mission_restarts += 1)
		mission.failed.connect(func(reason: String) -> void:
			GameSettings.vibrate(120)
			mission_failed.emit(reason))

	# مرحلة من الاختبار العملي تُطلب بالطريقة نفسها.
	var exam_stage := ExamProctor.requested(map_id)
	if mission != null:
		exam_stage = ""

	# المهمة تُشرح على السيارة الأوتوماتيك (D و P في كلام المدرّب): تُقاد بها مهما كانت السيارة المختارة.
	# في القيادة الحرة يقود اللاعب سيارة يملكها (الكراج)، والمهمة تُقاد بسيارة المدرسة.
	var school_car := mission != null or not exam_stage.is_empty()
	var vehicle_id := Economy.open().usable(GameSettings.vehicle_id()) if not school_car else str(ContentDB.get_doc("vehicles").get("default_vehicle", ""))
	car = PlayerCar.create(ContentDB.find_record("vehicles", vehicle_id))
	add_child(car)
	ledger = DriveLedger.new()
	add_child(ledger)
	ledger.setup(self, vehicle_id, not school_car)
	car.global_transform = yard.spawn_pose
	car.crashed.connect(_on_crashed)
	car.bumped.connect(_on_bumped)
	yard.attach_player(car)
	if yard is TrainingYard and (yard as TrainingYard).course != null:
		(yard as TrainingYard).course.hill_attempt_finished.connect(_on_hill_attempt)

	if yard is RoadMap:
		law = LawSession.new()
		add_child(law)
		law.setup(self)
		law.toast.connect(func(text: String) -> void:
			# في الاختبار العملي الفاحص صامت: لا تنبيه ولا ملاحظة، إلا في حادث أو أمر توقف.
			if not silent() or law.stop.is_active() or not law.accident.is_empty():
				toast.emit(text))

	if law == null and yard.cones != null:
		licence_goal = DriverRecord.load_saved(ContentDB.get_doc("rules").get("enforcement", {})).suspended

	if not exam_stage.is_empty():
		proctor = ExamProctor.new()
		add_child(proctor)
		proctor.setup(self, exam_stage)

	rig = CameraRig.new()
	add_child(rig)
	rig.setup(car)
	rig.overlook = yard is TrainingYard
	mirrors = MirrorSystem.new()
	add_child(mirrors)
	mirrors.setup(car)

	audio = CarAudio.new()
	add_child(audio)
	audio.setup(car)

	hud = DrivingHud.new()
	add_child(hud)
	hud.setup(self)

	apply_settings()
	GameSettings.changed.connect(_on_setting_changed)
	# حارس الأداء: إن نزلت الإطارات تحت الحد خفّف خياراً من الرسوم وأخبر اللاعب.
	var governor := QualityGovernor.new()
	add_child(governor)
	governor.lowered.connect(func(_key: String) -> void: toast.emit(tr("QUALITY_LOWERED")))
	PerfHud.set_scene_budget(map_id)
	PerfHud.set_compact(true)
	if not ledger.due_services().is_empty():
		# صيانة فات موعدها: يُذكَّر اللاعب عند الانطلاق، والدفع في الكراج.
		toast.emit.call_deferred(tr("TOAST_SERVICE_DUE"))


func _exit_tree() -> void:
	PerfHud.set_compact(false)
	get_tree().paused = false


## key: الإعداد الذي تغيّر الآن ("" عند البدء وإعادة المحاولة). مدى الرؤية يمرّ على كل عناصر الخريطة:
## لا يُعاد لإعداد ليس من الرسوم (الصوت، الاهتزاز).
func apply_settings(key: String = "") -> void:
	mirrors.active_count = int(GameSettings.value("graphics/mirrors"))
	mirrors.frame_interval = int(GameSettings.detail("mirror_interval", 1))
	# نماذج السيارات تحمل مستويات تفصيل: ما صغر على الشاشة يُرسم بمضلعات أقل (العتبة من مستوى الرسوم).
	GameSettings.apply_viewport(get_viewport())
	if atmosphere.time_id != time_of_day() or atmosphere.weather_id != weather():
		atmosphere.apply(time_of_day(), weather())
	atmosphere.set_quality(bool(GameSettings.value("graphics/shadows")), bool(GameSettings.value("graphics/glow")),
		float(GameSettings.detail("shadow_distance_m", 0.0)), float(GameSettings.detail("fog_factor", 1.0)))
	if yard is RoadMap and (key.is_empty() or key.begins_with("graphics/")):
		(yard as RoadMap).apply_view_ranges(float(GameSettings.detail("range_scale", 1.0)))
	if yard.has_method("set_night"):
		yard.set_night(atmosphere.night)
	var blob := car.get_node_or_null("Shadow") as Node3D
	if blob != null:
		blob.visible = not atmosphere.shadows_active()
	var surfaces: Dictionary = ContentDB.get_doc("physics").get("surfaces", {})
	var surface: Dictionary = surfaces.get(GameSettings.surface_id(yard.layout.get("surface", "")), {})
	# المطر يبلّل الطريق مهما كان السطح المختار: القبضة تنزل إلى قبضة الإسفلت المبتل.
	var rained: Dictionary = surfaces.get(atmosphere.weather_surface(), {})
	car.set_surface_friction(minf(float(surface.get("friction", 0.7)), float(rained.get("friction", 1.0))))
	# أجواء الشارع: مركز المدينة أعلى ضجيجاً من الحي، والساحة والطريق الخارجي بلا ضجيج شارع.
	var style := str(yard.layout.get("style", ""))
	var street := 0.0 if law == null or style == "open" else (1.0 if style == "downtown" else 0.55)
	audio.set_surroundings(atmosphere.is_raining(), street, atmosphere.night)


func restart() -> void:
	get_tree().paused = false
	car.reset_to(yard.spawn_pose)
	if yard.cones != null:
		yard.cones.reset()
	checklist = PreDriveChecklist.new()
	parked_bay = ""
	_hinted_handbrake = false
	_safe_poses.clear()
	_set_stuck(false)
	apply_settings()
	if law != null:
		law.reset()
	_reversed_m = 0.0
	_adjusted_seen = false
	_mirror_seen = false
	light_card_seen = false
	_collisions = 0
	_mission_restarts = 0
	if law == null:
		# عدّاد القيادة يبدأ من جديد مع الإعادة: ما قيد قبلها يُحاسَب الآن.
		ledger.settle_saved()
	if mission != null and not mission.done:
		# «إعادة من البداية» تعيد المهمة إلى خطوتها الأولى: العدّادات التي تقيس عليها صُفّرت.
		mission.restart()
	if proctor != null:
		proctor.restart()
	restarted.emit()
	checklist_changed.emit()
	yard_changed.emit()


## ما تعرفه المهمة عن السيارة والقيادة الآن. المفاتيح في MISSION_FACTS.
func mission_facts() -> Dictionary:
	var controls := car.controls
	var train := car.drivetrain
	var selector := "N"
	if train.is_parked():
		selector = "P"
	elif train.direction() > 0:
		selector = "D"
	elif train.direction() < 0:
		selector = "R"
	var facts := {
		# قائمة ما قبل الانطلاق تُقفل عند أول حركة (والأوتوماتيك يزحف). المهمة تعدّ ما فعله اللاعب ولو بعد ذلك،
		# وإلا علقت خطوة «اضبط المقعد» إلى الأبد على من حرّر الفرامل أولاً.
		"check_adjust": checklist.is_done(PreDriveChecklist.Step.ADJUST) or _adjusted_seen,
		"check_warning_lights": checklist.is_done(PreDriveChecklist.Step.WARNING_LIGHTS),
		"check_mirror": checklist.is_done(PreDriveChecklist.Step.MIRROR) or _mirror_seen, "light_card": light_card_seen,
		"seatbelt": controls.seatbelt, "engine": train.engine_running, "handbrake": controls.handbrake,
		"selector": selector, "lights": int(controls.lights),
		# 1 يسار، -1 يمين، 0 مطفأة: كما يراها محرك القواعد، لا رقم التعداد في CarControls.
		"indicator": 1 if controls.indicator == CarControls.Indicator.LEFT else (-1 if controls.indicator == CarControls.Indicator.RIGHT else 0),
		"hazards": controls.hazards,
		"speed_kmh": car.speed_kmh(), "stopped": absf(car.forward_speed) < 0.15,
		"distance_m": car.odometer_m - _reversed_m, "reversed_m": _reversed_m, "parked_bay": parked_bay,
		"violations": 0, "notes": 0, "legal_crossings": 0, "stops_at_minor": 0, "signalled_turns": 0, "checkpoints_passed": 0,
		"wipers": int(controls.wipers), "high_beam": controls.high_beam,
		"weather": atmosphere.weather_id, "night": atmosphere.is_night(),
		# ما سُجّل قبل أول حركة (القائمة تُقفل عندها): للاختبار العملي الذي يقيّم الترتيب نفسه.
		"check_belt": checklist.is_done(PreDriveChecklist.Step.SEATBELT), "check_signal": checklist.is_done(PreDriveChecklist.Step.SIGNAL),
		"check_handbrake": checklist.is_done(PreDriveChecklist.Step.HANDBRAKE),
		"check_in_order": (checklist.result.get("out_of_order", []) as Array).is_empty(),
		"cones_knocked": yard.cones.knocked_count() if yard.cones != null else 0, "collisions": _collisions, "accidents": 0,
		"harsh_brakes": ledger.meter.harsh_brakes, "harsh_accels": ledger.meter.harsh_accels,
		"fuel_ml": ledger.meter.fuel_l * 1000.0, "elapsed_s": ledger.meter.seconds,
		"laps": 0, "stop_lines_stopped": 0, "stop_lines_run": 0, "hill_starts": 0, "rolled_back": 0,
		# السيارة تحرّكت منذ بدء القيادة: قائمة ما قبل الانطلاق أُقفلت عند أول حركة (PlayerCar.is_moving).
		"moved": checklist.is_finished, "lines_touched": 0, "hill_attempts": 0, "hill_stop_s": 0.0, "hill_rollback_m": 0.0,
		"hill_stalls": 0, "corridor_turns": 0, "corridor_turns_unsignalled": 0,
	}
	facts.merge(yard.course_facts(), true)
	if law != null:
		facts.violations = law.engine.detected.size()
		# ما قيل للاعب فعلاً، لا ما كتمته المحاسبة (المرآة في المنظور العلوي).
		facts.notes = law.notes_shown
		facts.legal_crossings = law.engine.legal_crossings
		facts.stops_at_minor = law.engine.stops_at_minor
		facts.signalled_turns = law.engine.signalled_turns
		facts.checkpoints_passed = law.engine.checkpoints_passed
		facts.accidents = law.accidents_in_drive
	return facts


func _on_mission_completed() -> void:
	var progress := AcademyProgress.load_saved()
	var facts := mission_facts()
	var mission_id := str(mission.mission.id)
	if is_challenge():
		# تحدٍّ يومي: لا نجوم ولا تقدّم في الأكاديمية، ومكافأته مرة واحدة في اليوم.
		var today := DailyChallenges.today()
		var prize := int(mission.mission.get("reward_iqd", 0))
		mission_reward = int(ledger.with_economy(func(economy: Economy) -> int: return economy.reward_daily(mission_id, today, prize)))
		GameSettings.vibrate(60)
		mission_completed.emit()
		return
	# النجوم من نظافة المحاولة (قاعدتها في licence_path.json)، والمكافأة بدنانير اللعبة عن أول إنجاز وكل نجمة جديدة.
	mission_stars = LicencePath.stars_for({"violations": facts.violations, "notes": facts.notes,
		"cones": facts.cones_knocked, "restarts": _mission_restarts})
	progress.mark_mission(mission_id, mission_stars)
	mission_reward = int(ledger.with_economy(func(economy: Economy) -> int: return economy.reward_mission(mission_id, mission_stars)))
	GameSettings.vibrate(60)
	mission_completed.emit()


## المهمة الجارية تحدٍّ يومي لا مهمة أكاديمية؟
func is_challenge() -> bool:
	return mission != null and DailyChallenges.is_challenge(mission.mission)


## العودة إلى القائمة وفتح الأكاديمية فيها (أو صفحة التحديات لمن عاد من تحدٍّ).
func exit_to_academy() -> void:
	if is_challenge():
		SaveSystem.set_setting(LicenceScreen.OPEN_PAGE_SETTING, "challenges")
	else:
		SaveSystem.set_setting(OPEN_ACADEMY_SETTING, true)
	# على الطريق تُنهى القيادة بملخصها أولاً: ما رآه رجل المرور لا يسقط، والمقاطع النظيفة تُحاسَب.
	request_exit()


func exit_to_menu() -> void:
	get_tree().paused = false
	if law == null:
		# الساحة بلا محاسبة تنهي القيادة: وقودها ومسافتها يُحسبان عند الخروج.
		ledger.settle_saved()
	get_tree().change_scene_to_file(MENU_SCENE)


## الخروج من قائمة الإيقاف: في خرائط الطرق يُعرض ملخص القيادة أولاً، وهو الذي يكمل الخروج.
func request_exit() -> void:
	if law == null:
		exit_to_menu()
	elif not law.ended:
		law.end_drive(LawSession.REASON_EXIT)


func request_restart() -> void:
	if law == null:
		restart()
	elif not law.ended:
		law.end_drive(LawSession.REASON_RESTART)


## تغيير السيارة يحتاج بناء الجلسة من جديد.
func reload() -> void:
	get_tree().paused = false
	if law == null:
		ledger.settle_saved()
	keep_place_for_reload()
	get_tree().reload_current_scene()


## مكان البداية الذي اختاره اللاعب يُقرأ مرة ويُمحى: يُكتب من جديد قبل إعادة البناء، فتبدأ القيادة الجديدة
## (بعد تبديل السيارة) حيث بدأت لا في بداية الخريطة.
func keep_place_for_reload() -> void:
	if yard is RoadMap and not (yard as RoadMap).place_id.is_empty():
		SaveSystem.set_setting(PLACE_SETTING, (yard as RoadMap).place_id)


func toggle_engine() -> void:
	var refusal := car.toggle_engine()
	if not refusal.is_empty():
		toast.emit(tr(refusal))


## يعيد السيارة العالقة إلى آخر موضع آمن كانت تسير فيه، دون إعادة الدرس من أوله.
func recover_car() -> void:
	# أقدم موضع آمن لا تقف فيه مركبة الآن. إن لم يوجد، فنقطة البداية.
	var pose := yard.spawn_pose
	for candidate: Transform3D in _safe_poses:
		if _pose_is_free(candidate):
			pose = candidate
			break
	_safe_poses.clear()
	car.place_at(pose)
	_set_stuck(false)


## حد السرعة على الطريق تحت السيارة بالكيلومتر/ساعة، أو صفر.
func speed_limit_kmh() -> float:
	return yard.speed_limit_at(car.global_position)


func _warn(key: String) -> void:
	if not silent():
		toast.emit(tr(key))
	GameSettings.vibrate(120)


## الاختبار العملي جارٍ: الفاحص يقيّم بصمت، فلا تنبيه ولا نتيجة تُقال قبل ورقة التقييم.
func silent() -> bool:
	return proctor != null and not proctor.exam.done


## خُتمت محاولة بدء على الرمبة: المدرّب يقول ما قاسه، وما أخطأ فيه المتعلم بحدود تعليمات الاختبار (القرار 182).
func _on_hill_attempt(attempt: Dictionary) -> void:
	if silent():
		return
	var course: YardCourse = (yard as TrainingYard).course
	var stop := "%.1f" % float(attempt.stop_s)
	var rolled := "%.2f" % float(attempt.rollback_m)
	var text := tr("TOAST_HILL_GOOD") % [stop, rolled]
	if bool(attempt.stalled):
		text = tr("TOAST_HILL_STALLED")
	elif float(attempt.rollback_m) > course.rollback_max_m:
		text = tr("TOAST_HILL_ROLLED") % [rolled, "%.2f" % course.rollback_max_m]
	elif float(attempt.stop_s) < course.stop_min_s:
		text = tr("TOAST_HILL_SHORT") % [stop, "%d" % roundi(course.stop_min_s)]
	elif float(attempt.stop_s) > course.stop_max_s:
		text = tr("TOAST_HILL_LONG") % [stop, "%d" % roundi(course.stop_max_s)]
	toast.emit(text)


func note_mirror_checked() -> void:
	_mirror_seen = true
	_mark(PreDriveChecklist.Step.MIRROR)
	if law != null:
		law.mirror_checked()


func note_adjusted() -> void:
	_adjusted_seen = true
	_mark(PreDriveChecklist.Step.ADJUST)


func _physics_process(delta: float) -> void:
	if car.forward_speed < -0.05:
		_reversed_m += -car.forward_speed * delta
	if mission != null and not mission.done:
		mission.step(delta, mission_facts())
	_update_checklist()
	_track_safe_pose(delta)
	_watch_for_stuck(delta)
	_judge_timer += delta
	if _judge_timer >= JUDGE_INTERVAL:
		_judge_timer = 0.0
		_judge_parking()
	if car.controls.handbrake and car.speed_kmh() > 8.0 and not _hinted_handbrake and not silent():
		_hinted_handbrake = true
		toast.emit(tr("HINT_HANDBRAKE_ON"))


func _track_safe_pose(delta: float) -> void:
	_safe_timer += delta
	if _safe_timer < SAFE_POSE_INTERVAL:
		return
	_safe_timer = 0.0
	if car.is_upright() and car.wheels_on_ground() == 4 and absf(car.forward_speed) > SAFE_POSE_MIN_SPEED:
		# الوضعية تُحفظ مستوية فوق الأرض قليلاً، فتهبط السيارة على عجلاتها عند الإنقاذ.
		var flat := Transform3D(Basis(Vector3.UP, car.global_rotation.y), car.global_position + Vector3(0, 0.15, 0))
		_safe_poses.append(flat)
		if _safe_poses.size() > SAFE_POSE_COUNT:
			_safe_poses.pop_front()


func _pose_is_free(pose: Transform3D) -> bool:
	for body: Node in get_tree().get_nodes_in_group("traffic"):
		if (body as Node3D).global_position.distance_to(pose.origin) < RESCUE_CLEARANCE:
			return false
	return true


func _watch_for_stuck(delta: float) -> void:
	var train := car.drivetrain
	# القابض المضغوط يفصل المحرك: من يبحث عن نقطة التعشيق ليس عالقاً.
	var wants_to_move := train.engine_running and train.direction() != 0 \
		and car.input.gas_pressed() > STUCK_THROTTLE and car.input.brake_pressed() < 0.1 and not car.controls.handbrake \
		and Drivetrain.clutch_engagement(car.input.clutch) > 0.0
	var not_moving := absf(car.forward_speed) < STUCK_SPEED and car.linear_velocity.length() < STUCK_SPEED * 2.0
	if (wants_to_move and not_moving) or not car.is_upright() and not_moving and car.wheels_on_ground() < 3:
		_stuck_time += delta
	else:
		_stuck_time = 0.0
		if stuck and absf(car.forward_speed) > 1.0:
			_set_stuck(false)
	if _stuck_time >= STUCK_AFTER_S:
		_set_stuck(true)


func _set_stuck(now_stuck: bool) -> void:
	_stuck_time = 0.0
	if stuck != now_stuck:
		stuck = now_stuck
		stuck_changed.emit(stuck)


func _mark(step: PreDriveChecklist.Step) -> void:
	if checklist.is_finished or checklist.is_done(step):
		return
	checklist.mark(step)
	checklist_changed.emit()


func _set_step(step: PreDriveChecklist.Step, done: bool) -> void:
	if done:
		_mark(step)
	elif checklist.is_done(step) and not checklist.is_finished:
		checklist.unmark(step)
		checklist_changed.emit()


func _update_checklist() -> void:
	if checklist.is_finished:
		return
	var steps := PreDriveChecklist.Step
	_set_step(steps.SEATBELT, car.controls.seatbelt)
	_set_step(steps.ENGINE, car.drivetrain.engine_running)
	if DashboardLogic.bulb_check_done(car.dashboard_state()):
		_mark(steps.WARNING_LIGHTS)
	if car.controls.is_indicating():
		_mark(steps.SIGNAL)
	_set_step(steps.HANDBRAKE, not car.controls.handbrake)
	if car.is_moving():
		var result := checklist.on_moved()
		checklist_changed.emit()
		if silent():
			return
		if result.perfect:
			toast.emit(tr("TOAST_CHECK_PERFECT"))
		else:
			toast.emit(tr("TOAST_CHECK_RESULT") % [result.done, result.total])


func _judge_parking() -> void:
	var center := Vector2(car.global_position.x, car.global_position.z)
	var heading := car.global_rotation.y
	var size := Vector2(car.body_size.x, car.body_size.z)
	var secured := car.controls.handbrake or car.drivetrain.is_parked()
	var now_parked := ""
	for bay: Dictionary in yard.bays():
		var verdict := ParkingJudge.judge(bay, center, heading, size, car.forward_speed, secured)
		if verdict.status == ParkingJudge.Status.PARKED:
			now_parked = bay.id
			if parked_bay != bay.id:
				if not silent():
					toast.emit(tr("TOAST_PARKED") % ContentDB.localized(bay.name))
				GameSettings.vibrate(80)
				_restore_licence()
	if now_parked != parked_bay:
		parked_bay = now_parked
		yard_changed.emit()


## الإجازة المسحوبة تُستعاد بركن صحيح في ساحة التدريب دون إسقاط قمع.
## (حتى تُبنى الدروس في المرحلة 4، فيصير الشرط إعادة دروس محددة.)
func _restore_licence() -> void:
	if law != null or yard.cones == null or yard.cones.knocked_count() > 0:
		return
	var record := DriverRecord.load_saved(ContentDB.get_doc("rules").get("enforcement", {}))
	if record.suspended:
		record.lift_suspension()
		record.save()
		toast.emit(tr("TOAST_LICENCE_RESTORED"))
	licence_goal = false
	yard_changed.emit()


func _on_cone_knocked(total: int) -> void:
	if not silent():
		toast.emit(tr("TOAST_CONE") % total)
	GameSettings.vibrate(40)
	yard_changed.emit()


func _on_crashed(speed_kmh: float) -> void:
	_collisions += 1
	toast.emit(tr("TOAST_CRASH") % roundi(speed_kmh))
	GameSettings.vibrate(MIN_CRASH_VIBRATION_MS + int(speed_kmh * 4.0))


func _on_bumped(strength: float) -> void:
	GameSettings.vibrate(clampi(int(strength * 40.0), 15, 80))


func _on_setting_changed(key: String) -> void:
	if key.begins_with("camera/"):
		# زر «كاميرا» يحفظ المنظور المختار: لا شيء في الجلسة يتغير به، والكاميرا بدّلت نفسها.
		return
	if key == "game/vehicle":
		# تبديل السيارة يبني الجلسة من جديد: القيادة الجارية تُحاسَب وتُحفظ أولاً، ولا يُمحى أمر توقف بالتبديل.
		if law != null and not law.ended:
			law.end_drive(LawSession.REASON_RESTART)
		reload()
	else:
		apply_settings(key)


func _build_environment() -> void:
	atmosphere = Atmosphere.new()
	add_child(atmosphere)
	atmosphere.apply(time_of_day(), weather())


## هل تفرض المهمة الجارية هذا الخيار (time أو weather)؟ زرّه في قائمة الإيقاف لا يغيّره عندها.
func mission_fixes(option: String) -> bool:
	return mission != null and mission.mission.has(option)


## الطقس المختار، أو الصحو.
func weather() -> String:
	# المهمة قد تفرض طقسها ووقتها (ليلة ماطرة للوحدة 8)، من غير أن تغيّر اختيار اللاعب المحفوظ.
	if mission != null and mission.mission.has("weather"):
		return str(mission.mission.weather)
	var chosen := str(GameSettings.value("graphics/weather"))
	return chosen if Atmosphere.weather_ids().has(chosen) else "clear"


## وقت اليوم المختار، أو الافتراضي من ملف الجو.
func time_of_day() -> String:
	if mission != null and mission.mission.has("time"):
		return str(mission.mission.time)
	var chosen := str(GameSettings.value("graphics/time_of_day"))
	return chosen if Atmosphere.time_ids().has(chosen) else Atmosphere.default_time()
