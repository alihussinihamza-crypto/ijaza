class_name PlayerCar
extends VehicleBody3D
## سيارة اللاعب: جسم فيزيائي بتعليق وعجلات، يُبنى كله من مواصفات في data/vehicles.json.
## المحاور: +Z للأمام، +X لليسار (المقود على اليسار)، +Y للأعلى. أصل الجسم على الأرض وسط المحورين.
##
## المحرك الجاهز لا يحدّ قوة الفرملة بقبضة الإطار، فالحدّ يُحسب هنا:
## قوة كل محور لا تتجاوز (معامل احتكاك السطح × الحمل على المحور)، مع انتقال الوزن عند الفرملة.

signal crashed(speed_kmh: float)
## الجسم الذي لمسته السيارة (مركبة مرور، جدار...)، مع سرعتها لحظتها.
signal touched(body: Node, speed_kmh: float)
signal cone_hit(cone: Node)
signal bumped(strength: float)
## نُقلت السيارة قفزاً (إنقاذ من علقة، أو إعادة إلى البداية): موضعها السابق لا يُقارَن بالجديد.
signal teleported

const AIR_DENSITY := 1.2
## أقصى تباطؤ تطلبه دواسة الفرامل (م/ث²) قبل أن تحدّه قبضة الإطار.
const MAX_BRAKE_DECEL := 12.0
const HANDBRAKE_DECEL := 5.0
const STEER_RATE := 1.9
const STEER_FALLOFF_KMH := 120.0
const STEER_MIN_FRACTION := 0.2
const ACCEL_FILTER := 10.0
## عون المقود للّمس (يفعّله DrivingHud؛ السائق الآلي والاختبارات بلا عون): سرعة الدوران في الوقوف وفي السرعة،
## ومضاعف العودة إلى الوسط، ونسبة القبضة الجانبية التي يسمح بها، والسرعة (م/ث) التي يبدأ منها حدّ القبضة.
const ASSIST_RATE_SLOW := 2.6
const ASSIST_RATE_FAST := 1.3
const ASSIST_RETURN := 1.7
const ASSIST_GRIP := 1.05
const ASSIST_MIN_SPEED := 4.0
const ABS_MIN_SPEED := 2.0
const CRASH_MIN_KMH := 4.0
const CRASH_FULL_DAMAGE_KMH := 90.0
const BUMP_MIN_JOLT := 0.5
const DAMAGE_POWER_LOSS := 0.5

const SUSPENSION_STIFFNESS := 48.0
const SUSPENSION_REST := 0.16
const SUSPENSION_TRAVEL := 0.2
const SUSPENSION_SAG := 0.06
const WHEEL_WIDTH := 0.2
const BODY_CLEARANCE := 0.2
const LOWER_BODY_FRACTION := 0.42

const GLASS := Color("1b232c")
const TYRE := Color("17191c")
const HUB := Color("9aa0a8")
const INTERIOR := Color("23262b")
const INTERIOR_TOP := Color("3a3e45")
const INTERIOR_ROOF := Color("9a968f")
const INTERIOR_PILLAR := Color("55575b")
const INTERIOR_GLASS := Color("0b0d10")
const INTERIOR_TRIM := Color("5b616b")
const STEER_MARK := Color("f2b705")
const LAMP_WHITE := Color("f4f1e4")
const LAMP_RED := Color("b3201b")
const LAMP_AMBER := Color("e08a12")

## نسب بداية المقصورة ونهايتها على طول السيارة (من -0.5 في الخلف إلى 0.5 في الأمام).
const CABIN_SPAN := {
	"hatchback": [-0.47, 0.14],
	"sedan": [-0.27, 0.13],
	"pickup": [-0.06, 0.22],
	"suv": [-0.47, 0.16],
}

var spec: Dictionary = {}
var drivetrain: Drivetrain
var controls := CarControls.new()
var input := DriverInput.new()

## معامل احتكاك السطح تحت السيارة (جاف، مبتل...).
var surface_friction := 0.7
## السرعة للأمام بالمتر/ثانية (سالبة عند الرجوع).
var forward_speed := 0.0
var odometer_m := 0.0
## الضرر الميكانيكي من 0 إلى 1.
var damage := 0.0
var abs_active := false
## تثبيت السيارة في مكانها (كخاصية Auto Hold): الفرامل كاملة ولا دفع. تستعمله المحاسبة
## حين يقف اللاعب لرجل المرور، حتى لا تزحف السيارة الأوتوماتيك وحدها وهو يردّ على الحوار.
var held := false
var traction_limited := false
## عون المقود للّمس: تفعّله واجهة القيادة، ويبقى مطفأً للسائق الآلي واختبارات الفيزياء.
var steer_assist := false
var seconds_since_start := 99.0

var wheelbase := 2.5
var track := 1.4
var body_size := Vector3(1.6, 1.5, 3.8)
var max_steer := 0.6
var driver_eye := Vector3(0.36, 1.16, 0.0)

var _gravity := 9.81
var _com_height := 0.5
var _weight_front := 0.6
var _bias_front := 0.66
var _drag_area := 0.66
var _rolling := 0.013
var _front_share := 1.0
var _front: Array[VehicleWheel3D] = []
var _rear: Array[VehicleWheel3D] = []
var _accel := 0.0
var _last_speed := 0.0
var _last_vertical := 0.0
var _was_running := false
var _lamps: Dictionary = {}
var _headlight: SpotLight3D
var _model_id := ""
var _model_scale := 1.0
var _body_visual: MeshInstance3D
var _steering_visual: Node3D
var _cabin_visual: MeshInstance3D
var _interior: Node3D


static func create(vehicle_spec: Dictionary) -> PlayerCar:
	var car := PlayerCar.new()
	car._build(vehicle_spec)
	return car


func speed_kmh() -> float:
	return absf(forward_speed) * 3.6


func is_moving() -> bool:
	return absf(forward_speed) > 0.3


## يشغّل المحرك أو يطفئه. يعيد مفتاح تلميح إن رُفض الطلب.
func toggle_engine() -> String:
	if drivetrain.engine_running:
		if is_moving():
			return "HINT_STOP_BEFORE_ENGINE_OFF"
		drivetrain.stop_engine()
		return ""
	return drivetrain.start_engine(input.clutch)


func dashboard_state() -> Dictionary:
	return {
		"engine_running": drivetrain.engine_running,
		"stalled": drivetrain.stalled,
		"seconds_since_start": seconds_since_start,
		"handbrake": controls.handbrake,
		"seatbelt": controls.seatbelt,
		"high_beam": controls.high_beam,
		"door_open": false,
		"fuel_fraction": drivetrain.fuel_l / drivetrain.fuel_tank_l,
		"coolant_c": drivetrain.coolant_c,
		"damage": damage,
	}


## في منظور الداخل تُخفى المقصورة من الخارج ويبقى غطاء المحرك ولوحة القيادة.
func set_interior_view(inside: bool) -> void:
	if _interior != null:
		_interior.visible = inside
	if _body_visual != null:
		# النموذج من داخله وجوه مقلوبة وفراغات: يُخفى ويبقى ظله على الأرض.
		_body_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if inside \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if _cabin_visual != null:
		_cabin_visual.visible = not inside


## يغيّر معامل احتكاك السطح (جاف، مبتل...) للفرملة والانعطاف معاً.
func set_surface_friction(friction: float) -> void:
	surface_friction = friction
	for wheel in _front + _rear:
		wheel.wheel_friction_slip = friction


## مواضع العجلات الأربع على الأرض (x, z): مركز كل إطار تحت محوره. يقيس بها LaneBoundaries لمس الخطوط.
func wheel_contacts() -> PackedVector2Array:
	var points := PackedVector2Array()
	for wheel in _front + _rear:
		points.append(Vector2(wheel.global_position.x, wheel.global_position.z))
	return points


func wheels_on_ground() -> int:
	var count := 0
	for wheel in _front + _rear:
		if wheel.is_in_contact():
			count += 1
	return count


func is_upright() -> bool:
	return global_basis.y.dot(Vector3.UP) > 0.96


## ينقل السيارة إلى وضعية أخرى دون تغيير حالتها (المحرك، الناقل، الضرر).
func place_at(pose: Transform3D) -> void:
	_teleport(pose)
	steering = 0.0
	forward_speed = 0.0
	_last_speed = 0.0
	_accel = 0.0


## يعيد السيارة سليمة وواقفة في موضع جديد.
func reset_to(pose: Transform3D) -> void:
	_teleport(pose)
	steering = 0.0
	damage = 0.0
	odometer_m = 0.0
	forward_speed = 0.0
	_last_speed = 0.0
	_accel = 0.0
	input.release_all()
	controls = CarControls.new()
	drivetrain = Drivetrain.new(spec)
	seconds_since_start = 99.0
	_was_running = false


## نقل جسم فيزيائي متحرك: تُكتب الوضعية في خادم الفيزياء مباشرة، وإلا أعادها المحرك في الخطوة التالية.
func _teleport(pose: Transform3D) -> void:
	global_transform = pose
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	if is_inside_tree():
		var body := get_rid()
		PhysicsServer3D.body_set_state(body, PhysicsServer3D.BODY_STATE_TRANSFORM, pose)
		PhysicsServer3D.body_set_state(body, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
		PhysicsServer3D.body_set_state(body, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
	teleported.emit()


func _physics_process(delta: float) -> void:
	forward_speed = linear_velocity.dot(global_basis.z)
	_accel = lerpf(_accel, (forward_speed - _last_speed) / delta, clampf(ACCEL_FILTER * delta, 0.0, 1.0))
	_last_speed = forward_speed
	odometer_m += absf(forward_speed) * delta

	var vertical := linear_velocity.y
	if absf(vertical - _last_vertical) > BUMP_MIN_JOLT:
		bumped.emit(absf(vertical - _last_vertical))
	_last_vertical = vertical

	controls.advance(delta)
	controls.update_steering(input.steer)
	_update_steering(delta)

	drivetrain.health = 1.0 - damage * DAMAGE_POWER_LOSS
	drivetrain.step(delta, input.throttle, input.clutch, forward_speed)
	if drivetrain.engine_running and not _was_running:
		seconds_since_start = 0.0
	_was_running = drivetrain.engine_running
	seconds_since_start += delta

	_apply_wheel_forces(delta)
	_apply_drag()


func _process(_delta: float) -> void:
	_update_lamps()
	if _steering_visual != null:
		_steering_visual.rotation.z = -input.steer * 2.4


func _update_steering(delta: float) -> void:
	var fade := clampf(speed_kmh() / STEER_FALLOFF_KMH, 0.0, 1.0)
	var limit := max_steer * lerpf(1.0, STEER_MIN_FRACTION, fade)
	if not steer_assist:
		steering = move_toward(steering, clampf(input.steer, -1.0, 1.0) * limit, STEER_RATE * delta)
		return
	steering = move_toward(steering, assisted_steering_target(input.steer, forward_speed, limit),
		assisted_steer_rate(input.steer, fade) * delta)


## عون المقود للّمس (القرار 372): زاوية العجلات لا تتجاوز ما تحمله قبضة الإطارات بهذه السرعة،
## فلا تنزلق السيارة من حركة إصبع زائدة على الطريق السريع. في الوقوف والسرعات البطيئة لا يتغير شيء.
func assisted_steering_target(steer: float, speed: float, limit: float) -> float:
	var target := clampf(steer, -1.0, 1.0) * limit
	var speed_sq := speed * speed
	if speed_sq > ASSIST_MIN_SPEED * ASSIST_MIN_SPEED:
		var grip_angle := atan(wheelbase * surface_friction * _gravity * ASSIST_GRIP / speed_sq)
		target = clampf(target, -grip_angle, grip_angle)
	return target


## سرعة دوران العجلات: أسرع في الوقوف (ركن) وأهدأ في السرعة، وعودتها إلى الوسط أسرع من خروجها منه
## كما يُرجع المقود الحقيقي نفسه.
func assisted_steer_rate(steer: float, fade: float) -> float:
	var rate := lerpf(ASSIST_RATE_SLOW, ASSIST_RATE_FAST, fade)
	if absf(steer) * max_steer < absf(steering) or signf(steer) != signf(steering):
		rate *= ASSIST_RETURN
	return rate


func _apply_wheel_forces(delta: float) -> void:
	# الحمل على كل محور: الوزن الساكن، ناقص ما ينتقل للخلف عند التسارع (أو يزيد للأمام عند الفرملة).
	var weight := mass * _gravity * maxf(global_basis.y.dot(Vector3.UP), 0.0)
	var transfer := mass * _accel * _com_height / wheelbase
	var load_front := clampf(weight * _weight_front - transfer, 0.0, weight)
	var load_rear := weight - load_front
	var grip_front := surface_friction * load_front
	var grip_rear := surface_friction * load_rear

	var pedal := clampf(input.brake, 0.0, 1.0)
	var asked_front := pedal * mass * MAX_BRAKE_DECEL * _bias_front
	var asked_rear := pedal * mass * MAX_BRAKE_DECEL * (1.0 - _bias_front)
	abs_active = pedal > 0.1 and absf(forward_speed) > ABS_MIN_SPEED and asked_front > grip_front
	var brake_front := minf(asked_front, grip_front)
	var brake_rear := minf(asked_rear, grip_rear)
	if controls.handbrake:
		brake_rear = maxf(brake_rear, minf(mass * HANDBRAKE_DECEL, grip_rear))
	if drivetrain.is_parked():
		# وضع P يقفل العجلات الدافعة.
		if _front_share > 0.0:
			brake_front = grip_front
		if _front_share < 1.0:
			brake_rear = grip_rear
	brake_front += _rolling * load_front + drivetrain.engine_brake_force * _front_share
	brake_rear += _rolling * load_rear + drivetrain.engine_brake_force * (1.0 - _front_share)
	var drive := drivetrain.drive_force
	if held:
		brake_front = grip_front
		brake_rear = grip_rear
		drive = 0.0

	traction_limited = false
	_drive_axle(_front, drive * _front_share, brake_front, grip_front, delta)
	_drive_axle(_rear, drive * (1.0 - _front_share), brake_rear, grip_rear, delta)


## يوزّع الدفع والفرملة على عجلتَي المحور. المحرك الجاهز يتجاهل الفرملة على عجلة تدفع،
## فتُطرح الفرملة من الدفع هنا ويُرسَل الصافي فقط.
func _drive_axle(wheels: Array[VehicleWheel3D], drive: float, brake: float, grip: float, delta: float) -> void:
	if absf(drive) > grip:
		traction_limited = true
		drive = signf(drive) * grip
	var net := absf(drive) - minf(brake, grip)
	for wheel in wheels:
		if net > 0.0:
			wheel.engine_force = signf(drive) * net / wheels.size()
			wheel.brake = 0.0
		else:
			wheel.engine_force = 0.0
			# قيمة brake في المحرك دفعة لكل خطوة فيزياء (نيوتن × ثانية)، لا قوة.
			wheel.brake = -net / wheels.size() * delta

func _apply_drag() -> void:
	var speed := linear_velocity.length()
	if speed > 0.1:
		apply_central_force(-linear_velocity / speed * 0.5 * AIR_DENSITY * _drag_area * speed * speed)


func _on_body_entered(body: Node) -> void:
	if body.is_in_group("cone"):
		cone_hit.emit(body)
		return
	if body.is_in_group("map_edge"):
		# حدّ منطقة القيادة ليس عائقاً في الشارع: يوقف السيارة ولا يُحسب اصطداماً ولا ضرراً.
		return
	var kmh := absf(_last_speed) * 3.6
	touched.emit(body, kmh)
	if kmh < CRASH_MIN_KMH:
		return
	damage = minf(damage + kmh / CRASH_FULL_DAMAGE_KMH, 1.0)
	crashed.emit(kmh)


# ---------------------------------------------------------------------------
# البناء من المواصفات
# ---------------------------------------------------------------------------

func _build(vehicle_spec: Dictionary) -> void:
	spec = vehicle_spec
	name = "PlayerCar"
	var body: Dictionary = spec.get("body", {})
	wheelbase = body.get("wheelbase", 2.5)
	track = body.get("track", 1.4)
	body_size = Vector3(body.get("width", 1.6), body.get("height", 1.5), body.get("length", 3.8))
	max_steer = deg_to_rad(spec.get("max_steer_deg", 33.0))
	var eye: Array = spec.get("driver_eye", [0.36, 1.16, 0.0])
	driver_eye = Vector3(eye[0], eye[1], eye[2])

	_gravity = ContentDB.get_doc("physics").get("gravity", 9.81)
	_com_height = spec.get("com_height", 0.5)
	_weight_front = spec.get("weight_front", 0.6)
	_bias_front = spec.get("brake_bias_front", 0.66)
	_drag_area = spec.get("drag_area", 0.66)
	_rolling = spec.get("rolling_resistance", 0.013)
	_front_share = {"fwd": 1.0, "rwd": 0.0, "awd": 0.5}.get(spec.get("drive", "fwd"), 1.0)

	mass = spec.get("mass_kg", 1000.0)
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, _com_height, wheelbase * (_weight_front - 0.5))
	# التخميد الافتراضي للمحرك يعمل كفرملة وهمية. مقاومة الهواء تُحسب في _apply_drag.
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp = 0.2
	contact_monitor = true
	max_contacts_reported = 6
	body_entered.connect(_on_body_entered)

	drivetrain = Drivetrain.new(spec)
	_build_body(body)
	_build_wheels()
	_build_lamps()
	_build_interior()
	_build_shadow()


func _build_body(body: Dictionary) -> void:
	var color := Color(str(body.get("color", "2f78cc")))
	var style: String = body.get("style", "hatchback")
	var span: Array = CABIN_SPAN.get(style, CABIN_SPAN["hatchback"])
	var lower_height := body_size.y * LOWER_BODY_FRACTION
	var lower_center := Vector3(0.0, BODY_CLEARANCE + lower_height * 0.5, 0.0)
	var lower_size := Vector3(body_size.x, lower_height, body_size.z)
	var cabin_bottom := BODY_CLEARANCE + lower_height
	var cabin_height := body_size.y - cabin_bottom
	var span_rear: float = span[0]
	var span_front: float = span[1]
	var cabin_length := (span_front - span_rear) * body_size.z
	var cabin_center := Vector3(0.0, cabin_bottom + cabin_height * 0.5, (span_rear + span_front) * 0.5 * body_size.z)
	var cabin_size := Vector3(body_size.x * 0.9, cabin_height, cabin_length)

	_add_collision_box(lower_center, lower_size)
	_add_collision_box(cabin_center, cabin_size)

	var model := str(body.get("model", ""))
	if VehicleModels.has(model):
		# نموذج حقيقي، يُكبَّر حتى تطابق قاعدة عجلاته قاعدة عجلات السيارة، ومنتصف محوريه فوق أصلها.
		var data := VehicleModels.info(model)
		_model_id = model
		_model_scale = wheelbase / float(data.get("wheelbase", wheelbase))
		_body_visual = VehicleModels.instance(model, color, "Body")
		_body_visual.name = "Body"
		_body_visual.scale = Vector3.ONE * _model_scale
		_body_visual.position = Vector3(0, 0, -(float(data.get("axle_front", 0.0)) + float(data.get("axle_rear", 0.0))) * 0.5 * _model_scale)
		add_child(_body_visual)
		return
	# بلا نموذج: الهيكل والمقصورة شبكتان مبنيتان بالكود. المقصورة تُخفى في منظور الداخل حتى لا تحجب الرؤية.
	var builder := MeshBuilder.new()
	var cabin := MeshBuilder.new()
	CarMesh.build(builder, cabin, Transform3D(), body_size, color, style, {
		"wheels": false, "wheelbase": wheelbase, "wheel_radius": float(spec.get("wheel_radius", 0.3)),
	})
	add_child(builder.build_instance("Body"))
	_cabin_visual = cabin.build_instance("Cabin")
	add_child(_cabin_visual)


func _add_collision_box(center: Vector3, size: Vector3) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = center
	add_child(shape)


func _build_wheels() -> void:
	var radius: float = spec.get("wheel_radius", 0.3)
	var wheel_mesh := _make_wheel_mesh(radius)
	var damping := 2.0 * sqrt(SUSPENSION_STIFFNESS)
	for end: float in [1.0, -1.0]:
		for side: float in [1.0, -1.0]:
			var wheel := VehicleWheel3D.new()
			wheel.name = "Wheel%s%s" % ["Front" if end > 0.0 else "Rear", "Left" if side > 0.0 else "Right"]
			wheel.position = Vector3(side * track * 0.5, radius + SUSPENSION_REST - SUSPENSION_SAG, end * wheelbase * 0.5)
			wheel.wheel_radius = radius
			wheel.wheel_rest_length = SUSPENSION_REST
			wheel.suspension_travel = SUSPENSION_TRAVEL
			wheel.suspension_stiffness = SUSPENSION_STIFFNESS
			wheel.suspension_max_force = mass * _gravity * 1.6
			wheel.damping_compression = 0.3 * damping
			wheel.damping_relaxation = 0.5 * damping
			wheel.wheel_friction_slip = surface_friction
			wheel.wheel_roll_influence = 0.12
			wheel.use_as_steering = end > 0.0
			wheel.use_as_traction = false
			var visual: MeshInstance3D
			if _model_id == "":
				visual = MeshInstance3D.new()
				visual.mesh = wheel_mesh
			else:
				# عجلة النموذج: وجهها الخارجي إلى جهتها، وتدخل قليلاً إن كان محور النموذج أضيق من محور الفيزياء.
				var data := VehicleModels.info(_model_id)
				visual = VehicleModels.instance(_model_id, Color.WHITE, "Wheel")
				var wheel_scale := radius / float(data.get("wheel_radius", radius))
				var faces := 1.0 if signf(side) == signf(float(data.get("wheel_side", 1.0))) else -1.0
				visual.transform = Transform3D(Basis(Vector3.UP, 0.0 if faces > 0.0 else PI).scaled(Vector3.ONE * wheel_scale),
					Vector3(-side * maxf(track - float(data.get("track", track)) * _model_scale, 0.0) * 0.5, 0, 0))
			wheel.add_child(visual)
			add_child(wheel)
			if end > 0.0:
				_front.append(wheel)
			else:
				_rear.append(wheel)


func _make_wheel_mesh(radius: float) -> ArrayMesh:
	var builder := MeshBuilder.new()
	# محور الأسطوانة Y، والعجلة تدور حول X: نديرها ربع دورة.
	var axle := Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3.ZERO)
	builder.add_cylinder(axle, radius, WHEEL_WIDTH, 14, TYRE)
	# جنط بخمسة أذرع على الوجهين: دوران العجلة يُرى من أذرعه.
	for side: float in [1.0, -1.0]:
		CarMesh.add_rim(builder, Transform3D(Basis(), Vector3(side * (WHEEL_WIDTH * 0.5 - 0.105), 0, 0)), Vector3.ZERO, side, radius)
	return builder.build()


func _build_lamps() -> void:
	var half_width := body_size.x * 0.5
	var half_length := body_size.z * 0.5
	var height := BODY_CLEARANCE + body_size.y * LOWER_BODY_FRACTION * 0.7
	var inner := half_width - 0.42
	var outer := half_width - 0.14
	if _body_visual == null:
		# بلا نموذج: مصابيح صناديق صغيرة على الهيكل المبني بالكود. النموذج مصابيحه فيه.
		_lamps["head"] = _make_lamp("HeadLamps", LAMP_WHITE, [
			Vector3(inner, height, half_length), Vector3(-inner, height, half_length)], Vector3(0.3, 0.14, 0.04))
		_lamps["brake"] = _make_lamp("BrakeLamps", LAMP_RED, [
			Vector3(inner, height, -half_length), Vector3(-inner, height, -half_length)], Vector3(0.3, 0.14, 0.04))
		_lamps["left"] = _make_lamp("IndicatorsLeft", LAMP_AMBER, [
			Vector3(outer, height, half_length), Vector3(outer, height, -half_length)], Vector3(0.16, 0.14, 0.05))
		_lamps["right"] = _make_lamp("IndicatorsRight", LAMP_AMBER, [
			Vector3(-outer, height, half_length), Vector3(-outer, height, -half_length)], Vector3(0.16, 0.14, 0.05))
	# المصابيح الأمامية تضيء الطريق فعلاً: ضوء واحد بلا ظل، يكفي العارض الخفيف.
	_headlight = SpotLight3D.new()
	_headlight.name = "Headlight"
	_headlight.position = Vector3(0, height + 0.1, half_length + 0.05)
	_headlight.rotation = Vector3(deg_to_rad(-5.0), PI, 0)
	_headlight.light_color = Color("fff0d2")
	_headlight.spot_angle = 42.0
	_headlight.spot_angle_attenuation = 0.7
	_headlight.spot_attenuation = 0.45
	_headlight.shadow_enabled = false
	_headlight.visible = false
	add_child(_headlight)


func _make_lamp(node_name: String, color: Color, positions: Array, size: Vector3) -> StandardMaterial3D:
	var builder := MeshBuilder.new()
	for position: Vector3 in positions:
		builder.add_box(Transform3D(Basis(), position), size, Color.WHITE)
	var instance := builder.build_instance(node_name)
	var material := StandardMaterial3D.new()
	material.albedo_color = color.darkened(0.45)
	material.emission = color
	material.emission_energy_multiplier = 1.6
	instance.material_override = material
	add_child(instance)
	return material


## مقصورة السائق لمنظور المقعد (القرار 371): غطاء المحرك بلون السيارة، لوحة قيادة بغطاء عدادات وشاشة وسطى،
## قائما الزجاج الأمامي، حافة السقف ومرآة داخلية، وحافتا البابين، ومقود على عموده يدور مع المدخل.
## تُرى في منظور المقعد وحده، ونموذج السيارة يُخفى عندها (يبقى ظله) لأن داخله لا يُرى من المقعد.
func _build_interior() -> void:
	_interior = Node3D.new()
	_interior.name = "Interior"
	_interior.visible = false
	add_child(_interior)
	var eye := driver_eye
	var width := body_size.x
	var dash_z := eye.z + 0.62
	var dash_top := eye.y - 0.3
	var paint := Color(str((spec.get("body", {}) as Dictionary).get("color", "2f78cc")))
	var builder := MeshBuilder.new()
	# غطاء المحرك: من أسفل الزجاج الأمامي حتى مقدمة السيارة، ينحدر قليلاً.
	var hood_back := Vector3(0.0, dash_top - 0.03, dash_z + 0.32)
	var hood_front := Vector3(0.0, BODY_CLEARANCE + body_size.y * LOWER_BODY_FRACTION + 0.02, body_size.z * 0.5 - 0.12)
	var hood_mid := (hood_back + hood_front) * 0.5
	var hood_tilt := atan2(hood_back.y - hood_front.y, hood_front.z - hood_back.z)
	builder.add_box(Transform3D(Basis(Vector3.RIGHT, hood_tilt), hood_mid),
		Vector3(width * 0.9, 0.04, hood_back.distance_to(hood_front)), paint)
	# جسم اللوحة وسطحها الأعلى بلون أفتح قليلاً، كجلد صناعي.
	builder.add_box(Transform3D(Basis(), Vector3(0.0, dash_top - 0.19, dash_z + 0.12)), Vector3(width * 0.92, 0.36, 0.5), INTERIOR)
	builder.add_box(Transform3D(Basis(Vector3.RIGHT, -0.18), Vector3(0.0, dash_top - 0.005, dash_z + 0.1)), Vector3(width * 0.92, 0.04, 0.54), INTERIOR_TOP)
	# غطاء العدادات أمام السائق، ووجه زجاجي داكن تحته.
	builder.add_box(Transform3D(Basis(Vector3.RIGHT, -0.12), Vector3(eye.x, dash_top + 0.05, dash_z - 0.02)), Vector3(0.44, 0.035, 0.2), INTERIOR_TOP)
	builder.add_box(Transform3D(Basis(), Vector3(eye.x, dash_top + 0.0, dash_z + 0.06)), Vector3(0.4, 0.1, 0.04), INTERIOR_GLASS)
	# الشاشة الوسطى وفتحات التهوية.
	builder.add_box(Transform3D(Basis(Vector3.RIGHT, 0.25), Vector3(0.0, dash_top - 0.06, dash_z - 0.1)), Vector3(0.24, 0.14, 0.025), INTERIOR_GLASS)
	builder.add_box(Transform3D(Basis(), Vector3(0.0, dash_top - 0.42, dash_z - 0.28)), Vector3(0.26, 0.3, 0.5), INTERIOR)
	for side: float in [1.0, -1.0]:
		builder.add_box(Transform3D(Basis(), Vector3(side * width * 0.36, dash_top - 0.08, dash_z - 0.13)), Vector3(0.16, 0.05, 0.02), INTERIOR_TRIM)
		# قائم الزجاج الأمامي: من زاوية اللوحة إلى حافة السقف، بلون البطانة.
		var foot := Vector3(side * width * 0.47, dash_top + 0.01, dash_z + 0.26)
		var head := Vector3(side * width * 0.45, eye.y + 0.32, eye.z + 0.36)
		_add_beam(builder, foot, head, Vector2(0.06, 0.05), INTERIOR_PILLAR)
		# حافة الباب.
		var sill_length := dash_z - eye.z + 0.7
		builder.add_box(Transform3D(Basis(), Vector3(side * width * 0.47, dash_top - 0.03, dash_z - sill_length * 0.5)), Vector3(0.09, 0.07, sill_length), INTERIOR_TOP)
		# إطار الباب العلوي من القائم إلى الخلف.
		builder.add_box(Transform3D(Basis(), Vector3(side * width * 0.44, eye.y + 0.33, eye.z - 0.2)), Vector3(0.06, 0.05, 1.0), INTERIOR_PILLAR)
	# حافة السقف فوق الزجاج والمرآة الداخلية عليها.
	builder.add_box(Transform3D(Basis(), Vector3(0.0, eye.y + 0.37, eye.z + 0.2)), Vector3(width * 0.9, 0.04, 0.24), INTERIOR_ROOF)
	builder.add_box(Transform3D(Basis(), Vector3(0.0, eye.y + 0.31, eye.z + 0.36)), Vector3(0.025, 0.08, 0.025), INTERIOR)
	builder.add_box(Transform3D(Basis(Vector3.UP, 0.12), Vector3(0.02, eye.y + 0.25, eye.z + 0.38)), Vector3(0.26, 0.07, 0.03), INTERIOR)
	_interior.add_child(builder.build_instance("Dashboard"))

	# المقود: عمود مائل من اللوحة، وعليه الحلقة تدور حول محور العمود.
	var column := Node3D.new()
	column.name = "SteeringColumn"
	column.position = Vector3(eye.x, eye.y - 0.34, eye.z + 0.5)
	column.rotation.x = -0.42
	_interior.add_child(column)
	var shaft := MeshBuilder.new()
	shaft.add_cylinder(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0, 0.14)), 0.035, 0.26, 8, INTERIOR)
	column.add_child(shaft.build_instance("Shaft"))
	var wheel_builder := MeshBuilder.new()
	var rim := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO)
	wheel_builder.add_cylinder(rim, 0.185, 0.032, 24, TYRE)
	wheel_builder.add_cylinder(Transform3D(rim.basis, Vector3(0, 0, 0.01)), 0.15, 0.02, 24, INTERIOR_TOP)
	wheel_builder.add_cylinder(Transform3D(rim.basis, Vector3(0, 0, -0.01)), 0.06, 0.05, 12, INTERIOR)
	wheel_builder.add_box(Transform3D(Basis(), Vector3(0, -0.01, 0.0)), Vector3(0.31, 0.045, 0.03), INTERIOR_TRIM)
	wheel_builder.add_box(Transform3D(Basis(), Vector3(0, -0.09, 0)), Vector3(0.05, 0.15, 0.03), INTERIOR_TRIM)
	# علامة أعلى الحلقة: يرى السائق مقدار دوران المقود.
	wheel_builder.add_box(Transform3D(Basis(), Vector3(0, 0.18, -0.02)), Vector3(0.022, 0.014, 0.012), STEER_MARK)
	_steering_visual = wheel_builder.build_instance("SteeringWheel")
	column.add_child(_steering_visual)


func _add_beam(builder: MeshBuilder, from: Vector3, to: Vector3, section: Vector2, color: Color) -> void:
	var along := to - from
	var y := along.normalized()
	var x := y.cross(Vector3.FORWARD).normalized()
	if x.length() < 0.5:
		x = Vector3.RIGHT
	var z := x.cross(y).normalized()
	builder.add_box(Transform3D(Basis(x, y, z), (from + to) * 0.5), Vector3(section.x, along.length(), section.y), color)


## ظل بسيط تحت السيارة بدل الظلال الحية المكلفة على الهواتف الضعيفة.
func _build_shadow() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(body_size.x + 0.5, body_size.z + 0.5)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(0, 0, 0, 0.32)
	quad.material = material
	var shadow := MeshInstance3D.new()
	shadow.name = "Shadow"
	shadow.mesh = quad
	shadow.rotation.x = -PI * 0.5
	shadow.position = Vector3(0, 0.04, 0)
	add_child(shadow)


func _update_lamps() -> void:
	if _headlight == null:
		return
	var braking := input.brake > 0.05
	var lights_on := controls.lights != CarControls.Lights.OFF
	_headlight.visible = controls.lights == CarControls.Lights.LOW
	_headlight.spot_range = 75.0 if controls.high_beam else 40.0
	_headlight.light_energy = 26.0 if controls.high_beam else 17.0
	if _body_visual != null:
		# مصابيح النموذج: تتوهج ليلاً حين تُشغَّل الأضواء، والخلفية بالفرامل، والجانبان بالإشارة.
		VehicleModels.set_param(_body_visual, &"lamps", 1.0 if lights_on else 0.0)
		VehicleModels.set_param(_body_visual, &"brake", 1.0 if braking else 0.0)
		var left := controls.left_lamp_on()
		var right := controls.right_lamp_on()
		VehicleModels.set_param(_body_visual, &"turn", 2.0 if left and right else (1.0 if left else (-1.0 if right else 0.0)))
		return
	_lamps["brake"].emission_enabled = braking or lights_on
	_lamps["brake"].emission_energy_multiplier = 2.2 if braking else 0.6
	_lamps["head"].emission_enabled = lights_on
	_lamps["head"].emission_energy_multiplier = 2.4 if controls.high_beam else (1.6 if controls.lights == CarControls.Lights.LOW else 0.5)
	_lamps["left"].emission_enabled = controls.left_lamp_on()
	_lamps["right"].emission_enabled = controls.right_lamp_on()
