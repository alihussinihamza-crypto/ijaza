class_name CameraRig
extends Node3D
## كاميرات القيادة (القرار 370): مطاردة قريبة، مطاردة بعيدة، فوق غطاء المحرك، مقعد السائق، ومن الأعلى للركن.
## زر «كاميرا» يدور بينها، والمختارة تُحفظ في الإعدادات (camera/view) فتعود في القيادة التالية.
##
## المطاردة: ذراع نابضية مخمَّدة تتبع اتجاه السيارة متأخرة قليلاً، تبتعد ويتسع مجالها مع السرعة،
## وتنظر إلى داخل المنعطف، وترتفع وتنظر خلف السيارة عند الرجوع. الذراع تقصر إن وقع جدار بين السيارة والكاميرا.
## كل التنعيم أُسّي بزمن الإطار (1 - e^-kt) فلا يتغير الإحساس بتغير الإطارات.
## الأصل يتبع جسم السيارة بلا تأخير (لا ينعَّم الموضع نفسه)، فلا ترتجف السيارة على الشاشة.
## في المقصورة يلتفت الرأس بالسحب، وزرّا «نظرة» يديرانه فوق الكتف لفحص النقطة العمياء.

signal mode_changed(mode: Mode)

## الترتيب ترتيب زر الكاميرا.
enum Mode { CHASE, FAR, HOOD, COCKPIT, TOP }

const SETTING := "camera/view"
## مجموعة الأجسام الثابتة التي هي مركبات (دورية واقفة): لا تقصّر ذراع الكاميرا.
const VEHICLE_GROUP := "vehicle"
## أسماء الأوضاع في الإعدادات. TOP لا يُحفظ: عون للركن لا منظور قيادة، ومنه تُطفأ المرايا.
const MODE_IDS: PackedStringArray = ["chase", "far", "hood", "cockpit", "top"]

const SHOULDER_YAW := 1.85
const DRAG_YAW_LIMIT := 1.9
const DRAG_PITCH_LIMIT := 0.35
const LOOK_SPEED := 9.0
const LOOK_RETURN := 4.0
const SEAT_RANGE := 0.08
const TOP_HEIGHT := 19.0

## [المسافة خلف السيارة، الارتفاع، مجال الرؤية] لكل مطاردة، وما يُضاف لها عند السرعة القصوى المعتبرة.
## look: ارتفاع النقطة التي تنظر إليها الكاميرا، وahead: بعدها أمام السيارة. كلما قربت ارتفعت السيارة
## على الشاشة فوق لوحة العدادات.
const CHASE_NEAR := {"distance": 5.4, "height": 2.4, "fov": 62.0, "distance_fast": 1.4, "fov_fast": 10.0, "ahead": 0.2, "look": 1.0}
const CHASE_FAR := {"distance": 8.8, "height": 3.4, "fov": 58.0, "distance_fast": 2.2, "fov_fast": 8.0, "ahead": 2.5, "look": 0.6}
## في الساحة: كاميرا أعلى تنظر إلى الأسفل، فتُرى الأقماع والخطوط حول السيارة.
const YARD := {"distance": 6.8, "height": 3.3, "fov": 62.0, "distance_fast": 0.6, "fov_fast": 4.0, "ahead": 2.4, "look": -0.5}
## السرعة (كم/س) التي يبلغ عندها البعد ومجال الرؤية أقصاهما.
const FAST_KMH := 110.0
## صلابة نابض الالتفاف خلف السيارة (كلما كبرت لحقت أسرع).
const YAW_STIFFNESS := 6.0
## يتقدّم اتجاه الكاميرا على السيارة بقدر سرعة دورانها: تنظر إلى داخل المنعطف.
const TURN_LEAD := 0.32
const TURN_LEAD_LIMIT := 0.35
const ZOOM_RATE := 2.5
const HEIGHT_FOLLOW := 7.0
## الرجوع: بعد هذه السرعة للخلف (م/ث) تتحول الكاميرا بهدوء لترى ما خلف السيارة.
const REVERSE_SPEED := 0.6
const REVERSE_BLEND := 1.6
## في المقصورة: الرأس يلتفت نحو الزجاج الخلفي عند الرجوع، كما يفعل السائق.
const REVERSE_HEAD_YAW := 2.4
## الذراع: تقصر فوراً حين يعترضها جدار، وتطول ببطء. أقصر ذراع مسموح بها، وبُعد الكاميرا عن الجدار.
const BOOM_MIN := 1.6
const BOOM_MARGIN := 0.35
const BOOM_EXTEND := 3.0
## ميل الرأس مع التسارع الجانبي والطولي في المقصورة (متر لكل م/ث²)، بحدّ أعلى.
## مجال رؤية المقعد (عمودي) وميل النظر قليلاً للأسفل: يُرى الطريق وغطاء المحرك واللوحة معاً.
const COCKPIT_FOV := 60.0
const COCKPIT_PITCH := -0.05
const HEAD_SWAY := 0.004
const HEAD_SWAY_LIMIT := 0.035

## كاميرا المطاردة تطل من فوق (ساحة التدريب) بدل أن تنظر إلى الأمام (الشوارع).
var overlook := false
var car: PlayerCar
var mode: Mode = Mode.CHASE
var camera := Camera3D.new()
## -1 نظرة يمين، 1 نظرة يسار، 0 بلا نظرة.
var shoulder_look := 0
## تعديل ارتفاع المقعد بالمتر.
var seat_offset := 0.0
## أطول ذراع الآن بعد الاصطدام (للاختبار وللتنعيم).
var boom_length := 0.0

var _yaw := 0.0
var _pitch := 0.0
var _dragging := false
var _chase_yaw := 0.0
var _zoom := 0.0
var _reverse := 0.0
var _height := 0.0
var _sway := Vector3.ZERO
var _last_velocity := Vector3.ZERO
var _snap := true


func setup(player_car: PlayerCar) -> void:
	car = player_car
	name = "CameraRig"
	camera.near = 0.08
	camera.far = 5000.0
	# لا ترى شمس المرايا (Atmosphere.MIRROR_SUN_LAYER): ترى الشمس ذات الظل.
	camera.cull_mask = Atmosphere.SCENE_CAMERA_MASK
	add_child(camera)
	camera.make_current()
	car.teleported.connect(func() -> void: _snap = true)
	set_mode(saved_mode(), false)
	_place(1.0)


## الوضع المحفوظ في الإعدادات، أو المطاردة القريبة.
static func saved_mode() -> Mode:
	var index := MODE_IDS.find(str(GameSettings.value(SETTING)))
	if index < 0 or index == Mode.TOP:
		return Mode.CHASE
	return index as Mode


func cycle_mode() -> void:
	set_mode(((mode + 1) % Mode.size()) as Mode)


## remember: يُحفظ الوضع للقيادة التالية. لوحة ضبط المقعد تنقل إلى المقصورة مؤقتاً فلا تحفظ.
func set_mode(new_mode: Mode, remember: bool = true) -> void:
	mode = new_mode
	car.set_interior_view(mode == Mode.COCKPIT)
	_yaw = 0.0
	_pitch = 0.0
	_snap = true
	if remember and mode != Mode.TOP:
		GameSettings.set_value(SETTING, MODE_IDS[mode])
	mode_changed.emit(mode)


func is_chase() -> bool:
	return mode == Mode.CHASE or mode == Mode.FAR


func adjust_seat(step: float) -> void:
	seat_offset = clampf(seat_offset + step, -SEAT_RANGE, SEAT_RANGE)


## سحب الإصبع على الشاشة يدير الرأس. relative بوحدات اللوحة.
func drag_look(relative: Vector2) -> void:
	_dragging = true
	_yaw = clampf(_yaw + relative.x * 0.006, -DRAG_YAW_LIMIT, DRAG_YAW_LIMIT)
	_pitch = clampf(_pitch + relative.y * 0.004, -DRAG_PITCH_LIMIT, DRAG_PITCH_LIMIT)


func end_drag_look() -> void:
	_dragging = false


## معامل تنعيم أسّي لا يتأثر بطول الإطار.
static func smoothing(rate: float, delta: float) -> float:
	return 1.0 - exp(-rate * maxf(delta, 0.0))


## البعد ومجال الرؤية بحسب السرعة، من 0 (واقفة) إلى 1 (FAST_KMH فما فوق)، بمنحنى ناعم.
static func zoom_for(speed_kmh: float) -> float:
	var t := clampf(speed_kmh / FAST_KMH, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


func _process(delta: float) -> void:
	if car == null:
		return
	if shoulder_look != 0:
		_yaw = lerpf(_yaw, shoulder_look * SHOULDER_YAW, smoothing(LOOK_SPEED, delta))
		_pitch = lerpf(_pitch, 0.0, smoothing(LOOK_SPEED, delta))
	elif not _dragging:
		_yaw = lerpf(_yaw, 0.0, smoothing(LOOK_RETURN, delta))
		_pitch = lerpf(_pitch, 0.0, smoothing(LOOK_RETURN, delta))
	_place(delta)


func _place(delta: float) -> void:
	var body := car.global_transform
	var snap := _snap
	_snap = false
	var reversing := car.forward_speed < -REVERSE_SPEED
	_reverse = 1.0 if snap and reversing else move_toward(_reverse, 1.0 if reversing else 0.0, REVERSE_BLEND * delta)
	var target_zoom := zoom_for(car.speed_kmh())
	_zoom = target_zoom if snap else lerpf(_zoom, target_zoom, smoothing(ZOOM_RATE, delta))
	match mode:
		Mode.COCKPIT:
			_place_cockpit(body, delta, snap)
		Mode.HOOD:
			camera.fov = 70.0 + 6.0 * _zoom
			var look := Basis(Vector3.UP, PI + _yaw)
			var mount := Vector3(0, car.body_size.y * 0.72, car.body_size.z * 0.18)
			camera.global_transform = body * Transform3D(look, mount)
		Mode.TOP:
			camera.fov = 50.0
			var above := body.origin + Vector3(0, TOP_HEIGHT, 0)
			# مقدمة السيارة نحو أعلى الشاشة.
			camera.global_transform = Transform3D(Basis.looking_at(Vector3.DOWN, body.basis.z), above)
		_:
			_place_chase(body, delta, snap)


func _place_cockpit(body: Transform3D, delta: float, snap: bool) -> void:
	camera.fov = COCKPIT_FOV + 4.0 * _zoom
	# الرأس يميل قليلاً عكس التسارع (القصور الذاتي)، بلطف ودون أن يخرج من مقعده.
	var velocity := car.linear_velocity
	var accel := Vector3.ZERO if snap or delta <= 0.0 else (velocity - _last_velocity) / delta
	_last_velocity = velocity
	var local := body.basis.inverse() * accel
	var sway_target := Vector3(-local.x, 0.0, -local.z) * HEAD_SWAY
	sway_target = sway_target.limit_length(HEAD_SWAY_LIMIT)
	_sway = sway_target if snap else _sway.lerp(sway_target, smoothing(5.0, delta))
	# عند الرجوع يلتفت الرأس نحو الزجاج الخلفي (فوق الكتف الأيمن)، إلا إن كان اللاعب يدير رأسه بيده.
	var head_yaw := _yaw
	if shoulder_look == 0 and not _dragging:
		head_yaw += -REVERSE_HEAD_YAW * _smooth01(_reverse)
	# الكاميرا تنظر على محورها -Z، والسيارة تتجه +Z: ندير نصف دورة ثم نضيف التفات الرأس.
	var look := Basis(Vector3.UP, PI + head_yaw) * Basis(Vector3.RIGHT, -_pitch + COCKPIT_PITCH)
	var eye := car.driver_eye + Vector3(0, seat_offset, 0) + _sway
	camera.global_transform = body * Transform3D(look, eye)


func _place_chase(body: Transform3D, delta: float, snap: bool) -> void:
	var rig: Dictionary = YARD if overlook else (CHASE_FAR if mode == Mode.FAR else CHASE_NEAR)
	camera.fov = float(rig.fov) + float(rig.fov_fast) * _zoom
	# الالتفاف خلف السيارة: نابض أسّي نحو اتجاهها، يتقدّم قليلاً بقدر دورانها فيُرى داخل المنعطف.
	var car_yaw := atan2(body.basis.z.x, body.basis.z.z)
	var lead := clampf(car.angular_velocity.y * TURN_LEAD, -TURN_LEAD_LIMIT, TURN_LEAD_LIMIT)
	if car.forward_speed < 0.0:
		lead = 0.0
	var wanted_yaw := car_yaw + lead
	_chase_yaw = wanted_yaw if snap else lerp_angle(_chase_yaw, wanted_yaw, smoothing(YAW_STIFFNESS, delta))
	var orbit := Basis(Vector3.UP, _chase_yaw + _yaw)
	var reverse := _smooth01(_reverse)
	var distance := float(rig.distance) + float(rig.distance_fast) * _zoom - 1.2 * reverse
	var height := float(rig.height) + 1.4 * reverse
	# الارتفاع يتبع السيارة بنابض: المطبات لا تهزّ الكاميرا كلها.
	_height = body.origin.y if snap else lerpf(_height, body.origin.y, smoothing(HEIGHT_FOLLOW, delta))
	var base := Vector3(body.origin.x, _height, body.origin.z)
	var pivot := base + Vector3(0, 1.2, 0)
	var wanted := base - orbit.z * distance + Vector3(0, height, 0)
	var position := _clear_boom(pivot, wanted, delta, snap)
	# في الشارع: كاميرا واطئة تنظر إلى الأمام فيظهر الأفق والسيارة فوق العدادات. في الساحة: تطل من فوق.
	var target := base + Vector3(0, float(rig.look), 0) + orbit.z * float(rig.ahead)
	# عند الرجوع تنظر الكاميرا إلى ما خلف السيارة بدل ما أمامها.
	target = target.lerp(base - orbit.z * 3.0, reverse * 0.85)
	camera.global_transform = Transform3D(Basis(), position).looking_at(target, Vector3.UP)


## الذراع من محور خلف رأس السيارة إلى موضع الكاميرا المطلوب. إن اعترضها جسم ثابت (جدار، عمود)
## تقصر فوراً حتى أمامه، ثم تعود ببطء حين يخلو الطريق، فلا تدخل الكاميرا في المباني.
func _clear_boom(pivot: Vector3, wanted: Vector3, delta: float, snap: bool) -> Vector3:
	var arm := wanted - pivot
	var full := arm.length()
	if full < 0.01:
		return wanted
	var direction := arm / full
	var allowed := full
	var hit := boom_hit(pivot, wanted)
	if not hit.is_empty():
		allowed = clampf(pivot.distance_to(hit.position) - BOOM_MARGIN, BOOM_MIN, full)
	if snap or allowed < boom_length or boom_length <= 0.0:
		boom_length = allowed
	else:
		boom_length = move_toward(boom_length, allowed, BOOM_EXTEND * delta)
	return pivot + direction * boom_length


## أول جسم ثابت بين نقطتين (يُتجاهل جسم السيارة والمركبات المتحركة وحدّ الخريطة). فارغ إن خلا الطريق.
func boom_hit(from: Vector3, to: Vector3) -> Dictionary:
	if not is_inside_tree():
		return {}
	var space := get_world_3d().direct_space_state
	if space == null:
		return {}
	var exclude: Array[RID] = [car.get_rid()]
	for attempt in 4:
		var query := PhysicsRayQueryParameters3D.create(from, to)
		query.exclude = exclude
		query.collide_with_areas = false
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			return {}
		var collider: Object = hit.get("collider")
		var solid := is_world_geometry(collider)
		if solid:
			return hit
		exclude.append(hit.rid)
	return {}


## هل الجسم من بناء العالم (جدار، عمود، مبنى)؟ المركبات ليست منه وإن كانت أجساماً ثابتة: مركبة المرور
## AnimatableBody3D (صنف فرعي من StaticBody3D) ودورية الشرطة الواقفة StaticBody3D في مجموعة VEHICLE_GROUP.
## لو عُدّت جداراً لقفزت الكاميرا إلى داخل السيارة كلما وقفت سيارة خلفها عند الإشارة.
static func is_world_geometry(collider: Object) -> bool:
	if not (collider is StaticBody3D) or collider is AnimatableBody3D:
		return false
	var node := collider as Node
	return not (node.is_in_group("map_edge") or node.is_in_group("cone") or node.is_in_group(VEHICLE_GROUP))


static func _smooth01(t: float) -> float:
	t = clampf(t, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)
