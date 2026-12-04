class_name AdBoards
extends Node3D
## إعلانات الشوارع (القرارات 350 إلى 359): لوحات طرق على عمود، إعلانات على جدران المباني العالية،
## لوحات على السطوح، رايات معلّقة على واجهات المحلات، وألواح على الأرصفة. وإعلانات على جوانب الشاحنات (dress_vehicle).
##
## التصاميم صور في أطلسين لكل مجموعة (عريض 2:1، طويل 9:16) يرسمها tools/make_ads.py من data/ads.json.
## المجموعة الخاصة (صور حقيقية) خارج المستودع العام؛ إن غابت تُستعمل العامة (أشكال وكتابة)، فجهاز بناء جديد يعمل.
## كل وجوه صيغة واحدة شبكة واحدة بمادة واحدة (موضع الإعلان في UV الرؤوس، لا قيم لكل نسخة: القرار 104)،
## والهياكل (أعمدة، إطارات، كشافات) شبكة واحدة بمادة العالم. الوجوه تضيء ليلاً من night_amount في المظلّل.
##
## الوضع بقواعد لا بأسماء خرائط: نوع ما يحفّ الشارع (frontage) والمباني الصلبة التي بنتها الخريطة.
## يُنادى مرة من RoadMap.setup بعد بناء الشوارع والمباني (AdBoards.dress)، وكل ما يقف على رصيف يُسجَّل
## في عوائق المشاة ويحجز موضعه من الشواخص (SignPosts.reserve).

const PUBLIC_DIR := "res://assets/ads/public/"
const SHADER := "res://assets/shaders/ad_board.gdshader"
const FORMATS: PackedStringArray = ["wide", "tall"]
const STEEL := Color("6f757d")
const FRAME := Color("2a2d32")
const LENS := Color("f6efd2")
## مقدار الإضاءة الليلية في ألفا لون الرأس.
const LIT_BOARD := 1.0
const LIT_PANEL := 0.9
const LIT_BANNER := 0.6
const LIT_WALL := 0.35
const LIT_VEHICLE := 0.0
## نصف بكسل من حافة الخانة: مستويات التصغير لا تخلط إعلاناً بجاره.
const UV_INSET := 0.0015
const SHOP_FLOOR := 4.4
## أوطأ طابق فوق المحل في الخرائط (المدينة 3.2، مركز المدينة 3.3).
const FLOOR := 3.2

## للاختبارات: "public" أو "private" يفرض مجموعة. فارغ: الخاصة إن وُجدت، وإلا العامة.
static var force_set := ""
## مجلد المجموعة الخاصة. تغيّره الاختبارات إلى مجلد غائب لتجرّب ما يحدث على جهاز بناء جديد.
static var private_dir := "res://assets/ads/private/"
static var _materials: Dictionary = {}
static var _livery_meshes: Dictionary = {}

## ما وُضع: {type, position (Vector3), format, index, size (Vector2)}. تقرؤه الاختبارات.
var placed: Array[Dictionary] = []

var _faces: Dictionary = {}
var _frame := MeshBuilder.new()
var _body := StaticBody3D.new()
var _rng := RandomNumberGenerator.new()
var _network: RoadNetwork
var _obstacles: WalkObstacles
var _posts: SignPosts
var _config: Dictionary = {}
var _next := {}
## المدينة (إن كانت): تعرف ما علّقته على الواجهات (CityDistrict.dressed).
var _city: CityDistrict


## يضع إعلانات الخريطة كلها ويعيد عقدة تُضاف إليها. solid: جسم الخريطة الصلب (منه تُعرف المباني).
static func dress(map: RoadMap, solid: StaticBody3D, posts: SignPosts) -> AdBoards:
	var ads := AdBoards.new()
	ads._build(map, solid, posts)
	return ads


## المشهد خلف القائمة (RoadMap.backdrop) لا يصدمه شيء: تُحذف أجسام اللوحات. لوحات الرصيف باقية في سجل
## عوائق المشاة لأن AdBoards يكتبها فيه عند وضعها لا من أجسامها.
func free_bodies() -> void:
	if is_instance_valid(_body):
		_body.queue_free()


## المجموعة المستعملة: الخاصة إن وُجد أطلساها، وإلا العامة.
static func active_set() -> String:
	if force_set != "":
		return force_set
	for form in FORMATS:
		if not ResourceLoader.exists(private_dir + "ads_%s.png" % form):
			return "public"
	return "private"


## أرقام خانات الصيغة في أطلس المجموعة المستعملة، وإن طُلب نوع (safety / shop) فخاناته وحدها.
static func designs(format: String, kind: String = "") -> Array[int]:
	var found: Array[int] = []
	var index := 0
	for entry: Dictionary in ContentDB.get_doc("ads").get("sets", {}).get(active_set(), []):
		if str(entry.get("format", "")) != format:
			continue
		if kind == "" or str(entry.get("kind", "")) == kind:
			found.append(index)
		index += 1
	return found


## مستطيل الخانة في الأطلس (إحداثيات UV).
static func cell_rect(format: String, index: int) -> Rect2:
	var spec: Dictionary = ContentDB.get_doc("ads").get("atlas", {}).get(format, {})
	var columns := int(spec.get("columns", 1))
	var rows := int(spec.get("rows", 1))
	var size := Vector2(1.0 / columns, 1.0 / rows)
	return Rect2(Vector2(index % columns, index / columns) * size, size)


## مادة الصيغة: مشتركة بين كل وجوهها في الخريطة وعلى المركبات.
static func material(format: String) -> ShaderMaterial:
	var folder := private_dir if active_set() == "private" else PUBLIC_DIR
	var key := folder + format
	if not _materials.has(key):
		var shared := ShaderMaterial.new()
		shared.shader = load(SHADER)
		shared.set_shader_parameter("atlas", load(folder + "ads_%s.png" % format))
		_materials[key] = shared
	return _materials[key]


## إعلان على جانبي مركبة كبيرة (شاحنة صندوق، فان، حافلة صغيرة) بحسب نموذجها أو صنفها في ads.json.
## الشبكة تحمل موضع الإعلان في الأطلس، والمادة مشتركة: لا قيمة لكل مركبة في المادة (القرار 104).
## seed يختار هل تحمل المركبة إعلاناً وأيّه. يعيد العقدة المضافة أو null.
static func dress_vehicle(visual: MeshInstance3D, spec: Dictionary, model: String, seed: int) -> MeshInstance3D:
	var liveries: Dictionary = ContentDB.get_doc("ads").get("liveries", {})
	var panel: Dictionary = liveries.get("models", {}).get(model, {})
	var dims := Vector3.ZERO
	if not panel.is_empty():
		dims = VehicleModels.size(model)
	else:
		panel = liveries.get("classes", {}).get(str(spec.get("id", "")), {})
		var numbers: Array = spec.get("size", [])
		if panel.is_empty() or numbers.size() < 3 or model != "":
			return null
		dims = Vector3(numbers[0], numbers[1], numbers[2])
	var chooser := RandomNumberGenerator.new()
	chooser.seed = seed
	if chooser.randf() >= float(panel.get("share", 0.5)):
		return null
	var shop := designs("wide", "shop")
	if shop.is_empty():
		return null
	var index: int = shop[chooser.randi() % shop.size()]
	var key := "%s/%s/%s/%d" % [active_set(), model, spec.get("id", ""), index]
	if not _livery_meshes.has(key):
		_livery_meshes[key] = _livery_mesh(panel, dims, index)
	var decal := MeshInstance3D.new()
	decal.name = "Livery"
	decal.mesh = _livery_meshes[key]
	decal.material_override = material("wide")
	decal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	decal.visibility_range_end = visual.visibility_range_end
	visual.add_child(decal)
	return decal


static func _livery_mesh(panel: Dictionary, dims: Vector3, index: int) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y: Array = panel.get("y", [0.4, 0.9])
	var z: Array = panel.get("z", [-0.45, 0.15])
	var low := float(y[0]) * dims.y
	var high := float(y[1]) * dims.y
	var back := float(z[0]) * dims.z
	var front := float(z[1]) * dims.z
	var length := front - back
	var height := high - low
	# الإعلان 2:1 في وسط اللوح بلا تشويه: يقصّ من الأطراف أو من الأعلى.
	var rect := _inset(cell_rect("wide", index))
	if length / height > 2.0:
		var trim := (length - height * 2.0) * 0.5
		back += trim
		front -= trim
	else:
		var trim := (height - length * 0.5) * 0.5
		low += trim
		high -= trim
	var x := float(panel.get("x", 0.5)) * dims.x
	for side: float in [-1.0, 1.0]:
		# الناظر من جهة +X يقرأ من الأمام إلى الخلف، ومن جهة -X من الخلف إلى الأمام.
		var start := front if side > 0.0 else back
		var finish := back if side > 0.0 else front
		var corners := [
			[Vector3(x * side, high, start), rect.position],
			[Vector3(x * side, high, finish), Vector2(rect.end.x, rect.position.y)],
			[Vector3(x * side, low, finish), rect.end],
			[Vector3(x * side, low, start), Vector2(rect.position.x, rect.end.y)],
		]
		for corner: int in [0, 1, 2, 0, 2, 3]:
			tool.set_color(Color(1, 1, 1, LIT_VEHICLE))
			tool.set_normal(Vector3(side, 0, 0))
			tool.set_uv(corners[corner][1])
			tool.add_vertex(corners[corner][0])
	return tool.commit()


static func _inset(rect: Rect2) -> Rect2:
	return rect.grow(-UV_INSET)


func _build(map: RoadMap, solid: StaticBody3D, posts: SignPosts) -> void:
	name = "AdBoards"
	_network = map.network
	_city = map._city
	_obstacles = map.walk_obstacles
	_posts = posts
	_config = ContentDB.get_doc("ads").get("placement", {})
	_rng.seed = hash("ads/" + str(map.layout.get("id", "")))
	_body.name = "AdBodies"
	add_child(_body)
	for form in FORMATS:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		_faces[form] = [tool, false]
		_next[form] = {}
	var buildings := _buildings(solid)
	for cell: Vector2i in _network.tiles:
		var tile: Dictionary = _network.tiles[cell]
		for arm: String in tile.arms:
			match _frontage(tile, arm):
				"open":
					_verge_billboard(tile, arm, cell)
				"shops":
					_pavement_panels(tile, arm)
	for building: Dictionary in buildings:
		_dress_building(building)
	for form in FORMATS:
		if _faces[form][1]:
			var faces := MeshInstance3D.new()
			faces.name = "AdFaces_" + form
			faces.mesh = (_faces[form][0] as SurfaceTool).commit()
			faces.material_override = material(form)
			faces.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(faces)
	if not _frame.is_empty():
		add_child(_frame.build_instance("AdFrames"))


func _frontage(tile: Dictionary, arm: String) -> String:
	return str(_network.profiles[tile.arms[arm].profile].get("frontage", "houses"))


## الإعلان التالي من صيغة ونوع بالتناوب، فلا يتكرر إعلان في مكانين متجاورين ما دام غيره موجوداً.
func _pick(format: String, kind: String = "") -> int:
	var choices := designs(format, kind)
	if choices.is_empty():
		choices = designs(format)
	if choices.is_empty():
		return -1
	var key := kind
	var turn := int(_next[format].get(key, _rng.randi() % choices.size()))
	_next[format][key] = turn + 1
	return choices[turn % choices.size()]


## وجه إعلان. pose: مركزه، و +Z المحلي نحو الناظر. lit: إضاءته ليلاً.
func _add_face(format: String, index: int, pose: Transform3D, size: Vector2, lit: float, type: String) -> void:
	if index < 0:
		return
	var tool: SurfaceTool = _faces[format][0]
	_faces[format][1] = true
	var rect := _inset(cell_rect(format, index))
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	var corners := [
		[Vector3(-hx, hy, 0), rect.position], [Vector3(hx, hy, 0), Vector2(rect.end.x, rect.position.y)],
		[Vector3(hx, -hy, 0), rect.end], [Vector3(-hx, -hy, 0), Vector2(rect.position.x, rect.end.y)],
	]
	for corner: int in [0, 1, 2, 0, 2, 3]:
		tool.set_color(Color(1, 1, 1, lit))
		tool.set_normal(pose.basis.z)
		tool.set_uv(corners[corner][1])
		tool.add_vertex(pose * (corners[corner][0] as Vector3))
	placed.append({"type": type, "position": pose.origin, "normal": pose.basis.z, "format": format, "index": index, "size": size})


func _flat(point: Vector2, height: float = 0.0) -> Vector3:
	return Vector3(point.x, height, point.y)


## وضعية محورها +Z المحلي على الاتجاه المطلوب (كما في RoadMap._pose).
func _pose(point: Vector2, forward: Vector2, height: float = 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, atan2(forward.x, forward.y)), _flat(point, height))


func _add_collider(pose: Transform3D, size: Vector3) -> void:
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collider.shape = box
	collider.transform = pose
	_body.add_child(collider)


# ------------------------------------------------------------ لوحة طريق على عمود (الطرق الخارجية)

## على جانب الطريق الخارجي، وراء الحاجز المعدني: لوحة بوجهين مائلة قليلاً نحو الطريق.
## قطعة من كل billboard_every_tiles، والجهة تتناوب.
func _verge_billboard(tile: Dictionary, arm: String, cell: Vector2i) -> void:
	var every := maxi(1, int(_config.get("billboard_every_tiles", 2)))
	if (cell.x + cell.y) % every != 0 or tile.piece.get("checkpoint", false):
		return
	# ذراع واحد لكل قطعة: الأول بترتيب الجهات.
	for other: String in RoadNetwork.DIRS:
		if tile.arms.has(other):
			if other != arm:
				return
			break
	var outward: Vector2 = RoadNetwork.DIRS[arm]
	var right := RoadNetwork.right_of(outward)
	var profile: Dictionary = _network.profiles[tile.arms[arm].profile]
	var side := 1.0 if (cell.y / every) % 2 == 0 else -1.0
	var reach := _network.tile_size * 0.5 - float(tile.half)
	var size_data: Array = _config.get("billboard_size", [8.0, 4.0])
	var size := Vector2(size_data[0], size_data[1])
	var lateral := float(profile.half_width) + float(profile.sidewalk) + float(_config.get("verge_setback", 5.5)) + size.x * 0.5 * 0.9
	var foot: Vector2 = tile.center + outward * (float(tile.half) + reach * 0.5) + right * side * lateral
	if not _network.bounds().grow(-size.x).has_point(foot):
		return
	if not _posts.is_free(_flat(foot), float(_config.get("clear_of_signs", 3.0))):
		return
	# مائلة نحو الطريق: من يقترب من أي جهة يرى وجهاً.
	var facing := outward.rotated(-side * 0.26)
	_unipole(foot, facing, size, float(_config.get("billboard_height", 6.5)))


## لوحة كبيرة على عمود واحد بوجهين، وممشى صيانة وكشافات.
func _unipole(foot: Vector2, facing: Vector2, size: Vector2, height: float) -> void:
	var pose := _pose(foot, facing, height)
	_frame.add_cylinder(_pose(foot, facing, (height - size.y * 0.5) * 0.5), 0.32, height - size.y * 0.5, 10, STEEL, 0.26)
	_frame.add_box(pose, Vector3(size.x + 0.3, size.y + 0.3, 0.42), FRAME)
	_frame.add_box(_pose(foot, facing, height - size.y * 0.5 - 0.1), Vector3(size.x * 0.4, 0.2, 0.9), STEEL)
	_add_face("wide", _pick("wide", "safety" if placed.size() % 3 != 2 else "shop"), pose * Transform3D(Basis(), Vector3(0, 0, 0.22)), size, LIT_BOARD, "billboard")
	_add_face("wide", _pick("wide"), pose * Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, -0.22)), size, LIT_BOARD, "billboard")
	for face: float in [1.0, -1.0]:
		for k in 3:
			var x := (k - 1) * size.x * 0.33
			var arm_pose := pose * Transform3D(Basis(), Vector3(x, size.y * 0.5 + 0.25, face * 0.75))
			_frame.add_box(pose * Transform3D(Basis(), Vector3(x, size.y * 0.5 + 0.2, face * 0.45)), Vector3(0.06, 0.06, 0.6), STEEL)
			_frame.add_box(arm_pose, Vector3(0.36, 0.14, 0.24), FRAME)
			_frame.add_box(arm_pose * Transform3D(Basis(), Vector3(0, -0.08, 0)), Vector3(0.3, 0.02, 0.18), MeshBuilder.surface(LENS, MeshBuilder.KIND_LIGHT))
	_add_collider(_pose(foot, facing, 2.0), Vector3(0.64, 4.0, 0.64))
	_obstacles.add_post(foot, 0.34, "billboard")
	_posts.reserve(_flat(foot))


# ------------------------------------------------------------ ألواح الأرصفة (شوارع المحلات)

## لوح إعلان قائم بوجهين على رصيف شارع المحلات، لصق حاجز المحلات وموازٍ للشارع: وجه للشارع ووجه للمحلات،
## ولا يأخذ من عرض الرصيف إلا 0.4 م (لوح معترض كان يحبس المشاة عند الأركان). لا يقف قرب عبور المشاة ولا قرب شاخصة أو عمود أو شجرة.
func _pavement_panels(tile: Dictionary, arm: String) -> void:
	var outward: Vector2 = RoadNetwork.DIRS[arm]
	var right := RoadNetwork.right_of(outward)
	var profile: Dictionary = _network.profiles[tile.arms[arm].profile]
	var sidewalk := float(profile.sidewalk)
	if sidewalk < 2.4:
		return
	var reach := _network.tile_size * 0.5 - float(tile.half)
	var near := 3.0
	if tile.piece.get("crossings", []).has(arm):
		near = RoadNetwork.CROSSING_OFFSET + float(_config.get("clear_of_crossing", 6.0))
	var far := reach - 3.0
	if (tile.arms[arm]["in"][0] as LaneSegment).is_entry:
		far = reach - 10.0
	if far - near < 2.0:
		return
	var size_data: Array = _config.get("panel_size", [1.2, 2.13])
	var size := Vector2(size_data[0], size_data[1])
	for side: float in [-1.0, 1.0]:
		if _rng.randf() >= float(_config.get("panel_share", 0.5)):
			continue
		var lateral := float(profile.half_width) + sidewalk - 0.32
		var along := _rng.randf_range(near, far)
		var foot: Vector2 = tile.center + outward * (float(tile.half) + along) + right * side * lateral
		if not _posts.is_free(_flat(foot), float(_config.get("clear_of_signs", 3.0))) or _obstacles.blocks(foot, 1.3):
			continue
		_panel(foot, -right * side, size)


func _panel(foot: Vector2, facing: Vector2, size: Vector2) -> void:
	var middle := 0.3 + size.y * 0.5 + 0.08
	var pose := _pose(foot, facing, middle)
	_frame.add_box(_pose(foot, facing, 0.16), Vector3(size.x + 0.3, 0.32, 0.4), STEEL)
	_frame.add_box(pose, Vector3(size.x + 0.16, size.y + 0.22, 0.2), FRAME)
	_frame.add_box(_pose(foot, facing, middle + size.y * 0.5 + 0.16), Vector3(size.x + 0.24, 0.08, 0.26), STEEL)
	_add_face("tall", _pick("tall"), pose * Transform3D(Basis(), Vector3(0, 0, 0.105)), size, LIT_PANEL, "panel")
	_add_face("tall", _pick("tall"), pose * Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, -0.105)), size, LIT_PANEL, "panel")
	_add_collider(_pose(foot, facing, 1.2), Vector3(size.x + 0.3, 2.4, 0.4))
	_obstacles.add_box(foot, facing, Vector2((size.x + 0.3) * 0.5, 0.2), "ad_panel")
	_posts.reserve(_flat(foot))


# ------------------------------------------------------------ المباني

## ما علّقته المدينة على هذه الواجهة (CityDistrict.dressed_spans)، فارغ في غيرها.
func _dressing(building: Dictionary, face: Dictionary) -> Array:
	if _city == null:
		return []
	var origin := (building.transform as Transform3D).origin
	return _city.dressed_spans(Vector2(origin.x, origin.z), face.normal)


## هل يقع موضع على عرض الواجهة (من وسطها) داخل مقطع مشغول، بهامش لإطار الراية وذراعيها؟
static func _occupied(spans: Array, offset: float) -> bool:
	for span: Vector2 in spans:
		if offset > span.x - 0.15 and offset < span.y + 0.15:
			return true
	return false


## المباني من جسم الخريطة الصلب: صناديق قائمة على الأرض أعلى من 3.3 م وأعرض من 4 م في الجهتين.
func _buildings(solid: StaticBody3D) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	if solid == null:
		return found
	for child in solid.get_children():
		var collider := child as CollisionShape3D
		if collider == null or not (collider.shape is BoxShape3D):
			continue
		var size := (collider.shape as BoxShape3D).size
		var origin := collider.transform.origin
		if size.y < 3.3 or minf(size.x, size.z) < 4.0 or absf(origin.y - size.y * 0.5) > 0.3:
			continue
		found.append({"transform": collider.transform, "size": size, "shop": bool(collider.get_meta(RoadMap.SHOP_META, false))})
	return found


## جهات المبنى المطلة على شارع: {normal, along, center (عند الأرض), width, frontage}.
func _street_faces(building: Dictionary) -> Array[Dictionary]:
	var faces: Array[Dictionary] = []
	var transform: Transform3D = building.transform
	var size: Vector3 = building.size
	var origin := Vector2(transform.origin.x, transform.origin.z)
	for axis in [[transform.basis.x, size.x, size.z], [transform.basis.z, size.z, size.x]]:
		var direction := Vector2((axis[0] as Vector3).x, (axis[0] as Vector3).z).normalized()
		for sign: float in [1.0, -1.0]:
			var normal: Vector2 = direction * sign
			var center: Vector2 = origin + normal * float(axis[1]) * 0.5
			for distance: float in [4.5, 8.0, 11.5]:
				var hit := _network.locate(center + normal * distance, 3.0)
				if hit.is_empty():
					continue
				var segment: LaneSegment = hit.segment
				var tile: Dictionary = _network.tiles.get(segment.cell, {})
				var frontage := "houses"
				if tile.has("arms") and (tile.arms as Dictionary).has(segment.arm):
					frontage = _frontage(tile, segment.arm)
				elif tile.has("arms"):
					for arm: String in tile.arms:
						if _frontage(tile, arm) == "shops":
							frontage = "shops"
				faces.append({"normal": normal, "along": Vector2(normal.y, -normal.x), "center": center,
					"width": float(axis[2]), "frontage": frontage, "distance": distance})
				break
	return faces


func _dress_building(building: Dictionary) -> void:
	var size: Vector3 = building.size
	var faces := _street_faces(building)
	if faces.is_empty():
		return
	var face: Dictionary = faces[_rng.randi() % faces.size()]
	# محل (علامة RoadMap.SHOP_META، لا ارتفاع: طوابق المدينة 3.2 م وطوابق مركز المدينة 3.3) يطل على شارع محلات.
	var shop: bool = face.frontage == "shops" and bool(building.get("shop", false))
	var roll := _rng.randf()
	var dressing := _dressing(building, face)
	if size.y >= float(_config.get("wall_min_height", 7.0)) and roll < float(_config.get("wall_share", 0.45)):
		# لا إعلان جدار فوق شرفات المدينة ومكيّفاتها وشناشيلها، ولا على واجهات السوق (بسطات ومظلات وشناشيل).
		if dressing.is_empty() and face.frontage != "souq":
			_wall_wrap(building, face)
	elif shop and size.y >= SHOP_FLOOR + FLOOR - 0.1 and roll < float(_config.get("wall_share", 0.45)) + float(_config.get("banner_share", 0.35)):
		_banner(building, face, dressing)
	elif shop and size.y <= 12.0 and _rng.randf() < float(_config.get("rooftop_share", 0.3)):
		_rooftop(building, face)


## إعلان طويل على جدار مبنى فوق طابق المحلات، ملصق به.
func _wall_wrap(building: Dictionary, face: Dictionary) -> void:
	var size: Vector3 = building.size
	var bottom := SHOP_FLOOR + 0.5
	var top := size.y - 0.6
	var height := minf(top - bottom, 16.0)
	var width := height * 9.0 / 16.0
	if width > float(face.width) - 1.2:
		width = float(face.width) - 1.2
		height = width * 16.0 / 9.0
	if height < 2.4:
		return
	var offset := _rng.randf_range(-1.0, 1.0) * maxf(0.0, (float(face.width) - width) * 0.5 - 0.6)
	var point: Vector2 = face.center + face.along * offset + face.normal * 0.07
	var pose := _pose(point, face.normal, top - height * 0.5)
	_frame.add_box(_pose(face.center + face.along * offset + face.normal * 0.02, face.normal, top - height * 0.5),
		Vector3(width + 0.3, height + 0.3, 0.04), FRAME)
	_add_face("tall", _pick("tall"), pose, Vector2(width, height), LIT_WALL, "wall")


## راية بوجهين معلّقة على واجهة المحل فوق طابقه، عمودية على الشارع: يراها السائق قادماً من الجهتين.
## dressing: مقاطع الواجهة المشغولة (شرفات، مكيّفات): الراية في طرف خالٍ منها، وإلا فلا راية.
func _banner(building: Dictionary, face: Dictionary, dressing: Array = []) -> void:
	var size := Vector2(1.5, 1.5 * 16.0 / 9.0)
	var edge := float(face.width) * 0.5 - 0.7
	var offset := edge * (1.0 if _rng.randf() < 0.5 else -1.0)
	if _occupied(dressing, offset):
		offset = -offset
		if _occupied(dressing, offset):
			return
	var point: Vector2 = face.center + face.along * offset + face.normal * (size.x * 0.5 + 0.35)
	var middle := SHOP_FLOOR + 0.6 + size.y * 0.5
	if middle + size.y * 0.5 > (building.size as Vector3).y - 0.3:
		return
	var pose := _pose(point, face.along, middle)
	for height: float in [middle + size.y * 0.5 + 0.06, middle - size.y * 0.5 - 0.06]:
		_frame.add_box(_pose(face.center + face.along * offset + face.normal * (size.x * 0.5 + 0.2), face.along, height),
			Vector3(size.x + 0.4, 0.07, 0.07), STEEL)
	_frame.add_box(pose, Vector3(size.x + 0.08, size.y + 0.08, 0.06), FRAME)
	_add_face("tall", _pick("tall", "shop"), pose * Transform3D(Basis(), Vector3(0, 0, 0.035)), size, LIT_BANNER, "banner")
	_add_face("tall", _pick("tall", "shop"), pose * Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, -0.035)), size, LIT_BANNER, "banner")


## لوحة على سطح محل من طابق أو طابقين، على قائمتين، تواجه الشارع.
func _rooftop(building: Dictionary, face: Dictionary) -> void:
	var roof := (building.size as Vector3).y + 0.14
	var width := minf(float(face.width) - 1.0, 7.0)
	if width < 3.0:
		return
	var size := Vector2(width, width * 0.5)
	var point: Vector2 = face.center - face.normal * 0.9
	var middle := roof + 0.9 + size.y * 0.5
	var pose := _pose(point, face.normal, middle)
	for x: float in [-0.32, 0.32]:
		var leg: Vector2 = point + face.along * size.x * x - face.normal * 0.34
		_frame.add_box(_pose(leg, face.normal, roof + (0.9 + size.y * 0.5) * 0.5), Vector3(0.14, 0.9 + size.y * 0.5, 0.14), STEEL)
		_frame.add_box(_pose(leg - face.normal * 0.7, face.normal, roof + 0.5), Vector3(0.1, 0.1, 1.5) , STEEL)
	_frame.add_box(pose * Transform3D(Basis(), Vector3(0, 0, -0.12)), Vector3(size.x + 0.2, size.y + 0.2, 0.2), FRAME)
	_add_face("wide", _pick("wide", "shop"), pose, size, LIT_BOARD, "rooftop")
	for k in 2:
		var lamp := pose * Transform3D(Basis(), Vector3((k - 0.5) * size.x * 0.5, size.y * 0.5 + 0.2, 0.55))
		_frame.add_box(lamp, Vector3(0.32, 0.12, 0.22), FRAME)
		_frame.add_box(lamp * Transform3D(Basis(), Vector3(0, -0.07, 0)), Vector3(0.26, 0.02, 0.16), MeshBuilder.surface(LENS, MeshBuilder.KIND_LIGHT))
