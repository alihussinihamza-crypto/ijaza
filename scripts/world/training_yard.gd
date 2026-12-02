class_name TrainingYard
extends DrivingWorld
## ساحة التدريب: منقولة عن ساحة اختبار حقيقية (القرار 160)، وتُبنى كلها من data/maps/training_yard.json
## (يولّده tools/make_training_yard.py). الأرض والخطوط في شبكة واحدة بلا ظل، والأسوار والمنحدر وما حول الساحة
## في شبكة ثانية تلقي ظلاً، فالساحة كلها نداءا رسم وشواخص الجدار ونبات ونماذج السيارات الواقفة.
## المنحدر جسم تصادم حقيقي بمقطع ناعم يُصعد ويوقف عليه. مناورات المسار المحيطي يعدّها YardCourse،
## ولمس العجلات للخطوط الصفراء التي تحدّ المسار والممر يعدّه LaneBoundaries.

const GROUND := Color("a38f74", MeshBuilder.KIND_GROUND)
const PAD := Color("c4b8a8", MeshBuilder.KIND_CONCRETE)
const LANE := Color("4f5459", MeshBuilder.KIND_ASPHALT)
const ROAD := Color("5d6066", MeshBuilder.KIND_ASPHALT)
const RAMP := Color("bcb2a4", MeshBuilder.KIND_CONCRETE)
const RAMP_SIDE := Color("a9a094", MeshBuilder.KIND_CONCRETE)
const KERB := Color("d8d4cc", MeshBuilder.KIND_CONCRETE)
const WALL := Color("e4e6e1", MeshBuilder.KIND_CONCRETE)
const WALL_CAP := Color("cfd1cc")
const TEAL := Color("2f8f8c")
## الخطوط الصفراء تحدّ المسار والممر (صاحب المشروع يسمّيها «الخط الأصفر»، القرار 180).
const LINE_COLORS := {"yellow": Color("f2cf1d"), "white": Color("f2f2ee")}
const TENT := Color("c49a74")
const BOOTH := Color("e8e8e2")
const SHADE := Color("2d3236")
const POLE := Color("8a8f94")
const LAMP := Color("fff2d0", MeshBuilder.KIND_LIGHT)
const GLASS := Color("1b232c")
const LINE_HEIGHT := 0.02
const LANE_HEIGHT := 0.008
const WALL_HEIGHT := 2.3
const WALL_THICKNESS := 0.3
const PILLAR_GAP := 3.3
const FENCE_HEIGHT := 1.4
const FENCE_PANEL := 2.4
## مقاطع كل سفح من المنحدر: تكفي لسطح ناعم تحت العجلات.
const RAMP_STEPS := 10
const SIGN_HEIGHT := 1.35
const SIGN_SIDE := 0.95

var _static_body := StaticBody3D.new()
var _solid := MeshBuilder.new()
var _paint := MeshBuilder.new()
var _foliage := Foliage.new()
var _signs := SignPosts.new()
## مناورات المسار المحيطي، أو null إن لم يكن في التخطيط مسار.
var course: YardCourse
## الخطوط التي تحدّ المسار والممر، ولمس العجلات لها.
var boundaries: LaneBoundaries
var _car: PlayerCar
var _ramps: Array[Dictionary] = []


func setup(yard_layout: Dictionary) -> void:
	layout = yard_layout
	name = "TrainingYard"
	_static_body.name = "Static"
	add_child(_static_body)
	for ramp: Dictionary in layout.get("ramps", []):
		var entry := ramp.duplicate()
		entry["pose"] = pose_at(ramp.start, float(ramp.get("heading_deg", 0.0)))
		_ramps.append(entry)
	_build_ground()
	_build_lane()
	_build_paved()
	_build_paint()
	_build_walls()
	_build_ramps()
	_build_parked_cars()
	_build_props()
	var paint := _paint.build_instance("Paint")
	# الأرض والخطوط لا تلقي ظلاً: تستقبله فقط.
	paint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(paint)
	add_child(_solid.build_instance("Solid"))
	if not _foliage.is_empty():
		add_child(_foliage.build_instance("Foliage"))
	for sign: MeshInstance3D in _signs.build():
		add_child(sign)
	_build_cones()
	var course_layout: Dictionary = layout.get("course", {})
	if not course_layout.is_empty():
		course = YardCourse.new(course_layout, ramp(str(course_layout.get("hill", ""))), ExamSession.yard_limits())
	boundaries = LaneBoundaries.new(layout.get("lines", []))
	var spawn: Dictionary = layout.get("spawn", {})
	spawn_pose = pose_at(spawn.get("position", [0, 0]), spawn.get("heading_deg", 0.0), 0.05)


## المنحدر ذو هذا المعرّف كما في التخطيط، أو قاموس فارغ.
func ramp(ramp_id: String) -> Dictionary:
	for entry: Dictionary in layout.get("ramps", []):
		if str(entry.get("id", "")) == ramp_id:
			return entry
	return {}


## ارتفاع سطح المنحدر عند نقطة من الخريطة، أو صفر خارجه.
func height_at(x: float, z: float) -> float:
	for entry: Dictionary in _ramps:
		var local: Vector3 = (entry.pose as Transform3D).affine_inverse() * Vector3(x, 0.0, z)
		if absf(local.x) <= float(entry.width) * 0.5 + 0.001:
			var h := profile(entry, local.z)
			if h > 0.0:
				return h
	return 0.0


## ارتفاع المنحدر على بعد t من قدمه: سفح ناعم (smoothstep)، ثم قمة مستوية، ثم سفح نازل.
static func profile(entry: Dictionary, t: float) -> float:
	var up := float(entry.up)
	var top := float(entry.top)
	var down := float(entry.down)
	var height := float(entry.height)
	if t <= 0.0 or t >= up + top + down:
		return 0.0
	if t < up:
		return height * smoothstep(0.0, 1.0, t / up)
	if t <= up + top:
		return height
	return height * smoothstep(0.0, 1.0, (up + top + down - t) / down)


func attach_player(player: PlayerCar) -> void:
	_car = player
	if course != null:
		player.teleported.connect(course.forget)
	player.teleported.connect(boundaries.forget)


func course_facts() -> Dictionary:
	var facts := course.facts() if course != null else {}
	facts["lines_touched"] = boundaries.touches
	return facts


func _physics_process(delta: float) -> void:
	if _car == null:
		return
	boundaries.observe(_car.wheel_contacts())
	if course == null:
		return
	var forward := _car.global_basis.z
	var train := _car.drivetrain
	var indicator := _car.controls.indicator
	var blinking := 1 if indicator == CarControls.Indicator.LEFT else (-1 if indicator == CarControls.Indicator.RIGHT else 0)
	course.observe(Vector2(_car.global_position.x, _car.global_position.z), Vector2(forward.x, forward.z),
		_car.forward_speed, delta, _car.body_size.z * 0.5, blinking,
		train.engine_running and not train.stalled)


# --- البناء ----------------------------------------------------------------------

func _add_solid_box(transform: Transform3D, size: Vector3, color: Color) -> void:
	_solid.add_box(transform, size, color)
	_add_collider(transform, size)


func _add_collider(transform: Transform3D, size: Vector3) -> void:
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collider.shape = box
	collider.transform = transform
	_static_body.add_child(collider)


func _add_convex(points: PackedVector3Array) -> void:
	var collider := CollisionShape3D.new()
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	collider.shape = shape
	_static_body.add_child(collider)


## مضلع أفقي محدّب على الأرض أو على المنحدر، وجهه إلى الأعلى.
func _paint_face(corners: Array[Vector2], lift: float, color: Color) -> void:
	var points := PackedVector3Array()
	var middle := Vector3.ZERO
	for corner: Vector2 in corners:
		var point := Vector3(corner.x, height_at(corner.x, corner.y) + lift, corner.y)
		points.append(point)
		middle += point
	_paint.add_face(Transform3D(), points, color, middle / corners.size() - Vector3(0, 1, 0))


func _paint_line(from: Vector2, to: Vector2, width: float, color: Color) -> void:
	var along := to - from
	if along.length() < 0.001:
		return
	var d := along.normalized() * width * 0.5
	var n := Vector2(-d.y, d.x)
	# الأبيض فوق البرتقالي حيث يلتقيان (جانب الصندوق على حافة الممر).
	var lift := LINE_HEIGHT + (0.006 if color == LINE_COLORS["white"] else 0.0)
	_paint_face([from - d + n, to + d + n, to + d - n, from - d - n] as Array[Vector2], lift, color)


func _build_ground() -> void:
	var size: Array = layout.get("size", [44, 33])
	# الأرض: صندوق تصادم سطحه عند الصفر، وتحته تراب ما حول الساحة وفوقه أرض الساحة الخرسانية.
	var extent := Vector2(float(size[0]) + 100.0, float(size[1]) + 90.0)
	var ground := CollisionShape3D.new()
	var ground_box := BoxShape3D.new()
	ground_box.size = Vector3(extent.x, 1.0, extent.y)
	ground.shape = ground_box
	ground.position = Vector3(0, -0.5, 0)
	_static_body.add_child(ground)
	_paint.add_flat_quad(Transform3D(Basis(), Vector3(0, -0.02, 0)), extent, GROUND)
	_paint.add_flat_quad(Transform3D(), Vector2(float(size[0]), float(size[1])), PAD)
	var road: Dictionary = layout.get("props", {}).get("road", {})
	if not road.is_empty():
		var from := Vector2(road.from[0], road.from[1])
		var to := Vector2(road.to[0], road.to[1])
		var heading := atan2(to.x - from.x, to.y - from.y)
		_paint.add_flat_quad(Transform3D(Basis(Vector3.UP, heading), Vector3((from.x + to.x) * 0.5, -0.01, (from.y + to.y) * 0.5)),
			Vector2(float(road.width), from.distance_to(to)), ROAD)


## المسار المحيطي أغمق من أرض الساحة: شريط على خط الوسط بعرض المسار.
func _build_lane() -> void:
	var centre: Array = layout.get("course", {}).get("centerline", [])
	var half := float(layout.get("course", {}).get("lane_width", 3.6)) * 0.5
	var count := centre.size()
	var edges: Array = []
	for i in count:
		var before := Vector2(centre[i - 1][0], centre[i - 1][1])
		var after := Vector2(centre[(i + 1) % count][0], centre[(i + 1) % count][1])
		var point := Vector2(centre[i][0], centre[i][1])
		var tangent := (after - before).normalized()
		var left := Vector2(tangent.y, -tangent.x)
		edges.append([point + left * half, point - left * half])
	for i in count:
		var a: Array = edges[i]
		var b: Array = edges[(i + 1) % count]
		_paint_face([a[0], b[0], b[1], a[1]] as Array[Vector2], LANE_HEIGHT, LANE)


## ما سُفلت داخل الساحة (الممر وساق T): مضلعات من التخطيط، مقسّمة مثلثات، بلون المسار نفسه.
func _build_paved() -> void:
	for area: Dictionary in layout.get("paved", []):
		var outline := PackedVector2Array()
		for point: Array in area.get("points", []):
			outline.append(Vector2(point[0], point[1]))
		var triangles := Geometry2D.triangulate_polygon(outline)
		for i in range(0, triangles.size(), 3):
			_paint_face([outline[triangles[i]], outline[triangles[i + 1]], outline[triangles[i + 2]]] as Array[Vector2], LANE_HEIGHT, LANE)


func _build_paint() -> void:
	for line: Dictionary in layout.get("lines", []):
		var color: Color = LINE_COLORS.get(line.get("color", "white"), Color.WHITE)
		var width: float = line.get("width", 0.15)
		var points: Array = line.get("points", [])
		var count := points.size() if line.get("closed", false) else points.size() - 1
		for i in count:
			var from: Array = points[i]
			var to: Array = points[(i + 1) % points.size()]
			_paint_line(Vector2(from[0], from[1]), Vector2(to[0], to[1]), width, color)
	# سهم اتجاه: ساق ورأس مثلث، رأسه نحو +Z المحلي.
	var shaft := PackedVector2Array([Vector2(-0.14, -1.2), Vector2(-0.14, 0.3), Vector2(0.14, 0.3), Vector2(0.14, -1.2)])
	var head := PackedVector2Array([Vector2(-0.45, 0.3), Vector2(0.0, 1.2), Vector2(0.45, 0.3)])
	for arrow: Dictionary in layout.get("arrows", []):
		var pose := pose_at(arrow.position, arrow.get("heading_deg", 0.0), LINE_HEIGHT)
		_paint.add_flat_polygon(pose, shaft, LINE_COLORS["white"])
		_paint.add_flat_polygon(pose, head, LINE_COLORS["white"])


## سور بناء أبيض بأعمدة وإفريز وشريط أخضر مزرق عند قاعدته، أو سياج ألواح منخفض بدوائر مرسومة.
func _build_walls() -> void:
	for wall: Dictionary in layout.get("walls", []):
		var from := Vector2(wall.from[0], wall.from[1])
		var to := Vector2(wall.to[0], wall.to[1])
		var length := from.distance_to(to)
		var along := (to - from) / length
		var heading := atan2(along.x, along.y)
		var inward := _inward(str(wall.get("inside", "")))
		var basis := Basis(Vector3.UP, heading)
		var fence := str(wall.get("style", "")) == "fence"
		var height := FENCE_HEIGHT if fence else WALL_HEIGHT
		var thickness := 0.14 if fence else WALL_THICKNESS
		# الوجه الداخلي على الخط المقيس، والجسم خارجه.
		var middle := (from + to) * 0.5 - inward * thickness * 0.5
		_add_solid_box(Transform3D(basis, Vector3(middle.x, height * 0.5, middle.y)), Vector3(thickness, height, length + thickness), WALL)
		var face := (from + to) * 0.5 + inward * 0.01
		if not fence:
			_solid.add_box(Transform3D(basis, Vector3(face.x, 0.2, face.y)), Vector3(0.02, 0.4, length), TEAL)
			_solid.add_box(Transform3D(basis, Vector3(middle.x, height + 0.04, middle.y)), Vector3(thickness + 0.08, 0.08, length + thickness), WALL_CAP)
		var gap := FENCE_PANEL if fence else PILLAR_GAP
		var posts := int(round(length / gap))
		for i in posts + 1:
			var at := from + along * length * i / posts - inward * thickness * 0.5
			if fence:
				_solid.add_box(Transform3D(basis, Vector3(at.x, height * 0.5 + 0.05, at.y)), Vector3(0.22, height + 0.1, 0.18), WALL_CAP)
			else:
				_solid.add_box(Transform3D(basis, Vector3(at.x, (height + 0.25) * 0.5, at.y)), Vector3(0.48, height + 0.25, 0.48), WALL)
				_solid.add_box(Transform3D(basis, Vector3(at.x, height + 0.3, at.y)), Vector3(0.58, 0.1, 0.58), WALL_CAP)
			if fence and i < posts:
				# دائرة مرسومة في وسط كل لوح، على الوجهين.
				var centre := from + along * length * (i + 0.5) / posts
				for side: float in [1.0, -1.0]:
					_disc(Vector3(centre.x, height * 0.55, centre.y) + Vector3(inward.x, 0, inward.y) * (0.012 if side > 0.0 else -thickness - 0.012),
						Vector3(inward.x, 0, inward.y) * side, 0.38, TEAL)
	for entry: Dictionary in layout.get("pole_signs", []):
		var facing := Basis(Vector3.UP, deg_to_rad(float(entry.facing))).z
		var foot := Vector3(entry.position[0], 0.0, entry.position[1])
		_signs.add(str(entry.sign), foot, Vector2(facing.x, facing.z), _solid)
		_add_collider(Transform3D(Basis(), foot + Vector3(0, 1.0, 0)), Vector3(0.1, 2.0, 0.1))
	for entry: Dictionary in layout.get("wall_signs", []):
		var facing := Basis(Vector3.UP, deg_to_rad(float(entry.facing))).z
		var foot := Vector3(entry.position[0], 0.0, entry.position[1]) + facing * 0.025
		_signs.add(str(entry.sign), foot, Vector2(facing.x, facing.z), _solid, SIGN_HEIGHT, SIGN_SIDE, false)


func _inward(direction: String) -> Vector2:
	match direction:
		"north":
			return Vector2(0, 1)
		"south":
			return Vector2(0, -1)
		"west":
			return Vector2(1, 0)
		"east":
			return Vector2(-1, 0)
	return Vector2.ZERO


## قرص رأسي مرسوم على جدار، وجهه نحو normal.
func _disc(centre: Vector3, normal: Vector3, radius: float, color: Color) -> void:
	var side := normal.cross(Vector3.UP).normalized()
	var points := PackedVector3Array()
	for i in 10:
		var angle := TAU * i / 10.0
		points.append(centre + side * cos(angle) * radius + Vector3.UP * sin(angle) * radius)
	_solid.add_face(Transform3D(), points, color, centre - normal)


## المنحدر: سفح صاعد ناعم، قمة، سفح نازل، على عرض المسار حتى السور. على جانبه الداخلي حافة قصيرة
## وجدار مائل حتى الأرض (هو الظل الهلالي في المقطع). التصادم مقاطع محدّبة على المقطع نفسه، فلا درجة بين قطعة وأخرى.
func _build_ramps() -> void:
	for entry: Dictionary in _ramps:
		var pose: Transform3D = entry.pose
		var width := float(entry.width)
		var length := float(entry.up) + float(entry.top) + float(entry.down)
		var kerb_h := float(entry.get("kerb_height", 0.2))
		var kerb_w := float(entry.get("kerb_width", 0.15))
		var batter := float(entry.get("batter", 0.5))
		# الحافة على يسار الصاعد (+X المحلي) أو يمينه.
		var side := 1.0 if str(entry.get("kerb_side", "left")) == "left" else -1.0
		var stations: Array[float] = []
		for i in RAMP_STEPS:
			stations.append(float(entry.up) * i / RAMP_STEPS)
		stations.append(float(entry.up))
		for i in range(1, RAMP_STEPS + 1):
			stations.append(float(entry.up) + float(entry.top) + float(entry.down) * i / RAMP_STEPS)
		var edge := side * width * 0.5
		var deck := -edge
		for i in stations.size() - 1:
			var t0 := stations[i]
			var t1 := stations[i + 1]
			var h0 := profile(entry, t0)
			var h1 := profile(entry, t1)
			# الصفيحة: من جهة السور إلى الحافة، ثم الجدار المائل إلى الأرض.
			var slab := PackedVector3Array()
			for station: Array in [[t0, h0], [t1, h1]]:
				var t: float = station[0]
				var h: float = station[1]
				slab.append_array([Vector3(deck, -0.3, t), Vector3(deck, h, t), Vector3(edge, h, t),
					Vector3(edge + side * h * batter, 0.0, t), Vector3(edge + side * h * batter, -0.3, t)])
			_add_convex(_to_world(pose, slab))
			var kerb := PackedVector3Array()
			for station: Array in [[t0, h0], [t1, h1]]:
				var t: float = station[0]
				var h: float = station[1]
				kerb.append_array([Vector3(edge - side * kerb_w, h, t), Vector3(edge - side * kerb_w, h + kerb_h, t),
					Vector3(edge, h + kerb_h, t), Vector3(edge, h, t)])
			_add_convex(_to_world(pose, kerb))
			# الرسم: سطح الصفيحة، أعلى الحافة ووجهاها، والجدار المائل.
			var lift := 0.004
			_ramp_quad(pose, [Vector3(deck, h0 + lift, t0), Vector3(deck, h1 + lift, t1), Vector3(edge, h1 + lift, t1), Vector3(edge, h0 + lift, t0)], RAMP, Vector3(0, -1, 0))
			var inner := edge - side * kerb_w
			_ramp_quad(pose, [Vector3(inner, h0 + kerb_h, t0), Vector3(inner, h1 + kerb_h, t1), Vector3(edge, h1 + kerb_h, t1), Vector3(edge, h0 + kerb_h, t0)], KERB, Vector3(0, -1, 0))
			_ramp_quad(pose, [Vector3(inner, h0 + lift, t0), Vector3(inner, h1 + lift, t1), Vector3(inner, h1 + kerb_h, t1), Vector3(inner, h0 + kerb_h, t0)], KERB, Vector3(side, 0, 0))
			if h0 + h1 > 0.0:
				_ramp_quad(pose, [Vector3(edge, h0 + kerb_h, t0), Vector3(edge, h1 + kerb_h, t1), Vector3(edge + side * h1 * batter, 0.0, t1), Vector3(edge + side * h0 * batter, 0.0, t0)], RAMP_SIDE, Vector3(-side, -0.5, 0))
			else:
				_ramp_quad(pose, [Vector3(edge, kerb_h, t0), Vector3(edge, kerb_h, t1), Vector3(edge, 0.0, t1), Vector3(edge, 0.0, t0)], RAMP_SIDE, Vector3(-side, 0, 0))
		# طرفا الحافة.
		for t: float in [0.0, length]:
			var inner := edge - side * kerb_w
			_ramp_quad(pose, [Vector3(inner, 0.0, t), Vector3(edge, 0.0, t), Vector3(edge, kerb_h, t), Vector3(inner, kerb_h, t)], KERB, Vector3(0, 0, length * 0.5 - t))


func _to_world(pose: Transform3D, points: PackedVector3Array) -> PackedVector3Array:
	var result := PackedVector3Array()
	for point in points:
		result.append(pose * point)
	return result


## وجه رباعي من المنحدر بإحداثياته المحلية. away: اتجاه تقريبي داخل الجسم، يوجّه الوجه إلى الخارج.
func _ramp_quad(pose: Transform3D, corners: Array, color: Color, away: Vector3) -> void:
	var points := PackedVector3Array()
	var middle := Vector3.ZERO
	for corner: Vector3 in corners:
		points.append(pose * corner)
		middle += corner
	middle /= corners.size()
	_solid.add_face(Transform3D(), points, color, pose * (middle + away.normalized() * 0.5))


func _build_parked_cars() -> void:
	for parked: Dictionary in layout.get("parked_cars", []):
		var pose := pose_at(parked.center, parked.get("heading_deg", 0.0))
		var size: Array = parked.get("size", [1.7, 4.2])
		var color := Color(str(parked.get("color", "8a8f98")))
		var style := str(parked.get("style", "sedan"))
		var model := WorldProps.parked_model(style, color, pose, float(size[1]))
		if model != null:
			add_child(model)
		else:
			WorldProps.add_car(_solid, pose, Vector3(size[0], 1.45, size[1]), color, style)
		# جسم التصادم صندوقان: الهيكل والمقصورة.
		_add_collider(pose * Transform3D(Basis(), Vector3(0, 0.5, 0)), Vector3(size[0], 0.66, size[1]))
		_add_collider(pose * Transform3D(Basis(), Vector3(0, 1.12, -size[1] * 0.06)), Vector3(size[0] * 0.9, 0.6, size[1] * 0.5))


## ما حول الساحة: مظلات وأكشاك وسقيفة خارج السور الغربي، مبانٍ، نخيل، أعمدة إنارة.
func _build_props() -> void:
	var props: Dictionary = layout.get("props", {})
	for tent: Dictionary in props.get("tents", []):
		var c := Vector3(tent.center[0], 0.0, tent.center[1])
		var half := float(tent.size) * 0.5
		var eave := 2.4
		var apex := c + Vector3(0, eave + 1.0, 0)
		var rim: Array[Vector3] = [c + Vector3(-half, eave, -half), c + Vector3(half, eave, -half), c + Vector3(half, eave, half), c + Vector3(-half, eave, half)]
		for i in 4:
			_solid.add_face(Transform3D(), PackedVector3Array([rim[i], rim[(i + 1) % 4], apex]), TENT, c + Vector3(0, eave, 0))
			_solid.add_face(Transform3D(), PackedVector3Array([rim[i], rim[(i + 1) % 4], apex]), TENT.darkened(0.3), c + Vector3(0, eave + 3.0, 0))
			_solid.add_box(Transform3D(Basis(), Vector3(rim[i].x, eave * 0.5, rim[i].z)), Vector3(0.08, eave, 0.08), POLE)
	for booth: Dictionary in props.get("booths", []):
		var c := Vector3(booth.center[0], 0.0, booth.center[1])
		var size := Vector2(booth.size[0], booth.size[1])
		_solid.add_box(Transform3D(Basis(), c + Vector3(0, 1.25, 0)), Vector3(size.x, 2.5, size.y), BOOTH)
		_solid.add_box(Transform3D(Basis(), c + Vector3(0, 2.56, 0)), Vector3(size.x + 0.3, 0.12, size.y + 0.3), WALL_CAP)
		_solid.add_box(Transform3D(Basis(), c + Vector3(-size.x * 0.5 - 0.01, 1.5, 0)), Vector3(0.02, 0.8, size.y * 0.6), GLASS)
	for shade: Dictionary in props.get("shades", []):
		var c := Vector3(shade.center[0], 0.0, shade.center[1])
		var size := Vector2(shade.size[0], shade.size[1])
		var height := float(shade.get("height", 3.0))
		_solid.add_box(Transform3D(Basis(), c + Vector3(0, height, 0)), Vector3(size.x, 0.12, size.y), SHADE)
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			_solid.add_box(Transform3D(Basis(), c + Vector3(corner.x * (size.x * 0.5 - 0.2), height * 0.5, corner.y * (size.y * 0.5 - 0.2))), Vector3(0.1, height, 0.1), POLE)
	for building: Dictionary in props.get("buildings", []):
		var size := Vector3(building.size[0], building.size[1], building.size[2])
		var kind := MeshBuilder.KIND_SHOP if str(building.get("kind", "")) == "shop" else MeshBuilder.KIND_FACADE
		_solid.add_building(Transform3D(Basis(), Vector3(building.center[0], size.y * 0.5, building.center[1])), size, Color(str(building.color)), kind)
	for palm: Array in props.get("palms", []):
		WorldProps.add_palm(_foliage, _solid, Vector3(palm[0], 0.0, palm[1]), 7.5)
	for shrub: Array in props.get("shrubs", []):
		_foliage.add_shrub(Vector3(shrub[0], 0.0, shrub[1]), 1.3)
	for lamp: Array in props.get("lamps", []):
		var foot := Vector3(lamp[0], 0.0, lamp[1])
		_solid.add_cylinder(Transform3D(Basis(), foot + Vector3(0, 3.5, 0)), 0.07, 7.0, 6, POLE, 0.05)
		_solid.add_box(Transform3D(Basis(), foot + Vector3(0, 7.05, 0)), Vector3(0.5, 0.14, 0.3), LAMP)
		_add_collider(Transform3D(Basis(), foot + Vector3(0, 1.0, 0)), Vector3(0.16, 2.0, 0.16))


func _build_cones() -> void:
	var positions: Array[Vector3] = []
	for group: Dictionary in layout.get("cone_groups", []):
		for position: Array in group.get("positions", []):
			positions.append(Vector3(position[0], height_at(position[0], position[1]), position[1]))
	cones = ConeField.new()
	cones.name = "ConeField"
	cones.setup(positions)
	add_child(cones)
