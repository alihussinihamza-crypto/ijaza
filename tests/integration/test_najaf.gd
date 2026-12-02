extends GutTest
## خريطة النجف الأشرف (القرار 210) ونهايات الخرائط (القرار 211):
## كل طريق يخرج من خريطة ينتهي بحاجز صلب، والحرم معلم لا طريق فيه ولا تبلغه سيارة،
## وسائق آلي ملتزم يدور حول شارع السور كله بلا مخالفة.

const ROAD_MAPS: PackedStringArray = ["residential", "downtown", "highway", "najaf"]
const SESSION_SCENE := "res://scenes/world/driving_session.tscn"
const AutoDriver := preload("res://tests/support/auto_driver.gd")
const RECORD_PATH := "user://test_driver_record.json"

var _saved_map: Variant
var _saved_path := ""


func before_all() -> void:
	_saved_map = GameSettings.value("game/map")
	_saved_path = DriverRecord.save_path
	DriverRecord.save_path = RECORD_PATH


func after_all() -> void:
	SaveSystem.set_setting("game/map", _saved_map)
	DriverRecord.save_path = _saved_path
	if FileAccess.file_exists(RECORD_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(RECORD_PATH))


func _built(map_id: String) -> RoadMap:
	var map := RoadMap.new()
	add_child_autofree(map)
	map.setup(ContentDB.get_doc(map_id))
	return map


## حواجز نهايات الطرق: أجسام في جسم حد الخريطة أوطأ من جدرانه غير المرئية.
func _closures(map: RoadMap) -> Array:
	return map._edge_body.get_children().filter(func(node: Node) -> bool:
		return node is CollisionShape3D and ((node as CollisionShape3D).shape as BoxShape3D).size.y < 2.0)


func test_every_road_leaving_a_map_ends_in_a_solid_barrier() -> void:
	for map_id in ROAD_MAPS:
		var map := _built(map_id)
		assert_true(map._edge_body.is_in_group("map_edge"), map_id + ": touching the barrier is not a crash")
		var closures := _closures(map)
		var ends := 0
		for lane: LaneSegment in map.network.entries:
			if lane.lane_index != 0:
				continue
			ends += 1
			var tile: Dictionary = map.network.tiles[lane.cell]
			var profile: Dictionary = map.network.profiles[tile.arms[lane.arm].profile]
			var outward: Vector2 = RoadNetwork.DIRS[lane.arm]
			var edge: Vector2 = (tile.center as Vector2) + outward * map.network.tile_size * 0.5
			var across := float(profile.half_width) + float(profile.sidewalk)
			var closed := false
			for node: CollisionShape3D in closures:
				var local := node.transform.affine_inverse() * Vector3(edge.x, 0.8, edge.y)
				var size := (node.shape as BoxShape3D).size
				# الحاجز يسد عرض الشارع ورصيفيه، على بعد خطوات من الحد.
				if absf(local.z) < size.z * 0.5 + 1.5 and size.x >= across * 2.0 - 0.01 and absf(local.x) < 0.5:
					closed = true
			assert_true(closed, "%s: the road leaving at %s %s is closed by a barrier" % [map_id, lane.cell, lane.arm])
		assert_eq(closures.size(), ends, map_id + ": one barrier for each road end")
		assert_gt(ends, 0, map_id)


func test_traffic_is_not_seen_driving_through_the_barrier() -> void:
	var map := _built("downtown")
	map.traffic.populate()
	map.traffic._spawn_at_an_entry()
	await get_tree().physics_frame
	await get_tree().physics_frame
	var at_edge: TrafficAgent
	for agent in map.traffic.agents:
		if agent.segment.is_entry and agent.s < 5.0:
			at_edge = agent
	assert_not_null(at_edge, "a vehicle came in at the edge of the map")
	var body: AnimatableBody3D = map._traffic_view._nodes[at_edge]
	assert_false(body.visible, "it appears from behind the barrier, not inside it")
	assert_true((body.get_child(0) as CollisionShape3D).disabled, "and cannot be hit there")
	at_edge.s = at_edge.segment.length * 0.9
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_true(body.visible, "a few metres in it is an ordinary vehicle")
	assert_false((body.get_child(0) as CollisionShape3D).disabled)


func test_the_shrine_is_a_landmark_with_no_road_traffic_or_camera_in_it() -> void:
	var layout := ContentDB.get_doc("najaf")
	var map := _built("najaf")
	var landmark: Dictionary = layout.landmark
	var first: Array = landmark.cells[0]
	var last: Array = landmark.cells[1]
	for row in range(int(first[0]), int(last[0]) + 1):
		for col in range(int(first[1]), int(last[1]) + 1):
			assert_false(map.network.tiles.has(Vector2i(row, col)), "no road in the shrine at %d,%d" % [row, col])
			for camera: Dictionary in layout.get("cameras", []):
				assert_ne(Vector2i(camera.cell[0], camera.cell[1]), Vector2i(row, col), "no camera in it")
	var centre := map.network.cell_center(Vector2i(4, 4))
	assert_true(map.network.locate(centre, 60.0).is_empty(), "no lane anywhere near the shrine")
	# مرور خمس دقائق: لا مركبة تقترب من سور الصحن.
	var sim := map.traffic
	sim.populate()
	var closest := INF
	for i in int(120.0 / 0.05):
		sim.step(0.05)
		for agent in sim.agents:
			closest = minf(closest, maxf(absf(agent.position().x - centre.x), absf(agent.position().y - centre.y)))
	assert_gt(closest, float(landmark.courtyard[1]) * 0.5 + 20.0, "traffic keeps well away from the courtyard walls")


func test_the_shrine_has_its_real_sizes_and_the_data_is_credited() -> void:
	var layout := ContentDB.get_doc("najaf")
	var landmark: Dictionary = layout.landmark
	assert_almost_eq(float(landmark.courtyard[0]), 81.0, 3.0, "courtyard east to west (OpenStreetMap)")
	assert_almost_eq(float(landmark.courtyard[1]), 87.0, 3.0, "courtyard north to south")
	assert_eq(float(landmark.dome.height), 32.0, "the dome's height")
	assert_eq((landmark.minarets as Array).size(), 2, "two minarets")
	assert_eq(str(layout.source.licence), "ODbL 1.0")
	var credits := FileAccess.get_file_as_string("res://CREDITS.md")
	assert_string_contains(credits, "OpenStreetMap contributors")
	assert_string_contains(credits, "ODbL")


func test_the_pedestrian_streets_to_the_shrine_are_closed_to_cars() -> void:
	var map := _built("najaf")
	var posts: Array[Vector2] = []
	for node in map._static_body.get_children():
		var shape := (node as CollisionShape3D).shape as BoxShape3D
		if shape != null and shape.size.is_equal_approx(Vector3(0.28, 1.0, 0.28)):
			posts.append(Vector2(node.position.x, node.position.z))
	for cell: Vector2i in map.network.tiles:
		var tile: Dictionary = map.network.tiles[cell]
		for side: String in tile.piece.get("walkway", []):
			var outward: Vector2 = RoadNetwork.DIRS[side]
			var across := RoadNetwork.right_of(outward)
			var here: Array[float] = []
			for post in posts:
				var offset := post - (tile.center as Vector2)
				if absf(offset.dot(outward) - 10.0) < 1.5:
					here.append(offset.dot(across))
			here.sort()
			assert_gt(here.size(), 10, "bollards across the walkway at %s" % cell)
			for i in here.size() - 1:
				assert_lt(here[i + 1] - here[i], 1.6, "no gap a car fits through at %s" % cell)


func test_street_names_and_the_map_have_both_languages() -> void:
	var layout := ContentDB.get_doc("najaf")
	for street: Dictionary in layout.streets:
		assert_ne(tr(str(street.key)), str(street.key), str(street.key))
	assert_ne(ContentDB.localized(layout.name), "")


## يفتح الخريطة ويقود عليها مساراً بلا مرور. مثل test_new_maps.gd.
func _careful_drive(map_id: String, turns: Array, seconds: float) -> Dictionary:
	if FileAccess.file_exists(RECORD_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(RECORD_PATH))
	SaveSystem.set_setting("game/map", map_id)
	SaveSystem.set_setting("game/vehicle", "")
	var session: DrivingSession = load(SESSION_SCENE).instantiate()
	add_child_autofree(session)
	session.hud.set_process(false)
	var map := session.yard as RoadMap
	var law := session.law
	map.traffic.target_count = 0
	for agent in map.traffic.agents.duplicate():
		map.traffic._remove(agent)
	map.walkers.walkers.clear()
	for i in 20:
		await get_tree().physics_frame
	var spawn: Dictionary = map.layout.spawn
	var lanes: Array = map.network.tiles[Vector2i(spawn.cell[0], spawn.cell[1])].arms[spawn.arm][spawn.direction]
	var driver := AutoDriver.new(session.car, AutoDriver.plan(map.network, lanes[lanes.size() - 1], turns))
	driver.on_mirror = session.note_mirror_checked
	driver.vehicles = func() -> Array: return law.last_observation.vehicles if law.last_observation != null else []
	driver.walkers = func() -> Array: return map.traffic.pedestrians_on_road
	driver.network = map.network
	driver.prepare()
	var seen: Array = []
	law.engine.violation.connect(func(rule_id: String, details: Dictionary) -> void:
		seen.append("%s at cell %s, %.0f s, %.0f km/h" % [rule_id, details.get("cell"), law.time, session.car.speed_kmh()]))
	for i in int(seconds * 60.0):
		driver.step(1.0 / 60.0)
		await get_tree().physics_frame
		if driver.finished or law.ended:
			break
	var result := {"finished": driver.finished, "at": driver.index, "of": driver.route.size(), "seen": seen,
		"notes": Array(law.engine.notes), "accidents": law.accidents_in_drive}
	session.queue_free()
	await get_tree().physics_frame
	return result


func test_a_careful_lap_of_al_sur_street_around_the_shrine_is_charged_with_nothing() -> void:
	# من شارع الرسول شمالاً، يساراً على شارع السور، حوله كله بمنعطفاته الأربعة، ثم جنوباً إلى شارع المدينة.
	var turns: Array = ["n", "w", "w", "w", "n", "n", "n", "n", "n", "n", "e", "e", "e", "e", "e", "e",
		"s", "s", "s", "s", "s", "s", "w", "w", "w", "s"]
	var result: Dictionary = await _careful_drive("najaf", turns, 360.0)
	assert_true(result.finished, "the lap was completed (stopped at segment %d of %d)" % [result.at, result.of])
	assert_eq(result.seen, [], "no violation on a careful lap")
	assert_eq(result.notes, [], "and no remark from the instructor")
	assert_eq(result.accidents, 0)
