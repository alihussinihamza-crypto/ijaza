class_name Foliage
extends RefCounted
## نخيل وأشجار بشكل أقرب للحقيقة: جذع بلحاء مصوَّر، وسعف أو عناقيد أوراق على ألواح من أطلس واحد
## (assets/textures/foliage/foliage.png، يولّده tools/make_photo_assets.py). كل ما يُبنى هنا شبكة واحدة ومادة واحدة،
## فنخيل القطعة كلها نداء رسم واحد. الألواح تُرى من الوجهين وتُقصّ بالألفا، وتتمايل في المظلّل.

const ATLAS := "res://assets/textures/foliage/foliage.png"
const SHADER := "res://assets/shaders/foliage.gdshader"
## مواضع الصور في الأطلس (كسور من عرضه وارتفاعه)، منقوصة قليلاً عن حوافها حتى لا تتسرب صورة إلى جارتها.
const FROND := Rect2(0.004, 0.006, 0.992, 0.238)
const LEAVES := [Rect2(0.006, 0.256, 0.488, 0.488), Rect2(0.506, 0.256, 0.488, 0.488)]
const PALM_BARK := Rect2(0.004, 0.754, 0.492, 0.242)
const TREE_BARK := Rect2(0.504, 0.754, 0.492, 0.242)
## طول اللحاء الذي تغطيه صورته مرة واحدة على الجذع، بالمتر.
const BARK_SPAN := 1.5

static var _material: ShaderMaterial

var _tool := SurfaceTool.new()
var _empty := true


func _init() -> void:
	_tool.begin(Mesh.PRIMITIVE_TRIANGLES)


static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = load(SHADER)
		_material.set_shader_parameter("atlas", load(ATLAS))
	return _material


func is_empty() -> bool:
	return _empty


func build_instance(node_name: String) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = _tool.commit()
	instance.material_override = material()
	return instance


## نخلة تمر: جذع يميل قليلاً، وتاج من أربع طبقات سعف: فتيّ قائم، ثم مقوّس، ثم متدلٍّ، ثم يابس معلّق.
func add_palm(base: Vector3, height: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(base * 10.0))
	var lean := Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0)) * 0.035 * height
	var crown := _trunk(base, height, 0.3, 0.2, lean, PALM_BARK, Color(1.0, 0.95, 0.88), 8)
	# كرة قواعد السعف تحت التاج.
	_trunk(crown - Vector3(0, 0.55, 0), 0.6, 0.3, 0.34, Vector3.ZERO, PALM_BARK, Color(0.8, 0.7, 0.52), 8)
	var tiers := [
		# [عدد السعف، ارتفاع الزاوية (راديان)، الطول، مقدار التدلّي، اللون].
		[5, 1.05, 2.5, 0.25, Color(1.12, 1.18, 0.95)],
		[7, 0.55, 3.5, 0.5, Color(1.0, 1.0, 1.0)],
		[7, 0.12, 3.7, 0.62, Color(0.88, 0.92, 0.9)],
		[3, -0.55, 2.9, 0.4, Color(1.5, 1.05, 0.62)],
	]
	for tier: Array in tiers:
		var count := int(tier[0])
		var start := rng.randf() * TAU
		for i in count:
			var around := start + TAU * (i + rng.randf_range(-0.22, 0.22)) / count
			var length := float(tier[2]) * rng.randf_range(0.88, 1.1) * clampf(height / 6.0, 0.8, 1.15)
			_frond(crown, around, float(tier[1]) + rng.randf_range(-0.12, 0.12), length, float(tier[3]), tier[4])


## شجرة شارع: جذع بلحاء، فروع قصيرة، وتاج كثيف من عناقيد أوراق.
func add_tree(base: Vector3, height: float, turn: float = 0.0) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(base * 10.0))
	var lean := Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0)) * 0.03 * height
	var fork := _trunk(base, height * 0.55, 0.19, 0.12, lean, TREE_BARK, Color(1.0, 0.96, 0.9), 7)
	var centre := fork + Vector3(0, height * 0.2, 0)
	var radius := Vector3(1.0, 0.72, 1.0) * height * 0.36
	for i in 3:
		var toward := Basis(Vector3.UP, turn + TAU * i / 3.0 + rng.randf_range(-0.4, 0.4)).z
		_trunk(fork - Vector3(0, 0.25, 0), height * 0.26, 0.08, 0.04, toward * height * 0.2, TREE_BARK, Color(0.92, 0.88, 0.82), 4)
	var leaves: Rect2 = LEAVES[rng.randi() % LEAVES.size()]
	var tint := Color(1.0, 1.0, 1.0).lerp(Color(0.86, 1.0, 0.8), rng.randf())
	var clusters := 18
	for i in clusters:
		# نقاط موزعة على كرة (لولب فيبوناتشي) حتى لا تبقى في التاج فجوة من أي جهة.
		var y := 1.0 - 2.0 * (i + 0.5) / clusters
		var ring := sqrt(1.0 - y * y)
		var angle := turn + i * 2.399963 + rng.randf_range(-0.3, 0.3)
		var out := Vector3(cos(angle) * ring, y, sin(angle) * ring)
		var at := centre + out * radius * rng.randf_range(0.62, 0.95)
		var size := height * rng.randf_range(0.34, 0.46)
		# أسفل التاج وعمقه أغمق، وأعلاه أفتح: ظل الأوراق على بعضها.
		var shade := clampf(0.62 + 0.38 * y + rng.randf_range(-0.06, 0.06), 0.45, 1.05)
		_cluster(at, (out + Vector3(rng.randf_range(-0.5, 0.5), rng.randf_range(-0.2, 0.5), rng.randf_range(-0.5, 0.5))).normalized(),
			out, size, leaves, Color(tint.r * shade, tint.g * shade, tint.b * shade), rng.randf() * TAU)


## شجيرة واطئة (حديقة جزرة وسطية أو حافة رصيف).
func add_shrub(base: Vector3, size: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(base * 10.0))
	var leaves: Rect2 = LEAVES[1]
	for i in 5:
		var out := Vector3(cos(i * 2.4), 0.55 + 0.25 * (i % 2), sin(i * 2.4)).normalized()
		var shade := 0.7 + 0.3 * out.y
		_cluster(base + Vector3(0, size * 0.45, 0) + out * size * 0.28, out, out, size * 0.95, leaves,
			Color(0.95 * shade, 1.0 * shade, 0.85 * shade), rng.randf() * TAU)


## جذع أسطواني يضيق ويميل. يعيد موضع قمته.
func _trunk(base: Vector3, height: float, radius_base: float, radius_top: float, lean: Vector3, bark: Rect2, tint: Color, sides: int) -> Vector3:
	var rings := maxi(2, ceili(height / BARK_SPAN) + 1)
	var previous: Array = []
	for ring in rings:
		var t := float(ring) / (rings - 1)
		# الميل يزداد مع الارتفاع (قوس خفيف)، وقاعدة الجذع أعرض.
		var centre := base + Vector3(0, height * t, 0) + lean * t * t
		var radius := lerpf(radius_base, radius_top, t) + radius_base * 0.3 * maxf(0.0, 1.0 - t * 6.0)
		var current: Array = []
		for side in sides + 1:
			var angle := TAU * side / sides
			var normal := Vector3(cos(angle), 0.0, sin(angle))
			var v := height * t / BARK_SPAN
			current.append([centre + normal * radius, normal, Vector2(float(side) / sides, v)])
		if not previous.is_empty():
			for side in sides:
				_bark_quad(previous[side], previous[side + 1], current[side + 1], current[side], bark, tint)
		previous = current
	return base + Vector3(0, height, 0) + lean


func _bark_quad(a: Array, b: Array, c: Array, d: Array, bark: Rect2, tint: Color) -> void:
	# إحداثي الطول يُقطع إلى خانة واحدة من الصورة لكل مقطع، فلا يخرج عن موضع اللحاء في الأطلس.
	var floor_v := floorf(minf((a[2] as Vector2).y, (d[2] as Vector2).y) + 0.001)
	for corner: Array in [a, b, c, a, c, d]:
		var uv: Vector2 = corner[2]
		_tool.set_color(Color(tint.r, tint.g, tint.b, 0.0))
		_tool.set_normal(corner[1])
		_tool.set_uv(Vector2(bark.position.x + bark.size.x * uv.x, bark.position.y + bark.size.y * clampf(1.0 - (uv.y - floor_v), 0.0, 1.0)))
		_tool.add_vertex(corner[0])
	_empty = false


## سعفة: شريطان على جانبي العِرق يرتفعان قليلاً (مقطع على شكل V)، يتقوّس العِرق وينزل مع طوله.
func _frond(crown: Vector3, around: float, lift: float, length: float, droop: float, tint: Color) -> void:
	var out := Vector3(cos(around), 0.0, sin(around))
	var side := Vector3(-out.z, 0.0, out.x)
	var parts := 4
	var half := length * 0.14
	var spine: Array[Vector3] = []
	for i in parts + 1:
		var t := float(i) / parts
		spine.append(crown + out * (length * t * cos(lift)) + Vector3.UP * (length * t * sin(lift) - droop * length * t * t))
	for i in parts:
		var t0 := float(i) / parts
		var t1 := float(i + 1) / parts
		var along := (spine[i + 1] - spine[i]).normalized()
		var normal := side.cross(along).normalized()
		if normal.y < 0.0:
			normal = -normal
		for wing: float in [-1.0, 1.0]:
			var edge0: Vector3 = spine[i] + side * wing * half + normal * half * 0.3
			var edge1: Vector3 = spine[i + 1] + side * wing * half + normal * half * 0.3
			var v_edge := 0.0 if wing < 0.0 else 1.0
			var lit: Vector3 = (normal + Vector3.UP * 0.6 + side * wing * 0.25).normalized()
			var corners := [
				[spine[i], Vector2(t0, 0.5), t0], [edge0, Vector2(t0, v_edge), t0],
				[edge1, Vector2(t1, v_edge), t1], [spine[i + 1], Vector2(t1, 0.5), t1],
			]
			for index: int in [0, 1, 2, 0, 2, 3]:
				var corner: Array = corners[index]
				var uv: Vector2 = corner[1]
				# طرف السعفة يتمايل أكثر من قاعدتها.
				_tool.set_color(Color(tint.r, tint.g, tint.b, float(corner[2]) * float(corner[2])))
				_tool.set_normal(lit)
				_tool.set_uv(FROND.position + FROND.size * uv)
				_tool.add_vertex(corner[0])
	_empty = false


## لوح عنقود أوراق مركزه at ووجهه نحو facing. عموديّه في الإضاءة هو الاتجاه من مركز التاج (lit) فيبدو التاج كتلة واحدة.
func _cluster(at: Vector3, facing: Vector3, lit: Vector3, size: float, leaves: Rect2, tint: Color, spin: float) -> void:
	var reference := Vector3.UP if absf(facing.y) < 0.9 else Vector3.RIGHT
	var right := facing.cross(reference).normalized()
	var up := right.cross(facing).normalized()
	var turned_right := right * cos(spin) + up * sin(spin)
	var turned_up := up * cos(spin) - right * sin(spin)
	var half := size * 0.5
	var corners := [
		[at - turned_right * half - turned_up * half, Vector2(0, 1)],
		[at + turned_right * half - turned_up * half, Vector2(1, 1)],
		[at + turned_right * half + turned_up * half, Vector2(1, 0)],
		[at - turned_right * half + turned_up * half, Vector2(0, 0)],
	]
	for index: int in [0, 1, 2, 0, 2, 3]:
		var corner: Array = corners[index]
		_tool.set_color(Color(tint.r, tint.g, tint.b, 0.6))
		_tool.set_normal((lit + Vector3.UP * 0.35).normalized())
		_tool.set_uv(leaves.position + leaves.size * (corner[1] as Vector2))
		_tool.add_vertex(corner[0])
	_empty = false
