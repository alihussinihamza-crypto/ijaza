class_name DrivingSession
extends Node3D
## جلسة قيادة: تجمع الخريطة والسيارة والكاميرات والمرايا وواجهة القيادة،
## وتتابع فحص ما قبل الانطلاق والركن والأقماع.

signal toast(text: String)
signal checklist_changed
signal yard_changed
signal restarted
signal stuck_changed(stuck: bool)

const MENU_SCENE := "res://scenes/ui/boot_screen.tscn"
const SKY := Color("a8cbe6")
const JUDGE_INTERVAL := 0.25
const MIN_CRASH_VIBRATION_MS := 60
## السيارة عالقة إذا طُلب منها التحرك ولم تتحرك هذه المدة، أو بقيت مقلوبة.
const STUCK_AFTER_S := 2.5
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
var _sun: DirectionalLight3D
var _hinted_handbrake := false
var _stuck_time := 0.0
var _safe_timer := 0.0
var _safe_poses: Array[Transform3D] = []


func _ready() -> void:
	_build_environment()
	map_id = GameSettings.map_id()
	var map_layout := ContentDB.get_doc(map_id)
	# الخريطة التي فيها شبكة قطع تُبنى طرقاً، وما عداها ساحة تدريب.
	yard = RoadMap.new() if map_layout.has("grid") else TrainingYard.new()
	yard.setup(map_layout)
	add_child(yard)
	if yard.cones != null:
		yard.cones.cone_knocked.connect(_on_cone_knocked)
	if yard is RoadMap:
		(yard as RoadMap).pedestrian_endangered.connect(func() -> void: _warn("TOAST_PEDESTRIAN"))
		(yard as RoadMap).traffic_hit.connect(func() -> void: GameSettings.vibrate(150))

	car = PlayerCar.create(ContentDB.find_record("vehicles", GameSettings.vehicle_id()))
	add_child(car)
	car.global_transform = yard.spawn_pose
	car.crashed.connect(_on_crashed)
	car.bumped.connect(_on_bumped)
	yard.attach_player(car)

	if yard is RoadMap:
		law = LawSession.new()
		add_child(law)
		law.setup(self)
		law.toast.connect(func(text: String) -> void: toast.emit(text))

	if law == null and yard.cones != null:
		licence_goal = DriverRecord.load_saved(ContentDB.get_doc("rules").get("enforcement", {})).suspended

	rig = CameraRig.new()
	add_child(rig)
	rig.setup(car)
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
	PerfHud.set_scene_budget(map_id)
	PerfHud.set_compact(true)


func _exit_tree() -> void:
	PerfHud.set_compact(false)
	get_tree().paused = false


func apply_settings() -> void:
	mirrors.active_count = int(GameSettings.value("graphics/mirrors"))
	get_viewport().scaling_3d_scale = float(GameSettings.value("graphics/resolution_scale"))
	var shadows: bool = GameSettings.value("graphics/shadows")
	_sun.shadow_enabled = shadows
	var blob := car.get_node_or_null("Shadow") as Node3D
	if blob != null:
		blob.visible = not shadows
	var surfaces: Dictionary = ContentDB.get_doc("physics").get("surfaces", {})
	var surface: Dictionary = surfaces.get(GameSettings.surface_id(yard.layout.get("surface", "")), {})
	car.set_surface_friction(surface.get("friction", 0.7))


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
	restarted.emit()
	checklist_changed.emit()
	yard_changed.emit()


func exit_to_menu() -> void:
	get_tree().paused = false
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
	get_tree().reload_current_scene()


func toggle_engine() -> void:
	var refusal := car.toggle_engine()
	if not refusal.is_empty():
		toast.emit(tr(refusal))


## يعيد السيارة العالقة إلى آخر موضع آمن كانت تسير فيه، دون إعادة الدرس من أوله.
func recover_car() -> void:
	var pose := yard.spawn_pose
	if not _safe_poses.is_empty():
		pose = _safe_poses[0]
	_safe_poses.clear()
	car.place_at(pose)
	_set_stuck(false)


## حد السرعة على الطريق تحت السيارة بالكيلومتر/ساعة، أو صفر.
func speed_limit_kmh() -> float:
	return yard.speed_limit_at(car.global_position)


func _warn(key: String) -> void:
	toast.emit(tr(key))
	GameSettings.vibrate(120)


func note_mirror_checked() -> void:
	_mark(PreDriveChecklist.Step.MIRROR)
	if law != null:
		law.mirror_checked()


func note_adjusted() -> void:
	_mark(PreDriveChecklist.Step.ADJUST)


func _physics_process(delta: float) -> void:
	_update_checklist()
	_track_safe_pose(delta)
	_watch_for_stuck(delta)
	_judge_timer += delta
	if _judge_timer >= JUDGE_INTERVAL:
		_judge_timer = 0.0
		_judge_parking()
	if car.controls.handbrake and car.speed_kmh() > 8.0 and not _hinted_handbrake:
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


func _watch_for_stuck(delta: float) -> void:
	var train := car.drivetrain
	var wants_to_move := train.engine_running and train.direction() != 0 \
		and car.input.throttle > STUCK_THROTTLE and car.input.brake < 0.1 and not car.controls.handbrake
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
	toast.emit(tr("TOAST_CONE") % total)
	GameSettings.vibrate(40)
	yard_changed.emit()


func _on_crashed(speed_kmh: float) -> void:
	toast.emit(tr("TOAST_CRASH") % roundi(speed_kmh))
	GameSettings.vibrate(MIN_CRASH_VIBRATION_MS + int(speed_kmh * 4.0))


func _on_bumped(strength: float) -> void:
	GameSettings.vibrate(clampi(int(strength * 40.0), 15, 80))


func _on_setting_changed(key: String) -> void:
	if key == "game/vehicle":
		reload()
	else:
		apply_settings()


func _build_environment() -> void:
	# سماء بتدرّج وأفق مغبرّ، وضباب خفيف يعطي عمقاً للشارع. كلها رخيصة على العارض الخفيف.
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("3f7cc4")
	sky_material.sky_horizon_color = Color("c9d6de")
	sky_material.ground_bottom_color = Color("8f8672")
	sky_material.ground_horizon_color = Color("c9d6de")
	sky_material.sun_angle_max = 12.0
	sky_material.sun_curve = 0.08
	var sky := Sky.new()
	sky.sky_material = sky_material
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("cfd9e6")
	environment.ambient_light_energy = 0.55
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.fog_enabled = true
	environment.fog_light_color = Color("cdd5d6")
	environment.fog_density = 0.0045
	environment.fog_sky_affect = 0.0
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	# شمس واحدة. ظلالها الحية خيار في الإعدادات، وحين تُطفأ يبقى الظل المسطح تحت السيارة.
	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-48.0, 38.0, 0.0)
	_sun.light_color = Color("fff3dc")
	_sun.light_energy = 0.95
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun.directional_shadow_max_distance = 60.0
	_sun.shadow_bias = 0.06
	_sun.shadow_normal_bias = 1.4
	_sun.shadow_opacity = 0.62
	add_child(_sun)
