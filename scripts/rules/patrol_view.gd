class_name PatrolView
extends Node3D
## دورية المرور ورجل المرور: مجسّمان بسيطان يتبعان منطق الإيقاف (PoliceStop).
## الدورية تظهر خلف اللاعب وتتبع أثره، ورجل المرور يمشي من بابها إلى نافذة السائق ويحيّي.
## بلا شعارات رسمية: ألوان عامة من تصميمنا. المجسّمان مؤقتان (انظر ASSET_WISHLIST).

const BODY := Color("f3f4f1")
const BAND := Color("1c3f73")
## لون السترة والبشرة مأخوذان من الصورة المرجعية.
const NAVY := Color("2a2f55")
const SKIN := Color("c9a091")
const HAIR := Color("1a1512")
const HEAD_CENTRE := Vector3(0, 1.625, 0.005)
const HEAD_RADII := Vector3(0.104, 0.135, 0.115)
## الصورة الواقفة محفوظة بنصف مقاس الأصل: 600 بكسل لكل متر.
const STANDEE_PIXELS_PER_METRE := 600.0
const WHITE := Color("f5f5f2")
const BLACK := Color("121316")
const SILVER := Color("b9bec6")
const CORD := Color("5b8fd6")
const LAMP_RED := Color("ff2d2d")
const LAMP_BLUE := Color("2d6bff")
const CAR_SIZE := Vector3(1.78, 1.48, 4.5)
const START_GAP := 26.0
const FOLLOW_GAP := 9.5
const CLOSE_SPEED := 7.0
const BLINK_HZ := 3.5
const WALK_BACK_S := 3.0
const LINGER_S := 5.0
const RADIUS := 2.3
## أقرب ما يمرّ رجل المرور من جسم السيارة وهو يدور حولها.
const CLEARANCE := 0.9

## مجلد قصاصات صورة رجل المرور. الاختبارات تغيّره لتجرّب المجسّم بلا صورة.
static var photo_dir := "res://assets/characters/officer_photo/"

var law: LawSession

var _car := Node3D.new()
var _officer := Node3D.new()
var _legs: Array[Node3D] = []
## ذراع التحية ومرفقها: للمجسّم المبني بالكود فقط.
var _arm: Node3D
var _forearm: Node3D
var _lamps: Array[MeshInstance3D] = []
var _gap := START_GAP
var _blink := 0.0
var _leaving := -1.0
var _stride := 0.0
var _salute := 0.0
var _was_active := false
var _return_path := PackedVector3Array()


func setup(law_session: LawSession) -> void:
	law = law_session
	name = "PatrolView"
	_build_car()
	_build_officer()
	visible = false


## موضع الدورية كعائق أمام مركبات المرور، أو قائمة فارغة وهي غائبة.
func obstacles() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if visible:
		result.append({"position": Vector2(_car.position.x, _car.position.z), "velocity": Vector2.ZERO, "radius": RADIUS})
	return result


func officer_position() -> Vector3:
	return _officer.global_position


func _physics_process(delta: float) -> void:
	var stop := law.stop
	var active := stop.is_active() and not law.ended
	if active and not _was_active:
		_gap = START_GAP
		_leaving = -1.0
		visible = true
	elif _was_active and not active:
		_leaving = 0.0
		_return_path = _path_to_window()
		_return_path.reverse()
	_was_active = active
	if not visible:
		return
	_blink += delta
	var phase := int(_blink * BLINK_HZ * 2.0) % 2
	var lights_on := active or _leaving < WALK_BACK_S
	_lamps[0].visible = lights_on and phase == 0
	_lamps[1].visible = lights_on and phase == 1
	if active:
		_gap = move_toward(_gap, FOLLOW_GAP, CLOSE_SPEED * delta)
		if stop.state == PoliceStop.State.ORDERED or _gap > FOLLOW_GAP:
			_place_car()
		_place_officer(stop, delta)
		return
	# انتهى الإيقاف: رجل المرور يعود إلى الدورية، ثم تغيب بعد قليل.
	_leaving += delta
	var back := clampf(_leaving / WALK_BACK_S, 0.0, 1.0)
	var step := _along(_return_path, back)
	_move_officer(step[0], step[1], back < 1.0, delta)
	_officer.visible = back < 1.0
	if _leaving > WALK_BACK_S + LINGER_S or law.ended:
		visible = false


## يضع الدورية على أثر اللاعب، على بُعد _gap خلفه.
func _place_car() -> void:
	var trail := law.trail
	var body := law.car.global_transform
	var point := Vector3(body.origin.x, 0.0, body.origin.z)
	var ahead := point
	var left := _gap
	var index := trail.size() - 1
	while left > 0.0 and index >= 0:
		var previous := Vector3(trail[index].x, 0.0, trail[index].z)
		var span := point.distance_to(previous)
		if span >= left and span > 0.001:
			ahead = point
			point = point.lerp(previous, left / span)
			left = 0.0
			break
		left -= span
		if span > 0.001:
			ahead = point
		point = previous
		index -= 1
	if left > 0.0:
		# الأثر أقصر من المسافة: نكمل على استقامة آخر اتجاه.
		var direction := (point - ahead).normalized() if point.distance_to(ahead) > 0.01 else -body.basis.z
		ahead = point
		point += Vector3(direction.x, 0.0, direction.z).normalized() * left
	var facing := ahead - point
	if facing.length() < 0.01:
		facing = body.basis.z
	_car.global_transform = Transform3D(Basis(Vector3.UP, atan2(facing.x, facing.z)), point)


func _door_point() -> Vector3:
	return _car.global_transform * Vector3(CAR_SIZE.x * 0.5 + 0.55, 0.0, 0.3)


## طريق رجل المرور من باب الدورية إلى نافذة السائق: يدور حول السيارة ولا يخترقها.
func _path_to_window() -> PackedVector3Array:
	var body := law.car.global_transform
	var half_width := law.car.body_size.x * 0.5 + CLEARANCE
	var half_length := law.car.body_size.z * 0.5 + CLEARANCE
	var door := body.affine_inverse() * _door_point()
	var local: Array[Vector3] = [door]
	if door.x < half_width:
		# الباب خلف السيارة أو عن يمينها: يمرّ من وراء صندوقها ثم يصعد على جانبها الأيسر.
		if door.z > -half_length:
			local.append(Vector3(door.x, 0.0, -half_length))
		local.append(Vector3(half_width, 0.0, minf(door.z, -half_length)))
	local.append(Vector3(law.car.body_size.x * 0.5 + 0.75, 0.0, 0.1))
	var points := PackedVector3Array()
	for point in local:
		var world := body * Vector3(point.x, 0.0, point.z)
		points.append(Vector3(world.x, 0.0, world.z))
	return points


## نقطة واتجاه على خط متعدد النقاط عند نسبة من طوله: [الموضع، الاتجاه].
func _along(points: PackedVector3Array, fraction: float) -> Array:
	if points.size() < 2:
		return [_window_point(), Vector3.FORWARD]
	var total := 0.0
	for i in points.size() - 1:
		total += points[i].distance_to(points[i + 1])
	var left := total * clampf(fraction, 0.0, 1.0)
	for i in points.size() - 1:
		var span := points[i].distance_to(points[i + 1])
		if left <= span or i == points.size() - 2:
			var direction := points[i + 1] - points[i]
			return [points[i].lerp(points[i + 1], left / span if span > 0.001 else 1.0), direction]
		left -= span
	return [points[points.size() - 1], Vector3.FORWARD]


## حيث يقف رجل المرور: بجانب نافذة السائق (يسار السيارة).
func _window_point() -> Vector3:
	var body := law.car.global_transform
	var beside := body * Vector3(law.car.body_size.x * 0.5 + 0.75, 0.0, 0.1)
	return Vector3(beside.x, 0.0, beside.z)


func _place_officer(stop: PoliceStop, delta: float) -> void:
	_officer.visible = stop.state != PoliceStop.State.ORDERED
	if not _officer.visible:
		return
	if stop.state == PoliceStop.State.OFFICER_WALKING:
		var step := _along(_path_to_window(), stop.walk_fraction())
		_move_officer(step[0], step[1], true, delta)
		return
	var to_car := law.car.global_position - _window_point()
	# التحية عند السلام، ثم تنزل اليد.
	_salute = move_toward(_salute, 1.0 if stop.line == PoliceStop.LINE_GREETING else 0.0, delta * 3.0)
	_move_officer(_window_point(), to_car, false, delta)


func _move_officer(point: Vector3, facing: Vector3, walking: bool, delta: float) -> void:
	_stride = _stride + delta * 8.0 if walking else 0.0
	var yaw := atan2(facing.x, facing.z) if Vector2(facing.x, facing.z).length() > 0.01 else _officer.rotation.y
	_officer.global_transform = Transform3D(Basis(Vector3.UP, yaw), point + Vector3(0, absf(sin(_stride)) * 0.03, 0))
	if _legs.is_empty():
		# الصورة الواقفة لا أطراف تتحرك فيها: يكفيها اهتزاز الخطوة.
		return
	var swing := sin(_stride) * 0.55 if walking else 0.0
	_legs[0].rotation.x = swing
	_legs[1].rotation.x = -swing
	if walking:
		_salute = 0.0
	# التحية: العضد يرتفع إلى الجانب والساعد ينثني حتى تبلغ اليد حافة القبعة.
	_arm.rotation.x = -0.3 * _salute + (-swing * 0.6 if walking else 0.0)
	_arm.rotation.z = -1.25 * _salute
	_arm.position.x = lerpf(-0.29, -0.23, _salute)
	_forearm.rotation.z = -2.6 * _salute


func _build_car() -> void:
	var builder := MeshBuilder.new()
	WorldProps.add_car(builder, Transform3D(), CAR_SIZE, BODY)
	# شريط كحلي على الجانبين وقاعدة أضواء على السقف.
	for side: float in [-1.0, 1.0]:
		builder.add_box(Transform3D(Basis(), Vector3(side * (CAR_SIZE.x * 0.5 + 0.005), 0.58, 0)), Vector3(0.02, 0.2, CAR_SIZE.z * 0.92), BAND)
	builder.add_box(Transform3D(Basis(), Vector3(0, CAR_SIZE.y + 0.07, -0.35)), Vector3(1.1, 0.08, 0.3), BLACK)
	_car.add_child(builder.build_instance("Body"))
	for index in 2:
		var lamp := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.5, 0.14, 0.26)
		lamp.mesh = mesh
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = LAMP_RED if index == 0 else LAMP_BLUE
		lamp.material_override = material
		lamp.position = Vector3(0.28 if index == 0 else -0.28, CAR_SIZE.y + 0.18, -0.35)
		_car.add_child(lamp)
		_lamps.append(lamp)
	add_child(_car)


## رجل المرور هو الصورة التي زوّدها صاحب المشروع نفسها، بلا تعديل: حين توجد (assets/characters/officer_photo)
## تقف في العالم بحجمها الطبيعي وتواجه الناظر دائماً. وإن غابت (المستودع العام لا يحملها) يُبنى زيّها
## بالكود بوجه عام: بدلة كحلية بأربعة جيوب وأزرار فضية، قميص أبيض وربطة سوداء، حزام بإبزيم،
## كتّافتان، حبل مجدول على الكتف الأيمن، وقبعة بتاج كحلي وشريط أبيض وحافة سوداء.
func _build_officer() -> void:
	_officer.visible = false
	add_child(_officer)
	if has_photo():
		_build_standee()
	else:
		_build_modelled_officer()


## الصورة واقفة: لوح واحد بارتفاع الرجل، يدور حول محوره العمودي ليواجه الكاميرا (والمرايا كذلك).
## بلا إضاءة من المشهد، فتبقى ألوان الصورة كما التُقطت.
func _build_standee() -> void:
	var texture: Texture2D = load(photo_dir + "standee.png")
	var height := float(texture.get_height()) / STANDEE_PIXELS_PER_METRE
	var quad := QuadMesh.new()
	quad.size = Vector2(float(texture.get_width()) / STANDEE_PIXELS_PER_METRE, height)
	var material := StandardMaterial3D.new()
	material.albedo_texture = texture
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	material.alpha_scissor_threshold = 0.5
	material.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	material.billboard_keep_scale = true
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var standee := MeshInstance3D.new()
	standee.name = "Standee"
	standee.mesh = quad
	standee.material_override = material
	standee.position = Vector3(0, height * 0.5, 0)
	_officer.add_child(standee)


func _build_modelled_officer() -> void:
	var builder := MeshBuilder.new()
	var front := 0.136
	# الجذع والسترة حتى أسفل الخصر.
	builder.add_box(Transform3D(Basis(), Vector3(0, 1.14, 0)), Vector3(0.46, 0.64, 0.26), NAVY)
	builder.add_box(Transform3D(Basis(), Vector3(0, 0.76, 0)), Vector3(0.48, 0.2, 0.275), NAVY)
	_add_modelled_front(builder, front)
	for side: float in [1.0, -1.0]:
		# كتّافة وزرّها.
		builder.add_box(Transform3D(Basis(), Vector3(side * 0.19, 1.47, 0)), Vector3(0.12, 0.018, 0.09), NAVY.lightened(0.1))
		builder.add_box(Transform3D(Basis(), Vector3(side * 0.15, 1.482, 0)), Vector3(0.02, 0.012, 0.02), SILVER)
	# الحزام من الجانبين والخلف.
	builder.add_box(Transform3D(Basis(), Vector3(0, 0.93, -0.004)), Vector3(0.475, 0.07, 0.268), NAVY.darkened(0.25))
	# الذراع اليسرى ثابتة، واليمنى تتحرك للتحية.
	builder.add_box(Transform3D(Basis(), Vector3(0.29, 1.14, 0)), Vector3(0.12, 0.6, 0.15), NAVY)
	builder.add_box(Transform3D(Basis(), Vector3(0.29, 0.79, 0.01)), Vector3(0.09, 0.11, 0.11), SKIN)
	# الرقبة والرأس، وشعر قصير داكن من الخلف والجانبين.
	builder.add_box(Transform3D(Basis(), Vector3(0, 1.5, 0)), Vector3(0.12, 0.1, 0.12), SKIN)
	builder.add_ellipsoid(Transform3D(Basis(), HEAD_CENTRE), HEAD_RADII, SKIN, 10, 6)
	builder.add_ellipsoid(Transform3D(Basis(), HEAD_CENTRE + Vector3(0, 0.035, -0.022)), Vector3(0.108, 0.105, 0.112), HAIR, 10, 5)
	builder.add_box(Transform3D(Basis(), Vector3(0, 1.655, 0.112)), Vector3(0.2, 0.035, 0.012), BLACK)
	# القبعة: شريط أبيض، فوقه تاج كحلي أعرض، وحافة سوداء لامعة وشريط فضي مجدول فوقها، وشارة معدنية ملساء.
	builder.add_cylinder(Transform3D(Basis(), Vector3(0, 1.755, 0)), 0.118, 0.055, 12, WHITE)
	builder.add_cylinder(Transform3D(Basis(), Vector3(0, 1.82, 0)), 0.125, 0.075, 12, NAVY, 0.158)
	builder.add_cylinder(Transform3D(Basis(), Vector3(0, 1.862, 0)), 0.158, 0.012, 12, NAVY.lightened(0.06))
	builder.add_box(Transform3D(Basis(Vector3.RIGHT, 0.22), Vector3(0, 1.728, 0.14)), Vector3(0.21, 0.014, 0.11), BLACK)
	builder.add_box(Transform3D(Basis(), Vector3(0, 1.745, 0.117)), Vector3(0.17, 0.022, 0.012), SILVER)
	builder.add_box(Transform3D(Basis(), Vector3(0, 1.81, 0.133)), Vector3(0.045, 0.055, 0.012), SILVER)
	_officer.add_child(builder.build_instance("Body"))
	for side: float in [-1.0, 1.0]:
		var leg := Node3D.new()
		leg.position = Vector3(side * 0.11, 0.84, 0)
		var leg_builder := MeshBuilder.new()
		leg_builder.add_box(Transform3D(Basis(), Vector3(0, -0.4, 0)), Vector3(0.18, 0.8, 0.21), NAVY)
		leg_builder.add_box(Transform3D(Basis(), Vector3(0, -0.8, 0.035)), Vector3(0.17, 0.08, 0.28), BLACK)
		leg.add_child(leg_builder.build_instance("Leg"))
		_officer.add_child(leg)
		_legs.append(leg)
	_arm = Node3D.new()
	_forearm = Node3D.new()
	_arm.position = Vector3(-0.29, 1.42, 0)
	var arm_builder := MeshBuilder.new()
	arm_builder.add_box(Transform3D(Basis(), Vector3(0, -0.15, 0)), Vector3(0.12, 0.32, 0.15), NAVY)
	_arm.add_child(arm_builder.build_instance("UpperArm"))
	_forearm.position = Vector3(0, -0.3, 0)
	var forearm_builder := MeshBuilder.new()
	forearm_builder.add_box(Transform3D(Basis(), Vector3(0, -0.15, 0)), Vector3(0.105, 0.31, 0.135), NAVY)
	forearm_builder.add_box(Transform3D(Basis(), Vector3(0, -0.345, 0.01)), Vector3(0.09, 0.11, 0.11), SKIN)
	_forearm.add_child(forearm_builder.build_instance("Forearm"))
	_arm.add_child(_forearm)
	_officer.add_child(_arm)


## هل قصاصات صورة رجل المرور موجودة في هذه النسخة؟
static func has_photo() -> bool:
	return ResourceLoader.exists(photo_dir + "standee.png")


## مقدمة السترة مبنيةً بالكود.
func _add_modelled_front(builder: MeshBuilder, front: float) -> void:
	builder.add_box(Transform3D(Basis(), Vector3(0, 1.36, front)), Vector3(0.12, 0.16, 0.012), WHITE)
	builder.add_box(Transform3D(Basis(), Vector3(0, 1.33, front + 0.006)), Vector3(0.045, 0.2, 0.012), BLACK)
	for side: float in [1.0, -1.0]:
		builder.add_box(Transform3D(Basis(Vector3.BACK, side * 0.5), Vector3(side * 0.085, 1.35, front + 0.004)),
			Vector3(0.07, 0.2, 0.012), NAVY.lightened(0.08))
		for row: Array in [[1.2, 0.14, 0.13], [0.82, 0.16, 0.15]]:
			var pocket := Vector3(side * 0.125, row[0], front)
			builder.add_box(Transform3D(Basis(), pocket), Vector3(row[1], row[2], 0.012), NAVY.lightened(0.05))
			builder.add_box(Transform3D(Basis(), pocket + Vector3(0, float(row[2]) * 0.5 - 0.02, 0.006)),
				Vector3(float(row[1]) + 0.01, 0.045, 0.012), NAVY.lightened(0.11))
			builder.add_box(Transform3D(Basis(), pocket + Vector3(0, float(row[2]) * 0.5 - 0.035, 0.014)), Vector3(0.022, 0.022, 0.01), SILVER)
	for height: float in [1.2, 1.07, 0.77]:
		builder.add_box(Transform3D(Basis(), Vector3(0, height, front + 0.006)), Vector3(0.024, 0.024, 0.012), SILVER)
	builder.add_box(Transform3D(Basis(), Vector3(0, 0.93, front + 0.008)), Vector3(0.06, 0.075, 0.012), SILVER)
	builder.add_box(Transform3D(Basis(), Vector3(0, 0.93, front + 0.012)), Vector3(0.032, 0.045, 0.012), NAVY.darkened(0.25))
	# الحبل المجدول: حلقات زرقاء وبيضاء من الكتف الأيمن إلى الجيب.
	for link in 7:
		var along := link / 6.0
		var rope := Vector3(-0.235 + 0.11 * sin(along * PI), 1.44 - 0.42 * along, 0.09 + 0.05 * sin(along * PI))
		builder.add_box(Transform3D(Basis(), rope), Vector3(0.03, 0.075, 0.03), CORD if link % 2 == 0 else WHITE)
