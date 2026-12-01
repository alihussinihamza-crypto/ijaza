class_name AmbulanceView
extends Node3D
## الإسعاف يحضر إلى ماشٍ صدمته سيارة اللاعب: سيارة إسعاف تسير على الطريق إليه وتقف دونه،
## ينزل مسعف ويمشي إليه، ثم يُنقل. بلا دماء ولا إصابة ظاهرة: شخص سقط، وإسعاف حضر.

signal finished

const SPEED := 13.0
const STOP_SHORT_M := 9.0
const BACK_M := 85.0
const BODY := Color("f5f5f2")
const STRIPE := Color("c8372d")
const BLINK_HZ := 3.0
const MEDIC_SPEED := 1.7
const TEND_S := 3.5
## المسافة التي يتركها المسعف بينه وبين جنب السيارة، وأقصى ما يمشيه قبل أن يبدأ عمله حيث وصل.
const MEDIC_CLEARANCE := 0.55
const MEDIC_PATIENCE_S := 25.0
## كم ينتظر الإسعاف خلف مركبة واقفة في مساره قبل أن ينزل المسعف من حيث وقف.
const QUEUE_PATIENCE_S := 1.5
const MODEL := "van"
const LENGTH := 5.2

var active := false

var _van := Node3D.new()
var _lamps: Array[MeshInstance3D] = []
var _medic: Node3D
var _medic_player: AnimationPlayer
var _path := PackedVector2Array()
var _travelled := 0.0
var _length := 0.0
var _target := Vector2.ZERO
var _beside := Vector2.ZERO
var _avoid: Array[Dictionary] = []
var _walked := 0.0
var _waited := 0.0
## من يعطي أجسام المركبات الآن (RoadMap._vehicle_bodies): الإسعاف يقف خلف من أمامه، والمسعف يدور حولها.
var bodies := Callable()
var _state := 0
var _timer := 0.0
var _siren := AudioStreamPlayer.new()
var _blink := 0.0


func _ready() -> void:
	name = "Ambulance"
	_build_van()
	_van.visible = false
	add_child(_van)
	_siren.stream = LawAudio.make_siren_loop()
	_siren.pitch_scale = 1.25
	_siren.volume_db = -15.0
	_siren.bus = AudioMix.EFFECTS_BUS
	add_child(_siren)


## يستدعي الإسعاف إلى نقطة على الطريق. network: شبكة المسارات التي يسير عليها.
## beside: أين يقف المسعف (بجانب المصاب). avoid: أجسام يدور حولها ولا يمرّ من خلالها (سيارة اللاعب)،
## بصيغة أجسام المشاة: position, heading, half.
func call_to(target: Vector2, network: RoadNetwork, beside: Vector2 = Vector2.INF, avoid: Array[Dictionary] = []) -> void:
	if active:
		return
	active = true
	_target = target
	_beside = target if beside == Vector2.INF else beside
	_avoid = avoid
	_walked = 0.0
	_waited = 0.0
	_path = _route_to(target, network)
	_length = 0.0
	for i in _path.size() - 1:
		_length += _path[i].distance_to(_path[i + 1])
	_travelled = 0.0
	_state = 0
	_van.visible = true
	_siren.play()
	_place()


## جسم الإسعاف الواقف، ليقف المرور دونه ويدور المشاة حوله. فارغ ما لم يكن في المشهد.
func obstacles() -> Array[Dictionary]:
	if not active:
		return []
	var point := Vector2(_van.global_position.x, _van.global_position.z)
	var forward := Vector2(_van.global_basis.z.x, _van.global_basis.z.z)
	var found: Array[Dictionary] = [{"position": point, "velocity": Vector2.ZERO, "radius": 2.6, "heading": forward, "half": Vector2(1.1, LENGTH * 0.5)}]
	if _medic != null:
		# المسعف في الشارع: المرور يقف دونه، والمشاة يتنحّون عنه.
		var at := _medic.global_position
		found.append({"position": Vector2(at.x, at.z), "velocity": Vector2.ZERO, "radius": 0.5, "person": true})
	return found


func _physics_process(delta: float) -> void:
	if not active:
		return
	_blink += delta
	var red := fmod(_blink * BLINK_HZ, 1.0) < 0.5
	for i in _lamps.size():
		_lamps[i].visible = red == (i % 2 == 0)
	match _state:
		0:
			# على الطريق: يخفّف وهو يقترب ويقف دون المصاب.
			var left := _length - STOP_SHORT_M - _travelled
			var speed := minf(SPEED, sqrt(maxf(2.0 * 3.5 * left, 0.0)) + 0.4)
			# أمامه مركبة في مساره: ينتظر خلفها، وإن بقيت واقفة نزل المسعف من هنا. لا يقف داخل سيارة.
			var blocked := _blocked_ahead()
			_waited = _waited + delta if blocked else 0.0
			if not blocked:
				_travelled += speed * delta
			_place()
			if left <= 0.05 or _waited > QUEUE_PATIENCE_S:
				_state = 1
				_siren.stop()
				_spawn_medic()
		1:
			# المسعف يمشي إلى المصاب.
			var goal := Vector3(_beside.x, 0.02, _beside.y)
			var to_goal := goal - _medic.global_position
			to_goal.y = 0.0
			_walked += delta
			# إن طال الطريق (محاصر بين سيارات) يبدأ عمله من حيث وصل: اللعبة لا تعلق.
			if to_goal.length() < 0.35 or _walked > MEDIC_PATIENCE_S:
				_state = 2
				_timer = TEND_S
				if _medic_player != null:
					_medic_player.play("idle", 0.3)
			else:
				var step := _around_cars(to_goal)
				_medic.global_transform = Transform3D(Basis(Vector3.UP, atan2(step.x, step.z)), _medic.global_position + step * MEDIC_SPEED * delta)
		2:
			_timer -= delta
			if _timer <= 0.0:
				_state = 3
				finished.emit()


## هل أمام مقدمة الإسعاف مركبة (غيره)؟
func _blocked_ahead() -> bool:
	if not bodies.is_valid():
		return false
	var here := Vector2(_van.global_position.x, _van.global_position.z)
	var nose := _along(_travelled + LENGTH * 0.5 + 1.6)
	for body: Dictionary in bodies.call():
		if (body.position as Vector2).distance_to(here) < 1.0:
			continue
		if PedestrianSim._inside(body, nose, 0.5):
			return true
	return false


## الأجسام التي يدور المسعف حولها الآن: كل المركبات إن عُرف مصدرها (عدا الإسعاف نفسه)، وإلا ما أُعطي عند الاستدعاء.
func _obstacles_now() -> Array[Dictionary]:
	if not bodies.is_valid():
		return _avoid
	var here := Vector2(_van.global_position.x, _van.global_position.z)
	var found: Array[Dictionary] = []
	for body: Dictionary in bodies.call():
		if (body.position as Vector2).distance_to(here) >= 1.0:
			found.append(body)
	return found


## يعيد الإسعاف إلى حاله قبل الاستدعاء (قيادة جديدة في المشهد نفسه).
func reset() -> void:
	active = false
	_state = 0
	_waited = 0.0
	if _van != null:
		_van.visible = false
	_siren.stop()
	if _medic != null:
		_medic.queue_free()
		_medic = null
		_medic_player = null


## اتجاه خطوة المسعف: نحو هدفه، وإن اعترضته سيارة سار بمحاذاة جنبها حتى يتجاوزها (لا يمرّ من خلالها).
func _around_cars(to_goal: Vector3) -> Vector3:
	var step := to_goal.normalized()
	var here := Vector2(_medic.global_position.x, _medic.global_position.z)
	var probe := here + Vector2(step.x, step.z) * 0.9
	for body: Dictionary in _obstacles_now():
		var heading: Vector2 = body.heading
		var side := Vector2(-heading.y, heading.x)
		var half: Vector2 = (body.half as Vector2) + Vector2(MEDIC_CLEARANCE, MEDIC_CLEARANCE)
		var offset: Vector2 = probe - (body.position as Vector2)
		if absf(offset.dot(side)) >= half.x or absf(offset.dot(heading)) >= half.y:
			continue
		var mine: Vector2 = here - (body.position as Vector2)
		var flank := 1.0 if mine.dot(side) >= 0.0 else -1.0
		var along := 1.0 if Vector2(to_goal.x, to_goal.z).dot(heading) >= 0.0 else -1.0
		# ما دام خلف السيارة أو أمامها يخرج إلى جنبها أولاً، ثم يسير بمحاذاتها.
		var outward := 1.0 if absf(mine.dot(side)) < half.x else 0.0
		var direction := (heading * along * (1.0 - 0.6 * outward) + side * flank * outward).normalized()
		return Vector3(direction.x, 0.0, direction.y)
	return step


func _place() -> void:
	var at := _along(_travelled)
	var ahead := _along(_travelled + 1.5)
	var forward := (ahead - at).normalized() if ahead.distance_to(at) > 0.01 else Vector2(0, 1)
	_van.global_transform = Transform3D(Basis(Vector3.UP, atan2(forward.x, forward.y)), Vector3(at.x, 0.0, at.y))


func _along(distance: float) -> Vector2:
	var left := clampf(distance, 0.0, _length)
	for i in _path.size() - 1:
		var span := _path[i].distance_to(_path[i + 1])
		if left <= span:
			return _path[i].lerp(_path[i + 1], left / maxf(span, 0.001))
		left -= span
	return _path[_path.size() - 1] if not _path.is_empty() else _target


## طريق على المسارات ينتهي عند النقطة: المسار الأقرب إليها، ثم ما يصبّ فيه رجوعاً حتى BACK_M.
func _route_to(target: Vector2, network: RoadNetwork) -> PackedVector2Array:
	var found := network.locate(target, 14.0)
	if found.is_empty():
		return PackedVector2Array([target - Vector2(0, BACK_M), target])
	var segment: LaneSegment = found.segment
	var points := PackedVector2Array([segment.position_at(float(found.s))])
	var s := float(found.s)
	var gathered := 0.0
	var hops := 0
	while gathered < BACK_M and hops < 24:
		# نقاط هذا المقطع من الموضع رجوعاً إلى بدايته.
		var step := 2.0
		while s > 0.0 and gathered < BACK_M:
			s = maxf(s - step, 0.0)
			points.insert(0, segment.position_at(s))
			gathered += step
		var before: LaneSegment = null
		for other in network.segments:
			if other.next.has(segment) and (before == null or other.turn == LaneSegment.Turn.STRAIGHT):
				before = other
		if before == null:
			break
		segment = before
		s = segment.length
		hops += 1
	return points


func _spawn_medic() -> void:
	var record := PeopleModels.staff("medic")
	if record.is_empty():
		# بلا نموذج مسعف: الإسعاف وحده يكفي، وننتظر مدة الإسعاف.
		_state = 2
		_timer = TEND_S + 2.0
		return
	_medic = PeopleModels.instance(record)
	add_child(_medic)
	_medic_player = _medic.find_child("Player", true, false) as AnimationPlayer
	_medic_player.play("walk")
	_medic_player.speed_scale = MEDIC_SPEED / PeopleModels.walk_speed()
	for node in _medic.find_children("*", "MeshInstance3D", true, false):
		(node as MeshInstance3D).visibility_range_end = 0.0
	_medic.global_position = _van.global_position + _van.global_basis.x * -1.6 + _van.global_basis.z * 1.0


func _build_van() -> void:
	if VehicleModels.has(MODEL):
		_van.add_child(VehicleModels.instance(MODEL, BODY, "Full", LENGTH))
	else:
		var builder := MeshBuilder.new()
		WorldProps.add_car(builder, Transform3D(), Vector3(2.0, 2.0, LENGTH), BODY, "minibus")
		_van.add_child(builder.build_instance("Body"))
	var trim := MeshBuilder.new()
	# شريط أحمر على الجانبين، وقاعدة الأضواء على السقف.
	for side: float in [-1.0, 1.0]:
		trim.add_box(Transform3D(Basis(), Vector3(side * 1.19, 1.15, -0.4)), Vector3(0.03, 0.26, 3.4), STRIPE)
	trim.add_box(Transform3D(Basis(), Vector3(0, 2.02, 0.9)), Vector3(1.3, 0.1, 0.34), Color("23262b"))
	_van.add_child(trim.build_instance("Trim"))
	for i in 2:
		var lamp := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.5, 0.16, 0.3)
		lamp.mesh = mesh
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = Color("ff2d2d") if i == 0 else Color("2d6bff")
		lamp.material_override = material
		lamp.position = Vector3(-0.36 + 0.72 * i, 2.14, 0.9)
		_van.add_child(lamp)
		_lamps.append(lamp)
	for side: float in [-1.0, 1.0]:
		var label := Label3D.new()
		label.text = "AMBULANCE_SIGN"
		label.font = UiTheme.font_bold
		label.font_size = 64
		label.pixel_size = 0.006
		label.outline_size = 0
		label.modulate = STRIPE
		label.shaded = false
		label.double_sided = false
		label.transform = Transform3D(Basis(Vector3.UP, side * PI * 0.5), Vector3(side * 1.215, 1.55, -0.4))
		_van.add_child(label)
