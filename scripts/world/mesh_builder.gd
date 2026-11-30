class_name MeshBuilder
extends RefCounted
## يبني مجسّمات بسيطة (صناديق وأسطوانات ومسطحات) ويدمجها في شبكة واحدة ملوّنة بالرؤوس.
## الدمج يجعل المجسّم كله نداء رسم واحداً، وهذا أهم ما يحفظ الأداء على الهواتف الضعيفة.

const _BOX_FACES := [
	[Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)],
	[Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0)],
	[Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(1, 0, 0)],
	[Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)],
	[Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)],
	[Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0)],
]

static var _shared_material: StandardMaterial3D

var _tool := SurfaceTool.new()
var _empty := true


func _init() -> void:
	_tool.begin(Mesh.PRIMITIVE_TRIANGLES)


## مادة واحدة مشتركة لكل المجسّمات المبنية هنا: اللون يأتي من الرؤوس.
static func shared_material() -> StandardMaterial3D:
	if _shared_material == null:
		_shared_material = StandardMaterial3D.new()
		_shared_material.vertex_color_use_as_albedo = true
		_shared_material.roughness = 0.85
		_shared_material.metallic_specular = 0.2
	return _shared_material


func is_empty() -> bool:
	return _empty


## صندوق بحجم size مركزه عند أصل transform.
func add_box(transform: Transform3D, size: Vector3, color: Color) -> void:
	var half := size * 0.5
	for face: Array in _BOX_FACES:
		var normal: Vector3 = face[0]
		var u: Vector3 = face[1]
		var v: Vector3 = face[2]
		var center := normal * half
		var du := u * half
		var dv := v * half
		_quad(transform, center - du - dv, center + du - dv, center + du + dv, center - du + dv, normal, color)


## مسطح أفقي (مثل خط على الأرض) مركزه عند أصل transform، وجهه للأعلى.
func add_flat_quad(transform: Transform3D, size: Vector2, color: Color) -> void:
	var hx := size.x * 0.5
	var hz := size.y * 0.5
	_quad(transform, Vector3(-hx, 0, -hz), Vector3(-hx, 0, hz), Vector3(hx, 0, hz), Vector3(hx, 0, -hz), Vector3.UP, color)


## مضلّع محدّب أفقي وجهه للأعلى. النقاط (x, z) محلية ومرتبة مع عقارب الساعة عند النظر من الأعلى.
func add_flat_polygon(transform: Transform3D, points: PackedVector2Array, color: Color) -> void:
	for i in range(1, points.size() - 1):
		_triangle(transform,
			Vector3(points[0].x, 0, points[0].y), Vector3(points[i].x, 0, points[i].y),
			Vector3(points[i + 1].x, 0, points[i + 1].y), Vector3.UP, color)


## خط مرسوم على الأرض بين نقطتين في المستوى الأفقي.
func add_ground_line(from: Vector2, to: Vector2, width: float, height: float, color: Color) -> void:
	var along := to - from
	var length := along.length()
	if length < 0.001:
		return
	var heading := atan2(along.x, along.y)
	var center := (from + to) * 0.5
	add_flat_quad(
		Transform3D(Basis(Vector3.UP, heading), Vector3(center.x, height, center.y)),
		Vector2(width, length + width), color)


## أسطوانة محورها Y المحلي.
func add_cylinder(transform: Transform3D, radius: float, height: float, segments: int, color: Color, top_radius: float = -1.0) -> void:
	if top_radius < 0.0:
		top_radius = radius
	var half := height * 0.5
	for i in segments:
		var a0 := TAU * i / segments
		var a1 := TAU * (i + 1) / segments
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var b0 := d0 * radius - Vector3(0, half, 0)
		var b1 := d1 * radius - Vector3(0, half, 0)
		var t0 := d0 * top_radius + Vector3(0, half, 0)
		var t1 := d1 * top_radius + Vector3(0, half, 0)
		_quad(transform, b0, t0, t1, b1, (d0 + d1).normalized(), color)
		_triangle(transform, Vector3(0, half, 0), t1, t0, Vector3.UP, color)
		_triangle(transform, Vector3(0, -half, 0), b0, b1, Vector3.DOWN, color)


func build() -> ArrayMesh:
	var mesh := _tool.commit()
	if mesh.get_surface_count() > 0:
		mesh.surface_set_material(0, shared_material())
	return mesh


func build_instance(node_name: String) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = build()
	return instance


func _quad(transform: Transform3D, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3, color: Color) -> void:
	_triangle(transform, a, b, c, normal, color)
	_triangle(transform, a, c, d, normal, color)


func _triangle(transform: Transform3D, a: Vector3, b: Vector3, c: Vector3, normal: Vector3, color: Color) -> void:
	_empty = false
	var world_normal := (transform.basis * normal).normalized()
	# الدوال أعلاه تعطي الرؤوس عكس عقارب الساعة من جهة الوجه، و Godot يرسم الوجه الأمامي مع العقارب.
	for point: Vector3 in [a, c, b]:
		_tool.set_color(color)
		_tool.set_normal(world_normal)
		_tool.add_vertex(transform * point)
