class_name NajafDistrict
extends RefCounted
## ما يخصّ خريطة النجف الأشرف (data/maps/najaf.json، يولّدها tools/make_najaf_map.py من OpenStreetMap):
## الحرم العلوي الشريف معلماً لا يُقاد إليه، المدينة القديمة بطابوقها الأصفر وشناشيلها، فنادق الزائرين،
## ممرات المشاة إلى الحرم، ومقبرة وادي السلام خلف حد الخريطة الشمالي.
## يبني في شبكات الخريطة نفسها (RoadMap._solid و _detail)، وكل ما هنا بيانات أو حساب: لا نص يراه اللاعب.
##
## الحرم معلم يُرى ولا يُدخل: لا طريق فيه ولا مرور ولا مخالفة ولا حادث. تحيط به ساحة مرصوفة،
## والسيارات تبلغ ممرات المشاة من شارع السور وتقف عند المصدّات.

## الطابوق الأصفر (الطابوق النجفي) بدرجاته، واللبخ الحجري الفاتح لواجهات الفنادق.
const BRICK := ["d2bb8e", "c8ae80", "d8c49c", "bfa477", "ccb388", "dcc8a2"]
const STONE := ["d9ccb4", "cdbd9f", "e1d7c5", "c9b797", "d4c6aa"]
## خشب الشناشيل: جوز داكن، وأحياناً مدهون بأزرق أو أخضر باهت كما في البيوت القديمة.
const WOOD := ["7a4a28", "6b4023", "845530", "5e3a1f", "3f6f78", "4d6e45"]
const GOLD := Color("e9b545")
const TILE_WALL := Color("c9a66b")
const MARBLE := Color("d8d2c6")
const BOLLARD := Color("3a3d42")
const TOMB_COLORS := ["c9bba0", "b8aa8e", "d4c8b0", "a99c84", "beb3a0"]
const PLAZA_HEIGHT := 0.1

var map: RoadMap
var _rng := RandomNumberGenerator.new()


func _init(road_map: RoadMap) -> void:
	map = road_map
	_rng.seed = 20261201


## [شرق، شمال] بالمتر من بيانات الخريطة إلى المستوى الأفقي للعبة (+X غرب، +Z شمال).
static func from_east_north(pair: Array) -> Vector2:
	return Vector2(-float(pair[0]), float(pair[1]))


func _box(builder: MeshBuilder, at: Vector2, height: float, size: Vector3, color: Color, turn: float = 0.0) -> void:
	builder.add_box(Transform3D(Basis(Vector3.UP, turn), Vector3(at.x, height, at.y)), size, color)


func _building(at: Vector2, bottom: float, size: Vector3, color: Color, kind: float, solid := true) -> void:
	var pose := Transform3D(Basis(), Vector3(at.x, bottom + size.y * 0.5, at.y))
	map._solid.add_building(pose, size, color, kind)
	if solid:
		_collider(pose, size)


func _collider(pose: Transform3D, size: Vector3) -> void:
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collider.shape = box
	collider.transform = pose
	map._static_body.add_child(collider)


# ---------------------------------------------------------------------------
# الحرم العلوي الشريف
# ---------------------------------------------------------------------------

## الحرم بمقاساته من OpenStreetMap: الصحن الحيدري وسوره بأواوينه، الحرم وإيوانه الذهبي، القبة، المئذنتان، برج الساعة.
func build_shrine(landmark: Dictionary) -> void:
	var cells: Array = landmark.get("cells", [])
	if cells.size() != 2:
		return
	var a: Vector2 = map.network.cell_center(Vector2i(int(cells[0][0]), int(cells[0][1])))
	var b: Vector2 = map.network.cell_center(Vector2i(int(cells[1][0]), int(cells[1][1])))
	var centre := (a + b) * 0.5
	var span := (absf(a.x - b.x) + map.network.tile_size)
	var yard: Array = landmark.get("courtyard", [81, 87])
	var wall_h := float(landmark.get("wall_height", 12.5))
	# الساحة حول الصحن وأرضه: رخام فاتح.
	map._solid.add_flat_quad(Transform3D(Basis(), Vector3(centre.x, PLAZA_HEIGHT, centre.y)), Vector2(span, span),
		MeshBuilder.surface(MARBLE, MeshBuilder.KIND_TILE))
	_courtyard_walls(centre, float(yard[0]), float(yard[1]), wall_h, landmark)
	var building: Array = landmark.get("building", [42, 42, 12.5])
	var at := centre + from_east_north(landmark.get("building_offset", [0, 0]))
	var body := Vector3(float(building[0]), float(building[2]), float(building[1]))
	_building(at, 0.0, body, TILE_WALL, MeshBuilder.KIND_TILE)
	_parapet(at, body)
	# الإيوان الذهبي على الوجه الشرقي (جهة -X)، أعلى من الحرم.
	var iwan_w := minf(body.z * 0.42, 17.0)
	_building(at + Vector2(-body.x * 0.5 - 1.2, 0.0), 0.0, Vector3(2.4, wall_h + 4.5, iwan_w), TILE_WALL, MeshBuilder.KIND_TILE)
	map._solid.add_box(Transform3D(Basis(), Vector3(at.x - body.x * 0.5 - 1.2, wall_h + 4.7, at.y)),
		Vector3(2.8, 0.4, iwan_w + 0.4), MeshBuilder.surface(GOLD, MeshBuilder.KIND_GOLD))
	var dome: Dictionary = landmark.get("dome", {})
	_dome(centre + from_east_north(dome.get("offset", [0, 0])), float(dome.get("diameter", 16.0)) * 0.5, body.y, float(dome.get("height", 32.0)))
	for minaret: Dictionary in landmark.get("minarets", []):
		_minaret(centre + from_east_north(minaret.get("offset", [0, 0])), float(minaret.get("diameter", 4.6)) * 0.5, float(minaret.get("height", 29.0)))
	# ضوء الكشافات على الساحة ليلاً.
	for corner: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		map._fx.add_pool(Transform3D(Basis(), Vector3(centre.x + corner.x * span * 0.36, PLAZA_HEIGHT + 0.02, centre.y + corner.y * span * 0.36)),
			Vector2(26, 26), RoadMap.LAMP_GLOW)
	map._flush_chunk("Shrine")


## سور الصحن: جدار سميك بطاقتين من الأقواس من الداخل والخارج، وفي منتصف كل جهة إيوان باب. فوق الباب الشرقي برج الساعة.
func _courtyard_walls(centre: Vector2, east_west: float, north_south: float, height: float, landmark: Dictionary) -> void:
	var depth := 6.0
	var gate := 14.0
	var gate_h := height + 4.0
	for side: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		var along_x := absf(side.y) > 0.5
		var length := east_west if along_x else north_south
		var offset := (north_south if along_x else east_west) * 0.5 - depth * 0.5
		var middle := centre + side * offset
		var piece := (length - gate) * 0.5
		for end: float in [-1.0, 1.0]:
			var shift := (gate + piece) * 0.5 * end
			var at := middle + (Vector2(shift, 0) if along_x else Vector2(0, shift))
			var size := Vector3(piece, height, depth) if along_x else Vector3(depth, height, piece)
			_building(at, 0.0, size, TILE_WALL, MeshBuilder.KIND_TILE)
		var gate_size := Vector3(gate, gate_h, depth + 3.0) if along_x else Vector3(depth + 3.0, gate_h, gate)
		_building(middle, 0.0, gate_size, TILE_WALL, MeshBuilder.KIND_TILE)
		_parapet(middle, gate_size)
	# برج الساعة فوق الباب الشرقي (باب الساعة).
	var clock: Dictionary = landmark.get("clock_tower", {})
	var tower_at := centre + Vector2(east_west * 0.5 - depth * 0.5, 0.0) * Vector2(-1, 0)
	if clock.has("offset"):
		tower_at = Vector2(tower_at.x, centre.y + from_east_north(clock.offset).y)
	var top := maxf(float(clock.get("height", 20.0)), gate_h + 4.0)
	_building(tower_at, gate_h, Vector3(5.2, top - gate_h, 5.2), TILE_WALL, MeshBuilder.KIND_TILE, false)
	for face: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		var dial := tower_at + face * 2.62
		var facing := Basis(Vector3.UP, atan2(face.x, face.y)) * Basis(Vector3.RIGHT, PI * 0.5)
		map._detail.add_cylinder(Transform3D(facing, Vector3(dial.x, top - 2.2, dial.y)), 1.6, 0.06, 16,
			MeshBuilder.surface(Color("f4efe2"), MeshBuilder.KIND_LIGHT))
		var hand := Basis(Vector3.UP, atan2(face.x, face.y))
		map._detail.add_box(Transform3D(hand * Basis(Vector3.FORWARD, 0.5), Vector3(dial.x + face.x * 0.05, top - 1.75, dial.y + face.y * 0.05)),
			Vector3(0.12, 1.0, 0.05), Color("1d1d1f"))
		map._detail.add_box(Transform3D(hand * Basis(Vector3.FORWARD, 2.2), Vector3(dial.x + face.x * 0.05, top - 2.45, dial.y + face.y * 0.05)),
			Vector3(0.12, 0.7, 0.05), Color("1d1d1f"))
	map._solid.add_revolution(Transform3D(Basis(), Vector3(tower_at.x, top, tower_at.y)),
		PackedVector2Array([Vector2(2.9, 0.0), Vector2(2.9, 0.4), Vector2(2.4, 1.2), Vector2(1.5, 2.3), Vector2(0.4, 3.2), Vector2(0.05, 3.6)]),
		12, MeshBuilder.surface(GOLD, MeshBuilder.KIND_GOLD))


## شرفات صغيرة مذهّبة على حافة السطح.
func _parapet(at: Vector2, size: Vector3) -> void:
	var trim := MeshBuilder.surface(GOLD, MeshBuilder.KIND_GOLD)
	map._solid.add_box(Transform3D(Basis(), Vector3(at.x, size.y + 0.2, at.y)), Vector3(size.x + 0.3, 0.4, size.z + 0.3), trim)


## القبة الذهبية على رقبة مذهّبة، وفوقها الرمانة والقائم.
func _dome(at: Vector2, radius: float, base: float, top: float) -> void:
	var gold := MeshBuilder.surface(GOLD, MeshBuilder.KIND_GOLD)
	var drum_top := base + (top - base) * 0.3
	var foot := Transform3D(Basis(), Vector3(at.x, base, at.y))
	# رقبة القبة (الطبل) مع حافة بارزة.
	map._solid.add_revolution(foot, PackedVector2Array([
		Vector2(radius + 0.6, 0.0), Vector2(radius + 0.6, 0.6), Vector2(radius, 0.7), Vector2(radius, drum_top - base - 0.5),
		Vector2(radius + 0.35, drum_top - base - 0.4), Vector2(radius + 0.35, drum_top - base)]), 28, gold)
	# بدن القبة: منتفخ قليلاً فوق الرقبة ثم يدق نحو الرأس.
	var rise := top - drum_top
	var shape := [[1.0, 0.0], [1.07, 0.12], [1.1, 0.24], [1.07, 0.37], [0.97, 0.5], [0.8, 0.63], [0.58, 0.76], [0.34, 0.87], [0.14, 0.95], [0.03, 1.0]]
	var profile := PackedVector2Array()
	for point: Array in shape:
		profile.append(Vector2(radius * float(point[0]), rise * float(point[1])))
	map._solid.add_revolution(Transform3D(Basis(), Vector3(at.x, drum_top, at.y)), profile, 28, gold)
	# القائم والرمانة.
	var finial := Vector3(at.x, top, at.y)
	map._solid.add_cylinder(Transform3D(Basis(), finial + Vector3(0, 1.6, 0)), 0.12, 3.2, 6, gold)
	map._solid.add_ellipsoid(Transform3D(Basis(), finial + Vector3(0, 1.0, 0)), Vector3(0.45, 0.45, 0.45), gold, 8, 4)
	map._solid.add_ellipsoid(Transform3D(Basis(), finial + Vector3(0, 2.2, 0)), Vector3(0.3, 0.3, 0.3), gold, 8, 4)


## مئذنة: قاعدة بالقاشاني حتى سطح الحرم، ثم بدن مذهّب، شرفة المؤذن، بدن أدق، ورأس مذهّب.
func _minaret(at: Vector2, radius: float, height: float) -> void:
	var gold := MeshBuilder.surface(GOLD, MeshBuilder.KIND_GOLD)
	var tile := MeshBuilder.surface(TILE_WALL, MeshBuilder.KIND_TILE)
	var roof := 12.0
	var balcony := height * 0.76
	map._solid.add_cylinder(Transform3D(Basis(), Vector3(at.x, roof * 0.5, at.y)), radius, roof, 14, tile)
	map._solid.add_cylinder(Transform3D(Basis(), Vector3(at.x, (roof + balcony) * 0.5, at.y)), radius * 0.92, balcony - roof, 14, gold, radius * 0.86)
	# الشرفة: حلقة بارزة تحملها مقرنصات (مخروط مقلوب).
	map._solid.add_cylinder(Transform3D(Basis(), Vector3(at.x, balcony - 0.5, at.y)), radius * 0.86, 1.0, 14, gold, radius * 1.35)
	map._solid.add_cylinder(Transform3D(Basis(), Vector3(at.x, balcony + 0.45, at.y)), radius * 1.38, 0.9, 14, gold)
	var shaft_top := height - 2.6
	map._solid.add_cylinder(Transform3D(Basis(), Vector3(at.x, (balcony + 0.9 + shaft_top) * 0.5, at.y)), radius * 0.7, shaft_top - balcony - 0.9, 14, gold)
	map._solid.add_revolution(Transform3D(Basis(), Vector3(at.x, shaft_top, at.y)), PackedVector2Array([
		Vector2(radius * 0.85, 0.0), Vector2(radius * 0.88, 0.5), Vector2(radius * 0.72, 1.3), Vector2(radius * 0.4, 2.1), Vector2(0.05, 2.6)]),
		14, gold)
	map._solid.add_cylinder(Transform3D(Basis(), Vector3(at.x, height + 0.8, at.y)), 0.08, 1.6, 5, gold)
	_collider(Transform3D(Basis(), Vector3(at.x, height * 0.5, at.y)), Vector3(radius * 2.0, height, radius * 2.0))


# ---------------------------------------------------------------------------
# المدينة القديمة والفنادق
# ---------------------------------------------------------------------------

func brick_color() -> Color:
	return Color(BRICK[_rng.randi() % BRICK.size()]).lightened(_rng.randf_range(0.0, 0.05)).darkened(_rng.randf_range(0.0, 0.08))


func stone_color() -> Color:
	return Color(STONE[_rng.randi() % STONE.size()]).darkened(_rng.randf_range(0.0, 0.06))


## قطعة من المدينة القديمة: بيوت ضيقة متلاصقة من طابقين إلى أربعة، بالطابوق الأصفر، وعلى أكثرها شناشيل.
## hotels: فنادق الزائرين، أعلى وبواجهات حجرية وشرفات.
func build_old_block(centre: Vector2, hotels: bool) -> void:
	var tile := map.network.tile_size
	var quarter := tile * 0.25
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var lot := centre + Vector2(sx * quarter, sz * quarter)
			var size := quarter * 2.0 - 2.4
			if hotels and _rng.randf() < 0.75:
				_hotel(lot, size, Vector2(sx, 0) if _rng.randf() < 0.5 else Vector2(0, sz))
				continue
			# بيتان أو ثلاثة متلاصقة على عرض القطعة.
			var parts := _rng.randi_range(2, 3)
			var width := size / parts
			for i in parts:
				var at := lot + Vector2((i + 0.5) * width - size * 0.5, 0.0)
				var height := 3.3 * _rng.randi_range(2, 4) + 0.6
				var house := Vector3(width - 0.2, height, size * _rng.randf_range(0.85, 1.0))
				var color := brick_color()
				_building(at, 0.0, house, color, MeshBuilder.KIND_BRICK)
				map._build_roof(at, house, color, false)
				var street := Vector2(0, sz)
				if _rng.randf() < 0.75:
					add_shanasheel(at, house, street)


## فندق: ستة طوابق إلى تسعة بواجهة حجرية، وشرفات مستمرة على جهة الشارع.
func _hotel(at: Vector2, size: float, street: Vector2) -> void:
	var floors := _rng.randi_range(6, 9)
	var height := 4.4 + 3.2 * (floors - 1)
	var box := Vector3(size, height, size)
	var color := stone_color()
	_building(at, 0.0, box, color, MeshBuilder.KIND_FACADE)
	map._build_roof(at, box, color, true)
	var out := size * 0.5
	var along := Vector2(street.y, -street.x)
	var slab := MeshBuilder.surface(color.darkened(0.18), MeshBuilder.KIND_CONCRETE)
	var glass := MeshBuilder.surface(Color("2c3a40"), MeshBuilder.KIND_GLASS)
	for level in range(1, floors):
		var y := 4.4 + 3.2 * (level - 1)
		map._detail.add_box(map._pose(at + street * (out + 0.55), street, y), Vector3(size * 0.86, 0.14, 1.1), slab)
		map._detail.add_box(map._pose(at + street * (out + 1.05), street, y + 0.5), Vector3(size * 0.86, 0.9, 0.06), glass)
	# لوح اسم الفندق عمودياً على الركن، بلون يختلف من فندق إلى آخر.
	var board := at + street * (out + 0.3) + along * (size * 0.5 - 0.7)
	var tint: Color = [Color("0f5a3c"), Color("7a1f1f"), Color("0d4f8b"), Color("1c1c22")][_rng.randi() % 4]
	map._solid.add_box(map._pose(board, street, height * 0.55), Vector3(1.0, height * 0.5, 0.3), MeshBuilder.surface(tint, MeshBuilder.KIND_LIGHT))


## شناشيل: شرفة خشبية مغلقة بارزة فوق مدخل البيت، مشبّكة في أعلاها، على الطابق الأول.
func add_shanasheel(at: Vector2, house: Vector3, street: Vector2, level := 3.6) -> void:
	if house.y < level + 3.0:
		return
	var facing_z := absf(street.y) > 0.5
	var wide := (house.x if facing_z else house.z) - 1.2
	if wide < 2.2:
		return
	wide = minf(wide, _rng.randf_range(3.0, 6.5))
	var out := (house.z if facing_z else house.x) * 0.5
	var depth := 0.85
	var wood := Color(WOOD[_rng.randi() % WOOD.size()])
	var middle := at + street * (out + depth * 0.5)
	var size := Vector3(wide, 2.7, depth) if facing_z else Vector3(depth, 2.7, wide)
	map._detail.add_building(Transform3D(Basis(), Vector3(middle.x, level + 1.35, middle.y)), size, wood, MeshBuilder.KIND_LATTICE)
	# كوابيل تحت الشرفة وإفريز فوقها.
	var trim := wood.darkened(0.3)
	map._detail.add_box(Transform3D(Basis(), Vector3(middle.x, level - 0.08, middle.y)), size * Vector3(1.04, 0.0, 1.0) + Vector3(0, 0.16, 0) + (Vector3(0, 0, 0.1) if facing_z else Vector3(0.1, 0, 0)), trim)
	map._detail.add_box(Transform3D(Basis(), Vector3(middle.x, level + 2.78, middle.y)), size * Vector3(1.06, 0.0, 1.0) + Vector3(0, 0.16, 0) + (Vector3(0, 0, 0.25) if facing_z else Vector3(0.25, 0, 0)), trim)


# ---------------------------------------------------------------------------
# ممرات المشاة إلى الحرم
# ---------------------------------------------------------------------------

## قطعة ممر مشاة: شارع مرصوف عريض نحو الحرم، تحفّه أسواق بأقواس، ومصابيح. arm: جهة القطعة من الحرم.
func build_walkway(centre: Vector2, arm: String) -> void:
	var axis: Vector2 = RoadNetwork.DIRS[arm]
	var across := RoadNetwork.right_of(axis)
	var tile := map.network.tile_size
	var street := 15.0
	map._solid.add_flat_quad(map._pose(centre, axis, PLAZA_HEIGHT), Vector2(street, tile), MeshBuilder.surface(MARBLE, MeshBuilder.KIND_TILE))
	var depth := (tile - street) * 0.5 - 1.0
	for side: float in [-1.0, 1.0]:
		var row := centre + across * side * (street * 0.5 + depth * 0.5 + 0.3)
		# صف دكاكين بطابقين أو ثلاثة: أسفلها محلات (مادة المحلات)، وفوقها طابوق وشناشيل.
		var shops := 3
		var length := tile / shops
		for i in shops:
			var at := row + axis * ((i + 0.5) * length - tile * 0.5)
			var height := 4.4 + 3.3 * _rng.randi_range(1, 2)
			var size := Vector3(depth, height, length - 0.2) if absf(axis.y) > 0.5 else Vector3(length - 0.2, height, depth)
			var color := brick_color()
			_building(at, 0.0, size, color, MeshBuilder.KIND_SHOP)
			map._build_roof(at, size, color, true)
			add_shanasheel(at, size, -across * side, 4.8)
		# مصابيح على طول الممر.
		for along: float in [-tile * 0.3, tile * 0.05, tile * 0.38]:
			var foot := centre + across * side * (street * 0.5 - 0.8) + axis * along
			map._solid.add_cylinder(map._pose(foot, axis, 2.0), 0.07, 4.0, 6, BOLLARD)
			map._solid.add_ellipsoid(map._pose(foot, axis, 4.1), Vector3(0.25, 0.3, 0.25), MeshBuilder.surface(Color("ffe3a8"), MeshBuilder.KIND_LIGHT), 6, 3)
			map._fx.add_pool(map._pose(foot - across * side * 1.8, axis, PLAZA_HEIGHT + 0.02), Vector2(8, 8), RoadMap.LAMP_GLOW)


## مصدّات عند فم ممر المشاة على شارع السور: أعمدة قصيرة متقاربة لا تمرّ بينها سيارة، والمشاة يمرّون.
func build_bollards(from: Vector2, to: Vector2) -> void:
	var length := from.distance_to(to)
	var count := maxi(int(length / 1.5), 1)
	for i in count + 1:
		var at := from.lerp(to, float(i) / count)
		map._add_solid_box(Transform3D(Basis(), Vector3(at.x, 0.5, at.y)), Vector3(0.28, 1.0, 0.28), BOLLARD)
		map._detail.add_box(Transform3D(Basis(), Vector3(at.x, 0.82, at.y)), Vector3(0.3, 0.12, 0.3), MeshBuilder.surface(Color("f2b705"), MeshBuilder.KIND_HAZARD))


# ---------------------------------------------------------------------------
# مقبرة وادي السلام
# ---------------------------------------------------------------------------

## مقبرة وادي السلام خلف حد الخريطة الشمالي: قبور واطئة متلاصقة من الطابوق والجص، وبينها أضرحة صغيرة بقباب.
## لا تُدخل ولا يُقاد إليها: خلف الحاجز وجدار الحد، تُرى من شارع الطوسي. بلا أجسام.
## edge: نقطة على حد الخريطة، outward: الاتجاه إلى الخارج، depth و width بالمتر.
func build_cemetery(edge: Vector2, outward: Vector2, depth: float, width: float) -> void:
	var along := RoadNetwork.right_of(outward)
	var turn := atan2(outward.x, outward.y)

	# نقطة (عرضية، عمقية) إلى المستوى الأفقي.
	var place := func(x: float, z: float) -> Vector2: return edge + along * x + outward * z
	var ground := MeshBuilder.surface(Color("bba98a"), MeshBuilder.KIND_GROUND)
	var middle: Vector2 = place.call(0.0, depth * 0.5)
	map._solid.add_flat_quad(Transform3D(Basis(Vector3.UP, turn), Vector3(middle.x, -0.02, middle.y)), Vector2(width, depth), ground)
	# سور المقبرة على حدها القريب.
	var wall: Vector2 = place.call(0.0, 2.0)
	map._solid.add_building(Transform3D(Basis(Vector3.UP, turn), Vector3(wall.x, 1.3, wall.y)), Vector3(width, 2.6, 0.5), Color("c4ac82"), MeshBuilder.KIND_BRICK)
	# خلف القائمة: الأرض والسور وحدهما. نحو خمسمئة قبر لا تُميَّز من مدار الكاميرا حول الحرم.
	var z := 6.0 if not map.backdrop else depth
	while z < depth:
		# القبور أكثف قرب الطريق، وأقل في العمق حيث لا تُرى تفاصيلها.
		var density := lerpf(0.3, 0.12, z / depth)
		var x := -width * 0.5 + _rng.randf_range(0.5, 2.0)
		while x < width * 0.5:
			var pick := _rng.randf()
			var color := Color(TOMB_COLORS[_rng.randi() % TOMB_COLORS.size()])
			var at: Vector2 = place.call(x, z)
			if pick < 0.02:
				# ضريح صغير بقبة.
				var size := _rng.randf_range(3.0, 4.6)
				var height := _rng.randf_range(2.8, 4.0)
				map._solid.add_building(Transform3D(Basis(Vector3.UP, turn), Vector3(at.x, height * 0.5, at.y)), Vector3(size, height, size), color, MeshBuilder.KIND_BRICK)
				var dome_color := Color("3f8f8c") if _rng.randf() < 0.4 else color.lightened(0.1)
				map._solid.add_revolution(Transform3D(Basis(), Vector3(at.x, height, at.y)), PackedVector2Array([
					Vector2(size * 0.42, 0.0), Vector2(size * 0.44, size * 0.18), Vector2(size * 0.34, size * 0.36), Vector2(size * 0.14, size * 0.5), Vector2(0.03, size * 0.56)]),
					10, MeshBuilder.surface(dome_color, MeshBuilder.KIND_CONCRETE))
				x += size + 1.2
			elif pick < density:
				var height := _rng.randf_range(0.4, 1.1)
				map._solid.add_box(Transform3D(Basis(Vector3.UP, turn), Vector3(at.x, height * 0.5, at.y)),
					Vector3(_rng.randf_range(0.9, 1.4), height, _rng.randf_range(1.9, 2.4)), MeshBuilder.surface(color, MeshBuilder.KIND_CONCRETE))
				if _rng.randf() < 0.2:
					# شاهد القبر.
					var stone: Vector2 = place.call(x, z - 0.9)
					map._solid.add_box(Transform3D(Basis(Vector3.UP, turn), Vector3(stone.x, height + 0.3, stone.y)), Vector3(0.5, 0.6, 0.12), color.lightened(0.15))
				x += _rng.randf_range(1.6, 2.4)
			else:
				x += _rng.randf_range(1.2, 2.6)
		z += _rng.randf_range(3.2, 4.4)
	map._flush_chunk("Cemetery", RoadMap.BEYOND_RANGE)
