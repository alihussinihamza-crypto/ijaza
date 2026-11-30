class_name TrainingYard
extends Node3D
## ساحة التدريب: تُبنى كلها من data/maps/training_yard.json بمجسّمات بسيطة.
## الأرض والجدران والخطوط والمنحدر والسيارات الواقفة تُدمج في شبكتين، فتكلّف نداءَي رسم فقط.

const ASPHALT := Color("3a3d42")
const WALL := Color("b9c2cc")
const WALL_BASE := Color("5d87b5")
const RAMP := Color("8d9096")
const LINE_COLORS := {"orange": Color("f28c1e"), "white": Color("f5f5f2")}
const GLASS := Color("1b232c")
const LINE_HEIGHT := 0.02
const WALL_HEIGHT := 1.6
const WALL_THICKNESS := 0.5
const RAMP_DEPTH := 3.0
const RAMP_RAIL := Color("f2b705")
const RAMP_RAIL_HEIGHT := 0.55
const RAMP_RAIL_WIDTH := 0.3

var layout: Dictionary = {}
var cones: ConeField
var spawn_pose := Transform3D()

var _static_body := StaticBody3D.new()
var _solid := MeshBuilder.new()
var _paint := MeshBuilder.new()


func setup(yard_layout: Dictionary) -> void:
	layout = yard_layout
	name = "TrainingYard"
	_static_body.name = "Static"
	add_child(_static_body)
	_build_ground_and_walls()
	_build_paint()
	_build_parked_cars()
	_build_ramps()
	add_child(_solid.build_instance("Solid"))
	add_child(_paint.build_instance("Paint"))
	_build_cones()
	var spawn: Dictionary = layout.get("spawn", {})
	spawn_pose = pose_at(spawn.get("position", [0, 0]), spawn.get("heading_deg", 0.0), 0.05)


func bays() -> Array:
	return layout.get("bays", [])


## وضعية على الأرض من إحداثيات الخريطة [x, z] واتجاه بالدرجات.
static func pose_at(position: Array, heading_deg: float, height: float = 0.0) -> Transform3D:
	return Transform3D(
		Basis(Vector3.UP, deg_to_rad(heading_deg)), Vector3(position[0], height, position[1]))


func _add_solid_box(transform: Transform3D, size: Vector3, color: Color) -> void:
	_solid.add_box(transform, size, color)
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collider.shape = box
	collider.transform = transform
	_static_body.add_child(collider)


func _build_ground_and_walls() -> void:
	var size: Array = layout.get("size", [80, 110])
	var half_x: float = size[0] * 0.5
	var half_z: float = size[1] * 0.5
	# الأرض: صندوق تصادم سطحه عند الارتفاع صفر، ومسطح مرسوم فوقه.
	var ground := CollisionShape3D.new()
	var ground_box := BoxShape3D.new()
	ground_box.size = Vector3(size[0] + 20.0, 1.0, size[1] + 20.0)
	ground.shape = ground_box
	ground.position = Vector3(0, -0.5, 0)
	_static_body.add_child(ground)
	_solid.add_flat_quad(Transform3D(), Vector2(size[0] + 20.0, size[1] + 20.0), ASPHALT)

	var walls := [
		[Vector3(0, 0, half_z), Vector3(size[0], WALL_HEIGHT, WALL_THICKNESS)],
		[Vector3(0, 0, -half_z), Vector3(size[0], WALL_HEIGHT, WALL_THICKNESS)],
		[Vector3(half_x, 0, 0), Vector3(WALL_THICKNESS, WALL_HEIGHT, size[1])],
		[Vector3(-half_x, 0, 0), Vector3(WALL_THICKNESS, WALL_HEIGHT, size[1])],
	]
	for wall: Array in walls:
		var center: Vector3 = wall[0]
		var wall_size: Vector3 = wall[1]
		_add_solid_box(Transform3D(Basis(), center + Vector3(0, WALL_HEIGHT * 0.5, 0)), wall_size, WALL)
		# شريط أزرق أسفل الجدار، كألواح ساحات الاختبار.
		var stripe := Vector3(wall_size.x + 0.04, 0.5, wall_size.z + 0.04)
		_solid.add_box(Transform3D(Basis(), center + Vector3(0, 0.25, 0)), stripe, WALL_BASE)


func _build_paint() -> void:
	for line: Dictionary in layout.get("lines", []):
		var color: Color = LINE_COLORS.get(line.get("color", "white"), Color.WHITE)
		var width: float = line.get("width", 0.15)
		var points: Array = line.get("points", [])
		var count := points.size() if line.get("closed", false) else points.size() - 1
		for i in count:
			var from: Array = points[i]
			var to: Array = points[(i + 1) % points.size()]
			_paint.add_ground_line(Vector2(from[0], from[1]), Vector2(to[0], to[1]), width, LINE_HEIGHT, color)
	# سهم اتجاه: ساق ورأس مثلث، رأسه نحو +Z المحلي.
	var shaft := PackedVector2Array([Vector2(-0.18, -1.4), Vector2(-0.18, 0.4), Vector2(0.18, 0.4), Vector2(0.18, -1.4)])
	var head := PackedVector2Array([Vector2(-0.6, 0.4), Vector2(0.0, 1.5), Vector2(0.6, 0.4)])
	for arrow: Dictionary in layout.get("arrows", []):
		var pose := pose_at(arrow.position, arrow.get("heading_deg", 0.0), LINE_HEIGHT)
		_paint.add_flat_polygon(pose, shaft, LINE_COLORS["white"])
		_paint.add_flat_polygon(pose, head, LINE_COLORS["white"])


func _build_parked_cars() -> void:
	for parked: Dictionary in layout.get("parked_cars", []):
		var pose := pose_at(parked.center, parked.get("heading_deg", 0.0))
		var size: Array = parked.get("size", [1.7, 4.2])
		var color := Color(str(parked.get("color", "8a8f98")))
		var lower := Vector3(size[0], 0.62, size[1])
		_add_solid_box(pose * Transform3D(Basis(), Vector3(0, 0.2 + lower.y * 0.5, 0)), lower, color)
		var cabin := Vector3(size[0] * 0.9, 0.55, size[1] * 0.5)
		_add_solid_box(pose * Transform3D(Basis(), Vector3(0, 0.82 + cabin.y * 0.5, -size[1] * 0.08)), cabin, GLASS)
		_solid.add_box(pose * Transform3D(Basis(), Vector3(0, 0.82 + cabin.y, -size[1] * 0.08)), Vector3(cabin.x, 0.06, cabin.z), color)


func _build_ramps() -> void:
	for ramp: Dictionary in layout.get("ramps", []):
		var pose := pose_at(ramp.start, ramp.get("heading_deg", 0.0))
		var width: float = ramp.get("width", 6.0)
		var run: float = ramp.get("length", 12.0)
		var top: float = ramp.get("top_length", 6.0)
		var angle := deg_to_rad(ramp.get("angle_deg", 7.0))
		var rise := run * tan(angle)
		var slope_length := run / cos(angle)
		# كل قطعة صندوق عميق سطحه العلوي هو سطح المنحدر، وباقيه تحت الأرض.
		var up := Basis(Vector3.RIGHT, -angle)
		var up_center := Vector3(0, rise * 0.5, run * 0.5) - up.y * RAMP_DEPTH * 0.5
		_add_solid_box(pose * Transform3D(up, up_center), Vector3(width, RAMP_DEPTH, slope_length), RAMP)
		var top_center := Vector3(0, rise - RAMP_DEPTH * 0.5, run + top * 0.5)
		_add_solid_box(pose * Transform3D(Basis(), top_center), Vector3(width, RAMP_DEPTH, top), RAMP)
		var down := Basis(Vector3.RIGHT, angle)
		var down_center := Vector3(0, rise * 0.5, run + top + run * 0.5) - down.y * RAMP_DEPTH * 0.5
		_add_solid_box(pose * Transform3D(down, down_center), Vector3(width, RAMP_DEPTH, slope_length), RAMP)
		# حاجز على كل جانب بطول المنحدر: الصعود من الجانب كان يُعلّق السيارة على الحافة،
		# فلا يُدخل المنحدر الآن إلا من طرفيه.
		for side: float in [-1.0, 1.0]:
			var offset := Vector3(side * (width * 0.5 + RAMP_RAIL_WIDTH * 0.5), 0, 0)
			var pieces := [[up, up_center, slope_length], [Basis(), top_center, top], [down, down_center, slope_length]]
			for piece: Array in pieces:
				var basis: Basis = piece[0]
				var center: Vector3 = piece[1]
				var length: float = piece[2]
				_add_solid_box(
					pose * Transform3D(basis, center + offset + basis.y * RAMP_RAIL_HEIGHT),
					Vector3(RAMP_RAIL_WIDTH, RAMP_DEPTH, length), RAMP_RAIL)


func _build_cones() -> void:
	var positions: Array[Vector3] = []
	for group: Dictionary in layout.get("cone_groups", []):
		for position: Array in group.get("positions", []):
			positions.append(Vector3(position[0], 0.0, position[1]))
	cones = ConeField.new()
	cones.name = "ConeField"
	cones.setup(positions)
	add_child(cones)
