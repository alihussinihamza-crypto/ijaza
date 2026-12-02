class_name CameraRig
extends Node3D
## كاميرات القيادة الأربع: داخل المقصورة، خلف السيارة، فوق غطاء المحرك، ومن الأعلى للركن.
## في المقصورة يلتفت الرأس بالسحب، وزرّا «نظرة» يديرانه فوق الكتف لفحص النقطة العمياء.

signal mode_changed(mode: Mode)

enum Mode { CHASE, COCKPIT, HOOD, TOP }

const SHOULDER_YAW := 1.85
const DRAG_YAW_LIMIT := 1.9
const DRAG_PITCH_LIMIT := 0.35
const LOOK_SPEED := 9.0
const LOOK_RETURN := 4.0
const CHASE_DISTANCE := 7.4
const CHASE_HEIGHT := 2.5
## في الساحة: كاميرا أعلى تنظر إلى الأسفل، فتُرى الأقماع والخطوط حول السيارة.
const YARD_DISTANCE := 6.8
const YARD_HEIGHT := 3.3
const CHASE_FOLLOW := 5.0
const TOP_HEIGHT := 19.0
const SEAT_RANGE := 0.08

## كاميرا المطاردة تطل من فوق (ساحة التدريب) بدل أن تنظر إلى الأمام (الشوارع).
var overlook := false
var car: PlayerCar
var mode: Mode = Mode.CHASE
var camera := Camera3D.new()
## -1 نظرة يمين، 1 نظرة يسار، 0 بلا نظرة.
var shoulder_look := 0
## تعديل ارتفاع المقعد بالمتر.
var seat_offset := 0.0

var _yaw := 0.0
var _pitch := 0.0
var _dragging := false
var _chase_yaw := 0.0


func setup(player_car: PlayerCar) -> void:
	car = player_car
	name = "CameraRig"
	camera.near = 0.12
	camera.far = 5000.0
	# لا ترى شمس المرايا (Atmosphere.MIRROR_SUN_LAYER): ترى الشمس ذات الظل.
	camera.cull_mask = Atmosphere.SCENE_CAMERA_MASK
	add_child(camera)
	camera.make_current()
	_chase_yaw = car.global_rotation.y
	_place(1.0)


func cycle_mode() -> void:
	set_mode(((mode + 1) % Mode.size()) as Mode)


func set_mode(new_mode: Mode) -> void:
	mode = new_mode
	car.set_interior_view(mode == Mode.COCKPIT)
	_yaw = 0.0
	_pitch = 0.0
	mode_changed.emit(mode)


func adjust_seat(step: float) -> void:
	seat_offset = clampf(seat_offset + step, -SEAT_RANGE, SEAT_RANGE)


## سحب الإصبع على الشاشة يدير الرأس. relative بوحدات اللوحة.
func drag_look(relative: Vector2) -> void:
	_dragging = true
	_yaw = clampf(_yaw + relative.x * 0.006, -DRAG_YAW_LIMIT, DRAG_YAW_LIMIT)
	_pitch = clampf(_pitch + relative.y * 0.004, -DRAG_PITCH_LIMIT, DRAG_PITCH_LIMIT)


func end_drag_look() -> void:
	_dragging = false


func _process(delta: float) -> void:
	if car == null:
		return
	if shoulder_look != 0:
		_yaw = lerpf(_yaw, shoulder_look * SHOULDER_YAW, clampf(LOOK_SPEED * delta, 0.0, 1.0))
		_pitch = lerpf(_pitch, 0.0, clampf(LOOK_SPEED * delta, 0.0, 1.0))
	elif not _dragging:
		_yaw = lerpf(_yaw, 0.0, clampf(LOOK_RETURN * delta, 0.0, 1.0))
		_pitch = lerpf(_pitch, 0.0, clampf(LOOK_RETURN * delta, 0.0, 1.0))
	_place(delta)


func _place(delta: float) -> void:
	var body := car.global_transform
	match mode:
		Mode.COCKPIT:
			camera.fov = 72.0
			# الكاميرا تنظر على محورها -Z، والسيارة تتجه +Z: ندير نصف دورة ثم نضيف التفات الرأس.
			var look := Basis(Vector3.UP, PI + _yaw) * Basis(Vector3.RIGHT, -_pitch)
			var eye := car.driver_eye + Vector3(0, seat_offset, 0)
			camera.global_transform = body * Transform3D(look, eye)
		Mode.HOOD:
			camera.fov = 70.0
			var look := Basis(Vector3.UP, PI + _yaw)
			var mount := Vector3(0, car.body_size.y * 0.72, car.body_size.z * 0.18)
			camera.global_transform = body * Transform3D(look, mount)
		Mode.TOP:
			camera.fov = 50.0
			var above := body.origin + Vector3(0, TOP_HEIGHT, 0)
			# مقدمة السيارة نحو أعلى الشاشة.
			camera.global_transform = Transform3D(Basis.looking_at(Vector3.DOWN, body.basis.z), above)
		_:
			camera.fov = 62.0
			_chase_yaw = lerp_angle(_chase_yaw, car.global_rotation.y, clampf(CHASE_FOLLOW * delta, 0.0, 1.0))
			var orbit := Basis(Vector3.UP, _chase_yaw + _yaw)
			if overlook:
				var above := body.origin - orbit.z * YARD_DISTANCE + Vector3(0, YARD_HEIGHT, 0)
				camera.global_transform = Transform3D(Basis(), above).looking_at(
					body.origin + Vector3(0, -0.5, 0) + orbit.z * 2.4, Vector3.UP)
				return
			var position := body.origin - orbit.z * CHASE_DISTANCE + Vector3(0, CHASE_HEIGHT, 0)
			# كاميرا واطئة تنظر إلى الأمام: يظهر الشارع والأفق والسماء، والسيارة في وسط الشاشة فوق لوحة العدادات.
			# (كانت أعلى وتنظر إلى الأسفل، فلا يُرى غير الإسفلت.)
			var target := body.origin + orbit.z * 3.0
			camera.global_transform = Transform3D(Basis(), position).looking_at(target, Vector3.UP)
