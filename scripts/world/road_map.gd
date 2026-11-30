class_name RoadMap
extends DrivingWorld
## خريطة مبنية من قطع الطرق: تولّد الإسفلت والأرصفة والعلامات والمباني من الشبكة،
## وتشغّل المرور والمشاة والإشارات الضوئية.
## كل الثابت يُدمج في شبكتين (مجسّمات وطلاء) ليبقى نداءا رسم فقط.

signal pedestrian_endangered
signal traffic_hit

const GROUND := Color("b5ab96", MeshBuilder.KIND_GROUND)
const ASPHALT := Color("595c62", MeshBuilder.KIND_ASPHALT)
const BUMP := Color("686b70", MeshBuilder.KIND_ASPHALT)
const SIDEWALK := Color("aeada7", MeshBuilder.KIND_SIDEWALK)
const MEDIAN := Color("9a9c9f", MeshBuilder.KIND_SIDEWALK)
const WHITE := Color("f5f5f2")
const YELLOW := Color("f2b705")
const POLE := Color("26282c")
const LAMP_OFF := Color("15171a")
const STREET_LAMP_POLE := Color("7d838a")
const STREET_LAMP_LENS := Color("f6f1d6")
const STREET_LAMP_HEIGHT := 6.2
const STREET_LAMP_ARM := 1.7
const CAMERA_POLE := Color("8d9299")
const CAMERA_BODY := Color("ecebe6")
const SCHOOL := Color("f2d27a")
const BARRIER := Color("c8372d")
const HOUSE_COLORS := ["e8dcc0", "d9c7a3", "f0e6d2", "c9b28a", "e3d5bd", "d6cfc2"]
const AWNING_COLORS := ["1f5fa8", "f2b705", "c8372d", "2e7d4f"]
const PARKED_COLORS := ["8a8f98", "c9ccd1", "f5f5f2", "23262b", "7b2d26", "2e4a6b", "a8a39a"]
const PARKED_STYLES := ["sedan", "sedan", "hatchback", "suv", "pickup"]
const SIGNAL_COLORS := {
	SignalController.State.GREEN: Color("3fd46b"),
	SignalController.State.YELLOW: Color("f2b705"),
	SignalController.State.RED: Color("e0483d"),
}
const SIGNAL_ROW := {
	SignalController.State.RED: 0, SignalController.State.YELLOW: 1, SignalController.State.GREEN: 2,
}
const PAINT_HEIGHT := 0.02
const KERB_HEIGHT := 0.09
const MEDIAN_HEIGHT := 0.22
const BUMP_HEIGHT := 0.07
const DASH := 3.0
const PLAYER_RADIUS := 2.3
const BOUNDARY_THICKNESS := 0.28
const HOUSE_WALL_HEIGHT := 1.9
const SHOP_BARRIER_HEIGHT := 0.5

var network := RoadNetwork.new()
var traffic := TrafficSim.new()
var walkers := PedestrianSim.new()

## عوائق إضافية أمام مركبات المرور غير سيارة اللاعب (دورية المرور الواقفة مثلاً).
var extra_obstacles: Array[Dictionary] = []

var _car: PlayerCar
var _static_body := StaticBody3D.new()
var _solid := MeshBuilder.new()
var _paint := MeshBuilder.new()
var _rng := RandomNumberGenerator.new()
var _traffic_view: TrafficView
var _walker_view: PedestrianView
## [التقاطع، الذراع، المصباح، مواضع الأحمر والأصفر والأخضر].
var _signal_heads: Array = []
var _populated := false


func setup(map_layout: Dictionary) -> void:
	layout = map_layout
	name = "RoadMap"
	_rng.seed = 20261130
	var pieces := ContentDB.get_doc("road_pieces")
	network.build(layout, pieces)
	for problem in network.errors:
		push_error("RoadMap: %s" % problem)
	_static_body.name = "Static"
	add_child(_static_body)
	_build_ground()
	for cell: Vector2i in network.tiles:
		_build_road_tile(network.tiles[cell])
	_build_blocks()
	for bump in network.bumps:
		_build_bump(bump)
	for camera: Dictionary in layout.get("cameras", []):
		_build_camera(camera)
	add_child(_solid.build_instance("Solid"))
	add_child(_paint.build_instance("Paint"))

	var settings: Dictionary = layout.get("traffic", {})
	traffic.setup(network, ContentDB.get_records("traffic_vehicles"), int(settings.get("vehicles", 12)),
		float(settings.get("chaos", 0.25)), _rng.randi())
	walkers.setup(network, traffic, int(settings.get("pedestrians", 10)), _rng.randi())
	walkers.endangered.connect(func(_walker: PedestrianSim.Walker) -> void: pedestrian_endangered.emit())
	_traffic_view = TrafficView.new()
	add_child(_traffic_view)
	_traffic_view.setup(traffic)
	_walker_view = PedestrianView.new()
	add_child(_walker_view)
	_walker_view.setup(walkers)
	_place_spawn()


func attach_player(car: PlayerCar) -> void:
	_car = car
	car.touched.connect(_on_player_touched)


func speed_limit_at(position: Vector3) -> float:
	var found := network.locate(Vector2(position.x, position.z))
	if found.is_empty():
		return 0.0
	return (found.segment as LaneSegment).posted_limit * 3.6


func _physics_process(delta: float) -> void:
	if _car != null:
		traffic.obstacles = [{
			"position": Vector2(_car.global_position.x, _car.global_position.z),
			"velocity": Vector2(_car.linear_velocity.x, _car.linear_velocity.z),
			"radius": PLAYER_RADIUS,
		}]
		traffic.obstacles.append_array(extra_obstacles)
	if not _populated:
		# المركبات تُوزَّع بعد معرفة موضع اللاعب، حتى لا تظهر واحدة فوقه.
		_populated = true
		traffic.populate()
	walkers.step(delta)
	traffic.step(delta)
	_update_signals()


func _on_player_touched(body: Node, _speed_kmh: float) -> void:
	if body.has_meta("traffic_agent"):
		traffic.mark_crashed(body.get_meta("traffic_agent"))
		traffic_hit.emit()


func _place_spawn() -> void:
	var spawn: Dictionary = layout.get("spawn", {})
	var cell_data: Array = spawn.get("cell", [0, 0])
	var tile: Dictionary = network.tiles.get(Vector2i(cell_data[0], cell_data[1]), {})
	var lanes: Array = tile.get("arms", {}).get(spawn.get("arm", "n"), {}).get(spawn.get("direction", "in"), [])
	if lanes.is_empty():
		push_error("RoadMap: spawn does not point at a lane")
		return
	var lane: LaneSegment = lanes[lanes.size() - 1]
	var point := lane.position_at(3.0)
	var heading := lane.direction_at(3.0)
	spawn_pose = Transform3D(Basis(Vector3.UP, atan2(heading.x, heading.y)), Vector3(point.x, 0.05, point.y))


# ---------------------------------------------------------------------------
# بناء الثابت
# ---------------------------------------------------------------------------

func _flat(point: Vector2, height: float = 0.0) -> Vector3:
	return Vector3(point.x, height, point.y)


## وضعية محورها +Z المحلي على الاتجاه المطلوب.
func _pose(point: Vector2, forward: Vector2, height: float = 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, atan2(forward.x, forward.y)), _flat(point, height))


func _add_solid_box(transform: Transform3D, size: Vector3, color: Color, visible: bool = true) -> void:
	if visible:
		_solid.add_box(transform, size, color)
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collider.shape = box
	collider.transform = transform
	_static_body.add_child(collider)


## مبنى له جسم تصادم، وواجهاته تُرسم بنوافذها وأبوابها في مادة العالم.
func _add_building(transform: Transform3D, size: Vector3, color: Color, shop: bool = false) -> void:
	_solid.add_building(transform, size, color, MeshBuilder.KIND_SHOP if shop else MeshBuilder.KIND_FACADE)
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collider.shape = box
	collider.transform = transform
	_static_body.add_child(collider)


func _build_ground() -> void:
	var area := network.bounds()
	var margin := 30.0
	_add_solid_box(Transform3D(Basis(), Vector3(0, -0.5, 0)),
		Vector3(area.size.x + margin * 2.0, 1.0, area.size.y + margin * 2.0), GROUND, false)
	_solid.add_flat_quad(Transform3D(Basis(), Vector3(0, -0.03, 0)),
		Vector2(area.size.x + margin * 2.0, area.size.y + margin * 2.0), GROUND)
	# جدران غير مرئية عند حدود الخريطة: المرور يخرج منها، وسيارة اللاعب لا.
	var half := area.size * 0.5
	var walls := [
		[Vector3(0, 2, half.y + 0.5), Vector3(area.size.x + 2.0, 4, 1)],
		[Vector3(0, 2, -half.y - 0.5), Vector3(area.size.x + 2.0, 4, 1)],
		[Vector3(half.x + 0.5, 2, 0), Vector3(1, 4, area.size.y + 2.0)],
		[Vector3(-half.x - 0.5, 2, 0), Vector3(1, 4, area.size.y + 2.0)],
	]
	for wall: Array in walls:
		_add_solid_box(Transform3D(Basis(), wall[0]), wall[1], GROUND, false)


func _build_road_tile(tile: Dictionary) -> void:
	var center: Vector2 = tile.center
	var half: float = tile.half
	var arms: Dictionary = tile.arms
	var piece: Dictionary = tile.piece
	var widest_sidewalk := 0.0
	for arm: String in arms:
		widest_sidewalk = maxf(widest_sidewalk, network.profiles[arms[arm].profile].sidewalk)
	_solid.add_flat_quad(_pose(center, Vector2(0, 1), 0.0), Vector2(half * 2.0, half * 2.0), ASPHALT)

	for arm: String in RoadNetwork.DIRS:
		var outward: Vector2 = RoadNetwork.DIRS[arm]
		var right := RoadNetwork.right_of(outward)
		if arms.has(arm):
			_build_arm(tile, arm, outward, right)
		else:
			# جهة بلا ذراع: الرصيف يغلق فم الصندوق.
			var kerb := center + outward * (half + widest_sidewalk * 0.5)
			_add_solid_box(_pose(kerb, outward, KERB_HEIGHT * 0.5),
				Vector3((half + widest_sidewalk) * 2.0, KERB_HEIGHT, widest_sidewalk), SIDEWALK)
	if piece.get("median_through", false):
		var profile: Dictionary = network.profiles["main"]
		var axis := Vector2(1, 0) if arms.has("e") else Vector2(0, 1)
		_add_solid_box(_pose(center, axis, MEDIAN_HEIGHT * 0.5),
			Vector3(profile.median_half * 2.0, MEDIAN_HEIGHT, half * 2.0), MEDIAN)
	if (tile.junction as RoadJunction).lights != null:
		_build_signal_poles(tile)
	_build_corner_lots(tile, half + widest_sidewalk)


func _build_arm(tile: Dictionary, arm: String, outward: Vector2, right: Vector2) -> void:
	var center: Vector2 = tile.center
	var half: float = tile.half
	var profile: Dictionary = network.profiles[tile.arms[arm].profile]
	var road_half: float = profile.half_width
	var sidewalk: float = profile.sidewalk
	var reach := network.tile_size * 0.5 - half
	var middle := center + outward * (half + reach * 0.5)
	var has_crossing: bool = tile.piece.get("crossings", []).has(arm)
	var lanes_in: Array = tile.arms[arm]["in"]
	var first_in: LaneSegment = lanes_in[0]

	_solid.add_flat_quad(_pose(middle, outward), Vector2(road_half * 2.0, reach), ASPHALT)
	for side: float in [-1.0, 1.0]:
		var kerb := middle + right * side * (road_half + sidewalk * 0.5)
		_add_solid_box(_pose(kerb, outward, KERB_HEIGHT * 0.5), Vector3(sidewalk, KERB_HEIGHT, reach), SIDEWALK)

	_build_boundary(tile, arm, outward, right)
	_build_street_lamp(tile, arm, outward, right)

	var median_half: float = profile.median_half
	var from_box := 0.0
	if has_crossing:
		from_box = RoadNetwork.CROSSING_OFFSET + 2.0
	if median_half > 0.0:
		var length := reach - from_box
		var median := center + outward * (half + from_box + length * 0.5)
		_add_solid_box(_pose(median, outward, MEDIAN_HEIGHT * 0.5),
			Vector3(median_half * 2.0, MEDIAN_HEIGHT, length), MEDIAN)
		for side: float in [-1.0, 1.0]:
			_line(center + outward * (half + from_box) + right * side * (median_half + 0.2),
				center + outward * (half + reach) + right * side * (median_half + 0.2), 0.14, YELLOW)
			# خط متقطع بين المسارين.
			var divider: float = (float(profile.lane_offsets[0]) + float(profile.lane_offsets[1])) * 0.5
			_dashes(center + outward * (half + 1.0) + right * side * divider,
				center + outward * (half + reach) + right * side * divider)
	else:
		_dashes(center + outward * (half + 1.0), center + outward * (half + reach))
		var strip: float = profile.parking_strip
		if strip > 0.0:
			for side: float in [-1.0, 1.0]:
				_line(center + outward * (half + 1.0) + right * side * (road_half - strip),
					center + outward * (half + reach) + right * side * (road_half - strip), 0.1, WHITE)
			_build_parked_cars(tile, arm, outward, right, road_half - strip * 0.5, reach, has_crossing)

	# خط التوقف أمام المسارات الداخلة (على يمين القادم، أي جهة -right).
	var control: String = (tile.junction as RoadJunction).control
	if control != "none" or has_crossing:
		var back := first_in.length - first_in.stop_s
		var inner := median_half + 0.2
		var outer := road_half - float(profile.parking_strip) - 0.2
		var at := center + outward * (half + back)
		_line(at - right * inner, at - right * outer, 0.4, WHITE)
	if has_crossing:
		var crossing := center + outward * (half + RoadNetwork.CROSSING_OFFSET)
		var across := -road_half + 0.6
		while across < road_half - 0.3:
			_paint.add_flat_quad(_pose(crossing + right * across, outward, PAINT_HEIGHT), Vector2(0.55, 3.0),
				MeshBuilder.surface(WHITE, MeshBuilder.KIND_PAINT))
			across += 1.1
	if first_in.is_entry:
		# حافة الخريطة: حاجزان على الرصيفين يدلّان على نهاية منطقة القيادة.
		for side: float in [-1.0, 1.0]:
			var post := center + outward * (half + reach - 1.0) + right * side * (road_half + sidewalk * 0.5)
			_solid.add_box(_pose(post, outward, 0.6), Vector3(sidewalk * 0.8, 1.0, 0.5), BARRIER)
			_solid.add_box(_pose(post, outward, 0.6), Vector3(sidewalk * 0.82, 0.3, 0.52), WHITE)


## عمود إنارة ملاصق للسور، ذراعه فوق الرصيف. عمود لكل ذراع، والجهتان تتناوبان على طول الشارع.
## بلا جسم صلب: ملاصق للسور فلا تبلغه السيارة، وما لا جسم له لا يعلّقها.
func _build_street_lamp(tile: Dictionary, arm: String, outward: Vector2, right: Vector2) -> void:
	var profile: Dictionary = network.profiles[tile.arms[arm].profile]
	var side := 1.0 if arm == "n" or arm == "e" else -1.0
	var reach := network.tile_size * 0.5 - float(tile.half)
	var lateral := float(profile.half_width) + float(profile.sidewalk) - 0.2
	var center: Vector2 = tile.center
	var foot := center + outward * (float(tile.half) + reach * 0.55) + right * side * lateral
	var inward := -right * side
	_solid.add_box(_pose(foot, outward, KERB_HEIGHT + 0.22), Vector3(0.22, 0.44, 0.22), STREET_LAMP_POLE.darkened(0.25))
	_solid.add_cylinder(_pose(foot, outward, STREET_LAMP_HEIGHT * 0.5), 0.075, STREET_LAMP_HEIGHT, 6, STREET_LAMP_POLE, 0.05)
	_solid.add_box(_pose(foot + inward * STREET_LAMP_ARM * 0.5, outward, STREET_LAMP_HEIGHT),
		Vector3(STREET_LAMP_ARM, 0.07, 0.07), STREET_LAMP_POLE)
	var head := foot + inward * STREET_LAMP_ARM
	_solid.add_box(_pose(head, outward, STREET_LAMP_HEIGHT - 0.02), Vector3(0.62, 0.12, 0.24), STREET_LAMP_POLE.darkened(0.15))
	_solid.add_box(_pose(head, outward, STREET_LAMP_HEIGHT - 0.09), Vector3(0.46, 0.04, 0.16), STREET_LAMP_LENS)


## سور على الحافة الخارجية للرصيف في الجانبين: البيوت العراقية خلف أسوارها، والمحلات أمامها حاجز منخفض.
## يغلق الأرض بين المباني، فلا تخرج السيارة من الشارع إلى ما وراء الرصيف.
func _build_boundary(tile: Dictionary, arm: String, outward: Vector2, right: Vector2) -> void:
	var center: Vector2 = tile.center
	var profile: Dictionary = network.profiles[tile.arms[arm].profile]
	var lateral := float(profile.half_width) + float(profile.sidewalk) + BOUNDARY_THICKNESS * 0.5
	var shopfront: bool = tile.arms[arm].profile == "main"
	var height := SHOP_BARRIER_HEIGHT if shopfront else HOUSE_WALL_HEIGHT
	var color := Color("b9b4a8") if shopfront else Color(HOUSE_COLORS[_rng.randi() % HOUSE_COLORS.size()]).darkened(0.06)
	var far := network.tile_size * 0.5
	for side: float in [-1.0, 1.0]:
		# السور يبدأ من حافة رصيف الشارع المتقاطع في هذه الجهة، فيلتقي السوران عند الركن.
		var near: float = float(tile.half) + float(profile.sidewalk)
		for other: String in tile.arms:
			if (RoadNetwork.DIRS[other] as Vector2).is_equal_approx(right * side):
				var crossing: Dictionary = network.profiles[tile.arms[other].profile]
				near = float(crossing.half_width) + float(crossing.sidewalk)
		var length := far - near
		if length < 0.5:
			continue
		var middle := center + outward * (near + length * 0.5) + right * side * lateral
		var pose := _pose(middle, outward, height * 0.5)
		_solid.add_building(pose, Vector3(BOUNDARY_THICKNESS, height, length), color,
			MeshBuilder.KIND_SIDEWALK if shopfront else MeshBuilder.KIND_WALL)
		var collider := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(BOUNDARY_THICKNESS, maxf(height, 1.0), length)
		collider.shape = box
		collider.transform = pose
		_static_body.add_child(collider)


func _line(from: Vector2, to: Vector2, width: float, color: Color) -> void:
	_paint.add_ground_line(from, to, width, PAINT_HEIGHT, MeshBuilder.surface(color, MeshBuilder.KIND_PAINT))


func _dashes(from: Vector2, to: Vector2) -> void:
	var along := to - from
	var length := along.length()
	var direction := along / length
	var at := 0.0
	while at + DASH <= length:
		_line(from + direction * at, from + direction * (at + DASH), 0.12, WHITE)
		at += DASH * 2.0


func _build_parked_cars(tile: Dictionary, arm: String, outward: Vector2, right: Vector2, lateral: float, reach: float, has_crossing: bool) -> void:
	if tile.piece.get("bumps", []).has(arm) or reach < 12.0:
		return
	var center: Vector2 = tile.center
	var half: float = tile.half
	for side: float in [-1.0, 1.0]:
		if _rng.randf() > 0.55:
			continue
		var along := _rng.randf_range(9.0 if has_crossing else 6.0, reach - 4.0)
		var point := center + outward * (half + along) + right * side * lateral
		# السيارة الواقفة تتجه مع سير جهتها: جهة +right خارجة، وجهة -right داخلة.
		var facing := outward * side
		var style: String = PARKED_STYLES[_rng.randi() % PARKED_STYLES.size()]
		var size := Vector3(1.72, 1.45, 4.3)
		if style == "suv" or style == "pickup":
			size = Vector3(1.8, 1.72, 4.6)
		var color := Color(PARKED_COLORS[_rng.randi() % PARKED_COLORS.size()])
		WorldProps.add_car(_solid, _pose(point, facing), size, color, style)
		_add_solid_box(_pose(point, facing, 0.75), Vector3(size.x, 1.3, size.z), color, false)


func _build_bump(bump: Dictionary) -> void:
	var across: Vector2 = bump.across
	var along := Vector2(across.y, -across.x)
	# مطب بلا علامة، بلون قريب من الإسفلت كما في الأحياء.
	_add_solid_box(_pose(bump.center, along, BUMP_HEIGHT * 0.5 - 0.01),
		Vector3(float(bump.half) * 2.0, BUMP_HEIGHT, 0.7), BUMP)


func _build_signal_poles(tile: Dictionary) -> void:
	var center: Vector2 = tile.center
	var half: float = tile.half
	for arm: String in tile.arms:
		var outward: Vector2 = RoadNetwork.DIRS[arm]
		var right := RoadNetwork.right_of(outward)
		var profile: Dictionary = network.profiles[tile.arms[arm].profile]
		var lane: LaneSegment = tile.arms[arm]["in"][0]
		var back := lane.length - lane.stop_s + 0.6
		# العمود على رصيف يمين القادم، بعد خط التوقف بقليل.
		var base := center + outward * (half + back) - right * (float(profile.half_width) + 0.7)
		_solid.add_box(_pose(base, outward, 1.9), Vector3(0.16, 3.8, 0.16), POLE)
		var housing := _pose(base, outward, 3.2)
		_solid.add_box(housing, Vector3(0.42, 1.3, 0.3), POLE)
		var slots: Array[Vector3] = []
		for row in 3:
			var slot := housing * Vector3(0, 0.4 - row * 0.4, 0.17)
			slots.append(slot)
			_solid.add_box(Transform3D(housing.basis, slot), Vector3(0.26, 0.26, 0.03), LAMP_OFF)
		var lamp := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.3, 0.3, 0.06)
		lamp.mesh = mesh
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lamp.material_override = material
		lamp.transform = Transform3D(housing.basis, slots[0])
		add_child(lamp)
		_signal_heads.append([tile.junction, arm, lamp, slots])


## كاميرا مراقبة على عمود: للإشارة الحمراء قبل خط التوقف، وللسرعة في منتصف القطعة.
## مجسّم فقط. من يرصد المخالفة فعلاً هو LawSession من بيانات الخريطة نفسها.
func _build_camera(camera: Dictionary) -> void:
	var at: Array = camera.get("cell", [])
	var tile: Dictionary = network.tiles.get(Vector2i(at[0], at[1]) if at.size() == 2 else Vector2i(-1, -1), {})
	if tile.is_empty():
		return
	var center: Vector2 = tile.center
	var half: float = tile.half
	var widest := 0.0
	for arm: String in tile.arms:
		widest = maxf(widest, float(network.profiles[tile.arms[arm].profile].half_width))
	for arm: String in tile.arms:
		var profile: Dictionary = network.profiles[tile.arms[arm].profile]
		if float(profile.half_width) < widest:
			continue
		var outward: Vector2 = RoadNetwork.DIRS[arm]
		var right := RoadNetwork.right_of(outward)
		var lane: LaneSegment = tile.arms[arm]["in"][0]
		var along := half + lane.length - lane.stop_s + 7.0 if camera.get("type", "") == "red_light" else lane.length * 0.5 + half
		var base := center + outward * along - right * (float(profile.half_width) + 0.9)
		_solid.add_box(_pose(base, outward, 2.5), Vector3(0.14, 5.0, 0.14), CAMERA_POLE)
		# الذراع تمتد فوق الرصيف نحو الطريق، والكاميرا تواجه القادمين.
		_solid.add_box(_pose(base + right * 0.6, outward, 4.9), Vector3(1.3, 0.1, 0.1), CAMERA_POLE)
		_solid.add_box(_pose(base + right * 1.2, outward, 4.72), Vector3(0.3, 0.26, 0.5), CAMERA_BODY)
		_solid.add_box(_pose(base + right * 1.2 + outward * 0.26, outward, 4.72), Vector3(0.16, 0.16, 0.04), POLE)
		_solid.add_box(_pose(base + right * 0.75 + outward * 0.1, outward, 4.72), Vector3(0.22, 0.22, 0.2), CAMERA_BODY)


func _update_signals() -> void:
	for head: Array in _signal_heads:
		var lights: SignalController = (head[0] as RoadJunction).lights
		var state := lights.state_for(head[1])
		var lamp: MeshInstance3D = head[2]
		var slots: Array[Vector3] = head[3]
		# الأحمر أعلى، ثم الأصفر، ثم الأخضر: الموضع يدل على الحالة لا اللون وحده.
		lamp.position = slots[SIGNAL_ROW[state]]
		(lamp.material_override as StandardMaterial3D).albedo_color = SIGNAL_COLORS[state]


## مبانٍ في أركان قطعة الطريق الأربعة. corridor: نصف عرض الممر الذي يشغله الطريق ورصيفه.
func _build_corner_lots(tile: Dictionary, corridor: float) -> void:
	var center: Vector2 = tile.center
	var lot := network.tile_size * 0.5 - corridor
	if lot < 6.0:
		return
	var on_main := false
	for arm: String in tile.arms:
		on_main = on_main or tile.arms[arm].profile == "main"
	var offset := corridor + lot * 0.5
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_build_house(center + Vector2(sx * offset, sz * offset), lot - 1.2, on_main)
	# الجهة التي بلا ذراع يسدّها صف مبانٍ بين الركنين، فلا تتسرب السيارة من الشارع إلى ما خلفه.
	for arm: String in RoadNetwork.DIRS:
		if tile.arms.has(arm):
			continue
		var outward: Vector2 = RoadNetwork.DIRS[arm]
		var at := center + outward * offset
		var size := Vector2(corridor * 2.0 - 1.5, lot - 1.2)
		if absf(outward.x) > 0.5:
			size = Vector2(size.y, size.x)
		_build_row(at, size, on_main)


func _build_blocks() -> void:
	var blocks: Dictionary = layout.get("blocks", {})
	for row in network.rows:
		for col in network.cols:
			var cell := Vector2i(row, col)
			if network.tiles.has(cell):
				continue
			var center := network.cell_center(cell)
			var kind: String = blocks.get("%d,%d" % [row, col], "houses")
			if kind == "school":
				_build_school(center)
				continue
			var quarter := network.tile_size * 0.25
			for sx: float in [-1.0, 1.0]:
				for sz: float in [-1.0, 1.0]:
					_build_house(center + Vector2(sx * quarter, sz * quarter), quarter * 2.0 - 3.0, false)
			WorldProps.add_palm(_solid, _flat(center), _rng.randf_range(5.0, 7.0))


func _build_house(at: Vector2, lot: float, shop: bool) -> void:
	var width := lot * _rng.randf_range(0.72, 0.95)
	var depth := lot * _rng.randf_range(0.72, 0.95)
	var height := 4.4 if shop else _rng.randf_range(3.6, 7.4)
	var color := Color(HOUSE_COLORS[_rng.randi() % HOUSE_COLORS.size()])
	_add_building(Transform3D(Basis(), _flat(at, height * 0.5)), Vector3(width, height, depth), color, shop)
	# حافة السطح.
	_solid.add_box(Transform3D(Basis(), _flat(at, height + 0.2)), Vector3(width + 0.3, 0.4, depth + 0.3), color.darkened(0.12))
	if shop:
		var awning := Color(AWNING_COLORS[_rng.randi() % AWNING_COLORS.size()])
		_solid.add_box(Transform3D(Basis(), _flat(at, 3.1)), Vector3(width + 1.0, 0.5, depth + 1.0), awning)
	elif _rng.randf() < 0.6:
		WorldProps.add_water_tank(_solid, _flat(at + Vector2(width * 0.25, depth * 0.2), height + 0.4))
	if _rng.randf() < 0.25:
		WorldProps.add_palm(_solid, _flat(at + Vector2(lot * 0.5, lot * 0.5)), _rng.randf_range(4.5, 6.5))


## صف مبانٍ متلاصقة بمقاس محدد (عرض على x، عمق على z).
func _build_row(at: Vector2, size: Vector2, shop: bool) -> void:
	var height := 4.4 if shop else _rng.randf_range(3.6, 6.4)
	var color := Color(HOUSE_COLORS[_rng.randi() % HOUSE_COLORS.size()])
	_add_building(Transform3D(Basis(), _flat(at, height * 0.5)), Vector3(size.x, height, size.y), color, shop)
	_solid.add_box(Transform3D(Basis(), _flat(at, height + 0.2)), Vector3(size.x + 0.3, 0.4, size.y + 0.3), color.darkened(0.12))
	if shop:
		var awning := Color(AWNING_COLORS[_rng.randi() % AWNING_COLORS.size()])
		_solid.add_box(Transform3D(Basis(), _flat(at, 3.1)), Vector3(size.x + 1.0, 0.5, size.y + 1.0), awning)


func _build_school(center: Vector2) -> void:
	var size := network.tile_size
	_add_building(Transform3D(Basis(), _flat(center + Vector2(0, size * 0.18), 4.0)),
		Vector3(size * 0.7, 8.0, size * 0.28), SCHOOL)
	_solid.add_box(Transform3D(Basis(), _flat(center + Vector2(0, size * 0.18), 8.2)),
		Vector3(size * 0.72, 0.4, size * 0.3), SCHOOL.darkened(0.15))
	# سور الساحة.
	var wall := size * 0.5 - 2.0
	for side: float in [-1.0, 1.0]:
		_add_solid_box(Transform3D(Basis(), _flat(center + Vector2(side * wall, 0), 1.0)), Vector3(0.3, 2.0, wall * 2.0), SCHOOL.darkened(0.08))
		_add_solid_box(Transform3D(Basis(), _flat(center + Vector2(0, side * wall), 1.0)), Vector3(wall * 2.0, 2.0, 0.3), SCHOOL.darkened(0.08))
	WorldProps.add_palm(_solid, _flat(center + Vector2(-8, -8)), 6.0)
	WorldProps.add_palm(_solid, _flat(center + Vector2(8, -8)), 5.5)
