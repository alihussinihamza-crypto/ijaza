class_name DrivingSession
extends Node3D
## جلسة قيادة: تجمع الخريطة والسيارة والكاميرات والمرايا وواجهة القيادة،
## وتتابع فحص ما قبل الانطلاق والركن والأقماع.

signal toast(text: String)
signal checklist_changed
signal yard_changed
signal restarted

const MAP := "training_yard"
const MENU_SCENE := "res://scenes/ui/boot_screen.tscn"
const SKY := Color("a8cbe6")
const JUDGE_INTERVAL := 0.25
const MIN_CRASH_VIBRATION_MS := 60

var yard: TrainingYard
var car: PlayerCar
var rig: CameraRig
var mirrors: MirrorSystem
var hud: DrivingHud
var audio: CarAudio
var checklist := PreDriveChecklist.new()
## معرّف الموقف الذي رُكنت فيه السيارة الآن، أو نص فارغ.
var parked_bay := ""

var _judge_timer := 0.0
var _hinted_handbrake := false


func _ready() -> void:
	_build_environment()
	yard = TrainingYard.new()
	yard.setup(ContentDB.get_doc(MAP))
	add_child(yard)
	yard.cones.cone_knocked.connect(_on_cone_knocked)

	car = PlayerCar.create(ContentDB.find_record("vehicles", GameSettings.vehicle_id()))
	add_child(car)
	car.global_transform = yard.spawn_pose
	car.crashed.connect(_on_crashed)
	car.bumped.connect(_on_bumped)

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
	PerfHud.set_scene_budget(MAP)
	PerfHud.set_compact(true)


func _exit_tree() -> void:
	PerfHud.set_compact(false)
	get_tree().paused = false


func apply_settings() -> void:
	mirrors.active_count = int(GameSettings.value("graphics/mirrors"))
	get_viewport().scaling_3d_scale = float(GameSettings.value("graphics/resolution_scale"))
	var surfaces: Dictionary = ContentDB.get_doc("physics").get("surfaces", {})
	var surface: Dictionary = surfaces.get(GameSettings.surface_id(yard.layout.get("surface", "")), {})
	car.set_surface_friction(surface.get("friction", 0.7))


func restart() -> void:
	get_tree().paused = false
	car.reset_to(yard.spawn_pose)
	yard.cones.reset()
	checklist = PreDriveChecklist.new()
	parked_bay = ""
	_hinted_handbrake = false
	apply_settings()
	restarted.emit()
	checklist_changed.emit()
	yard_changed.emit()


func exit_to_menu() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file(MENU_SCENE)


## تغيير السيارة يحتاج بناء الجلسة من جديد.
func reload() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()


func toggle_engine() -> void:
	var refusal := car.toggle_engine()
	if not refusal.is_empty():
		toast.emit(tr(refusal))


func note_mirror_checked() -> void:
	_mark(PreDriveChecklist.Step.MIRROR)


func note_adjusted() -> void:
	_mark(PreDriveChecklist.Step.ADJUST)


func _physics_process(delta: float) -> void:
	_update_checklist()
	_judge_timer += delta
	if _judge_timer >= JUDGE_INTERVAL:
		_judge_timer = 0.0
		_judge_parking()
	if car.controls.handbrake and car.speed_kmh() > 8.0 and not _hinted_handbrake:
		_hinted_handbrake = true
		toast.emit(tr("HINT_HANDBRAKE_ON"))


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
	if now_parked != parked_bay:
		parked_bay = now_parked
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
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = SKY
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("dfe7f0")
	environment.ambient_light_energy = 0.75
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	# ضوء اتجاهي واحد بلا ظلال حية: ظل السيارة مسطح مرسوم تحتها.
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52.0, 38.0, 0.0)
	sun.light_energy = 1.15
	sun.shadow_enabled = false
	add_child(sun)
