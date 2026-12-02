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

## نوع السطح يُحمل في قناة ألفا من لون الرأس، ومادة العالم ترسم تفاصيله (انظر world.gdshader).
## مضاعفات 0.05، والمظلّل يقرّبها إلى عدد صحيح.
const KIND_LIGHT := 0.95
const KIND_ASPHALT := 0.9
const KIND_FACADE := 0.85
const KIND_BRICK := 0.8
const KIND_SHOP := 0.75
const KIND_SIDEWALK := 0.7
const KIND_MEDIAN := 0.65
const KIND_TRUNK := 0.55
const KIND_GROUND := 0.5
const KIND_LEAF := 0.45
const KIND_PAINT := 0.4
const KIND_AWNING := 0.35
const KIND_WALL := 0.3
const KIND_CONCRETE := 0.25
const KIND_GLASS := 0.2
const KIND_LATTICE := 0.6
const KIND_GOLD := 0.15
const KIND_GLOSS := 0.1
const KIND_TILE := 0.05
const KIND_HAZARD := 0.0
const TEXTURES := ["asphalt", "brick", "plaster", "paver", "shutter", "ground", "brick_color"]
const TEXTURE_DIR := "res://assets/textures/world/"
const WORLD_SHADER := "res://assets/shaders/world.gdshader"

static var _shared_material: ShaderMaterial

## إحداثيات الخامة للرؤوس التالية. تستعملها مادة المشاة (رقم الطرف ومفصله) ومادة الواجهات.
var uv := Vector2.ZERO
var uv2 := Vector2.ZERO

var _tool := SurfaceTool.new()
var _empty := true


func _init() -> void:
	_tool.begin(Mesh.PRIMITIVE_TRIANGLES)


## مادة واحدة مشتركة لكل المجسّمات المبنية هنا: اللون يأتي من الرؤوس.
static func shared_material() -> ShaderMaterial:
	if _shared_material == null:
		_shared_material = ShaderMaterial.new()
		_shared_material.shader = load(WORLD_SHADER)
		var noise := FastNoiseLite.new()
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.frequency = 0.035
		noise.fractal_octaves = 4
		var texture := NoiseTexture2D.new()
		texture.width = 256
		texture.height = 256
		texture.seamless = true
		texture.generate_mipmaps = true
		texture.noise = noise
		_shared_material.set_shader_parameter("noise_tex", texture)
		for id: String in TEXTURES:
			_shared_material.set_shader_parameter(id + "_tex", load(TEXTURE_DIR + id + ".png"))
	return _shared_material


## لون يحمل نوع السطح.
static func surface(color: Color, kind: float) -> Color:
	return Color(color.r, color.g, color.b, kind)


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


## مبنى: أربعة جدران تحمل إحداثيات بالمتر (لترسم المادة نوافذها وأبوابها) وسطح.
## kind: KIND_FACADE للبيوت أو KIND_SHOP للمحلات.
func add_building(transform: Transform3D, size: Vector3, color: Color, kind: float) -> void:
	var half := size * 0.5
	var wall := surface(color, kind)
	var sides := [
		[Vector3(0, 0, 1), Vector3(1, 0, 0), size.x, half.z],
		[Vector3(0, 0, -1), Vector3(-1, 0, 0), size.x, half.z],
		[Vector3(1, 0, 0), Vector3(0, 0, -1), size.z, half.x],
		[Vector3(-1, 0, 0), Vector3(0, 0, 1), size.z, half.x],
	]
	for side: Array in sides:
		var normal: Vector3 = side[0]
		var along: Vector3 = side[1]
		var width: float = side[2]
		var center := normal * float(side[3])
		var corners := [
			[center - along * width * 0.5 - Vector3(0, half.y, 0), Vector2(0, 0)],
			[center + along * width * 0.5 - Vector3(0, half.y, 0), Vector2(width, 0)],
			[center + along * width * 0.5 + Vector3(0, half.y, 0), Vector2(width, size.y)],
			[center - along * width * 0.5 + Vector3(0, half.y, 0), Vector2(0, size.y)],
		]
		uv2 = Vector2(width, size.y)
		var world_normal := (transform.basis * normal).normalized()
		for index: int in [0, 2, 1, 0, 3, 2]:
			_empty = false
			_tool.set_color(wall)
			_tool.set_normal(world_normal)
			_tool.set_uv(corners[index][1])
			_tool.set_uv2(uv2)
			_tool.add_vertex(transform * (corners[index][0] as Vector3))
	uv2 = Vector2.ZERO
	# السطح خرسانة رمادية مغبرّة بشيء من لون المبنى، لا لون الواجهة نفسه (كانت السطوح برتقالية من فوق).
	var roof := color.lerp(Color(0.6, 0.58, 0.54, color.a), 0.65).darkened(0.12)
	_quad(transform, Vector3(-half.x, half.y, -half.z), Vector3(-half.x, half.y, half.z),
		Vector3(half.x, half.y, half.z), Vector3(half.x, half.y, -half.z), Vector3.UP, roof)


## وجه مستوٍ محدّب من نقاط محلية، يتجه بعيداً عن نقطة داخل المجسّم. يُحسب عموديّه من نقاطه.
func add_face(transform: Transform3D, points: PackedVector3Array, color: Color, inside: Vector3) -> void:
	if points.size() < 3:
		return
	var normal := Vector3.ZERO
	for i in range(1, points.size() - 1):
		normal += (points[i] - points[0]).cross(points[i + 1] - points[0])
	if normal.length_squared() < 0.0000001:
		return
	normal = normal.normalized()
	var centre := Vector3.ZERO
	for point in points:
		centre += point
	centre /= points.size()
	var ordered := points
	if normal.dot(centre - inside) < 0.0:
		ordered = points.duplicate()
		ordered.reverse()
		normal = -normal
	for i in range(1, ordered.size() - 1):
		_triangle(transform, ordered[0], ordered[i], ordered[i + 1], normal, color)


## يمدّ سطحاً ناعماً بين حلقات متتالية (هيكل سيارة). كل حلقة مغلقة وبعدد النقاط نفسه.
## colors: لون لكل ضلع من الحلقة (بين النقطة j والتي بعدها). العموديات تُحسب متوسطاً عند كل رأس،
## فيظهر السطح منحنياً لا مضلّعاً.
## skip: أضلاع لا تُبنى (بطن السيارة لا يراه أحد).
func add_loft(transform: Transform3D, rings: Array, colors: Array, skip: Array = []) -> void:
	var count: int = (rings[0] as PackedVector3Array).size()
	var normals: Array = []
	var centres: Array[Vector3] = []
	for ring: PackedVector3Array in rings:
		var blank := PackedVector3Array()
		blank.resize(count)
		normals.append(blank)
		var centre := Vector3.ZERO
		for point in ring:
			centre += point
		centres.append(centre / count)
	var faces: Array = []
	for i in rings.size() - 1:
		var inside := (centres[i] + centres[i + 1]) * 0.5
		for j in count:
			var k := (j + 1) % count
			var a: Vector3 = rings[i][j]
			var b: Vector3 = rings[i][k]
			var c: Vector3 = rings[i + 1][k]
			var d: Vector3 = rings[i + 1][j]
			var normal := (c - a).cross(d - b)
			if normal.dot((a + b + c + d) * 0.25 - inside) < 0.0:
				normal = -normal
			faces.append(normal)
			for corner: Array in [[i, j], [i, k], [i + 1, k], [i + 1, j]]:
				normals[corner[0]][corner[1]] += normal
	var face := 0
	for i in rings.size() - 1:
		for j in count:
			var k := (j + 1) % count
			var corners := [[i, j], [i, k], [i + 1, k], [i + 1, j]]
			var outward: Vector3 = faces[face]
			face += 1
			if skip.has(j):
				continue
			for pick: Array in [[0, 1, 2], [0, 2, 3]]:
				var points: Array[Vector3] = []
				var smooth: Array[Vector3] = []
				for index: int in pick:
					var corner: Array = corners[index]
					points.append(rings[corner[0]][corner[1]])
					smooth.append((normals[corner[0]][corner[1]] as Vector3).normalized())
				if (points[1] - points[0]).cross(points[2] - points[0]).dot(outward) < 0.0:
					points.reverse()
					smooth.reverse()
				# الوجه الأمامي في Godot مع عقارب الساعة، فيُعكس ترتيب الرأسين الأخيرين.
				for index: int in [0, 2, 1]:
					_empty = false
					_tool.set_color(colors[j])
					_tool.set_normal((transform.basis * smooth[index]).normalized())
					_tool.set_uv(uv)
					_tool.set_uv2(uv2)
					_tool.add_vertex(transform * points[index])


## سطح دوران حول المحور Y المحلي (قبة، رأس مئذنة): profile نقاط (نصف القطر، الارتفاع) من الأسفل إلى الأعلى.
## العموديات ناعمة، فتبدو القبة مستديرة بعدد قليل من الأضلاع.
func add_revolution(transform: Transform3D, profile: PackedVector2Array, segments: int, color: Color) -> void:
	var rings: Array = []
	for point in profile:
		var ring := PackedVector3Array()
		var radius := maxf(point.x, 0.02)
		for i in segments:
			var angle := TAU * i / segments
			ring.append(Vector3(cos(angle) * radius, point.y, sin(angle) * radius))
		rings.append(ring)
	var colors: Array = []
	colors.resize(segments)
	colors.fill(color)
	add_loft(transform, rings, colors)


## شكل بيضوي منخفض المضلعات (رأس، كتف...).
func add_ellipsoid(transform: Transform3D, radii: Vector3, color: Color, segments: int = 8, rings: int = 5) -> void:
	for ring in rings:
		var v0 := PI * ring / rings - PI * 0.5
		var v1 := PI * (ring + 1) / rings - PI * 0.5
		for segment in segments:
			var u0 := TAU * segment / segments
			var u1 := TAU * (segment + 1) / segments
			var corners := PackedVector3Array()
			for pair: Array in [[u0, v0], [u1, v0], [u1, v1], [u0, v1]]:
				var around: float = pair[0]
				var up: float = pair[1]
				var point := Vector3(cos(up) * cos(around), sin(up), cos(up) * sin(around)) * radii
				if corners.is_empty() or corners[corners.size() - 1].distance_to(point) > 0.0005:
					corners.append(point)
			add_face(transform, corners, color, Vector3.ZERO)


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
## bottom_cap = false يترك القاعدة السفلى مفتوحة (وجه الإطار الداخلي).
func add_cylinder(transform: Transform3D, radius: float, height: float, segments: int, color: Color, top_radius: float = -1.0,
		bottom_cap: bool = true) -> void:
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
		if bottom_cap:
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
		_tool.set_uv(uv)
		_tool.set_uv2(uv2)
		_tool.add_vertex(transform * point)
