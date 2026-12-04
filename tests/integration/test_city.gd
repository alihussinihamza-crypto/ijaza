extends GutTest
## المدينة (القرارات 301 إلى 304): الأماكن المسمّاة تبدأ القيادة عندها، واختيارها من القائمة يصل إلى مشهد القيادة،
## والسوق بطيء ومزدحم، والمعالم مبنية بلوحاتها.

var _map: RoadMap


func _city() -> Dictionary:
	return ContentDB.get_doc("city")


func _build(place_id := "") -> RoadMap:
	var map := RoadMap.new()
	map.place_id = place_id
	map.setup(_city())
	add_child_autofree(map)
	return map


func test_every_place_has_a_name_and_starts_on_a_road() -> void:
	var network := RoadNetwork.new()
	network.build(_city(), ContentDB.get_doc("road_pieces"))
	var places: Array = _city().get("places", [])
	assert_gt(places.size(), 8)
	var ids := {}
	for place: Dictionary in places:
		assert_false(ids.has(place.id), "%s is listed once" % place.id)
		ids[place.id] = true
		assert_ne(tr(str(place.key)), str(place.key), "%s has a name in ui.csv" % place.id)
		var tile: Dictionary = network.tiles.get(Vector2i(int(place.spawn.cell[0]), int(place.spawn.cell[1])), {})
		assert_true(tile.get("arms", {}).has(place.spawn.arm), "%s starts on a road arm" % place.id)
	for kind: String in ["souq", "school", "university", "hospital", "mosque", "park"]:
		assert_true(places.any(func(p: Dictionary) -> bool: return p.kind == kind), "the city has a " + kind)


func test_a_drive_starts_at_the_chosen_place() -> void:
	var first := _build()
	var at_souq := _build("souq")
	var cell: Array = first.place("souq").spawn.cell
	var centre := first.network.cell_center(Vector2i(int(cell[0]), int(cell[1])))
	var start := Vector2(at_souq.spawn_pose.origin.x, at_souq.spawn_pose.origin.z)
	assert_lt(start.distance_to(centre), first.network.tile_size * 0.75, "the car starts at the souq")
	assert_gt(Vector2(first.spawn_pose.origin.x, first.spawn_pose.origin.z).distance_to(start), 50.0, "not at the default start")


func test_the_souq_is_slow_and_crowded() -> void:
	var network := RoadNetwork.new()
	network.build(_city(), ContentDB.get_doc("road_pieces"))
	var slow := 0
	for segment in network.segments:
		for zone: Vector3 in segment.slow_zones:
			if zone.z < 20.0 / 3.6:
				slow += 1
	assert_gt(slow, 3, "souq lanes carry a slow zone for the traffic")
	var crowded := network.crossings.filter(func(c: Dictionary) -> bool: return int(c.crowd) > 1)
	assert_gt(crowded.size(), 2, "souq, school and campus crossings draw more walkers")


func test_landmarks_carry_their_boards() -> void:
	var map := _build()
	var boards := {}
	for child in map.get_children():
		if child is Label3D:
			boards[(child as Label3D).text] = true
	for key: String in ["BOARD_SCHOOL", "BOARD_UNIVERSITY", "BOARD_HOSPITAL", "BOARD_EMERGENCY", "BOARD_MOSQUE"]:
		assert_true(boards.has(key), key)
		assert_ne(tr(key), key, key + " is in ui.csv")
	assert_gt(map.walk_obstacles.size(), 500)


func test_the_menu_picker_hands_the_place_to_the_drive() -> void:
	var menu: Control = (load("res://scenes/ui/boot_screen.tscn") as PackedScene).instantiate()
	add_child_autofree(menu)
	await get_tree().process_frame
	assert_false(menu.places_open())
	(menu.find_child("CityButton", true, false) as Button).pressed.emit()
	assert_true(menu.places_open())
	assert_not_null(menu.find_child("Place_hospital", true, false))
	menu.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_false(menu.places_open(), "back closes the picker first")
	assert_false(menu.exit_dialog_open())


## أعرض فجوة (بالمتر) يمرّ منها شعاع على ارتفاع السيارة بين خطين متوازيين: الشعاع من from + across * t
## باتجاه ahead بطول length، و t من 0 إلى span. ما لا يصطدم بجسم من بناء العالم فجوة.
func _widest_gap(map: RoadMap, from: Vector2, ahead: Vector2, length: float, across: Vector2, span: float) -> float:
	var space := map.get_world_3d().direct_space_state
	var widest := 0.0
	var run := 0.0
	var t := 0.0
	while t <= span:
		var start := from + across * t
		var end := start + ahead * length
		var query := PhysicsRayQueryParameters3D.create(Vector3(start.x, 0.6, start.y), Vector3(end.x, 0.6, end.y))
		var blocked := false
		var exclude: Array[RID] = []
		for attempt in 6:
			query.exclude = exclude
			var hit := space.intersect_ray(query)
			if hit.is_empty():
				break
			if CameraRig.is_world_geometry(hit.collider):
				blocked = true
				break
			exclude.append(hit.rid)
		run = 0.0 if blocked else run + 0.25
		widest = maxf(widest, run)
		t += 0.25
	return widest


func test_no_road_side_opens_into_a_landmark_or_the_river() -> void:
	var map := _build()
	await get_tree().physics_frame
	await get_tree().physics_frame
	var network := map.network
	var leaks: Array[String] = []
	for cell: Vector2i in network.tiles:
		var tile: Dictionary = network.tiles[cell]
		var widest_sidewalk := 0.0
		for arm: String in tile.arms:
			widest_sidewalk = maxf(widest_sidewalk, network.profiles[tile.arms[arm].profile].sidewalk)
		for arm: String in RoadNetwork.DIRS:
			if tile.arms.has(arm):
				continue
			var outward: Vector2 = RoadNetwork.DIRS[arm]
			var right := RoadNetwork.right_of(outward)
			var mouth := float(tile.half) + widest_sidewalk
			var from := (tile.center as Vector2) + outward * (float(tile.half) - 0.5) - right * (mouth - 0.3)
			var gap := _widest_gap(map, from, outward, network.tile_size * 0.5 - float(tile.half) + 0.5, right, (mouth - 0.3) * 2.0)
			if gap >= 1.5:
				leaks.append("%s side %s (%s): %.1f m open" % [cell, arm, map._city.lot_owner(cell, outward), gap])
	assert_eq(leaks, [] as Array[String], "every road side without an arm is closed for a car")


func test_the_corniche_buildings_leave_no_way_onto_the_promenade() -> void:
	var map := _build()
	await get_tree().physics_frame
	await get_tree().physics_frame
	var network := map.network
	var span := map._city.river_span()
	var checked := 0
	for row in network.rows:
		for col in network.cols:
			var cell := Vector2i(row, col)
			if map.block_kind(cell) != "riverside":
				continue
			var center := network.cell_center(cell)
			var toward := Vector2(signf((span.x + span.y) * 0.5 - center.x), 0)
			var land_edge := center - toward * (network.tile_size * 0.5) + toward * 0.2
			var from := land_edge - Vector2(0, network.tile_size * 0.5)
			var gap := _widest_gap(map, from, toward, network.tile_size - 16.0 - 0.5, Vector2(0, 1), network.tile_size)
			assert_lt(gap, 1.5, "riverside %s: no gap between its buildings a car fits through" % cell)
			checked += 1
	assert_gt(checked, 3)


func test_no_sign_stands_in_a_tree_pit() -> void:
	var map := _build()
	var pits := map.walk_obstacles.boxes.filter(func(box: Dictionary) -> bool: return box.label == "tree_pit")
	assert_gt(pits.size(), 30)
	var inside: Array[String] = []
	for foot: Vector3 in map._posts.feet:
		for pit: Dictionary in pits:
			if Vector2(foot.x, foot.z).distance_to(pit.position) < 1.0:
				inside.append(str(foot))
	assert_eq(inside, [] as Array[String], "signs (the hospital sign among them) stand clear of the palm pits")
