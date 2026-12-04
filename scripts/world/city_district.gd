class_name CityDistrict
extends RefCounted
## ما يخصّ خريطة المدينة (data/maps/city.json، يولّدها tools/make_city_map.py، القرارات 301 إلى 305):
## المعالم المبنية على قطعها (مدرسة، جامعة، مستشفى، جامع، حديقة، السوق)، النهر وجسراه وكورنيشه،
## وتفاصيل الشوارع العراقية: حافات مدهونة بالأسود والأصفر، أشجار في أحواض الرصيف، سياج وأعمدة إنارة مزدوجة
## على الجزرة، مولّدات وأعمدة أسلاك، بسطات السوق ومظلاته، شرفات ومكيّفات وشناشيل على المباني.
## يبني في شبكات الخريطة نفسها (RoadMap._solid و _detail و _foliage)، وكل ما يقف على رصيف يمشي عليه الناس
## يُسجَّل في سجل عوائق المشاة (RoadMap.walk_obstacles، القرار 190). لا نص يراه اللاعب هنا: اللوحات مفاتيح ui.csv.
## السطوح والجدران الصمّاء وحواف الطريق متروكة للإعلانات (يضيفها غيرنا): لا لوحات إعلان هنا.

## معالم مفتوحة على الشارع: الركن أمامها ساحة أو حديقة بسياج، لا بيت يحجبها.
const OPEN_PLACES := ["school", "university", "hospital", "mosque", "park"]
const WATER := Color("40594f")
const EMBANKMENT := Color("c2ad86")
const RAIL := Color("2c3036")
const RAIL_LIGHT := Color("d9d6cc")
const LAWN := Color("8a9a55")
const LAWN_DARK := Color("6f8343")
const PAVING := Color("c8c1b2")
const MARBLE := Color("dcd5c8")
const KERB_BLACK := Color("1e1f22")
const YELLOW_BRICK := ["d3bb8d", "c8ae80", "d9c59f", "c4a877", "ceb487"]
const AVENUE_WALLS := ["dcd3c2", "cfc4ad", "e3dccd", "c9c2b4", "d6c7a6", "b9b2a4", "d9cdb5"]
const SCHOOL_WALL := Color("e7d6a8")
const HOSPITAL_WALL := Color("e8e5dc")
const UNIVERSITY_WALL := Color("d8cbb0")
const TURQUOISE := Color("1c8c8f")
const GOLD := Color("e2b046")
const WOOD := ["7a4a28", "6b4023", "845530", "5e3a1f", "3f6f78", "4d6e45"]
const STALL_CLOTH := ["c8372d", "1f5fa8", "e0a81c", "2e7d4f", "8e3b8a", "d9d4c3"]
const GOODS := ["c9452f", "e3b23c", "6f8f3a", "e07b39", "b43c4b", "efe3c4", "3a6ea5", "8c5a35"]
const GENERATOR := Color("5f6b5e")
const BOARD_BLUE := Color("124b86")
const BOARD_GREEN := Color("0f5a3c")
const BOARD_RED := Color("a3221d")
## لا يُرسم ما يقف في الساحات والحدائق من أبعد من هذا (ما يُرى من الشارع أكبر منه).
const PROP_RANGE := 150.0

var map: RoadMap
var _rng := RandomNumberGenerator.new()
## المعالم التي بُنيت (تُبنى مرة على قطعها كلها).
var _built := {}
## ما علّقناه على واجهات المباني (شرفات، مكيّفات، شناشيل): مفتاحه dressed_key(موضع المبنى)، وقيمته قائمة
## {normal, spans, face (وسط الواجهة على الأرض), wide}، و spans مقاطع Vector2 على عرض الواجهة من وسطها (باتجاه along = (normal.y, -normal.x)).
## AdBoards لا يلصق إعلان جدار على واجهة فيها شيء، ولا راية فوق شرفة أو مكيّف.
var dressed := {}
var _river_col := -1
var _river_depth := 1.7


func _init(road_map: RoadMap) -> void:
	map = road_map
	_rng.seed = 20261203
	var river: Dictionary = map.layout.get("river", {})
	if river.has("col"):
		_river_col = int(river.col)
		_river_depth = float(river.get("depth", 1.7))


# ---------------------------------------------------------------------------
# أسئلة عن الخريطة
# ---------------------------------------------------------------------------

## نوع المعلم أو القطعة: "park" و "school"... لقطعة معلم، أو نوع القطعة نفسه ("river"، "riverside"، "houses").
func owner_of(cell: Vector2i) -> String:
	var kind := map.block_kind(cell)
	if kind.begins_with("place:"):
		return str(map.place(kind.trim_prefix("place:")).get("kind", ""))
	return kind


## ركن قطعة طريق (أو جهتها التي بلا ذراع) يطل على معلم مفتوح أو على النهر: نوعه، وإلا "".
## direction: الجهة من مركز القطعة في المستوى الأفقي (إشارتا x و z: +X غرب، +Z شمال).
func lot_owner(cell: Vector2i, direction: Vector2) -> String:
	var dc := -int(signf(direction.x))
	var dr := -int(signf(direction.y))
	var around: Array[Vector2i] = []
	if dc != 0:
		around.append(Vector2i(cell.x, cell.y + dc))
	if dr != 0:
		around.append(Vector2i(cell.x + dr, cell.y))
	if dc != 0 and dr != 0:
		around.append(Vector2i(cell.x + dr, cell.y + dc))
	for neighbour in around:
		if map.network.tiles.has(neighbour):
			continue
		var kind := owner_of(neighbour)
		if OPEN_PLACES.has(kind) or kind == "river" or kind == "riverside":
			return kind
		return ""
	return ""


## مدى النهر على محور x: [الأدنى، الأعلى]، أو فارغ إن لم يكن في الخريطة نهر.
func river_span() -> Vector2:
	if _river_col < 0:
		return Vector2.ZERO
	var x := map.network.cell_center(Vector2i(0, _river_col)).x
	var half := map.network.tile_size * 0.5
	return Vector2(x - half, x + half)


## هل تقع نقطة (بنصف عرض half على x) فوق النهر؟
func over_river(point: Vector2, half: float) -> bool:
	var span := river_span()
	if span == Vector2.ZERO:
		return false
	return point.x + half > span.x and point.x - half < span.y


func wall_color(brick: bool, frontage: String) -> Color:
	var palette: Array = YELLOW_BRICK if brick or frontage == "souq" else (AVENUE_WALLS if frontage == "shops" else RoadMap.HOUSE_COLORS)
	var color := Color(str(palette[_rng.randi() % palette.size()]))
	return color.lightened(_rng.randf_range(0.0, 0.06)).darkened(_rng.randf_range(0.0, 0.08))


# ---------------------------------------------------------------------------
# أدوات صغيرة
# ---------------------------------------------------------------------------

func _pose(point: Vector2, forward: Vector2, height: float = 0.0) -> Transform3D:
	return map._pose(point, forward, height)


func _flat(point: Vector2, height: float = 0.0) -> Vector3:
	return Vector3(point.x, height, point.y)


func _collider(pose: Transform3D, size: Vector3) -> void:
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collider.shape = box
	collider.transform = pose
	map._static_body.add_child(collider)


func _building(at: Vector2, forward: Vector2, size: Vector3, color: Color, kind: float, bottom := 0.0) -> void:
	var pose := _pose(at, forward, bottom + size.y * 0.5)
	map._solid.add_building(pose, size, color, kind)
	_collider(pose, size)


## إطار محلي لمعلم: centre مركز قطعه، front جهة الشارع الذي يطل عليه، half نصف مقاسه (عرضي، أمامي).
func _frame(place: Dictionary) -> Dictionary:
	var cells: Array = place.get("cells", [])
	var a: Vector2 = map.network.cell_center(Vector2i(int(cells[0][0]), int(cells[0][1])))
	var b: Vector2 = map.network.cell_center(Vector2i(int(cells[1][0]), int(cells[1][1])))
	var size := Vector2(absf(a.x - b.x), absf(a.y - b.y)) + Vector2.ONE * map.network.tile_size
	var front: Vector2 = RoadNetwork.DIRS.get(str(place.get("front", "n")), Vector2(0, 1))
	var half := Vector2(size.y, size.x) * 0.5 if absf(front.x) > 0.5 else size * 0.5
	return {"centre": (a + b) * 0.5, "front": front, "side": RoadNetwork.right_of(front), "half": half}


## نقطة في إطار المعلم: across على عرضه (جهة side)، ahead نحو الشارع.
func _at(frame: Dictionary, across: float, ahead: float) -> Vector2:
	return (frame.centre as Vector2) + (frame.side as Vector2) * across + (frame.front as Vector2) * ahead


## مقاس على محاور الإطار (عرض، ارتفاع، عمق) إلى مقاس صندوق يتجه نحو front.
func _box_in(frame: Dictionary, across: float, ahead: float, height: float, bottom: float, size: Vector3, color: Color,
		kind: float = -1.0, solid := true) -> void:
	var at := _at(frame, across, ahead)
	var pose := _pose(at, frame.front, bottom + size.y * 0.5)
	if kind >= 0.0:
		map._solid.add_building(pose, size, color, kind)
	else:
		map._solid.add_box(pose, size, color)
	if solid:
		_collider(pose, size)


## لوحة باسم بمفتاح من ui.csv: لوح ملوّن وكتابة بيضاء تواجه facing.
func _board(at: Vector2, facing: Vector2, height: float, key: String, width: float, color: Color, font_size := 72) -> void:
	map._solid.add_box(_pose(at, facing, height), Vector3(width, 1.1, 0.14), color)
	map._solid.add_box(_pose(at - facing * 0.02, facing, height), Vector3(width + 0.16, 1.26, 0.1), RAIL_LIGHT)
	var label := Label3D.new()
	label.text = key
	label.font = UiTheme.font_bold
	label.font_size = font_size
	label.pixel_size = 0.0075
	label.outline_size = 0
	label.modulate = Color.WHITE
	label.shaded = false
	label.double_sided = false
	label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	label.width = width / label.pixel_size
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.visibility_range_end = RoadMap.DETAIL_RANGE
	label.transform = _pose(at + facing * 0.08, facing, height)
	map.add_child(label)


## سياج: جدار واطئ وقضبان حديد فوقه، يُرى من خلاله. على الجسر درابزين خرساني بأعمدة.
func build_fence(middle: Vector2, along: Vector2, length: float, bridge := false) -> void:
	if bridge:
		map._solid.add_box(_pose(middle, along, 0.35), Vector3(0.36, 0.7, length), MeshBuilder.surface(EMBANKMENT.lightened(0.1), MeshBuilder.KIND_CONCRETE))
		map._solid.add_box(_pose(middle, along, 1.02), Vector3(0.3, 0.08, length), RAIL_LIGHT)
		var posts := maxi(int(length / 2.2), 1)
		for i in posts + 1:
			var at := middle + along * (length * (float(i) / posts - 0.5))
			map._detail.add_box(_pose(at, along, 0.85), Vector3(0.12, 0.3, 0.12), RAIL_LIGHT.darkened(0.15))
		return
	map._solid.add_box(_pose(middle, along, 0.3), Vector3(0.3, 0.6, length), MeshBuilder.surface(PAVING.darkened(0.1), MeshBuilder.KIND_CONCRETE))
	map._solid.add_box(_pose(middle, along, 1.55), Vector3(0.06, 0.05, length), RAIL)
	map._solid.add_box(_pose(middle, along, 0.72), Vector3(0.06, 0.05, length), RAIL)
	# قضبان عمودية: صف منها كل 12 سم يُرسم لوحاً واحداً بشرائح، لا مئات الصناديق.
	var bars := maxi(int(length / 0.36), 1)
	for i in bars:
		var at := middle + along * (length * ((i + 0.5) / bars - 0.5))
		map._detail.add_box(_pose(at, along, 1.14), Vector3(0.025, 0.84, 0.025), RAIL)
	var posts := maxi(int(length / 3.0), 1)
	for i in posts + 1:
		var at := middle + along * (length * (float(i) / posts - 0.5))
		map._solid.add_box(_pose(at, along, 0.85), Vector3(0.36, 1.7, 0.36), MeshBuilder.surface(PAVING.darkened(0.18), MeshBuilder.KIND_CONCRETE))


# ---------------------------------------------------------------------------
# الأرض والنهر والجسر
# ---------------------------------------------------------------------------

## أرض الخريطة بلا شريط النهر، والماء في قاعه بين ضفتين من الحجر.
func build_ground(area: Rect2, margin: float) -> void:
	var span := river_span()
	var low := area.position.x - margin
	var high := area.end.x + margin
	var depth := area.size.y + margin * 2.0
	for part: Vector2 in [Vector2(low, span.x), Vector2(span.y, high)]:
		if part.y - part.x > 0.5:
			map._solid.add_flat_quad(Transform3D(Basis(), Vector3((part.x + part.y) * 0.5, -0.03, 0)),
				Vector2(part.y - part.x, depth), RoadMap.GROUND)
	var middle := (span.x + span.y) * 0.5
	var width := span.y - span.x
	var water := MeshBuilder.surface(WATER, MeshBuilder.KIND_GLASS)
	map._solid.add_flat_quad(Transform3D(Basis(), Vector3(middle, -_river_depth + 0.45, 0)), Vector2(width, depth), water)
	var stone := MeshBuilder.surface(EMBANKMENT, MeshBuilder.KIND_CONCRETE)
	for edge: float in [span.x, span.y]:
		var inward := 1.0 if edge == span.x else -1.0
		# جدار الضفة من الماء إلى مستوى الأرض، وحافة أفتح في أعلاه.
		map._solid.add_box(Transform3D(Basis(), Vector3(edge + inward * 0.3, -_river_depth * 0.5, 0)),
			Vector3(0.6, _river_depth, depth), stone)
		map._solid.add_box(Transform3D(Basis(), Vector3(edge + inward * 0.35, 0.06, 0)), Vector3(0.8, 0.12, depth),
			MeshBuilder.surface(EMBANKMENT.lightened(0.15), MeshBuilder.KIND_CONCRETE))
	# زوارق صغيرة مربوطة قرب الضفتين.
	for i in 6:
		var z := _rng.randf_range(-area.size.y * 0.45, area.size.y * 0.45)
		var side := span.x + 3.0 if i % 2 == 0 else span.y - 3.0
		_boat(Vector3(side, -_river_depth + 0.5, z), _rng.randf_range(-0.2, 0.2))


func _boat(at: Vector3, turn: float) -> void:
	var basis := Basis(Vector3.UP, turn)
	var hull := Color("e9e4d6") if _rng.randf() < 0.6 else Color("2f6f8f")
	map._solid.add_box(Transform3D(basis, at + Vector3(0, 0.2, 0)), Vector3(1.5, 0.5, 5.0), hull)
	map._solid.add_box(Transform3D(basis, at + Vector3(0, 0.47, 0)), Vector3(1.6, 0.06, 5.1), hull.darkened(0.3))
	map._solid.add_box(Transform3D(basis, at + basis * Vector3(0, 0.55, 2.3)), Vector3(0.9, 0.4, 0.6), hull)


## قطعة جسر: بلاطة تحت الطريق، دعامتان في الماء، ومصابيح على الدرابزين. corridor: نصف عرض الطريق برصيفيه.
func build_bridge(tile: Dictionary, corridor: float) -> void:
	var center: Vector2 = tile.center
	var arms: Dictionary = tile.arms
	var axis: Vector2 = RoadNetwork.DIRS[arms.keys()[0]]
	var across := RoadNetwork.right_of(axis)
	var length := map.network.tile_size
	var concrete := MeshBuilder.surface(EMBANKMENT.lightened(0.05), MeshBuilder.KIND_CONCRETE)
	map._solid.add_box(_pose(center, axis, -0.55), Vector3(corridor * 2.0 + 0.6, 1.1, length), concrete)
	for along: float in [-length * 0.25, length * 0.25]:
		for side: float in [-1.0, 1.0]:
			var foot := center + axis * along + across * side * (corridor - 3.0)
			map._solid.add_cylinder(_pose(foot, axis, -_river_depth * 0.5 - 0.3), 1.2, _river_depth + 0.6, 10, concrete)
	for along: float in [-length * 0.35, 0.0, length * 0.35]:
		for side: float in [-1.0, 1.0]:
			var foot := center + axis * along + across * side * (corridor + 0.15)
			_twin_lamp(foot, axis, 1, -across * side)


## جهة قطعة بلا ذراع: على الجسر درابزين يكمل درابزين الذراعين، وأمام معلم مفتوح أو النهر سياج بجسم صلب
## (القرار 380): الساحة الأمامية مسطحة ووراءها المعلم، فبلا سياج يخرج اللاعب من الشارع إليه.
## وما يطل على بيت يسدّه صف المباني في RoadMap._build_corner_lots.
func close_mouth(tile: Dictionary, arm: String, half: float, sidewalk: float) -> void:
	var outward: Vector2 = RoadNetwork.DIRS[arm]
	var bridge: bool = tile.piece.get("bridge", false)
	var owner := "" if bridge else lot_owner(tile.cell, outward)
	if not bridge and owner == "":
		return
	var at := (tile.center as Vector2) + outward * (half + sidewalk + RoadMap.BOUNDARY_THICKNESS * 0.5)
	var along := RoadNetwork.right_of(outward)
	var length := (half + sidewalk) * 2.0
	build_fence(at, along, length, bridge or owner == "river")
	_collider(_pose(at, along, 0.5), Vector3(RoadMap.BOUNDARY_THICKNESS, 1.0, length))


# ---------------------------------------------------------------------------
# الشارع
# ---------------------------------------------------------------------------

## تفاصيل ذراع من قطعة طريق بحسب مقطع شارعه.
func dress_arm(tile: Dictionary, arm: String, outward: Vector2, right: Vector2) -> void:
	var profile: Dictionary = map.network.profiles[tile.arms[arm].profile]
	var center: Vector2 = tile.center
	var half: float = tile.half
	var road_half := float(profile.half_width)
	var sidewalk := float(profile.sidewalk)
	var reach := map.network.tile_size * 0.5 - half
	var first_in: LaneSegment = tile.arms[arm]["in"][0]
	var frontage := str(profile.get("frontage", "houses"))
	if frontage == "open":
		return
	if profile.get("kerb_paint", false):
		# حافة الرصيف مدهونة بالأسود والأصفر (مادة الجزرة: أشرطة على وجهها).
		for side: float in [-1.0, 1.0]:
			var kerb := center + outward * (half + reach * 0.5) + right * side * (road_half + 0.07)
			map._solid.add_box(_pose(kerb, outward, RoadMap.KERB_HEIGHT * 0.5 + 0.005), Vector3(0.16, RoadMap.KERB_HEIGHT + 0.01, reach),
				RoadMap.MEDIAN)
	var bridge: bool = tile.piece.get("bridge", false)
	if bridge or first_in.is_entry:
		return
	var crossing: bool = tile.piece.get("crossings", []).has(arm)
	var clear_from := RoadNetwork.CROSSING_OFFSET + 3.5 if crossing else 2.0
	if network_major(profile) or frontage == "shops":
		_tree_pits(tile, arm, outward, right, profile, clear_from)
	if frontage == "souq":
		_souq_street(tile, arm, outward, right, profile)
	elif frontage == "houses":
		_house_street(tile, arm, outward, right, profile)
	if "hospital" in [lot_owner(tile.cell, outward + right), lot_owner(tile.cell, outward - right)] and not crossing:
		# شاخصة المستشفى على رصيف القادم قبل مدخل الإسعاف.
		map._plant_sign("hospital", center + outward * half - right * (road_half + 0.55), outward, 10.0, reach, outward)


func network_major(profile: Dictionary) -> bool:
	return bool(profile.get("major", false))


## أحواض شجر على حافة الرصيف: نخيل على الشوارع الرئيسية، وشجر ظل على غيرها. كل حوض عائق للمشاة.
func _tree_pits(tile: Dictionary, arm: String, outward: Vector2, right: Vector2, profile: Dictionary, clear_from: float) -> void:
	var center: Vector2 = tile.center
	var half: float = tile.half
	var reach := map.network.tile_size * 0.5 - half
	var lateral := float(profile.half_width) + 0.85
	var palms := network_major(profile)
	for side: float in [-1.0, 1.0]:
		var along := clear_from + _rng.randf_range(1.0, 3.0)
		while along < reach - 2.0:
			var foot := center + outward * (half + along) + right * side * lateral
			var spot := _flat(foot, RoadMap.KERB_HEIGHT)
			if map._posts.is_free(spot, RoadMap.TREE_CLEAR_OF_SIGN) and map.walk_obstacles.near(foot, 0.9).is_empty():
				map._solid.add_box(_pose(foot, outward, RoadMap.KERB_HEIGHT + 0.03), Vector3(1.1, 0.06, 1.1), RoadMap.MEDIAN.darkened(0.2))
				map._solid.add_flat_quad(_pose(foot, outward, RoadMap.KERB_HEIGHT + 0.065), Vector2(0.9, 0.9),
					MeshBuilder.surface(Color("6b5a43"), MeshBuilder.KIND_GROUND))
				if palms:
					WorldProps.add_palm(map._foliage, map._detail, spot, _rng.randf_range(5.5, 7.5))
				else:
					WorldProps.add_tree(map._foliage, spot, _rng.randf_range(4.4, 5.8), _rng.randf() * TAU)
				map.walk_obstacles.add_box(foot, outward, Vector2(0.58, 0.58), "tree_pit")
				# شاخصة تُزرع بعده (شاخصة المستشفى) تبتعد عن الحوض: كانت تقف داخله.
				map._posts.reserve(spot)
			along += _rng.randf_range(9.0, 13.0)


## السوق: بسطات على جانب المباني من الرصيف، مظلات قماش فوق الرصيف، وحبال أعلام بين الجانبين.
func _souq_street(tile: Dictionary, arm: String, outward: Vector2, right: Vector2, profile: Dictionary) -> void:
	var center: Vector2 = tile.center
	var half: float = tile.half
	var reach := map.network.tile_size * 0.5 - half
	var back := float(profile.half_width) + float(profile.sidewalk)
	for side: float in [-1.0, 1.0]:
		var along := 1.5
		while along < reach - 2.0:
			var width := _rng.randf_range(1.8, 2.6)
			var foot := center + outward * (half + along + width * 0.5) + right * side * (back - 0.75)
			if map.walk_obstacles.near(foot, 1.6).is_empty():
				_stall(foot, outward, -right * side, width)
			along += width + _rng.randf_range(0.6, 2.4)
		# مظلة قماش مائلة من واجهات المحلات فوق الرصيف كله.
		var cloth := MeshBuilder.surface(Color(STALL_CLOTH[_rng.randi() % STALL_CLOTH.size()]), MeshBuilder.KIND_AWNING)
		var shade := center + outward * (half + reach * 0.5) + right * side * (back - 1.4)
		var tilt := _pose(shade, outward, 3.05) * Transform3D(Basis(Vector3.FORWARD, 0.18 * side), Vector3.ZERO)
		map._detail.add_box(tilt, Vector3(2.8, 0.04, reach - 1.0), cloth)
	# حبال أعلام صغيرة ملونة بين جانبي السوق.
	for along: float in [reach * 0.3, reach * 0.75]:
		var a := center + outward * (half + along) + right * back
		var b := center + outward * (half + along) - right * back
		WorldProps.add_wire(map._detail, _flat(a, 5.6), _flat(b, 5.6), 0.6)
		for i in range(1, 12):
			var t := float(i) / 12.0
			var at := a.lerp(b, t)
			var sag := 0.6 * 4.0 * t * (1.0 - t)
			var flag := MeshBuilder.surface(Color(STALL_CLOTH[i % STALL_CLOTH.size()]), MeshBuilder.KIND_AWNING)
			map._detail.add_box(_pose(at, right, 5.45 - sag), Vector3(0.02, 0.3, 0.26), flag)


## بسطة: طاولة عليها بضاعة بألوان، ومظلة صغيرة. foot على الرصيف، street جهة الشارع منها.
func _stall(foot: Vector2, along: Vector2, street: Vector2, width: float) -> void:
	var wood := Color(WOOD[_rng.randi() % 4])
	var table := _pose(foot, street, 0.0)
	map._detail.add_box(table * Transform3D(Basis(), Vector3(0, 0.82, 0)), Vector3(width, 0.06, 1.1), wood)
	for x: float in [-width * 0.5 + 0.08, width * 0.5 - 0.08]:
		for z: float in [-0.48, 0.48]:
			map._detail.add_box(table * Transform3D(Basis(), Vector3(x, 0.45, z)), Vector3(0.06, 0.8, 0.06), wood.darkened(0.3))
	# البضاعة: صفوف من أكوام صغيرة بألوان الخضار والفاكهة والقماش.
	var piles := maxi(int(width / 0.45), 2)
	for i in piles:
		for row in 2:
			var goods := Color(GOODS[_rng.randi() % GOODS.size()])
			var x := -width * 0.5 + (i + 0.5) * width / piles
			map._detail.add_ellipsoid(table * Transform3D(Basis(), Vector3(x, 0.92, -0.25 + row * 0.5)),
				Vector3(width / piles * 0.45, 0.14, 0.2), goods, 5, 2)
	var cloth := MeshBuilder.surface(Color(STALL_CLOTH[_rng.randi() % STALL_CLOTH.size()]), MeshBuilder.KIND_AWNING)
	map._detail.add_box(table * Transform3D(Basis(Vector3.RIGHT, -0.2), Vector3(0, 2.15, 0.1)), Vector3(width + 0.3, 0.04, 1.6), cloth)
	for x: float in [-width * 0.5, width * 0.5]:
		map._detail.add_box(table * Transform3D(Basis(), Vector3(x, 1.5, 0.55)), Vector3(0.04, 1.3, 0.04), RAIL)
	map.walk_obstacles.add_box(foot, street, Vector2(width * 0.5 + 0.05, 0.6), "stall")


## شارع سكني: مولّدة الحي وعمود أسلاكها، وأحياناً حاوية أو سيارة على الرصيف لا.
func _house_street(tile: Dictionary, arm: String, outward: Vector2, right: Vector2, profile: Dictionary) -> void:
	var center: Vector2 = tile.center
	var half: float = tile.half
	var reach := map.network.tile_size * 0.5 - half
	if reach < 14.0 or _rng.randf() > 0.45:
		return
	var side := -1.0 if _rng.randf() < 0.5 else 1.0
	var back := float(profile.half_width) + float(profile.sidewalk) - 0.75
	var along := reach * _rng.randf_range(0.35, 0.7)
	var foot := center + outward * (half + along) + right * side * back
	if not map.walk_obstacles.near(foot, 2.2).is_empty() or not map._posts.is_free(_flat(foot, RoadMap.KERB_HEIGHT), 2.5):
		return
	# مولّدة الحي: صندوق أخضر باهت بشبك تهوية ومدخنة، وأسلاكها تتفرع إلى البيوت.
	var pose := _pose(foot, outward, RoadMap.KERB_HEIGHT)
	map._solid.add_box(pose * Transform3D(Basis(), Vector3(0, 0.85, 0)), Vector3(1.1, 1.7, 2.6), GENERATOR)
	map._solid.add_box(pose * Transform3D(Basis(), Vector3(0, 1.74, 0)), Vector3(1.2, 0.08, 2.7), GENERATOR.darkened(0.25))
	map._detail.add_box(pose * Transform3D(Basis(), Vector3(-0.56, 0.95, 0.4)), Vector3(0.02, 0.9, 1.2), Color("2a2d2a"))
	map._detail.add_cylinder(pose * Transform3D(Basis(), Vector3(0.2, 2.2, -0.9)), 0.07, 1.0, 6, Color("3a3a38"))
	map.walk_obstacles.add_box(foot, outward, Vector2(0.6, 1.35), "generator")
	var top := _flat(foot, 1.75)
	for i in 5:
		var landing := center + outward * (half + _rng.randf_range(2.0, reach)) + right * -side * (back + 0.8) * (1.0 if i % 2 == 0 else -1.0)
		WorldProps.add_wire(map._detail, top + Vector3(0, i * 0.04, 0), _flat(landing, _rng.randf_range(3.6, 5.6)), _rng.randf_range(0.4, 1.0))


## الجزرة الوسطية: سياج حديد على امتدادها، أعمدة إنارة مزدوجة، وحديقة على الجزرة العريضة.
func dress_median(center: Vector2, axis: Vector2, median_half: float, length: float, profile: Dictionary) -> void:
	var top := RoadMap.MEDIAN_HEIGHT
	if profile.get("median_garden", false) and median_half > 1.0:
		map._solid.add_flat_quad(_pose(center, axis, top + 0.006), Vector2(median_half * 2.0 - 0.5, length - 0.4),
			MeshBuilder.surface(LAWN, MeshBuilder.KIND_GROUND))
	var across := RoadNetwork.right_of(axis)
	if profile.get("median_rail", false) and length > 3.0:
		var rail_at := center + across * minf(median_half * 0.45, 0.75)
		map._solid.add_box(_pose(rail_at, axis, top + 1.05), Vector3(0.05, 0.05, length - 0.6), RAIL_LIGHT)
		map._solid.add_box(_pose(rail_at, axis, top + 0.55), Vector3(0.05, 0.05, length - 0.6), RAIL_LIGHT)
		var posts := maxi(int(length / 2.5), 1)
		for i in posts + 1:
			var at := rail_at + axis * ((length - 0.6) * (float(i) / posts - 0.5))
			map._detail.add_box(_pose(at, axis, top + 0.55), Vector3(0.05, 1.1, 0.05), RAIL_LIGHT.darkened(0.2))
	if profile.get("median_lamps", false) and length > 12.0:
		var count := maxi(int(length / 26.0), 1)
		for i in count:
			var at := center + axis * (length * ((i + 0.5) / count - 0.5)) - across * minf(median_half * 0.45, 0.75)
			_twin_lamp(at, axis, 2, across)


## عمود إنارة بذراع أو ذراعين (arms) نحو side و -side، على ارتفاع الجزرة أو الرصيف.
func _twin_lamp(foot: Vector2, along: Vector2, arms: int, side: Vector2) -> void:
	var base := RoadMap.MEDIAN_HEIGHT
	var height := 9.0
	map._solid.add_cylinder(_pose(foot, along, base + height * 0.5), 0.12, height, 8, RoadMap.STREET_LAMP_POLE, 0.07)
	map._solid.add_box(_pose(foot, along, base + 0.35), Vector3(0.36, 0.7, 0.36), RoadMap.STREET_LAMP_POLE.darkened(0.3))
	for i in arms:
		var out := side * (1.0 if i == 0 else -1.0)
		var reach := 2.6
		map._solid.add_box(_pose(foot + out * reach * 0.5, out, base + height - 0.1), Vector3(0.08, 0.08, reach), RoadMap.STREET_LAMP_POLE)
		var head := foot + out * reach
		map._solid.add_box(_pose(head, out, base + height - 0.18), Vector3(0.3, 0.14, 0.8), RoadMap.STREET_LAMP_POLE.darkened(0.15))
		map._solid.add_box(_pose(head, out, base + height - 0.26), Vector3(0.22, 0.04, 0.6), MeshBuilder.surface(RoadMap.STREET_LAMP_LENS, MeshBuilder.KIND_LIGHT))
		map._fx.add_pool(_pose(head + out * 1.5, out, RoadMap.PAINT_HEIGHT + 0.015), Vector2(16.0, 16.0), RoadMap.LAMP_GLOW)


# ---------------------------------------------------------------------------
# المباني
# ---------------------------------------------------------------------------

## تفاصيل مبنى على شارع المدينة: شرفات ومكيّفات على الواجهة، شناشيل في السوق، وخزانات على سطح العمارة.
## مؤخرة السطح وحدها تُشغل: مقدمته المطلة على الشارع متروكة للإعلانات.
func dress_building(at: Vector2, size: Vector3, color: Color, streets: Array[Vector2], shop: bool, frontage: String) -> void:
	if streets.is_empty():
		return
	var street: Vector2 = streets[0]
	var facing_z := absf(street.y) > 0.5
	var wide := size.x if facing_z else size.z
	var out := (size.z if facing_z else size.x) * 0.5
	var along := Vector2(street.y, -street.x)
	var ground := 4.4 if shop else 3.4
	var floors := int(roundf((size.y - ground) / 3.2))
	var spans: Array[Vector2] = []
	if frontage == "souq":
		for i in mini(floors, 2):
			if _rng.randf() < 0.75:
				var shanasheel_wide := minf(wide - 1.0, _rng.randf_range(3.0, 5.5))
				_shanasheel(at + street * out, street, shanasheel_wide, ground + 3.2 * i + 0.3)
				spans.append(Vector2(-shanasheel_wide * 0.5 - 0.2, shanasheel_wide * 0.5 + 0.2))
	elif floors >= 1:
		# شرفات بسياج على طوابق العمارة، في عمود أو عمودين من الواجهة.
		var columns := 1 if wide < 9.0 else 2
		var slab := MeshBuilder.surface(color.darkened(0.15), MeshBuilder.KIND_CONCRETE)
		var rail := MeshBuilder.surface(color.lightened(0.08), MeshBuilder.KIND_CONCRETE) if _rng.randf() < 0.5 else RAIL
		for column in columns:
			if _rng.randf() < 0.3:
				continue
			var offset := (column + 0.5) * wide / columns - wide * 0.5
			if floors > 0:
				spans.append(Vector2(offset - 1.45, offset + 1.45))
			for level in floors:
				var y := ground + 3.2 * level
				var middle := at + street * (out + 0.55) + along * offset
				map._detail.add_box(_pose(middle, street, y - 0.06), Vector3(2.8, 0.14, 1.1), slab)
				map._detail.add_box(_pose(middle + street * 0.5, street, y + 0.45), Vector3(2.8, 0.9, 0.06), rail)
				for end: float in [-1.0, 1.0]:
					map._detail.add_box(_pose(middle + along * end * 1.37, street, y + 0.45), Vector3(0.06, 0.9, 1.1), rail)
	# مكيّفات (وحدات خارجية) معلّقة على الجدار الجانبي الأعمى أو الواجهة.
	for i in mini(floors + 1, 4):
		if _rng.randf() < 0.45:
			var y := ground + 3.2 * i - 1.6 if i > 0 else ground - 0.8
			var spot := at + street * (out + 0.22) + along * (wide * 0.5 - 0.7) * (1.0 if i % 2 == 0 else -1.0)
			var unit := (wide * 0.5 - 0.7) * (1.0 if i % 2 == 0 else -1.0)
			spans.append(Vector2(unit - 0.45, unit + 0.45))
			map._detail.add_box(_pose(spot, street, y), Vector3(0.85, 0.6, 0.32), Color("dedcd4"))
			map._detail.add_cylinder(Transform3D(Basis(Vector3.RIGHT, PI * 0.5).rotated(Vector3.UP, atan2(street.x, street.y)),
				_flat(spot + street * 0.17, y)), 0.22, 0.02, 10, Color("3b3d40"))
	if not spans.is_empty():
		var key := dressed_key(at)
		if not dressed.has(key):
			dressed[key] = []
		(dressed[key] as Array).append({"normal": street, "spans": spans, "face": at + street * out, "wide": wide})
	if size.y > 7.0:
		# خزانات الماء وطبق الاستقبال في مؤخرة السطح.
		var roof := size.y + 0.14
		for k in _rng.randi_range(1, 3):
			var spot := at - street * (out - 1.2) + along * (k - 1) * 1.4
			WorldProps.add_water_tank(map._detail, _flat(spot, roof + 0.25))
			map._detail.add_box(_pose(spot, street, roof + 0.13), Vector3(1.3, 0.25, 1.3), RoadMap.POLE)
		if _rng.randf() < 0.8:
			WorldProps.add_dish(map._detail, _flat(at - street * (out - 2.6) - along * (wide * 0.3), roof), _rng.randf() * TAU)


## مفتاح مبنى في dressed: موضعه على الأرض مقرَّباً إلى 10 سم.
static func dressed_key(at: Vector2) -> Vector2i:
	return Vector2i(roundi(at.x * 10.0), roundi(at.y * 10.0))


## ما على واجهة مبنى (موضعه at واتجاهها normal) من مقاطع مشغولة، فارغ إن لم يُعلَّق عليها شيء.
func dressed_spans(at: Vector2, normal: Vector2) -> Array:
	for entry: Dictionary in dressed.get(dressed_key(at), []):
		if (entry.normal as Vector2).dot(normal) > 0.9:
			return entry.spans
	return []


## شناشيل: شرفة خشبية مغلقة بارزة، مشبّكة في أعلاها (مادة الخشب المشبّك في world.gdshader).
func _shanasheel(face: Vector2, street: Vector2, wide: float, level: float) -> void:
	if wide < 2.2:
		return
	var depth := 0.85
	var wood := Color(WOOD[_rng.randi() % WOOD.size()])
	var middle := face + street * depth * 0.5
	var facing_z := absf(street.y) > 0.5
	var size := Vector3(wide, 2.7, depth) if facing_z else Vector3(depth, 2.7, wide)
	map._detail.add_building(Transform3D(Basis(), _flat(middle, level + 1.35)), size, wood, MeshBuilder.KIND_LATTICE)
	var trim := wood.darkened(0.3)
	var lip := Vector3(0, 0, 0.1) if facing_z else Vector3(0.1, 0, 0)
	map._detail.add_box(Transform3D(Basis(), _flat(middle, level - 0.08)), size * Vector3(1.04, 0.0, 1.0) + Vector3(0, 0.16, 0) + lip, trim)
	map._detail.add_box(Transform3D(Basis(), _flat(middle, level + 2.78)), size * Vector3(1.06, 0.0, 1.0) + Vector3(0, 0.16, 0) + lip * 2.5, trim)


# ---------------------------------------------------------------------------
# القطع التي بلا طريق
# ---------------------------------------------------------------------------

## يبني قطعة بلا طريق إن كانت من المدينة. يعيد false لما يبنيه RoadMap بطريقته (بيوت، عمارات، أرض مفتوحة).
func build_block(cell: Vector2i, kind: String) -> bool:
	var center := map.network.cell_center(cell)
	if kind == "river":
		return true
	if kind == "riverside":
		_riverside(cell, center)
		return true
	if not kind.begins_with("place:"):
		return false
	var id := kind.trim_prefix("place:")
	if _built.has(id):
		return true
	_built[id] = true
	var place := map.place(id)
	match str(place.get("kind", "")):
		"school":
			_school(_frame(place))
		"university":
			_university(_frame(place))
		"hospital":
			_hospital(_frame(place))
		"mosque":
			_mosque(_frame(place))
		"park":
			_park(_frame(place))
		"souq":
			_souq_blocks(place)
	return true


## الكورنيش: ممشى مرصوف على حافة النهر بدرابزين ونخيل ومصابيح ومقاعد، ووراءه عمارات تطل على الماء.
func _riverside(cell: Vector2i, center: Vector2) -> void:
	var span := river_span()
	var toward := Vector2(signf((span.x + span.y) * 0.5 - center.x), 0)
	var tile := map.network.tile_size
	var walk := 16.0
	var edge := center + toward * (tile * 0.5)
	var promenade := edge - toward * walk * 0.5
	map._solid.add_flat_quad(_pose(promenade, Vector2(0, 1), 0.02), Vector2(walk, tile), MeshBuilder.surface(PAVING, MeshBuilder.KIND_SIDEWALK))
	build_fence(edge - toward * 0.4, Vector2(0, 1), tile, true)
	_collider(_pose(edge - toward * 0.4, Vector2(0, 1), 0.5), Vector3(0.3, 1.0, tile))
	var z := -tile * 0.5 + 4.0
	while z < tile * 0.5 - 2.0:
		var palm := promenade + Vector2(0, z) + toward * 3.0
		WorldProps.add_palm(map._foliage, map._detail, _flat(palm, 0.02), _rng.randf_range(6.0, 8.5))
		if int(z) % 3 == 0:
			_bench(promenade + Vector2(0, z + 3.0) + toward * 5.5, -toward)
		z += _rng.randf_range(8.0, 11.0)
	_twin_lamp(edge - toward * 1.2 + Vector2(0, tile * 0.25), Vector2(0, 1), 1, toward)
	_twin_lamp(edge - toward * 1.2 - Vector2(0, tile * 0.25), Vector2(0, 1), 1, toward)
	# عمارات تطل على النهر في النصف البعيد من القطعة، وأحياناً مقهى على الكورنيش.
	var land := center - toward * (walk * 0.5)
	var depth := tile - walk - 2.0
	var at := -tile * 0.5 + 1.0
	var first := {}
	var last := {}
	while at < tile * 0.5 - 6.0:
		var width := minf(_rng.randf_range(9.0, 15.0), tile * 0.5 - at - 1.0)
		var floors := _rng.randi_range(4, 8)
		var size := Vector3(depth, 3.4 + 3.2 * (floors - 1), width)
		var spot := land + Vector2(0, at + width * 0.5)
		var color := wall_color(_rng.randf() < 0.4, "shops")
		_building(spot, Vector2(0, 1), size, color, MeshBuilder.KIND_FACADE)
		map._build_roof(spot, size, color, false)
		var streets: Array[Vector2] = [toward]
		dress_building(spot, size, color, streets, false, "shops")
		if first.is_empty():
			first = {"from": at, "size": size, "color": color}
		last = {"to": at + width, "size": size, "color": color}
		at += width + 0.3
	# الصف يملأ القطعة من طرفها إلى طرفها (القرار 380): فجوة بعرض سيارة في آخره كانت طريقاً إلى الكورنيش.
	# امتداد بلا زخرفة للعمارتين الطرفيتين، بلا عشوائية حتى لا يتغير ما يُبنى بعده.
	if not first.is_empty():
		_riverside_filler(land, -tile * 0.5 + 0.2, float(first.from), first.size, first.color)
		_riverside_filler(land, float(last.to), tile * 0.5 - 0.2, last.size, last.color)
	if _rng.randf() < 0.6:
		var cafe := promenade + toward * 2.5 + Vector2(0, _rng.randf_range(-12.0, 12.0))
		_building(cafe, toward, Vector3(5.0, 3.2, 3.4), Color("e9e2cf"), MeshBuilder.KIND_SHOP)
		map._solid.add_box(_pose(cafe + toward * 2.4, toward, 3.0) * Transform3D(Basis(Vector3.RIGHT, 0.2), Vector3.ZERO),
			Vector3(5.4, 0.06, 1.6), MeshBuilder.surface(Color("1f5fa8"), MeshBuilder.KIND_AWNING))


func _riverside_filler(land: Vector2, from: float, to: float, like: Vector3, color: Color) -> void:
	if to - from < 0.05:
		return
	var spot := land + Vector2(0, (from + to) * 0.5)
	var size := Vector3(like.x, like.y, to - from)
	_building(spot, Vector2(0, 1), size, color, MeshBuilder.KIND_WALL)
	map._solid.add_box(_pose(spot, Vector2(0, 1), size.y + 0.07), Vector3(size.x + 0.32, 0.14, size.z), MeshBuilder.surface(color.darkened(0.1), MeshBuilder.KIND_CONCRETE))


func _bench(at: Vector2, facing: Vector2) -> void:
	var wood := Color("8a5a32")
	map._detail.add_box(_pose(at, facing, 0.45), Vector3(1.8, 0.06, 0.45), wood)
	map._detail.add_box(_pose(at - facing * 0.22, facing, 0.75), Vector3(1.8, 0.4, 0.05), wood)
	for x: float in [-0.75, 0.75]:
		map._detail.add_box(_pose(at + RoadNetwork.right_of(facing) * x, facing, 0.22), Vector3(0.06, 0.44, 0.4), RAIL)


## الساحة الأمامية لركن يطل على معلم مفتوح: حديقة أو ساحة مرصوفة بحسب المعلم. streets: جهات الشوارع منها.
func build_forecourt(at: Vector2, size: Vector2, owner: String, streets: Array[Vector2]) -> void:
	var color := LAWN
	var kind := MeshBuilder.KIND_GROUND
	match owner:
		"school", "hospital":
			color = PAVING
			kind = MeshBuilder.KIND_SIDEWALK
		"mosque":
			color = MARBLE
			kind = MeshBuilder.KIND_TILE
		"river", "riverside":
			color = PAVING
			kind = MeshBuilder.KIND_SIDEWALK
	map._solid.add_flat_quad(_pose(at, Vector2(0, 1), 0.02), size, MeshBuilder.surface(color, kind))
	if kind == MeshBuilder.KIND_GROUND and size.x > 4.0 and size.y > 4.0:
		# أحواض زهور على العشب.
		map._solid.add_flat_quad(_pose(at, Vector2(0, 1), 0.03), size * 0.5, MeshBuilder.surface(LAWN_DARK, MeshBuilder.KIND_GROUND))
	if size.x > 5.0 and size.y > 5.0:
		if owner == "park" or owner == "university" or owner == "mosque" or owner == "river" or owner == "riverside":
			WorldProps.add_palm(map._foliage, map._detail, _flat(at, 0.02), _rng.randf_range(5.5, 8.0))
		else:
			WorldProps.add_tree(map._foliage, _flat(at, 0.02), _rng.randf_range(4.5, 6.0), _rng.randf() * TAU)


# ---------------------------------------------------------------------------
# المعالم
# ---------------------------------------------------------------------------

## سور معلم على حدود قطعه (عدا جهة الشارع التي يحدّها سياج الأركان): جدار مصبوغ بغطاء أفتح.
func _place_wall(frame: Dictionary, color: Color, height: float) -> void:
	var half: Vector2 = frame.half
	var wall := MeshBuilder.surface(color, MeshBuilder.KIND_CONCRETE)
	for side: float in [-1.0, 1.0]:
		_box_in(frame, side * (half.x - 0.2), 0.0, height, 0.0, Vector3(0.3, height, half.y * 2.0), wall)
	_box_in(frame, 0.0, -half.y + 0.2, height, 0.0, Vector3(half.x * 2.0, height, 0.3), wall)


## المدرسة: بناية من ثلاثة طوابق على شكل L حول ساحة اللعب، سور بلوحة اسمها، مرمى وسلة وأشجار.
func _school(frame: Dictionary) -> void:
	var half: Vector2 = frame.half
	map._solid.add_flat_quad(_pose(frame.centre, frame.front, 0.015), half * 2.0 if absf((frame.front as Vector2).y) > 0.5 else Vector2(half.y, half.x) * 2.0,
		MeshBuilder.surface(Color("bdb6a6"), MeshBuilder.KIND_CONCRETE))
	_place_wall(frame, SCHOOL_WALL.darkened(0.08), 2.4)
	var storey := 3.3
	var height := storey * 3.0 + 0.5
	# الجناح الطويل في مؤخرة الساحة، والجناح الآخر على جانبها.
	_box_in(frame, 0.0, -half.y + 10.0, height, 0.0, Vector3(half.x * 2.0 - 8.0, height, 12.0), SCHOOL_WALL, MeshBuilder.KIND_FACADE)
	_box_in(frame, half.x - 10.0, -6.0, height, 0.0, Vector3(12.0, height, half.y * 2.0 - 36.0), SCHOOL_WALL, MeshBuilder.KIND_FACADE)
	# شريط ملون تحت السطح وممر مسقوف على الطابق الأرضي.
	var trim := MeshBuilder.surface(Color("2f6fa6"), MeshBuilder.KIND_CONCRETE)
	_box_in(frame, 0.0, -half.y + 10.0, 0.6, height - 0.6, Vector3(half.x * 2.0 - 7.6, 0.6, 12.4), trim, -1.0, false)
	_box_in(frame, half.x - 10.0, -6.0, 0.6, height - 0.6, Vector3(12.4, 0.6, half.y * 2.0 - 35.6), trim, -1.0, false)
	_box_in(frame, -4.0, -half.y + 17.3, 0.2, 3.1, Vector3(half.x * 2.0 - 16.0, 0.2, 2.6), trim, -1.0, false)
	# مرميا كرة قدم وسلة.
	for end: float in [-1.0, 1.0]:
		var goal := _at(frame, -8.0 + end * 18.0, 8.0)
		var turn := frame.side as Vector2
		for post: float in [-1.5, 1.5]:
			map._detail.add_box(_pose(goal + (frame.front as Vector2) * post, turn, 1.0), Vector3(0.1, 2.0, 0.1), Color.WHITE)
		map._detail.add_box(_pose(goal, turn, 2.0), Vector3(0.1, 0.1, 3.1), Color.WHITE)
	for i in 4:
		WorldProps.add_tree(map._foliage, _flat(_at(frame, -half.x + 6.0 + i * 12.0, half.y - 8.0)), _rng.randf_range(5.0, 6.5), _rng.randf() * TAU)
	# بوابة ولوحة اسم المدرسة على جهة الشارع.
	var gate := _at(frame, 0.0, half.y - 0.6)
	for side: float in [-1.0, 1.0]:
		_box_in(frame, side * 3.0, half.y - 0.6, 3.2, 0.0, Vector3(0.8, 3.2, 0.8), MeshBuilder.surface(SCHOOL_WALL.darkened(0.15), MeshBuilder.KIND_CONCRETE))
	_board(gate + (frame.front as Vector2) * 0.5, frame.front, 3.9, "BOARD_SCHOOL", 7.2, BOARD_BLUE, 64)


## الجامعة: بوابة كبيرة على شارع الطلاب، ممر نخيل إلى ساحة تحيط بها كليات من خمسة طوابق بكاسرات شمس، وبرج ساعة.
func _university(frame: Dictionary) -> void:
	var half: Vector2 = frame.half
	var size := half * 2.0 if absf((frame.front as Vector2).y) > 0.5 else Vector2(half.y, half.x) * 2.0
	map._solid.add_flat_quad(_pose(frame.centre, Vector2(0, 1), 0.015), size, MeshBuilder.surface(LAWN, MeshBuilder.KIND_GROUND))
	_place_wall(frame, UNIVERSITY_WALL.darkened(0.1), 2.6)
	# الممر من البوابة إلى الساحة.
	_box_in(frame, 0.0, half.y * 0.5, 0.04, 0.0, Vector3(9.0, 0.04, half.y), MeshBuilder.surface(PAVING, MeshBuilder.KIND_SIDEWALK), -1.0, false)
	_box_in(frame, 0.0, -2.0, 0.04, 0.0, Vector3(half.x * 1.6, 0.04, 40.0), MeshBuilder.surface(PAVING, MeshBuilder.KIND_SIDEWALK), -1.0, false)
	var ahead := half.y - 6.0
	while ahead > 22.0:
		for side: float in [-1.0, 1.0]:
			WorldProps.add_palm(map._foliage, map._detail, _flat(_at(frame, side * 6.0, ahead)), _rng.randf_range(7.0, 9.0))
		ahead -= 9.0
	# الكليات حول الساحة: كاسرات شمس عمودية على واجهاتها (عمارة بغداد الحديثة).
	var faculties := [[-half.x + 14.0, -half.y * 0.55, 20.0, 60.0], [half.x - 14.0, -half.y * 0.55, 20.0, 60.0],
		[0.0, -half.y + 14.0, half.x * 2.0 - 60.0, 18.0], [-half.x + 13.0, half.y * 0.45, 18.0, 46.0]]
	for spec: Array in faculties:
		var floors := _rng.randi_range(4, 5)
		var height := 3.6 + 3.4 * (floors - 1)
		var box := Vector3(float(spec[2]), height, float(spec[3]))
		var color := UNIVERSITY_WALL.lerp(Color("bfb5a2"), _rng.randf())
		_box_in(frame, float(spec[0]), float(spec[1]), height, 0.0, box, color, MeshBuilder.KIND_FACADE)
		map._build_roof(_at(frame, float(spec[0]), float(spec[1])), _sized(frame, box), color, true)
		var fins := MeshBuilder.surface(color.lightened(0.1), MeshBuilder.KIND_CONCRETE)
		var count := int(float(spec[2]) / 1.8)
		for i in count:
			var across := float(spec[0]) - float(spec[2]) * 0.5 + (i + 0.5) * float(spec[2]) / count
			for face: float in [-1.0, 1.0]:
				_box_in(frame, across, float(spec[1]) + face * (float(spec[3]) * 0.5 + 0.35), height - 3.6, 3.6,
					Vector3(0.18, height - 3.8, 0.7), fins, -1.0, false)
	# برج الساعة في الساحة.
	var tower := _at(frame, half.x * 0.35, -2.0)
	_building(tower, frame.front, Vector3(4.0, 26.0, 4.0), Color("cbb48d"), MeshBuilder.KIND_BRICK)
	map._solid.add_box(_pose(tower, frame.front, 26.4), Vector3(4.6, 0.8, 4.6), MeshBuilder.surface(Color("b49c74"), MeshBuilder.KIND_CONCRETE))
	map._solid.add_revolution(_pose(tower, frame.front, 26.8), PackedVector2Array([Vector2(2.2, 0.0), Vector2(1.6, 1.4), Vector2(0.4, 3.0), Vector2(0.05, 3.4)]),
		10, MeshBuilder.surface(TURQUOISE, MeshBuilder.KIND_GLASS))
	for face: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		var dial := tower + face * 2.02
		map._detail.add_cylinder(Transform3D(Basis(Vector3.UP, atan2(face.x, face.y)) * Basis(Vector3.RIGHT, PI * 0.5), _flat(dial, 23.0)),
			1.3, 0.06, 16, MeshBuilder.surface(Color("f4efe2"), MeshBuilder.KIND_LIGHT))
	# البوابة: برجان وعتبة عالية عليها اسم الجامعة، تواجه شارع الطلاب.
	for side: float in [-1.0, 1.0]:
		_box_in(frame, side * 7.0, half.y - 1.5, 9.0, 0.0, Vector3(3.0, 9.0, 3.0), Color("cfbf9c"), MeshBuilder.KIND_BRICK)
		_box_in(frame, side * 7.0, half.y - 1.5, 0.5, 9.0, Vector3(3.4, 0.5, 3.4), MeshBuilder.surface(TURQUOISE, MeshBuilder.KIND_GLASS), -1.0, false)
	_box_in(frame, 0.0, half.y - 1.5, 2.0, 7.0, Vector3(11.0, 2.0, 2.4), MeshBuilder.surface(Color("cfbf9c"), MeshBuilder.KIND_CONCRETE), -1.0, false)
	_board(_at(frame, 0.0, half.y - 0.2), frame.front, 8.0, "BOARD_UNIVERSITY", 10.6, BOARD_GREEN, 72)
	# مواقف السيارات قرب البوابة.
	for i in 6:
		var spot := _at(frame, half.x - 6.0, half.y - 10.0 - i * 2.8)
		_parked(spot, frame.side)


## مقاس صندوق في الإطار إلى مقاس على محاور العالم (للسطح).
func _sized(frame: Dictionary, box: Vector3) -> Vector3:
	return box if absf((frame.front as Vector2).y) > 0.5 else Vector3(box.z, box.y, box.x)


func _parked(spot: Vector2, facing: Vector2) -> void:
	var models := RoadMap.PARKED_MODELS
	var model: String = models[_rng.randi() % models.size()]
	var color := Color(RoadMap.PARKED_COLORS[_rng.randi() % RoadMap.PARKED_COLORS.size()])
	var node := WorldProps.parked_model(model, color, _pose(spot, facing))
	if node != null:
		map.add_child(node)
	else:
		WorldProps.add_car(map._detail, _pose(spot, facing), Vector3(1.75, 1.45, 4.3), color, "sedan", false)
	map._fx.add_shadow(_pose(spot, facing, RoadMap.PAINT_HEIGHT + 0.01), Vector2(2.4, 5.0))


## المستشفى: بناية بيضاء من ستة طوابق، مدخل إسعاف بمظلة على جهة الشارع الشرياني وسيارة إسعاف عنده، وموقف سيارات.
func _hospital(frame: Dictionary) -> void:
	var half: Vector2 = frame.half
	var size := half * 2.0 if absf((frame.front as Vector2).y) > 0.5 else Vector2(half.y, half.x) * 2.0
	map._solid.add_flat_quad(_pose(frame.centre, Vector2(0, 1), 0.015), size, MeshBuilder.surface(Color("b9b4aa"), MeshBuilder.KIND_CONCRETE))
	_place_wall(frame, HOSPITAL_WALL.darkened(0.12), 2.2)
	var height := 4.2 + 3.4 * 5.0
	var main := Vector3(half.x * 2.0 - 16.0, height, 18.0)
	_box_in(frame, 0.0, -6.0, height, 0.0, main, HOSPITAL_WALL, MeshBuilder.KIND_FACADE)
	map._build_roof(_at(frame, 0.0, -6.0), _sized(frame, main), HOSPITAL_WALL, true)
	var wing := Vector3(20.0, 4.2 + 3.4 * 2.0, half.y * 2.0 - 40.0)
	_box_in(frame, -half.x + 14.0, -half.y * 0.25, wing.y, 0.0, wing, HOSPITAL_WALL.darkened(0.05), MeshBuilder.KIND_FACADE)
	# شريط أحمر تحت السطح وشريط أزرق على الطابق الأرضي.
	_box_in(frame, 0.0, -6.0, 0.7, height - 0.7, main + Vector3(0.4, -height + 0.7, 0.4), MeshBuilder.surface(BOARD_RED, MeshBuilder.KIND_CONCRETE), -1.0, false)
	# مدخل الإسعاف: مظلة خرسانية على أعمدة أمام الواجهة، ولوحة «الطوارئ» فوقها.
	var porch := 5.0
	var canopy_ahead := -6.0 + 9.0 + porch * 0.5
	_box_in(frame, half.x * 0.3, canopy_ahead, 0.4, 4.4, Vector3(12.0, 0.4, porch + 0.6), MeshBuilder.surface(Color("eeece6"), MeshBuilder.KIND_CONCRETE), -1.0, false)
	for x: float in [-5.5, 5.5]:
		_box_in(frame, half.x * 0.3 + x, canopy_ahead + porch * 0.5, 4.4, 0.0, Vector3(0.4, 4.4, 0.4), Color("d8d5cc"))
	_board(_at(frame, half.x * 0.3, canopy_ahead + porch * 0.5 + 0.4), frame.front, 5.3, "BOARD_EMERGENCY", 6.0, BOARD_RED, 72)
	_board(_at(frame, -half.x * 0.25, -6.0 + 9.15), frame.front, height - 2.2, "BOARD_HOSPITAL", 12.0, BOARD_BLUE, 72)
	# سيارة إسعاف واقفة تحت المظلة: بيضاء بشريط أحمر وضوء على سقفها.
	var van := _at(frame, half.x * 0.3 - 2.0, canopy_ahead)
	var facing := frame.front as Vector2
	var node := WorldProps.parked_model("minivan", Color("f2f2ee"), _pose(van, facing))
	if node != null:
		map.add_child(node)
	else:
		WorldProps.add_car(map._detail, _pose(van, facing), Vector3(1.9, 1.9, 4.8), Color("f2f2ee"), "minibus", false)
	var stripe := MeshBuilder.surface(BOARD_RED, MeshBuilder.KIND_LIGHT)
	map._detail.add_box(_pose(van, facing, 1.95), Vector3(1.2, 0.14, 0.3), stripe)
	map._fx.add_shadow(_pose(van, facing, RoadMap.PAINT_HEIGHT + 0.01), Vector2(2.6, 5.4))
	# موقف السيارات على الجانب الآخر من الساحة.
	for i in 7:
		_parked(_at(frame, -half.x * 0.6 + i * 2.8, half.y - 10.0), frame.front)
	for i in 3:
		WorldProps.add_palm(map._foliage, map._detail, _flat(_at(frame, -half.x + 6.0 + i * 14.0, half.y - 4.0)), _rng.randf_range(6.0, 8.0))


## الجامع: صحن مرخّم بسور، حرم بالطابوق الأصفر وإيوان بالقاشاني، قبة فيروزية لامعة، ومنارتان.
func _mosque(frame: Dictionary) -> void:
	var half: Vector2 = frame.half
	var size := half * 2.0 if absf((frame.front as Vector2).y) > 0.5 else Vector2(half.y, half.x) * 2.0
	map._solid.add_flat_quad(_pose(frame.centre, Vector2(0, 1), 0.02), size, MeshBuilder.surface(MARBLE, MeshBuilder.KIND_TILE))
	_place_wall(frame, Color("cdb084"), 3.2)
	var brick := Color("d2b884")
	var hall := Vector3(40.0, 11.0, 26.0)
	_box_in(frame, 0.0, -half.y + 22.0, hall.y, 0.0, hall, brick, MeshBuilder.KIND_BRICK)
	map._solid.add_box(_pose(_at(frame, 0.0, -half.y + 22.0), frame.front, hall.y + 0.25), _sized(frame, Vector3(hall.x + 0.4, 0.5, hall.z + 0.4)),
		MeshBuilder.surface(TURQUOISE, MeshBuilder.KIND_GLASS))
	# الإيوان: بوابة عالية بالقاشاني ومقرنص مذهّب (مادة الحرم القديمة في world.gdshader).
	_box_in(frame, 0.0, -half.y + 22.0 + hall.z * 0.5 + 1.0, 14.0, 0.0, Vector3(14.0, 14.0, 2.4), Color("c9a66b"), MeshBuilder.KIND_TILE)
	# أروقة الصحن بالقاشاني على الجانبين.
	for side: float in [-1.0, 1.0]:
		_box_in(frame, side * (half.x - 6.0), 4.0, 6.0, 0.0, Vector3(8.0, 6.0, half.y * 1.2), Color("c9a66b"), MeshBuilder.KIND_TILE)
	var dome_at := _at(frame, 0.0, -half.y + 22.0)
	_dome(dome_at, 9.0, hall.y, hall.y + 17.0)
	for side: float in [-1.0, 1.0]:
		_minaret(_at(frame, side * (hall.x * 0.5 + 2.5), -half.y + 22.0 + hall.z * 0.5 - 1.5), 1.6, 34.0)
	# حوض الوضوء ونخيل في الصحن.
	var basin := _at(frame, 0.0, 6.0)
	map._solid.add_cylinder(_pose(basin, frame.front, 0.35), 3.2, 0.7, 16, MeshBuilder.surface(MARBLE.darkened(0.1), MeshBuilder.KIND_CONCRETE))
	map._solid.add_cylinder(_pose(basin, frame.front, 0.68), 2.9, 0.04, 16, MeshBuilder.surface(Color("3c7f88"), MeshBuilder.KIND_GLASS))
	for i in 4:
		for side: float in [-1.0, 1.0]:
			WorldProps.add_palm(map._foliage, map._detail, _flat(_at(frame, side * 12.0, half.y - 6.0 - i * 7.0), 0.02), _rng.randf_range(6.0, 8.0))
	# البوابة على جهة الشارع بالقاشاني.
	_box_in(frame, 0.0, half.y - 1.2, 7.5, 0.0, Vector3(9.0, 7.5, 2.0), Color("c9a66b"), MeshBuilder.KIND_TILE)
	_board(_at(frame, 0.0, half.y - 0.1), frame.front, 8.6, "BOARD_MOSQUE", 8.6, BOARD_GREEN, 64)
	map._fx.add_pool(_pose(dome_at, Vector2(0, 1), 0.06), Vector2(40, 40), RoadMap.LAMP_GLOW)


func _dome(at: Vector2, radius: float, base: float, top: float) -> void:
	var tile := MeshBuilder.surface(TURQUOISE, MeshBuilder.KIND_GLASS)
	var drum := MeshBuilder.surface(Color("d2b884"), MeshBuilder.KIND_CONCRETE)
	map._solid.add_cylinder(Transform3D(Basis(), _flat(at, base + 1.6)), radius + 0.3, 3.2, 24, drum)
	map._solid.add_cylinder(Transform3D(Basis(), _flat(at, base + 3.35)), radius + 0.5, 0.3, 24, tile)
	var rise := top - base - 3.5
	var shape := [[1.0, 0.0], [1.05, 0.15], [1.04, 0.3], [0.96, 0.45], [0.8, 0.62], [0.58, 0.77], [0.33, 0.89], [0.12, 0.97], [0.02, 1.0]]
	var profile := PackedVector2Array()
	for point: Array in shape:
		profile.append(Vector2(radius * float(point[0]), rise * float(point[1])))
	map._solid.add_revolution(Transform3D(Basis(), _flat(at, base + 3.5)), profile, 24, tile)
	var gold := MeshBuilder.surface(GOLD, MeshBuilder.KIND_GOLD)
	map._solid.add_cylinder(Transform3D(Basis(), _flat(at, top + 1.2)), 0.1, 2.4, 6, gold)
	map._solid.add_ellipsoid(Transform3D(Basis(), _flat(at, top + 0.6)), Vector3(0.4, 0.4, 0.4), gold, 8, 4)


func _minaret(at: Vector2, radius: float, height: float) -> void:
	var brick := MeshBuilder.surface(Color("d2b884"), MeshBuilder.KIND_CONCRETE)
	var tile := MeshBuilder.surface(TURQUOISE, MeshBuilder.KIND_GLASS)
	var balcony := height * 0.74
	map._solid.add_cylinder(Transform3D(Basis(), _flat(at, balcony * 0.5)), radius, balcony, 14, brick, radius * 0.88)
	for ring: float in [0.3, 0.55]:
		map._solid.add_cylinder(Transform3D(Basis(), _flat(at, height * ring)), radius * (1.0 - ring * 0.12) + 0.04, 0.6, 14, tile)
	map._solid.add_cylinder(Transform3D(Basis(), _flat(at, balcony - 0.4)), radius * 0.88, 0.8, 14, tile, radius * 1.35)
	map._solid.add_cylinder(Transform3D(Basis(), _flat(at, balcony + 0.4)), radius * 1.38, 0.8, 14, brick)
	map._solid.add_cylinder(Transform3D(Basis(), _flat(at, (balcony + height) * 0.5 + 0.4)), radius * 0.62, height - balcony - 0.8, 12, tile)
	map._solid.add_revolution(Transform3D(Basis(), _flat(at, height)), PackedVector2Array([
		Vector2(radius * 0.75, 0.0), Vector2(radius * 0.7, 0.6), Vector2(radius * 0.4, 1.8), Vector2(0.05, 2.8)]),
		12, MeshBuilder.surface(GOLD, MeshBuilder.KIND_GOLD))
	_collider(Transform3D(Basis(), _flat(at, height * 0.5)), Vector3(radius * 2.0, height, radius * 2.0))


## الحديقة: عشب وممرات مرصوفة، نافورة في الوسط، نخيل وشجر، مقاعد وألعاب أطفال.
func _park(frame: Dictionary) -> void:
	var half: Vector2 = frame.half
	var size := half * 2.0 if absf((frame.front as Vector2).y) > 0.5 else Vector2(half.y, half.x) * 2.0
	map._solid.add_flat_quad(_pose(frame.centre, Vector2(0, 1), 0.015), size, MeshBuilder.surface(LAWN, MeshBuilder.KIND_GROUND))
	var path := MeshBuilder.surface(PAVING, MeshBuilder.KIND_SIDEWALK)
	_box_in(frame, 0.0, 0.0, 0.05, 0.0, Vector3(4.0, 0.05, half.y * 2.0), path, -1.0, false)
	_box_in(frame, 0.0, 0.0, 0.05, 0.0, Vector3(half.x * 2.0, 0.05, 4.0), path, -1.0, false)
	# نافورة: حوض دائري وماء وعمود في وسطه.
	var centre: Vector2 = frame.centre
	map._solid.add_cylinder(_pose(centre, Vector2(0, 1), 0.3), 6.0, 0.6, 24, MeshBuilder.surface(MARBLE.darkened(0.08), MeshBuilder.KIND_CONCRETE))
	map._solid.add_cylinder(_pose(centre, Vector2(0, 1), 0.58), 5.6, 0.04, 24, MeshBuilder.surface(Color("3c7f88"), MeshBuilder.KIND_GLASS))
	map._solid.add_cylinder(_pose(centre, Vector2(0, 1), 1.2), 0.6, 1.4, 12, MeshBuilder.surface(MARBLE, MeshBuilder.KIND_CONCRETE), 0.3)
	_collider(_pose(centre, Vector2(0, 1), 0.5), Vector3(12.0, 1.0, 12.0))
	# نخيل على الممرين، وشجر ظل في الأرباع، ومقاعد.
	for along in range(-int(half.y) + 6, int(half.y) - 4, 10):
		if absf(float(along)) < 9.0:
			continue
		for side: float in [-1.0, 1.0]:
			WorldProps.add_palm(map._foliage, map._detail, _flat(_at(frame, side * 3.6, float(along))), _rng.randf_range(6.5, 8.5))
			WorldProps.add_palm(map._foliage, map._detail, _flat(_at(frame, float(along) * half.x / half.y, side * 3.6)), _rng.randf_range(6.5, 8.5))
			_bench(_at(frame, side * 3.1, float(along) + 4.0), frame.side as Vector2 * -side)
	for qx: float in [-1.0, 1.0]:
		for qz: float in [-1.0, 1.0]:
			for i in 3:
				var spot := _at(frame, qx * _rng.randf_range(12.0, half.x - 6.0), qz * _rng.randf_range(12.0, half.y - 6.0))
				WorldProps.add_tree(map._foliage, _flat(spot), _rng.randf_range(5.0, 7.0), _rng.randf() * TAU)
	# ألعاب أطفال: أرجوحة وزلاقة في ربع.
	var play := _at(frame, half.x * 0.5, half.y * 0.5)
	map._solid.add_flat_quad(_pose(play, frame.front, 0.03), Vector2(12.0, 10.0), MeshBuilder.surface(Color("c96a3c"), MeshBuilder.KIND_GROUND))
	var frame_color := Color("d43f2f")
	for x: float in [-2.0, 2.0]:
		map._detail.add_box(_pose(play + (frame.side as Vector2) * x, frame.front, 1.3), Vector3(0.1, 2.6, 0.1), frame_color)
	map._detail.add_box(_pose(play, frame.side, 2.6), Vector3(0.1, 0.1, 4.2), frame_color)
	for x: float in [-1.0, 1.0]:
		map._detail.add_box(_pose(play + (frame.side as Vector2) * x, frame.front, 0.55), Vector3(0.5, 0.05, 0.25), Color("2b5fa8"))
	var slide := play + (frame.front as Vector2) * 3.5
	map._detail.add_box(_pose(slide, frame.side, 1.0) * Transform3D(Basis(Vector3.RIGHT, 0.6), Vector3.ZERO), Vector3(0.8, 0.06, 3.6), Color("f2b705"))
	map._detail.add_box(_pose(slide + (frame.side as Vector2) * 1.5, frame.front, 1.0), Vector3(0.9, 2.0, 0.9), frame_color)


## قطع السوق: دكاكين متلاصقة من طابقين أو ثلاثة بالطابوق الأصفر وشناشيل، يقطعها زقاق مسقوف.
func _souq_blocks(place: Dictionary) -> void:
	var rects: Array = [place.get("cells", [])] + (place.get("also", []) as Array)
	for rect: Array in rects:
		var frame := _frame({"cells": rect, "front": "n"})
		var half: Vector2 = frame.half
		var x := -half.x + 1.0
		while x < half.x - 4.0:
			var width := minf(_rng.randf_range(5.0, 8.0), half.x - x - 0.5)
			for side: float in [-1.0, 1.0]:
				var depth := half.y - 4.0
				var floors := _rng.randi_range(2, 3)
				var height := 4.4 + 3.2 * (floors - 1)
				var at := _at(frame, x + width * 0.5, side * (4.0 + depth * 0.5))
				var box := Vector3(width - 0.2, height, depth)
				var color := Color(YELLOW_BRICK[_rng.randi() % YELLOW_BRICK.size()]).darkened(_rng.randf_range(0.0, 0.08))
				_building(at, Vector2(0, 1), box, color, MeshBuilder.KIND_SHOP)
				map._build_roof(at, box, color, true)
				var street := Vector2(0, -side)
				if _rng.randf() < 0.7:
					_shanasheel(at + street * depth * 0.5, street, minf(width - 1.4, 4.5), 4.7)
			x += width
		# الزقاق المسقوف بين صفّي الدكاكين: سقف قماش وحبال مصابيح.
		var roof := MeshBuilder.surface(Color("d9cfb6"), MeshBuilder.KIND_AWNING)
		map._detail.add_box(_pose(frame.centre, Vector2(0, 1), 6.6), Vector3(half.x * 2.0, 0.05, 7.6), roof)
		map._solid.add_flat_quad(_pose(frame.centre, Vector2(0, 1), 0.02), Vector2(half.x * 2.0, 8.0), MeshBuilder.surface(PAVING.darkened(0.1), MeshBuilder.KIND_SIDEWALK))
